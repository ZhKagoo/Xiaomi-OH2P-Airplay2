#!/usr/bin/env bash
# 用持久 armv7 容器编译 shairport-sync + nqptp（目标：OH2P，glibc 2.25 / armhf）
# 第一次会初始化容器（装依赖 + 编 libplist 2.3.0），之后直接复用。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p work/dist work/apt-cache
CT=oh2p-build

[ -s work/dist/libplist.tgz ] || curl -sL -o work/dist/libplist.tgz "https://github.com/libimobiledevice/libplist/archive/refs/tags/2.3.0.tar.gz"

if ! docker ps -a --format '{{.Names}}' | grep -qx "$CT"; then
  echo "== 创建构建容器 =="
  docker run -d --name "$CT" --platform linux/arm/v7 \
    -v "$PWD/src:/src" \
    -v "$PWD/work/dist:/dist" \
    -v "$PWD/work/apt-cache:/var/cache/apt/archives" \
    debian:stretch sleep infinity >/dev/null
fi
docker start "$CT" >/dev/null 2>&1 || true

if ! docker exec "$CT" test -f /usr/local/lib/libplist-2.0.so; then
  echo "== 初始化：安装依赖 + 编译 libplist 2.3.0 =="
  docker exec "$CT" bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
sed -i "s|deb.debian.org|archive.debian.org|g; s|security.debian.org|archive.debian.org|g; /stretch-updates/d" /etc/apt/sources.list
apt-get -o Acquire::Check-Valid-Until=false update -qq
apt-get install -y --no-install-recommends \
  build-essential autoconf automake libtool pkg-config python3 python3-dev \
  libpopt-dev libconfig-dev libasound2-dev libssl-dev libsoxr-dev \
  libavcodec-dev libavformat-dev libavutil-dev libswresample-dev \
  libavahi-compat-libdnssd-dev libplist-utils libplist-dev vim-common wget ca-certificates
cd /tmp
rm -rf libplist-2.3.0
tar xzf /dist/libplist.tgz
cd libplist-2.3.0
echo "2.3.0" > .tarball-version
./autogen.sh --prefix=/usr/local --disable-cython >/dev/null 2>&1 || ./autogen.sh --prefix=/usr/local >/dev/null
make -j"$(nproc)" >/dev/null
make install >/dev/null
ldconfig
echo "== libplist 安装完成 =="
' 2>&1 | tail -15
fi

# 目标机 libuuid 1.3.0 没有 uuid_generate_sha1，给 shairport-sync 打 OpenSSL fallback
python3 - <<'PY'
p = 'src/shairport-sync/utilities/generate_device_uuid.c'
s = open(p).read()
if 'SHA_CTX' not in s:
    old = '#endif\n\n#include "definitions.h"'
    new = '''#else
#include <openssl/sha.h>
static void uuid_generate_sha1(uuid_t out, const uuid_t ns, const char *name, size_t len) {
  unsigned char digest[SHA_DIGEST_LENGTH];
  SHA_CTX ctx;
  SHA1_Init(&ctx);
  SHA1_Update(&ctx, ns, sizeof(uuid_t));
  SHA1_Update(&ctx, name, len);
  SHA1_Final(digest, &ctx);
  memcpy(out, digest, sizeof(uuid_t));
  out[6] = (out[6] & 0x0F) | 0x50; // version 5
  out[8] = (out[8] & 0x3F) | 0x80; // RFC 4122 variant
}
#endif

#include "definitions.h"'''
    assert old in s, 'uuid fallback patch: pattern not found'
    open(p, 'w').write(s.replace(old, new, 1))
    print('patched uuid fallback')
else:
    print('uuid fallback already present')
PY

echo "== 编译 shairport-sync =="
docker exec "$CT" bash -c '
set -e
cd /src/shairport-sync
autoreconf -fi >/dev/null 2>&1
./configure --with-os=linux --with-alsa --with-dns_sd --with-ffmpeg --with-soxr \
  --with-ssl=openssl --with-airplay-2 --with-metadata --with-pipe --with-stdout \
  --with-configfiles --with-systemv-startup --prefix=/usr >/tmp/configure.log 2>&1 || { tail -30 /tmp/configure.log; exit 1; }
make -j"$(nproc)" >/tmp/make.log 2>&1 || { tail -40 /tmp/make.log; exit 1; }
cp shairport-sync /dist/
echo "shairport-sync OK"
' 2>&1 | tail -40

echo "== 编译 nqptp =="
docker exec "$CT" bash -c '
set -e
cd /src/nqptp
autoreconf -fi >/dev/null 2>&1
./configure --prefix=/usr >/tmp/nq-configure.log 2>&1 || { tail -20 /tmp/nq-configure.log; exit 1; }
make -j"$(nproc)" >/tmp/nq-make.log 2>&1 || { tail -30 /tmp/nq-make.log; exit 1; }
cp nqptp /dist/
echo "nqptp OK"
' 2>&1 | tail -30

echo "== 产物 =="
ls -l work/dist/shairport-sync work/dist/nqptp
