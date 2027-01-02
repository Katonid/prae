// Kameraliste „Schwarzwald“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const LIVESPOTTING = (ordner, id, seite) => ({ stream: `https://cdn.livespotting.com/vpu/${ordner}/${id}.m3u8`, seite });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const BILD = (foto, seite, takt = 120, neu = "alle paar Minuten neu") => ({ foto, takt, neu, seite });
const LIFTE = "https://www.liftverbund-feldberg.de/aktuelles/webcam";
const FELDBERG = (name) => BILD(`https://webcams.ftp-land-in-sicht.de/feldberg/webcam-${name}.jpg`, LIFTE);
const BLASIEN = (name) => BILD(`https://webcam.hirsch-woelfl.de/stblasien/webcam/${name}.jpg`, LIFTE);
const SEIBELSECKLE = (name) => BILD(`https://www.seibelseckle.de/seibelseckle-webcam${name}.jpg`, "https://www.seibelseckle.de/webcam-schwarzwaldhochstrasse/");
const WILDBAD = "https://www.bad-wildbad.de/de/webcam/";
const HOCH = "Feldberg & Hochschwarzwald", SUED = "Freiburg, Belchen & Todtnau", MITTE = "Triberg, Kinzigtal & Elztal", NORD = "Nordschwarzwald";

const KAMERAS = [
  { id: "sw-wildbad", farben: ["#3a5090", "#e0b890"], ort: "Bad Wildbad", blick: "Vom Sommerberg über das Enztal", ...LIVESPOTTING("qzlr74we", "wk5ju0m2", WILDBAD) },
  { id: "sw-wildbad-kurplatz", farben: ["#50588c", "#d8c0b0"], ort: "Bad Wildbad, Kurplatz", blick: "An der Enz", ...LIVESPOTTING("qzlr74we", "zykw5kx5", WILDBAD) },
  { id: "sw-badenbaden", farben: ["#54487c", "#e8c090"], ort: "Baden-Baden", blick: "Augustaplatz", ...YT("JBKs0WYlbHQ") },
  { id: "sw-merkur", farben: ["#465a94", "#d8d0d8"], ort: "Merkur bei Baden-Baden", blick: "Am Hausberg mit der Bergbahn", ...YT("RqLv2bZFYEM") },

  { id: "sw-feldberg", gruppe: HOCH, farben: ["#4868a8", "#f0dcc0"], ort: "Feldberg, Gipfel", blick: "Auf den höchsten Berg des Schwarzwalds", ...FELDBERG("feldberg640") },
  { id: "sw-seebuck", gruppe: HOCH, farben: ["#4464a4", "#e4e8f4"], ort: "Feldberg, Seebuck", blick: "Talstation der Feldbergbahn", ...FELDBERG("talstation-seebuck640") },
  { id: "sw-grafenmatt", gruppe: HOCH, farben: ["#3f60a4", "#e8ecf8"], ort: "Feldberg, Grafenmatt", blick: "Skihang mit Hütte", ...BLASIEN("grafenmatt") },
  { id: "sw-zeiger", gruppe: HOCH, farben: ["#4a64a0", "#dce0f0"], ort: "Feldberg, Zeigerbahn", blick: "Pisten und Lift", ...BLASIEN("zeigerbahn") },
  { id: "sw-menzenschwand", gruppe: HOCH, farben: ["#50649c", "#e0e0ec"], ort: "Menzenschwander Hütte", blick: "Hänge am Feldberg", ...BLASIEN("menzenhuette") },
  { id: "sw-altglashuetten", gruppe: HOCH, farben: ["#54648c", "#d8d8e4"], ort: "Altglashütten", blick: "Über das Dorf", ...FELDBERG("altglashuetten640") },
  { id: "sw-adlerschanze", gruppe: HOCH, farben: ["#3c5a98", "#f0dcb0"], ort: "Hinterzarten", blick: "Skisprungschanzen im Adler-Skistadion", ...BILD("https://webcam-jwm.ftp-land-in-sicht.de/Adlerschanze/Webcam.jpg", "https://www.schwarzwald-tourismus.info/webcams") },
  { id: "sw-stblasien", gruppe: HOCH, farben: ["#54587c", "#d8d0cc"], ort: "St. Blasien", blick: "Domplatz und die Kuppel des Doms", ...BLASIEN("sparkasse") },
  { id: "sw-stollenbach", gruppe: HOCH, farben: ["#4c5480", "#f0c890"], ort: "Stollenbach", blick: "Skihänge bei Oberried", ...BILD("https://blackforestweather.com/restapi/webcam/picture/latest/8", "https://www.schwarzwald-tourismus.info/webcams", 300) },
  { id: "sw-blumberg", gruppe: HOCH, farben: ["#4a5c8c", "#e0dce0"], ort: "Blumberg-Zollhaus", blick: "Bahnhof der Sauschwänzlebahn", ...BILD("https://webcam-bahnhof.stadt-blumberg.de/webcam.jpg", "https://www.schwarzwald-tourismus.info/webcams") },

  { id: "sw-schauinsland", gruppe: SUED, farben: ["#4664a4", "#f0e0c8"], ort: "Schauinsland", blick: "Von der Bergstation über Freiburg zu den Vogesen", ...FERATEL(3212) },
  { id: "sw-todtnau", gruppe: SUED, farben: ["#3f689c", "#e0dcd8"], ort: "Todtnau", blick: "Vom Hasenhorn über die Stadt", ...BILD("https://webcam.datacreate.de/hasenhorn/webcam-hasenhorn.jpg", "http://www.webcam-todtnau.de") },
  { id: "sw-todtnauberg", gruppe: SUED, farben: ["#3c5ca0", "#e8ecf8"], ort: "Todtnauberg", blick: "Vom Glöcklehof über das Dorf", ...BILD("https://www.gloecklehof.de/cam/cam.jpg", "https://www.gloecklehof.de/") },
  { id: "sw-bucklift", gruppe: SUED, farben: ["#34508c", "#dce4f4"], ort: "Todtnauberg, Bucklift", blick: "Dorf und Skihang", ...BILD("https://www.bucklift-todtnauberg.de/webcam/bucklift640.jpg", "https://www.bucklift-todtnauberg.de/", 300, "etwa alle 30 Minuten neu") },
  { id: "sw-muggenbrunn", gruppe: SUED, farben: ["#3c64ac", "#e4ecf8"], ort: "Muggenbrunn", blick: "Skilifte oberhalb von Todtnau", ...BILD("https://webcam.skizentrum-muggenbrunn.de/webcam.jpg", "https://www.skizentrum-muggenbrunn.de/", 300, "etwa jede Stunde neu") },
  { id: "sw-notschrei", gruppe: SUED, farben: ["#46649c", "#e0e4f0"], ort: "Notschrei", blick: "Lifte auf der Passhöhe", ...BILD("https://www.notschrei-skilifte.de/wp-content/uploads/sites/15/webcam/webcam-notschrei.jpg", "https://www.notschrei-skilifte.de/") },
  { id: "sw-muenstertal", gruppe: SUED, farben: ["#4c5484", "#d8c8d0"], ort: "Münstertal", blick: "Kloster St. Trudpert", ...BILD("https://webcams.ftp-land-in-sicht.de/staufen/klostersttrudpert.jpg", "https://www.schwarzwald-tourismus.info/webcams") },
  { id: "sw-gersbach", gruppe: SUED, farben: ["#565c84", "#d4d0d8"], ort: "Gersbach", blick: "Bergdorf bei Schopfheim", ...BILD("https://gersbach.schopfheim.de/webcam/gersbach/video.jpg", "https://www.schwarzwald-tourismus.info/webcams") },
  { id: "sw-emmendingen", gruppe: SUED, farben: ["#50487c", "#e8c8a0"], ort: "Emmendingen", blick: "Marktplatz", ...BILD("https://webcam.hirsch-woelfl.de/emmendingen/webcam/marktplatz.jpg", "https://www.schwarzwald-tourismus.info/webcams") },

  { id: "sw-schiltach", gruppe: MITTE, farben: ["#6a4a60", "#f0d0a0"], ort: "Schiltach", blick: "Marktplatz mit Fachwerkhäusern", ...BILD("https://schiltach.de/tools/webcam/current2.jpg", "https://www.schiltach.de/") },
  { id: "sw-schonach", gruppe: MITTE, farben: ["#54507c", "#e0c8b0"], ort: "Schonach", blick: "Ort und Weiher bei Triberg", ...BILD("https://www.schonach.de/schonach/webcam/webcam.jpg", "https://www.schonach.de/") },
  { id: "sw-schoenwald", gruppe: MITTE, farben: ["#4468a8", "#f0e0c0"], ort: "Schönwald", blick: "Von der Schanze über den Ort", ...BILD("https://www.schoenwald.net/webcam/schanze/schoenwaldm.jpg", "https://www.schoenwald.net/") },
  { id: "sw-alpirsbach", gruppe: MITTE, farben: ["#3c64a8", "#e0b888"], ort: "Alpirsbach", blick: "Klosterstadt im Kinzigtal", ...BILD("https://www.alpirsbach.net/webcam_alpirsbach/webcam_alpirsbach.jpeg", "https://www.alpirsbach.net/") },
  { id: "sw-elzach", gruppe: MITTE, farben: ["#44609c", "#e0c8c8"], ort: "Elzach", blick: "Vom Rauchengrund über das Elztal", ...BILD("https://www.elztal-wetter-data.de/WebcamRG/image.jpg", "https://www.elztal-wetter-data.de/") },
  { id: "sw-bernau", gruppe: HOCH, farben: ["#50608c", "#e4e0e4"], ort: "Bernau", blick: "Weit über das Hochtal", rundblick: true, ...BILD("https://www.hochtalblick.de/webcam/current.jpg", "https://www.hochtalblick.de/") },

  { id: "sw-freudenstadt", gruppe: NORD, farben: ["#3c60a8", "#f0e0c0"], ort: "Freudenstadt", blick: "Deutschlands größter umbauter Marktplatz", ...BILD("https://www.freudenstadt.de/tools/webcams/oberer_Marktplatz/halfsize.jpg", "https://www.freudenstadt.de/webcam") },
  { id: "sw-baiersbronn", gruppe: NORD, farben: ["#5a4c78", "#f0b070"], ort: "Baiersbronn", blick: "Über das Murgtal", ...BILD("https://webcam.itteleservice.de/webcams/baiersbronn-webcam/webcambaiersbronn/webcam.jpg", "https://www.baiersbronn.de/webcams") },
  { id: "sw-kniebis", gruppe: NORD, farben: ["#4c5c94", "#f0c080"], ort: "Kniebis", blick: "An der Skihütte", ...BILD("https://sv-sz-kniebis.de/kamera/webcamkniebis_huette-jetzt.jpg", "https://sv-sz-kniebis.de/") },
  { id: "sw-ruhestein", gruppe: NORD, farben: ["#50608c", "#dce0ec"], ort: "Ruhestein", blick: "Skihang an der Schwarzwaldhochstraße", ...BILD("https://www.skilift-ruhestein.de/pics/pics/webcam.jpg", "https://www.skilift-ruhestein.de/") },
  { id: "sw-seibelseckle", gruppe: NORD, farben: ["#54587c", "#f0d8a0"], ort: "Seibelseckle", blick: "Am Lift, nahe dem Mummelsee", ...SEIBELSECKLE("") },
  { id: "sw-seibelseckle-berg", gruppe: NORD, farben: ["#54587c", "#e0c8b0"], ort: "Seibelseckle, Bergstation", blick: "Über die Höhen des Nordschwarzwalds", ...SEIBELSECKLE("-bergstation") },
  { id: "sw-seibelseckle-huette", gruppe: NORD, farben: ["#565a84", "#e0dcd8"], ort: "Seibelseckle, Hütte", blick: "Parkplatz und Skihang", ...SEIBELSECKLE("-huette") },
  { id: "sw-achern", gruppe: NORD, farben: ["#5a5878", "#e0ccc0"], ort: "Achern", blick: "Rathausplatz", ...BILD("https://achern.de/tools/webcam/webcam/achern-rathaus1.jpg", "https://www.achern.de/") },
  { id: "sw-lautenbach", gruppe: NORD, farben: ["#5c5470", "#f0c880"], ort: "Lautenbach", blick: "Weinort im Renchtal", ...BILD("https://www.sonnenhof-lautenbach.de/webcam574741/current.jpg", "https://www.sonnenhof-lautenbach.de/") },
  { id: "sw-gaggenau", gruppe: NORD, farben: ["#504c7c", "#d8c4cc"], ort: "Gaggenau", blick: "Über die Stadt im Murgtal", ...BILD("https://www.gaggenau.de/webcam/image00002.jpg", "https://www.gaggenau.de/") },
];
const EXTERN = [
  { ort: "Titisee, Schluchsee und mehr", blick: "Übersicht des Hochschwarzwalds", seite: "https://www.hochschwarzwald.de/service/wetter-webcams" },
  { ort: "Mummelsee", blick: "Auf der Seite des Berghotels", seite: "https://www.mummelsee.de/de_DE/informationen/webcam-2" },
];
