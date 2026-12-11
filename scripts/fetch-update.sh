#!/usr/bin/env bash
# 下载 Amlogic update 刷机工具（不随仓库分发第三方二进制）
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p firmware/tools

URL="https://raw.githubusercontent.com/khadas/utils/master/aml-flash-tool/tools/macos/update"
SHA256="19f37cc129d061512c24bffbbad3a51355d976c12d6091366fe7dfce3c949b30"
OUT="firmware/tools/update"

if [ -x "$OUT" ] && [ "$(shasum -a 256 "$OUT" | awk '{print $1}')" = "$SHA256" ]; then
  echo "已存在且校验通过：$OUT"
  exit 0
fi

echo "下载 update 工具..."
curl -sL -o "$OUT" "$URL"
chmod +x "$OUT"

ACTUAL=$(shasum -a 256 "$OUT" | awk '{print $1}')
if [ "$ACTUAL" != "$SHA256" ]; then
  echo "SHA-256 不匹配！"
  echo "  期望：$SHA256"
  echo "  实际：$ACTUAL"
  rm -f "$OUT"
  exit 1
fi
echo "校验通过：$OUT"
