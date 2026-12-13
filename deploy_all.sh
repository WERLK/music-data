#!/usr/bin/env bash
# ============================================================
# deploy_all.sh v3 - one-shot, permanent anti-504:
#   1) installers + QR download into each site's downloads/
#   2) tutorial videos into each site's videos/
#   3) ACTIVE restart (do NOT rely on app watchdog alone)
#   4) SYSTEM cron watchdog (every minute) + @reboot autostart
#      -> even if all app processes die, cron brings them back
# Auto-detects site dirs under /opt. Console ASCII-only (VNC safe).
# ============================================================
set -u
TS=$(date +%Y%m%d_%H%M%S)
RAW="https://raw.githubusercontent.com/WERLK/music-data/main"
GH1="https://ghproxy.net/$RAW"
echo "========== DEPLOY ALL v3 $TS =========="

# ---- detect site dirs ----
SITES=""
while IFS= read -r DB; do
  APP=$(dirname "$(dirname "$DB")")
  [ -f "$APP/app/routes/api.py" ] || continue
  [ -f "$APP/start_server.sh" ] || continue
  case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)
if [ -z "$SITES" ]; then echo "[ERROR] no site found under /opt"; echo "========== ABORT =========="; exit 1; fi
echo "[1/7] sites found:$SITES"

fetch(){
  local url="$1" out="$2"
  rm -f "$out"
  curl -sL -m 180 -o "$out" "$RAW/$url" && [ -s "$out" ] && return 0
  rm -f "$out"
  curl -sL -m 180 -o "$out" "$GH1/$url" && [ -s "$out" ] && return 0
  rm -f "$out"; return 1
}

# ---- 2) installers + videos ----
for APP in $SITES; do
  DL="$APP/downloads"; VD="$APP/videos"
  mkdir -p "$DL" "$VD"
  echo "[2/7] $APP installers+videos"
  fetch "music-coin-android.apk" "$DL/音乐金币代挂-v1.0-在线版.apk" && echo "  apk OK" || echo "  apk FAIL"
  fetch "music-coin-ios-source.zip" "$DL/音乐金币代挂-iOS源码.zip" && echo "  ios OK" || echo "  ios FAIL"
  cat > "$DL/安装说明.txt" <<'EOF'
音乐金币代挂 - 客户端安装说明
================================
安卓手机：下载APK，点安装（允许未知来源）。
iPhone：iOS不能装APK，用Safari打开网站→分享→添加到主屏幕。
Windows电脑：可下载在线版exe，双击运行。
管理员密码与网站登录密码一致。
扫码下载：用手机相机/微信扫一扫页面上的二维码即可打开下载链接。
EOF
  for v in user-guide.mp4 user-guide-mobile.mp4 admin-guide.mp4; do
    fetch "$v" "$VD/$v" && echo "  $v OK $(stat -c%s "$VD/$v")" || echo "  $v FAIL"
  done
done

# ---- 3) map each site to its port (process env > logs > default by index) ----
declare -A PM
i=0
for APP in $SITES; do
  i=$((i+1)); DEF=$((5799+i)); P=""
  for pid in $(pgrep -f '[r]un.py' 2>/dev/null); do
    cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null)
    [ "$cwd" = "$APP" ] || continue
    P=$(tr '\0' '\n' < /proc/$pid/environ 2>/dev/null | grep '^PORT=' | head -1 | cut -d= -f2)
    [ -n "$P" ] && break
  done
  if [ -z "$P" ]; then
    P=$(grep -hoE 'PORT=[0-9]+|监听端口 [0-9]+' "$APP/data/watchdog.log" "$APP/data/启动日志.log" 2>/dev/null | grep -oE '[0-9]+' | grep -E '^58[0-9][0-9]$' | tail -1)
  fi
  [ -z "$P" ] && P="$DEF"
  PM[$APP]="$P"
  echo "[3/7] $APP -> port $P"
done

# ---- 4) stop old processes ----
echo "[4/7] stop old processes"
pkill -f '[r]un.py' 2>/dev/null || true
pkill -f '[w]atchdog.sh' 2>/dev/null || true
sleep 2

# ---- 5) ACTIVE start ----
echo "[5/7] start services actively"
for APP in $SITES; do
  P=${PM[$APP]}
  echo "  $APP -> $P"
  cd "$APP"
  PORT="$P" setsid bash "$APP/start_server.sh" > "$APP/data/boot.log" 2>&1 < /dev/null &
done

# ---- 6) install SYSTEM cron watchdog (the real anti-504 guarantee) ----
CRONF="/etc/cron.d/music-coin-watchdog"
{
  echo "# music-coin anti-504 watchdog - managed by deploy_all.sh"
  echo "SHELL=/bin/bash"
  echo "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  for APP in $SITES; do
    P=${PM[$APP]}
    echo "* * * * * root /usr/bin/curl -s -m 5 http://127.0.0.1:$P/health >/dev/null 2>&1 || /bin/bash -c 'cd $APP && PORT=$P setsid bash start_server.sh >> data/boot.log 2>&1 < /dev/null'"
  done
  RB=""
  for APP in $SITES; do
    P=${PM[$APP]}
    RB="$RB cd $APP && PORT=$P setsid bash start_server.sh >> data/boot.log 2>&1 < /dev/null;"
  done
  echo "@reboot root /bin/bash -c '$RB'"
} > "$CRONF"
chmod 644 "$CRONF"
# make sure cron daemon is running
systemctl is-active --quiet cron 2>/dev/null || systemctl start cron 2>/dev/null || service cron start 2>/dev/null || /usr/sbin/cron 2>/dev/null || true
echo "[6/7] system cron watchdog installed:"
sed 's/^/    /' "$CRONF"

# ---- 7) verify ----
echo "[7/7] waiting 25s then verify..."
sleep 25
for P in 5800 5801; do
  echo -n "  port $P: "
  curl -s -m 6 "http://127.0.0.1:$P/health" || echo DOWN
  echo
done
for APP in $SITES; do
  echo "  $APP boot.log tail:"
  tail -6 "$APP/data/boot.log" 2>/dev/null | sed 's/^/    /'
done
echo "========== DONE =========="
