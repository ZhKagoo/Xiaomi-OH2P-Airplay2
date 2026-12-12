#!/bin/sh
# 小爱对话时降低 AirPlay 音量（mico_aivs_lab CPU 检测，低阈值+长保持，覆盖“听”的阶段）
LOG=/data/airplay/duck.log
DUCK=85
NORMAL=100
prev=0
last_active=0
ducked=0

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
  delta=$((cur - prev))
  prev=$cur
  now=$(date +%s)

  if [ "$delta" -gt 3 ]; then
    last_active=$now
    if [ "$ducked" -eq 0 ]; then
      amixer -c 0 sset airplay_vol "$DUCK%" >/dev/null 2>&1
      ducked=1
    fi
  elif [ "$ducked" -eq 1 ] && [ $((now - last_active)) -ge 2 ]; then
    amixer -c 0 sset airplay_vol "$NORMAL%" >/dev/null 2>&1
    echo "$(date "+%Y-%m-%d %H:%M:%S") restore" >> "$LOG"
    ducked=0
  fi
  sleep 0.5
done
