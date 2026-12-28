#!/bin/bash
# Fotohafen im Simulator gegen eine nachgebaute DiskStation laufen lassen.
# Aufruf auf einem Mac:  FotohafeniOS/Probe/probe.sh  — Bilder und
# Protokolle liegen danach in ./probe-ergebnis.
set -o pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
aus="$PWD/probe-ergebnis"; platte="$aus/platte"; B=de.familie.fotohafen; PORT=5443
rm -rf "$aus"; mkdir -p "$platte/home/Photos" "$platte/photo"
g() { perl -e 'alarm shift; exec @ARGV' "$@"; }

# Eine Kopie des Projekts mit dem Selbstlauf darin.
arbeit="$(mktemp -d)"; cp -R "$hier/.." "$arbeit/app"
cp "$hier/Selbstlauf.swift" "$arbeit/app/Fotohafen/"
python3 - "$arbeit/app/Fotohafen" <<'P'
import sys
w = sys.argv[1]
def t(d, a, b):
    s = open(f"{w}/{d}").read(); assert a in s, (d, a); open(f"{w}/{d}", "w").write(s.replace(a, b))
t("Dienste/Hintergrund.swift", "        Hintergrund.anmelden()\n", "        Hintergrund.anmelden()\n        Selbstlauf.beginnen()\n")
# Wo steht ein Lauf gerade?
for i, stelle in enumerate(["            try await aufNetzWarten(werte)\n", "            _ = try await station.adressePruefen()\n",
                            "            try await auftraegeAbgleichen(werte)\n", "            guard !bilder.isEmpty else { return }\n",
                            "            try await bestandEinlesen(werte)\n"]):
    t("Dienste/Sicherung.swift", stelle, stelle + f'            print("LAUF nach Schritt {i}")\n')
t("Dienste/Sicherung.swift", "    private func laufZuEnde() {\n", '    private func laufZuEnde() {\n        print("LAUF zu Ende", nochmal as Any)\n')
t("Dienste/Sicherung.swift", "    func neuAnsetzen(verwerfen: Bool) async {\n", '    func neuAnsetzen(verwerfen: Bool) async {\n        print("LAUF neu ansetzen")\n')
t("FotohafenApp.swift", '@SceneStorage("reiter")', '@AppStorage("reiter")')
t("Views/EinrichtungView.swift", "@State private var angemeldet = false", '@State private var angemeldet = UserDefaults.standard.bool(forKey: "zeigeZiel")')
P
T=$(xcrun simctl list devices available -j | python3 -c "import sys,json;d=json.load(sys.stdin)['devices'];print([x['udid'] for r in d for x in d[r] if 'iPhone' in x['name']][-1])")
(g 120 xcrun simctl boot $T; g 300 xcrun simctl bootstatus $T -b) >/dev/null 2>&1 &
xcodebuild build -project "$arbeit/app/Fotohafen.xcodeproj" -scheme Fotohafen -destination "id=$T" -derivedDataPath "$arbeit/bau" \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" 2>&1 | tee "$aus/bau.log" | grep -E "error:|warning:|BUILD" | sort -u || exit 1
wait

openssl req -x509 -newkey rsa:2048 -nodes -keyout "$arbeit/k.pem" -out "$arbeit/z.pem" -days 300 -subj "/CN=synology" 2>/dev/null
cat "$arbeit/k.pem" "$arbeit/z.pem" > "$arbeit/kz.pem"
python3 "$hier/diskstation.py" "$platte" $PORT "$arbeit/kz.pem" > "$aus/station.log" 2>&1 & D=$!
# Nimmt Verbindungen an und sagt nie etwas: eine hängende DiskStation.
python3 -c "import socket,time
s=socket.create_server(('127.0.0.1',5444)); c=[]
while True: c.append(s.accept())" & D="$D $!"
trap 'kill $D' EXIT

g 150 xcrun simctl install $T "$arbeit"/bau/Build/Products/Debug-iphonesimulator/Fotohafen.app
start() { # Protokollname Argumente
  n=$1; shift
  g 60 xcrun simctl terminate $T $B >/dev/null 2>&1
  xcrun simctl launch --console-pty $T $B -platte "$platte" -port $PORT -AppleLanguages "(de)" -AppleLocale de_DE "$@" > "$aus/$n.log" 2>&1 &
}
foto() { g 45 xcrun simctl io $T screenshot "$aus/$1.png" >/dev/null 2>&1; }
liste() { (cd "$platte" && find . -type f | sort | sed 's/^\.//'); }

start 0-start; sleep 20; foto 0-anmeldung
g 60 xcrun simctl terminate $T $B >/dev/null 2>&1
# Lesen und Hinzufügen sind zwei getrennte Rechte. Was simctl nicht einträgt,
# kommt von Hand in die Rechteliste des Simulators — sonst wartet der Lauf auf
# einen Finger, der „Erlauben“ tippt.
{ for r in photos photos-add; do g 60 xcrun simctl privacy $T grant $r $B; done
  tcc=~/Library/Developer/CoreSimulator/Devices/$T/data/Library/TCC/TCC.db
  sqlite3 "$tcc" ".schema access" "SELECT service,client,auth_value FROM access"
  for r in kTCCServicePhotos kTCCServicePhotosAdd; do
    sqlite3 "$tcc" "INSERT OR REPLACE INTO access(service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) VALUES('$r','$B',0,2,2,2,'UNUSED',0)"
  done
  g 60 xcrun simctl spawn $T launchctl kickstart -k system/com.apple.tccd
  sqlite3 "$tcc" "SELECT service,client,auth_value FROM access"; } > "$aus/rechte.log" 2>&1
sleep 3
start 1-lauf -schritt eins
for i in $(seq 45); do sleep 2; [ "$(grep -c ANGEKOMMEN "$aus/station.log")" -ge 12 ] && break; done
sleep 8; foto 1-gesichert; liste > "$aus/liste-1.txt"
gesendet1=$(grep -c ANGEKOMMEN "$aus/station.log")
start 2-nochmal -schritt nochmal; sleep 25; foto 2-nochmal
gesendet2=$(grep -c ANGEKOMMEN "$aus/station.log")
start 3-zwei -schritt zwei; sleep 5
g 60 xcrun simctl launch $T com.apple.Preferences >/dev/null
for i in $(seq 30); do sleep 2; [ "$(grep -c ANGEKOMMEN "$aus/station.log")" -ge $((gesendet2 + 6)) ] && break; done
gesendet3=$(grep -c ANGEKOMMEN "$aus/station.log")
start 4-station -reiter station; sleep 12; foto 4-station
start 5-einstellungen -reiter einstellungen; sleep 8; foto 5-einstellungen
liste > "$aus/liste-3.txt"
start 6-stumm -schritt stumm; sleep 22; foto 6-stumm

fehler=0
pruefe() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fehler=1; fi; }
Z=/home/Photos/Fotohafen/Probe/2026
hat() { grep -qx "$1" "$aus/liste-3.txt"; }
{
pruefe "zehn Bilder angekommen" '[ $(grep -c "^$Z/11/IMG_00" "$aus/liste-1.txt") -eq 11 ]'
pruefe "Live Photo: Standbild" 'hat $Z/12/IMG_0100.JPG'
pruefe "Live Photo: Video" 'hat $Z/12/IMG_0100.MOV'
pruefe "Bild von 2006 blieb weg" '! grep -q IMG_0999 "$aus/liste-3.txt"'
pruefe "umbenannt vorhanden: per Prüfsumme erkannt" '! grep -q IMG_0200 "$aus/liste-3.txt"'
pruefe "verkleinert vorhanden: nicht noch einmal" '[ $(grep -c IMG_0201 "$aus/liste-3.txt") -eq 1 ]'
pruefe "Namensgleiches ausgewichen" 'hat $Z/11/IMG_0003_1.JPG'
pruefe "im ersten Lauf genau 12 Dateien" '[ $gesendet1 -eq 12 ]'
pruefe "nach vergessener Merkliste nichts doppelt" '[ $gesendet2 -eq $gesendet1 ]'
pruefe "sechs weitere, App im Hintergrund" '[ $gesendet3 -eq $((gesendet2 + 6)) ]'
pruefe "Prüfsumme wurde gefragt" 'grep -q "^MD5 start" "$aus/station.log"'
pruefe "kein Lauf bleibt hängen" 'grep -a "STAND gesamt" "$aus/2-nochmal.log" | tail -1 | grep -q "laeuft false"'
pruefe "stumme DiskStation wird gemeldet" 'grep -aq "laeuft false meldung Die DiskStation ist gerade nicht erreichbar" "$aus/6-stumm.log"'
pruefe "Aufnahmezeit als Dateizeit" '[ "$(stat -f %Sm -t %Y-%m-%d "$platte$Z/11/IMG_0005.JPG")" = 2026-11-05 ]'
echo "gesendet: $gesendet1 / $gesendet2 / $gesendet3, abgelaufene Sitzungen: $(grep -c "Auth login" "$aus/station.log") Anmeldungen"
} | tee "$aus/ergebnis.txt"
cp ~/Library/Logs/DiagnosticReports/*Fotohafen* "$aus/" 2>/dev/null
for f in "$aus"/*.png; do sips -Z 1100 "$f" >/dev/null; done
! grep -q FEHLER "$aus/ergebnis.txt"
