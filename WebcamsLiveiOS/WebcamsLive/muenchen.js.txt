// Kameraliste „München“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FW = (name, endung = "eu") => ({ foto: `https://www.foto-webcam.${endung}/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.${endung}/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.${endung}/webcam/${name}/` });
const TERRA = (name) => ({ foto: `https://www.terra-hd.com/${name}/img/current/1920.jpg`, takt: 180, neu: "etwa alle 10 Minuten neu",
  seite: `https://www.terra-hd.com/${name}/player.php` });
const UMLAND = "Rund um München", SEEN = "Seen & Alpenrand";

const KAMERAS = [
  { id: "mu-marienplatz-live", farben: ["#4a4f90", "#f0c080"], ort: "Marienplatz", blick: "Neues Rathaus, vom Kaufhaus Ludwig Beck", ...YT("VAS9A0LRGHA") },
  { id: "mu-theresienwiese", farben: ["#3f5498", "#e8c070"], ort: "Theresienwiese", blick: "Der Platz des Oktoberfests", ...YT("X-E4YP9RUJI") },
  { id: "mu-wiesn-schausteller", farben: ["#5a4a88", "#f0b880"], ort: "Theresienwiese, Schaustellerstraße", blick: "Zweiter Blick über die Festwiese", ...YT("MW_4HaVspb8") },
  { id: "mu-bergamlaim", farben: ["#54689c", "#d8c8c0"], ort: "Berg am Laim", blick: "Über den Michaelianger", ...YT("KxWuwC7R5kY") },

  { id: "mu-marienplatz", farben: ["#3f4f98", "#f0b070"], ort: "Frauenkirche und Rathaus", blick: "Vom Alten Rathaus über den Marienplatz", ...FERATEL(3017) },
  { id: "mu-olympiapark", farben: ["#4a68a8", "#c8d0e0"], ort: "Olympiapark", blick: "Vom Olympiaturm auf das Stadion", ...FERATEL(3016) },
  { id: "mu-hauptbahnhof", farben: ["#466098", "#d0c0c8"], ort: "Hauptbahnhof", blick: "Gleise und Innenstadt", ...FERATEL(3015) },
  { id: "mu-isar", farben: ["#6a4a68", "#f0a860"], ort: "Isar am Deutschen Museum", blick: "Flussabwärts über die Stadt", ...TERRA("deutschesmuseum") },
  { id: "mu-isar-sued", farben: ["#70506a", "#f0b878"], ort: "Isar, zweiter Blick", blick: "Vom Deutschen Museum", ...TERRA("deutschesmuseum4") },
  { id: "mu-tum", farben: ["#3f5a90", "#d8c0a8"], ort: "Olympiaturm, Campus", blick: "Über den Olympiapark nach Norden", ...FW("tum-olympiapark") },
  { id: "mu-grosshadern", farben: ["#54588c", "#e0b090"], ort: "Großhadern", blick: "Vom Klinikum zur Innenstadt", ...FW("muenchen") },
  { id: "mu-grosshadern-sued", farben: ["#4a6098", "#e0c8c0"], ort: "Großhadern, Alpenblick", blick: "Nach Süden, bei Föhn bis zu den Alpen", ...FW("lmu-klinikum") },

  { id: "mu-dachau", gruppe: UMLAND, farben: ["#3f5898", "#d8c8b0"], ort: "Dachau", blick: "Vom Rathaus in Richtung München", ...FW("dachau") },
  { id: "mu-fuerstenfeld", gruppe: UMLAND, farben: ["#6a5a80", "#f0d8a8"], ort: "Fürstenfeldbruck", blick: "Klosterkirche Fürstenfeld", ...FW("fuerstenfeld") },
  { id: "mu-wasserburg", gruppe: UMLAND, farben: ["#7a5060", "#f0b070"], ort: "Wasserburg am Inn", blick: "Altstadt und Innbrücke", ...TERRA("wasserburg") },
  { id: "mu-peissenberg", gruppe: UMLAND, farben: ["#4a5a94", "#d0c8d0"], ort: "Hoher Peißenberg", blick: "Weit über das Oberland", ...FW("peissenberg") },

  { id: "mu-tegernsee", gruppe: SEEN, farben: ["#3a5a9c", "#d0d0e4"], ort: "Tegernsee", blick: "Über den See nach Südwesten", ...FW("tegernseewest", "org") },
  { id: "mu-rottach", gruppe: SEEN, farben: ["#44629c", "#e0c0b0"], ort: "Rottach-Egern", blick: "Vom Ufer über den Tegernsee", ...FW("prasserbad", "org") },
  { id: "mu-wallberg", gruppe: SEEN, farben: ["#4664a4", "#c8d4ec"], ort: "Wallberg", blick: "Hoch über dem Tegernsee", ...FW("wallberg", "org") },
  { id: "mu-badwiessee", gruppe: SEEN, farben: ["#3f5590", "#d8c0b8"], ort: "Bad Wiessee", blick: "Vom Sonnenbichl auf den Tegernsee", ...FW("sonnenbichl") },
  { id: "mu-spitzingsee", gruppe: SEEN, farben: ["#54689c", "#dce0ee"], ort: "Spitzingsee", blick: "See und Berge nach Westen", ...FW("spitzingsee", "org") },
  { id: "mu-buchstein", gruppe: SEEN, farben: ["#4a5a98", "#d4d8ec"], ort: "Tegernseer Hütte", blick: "Zwischen Roß- und Buchstein nach Süden", ...FW("buchstein", "org") },
  { id: "mu-kochelsee", gruppe: SEEN, farben: ["#35548c", "#c8ccdc"], ort: "Kochelsee", blick: "Vom Herzogstand ins Oberland", ...FW("kochelsee") },
  { id: "mu-walchensee", gruppe: SEEN, farben: ["#3c5ea0", "#ccd8ee"], ort: "Walchensee", blick: "Vom Herzogstand ins Karwendel", ...FW("herzogstand") },
  { id: "mu-murnau", gruppe: SEEN, farben: ["#5a5a8c", "#e8c090"], ort: "Murnau am Staffelsee", blick: "Über das Moos zu den Bergen", ...FW("murnau") },
  { id: "mu-wendelstein", gruppe: SEEN, farben: ["#4868a8", "#dce4f4"], ort: "Wendelstein", blick: "Von der Bergstation nach Südwesten", ...FW("wendelstein-west") },
];
const EXTERN = [];
