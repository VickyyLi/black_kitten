import fcntl, hashlib, json, os, pathlib, sys, tempfile, time

def record():
    e = json.load(sys.stdin)
    sid = e.get("session_id")
    event = e.get("hook_event_name")
    if not isinstance(sid, str) or not sid: return
    if event == "UserPromptSubmit": status = "busy"
    elif event == "Notification" and e.get("notification_type") == "idle_prompt": status = "done"
    elif event == "Stop": status = "done"
    else: return
    root = pathlib.Path.home() / "Library/Application Support/DutyCat"
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    loc = root / "desk.json"
    key = hashlib.sha256(sid.encode()).hexdigest()[:20]
    with (root / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        db = json.loads(loc.read_text()) if loc.exists() else {}
        old = db.get(key, {})
        name = old.get("label") or " ".join(str(e.get("prompt") or "").split())[:20] or pathlib.Path(e.get("cwd") or "会话").name
        if event == "UserPromptSubmit" and not old.get("named"): name = " ".join(str(e.get("prompt") or name).split())[:20]
        db[key] = dict(old,label=name,sessionID=sid, number=old.get("number") or (1+max((x["number"] for x in db.values()),default=0)), status=status, updated=time.time(), named=bool(old.get("named") or event=="UserPromptSubmit"))
        parent=e.get("parent_session_id") or e.get("parent_chat_session_id")
        if isinstance(parent,str) and parent and parent!=sid:
            db[key]["parentSessionID"]=parent
            ancestor=db.get(hashlib.sha256(parent.encode()).hexdigest()[:20])
            if ancestor:ancestor["sessionID"]=parent
        if status=="done" and old.get("status") not in ("done","stopped"):
            db[key].update(endedAt=db[key]["updated"],endStatus=status)
        with tempfile.NamedTemporaryFile(mode="w",dir=root,delete=False) as tmp:
            json.dump(db,tmp,ensure_ascii=False)
        os.replace(tmp.name,loc)
if __name__ == "__main__":
    try: record()
    except Exception: pass
