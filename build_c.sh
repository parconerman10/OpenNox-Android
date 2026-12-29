#!/usr/bin/env bash
set -e
GH="https://github.com"
git clone --depth 1 "${GH}/noxworld-dev/opennox.git" opennox
cd opennox/src
go mod vendor

cat << 'EOF' > patch.py
import glob, os, re

hdr = "#version 300 es\nprecision highp float;\nprecision highp int;"
for p in glob.glob("**/*", recursive=True):
  if os.path.isfile(p) and p.endswith((".go", ".glsl", ".vert", ".frag")):
    s = open(p).read()
    if "#version 150" in s:
      s = s.replace("#version 150 core", hdr).replace("#version 150", hdr)
      s = re.sub(r"(uniform\s+[^;=]+)\s*=[^;]+;", r"\1;", s)
      s = re.sub(r"\bout\s+vec4\s+", "layout(location = 0) out vec4 ", s)
      open(p, "w").write(s)

for p in glob.glob("vendor/**/sdl/system_android.go", recursive=True):
  open(p, "w").write("package sdl\nfunc AndroidRequestPermission(p string) bool { return true }\n")

for p in glob.glob("vendor/**/go-gl/gl/**/procaddr.go", recursive=True):
  txt = open(p).read().replace("return fmt.Errorf", "// ignore: _ = fmt.Errorf")
  open(p, "w").write(txt)

# Track menu: true vs menu: false so Android knows Main Menu vs In-Game!
for p in glob.glob("**/*.go", recursive=True):
  if os.path.isfile(p) and not p.startswith("vendor/"):
    vtxt = open(p).read()
    if "mode switch:" in vtxt and "nox_set_in_game" not in vtxt:
      vtxt = vtxt.replace("package ", "/*\nextern void nox_set_in_game(int in_game);\n*/\nimport \"C\"\npackage ", 1)
      # Fix import order: put import "C" right after package line
      vtxt = re.sub(r'/\*\nextern void nox_set_in_game\(int in_game\);\n\*/\nimport "C"\n(package \w+\n)', r'\1/*\nextern void nox_set_in_game(int in_game);\n*/\nimport "C"\n', vtxt, count=1)
      vtxt = re.sub(
          r'("mode switch:[^"]*",[^\n]+)',
          r'\1\n\tif menu { C.nox_set_in_game(0) } else { C.nox_set_in_game(1) }',
          vtxt,
          count=1,
      )
      open(p, "w").write(vtxt)

inp_go = "client/input/input.go"
mouse_go = "client/input/mouse.go"
if os.path.isfile(inp_go) and os.path.isfile(mouse_go):
  mtxt = open(mouse_go).read()
  kb_all = ""
  for kf in glob.glob("**/*.go", recursive=True):
    if "/keybind/" in kf.replace("\\", "/"):
      kb_all += "\n" + open(kf).read()

  kr = re.search(r"\b(Key\w*Mouse\w*Right\w*|Key\w*Right\w*Mouse\w*)\b", kb_all)
  kl = re.search(r"\b(Key\w*Mouse\w*Left\w*|Key\w*Left\w*Mouse\w*)\b", kb_all)
  ev_dn = re.search(r"\b(Event\w*Down\w*|Event\w*Press\w*|Press|Down)\s*(?:Event)?\s*=", kb_all)
  ev_up = re.search(r"\b(Event\w*Up\w*|Event\w*Release\w*|Release|Up)\s*(?:Event)?\s*=", kb_all)
  assert kr and kl, "Could not find Mouse keybind constants"
  k_right = "keybind." + kr.group(1)
  k_left = "keybind." + kl.group(1)
  e_down = "keybind." + ev_dn.group(1) if ev_dn else "keybind.Event(1)"
  e_up = "keybind." + ev_up.group(1) if ev_up else "keybind.Event(0)"

  # Also inspect how MoveForward is triggered in client/input!
  for fn in sorted(os.listdir("client/input")):
    if fn.endswith(".go"):
      ftxt = open(os.path.join("client/input", fn)).read()
      if "MoveForward" in ftxt or "MouseAction" in ftxt:
        print("=== FOUND IN", fn, "===")
        for ln in ftxt.splitlines():
          if any(w in ln for w in ("MoveForward", "MouseAction", "MouseRight", "Action", "nox_client_mouse")):
            print("  ", ln)

  m_r = re.search(r"\b(\w*Right\w*)\s*MouseButton\b", mtxt)
  m_l = re.search(r"\b(\w*Left\w*)\s*MouseButton\b", mtxt)
  m_dn = re.search(r"\b(\w*Down\w*)\s*MouseState\b", mtxt)
  m_up = re.search(r"\b(\w*Up\w*)\s*MouseState\b", mtxt)
  m_st = re.search(r"type noxMouseStateInt struct\s*\{([^}]+)\}", mtxt)
  btn_r = m_r.group(1) if m_r else "MouseButton(2)"
  btn_l = m_l.group(1) if m_l else "MouseButton(1)"
  st_dn = m_dn.group(1) if m_dn else "MouseState(1)"
  st_up = m_up.group(1) if m_up else "MouseState(2)"
  st_fields = m_st.group(1).strip().splitlines() if m_st else []
  lit_parts = []
  for fl in st_fields:
    parts = fl.strip().split()
    if len(parts) >= 2:
      fname, ftype = parts[0], parts[1]
      if "MouseButton" in ftype:
        lit_parts.append(f"{fname}: mb")
      elif "MouseStateCode" in ftype:
        lit_parts.append(f"{fname}: ToMouseState(mb, mst)")
      elif "MouseState" in ftype:
        lit_parts.append(f"{fname}: mst")
      elif "Point" in ftype:
        lit_parts.append(f"{fname}: pos")
  struct_lit = "noxMouseStateInt{" + ", ".join(lit_parts) + "}"

  itxt = open(inp_go).read()
  if "nox_get_direct_state" not in itxt:
    c_bridge = '''/*
extern void nox_get_direct_state(int *active, int *x, int *y, int *rmb, int *lmb);
*/
import "C"
'''
    itxt = itxt.replace("package input\n", "package input\n\n" + c_bridge, 1)
    kb_imp = re.search(r'"[^"]+/keybind"', mtxt)
    if kb_imp and kb_imp.group(0) not in itxt:
      itxt = itxt.replace("import (\n", "import (\n\t" + kb_imp.group(0) + "\n", 1)

    itxt = re.sub(
        r"(func \(h \*Handler\) GetMousePos\(\) image\.Point \{)",
        r"\1\n\tvar act, tx, ty, rmb, lmb C.int\n\tC.nox_get_direct_state(&act, &tx, &ty, &rmb, &lmb)\n\tif act != 0 || lmb != 0 {\n\t\treturn image.Point{X: int(tx), Y: int(ty)}\n\t}",
        itxt,
        count=1,
    )
    itxt = re.sub(
        r"(func \(h \*Handler\) IsMousePressed\(btn seat\.MouseButton\) bool \{)",
        r"\1\n\tvar act, tx, ty, rmb, lmb C.int\n\tC.nox_get_direct_state(&act, &tx, &ty, &rmb, &lmb)\n\tif rmb != 0 && btn == seat.MouseButtonRight {\n\t\treturn true\n\t}\n\tif lmb != 0 && btn == seat.MouseButtonLeft {\n\t\treturn true\n\t}",
        itxt,
        count=1,
    )
    itxt = itxt.replace(
        "if h.m.nox_client_readMouseBuffer_4306A0(h.nox_input_seq, true) {",
        "if !h.noxPrevRmb && !h.noxPrevLmb && h.m.nox_client_readMouseBuffer_4306A0(h.nox_input_seq, true) {",
        1,
    )
    # Trigger MoveForward / Action every tick while held + on transition!
    tick_hook = f'''
	var dAct, dTx, dTy, dRmb, dLmb C.int
	C.nox_get_direct_state(&dAct, &dTx, &dTy, &dRmb, &dLmb)
	if dAct != 0 || dRmb != 0 || dLmb != 0 {{
		pos := image.Point{{X: int(dTx), Y: int(dTy)}}
		h.ChangeMousePos(pos, true)
		if dRmb != 0 {{
			mb := {btn_r}
			mst := {st_dn}
			_ = mst
			ev := {struct_lit}
			h.m.nox_client_mouseBtnStateApply(h.CurrentSeq(), &ev, pos, mb)
			h.m.MouseAction({k_right}, {e_down})
		}}
		if dLmb != 0 {{
			mb := {btn_l}
			mst := {st_dn}
			_ = mst
			ev := {struct_lit}
			h.m.nox_client_mouseBtnStateApply(h.CurrentSeq(), &ev, pos, mb)
			h.m.MouseAction({k_left}, {e_down})
		}}
	}}
	if (dRmb != 0) != h.noxPrevRmb {{
		h.noxPrevRmb = (dRmb != 0)
		if !h.noxPrevRmb {{
			mb := {btn_r}
			mst := {st_up}
			_ = mst
			pos := image.Point{{X: int(dTx), Y: int(dTy)}}
			stEv := {struct_lit}
			h.m.nox_client_mouseBtnStateApply(h.CurrentSeq(), &stEv, pos, mb)
			h.m.MouseAction({k_right}, {e_up})
		}}
	}}
	if (dLmb != 0) != h.noxPrevLmb {{
		h.noxPrevLmb = (dLmb != 0)
		if !h.noxPrevLmb {{
			mb := {btn_l}
			mst := {st_up}
			_ = mst
			pos := image.Point{{X: int(dTx), Y: int(dTy)}}
			stEv := {struct_lit}
			h.m.nox_client_mouseBtnStateApply(h.CurrentSeq(), &stEv, pos, mb)
			h.m.MouseAction({k_left}, {e_up})
		}}
	}}
'''
    itxt = itxt.replace("type Handler struct {", "type Handler struct {\n\tnoxPrevRmb bool\n\tnoxPrevLmb bool", 1)
    itxt = re.sub(
        r"(func \(h \*Handler\) Tick\(\) \{)",
        r"\1" + tick_hook,
        itxt,
        count=1,
    )
    itxt = itxt.replace('"unfocused"', '"focused_forced"')
    itxt = re.sub(r"(\w+\.focused\s*=\s*)false", r"\1true", itxt)
    open(inp_go, "w").write(itxt)
for p in glob.glob("vendor/**/sdl/events.go", recursive=True):
  et = open(p).read()
  if "func PeepEvents(" in et and "noxPollInjected" not in et:
    c_imp = '''/*
extern int nox_pop_injected_event(int *etype, int *x, int *y, int *btn, int *down, int *scan, int *sym);
*/
import "C"'''
    hook_fn = '''
func noxPollInjected() Event {
	var etype, x, y, btn, down, scan, sym C.int
	for {
		if C.nox_pop_injected_event(&etype, &x, &y, &btn, &down, &scan, &sym) == 0 {
			return nil
		}
		if int(etype) == 3 {
			t := KEYUP
			st := ButtonState(RELEASED)
			if down != 0 {
				t = KEYDOWN
				st = ButtonState(PRESSED)
			}
			return &KeyboardEvent{
				Type:      t,
				Timestamp: GetTicks(),
				WindowID:  1,
				State:     st,
				Keysym: Keysym{
					Scancode: Scancode(scan),
					Sym:      Keycode(sym),
				},
			}
		}
	}
}

func noxFillInjected(events []Event, action EventAction) (int, bool) {
	if action != GETEVENT || len(events) == 0 {
		return 0, false
	}
	n := 0
	for n < len(events) {
		ev := noxPollInjected()
		if ev == nil {
			break
		}
		events[n] = ev
		n++
	}
	return n, n > 0
}
'''
    et = et.replace('import "C"', c_imp, 1)
    et = et.replace("func PeepEvents(", hook_fn + "\nfunc PeepEvents(", 1)
    et = re.sub(
        r"(func PeepEvents\s*\([^)]*\)\s*\([^)]*\)\s*\{)",
        r"\1\n\tif n, ok := noxFillInjected(events, action); ok { return n, nil }",
        et,
        count=1,
    )
    open(p, "w").write(et)

cflags = "#cgo CFLAGS: -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=softfp -mno-unaligned-access -fno-builtin-memcpy -fno-vectorize -fno-slp-vectorize -O0 "
for p in glob.glob("**/*.go", recursive=True):
  if os.path.isfile(p):
    txt = open(p).read()
    if "#cgo CFLAGS:" in txt:
      open(p, "w").write(txt.replace("#cgo CFLAGS:", cflags))

if os.path.isfile("legacy/wall.go"):
  ws = open("legacy/wall.go").read()
  idx = ws.find("nox_xxx_mapWallGetHpByTile_410E20")
  if idx != -1:
    bopen = ws.find("{", idx)
    depth, j = 1, bopen + 1
    while j < len(ws) and depth > 0:
      if ws[j] == "{": depth += 1
      elif ws[j] == "}": depth -= 1
      j += 1
    ws = ws[:bopen + 1] + "\n\treturn 100\n" + ws[j - 1:]
    open("legacy/wall.go", "w").write(ws)

if os.path.isfile("maps.go"):
  ms = open("maps.go").read()
  if '"unsafe"' not in ms:
    ms = ms.replace("import (", 'import (\n\t"unsafe"', 1)
  go_wallmap = """func(cf *cryptfile.CryptFile, _ unsafe.Pointer) (err error) {
		defer func() {
			if recover() != nil {
				_ = cf.WriteU8(0xff)
				err = nil
			}
		}()
		var hdr [12]byte
		if _, err := cf.Read(hdr[:]); err != nil {
			_ = cf.WriteU8(0xff)
			return nil
		}
		var b [1]byte
		for {
			if _, err := cf.Read(b[:]); err != nil {
				return err
			}
			if b[0] == 0xff {
				break
			}
			var rec [4]byte
			if _, err := cf.Read(rec[:]); err != nil {
				return err
			}
		}
		return nil
	}"""
  ms2 = ms.replace("legacy.Nox_server_mapRWWallMap_429B20", go_wallmap)
  assert ms2 != ms, "Failed to replace Nox_server_mapRWWallMap_429B20 in maps.go"
  open("maps.go", "w").write(ms2)

packed_hdr = """#ifndef _NOX_PACKED_TYPES
#define _NOX_PACKED_TYPES
#include <stdint.h>
typedef struct __attribute__((packed)) { uint64_t v; } _u64;
typedef struct __attribute__((packed)) { double v; } _f64;
typedef struct __attribute__((packed)) { float v; } _f32;
typedef struct __attribute__((packed)) { uint32_t v; } _u32;
typedef struct __attribute__((packed)) { int32_t v; } _s32;
typedef struct __attribute__((packed)) { uint16_t v; } _u16;
typedef struct __attribute__((packed)) { int16_t v; } _s16;
#endif
"""
type_map = {
  "uint64_t": "_u64", "int64_t": "_u64", "unsigned long long": "_u64", "long long": "_u64",
  "double": "_f64", "float": "_f32",
  "uint32_t": "_u32", "unsigned int": "_u32", "unsigned long": "_u32",
  "int32_t": "_s32", "int": "_s32", "long": "_s32",
  "uint16_t": "_u16", "unsigned short": "_u16",
  "int16_t": "_s16", "short": "_s16",
}
pat = re.compile(r"\*\(\s*(uint64_t|int64_t|unsigned long long|long long|double|float|uint32_t|unsigned int|unsigned long|int32_t|int|long|uint16_t|unsigned short|int16_t|short)\s*\*\s*\)\s*\(")

mem_map = {
  "getMemU64Ptr": "_u64", "getMemI64Ptr": "_u64",
  "getMemDoublePtr": "_f64", "getMemFloatPtr": "_f32",
  "getMemU32Ptr": "_u32", "getMemI32Ptr": "_s32",
  "getMemU16Ptr": "_u16", "getMemI16Ptr": "_s16",
}
mem_pat = re.compile(r"\*\s*(getMem(?:U64|I64|Double|Float|U32|I32|U16|I16)Ptr)\s*\(")

def fix_casts(code):
  out, i, n = [], 0, len(code)
  while i < n:
    m = pat.search(code, i)
    if not m:
      out.append(code[i:])
      break
    out.append(code[i:m.start()])
    tname = type_map[m.group(1)]
    j, depth = m.end(), 1
    while j < n and depth > 0:
      if code[j] == '(': depth += 1
      elif code[j] == ')': depth -= 1
      j += 1
    inner = fix_casts(code[m.end():j-1])
    out.append(f"((({tname}*)({inner}))->v)")
    i = j
  return "".join(out)

def fix_mem_ptrs(code):
  out, i, n = [], 0, len(code)
  while i < n:
    m = mem_pat.search(code, i)
    if not m:
      out.append(code[i:])
      break
    out.append(code[i:m.start()])
    fn = m.group(1)
    tname = mem_map[fn]
    j, depth = m.end(), 1
    while j < n and depth > 0:
      if code[j] == '(': depth += 1
      elif code[j] == ')': depth -= 1
      j += 1
    inner = fix_mem_ptrs(code[m.end():j-1])
    out.append(f"((({tname}*)({fn}({inner})))->v)")
    i = j
  return "".join(out)

for p in glob.glob("legacy/*.c"):
  s = open(p).read()
  s2 = fix_mem_ptrs(fix_casts(s))
  if s2 != s:
    open(p, "w").write(packed_hdr + s2)
EOF
python3 patch.py

mkdir -p cmd/android_nox
cat << 'EOF' > cmd/android_nox/crash.h
#define _GNU_SOURCE
#include <signal.h>
#include <stdio.h>
#include <unistd.h>
#include <dlfcn.h>
#include <ucontext.h>
static void _nox_siginfo(int sig, siginfo_t *info, void *uctx) {
  Dl_info dli;
  void *addr = info ? info->si_addr : 0;
  ucontext_t *uc = (ucontext_t *)uctx;
  void *pc = uc ? (void *)uc->uc_mcontext.arm_pc : 0;
  dprintf(2, "\n=== NATIVE CRASH SIGNAL %d at addr=%p pc=%p code=%d ===\n", sig, addr, pc, info ? info->si_code : 0);
  if (pc && dladdr(pc, &dli) && dli.dli_sname) {
    dprintf(2, "PC SYMBOL: %s + 0x%x\n", dli.dli_sname, (unsigned)((char*)pc - (char*)dli.dli_saddr));
  }
  _exit(128 + sig);
}
static void _nox_install_sig(void) {
  struct sigaction sa;
  sa.sa_sigaction = _nox_siginfo;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = SA_SIGINFO;
  sigaction(SIGSEGV, &sa, NULL);
  sigaction(SIGABRT, &sa, NULL);
  sigaction(SIGBUS, &sa, NULL);
}
EOF
mkdir -p cmd/android_nox
MOD=$(awk '/^module /{print $2; exit}' go.mod)
cat << EOF > cmd/android_nox/main.go
package main
/*
#include <stdlib.h>
#include "crash.h"
*/
import "C"
import (
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"runtime/debug"
	"strings"
	"syscall"
	"unsafe"
	opennox "${MOD}"
)
//export SDL_main
func SDL_main(argc C.int, argv **C.char) C.int {
	dir := "/storage/emulated/0/Download/noxrpg"
	_ = os.Chdir(dir)
	var paths []string
	_ = filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if err == nil && p != dir {
			paths = append(paths, p)
		}
		return nil
	})
	for i := len(paths) - 1; i >= 0; i-- {
		p := paths[i]
		b := filepath.Base(p)
		lo := strings.ToLower(b)
		if b != lo {
			_ = os.Rename(p, filepath.Join(filepath.Dir(p), lo))
		}
	}
	_ = os.Remove(filepath.Join(dir, "alsoft.conf"))
	_ = os.WriteFile(filepath.Join(dir, "nox.cfg"), []byte("FX_VOLUME = 100\r\nDIALOG_VOLUME = 100\r\nMUSIC_VOLUME = 100\r\n"), 0644)
	_ = os.Setenv("NOX_DATA", dir)
	_ = os.Setenv("NOX_DATA_DIR", dir)
	_ = os.Setenv("HOME", dir)
	_ = os.Setenv("XDG_CONFIG_HOME", dir)
	_ = os.Setenv("ALSOFT_DRIVERS", "sdl2")
	_ = os.Setenv("GODEBUG", "asyncpreemptoff=1,cgocheck=0")
	_ = os.Setenv("GOMEMLIMIT", "180MiB")
	debug.SetGCPercent(20)
	debug.SetTraceback("all")
	if f, err := os.Create(dir + "/engine_log.txt"); err == nil {
		syscall.Dup2(int(f.Fd()), 1)
		syscall.Dup2(int(f.Fd()), 2)
		os.Stdout = f
		os.Stderr = f
	}
	C._nox_install_sig()
	args := make([]string, int(argc))
	ptr := (*[1 << 16]*C.char)(unsafe.Pointer(argv))[:argc:argc]
	for i, s := range ptr {
		args[i] = C.GoString(s)
	}
	fmt.Println("BOOT ARGS:", args)
	os.Args = args
	if err := opennox.RunArgs(args); err != nil {
		fmt.Println("ERR:", err)
		return 1
	}
	return 0
}
func main() {}
EOF

cat << 'EOF' > cmd/android_nox/android_jni_bridge.go
package main

/*
#include <jni.h>
#include <SDL.h>
#include <pthread.h>

typedef struct {
    int etype;
    int x, y, btn, down, scan, sym;
} NoxInEv;

#define MAX_Q 128
static NoxInEv g_q[MAX_Q];
static int g_qh = 0, g_qt = 0;
static pthread_mutex_t g_qlock = PTHREAD_MUTEX_INITIALIZER;

static volatile int g_dir_act = 0;
static volatile int g_dir_x = 666;
static volatile int g_dir_y = 290;
static volatile int g_dir_rmb = 0;
static volatile int g_dir_lmb = 0;
static volatile int g_in_game = 0;

void nox_set_in_game(int in_game) { g_in_game = in_game; }

JNIEXPORT jint JNICALL
Java_com_opennox_android_TouchOverlayView_nativeIsInGame(JNIEnv* env, jclass cls) {
    return g_in_game;
}

void nox_get_direct_state(int *active, int *x, int *y, int *rmb, int *lmb) {
    *active = g_dir_act;
    *x = g_dir_x;
    *y = g_dir_y;
    *rmb = g_dir_rmb;
    *lmb = g_dir_lmb;
}

static void q_push(int etype, int x, int y, int btn, int down, int scan, int sym) {
    pthread_mutex_lock(&g_qlock);
    int nxt = (g_qt + 1) % MAX_Q;
    if (nxt != g_qh) {
        g_q[g_qt].etype = etype;
        g_q[g_qt].x = x;
        g_q[g_qt].y = y;
        g_q[g_qt].btn = btn;
        g_q[g_qt].down = down;
        g_q[g_qt].scan = scan;
        g_q[g_qt].sym = sym;
        g_qt = nxt;
    }
    pthread_mutex_unlock(&g_qlock);
}

int nox_pop_injected_event(int *etype, int *x, int *y, int *btn, int *down, int *scan, int *sym) {
    pthread_mutex_lock(&g_qlock);
    if (g_qh == g_qt) {
        pthread_mutex_unlock(&g_qlock);
        return 0;
    }
    *etype = g_q[g_qh].etype;
    *x = g_q[g_qh].x;
    *y = g_q[g_qh].y;
    *btn = g_q[g_qh].btn;
    *down = g_q[g_qh].down;
    *scan = g_q[g_qh].scan;
    *sym = g_q[g_qh].sym;
    g_qh = (g_qh + 1) % MAX_Q;
    pthread_mutex_unlock(&g_qlock);
    return 1;
}

static void get_target_xy(float nx, float ny, int *ox, int *oy) {
    SDL_Window* w = SDL_GL_GetCurrentWindow();
    if (!w) w = SDL_GetMouseFocus();
    int ww = 1333, wh = 600;
    if (w) {
        int dw = 0, dh = 0;
        SDL_GL_GetDrawableSize(w, &dw, &dh);
        if (dw > 0 && dh > 0) {
            wh = 600;
            ww = (dw * 600) / dh;
        } else {
            SDL_GetWindowSize(w, &ww, &wh);
        }
    }
    int tx = (int)(ww * 0.50f + nx * (ww * 0.34f));
    int ty = (int)(wh * 0.48f + ny * (wh * 0.38f));
    if (tx < 2) tx = 2;
    if (tx > ww - 2) tx = ww - 2;
    if (ty < 2) ty = 2;
    if (ty > wh - 2) ty = wh - 2;
    *ox = tx;
    *oy = ty;
    if (w) SDL_WarpMouseInWindow(w, tx, ty);
}

JNIEXPORT void JNICALL
Java_com_opennox_android_TouchOverlayView_nativeAnalog(JNIEnv* env, jclass cls, jfloat nx, jfloat ny, jint moveHold) {
    int tx = 666, ty = 290;
    get_target_xy(nx, ny, &tx, &ty);
    g_dir_x = tx;
    g_dir_y = ty;
    g_dir_act = (nx != 0.0f || ny != 0.0f || moveHold != 0) ? 1 : 0;
    g_dir_rmb = moveHold ? 1 : 0;
}

JNIEXPORT void JNICALL
Java_com_opennox_android_TouchOverlayView_nativeMouseBtn(JNIEnv* env, jclass cls, jint btn, jint down, jfloat nx, jfloat ny) {
    int tx = 666, ty = 290;
    get_target_xy(nx, ny, &tx, &ty);
    g_dir_x = tx;
    g_dir_y = ty;
    if (btn == 1) g_dir_lmb = down ? 1 : 0;
    else if (btn == 3) g_dir_rmb = down ? 1 : 0;
}

JNIEXPORT void JNICALL
Java_com_opennox_android_TouchOverlayView_nativeKey(JNIEnv* env, jclass cls, jint scancode, jint keycode, jint down) {
    q_push(3, 0, 0, 0, down, scancode, keycode);
}
*/
import "C"
EOF

export PKG_CONFIG_PATH="${ROOT}/native-deps/pkgconfig"
export CGO_CFLAGS_ALLOW=".*"
export CGO_LDFLAGS_ALLOW=".*"
export CGO_ENABLED=1 GOOS=android GOARCH=arm GOARM=7
export CC="$TC/armv7a-linux-androideabi24-clang"
export CXX="$TC/armv7a-linux-androideabi24-clang++"
export CGO_CFLAGS="-I${ROOT}/native-deps/include -I${ROOT}/SDL2/include -I${ROOT}/openal-soft/include -I${ROOT}/openal-soft/include/AL -std=gnu11 -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=softfp -mno-unaligned-access -fno-builtin-memcpy -fno-vectorize -fno-slp-vectorize -O0 -D_FORTIFY_SOURCE=0 -Wno-everything"
export CGO_LDFLAGS="-L${ROOT}/app/src/main/jniLibs/armeabi-v7a -lSDL2 -lopenal -llog -landroid -lGLESv3 -lGLESv2 -lEGL -lOpenSLES"
go build -mod=vendor -buildmode=c-shared -o "${ROOT}/app/src/main/jniLibs/armeabi-v7a/libopennox.so" ./cmd/android_nox

