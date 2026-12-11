# Xiaomi 智能音箱 Pro（OH2P）· AirPlay 2

给 **Xiaomi 智能音箱 Pro（型号 OH2P）** 刷补丁固件，然后在音箱上运行 `shairport-sync`，让它**原生支持 AirPlay 2**，同时**保留小爱同学的全部功能**。

> ⚠️ **这是硬改方案，会失去保修、有变砖风险。** 只在 OH2P 固件 **1.62.2** 上完整验证过。请先读完「风险」再动手。

## 效果

| 项目 | 结果 |
|---|---|
| AirPlay 2 | ✅ iPhone / Mac 可直接投送 |
| 延迟 | AirPlay 2 缓冲模式，约 0.5 秒，主观"几乎无感" |
| 音量 | iPhone 音量条可调；已调成低音量起步不炸 |
| 小爱功能 | ✅ 语音、音乐、蓝牙、DLNA 全部保留 |
| 音频共存 | AirPlay 与小爱走 ALSA `dmix` 混音，互不抢设备 |
| C 口音频输入 | ⚠️ 未验证是否与 AirPlay 互不影响 |
| 开机自启 | ⚠️ 已配置 `/data/init.sh`，断电重启**待验证** |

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

**其他型号/固件没有验证过，不要直接照搬。** 以上流程**仅在 macOS（Apple Silicon）上完整实现过，Windows 未测试**，不确定能否同样操作。

## 风险（务必读）

- **刷机可能变砖。** 方案只写 A/B 的一边，另一边是官方系统，出问题可以切回去；但刷机工具、USB 线、断电都可能出意外，**风险自负**。
- **失去保修。** 改动系统会影响保修。
- **关掉了自动升级。** 官方更新不会自动装；要升级得切回官方分区，重新打补丁。
- **固件不要上传。** 小米官方固件有版权，本仓库不包含，脚本从小米服务器查询下载。
- **本项目与小米无关。** AirPlay 是 Apple 的协议，`shairport-sync` 是逆向实现，不保证未来 iOS 兼容。

## 前提

- Xiaomi 智能音箱 Pro（OH2P，底部标签确认），固件 1.62.2
- Mac（Apple Silicon），**能传数据的 USB-C 线**
- 音箱已配网，和 Mac 在同一局域网

## 步骤

### 0. 准备环境（Mac）

```bash
brew install squashfs libusb libusb-compat zig
python3 -m venv .venv
.venv/bin/pip install pyusb
bash scripts/fetch-update.sh   # 下载 Amlogic update 工具并校验 SHA-256
```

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

### 3. 编译 shairport-sync + nqptp

```bash
bash scripts/fetch-sources.sh
bash scripts/build-armhf.sh
```

脚本用 Docker 的 armv7 Debian stretch 容器，首次会装依赖并编译 `libplist 2.3.0`，产物在 `work/dist/`。

### 4. 部署到音箱

```bash
SPEAKER_IP=<音箱IP> bash deploy/install.sh
```

脚本会传二进制、配置、依赖库到 `/data/airplay/`，并启动 `nqptp` + `shairport-sync`。

### 5. 开机自启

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
  patches/         开 SSH / root / 关 OTA / 开机自启
  tools/update     Amlogic update 工具（用 scripts/fetch-update.sh 下载，仓库不分发）
deploy/      部署脚本、shairport-sync 配置、init.sh
scripts/     交叉编译与拉源码
docs/        开发记录
```

## 贡献注意

1. **别提交**：`work/`（固件包、备份、日志）、`.venv/`、密码、Cookie、SN
2. **别上传小米固件**：有版权，仓库里只放"下载脚本"
3. **许可证**：本仓库 MIT；`shairport-sync` 是 GPL-3.0，编译使用没问题，但如果你分发修改过的 shairport-sync 源码，要遵守 GPL
4. **README 写清风险和已验证范围**，避免别人照搬翻车
5. 提交前跑一遍 `git status`，确认没有敏感文件

## 致谢

- 刷机方案：[Liu-zhongxian/zongzhu-bot](https://github.com/Liu-zhongxian/zongzhu-bot/tree/main/zongzhu-speaker)（MIT）
- AirPlay 接收：[mikebrady/shairport-sync](https://github.com/mikebrady/shairport-sync)（GPL-3.0）
- 时钟同步：[mikebrady/nqptp](https://github.com/mikebrady/nqptp)（GPL-3.0）
- Amlogic 刷机工具：[khadas/utils](https://github.com/khadas/utils)

## 许可证

MIT。第三方组件遵循各自许可证。

## 免责声明

本项目与小米、Apple 均无关联。刷机有风险，操作前请确认你能接受变砖和失去保修。按本文操作造成的任何损失，作者不承担责任。
