# 开发记录

## 已完成（2026-12-11）

### 刷机

- [x] 查官方固件包（`ota_query.py`，1.62.2）
- [x] MD5 校验
- [x] 解包 + 打 4 个补丁（开 SSH / root / 关 OTA / init.sh）
- [x] 只读备份 6 个分区
- [x] 判断当前 slot（boot1/system1 是官方 → 刷 slot0）
- [x] 刷入 slot0，逐字节核对，切换启动参数
- [x] SSH 验证 root、`/data` 可写、OTA 已关

### 交叉编译

- [x] Debian stretch armhf 容器（glibc 2.24，目标 2.25）
- [x] libplist 2.3.0（autotools，补 `.tarball-version`）
- [x] shairport-sync 5.8.2（`--with-alsa --with-dns_sd --with-ffmpeg --with-airplay-2`）
- [x] nqptp
- [x] Linux `uuid_generate_sha1` fallback（OpenSSL SHA-1）

### 部署与验证

- [x] 二进制 + 96 个依赖库传到 `/data/airplay`
- [x] mDNS 用系统 `libdns_sd.so`（avahi 兼容层注册失败）
- [x] nqptp 监听 UDP 319/320
- [x] shairport-sync 监听 TCP 7000
- [x] iPhone 投送成功，实测延迟 1 秒内
- [x] 音量映射调到 `range=60 / max=-14dB / dasl_tapered`
- [x] 小爱语音与 AirPlay 音量互不影响
- [x] `/data/init.sh` 开机自启

## 待验证

- [ ] C 口音频输入（UAC2Gadget）与 AirPlay 是否互不影响
- [x] 断电重启后自启（已验证）
- [ ] 长时间播放稳定性

## 可选需求

- [x] 小爱说话时自动 duck AirPlay 音量（`deploy/duck.sh`：监控 `mico_aivs_lab` CPU，`airplay_vol` 85% 双阈值滞回）
- [x] 超级小爱（MiMo）长回答响度补偿（`SpeakStream` / 流式 TTS 源音频比普通回答小约 6 dB；播放时临时把 `mysoftvol` +30 级 = +6 dB，见 `deploy/duck.sh`）

## 踩过的坑

| 问题 | 解决 |
|---|---|
| 缺 `plistutil` / `xxd` | `libplist-utils` / `vim-common` |
| stretch 的 libplist 1.12 太老 | 源码编译 2.3.0 |
| GitHub 归档没有 `CMakeLists.txt` | libplist 2.3.0 用 autotools，不是 cmake |
| 归档缺 `.tarball-version` | `echo 2.3.0 > .tarball-version` |
| libplist 要 Python | `python3` + `python3-dev` |
| 缺 libsodium / libgcrypt / uuid | `libsodium-dev` / `libgcrypt20-dev` / `uuid-dev` |
| `uuid_generate_sha1` 未定义 | 给 Linux 加 OpenSSL fallback |
| scp 报 sftp-server 不存在 | `scp -O`（旧协议） |
| SSH 后台进程被杀 | 用 `start-stop-daemon -S -b` |
| avahi 兼容层 mDNS 注册失败（-65537） | 改用系统 `libdns_sd.so` |
| 手机一格音量太响 | `volume_max_db` 逐级降到 -14.0 |
| macOS 新版 OpenSSH 与 dropbear 2017.75 在 KEX 阶段被断开 | 用 paramiko（允许 ssh-rsa host key + legacy KEX）连；旧 OpenSSH 客户端也可 |
