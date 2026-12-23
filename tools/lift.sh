#!/bin/zsh
# From original/game to a program that starts: find the game's functions, translate them, compile them, link the test host.
# SEEDS: functions nothing calls directly. 0x561B4D is the C runtime's unwind helper, which only an exception frame names.
set -e; cd "$(dirname $0)/.."; mkdir -p work/lift work/host
[[ "$(md5 -q original/game/Pharaoh.exe)" == "$(cat tools/Pharaoh.exe.md5)" ]] || { echo "original/game/Pharaoh.exe is not GOG's version 2.1.0.15"; exit 1; }
[[ -x work/venv/bin/python ]] || { python3 -m venv work/venv; work/venv/bin/pip -q install capstone==5.0.9 pefile==2024.8.26 unicorn==2.1.4; }
echo '[5643085]' > work/lift/seeds.json
work/venv/bin/python tools/disasm.py original/game/Pharaoh.exe --seed-functions work/lift/seeds.json -o work/lift/functions.json > work/lift/disasm.log 2>&1; tail -3 work/lift/disasm.log
work/venv/bin/python tools/run_lift.py original/game/Pharaoh.exe work/lift/functions.json work/lift/gen2 > work/lift/lift.log 2>&1; grep entries: work/lift/lift.log
python3 port/wide.py work/lift/gen2
port/lift_cc.sh work/lift/gen2 work/lift/obj2; tools/host/build.sh; tools/host/run.sh
