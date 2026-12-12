#!/bin/sh

DUCKED=0
ORIG_VOL=""
DUCK_VOL=""

get_vol() {
  amixer sget mysoftvol 2>/dev/null | awk '/Front Left:/ {print $3; exit}'
}

msleep() {
  if command -v usleep >/dev/null 2>&1; then
    usleep $(( $1 * 1000 ))
  else
    sleep "0.$(printf '%03d' "$1")" 2>/dev/null || true
  fi
}

fade_vol() {
  from="$1"
  to="$2"
  steps="$3"
  delay_ms="$4"
  i=1
  while [ "$i" -le "$steps" ]; do
    v=$(( from + (to - from) * i / steps ))
    amixer -q sset mysoftvol "$v"
    [ "$i" -lt "$steps" ] && msleep "$delay_ms"
    i=$((i + 1))
  done
}

duck_on() {
  [ "$DUCKED" -eq 1 ] && return
  v="$(get_vol)"
  [ -n "$v" ] || return
  ORIG_VOL="$v"
  # mysoftvol 每 5 格约 1dB，降低 70 格（约 -14dB）作为背景音
  DUCK_VOL=$((ORIG_VOL - 70))
  [ "$DUCK_VOL" -lt 20 ] && DUCK_VOL=20
  [ "$ORIG_VOL" -le 20 ] && DUCK_VOL=0
  # 唤醒时快速柔和压低（4步 × 25ms ≈ 0.1秒）
  fade_vol "$ORIG_VOL" "$DUCK_VOL" 4 25
  DUCKED=1
}

duck_off() {
  [ "$DUCKED" -eq 1 ] || return
  cur="$(get_vol)"
  # 仅在对话期间未手动/语音改过音量时，平滑渐强恢复（10步 × 80ms ≈ 0.8秒）
  if [ "$cur" = "$DUCK_VOL" ] && [ -n "$ORIG_VOL" ]; then
    fade_vol "$DUCK_VOL" "$ORIG_VOL" 10 80
  fi
  # 如果 AirPlay 仍在播放中，小爱说完后自动重新点亮律动氛围灯
  [ -f /tmp/airplay2.active ] && ubus call led show '{"L":14}' >/dev/null 2>&1 || true
  DUCKED=0
}

while true; do
  ubus monitor 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      '<-'*'"method":"player_wakeup"'*'"action":"start"'*)
        duck_on
        ;;
      '<-'*'"method":"event_notify"'*'"src":0,"event":1'*)
        duck_off
        ;;
      '<-'*'"method":"player_wakeup"'*'"action":"stop"'*)
        duck_off
        ;;
    esac
  done
  duck_off
  sleep 2
done
