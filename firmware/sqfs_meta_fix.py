#!/usr/bin/env python3
"""修补 unsquashfs 解出来的目录树：把 NTFS 存不下的东西交回给 mksquashfs。

Windows（MSYS2、NTFS）上 unsquashfs 建不了符号链接和设备节点：符号链接会退化成
"写一份目标内容的副本"，或者干脆跳过；权限位也可能丢。直接 mksquashfs 打回去，
镜像里的 671 个符号链接就变成实体文件、条目数也变了（build_image.sh 的核对会拦下）。

这个脚本按**官方镜像的清单**（unsquashfs -lls，metadata 是准的）做两件事：
  1. 把符号链接 / 设备节点从解出来的树里删掉，写成 mksquashfs 的 pseudo 文件；
  2. 普通文件和目录按清单里的权限位重新 chmod（顺带修好丢掉的执行位）。
这样打包出来的镜像，元数据和官方一致，只有补丁改的 8 个文件内容不同。

用法：python3 -I sqfs_meta_fix.py <官方 root.squashfs> <待打包目录> <pseudo 输出文件>
（在 Linux/macOS 上不需要跑这个脚本。）
"""
import os
import re
import shutil
import subprocess
import sys

LINE = re.compile(r"^(\S+) (\S+)\s+(\S+(?:,\s*\d+)?) \S+ \S+ squashfs-root(.*)$")


def parse(image):
    """返回 [(相对路径, 权限串, 大小字段, 链接目标)]。"""
    out = subprocess.run(["unsquashfs", "-lls", image],
                         capture_output=True, text=True, check=True).stdout
    for line in out.splitlines():
        m = LINE.match(line)
        if not m:
            continue
        mode, _owner, size, rest = m.groups()
        path, _, target = rest.partition(" -> ")
        yield path.lstrip("/"), mode, size, target


def mode_bits(mode):
    """'rwxr-xr-x' -> 0o755，处理 setuid/setgid/sticky。"""
    bits = 0
    for i, c in enumerate(mode[1:]):
        shift = 8 - i
        if c in "rwx":
            bits |= 1 << shift
        elif c == "s":
            bits |= (1 << shift) | (0o4000 if i < 3 else 0o2000)
        elif c == "S":
            bits |= 0o4000 if i < 3 else 0o2000
        elif c == "t":
            bits |= (1 << shift) | 0o1000
        elif c == "T":
            bits |= 0o1000
    return bits


def drop(path):
    if os.path.isdir(path) and not os.path.islink(path):
        shutil.rmtree(path, ignore_errors=True)
    else:
        try:
            os.remove(path)
        except OSError:
            pass


def main(image, tree, pseudo_path):
    symlinks = devices = files = dirs = 0
    pseudo = []

    for path, mode, size, target in parse(image):
        kind = mode[0]
        full = os.path.join(tree, path.replace("/", os.sep)) if path else tree
        bits = mode_bits(mode)

        if kind == "l":
            drop(full)                      # 副本或空目录，丢掉，交给 pseudo
            pseudo.append(f"{path} s {bits:o} 0 0 {target}")
            symlinks += 1
        elif kind in "cb":
            major, minor = [p.strip() for p in size.split(",")]
            drop(full)
            pseudo.append(f"{path} {kind} {bits:o} 0 0 {major} {minor}")
            devices += 1
        elif kind in "-d":
            # 文件系统上的权限位被 NTFS 磨平了（组写位基本存不住），交给 mksquashfs
            # 用 "m"（modify）直接改镜像里的元数据，不依赖 chmod 能不能成功
            if kind == "d":
                dirs += 1
            else:
                files += 1
            if path:
                pseudo.append(f"{path} m {bits:o} 0 0")

    with open(pseudo_path, "w", encoding="utf-8") as f:
        if pseudo:
            f.write("\n".join(pseudo) + "\n")

    print(f"   符号链接 {symlinks}、设备节点 {devices}、文件 {files}、目录 {dirs}")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1], sys.argv[2], sys.argv[3]))
