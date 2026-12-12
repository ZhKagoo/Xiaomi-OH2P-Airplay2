#!/usr/bin/env bash
# 下载官方预编译包（shairport-sync + nqptp + 依赖库），省掉第 3 步的交叉编译。
#
#   bash scripts/fetch-dist.sh [版本]
#
# 产物在 work/dist/：
#   bin/shairport-sync  bin/nqptp  bin/start-*.sh  bin/watchdog.sh
#   lib/*.so*           etc/shairport-sync.conf    init.sh
#
# 包是在 macOS 上编的，但目标是音箱（armhf / glibc 2.25），和主机是什么系统无关：
# Windows 上不需要重新编译，直接下这个包就行。只有想改源码时才需要自己编（见 README 第 3 步）。
set -euo pipefail
cd "$(dirname "$0")/.."

VER=${1:-v1.0.2}
NAME="oh2p-airplay2-${VER#v}-armhf"
URL="https://github.com/ZhKagoo/Xiaomi-OH2P-Airplay2/releases/download/$VER/$NAME.tar.gz"
# 1.0.2 的 SHA-256（换了版本记得一起改）
SHA256=5c1bf8aecb33c0b2f4dcdb0f1722a5ffe16984769a646760fb11432f3f255cbd

mkdir -p work
TGZ="work/$NAME.tar.gz"

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# MSYS2 自带的 curl 走 OpenSSL，装了代理（Clash 之类）的机器会报根证书错误；
# 退回 Windows 的 curl.exe 并跳过吊销检查（下载后都按固定散列校验，不依赖 TLS 信任链）。
dl() {
  if curl -fsSL -o "$2" "$1" 2>/dev/null; then return 0; fi
  local win_curl="${SYSTEMROOT:-/c/Windows}/System32/curl.exe"
  if [ -x "$win_curl" ]; then
    echo "（curl 证书校验失败，改用系统 curl.exe）"
    "$win_curl" -fsSL --ssl-no-revoke -o "$2" "$1" && return 0
  fi
  return 1
}

if [ -s "$TGZ" ] && [ "$(sha256 "$TGZ")" = "$SHA256" ]; then
  echo "已有且校验通过：$TGZ"
else
  echo "下载 $URL"
  dl "$URL" "$TGZ" || { echo "下载失败"; exit 1; }
  got=$(sha256 "$TGZ")
  [ "$got" = "$SHA256" ] || { echo "SHA-256 不匹配"; echo "  期望 $SHA256"; echo "  实际 $got"; rm -f "$TGZ"; exit 1; }
  echo "校验通过"
fi

echo "== 解包到 work/dist"
rm -rf work/dist
mkdir -p work/dist
# 包里带 macOS 的 AppleDouble 垃圾（._*）和 xattr，过滤掉
tar xzf "$TGZ" -C work/dist --strip-components=1 --exclude='._*' --no-same-owner 2>/dev/null \
  || tar xzf "$TGZ" -C work/dist --strip-components=1 --exclude='._*'

chmod +x work/dist/bin/* work/dist/init.sh 2>/dev/null || true
echo "== 内容"
ls -1 work/dist
echo "   lib: $(ls work/dist/lib | wc -l | tr -d ' ') 个库"
