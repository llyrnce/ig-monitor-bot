#!/data/data/com.termux/files/usr/bin/bash
cd /data/data/com.termux/files/home/ig-monitor
mkdir -p logs
while true; do
  echo "Starting node at $(date)" >> logs/out.log
  node index.js >> logs/out.log 2>> logs/err.log
  RET=$?
  echo "node exited with code $RET at $(date). Restarting in 5s..." >> logs/out.log
  sleep 5
done
