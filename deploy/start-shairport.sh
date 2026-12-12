#!/bin/sh
export LD_LIBRARY_PATH=/data/airplay/lib
export ALSA_CONFIG_PATH=/data/airplay/asound.conf
exec /data/airplay/bin/shairport-sync -v -c /data/airplay/etc/shairport-sync.conf >>/data/airplay/shairport.log 2>&1
