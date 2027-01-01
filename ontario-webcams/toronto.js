// Kameraliste „Toronto“ der App „Webcams live“. Aufbau und Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const STADT = (nr) => ({ foto: `https://opendata.toronto.ca/transportation/tmc/rescucameraimages/CameraImages/loc${nr}.jpg`,
  takt: 60, neu: "alle paar Minuten neu", seite: "https://open.toronto.ca/dataset/traffic-cameras/" });

const KAMERAS = [
  { id: "to-skyline", farben: ["#3b5fa8", "#e8b08a"], ort: "Toronto, Skyline", blick: "CN Tower, High Park und Ontariosee", ...YT("bbjwotvAvDM") },
  { id: "to-downtown", farben: ["#3a66b0", "#d8b890"], ort: "Downtown", blick: "Hochhäuser und Gardiner Expressway", ...YT("Fo_CvmnCkUY") },
  { id: "to-cntower", farben: ["#4a4f80", "#f0b070"], ort: "CN Tower", blick: "Über die Stadtautobahn zum See", ...YT("dSPD4yLDnKI") },
  { id: "to-railcam", farben: ["#56608c", "#c8b0a0"], ort: "Züge am Gardiner", blick: "GO Train und VIA Rail vor der Skyline", ...YT("HongS1sx4pY") },
  { id: "to-strand", farben: ["#4a68b0", "#d8a8b8"], ort: "Strand am Ontariosee", blick: "Vom Toronto Windsurfing Club", ...YT("1Wx4vPXBtyY") },
  { id: "to-etobicoke", farben: ["#3f5a98", "#e0a880"], ort: "Hochhäuser am See", blick: "Westlich der Innenstadt", ...YT("wkNIlQ7JvO0") },

  { id: "to-yonge-dundas", farben: ["#7a4f70", "#f0b878"], ort: "Yonge und Dundas", blick: "Der belebteste Platz der Stadt", ...STADT(8032) },
  { id: "to-chinatown", farben: ["#8a4a48", "#e8b070"], ort: "Chinatown", blick: "Spadina und Dundas, Straßenbahnkreuz", ...STADT(8165) },
  { id: "to-yorkville", farben: ["#6a4f80", "#d8a890"], ort: "Yonge und Bloor", blick: "Kreuzung mit Diagonalüberweg", ...STADT(8042) },
  { id: "to-altstadt", farben: ["#8a5a48", "#c8b8a8"], ort: "St. Lawrence", blick: "Front Street in der Altstadt", ...STADT(8003) },
  { id: "to-harbourfront", farben: ["#4a5a8c", "#d0b098"], ort: "Queens Quay", blick: "Nahe der Inselfähre", ...STADT(8115) },
  { id: "to-lakeshore", farben: ["#4f5f88", "#c8c0c0"], ort: "Lake Shore Boulevard", blick: "Auffahrt unter dem Gardiner Expressway", ...STADT(9329) },
];

const EXTERN = [];
