// Nur echte Livestreams. Herkunft und Ausschlüsse: CLAUDE.md in diesem Ordner.
// stream: offene HLS-Adresse, spielt sofort. player: Einbettung des Betreibers,
// dient ohne stream als Quelle und sonst als Rückfall.
// tippen: Der Player startet oft erst nach einem Tipp.
const KAMERAS = [
  { id: "schierke", ort: "Schierke", blick: "Vom Harzresort zum Wurmberg, Kamera schwenkt",
    stream: "https://cdn.livespotting.com/vpu/14tn97i7/zq3x8ea9.m3u8",
    player: "https://player.livespotting.com/?alias=5qgdoevz&ch=zq3x8ea9",
    seite: "https://schierke-harzresort.de/webcam/" },
  { id: "torfhaus", ort: "Torfhaus", blick: "Vom Harzresort zum Brocken, Kamera schwenkt",
    stream: "https://cdn.livespotting.com/vpu/qjkdtjva/4ctm3g1a.m3u8",
    player: "https://player.livespotting.com/?alias=PS_9ca4f",
    seite: "https://torfhaus-harzresort.de/webcam/" },
  { id: "braunlage", ort: "Braunlage", blick: "Vom The Hearts Hotel über den Ort, Kamera schwenkt", tippen: true,
    player: "https://rtsp.me/embed/63ZYyHQr/",
    seite: "https://theheartshotel.com/webcam/" },
  { id: "wernigerode", ort: "Wernigerode", blick: "Marktplatz und Rathaus", tippen: true,
    player: "https://start.video-stream-hosting.de/player.html?serverip=62.113.221.6&serverapp=stadtverwaltungWernigerrode-live&live=1&autostart=1&stream1080p=camera1.stream",
    seite: "https://www.hotel-weisser-hirsch.de/webcam-wernigerode/" },
  { id: "bad-harzburg", ort: "Bad Harzburg", blick: "Baumschwebebahn am Burgberg",
    stream: "https://cdn.livespotting.com/vpu/gu43zuoj/y9d76k31_720.m3u8",
    player: "https://player.livespotting.com/?alias=abpb2stm&ch=y9d76k31",
    seite: "https://www.bad-harzburg.de/aktuell/webcam" },
  { id: "blankenburg", ort: "Blankenburg", blick: "Großes Schloss und Bergkirche",
    player: "https://stream.netco.de/LiveApp/play.html?name=SH9Aq4qST1vCrByc21091825466024&playOrder=hls",
    seite: "https://3427e25m43.bautvplus.de/live" },
  { id: "eisleben", ort: "Eisleben", blick: "Marktplatz, am östlichen Harzrand",
    stream: "https://cdn.livespotting.com/vpu/bjanq64x/paxsubp4.m3u8",
    player: "https://player.livespotting.com/?alias=h3wxf7kr&ch=paxsubp4",
    seite: "https://www.eisleben.eu/webcam" },
  { id: "bad-sachsa", ort: "Bad Sachsa", blick: "Ortskamera",
    stoerung: "Am 31.12.2026 meldete diese Kamera „nicht verfügbar“. Sie bleibt in der Liste, falls sie zurückkommt.",
    player: "https://ipcamlive.com/player/player.php?alias=badsachsa&autoplay=1&mute=1",
    seite: "https://ipcamlive.com/badsachsa" },
];

const EXTERN = [
  { ort: "Goslar", blick: "Marktkirche und Marktplatz",
    seite: "https://www.skylinewebcams.com/de/webcam/deutschland/lower-saxony/goslar/marktkirche-und-marktplatz.html" },
  { ort: "Tanne", blick: "Ortsblick im Oberharz",
    seite: "https://www.skylinewebcams.com/de/webcam/deutschland/sachsen-anhalt/oberharz-am-brocken/tanne-im-harz.html" },
];
