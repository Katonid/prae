#!/usr/bin/env python3
"""Kleiner IMAP- und SMTP-Server mit erfundenen Mails, nur auf diesem Rechner.

    python3 pruefserver.py [IMAP-Port] [SMTP-Port] [Anzahl Werbemails]

Anmeldung: ich@beispiel.de / test. Verschicktes landet im Speicher und (per
APPEND) unter „Gesendet“. Die App spricht ihn nur als Debug-Bau und nur unter
dem Namen „localhost“ an.
"""
import base64, re, select, socketserver, sys, threading, time
from email import policy
from email.message import EmailMessage
from email.parser import BytesParser
from email.utils import format_datetime
from datetime import datetime, timedelta, timezone

IMAP = int(sys.argv[1]) if len(sys.argv) > 1 else 11430
SMTP = int(sys.argv[2]) if len(sys.argv) > 2 else 11465
WERBUNG = int(sys.argv[3]) if len(sys.argv) > 3 else 1200
ICH = "Max Beispiel <ich@beispiel.de>"
ERIKA = "Erika Müller <erika@muster.de>"
T0 = datetime(2026, 9, 1, 9, 0, tzinfo=timezone(timedelta(hours=2)))
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAoAAAAKCAYAAACNMs+9AAAAFUlEQVR42mP8z8BQz0AEYBxVSF+FABJADveWkH6oAAAAAElFTkSuQmCC")


class Ordner:
    def __init__(s, name, flaggen=""):
        s.name, s.flaggen, s.mails, s.naechste, s.marke = name, flaggen, {}, 1, {1} if "Trash" in flaggen else set()
    def dazu(s, roh):
        if isinstance(roh, EmailMessage): roh = roh.as_bytes(policy=policy.SMTP)
        s.mails[s.naechste] = roh; s.naechste += 1


def mail(von, an, betreff, text, tage, html=None, **kopf):
    m = EmailMessage()
    m["From"], m["To"], m["Subject"] = von, an, betreff
    m["Date"] = format_datetime(T0 + timedelta(days=tage))
    m["Message-ID"] = kopf.pop("kennung", f"<m{tage}.{abs(hash((von, betreff)))}@beispiel.de>")
    for k, v in kopf.items(): m[k.replace("_", "-")] = v
    if text is not None: m.set_content(text)
    if html:
        if text is None: m.set_content(html, subtype="html")
        else: m.add_alternative(html, subtype="html")
    return m


ein, aus = Ordner("INBOX"), Ordner("Gesendet", "\\Sent")
archiv, korb, spam, entw = Ordner("Archiv/Verein"), Ordner("Papierkorb", "\\Trash"), Ordner("Spamverdacht"), Ordner("Entw&APw-rfe", "\\Drafts")
unter = Ordner("Papierkorb/Alter Ordner")
ORDNER = [ein, aus, archiv, korb, unter, spam, entw]
MOVE = [True]  # nur beim ersten Mal, danach muss es mit COPY gehen

ein.dazu(mail(ERIKA, ICH, "Sommerfest am Waldhaus", "Hallo Max,\n\nkönnen wir das Waldhaus für das Sommerfest mieten? Ich bräuchte bis Freitag eine Rückmeldung.\n\nViele Grüße\nErika", 0, kennung="<fest1@muster.de>"))
aus.dazu(mail(ICH, ERIKA, "Re: Sommerfest am Waldhaus", "Hallo Erika,\n\ndas Waldhaus ist am 12. September frei und kostet 180 €.\n\nGruß\nMax\n\nAm 01.09.2026 um 09:00 schrieb Erika Müller\n<erika@muster.de>:\n\n> Hallo Max,\n>\n> können wir das Waldhaus mieten?\n", 1, In_Reply_To="<fest1@muster.de>", References="<fest1@muster.de>", kennung="<fest2@beispiel.de>"))
m = mail(ERIKA, ICH + ", \"Huber, Jörg\" <joerg@verein.de>", "AW: Sommerfest am Waldhaus", "Prima, anbei der Vertrag und der Lageplan.\n\nErika", 2,
         html="<html><head><style>p{color:red}</style></head><body><p>Prima, anbei der <b>Vertrag</b> und der Lageplan.</p><p>Erika</p><img src='https://beispiel.invalid/zaehlpixel.gif'></body></html>", References="<fest1@muster.de> <fest2@beispiel.de>", kennung="<fest3@muster.de>")
m.add_attachment(b"%PDF-1.4\n%Vertrag\n" + b"x" * 4000, maintype="application", subtype="pdf", filename="Mietvertrag für das Waldhaus – Entwurf.pdf")
m.add_attachment(PNG, maintype="image", subtype="png", filename="Lageplan.png")
ein.dazu(m)
archiv.dazu(m)  # dieselbe Mail ein zweites Mal
aus.dazu(mail(ICH, ERIKA, "Unterschriebener Vertrag", "Liebe Erika,\n\nhier ist er zurück.\n\nMax", 4, kennung="<fest4@beispiel.de>"))
m = mail('"Erika Müller (privat)" <erika.privat@post.de>', ICH, "Kuchenliste", None, 6, html="<div>Hallo Max,</div><div><br></div><div>wer backt was?</div><ul><li>Apfelkuchen &ndash; ich</li><li>K&auml;sekuchen &ndash; J&ouml;rg</li></ul><div>Gr&uuml;&szlig;e</div><img src='cid:bild1'><blockquote>Alter Text</blockquote>")
m.add_related(PNG, maintype="image", subtype="png", cid="<bild1>")
ein.dazu(m)
ein.dazu(("From: =?iso-8859-1?Q?J=F6rg_Huber?= <joerg@verein.de>\r\nTo: ich@beispiel.de\r\nSubject: =?utf-8?B?S2Fzc2VuYmVyaWNodCBmw7w=?=\r\n =?utf-8?B?ciBkZW4gVmVyZWlu?=\r\n"
          "Date: Mon, 7 Sep 2026 18:30:00 +0200 (CEST)\r\nMessage-ID: <jh1@verein.de>\r\nContent-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: 8bit\r\n\r\nHallo Max,\r\nder Kassenbericht ist fällig. Schöne Grüße\r\n").encode("latin-1"))
for i in range(14):
    if i % 2: ein.dazu(mail(ERIKA, ICH, f"Aufgaben Woche {i + 1}", f"Hallo Max,\n\nzu Punkt {i}: Ich kümmere mich um Getränke, Bänke und die Musik. Bitte frag noch beim Bauhof nach, ob wir die Absperrung bekommen.\n\nErika", 8 + i * 5))
    else: aus.dazu(mail(ICH, ERIKA, f"Aufgaben Woche {i + 1}", f"Hallo Erika,\n\nStand heute ({i}): Die Gemeinde hat zugesagt, die Genehmigung kommt per Post.\n\nMax", 8 + i * 5))
aus.dazu(mail(ICH, "joerg@verein.de", "Kassenbericht", "Kommt morgen.", 7, Bcc="Erika <erika@muster.de>"))
korb.dazu(mail(ERIKA, ICH, "Gelöschte Mail", "Im Papierkorb.", 75, kennung="<weg1@muster.de>"))
korb.dazu(mail(ICH, ERIKA, "Gelöschte Antwort", "Auch im Papierkorb.", 76, kennung="<weg2@beispiel.de>"))
korb.dazu(ein.mails[1])  # gelöscht, aber noch im Posteingang
spam.dazu(mail("gewinn@spam.example", ICH, "Gewonnen!", "Klick", 3))
entw.dazu(mail(ICH, ERIKA, "Halber Entwurf", "nicht fertig", 3))
for i in range(WERBUNG):
    ein.dazu(mail(f"Laden {i % 40} <news@laden{i % 40}.example>", ICH, f"Angebot {i}", f"Nur heute, Nummer {i}.", -i / 3))


def q(s):
    if s is None: return b"NIL"
    b = s if isinstance(s, bytes) else str(s).encode("utf-8")
    if any(c > 126 or c < 32 or c in b'"\\' for c in b): return b"{%d}\r\n%s" % (len(b), b)
    return b'"' + b + b'"'

def teile(roh):
    """Zerlegt eine Mail in (Kopf, Rumpf) und ihre Unterteile."""
    kopf, _, rumpf = roh.partition(b"\r\n\r\n")
    m = BytesParser(policy=policy.compat32).parsebytes(kopf + b"\r\n\r\n")
    kinder = []
    if m.get_content_maintype() == "multipart":
        g = b"--" + m.get_boundary().encode()
        for s in (b"\r\n" + rumpf).split(b"\r\n" + g)[1:]:
            if s.startswith(b"--"): break
            kinder.append(teile(s[2:]))
    return m, rumpf, kinder

def parameter(zeile):
    l = re.findall(r';\s*([\w*]+)=(?:"([^"]*)"|([^;\s]+))', zeile or "")
    return b"(" + b" ".join(q(a.upper()) + b" " + q(b or c) for a, b, c in l) + b")" if l else b"NIL"

def aufbau(t):
    m, rumpf, kinder = t
    d = m["Content-Disposition"]
    dispo = b"(" + q(d.split(";")[0].strip()) + b" " + parameter(d) + b")" if d else b"NIL"
    if kinder: return b"(" + b"".join(aufbau(k) for k in kinder) + b" " + q(m.get_content_subtype().upper()) + b" " + parameter(m["Content-Type"]) + b" NIL NIL)"
    a = [q(m.get_content_maintype().upper()), q(m.get_content_subtype().upper()), parameter(m["Content-Type"]), q(m["Content-ID"]), b"NIL",
         q(m["Content-Transfer-Encoding"] or "7BIT"), b"%d" % len(rumpf)]
    if m.get_content_maintype() == "text": a.append(b"%d" % rumpf.count(b"\n"))
    return b"(" + b" ".join(a + [b"NIL", dispo, b"NIL", b"NIL"]) + b")"

def stueck(t, pfad):
    for p in pfad.split("."):
        if t[2]: t = t[2][int(p) - 1]
    return t[1]


class ImapDienst(socketserver.StreamRequestHandler):
    def raus(s, b): s.wfile.write(b if isinstance(b, bytes) else b.encode()); s.wfile.flush()
    def handle(s):
        s.raus("* OK Pruefserver bereit\r\n"); auf = None; drin = False
        while True:
            z = s.rfile.readline()
            if not z: return
            marke, _, b = z.decode().rstrip("\r\n").partition(" ")
            B = b.upper(); print("IMAP", re.sub(r"LOGIN.*", "LOGIN …", b)[:150], flush=True)
            if B == "CAPABILITY": s.raus("* CAPABILITY IMAP4rev1 AUTH=PLAIN IDLE SPECIAL-USE UIDPLUS" + (" MOVE" if MOVE[0] else "") + "\r\n")
            elif B == "AUTHENTICATE PLAIN":
                s.raus("+ \r\n"); drin = base64.b64decode(s.rfile.readline()) == b"\0ich@beispiel.de\0test"
                if not drin: s.raus(f"{marke} NO [AUTHENTICATIONFAILED] Falsches Passwort\r\n"); continue
            elif B == "LOGOUT": s.raus(f"* BYE\r\n{marke} OK bye\r\n"); return
            elif not drin: s.raus(f"{marke} BAD erst anmelden\r\n"); continue
            elif B.startswith("LIST"):
                s.raus('* LIST (\\Noselect) "/" "Archiv"\r\n')
                for o in ORDNER: s.raus(f'* LIST (\\HasNoChildren {o.flaggen}) "/" "{o.name}"\r\n')
            elif B.startswith(("EXAMINE", "SELECT")):
                auf = next(o for o in ORDNER if o.name == b.split(" ", 1)[1][1:-1]); darf = B.startswith("SELECT")
                s.raus(f"* FLAGS (\\Seen)\r\n* {len(auf.mails)} EXISTS\r\n* OK [UIDVALIDITY 77] gueltig\r\n* OK [UIDNEXT {auf.naechste}] naechste\r\n")
            elif B == "IDLE":
                s.raus("+ warte\r\n"); n = len(auf.mails)
                while not select.select([s.connection], [], [], 0.1)[0]:
                    if len(auf.mails) != n: n = len(auf.mails); s.raus(f"* {n} EXISTS\r\n")
                if not s.rfile.readline().upper().startswith(b"DONE"): return
            elif B == "UID SEARCH ALL": s.raus("* SEARCH " + " ".join(map(str, auf.mails)) + "\r\n")
            elif B.startswith("UID FETCH"):
                _, _, menge, was = b.split(" ", 3); nummern = set()
                for t in menge.split(","): a, _, e = t.partition(":"); nummern |= set(range(int(a), int(e or a) + 1))
                aus_ = []
                for lfd, (n, roh) in enumerate(auf.mails.items(), 1):
                    if n not in nummern: continue
                    r = b"* %d FETCH (UID %d" % (lfd, n)
                    if "FLAGS" in was: r += b" FLAGS (%s)" % b" ".join([b"\\Deleted"] * (n in auf.marke) + [b"\\Seen"] * (b"X-Gelesen" in roh))
                    if "INTERNALDATE" in was: r += b' INTERNALDATE "05-Sep-2026 10:00:00 +0200"'
                    h = re.search(r"BODY\.PEEK\[HEADER\.FIELDS \((.*?)\)\]", was)
                    if h:
                        zeilen = re.split(rb"\r\n(?![ \t])", roh.partition(b"\r\n\r\n")[0]); will = set(h[1].upper().split())
                        k = b"".join(x + b"\r\n" for x in zeilen if x.split(b":")[0].decode().upper() in will) + b"\r\n"
                        r += b" BODY[HEADER.FIELDS (%s)] {%d}\r\n%s" % (h[1].encode(), len(k), k)
                    if "BODYSTRUCTURE" in was: r += b" BODYSTRUCTURE " + aufbau(teile(roh))
                    p = re.search(r"BODY\.PEEK\[([\d.]+)\]", was)
                    if p: x = stueck(teile(roh), p[1]); r += b" BODY[%s] {%d}\r\n%s" % (p[1].encode(), len(x), x)
                    aus_.append(r + b")\r\n")
                s.raus(b"".join(aus_))
            elif B.startswith(("UID STORE", "UID MOVE", "UID COPY", "UID EXPUNGE")) and not darf: s.raus(f"{marke} NO nur lesend\r\n"); continue
            elif B.startswith("UID STORE"): (auf.marke.add if "+FLAGS" in B else auf.marke.discard)(int(b.split(" ")[2]))
            elif B.startswith(("UID MOVE", "UID COPY")):
                _, wie, n, ziel = b.split(" ", 3); n = int(n); z = next(o for o in ORDNER if o.name == ziel[1:-1])
                if wie == "MOVE" and not MOVE[0]: s.raus(f"{marke} BAD kein MOVE\r\n"); continue
                if n in auf.marke: z.marke.add(z.naechste)
                z.dazu(auf.mails[n])
                if wie == "MOVE": del auf.mails[n]; MOVE[0] = False
            elif B.startswith("UID EXPUNGE"):
                n = int(b.split(" ")[2])
                if n in auf.marke: del auf.mails[n]
            elif B.startswith("APPEND"):
                name, n = re.match(r'APPEND "(.*?)" .*\{(\d+)\}', b, re.I).groups()
                s.raus("+ bereit\r\n"); roh = s.rfile.read(int(n)); s.rfile.readline()
                next(o for o in ORDNER if o.name == name).dazu(roh)
            else: s.raus(f"{marke} BAD unbekannt\r\n"); continue
            s.raus(f"{marke} OK fertig\r\n")


class SmtpDienst(socketserver.StreamRequestHandler):
    def sag(s, t): s.wfile.write((t + "\r\n").encode()); s.wfile.flush()
    def handle(s):
        s.sag("220 Pruefserver")
        while True:
            z = s.rfile.readline().decode().strip(); Z = z.upper()
            if not z: return
            if Z.startswith("EHLO"): s.sag("250-Pruefserver\r\n250-AUTH LOGIN PLAIN\r\n250 8BITMIME")
            elif Z.startswith("AUTH PLAIN"): s.sag("235 ok" if base64.b64decode(z[11:]) == b"\0ich@beispiel.de\0test" else "535 Falsches Passwort")
            elif Z.startswith("RCPT") and "unbekannt@" in z: s.sag("550 Postfach gibt es nicht")
            elif Z == "DATA":
                s.sag("354 los"); d = b""
                while not d.endswith(b"\r\n.\r\n"): d += s.rfile.readline()
                # An mich selbst: kommt an, zum Prüfen der Benachrichtigungen.
                if b"To: ich@beispiel.de" in d: ein.dazu(d[:-3])
                print("VERSCHICKT\n" + d.decode(), flush=True); s.sag("250 angenommen")
            elif Z == "QUIT": s.sag("221 bye"); return
            else: s.sag("250 ok")


class Server(socketserver.ThreadingTCPServer): allow_reuse_address = True; daemon_threads = True

if __name__ == "__main__":
    threading.Thread(target=Server(("127.0.0.1", SMTP), SmtpDienst).serve_forever, daemon=True).start()
    print(f"IMAP localhost:{IMAP}, SMTP localhost:{SMTP}", flush=True)
    Server(("127.0.0.1", IMAP), ImapDienst).serve_forever()
