#!/bin/sh
# nqptp / shairport-sync 进程看护：崩了自动拉起
export LD_LIBRARY_PATH=/data/airplay/lib
LOG=/data/airplay/watchdog.log

while true; do
  if ! pgrep -f "/data/airplay/bin/nqptp" >/dev/null 2>&1; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') nqptp down, restart" >>"$LOG"
    start-stop-daemon -S -b -m -p /data/airplay/nqptp.pid -x /data/airplay/bin/start-nqptp.sh
    sleep 3
  fi

  if ! pgrep -f "/data/airplay/bin/shairport-sync" >/dev/null 2>&1; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') shairport down, restart" >>"$LOG"
    start-stop-daemon -S -b -m -p /data/airplay/shairport.pid -x /data/airplay/bin/start-shairport.sh
  fi

  sleep 20
done
