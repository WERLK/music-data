#!/usr/bin/env bash
# scan-poll resilience fix - one command, idempotent, auto backup + restart.
# Console output is ASCII-only so VNC won't garble it.
TS=$(date +%Y%m%d_%H%M%S)
echo "=== SCAN FIX START $TS ==="

SITES=""
while IFS= read -r DB; do
  D=$(dirname "$DB"); A=$(dirname "$D")
  [ -f "$A/app/templates/index.html" ] || continue
  case " $SITES " in *" $A "*) ;; *) SITES="$SITES $A" ;; esac
done < <(find /opt -maxdepth 5 -type f -name hanger.db 2>/dev/null)
[ -z "$SITES" ] && { echo "NO_SITE_FOUND"; exit 1; }
echo "SITES:$SITES"

for A in $SITES; do
  T="$A/app/templates/index.html"
  cp -a "$T" "$T.bak_scan_$TS"
  python3 - "$T" <<'PYEOF'
import io,sys,re
p=sys.argv[1]
s=io.open(p,encoding='utf-8').read()
MARK='2026-12-14 scan-poll fix'
if MARK in s:
    print('  ALREADY_FIXED'); raise SystemExit(0)
pat = re.compile(
    r"      \}catch\(e\)\{\n"
    r"        clearInterval\(scanTimer\); scanTimer = null;\n"
    r"        if\(_scanDone\) return;[^\n]*\n"
    r"(?:.*?\n)*?"
    r"        if\(/会话不存在\|已过期\|expired/i\.test\(em\)\)\{\n"
    r"(?:.*?\n)*?"
    r"        \}else\{\n"
    r"          \$\('scan-status'\)\.textContent = em \|\| SCAN_TEXT\.unknown;\n"
    r"        \}\n"
    r"      \}"
)
m = pat.search(s)
if not m:
    print('  PATTERN_MISS'); raise SystemExit(2)
NEW = """      }catch(e){
        if(_scanDone) return;  // ignore late failures after success
        // 2026-12-14 scan-poll fix: transient errors must NOT stop the poll loop
        const em = (e && e.message) || '';
        if(/会话不存在|已过期|expired/i.test(em)){
          clearInterval(scanTimer); scanTimer = null;
          $('scan-status').innerHTML = '二维码会话已失效。如果手机上已提示登录成功，请稍等 1～2 秒让账号自动添加；<br>若账号没出现，点「🔄 刷新二维码」重新扫一次即可。';
          return;
        }
        $('scan-status').textContent = '网络波动，正在重试…（已扫码请稍候，勿关闭窗口）';
        return;
      }"""
io.open(p,'w',encoding='utf-8').write(s[:m.start()] + NEW + s[m.end():])
print('  PATCHED')
PYEOF
done

> /tmp/sc_restart.txt
for pid in $(pgrep -f "[r]un.py" 2>/dev/null); do
  cwd=$(readlink -f /proc/$pid/cwd 2>/dev/null || true)
  case " $SITES " in *" $cwd "*) ;; *) continue;; esac
  port=$(tr '\0' '\n' < /proc/$pid/environ 2>/dev/null | grep '^PORT=' | head -1 | cut -d= -f2)
  [ -z "$port" ] && port=5800
  [ -f "$cwd/start_server.sh" ] && echo "$cwd|$port" >> /tmp/sc_restart.txt
  kill "$pid" 2>/dev/null || true
done
echo "restarting $(wc -l < /tmp/sc_restart.txt) service(s), waiting 22s for watchdog..."
sleep 22
while IFS='|' read -r cwd port; do
  curl -s -m3 "http://127.0.0.1:$port/health" >/dev/null 2>&1 && continue
  (cd "$cwd" && PORT=$port setsid bash start_server.sh >> "$cwd/data/start.log" 2>&1 < /dev/null &)
done < /tmp/sc_restart.txt

echo "=== VERIFY ==="
for A in $SITES; do
  printf "  mark="; grep -c "2026-12-14 scan-poll fix" "$A/app/templates/index.html" 2>/dev/null || echo 0
done
for p in 5800 5801; do printf "  port %s: " $p; curl -s -m3 -o /dev/null -w "%{http_code}\n" "http://127.0.0.1:$p/health"; done
echo "=== SCAN FIX DONE ==="
