#!/bin/sh
export LD_LIBRARY_PATH=/data/airplay/lib
exec /data/airplay/bin/nqptp >/tmp/nqptp.log 2>&1
