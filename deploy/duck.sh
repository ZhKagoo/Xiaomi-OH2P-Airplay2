#!/bin/sh
# 小爱对话时降低 AirPlay 音量 + 超级小爱“流式 TTS”响度补偿
#
# 1) AirPlay ducking（原有逻辑）：监听 mico_aivs_lab 的 CPU 活动，
#    小爱对话/出声时把 airplay_vol 降到 85%，安静 2 秒后恢复 100%。
# 2) 流式 TTS 响度补偿：超级小爱（MiMo）长回答走 SpeakStream /
#    stream_tts_async_url，云端合成的源音频本身比普通回答小约 6 dB
#    （实测峰值 -6.2 dBFS vs 0 dBFS，RMS 差 7.8 dB）。
#    检测到当前这轮回答是 SpeakStream 且媒体正在播放时，把 mediaplayer
#    的 mysoftvol 临时 +30 级（softvol 每级 0.2 dB → +6 dB），播完/切到普通
#    回答后立即恢复原值。只动小爱自己的 TTS，不影响 airplay_vol。
LOG=/data/airplay/duck.log
DUCK=85
NORMAL=100
BOOST_STEPS=30
MAX_VOL=255
INSTR=/tmp/mico_aivs_lab/instruction.log
STREAM_RE='"name":"SpeakStream"'

ducked=0
below=0
boosted=0
base=0
boosted_to=0

total_cpu() {
  t=0
  for p in $(pgrep -f "mico_aivs_lab" 2>/dev/null); do
    [ -r "/proc/$p/stat" ] || continue
    v=$(awk "{print \$14+\$15}" "/proc/$p/stat" 2>/dev/null)
    [ -n "$v" ] && t=$((t + v))
  done
  echo "$t"
}

get_mysoftvol() {
  amixer -c 0 sget mysoftvol 2>/dev/null | awk '/Front Left:/{print $3; exit}'
}

player_playing() {
  ubus call mediaplayer player_get_context 2>/dev/null \
    | sed -n 's/.*\\"status\\": \([0-9]*\).*/\1/p' | head -1
}

# 当前这轮回答最后一条 Speak 类指令是哪一个：Speak 还是 SpeakStream
last_speak() {
  [ -r "$INSTR" ] || return
  grep -o '"name":"Speak[A-Za-z]*"' "$INSTR" 2>/dev/null | tail -1
}

log() {
  echo "$(date "+%Y-%m-%d %H:%M:%S") $*" >> "$LOG"
}

restore_boost() {
  amixer -c 0 sset mysoftvol "$base" >/dev/null 2>&1
  log "stream boost restore ($boosted_to -> $base)"
  boosted=0
  boosted_to=0
}

prev=$(total_cpu)

while true; do
  cur=$(total_cpu)
  delta=$((cur - prev))
  prev=$cur

  # ---- AirPlay ducking（原有逻辑） ----
  if [ "$ducked" -eq 0 ]; then
    if [ "$delta" -gt 6 ]; then
      amixer -c 0 sset airplay_vol "$DUCK%" >/dev/null 2>&1
      log "duck ($delta)"
      ducked=1
      below=0
    fi
  else
    if [ "$delta" -gt 2 ]; then
      below=0
    else
      below=$((below + 1))
      if [ "$below" -ge 4 ]; then
        amixer -c 0 sset airplay_vol "$NORMAL%" >/dev/null 2>&1
        log "restore"
        ducked=0
        below=0
      fi
    fi
  fi
  # ---- 流式 TTS 响度补偿 ----
  if [ "$boosted" -eq 1 ]; then
    if [ "$ducked" -eq 1 ] && [ "$(last_speak)" = "$STREAM_RE" ] && [ "$(player_playing)" = "1" ]; then
      curvol=$(get_mysoftvol)
      if [ -n "$curvol" ] && [ "$curvol" != "$boosted_to" ]; then
        # 播放中用户/媒体改了音量：以新值为基准重算
        base=$curvol
        want=$((base + BOOST_STEPS))
        [ "$want" -gt "$MAX_VOL" ] && want=$MAX_VOL
        if [ "$want" -gt "$base" ]; then
          amixer -c 0 sset mysoftvol "$want" >/dev/null 2>&1
          boosted_to=$want
          log "stream boost rebase ($base -> $want)"
        fi
      fi
    else
      restore_boost
    fi
  else
    if [ "$ducked" -eq 1 ] && [ "$(last_speak)" = "$STREAM_RE" ] && [ "$(player_playing)" = "1" ]; then
      curvol=$(get_mysoftvol)
      if [ -n "$curvol" ]; then
        base=$curvol
        want=$((base + BOOST_STEPS))
        [ "$want" -gt "$MAX_VOL" ] && want=$MAX_VOL
        if [ "$want" -gt "$base" ]; then
          amixer -c 0 sset mysoftvol "$want" >/dev/null 2>&1
          boosted=1
          boosted_to=$want
          log "stream boost ($base -> $want)"
        fi
      fi
    fi
  fi

  sleep 0.5
done
