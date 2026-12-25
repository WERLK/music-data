#!/usr/bin/env bash
# remove .bak files inside sites-enabled (nginx loads all of them) then reload
echo "=== FIXNGINX START $(date +%Y%m%d_%H%M%S) ==="
echo "=== REMOVE BAK IN SITES-ENABLED ==="
rm -f /etc/nginx/sites-enabled/*.bak* 2>/dev/null
echo "REMOVED"
ls -1 /etc/nginx/sites-enabled/ 2>/dev/null
echo "=== CHECK 8762 IN ACTIVE CONF ==="
grep -rn "8762" /etc/nginx/sites-enabled/ /etc/nginx/sites-available/ 2>/dev/null | grep -v "\.bak" | head -10 || true
echo "=== PATCH REMAINING 8762 (NO NEW BAK) ==="
for f in $(grep -rl "8762" /etc/nginx/sites-enabled/ /etc/nginx/sites-available/ 2>/dev/null | grep -v "\.bak"); do
  sed -i 's/:8762/:5800/g' "$f"
  echo "PATCHED $f"
done
echo "=== NGINX TEST ==="
nginx -t 2>&1 | tail -4
echo "=== RELOAD ==="
service nginx reload 2>&1 | tail -2
echo "=== VERIFY ==="
for PORT in 5800 5801; do
  printf "  :%s -> " "$PORT"
  curl -s -m 6 "http://127.0.0.1:$PORT/health" || echo "DOWN"
done
printf "  nginx 80 -> "
curl -s -m 8 -o /dev/null -w "%{http_code}\n" "http://127.0.0.1/?sharecode=6XWN4MMTDU"
echo "=== FIXNGINX DONE ==="
