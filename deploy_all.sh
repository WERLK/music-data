#!/usr/bin/env bash
# ============================================================
# deploy_all.sh - one-shot fix:
#   1) installers + QR download into each site's downloads/
#   2) tutorial videos into each site's videos/
#   3) RELIABLE restart: kill old -> ACTIVELY start each site
#      (does NOT rely on watchdog alone -> fixes 504)
# Auto-detects site dirs under /opt. Console ASCII-only (VNC safe).
# ============================================================
set -u
TS=$(date +%Y%m%d_%H%M%S)
RAW="https://raw.githubusercontent.com/WERLK/music-data/main"
GH1="https://ghproxy.net/$RAW"
echo "========== DEPLOY ALL $TS =========="

# ---- 1) detect site dirs ----
SITES=""
while IFS= read -r DB; do
  APP=$(dirname "$(dirname "$DB")")
  [ -f "$APP/app/routes/api.py" ] || continue
  case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)
if [ -z "$SITES" ]; then echo "[ERROR] no site found under /opt"; echo "========== ABORT =========="; exit 1; fi
echo "[1/6] sites found:$SITES"

# download helper: raw then ghproxy; remove partial files on failure
fetch(){
  local url="$1" out="$2"
  rm -f "$out"
  curl -sL -m 180 -o "$out" "$RAW/$url" && [ -s "$out" ] && return 0
  rm -f "$out"
  curl -sL -m 180 -o "$out" "$GH1/$url" && [ -s "$out" ] && return 0
  rm -f "$out"; return 1
}

# ---- 2) download installers + videos into each site ----
for APP in $SITES; do
  DL="$APP/downloads"; VD="$APP/videos"
  mkdir -p "$DL" "$VD"
  echo "[2/6] $APP"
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

# ---- 3) figure out each site's port (process env > watchdog.log > default) ----
guess_port(){
  local APP="$1" DEF="$2" p=""
  for pid in $(pgrep -f '[r]un.py' 2>/dev/null); do
    local cwd; cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null)
    [ "$cwd" = "$APP" ] || continue
    p=$(tr '\0' '\n' < /proc/$pid/environ 2>/dev/null | grep '^PORT=' | head -1 | cut -d= -f2)
    [ -n "$p" ] && break
  done
  [ -z "$p" ] && p=$(grep -oE 'PORT=[0-9]+|监听端口 [0-9]+' "$APP/data/watchdog.log" 2>/dev/null | tail -1 | grep -oE '[0-9]+')
  echo "${p:-$DEF}"
}

# ---- 4) stop old processes ----
echo "[3/6] stop old processes"
pkill -f '[r]un.py' 2>/dev/null || true
pkill -f '[w]atchdog.sh' 2>/dev/null || true
sleep 2

# ---- 5) ACTIVELY start each site (start_server.sh pulls up proxies + watchdog + flask) ----
echo "[4/6] start services actively"
i=0
for APP in $SITES; do
  i=$((i+1))
  PORT=$(guess_port "$APP" $((5799+i)))
  echo "  $APP -> port $PORT"
  cd "$APP"
  PORT="$PORT" setsid bash "$APP/start_server.sh" > "$APP/data/启动日志.log" 2>&1 < /dev/null &
done
echo "[5/6] waiting 25s for boot..."
sleep 25

# ---- 6) verify ----
echo "[6/6] verify:"
for p in 5800 5801; do
  echo -n "  port $p: "
  curl -s -m 6 "http://127.0.0.1:$p/health" || echo DOWN
  echo
done
for APP in $SITES; do
  echo "  $APP 启动日志 tail:"
  tail -6 "$APP/data/启动日志.log" 2>/dev/null | sed 's/^/    /'
done
echo "========== DONE =========="
