#!/usr/bin/env bash
# fix nginx upstream 8762 -> 5800 and install missing qrcode, ASCII only
echo "=== FIXUP START $(date +%Y%m%d_%H%M%S) ==="

echo "=== FIND NGINX 8762 ==="
CONF=$(grep -rl "8762" /etc/nginx/ 2>/dev/null)
echo "CONF:$CONF"
for f in $CONF; do
  cp -a "$f" "$f.bak_$(date +%Y%m%d_%H%M%S)" 2>/dev/null
  sed -i 's/127\.0\.0\.1:8762/127.0.0.1:5800/g; s/localhost:8762/127.0.0.1:5800/g; s/:8762/:5800/g' "$f"
  echo "PATCHED $f"
done
echo "=== NGINX TEST ==="
nginx -t 2>&1 | tail -3
service nginx reload 2>&1 | tail -2 || nginx -s reload 2>&1 | tail -2
echo "NGINX_RELOADED"

echo "=== INSTALL QRCODE ==="
python3 -m pip install -q -i https://pypi.tuna.tsinghua.edu.cn/simple qrcode 2>&1 | tail -3
python3 -c "import qrcode; print('QRCODE_OK', qrcode.__version__)" 2>&1 | tail -1

echo "=== RESTART V2 5801 ==="
for pid in $(pgrep -f "[r]un.py" 2>/dev/null); do
  cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null || true)
  [ "$cwd" = "/opt/music-coin-v2" ] && kill "$pid" 2>/dev/null || true
done
sleep 2
(cd /opt/music-coin-v2 && PORT=5801 setsid bash start_server.sh >> /opt/music-coin-v2/data/start.log 2>&1 < /dev/null &)
sleep 8

echo "=== VERIFY ==="
for PORT in 5800 5801; do
  printf "  :%s -> " "$PORT"
  curl -s -m 6 "http://127.0.0.1:$PORT/health" || echo "DOWN"
done
printf "  nginx 80 -> "
curl -s -m 8 -o /dev/null -w "%{http_code}\n" "http://127.0.0.1/?sharecode=6XWN4MMTDU"
echo "=== FIXUP DONE ==="
