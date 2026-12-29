const CLAVE = "plangc-eventos";
const $ = (sel) => document.querySelector(sel);

// ---------- Fechas (siempre en hora local, formato AAAA-MM-DD) ----------
const iso = (d) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
const deIso = (s) => { const [a, m, d] = s.split("-").map(Number); return new Date(a, m - 1, d); };
const enDias = (n) => { const d = new Date(); return iso(new Date(d.getFullYear(), d.getMonth(), d.getDate() + n)); };
const mayus = (s) => s.charAt(0).toUpperCase() + s.slice(1);
const fechaLarga = (s) =>
  mayus(deIso(s).toLocaleDateString("es-ES", { weekday: "long", day: "numeric", month: "long" }));
const fechaCorta = (s) => deIso(s).toLocaleDateString("es-ES", { day: "numeric", month: "short" });

// ---------- Datos ----------
function leerPropios() {
  try { return JSON.parse(localStorage.getItem(CLAVE)) || []; } catch { return []; }
}
let propios = leerPropios();

function guardarPropios(lista) {
  try {
    localStorage.setItem(CLAVE, JSON.stringify(lista));
  } catch {
    alert("No se pudo guardar: el navegador no permite almacenar datos.");
    return false;
  }
  propios = lista;
  return true;
}

function guardados() {
  const base = EVENTOS.map((e) => {
    const fecha = e.fecha || enDias(e.dias);
    const fin = e.fechaFin || (e.hastaDias !== undefined ? enDias(e.hastaDias) : fecha);
    return { ...e, fecha, fechaFin: fin };
  });
  return [...base, ...propios.map((e) => ({ ...e, fechaFin: e.fechaFin || e.fecha, propio: true }))]
    .map((e) => ({ ...e, tipo: tipoActual(e) }))
    .sort((a, b) => (a.fecha + (a.hora || "")).localeCompare(b.fecha + (b.hora || "")));
}

// Los estrenos de cine salen solo en el apartado Cine; todo lo demás es la agenda.
const esEstreno = (e) => e.lugar === "En cines" && !e.propio;
const todos = () => guardados().filter((e) => !esEstreno(e));
const estrenos = () => guardados().filter((e) => esEstreno(e) && e.fecha >= enDias(0));

// Proyecciones sueltas (Aula de Cine, documentales…): están en la agenda y también en Cine.
function proyecciones() {
  const hoy = enDias(0);
  return todos().filter((e) => {
    const t = sinTildes(e.titulo);
    return e.tipo === "teatro" && e.fechaFin >= hoy && !terminado(e, hoy) &&
      /^cine:|\b(?:cine|cineforum|documental(?:es)?|peliculas?|proyeccion(?:es)?|cortos|cortometrajes?|largometrajes?)\b/.test(t) &&
      !/\b(?:musical|teatro|exposicion|concierto)\b/.test(t);
  });
}

// ---------- Dias con actividad ----------
// Algunos eventos de varios dias solo abren ciertos dias (ver horarios.ps1).
function activoEn(e, f) {
  if (f < e.fecha || f > e.fechaFin) return false;
  if (e.solo) return e.solo.includes(f);
  if (e.abierto && e.abierto.includes(f)) return true;
  if (e.cerrado && e.cerrado.includes(f)) return false;
  return !e.dias || e.dias.includes(deIso(f).getDay());
}

// Se conserva la última semana: cada día desaparece lo de hace siete días.
const DIAS_GUARDADOS = 7;
// Las webs no publican la hora de fin: un acto de hoy se da por terminado unas horas después de empezar.
const HORAS_DE_MARGEN = 3;
function terminado(e, f) {
  // Sin hora, o si dura varios días (la hora es la de apertura), vale hasta que acaba el día.
  if (f !== enDias(0) || !/^\d{2}:\d{2}$/.test(e.hora || "") || e.horario || e.fechaFin !== e.fecha) return false;
  const [h, m] = e.hora.split(":").map(Number);
  const fin = deIso(f);
  fin.setHours(h + HORAS_DE_MARGEN, m);
  return new Date() >= fin;
}
const visibleEn = (e, f) => f > enDias(-DIAS_GUARDADOS) && activoEn(e, f);

// Al mirar de hoy en adelante no se cuenta lo que ya ha terminado.
function activoEntre(e, desde, hasta, conTerminados = desde < enDias(0)) {
  const fin = e.fechaFin < hasta ? e.fechaFin : hasta;
  for (let f = e.fecha > desde ? e.fecha : desde; f <= fin;) {
    if (visibleEn(e, f) && (conTerminados || !terminado(e, f))) return true;
    const d = deIso(f);
    d.setDate(d.getDate() + 1);
    f = iso(d);
  }
  return false;
}

// ---------- Filtros ----------
const filtros = $("#filtros");
const sinTildes = (s) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();

function rangoFechas() {
  const hoy = enDias(0);
  switch (filtros.cuando.value) {
    case "hoy": return [hoy, hoy];
    case "semana": return [hoy, enDias(6)];
    case "finde": {
      const dia = new Date().getDay(); // 0 = domingo
      return dia === 0 ? [hoy, hoy] : [enDias(6 - dia), enDias(7 - dia)];
    }
    case "rango": return [filtros.desde.value || "0000", filtros.hasta.value || "9999"];
    default: return [hoy, "9999"];
  }
}

// ---------- Filtros de varias opciones ----------
const casillas = (nombre) => [...filtros.querySelectorAll(`input[name="${nombre}"]`)];
// Con todo marcado (o nada) no hay que filtrar.
function marcados(nombre) {
  const todas = casillas(nombre), elegidas = todas.filter((c) => c.checked);
  return elegidas.length === todas.length ? [] : elegidas.map((c) => c.value);
}
// Sin valores concretos, quedan todas marcadas.
function marcar(nombre, valores) {
  casillas(nombre).forEach((c) => { c.checked = !valores.length || valores.includes(c.value); });
}
function resumirFiltros() {
  for (const m of filtros.querySelectorAll(".multi")) {
    const todas = casillas(m.dataset.nombre), elegidas = todas.filter((c) => c.checked);
    m.querySelector("input[data-todos]").checked = elegidas.length === todas.length;
    m.querySelector("summary span").textContent = elegidas.length === todas.length ? m.dataset.todos
      : !elegidas.length ? "Elige…"
      : elegidas.length === 1 ? elegidas[0].parentNode.textContent : `${elegidas.length} elegidos`;
  }
}

// Lo entendido por el asistente que no cabe en los filtros normales.
let pedido = null;

function filtrar(conFecha) {
  const [desde, hasta] = conFecha ? rangoFechas() : ["0000", "9999"];
  return todos().filter((e) =>
    (!marcados("tipo").length || marcados("tipo").includes(e.tipo)) &&
    (!marcados("municipio").length || marcados("municipio").includes(e.municipio)) &&
    (!pedido || Asistente.pasa(e, pedido)) &&
    activoEntre(e, desde, hasta));
}

// ---------- Piezas de interfaz ----------
// Crea elementos con textContent: los datos de fuera nunca se interpretan como HTML.
function el(tag, clase, texto) {
  const n = document.createElement(tag);
  if (clase) n.className = clase;
  if (texto !== undefined) n.textContent = texto;
  return n;
}

// Imagen de fuera: se carga al acercarse y, si falla, desaparece.
function foto(url, clase) {
  if (!/^https:\/\//i.test(url || "")) return "";
  const i = el("img", clase);
  i.loading = "lazy"; i.decoding = "async"; i.alt = ""; i.referrerPolicy = "no-referrer";
  i.onerror = () => i.remove();
  i.src = url;
  return i;
}

function tarjeta(e) {
  const t = el("article", "tarjeta");
  t.style.setProperty("--color", TIPOS[e.tipo].color);
  const etiquetas = el("div", "etiquetas");
  etiquetas.append(el("span", "tipo", TIPOS[e.tipo].nombre));
  if (e.estado) { etiquetas.append(el("span", "cancelado", e.estado)); t.classList.add("anulada"); }
  else if (e.cambio) etiquetas.append(el("span", "cambiado", "Ha cambiado"));
  if (e.propio) etiquetas.append(el("span", "mio", "Solo tú"));
  t.append(foto(e.imagen, "foto"), etiquetas, el("h3", "", e.titulo));
  const cuando = [
    e.fechaFin !== e.fecha ? `Del ${fechaCorta(e.fecha)} al ${fechaCorta(e.fechaFin)}` : "",
    e.horario ? "" : e.hora, e.precio,
  ].filter(Boolean).join(" · ");
  if (cuando) t.append(el("p", "", cuando));
  t.append(el("p", "lugar", [e.lugar, e.municipio].filter(Boolean).join(", ")));
  if (e.cambio && !e.estado) {
    const antes = [e.cambio.fecha && fechaLarga(e.cambio.fecha), e.cambio.hora, e.cambio.lugar].filter(Boolean).join(" · ");
    t.append(el("p", "antes", `Antes: ${antes}`));
  }
  if (e.horario) t.append(el("p", "horario", e.horario));
  else if (e.fechaFin !== e.fecha) t.append(el("p", "horario", "Días y horario por confirmar: consulta la web."));

  const pie = el("div", "pie");
  if (/^https?:\/\//i.test(e.enlace || "")) {
    const a = el("a", "principal", /^https:\/\/www\.google\.com\/search/.test(e.enlace) ? "Buscar información" : "Más información");
    a.href = e.enlace; a.target = "_blank"; a.rel = "noopener noreferrer";
    pie.append(a);
  }
  if (e.propio) {
    const b = el("button", "borrar", "Quitar de mi agenda");
    b.type = "button";
    b.onclick = () => {
      if (confirm(`¿Quitar «${e.titulo}» de tu agenda?`) && guardarPropios(propios.filter((p) => p.id !== e.id))) pintar();
    };
    pie.append(b);
  }
  if (pie.children.length) t.append(pie);
  return t;
}

const vacio = (texto) => el("p", "vacio", texto);

// ---------- Vista: listado ----------
function pintarLista(eventos) {
  const cont = $("#vista-lista");
  cont.replaceChildren();
  if (!eventos.length) return cont.append(vacio("No hay actividades con estos filtros. Prueba a quitar alguno."));
  const hoy = enDias(0);
  const grupos = new Map();
  for (const e of eventos) {
    const clave = e.fecha < hoy && e.fechaFin >= hoy ? "En curso" : e.fecha;
    if (!grupos.has(clave)) grupos.set(clave, []);
    grupos.get(clave).push(e);
  }
  const enCurso = grupos.get("En curso");
  if (enCurso) {
    grupos.delete("En curso");
    cont.append(plegableEnCurso("Actividades de larga duración", enCurso));
  }
  for (const [clave, lista] of grupos) {
    const titulo = (clave === hoy ? "Hoy · " : "") + fechaLarga(clave);
    const rejilla = el("div", "rejilla");
    rejilla.append(...lista.map(tarjeta));
    const jornada = el("section", "jornada");
    const cabecera = el("h2", "dia", titulo);
    cabecera.append(el("small", "", `${lista.length} ${lista.length === 1 ? "plan" : "planes"}`));
    jornada.append(cabecera, rejilla);
    cont.append(jornada);
  }
}

// ---------- Vista: mapa ----------
let mapa, capa;
function pintarMapa(eventos) {
  if (typeof L === "undefined") {
    $("#lienzo-mapa").replaceChildren(vacio("No se pudo cargar el mapa. Comprueba la conexión a internet."));
    return;
  }
  if (!mapa) {
    mapa = L.map("lienzo-mapa").setView([27.96, -15.59], 10);
    L.tileLayer("https://www.ign.es/wmts/ign-base?service=WMTS&request=GetTile&version=1.0.0&layer=IGNBaseTodo&style=default&format=image/jpeg&tilematrixset=GoogleMapsCompatible&tilematrix={z}&tilerow={y}&tilecol={x}",
      { maxZoom: 18, attribution: '© <a href="https://www.ign.es">Instituto Geográfico Nacional</a> · ubicaciones © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' }).addTo(mapa);
    capa = L.layerGroup().addTo(mapa);
  }
  mapa.invalidateSize();
  capa.clearLayers();
  // Los eventos en el mismo punto comparten marcador.
  const puntos = new Map();
  for (const e of eventos) {
    const pos = e.lat !== undefined && e.lng !== undefined ? [e.lat, e.lng] : MUNICIPIOS[e.municipio];
    if (!pos) continue;
    const clave = pos.join();
    if (!puntos.has(clave)) puntos.set(clave, { pos, lista: [] });
    puntos.get(clave).lista.push(e);
  }
  for (const { pos, lista } of puntos.values()) {
    const mismoTipo = lista.every((e) => e.tipo === lista[0].tipo);
    const pin = el("span", "pin", lista.length > 1 ? lista.length : "");
    pin.style.background = mismoTipo ? TIPOS[lista[0].tipo].color : "#1d2b36";
    const globo = el("div", "globo");
    for (const e of lista) globo.append(el("strong", "", fechaLarga(e.fecha)), tarjeta(e));
    L.marker(pos, {
      icon: L.divIcon({ html: pin, className: "", iconSize: [30, 30] }),
      title: lista.map((e) => e.titulo).join(", "),
    }).bindPopup(globo, { maxHeight: 300 }).addTo(capa);
  }
  // Los cines, salvo que se esté buscando otra cosa.
  if (!pedido && (!marcados("tipo").length || marcados("tipo").includes("teatro"))) {
    Cine.marcadores(capa, marcados("municipio"), (id) => { Cine.elegir(id); irA("cine"); window.scrollTo(0, 0); });
  }
}

function irA(nombre) {
  vista = nombre;
  history.replaceState(null, "", `#${vista}`);
  pintar();
}

// ---------- Vista: calendario ----------
let mes = new Date(new Date().getFullYear(), new Date().getMonth(), 1);
let diaElegido = enDias(0);

// Eventos de larga duración: más de una semana y abiertos varios días por semana.
// En el calendario van aparte, para no tapar las citas de cada día.
const esLargo = (e) =>
  !e.solo && (!e.dias || e.dias.length > 2) && (deIso(e.fechaFin) - deIso(e.fecha)) / 864e5 > 7;

// Bloque plegado con fichas pequeñas; recuerda si se dejó abierto.
let enCursoAbierto = false;
function plegableEnCurso(titulo, eventos) {
  const bloque = el("details", "en-curso");
  bloque.open = enCursoAbierto;
  bloque.addEventListener("toggle", () => { enCursoAbierto = bloque.open; });
  const cabecera = el("summary", "", `${titulo} (${eventos.length})`);
  cabecera.append(el("small", "", "Exposiciones, talleres, ferias y otras que duran varios días"));
  bloque.append(cabecera);
  const fichas = el("div", "fichas");
  for (const e of [...eventos].sort((a, b) => a.fechaFin.localeCompare(b.fechaFin))) {
    const conEnlace = /^https?:\/\//i.test(e.enlace || "");
    const ficha = el(conEnlace ? "a" : "span", "ficha");
    if (conEnlace) { ficha.href = e.enlace; ficha.target = "_blank"; ficha.rel = "noopener noreferrer"; }
    ficha.style.setProperty("--color", TIPOS[e.tipo].color);
    ficha.title = [e.titulo, e.lugar, e.horario].filter(Boolean).join("\n");
    ficha.append(el("strong", "", e.estado ? `${e.estado}: ${e.titulo}` : e.titulo), el("span", "", `hasta el ${fechaCorta(e.fechaFin)} · ${e.municipio}`));
    fichas.append(ficha);
  }
  bloque.append(fichas);
  return bloque;
}
function pintarCalendario(eventos) {
  const cont = $("#vista-calendario");
  cont.replaceChildren();
  const cambiar = (n) => () => {
    mes = new Date(mes.getFullYear(), mes.getMonth() + n, 1);
    diaElegido = iso(mes).slice(0, 7) === enDias(0).slice(0, 7) ? enDias(0) : iso(mes);
    pintar();
  };
  const barra = el("div", "barra-mes");
  const ant = el("button", "", "‹"), sig = el("button", "", "›");
  ant.type = sig.type = "button";
  ant.setAttribute("aria-label", "Mes anterior");
  sig.setAttribute("aria-label", "Mes siguiente");
  ant.onclick = cambiar(-1);
  sig.onclick = cambiar(1);
  barra.append(ant, el("h2", "", mayus(mes.toLocaleDateString("es-ES", { month: "long", year: "numeric" }))), sig);

  const rejilla = el("div", "calendario");
  for (const d of ["L", "M", "X", "J", "V", "S", "D"]) rejilla.append(el("span", "cab", d));
  const huecos = (mes.getDay() + 6) % 7; // la semana empieza en lunes
  for (let i = 0; i < huecos; i++) rejilla.append(el("span"));
  const total = new Date(mes.getFullYear(), mes.getMonth() + 1, 0).getDate();
  const delDia = (f) => eventos.filter((e) => !esLargo(e) && visibleEn(e, f));
  for (let d = 1; d <= total; d++) {
    const f = iso(new Date(mes.getFullYear(), mes.getMonth(), d));
    const lista = delDia(f);
    const celda = el("button", "celda");
    celda.type = "button";
    celda.classList.toggle("hoy", f === enDias(0));
    celda.setAttribute("aria-pressed", f === diaElegido);
    celda.setAttribute("aria-label", `${fechaLarga(f)}, ${lista.length} ${lista.length === 1 ? "evento" : "eventos"}`);
    celda.append(el("span", "num", d));
    const marcas = el("span", "marcas");
    for (const e of lista.slice(0, 3)) {
      const m = el("span", e.estado ? "marca anulada" : "marca", e.titulo);
      m.style.background = TIPOS[e.tipo].color;
      marcas.append(m);
    }
    if (lista.length > 3) marcas.append(el("span", "mas", `+${lista.length - 3}`));
    celda.append(marcas);
    celda.onclick = () => { diaElegido = f; pintar(); };
    rejilla.append(celda);
  }

  const lista = delDia(diaElegido);
  const detalle = el("div", "rejilla");
  detalle.append(...(lista.length ? lista.map(tarjeta) : [vacio(diaElegido <= enDias(-DIAS_GUARDADOS)
    ? "Solo se guardan los eventos de la última semana." : "No hay eventos este día.")]));
  cont.append(barra, rejilla, el("h2", "dia", fechaLarga(diaElegido)), detalle);
  const abiertos = eventos.filter((e) => esLargo(e) && visibleEn(e, diaElegido));
  if (abiertos.length) cont.append(plegableEnCurso("De larga duración abiertas ese día", abiertos));
}
// ---------- Coordinación ----------
const buscadorCine = $("#buscador-cine");
const peliculaBuscada = $("#pelicula");
let vista = ["mapa", "calendario", "cine"].includes(location.hash.slice(1)) ? location.hash.slice(1) : "lista";

function pintar() {
  const enCalendario = vista === "calendario";
  for (const v of ["lista", "mapa", "calendario", "cine"]) $(`#vista-${v}`).hidden = v !== vista;
  document.querySelectorAll("[data-vista]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.vista === vista));
  // El cine tiene sus propios mandos y su buscador de películas.
  filtros.hidden = vista === "cine";
  buscadorCine.hidden = vista !== "cine";
  if (vista === "cine") {
    $("#contador").textContent = Cine.pintar($("#vista-cine"));
    return;
  }
  // En el calendario la fecha se elige navegando por los meses.
  $(".solo-fecha").hidden = enCalendario;
  document.querySelectorAll(".solo-rango").forEach((n) => { n.hidden = enCalendario || filtros.cuando.value !== "rango"; });

  resumirFiltros();
  let eventos = filtrar(!enCalendario);
  ({ lista: pintarLista, mapa: pintarMapa, calendario: pintarCalendario })[vista](eventos);
  if (enCalendario) {
    const ultimo = iso(new Date(mes.getFullYear(), mes.getMonth() + 1, 0));
    eventos = eventos.filter((e) => activoEntre(e, iso(mes), ultimo, true));
  }
  $("#contador").textContent =
    `${eventos.length} ${eventos.length === 1 ? "evento" : "eventos"}${enCalendario ? " este mes" : ""}`;
}

const listaTipos = Object.entries(TIPOS).filter(([, t]) => !t.interno).map(([k, t]) => [k, t.nombre]);
const listaMunicipios = Object.keys(MUNICIPIOS).map((m) => [m, m]);
for (const m of filtros.querySelectorAll(".multi")) {
  const desplegable = el("details");
  const panel = el("div", "panel");
  const caja = el("div", "opciones");
  for (const [valor, nombre] of m.dataset.nombre === "tipo" ? listaTipos : listaMunicipios) {
    const fila = el("label");
    const casilla = el("input");
    casilla.type = "checkbox"; casilla.name = m.dataset.nombre; casilla.value = valor;
    casilla.checked = casilla.defaultChecked = true;
    fila.append(casilla, nombre);
    caja.append(fila);
  }
  // Primera opción: todos (por defecto). Marca o desmarca la lista entera.
  const filaTodos = el("label");
  const todas = el("input");
  todas.type = "checkbox"; todas.checked = todas.defaultChecked = true;
  todas.dataset.todos = m.dataset.nombre;
  todas.addEventListener("input", () => casillas(m.dataset.nombre).forEach((c) => { c.checked = todas.checked; }));
  // Si se cierra sin nada elegido, vuelve a «Todos».
  desplegable.addEventListener("toggle", () => {
    if (!desplegable.open && !casillas(m.dataset.nombre).some((c) => c.checked)) { marcar(m.dataset.nombre, []); resumirFiltros(); }
  });
  filaTodos.append(todas, m.dataset.todos);
  caja.prepend(filaTodos);
  // Botón siempre a la vista para cerrar el desplegable.
  const listo = el("button", "primario", "Listo");
  listo.type = "button";
  listo.onclick = () => { desplegable.open = false; desplegable.querySelector("summary").focus({ preventScroll: true }); };
  panel.append(caja, listo);
  const cabecera = el("summary");
  cabecera.append(el("span"));
  desplegable.append(cabecera, panel);
  m.append(desplegable);
}
// Al pulsar fuera (o Escape) se cierran los desplegables.
const cerrarDesplegables = (salvo) => filtros.querySelectorAll(".multi details[open]").forEach((d) => { if (d !== salvo) d.open = false; });
document.addEventListener("click", (ev) => cerrarDesplegables(ev.target.closest(".multi details")));
document.addEventListener("keydown", (ev) => { if (ev.key === "Escape") cerrarDesplegables(); });

document.querySelectorAll("[data-vista]").forEach((b) => {
  b.onclick = () => {
    if (vista === "cine" && b.dataset.vista !== "cine") { decir(""); decirCine(""); peliculaBuscada.value = ""; Cine.buscar(""); }
    irA(b.dataset.vista);
  };
});
// ---------- Asistente «¿Qué te apetece?» ----------
const pregunta = $("#pregunta");
const respuesta = $("#respuesta");

function decir(texto) {
  respuesta.textContent = texto;
  respuesta.hidden = !texto;
}

// ---------- Buscador de películas (apartado Cine) ----------
function decirCine(texto) {
  const p = $("#respuesta-cine");
  p.textContent = texto;
  p.hidden = !texto;
}
peliculaBuscada.addEventListener("input", () => { decirCine(""); Cine.buscar(peliculaBuscada.value); pintar(); });
buscadorCine.addEventListener("submit", (ev) => { ev.preventDefault(); peliculaBuscada.blur(); });

function abrirCine(mensaje) {
  pedido = null;
  pregunta.value = "";
  pintarEntendido();
  irA("cine");
  peliculaBuscada.value = Cine.texto();
  decirCine(mensaje);
}

// Cada ficha es algo que se ha entendido; al pulsarla se quita.
function pintarEntendido() {
  const cont = $("#fichas-entendido");
  cont.replaceChildren();
  if (!pedido) return;
  const ficha = (texto, quitar) => {
    const b = el("button", "entendida", `${texto} ✕`);
    b.type = "button";
    b.setAttribute("aria-label", `Quitar: ${texto}`);
    b.onclick = () => { quitar(); pintarEntendido(); pintar(); contarPlanes(); };
    cont.append(b);
  };
  const deLista = (lista, nombre, despues) => [...lista].forEach((v) =>
    ficha(nombre(v), () => { lista.splice(lista.indexOf(v), 1); if (despues) despues(); }));
  if (pedido.fecha) ficha(pedido.fecha.nombre, () => { pedido.fecha = null; filtros.cuando.value = "proximos"; });
  if (pedido.municipios.length > 2) ficha(`${pedido.municipios.length} municipios`, () => { pedido.municipios = []; marcar("municipio", []); });
  else deLista(pedido.municipios, (m) => m, () => marcar("municipio", pedido.municipios));
  deLista(pedido.tipos, (t) => TIPOS[t].nombre, () => marcar("tipo", pedido.temas.length ? [] : pedido.tipos));
  deLista(pedido.temas, (t) => t, () => marcar("tipo", pedido.temas.length ? [] : pedido.tipos));
  deLista(pedido.ambientes, (a) => a);
  deLista(pedido.nombres, (n) => `«${n}»`);
  deLista(pedido.sinTipos, (t) => `Sin ${TIPOS[t].nombre.toLowerCase()}`);
  deLista(pedido.sinTemas, (t) => `Sin ${t.toLowerCase()}`);
  if (pedido.momento) ficha(`Por la ${pedido.momento}`, () => { pedido.momento = null; });
  if (pedido.precio) ficha(pedido.precio === "gratis" ? "Gratis" : "Barato", () => { pedido.precio = null; });
}

const quedaAlgo = (r) => Boolean(r.fecha || r.momento || r.precio ||
  [r.tipos, r.sinTipos, r.temas, r.sinTemas, r.municipios, r.ambientes, r.nombres].some((x) => x.length));

// El mensaje describe lo que queda; sin condiciones, desaparece.
function contarPlanes() {
  if (!pedido || !quedaAlgo(pedido)) { pedido = null; pregunta.value = ""; return decir(""); }
  const n = filtrar(true).length;
  const aviso = pedido.precio ? " Muchas webs no publican el precio, así que puede haber más." : "";
  decir((n ? `He encontrado ${n} ${n === 1 ? "plan" : "planes"}. Pulsa en una ficha para quitar esa condición.`
    : "No hay nada que cumpla todo. Pulsa en una ficha para quitar esa condición.") + aviso);
}

// Quita de los filtros lo que puso la frase anterior; lo elegido a mano se queda.
function deshacerPedido() {
  if (!pedido) return;
  if (pedido.municipios.length) marcar("municipio", []);
  if (pedido.tipos.length || pedido.temas.length) marcar("tipo", []);
  if (pedido.fecha) { filtros.cuando.value = "proximos"; filtros.desde.value = filtros.hasta.value = ""; }
  pedido = null;
}

// La frase y los filtros se suman; si la frase habla de lo mismo que un filtro, manda la frase.
function buscar(frase) {
  cerrarDesplegables();
  deshacerPedido();
  decir("");
  if (frase.trim()) {
    const r = Asistente.entender(frase, [...todos(), ...estrenos()]);
    // Lo que es solo de cine, estrenos incluidos, abre el apartado Cine.
    if (/\bestrenos?\b/.test(sinTildes(frase)) && !r.tipos.length && !r.sinTemas.includes("Cine")) {
      abrirCine(Cine.pedirEstrenos());
      return Cine.irAEstrenos();
    }
    if (r.temas.join() === "Cine" && !r.tipos.length) return abrirCine(Cine.pedir(frase, r));
    // Si solo se ha reconocido el título de un estreno, también es cine.
    if (r.nombres.length && !(r.temas.length + r.tipos.length) && !todos().some((e) => Asistente.pasa(e, r))) {
      const titulos = estrenos().map((e) => sinTildes(e.titulo));
      const nombre = r.nombres.find((n) => titulos.some((t) => t.includes(n)));
      if (nombre) { Cine.buscar(nombre); return abrirCine("Está en el apartado Cine."); }
    }
    if (vista === "cine") { vista = "lista"; history.replaceState(null, "", "#lista"); }
    if (!quedaAlgo(r)) {
      decir("No te he entendido. Prueba a decir cuándo, dónde o qué te apetece: «conciertos este finde en Las Palmas».");
    } else {
      pedido = r;
      if (r.municipios.length) marcar("municipio", r.municipios);
      if (r.temas.length || r.tipos.length) marcar("tipo", r.temas.length ? [] : r.tipos);
      if (r.fecha) {
        filtros.cuando.value = "rango";
        filtros.desde.value = iso(r.fecha.desde);
        filtros.hasta.value = iso(r.fecha.hasta);
      }
      if (vista === "calendario") { vista = "lista"; history.replaceState(null, "", "#lista"); }
    }
  }
  pintarEntendido();
  pintar();
  if (pedido) contarPlanes();
}

filtros.addEventListener("submit", (ev) => {
  ev.preventDefault();
  pregunta.blur();
  buscar(pregunta.value);
  if (vista !== "cine") (respuesta.hidden ? $("#contador") : respuesta).scrollIntoView({ behavior: "smooth", block: "start" });
});

// Dictado con el reconocimiento de voz del navegador, donde exista.
// El navegador corta en cuanto hay una pausa corta, así que la espera la controlamos aquí:
// se sigue escuchando hasta que pasan unos segundos de silencio (o se vuelve a pulsar el micrófono).
const PAUSA = 3500;          // silencio que da la frase por terminada
const ESPERA_INICIAL = 8000; // margen para empezar a hablar
const Voz = window.SpeechRecognition || window.webkitSpeechRecognition;
if (Voz) {
  const boton = $("#btn-voz");
  const oido = new Voz();
  oido.lang = "es-ES";
  oido.interimResults = true;
  oido.continuous = true;
  boton.hidden = false;

  let escuchando = false, anterior = "", actual = "", reloj;
  // Algunos móviles repiten lo ya dicho en cada resultado: no se duplica.
  const unir = (a, b) => {
    a = a.trim(); b = b.trim();
    if (!a || b.toLowerCase().startsWith(a.toLowerCase())) return b;
    if (!b || a.toLowerCase().endsWith(b.toLowerCase())) return a;
    return `${a} ${b}`;
  };
  const terminar = () => {
    if (!escuchando) return;
    escuchando = false;
    clearTimeout(reloj);
    boton.classList.remove("escuchando");
    oido.abort();
    const frase = unir(anterior, actual);
    if (frase) { pregunta.value = frase; buscar(frase); }
    else decir("No te he oído bien. Inténtalo otra vez o escríbelo.");
  };
  const esperar = (ms) => { clearTimeout(reloj); reloj = setTimeout(terminar, ms); };

  boton.onclick = () => {
    if (escuchando) return terminar();
    anterior = actual = "";
    pregunta.value = "";
    try { oido.start(); } catch { return; }
    escuchando = true;
    boton.classList.add("escuchando");
    decir("Te escucho… Cuando acabes, espera un momento o pulsa otra vez el micrófono.");
    esperar(ESPERA_INICIAL);
  };
  oido.onresult = (ev) => {
    if (!escuchando) return;
    actual = [...ev.results].reduce((t, x) => unir(t, x[0].transcript), "");
    pregunta.value = unir(anterior, actual);
    esperar(PAUSA);
  };
  oido.onerror = (ev) => {
    // El silencio no es un error: manda nuestro reloj.
    if (!escuchando || ev.error === "no-speech" || ev.error === "aborted") return;
    escuchando = false;
    clearTimeout(reloj);
    boton.classList.remove("escuchando");
    decir(ev.error === "not-allowed" ? "No tengo permiso para usar el micrófono." : "El micrófono no está disponible ahora. Puedes escribirlo.");
  };
  // Si el navegador corta por su cuenta antes de tiempo, se vuelve a abrir sin perder lo dicho.
  oido.onend = () => {
    if (!escuchando) return;
    anterior = unir(anterior, actual);
    actual = "";
    try { oido.start(); } catch { terminar(); }
  };
}
filtros.addEventListener("input", (ev) => {
  if (ev.target === pregunta) return; // la frase se aplica al pulsar Buscar
  // Si se cambia un filtro a mano, manda el filtro.
  if (pedido) {
    const campo = ev.target.name || ev.target.dataset.todos;
    if (campo === "tipo") { pedido.tipos = []; pedido.temas = []; }
    if (campo === "municipio") pedido.municipios = [];
    if (["cuando", "desde", "hasta"].includes(ev.target.name)) pedido.fecha = null;
    pintarEntendido();
    decir("");
  }
  pintar();
});
$("#filtros button[type=reset]").addEventListener("click", () => {
  pedido = null;
  pregunta.value = "";
  decir("");
  pintarEntendido();
  setTimeout(pintar); // tras vaciarse los campos
});

// Al volver a la página pasado un rato, se quita lo que haya terminado mientras tanto.
const tramo = () => Math.floor(Date.now() / 18e5); // medias horas
let tramoPintado = tramo(), diaPintado = enDias(0);
document.addEventListener("visibilitychange", () => {
  if (document.hidden || tramo() === tramoPintado) return;
  if (diaElegido === diaPintado) diaElegido = enDias(0);
  tramoPintado = tramo();
  diaPintado = enDias(0);
  pintar();
});

pintar();
