// Kameraliste „New York“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const MITTE = "Times Square & Midtown", SKYLINE = "Skyline, Brücken & Hafen", RAND = "Coney Island & Umgebung";

const KAMERAS = [
  { id: "ny-timessquare-nord", gruppe: MITTE, farben: ["#4a2c80", "#f08cb0"], ort: "Times Square, Norden", blick: "Vom One Times Square den Broadway hinauf", ...YT("ZxCeWQ3Lcig") },
  { id: "ny-timessquare-kreuzung", gruppe: MITTE, farben: ["#58307c", "#f0a890"], ort: "Times Square, Crossroads", blick: "Broadway und Seventh Avenue", ...YT("KHy_n-EMWY8") },
  { id: "ny-timessquare-sued", gruppe: MITTE, farben: ["#3c3488", "#e890c0"], ort: "Times Square, Süden", blick: "Lichter und Menschenmengen", ...YT("h8DWphcqP6E") },
  { id: "ny-timessquare-skywalk", gruppe: MITTE, farben: ["#4c3484", "#f0c070"], ort: "One Times Square", blick: "Aussichtsterrasse über dem Platz", ...YT("pIIlpLL2z9I") },
  { id: "ny-heraldsquare", gruppe: MITTE, farben: ["#54487c", "#f0c080"], ort: "Herald Square", blick: "Kreuzung vor dem Kaufhaus Macy’s", ...YT("hWcg3CuCEYA") },
  { id: "ny-summit", gruppe: MITTE, farben: ["#2f5aa0", "#d8dcec"], ort: "Summit One Vanderbilt", blick: "Hoch über Midtown Manhattan", ...YT("2_PDaUJbfuI") },
  { id: "ny-bryantpark", gruppe: MITTE, farben: ["#3c4490", "#f0c890"], ort: "Bryant Park", blick: "Eisbahn und Winterdorf", ...YT("huYIgYbYQgM") },
  { id: "ny-westvillage", gruppe: MITTE, farben: ["#4c3c70", "#e0a880"], ort: "West Village", blick: "Sixth Avenue mit dem Jefferson Market", ...YT("Dw7WgLNSem0") },

  { id: "ny-freiheitsstatue", gruppe: SKYLINE, farben: ["#6a3c70", "#ffa860"], ort: "Freiheitsstatue", blick: "Liberty Island", ...YT("o5Ie_LpZ9uk") },
  { id: "ny-wtc", gruppe: SKYLINE, farben: ["#2f60a8", "#f0c898"], ort: "One World Trade Center", blick: "Lower Manhattan über den Hudson", ...YT("5C9oM7C2Q9k") },
  { id: "ny-brooklynbridge", gruppe: SKYLINE, farben: ["#3464a8", "#e0d0c4"], ort: "Brooklyn Bridge", blick: "East River mit Brooklyn und Manhattan Bridge", ...YT("tErYxn2UM5Y") },
  { id: "ny-bruecken", gruppe: SKYLINE, farben: ["#3c4c88", "#e0c0a0"], ort: "Manhattan Bridge", blick: "Brücken vor der Skyline", ...YT("dPJtPUHxH4E") },
  { id: "ny-stgeorge", gruppe: SKYLINE, farben: ["#34407c", "#e8b890"], ort: "Brooklyn Heights", blick: "Brooklyn Bridge und Lower Manhattan", ...YT("1kvGNR_A3DY") },
  { id: "ny-lowermanhattan", gruppe: SKYLINE, farben: ["#2c3c7c", "#f0b880"], ort: "Lower Manhattan", blick: "Von Brooklyn über den East River", ...YT("G2wGAIMZDy0") },
  { id: "ny-queens", gruppe: SKYLINE, farben: ["#5c4078", "#ffb860"], ort: "Skyline von Queens", blick: "Manhattan vom Osten", ...YT("1k6N-KC--K4") },
  { id: "ny-hafen", gruppe: SKYLINE, farben: ["#54447c", "#f0a070"], ort: "Hafen von New York", blick: "Schiffe vor Brooklyn", ...YT("l7b5RFAkKhY") },
  { id: "ny-navyyard", gruppe: SKYLINE, farben: ["#3a4478", "#d8b8a0"], ort: "Brooklyn Navy Yard", blick: "Werft und Skyline", ...YT("obqnslJKrxc") },
  { id: "ny-hudson", gruppe: SKYLINE, farben: ["#34487c", "#e0b8a8"], ort: "Hudson River", blick: "Von der 17th Street nach Süden", ...YT("kE_N1WY7UAY") },
  { id: "ny-ferry34", gruppe: SKYLINE, farben: ["#3c5488", "#d8c8c0"], ort: "East River Ferry", blick: "Anleger an der 34th Street", ...YT("HvCi9fOAqZ0") },

  { id: "ny-coneyisland", gruppe: RAND, farben: ["#2f6cac", "#f0d8a8"], ort: "Coney Island", blick: "Vergnügungspark, Strand und Atlantik", ...YT("H67j7H-7QD0") },
  { id: "ny-lincolnharbor", gruppe: RAND, farben: ["#3468ac", "#e0dce4"], ort: "Weehawken", blick: "Von New Jersey auf Midtown Manhattan", ...YT("vYedsV6r2l0") },
  { id: "ny-sandyhook", gruppe: RAND, farben: ["#5c3c70", "#f0a060"], ort: "Sandy Hook Bay", blick: "Hafeneinfahrt mit der Skyline in der Ferne", ...YT("xIxvTSVeHGk") },
];
const EXTERN = [
  { ort: "New York bei EarthCam", blick: "Viele weitere Kameras", seite: "https://www.earthcam.com/usa/newyork/" },
  { ort: "Freiheitsstatue, Fackel", blick: "Kameras des Nationalparks", seite: "https://www.nps.gov/stli/learn/photosmultimedia/webcams.htm" },
];
