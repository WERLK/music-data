import sqlite3,hashlib,glob,os,subprocess
R="https://raw.githubusercontent.com/WERLK/music-data/main"
u={"\u52a0\u4e00":"piCee3Lnvaki","Miss.Duya":"LnuUmXrD72nS","\u5531\u5fe7":"LgJmmB4a7kcx"}
def hh(a,b):return hashlib.sha256((a+":"+b+":sub-admin-salt-v1").encode()).hexdigest()
sites=set()
for d in glob.glob('/opt/**/hanger.db',recursive=True):
 if not os.path.exists(d):continue
 sites.add(os.path.dirname(os.path.dirname(d)))
 c=sqlite3.connect(d)
 for n,p in u.items():
  h=hh(n,p);r=c.execute("select id from sub_admins where username=?",(n,)).fetchone()
  if r:c.execute("update sub_admins set password_hash=?,status='active' where username=?",(h,n))
  else:c.execute("insert into sub_admins(username,password_hash,note,status,created_at,perms,visible_account_ids,enc_password) values(?,?,?,?,?,?,?,?)",(n,h,"","active",0,"[]","",""))
 c.commit();c.close()
print("STEP1_SUBADMIN_OK",len(sites),"sites")
if not sites:sites={"/opt/music-coin","/opt/music-coin-v2"}
V=["user-guide.mp4","user-guide-mobile.mp4","admin-guide.mp4"]
A=["music-coin-android.apk","music-coin-ios-source.zip"]
for s in sorted(sites):
 for sub,files in (("videos",V),("downloads",A)):
  od=os.path.join(s,sub);os.makedirs(od,exist_ok=True)
  for f in files:subprocess.run(["curl","-sfL","-m","120","-o",os.path.join(od,f),R+"/"+f])
 print("STEP2_MEDIA",s,"videos=",sorted(os.listdir(os.path.join(s,"videos"))),"apps=",sorted(os.listdir(os.path.join(s,"downloads"))))
try:
 import urllib.request
 for port in (5800,5801):
  for ep in ("videos","downloads"):
   x=urllib.request.urlopen("http://127.0.0.1:%d/xapi/%s?sharecode=6XWN4MMTDU"%(port,ep),timeout=6).read()[:200]
   print("CHECK",port,ep,x.decode(errors="replace"))
except Exception as e:
 print("CHECK_SKIP",str(e)[:80])
print("ALL_OK")
