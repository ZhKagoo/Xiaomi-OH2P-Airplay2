# 在 Windows 上运行（构建实测；刷机/部署未真机验证）

**TL;DR (English):** Windows image build works natively. Flashing and deployment are scripted, but **not yet verified on a real speaker**. The patched image builds natively with MSYS2 (all 2117 squashfs entries — 671 symlinks, the `dev/console` node, every permission bit — match the official image except the 8 patched files). The armhf binaries come from the prebuilt bundle in Releases (`scripts/fetch-dist.sh`) — nothing needs to be compiled on Windows, because they target the speaker, not the host. Flashing uses Amlogic's `update.exe`; deployment uses MSYS2's `ssh`/`scp`/`sshpass` (or plain SSH keys). Rebuilding from source is the only step that still needs WSL2 or a Linux box.

**结论：Windows 上的镜像构建已完整跑通；刷机和部署脚本已就绪，但尚未在真实音箱上验证。**

| 步骤 | Windows 状态 |
|---|---|
| 0 环境 | ✅ 便携 MSYS2 + 几个包 |
| 1 查固件、解包、打补丁、打包、核对 | ✅ 原生，不用 WSL/Docker |
| 2 只读备份 + 刷机 | ⚠️ 工具齐了（`update.exe` + Zadig 装驱动），真机未验证 |
| 3 拿 shairport-sync + nqptp | ✅ **不用编译**：`scripts/fetch-dist.sh` 下预编译包 |
| 4 部署 | ✅ 脚本已在真实 SSH 上跑通（真机未验证） |
| 5 开机自启 | ✅ `install.sh` 一起做了 |

## 实测环境

| 项 | 值 |
|---|---|
| 系统 | Windows 11，`10.0.26300`（NTFS，非管理员账户） |
| Shell | 便携版 MSYS2（`msys2-base` 解压即用）：`bash 5.3`、`python 3.15`、`patch 2.8`、`openssl`、`squashfs-tools 4.7.5`、`openssh 10.6`、`sshpass 1.10` |
| 输入 | 官方 `mico_all_616cd9d93_1.62.2.bin`（37,822,040 字节，MD5 校验通过） |
| 产物 | `root-patched.squashfs` 32,047,104 字节（分区上限 41,943,040） |

## 实测结果

| 步骤 | 结果 |
|---|---|
| `ota_query.py` 查固件 | ✅ 示例 SN 就返回了真实 link + hash |
| `mico_extract.py` 解包 | ✅ CRC32 + MD5 通过，6 段 |
| 4 个补丁 | ✅ 干净应用，正好 8 个文件 |
| `mksquashfs` 打包 + 核对 | ✅ `条目数 2117 -> 2117`，清单里只有预期的 7 个文件变了，目录对比只有那 8 个 |
| `fetch-dist.sh` | ✅ 下载 29.4MB 预编译包，SHA-256 与 release 页一致，解出 `bin/`、`lib/`(95 个库)、`etc/`、`init.sh` |
| `install.sh` 部署 | ✅ 对真实 sshd 跑通：上传二进制/配置/95 个库 → 归位 → `chmod` → 起进程；真机未验证 |
| `update.exe` 刷机工具 | ⚠️ 能启动（1.7.1），真机刷写未验证 |

打包通过时的现场：

```
== 打包
   符号链接 671、设备节点 1、文件 1329、目录 116
== 核对：和官方系统比，只能有补丁改的 8 个文件不同
改动 bin/flash.sh / bin/ota / etc/init.d/dropbear / etc/init.d/wireless
改动 etc/inittab / etc/pam.d/common-auth / etc/rc.local / etc/shadow
完成（32047104 字节，上限 41943040）
```

## 为什么不用在 Windows 上编译

`shairport-sync` 和 `nqptp` 的产物是**给音箱跑的 armhf 程序**（armhf / glibc 2.25），跟编它的电脑是什么系统没关系。macOS 上编一次、传到 [Releases](https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2/releases)，Windows 用户直接下同一份包就行。

所以 README 的第 3 步对绝大多数人是"下载"，不是"编译"：

```bash
bash scripts/fetch-dist.sh        # v1.0.5，29.4MB，SHA-256 02b5136e…
```

只有想改源码、换 shairport-sync 版本时才需要编，那时候还是用 WSL2 或一台 Linux（要 armv7 容器），见文末。

## 完整走一遍

### 0. 环境

```powershell
# 便携 MSYS2：解压即用，不写注册表、不需要管理员
curl -L -o msys2.tar.xz https://github.com/msys2/msys2-installer/releases/download/nightly-x86_64/msys2-base-x86_64-latest.tar.xz
tar -xf msys2.tar.xz
.\msys64\usr\bin\bash.exe -lc "pacman -Sy --noconfirm; pacman -S --needed --noconfirm python patch openssl squashfs-tools ca-certificates openssh sshpass"
```

之后所有命令都在 MSYS2 的 bash 里跑。

### 1. 固件镜像（不碰音箱）

```bash
cd ~/oh2p/Xiaomi-OH2P-Airplay2
python3 -I firmware/ota_query.py '<SN>' '1.62.2'      # 拿 link 和 hash
curl -L -o work/官方包.bin '<link>'

SPEAKER_ROOT_PASSWORD='你的密码' bash firmware/build_image.sh work/官方包.bin work/build
```

产物 `work/build/root-patched.squashfs` + `boot.img.encrypt`。

> 两次构建的镜像 MD5 会不一样：符号链接和设备节点是 pseudo 定义的，时间戳用构建时间。内容和元数据一致，只差这 672 个条目的 mtime。

### 2. 只读备份 + 刷机

```bash
bash scripts/fetch-update-windows.sh    # update.exe + 9 个 DLL + libusb0.dll，全部校验
```

用 [Zadig](https://zadig.akeo.ie/) 给音箱的刷机设备（VID:PID `1b8e:c003`）装 **libusb-win32** 驱动：拔电 → 插数据线 → Zadig 勾 List All Devices → 插电（设备只出现约 1 秒，多试几次）→ Install Driver。

```powershell
cd firmware
$env:UPDATE = "tools\windows\update.exe"
bash backup_readonly.sh ..\work\backup
$env:SLOT = "0"; bash flash_slot.sh ..\work\build
```

`flash_slot.sh` 里的 `aml_wait.py` 用 pyusb + `libusb-1.0.dll`（默认路径是 macOS 的），Windows 上要 `pip install pyusb` 并设 `AML_LIBUSB`。抓不到那 1 秒窗口时可以手动重试 `update.exe identify`。

### 3. 拿二进制（不编译）

```bash
bash scripts/fetch-dist.sh
```

### 4. 部署

```bash
SPEAKER_IP=<音箱IP> SPEAKER_PW=<root密码> bash deploy/install.sh --dry-run   # 先看命令
SPEAKER_IP=<音箱IP> SPEAKER_PW=<root密码> bash deploy/install.sh
```

会传 `bin/`、`etc/`、`lib/` 到 `/data/airplay/`，把 `libdns_sd.so.1` 指到音箱系统自带的 `/usr/lib/libdns_sd.so`（**关键**，否则手机发现不了设备），再把 `init.sh` 放到 `/data/init.sh`，最后重启 `nqptp` + `shairport-sync`。

没有 `sshpass` 时会自动退回 SSH 密钥，所以也可以用密钥免密部署。

### 5. 开机自启

第 4 步已经装了 `/data/init.sh`；补丁 `04-start` 让 `/etc/rc.local` 开机执行它。

## 投送前检查（iPhone 侧）

部署完成后如果**列表里能看到音箱、但第一次点投送一直转圈然后失败（重试又能连上）**，先看 iPhone 有没有开 VPN / 代理：关掉后第一次点就能连上。原因与绕过规则见 [README「常见问题」](../README.md#常见问题)。

## 镜像构建原来会坏在哪（技术细节）

官方 `root.squashfs` 有 2117 个条目：1329 个文件、116 个目录、**671 个符号链接**、1 个设备节点。NTFS 存不了这些：MSYS2 里 `ln -s` 会退化成"复制一份内容"，权限位（尤其组写位）也表达不全。第一版直接打包的结果是：403 个链接变实体副本、266 个丢失、356 个文件丢执行位，条目数 2117→1851。

修法是不让文件系统参与元数据：[`firmware/sqfs_meta_fix.py`](../firmware/sqfs_meta_fix.py) 读官方镜像清单（`unsquashfs -lls`），把被解坏的路径删掉，然后生成 `mksquashfs` 的 pseudo 文件：

- `path s 777 0 0 <target>` 重建符号链接
- `path c 600 0 0 5 1` 重建设备节点
- `path m 775 0 0` 直接改镜像里的权限位（不依赖 `chmod` 在 NTFS 上能不能生效）

顺带把核对加严了：老版本只看"条目数变没变"，权限被磨平是看不出来的。现在会逐条比对清单里变动的路径，只放行预期的那 7 个（`etc/shadow` 长度没变，清单上看不出来，靠目录对比那张表兜）。

`firmware/tree_diff.py` 多了个可选参数：跳过清单。Windows 上符号链接解不出来，`etc/rc.d/K01wireless` 这种指向被补丁改过的文件的链接，两边"内容"必然不同，这些路径从目录对比里排除，交给镜像清单核对。

## 想自己编译（改源码才需要）

```powershell
wsl --install -d Ubuntu     # 管理员 PowerShell，装完重启
```

```bash
# 在 WSL 里，放 WSL 自己的文件系统（别放 /mnt/d，那里一样丢权限）
sudo apt update && sudo apt install -y squashfs-tools patch python3 openssl git \
  build-essential docker.io qemu-user-static binfmt-support
git clone https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2.git ~/oh2p && cd ~/oh2p
bash scripts/fetch-sources.sh
bash scripts/build-armhf.sh
```

## 这次改了什么

| 文件 | 改动 |
|---|---|
| `firmware/sqfs_meta_fix.py` | 新增。按官方清单把符号链接/设备节点/权限位交给 mksquashfs 的 pseudo 文件 |
| `firmware/build_image.sh` | Windows 下先跑修补、用 `-pf` 打包；核对加严 |
| `firmware/tree_diff.py` | 新增可选参数：跳过清单 |
| `scripts/fetch-dist.sh` | 新增。下载 Releases 里的预编译包，SHA-256 校验，解开到 `work/dist/` |
| `deploy/install.sh` | 重写：支持预编译包/自编两种来源、密码或密钥、`--dry-run`、补上 mDNS 软链和启动脚本 |
| `deploy/start-shairport.sh` | 新增。`init.sh`/`watchdog.sh` 一直在引用它，之前仓库里没有这个文件 |
| `scripts/fetch-update-windows.sh` | 新增。Windows 版刷机工具（含 `libusb0.dll`），全部固定 SHA-256 |
| `README.md` / `README.en.md` | 第 3 步改成"下预编译包"，前提里去掉了"必须 Mac" |
| `docs/windows.md` | 本文件 |

## 一句话回复提问者

> 现在 Windows 能跑通了。镜像构建（解包、打补丁、重打包 squashfs）在纯 Windows 上就能做，不需要 WSL/Docker——用 MSYS2，脚本会按官方镜像清单把 NTFS 存不下的 671 个符号链接、设备节点和权限位用 mksquashfs 的 pseudo 定义还原回去，产出的镜像和官方只差补丁改的 8 个文件。二进制不用编译：直接下 Releases 里的 armhf 包（`scripts/fetch-dist.sh`），那是给音箱编的，跟你用什么系统无关。刷机用 Windows 版 `update.exe` + Zadig 装驱动，部署用 MSYS2 的 ssh/scp 一行命令。
