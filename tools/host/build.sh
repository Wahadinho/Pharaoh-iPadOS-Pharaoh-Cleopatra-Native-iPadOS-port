#!/bin/zsh
# Link the translated game (work/lift/obj2) into the test host, work/host/boot.
set -e; cd "$(dirname $0)/../.."; work/venv/bin/python tools/host/make_imports.py
CF=(-arch arm64 -std=gnu11 -w -O2 -fwrapv -fno-strict-aliasing -DRECOMP_MEM_BASE=0x100000000000ull $(cat port/lift.flags) -Iwork/port/gen -Ithird_party/pcrecomp/runtime/recomp32 -Itools/host -Iwork/host -Iwork/lift/gen2)
# the host stands in for WinMain, so the translated one gets another name
WM=$(grep -l "^void sub_00413ED0(void) {" work/lift/gen2/recomp_0*.c); O=$(basename $WM .c).o
xcrun clang $CF -Dsub_00413ED0=lifted_WinMain -c $WM -o work/host/winmain.o &
xcrun clang $CF -c work/lift/gen2/recomp_dispatch.c -o work/host/dispatch.o &
wait
OBJ=(work/lift/obj2/recomp_0*.o); OBJ=(${OBJ:#work/lift/obj2/$O})
xcrun clang $CF -Wl,-no_compact_unwind -Wl,-stack_size,0x10000000 -o work/host/boot tools/host/guest.c tools/host/boot.c work/host/winmain.o work/host/dispatch.o $OBJ
