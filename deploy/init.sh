#!/bin/sh
# OH2P AirPlay 2 开机自启（由 /etc/rc.local 调用）
export LD_LIBRARY_PATH=/data/airplay/lib

# 清掉旧进程
start-stop-daemon -K -p /data/airplay/watchdog.pid 2>/dev/null
start-stop-daemon -K -p /data/airplay/duck.pid 2>/dev/null
start-stop-daemon -K -p /data/airplay/shairport.pid 2>/dev/null
start-stop-daemon -K -p /data/airplay/nqptp.pid 2>/dev/null
sleep 1

# nqptp 必须先起，shairport 启动时才能找到共享内存
start-stop-daemon -S -b -m -p /data/airplay/nqptp.pid -x /data/airplay/bin/start-nqptp.sh
sleep 3
start-stop-daemon -S -b -m -p /data/airplay/shairport.pid -x /data/airplay/bin/start-shairport.sh
sleep 1

# 小爱说话时轻微降低 AirPlay 音量
start-stop-daemon -S -b -m -p /data/airplay/duck.pid -x /data/airplay/bin/duck.sh

# 进程看护：挂了自动拉起
start-stop-daemon -S -b -m -p /data/airplay/watchdog.pid -x /data/airplay/bin/watchdog.sh
