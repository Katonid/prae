// Kameraliste der App „Berlin live“. Die App holt sie von GitHub Pages; Herkunft,
// gemessene Takte und Ausschlüsse: CLAUDE.md in diesem Ordner.
// stream: offene HLS-Adresse. youtube: Kennung eines Livestreams bei YouTube.
// foto: Einzelbild, alle `takt` Sekunden neu geholt; neu: gemessener Takt als Text;
// klein: sparsame Fassung für die Übersicht. gruppe: eigener Abschnitt am Ende.
// farben: Stimmung der Kachel, solange noch kein Bild da ist.
const LS = (pfad) => `https://cdn.livespotting.com/vpu/${pfad}.m3u8`;
const FERATEL = (groesse, kamera) => `https://wtvpict.feratel.com/picture/${groesse}/${kamera}.jpeg`;

const KAMERAS = [
  { id: "alexanderplatz", farben: ["#3b4fa8", "#f2a65a"], ort: "Alexanderplatz", blick: "Vom Park Inn über die Stadt, Kamera schwenkt",
    stream: LS("ehlpzb4g/nkw9elfh"), seite: "https://www.parkinn-berlin.de" },
  { id: "tempelhofer-feld", farben: ["#5a5f9c", "#e8b48a"], ort: "Tempelhofer Feld", blick: "Über die Stadtautobahn zum alten Flughafen",
    stream: "https://webcam.spacesquad.de/memfs/4cc37477-2c67-4f88-a7bf-88d5194f087c.m3u8", seite: "https://www.spacesquad.de/livecam/" },
  { id: "wannsee", farben: ["#3a6ab0", "#e9a58c"], ort: "Großer Wannsee", blick: "Von der Segelschule am Großen Fenster",
    stream: LS("v3rx1w78/704ye2pz"), seite: "https://www.segelschule-hering.de/webcam" },
  { id: "mueggelsee", farben: ["#2c4f8c", "#f0b866"], ort: "Müggelsee", blick: "Über das Wasser zu den Müggelbergen",
    stream: LS("k4s2mr06/cc225eef"), seite: "http://alle-an-deck.de" },
  { id: "olympiastadion", farben: ["#6a5aa0", "#d8b8a0"], ort: "Olympiastadion", blick: "Vom Corbusierhaus auf Stadion und Glockenturm",
    youtube: "61b3Jty73Zo", seite: "https://www.youtube.com/watch?v=61b3Jty73Zo" },
  { id: "tiergarten-west", farben: ["#7a4f96", "#f5b25e"], ort: "Tiergarten, Abendseite", blick: "Straße des 17. Juni und S-Bahn-Brücke",
    youtube: "a6k2evUSFOU", seite: "https://www.youtube.com/watch?v=a6k2evUSFOU" },
  { id: "tiergarten-sued", farben: ["#4a5fb0", "#d99a86"], ort: "Tiergarten, Skyline", blick: "Über die Bäume zur südlichen Skyline",
    youtube: "q5s233GZRXM", seite: "https://www.youtube.com/watch?v=q5s233GZRXM" },
  { id: "corbusierhaus", farben: ["#a05a48", "#e8b070"], ort: "Westend, Rundblick", blick: "Vom Dach des Corbusierhauses, Kamera schwenkt",
    youtube: "tw9PIVnDbbA", seite: "https://www.youtube.com/watch?v=tw9PIVnDbbA" },
  { id: "turmfalken", farben: ["#b06a48", "#8fa6d8"], ort: "Turmfalken", blick: "Nistplatz am Corbusierhaus",
    youtube: "2DMOgZSmuMc", seite: "https://www.youtube.com/watch?v=2DMOgZSmuMc" },
  { id: "bauhaus-archiv", farben: ["#565c7c", "#c8ccdc"], ort: "Bauhaus-Archiv", blick: "Neubau mit Glasturm am Landwehrkanal",
    youtube: "swATp4lDNFs", seite: "https://www.youtube.com/watch?v=swATp4lDNFs" },
  { id: "ringbahnbruecke", farben: ["#8a5a3c", "#9cb0e0"], ort: "Ringbahnbrücke", blick: "Brückenbau an der A 100, Kamera schwenkt",
    youtube: "1C4QviGdInQ", seite: "https://www.youtube.com/watch?v=1C4QviGdInQ" },
  { id: "westendbruecke", farben: ["#4c5670", "#d0b090"], ort: "Westendbrücke", blick: "Brückenbau an der A 100 und S-Bahn",
    youtube: "T5tAEShkTh4", seite: "https://www.youtube.com/watch?v=T5tAEShkTh4" },

  { id: "brandenburger-tor", farben: ["#8c6a4a", "#e8d0a0"], ort: "Brandenburger Tor", blick: "Pariser Platz vom Hotel Adlon",
    foto: FERATEL(36, 3385), klein: FERATEL(37, 3385), takt: 300, neu: "etwa alle 20 Minuten neu",
    seite: "https://www.feratel.com/webcams/deutschland/berlin/berlin-hotel-adlon-3385" },
  { id: "rotes-rathaus", farben: ["#8a5234", "#f2c27a"], ort: "Dom und Humboldt Forum", blick: "Vom Roten Rathaus, Kamera schwenkt",
    foto: "https://www.berlin.de/webcams/rathaus/webcam.jpg", takt: 60, neu: "alle 2 Minuten neu",
    seite: "https://www.berlin.de/webcams/4350944-4350835-webcam-am-rotes-rathaus.html" },
  { id: "rbb-hochhaus", farben: ["#9a4f42", "#c8d0e8"], ort: "Charlottenburg", blick: "Vom rbb-Hochhaus am Theodor-Heuss-Platz, Kamera schwenkt",
    foto: "https://www.berlin.de/webcams/fsz/webcam.jpg", takt: 60, neu: "alle 2 Minuten neu",
    seite: "https://www.berlin.de/webcams/4350926-4350835-rbb-fernsehzentrum.html" },
  // Die Adresse trägt eine Signatur des Betreibers, gültig bis 12.02.2029.
  { id: "spreebogen", farben: ["#40609c", "#c8b8a8"], ort: "Spreebogen", blick: "Spree und Hauptbahnhof",
    foto: "https://saseswebcam.blob.core.windows.net/webcampictures/spreebogen.jpg?sp=r&st=2026-02-12T12:20:19Z&se=2029-02-12T20:35:19Z&spr=https&sv=2024-11-04&sr=b&sig=x69JKc75XHN98E0WHTAKXk6v9ut%2FXpxJVr%2FoYU%2ByS1w%3D",
    takt: 120, neu: "alle 5 Minuten neu", seite: "https://www.softed.de/softed-webcam/berlin" },
  { id: "wannsee-pyc", farben: ["#3f6aa8", "#d8c0b0"], ort: "Wannsee, Steganlage", blick: "Potsdamer Yacht-Club",
    foto: "https://www.pyc.de/files/WEBCAM/pyc_cam.jpg", takt: 60, neu: "jede Minute neu", seite: "https://www.pyc.de/" },
  { id: "wannsee-byc", farben: ["#56648c", "#e0c088"], ort: "Wannsee, Hafen", blick: "Berliner Yacht-Club",
    foto: "https://www.byc.berlin/wp-content/uploads/webcam/final.jpg", takt: 60, neu: "jede Minute neu",
    seite: "https://www.byc.berlin/byc-webcam/" },
  { id: "tegeler-see-hafen", farben: ["#4868a8", "#b8c4e0"], ort: "Tegeler See, Hafen", blick: "Boote des Tegeler Segel-Clubs",
    foto: "https://www.tegeler-segel-club.de/webcam/tsc_webcam.jpg", takt: 60, neu: "alle 2 Minuten neu",
    seite: "https://www.tegeler-segel-club.de/" },
  { id: "tegeler-see", farben: ["#5a6078", "#d8c8a8"], ort: "Tegeler See", blick: "Blick über das Wasser",
    foto: "https://www.tegeler-segel-club.de/webcam/tsc_webcam2.jpg", takt: 60, neu: "alle 2 Minuten neu",
    seite: "https://www.tegeler-segel-club.de/" },

  { id: "bad-saarow", gruppe: "Umland", farben: ["#6a5a9c", "#f0b080"], ort: "Bad Saarow", blick: "Scharmützelsee am Theater am See",
    youtube: "nBDQxeKr3rU", seite: "https://www.youtube.com/watch?v=nBDQxeKr3rU" },
  { id: "templin", gruppe: "Umland", farben: ["#a84a3a", "#b8c0d8"], ort: "Templin", blick: "Vom Kirchturm über die Altstadt",
    stream: LS("1uw5hdnh/m55n7ph4"), seite: "https://www.templin.de" },
  { id: "beelitz", gruppe: "Umland", farben: ["#9a5a44", "#a8c0e8"], ort: "Beelitz", blick: "Vom Wasserturm der Spargelstadt",
    stream: LS("dslnpdtz/t6jvxnwb"), seite: "https://beelitz.de" },
  { id: "rathenow", gruppe: "Umland", farben: ["#4a6298", "#d8b0a0"], ort: "Rathenow", blick: "Steckelsdorfer See am Campingplatz",
    stream: LS("ojj7axtx/3j3wr1ua"), seite: "https://www.campingplatz-rathenow.de" },
  { id: "letschin", gruppe: "Umland", farben: ["#a86a48", "#f5cc88"], ort: "Letschin", blick: "Dorfmitte im Oderbruch",
    stream: LS("pdi51ojm/v444kee7"), seite: "https://www.letschin.de/" },
];

const EXTERN = [];
