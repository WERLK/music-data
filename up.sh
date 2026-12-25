#!/usr/bin/env bash
# revive backend Flask sites + system cron watchdog, ASCII console only
echo "=== UP START $(date +%Y%m%d_%H%M%S) ==="
SITES=""
while IFS= read -r DB; do
  APP=$(dirname "$(dirname "$DB")")
  [ -f "$APP/start_server.sh" ] || continue
  case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)
[ -z "$SITES" ] && { echo "NO_SITE"; exit 1; }
echo "SITES:$SITES"

for pid in $(pgrep -f "[r]un.py" 2>/dev/null); do
  cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null || true)
  case " $SITES " in *" $cwd "*) kill "$pid" 2>/dev/null || true;; esac
done
sleep 2

CRON=""
for APP in $SITES; do
  PORT=5800
  [ "$APP" = "/opt/music-coin-v2" ] && PORT=5801
  (cd "$APP" && PORT=$PORT setsid bash start_server.sh >> "$APP/data/start.log" 2>&1 < /dev/null &)
  echo "STARTED $APP :$PORT"
  CRON="$CRON
* * * * * root curl -s -m 5 http://127.0.0.1:$PORT/health >/dev/null 2>&1 || (cd $APP && PORT=$PORT setsid bash start_server.sh >/dev/null 2>&1)"
done

REBOOT=""
for APP in $SITES; do
  PORT=5800
  [ "$APP" = "/opt/music-coin-v2" ] && PORT=5801
  REBOOT="$REBOOT (cd $APP && PORT=$PORT setsid bash start_server.sh >/dev/null 2>&1);"
done
{
  echo "$CRON"
  echo "@reboot root sleep 20;$REBOOT"
} > /etc/cron.d/mcw
chmod 644 /etc/cron.d/mcw
service cron restart >/dev/null 2>&1 || true
echo "CRON_INSTALLED"

sleep 22
echo "VERIFY:"
for APP in $SITES; do
  PORT=5800
  [ "$APP" = "/opt/music-coin-v2" ] && PORT=5801
  printf "  %s :%s -> " "$APP" "$PORT"
  curl -s -m 6 "http://127.0.0.1:$PORT/health" || echo "DOWN"
done
printf "  nginx 80 -> "
curl -s -m 6 -o /dev/null -w "%{http_code}\n" "http://127.0.0.1/?sharecode=6XWN4MMTDU"
echo "=== UP DONE ==="
