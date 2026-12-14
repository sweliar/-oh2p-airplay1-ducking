#!/bin/sh
export LD_LIBRARY_PATH=/data/airplay/lib

get_ip() {
  ip -4 addr show dev wlan0 2>/dev/null | awk '/inet / {split($2,a,"/"); print a[1]; exit}'
}

get_mdns_pids() {
  ps -w | grep '[u]sr/bin/mdnsd' | awk '{print $1}' | sort -n | tr '\n' ' '
}

LAST_IP="$(get_ip)"
LAST_MDNS="$(get_mdns_pids)"

while true; do
  CUR_IP="$(get_ip)"
  CUR_MDNS="$(get_mdns_pids)"
  MDNS_CNT="$(echo "$CUR_MDNS" | wc -w)"
  NEED_RESTART_AP=0

  # 1. mdnsd 缺失、或 /var/run/mdnsd 套接字丢失时，重建干净的单实例 mdnsd
  if [ "$MDNS_CNT" -eq 0 ] || [ ! -S /var/run/mdnsd ]; then
    killall -9 mdnsd 2>/dev/null || true
    rm -f /var/run/mdnsd /var/run/mdnsd.pid
    /usr/bin/mdnsd </dev/null >/dev/null 2>&1 &
    sleep 1
    CUR_MDNS="$(get_mdns_pids)"
    NEED_RESTART_AP=1
  elif [ "$MDNS_CNT" -gt 1 ]; then
    # 用 kill -9 清掉旧的重复 mdnsd，防止它退出时把 /var/run/mdnsd 删掉
    OLD_PIDS="$(ps -w | grep '[u]sr/bin/mdnsd' | awk '{print $1}' | sort -n | sed '$d')"
    [ -n "$OLD_PIDS" ] && kill -9 $OLD_PIDS 2>/dev/null || true
    sleep 1
    CUR_MDNS="$(get_mdns_pids)"
    NEED_RESTART_AP=1
  elif [ "$CUR_MDNS" != "$LAST_MDNS" ]; then
    NEED_RESTART_AP=1
  fi

  # 2. Wi-Fi 重连导致 IP 变动时重新注册广播
  if [ -n "$CUR_IP" ] && [ "$CUR_IP" != "$LAST_IP" ]; then
    NEED_RESTART_AP=1
  fi

  LAST_IP="$CUR_IP"
  LAST_MDNS="$CUR_MDNS"

  # 3. 看护 nqptp
  if ! ps -w | grep -q '[/]data/airplay/bin/nqptp'; then
    start-stop-daemon -S -b -m -p /tmp/nqptp.pid -x /data/airplay/bin/start-nqptp.sh
    sleep 2
    NEED_RESTART_AP=1
  fi

  # 4. 必要时重启或拉起 shairport-sync
  if [ "$NEED_RESTART_AP" -eq 1 ]; then
    kill $(ps -w | grep '[/]data/airplay/bin/shairport-sync' | awk '{print $1}') 2>/dev/null || true
    sleep 1
  fi

  if ! ps -w | grep -q '[/]data/airplay/bin/shairport-sync'; then
    start-stop-daemon -S -b -m -p /tmp/shairport2.pid -x /data/airplay/bin/start-shairport.sh
  fi

  sleep 20
done
