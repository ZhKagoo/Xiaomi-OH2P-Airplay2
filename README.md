# Xiaomi 智能音箱 Pro（OH2P）· AirPlay 2

[English](README.en.md)

给 **Xiaomi 智能音箱 Pro（型号 OH2P）** 刷补丁固件，然后在音箱上运行 `shairport-sync`，让它**原生支持 AirPlay 2**，同时**保留小爱同学的全部功能**。

> ⚠️ **这是硬改方案，会失去保修、有变砖风险。** 只在 OH2P 固件 **1.62.2** 上完整验证过。请先读完「风险」再动手。

## 效果

| 项目 | 结果 |
|---|---|
| AirPlay 2 | ✅ iPhone / iPad / Mac 可直接投送 |
| 延迟 | AirPlay 2 缓冲模式，实测 **1 秒内** |
| 音量 | 投送端音量条可调 |
| 小爱功能 | ✅ 语音、音乐、蓝牙、DLNA 全部保留 |
| 音频共存 | AirPlay 与小爱走 ALSA `dmix` 混音，不抢设备 |
| 开机自启 | ✅ 断电重启后自动运行 |

## 原理

```
                    ┌─ 小爱语音/音乐 ──> ALSA Playback ──┐
iPhone ──Wi-Fi──> shairport-sync ──> ALSA dmixer ────────┴──> ACM8625P ──> 喇叭
         AirPlay 2       ▲
                          │ PTP 时钟
                       nqptp
```

- 刷机只改 A/B 分区的一边，另一边保留官方系统作退路
- 补丁做四件事：开 SSH、设 root 密码、关自动升级、开机跑 `/data/init.sh`
- `shairport-sync` 走 ALSA `dmixer`，和小爱共用功放

## 已验证环境

| 项 | 值 |
|---|---|
| 音箱 | Xiaomi 智能音箱 Pro（**OH2P**） |
| 固件 | **1.62.2** |
| 用户空间 | armhf 32 位，glibc 2.25 |
| 编译环境 | Debian stretch armhf（Docker） |
| shairport-sync | 5.8.2（AirPlay 2） |
| nqptp | 最新版 |
| 主机 | macOS（Apple Silicon） |

**其他型号/固件没有验证过，不要直接照搬。** 以上流程**仅在 macOS（Apple Silicon）上完整实现过**。**Windows 上镜像构建也能跑通**（刷机/部署的真机操作尚未验证）（用 MSYS2 装 `python/patch/openssl/squashfs-tools`，脚本会把 NTFS 存不下的符号链接、设备节点和权限位按官方清单还原回去）；二进制直接用 Releases 里的预编译包，**不用在 Windows 上编译**；只有改源码自己编时才需要 WSL2 或一台 Linux。详见 [docs/windows.md](docs/windows.md)。

## 风险（务必读）

- **刷机可能变砖。** 方案只写 A/B 的一边，另一边是官方系统，出问题可以切回去；但刷机工具、USB 线、断电都可能出意外，**风险自负**。
- **失去保修。** 改动系统可能会影响保修。
- **关掉了自动升级。** 官方更新不会自动装；要升级得切回官方分区，重新打补丁。
- **无官方固件。** 小米官方固件有版权，本仓库不包含，脚本从小米服务器查询下载。
- **本项目与小米无关。** AirPlay2 是 Apple 的协议，`shairport-sync` 是逆向实现，不保证未来 iOS 兼容。

## 升级官方固件

补丁固件**关闭了自动升级**，米家 App 里的更新不会自动装。

**可以升级，但升级会覆盖系统分区的补丁**（SSH、root、`rc.local` 全丢，AirPlay 也随之失效）。流程：

1. 切回官方分区（补丁在 A/B 的一边，官方在另一边），重启
2. 用米家 App 升级到新版本，记录新版本号
3. 重新执行第 1 步（`ota_query.py` + `build_image.sh`），用**新版本**的官方包打补丁
4. 重新刷机（`flash_slot.sh`）
5. `/data` 分区不会被 OTA 覆盖，`/data/airplay` 和 `/data/init.sh` 通常还在；但系统分区的 `rc.local` 补丁没了，必须重刷才能恢复自启。刷完检查一下 AirPlay 是否正常

**不想折腾就别升级**：自动升级已关，不升级可以一直用。

## 前提

- Xiaomi 智能音箱 Pro（OH2P，底部标签确认），固件 1.62.2
- 电脑：**macOS、Windows 或 Linux 都行**（Windows 的差异见 [docs/windows.md](docs/windows.md)）
- **能传数据的 USB-C 线**
- 音箱已配网，和电脑在同一局域网

## 步骤（建议直接丢给Agent帮忙完成就好）

### 0. 准备环境

macOS：

```bash
brew install squashfs libusb libusb-compat zig
python3 -m venv .venv
.venv/bin/pip install pyusb
bash scripts/fetch-update.sh   # 下载 Amlogic update 工具并校验 SHA-256
```

Windows：步骤和 macOS 一样，只是工具换成 MSYS2 的，刷机工具换成 `update.exe`——
见 [docs/windows.md](docs/windows.md)，对应的脚本是 `bash scripts/fetch-update-windows.sh`。

### 1. 零风险验证（不碰音箱）

```bash
cd firmware
python3 ota_query.py '<SN>' '<版本>'          # 例如 '12345/A1B234567' '1.62.2'
# 从返回的 JSON 里拿 link 和 hash，下载官方包并按 hash 校验
bash build_image.sh <官方包.bin> ../work/build
```

`build_image.sh` 会解包、打 4 个补丁、重新打包，并核对"只有 8 个文件不同"。**这一步只在电脑上做，不写音箱。**

### 2. 只读备份 + 刷机

先确定当前用的是哪一边（备份后和官方包比对），然后刷**另一边**：

```bash
cd firmware
export UPDATE=tools/update
export PYTHON=../.venv/bin/python

bash backup_readonly.sh ../work/backup     # 只读，不写
# 比对 backup 和 build，判断 SLOT=0 还是 1
SLOT=0 bash flash_slot.sh ../work/build    # 刷没在用的那一边
```

刷机时：拔电 → 运行脚本 → 看到"等待设备"后插电。

### 3. 拿到 shairport-sync + nqptp（不用自己编译）

```bash
bash scripts/fetch-dist.sh     # 下预编译包（armhf，29MB），按 SHA-256 校验
```

预编译包在 [Releases](https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2/releases) 里，解开到 `work/dist/`。二进制是给**音箱**编的 armhf 程序，和你电脑是什么系统无关——macOS 上编的、Windows 上下载的，是同一份东西，**不需要在自己的系统上重新编译**。

想从源码编（改代码、换 shairport-sync 版本）才需要这一步：

```bash
bash scripts/fetch-sources.sh
bash scripts/build-armhf.sh
```

脚本用 Docker 的 armv7 Debian stretch 容器，首次会装依赖并编译 `libplist 2.3.0`，产物在 `work/dist/`。

### 4. 部署到音箱

```bash
SPEAKER_IP=<音箱IP> SPEAKER_PW=<root密码> bash deploy/install.sh
# 想先看它会做什么：加 --dry-run
```

脚本会传二进制、配置、依赖库到 `/data/airplay/`，把 mDNS 指向系统自带的 `libdns_sd`，并启动 `nqptp` + `shairport-sync`。密码也可以写在 `work/root-password.txt`，或者改用 SSH 密钥（不装 sshpass 时自动走密钥）。

### 5. 开机自启

`deploy/install.sh` 已经顺手把 `init.sh` 传过去了，这一步一般不用做；要手动再来一次：

```bash
scp -O deploy/init.sh root@<音箱IP>:/data/init.sh
ssh root@<音箱IP> 'chmod +x /data/init.sh'
```

补丁 `04-start` 已经让 `/etc/rc.local` 开机执行 `/data/init.sh`。

## 音量调节

`deploy/shairport-sync.conf`：

```
volume_range_db = 60;          // 音量范围 60dB
volume_max_db = -14.0;         // 最大音量 -14dB（防止手机一格就炸）
volume_control_profile = "dasl_tapered";  // 按感知响度映射
```

改完重启 shairport-sync 即可。

## 小爱说话时自动降低 AirPlay 音量（默认启用）

`deploy/duck.sh` 监控 `mico_aivs_lab`（小爱语音服务的 CPU 活动）：

- 检测到小爱在对话/出声 → AirPlay 音量降到 **90%**
- 静默 **1 秒** 后恢复 100%
- 日志：`/data/airplay/duck.log`

实现上，AirPlay 走独立的 `airplay_vol`（见 `deploy/asound.conf` 里的 `pcm.airplay`），不碰小爱自己的 `mysoftvol`；因为系统分区只读，shairport 启动脚本用 `ALSA_CONFIG_PATH=/data/airplay/asound.conf` 加载这份配置。

`deploy/duck.sh` 监控 `mico_aivs_lab` 的 CPU，采用双阈值滞回（0.5 秒采样）：

- **进入**：增量 >6（防待机时的偶发尖峰误触发）
- **保持**：增量 >2（覆盖小爱“听你说话”的阶段）
- **退出**：连续 4 次（约 2 秒）<2
- AirPlay 音量：85%

`deploy/asound.conf` 提供独立的 `airplay_vol`，只影响 AirPlay，不碰小爱自己的音量；系统分区只读，所以 shairport 启动脚本用 `ALSA_CONFIG_PATH=/data/airplay/asound.conf` 加载它。

日志：`/data/airplay/duck.log`（记录每次 duck/restore 和触发值）。

## 进程看护

`nqptp` 或 `shairport-sync` 崩溃后不会自动恢复（表现为 iPhone 搜不到，或降级成 AirPlay 1）。`deploy/watchdog.sh` 每 20 秒检查一次，挂了自动拉起：

- 重启记录：`/data/airplay/watchdog.log`
- 由 `init.sh` 开机启动
- 注意：watchdog 只保证恢复，不解决崩溃根因

## 已知限制

- `uuid_generate_sha1` 在目标机 libuuid 1.3.0 里不存在，本仓库的编译流程会给 Linux 打一个 OpenSSL SHA-1 fallback
- 依赖库约 96 个、59MB，全部放在 `/data/airplay/lib`，用 `LD_LIBRARY_PATH` 加载
- mDNS 必须用**系统自带的 `libdns_sd.so`**（mDNSResponder），不能用容器里的 avahi 兼容层
- 官方升级会覆盖补丁（SSH/root 全丢），需要重新刷

## 目录

```
firmware/    刷机脚本与补丁（源自 zongzhu-bot，MIT）
  ota_query.py     查官方固件包
  build_image.sh   解包 + 打补丁
  backup_readonly.sh  只读备份
  flash_slot.sh    写 A/B 的一边
  aml_wait.py      等待 Amlogic 刷机模式
  sqfs_meta_fix.py Windows 上按官方清单修补符号链接 / 设备节点 / 权限位
  patches/         开 SSH / root / 关 OTA / 开机自启
  tools/update     Amlogic update 工具（用 scripts/fetch-update.sh 下载，仓库不分发）
deploy/      部署脚本、shairport-sync 配置、init.sh
scripts/     交叉编译、拉源码、下预编译包、下刷机工具
docs/        开发记录、Windows 实测报告
```

## 致谢

本项目建立在以下开源项目之上：

| 项目 | 用途 | 许可证 |
|---|---|---|
| [Liu-zhongxian/zongzhu-bot](https://github.com/Liu-zhongxian/zongzhu-bot/tree/main/zongzhu-speaker) | 刷机脚本与固件补丁 | MIT |
| [coderzc/open-xiaoai](https://github.com/coderzc/open-xiaoai) | 补丁的原始来源 | MIT |
| [mikebrady/shairport-sync](https://github.com/mikebrady/shairport-sync) | AirPlay 2 接收 | GPL-3.0 |
| [mikebrady/nqptp](https://github.com/mikebrady/nqptp) | PTP 时钟同步 | GPL-3.0 |
| [khadas/utils](https://github.com/khadas/utils) | Amlogic `update` 刷机工具 | 见上游 |

特别感谢 **Mike Brady** 和 Shairport Sync 的所有贡献者——没有他们多年的逆向工作，就没有这个项目。

## 许可证

MIT。第三方组件遵循各自许可证。

## 免责声明

本项目与小米、Apple 均无关联。刷机有风险，操作前请确认你能接受变砖和失去保修。按本文操作造成的任何损失，作者不承担责任。
