#!/bin/sh
export LD_LIBRARY_PATH=/data/airplay/lib
while true; do
  if ! ps -w | grep -q '[/]data/airplay/bin/nqptp'; then
    start-stop-daemon -S -b -m -p /tmp/nqptp.pid -x /data/airplay/bin/start-nqptp.sh
    sleep 2
  fi
  if ! ps -w | grep -q '[/]data/airplay/bin/shairport-sync'; then
    start-stop-daemon -S -b -m -p /tmp/shairport2.pid -x /data/airplay/bin/start-shairport.sh
  fi
  sleep 20
done
