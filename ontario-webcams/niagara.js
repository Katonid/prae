// Kameraliste „Niagarafälle“ der App „Webcams live“. Aufbau und Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const MTO = (nr) => ({ foto: `https://511on.ca/map/Cctv/${nr}`, takt: 60, neu: "alle paar Minuten neu", seite: "https://511on.ca/cctv" });
const USA = "Amerikanische Seite";

const KAMERAS = [
  { id: "ni-horseshoe", farben: ["#3a6ab0", "#c8d4e8"], ort: "Horseshoe Falls", blick: "Der große Hufeisenfall von oben", ...YT("qx7gry390YA") },
  { id: "ni-wellandkanal", farben: ["#5a628c", "#d8b898"], ort: "Port Colborne", blick: "Hubbrücke und Schiffe am Wellandkanal", ...YT("yF7XdpkL34w") },
  { id: "ni-skyway", farben: ["#4f6a98", "#c8a888"], ort: "Garden City Skyway", blick: "Hochbrücke über den Wellandkanal", ...MTO(2894) },
  { id: "ni-queenston", farben: ["#4a68a0", "#c8b898"], ort: "Queenston", blick: "Grenzbrücke nach Lewiston", ...MTO(786) },

  // Offizielle Kamera am Aussichtsturm; der Player holt sich seinen Schlüssel selbst.
  { id: "us-maid", gruppe: USA, farben: ["#4a70b0", "#d0dcec"], ort: "Maid of the Mist", blick: "Vom Aussichtsturm auf Fälle und Boote",
    player: "https://vauth.command.verkada.com/__v/maid-of-the-mist/embed/html/264eaadf-95a4-4d41-afb6-13f30b8934a2/",
    seite: "https://www.maidofthemist.com/live-webcam/" },
  { id: "us-fort-niagara", gruppe: USA, farben: ["#3a68b8", "#c88a60"], ort: "Old Fort Niagara", blick: "Vom Leuchtturm auf Festung und Ontariosee", ...YT("Gu_kI56zBp0") },
  { id: "us-peace-bridge", gruppe: USA, farben: ["#3f62a8", "#b8a888"], ort: "Peace Bridge", blick: "Buffalo, Blick nach Kanada über den Niagara", ...YT("DnUFAShZKus") },
  { id: "us-naval-park", gruppe: USA, farben: ["#4a5a84", "#c0b0a0"], ort: "Buffalo, Naval Park", blick: "Museumsschiff USS Little Rock", ...YT("8HHdLeK4QR0") },
  { id: "us-buffalo", gruppe: USA, farben: ["#5068a0", "#d0a888"], ort: "Buffalo, Innenstadt", blick: "Vom Dach des Senders WNED", ...YT("Mb5uJu-64UA") },
];

const EXTERN = [];
