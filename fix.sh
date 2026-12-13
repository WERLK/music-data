#!/usr/bin/env bash
# ============================================================================
# 一键修复：正式站"余额获取失败 / 登录失效" + 卡密用户失效提示
# ----------------------------------------------------------------------------
# 作用：
#   1) 治本[后端]：余额接口检测到 token 失效时自动打标记，前端才能显示
#      "⚠️ 登录失效·需重新扫码"按钮（不再只显示"余额获取失败"却无入口）。
#   2) 提示[前端]：卡密用户登录后，若有名下账号登录失效，顶部显示醒目的
#      红色提示"🔔 需要你处理：有 N 个账号登录已过期，暂时领不到金币 + 扫码恢复指引"。
#   3) 治标[数据]：立即给已过期的账号补上失效标记，页面刷新后马上出现提示。
#   4) 重启 Flask 让改动生效（看门狗约 20 秒自动拉起，网站只短暂中断几秒）。
#
# 用法：把本文件传到服务器 /root/ 下，执行：
#   bash /root/一键修复-登录失效与余额显示.sh
#
# 安全：自动备份数据库和两个程序文件到 data/修复前备份_时间戳/，可随时回滚。
# 幂等：重复执行不会重复打补丁。
# ============================================================================
set -u
APP="/opt/music-coin-hanger"
DB="$APP/data/hanger.db"
API="$APP/app/routes/api.py"
TPL="$APP/app/templates/index.html"
TS=$(date +%Y%m%d_%H%M%S)
BAK="$APP/data/修复前备份_$TS"

echo "========== 一键修复开始 $TS =========="

# ---- 0. 前置检查 ----
for f in "$DB" "$API" "$TPL"; do
  if [ ! -f "$f" ]; then echo "找不到文件：$f"; exit 1; fi
done

# ---- 1. 备份 ----
mkdir -p "$BAK"
cp -a "$DB"  "$BAK/hanger.db"
cp -a "$API" "$BAK/api.py"
cp -a "$TPL" "$BAK/index.html"
echo "[1/5] 已备份到 $BAK"

# ---- 2. 治本[后端]：给余额接口打补丁 ----
python3 - <<'PYEOF'
import io
p = "/opt/music-coin-hanger/app/routes/api.py"
s = io.open(p, encoding="utf-8").read()
old = "    # ---- 酷狗金币中心：官方 user/info 余额 + user/bills 流水 ----\n    b = coin.get_balance(cred)\n"
new = ("    # ---- 酷狗金币中心：官方 user/info 余额 + user/bills 流水 ----\n"
       "    # [2026-12-13 fix] 余额检测到 token 失效时自动打标记，前端才能显示扫码按钮\n"
       "    try:\n        b = coin.get_balance(cred)\n"
       "    except AppError as _be:\n"
       "        if getattr(_be, 'code', '') == 'KUGOU_TOKEN_EXPIRED':\n"
       "            try:\n                db.mark_login_expired(account_id, str(_be))\n"
       "            except Exception:\n                pass\n        raise\n"
       "    try:\n        db.clear_login_expired(account_id)\n"
       "    except Exception:\n        pass\n")
if "[2026-12-13 fix] 余额检测到 token 失效" in s:
    print("[2/5] 后端 api.py 已是修复版，跳过")
elif old in s:
    io.open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
    print("[2/5] 后端 api.py 补丁写入成功")
else:
    print("[2/5] 警告：未找到预期代码段，api.py 未改动（不影响其它步骤）")
PYEOF

# ---- 3. 提示[前端]：给失效横幅加"卡密用户专用提示" ----
python3 - <<'PYEOF'
import io
p = "/opt/music-coin-hanger/app/templates/index.html"
s = io.open(p, encoding="utf-8").read()
anchor = "    bar.innerHTML='<b style=\"color:#ef4444\">⚠️ 有 '+expired.length+' 个账号登录已失效，后台任务被酷狗官方拒绝、未执行</b><br>'\n"
if "需要你处理：有" in s:
    print("[3/5] 前端 index.html 已是修复版，跳过")
elif anchor in s:
    replacement = (
       "    // [2026-12-13] 卡密用户提示：说人话、讲清影响收益+怎么恢复，不暴露后台术语\n"
       "    const isCardUserBanner = (typeof ROLE!=='undefined' && ROLE==='card');\n"
       "    if(isCardUserBanner){\n"
       "      bar.innerHTML='<b style=\"color:#ef4444\">🔔 需要你处理：有 '+expired.length+' 个账号登录已过期，暂时领不到金币</b><br>'\n"
       "        +'<span>'+expired.map(a=>esc(a.name||('#'+a.id))).join('、')+'</span><br>'\n"
       "        +'<span style=\"color:#fca5a5\">这些账号的酷狗登录到期了，系统会暂停它们的任务，<b style=\"color:#ef4444\">在重新扫码前不会产生收益</b>。'\n"
       "        +'请点这些账号卡片上的红色「<b>⚠️ 登录失效·需重新扫码</b>」按钮，用该酷狗号在酷狗 APP 里扫一扫，几秒即可恢复，之后每天自动继续领金币。</span>';\n"
       "    }else{\n"
    )
    s = s.replace(anchor, replacement + anchor, 1)
    # 在管理员分支的 +'（重新扫码前...刷屏）</span>'; 之后补一个闭合大括号
    tail = "+'（重新扫码前，餐补/宝箱/提现预热会跳过这些号，不再空转刷屏）</span>';\n"
    if tail in s:
        s = s.replace(tail, tail + "    }\n", 1)
    io.open(p, "w", encoding="utf-8").write(s)
    print("[3/5] 前端 index.html 补丁写入成功")
else:
    print("[3/5] 警告：未找到前端锚点，index.html 未改动（账号卡片红色按钮仍可用）")
PYEOF

# ---- 4. 治标[数据]：自动检测所有酷狗账号，给 token 失效的补标记 ----
python3 - <<'PYEOF'
import sqlite3, json, time, sys
sys.path.insert(0, "/opt/music-coin-hanger")
from app.providers import coin
from app.errors import AppError
db = "/opt/music-coin-hanger/data/hanger.db"
c = sqlite3.connect(db); c.row_factory = sqlite3.Row
rows = c.execute("select id,name,credentials from accounts where platform='kugou' and enabled=1").fetchall()
marked = []
for r in rows:
    try:
        cred = json.loads(r["credentials"])
        coin.get_balance(cred)                      # 读到余额 = token 有效
        c.execute("DELETE FROM settings WHERE key=?", (f"login_expired:{r['id']}",))
    except AppError as e:
        if getattr(e, "code", "") == "KUGOU_TOKEN_EXPIRED":
            c.execute("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)",
                      (f"login_expired:{r['id']}", f"{int(time.time())},请先登录"))
            marked.append((r["id"], r["name"]))
    except Exception:
        pass
c.commit()
print("[4/5] 已检测 %d 个酷狗账号，%d 个 token 失效已补标记：" % (len(rows), len(marked)))
for aid, name in marked:
    print("        · id=%s %s -> 页面将提示「登录失效·需重新扫码」" % (aid, name))
PYEOF

# ---- 5. 重启 Flask ----
echo "[5/5] 结束当前 Flask，等待看门狗自动拉起新代码..."
pkill -f "python3.11 -u run.py" 2>/dev/null || pkill -f "python3 -u run.py" 2>/dev/null || true
for i in $(seq 1 12); do
    sleep 5
    if curl -s -m 3 "http://127.0.0.1:5800/health" >/dev/null 2>&1; then
        echo "        服务已恢复 ✓"; break
    fi
done
curl -s -m 5 "http://127.0.0.1:5800/health" && echo
echo "========== 修复完成 =========="
echo "卡密用户登录后：名下失效账号会在顶部显示红色「需要你处理」提示，"
echo "点账号卡片红色按钮用酷狗 APP 扫码即自动恢复。备份在：$BAK"
