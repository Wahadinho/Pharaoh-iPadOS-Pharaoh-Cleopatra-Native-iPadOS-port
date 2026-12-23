#!/bin/sh
# Play: no time limit, sound on. The log goes to work/port/play.log.
cd "$(dirname "$0")/.." || exit 1
[ -x work/port/pharaoh ] || { echo "The game isn't built yet. Run tools/build.sh first."; exit 1; }
exec work/port/pharaoh "$@" > work/port/play.log 2>&1
