// «¿Qué te apetece?»: convierte una frase escrita o dictada en filtros.
// Funciona entero en el navegador, con reglas propias: sin coste, sin claves y sin enviar la frase a ningún sitio.
// Para enseñarle palabras nuevas, añádelas a las listas de abajo (sin tildes y en minúsculas).
const Asistente = (() => {
  const plano = (s) => String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  const palabra = (lista) => new RegExp(`\\b(?:${lista})\\b`, "g");

  // ---------- Municipios y zonas ----------
  const NORTE = ["Arucas", "Firgas", "Moya", "Santa María de Guía", "Gáldar", "Agaete"];
  const SUR = ["San Bartolomé de Tirajana", "Mogán", "Santa Lucía de Tirajana"];
  const CUMBRE = ["Tejeda", "Artenara", "Vega de San Mateo", "Valleseco", "Santa Brígida", "Valsequillo", "Teror"];
  const ESTE = ["Telde", "Ingenio", "Agüimes", "Santa Lucía de Tirajana"];
  const OESTE = ["La Aldea de San Nicolás", "Agaete"];
  const LPGC = "Las Palmas de Gran Canaria";

  // El orden importa: los nombres largos van antes que los cortos.
  const LUGARES = [
    [["La Aldea de San Nicolás"], "(?:la )?aldea(?: de san nicolas)?|san nicolas"],
    [["Santa Lucía de Tirajana"], "santa lucia(?: de tirajana)?|vecindario|sardina del sur|el doctoral|pozo izquierdo"],
    [["San Bartolomé de Tirajana"], "san bartolome(?: de tirajana)?|maspalomas|playa del ingles|meloneras|san agustin|san fernando de maspalomas|bahia feliz|tunte"],
    [["Santa María de Guía"], "santa maria de guia|(?:en|por) guia"],
    [["Vega de San Mateo"], "(?:vega de )?san mateo"],
    [["Santa Brígida"], "santa brigida|la atalaya"],
    [["Agüimes"], "aguimes|arinaga|cruce de arinaga"],
    [["Mogán"], "mogan|puerto rico|arguineguin|taurito|amadores|puerto de mogan"],
    [["Gáldar"], "galdar|sardina del norte"],
    [["Telde"], "telde|melenara|salinetas|la garita|jinamar"],
    [["Ingenio"], "ingenio|carrizal"],
    [["Teror"], "teror"], [["Arucas"], "arucas|bañaderos|banaderos"], [["Firgas"], "firgas"], [["Moya"], "moya"],
    [["Agaete"], "agaete|puerto de las nieves"], [["Artenara"], "artenara"], [["Tejeda"], "tejeda"],
    [["Valleseco"], "valleseco"], [["Valsequillo"], "valsequillo"],
    [[LPGC], "las palmas de gran canaria|las palmas|lpgc|lpa|l\\.p\\.g\\.c\\.?|la capital|capital|la ciudad|vegueta|triana|las canteras|santa catalina|guanarteme|ciudad alta|el puerto de la luz|mesa y lopez|la isleta|tafira|tamaraceite|siete palmas"],
    [NORTE, "(?:el |al |del |por el |en el )?norte(?: de la isla)?"],
    [SUR, "(?:el |al |del |por el |en el )?sur(?: de la isla)?"],
    [CUMBRE, "(?:la |el |en la |en el |por la )?(?:cumbre|centro de la isla|medianias|interior)|(?:los )?pueblos del interior"],
    [ESTE, "(?:el |en el )?(?:este de la isla|sureste)"],
    [OESTE, "(?:el |en el )?oeste(?: de la isla)?"],
  ];

  // ---------- Tipos de actividad ----------
  // Cada fila: tipo de la app, grupo de palabras y lista. «Teatro y cultura» tiene dos grupos para que
  // «teatro o cine» pida las dos cosas y «un espectáculo de humor», solo el humor.
  const TIPOS_PALABRAS = [
    ["musica", "musica", "musica|musical en vivo|concierto|conciertos|conciertillo|directo|en vivo|actuacion musical|cantantes?|cantar|grupos?|bandas?|recital|recitales|escuchar|dj|djs|festival de musica"],
    ["talleres", "talleres", "(?:conferencias?|charlas?|coloquios?|ponencias?|mesas? redondas?)(?: (?:de|sobre) (?:la |el )?(?:cultura|arte|historia|patrimonio|literatura|libros|lectura|poesia|fotografia|pintura))?|club(?:es)? de lectura|taller|talleres|cursos?|cursillos?|aprender|aprendizaje|manualidades|formacion|clases?|masterclass|ceramica|manualidad"],
    ["teatro", "escena", "teatro|teatral|obras?|escenicas|espectaculos?|show|shows|actuacion|actuaciones"],
    ["teatro", "cultura", "cultura|culturales?|arte|artistico|museos?|galerias?|historia|patrimonio|literatura|libros?|lectura|leer|poesia|fotografia|pintura|culturetas?"],
    ["fiestas", "fiestas", "fiestas? (?:popular(?:es)?|del pueblo|patronales)|tardeos?|verbenas?|romerias?|tradicion(?:es)?|tradicional(?:es)?|tipico|tipicos|costumbres|folclore|folklore|ambiente navideno|cosas de navidad|planes navidenos"],
    ["deporte", "deporte", "deportes?|deportiv[oa]s?|partidos?|carreras?|correr|running|senderismo|senderos?|caminatas?|caminar|andar|rutas?|naturaleza|campo|torneos?|campeonatos?|tenis|padel|surf|trail|maraton|bici|bicicleta|ciclismo|lucha canaria|moverme|hacer ejercicio"],
    ["ferias", "ferias", "ferias?|mercados?|mercadillos?|mercadito|artesania|artesanos|rastro|rastrillo|compras|comprar|regalos|puestos"],
    ["ferias", "gastronomia", "comer|comida|cenar|gastronomia|gastronomic[oa]s?|tapas?|tapear|vinos?|catas?|queso|quesos|cocina|cervezas?|degustacion|foodtrucks?|picar algo"],
  ];

  // Temas concretos: acotan más que el tipo. "busca" se aplica a la frase y "evento" a la actividad.
  const TEMAS = [
    ["Cine", "cine|peli|pelis|pelicula|peliculas|estrenos?|cartelera", /\bcine\b|documental/],
    ["Jazz", "jazz|blues|swing", /jazz|blues|swing/],
    ["Rock y pop", "rock|pop|indie|punk|heavy|metal", /rock|\bpop\b|indie|punk|metal/],
    ["Música clásica", "clasica|sinfonica|sinfonico|orquesta|filarmonica|opera|zarzuela|de camara", /orquesta|sinfoni|filarmon|opera|zarzuela|camara|quartet|cuarteto|baroque|candlelight|auditorio alfredo kraus/],
    ["Urbana", "reggaeton|regueton|urbana|rap|hip ?hop|trap", /reggaeton|regueton|urban|\brap\b|hip ?hop|\btrap\b|don omar|bad gyal|lucho rk|chojin/],
    ["Flamenco", "flamenco", /flamenc/],
    ["Coros y villancicos", "villancicos?|coros?|coral|corales", /villancico|\bcoros?\b|coral/],
    ["Candlelight", "candlelight|velas", /candlelight/],
    ["Tributos", "tributos?|versiones", /tributo|cover/],
    ["Humor", "humor|monologos?|comedia|comico|reir|reirme|reirnos|risas?|stand ?up", /humor|monolog|comedia|morancos|stand ?up|morirse de rabia|kike perez|patetico/],
    ["Magia y circo", "magia|mago|circo", /magia|\bmago\b|circo|circense/],
    ["Danza", "danza|ballet|baile contemporaneo", /danza|ballet|dance/],
    ["Musicales", "un musical|musicales", /musical|fantasma de la opera/],
    ["Exposiciones", "exposicion(?:es)?|expo|expos", /exposici/],
    ["Belenes", "belen|belenes", /belen/],
    ["Reyes y cabalgatas", "cabalgatas?|reyes magos|papa noel", /cabalgata|reyes|papa noel/],
    ["Carnaval", "carnaval(?:es)?|murgas?|comparsas?", /carnaval|murga|comparsa/],
    ["Fútbol", "futbol|union deportiva|la ud|ud las palmas|la union|amarillos", /futbol|ud las palmas/],
    ["Baloncesto", "baloncesto|basket|basquet|el granca|cb gran canaria|claret", /baloncesto|basket/],
    ["Senderismo", "senderismo|senderos?|caminatas?|rutas? a pie", /sender|caminata|walking|o-meeting/],
  ];

  // Grupo de palabras (ver TIPOS_PALABRAS) al que pertenece cada tema.
  const GRUPO_DE_TEMA = {
    "Fútbol": "deporte", "Baloncesto": "deporte", "Senderismo": "deporte",
    "Jazz": "musica", "Rock y pop": "musica", "Música clásica": "musica", "Urbana": "musica", "Flamenco": "musica",
    "Coros y villancicos": "musica", "Candlelight": "musica", "Tributos": "musica",
    "Humor": "escena", "Magia y circo": "escena", "Danza": "escena", "Musicales": "escena",
    "Cine": "cultura", "Exposiciones": "cultura",
    "Belenes": "fiestas", "Reyes y cabalgatas": "fiestas", "Carnaval": "fiestas",
  };

  // ---------- Con quién o con qué ganas ----------
  const INFANTIL = /infantil|nin[oa]s|peques?|famili|circ|cuento|titere|marioneta|magia|bambi|durmiente|blancanieves|cenicienta|zenicienta|soldadito|reyes|cabalgata|papa noel|belen|feria|ciudad de la navidad|juventud|kids|pequecrea/;
  const COMIDA = /gastro|\btapas?\b|\bvinos?\b|quesos?\b|\bcatas?\b|cocina|degustacion|cerveza/;
  const CHARLA = /club(?:es)? de lectura|conferencia|\bcharla|coloquio/;
  const AMBIENTES = [
    { nombre: "Para niños y familia", busca: "nin[oa]s?|peques?|pequen[oa]s|hij[oa]s?|sobrin[oa]s?|niet[oa]s?|familia|familiar(?:es)?|infantil(?:es)?|criaturas|chiquill[oa]s|chinijos|bebes?",
      pasa: (e, t) => INFANTIL.test(t) || e.tipo === "ferias" },
    { nombre: "Para enseñar a las visitas", busca: "visitas?|de visita|visitantes|turistas?|guiris|(?:vienen|de) fuera|de la peninsula|peninsulares|extranjeros|ensenar(?:les)? la isla|que conozcan|invitados",
      pasa: (e) => ["fiestas", "ferias", "musica", "teatro", "deporte"].includes(e.tipo) && !/club de lectura|conferencia|charla|campeonato|federado|torneo/.test(plano(e.titulo)) },
    { nombre: "Plan en pareja", busca: "pareja|romantic[oa]|cita|mi novi[oa]|mi chic[oa]|mi mujer|mi marido|aniversario|san valentin|los dos",
      pasa: (e, t) => ["musica", "teatro"].includes(e.tipo) || (e.tipo === "ferias" && COMIDA.test(t)) },
    { nombre: "Plan tranquilo", busca: "tranquil[oa]s?|relajad[oa]s?|relajante|relajarme|calma|sin agobios|sin jaleo|suave|mis padres|abuel[oa]s|personas mayores|gente mayor",
      pasa: (e, t) => (["teatro", "ferias"].includes(e.tipo) || (e.tipo === "talleres" && CHARLA.test(t))) && e.lugar !== "Estadio de Gran Canaria" },
    { nombre: "Con marcha", busca: "marcha|juerga|de fiesta|salir de noche|salir por la noche|copas|bailar|bailoteo|fiesteo|parranda|tenderete|ambientazo|animad[oa]",
      pasa: (e, t) => e.tipo === "fiestas" || (e.tipo === "musica" && !/sinfoni|orquesta|villancico|coral|camara|baroque/.test(t)) },
    { nombre: "Con amigos", busca: "amig[oa]s|colegas|la pandilla|la peña|el grupo de",
      pasa: (e) => ["musica", "fiestas", "teatro", "ferias", "deporte"].includes(e.tipo) },
    { nombre: "Al aire libre", busca: "aire libre|al fresco|al sol|fuera de casa|en la calle|exteriores?",
      pasa: (e, t) => ["deporte", "ferias", "fiestas"].includes(e.tipo) || /plaza|parque|playa|calle/.test(t) },
    { nombre: "Bajo techo", busca: "bajo techo|a cubierto|interiores|por si llueve|si llueve|llueve|lluvia",
      pasa: (e, t) => ["musica", "teatro", "talleres"].includes(e.tipo) && !/plaza|parque|playa|estadio/.test(t) },
  ];

  // Palabras que no sirven para buscar por nombre.
  const VACIAS = new Set(("a al algo alguna alguno algun aqui asi ayuda busca buscame buscar buscando cerca como con conmigo cosa cosas cual cuando de del dime donde el ella ellos en entre es esa ese eso esta estan este esto estos estas estoy favor fin finde gran canaria canarias gustan gustaria gusta hacer hay hola ir iria isla la las le les llevar llevarlos lo los mas me mejor mi mis muestra muestrame mucho muy nada necesito no nos nuestro o para pero plan planes poder por porque que queremos quiero recomienda recomiendame se semana ser si sin sitio sitios sobre somos son su sus te tengo tiene todo todos un una uno unos ver vamos voy y ya dia dias noche tarde manana proximo proxima viene siguiente pueda puedo podemos apetece divertido divertida interesante bonito bonita bueno buena guay chulo actividad actividades evento eventos lugar zona mes hoy ofreces tienes").split(" "));

  // ---------- Fechas ----------
  const MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"];
  const DIAS = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"];
  const NUMEROS = { un: 1, uno: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, quince: 15 };

  function fechas(texto, hoy) {
    const d = (n) => new Date(hoy.getFullYear(), hoy.getMonth(), hoy.getDate() + n);
    const fecha = (dia, mes) => { const f = new Date(hoy.getFullYear(), mes, dia); return f < d(-1) ? new Date(hoy.getFullYear() + 1, mes, dia) : f; };
    const semana = hoy.getDay(); // 0 = domingo
    const hastaDomingo = (7 - semana) % 7;
    let t = texto, r = null;
    const probar = (re, hacer) => {
      if (r) return;
      const m = t.match(re);
      if (!m) return;
      const x = hacer(m);
      if (!x) return;
      r = x;
      t = t.replace(m[0], " ");
    };
    const rango = (a, b, nombre) => ({ desde: a, hasta: b || a, nombre });
    const mesRe = MESES.join("|");

    probar(new RegExp(`\\bdel? (\\d{1,2})(?: de (${mesRe}))? al? (\\d{1,2}) de (${mesRe})`), (m) =>
      rango(fecha(+m[1], MESES.indexOf(m[2] || m[4])), fecha(+m[3], MESES.indexOf(m[4])), `Del ${m[1]} al ${m[3]} de ${m[4]}`));
    probar(new RegExp(`\\b(\\d{1,2}) de (${mesRe})\\b`), (m) => rango(fecha(+m[1], MESES.indexOf(m[2])), null, `${m[1]} de ${m[2]}`));
    probar(/\b(\d{1,2})[/-](\d{1,2})\b/, (m) => +m[2] >= 1 && +m[2] <= 12 && rango(fecha(+m[1], m[2] - 1), null, `${m[1]}/${m[2]}`));
    probar(/\bnochevieja\b|\bfin de ano\b/, () => rango(fecha(31, 11), null, "Fin de año"));
    probar(/\bnochebuena\b/, () => rango(fecha(24, 11), null, "Nochebuena"));
    probar(/\bano nuevo\b/, () => rango(fecha(1, 0), null, "Año Nuevo"));
    probar(/\b(?:dia|noche|vispera) de reyes\b/, () => rango(fecha(5, 0), fecha(6, 0), "Reyes"));
    probar(/\bpasado manana\b/, () => rango(d(2), null, "Pasado mañana"));
    // «por la mañana» es un momento del día, no el día siguiente.
    probar(/(?<!\b(?:por la|de la|la|esta) )\bmanana\b/, () => rango(d(1), null, "Mañana"));
    probar(/\bhoy\b|\bahora\b|\besta (?:noche|tarde|manana)\b|\bahora mismo\b/, () => rango(d(0), null, "Hoy"));
    probar(/\b(?:este |el |proximo |el proximo |siguiente |para el )?(?:finde|fin de semana|find)(?: que viene| siguiente| proximo)?\b/, (m) => {
      const siguiente = /que viene|siguiente/.test(m[0]) && (semana === 0 || semana >= 5);
      let a = semana === 0 ? d(0) : d(6 - semana), b = semana === 0 ? d(0) : d(7 - semana);
      if (siguiente) { a = d((semana === 0 ? 6 : 13 - semana)); b = d((semana === 0 ? 7 : 14 - semana)); }
      return rango(a, b, siguiente ? "El finde que viene" : "Este finde");
    });
    probar(/\b(?:la )?(?:semana que viene|proxima semana|semana proxima|siguiente semana)\b/, () => rango(d(hastaDomingo + 1), d(hastaDomingo + 7), "La semana que viene"));
    probar(/\besta semana\b|\ben la semana\b|\bestos dias\b/, () => rango(d(0), d(hastaDomingo), "Esta semana"));
    probar(/\b(?:proximos|siguientes|en) (\d+|un|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince) dias\b/, (m) => {
      const n = NUMEROS[m[1]] || +m[1];
      return rango(d(0), d(n - 1), `Próximos ${n} días`);
    });
    probar(/\b(?:el )?(?:mes que viene|proximo mes|mes proximo)\b/, () =>
      rango(new Date(hoy.getFullYear(), hoy.getMonth() + 1, 1), new Date(hoy.getFullYear(), hoy.getMonth() + 2, 0), "El mes que viene"));
    probar(/\beste mes\b/, () => rango(d(0), new Date(hoy.getFullYear(), hoy.getMonth() + 1, 0), "Este mes"));
    probar(new RegExp(`\\b(?:en|para|durante) (${mesRe})\\b`), (m) => {
      const mes = MESES.indexOf(m[1]);
      const anio = mes < hoy.getMonth() ? hoy.getFullYear() + 1 : hoy.getFullYear();
      return rango(mes === hoy.getMonth() ? d(0) : new Date(anio, mes, 1), new Date(anio, mes + 1, 0), mayus(m[1]));
    });
    probar(new RegExp(`\\b(?:el |este |proximo |el proximo )?(${DIAS.join("|")})(?: (\\d{1,2}))?\\b`), (m) => {
      let salto = (DIAS.indexOf(m[1]) - semana + 7) % 7;
      if (m[2]) { while (salto < 60 && d(salto).getDate() !== +m[2]) salto += 7; }
      return rango(d(salto), null, mayus(m[1].replace("sabado", "sábado").replace("miercoles", "miércoles")) + (m[2] ? ` ${m[2]}` : ""));
    });
    probar(/\b(?:el|dia|para el) (\d{1,2})\b/, (m) => {
      const n = +m[1];
      if (n < 1 || n > 31) return null;
      let f = new Date(hoy.getFullYear(), hoy.getMonth(), n);
      if (f < d(0)) f = new Date(hoy.getFullYear(), hoy.getMonth() + 1, n);
      return rango(f, null, `Día ${n}`);
    });
    probar(/\b(?:en |estas |por |durante la |la )?navidad(?:es)?\b/, () => {
      const anio = hoy.getMonth() === 0 && hoy.getDate() <= 6 ? hoy.getFullYear() - 1 : hoy.getFullYear();
      const a = new Date(anio, 11, 18);
      return rango(a < d(0) ? d(0) : a, new Date(anio + 1, 0, 6), "Navidad");
    });
    return { fecha: r, resto: t };
  }

  // ---------- Interpretación ----------
  const NEGACION = "(?:sin|nada de|no quiero(?: ir a)?|no me gustan?|no me apetecen?|que no (?:sea|sean|haya)|excepto|salvo|menos|pero no|tampoco|ni)";

  // eventos: se usan para reconocer nombres de artistas, salas y actividades.
  function entender(frase, eventos = [], hoy = new Date()) {
    let t = ` ${plano(frase).replace(/[¿?¡!,;:"«»()]/g, " ").replace(/\.(\s|$)/g, " ").replace(/\s+/g, " ")} `;
    const r = { tipos: [], sinTipos: [], temas: [], sinTemas: [], municipios: [], ambientes: [], momento: null, precio: null, fecha: null, nombres: [] };

    // Primero el fútbol y el baloncesto: sus nombres incluyen el de la ciudad o la isla.
    const quitarTema = (nombre) => {
      const [, busca] = TEMAS.find((x) => x[0] === nombre);
      const re = palabra(busca);
      if (re.test(t)) { r.temas.push(nombre); t = t.replace(palabra(busca), " "); }
    };

    // Lo que NO se quiere: «sin talleres», «nada de fútbol».
    for (const [tipo, , lista] of TIPOS_PALABRAS) {
      const re = new RegExp(`\\b${NEGACION} (?:(?:los|las|el|la|de|un|una|ir a|a|al) )*(?:${lista})\\b`, "g");
      if (re.test(t)) { if (!r.sinTipos.includes(tipo)) r.sinTipos.push(tipo); t = t.replace(re, " "); }
    }
    for (const [nombre, busca] of TEMAS) {
      const re = new RegExp(`\\b${NEGACION} (?:(?:los|las|el|la|de|un|una|ir a|a|al) )*(?:${busca})\\b`, "g");
      if (re.test(t)) { r.sinTemas.push(nombre); t = t.replace(re, " "); }
    }

    quitarTema("Fútbol");
    quitarTema("Baloncesto");

    const f = fechas(t, hoy);
    r.fecha = f.fecha;
    t = f.resto;

    if (/\b(?:por la|de la|esta) manana\b|\bmatinal\b|\bmediodia\b/.test(t) || /\besta manana\b/.test(plano(frase))) r.momento = "mañana";
    else if (/\b(?:por la|de la|esta|a la) tarde\b|\bde tardeo\b|\btardeo\b/.test(plano(frase))) r.momento = "tarde";
    else if (/\b(?:por la|de|esta|a la) noche\b|\bnocturn[oa]s?\b/.test(plano(frase))) r.momento = "noche";
    t = t.replace(/\b(?:por la|de la|esta|a la|de) (?:manana|tarde|noche)\b/g, " ");

    if (/\b(?:gratis|gratuit[oa]s?|sin pagar|sin gastar|de balde|entrada libre|que no cueste|no cueste nada|sin dinero)\b/.test(t)) r.precio = "gratis";
    else if (/\b(?:barat[oa]s?|economic[oa]s?|poco dinero|asequibles?)\b/.test(t)) r.precio = "barato";
    t = t.replace(/\b(?:gratis|gratuit[oa]s?|sin pagar|sin gastar|de balde|entrada libre|sin dinero|barat[oa]s?|economic[oa]s?|poco dinero|asequibles?)\b/g, " ");

    for (const [municipios, busca] of LUGARES) {
      const re = palabra(busca);
      if (re.test(t)) {
        r.municipios.push(...municipios.filter((m) => !r.municipios.includes(m)));
        t = t.replace(palabra(busca), " ");
      }
    }

    for (const a of AMBIENTES) {
      if (palabra(a.busca).test(t)) { r.ambientes.push(a.nombre); t = t.replace(palabra(a.busca), " "); }
    }
    // «Amigos de visita» es sobre todo enseñar la isla; no hace falta recortar dos veces.
    if (r.ambientes.includes("Para enseñar a las visitas")) r.ambientes = r.ambientes.filter((a) => a !== "Con amigos");

    for (const [nombre, busca] of TEMAS) {
      if (!r.temas.includes(nombre) && !r.sinTemas.includes(nombre) && palabra(busca).test(t)) {
        r.temas.push(nombre);
        t = t.replace(palabra(busca), " ");
      }
    }
    const grupos = [];
    for (const [tipo, grupo, lista] of TIPOS_PALABRAS) {
      if (!r.sinTipos.includes(tipo) && palabra(lista).test(t)) { grupos.push([tipo, grupo]); t = t.replace(palabra(lista), " "); }
    }

    // «¿Qué ponen en Telde?», sin decir más, es el cine.
    if (/\b(?:que|a que hora) (?:ponen|echan)\b/.test(plano(frase)) && !grupos.length && !r.temas.length &&
      !/cuyas|galdos|auditorio|teatro|\bsala\b/.test(plano(frase))) r.temas.push("Cine");

    // Un tema concreto manda sobre su tipo: «partido de la Unión» no es cualquier deporte.
    r.tipos = [...new Set(grupos.filter(([, grupo]) => !r.temas.some((n) => GRUPO_DE_TEMA[n] === grupo)).map(([tipo]) => tipo))];

    // Lo que queda puede ser un nombre: un artista, una sala, una obra.
    const textos = eventos.map((e) => plano(`${e.titulo} ${e.lugar || ""}`));
    r.nombres = [...new Set(t.split(/[^a-z0-9ñ]+/))].filter((p) =>
      p.length > 3 && !VACIAS.has(p) && textos.some((x) => new RegExp(`\\b${p}\\b`).test(x)));

    return r;
  }

  // ¿Cumple la actividad lo que no se puede marcar en los filtros normales?
  function pasa(e, r) {
    const t = plano(`${e.titulo} ${e.lugar || ""}`);
    const tema = (n) => TEMAS.find((x) => x[0] === n)[2].test(t);
    if (r.sinTipos.includes(e.tipo) || r.sinTemas.some(tema)) return false;
    // Con temas concretos, los tipos pedidos se suman a ellos: «teatro o jazz».
    if (r.temas.length && !r.temas.some(tema) && !r.tipos.includes(e.tipo)) return false;
    if (!r.ambientes.every((n) => AMBIENTES.find((a) => a.nombre === n).pasa(e, t))) return false;
    if (r.nombres.length && !r.nombres.some((p) => new RegExp(`\\b${p}\\b`).test(t))) return false;
    if (r.momento && e.hora) {
      if (r.momento === "mañana" && e.hora >= "14:00") return false;
      if (r.momento === "tarde" && (e.hora < "14:00" || e.hora >= "21:00")) return false;
      if (r.momento === "noche" && e.hora < "20:00") return false;
    }
    if (r.precio) {
      const p = plano(e.precio || "");
      const gratis = /gratis|gratuit|entrada libre/.test(p);
      if (r.precio === "gratis" && !gratis) return false;
      if (r.precio === "barato" && !gratis && !(parseFloat((p.match(/\d+([.,]\d+)?/) || ["99"])[0]) <= 12)) return false;
    }
    return true;
  }

  const mayus = (s) => s.charAt(0).toUpperCase() + s.slice(1);

  return { entender, pasa };
})();
