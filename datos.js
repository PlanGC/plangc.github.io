// Tipos de actividad y su color en la app. «Otros» es un cajón interno: no sale en el filtro.
const TIPOS = {
  musica: { nombre: "Música", color: "#5b4bb0" },
  teatro: { nombre: "Teatro y cultura", color: "#ad3580" },
  fiestas: { nombre: "Fiestas", color: "#a0661b" },
  deporte: { nombre: "Deporte", color: "#47753f" },
  talleres: { nombre: "Talleres y conferencias", color: "#0e7c7b" },
  ferias: { nombre: "Ferias y gastronomía", color: "#8a2f2f" },
  otros: { nombre: "Otros", color: "#5f6b70", interno: true },
};

// Nombres que se usaban antes, por si queda algún evento guardado con ellos.
const TIPOS_ANTIGUOS = { cultura: "teatro", cine: "teatro", gastronomia: "ferias", restauracion: "ferias", ocio: "otros" };

// Tipo actual de un evento, también si se guardó con los tipos de antes (igual que Update-Tipo en actualizar.ps1).
function tipoActual(e) {
  const t = e.titulo.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  if (e.tipo === "cultura" && /\bconferencias?\b|\bcharlas?\b|\bcoloquios?\b|\bclub(es)? de lectura/.test(t) &&
    !/\bcine|pelicula|documental|proyeccion/.test(t)) return "talleres";
  const v = TIPOS_ANTIGUOS[e.tipo] || e.tipo;
  if (!TIPOS[v] || v === "otros") return /\btardeos?\b/.test(t) ? "fiestas" : "otros";
  return v;
}

// Coordenadas aproximadas del núcleo de cada municipio: [latitud, longitud].
const MUNICIPIOS = {
  "Agaete": [28.100, -15.700],
  "Agüimes": [27.905, -15.446],
  "Artenara": [28.020, -15.646],
  "Arucas": [28.119, -15.523],
  "Firgas": [28.107, -15.563],
  "Gáldar": [28.147, -15.650],
  "Ingenio": [27.918, -15.434],
  "La Aldea de San Nicolás": [27.983, -15.781],
  "Las Palmas de Gran Canaria": [28.124, -15.430],
  "Mogán": [27.884, -15.723],
  "Moya": [28.111, -15.583],
  "San Bartolomé de Tirajana": [27.925, -15.573],
  "Santa Brígida": [28.032, -15.492],
  "Santa Lucía de Tirajana": [27.912, -15.541],
  "Santa María de Guía": [28.139, -15.633],
  "Tejeda": [27.995, -15.615],
  "Telde": [27.995, -15.417],
  "Teror": [28.060, -15.548],
  "Valleseco": [28.049, -15.575],
  "Valsequillo": [27.986, -15.497],
  "Vega de San Mateo": [28.010, -15.533],
  // Eventos de toda la isla: se situan en el centro.
  "Varios municipios": [27.960, -15.590],
  // Partidos que se juegan fuera: no se pintan en el mapa.
};

// Los eventos están en eventos.js, que genera actualizar.ps1.
