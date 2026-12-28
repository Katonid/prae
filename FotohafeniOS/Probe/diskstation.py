#!/usr/bin/env python3
"""Eine nachgebaute DiskStation für den Durchlauf im Simulator.

    python3 diskstation.py ORDNER PORT [zertifikat.pem]

Beantwortet nur, was Fotohafen fragt, und das so, wie es der „Synology File
Station Official API“-Guide beschreibt. ORDNER steht für die Freigaben
(ORDNER/home/Photos …). Protokoll je Aufruf auf der Ausgabe. Nur zum Testen.

Die Sitzung läuft nach jeweils 7 Übertragungen ab (Fehler 119): So wird die
Neuanmeldung mitten im Lauf jedes Mal mitgeprüft.
"""
import hashlib, json, os, re, ssl, sys, threading, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

WURZEL = os.path.abspath(sys.argv[1])
KONTO = ("probe", "ge&heim+1")
sitzungen, zaehler, md5, schloss = set(), {}, {}, threading.Lock()


def entpackt(wert):
    try:
        return json.loads(wert)
    except ValueError:
        return wert


def eintrag(pfad):
    voll = WURZEL + pfad
    st = os.stat(voll)
    return {"name": os.path.basename(pfad), "path": pfad, "isdir": os.path.isdir(voll),
            "additional": {"size": st.st_size, "time": {"mtime": int(st.st_mtime)}}}


class Station(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def antwort(self, daten=None, code=None):
        text = {"success": code is None}
        if code is not None:
            text["error"] = {"code": code}
        elif daten is not None:
            text["data"] = daten
        self.roh(json.dumps(text).encode(), "application/json")

    def roh(self, daten, art):
        self.send_response(200)
        self.send_header("Content-Type", art)
        self.send_header("Content-Length", str(len(daten)))
        self.end_headers()
        self.wfile.write(daten)

    def do_GET(self):
        self.bearbeiten(b"")

    def do_POST(self):
        self.bearbeiten(self.rfile.read(int(self.headers.get("Content-Length", 0))))

    def bearbeiten(self, rumpf):
        ziel = urlsplit(self.path)
        p = dict(parse_qsl(ziel.query))
        if "urlencoded" in self.headers.get("Content-Type", ""):
            p.update(parse_qsl(rumpf.decode()))
        api, was = p.get("api", ""), p.get("method")
        print(api.split(".")[-1], was, p.get("folder_path") or p.get("path") or p.get("file_path") or "", flush=True)
        if api == "SYNO.API.Info":
            return self.antwort({"SYNO.API.Auth": {"path": "entry.cgi", "minVersion": 1, "maxVersion": 7}})
        if api == "SYNO.API.Auth":
            if (p.get("account"), p.get("passwd")) != KONTO:
                return self.antwort(code=400)
            sid = uuid.uuid4().hex
            sitzungen.add(sid)
            return self.antwort({"sid": sid, "synotoken": "marke"})
        sid = p.get("_sid")
        if sid not in sitzungen or self.headers.get("X-SYNO-TOKEN") != "marke":
            return self.antwort(code=119)
        if api.endswith(".List") and was == "list_share":
            return self.antwort({"shares": [eintrag("/" + n) for n in sorted(os.listdir(WURZEL))]})
        if api.endswith(".List"):
            pfad = entpackt(p["folder_path"])
            if not os.path.isdir(WURZEL + pfad):
                return self.antwort(code=408)
            alle = [eintrag(pfad + "/" + n) for n in sorted(os.listdir(WURZEL + pfad))]
            return self.antwort({"files": [e for e in alle if e["isdir"] or entpackt(p.get("filetype", "all")) != "dir"]})
        if api.endswith(".CreateFolder"):
            os.makedirs(WURZEL + entpackt(p["folder_path"])[0] + "/" + entpackt(p["name"])[0], exist_ok=True)
            return self.antwort({"folders": []})
        if api.endswith(".MD5"):
            if was == "start":
                nummer = uuid.uuid4().hex
                md5[nummer] = hashlib.md5(open(WURZEL + entpackt(p["file_path"]), "rb").read()).hexdigest()
                return self.antwort({"taskid": nummer})
            return self.antwort({"finished": True, "md5": md5[entpackt(p["taskid"])]})
        if api.endswith(".Thumb"):
            return self.roh(open(WURZEL + entpackt(p["path"]), "rb").read(), "image/jpeg")
        if api.endswith(".Download"):
            return self.roh(open(WURZEL + entpackt(p["path"])[0], "rb").read(), "application/octet-stream")
        if api.endswith(".Upload"):
            return self.annehmen(sid, rumpf)
        self.antwort(code=102)

    def annehmen(self, sid, rumpf):
        with schloss:
            zaehler[sid] = zaehler.get(sid, 0) + 1
            if zaehler[sid] > 7:
                sitzungen.discard(sid)
                return self.antwort(code=119)
        grenze = b"--" + re.search(r'boundary="?([^";]+)', self.headers["Content-Type"]).group(1).encode()
        felder, datei = {}, None
        for teil in rumpf.split(grenze)[1:-1]:
            kopf, inhalt = teil[2:].split(b"\r\n\r\n", 1)
            inhalt = inhalt[:-2]
            name = re.search(rb'name="([^"]*)"', kopf).group(1).decode()
            if b"filename=" in kopf:
                datei = (re.search(rb'filename="([^"]*)"', kopf).group(1).decode(), inhalt)
            else:
                felder[name] = inhalt.decode()
        os.makedirs(WURZEL + felder["path"], exist_ok=True)
        ort = WURZEL + felder["path"] + "/" + datei[0]
        if os.path.exists(ort) and felder.get("overwrite") != "true":
            return self.antwort(code=1805)
        open(ort, "wb").write(datei[1])
        if "mtime" in felder:
            zeit = int(felder["mtime"]) / 1000
            os.utime(ort, (zeit, zeit))
        print("ANGEKOMMEN", ort[len(WURZEL):], len(datei[1]), flush=True)
        self.antwort({})


dienst = ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2])), Station)
if len(sys.argv) > 3:
    k = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    k.load_cert_chain(sys.argv[3])
    dienst.socket = k.wrap_socket(dienst.socket, server_side=True,
                                  # Erst im eigenen Faden aushandeln: Sonst hielte eine
                                  # halb geöffnete Verbindung alle anderen auf.
                                  do_handshake_on_connect=False)
print("bereit", flush=True)
dienst.serve_forever()
