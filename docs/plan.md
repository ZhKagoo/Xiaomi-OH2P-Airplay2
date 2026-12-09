# 前期准备记录

## 已完成（Mac 上）

- [x] Homebrew：`squashfs`、`libusb`、`libusb-compat`、`zig`、`rustup`
- [x] Amlogic `update` 工具 1.7.5，SHA-256 `19f37cc1…3c949b30` 与项目一致
- [x] Python venv + `pyusb`（本项目 `.venv/`）
- [x] 刷机脚本与补丁（`firmware/`，源自 zongzhu-bot）
- [x] shairport-sync 5.6.3、nqptp 源码（`scripts/fetch-sources.sh`）

## 待 Pro 到货

- [ ] 记录固件版本与 SN（底部标签）
- [ ] `ota_query.py` 查官方固件包
- [ ] `build_image.sh` 解包打补丁（零风险）
- [ ] 只读备份 6 个分区
- [ ] 刷 A/B 的一边
- [ ] SSH 验证 root / 可写 /data
- [ ] 交叉编译 shairport-sync + nqptp（需要 OH2P 的 sysroot）
- [ ] ALSA 共存方案（dmix / PipeWire）
- [ ] 开机自启（/data/init.sh）

## 依赖清单（shairport-sync）

`libpopt`、`libconfig`、`ALSA`、`avahi`、`openssl`、`libsoxr`、`ffmpeg`

## 风险

- 刷机变砖（A/B 有退路）
- 保修
- 交叉编译 + ALSA 共存未验证
