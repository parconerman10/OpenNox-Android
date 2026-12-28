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

cflags = "#cgo CFLAGS: -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=softfp -mno-unaligned-access -fno-builtin-memcpy -fno-vectorize -fno-slp-vectorize -O0 "
for p in glob.glob("**/*.go", recursive=True):
  if os.path.isfile(p):
    txt = open(p).read()
    if "#cgo CFLAGS:" in txt:
      open(p, "w").write(txt.replace("#cgo CFLAGS:", cflags))

# Fix nil dereference in legacy/wall.go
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

# Pure-Go WallMap reader/writer in maps.go (writes valid 0xff terminator on Save so Load Game works!)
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
    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        sbR = u * 0.165f; sbX = sbR + u * 0.07f; sbY = h - sbR - u * 0.12f; skX = sbX; skY = sbY;

        float uR = u * 0.055f, uY = u * 0.15f, sx = uR + u * 0.03f, step = uR * 2.25f;
        btns.add(new Btn("swap", "SWAP", sx, uY, uR, Color.argb(175, 80, 120, 160), 25, 118, 0, false));
        btns.add(new Btn("map", "MAP", sx + step, uY, uR, Color.argb(175, 80, 140, 110), 43, 9, 0, false));
        btns.add(new Btn("book", "BOOK", sx + step * 2f, uY, uR, cCol(), 5, 98, 0, true));
        clsBtn = new Btn("cls", "WAR", sx + step * 3f, uY, uR, cCol(), 0, 0, 0, true);
        btns.add(clsBtn);

        float tY = uR + u * 0.04f;
        btns.add(new Btn("inv", "INV", w - uR * 3.6f - u * 0.18f, tY, uR, Color.argb(175, 150, 120, 70), 12, 105, 0, false));
        btns.add(new Btn("set", "SET", w - uR - u * 0.18f, tY, uR, Color.argb(175, 100, 100, 100), 41, 27, 0, false));

        float aR = u * 0.145f, aX = w - aR - u * 0.15f, aY = h - aR - u * 0.06f;
        btns.add(new Btn("atk", "ATK", aX, aY, aR, cCol(), 0, 0, 1, true));

        float sR = u * 0.088f;
        btns.add(new Btn("jmp", "JUMP", aX - aR - sR - u * 0.03f, aY + (aR - sR) * 0.35f, sR, cCol(), 44, 32, 0, true));
        btns.add(new Btn("mov", "MOVE", aX, aY - aR - sR - u * 0.03f, sR, cCol(), 225, 1073742049, 0, true));

        int[] skillScans = {4, 22, 7, 9, 10};
        int[] skillSyms  = {97, 115, 100, 102, 103};
        float spR = u * 0.056f, rR = aR + sR * 2.05f + spR * 1.15f;
        float s5X = aX, s5Y = aY - rR;
        for (int i = 0; i < 5; i++) {
            double a = Math.toRadians(180 - i * 22.5);
            float bx = aX + (float) (Math.cos(a) * rR);
            float by = aY - (float) (Math.sin(a) * rR);
            btns.add(new Btn("s" + i, String.valueOf(i + 1), bx, by, spR, cCol(), skillScans[i], skillSyms[i], 0, true));
            if (i == 4) { s5X = bx; s5Y = by; }
        }
        setBtn = new Btn("ss", "SET: I", s5X, s5Y - spR * 2.25f, spR, cCol(), 0, 0, 0, true);
        btns.add(setBtn);

        float pX = w - spR - u * 0.035f, hY = h * 0.27f;
        btns.add(new Btn("hp", "HP", pX, hY, spR, Color.argb(185, 200, 45, 45), 27, 120, 0, false));
        btns.add(new Btn("mp", "MP", pX, hY + spR * 2.35f, spR, Color.argb(185, 45, 95, 210), 6, 99, 0, false));
        btns.add(new Btn("an", "ANTI", pX, hY + spR * 4.7f, spR, Color.argb(185, 45, 165, 75), 29, 122, 0, false));

        for (Btn b : btns) { b.cx = prefs.getFloat("x_" + b.id, b.cx); b.cy = prefs.getFloat("y_" + b.id, b.cy); }
    }

    @Override
    protected void onDraw(Canvas c) {
        super.onDraw(c);
        if (!hudVis) return;
        cp.setColor(Color.argb(80, 255, 255, 255)); c.drawCircle(sbX, sbY, sbR, cp);
        sp.setColor(edit ? Color.YELLOW : cCol()); c.drawCircle(sbX, sbY, sbR, sp);
        cp.setColor(cCol()); c.drawCircle(skX, skY, sbR * 0.44f, cp);
        sp.setColor(Color.WHITE); c.drawCircle(skX, skY, sbR * 0.44f, sp);
        for (Btn b : btns) {
            cp.setColor(b.prs ? Color.argb(235, 255, 215, 0) : b.col);
            sp.setColor(edit ? Color.YELLOW : Color.argb(200, 255, 255, 255));
            c.drawCircle(b.cx, b.cy, b.r, cp);
            c.drawCircle(b.cx, b.cy, b.r, sp);
            tp.setTextSize(b.lbl.length() > 5 ? b.r * 0.30f : b.r * 0.40f);
            c.drawText(b.lbl, b.cx, b.cy + tp.getTextSize() * 0.35f, tp);
        }
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int a = e.getActionMasked(), ix = e.getActionIndex(), id = e.getPointerId(ix);
        float x = e.getX(ix), y = e.getY(ix);

        if (!hudVis) return false;

        if (edit) {
            if (a == MotionEvent.ACTION_DOWN) { for (Btn b : btns) if (b.hit(x, y)) drag = b; return true; }
            if (a == MotionEvent.ACTION_MOVE && drag != null) { drag.cx = x; drag.cy = y; invalidate(); return true; }
            if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) { drag = null; setEditMode(true); return true; }
            return true;
        }

        if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_POINTER_DOWN) {
            for (Btn b : btns) if (b.hit(x, y)) {
                b.prs = true; ptrs.put(id, b);
                if ("ss".equals(b.id)) {
                    setIdx = (setIdx % 3) + 1;
                    b.lbl = setIdx == 1 ? "SET: I" : (setIdx == 2 ? "SET: II" : "SET: III");
                    if (setIdx == 1) { nativeKey(21, 114, 1); nativeKey(21, 114, 0); }
                    else { nativeKey(26, 119, 1); nativeKey(26, 119, 0); }
                } else if ("cls".equals(b.id)) {
                    clsIdx = (clsIdx + 1) % 3;
                    b.lbl = clsIdx == 0 ? "WAR" : (clsIdx == 1 ? "CON" : "WIZ");
                    int nc = cCol();
                    for (Btn hb : btns) if (hb.cls) hb.col = nc;
                } else {
                    if (b.scan != 0) nativeKey(b.scan, b.sym, 1);
                    if (b.mb != 0) nativeMouseBtn(b.mb, 1, stkNx, stkNy);
                }
                invalidate();
                return true;
            }

            if (!stkAct && x < getWidth() * 0.45f) {
                stkAct = true;
                stkId = id;
                updateStick(x, y);
                removeCallbacks(runLoop);
                post(runLoop);
                invalidate();
                return true;
            }
        }

        if (a == MotionEvent.ACTION_MOVE) {
            boolean handled = false;
            for (int i = 0; i < e.getPointerCount(); i++) {
                int pid = e.getPointerId(i);
                float px = e.getX(i), py = e.getY(i);
                if (stkAct && pid == stkId) {
                    updateStick(px, py);
                    handled = true;
                } else {
                    Btn b = ptrs.get(pid);
                    if (b != null && b.mb != 0) {
                        nativeMouseBtn(b.mb, 1, stkNx, stkNy);
                        handled = true;
                    }
                }
            }
            if (handled) {
                invalidate();
                return true;
            }
        }

        if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP || a == MotionEvent.ACTION_CANCEL) {
            if (stkAct && id == stkId) {
                stkAct = false;
                stkId = -1;
                skX = sbX; skY = sbY;
                stkPwr = 0f;
                removeCallbacks(runLoop);
                nativeAnalog(0f, 0f, 0);
                invalidate();
                return true;
            }
            Btn b = ptrs.remove(id);
            if (b != null) {
                b.prs = false;
                if (b.scan != 0) nativeKey(b.scan, b.sym, 0);
                if (b.mb != 0) nativeMouseBtn(b.mb, 0, stkNx, stkNy);
                invalidate();
                return true;
            }
        }

        return false;
    }

    private void updateStick(float x, float y) {
        float dx = x - sbX, dy = y - sbY;
        float dist = (float) Math.hypot(dx, dy);
        float maxR = sbR > 0 ? sbR : 100f;
        if (dist > maxR) {
            skX = sbX + (dx / dist) * maxR;
            skY = sbY + (dy / dist) * maxR;
        } else {
            skX = x;
            skY = y;
        }
        stkPwr = Math.min(1f, dist / maxR);
        if (dist > 1f) {
            stkNx = dx / dist;
            stkNy = dy / dist;
        }
        nativeAnalog(stkNx * stkPwr, stkNy * stkPwr, stkPwr > 0.16f ? 1 : 0);
    }
}
"""
open(t, "w").write(new_touch)
EOF
