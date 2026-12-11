#!/bin/sh
# OH2P AirPlay 2 开机自启（由 /etc/rc.local 调用）
export LD_LIBRARY_PATH=/data/airplay/lib
start-stop-daemon -K -p /data/airplay/nqptp.pid 2>/dev/null
start-stop-daemon -K -p /data/airplay/shairport.pid 2>/dev/null
sleep 1
start-stop-daemon -S -b -m -p /data/airplay/nqptp.pid -x /data/airplay/bin/nqptp
sleep 2
start-stop-daemon -S -b -m -p /data/airplay/shairport.pid -x /data/airplay/bin/start-shairport.sh
