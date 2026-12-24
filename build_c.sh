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

packed_hdr = """#include <stdint.h>
typedef struct __attribute__((packed)) { uint64_t v; } _u64;
typedef struct __attribute__((packed)) { double v; } _f64;
typedef struct __attribute__((packed)) { float v; } _f32;
typedef struct __attribute__((packed)) { uint32_t v; } _u32;
typedef struct __attribute__((packed)) { int32_t v; } _s32;
typedef struct __attribute__((packed)) { uint16_t v; } _u16;
typedef struct __attribute__((packed)) { int16_t v; } _s16;
"""
type_map = {
  "uint64_t": "_u64", "int64_t": "_u64", "double": "_f64", "float": "_f32",
  "uint32_t": "_u32", "int32_t": "_s32", "uint16_t": "_u16", "int16_t": "_s16",
}
pat = re.compile(r"\*\(\s*(uint64_t|int64_t|double|float|uint32_t|int32_t|uint16_t|int16_t)\s*\*\s*\)\s*\(")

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

for p in glob.glob("legacy/*.c"):
  s = open(p).read()
  s2 = fix_casts(s)
  if s2 != s:
    open(p, "w").write(packed_hdr + s2)

go_pat = re.compile(r"\*\(\*(uint32|int32|uint16|int16|uint64|int64|float32|float64)\)\(")
def fix_go_any(code):
  out, i, n = [], 0, len(code)
  while i < n:
    m = go_pat.search(code, i)
    if not m:
      out.append(code[i:])
      break
    out.append(code[i:m.start()])
    gtype = m.group(1)
    j, depth = m.end(), 1
    while j < n and depth > 0:
      if code[j] == '(': depth += 1
      elif code[j] == ')': depth -= 1
      j += 1
    inner = fix_go_any(code[m.end():j-1])
    rest = code[j:]
    am = re.match(r"^\s*(?<![=!<>])=(?!=)\s*([^\n{;]+)", rest)
    if am:
      rhs = fix_go_any(am.group(1))
      out.append(f"_noxSet_{gtype}(unsafe.Pointer({inner}), {rhs})")
      i = j + am.end()
    else:
      out.append(f"_noxGet_{gtype}(unsafe.Pointer({inner}))")
      i = j
  return "".join(out)

helpers = """
func _noxGet_uint32(p unsafe.Pointer) uint32 { b := (*[4]byte)(p); return uint32(b[0])|uint32(b[1])<<8|uint32(b[2])<<16|uint32(b[3])<<24 }
func _noxSet_uint32(p unsafe.Pointer, v uint32) { b := (*[4]byte)(p); b[0]=byte(v); b[1]=byte(v>>8); b[2]=byte(v>>16); b[3]=byte(v>>24) }
func _noxGet_int32(p unsafe.Pointer) int32 { return int32(_noxGet_uint32(p)) }
func _noxSet_int32(p unsafe.Pointer, v int32) { _noxSet_uint32(p, uint32(v)) }
func _noxGet_uint16(p unsafe.Pointer) uint16 { b := (*[2]byte)(p); return uint16(b[0])|uint16(b[1])<<8 }
func _noxSet_uint16(p unsafe.Pointer, v uint16) { b := (*[2]byte)(p); b[0]=byte(v); b[1]=byte(v>>8) }
func _noxGet_int16(p unsafe.Pointer) int16 { return int16(_noxGet_uint16(p)) }
func _noxSet_int16(p unsafe.Pointer, v int16) { _noxSet_uint16(p, uint16(v)) }
func _noxGet_uint64(p unsafe.Pointer) uint64 { b := (*[8]byte)(p); return uint64(_noxGet_uint32(unsafe.Pointer(&b[0])))|uint64(_noxGet_uint32(unsafe.Pointer(&b[4])))<<32 }
func _noxSet_uint64(p unsafe.Pointer, v uint64) { b := (*[8]byte)(p); _noxSet_uint32(unsafe.Pointer(&b[0]), uint32(v)); _noxSet_uint32(unsafe.Pointer(&b[4]), uint32(v>>32)) }
func _noxGet_int64(p unsafe.Pointer) int64 { return int64(_noxGet_uint64(p)) }
func _noxSet_int64(p unsafe.Pointer, v int64) { _noxSet_uint64(p, uint64(v)) }
func _noxGet_float32(p unsafe.Pointer) float32 { v := _noxGet_uint32(p); return *(*float32)(unsafe.Pointer(&v)) }
func _noxSet_float32(p unsafe.Pointer, v float32) { _noxSet_uint32(p, *(*uint32)(unsafe.Pointer(&v))) }
func _noxGet_float64(p unsafe.Pointer) float64 { v := _noxGet_uint64(p); return *(*float64)(unsafe.Pointer(&v)) }
func _noxSet_float64(p unsafe.Pointer, v float64) { _noxSet_uint64(p, *(*uint64)(unsafe.Pointer(&v))) }
"""

patched_pkgs = set()
for p in sorted(glob.glob("**/*.go", recursive=True)):
  if p.startswith("vendor/") or not os.path.isfile(p):
    continue
  s = open(p).read()
  if "nox_xxx_plrReadVals_4EEDC0" in s or p.startswith("legacy/cnxz/"):
    print("PATCHING GO FILE:", p)
    s2 = fix_go_any(s)
    if s2 != s:
      pkg_dir = os.path.dirname(p) or "."
      if pkg_dir not in patched_pkgs:
        patched_pkgs.add(pkg_dir)
        pkg_name = re.search(r"^package\s+(\w+)", s, re.M).group(1)
        open(os.path.join(pkg_dir, "nox_align_fix.go"), "w").write(f'package {pkg_name}\nimport "unsafe"\n{helpers}')
      open(p, "w").write(s2)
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
	"os"
	"path/filepath"
	"runtime/debug"
	"syscall"
	"unsafe"
	opennox "${MOD}"
)
//export SDL_main
func SDL_main(argc C.int, argv **C.char) C.int {
	dir := "/storage/emulated/0/Download/noxrpg"
	_ = os.Chdir(dir)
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

export PKG_CONFIG_PATH="${ROOT}/native-deps/pkgconfig"
export CGO_CFLAGS_ALLOW=".*"
export CGO_LDFLAGS_ALLOW=".*"
export CGO_ENABLED=1 GOOS=android GOARCH=arm GOARM=7
export CC="$TC/armv7a-linux-androideabi24-clang"
export CXX="$TC/armv7a-linux-androideabi24-clang++"
export CGO_CFLAGS="-I${ROOT}/native-deps/include -I${ROOT}/SDL2/include -I${ROOT}/openal-soft/include -I${ROOT}/openal-soft/include/AL -std=gnu11 -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=softfp -mno-unaligned-access -fno-builtin-memcpy -fno-vectorize -fno-slp-vectorize -O0 -D_FORTIFY_SOURCE=0 -Wno-everything"
export CGO_LDFLAGS="-L${ROOT}/app/src/main/jniLibs/armeabi-v7a -lSDL2 -lopenal -llog -landroid -lGLESv3 -lGLESv2 -lEGL -lOpenSLES"
go build -mod=vendor -buildmode=c-shared \
  -o "${ROOT}/app/src/main/jniLibs/armeabi-v7a/libopennox.so" ./cmd/android_nox

