#!/usr/bin/env bash
# revive backend + fix python3.11 + print diagnostics, ASCII console only
echo "=== UP2 START $(date +%Y%m%d_%H%M%S) ==="
echo "PY3: $(command -v python3) $(python3 -V 2>&1)"
if ! python3.11 -V >/dev/null 2>&1; then
  ln -sf "$(command -v python3)" /usr/local/bin/python3.11
  echo "LINK_PY311_DONE"
fi
echo "PY311: $(command -v python3.11) $(python3.11 -V 2>&1)"
echo "FLASK: $(python3.11 -c 'import flask;print(flask.__version__)' 2>&1 | head -1)"

SITES="/opt/music-coin /opt/music-coin-v2"
for pid in $(pgrep -f "[r]un.py" 2>/dev/null); do kill "$pid" 2>/dev/null || true; done
sleep 2
for APP in $SITES; do
  PORT=5800
  [ "$APP" = "/opt/music-coin-v2" ] && PORT=5801
  mkdir -p "$APP/data"
  (cd "$APP" && PORT=$PORT setsid bash start_server.sh >> "$APP/data/start.log" 2>&1 < /dev/null &)
  echo "STARTED $APP :$PORT"
done
sleep 12
echo "=== PROC ==="
ps aux | grep "[r]un.py" | head -5
echo "=== LOG_TAIL_5800 ==="
tail -20 /opt/music-coin/data/start.log 2>/dev/null
echo "=== LOG_TAIL_5801 ==="
tail -20 /opt/music-coin-v2/data/start.log 2>/dev/null
echo "=== PORT ==="
ss -ltnp 2>/dev/null | grep -E ":5800|:5801|:80 " || true
echo "=== VERIFY ==="
for PORT in 5800 5801; do
  printf "  :%s -> " "$PORT"
  curl -s -m 6 "http://127.0.0.1:$PORT/health" || echo "DOWN"
done
printf "  nginx 80 -> "
curl -s -m 6 -o /dev/null -w "%{http_code}\n" "http://127.0.0.1/?sharecode=6XWN4MMTDU"
echo "=== NGINX_ERR ==="
tail -8 /var/log/nginx/error.log 2>/dev/null
echo "=== UP2 DONE ==="
