#!/usr/bin/env bash
# 部署 shairport-sync + nqptp 到 OH2P 的 /data/airplay
set -euo pipefail
cd "$(dirname "$0")/.."

SPEAKER_IP="${SPEAKER_IP:-192.168.1.100}"
PW="$(cat work/root-password.txt)"
SSH="sshpass -p $PW ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa root@$SPEAKER_IP"
SCP="sshpass -p $PW scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa"

[ -x work/dist/shairport-sync ] || { echo "缺少 work/dist/shairport-sync"; exit 1; }
[ -x work/dist/nqptp ] || { echo "缺少 work/dist/nqptp"; exit 1; }

echo "== 目标目录 =="
$SSH 'mkdir -p /data/airplay/bin /data/airplay/lib /data/airplay/etc'

echo "== 传二进制 =="
$SCP work/dist/shairport-sync work/dist/nqptp "root@$SPEAKER_IP:/data/airplay/bin/"

echo "== 传配置 =="
$SCP deploy/shairport-sync.conf "root@$SPEAKER_IP:/data/airplay/etc/"

echo "== 收集并传依赖库 =="
LIBS=$(docker run --rm --platform linux/arm/v7 -v "$PWD/work/dist:/dist" debian:stretch bash -c \
  'apt-get -qq -o Acquire::Check-Valid-Until=false update >/dev/null 2>&1; apt-get -qq -y --no-install-recommends install libpopt0 libssl1.1 libsoxr0 libavcodec57 libavformat57 libavutil55 libswresample2 >/dev/null 2>&1; ldd /dist/shairport-sync /dist/nqptp 2>/dev/null | awk "/=> \\// {print \$3}" | sort -u | grep -vE "libc\\.so|libm\\.so|libpthread|libdl\\.so|librt\\.so|ld-linux"' 2>/dev/null || true)
mkdir -p work/dist/lib
for l in $LIBS; do [ -f "$l" ] && cp -n "$l" work/dist/lib/ || true; done
if [ -n "$(ls -A work/dist/lib 2>/dev/null)" ]; then
  $SCP work/dist/lib/* "root@$SPEAKER_IP:/data/airplay/lib/"
fi

echo "== 启动 nqptp =="
$SSH 'pkill -f "/data/airplay/bin/nqptp" 2>/dev/null || true; sleep 1; nohup /data/airplay/bin/nqptp >/data/airplay/nqptp.log 2>&1 & sleep 2; pgrep -f /data/airplay/bin/nqptp >/dev/null && echo nqptp-running || echo nqptp-failed'

echo "== 启动 shairport-sync =="
$SSH 'pkill -f "/data/airplay/bin/shairport-sync" 2>/dev/null || true; sleep 1; LD_LIBRARY_PATH=/data/airplay/lib nohup /data/airplay/bin/shairport-sync -c /data/airplay/etc/shairport-sync.conf >/data/airplay/shairport.log 2>&1 & sleep 3; pgrep -f /data/airplay/bin/shairport-sync >/dev/null && echo shairport-running || echo shairport-failed; tail -5 /data/airplay/shairport.log 2>/dev/null'
