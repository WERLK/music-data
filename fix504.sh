#!/usr/bin/env bash
# Fix 504: revive both Flask sites (esp. 5801) + install system cron watchdog.
echo "========== FIX 504 START =========="

# 1) stop stale app processes (keep it simple, no watchdog kill needed here)
pkill -f '[r]un.py' 2>/dev/null || true
sleep 2

# 2) actively start both sites (watchdog will also be spawned per-site by start_server.sh)
cd /opt/music-coin      && PORT=5800 setsid bash start_server.sh >/dev/null 2>&1 &
cd /opt/music-coin-v2   && PORT=5801 setsid bash start_server.sh >/dev/null 2>&1 &
echo "[1/3] both sites start commands issued"

# 3) install system-level cron watchdog (independent of app process)
{
  echo '* * * * * root curl -s -m 5 http://127.0.0.1:5800/health >/dev/null 2>&1 || (cd /opt/music-coin && PORT=5800 setsid bash start_server.sh >/dev/null 2>&1)'
  echo '* * * * * root curl -s -m 5 http://127.0.0.1:5801/health >/dev/null 2>&1 || (cd /opt/music-coin-v2 && PORT=5801 setsid bash start_server.sh >/dev/null 2>&1)'
  echo '@reboot root (cd /opt/music-coin && PORT=5800 setsid bash start_server.sh >/dev/null 2>&1; cd /opt/music-coin-v2 && PORT=5801 setsid bash start_server.sh >/dev/null 2>&1)'
} > /etc/cron.d/mcw
chmod 644 /etc/cron.d/mcw
service cron restart >/dev/null 2>&1 || systemctl restart cron >/dev/null 2>&1 || true
echo "[2/3] cron watchdog installed:"
cat /etc/cron.d/mcw

# 4) verify after boot
sleep 25
echo "[3/3] verify:"
echo -n "  port 5800: "; curl -s -m 6 http://127.0.0.1:5800/health; echo
echo -n "  port 5801: "; curl -s -m 6 http://127.0.0.1:5801/health; echo
echo "========== FIX DONE =========="
