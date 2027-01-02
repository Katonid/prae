// Kameraliste „Ostfriesland“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const LIVESPOTTING = (ordner, id, seite) => ({ stream: `https://cdn.livespotting.com/vpu/${ordner}/${id}.m3u8`, seite });
const NORDERNEY = (nr) => ({ stream: `https://livecam.stream24.net/norderney/_definst_/mp4:norderney${nr}.stream/playlist.m3u8`, seite: "https://www.norderney.de/informationen/service/webcam" });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const BILD = (foto, seite, takt = 120, neu = "alle paar Minuten neu") => ({ foto, takt, neu, seite });
const INSELN = "Auf den Inseln", LAND = "Auf dem Festland";

const KAMERAS = [
  { id: "of-greetsiel", farben: ["#4a5484", "#e0b8a0"], ort: "Greetsiel", blick: "Krabbenkutter im Hafen", ...LIVESPOTTING("cfibaxwe", "v4z1vtoe", "https://www.greetsiel.de/webcam") },
  { id: "of-carolinensiel", farben: ["#544a78", "#f0c890"], ort: "Carolinensiel", blick: "Alte Schiffe im Museumshafen", ...LIVESPOTTING("4br14zyk", "g25n89pk", "https://www.carolinensiel.de/webcam-2") },
  { id: "of-harlesiel", farben: ["#3f6098", "#d8d4d8"], ort: "Harlesiel", blick: "Strand und Hafeneinfahrt", ...LIVESPOTTING("4br14zyk", "b96keym9", "https://www.carolinensiel.de/webcam/webcam-strand") },
  { id: "of-norderney", farben: ["#44649c", "#e8dcc8"], ort: "Norderney", blick: "Vom Wasserturm über Stadt und Meer", ...NORDERNEY(1) },
  { id: "of-norderney-nord", farben: ["#3c64a0", "#e0d8c8"], ort: "Norderney, Nordstrand", blick: "Strand und Nordsee", ...NORDERNEY(3) },
  { id: "of-norderney-west", farben: ["#4c6898", "#e8dcc4"], ort: "Norderney, Weststrand", blick: "Strand und Nordsee", ...NORDERNEY(4) },
  { id: "of-dornumersiel-strand", farben: ["#54608c", "#d8c8c8"], ort: "Dornumersiel, Strand", blick: "Nordseestrand", ...YT("PWe3H9DP6cc") },
  { id: "of-dornumersiel-hafen", farben: ["#3a4a80", "#e0c8a8"], ort: "Dornumersiel, Hafen", blick: "Kutter und Boote", ...YT("QfOEaDVbLaU") },
  { id: "of-bensersiel", farben: ["#505c88", "#e0c0b0"], ort: "Bensersiel", blick: "Hafenbrücke und Ort", ...YT("U8JQGhtRzmE") },
  { id: "of-dangast", farben: ["#3f689c", "#e0d8d0"], ort: "Dangast", blick: "Nordseebad am Jadebusen", ...YT("cwmVqeq9iqY") },
  { id: "of-jadeweserport", farben: ["#5a4a70", "#e0a890"], ort: "JadeWeserPort", blick: "Containerschiffe in Wilhelmshaven", ...YT("nFjLeMQjqF0") },

  { id: "of-borkum-bahnhof", gruppe: INSELN, farben: ["#5a4c78", "#f0b0a0"], ort: "Borkum, Bahnhof", blick: "Inselbahn und Neuer Leuchtturm", ...BILD("https://www.insellust-borkum.de/Webcam/axis2/image.jpg", "https://www.borkum.de/webcams-auf-borkum/") },
  { id: "of-borkum-ort", gruppe: INSELN, farben: ["#54587c", "#e8c0b0"], ort: "Borkum, Ortsmitte", blick: "Fußgängerzone am Bahnhof", ...BILD("https://www.insellust-borkum.de/Webcam/axis1/image.jpg", "https://www.borkum.de/webcams-auf-borkum/") },
  { id: "of-borkum-leuchtturm", gruppe: INSELN, farben: ["#44568c", "#f0d0b0"], ort: "Borkum, Leuchttürme", blick: "Über die Dächer der Stadt", ...BILD("https://www.arthotel-bakker.de/Webcam/image-hq.jpg", "https://www.arthotel-bakker.de/borkum/webcam/") },
  { id: "of-borkum-promenade", gruppe: INSELN, farben: ["#40648c", "#d0d4dc"], ort: "Borkum, Strandpromenade", blick: "Strand und Nordsee", ...FERATEL(3256) },
  { id: "of-norderney-kaiserhof", gruppe: INSELN, farben: ["#4868a0", "#e0d4c4"], ort: "Norderney, Kaiserhof", blick: "Brandung am Nordweststrand", rundblick: true, ...BILD("https://www.norderney-zs.de/fileadmin/webcam/images/norderney-webcam-kaiserhof-medium.jpg", "https://www.norderney-zs.de/unser-service/webcam-norderney") },
  { id: "of-langeoog-strand", gruppe: INSELN, farben: ["#4c6094", "#e8c8b0"], ort: "Langeoog, Hauptstrand", blick: "Über die Dünen auf die Nordsee", ...FERATEL(3261) },
  { id: "of-langeoog-hafen", gruppe: INSELN, farben: ["#546488", "#e8d0a8"], ort: "Langeoog, Sportboothafen", blick: "Hafen am Wattenmeer", ...FERATEL(3260) },
  { id: "of-langeoog-dorf", gruppe: INSELN, farben: ["#6a4c68", "#e0b0a0"], ort: "Langeoog, Dorf", blick: "Backsteinhäuser im Süderloog", ...BILD("https://www.kremer-online.de/cam/image.jpg", "https://www.langeoognews.de/langeoog-aktuell/webcams/") },
  { id: "of-spiekeroog-strand", gruppe: INSELN, farben: ["#3c5c98", "#d8dce4"], ort: "Spiekeroog, Strand", blick: "Dünen, Strand und Nordsee", ...BILD("https://spiekeroog.infomax.online/ftp/webcam/strand/strand.jpg", "https://www.spiekeroog.de/informieren/aktuelles/wetter-webcam-gezeiten", 180) },
  { id: "of-spiekeroog-dorf", gruppe: INSELN, farben: ["#5c4c70", "#f0c090"], ort: "Spiekeroog, Dorf", blick: "Am Inselbad", ...BILD("https://spiekeroog.infomax.online/ftp/webcam/inselbad/inselbad.jpg", "https://www.spiekeroog.de/informieren/aktuelles/wetter-webcam-gezeiten") },

  { id: "of-norddeich", gruppe: LAND, farben: ["#58607c", "#e0c8a0"], ort: "Norddeich, Strand", blick: "Strand und Wattenmeer", ...FERATEL(43010) },
  { id: "of-norddeich-deich", gruppe: LAND, farben: ["#5a607c", "#d8c890"], ort: "Norddeich, Drachenwiese", blick: "Vom Erlebnisbad zum Fährhafen", ...FERATEL(43012) },
  { id: "of-emden", gruppe: LAND, farben: ["#40588c", "#e0b8a8"], ort: "Emden", blick: "Am Eisenbahndock", ...FERATEL(3255) },
  { id: "of-grossesmeer", gruppe: LAND, farben: ["#4c6094", "#f0c890"], ort: "Großes Meer", blick: "Ostfrieslands größter Binnensee", ...BILD("https://www.suedbrookmerland.de/uploads/paddelstation/image.jpg", "https://www.grossesmeer.de/webcam") },
];
const EXTERN = [
  { ort: "Neuharlingersiel", blick: "Drei Kameras am Kutterhafen", seite: "https://www.neuharlingersiel.de/entdecken/webcam/" },
  { ort: "Juist", blick: "Kameras der Insel", seite: "https://www.juist.de/auf-der-insel/die-insel-juist/webcams" },
  { ort: "Leuchtturm Campen", blick: "Deutschlands höchster Leuchtturm, zurzeit gestört", seite: "https://www.greetsiel.de/webcam-campen" },
];
