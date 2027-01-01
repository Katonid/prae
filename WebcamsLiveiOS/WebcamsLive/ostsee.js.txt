// Kameraliste der App „Ostsee live“ (Ostholstein und Fehmarn). Die App holt sie von
// GitHub Pages; Herkunft, Takte und Ausschlüsse: CLAUDE.md in diesem Ordner.
// stream: offene HLS-Adresse. mjpeg: Dauerbild des Servers. player: Rückfall.
// foto: Einzelbild, alle `takt` Sekunden neu geholt; neu: gemessener Takt als Text;
// klein: sparsame Fassung für die Übersicht. gruppe: eigener Abschnitt am Ende.
// rundblick: sehr breites Foto, das die App langsam vorbeiziehen lässt.
// farben: Stimmung der Kachel, solange noch kein Bild da ist.
const LS = (pfad) => `https://cdn.livespotting.com/vpu/${pfad}.m3u8`;
const FERATEL = (groesse, kamera) => `https://wtvpict.feratel.com/picture/${groesse}/${kamera}.jpeg`;
const PANOMAX = (groesse, kamera) => `https://live-image.panomax.com/cams/${kamera}/recent_${groesse}.jpg`;
const GROSSENBRODE = (kanal) => `https://webcam.grossenbrode.de/memfs/${kanal}.m3u8`;
const NORDWIND = (name) => `https://srv-streaming-02.nordwind-ev.de/hls/${name}.m3u8`;
const OSTSEELIVE = (nummer) => `https://osl${nummer}.lvstrm.de/hls/stream.m3u8`;
const BUCHT = "https://www.luebecker-bucht-ostsee.de/wetter-webcam";
const TIMMENDORF = "https://timmendorfer-strand.de/webcams-wetter";

const KAMERAS = [
  { id: "heiligenhafen-seebruecke", farben: ["#3f6ea8", "#e8b27a"], ort: "Heiligenhafen", blick: "Seebrücke und Dünen, Kamera schwenkt",
    stream: LS("t3dylco6/ihl42lia"), seite: "https://heiligenhafen-touristik.de/webcams/erlebnis-seebruecke/" },
  { id: "heiligenhafen-hafen", farben: ["#4a5f96", "#d8a890"], ort: "Heiligenhafen, Hafen", blick: "Kutter im Kommunalhafen",
    stream: LS("t3dylco6/nm41s7ks"), seite: "https://heiligenhafen-touristik.de/webcams/hafen/" },
  { id: "weissenhaeuser-strand", farben: ["#3a6c98", "#c8b8b0"], ort: "Weissenhäuser Strand", blick: "Über die Dünen zur Hohwachter Bucht",
    mjpeg: "https://cams.weissenhaeuserstrand.de:8020/mjpg/video.mjpg?videocodec=h264&streamprofile=webstream&fps=5",
    seite: "https://www.weissenhaeuserstrand.de/service-und-info/whs-in-bildern/wetter-webcam/" },
  { id: "grossenbrode-strand", farben: ["#34608f", "#f0b070"], ort: "Großenbrode, Strand", blick: "Südstrand und Promenade",
    stream: GROSSENBRODE("6e94d1e4-9152-47c8-bd60-14a9ddf82289"), seite: "https://www.grossenbrode.de/webcams-wetter" },
  { id: "grossenbrode-ort", farben: ["#5a5a8c", "#e8a878"], ort: "Großenbrode, Promenade", blick: "Platz am Südstrand",
    stream: GROSSENBRODE("650de76a-bcbb-48f7-88be-44a8bb5cf292"), seite: "https://www.grossenbrode.de/webcams-wetter" },
  { id: "grossenbrode-seebruecke", farben: ["#3c7492", "#d8c0a8"], ort: "Großenbrode, Seebrücke", blick: "Vom Steg zurück zum Strand",
    stream: GROSSENBRODE("0fd5bd2e-2eda-4ed3-a190-5eadb897501f"), seite: "https://www.grossenbrode.de/webcams-wetter" },
  { id: "dahme-promenade", farben: ["#4470a0", "#e8c8a0"], ort: "Dahme, Promenade", blick: "Weiter Blick über Platz und Strand",
    stream: NORDWIND("dahme-02"), seite: "https://www.dahme.com/service/wetter-webcams" },
  { id: "dahme-strand", farben: ["#2f6a8c", "#d8c090"], ort: "Dahme, Strand", blick: "Sand, Wasser und Horizont",
    stream: NORDWIND("dahme"), seite: "https://www.dahme.com/service/wetter-webcams" },
  { id: "kellenhusen", farben: ["#3f7a98", "#d8b8a8"], ort: "Kellenhusen", blick: "Strand und Ort von oben, Kamera schwenkt",
    stream: NORDWIND("kellenhusen"), seite: "https://www.kellenhusen.de/webcam" },
  { id: "groemitz-seebruecke", farben: ["#3a4f80", "#f5c070"], ort: "Grömitz, Strand", blick: "Von der Strandhalle zur Seebrücke",
    stream: OSTSEELIVE(7), seite: "https://www.groemitz.de/webcams" },
  { id: "groemitz-duenenpark", farben: ["#54507c", "#c8a8a0"], ort: "Grömitz, Dünenpark", blick: "Promenade und Ostsee",
    stream: OSTSEELIVE(8), seite: "https://www.groemitz.de/webcams" },
  { id: "groemitz-yachthafen", farben: ["#4a6c9c", "#e0d0c0"], ort: "Grömitz, Yachthafen", blick: "Segelzelt und Liegeplätze",
    stream: OSTSEELIVE(9), seite: "https://www.groemitz.de/webcams" },
  { id: "pelzerhaken", farben: ["#3c5a9c", "#f8d090"], ort: "Pelzerhaken", blick: "Strand und Seebrücke bei Neustadt",
    stream: "https://h056.video-stream-hosting.de/balticsoft-rtp/_definst_/mp4:camera.stream/playlist.m3u8",
    player: "https://start.video-stream-hosting.de/player.html?serverip=62.113.210.240&serverapp=balticsoft-rtp&live=1&autostart=1&mute=1&stream720p=camera.stream",
    seite: BUCHT },
  { id: "haffkrug-bruecke", farben: ["#34628c", "#f0c080"], ort: "Haffkrug, Seebrücke", blick: "Vom Wasser auf den Ort",
    stream: LS("y2irrmnv/u3n5fdf4"), seite: BUCHT },
  { id: "haffkrug-strand", farben: ["#2f80b8", "#d0d8e0"], ort: "Haffkrug, Strand", blick: "Über die Lübecker Bucht",
    stream: LS("y2irrmnv/mvqnoovw"), seite: BUCHT },
  { id: "scharbeutz-seebruecke", farben: ["#4a78b0", "#f0b890"], ort: "Scharbeutz, Seebrücke", blick: "Strand und Seebrücke",
    stream: LS("y2irrmnv/1z7st2j5"), seite: BUCHT },
  { id: "scharbeutz-bucht", farben: ["#33558c", "#c8b0b8"], ort: "Scharbeutz, Bucht", blick: "Vom Hoteldach nach Süden",
    stream: LS("y2irrmnv/u8lepbke"), seite: BUCHT },

  { id: "fehmarn-suedstrand", farben: ["#3a78a8", "#e0c090"], ort: "Fehmarn, Südstrand", blick: "Panoramastrand in Burgtiefe",
    foto: "https://strandburgcam.rttgruppe.de/webcam.jpg", takt: 120, neu: "alle 5 Minuten neu", seite: "https://www.strandburg.com/" },
  { id: "fehmarn-burgtiefe", farben: ["#2f5f98", "#a8c0e0"], ort: "Fehmarn, Burgtiefe", blick: "Rundblick vom Utkieker bis zur Sundbrücke", rundblick: true,
    foto: PANOMAX("hd", 4353), klein: PANOMAX("reduced", 4353), takt: 300, neu: "etwa alle 10 Minuten neu", seite: "https://fehmarn.panomax.com/" },
  { id: "fehmarn-gruener-brink", farben: ["#4468b0", "#c8b0c8"], ort: "Fehmarn, Grüner Brink", blick: "Kitestrand an der Nordküste",
    foto: "https://fehmarn.me/webcam.jpg", takt: 120, neu: "alle 5 Minuten neu", seite: "https://fehmarn.me/" },
  { id: "fehmarn-klausdorf", farben: ["#4a7ab0", "#d8d0c0"], ort: "Fehmarn, Klausdorf", blick: "Campingplatz und Ostsee",
    foto: "https://webcamklausdorferstrand.der-echte-norden.de/webcam.jpg", takt: 120, neu: "alle 5 Minuten neu",
    seite: "https://www.camping-klausdorferstrand.de/webcam/" },
  { id: "fehmarn-katharinenhof", farben: ["#6a5f98", "#d0b0c0"], ort: "Fehmarn, Katharinenhof", blick: "Campingplatz an der Ostküste",
    foto: "https://www.camping-katharinenhof.de/webcam/aktuell/aktuell2.jpg", takt: 120, neu: "alle 5 Minuten neu",
    seite: "https://www.camping-katharinenhof.de/de/webcam-katharinenhof.php" },
  { id: "heiligenhafen-yachthafen", farben: ["#50607c", "#d8c8a8"], ort: "Heiligenhafen, Yachthafen", blick: "Stege des Segelvereins",
    foto: "https://webcam.news-solutions.com/svh/svh.jpg", takt: 120, neu: "alle 5 Minuten neu",
    seite: "https://heiligenhafen-touristik.de/webcams/yachthafen-svh/" },
  { id: "heiligenhafen-binnensee", farben: ["#584a68", "#f0c088"], ort: "Heiligenhafen, Segelschule", blick: "Steg im Abendlicht",
    foto: "https://www.bennewitz.de/webcam/current.jpg", takt: 120, neu: "alle 5 Minuten neu", seite: "https://www.segelschule-bennewitz.de/webcam" },
  { id: "heiligenhafen-steinwarder", farben: ["#4f708c", "#c8c8c0"], ort: "Heiligenhafen, Steinwarder", blick: "Strandpanorama", rundblick: true,
    foto: "https://heiligenhafen-fewos.com/webcam/panorama-1920.webp", takt: 300, neu: "etwa alle 15 Minuten neu",
    seite: "https://heiligenhafen-fewos.com/de/webcam" },
  { id: "timmendorfer-strand", farben: ["#3a7888", "#d0c0a8"], ort: "Timmendorfer Strand", blick: "An der Maritim-Seebrücke, Kamera schwenkt",
    foto: FERATEL(36, 3370), klein: FERATEL(37, 3370), takt: 300, neu: "etwa alle 20 Minuten neu", seite: TIMMENDORF + "/maritim-seehotel" },
  { id: "niendorf-hafen", farben: ["#4f5f7c", "#e8b878"], ort: "Niendorf, Hafen", blick: "Fischkutter und Boote",
    foto: FERATEL(36, 3371), klein: FERATEL(37, 3371), takt: 300, neu: "etwa alle 20 Minuten neu", seite: TIMMENDORF + "/niendorfer-hafen" },
  { id: "niendorf-strand", farben: ["#5a78b0", "#f0b8a8"], ort: "Niendorf, Strand", blick: "Seebrücke und Lübecker Bucht",
    foto: FERATEL(36, 3373), klein: FERATEL(37, 3373), takt: 300, neu: "etwa alle 20 Minuten neu", seite: TIMMENDORF + "/niendorf-meerwasserhallenbad" },
  { id: "hemmelsdorfer-see", farben: ["#4a6c94", "#d0a070"], ort: "Hemmelsdorfer See", blick: "Steg und Schilf",
    foto: FERATEL(36, 3372), klein: FERATEL(37, 3372), takt: 300, neu: "etwa alle 20 Minuten neu", seite: TIMMENDORF + "/hemmelsdorfer-see" },

  { id: "malente", gruppe: "Holsteinische Schweiz", farben: ["#3f648c", "#b0c8d8"], ort: "Malente", blick: "Rundblick vom Holzbergturm", rundblick: true,
    foto: PANOMAX("hd", 12890), klein: PANOMAX("reduced", 12890), takt: 300, neu: "etwa alle 10 Minuten neu", seite: "https://wildparkmalente.panomax.com/" },
  { id: "ploen-schloss", gruppe: "Holsteinische Schweiz", farben: ["#54688c", "#e0d0b0"], ort: "Plön, Schloss", blick: "Über den See auf Schloss und Kirche",
    foto: "https://www.webcam-ploen.com/bilder/schloss.jpg", takt: 60, neu: "jede Minute neu", seite: "https://www.webcam-ploen.com/" },
  { id: "ploen-segelhafen", gruppe: "Holsteinische Schweiz", farben: ["#5c5060", "#f8c878"], ort: "Plön, Segelhafen", blick: "Stege am Großen Plöner See",
    foto: "https://webcam1.psv1908.de/live.jpg", takt: 30, neu: "alle paar Sekunden neu", seite: "https://psv1908.de/aktuelles/webcam" },
];

const EXTERN = [
  { ort: "Travemünde", blick: "Livevideo, läuft nur auf der Seite des Betreibers", seite: "https://www.travemuende-tourismus.de/service/webcam-und-wetter" },
  { ort: "Grömitz, Strandpromenade", blick: "Livevideo vom Hotel Strandidyll", seite: "https://www.strandidyll.de/webcam" },
  { ort: "Neustadt, Hafen", blick: "Livevideo der ancora Marina, mit Werbung",
    seite: "https://www.skylinewebcams.com/de/webcam/deutschland/schleswig-holstein/neustadt-in-holstein/ancora-marina.html" },
];
