#!/bin/sh
export LD_LIBRARY_PATH=/data/airplay/lib
exec /data/airplay/bin/shairport-sync -c /data/airplay/etc/shairport-sync.conf >/tmp/shairport-airplay2.log 2>&1
