#!/usr/bin/env python3
"""Seeds the live Hearthstitch cloth with the hearth picture: real Place transactions,
one per wallet per round, respecting the 60 s on-chain cooldown. Resumable (done.txt)."""
import os, subprocess, time, sys
from art import cells
B=os.environ.get("GNOKEY","gnokey"); R=os.environ.get("REMOTE","https://rpc.onyx.testnets.gno.land:443")
P="gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch"
PW=open(os.environ["KEY_PASSWORD_FILE"],"rb").read()  # keystore password, never committed
keys=["hearthstitch"]+["hs-hand%d"%i for i in range(1,10)]
done=set(open("done.txt").read().split()) if os.path.exists("done.txt") else set()
def place(k,x,y,c):
    p=subprocess.run([B,"maketx","call","-pkgpath",P,"-func","Place","-args",str(x),"-args",str(y),"-args",str(c),
      "-gas-fee","20000ugnot","-gas-wanted","15000000","-broadcast","-chainid","onyx-1","-remote",R,
      "-insecure-password-stdin",k],input=PW,capture_output=True,timeout=120)
    out=(p.stdout+p.stderr).decode(errors="replace")
    ok="OK!" in out
    msg="" if ok else " | ".join(l for l in out.splitlines() if "Data:" in l or "errors.go" in l)[:300]
    return ok,msg
todo=[c for c in cells if "%d,%d"%(c[0],c[1]) not in done]
rnd=0
while todo:
    t0=time.time(); rnd+=1; batch,todo=todo[:len(keys)],todo[len(keys):]; retry=[]
    for k,(x,y,c) in zip(keys,batch):
        try: ok,msg=place(k,x,y,c)
        except Exception as e: ok,msg=False,str(e)
        if ok or "already has this color" in msg:
            open("done.txt","a").write("%d,%d\n"%(x,y))
        else:
            retry.append((x,y,c)); print("FAIL",k,x,y,c,msg,flush=True)
    todo+=retry
    print("round",rnd,"left",len(todo),flush=True)
    if rnd>60: sys.exit("too many rounds")
    time.sleep(max(0,75-(time.time()-t0)))
print("SEED DONE")
