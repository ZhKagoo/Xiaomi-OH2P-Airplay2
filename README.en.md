# Xiaomi Smart Speaker Pro (OH2P) · Native AirPlay 2

Turn a **Xiaomi Smart Speaker Pro (model OH2P)** into a native **AirPlay 2** receiver by flashing a patched firmware and running `shairport-sync` on the speaker itself — while keeping every original Xiaoai (小爱) feature.

> ⚠️ **This is a hardware-modification-grade procedure.** It voids the warranty and carries a brick risk. Only verified on OH2P firmware **1.62.2**. Read the [Risks](#risks) section first.

[中文说明](README.md)

## What you get

| Item | Result |
|---|---|
| AirPlay 2 | ✅ Works from iPhone / Mac |
| Latency | ~0.5 s (AirPlay 2 buffered mode), subjectively "almost none" |
| Volume | Adjustable from the iPhone; tuned so the first notch is not deafening |
| Xiaoai features | ✅ Voice, music, Bluetooth, DLNA all kept |
| Audio coexistence | AirPlay and Xiaoai share the ALSA `dmix` mixer |
| USB-C audio input | ⚠️ Not tested whether it interferes with AirPlay |
| Boot autostart | ✅ Survives power cycle (verified) |

## How it works

```
                    ┌─ Xiaoai voice/music ──> ALSA Playback ──┐
iPhone ──Wi-Fi──> shairport-sync ──> ALSA dmixer ────────────┴──> ACM8625P ──> speaker
         AirPlay 2       ▲
                         │ PTP clock
                      nqptp
```

- The firmware patches only one side of the A/B partition; the other side keeps the stock system as a fallback.
- The patch opens SSH, sets a root password, disables OTA, and runs `/data/init.sh` on boot.
- `shairport-sync` outputs to ALSA `dmixer`, sharing the amplifier with Xiaoai.

## Verified environment

| Item | Value |
|---|---|
| Speaker | Xiaomi Smart Speaker Pro (**OH2P**) |
| Firmware | **1.62.2** |
| Userland | armhf 32-bit, glibc 2.25 |
| Build host | Debian stretch armhf (Docker) |
| shairport-sync | 5.8.2 (AirPlay 2) |
| nqptp | latest |
| Host OS | macOS (Apple Silicon) |

**Other models/firmware are untested — do not blindly copy.** The whole procedure was only performed on **macOS (Apple Silicon)**; **Windows is untested**.

## Risks

- **Brick risk.** Only one A/B slot is written, the other stays stock, so you can boot back; but flashing tools, USB cables and power loss can still go wrong. **Use at your own risk.**
- **Warranty void.**
- **Auto-update disabled.** Official OTA will not install; to upgrade you must switch back to the stock slot and re-patch.
- **Do not redistribute the Xiaomi firmware.** It is proprietary; this repo contains only the download script.
- **Not affiliated with Xiaomi or Apple.** `shairport-sync` is an independent reverse-engineered implementation; future iOS compatibility is not guaranteed.

## Prerequisites

- Xiaomi Smart Speaker Pro (OH2P), firmware 1.62.2
- macOS (Apple Silicon) and a **data-capable USB-C cable**
- Speaker on the same LAN as the Mac

## Steps

### 0. Prepare the host

```bash
brew install squashfs libusb libusb-compat zig
python3 -m venv .venv
.venv/bin/pip install pyusb
bash scripts/fetch-update.sh   # downloads the Amlogic update tool + SHA-256 check
```

### 1. Zero-risk validation (does not touch the speaker)

```bash
cd firmware
python3 ota_query.py '<SN>' '<version>'      # e.g. '12345/A1B234567' '1.62.2'
# download the official package from the returned link and verify its hash
bash build_image.sh <official.bin> ../work/build
```

`build_image.sh` unpacks the package, applies the four patches and repacks it, asserting that only 8 files differ. Everything happens on the host.

### 2. Read-only backup + flash

Determine which slot is currently active (compare the backup with the official image), then flash the **other** slot:

```bash
cd firmware
export UPDATE=tools/update
export PYTHON=../.venv/bin/python

bash backup_readonly.sh ../work/backup
SLOT=0 bash flash_slot.sh ../work/build
```

When prompted: unplug power, run the script, plug power back in.

### 3. Cross-compile shairport-sync + nqptp

```bash
bash scripts/fetch-sources.sh
bash scripts/build-armhf.sh
```

Uses an armv7 Debian stretch container; the first run also builds `libplist 2.3.0`. Output lands in `work/dist/`.

### 4. Deploy to the speaker

```bash
SPEAKER_IP=<speaker-ip> bash deploy/install.sh
```

Copies binaries, config and ~96 shared libraries to `/data/airplay/`, then starts `nqptp` and `shairport-sync`.

### 5. Autostart

```bash
scp -O deploy/init.sh root@<speaker-ip>:/data/init.sh
ssh root@<speaker-ip> 'chmod +x /data/init.sh'
```

Patch `04-start` already makes `/etc/rc.local` run `/data/init.sh` on boot.

## Volume tuning

`deploy/shairport-sync.conf`:

```
volume_range_db = 60;
volume_max_db = -14.0;
volume_control_profile = "dasl_tapered";
```

## Known limitations

- `uuid_generate_sha1` does not exist in the target's libuuid 1.3.0; the build script patches a Linux OpenSSL SHA-1 fallback.
- ~96 shared libraries (~59 MB) live in `/data/airplay/lib` and are loaded via `LD_LIBRARY_PATH`.
- mDNS must use the **system `libdns_sd.so`** (mDNSResponder), not the container's avahi compatibility layer.
- An official OTA wipes the patch (SSH/root), requiring a re-flash.

## Layout

```
firmware/   flashing scripts & patches (from zongzhu-bot, MIT)
deploy/     deploy script, shairport-sync config, init.sh
scripts/    cross-compilation & source fetching
docs/       development notes
```

## Credits

| Project | Purpose | License |
|---|---|---|
| [Liu-zhongxian/zongzhu-bot](https://github.com/Liu-zhongxian/zongzhu-bot/tree/main/zongzhu-speaker) | Flashing scripts & patches | MIT |
| [coderzc/open-xiaoai](https://github.com/coderzc/open-xiaoai) | Original patch source | MIT |
| [mikebrady/shairport-sync](https://github.com/mikebrady/shairport-sync) | AirPlay 2 receiver | GPL-3.0 |
| [mikebrady/nqptp](https://github.com/mikebrady/nqptp) | PTP clock | GPL-3.0 |
| [khadas/utils](https://github.com/khadas/utils) | Amlogic `update` tool | see upstream |

Special thanks to **Mike Brady** and all Shairport Sync contributors.

## License

MIT. Third-party components keep their own licenses.

## Disclaimer

Not affiliated with Xiaomi or Apple. Flashing carries a brick risk and voids the warranty. The author is not responsible for any damage.
