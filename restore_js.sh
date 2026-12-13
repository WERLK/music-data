#!/usr/bin/env bash
set -u
echo "=== [1/5] download core data from jsdelivr (4MB fast CDN) ==="
cd /root
rm -f data.db
curl -fL --retry 2 --connect-timeout 15 -m 180 -o data.db "https://cdn.jsdelivr.net/gh/WERLK/music-data@main/data-small.db" 2>&1 | tail -3
SZ=$(stat -c%s data.db 2>/dev/null || echo 0)
echo "size=$SZ"
if [ "$SZ" -lt 3000000 ]; then echo "DOWNLOAD FAILED"; exit 1; fi
echo "=== [2/5] stop sites ==="
pkill -f 'music-coin.*run.py' 2>/dev/null || true
sleep 2
echo "=== [3/5] restore db ==="
for D in /opt/music-coin /opt/music-coin-v2; do
  [ -f "$D/data/hanger.db" ] && cp -f "$D/data/hanger.db" "$D/data/hanger.db.empty.bak" 2>/dev/null || true
  cp -f /root/data.db "$D/data/hanger.db"
  rm -f "$D/data/hanger.db-wal" "$D/data/hanger.db-shm" 2>/dev/null || true
done
echo "=== [4/5] restart ==="
cd /opt/music-coin; PORT=5800 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5800.log 2>&1 < /dev/null &
cd /opt/music-coin-v2; PORT=5801 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5801.log 2>&1 < /dev/null &
sleep 8
echo "=== [5/5] verify ==="
/opt/music-coin/.venv/bin/python -c "import sqlite3;c=sqlite3.connect('/opt/music-coin/data/hanger.db');print('accounts',c.execute('select count(*) from accounts').fetchone()[0]);print('cards',c.execute('select count(*) from cards').fetchone()[0]);print('logs',c.execute('select count(*) from logs').fetchone()[0])"
curl -s http://127.0.0.1:5800/health; echo
echo "=== DONE ==="
