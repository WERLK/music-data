#!/usr/bin/env bash
# ============================================================
# setpw.sh - change admin password on every music site under /opt
# Sets HANGER_PASSWORD to the old-site password (music520).
# Only touches the password line in .env. Everything else unchanged.
# Console output is ASCII-only so VNC won't garble it.
# ============================================================
set -u
TS=$(date +%Y%m%d_%H%M%S)
NEWPASS="music520"
echo "========== CHANGE ADMIN PASSWORD =========="

# find every site dir under /opt (dir that has app/routes/api.py and data/hanger.db)
SITES=""
while IFS= read -r DB; do
  APP=$(dirname "$(dirname "$DB")")
  if [ -f "$APP/app/routes/api.py" ]; then
    case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
  fi
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)

if [ -z "$SITES" ]; then
  echo "[ERROR] no site found under /opt (need data/hanger.db + app/routes/api.py)"
  echo "========== ABORT =========="
  exit 1
fi
echo "[1/3] sites found:$SITES"

# change password line only, keep a backup of .env
for APP in $SITES; do
  ENV="$APP/.env"
  if [ -f "$ENV" ]; then
    cp -a "$ENV" "$APP/.env.bak_$TS"
    if grep -q '^HANGER_PASSWORD=' "$ENV"; then
      sed -i "s|^HANGER_PASSWORD=.*|HANGER_PASSWORD=$NEWPASS|" "$ENV"
      echo "[2/3] $APP : password SET"
    else
      echo "HANGER_PASSWORD=$NEWPASS" >> "$ENV"
      echo "[2/3] $APP : password ADDED"
    fi
  else
    echo "HANGER_PASSWORD=$NEWPASS" > "$ENV"
    echo "[2/3] $APP : .env created with password"
  fi
done

# restart flask so new password takes effect (watchdog brings them back)
echo "[3/3] restarting services (watchdog will bring them back in ~20s)..."
pkill -f '[r]un.py' 2>/dev/null || true
sleep 22

echo "----- verify -----"
for APP in $SITES; do
  echo -n "  $APP -> "
  grep '^HANGER_PASSWORD' "$APP/.env" | head -1
done
echo "  ports:"
for p in 5800 5801; do
  printf "    port %s: " "$p"
  curl -s -m 4 "http://127.0.0.1:$p/health" || echo "down"
  echo
done
echo "========== DONE =========="
