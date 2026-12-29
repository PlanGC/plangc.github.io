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
  const estado = { dia: "", modo: "pelicula", donde: "", momento: null, palabras: [], texto: "" };
  const coincide = (titulo) => sinTildes(titulo).includes(sinTildes(estado.texto.trim()));

  const dias = () => [...new Set(datos.peliculas.flatMap((p) => p.sesiones.map((s) => s.f)))]
    .filter((f) => f >= enDias(0)).sort();
  const enSitio = (c) => !estado.donde ||
    (estado.donde[0] === "c" ? c.id === estado.donde.slice(2) : c.municipio === estado.donde.slice(2));

  // Las sesiones de hoy que ya han empezado hace rato no se muestran.
  function limite() {
    const d = new Date(Date.now() - 15 * 60000);
    return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  }

  function filtradas(dia = estado.dia) {
    const hoy = enDias(0), desde = limite();
    return datos.peliculas
      .filter((p) => coincide(p.titulo))
      .filter((p) => !estado.palabras.length || estado.palabras.some((x) => sinTildes(p.titulo).includes(x)))
      .map((p) => ({ ...p, sesiones: p.sesiones.filter((s) => s.f === dia && cines.has(s.c) &&
        enSitio(cines.get(s.c)) && (s.f !== hoy || s.h >= desde) &&
        (!estado.momento || MOMENTOS[estado.momento][1](s.h))) }))
      .filter((p) => p.sesiones.length);
  }

  function enlace(texto, url, clase) {
    const a = el("a", clase, texto);
    a.href = url; a.target = "_blank"; a.rel = "noopener noreferrer";
    return a;
  }

  // La ficha de la película: sinopsis y, si se ha pulsado una hora, la compra de esa sesión.
  let ventana;
  function abrirFicha(p, cine, s) {
    if (!ventana) {
      ventana = el("dialog", "ficha-peli");
      // Pulsar fuera la cierra.
      ventana.addEventListener("click", (ev) => { if (ev.target === ventana) ventana.close(); });
      document.body.append(ventana);
    }
    const cuerpo = el("div");
    cuerpo.append(foto(p.imagen, "caratula"), el("h3", "", p.titulo), el("p", "lugar", detalles(p)));
    if (s) cuerpo.append(el("p", "sesion", [cine.nombre, fechaLarga(s.f), s.h, s.v].filter(Boolean).join(" · ")));
    cuerpo.append(el("p", "sinopsis", p.sinopsis || "Sin sinopsis publicada."));
    const botones = el("div", "acciones");
    const cerrar = el("button", "", "Cerrar");
    cerrar.type = "button";
    cerrar.onclick = () => ventana.close();
    botones.append(cerrar);
    if (s) {
      // Sin enlace de la sesión, la web del cine.
      botones.append(enlace("Comprar entradas", /^https:\/\//i.test(s.u || "") ? s.u : cine.web, "comprar"));
      cuerpo.append(botones, el("p", "nota", "Se abre la web de venta de entradas, donde se confirma el horario y el precio."));
    } else cuerpo.append(botones);
    ventana.replaceChildren(cuerpo);
    ventana.showModal();
    ventana.scrollTop = 0;
  }

  function horas(sesiones, cine, p) {
    const caja = el("div", "horas");
    for (const s of [...sesiones].sort((a, b) => a.h.localeCompare(b.h))) {
      const b = el("button", "hora", s.h);
      b.type = "button";
      if (s.v) b.append(el("small", "", s.v));
      b.setAttribute("aria-label", `${s.h} ${s.v} en ${cine.nombre}: sinopsis y entradas`);
      b.onclick = () => abrirFicha(p, cine, s);
      caja.append(b);
    }
    return caja;
  }

  // Una línea por cine (o por película): el nombre a la izquierda y las horas al lado.
  function fila(nombre, caja, alPulsar) {
    const f = el("div", "fila-horas");
    const titulo = el("h4", "", alPulsar ? undefined : nombre);
    if (alPulsar) {
      const b = el("button", "nombre-peli", nombre);
      b.type = "button";
      b.onclick = alPulsar;
      titulo.append(b);
    }
    f.append(titulo, caja);
    return f;
  }

  const detalles = (p) => [p.genero, p.duracion && `${p.duracion} min`].filter(Boolean).join(" · ");

  function tarjetaPelicula(p) {
    const t = el("article", "tarjeta peli abre-ficha");
    // Todo el cuadro abre la ficha, menos la zona de los horarios.
    t.onclick = (ev) => { if (!ev.target.closest(".fila-horas, button")) abrirFicha(p); };
    t.append(foto(p.imagen, "caratula"), el("h3", "", p.titulo), el("p", "lugar", detalles(p)));
    if (p.sinopsis) {
      const b = el("button", "ver-sinopsis", "Sinopsis");
      b.type = "button";
      b.onclick = () => abrirFicha(p);
      t.append(b);
    }
    for (const c of datos.cines) {
      const suyas = p.sesiones.filter((s) => s.c === c.id);
      if (suyas.length) t.append(fila(c.nombre, horas(suyas, c, p)));
    }
    return t;
  }

  function tarjetaCine(c, peliculas) {
    const t = el("article", "tarjeta peli");
    t.append(el("h3", "", c.nombre), el("p", "lugar", `${c.direccion}, ${c.municipio}`), enlace("Web del cine y entradas", c.web, "web-cine"));
    for (const p of peliculas) {
      const suyas = p.sesiones.filter((s) => s.c === c.id);
      if (suyas.length) t.append(fila(p.titulo, horas(suyas, c, p), () => abrirFicha(p)));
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

  // ---------- Otras proyecciones y estrenos (salen de la agenda, no de la cartelera) ----------
  function fichaTira(e, cuando) {
    const web = /^https?:\/\//i.test(e.enlace || "");
    const f = web ? enlace("", e.enlace, "ficha-cine") : el("div", "ficha-cine");
    f.append(foto(e.imagen, "cartel"), el("span", "cuando-cine", e.estado ? `${e.estado} · ${cuando}` : cuando),
      el("strong", "", e.titulo.replace(/^(?:Estreno|Cine):\s*/, "")));
    return f;
  }

  function bloque(id, titulo, lista, ficha) {
    if (!lista.length) return "";
    const b = el("section", "bloque-cine");
    b.id = id;
    const cabecera = el("h2", "dia", titulo);
    cabecera.append(el("small", "", String(lista.length)));
    const tira = el("div", "tira-cine");
    tira.append(...lista.map(ficha));
    b.append(cabecera, tira);
    return b;
  }

  const dia = (f) => mayus(deIso(f).toLocaleDateString("es-ES", { weekday: "short", day: "numeric", month: "short" }).replace(",", ""));

  function bloques() {
    return [
      bloque("otras-proyecciones", "Otras proyecciones", proyecciones().filter((e) => coincide(e.titulo)), (e) => {
        const cuando = e.fecha === e.fechaFin ? dia(e.fecha) : `${dia(e.fecha)} – ${dia(e.fechaFin)}`;
        const f = fichaTira(e, [cuando, e.hora].filter(Boolean).join(" · "));
        f.append(el("span", "lugar", [e.lugar, e.municipio].filter(Boolean).join(", ")));
        return f;
      }),
      bloque("proximos-estrenos", "Próximos estrenos", estrenos().filter((e) => coincide(e.titulo)), (e) => fichaTira(e, dia(e.fecha))),
    ].filter(Boolean);
  }

  // Devuelve el texto del contador.
  function pintarVista(cont) {
    cont.replaceChildren();
    const extra = bloques();
    const contador = pintarCartelera(cont, extra);
    cont.append(...extra);
    return contador;
  }

  function pintarCartelera(cont, extra) {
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
    // Lo que queda debajo de la cartelera se alcanza sin tener que bajar.
    if (extra.length) {
      const saltos = el("div", "saltos-cine");
      for (const b of extra) {
        const s = el("button", "", b.querySelector("h2").firstChild.textContent);
        s.type = "button";
        s.onclick = () => b.scrollIntoView({ behavior: "smooth" });
        saltos.append(s);
      }
      mandos.append(saltos);
    }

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
    // Si lo buscado solo se proyecta otro día, se ofrece ese día.
    const otro = !peliculas.length && estado.texto.trim() && fechas.find((f) => filtradas(f).length);
    if (otro) {
      const aviso = vacio("Ese día no hay sesiones de esa película. ");
      aviso.append(boton(`Ver ${dia(otro)}`, false, () => { estado.dia = otro; }));
      rejilla.append(aviso);
    } else if (!peliculas.length) rejilla.append(vacio("No quedan sesiones con estos filtros. Prueba otro día u otro cine."));
    else if (estado.modo === "cine") rejilla.append(...salas.map((c) => tarjetaCine(c, peliculas)));
    else rejilla.append(...peliculas.map(tarjetaPelicula));

    cont.append(mandos, el("p", "aviso",
      `Horarios leídos el ${fechaCorta(datos.leido)}. Pueden cambiar.`), rejilla);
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
    Object.assign(estado, { donde: "", momento: r.momento, palabras: [], texto: "", modo: "pelicula" });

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

  const elegir = (id) => Object.assign(estado, { donde: `c:${id}`, modo: "cine", momento: null, palabras: [], texto: "" });

  // Buscador de películas: filtra la cartelera, las otras proyecciones y los estrenos.
  const buscar = (texto) => Object.assign(estado, { texto, palabras: [] });
  function pedirEstrenos() {
    buscar("");
    return estrenos().length ? "Te muestro los próximos estrenos." : "Ahora mismo no hay estrenos anunciados.";
  }
  const irAEstrenos = () => { const b = $("#proximos-estrenos"); if (b) b.scrollIntoView(); };

  return { pintar: pintarVista, marcadores, pedir, elegir, buscar, texto: () => estado.texto, pedirEstrenos, irAEstrenos };
})();
