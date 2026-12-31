import datetime, fcntl, hashlib, json, os, pathlib, sys, tempfile, time

HOME=pathlib.Path.home()
ROOT=HOME/"Library/Application Support/DutyCat"
LOGS=HOME/"Library/Application Support/Trae CN/logs"
REAL=b"[realtime] session status update received "
META=b"[MetadataHandler] received metadata "
DONE=b"[DoneHandler] Stream done event received "
# Running, canceled, completed, failed, waiting for user confirmation.
SESSION_STATUS={3:"busy",4:"stopped",5:"done",6:"stopped",8:"waiting"}

def parent_session(j,sid):
    for obj in (j,j.get("context_metadata")):
        if isinstance(obj,dict):
            for field in ("parent_chat_session_id","parent_session_id","parentSessionId","parentSessionID"):
                value=obj.get(field)
                if isinstance(value,str) and value and value!=sid:return value

def event(line):
    fetched=b"[RealtimeEventService] Session fetched: "
    if fetched in line:
        try:
            j=json.loads(line.split(fetched,1)[1]);sid=j["chat_session_id"];parent=parent_session(j,sid)
            if j.get("session_type")=="sub_side_chat" and isinstance(sid,str) and sid and parent:
                return datetime.datetime.fromisoformat(line[:29].decode()).timestamp(),sid,"side",(j.get("user_id"),float(j.get("created_at") or 0),j.get("name")),parent
        except (KeyError,TypeError,ValueError):pass
        return
    route=next((t for t in (b"[Realtime] event: session_updated ",b"[Realtime] event: session_created ") if t in line),None)
    if route:
        try:
            j=json.loads(line.split(route,1)[1]);sid=j["chat_session_id"];uid=j.get("user_id")
            if isinstance(sid,str) and sid and (isinstance(uid,str) or parent_session(j,sid)):
                return datetime.datetime.fromisoformat(line[:29].decode()).timestamp(),sid,"route",uid if isinstance(uid,str) else "",parent_session(j,sid)
        except (KeyError,TypeError,ValueError):pass
        return
    tag=next((t for t in (REAL,META,DONE) if t in line),None)
    if not tag:return
    try:
        j=json.loads(line.split(tag,1)[1])
        sid=j["sessionId"]; stamp=datetime.datetime.fromisoformat(line[:29].decode()).timestamp()
        label=""
        if tag==REAL:
            status=SESSION_STATUS.get(j.get("incomingStatus"))
            stamp=(j.get("updatedAt") or stamp*1000)/1000
        elif tag==META:
            if j.get("message_type")!="task" or j.get("status")!="in_progress":
                return (stamp,sid,"route","",parent_session(j,sid)) if isinstance(sid,str) and parent_session(j,sid) else None
            # Use the turn's creation time, not replay time, to order it against completion.
            created=j.get("chat_start_time") or j.get("created_at")
            status="label"
            if isinstance(created,(int,float)) and created>0:
                stamp=created/1000;status="start"
            parts=(j.get("user_message_context") or {}).get("parsed_query") or []
            for part in parts:
                if isinstance(part,dict) and part.get("type")=="text":
                    raw=(part.get("data") or {}).get("content")
                    if isinstance(raw,str):label=" ".join(raw.split())[:20];break
        else:
            status={"completed":"done","failed":"stopped","cancelled":"stopped","canceled":"stopped","stopped":"stopped"}.get(j.get("status"))
        if status and isinstance(sid,str) and sid:return stamp,sid,status,label,parent_session(j,sid)
    except (TypeError,ValueError,KeyError,AttributeError):pass

def merge(batch,routes,parents,sides=None):
    if not batch:return
    if sides is None:sides={}
    ROOT.mkdir(mode=0o700,parents=True,exist_ok=True)
    path=ROOT/"desk.json"
    with (ROOT/".lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        db=json.loads(path.read_bytes()) if path.exists() else {}; changed=False
        for _,sid,st,uid,parent in batch:
            if st=="side":
                owner,created,title=uid
                if isinstance(owner,str) and owner:routes[sid]=owner
                sides[sid]=(created,title)
            if st=="route" and uid:routes[sid]=uid
            if parent:parents[sid]=parent
        for ts,sid,st,title,_ in sorted(batch,key=lambda e:e[0]):
            key=hashlib.sha256(sid.encode()).hexdigest()[:20];old=db.get(key)
            if st in ("route","side"):continue
            if st in ("label","start"):
                if old and title and ts>=old.get("labelTime",0) and old["label"]!=title:
                    old.update(label=title,labelTime=ts,named=True);changed=True
                if st=="label":continue
                st="busy"
            if old and ts<=old["updated"]:continue
            if not old:
                old=db[key]=dict(number=max((v["number"] for v in db.values()),default=0)+1,label=title or "会话 "+sid[-6:],named=bool(title),labelTime=ts if title else 0)
            if st in ("done","stopped") and old.get("status") not in ("done","stopped"):
                old.update(endedAt=ts,endStatus=st)
            old.update(status=st,updated=ts);changed=True
        for sid in {row[1] for row in batch} | {row[4] for row in batch if row[4]}:
            old=db.get(hashlib.sha256(sid.encode()).hexdigest()[:20]);uid=routes.get(sid)
            fields={"sessionID":sid,"source":"trae"}
            if sid in sides:
                created,title=sides[sid];fields["isSideChat"]=True
                if created>0:fields["sideCreatedAt"]=created
                if isinstance(title,str) and title.strip():fields["sideTitle"]=title
            if uid:fields["accountID"]=uid
            if sid in parents:fields["parentSessionID"]=parents[sid]
            if old and any(old.get(k)!=v for k,v in fields.items()):
                old.update(fields);changed=True
        if changed:
            with tempfile.NamedTemporaryFile(dir=ROOT,mode="w",delete=False) as tmp:json.dump(db,tmp,ensure_ascii=False)
            os.replace(tmp.name,path)

def follow():
    parent=os.getppid();cursor={};paths=[];refresh=0;routes={};parents={};sides={}
    while os.getppid()==parent and parent!=1:
        now=time.time()
        if now>=refresh:
            dirs=sorted((d for d in LOGS.glob("20*T*") if d.is_dir()),reverse=True)
            paths=[p for d in dirs[:2] for p in d.glob("window*/renderer.log") if now-p.stat().st_mtime<86400]
            refresh=now+1
        batch=[]
        for p in paths:
            try:
                s=p.stat();pos,inode=cursor.get(p,(max(0,s.st_size-4*1024*1024),s.st_ino))
                if s.st_ino!=inode or pos>s.st_size:pos=0
                if s.st_size==pos:continue
                with p.open("rb") as f:
                    f.seek(pos)
                    for line in f:
                        if not line.endswith(b"\n"):break
                        pos+=len(line);e=event(line)
                        if e and now-e[0]<86400:batch.append(e)
                cursor[p]=pos,s.st_ino
            except OSError:continue
        merge(batch,routes,parents,sides);time.sleep(.15)
if __name__=="__main__":follow()
