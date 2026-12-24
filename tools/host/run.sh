#!/bin/sh
# Run the host with a time limit, so a loop in translated code cannot hang the caller. V=1 lists every Windows call.
cd "$(dirname "$0")/../.."; perl -e 'alarm shift; exec @ARGV' ${T:-20} work/host/boot original/game/Pharaoh.exe
