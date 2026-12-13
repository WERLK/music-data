#!/usr/bin/env bash
set -u
RAW="https://raw.githubusercontent.com/WERLK/music-data/main/data-small.db"
URLS=("https://ghproxy.net/$RAW" "https://gh-proxy.com/$RAW" "https://ghfast.top/$RAW" "$RAW")
echo "=== download core data (4MB) ==="
cd /root; rm -f data-small.db
for u in "${URLS[@]}"; do
  echo "try: $u"
  curl -fL --retry 2 --connect-timeout 12 -m 90 -o data-small.db "$u" 2>&1 | tail -1
  SZ=$(stat -c%s data-small.db 2>/dev/null || echo 0)
  echo "size=$SZ"
  if [ "$SZ" -gt 3000000 ]; then break; fi
done
SZ=$(stat -c%s data-small.db 2>/dev/null || echo 0)
if [ "$SZ" -lt 3000000 ]; then echo "DOWNLOAD FAILED"; exit 1; fi
echo "=== stop sites ==="
pkill -f 'music-coin.*run.py' 2>/dev/null || true
sleep 2
echo "=== restore ==="
for D in /opt/music-coin /opt/music-coin-v2; do
  [ -f "$D/data/hanger.db" ] && cp -f "$D/data/hanger.db" "$D/data/hanger.db.empty.bak" 2>/dev/null || true
  cp -f /root/data-small.db "$D/data/hanger.db"
  rm -f "$D/data/hanger.db-wal" "$D/data/hanger.db-shm" 2>/dev/null || true
done
echo "=== restart ==="
cd /opt/music-coin; PORT=5800 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5800.log 2>&1 < /dev/null &
cd /opt/music-coin-v2; PORT=5801 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5801.log 2>&1 < /dev/null &
sleep 8
echo "=== verify ==="
/opt/music-coin/.venv/bin/python -c "import sqlite3;c=sqlite3.connect('/opt/music-coin/data/hanger.db');print('accounts',c.execute('select count(*) from accounts').fetchone()[0]);print('cards',c.execute('select count(*) from cards').fetchone()[0]);print('logs',c.execute('select count(*) from logs').fetchone()[0])"
curl -s http://127.0.0.1:5800/health; echo
echo "=== DONE ==="
