// Kameraliste „Bodensee“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const LIVESPOTTING = (ordner, id, ort) => ({ stream: `https://cdn.livespotting.com/vpu/${ordner}/${id}.m3u8`, seite: `https://livespotting.tv/deutschland/${ort}/${id}` });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FW = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const BILD = (foto, seite, takt = 120, neu = "alle paar Minuten neu") => ({ foto, takt, neu, seite });
const FAEHRE = "https://www.stadtwerke-konstanz.de/faehre/webcams/";
const NORD = "Nordufer & Überlinger See", UNTERSEE = "Untersee & Hochrhein", OST = "Lindau, Bregenz & Alpenrand";

const KAMERAS = [
  { id: "bo-meersburg-live", farben: ["#3a5c9c", "#e0c0b0"], ort: "Meersburg", blick: "Vom Staatsweingut über den See zu den Alpen", ...LIVESPOTTING("tb930ow2", "dklf7joy", "meersburg") },
  { id: "bo-uhldingen", farben: ["#3f64a4", "#d8c8c8"], ort: "Unteruhldingen", blick: "Hafen und Insel Mainau", ...LIVESPOTTING("6w5928fd", "kz3gcwmh", "uhldingen-muehlhofen") },
  { id: "bo-lindau-live", farben: ["#466098", "#e8c0a0"], ort: "Lindau", blick: "Vom Park-Camping über den See zu den Alpen", ...LIVESPOTTING("hmepsu74", "vqwdkk04", "lindau-bodensee") },
  { id: "bo-owingen", farben: ["#5a6490", "#e0c8a8"], ort: "Owingen", blick: "Weit über den Linzgau", ...LIVESPOTTING("hhktf8da", "se71tzda", "owingen") },
  { id: "bo-zeppelin", farben: ["#4a68a8", "#d0d4e4"], ort: "Zeppelin-Flugplatz", blick: "Starts und Landungen in Friedrichshafen", ...YT("Iu7iJMTcsoI") },
  { id: "bo-rheinfall", farben: ["#3a5a90", "#dce4f0"], ort: "Rheinfall", blick: "Der große Wasserfall bei Schaffhausen", ...YT("h7RChRwe2mM") },
  { id: "bo-hohenklingen", farben: ["#54588c", "#e8b890"], ort: "Stein am Rhein", blick: "Von der Burg Hohenklingen", ...YT("-FxxQZXOKZk") },

  { id: "bo-inselhotel", farben: ["#3a5a98", "#f0b880"], ort: "Konstanz, Seestraße", blick: "Vom Inselhotel über den Seerhein", ...FERATEL(3207) },
  { id: "bo-werft", farben: ["#3f5088", "#d8b8a0"], ort: "Konstanz, Bodenseewerft", blick: "Steg, Yachthafen und See", ...BILD("https://v-b.de/webcam32.jpg", "https://v-b.de/") },
  { id: "bo-staad", farben: ["#54588c", "#e0c0a8"], ort: "Fähre in Konstanz-Staad", blick: "Warteplatz vor dem Anleger", ...BILD("https://webcam.stadtwerke-konstanz.de/cam_vorplatz_staad.jpg", FAEHRE) },
  { id: "bo-faehre-meersburg", farben: ["#4a5484", "#d0b8b0"], ort: "Fähre in Meersburg", blick: "Warteplatz vor dem Anleger", ...BILD("https://webcam.stadtwerke-konstanz.de/cam_vorplatz_meersburg.jpg", FAEHRE) },
  { id: "bo-seglerverein", farben: ["#3c5ea0", "#d0ccd8"], ort: "Segler-Verein Staad", blick: "Über die Boote nach Südosten", ...BILD("https://www.segler-verein-staad.de/image/cam_1.jpg", "https://www.segler-verein-staad.de/") },

  { id: "bo-ueberlingen", gruppe: NORD, farben: ["#4a68a8", "#e0b8a0"], ort: "Überlingen", blick: "Vom Münsterturm über die Altstadt", ...FERATEL(3111) },
  { id: "bo-haldenhof", gruppe: NORD, farben: ["#3f5898", "#d8c8b0"], ort: "Haldenhof", blick: "Hoch über dem Überlinger See", ...BILD("https://www.gasthaus-haldenhof.de/MOBOTIX/webcam-1.jpg", "https://www.gasthaus-haldenhof.de/webcam/") },
  { id: "bo-hagnau", gruppe: NORD, farben: ["#44629c", "#f0c890"], ort: "Hagnau", blick: "Uferpark und See", ...BILD("https://www.gemeinde-hagnau.de/webcam/webcam/current.jpg", "https://www.gemeinde-hagnau.de/de/Informieren/Webcam-Wetter-Wetterbericht", 180) },
  { id: "bo-hagnau-hafen", gruppe: NORD, farben: ["#3a5a94", "#c8c8d8"], ort: "Hagnau, Hafen", blick: "Boote und Anlegestelle", ...BILD("https://www.gemeinde-hagnau.de/webcam/webcam/hafen.jpg", "https://www.gemeinde-hagnau.de/de/Informieren/Webcam-Wetter-Wetterbericht") },
  { id: "bo-heiligenberg", gruppe: NORD, farben: ["#5a5a88", "#e0c8a0"], ort: "Heiligenberg", blick: "Vom Rathaus über das Salemer Tal", ...BILD("https://www.heiligenberg.de/webcam/wettweb/webcam.jpg", "https://www.heiligenberg.de/") },

  { id: "bo-mettnau", gruppe: UNTERSEE, farben: ["#4a5c94", "#f0c080"], ort: "Radolfzell", blick: "Strandbad auf der Halbinsel Mettnau", ...BILD("https://www.mettnau.com/webcam1/kur1.jpg", "https://www.mettnau.com/") },
  { id: "bo-allensbach", gruppe: UNTERSEE, farben: ["#40588c", "#e8b078"], ort: "Allensbach", blick: "Über den Gnadensee", ...BILD("https://webcam.windoffer.eu/last/last.jpg", "https://webcam.windoffer.eu/") },
  { id: "bo-berlingen", gruppe: UNTERSEE, farben: ["#3a5488", "#d0c0b8"], ort: "Berlingen", blick: "Vom Schweizer Ufer über den Untersee", ...BILD("https://webcam.pipos-bar.ch/mega.jpg", "https://pipos-bar.ch/piposBARWebcam") },

  { id: "bo-badschachen", gruppe: OST, farben: ["#4664a4", "#d8dcec"], ort: "Bad Schachen", blick: "Lindaus Seeufer und die Alpen", ...BILD("https://www.badschachen.de/webcam/bild.jpg", "https://www.badschachen.de/", 300, "tagsüber alle paar Minuten neu") },
  { id: "bo-pfaender", gruppe: OST, farben: ["#4a5a98", "#e0d4e0"], ort: "Pfänder", blick: "Rundblick auf Bregenz und den See", rundblick: true, ...BILD("https://pfaenderbahn.it-wms.com/panorama1_raw.jpg", "https://www.pfaenderbahn.at/service/webcam-wetter/", 300, "etwa alle 10 Minuten neu"), klein: "https://pfaenderbahn.it-wms.com/panorama1.jpg" },
  { id: "bo-kaiserstrand", gruppe: OST, farben: ["#54648c", "#e8c8b0"], ort: "Lochau", blick: "Badehaus am Kaiserstrand", ...BILD("https://www.kaiserstrand.at/webcam/webcam/current.jpg", "https://www.kaiserstrand.at/") },
  { id: "bo-hard", gruppe: OST, farben: ["#3c5a98", "#d0c8d4"], ort: "Hard", blick: "Vom Yachtclub nach Norden auf den See", ...FW("yc-hard-nord") },
  { id: "bo-hard-sued", gruppe: OST, farben: ["#466098", "#d8d0d0"], ort: "Hard, Yachthafen", blick: "Boote vor den Bergen", ...FW("yc-hard-sued") },
  { id: "bo-karren", gruppe: OST, farben: ["#4868a8", "#f0c090"], ort: "Karren bei Dornbirn", blick: "Über das Rheintal zum Bodensee", ...FW("dornbirn") },
  { id: "bo-rorschach", gruppe: OST, farben: ["#3f5490", "#e8b888"], ort: "Rorschach", blick: "Hafen am Schweizer Ufer", ...BILD("https://www.ipcamlive.com/player/snapshot.php?alias=hafenrorschach", "https://www.ipcamlive.com/hafenrorschach", 60, "jede Minute neu") },
  { id: "bo-hochhamm", gruppe: OST, farben: ["#4464a4", "#dce0f0"], ort: "Hochhamm", blick: "Über das Appenzellerland zum Säntis", ...FW("hochhamm") },
];
const EXTERN = [
  { ort: "Säntis, 360°-Panorama", blick: "Zum Drehen und Zoomen", seite: "https://saentis.roundshot.com/" },
];
