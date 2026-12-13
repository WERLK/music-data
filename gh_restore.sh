#!/usr/bin/env bash
# 从 GitHub 国内镜像下载数据并恢复音乐站（自动多镜像切换+重试）
set -u
RAW="https://raw.githubusercontent.com/WERLK/music-data/main/data.db"
URLS=(
  "https://ghproxy.net/$RAW"
  "https://gh-proxy.com/$RAW"
  "https://ghfast.top/$RAW"
  "$RAW"
)
echo "=== [1/6] download data.db (multi-mirror) ==="
cd /root
rm -f data.db
OK=0
for u in "${URLS[@]}"; do
  echo "try: $u"
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 15 -m 300 -o data.db "$u" 2>&1 | tail -2
  SZ=$(stat -c%s data.db 2>/dev/null || echo 0)
  echo "size=$SZ"
  if [ "$SZ" -gt 40000000 ]; then OK=1; break; fi
done
if [ "$OK" != "1" ]; then echo "ALL MIRRORS FAILED"; exit 1; fi
ls -lh data.db
echo "=== [2/6] stop music sites ==="
pkill -f 'music-coin.*run.py' 2>/dev/null || true
sleep 2
echo "=== [3/6] restore db ==="
for D in /opt/music-coin /opt/music-coin-v2; do
  [ -f "$D/data/hanger.db" ] && cp -f "$D/data/hanger.db" "$D/data/hanger.db.empty.bak" 2>/dev/null || true
  cp -f /root/data.db "$D/data/hanger.db"
  rm -f "$D/data/hanger.db-wal" "$D/data/hanger.db-shm" 2>/dev/null || true
done
echo "=== [4/6] restart ==="
cd /opt/music-coin; PORT=5800 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5800.log 2>&1 < /dev/null &
cd /opt/music-coin-v2; PORT=5801 HANGER_HOST=0.0.0.0 setsid .venv/bin/python -u run.py > data/r5801.log 2>&1 < /dev/null &
sleep 10
echo "=== [5/6] verify ==="
/opt/music-coin/.venv/bin/python -c "import sqlite3;c=sqlite3.connect('/opt/music-coin/data/hanger.db');print('accounts',c.execute('select count(*) from accounts').fetchone()[0]);print('cards',c.execute('select count(*) from cards').fetchone()[0]);print('logs',c.execute('select count(*) from logs').fetchone()[0])"
echo "=== [6/6] health ==="
curl -s http://127.0.0.1:5800/health; echo
echo "=== DONE ==="
