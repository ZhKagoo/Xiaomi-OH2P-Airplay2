#!/usr/bin/env bash
# 部署 shairport-sync + nqptp 到 OH2P 的 /data/airplay
#
#   SPEAKER_IP=<音箱IP> [SPEAKER_PW=<root密码>] [SPEAKER_USER=root] [SPEAKER_PORT=22] \
#     bash deploy/install.sh [--dry-run]
#
# 二进制从哪来（二选一）：
#   - 官方预编译包：bash scripts/fetch-dist.sh   （推荐；Windows 上也不用编译）
#   - 自己编：       bash scripts/build-armhf.sh
#
# 密码：SPEAKER_PW，或 work/root-password.txt；都没有就走 SSH 密钥。
# 有 sshpass 就用它（macOS: brew install hudochenkov/sshpass/sshpass；MSYS2: pacman -S sshpass）。
set -euo pipefail
cd "$(dirname "$0")/.."

IP=${SPEAKER_IP:-}
USER=${SPEAKER_USER:-root}
PORT=${SPEAKER_PORT:-22}
DRY=0
for a in "$@"; do
  case "$a" in
    --dry-run|-n) DRY=1 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "未知参数：$a"; exit 1 ;;
  esac
done
[ -n "$IP" ] || { echo "要指定 SPEAKER_IP=<音箱IP>"; exit 1; }

DIST=work/dist
BIN="$DIST/bin"
[ -f "$BIN/shairport-sync" ] || BIN="$DIST"
for f in shairport-sync nqptp; do
  [ -f "$BIN/$f" ] || { echo "缺少 $BIN/$f —— 先跑 scripts/fetch-dist.sh 或 scripts/build-armhf.sh"; exit 1; }
done
[ -d "$DIST/lib" ] || { echo "缺少 $DIST/lib"; exit 1; }
# 启动脚本：预编译包在 bin/ 里；自己编的话用 deploy/ 里的
SH=$BIN
[ -f "$SH/start-shairport.sh" ] || SH=deploy
for f in start-shairport.sh start-nqptp.sh watchdog.sh; do
  [ -f "$SH/$f" ] || { echo "缺少 $SH/$f"; exit 1; }
done

REMOTE=/data/airplay
PW=${SPEAKER_PW:-}
if [ -z "$PW" ] && [ -f work/root-password.txt ]; then PW=$(cat work/root-password.txt); fi

SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa
          -o ConnectTimeout=10 -o LogLevel=ERROR)
SCP_OPTS=("${SSH_OPTS[@]}" -O)   # dropbear 一般没有 sftp-server，只能走 legacy scp

if [ -n "$PW" ] && command -v sshpass >/dev/null; then
  SSH=(sshpass -p "$PW" ssh "${SSH_OPTS[@]}")
  SCP=(sshpass -p "$PW" scp "${SCP_OPTS[@]}")
  echo "== 认证：密码（sshpass）"
else
  [ -n "$PW" ] && echo "== 认证：有密码但没装 sshpass，只能用密钥"
  [ -z "$PW" ] && echo "== 认证：SSH 密钥"
  SSH=(ssh -o BatchMode=yes "${SSH_OPTS[@]}")
  SCP=(scp "${SCP_OPTS[@]}")
fi

rsh() {  # rsh <远程命令>
  if [ "$DRY" = 1 ]; then printf "  [dry-run] ssh -p %s %s@%s '%s'\n" "$PORT" "$USER" "$IP" "$1"; return 0; fi
  "${SSH[@]}" -p "$PORT" "$USER@$IP" "$1"
}
up() {   # up <本地文件...> —— 先传到 $REMOTE/tmp，再在远端归位
  if [ "$DRY" = 1 ]; then printf '  [dry-run] scp %s -> %s@%s:%s/tmp\n' "$*" "$USER" "$IP" "$REMOTE"; return 0; fi
  "${SCP[@]}" -P "$PORT" "$@" "$USER@$IP:$REMOTE/tmp/"
}

echo "== 目标：$USER@$IP:$REMOTE（端口 $PORT）"
rsh "mkdir -p $REMOTE/bin $REMOTE/lib $REMOTE/etc $REMOTE/tmp"

echo "== 传二进制和启动脚本"
up "$BIN/shairport-sync" "$BIN/nqptp" "$SH/start-shairport.sh" "$SH/start-nqptp.sh" "$SH/watchdog.sh" "$SH/duck.sh"
rsh "cd $REMOTE/tmp && mv -f shairport-sync nqptp start-shairport.sh start-nqptp.sh watchdog.sh duck.sh $REMOTE/bin/ && chmod +x $REMOTE/bin/*"

echo "== 传配置"
if [ -f "$DIST/etc/shairport-sync.conf" ]; then up "$DIST/etc/shairport-sync.conf"
else up deploy/shairport-sync.conf; fi
rsh "mv -f $REMOTE/tmp/shairport-sync.conf $REMOTE/etc/"
# AirPlay 独立音量层（duck 用）；用 ALSA_CONFIG_PATH 指向它，不改系统只读配置
if [ -f "$DIST/asound.conf" ]; then up "$DIST/asound.conf"
else up deploy/asound.conf; fi
rsh "mv -f $REMOTE/tmp/asound.conf $REMOTE/asound.conf"

echo "== 传依赖库（$(ls "$DIST/lib" | wc -l | tr -d ' ') 个）"
if [ "$DRY" = 1 ]; then
  printf '  [dry-run] scp %s/lib/* -> %s@%s:%s/lib/\n' "$DIST" "$USER" "$IP" "$REMOTE"
else
  "${SCP[@]}" -P "$PORT" "$DIST/lib/"* "$USER@$IP:$REMOTE/lib/"
fi
# 重要：mDNS 要用音箱系统自带的 libdns_sd（mDNSResponder），包里的 avahi 兼容层不行
rsh "ln -sf /usr/lib/libdns_sd.so $REMOTE/lib/libdns_sd.so.1 || echo '警告：mDNS 软链失败，检查 /usr/lib/libdns_sd.so'"

echo "== 开机自启脚本"
if [ -f "$DIST/init.sh" ]; then up "$DIST/init.sh"; else up deploy/init.sh; fi
rsh "mv -f $REMOTE/tmp/init.sh /data/init.sh && chmod +x /data/init.sh"

echo "== 重启 nqptp + shairport-sync"
rsh "pkill -f $REMOTE/bin/nqptp 2>/dev/null; pkill -f $REMOTE/bin/shairport-sync 2>/dev/null; pkill -f $REMOTE/bin/duck.sh 2>/dev/null; sleep 1; true"
rsh "cd $REMOTE && LD_LIBRARY_PATH=$REMOTE/lib nohup $REMOTE/bin/nqptp >$REMOTE/nqptp.log 2>&1 & sleep 2; pgrep -f $REMOTE/bin/nqptp >/dev/null && echo nqptp-running || echo nqptp-failed"
rsh "cd $REMOTE && LD_LIBRARY_PATH=$REMOTE/lib nohup $REMOTE/bin/start-shairport.sh >/dev/null 2>&1 & sleep 3; pgrep -f $REMOTE/bin/shairport-sync >/dev/null && echo shairport-running || echo shairport-failed"
rsh "cd $REMOTE && nohup $REMOTE/bin/duck.sh >/dev/null 2>&1 & sleep 1; pgrep -f $REMOTE/bin/duck.sh >/dev/null && echo duck-running || echo duck-failed"
rsh "tail -n 5 $REMOTE/shairport.log 2>/dev/null || true"

echo
echo "完成。iPhone 的 AirPlay 列表里应该能看到音箱；看不到就看 $REMOTE/shairport.log。"
