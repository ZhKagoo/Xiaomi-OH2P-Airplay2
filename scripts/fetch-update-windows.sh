#!/usr/bin/env bash
# 下载 Windows 版晶晨（Amlogic）刷机工具（不随仓库分发第三方二进制）
#
#   bash scripts/fetch-update-windows.sh
#
# 产物在 firmware/tools/windows/：
#   update.exe      晶晨 update 工具（32 位，1.7.1，和 macOS 版同一个上游 khadas/utils）
#   *.dll           它自带的 9 个依赖（缺一个就 0xC0000135 直接退出，什么都不打印）
#   libusb0.dll     32 位 libusb-win32 的 DLL，update.exe 通过 AmlLibusb.dll 静态依赖它
#
# 另外还要装驱动才能认到设备：用 Zadig 给音箱的刷机设备（VID:PID 1b8e:c003）装 libusb-win32。
# 详见 docs/windows.md。
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="firmware/tools/windows"
BASE="https://raw.githubusercontent.com/khadas/utils/master/aml-flash-tool/tools/windows"
# libusb-win32 1.2.6.0 官方二进制在 SourceForge，国内不好下；这里用 GitHub 上的转存。
# 想换成自己从官方包取的文件，替换文件后把这一行的散列改掉即可。
LIBUSB0_URL="https://raw.githubusercontent.com/gmh5225/libusbk/master/redist/libusb-win32-1.2.6.0-bin/bin/x86/libusb0_x86.dll"
LIBUSB0_SHA="00caca07869b19d10b370552ac7cc2f6f2ee246fc15db11650f6cd3f4ef9b666"

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

mkdir -p "$OUT"

# MSYS2 自带的 curl 走 OpenSSL，机器上装了代理/抓包软件（Clash 之类）时会报
# "unable to get local issuer certificate"；Windows 自带的 curl.exe 走 schannel，
# 加 --ssl-no-revoke 一般能过。下载完都按固定的 SHA-256 校验，不依赖 TLS 信任链。
dl() {  # dl <url> <输出文件>
  if curl -fsSL -o "$2" "$1" 2>/dev/null; then return 0; fi
  local win_curl="${SYSTEMROOT:-/c/Windows}/System32/curl.exe"
  if [ -x "$win_curl" ]; then
    echo "（MSYS2 的 curl 证书校验失败，改用系统 curl.exe）"
    "$win_curl" -fsSL --ssl-no-revoke -o "$2" "$1" && return 0
  fi
  return 1
}

fetch() {  # fetch <文件名> <期望 sha256>
  local name=$1 want=$2 path="$OUT/$1"
  if [ -s "$path" ] && [ "$(sha256 "$path")" = "$want" ]; then
    echo "已存在且校验通过：$path"
    return 0
  fi
  echo "下载 $name …"
  dl "$BASE/$name" "$path"
  local got; got=$(sha256 "$path")
  if [ "$got" != "$want" ]; then
    echo "SHA-256 不匹配：$name"; echo "  期望：$want"; echo "  实际：$got"
    rm -f "$path"; return 1
  fi
}

# update.exe + 它自带的 9 个 DLL（散列按 khadas/utils master 上的文件算的）
while read -r name sum; do
  [ -n "$name" ] || continue
  fetch "$name" "$sum"
done <<'EOF'
update.exe        f1de686cf4ff770ee9df0acc2721e6a8195c81b556ca8894c04eb3bac7cb2caa
AmlLibusb.dll     ebc9bf6ac78550c430e321599acb8837b8e7bcf226b9887da502384ba49e24fe
AmlUsbScanX3.dll  cd0a874ad241892050b8e57f4a900df539152ce23864c9a1278f01c085835ae5
Amldbglog.dll     e32318f5c0e908be1aba034d1417650ae83647e7815153570f940a1a43373d53
UsbRomDrv.dll     228f7ff2010d0adcb64ff01bc96072eee685706540141c6d29d6a9d31a1b3917
msvcp100.dll      d769fafa2b3232de9fa7153212ba287f68e745257f1c00fafb511e7a02de7adf
msvcp140.dll      9b1cc1f69a8e3e7ef4006c38e47c1ec1122f40bfbd2c37524e03b6d189e64377
msvcr100.dll      8793353461826fbd48f25ea8b835be204b758ce7510db2af631b28850355bd18
vccorlib140.dll   9cd77163ab9a421d3512c7c95b76ef96160b341a31afe83a77a9625af0d5c517
vcruntime140.dll  0ad08f405ae930cae78a7edd1124d1e975e0c257e161d1099dbcf4cf715a2425
EOF

if [ -s "$OUT/libusb0.dll" ] && [ "$(sha256 "$OUT/libusb0.dll")" = "$LIBUSB0_SHA" ]; then
  echo "已存在且校验通过：$OUT/libusb0.dll"
else
  echo "下载 libusb0.dll …"
  dl "$LIBUSB0_URL" "$OUT/libusb0.dll"
  got=$(sha256 "$OUT/libusb0.dll")
  if [ "$got" != "$LIBUSB0_SHA" ]; then
    echo "SHA-256 不匹配：libusb0.dll"; echo "  期望：$LIBUSB0_SHA"; echo "  实际：$got"
    rm -f "$OUT/libusb0.dll"; exit 1
  fi
fi

echo
echo "完成：$OUT"
echo "自检（应该打印工具的用法）："
if command -v "$OUT/update.exe" >/dev/null 2>&1; then
  "$OUT/update.exe" 2>&1 | head -3 || true
else
  echo "  在 MSYS2 / PowerShell 里运行 $OUT\\update.exe 试试"
fi
