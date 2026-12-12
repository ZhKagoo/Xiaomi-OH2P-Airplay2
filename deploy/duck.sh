#!/bin/sh
# 小爱对话/出声（mico_aivs_lab 活跃）时轻微降低 AirPlay 音量
LOG=/data/airplay/duck.log
DUCK=90
NORMAL=100
prev=0
last_active=0

total_cpu() {
  t=0
  for p in $(pgrep -f "mico_aivs_lab" 2>/dev/null); do
    [ -r "/proc/$p/stat" ] || continue
    v=$(awk "{print \$14+\$15}" "/proc/$p/stat" 2>/dev/null)
    [ -n "$v" ] && t=$((t + v))
  done
  echo "$t"
}

while true; do
  cur=$(total_cpu)
  if [ "$prev" -ne 0 ] && [ $((cur - prev)) -gt 5 ]; then
    last_active=$(date +%s)
    amixer -c 0 sset airplay_vol "$DUCK%" >/dev/null 2>&1
  fi
  prev=$cur

  now=$(date +%s)
  if [ "$last_active" -ne 0 ] && [ $((now - last_active)) -ge 1 ]; then
    amixer -c 0 sset airplay_vol "$NORMAL%" >/dev/null 2>&1
    echo "$(date "+%Y-%m-%d %H:%M:%S") restore" >> "$LOG"
    last_active=0
  fi
  sleep 0.5
done
