# OH2P 原生 AirPlay 2 + 律动氛围灯 + 小爱自动压音量方案

专为 **Xiaomi 智能音箱 Pro（型号 `OH2P`）** 打造的完整折腾与一键部署方案（已在官方固件 **`v1.62.2`** 完整实测通过）：

- **免拆机刷机开 SSH**：仓库内置预编译好的 `firmware/OH2P_1.62.2_patched.squashfs`，同时也支持通过 GitHub Actions 零环境打包任意新版本补丁固件，避免跨版本刷机断网。
- **原生 AirPlay 2 接收**：基于 [ZhKagoo/Xiaomi-OH2P-Airplay2](https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2) 预编译包（`shairport-sync 5.8.2` + `nqptp`），延迟 **1 秒内**，支持多房间同步，电脑端一键离线推送并保留全部 `.so` 软链接，`/data` 仅占用约 38%。
- **修复 OH2P 1.62.2 `mdnsd` 与闪存日志问题**：
  - 开机自动等待 `wlan0` 获取 IP 后再后台拉起系统自带 `/usr/bin/mdnsd`，彻底解决 `-65563` 报错及开机抢跑连不上问题；
  - 所有运行日志均重定向至 `/tmp/` 内存目录，不磨损 `/data` 闪存。
- **音乐律动氛围灯联动**：
  - AirPlay 走系统 `default`（`pcm.vis` → `/tmp/vis_audio.fifo`），配合 `led-hook.sh` 在播放时自动开启原厂 `L:14` 律动氛围灯，暂停 2 秒后自动熄灭。
- **小爱随时唤醒 + 平滑压低/淡入恢复音量**：
  - 独立守护脚本 `duck-daemon.sh` 监听 `ubus monitor` 事件，唤醒瞬间（~0.1s）柔和压低背景音乐，小爱说完后约 0.8s 平滑淡入恢复原音量，并自动重新点亮 `L:14` 氛围灯；
  - 内置音量冲突保护：若唤醒小爱是为了语音/按键调音量，不会覆盖新音量。
- **可扩展 `/data/init.sh`**：预留了后续追加 `open-xiaoai` 等其他开机脚本的位置。

---

## 目录结构

```text
.
├── config/
│   └── shairport-sync.conf           # AirPlay 2 配置（默认名 XIAOMI音箱，走 default 通道 + 氛围灯钩子）
├── firmware/
│   └── OH2P_1.62.2_patched.squashfs  # 已编译好的 OH2P v1.62.2 补丁固件（默认 SSH 密码 open-xiaoai）
├── device/
│   ├── start-nqptp.sh                # nqptp 时钟服务启动脚本（日志写 /tmp）
│   ├── start-shairport.sh            # shairport-sync AirPlay 2 启动脚本（日志写 /tmp）
│   ├── watchdog.sh                   # BusyBox 兼容的进程看护脚本
│   ├── led-hook.sh                   # AirPlay 播放/暂停自动开关 L:14 律动氛围灯
│   ├── duck-daemon.sh                # 小爱唤醒平滑压低/淡入恢复音量 + 氛围灯恢复守护脚本
│   └── init.sh                       # 开机总入口（存放在 /data/init.sh）
├── scripts/
│   ├── gen-ota-json.mjs              # 生成指定型号/版本的 OTA JSON（供 GitHub Actions 打包新固件）
│   └── deploy.sh                     # 电脑端一键下载、校验并推送部署到音箱
├── LICENSE
└── README.md
```

---

## 完整流程

### 第一步：获取与设备版本一致的补丁固件

- 如果你的 OH2P 固件版本正是 **`1.62.2`**，可直接使用仓库内的 `firmware/OH2P_1.62.2_patched.squashfs`（默认 SSH 密码 `open-xiaoai`）。
- 如果你的固件是更新版本，请按以下流程自行打包（**切勿跨版本刷老固件**，否则会导致 Wi-Fi 驱动不匹配断网；若已刷错可切回原厂 `boot1` 救砖）：
  1. Fork [idootop/open-xiaoai](https://github.com/idootop/open-xiaoai) 到自己的 GitHub 仓库并开启 Actions。
  2. 运行 `node scripts/gen-ota-json.mjs OH2P <你的版本号>` 生成带单引号的 OTA JSON。
  3. 在 Fork 仓库的 **Actions → Xiaomi 智能音箱 Pro（OH2P）→ Run workflow** 粘贴 JSON 运行，完成后去 Releases 下载新固件。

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
   *(若需切回原厂系统：`./update.exe bulkcmd "setenv boot_part boot1"` 后 `./update.exe bulkcmd "saveenv"`)*
3. 看到 `[update]:mwrite success` 后拔线断电重启（因 `bootdelay 15`，启动需多等约 15 秒）。
4. 测试 SSH 连接（默认密码 `open-xiaoai`，若之前连过同 IP 请先 `ssh-keygen -R <音箱IP>`）：
   ```bash
   ssh -o KexAlgorithms=diffie-hellman-group14-sha1 -o HostKeyAlgorithms=ssh-rsa -o Ciphers=aes128-ctr -o MACs=hmac-sha1 root@192.168.31.100
   ```

---

### 第三步：一键部署 AirPlay 2 + 律动氛围灯 + 小爱自动压音量

在电脑的 **Git Bash**（或 macOS / Linux 终端）中执行：

```bash
# 将 IP 替换为你的音箱局域网 IP（可选第 2 个参数自定义 AirPlay 显示名称）
bash scripts/deploy.sh 192.168.31.100 "XIAOMI音箱"
```

全部文件均写入音箱持久化的 `/data/airplay/` 和 `/data/init.sh`，**断电重启自动生效**。

---

## 实用技巧与进阶调参

- **AirPlay 音量上限 vs 小爱语音音量独立调节**：
  - 音箱的 `mysoftvol`（音乐/AirPlay 通道）与 `notifyvol`（小爱语音提示通道）在 ALSA 底层完全独立。
  - 如果想提高手机 AirPlay 的音量天花板、同时又不想让小爱说话声音太大，可在 SSH 里单独调高 `mysoftvol`（范围 `0-255`），不动 `notifyvol`：
    ```sh
    amixer -q sset mysoftvol 215
    ```
- **调整压音量幅度与过渡时长**：修改 `/data/airplay/bin/duck-daemon.sh`：
  - `ORIG_VOL - 70`：压低幅度（每 5 格约 1dB，默认约 -14dB）
  - `fade_vol "$DUCK_VOL" "$ORIG_VOL" 10 80`：恢复淡入的步数与每步毫秒数（默认 10 步 × 80ms ≈ 0.8 秒）
- **同时运行 `open-xiaoai` 等其他脚本**：直接将启动命令追加到 `/data/init.sh` 末尾（记得加 `&` 放后台运行）。

---

## 致谢

- [idootop/open-xiaoai](https://github.com/idootop/open-xiaoai) — 小爱音箱 Pro 固件补丁与刷机工具链
- [ZhKagoo/Xiaomi-OH2P-Airplay2](https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2) — OH2P 原生 AirPlay 2（`shairport-sync` + `nqptp`）交叉编译预编译包

## License

MIT
