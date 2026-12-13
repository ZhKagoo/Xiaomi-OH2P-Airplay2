#!/bin/sh
# nqptp / shairport-sync 进程看护 + mDNS 广播自愈
#
# 背景：系统里的 mdnsd 被 procd 重启后（例如夜间网络波动、pns refresh），
# shairport-sync 的 AirPlay 广播会丢失，iPhone/Mac 的 AirPlay 列表里就看不到
# 音箱了。shairport-sync 不会自动重新注册，所以这里监控 mdnsd 进程/网卡状态，
# 一有变化就重启 shairport 重新注册；另外每天凌晨 5 点做一次兜底刷新。
export LD_LIBRARY_PATH=/data/airplay/lib
LOG=/data/airplay/watchdog.log
STATE=/data/airplay/.mdns_state
DAILY=/data/airplay/.daily_refresh
LASTREREG=/data/airplay/.last_rereg

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"; }

restart_shairport() {
  start-stop-daemon -K -p /data/airplay/shairport.pid 2>/dev/null
  sleep 1
  start-stop-daemon -S -b -m -p /data/airplay/shairport.pid -x /data/airplay/bin/start-shairport.sh
}

mdns_state() {
  boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
  pid=$(pidof mdnsd 2>/dev/null | awk '{print $1}')
  st=""
  [ -n "$pid" ] && st=$(awk '{print $22}' "/proc/$pid/stat" 2>/dev/null)
  ip=$(ip -4 addr show wlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p' | head -1)
  echo "$boot|$pid|$st|$ip"
}

while true; do
  # 进程看护
  if ! pgrep -f "/data/airplay/bin/nqptp" >/dev/null 2>&1; then
    log "nqptp down, restart"
    start-stop-daemon -S -b -m -p /data/airplay/nqptp.pid -x /data/airplay/bin/start-nqptp.sh
    sleep 3
  fi

  if ! pgrep -f "/data/airplay/bin/shairport-sync" >/dev/null 2>&1; then
    log "shairport down, restart"
    restart_shairport
  fi

  # mdnsd / 网卡变化 => AirPlay 广播失效，重启 shairport 重新注册
  cur=$(mdns_state)
  if [ -f "$STATE" ]; then
    prev=$(cat "$STATE" 2>/dev/null)
    if [ -n "$prev" ] && [ "$prev" != "$cur" ]; then
      prev_boot=${prev%%|*}
      cur_boot=${cur%%|*}
      cur_pid=$(echo "$cur" | cut -d'|' -f2)
      now=$(date +%s)
      last=$(cat "$LASTREREG" 2>/dev/null)
      [ -n "$last" ] || last=0
      # 同一个 boot 周期内，且 mdnsd 当前在跑，才视为广播失效
      if [ "$prev_boot" = "$cur_boot" ] && [ -n "$cur_pid" ] && [ $((now - last)) -ge 120 ]; then
        log "mDNS env changed ($prev -> $cur), re-register AirPlay"
        restart_shairport
        echo "$now" >"$LASTREREG"
      fi
    fi
  fi
  echo "$cur" >"$STATE"

  # 每天 05:00 兜底刷新一次（网络恢复但 mdnsd 没重启的隐性失效也能自愈）
  today=$(date +%Y-%m-%d)
  hour=$(date +%H)
  lastdaily=$(cat "$DAILY" 2>/dev/null)
  if [ "$hour" = "05" ] && [ "$lastdaily" != "$today" ]; then
    log "daily refresh at 05:xx, re-register AirPlay"
    restart_shairport
    echo "$today" >"$DAILY"
  fi

  sleep 20
done
