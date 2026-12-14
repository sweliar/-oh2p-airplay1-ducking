#!/bin/sh

(
  # 等待 wlan0 获取 IPv4，避免开机抢跑导致 mDNS 广播异常
  i=0
  while [ "$i" -lt 60 ]; do
    ip -4 addr show dev wlan0 2>/dev/null | grep -q 'inet ' && break
    i=$((i + 1))
    sleep 1
  done

  # 停掉旧进程后，统一交由 watchdog.sh 拉起并看护 mdnsd / nqptp / shairport-sync / duck-daemon
  kill $(ps -w | grep -E '[/]data/airplay/bin/(watchdog|shairport-sync|nqptp|duck-daemon)' | awk '{print $1}') 2>/dev/null || true
  sleep 1

  [ -x /data/airplay/bin/watchdog.sh ] && /data/airplay/bin/watchdog.sh </dev/null >/dev/null 2>&1 &
) &

# 后续要同时运行 open-xiaoai 或其他脚本，直接追加在下面即可（记得末尾加 &）
