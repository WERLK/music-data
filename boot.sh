#!/usr/bin/env bash
set -u
cd /root
echo "=== download full_restore.sh via mirrors ==="
rm -f full_restore.sh
for u in \
 "https://gh-proxy.com/https://raw.githubusercontent.com/WERLK/music-data/main/full_restore.sh" \
 "https://raw.githubusercontent.com/WERLK/music-data/main/full_restore.sh" \
 "https://cdn.jsdelivr.net/gh/WERLK/music-data@main/full_restore.sh" \
 "https://ghproxy.net/https://raw.githubusercontent.com/WERLK/music-data/main/full_restore.sh"; do
  echo "try: $(echo $u|cut -d/ -f3)"
  curl -fL -m 60 --connect-timeout 12 -o full_restore.sh "$u" 2>&1 | tail -1
  SZ=$(stat -c%s full_restore.sh 2>/dev/null || echo 0)
  echo "size=$SZ"
  if [ "$SZ" -gt 160000 ]; then echo "OK got script"; break; fi
done
SZ=$(stat -c%s full_restore.sh 2>/dev/null || echo 0)
if [ "$SZ" -lt 160000 ]; then echo "DOWNLOAD FAILED - tell me"; exit 1; fi
echo "=== run restore (data is EMBEDDED, no more download) ==="
bash full_restore.sh
