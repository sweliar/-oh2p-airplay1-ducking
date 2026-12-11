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
RELEASE_BASE="https://github.com/dexterchock/xiaoai-airplay1/releases/latest/download"

echo "==> 1/4 下载并校验最新版 oh2p.tar.gz..."
curl -fsSL "${RELEASE_BASE}/oh2p.tar.gz" -o "${WORK_DIR}/oh2p.tar.gz"
curl -fsSL "${RELEASE_BASE}/oh2p.tar.gz.sha256" -o "${WORK_DIR}/oh2p.tar.gz.sha256"

if command -v sha256sum >/dev/null 2>&1; then
  (cd "${WORK_DIR}" && sha256sum -c oh2p.tar.gz.sha256)
elif command -v shasum >/dev/null 2>&1; then
  (cd "${WORK_DIR}" && shasum -a 256 -c oh2p.tar.gz.sha256)
fi

tar -xzf "${WORK_DIR}/oh2p.tar.gz" -C "${WORK_DIR}"

echo "==> 2/4 准备配置文件（显示名称: ${AIRPLAY_NAME}）..."
STAGE_DIR="${WORK_DIR}/stage"
mkdir -p "${STAGE_DIR}"
cp "${WORK_DIR}/oh2p/shairport-sync" "${STAGE_DIR}/shairport-sync"
cp "${REPO_ROOT}/device/boot.sh" "${STAGE_DIR}/boot.sh"
cp "${REPO_ROOT}/device/duck-daemon.sh" "${STAGE_DIR}/duck-daemon.sh"
sed "s|name = \"[^\"]*\";|name = \"${AIRPLAY_NAME}\";|" "${REPO_ROOT}/config/shairport-sync.conf" > "${STAGE_DIR}/shairport-sync.conf"

# 保证所有脚本和配置均为 Unix LF 换行
for f in boot.sh duck-daemon.sh shairport-sync.conf; do
  tr -d '\r' < "${STAGE_DIR}/${f}" > "${STAGE_DIR}/${f}.lf"
  mv "${STAGE_DIR}/${f}.lf" "${STAGE_DIR}/${f}"
done
tr -d '\r' < "${REPO_ROOT}/device/init.sh" > "${WORK_DIR}/init.sh"

echo "==> 3/4 清理音箱旧缓存并上传文件到 ${SPEAKER_IP}（如提示输入密码请输入 open-xiaoai）..."
ssh ${SSH_OPTS} "root@${SPEAKER_IP}" "rm -rf /tmp/xiaoai-airplay1-install.* && mkdir -p /data/xiaoai-airplay1"
scp -O ${SSH_OPTS} "${STAGE_DIR}/"* "root@${SPEAKER_IP}:/data/xiaoai-airplay1/"
scp -O ${SSH_OPTS} "${WORK_DIR}/init.sh" "root@${SPEAKER_IP}:/data/init.sh"

echo "==> 4/4 设置权限并启动服务..."
ssh ${SSH_OPTS} "root@${SPEAKER_IP}" '
  chmod 0755 /data/init.sh /data/xiaoai-airplay1/shairport-sync /data/xiaoai-airplay1/boot.sh /data/xiaoai-airplay1/duck-daemon.sh
  chmod 0644 /data/xiaoai-airplay1/shairport-sync.conf
  kill -CONT $(pidof mipns-xiaomi) 2>/dev/null || true
  if ! ps -w | grep -q "[u]sr/bin/mdnsd"; then
    /usr/bin/mdnsd </dev/null >/dev/null 2>&1 &
    sleep 1
  fi
  : > /tmp/shairport-sync.log
  /data/xiaoai-airplay1/boot.sh
  kill $(ps -w | grep "[d]uck-daemon.sh" | awk "{print \$1}") 2>/dev/null || true
  sleep 1
  /data/xiaoai-airplay1/duck-daemon.sh </dev/null >/dev/null 2>&1 &
  sleep 1
  ps -w | grep -E "mdnsd|shairport-sync|duck-daemon" | grep -v grep
'

echo "✅ 部署完成！请在苹果设备隔空播放中搜索「${AIRPLAY_NAME}」。"
