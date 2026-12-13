#!/usr/bin/env bash
# 服务器一键：从 GitHub 下载数据 -> 恢复音乐站
set -e
DBURL="https://raw.githubusercontent.com/WERLK/music-data/main/data.db"
echo "=== [1/5] download data.db from GitHub ==="
cd /root
wget -q --show-progress -O data.db "$DBURL" || curl -fL -o data.db "$DBURL"
ls -lh data.db
echo "=== [2/5] verify size (should be ~44MB) ==="
SZ=$(stat -c%s data.db)
echo "size=$SZ"
if [ "$SZ" -lt 40000000 ]; then echo "DOWNLOAD FAILED - file too small"; exit 1; fi
echo "=== [3/5] stop music sites ==="
pkill -f 'music-coin.*run.py' 2>/dev/null || true
sleep 2
echo "=== [4/5] restore db to both sites ==="
for D in /opt/music-coin /opt/music-coin-v2; do
  [ -f "$D/data/hanger.db" ] && cp -f "$D/data/hanger.db" "$D/data/hanger.db.empty.bak" 2>/dev/null || true
  cp -f /root/data.db "$D/data/hanger.db"
  rm -f "$D/data/hanger.db-wal" "$D/data/hanger.db-shm" 2>/dev/null || true
done
echo "=== [5/5] restart & verify ==="
cd /opt/music-coin; PORT=5800 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5800.log 2>&1 < /dev/null &
cd /opt/music-coin-v2; PORT=5801 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5801.log 2>&1 < /dev/null &
sleep 10
/opt/music-coin/.venv/bin/python -c "import sqlite3;c=sqlite3.connect('/opt/music-coin/data/hanger.db');print('accounts',c.execute('select count(*) from accounts').fetchone()[0]);print('cards',c.execute('select count(*) from cards').fetchone()[0]);print('logs',c.execute('select count(*) from logs').fetchone()[0])"
curl -s http://127.0.0.1:5800/health; echo
echo "=== DONE ==="
