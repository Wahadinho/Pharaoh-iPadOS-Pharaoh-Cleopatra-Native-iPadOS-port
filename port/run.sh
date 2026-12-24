#!/bin/sh
# Run the game with a time limit: T=seconds port/run.sh [game arguments]. port/main.m and port/screen.m list the variables for tests.
cd "$(dirname "$0")/.." || exit 1; exec perl -e 'alarm shift; exec @ARGV' "${T:-60}" work/port/pharaoh "$@"
