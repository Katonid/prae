// Kameraliste „Paris“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const UMLAND = "Umgebung von Paris";

const KAMERAS = [
  { id: "pa-eiffelturm", farben: ["#3b4a8c", "#f0c070"], ort: "Eiffelturm", blick: "Vom Palais d’Iéna, abends golden beleuchtet",
    stream: "https://visionenvironnement.quanteec.com/contents/encodings/live/6d6a84d6-1f60-4fe8-746c-7561-6665-64-8686-4c545fab07c7d/master.m3u8",
    seite: "https://www.vision-environnement.com/webcam/france/ile-de-france/2868-pariscese/" },
  { id: "pa-daecher", farben: ["#4a4a80", "#e8b080"], ort: "Über den Dächern", blick: "Mit Eiffelturm und Tour Montparnasse", ...YT("QI-PPEW2Bgc") },
  { id: "pa-sacrecoeur", farben: ["#5a5080", "#f0d8c0"], ort: "Sacré-Cœur", blick: "Die weiße Basilika auf dem Montmartre", ...YT("bnp-e484Ksc") },
  { id: "pa-notredame", farben: ["#4a5a90", "#d8b098"], ort: "Seine und Notre-Dame", blick: "Vom Schiff „Le Son de la Terre“", ...YT("7fLVWiTkCbk") },

  { id: "pa-seine", farben: ["#34508c", "#c8b8d0"], ort: "Seine, Pont de Grenelle", blick: "Mit kleiner Freiheitsstatue und Maison de la Radio",
    foto: "https://media.webcam-hd.fr/Pariscam6_1920x1080.jpg", takt: 120, neu: "alle paar Minuten neu", seite: "https://www.meteo-paris.com/ile-de-france/webcam-paris" },
  { id: "pa-arsenal", farben: ["#46608c", "#d0b8a8"], ort: "Port de l’Arsenal", blick: "Hausboote und die Säule der Bastille",
    foto: "https://filmssite.viewsurf.com/fayolle01_live/media.jpg", klein: "https://filmssite.viewsurf.com/fayolle01_live/media_tn.jpg", takt: 300, neu: "etwa alle 20 Minuten neu",
    seite: "https://www.viewsurf.com/univers/plage/vue/18654-france-ile-de-france-paris-port-de-plaisance-de-paris-arsenal" },

  { id: "pa-meudon", gruppe: UMLAND, farben: ["#3a4880", "#c8a8b8"], ort: "Meudon", blick: "Vom Observatorium über ganz Paris", ...YT("SLVgkWuNFog") },
  { id: "pa-athismons", gruppe: UMLAND, farben: ["#5a5078", "#e8b888"], ort: "Athis-Mons", blick: "Platz im Süden von Paris", ...YT("sr3VMDzgZoc") },
  { id: "pa-chavenay", gruppe: UMLAND, farben: ["#4a6098", "#d0c0c0"], ort: "Chavenay", blick: "Flugplatz nordwestlich von Versailles",
    foto: "https://webcamrenault.ovh/webcam.jpg", takt: 300, neu: "etwa alle 15 Minuten neu", seite: "https://www.meteo-paris.com/ile-de-france/webcams" },
];
const EXTERN = [];
