#!/usr/bin/env bash
# 拉取第三方源码到 src/（已在 .gitignore 中）
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p src
[ -d src/shairport-sync ] || git clone --depth 1 https://github.com/mikebrady/shairport-sync.git src/shairport-sync
[ -d src/nqptp ] || git clone --depth 1 https://github.com/mikebrady/nqptp.git src/nqptp
echo "done: src/shairport-sync, src/nqptp"
