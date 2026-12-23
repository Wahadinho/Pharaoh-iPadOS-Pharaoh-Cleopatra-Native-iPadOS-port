#!/bin/zsh
# Build the Mac game from original/game: translate the game (lift.sh) and its helper libraries, then link them with port/ to work/port/pharaoh. Play it with port/play.sh.
set -e; cd "$(dirname $0)/.."; tools/lift.sh
lib() { work/venv/bin/python tools/lift_dll.py original/game/$1 $2 $3 > work/lift/$2.log 2>&1 || { echo "$2: not translated, see work/lift/$2.log"; return 1; }; }
mkdir -p work/lift/dll; pids=()
lib mss32.dll mss32 21100000 & pids+=($!); lib MP3DEC.ASI mp3dec 22000000 & pids+=($!); lib BINKW32.DLL binkw32 30000000 & pids+=($!); lib SMACKW32.DLL smackw32 31000000 & pids+=($!)
for p in $pids; do wait $p; done
for d in mss32 mp3dec binkw32 smackw32; do port/lift_cc.sh work/lift/dll/$d work/lift/dll/$d/obj; done
make -s -f port/Makefile -j$(sysctl -n hw.ncpu); ls -l work/port/pharaoh
