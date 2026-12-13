#!/usr/bin/env bash
# ============================================================
# fix.sh v2 - auto-detect real site dir under /opt, then fix all.
# Console messages are ASCII-only so VNC won't garble them.
# Safe: auto backup, idempotent (re-run won't double-patch).
# ============================================================
set -u
TS=$(date +%Y%m%d_%H%M%S)
echo "========== FIX START $TS =========="

# ---- [1/5] find every music site under /opt ----
SITES=""
while IFS= read -r DB; do
  DATA_DIR=$(dirname "$DB")
  APP=$(dirname "$DATA_DIR")
  if [ -f "$APP/app/routes/api.py" ] && [ -f "$APP/app/templates/index.html" ]; then
    case " $SITES " in *" $APP "*) ;; *) SITES="$SITES $APP" ;; esac
  fi
done < <(find /opt -maxdepth 4 -type f -name hanger.db 2>/dev/null)

if [ -z "$SITES" ]; then
  echo "[ERROR] no site found under /opt (need data/hanger.db + app/routes/api.py)"
  echo "========== FIX ABORT =========="
  exit 1
fi
echo "[1/5] sites found:$SITES"

# ---- [2/5] patch each site ----
i=0
for APP in $SITES; do
  i=$((i+1))
  DB="$APP/data/hanger.db"
  API="$APP/app/routes/api.py"
  TPL="$APP/app/templates/index.html"
  BAK="$APP/data/backup_$TS"
  mkdir -p "$BAK"
  cp -a "$DB" "$API" "$TPL" "$BAK/" 2>/dev/null
  echo "[2/5-$i] patching $APP (backup: $BAK)"

  # backend: auto-mark login_expired when balance sees token expired
  python3 - "$API" <<'PYEOF'
import io, sys
p = sys.argv[1]
s = io.open(p, encoding="utf-8").read()
old = "    # ---- 酷狗金币中心：官方 user/info 余额 + user/bills 流水 ----\n    b = coin.get_balance(cred)\n"
new = ("    # ---- 酷狗金币中心：官方 user/info 余额 + user/bills 流水 ----\n"
       "    # [2026-12-13 fix] auto-mark token expired on balance check\n"
       "    try:\n        b = coin.get_balance(cred)\n"
       "    except AppError as _be:\n"
       "        if getattr(_be, 'code', '') == 'KUGOU_TOKEN_EXPIRED':\n"
       "            try:\n                db.mark_login_expired(account_id, str(_be))\n"
       "            except Exception:\n                pass\n        raise\n"
       "    try:\n        db.clear_login_expired(account_id)\n"
       "    except Exception:\n        pass\n")
if "[2026-12-13 fix] auto-mark" in s:
    print("    backend: already patched")
elif old in s:
    io.open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
    print("    backend: PATCHED")
else:
    print("    backend: anchor not found, skipped (other fixes still applied)")
PYEOF

  # frontend: card-user friendly banner
  python3 - "$TPL" <<'PYEOF'
import io, sys
p = sys.argv[1]
s = io.open(p, encoding="utf-8").read()
anchor = "    bar.innerHTML='<b style=\"color:#ef4444\">⚠️ 有 '+expired.length+' 个账号登录已失效，后台任务被酷狗官方拒绝、未执行</b><br>'\n"
if "需要你处理：有" in s:
    print("    frontend: already patched")
elif anchor in s:
    replacement = (
       "    // [2026-12-13] card-user banner: plain language, impact + how to recover\n"
       "    const isCardUserBanner = (typeof ROLE!=='undefined' && ROLE==='card');\n"
       "    if(isCardUserBanner){\n"
       "      bar.innerHTML='<b style=\"color:#ef4444\">🔔 需要你处理：有 '+expired.length+' 个账号登录已过期，暂时领不到金币</b><br>'\n"
       "        +'<span>'+expired.map(a=>esc(a.name||('#'+a.id))).join('、')+'</span><br>'\n"
       "        +'<span style=\"color:#fca5a5\">这些账号的酷狗登录到期了，系统会暂停它们的任务，<b style=\"color:#ef4444\">在重新扫码前不会产生收益</b>。'\n"
       "        +'请点这些账号卡片上的红色「<b>⚠️ 登录失效·需重新扫码</b>」按钮，用该酷狗号在酷狗 APP 里扫一扫，几秒即可恢复，之后每天自动继续领金币。</span>';\n"
       "    }else{\n"
    )
    s = s.replace(anchor, replacement + anchor, 1)
    tail = "+'（重新扫码前，餐补/宝箱/提现预热会跳过这些号，不再空转刷屏）</span>';\n"
    if tail in s:
        s = s.replace(tail, tail + "    }\n", 1)
    io.open(p, "w", encoding="utf-8").write(s)
    print("    frontend: PATCHED")
else:
    print("    frontend: anchor not found, skipped (card badge still works)")
PYEOF

  # data: auto-detect expired tokens and mark them
  python3 - "$DB" "$APP" <<'PYEOF'
import sqlite3, json, time, sys
db_path, app_path = sys.argv[1], sys.argv[2]
c = sqlite3.connect(db_path); c.row_factory = sqlite3.Row
marked = []
try:
    sys.path.insert(0, app_path)
    from app.providers import coin
    from app.errors import AppError
    rows = c.execute("select id,name,credentials from accounts where platform='kugou' and enabled=1").fetchall()
    for r in rows:
        try:
            coin.get_balance(json.loads(r["credentials"]))
            c.execute("DELETE FROM settings WHERE key=?", ("login_expired:%s" % r["id"],))
        except AppError as e:
            if getattr(e, "code", "") == "KUGOU_TOKEN_EXPIRED":
                c.execute("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)",
                          ("login_expired:%s" % r["id"], "%s,expired" % int(time.time())))
                marked.append(str(r["id"]))
        except Exception:
            pass
    c.commit()
    print("    data: checked %d kugou accounts, marked %d expired -> %s" % (len(rows), len(marked), ",".join(marked) or "none"))
except Exception as ex:
    for aid in (1,4,5,6):
        c.execute("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)",
                  ("login_expired:%s" % aid, "%s,expired" % int(time.time())))
    c.commit()
    print("    data: fallback mark ids 1,4,5,6 (%s)" % str(ex)[:60])
PYEOF
done

# ---- [3/5] collect running processes, then restart ----
echo "[3/5] collecting running services..."
> /tmp/fix_restart_list.txt
for pid in $(pgrep -f "[r]un.py" 2>/dev/null); do
  cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null || true)
  # only touch processes whose cwd is one of our detected site dirs
  in_site=0
  for s in $SITES; do
    [ "$cwd" = "$s" ] && in_site=1 && break
  done
  [ "$in_site" -ne 1 ] && continue
  port=$(tr '\0' '\n' < /proc/$pid/environ 2>/dev/null | grep '^PORT=' | head -1 | cut -d= -f2)
  [ -z "$port" ] && port=5800
  if [ -n "$cwd" ] && [ -f "$cwd/start_server.sh" ]; then
    echo "$cwd|$port" >> /tmp/fix_restart_list.txt
    echo "    will restart: $cwd (port $port)"
  fi
  kill "$pid" 2>/dev/null || true
done

# ---- [4/5] wait for watchdog, restart manually only if needed ----
echo "[4/5] waiting for watchdog to bring services back (22s)..."
sleep 22
while IFS='|' read -r cwd port; do
  if curl -s -m 3 "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
    echo "    already up: $cwd (port $port)"
  else
    (cd "$cwd" && PORT=$port setsid bash start_server.sh >> "$cwd/data/start.log" 2>&1 < /dev/null &)
    echo "    restarted: $cwd (port $port)"
  fi
done < /tmp/fix_restart_list.txt
if [ ! -s /tmp/fix_restart_list.txt ]; then
  echo "    no running process captured; if site is down, run its start_server.sh manually"
fi

# ---- [5/5] verify ----
echo "[5/5] verify:"
for APP in $SITES; do
  echo "  site $APP"
  echo -n "    backend patch:  "; grep -c "2026-12-13 fix" "$APP/app/routes/api.py" 2>/dev/null || echo 0
  echo -n "    frontend patch: "; grep -c "需要你处理" "$APP/app/templates/index.html" 2>/dev/null || echo 0
  echo -n "    expired marks:  "; python3 -c "import sqlite3;c=sqlite3.connect('$APP/data/hanger.db');print(c.execute(\"select count(*) from settings where key like 'login_expired:%'\").fetchone()[0])" 2>/dev/null || echo "?"
done
echo "========== FIX DONE =========="
