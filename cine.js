// Pestaña «Cine»: cartelera de los cines de la isla (cartelera.js) y los cines en el mapa.
// Usa las piezas de app.js (el, enDias, fechaLarga…), que ya existen cuando se llama a estas funciones.
const Cine = (() => {
  const datos = typeof CARTELERA !== "undefined" ? CARTELERA : { cines: [], peliculas: [] };
  const cines = new Map(datos.cines.map((c) => [c.id, c]));
  const MOMENTOS = {
    "mañana": ["Por la mañana", (h) => h < "14:00"],
    tarde: ["Por la tarde", (h) => h >= "14:00" && h < "20:00"],
    noche: ["Por la noche", (h) => h >= "20:00"],
  };
  // donde: "" (toda la isla), "m:municipio" o "c:cine".
  const estado = { dia: "", modo: "pelicula", donde: "", momento: null, palabras: [] };

  const dias = () => [...new Set(datos.peliculas.flatMap((p) => p.sesiones.map((s) => s.f)))]
    .filter((f) => f >= enDias(0)).sort();
  const enSitio = (c) => !estado.donde ||
    (estado.donde[0] === "c" ? c.id === estado.donde.slice(2) : c.municipio === estado.donde.slice(2));

  // Las sesiones de hoy que ya han empezado hace rato no se muestran.
  function limite() {
    const d = new Date(Date.now() - 15 * 60000);
    return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  }

  function filtradas() {
    const hoy = enDias(0), desde = limite();
    return datos.peliculas
      .filter((p) => !estado.palabras.length || estado.palabras.some((x) => sinTildes(p.titulo).includes(x)))
      .map((p) => ({ ...p, sesiones: p.sesiones.filter((s) => s.f === estado.dia && cines.has(s.c) &&
        enSitio(cines.get(s.c)) && (s.f !== hoy || s.h >= desde) &&
        (!estado.momento || MOMENTOS[estado.momento][1](s.h))) }))
      .filter((p) => p.sesiones.length);
  }

  function enlace(texto, url, clase) {
    const a = el("a", clase, texto);
    a.href = url; a.target = "_blank"; a.rel = "noopener noreferrer";
    return a;
  }

  // Cada hora lleva a la web del cine, para confirmar y comprar.
  function horas(sesiones, cine) {
    const caja = el("div", "horas");
    for (const s of [...sesiones].sort((a, b) => a.h.localeCompare(b.h))) {
      const a = enlace(s.h, cine.web, "hora");
      if (s.v) a.append(el("small", "", s.v));
      a.setAttribute("aria-label", `${s.h} ${s.v} en ${cine.nombre}: abrir la web del cine`);
      caja.append(a);
    }
    return caja;
  }

  const detalles = (p) => [p.genero, p.duracion && `${p.duracion} min`].filter(Boolean).join(" · ");

  function tarjetaPelicula(p) {
    const t = el("article", "tarjeta peli");
    t.append(el("h3", "", p.titulo), el("p", "lugar", detalles(p)));
    for (const c of datos.cines) {
      const suyas = p.sesiones.filter((s) => s.c === c.id);
      if (suyas.length) t.append(el("h4", "", c.nombre), horas(suyas, c));
    }
    return t;
  }

  function tarjetaCine(c, peliculas) {
    const t = el("article", "tarjeta peli");
    t.append(el("h3", "", c.nombre), el("p", "lugar", `${c.direccion}, ${c.municipio}`), enlace("Web del cine y entradas", c.web, "web-cine"));
    for (const p of peliculas) {
      const suyas = p.sesiones.filter((s) => s.c === c.id);
      if (suyas.length) t.append(el("h4", "", p.titulo), horas(suyas, c));
    }
    return t;
  }

  function selector() {
    const marco = el("label", "donde", "Dónde");
    const lista = el("select");
    const opcion = (valor, texto, padre) => { const o = el("option", "", texto); o.value = valor; padre.append(o); };
    opcion("", "Toda la isla", lista);
    const municipios = el("optgroup"); municipios.label = "Municipio";
    for (const m of new Set(datos.cines.map((c) => c.municipio))) opcion(`m:${m}`, m, municipios);
    const salas = el("optgroup"); salas.label = "Cine";
    for (const c of datos.cines) opcion(`c:${c.id}`, c.nombre, salas);
    lista.append(municipios, salas);
    lista.value = estado.donde;
    lista.onchange = () => { estado.donde = lista.value; pintar(); };
    marco.append(lista);
    return marco;
  }

  function boton(texto, pulsado, accion) {
    const b = el("button", "", texto);
    b.type = "button";
    b.setAttribute("aria-pressed", pulsado);
    b.onclick = () => { accion(); pintar(); };
    return b;
  }

  // Devuelve el texto del contador.
  function pintarVista(cont) {
    cont.replaceChildren();
    const fechas = dias();
    if (!fechas.length) {
      cont.append(vacio("La cartelera no está disponible ahora mismo."));
      return "";
    }
    if (!fechas.includes(estado.dia)) estado.dia = fechas[0];

    const tiras = el("div", "dias-cine");
    for (const f of fechas) {
      const nombre = f === enDias(0) ? "Hoy" : f === enDias(1) ? "Mañana"
        : mayus(deIso(f).toLocaleDateString("es-ES", { weekday: "short", day: "numeric" }).replace(",", ""));
      tiras.append(boton(nombre, f === estado.dia, () => { estado.dia = f; }));
    }
    const modos = el("div", "modos");
    modos.append(boton("Por película", estado.modo === "pelicula", () => { estado.modo = "pelicula"; }),
      boton("Por cine", estado.modo === "cine", () => { estado.modo = "cine"; }));
    const mandos = el("div", "mandos-cine");
    mandos.append(tiras, selector(), modos);

    const fichas = el("div", "entendido");
    const ficha = (texto, quitar) => {
      const b = el("button", "entendida", `${texto} ✕`);
      b.type = "button";
      b.setAttribute("aria-label", `Quitar: ${texto}`);
      b.onclick = () => { quitar(); pintar(); };
      fichas.append(b);
    };
    if (estado.momento) ficha(MOMENTOS[estado.momento][0], () => { estado.momento = null; });
    for (const x of estado.palabras) ficha(`«${x}»`, () => { estado.palabras = estado.palabras.filter((y) => y !== x); });
    mandos.append(fichas);

    const peliculas = filtradas();
    const salas = datos.cines.filter((c) => peliculas.some((p) => p.sesiones.some((s) => s.c === c.id)));
    const rejilla = el("div", "rejilla cartelera");
    if (!peliculas.length) rejilla.append(vacio("No quedan sesiones con estos filtros. Prueba otro día u otro cine."));
    else if (estado.modo === "cine") rejilla.append(...salas.map((c) => tarjetaCine(c, peliculas)));
    else rejilla.append(...peliculas.map(tarjetaPelicula));

    cont.append(mandos, el("p", "aviso",
      `Horarios leídos el ${fechaCorta(datos.leido)}. Pueden cambiar: pulsa una hora para confirmarla en la web del cine. Los cines publican los próximos días poco a poco.`), rejilla);
    const n = peliculas.length;
    return `${n} ${n === 1 ? "película" : "películas"} en ${salas.length} ${salas.length === 1 ? "cine" : "cines"} · ${fechaLarga(estado.dia)}`;
  }

  // Los cines en el mapa. ver(id) abre su cartelera dentro de la app.
  function marcadores(capa, municipios, ver) {
    for (const c of datos.cines) {
      if (municipios.length && !municipios.includes(c.municipio)) continue;
      const globo = el("div", "globo globo-cine");
      const b = el("button", "primario", "Ver cartelera");
      b.type = "button";
      b.onclick = () => ver(c.id);
      globo.append(el("strong", "", c.nombre), el("span", "", `${c.direccion}, ${c.municipio}`), b,
        enlace("Web del cine", c.web, "web-cine"));
      L.marker([c.lat, c.lng], {
        icon: L.divIcon({ html: el("span", "pin pin-cine", "🎬"), className: "", iconSize: [34, 34] }),
        title: c.nombre, zIndexOffset: 500,
      }).bindPopup(globo).addTo(capa);
    }
  }

  // Lo pedido al asistente. Devuelve la respuesta que se muestra.
  function pedir(frase, r) {
    const t = sinTildes(frase);
    const avisos = [];
    Object.assign(estado, { donde: "", momento: r.momento, palabras: [], modo: "pelicula" });

    const sala = datos.cines.find((c) => new RegExp(`\\b(?:${c.alias})\\b`).test(t));
    if (sala) { estado.donde = `c:${sala.id}`; estado.modo = "cine"; }
    else if (r.municipios.length) {
      const con = r.municipios.find((m) => datos.cines.some((c) => c.municipio === m));
      if (con) estado.donde = `m:${con}`;
      else avisos.push("Allí no hay cines con cartelera publicada; te muestro toda la isla.");
    }

    const fechas = dias();
    estado.dia = fechas[0] || "";
    if (r.fecha) {
      const desde = iso(r.fecha.desde), hasta = iso(r.fecha.hasta);
      const dia = fechas.find((f) => f >= desde && f <= hasta);
      if (dia) estado.dia = dia;
      else avisos.push("Los cines aún no han publicado esa fecha.");
    }

    // Si se nombra una película, se muestra solo esa.
    const comunes = new Set("cine peli pelis pelicula peliculas cartelera parte tres todo todos noche tarde manana mundo quiero donde ponen echan hora horario horarios hoy esta este para".split(" "));
    const titulos = datos.peliculas.map((p) => sinTildes(p.titulo));
    estado.palabras = [...new Set(t.split(/[^a-z0-9ñ]+/))].filter((x) => x.length > 3 && !comunes.has(x) &&
      !(sala && sala.alias.includes(x)) && titulos.some((n) => new RegExp(`\\b${x}\\b`).test(n)));

    return ["Te muestro la cartelera.", ...avisos].join(" ");
  }

  const elegir = (id) => Object.assign(estado, { donde: `c:${id}`, modo: "cine", momento: null, palabras: [] });

  return { pintar: pintarVista, marcadores, pedir, elegir };
})();
