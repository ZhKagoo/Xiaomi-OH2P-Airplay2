# Xiaomi Smart Speaker Pro (OH2P) · Native AirPlay 2

Turn a **Xiaomi Smart Speaker Pro (model OH2P)** into a native **AirPlay 2** receiver by flashing a patched firmware and running `shairport-sync` on the speaker itself — while keeping every original Xiaoai (小爱) feature.

> ⚠️ **This is a hardware-modification-grade procedure.** It voids the warranty and carries a brick risk. Only verified on OH2P firmware **1.62.2**. Read the [Risks](#risks) section first.

[中文说明](README.md)

## What you get

| Item | Result |
|---|---|
| AirPlay 2 | ✅ Works from iPhone / Mac |
| Latency | Under **1 second** in practice (AirPlay 2 buffered mode) |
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

**Other models/firmware are untested — do not blindly copy.** The whole procedure was only performed on **macOS (Apple Silicon)**. **The image build also works on Windows** (MSYS2 with `python/patch/openssl/squashfs-tools`; the script restores the symlinks, device node and permission bits that NTFS cannot store, using the official image's listing). Binaries come straight from the prebuilt bundle in Releases — **nothing needs to be compiled on Windows**; rebuilding from source still needs WSL2 or a Linux box. See [docs/windows.md](docs/windows.md).

## Risks

- **Brick risk.** Only one A/B slot is written, the other stays stock, so you can boot back; but flashing tools, USB cables and power loss can still go wrong. **Use at your own risk.**
- **Warranty void.**
- **Auto-update disabled.** Official OTA will not install; to upgrade you must switch back to the stock slot and re-patch.
- **Do not redistribute the Xiaomi firmware.** It is proprietary; this repo contains only the download script.
- **Not affiliated with Xiaomi or Apple.** `shairport-sync` is an independent reverse-engineered implementation; future iOS compatibility is not guaranteed.

## Prerequisites

- Xiaomi Smart Speaker Pro (OH2P), firmware 1.62.2
- A host running **macOS, Windows or Linux** (for Windows see [docs/windows.md](docs/windows.md))
- A **data-capable USB-C cable**
- Speaker on the same LAN as the host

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

### 3. Get shairport-sync + nqptp (no compilation needed)

```bash
bash scripts/fetch-dist.sh     # downloads the prebuilt armhf bundle (29 MB), SHA-256 checked
```

The bundle lives in [Releases](https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2/releases) and unpacks into `work/dist/`. These are **armhf binaries for the speaker**, independent of your host OS: the copy built on macOS and the copy downloaded on Windows are the same thing — no need to rebuild on your own machine.

Only rebuild if you change the sources:

```bash
bash scripts/fetch-sources.sh
bash scripts/build-armhf.sh
```

Uses an armv7 Debian stretch container; the first run also builds `libplist 2.3.0`.

### 4. Deploy to the speaker

```bash
SPEAKER_IP=<speaker-ip> SPEAKER_PW=<root-password> bash deploy/install.sh
# add --dry-run to see the commands first
```

Copies binaries, config and ~95 shared libraries to `/data/airplay/`, points mDNS at the system `libdns_sd`, then starts `nqptp` and `shairport-sync`. The password can also go in `work/root-password.txt`; without `sshpass` the script uses SSH keys.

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

## Xiaoai ducking & long-answer loudness compensation

`deploy/duck.sh` (installed by `deploy/install.sh` and started from `init.sh`) does two independent things:

### 1. AirPlay ducking

Every 0.5 s, `duck.sh` samples the CPU-time delta of `mico_aivs_lab` (the Xiaoai voice service) and uses two-threshold hysteresis to decide whether Xiaoai is talking:

- **Enter**: delta > 6 → lower `airplay_vol` to **85%** (the higher threshold avoids false triggers from idle spikes)
- **Hold**: while ducked, delta > 2 keeps it ducked (this covers the phase where Xiaoai is listening to you) and resets the quiet counter
- **Exit**: four consecutive samples with delta ≤ 2 (about 2 s) → restore 100%

AirPlay has its own `airplay_vol` softvol (`pcm.airplay` in `deploy/asound.conf`), so Xiaoai's own volume is never touched. The system partition is read-only, so the shairport start script loads this config with `ALSA_CONFIG_PATH=/data/airplay/asound.conf`.

### 2. Super Xiaoai (MiMo) long-answer loudness compensation

Short Xiaoai replies play a pre-synthesised `tts_token` clip (peak 0 dBFS), while Super Xiaoai / MiMo long answers use the `SpeakStream` / `stream_tts_async_url` streaming TTS, whose source audio is about 6 dB quieter (measured: peak -6.2 dBFS, RMS 7.8 dB lower). This is a Xiaomi cloud TTS loudness difference, not a ducking side effect. While a `SpeakStream` answer is playing, `duck.sh` temporarily raises `mysoftvol` by 30 steps (+6 dB; softvol is 0.2 dB/step) and restores the previous value as soon as playback ends or a normal `Speak` answer starts.

Log: `/data/airplay/duck.log` (`duck` / `restore` / `stream boost` / `stream boost restore`).

## Troubleshooting

### First AirPlay tap spins and fails when the iPhone has a VPN / proxy enabled

**Symptom**: the speaker shows up in the AirPlay list, but the first tap spins for tens of seconds and fails (falling back to the phone); tapping again usually connects instantly. The speaker itself is healthy — mDNS answers, port 7000, pair-setup and PTP all respond in milliseconds, and a packet capture shows the iPhone never sends a TCP packet to the speaker during the failed attempt.

**Cause**: with a VPN / proxy enabled on the iPhone (including the Wi-Fi HTTP proxy pointing at Clash/FlClash on a computer), iOS stalls the AirPlay connection. Turning the VPN/proxy off makes the first tap work. Apple also warns that VPNs, proxies and third-party security software can break AirPlay and Continuity.

**Fix**: turn the VPN/proxy off while casting, or make it bypass the local network. Clash/mihomo's rule mode does **not** bypass LAN automatically — add DIRECT rules at the very top of your rule list:

```yaml
- DOMAIN-SUFFIX,local,DIRECT
- IP-CIDR,192.168.0.0/16,DIRECT,no-resolve
- IP-CIDR,10.0.0.0/8,DIRECT,no-resolve
- IP-CIDR,172.16.0.0/12,DIRECT,no-resolve
- IP-CIDR6,fe80::/10,DIRECT,no-resolve
- IP-CIDR6,fc00::/7,DIRECT,no-resolve
- IP-CIDR6,2409:8a2b::/32,DIRECT,no-resolve   # replace with your ISP's IPv6 prefix
```

If you use fake-ip DNS, also add `+.local` to `dns.fake-ip-filter`. Proxy apps such as FlClash also have a "LAN direct / bypass private addresses" toggle — turn it on.

**Real-world case (FlClash as the iPhone's Wi-Fi proxy)**: the subscription rules did contain LAN DIRECT entries, but they sat at the very end of 500+ rules, only covered `fe80::/10` (no global IPv6), and the fake-ip DNS filter did not exclude `.local` — so the first AirPlay tap stalled while the proxy was on. With the DIRECT rules above moved to the top, `+.local` in the fake-ip filter, and FlClash's "bypass private addresses" enabled, the first tap connects instantly even with the VPN/proxy on.

> Quick check: with the VPN/proxy off, the first tap connects immediately — that's the cause; nothing needs to change on the speaker.

### The speaker disappears from the AirPlay list after a router reboot

When the router reboots, Xiaomi's `mdnsd` is restarted and loses the AirPlay mDNS registration. Since v1.0.4, `watchdog.sh` detects the change and restarts shairport to re-register within 20 s, plus a daily 05:00 refresh. Check `/data/airplay/watchdog.log` for `re-register AirPlay`.

## Known limitations

- `uuid_generate_sha1` does not exist in the target's libuuid 1.3.0; the build script patches a Linux OpenSSL SHA-1 fallback.
- ~96 shared libraries (~59 MB) live in `/data/airplay/lib` and are loaded via `LD_LIBRARY_PATH`.
- mDNS must use the **system `libdns_sd.so`** (mDNSResponder), not the container's avahi compatibility layer.
- An official OTA wipes the patch (SSH/root), requiring a re-flash.

## Layout

```
firmware/   flashing scripts & patches (from zongzhu-bot, MIT)
deploy/     deploy script, shairport-sync config, init.sh
scripts/    cross-compilation, source fetching, prebuilt bundle & flashing tool downloads
docs/       development notes, Windows test report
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
