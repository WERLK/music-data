#!/usr/bin/env bash
# ============================================================
# deploy_downloads.sh - put client installers AND tutorial videos
# where the site reads them, so "客户端下载"+QR code and the
# "视频教程" pages work on the real server.
# Auto-detects site dirs under /opt. Console is ASCII-only (VNC safe).
# ============================================================
set -u
TS=$(date +%Y%m%d_%H%M%S)
RAW="https://raw.githubusercontent.com/WERLK/music-data/main"
GH1="https://ghproxy.net/$RAW"
echo "========== DEPLOY DOWNLOADS + VIDEOS $TS =========="

# find site dirs (dir with data/hanger.db and app/routes/api.py)
SITES=""
while IFS= read -r DB; do
  APP=$(dirname "$(dirname "$DB")")
  [ -f "$APP/app/routes/api.py" ] || continue
  case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)
if [ -z "$SITES" ]; then echo "[ERROR] no site found under /opt"; echo "========== ABORT =========="; exit 1; fi
echo "[1/5] sites found:$SITES"

# download helper: try raw then ghproxy
fetch(){
  local url="$1" out="$2"
  curl -sL -m 180 -o "$out" "$RAW/$url" && [ -s "$out" ] && return 0
  curl -sL -m 180 -o "$out" "$GH1/$url" && [ -s "$out" ] && return 0
  return 1
}

# for each site, create downloads dir and put installers there
for APP in $SITES; do
  DL="$APP/downloads"
  mkdir -p "$DL"
  echo "[2/5] $APP download dir: $DL"

  echo "  - android apk..."
  fetch "music-coin-android.apk" "$DL/音乐金币代挂-v1.0-在线版.apk" && echo "    OK $(stat -c%s "$DL/音乐金币代挂-v1.0-在线版.apk") bytes" || echo "    FAIL"

  echo "  - iOS source..."
  fetch "music-coin-ios-source.zip" "$DL/音乐金币代挂-iOS源码.zip" && echo "    OK $(stat -c%s "$DL/音乐金币代挂-iOS源码.zip") bytes" || echo "    FAIL"

  # a short readme (doc type) so the list looks complete
  cat > "$DL/安装说明.txt" <<'EOF'
音乐金币代挂 - 客户端安装说明
================================
安卓手机：下载APK，点安装（允许未知来源）。
iPhone：iOS不能装APK，用Safari打开网站→分享→添加到主屏幕。
Windows电脑：可下载在线版exe，双击运行。
管理员密码与网站登录密码一致。
扫码下载：用手机相机/微信扫一扫页面上的二维码即可打开下载链接。
EOF
  echo "  - readme OK"
done

# tutorial videos -> site videos/ dir (exact filenames required by backend whitelist)
for APP in $SITES; do
  VD="$APP/videos"
  mkdir -p "$VD"
  echo "[3/5] $APP video dir: $VD"
  echo "  - user-guide.mp4 (desktop tutorial)..."
  fetch "user-guide.mp4" "$VD/user-guide.mp4" && echo "    OK $(stat -c%s "$VD/user-guide.mp4") bytes" || echo "    FAIL"
  echo "  - user-guide-mobile.mp4 (mobile tutorial)..."
  fetch "user-guide-mobile.mp4" "$VD/user-guide-mobile.mp4" && echo "    OK $(stat -c%s "$VD/user-guide-mobile.mp4") bytes" || echo "    FAIL"
  echo "  - admin-guide.mp4 (admin tutorial)..."
  fetch "admin-guide.mp4" "$VD/admin-guide.mp4" && echo "    OK $(stat -c%s "$VD/admin-guide.mp4") bytes" || echo "    FAIL"
done

# restart flask so config/dir scan refreshes (scan is live, but restart is safe)
echo "[4/5] restarting services..."
pkill -f '[r]un.py' 2>/dev/null || true
sleep 22

# verify: files in place + site alive
echo "[5/5] verify:"
for APP in $SITES; do
  echo "  $APP/downloads:"
  ls -lh "$APP/downloads" 2>/dev/null | grep -vE '^total|^$' | sed 's/^/    /'
  echo "  $APP/videos:"
  ls -lh "$APP/videos" 2>/dev/null | grep -vE '^total|^$' | sed 's/^/    /'
done
for p in 5800 5801; do
  printf "  port %s health: " "$p"
  curl -s -m 8 "http://127.0.0.1:$p/health" || echo "down"
  echo
done
echo "========== DONE =========="
