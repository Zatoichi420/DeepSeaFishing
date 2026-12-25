import socket,json
_s=None
def cmd(t,p={},to=60):
    global _s
    if _s is None: _s=socket.create_connection(("127.0.0.1",9877),5)
    _s.settimeout(to); _s.sendall(json.dumps({"type":t,"params":p}).encode()); b=b""
    while True:
        c=_s.recv(65536)
        if not c: _s=None; raise RuntimeError("connection closed")
        b+=c
        try: r=json.loads(b); break
        except ValueError: continue
    if r.get("status")!="success": raise RuntimeError(str(r)[:400])
    return r.get("result")
