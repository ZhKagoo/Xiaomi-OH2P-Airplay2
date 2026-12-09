# 小米智能音箱 Pro（OH2P）加装 AirPlay 2

目标：让 Xiaomi 智能音箱 Pro 原生支持 AirPlay 2，同时保留小爱全部功能。

方案：刷补丁固件（开 SSH / root / 关自动升级）→ 交叉编译并运行 shairport-sync 5.6+（AirPlay 2，延迟约 0.5s）。

## 硬件

- Xiaomi 智能音箱 Pro（型号 **OH2P**，底部标签确认）
- 固件 **1.62.2**（刷机方案仅在此版本验证过）
- Mac（Apple Silicon）+ **能传数据的 USB-C 线**

## 目录

```
firmware/          zongzhu-speaker 的刷机脚本与补丁（源自 Liu-zhongxian/zongzhu-bot）
  ota_query.py     查官方固件包（只需 SN + 版本，不登录）
  build_image.sh   解包 + 打补丁 + 重新打包
  backup_readonly.sh  只读备份 6 个分区
  flash_slot.sh    写入 A/B 的一边，读回逐字节核对
  aml_wait.py      等待 Amlogic 刷机模式（上电 1 秒内）
  patches/         开 SSH / root / 关 OTA / 开机跑 /data/init.sh
  tools/update     Amlogic update 工具 1.7.5
docs/              流程笔记
scripts/           拉取第三方源码
work/              构建产物（gitignore）
```

## 流程

### 阶段 0：零风险验证（不碰音箱）

```bash
cd firmware
python3 ota_query.py <SN> <当前版本>        # 拿官方包下载地址
bash build_image.sh <官方包.bin> ../work/build
```

### 阶段 1：备份 + 刷机

```bash
cd firmware
UPDATE=tools/update PYTHON=<venv>/bin/python bash backup_readonly.sh ../work/backup
SLOT=0 UPDATE=tools/update PYTHON=<venv>/bin/python bash flash_slot.sh ../work/build
```

### 阶段 2：装 AirPlay

- 交叉编译 shairport-sync + nqptp（armv7）
- 配 ALSA（dmix 或 PipeWire，与小爱音频共存）
- 开机自启

## 环境依赖

```bash
brew install squashfs libusb libusb-compat zig
python3 -m venv .venv && .venv/bin/pip install pyusb
```

## 风险

- 刷机可能变砖（A/B 分区有退路，另一边保留官方系统）
- 改动系统影响保修
- shairport-sync 交叉编译 + ALSA 共存未验证

## 来源

- 刷机方案：[Liu-zhongxian/zongzhu-bot](https://github.com/Liu-zhongxian/zongzhu-bot/tree/main/zongzhu-speaker)
- AirPlay 接收：[mikebrady/shairport-sync](https://github.com/mikebrady/shairport-sync)（5.6.3）
- 时钟依赖：[mikebrady/nqptp](https://github.com/mikebrady/nqptp)
