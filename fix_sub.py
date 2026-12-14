import sqlite3,hashlib,glob,os
u={"\u52a0\u4e00":"piCee3Lnvaki","Miss.Duya":"LnuUmXrD72nS","\u5531\u5fe7":"LgJmmB4a7kcx"}
def hh(a,b):return hashlib.sha256((a+":"+b+":sub-admin-salt-v1").encode()).hexdigest()
for d in glob.glob('/opt/*/data/hanger.db'):
 if not os.path.exists(d):continue
 c=sqlite3.connect(d);print("==",d)
 for n,p in u.items():
  h=hh(n,p);r=c.execute("select id from sub_admins where username=?",(n,)).fetchone()
  if r:c.execute("update sub_admins set password_hash=?,status='active' where username=?",(h,n));print("FIX",n)
  else:c.execute("insert into sub_admins(username,password_hash,note,status,created_at,perms,visible_account_ids,enc_password) values(?,?,?,?,?,?,?,?)",(n,h,"","active",0,"[]","",""));print("ADD",n)
 c.commit()
for n,p in u.items():print("PW",n,p)
print("SUBFIX_OK")
