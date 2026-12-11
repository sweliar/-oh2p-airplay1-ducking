# OH2P AirPlay 1 + 小爱自动压音量方案

专为 **Xiaomi 智能音箱 Pro（型号 `OH2P`）** 打造的完整折腾与一键部署方案（已在官方固件 **`v1.62.2`** 实测通过）：

- **免拆机刷机开 SSH**：支持通过 GitHub Actions 零环境打包匹配当前系统版本的补丁固件，避免跨版本刷机断网。
- **原生 AirPlay 1 接收**：基于 [dexterchock/Xiaoai-Airplay1](https://github.com/dexterchock/Xiaoai-Airplay1)（`shairport-sync` + ALSA + FFmpeg + SoXR），支持电脑端离线下载推送，避开音箱端 `curl` 网络失败。
- **修复 OH2P 1.62.2 `mdnsd` 问题**：开机自动等待 `wlan0` 获取 IP 后再后台拉起系统自带 `/usr/bin/mdnsd`，彻底解决 `-65563` 报错及开机抢跑连不上问题。
- **小爱随时唤醒 + 平滑压低/淡入恢复音量**：
  - AirPlay 走系统 `default`（`vis` 回声消除 + `mysoftvol` + `dmixer`），放歌时也能正常唤醒小爱同学；
  - 独立守护脚本 `duck-daemon.sh` 监听 `ubus monitor` 事件，唤醒瞬间柔和压低背景音乐，小爱说完后约 0.8 秒平滑淡入恢复原音量；
  - 内置音量冲突保护：若唤醒小爱是为了语音/按键调音量，不会覆盖新音量。
- **可扩展 `/data/init.sh`**：`boot.sh` 独立存放于 `/data/xiaoai-airplay1/boot.sh`，`/data/init.sh` 预留了后续追加 `open-xiaoai` 等其他开机脚本的位置。

---

## 目录结构

```text
.
├── config/
│   └── shairport-sync.conf     # AirPlay 1 配置（默认名 XIAOMI音箱，走 default 通道）
├── firmware/
│   └── OH2P_1.62.2_patched.squashfs  # 已编译好的 OH2P v1.62.2 补丁固件（默认 SSH 密码 open-xiaoai）
├── device/
│   ├── boot.sh                 # AirPlay 1 启动与守护脚本（存放在 /data/xiaoai-airplay1/）
│   ├── duck-daemon.sh          # 小爱唤醒平滑压低/淡入恢复音量守护脚本
│   └── init.sh                 # 开机总入口（存放在 /data/init.sh）
├── scripts/
│   ├── gen-ota-json.mjs        # 生成指定型号/版本的 OTA JSON（供 GitHub Actions 打包固件）
│   └── deploy.sh               # 电脑端一键下载、校验并推送部署到音箱
├── LICENSE
└── README.md
```

---

## 完整流程

### 第一步：打包与设备版本一致的补丁固件（以 OH2P `1.62.2` 为例）

> ⚠️ **注意**：切勿跨版本刷老固件，否则 Wi-Fi 驱动与内核不匹配会导致音箱无法联网。如果已经刷错断网，可先切回原厂 `boot1` 分区恢复联网：
> ```bash
> ./update.exe identify
> ./update.exe bulkcmd "setenv boot_part boot1"
> ./update.exe bulkcmd "saveenv"
> ```

1. Fork [idootop/open-xiaoai](https://github.com/idootop/open-xiaoai) 到自己的 GitHub 仓库，并在 **Actions** 页面启用 Workflows。
2. 在本仓库运行脚本生成最新时间戳的 OTA JSON：
   ```bash
   node scripts/gen-ota-json.mjs OH2P 1.62.2
   ```
3. 打开自己 Fork 的 `open-xiaoai` 仓库 → **Actions** → **Xiaomi 智能音箱 Pro（OH2P）** → **Run workflow**，将上面输出的**带单引号** JSON 粘贴进输入框并运行。
4. 构建完成后，在自己仓库的 **Releases** 页面下载 `OH2P_1.62.2_patched.squashfs`。

---

### 第二步：免拆机刷入 `system0` 并开启 SSH

1. 使用支持数据传输的 Type-C 线连接音箱底部接口与电脑，安装 Amlogic USB 驱动并解压 [Amlogic Flash Tool](https://androidmtk.com/download-amlogic-flash-tool)。
2. 在刷机工具的 `/bin` 目录打开 Git Bash，拔掉音箱电源再重新插电后立刻执行：
   ```bash
   ./update.exe identify
   ./update.exe bulkcmd "setenv bootdelay 15"
   ./update.exe bulkcmd "setenv boot_part boot0"
   ./update.exe bulkcmd "saveenv"
   ./update.exe partition system0 "./OH2P_1.62.2_patched.squashfs"
   ```
3. 看到 `[update]:mwrite success` 后拔线断电重启（因 `bootdelay 15`，启动需多等约 15 秒）。
4. 测试 SSH 连接（默认密码 `open-xiaoai`，若之前连过同 IP 请先 `ssh-keygen -R <音箱IP>`）：
   ```bash
   ssh -o KexAlgorithms=diffie-hellman-group14-sha1 -o HostKeyAlgorithms=ssh-rsa -o Ciphers=aes128-ctr -o MACs=hmac-sha1 root@192.168.31.100
   ```

---

### 第三步：一键部署 AirPlay 1 + 自动压音量

在电脑的 **Git Bash**（或 macOS / Linux 终端）中执行：

```bash
# 将 IP 替换为你的音箱局域网 IP（可选第 2 个参数自定义 AirPlay 显示名称）
bash scripts/deploy.sh 192.168.31.100 "XIAOMI音箱"
```

脚本会自动完成：
1. 在电脑端下载最新 `oh2p.tar.gz` 并校验 SHA256；
2. 清理音箱上的旧缓存目录；
3. 使用兼容 Dropbear 的 `scp -O` 推送程序与配置文件；
4. 安装 `/data/xiaoai-airplay1/{shairport-sync,shairport-sync.conf,boot.sh,duck-daemon.sh}` 和 `/data/init.sh`；
5. 自动拉起 `mdnsd`、AirPlay 1 和 `duck-daemon.sh` 并检查运行状态。

全部文件均写入音箱持久化的 `/data` 分区，**断电重启自动生效**。

---

## 进阶自定义

- **调整压音量幅度与过渡时长**：修改音箱上的 `/data/xiaoai-airplay1/duck-daemon.sh`：
  - `ORIG_VOL - 70`：压低幅度（每 5 格约 1dB，默认约 -14dB）
  - `fade_vol "$DUCK_VOL" "$ORIG_VOL" 10 80`：恢复淡入的步数与每步毫秒数（默认 10 步 × 80ms ≈ 0.8 秒）
- **切回纯净 `dsp` 模式**（不走回声消除与 `mysoftvol`，播放时暂停小爱）：将 `shairport-sync.conf` 的 `output_device` 改回 `"dsp"` 并取消 `run_this_*` 两行注释，再执行 `/data/xiaoai-airplay1/boot.sh`。
- **同时运行 `open-xiaoai` 等其他脚本**：直接将启动命令追加到 `/data/init.sh` 末尾（记得加 `&` 放后台运行）。

---

## 致谢

- [idootop/open-xiaoai](https://github.com/idootop/open-xiaoai) — 小爱音箱 Pro 固件补丁与刷机工具链
- [dexterchock/Xiaoai-Airplay1](https://github.com/dexterchock/Xiaoai-Airplay1) — OH2P 原生 AirPlay 1 移植与 `shairport-sync` 交叉编译包

## License

MIT
