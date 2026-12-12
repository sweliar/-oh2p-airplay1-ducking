#!/usr/bin/env bash
set -euo pipefail

SPEAKER_IP="${1:-}"
AIRPLAY_NAME="${2:-XIAOMI音箱}"

if [ -z "${SPEAKER_IP}" ]; then
  echo "用法: bash scripts/deploy.sh <音箱局域网IP> [AirPlay显示名称]"
  echo "示例: bash scripts/deploy.sh 192.168.31.100 \"XIAOMI音箱\""
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

SSH_OPTS="-o KexAlgorithms=diffie-hellman-group14-sha1 -o HostKeyAlgorithms=ssh-rsa -o Ciphers=aes128-ctr -o MACs=hmac-sha1"
VER="v1.0.1"
ARCHIVE="oh2p-airplay2-${VER#v}-armhf.tar.gz"
URL="https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2/releases/download/${VER}/${ARCHIVE}"
EXPECTED_SHA256="814281e6bc2d3a8e1c575889f4e550b19e16cc1fd45d14e65a0e808d07480eb7"

echo "==> 1/4 下载并校验预编译 AirPlay 2 包 (${ARCHIVE})..."
if ! curl -fsSL "${URL}" -o "${WORK_DIR}/${ARCHIVE}" 2>/dev/null; then
  if [ -x "/c/Windows/System32/curl.exe" ]; then
    /c/Windows/System32/curl.exe -fsSL --ssl-no-revoke "${URL}" -o "${WORK_DIR}/${ARCHIVE}"
  else
    echo "❌ 下载失败: ${URL}" >&2
    exit 1
  fi
fi

if command -v sha256sum >/dev/null 2>&1; then
  GOT_SHA256="$(sha256sum "${WORK_DIR}/${ARCHIVE}" | awk '{print $1}')"
else
  GOT_SHA256="$(shasum -a 256 "${WORK_DIR}/${ARCHIVE}" | awk '{print $1}')"
fi

if [ "${GOT_SHA256}" != "${EXPECTED_SHA256}" ]; then
  echo "❌ SHA-256 校验失败: ${GOT_SHA256}" >&2
  exit 1
fi
echo "✅ SHA-256 校验通过"

echo "==> 2/4 准备配置文件（显示名称: ${AIRPLAY_NAME}）..."
STAGE_DIR="${WORK_DIR}/stage"
mkdir -p "${STAGE_DIR}"
for f in start-nqptp.sh start-shairport.sh watchdog.sh led-hook.sh duck-daemon.sh; do
  tr -d '\r' < "${REPO_ROOT}/device/${f}" > "${STAGE_DIR}/${f}"
done
sed "s|name = \"[^\"]*\";|name = \"${AIRPLAY_NAME}\";|" "${REPO_ROOT}/config/shairport-sync.conf" | tr -d '\r' > "${STAGE_DIR}/shairport-sync.conf"
tr -d '\r' < "${REPO_ROOT}/device/init.sh" > "${WORK_DIR}/init.sh"

echo "==> 3/4 上传预编译包和脚本到 ${SPEAKER_IP}（如提示输入密码请输入 open-xiaoai）..."
scp -O ${SSH_OPTS} "${WORK_DIR}/${ARCHIVE}" "root@${SPEAKER_IP}:/data/airplay2.tar.gz"

ssh ${SSH_OPTS} "root@${SPEAKER_IP}" '
  kill $(ps -w | grep -E "[a]irplay-daemon.sh|[x]iaoai-airplay1/shairport-sync|[d]uck-daemon.sh|[/]data/airplay/bin/(watchdog|shairport-sync|nqptp)" | awk "{print \$1}") 2>/dev/null || true
  sleep 1
  rm -rf /data/airplay_tmp /data/airplay /data/xiaoai-airplay1 /tmp/xiaoai-airplay1* /tmp/shairport-sync.log
  mkdir -p /data/airplay_tmp
  tar -xzf /data/airplay2.tar.gz -C /data/airplay_tmp
  mv /data/airplay_tmp/oh2p-airplay2-* /data/airplay
  find /data/airplay -name "._*" -exec rm -f {} +
  rm -rf /data/airplay_tmp /data/airplay2.tar.gz
  ln -sf /usr/lib/libdns_sd.so /data/airplay/lib/libdns_sd.so.1
'

scp -O ${SSH_OPTS} "${STAGE_DIR}/start-nqptp.sh" "${STAGE_DIR}/start-shairport.sh" "${STAGE_DIR}/watchdog.sh" "${STAGE_DIR}/led-hook.sh" "${STAGE_DIR}/duck-daemon.sh" "root@${SPEAKER_IP}:/data/airplay/bin/"
scp -O ${SSH_OPTS} "${STAGE_DIR}/shairport-sync.conf" "root@${SPEAKER_IP}:/data/airplay/etc/shairport-sync.conf"
scp -O ${SSH_OPTS} "${WORK_DIR}/init.sh" "root@${SPEAKER_IP}:/data/init.sh"

echo "==> 4/4 设置权限并启动 AirPlay 2 服务..."
ssh ${SSH_OPTS} "root@${SPEAKER_IP}" '
  chmod 0755 /data/init.sh /data/airplay/bin/*
  chmod 0644 /data/airplay/etc/shairport-sync.conf
  kill -CONT $(pidof mipns-xiaomi) 2>/dev/null || true
  /data/init.sh
  sleep 5
  ps -w | grep -E "mdnsd|nqptp|shairport-sync|watchdog|duck-daemon" | grep -v grep
  df -h /data
'

echo "✅ 部署完成！请在苹果设备隔空播放中搜索「${AIRPLAY_NAME}」。"
