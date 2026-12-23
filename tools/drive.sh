#!/bin/sh
# Play the game from the command line, for tests, step by step:
#   tools/drive.sh start [seconds]      start it (behind other windows, silent, with its own saves in work/port/drive), for at most that long (300)
#   tools/drive.sh "click 318 112" ...  give it input (the verbs are in port/screen.m); "wait 2" waits; it ends with a picture in work/port/drive.png
#   tools/drive.sh stop
cd "$(dirname "$0")/.." || exit 1; F=work/port/drive.txt
case $1 in
start) mkdir -p work/port/drive; : > $F; (PORT_USER=${PORT_USER:-work/port/drive} INPUT=@$F BEHIND=1 MUTE=1 T=${2:-300} port/run.sh > work/port/drive.log 2>&1 &); sleep 1.5; exit;;
stop) echo "0 quit ;" >> $F; sleep 1; tail -2 work/port/drive.log; exit;;
esac
rm -f work/port/drive.png
for c; do case $c in wait*) sleep "${c#wait }";; *) echo "0 $c ;" >> $F; sleep 0.4;; esac; done
echo "0 shot work/port/drive.png ;" >> $F; i=0; while [ ! -s work/port/drive.png ] && [ $i -lt 30 ]; do sleep 0.1; i=$((i + 1)); done; [ -s work/port/drive.png ] || { echo "no picture; the log ends:"; tail -25 work/port/drive.log; }
