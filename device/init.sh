#!/bin/sh

(
  # 等待 wlan0 获取 IPv4，避免 mdnsd 开机抢跑导致手机连不上
  i=0
  while [ "$i" -lt 60 ]; do
    ip -4 addr show dev wlan0 2>/dev/null | grep -q 'inet ' && break
    ifconfig wlan0 2>/dev/null | grep -q 'inet addr:' && break
    i=$((i + 1))
    sleep 1
  done

  # 后台启动系统自带的 mDNS 服务（OH2P 1.62.2 默认不会自动启动且默认前台运行）
  if ! ps -w | grep -q '[u]sr/bin/mdnsd'; then
    /usr/bin/mdnsd </dev/null >/dev/null 2>&1 &
    sleep 1
  fi

  # 启动 AirPlay 1
  [ -x /data/xiaoai-airplay1/boot.sh ] && /data/xiaoai-airplay1/boot.sh </dev/null >/dev/null 2>&1

  # 后台启动小爱唤醒自动平滑压音量守护进程
  if [ -x /data/xiaoai-airplay1/duck-daemon.sh ] && ! ps -w | grep -q '[d]uck-daemon.sh'; then
    /data/xiaoai-airplay1/duck-daemon.sh </dev/null >/dev/null 2>&1 &
  fi
) &

# 后续要同时运行 open-xiaoai 或其他脚本，直接追加在下面即可（记得末尾加 &）
