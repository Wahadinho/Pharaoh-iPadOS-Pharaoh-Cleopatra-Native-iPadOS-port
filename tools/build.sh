#!/bin/sh
# For work on the port: build the game from original/game to work/port/pharaoh (build.sh), then start it up to WinMain in the small test host. Play it with port/play.sh.
cd "$(dirname "$0")/.." || exit 1; DEV=1 ./build.sh && mkdir -p work/host && tools/host/build.sh && tools/host/run.sh
