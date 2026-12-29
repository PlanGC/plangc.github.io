# Lee las webs de fuentes.json y genera eventos.js con los eventos de hoy en adelante
# y los de la ultima semana.
# Este archivo se mantiene sin tildes a proposito (Windows PowerShell 5.1).
# Con -Solo "municipio" se lee solo esa web y se conservan los demas eventos.
param([int]$PorWeb = 80, [string]$Solo, [switch]$SoloHorarios, [switch]$SoloUbicaciones, [switch]$SoloCartelera)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$hoy = (Get-Date).ToString('yyyy-MM-dd')
# Evita que el PC se suspenda mientras se actualiza (solo mientras dura este proceso).
$energia = Add-Type -Name Energia -Namespace PlanGC -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
$energia::SetThreadExecutionState([uint32]'0x80000001') | Out-Null
. "$PSScriptRoot\cache.ps1"
. "$PSScriptRoot\titulos.ps1"
. "$PSScriptRoot\horarios.ps1"
. "$PSScriptRoot\lectores-extra.ps1"
. "$PSScriptRoot\ubicaciones.ps1"
. "$PSScriptRoot\lectores-salas.ps1"
. "$PSScriptRoot\cartelera.ps1"
. "$PSScriptRoot\imagenes.ps1"
. "$PSScriptRoot\cambios.ps1"
# -SoloCartelera: actualiza solo la cartelera de cine.
if ($SoloCartelera) { Update-Cartelera; exit 0 }

function ConvertTo-Limpio($s) {
  $t = [Net.WebUtility]::HtmlDecode([Net.WebUtility]::HtmlDecode([string]$s))
  ($t -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()
}

# Devuelve todos los objetos de tipo Event que haya en los bloques JSON-LD.
function Find-Evento($nodo) {
  if ($nodo -is [array]) { foreach ($n in $nodo) { Find-Evento $n } }
  elseif ($nodo -is [pscustomobject]) {
    if ($nodo.'@type' -match 'Event$') { $nodo }
    elseif ($nodo.'@graph') { Find-Evento $nodo.'@graph' }
  }
}

function Get-EventoJsonLd($html) {
  foreach ($m in [regex]::Matches($html, '(?s)<script[^>]*application/ld\+json[^>]*>(.*?)</script>')) {
    $json = $m.Groups[1].Value -replace '[\x00-\x1F]', ' '
    # La descripcion no se usa y a veces rompe el JSON.
    $json = $json -replace '"description"\s*:\s*"(\\.|[^"\\])*"', '"description":""'
    try { $datos = $json | ConvertFrom-Json } catch { continue }
    Find-Evento $datos
  }
}

# Clasificacion por palabras del titulo. Cada evento tiene un solo tipo, segun lo que se hace alli:
# un concierto de villancicos es musica y un taller navidenio es un taller. Por eso importa el orden.
$TiposValidos = 'musica','teatro','fiestas','deporte','talleres','ferias','otros'
$Correcciones = @()
if (Test-Path "$PSScriptRoot\tipos.json") {
  $Correcciones = @(Get-Content "$PSScriptRoot\tipos.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
}

# Titulos que las palabras no aciertan: se escriben a mano en tipos.json y mandan sobre todo lo demas.
function Get-Correccion($titulo) {
  $t = ConvertTo-Plano $titulo
  foreach ($c in $Correcciones) {
    $b = ConvertTo-Plano $c.titulo
    # Una sola palabra tiene que ser el titulo entero; varias bastan como parte del titulo.
    if ($t -eq $b -or ($b.Contains(' ') -and $t.Contains($b))) { return $c.tipo }
  }
}

# Un tardeo es una fiesta, salvo que el titulo diga claramente que es un concierto.
function Test-Tardeo($titulo) {
  $t = ConvertTo-Plano $titulo
  $t -match '\btardeos?\b' -and $t -notmatch '\b(conciertos?|recital|orquesta|sinfoni|tributo|en vivo|en directo)'
}

function Get-Tipo($titulo) {
  $t = ConvertTo-Plano $titulo
  if (Test-Tardeo $titulo) { return 'fiestas' }
  if ($t -match '\b(gastro|tapas?\b|vinos?\b|enologi|degustacion|quesos?\b|cocina|catas?\b|food|reposteria|cerveza)') { return 'ferias' }
  if ($t -match '\b(taller(es)?\b|cursos?\b|cursillo|formacion|masterclass|aprende|conferencias?\b|club(es)? de lectura)' -or $t -match '^\W*(charlas?|coloquios?|ponencias?|mesa redonda)\b') { return 'talleres' }
  if ($t -match '\b(carrera|cross|trail|transgrancanaria|san silvestre|maraton|media maraton|triatlon|challenge|ironman|o-meeting|walking|torneo|deport|senderis|caminata|ruta|futbol|baloncesto|balonmano|voleibol|padel|tenis|lucha|ciclis|ciclotur|natacion|travesia|surf|atletismo|yoga|zumba|rally|campeonato|liga)') { return 'deporte' }
  if ($t -match '\b(ferias?\b|mercado|mercadillo|rastro|rastrillo|artesania)') { return 'ferias' }
  if ($t -match '\b(teatro|teatral|musical\b|danza\b|ballet|circo|circense|monologo|humor|comedia|sketch|microfono abierto|cuentacuentos|cuentos?\b|bricomagia|magia\b|mago\b|titeres|marionetas|espectaculo)') { return 'teatro' }
  if ($t -match '\b(concierto|orquesta|sinfoni|filarmoni|jazz|musica|dj|coral|villancico|coros?\b|banda de|tributo|sunset|beach festival|en vivo)') { return 'musica' }
  if ($t -match '\brecital' -and $t -notmatch '\b(poesia|poetic|poema)') { return 'musica' }
  # Una proyeccion con coloquio es cine; el resto de charlas van con los talleres.
  if ($t -match '\b(cine|pelicula|documental|proyeccion)') { return 'teatro' }
  if ($t -match '\b(charlas?|coloquios?|ponencias?|mesa redonda)\b') { return 'talleres' }
  if ($t -match '\b(exposicion|museo|libro|lectura|literari|poesia|poetic|poema|patrimonio|artes?\b|cultural)') { return 'teatro' }
  if ($t -match '\b(fiestas?\b|romeria|verbena|cabalgata|carnaval|navidad|navide|belen|papa noel|reyes magos|campanadas|fin de ano|finaos|finados|halloween|pride|orgullo|procesion)') { return 'fiestas' }
  if ($t -match '\bfestival') { return 'musica' }
  'otros'
}

# Pasa a los tipos de ahora un evento guardado con los de antes (igual que tipoActual en datos.js).
function Update-Tipo($e) {
  $t = ConvertTo-Plano $e.titulo
  if ($e.tipo -eq 'cultura') {
    if ($t -match '\b(conferencias?|charlas?|coloquios?)\b|\bclub(es)? de lectura' -and $t -notmatch '\bcine|pelicula|documental|proyeccion') { return 'talleres' }
    return 'teatro'
  }
  if ($e.tipo -eq 'gastronomia') { return 'ferias' }
  if ($e.tipo -eq 'otros' -or $e.tipo -notin $TiposValidos) { return Get-Tipo $e.titulo }
  $e.tipo
}

# Lector propio de la agenda de Las Palmas de Gran Canaria.
# El listado va de la fecha mas reciente a la mas antigua.
function Get-EventosLpgc($fuente) {
  $origen = ([uri]$fuente.web).GetLeftPart('Authority')
  $vistos = @{}
  foreach ($pagina in 1..4) {
    $html = Get-Texto "$($fuente.web)?searchaction=search&numfield=3&searchPage=$pagina&submit=Buscar"
    foreach ($li in [regex]::Matches($html, '(?s)<li class="list-element.*?</li>')) {
      $fechas = @([regex]::Matches($li.Value, 'datetime="(\d{4}-\d\d-\d\d)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
      $ruta = [regex]::Match($li.Value, 'href="([^"]*detalle-de-evento-actividad[^"]*)"').Groups[1].Value
      if (-not $fechas -or -not $ruta -or $vistos[$ruta] -or $fechas[-1] -lt $hoy) { continue }
      $vistos[$ruta] = $true
      $enlace = "$origen$ruta"
      $ev = Get-Ficha $enlace {
        param($ficha)
        $titulo = [regex]::Match($ficha, '(?s)<h1 class="title"[^>]*>(.*?)</h1>').Groups[1].Value
        $lugar = [regex]::Match($ficha, '(?s)<dl class="place">.*?<dd>(.*?)</dd>').Groups[1].Value
        $precio = ConvertTo-Limpio ([regex]::Match($ficha, '(?s)<dl class="price">.*?<dd>(.*?)</dd>').Groups[1].Value)
        if ($precio -match '(?i)gratis|gratuit|entrada libre') { $precio = 'Gratis' }
        elseif ($precio.Length -gt 40) { $precio = '' }
        $ini = [regex]::Match($ficha, '(?s)<dl class="inidate">.*?datetime="([^"]*)"').Groups[1].Value
        $fin = [regex]::Match($ficha, '(?s)<dl class="findate">.*?datetime="([^"]*)"').Groups[1].Value
        if (-not $ini) { $ini = $fechas[0] }
        if (-not $fin) { $fin = $fechas[-1] }
        [pscustomobject]@{ name = $titulo; startDate = $ini; endDate = $fin; location = [pscustomobject]@{ name = $lugar }; precio = $precio; url = $enlace }
      }
      ConvertTo-Evento $ev $fuente $enlace
    }
  }
}

# Lector propio de LPA Cultura: todo sale de las tarjetas del listado.
function Get-EventosLpaCultura($fuente) {
  $meses = 'enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'
  $hoyDia = (Get-Date).Date
  foreach ($pagina in 1..10) {
    $html = (Get-Texto "$($fuente.web)?page=$pagina") -replace '(?s)<!--.*?-->', ''
    $tarjetas = @($html -split 'class="show-event">' | Select-Object -Skip 1)
    if (-not $tarjetas) { break }
    foreach ($t in $tarjetas) {
      $nombre = [regex]::Match($t, '(?s)<div class="name[^"]*">\s*<a[^>]*href="([^"]+)"[^>]*>(.*?)</a>')
      $textos = @([regex]::Matches($t, '(?s)<div class="pl-2 text-sm[^"]*">\s*<p>(.*?)</p>') | ForEach-Object { ConvertTo-Limpio $_.Groups[1].Value })
      if (-not $nombre.Success -or -not $textos) { continue }
      $dias = @([regex]::Matches($textos[0], "(\d{1,2}), ($($meses -join '|'))"))
      if (-not $dias) { continue }
      # La web no escribe el anio: es el primero en el que el evento no ha terminado.
      $mesFin = [array]::IndexOf($meses, $dias[-1].Groups[2].Value) + 1
      $fin = Get-Date -Year $hoyDia.Year -Month $mesFin -Day ([int]$dias[-1].Groups[1].Value)
      if ($fin.Date -lt $hoyDia) { $fin = $fin.AddYears(1) }
      $mesIni = [array]::IndexOf($meses, $dias[0].Groups[2].Value) + 1
      $ini = Get-Date -Year $fin.Year -Month $mesIni -Day ([int]$dias[0].Groups[1].Value)
      if ($ini.Date -gt $fin.Date) { $ini = $ini.AddYears(-1) }
      $inicio = $ini.ToString('yyyy-MM-dd')
      if ($textos[0] -match ' de (\d{1,2}):(\d{2})') { $inicio += 'T{0}:{1}' -f $Matches[1], $Matches[2] }

      $etiquetas = ([regex]::Matches($t, '(?s)<div class="rounded-lg text-black[^>]*>(.*?)</div>') | ForEach-Object { ConvertTo-Limpio $_.Groups[1].Value }) -join ' '
      $etiquetas = $etiquetas.Normalize('FormD') -replace '\p{Mn}', ''
      $titulo = ConvertTo-Limpio $nombre.Groups[2].Value
      $tipo = Get-Tipo $titulo
      if ($etiquetas -match '(?i)deport') { $tipo = 'deporte' }
      elseif ($tipo -eq 'otros') {
        if ($etiquetas -match '(?i)musica') { $tipo = 'musica' }
        elseif ($etiquetas -match '(?i)teatro|danza|circo|escenicas') { $tipo = 'teatro' }
        elseif ($etiquetas -match '(?i)taller|conferencia|charla|coloquio') { $tipo = 'talleres' }
        elseif ($etiquetas -match '(?i)literatura|museo|exposicion|cine|artes') { $tipo = 'teatro' }
      }

      $lugar = if ($textos.Count -gt 1) { $textos[1] } else { '' }
      $enlace = $nombre.Groups[1].Value
      $ev = [pscustomobject]@{ name = $titulo; startDate = $inicio; endDate = $fin.ToString('yyyy-MM-dd'); location = [pscustomobject]@{ name = $lugar }; tipo = $tipo; url = $enlace }
      ConvertTo-Evento $ev $fuente $enlace
    }
  }
}

# Agenda de turismo del Cabildo: toda la isla.
function Get-EventosCabildo($fuente) {
  $conocidos = @{}
  foreach ($m in (Get-Content "$PSScriptRoot\fuentes.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })) { $conocidos[$m.municipio] = $true }
  $vistos = @{}
  foreach ($pagina in 1..15) {
    # A veces la web responde sin la lista: se reintenta.
    foreach ($intento in 1..6) {
      $html = Get-Texto "$($fuente.web)?r=event%2Findex&L=0&id=4066&page=$pagina"
      if ($html -match '<h3 class="title">') { break }
      Start-Sleep -Seconds 2
    }
    if ($pagina -eq 1 -and $html -notmatch '<h3 class="title">') { throw 'la web respondio sin la lista de eventos' }
    $nuevos = 0
    $patron = '(?s)<h3 class="title"><a href="([^"]+)"[^>]*>(.*?)</a></h3>\s*<p class="location">(.*?)</p>\s*<p class="date">(.*?)</p>'
    foreach ($m in [regex]::Matches($html, $patron)) {
      $enlace = [Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
      if ($vistos[$enlace]) { continue }
      $vistos[$enlace] = $true; $nuevos++
      $fechas = @([regex]::Matches($m.Groups[4].Value, '(\d\d)/(\d\d)/(\d{4})') | ForEach-Object { '{0}-{1}-{2}' -f $_.Groups[3].Value, $_.Groups[2].Value, $_.Groups[1].Value })
      if (-not $fechas) { continue }
      $sitio = ConvertTo-Limpio $m.Groups[3].Value
      $lugar = $sitio; $municipio = 'Varios municipios'
      if ($sitio -match '^(.*)\(([^()]+)\)$') {
        $lugar = $Matches[1].Trim(); $nombre = $Matches[2].Trim()
        if ($conocidos[$nombre]) { $municipio = $nombre }
      }
      $ev = [pscustomobject]@{ name = $m.Groups[2].Value; startDate = $fechas[0]; endDate = $fechas[-1]; location = [pscustomobject]@{ name = $lugar }; url = $enlace }
      ConvertTo-Evento $ev ([pscustomobject]@{ municipio = $municipio }) $enlace
    }
    if (-not $nuevos) { break }
  }
}

# Calendario publico de Google (formato iCal). No se leen los eventos con repeticion (RRULE).
function Get-EventosICal($fuente) {
  $ical = (Get-Texto $fuente.ical) -replace '\r?\n[ \t]', ''
  $zona = [TimeZoneInfo]::FindSystemTimeZoneById('GMT Standard Time')
  foreach ($bloque in ($ical -split 'BEGIN:VEVENT' | Select-Object -Skip 1)) {
    if ($bloque -match '(?m)^(RRULE|STATUS:CANCELLED)') { continue }
    $campo = @{}
    foreach ($n in 'DTSTART', 'DTEND', 'SUMMARY', 'LOCATION') {
      $campo[$n] = [regex]::Match($bloque, "(?m)^$n[^:\r\n]*:([^\r\n]*)").Groups[1].Value -replace '\\n', ' ' -replace '\\([,;\\])', '$1'
    }
    $titulo = $campo.SUMMARY
    # Avisos administrativos, que no son actividades.
    if ($titulo -match '(?i)unidad m.vil|\bDNI\b|^pleno\b|recogida de') { continue }
    $fechas = @{}
    foreach ($n in 'DTSTART', 'DTEND') {
      $v = $campo[$n]
      if ($v -match '^\d{8}T\d{6}Z$') {
        $utc = [datetime]::ParseExact($v, "yyyyMMdd'T'HHmmss'Z'", [Globalization.CultureInfo]::InvariantCulture)
        $fechas[$n] = [TimeZoneInfo]::ConvertTimeFromUtc($utc, $zona).ToString("yyyy-MM-dd'T'HH:mm")
      } elseif ($v -match '^(\d{4})(\d\d)(\d\d)(T(\d\d)(\d\d))?') {
        $fechas[$n] = '{0}-{1}-{2}' -f $Matches[1], $Matches[2], $Matches[3]
        if ($Matches[4]) { $fechas[$n] += 'T{0}:{1}' -f $Matches[5], $Matches[6] }
        # En iCal el ultimo dia de un evento sin hora no esta incluido.
        elseif ($n -eq 'DTEND') { $fechas[$n] = ([datetime]$fechas[$n]).AddDays(-1).ToString('yyyy-MM-dd') }
      }
    }
    $ev = [pscustomobject]@{ name = $titulo; startDate = $fechas.DTSTART; endDate = $fechas.DTEND; location = [pscustomobject]@{ name = $campo.LOCATION }; url = $fuente.web }
    ConvertTo-Evento $ev $fuente $fuente.web
  }
}

# Lector propio de Arucas: las fechas vienen escritas ("Del 19 al 23 de diciembre").
function Get-EventosArucas($fuente) {
  $meses = 'enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'
  $hoyDia = (Get-Date).Date
  $html = Get-Texto $fuente.web
  foreach ($a in [regex]::Matches($html, '(?s)<article.*?</article>')) {
    $enlace = [regex]::Match($a.Value, 'href="(modules\.php[^"]*ver_gen[^"]*)"').Groups[1].Value
    $titulo = ConvertTo-Limpio ([regex]::Match($a.Value, '(?s)<span class="entry-title"[^>]*>(.*?)</span>').Groups[1].Value)
    $texto = (ConvertTo-Limpio ([regex]::Match($a.Value, '(?s)<span class="posted-on">(.*?)</span>').Groups[1].Value)).ToLower()
    # Cada numero toma el primer mes que aparece despues de el.
    $dias = @(foreach ($n in [regex]::Matches($texto, '\b\d{1,2}\b')) {
      $mes = [regex]::Match($texto.Substring($n.Index), ($meses -join '|')).Value
      if ($mes) { [pscustomobject]@{ d = [int]$n.Value; m = [array]::IndexOf($meses, $mes) + 1 } }
    })
    if (-not $dias -or -not $enlace) { continue }
    try {
      $fin = Get-Date -Year $hoyDia.Year -Month $dias[-1].m -Day $dias[-1].d
      # Sin anio en la web: solo se pasa al siguiente si quedaria muy atras.
      if ($fin.Date -lt $hoyDia.AddDays(-60)) { $fin = $fin.AddYears(1) }
      $ini = Get-Date -Year $fin.Year -Month $dias[0].m -Day $dias[0].d
      if ($ini.Date -gt $fin.Date) { $ini = $ini.AddYears(-1) }
    } catch { continue }
    $url = "$(([uri]$fuente.web).GetLeftPart('Authority'))/$([Net.WebUtility]::HtmlDecode($enlace))"
    $ev = [pscustomobject]@{ name = $titulo; startDate = $ini.ToString('yyyy-MM-dd'); endDate = $fin.ToString('yyyy-MM-dd'); url = $url }
    ConvertTo-Evento $ev $fuente $url
  }
}

function ConvertTo-Evento($ev, $fuente, $enlace) {
  $patron = '^(\d{4})-(\d{1,2})-(\d{1,2})(?:T(\d{1,2}):(\d{2}))?'
  if ([string]$ev.startDate -notmatch $patron) { return }
  $inicio = '{0}-{1:D2}-{2:D2}' -f $Matches[1], [int]$Matches[2], [int]$Matches[3]
  $hora = ''
  if ($Matches[4]) { $hora = '{0:D2}:{1}' -f [int]$Matches[4], $Matches[5] }
  if ($hora -in '00:00', '00:01') { $hora = '' }
  $fin = $inicio
  if ([string]$ev.endDate -match $patron) { $fin = '{0}-{1:D2}-{2:D2}' -f $Matches[1], [int]$Matches[2], [int]$Matches[3] }
  if ($fin -lt $inicio) { $fin = $inicio }
  if ($fin -lt $hoy) { return }
  $titulo = ConvertTo-Limpio $ev.name
  $estado = Get-Estado $titulo $ev.eventStatus
  if ($estado) { $titulo = Remove-Estado $titulo }
  # Las agendas de cargos publicos no son actividades.
  if (-not $titulo -or $titulo -match '(?i)^agenda (del|de la) (alcalde|alcaldesa)|^agenda institucional') { return }
  $lugar = ConvertTo-Limpio (@($ev.location)[0].name)
  if (-not $lugar) { $lugar = [string]$fuente.lugar }
  if ($ev.url) { $enlace = [string]$ev.url }
  $tipo = Get-Correccion $titulo
  if (-not $tipo) { $tipo = if (Test-Tardeo $titulo) { 'fiestas' } elseif ($ev.tipo) { $ev.tipo } else { Get-Tipo $titulo } }
  $e = [pscustomobject]@{
    titulo = $titulo; tipo = $tipo; municipio = $fuente.municipio; lugar = $lugar
    fecha = $inicio; fechaFin = $fin; hora = $hora; precio = [string]$ev.precio; enlace = $enlace
  }
  if ($estado) { $e | Add-Member -NotePropertyName estado -NotePropertyValue $estado }
  $e
}

$fuentes = Get-Content "$PSScriptRoot\fuentes.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$todos = @()
$anteriores = @()
# Se conservan los eventos ya pasados durante una semana: cada dia sale lo de hace siete dias.
$pasados = @()
$imagenes = @{}
$semana = (Get-Date).AddDays(-7).ToString('yyyy-MM-dd')
if (Test-Path "$PSScriptRoot\eventos.js") {
  $previoJs = (Get-Content "$PSScriptRoot\eventos.js" -Raw -Encoding UTF8) -replace '(?s)^.*?const EVENTOS = ', '' -replace ';\s*$', ''
  $guardadosJs = @($previoJs | ConvertFrom-Json | ForEach-Object { $_ })
  $anteriores = @($guardadosJs | Where-Object { $_.fechaFin -ge $hoy })
  foreach ($e in $guardadosJs) { if ($e.imagen) { $imagenes[$e.enlace] = $e.imagen } }
  $pasados = @($guardadosJs | Where-Object { $_.fechaFin -lt $hoy -and $_.fechaFin -gt $semana })
}
$activas = @($fuentes | Where-Object { $_.lector -ne 'pendiente' })
if ($Solo) {
  $activas = @($activas | Where-Object { $_.municipio -eq $Solo })
  if (-not $activas) { Write-Output "No hay ninguna fuente activa llamada $Solo"; exit 1 }
  $previo = (Get-Content "$PSScriptRoot\eventos.js" -Raw -Encoding UTF8) -replace '(?s)^.*?const EVENTOS = ', '' -replace ';\s*$', ''
  $todos = @($previo | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.municipio -ne $Solo -and $_.fechaFin -ge $hoy })
}
# -SoloHorarios: no busca eventos nuevos, solo relee los horarios de los ya guardados.
if ($SoloHorarios -or $SoloUbicaciones) {
  $activas = @()
  $previo = (Get-Content "$PSScriptRoot\eventos.js" -Raw -Encoding UTF8) -replace '(?s)^.*?const EVENTOS = ', '' -replace ';\s*$', ''
  $todos = @($previo | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.fechaFin -ge $hoy })
}
# Para que siempre termine: tope total para las fuentes y tope por fuente.
$script:LimiteTotal = (Get-Date).AddMinutes(90)
$n = 0
foreach ($f in $activas) {
  $reloj = [Diagnostics.Stopwatch]::StartNew()
  $script:Incompleta = $false
  $script:FallosWeb = @{}
  $script:LimiteFuente = (Get-Date).AddMinutes(25)
  $n++
  [IO.File]::WriteAllText("$PSScriptRoot\progreso.txt", "EN MARCHA: fuente $n de $($activas.Count) - $($f.municipio) ($($f.web))`r`nUltimo cambio: $(Get-Date -Format HH:mm)`r`n")
  $antes = $todos.Count
  $fallos = 0
  try {
    if ($f.lector -eq 'teatro') {
      $todos += @(Get-EventosTeatro $f)
    } elseif ($f.lector -eq 'granca') {
      $todos += @(Get-EventosGranca $f)
    } elseif ($f.lector -eq 'udlp') {
      $todos += @(Get-EventosUdlp $f)
    } elseif ($f.lector -eq 'conciertos') {
      $todos += @(Get-EventosConciertos $f)
    } elseif ($f.lector -eq 'cuyas') {
      $todos += @(Get-EventosCuyas $f)
    } elseif ($f.lector -eq 'cicca') {
      $todos += @(Get-EventosCicca $f)
    } elseif ($f.lector -eq 'aulacine') {
      $todos += @(Get-EventosAulaCine $f)
    } elseif ($f.lector -eq 'aparte') {
      $todos += @(Get-EventosAparte $f)
    } elseif ($f.lector -eq 'telde') {
      $todos += @(Get-EventosTelde $f)
    } elseif ($f.lector -eq 'jazzcafe') {
      $todos += @(Get-EventosJazzCafe $f)
    } elseif ($f.lector -eq 'entrees') {
      $todos += @(Get-EventosEntrees $f)
    } elseif ($f.lector -eq 'cine') {
      $todos += @(Get-EventosCine $f)
    } elseif ($f.lector -eq 'cabildo') {
      $todos += @(Get-EventosCabildo $f)
    } elseif ($f.lector -eq 'ical') {
      $todos += @(Get-EventosICal $f)
    } elseif ($f.lector -eq 'arucas') {
      $todos += @(Get-EventosArucas $f)
    } elseif ($f.lector -eq 'lpacultura') {
      $todos += @(Get-EventosLpaCultura $f)
    } elseif ($f.lector -eq 'lpgc') {
      $todos += @(Get-EventosLpgc $f)
    } elseif ($f.lector -eq 'portada') {
      $todos += @(Get-EventoJsonLd (Get-Texto "$($f.web)/") | ForEach-Object { ConvertTo-Evento $_ $f $f.web })
    } else {
      $lista = Get-Texto "$($f.web)/wp-json/wp/v2/$($f.tipo)?per_page=$PorWeb&_fields=link" | ConvertFrom-Json
      foreach ($item in $lista) {
        try {
          $ev = Get-Ficha $item.link { param($html) Select-DatosEvento (@(Get-EventoJsonLd $html)[0]) }
          if ($ev) { $todos += @(ConvertTo-Evento $ev $f $item.link) }
        } catch { $fallos++ }
      }
    }
    for ($i = $antes; $i -lt $todos.Count; $i++) { $todos[$i] | Add-Member -NotePropertyName fuente -NotePropertyValue $f.web -Force }
    $guardados = @($anteriores | Where-Object { $_.fuente -eq $f.web })
    if ($todos.Count -eq $antes -and $guardados.Count -gt 3) { throw 'la web no devolvio nada' }
    $nota = ''
    if ($script:Incompleta) {
      # Se ha leido a medias: se mantienen los eventos anteriores que no hayan vuelto a salir.
      $leidos = @{}
      for ($i = $antes; $i -lt $todos.Count; $i++) { $leidos["$($todos[$i].enlace)|$(Format-Titulo $todos[$i].titulo)|$($todos[$i].fecha)"] = $true }
      $recuperados = @($guardados | Where-Object { -not $leidos["$($_.enlace)|$(Format-Titulo $_.titulo)|$($_.fecha)"] })
      $todos += $recuperados
      $nota = " - LECTURA INCOMPLETA, se conservan $($recuperados.Count) anteriores"
    }
    Write-Output ("{0}: {1} eventos ({2} paginas con error) en {3:N1} min{4} [{5}]" -f $f.municipio, ($todos.Count - $antes), $fallos, $reloj.Elapsed.TotalMinutes, $nota, ([uri]$f.web).Host)
  } catch {
    Write-Output ("{0} ({1}): NO SE PUDO LEER en {2:N1} min, se conservan los anteriores - {3}" -f $f.municipio, $f.web, $reloj.Elapsed.TotalMinutes, $_.Exception.Message)
    $todos += @($anteriores | Where-Object { $_.fuente -eq $f.web })
  }
  Save-Cache
}
# Horarios y ubicaciones tienen su propio tiempo.
$script:LimiteTotal = (Get-Date).AddMinutes(30)
$script:LimiteFuente = $script:LimiteTotal
$script:FallosWeb = @{}

if (-not $todos.Count) { Write-Output 'No se ha obtenido ningun evento; eventos.js no se modifica.'; exit 1 }
# Los partidos que se juegan fuera de la isla no se muestran.
$unicos = @(Remove-Duplicados $todos | Where-Object { $_.municipio -ne 'Fuera de la isla' } | Sort-Object fecha, hora, titulo)
if (-not $SoloUbicaciones) { $unicos = @(Add-Horarios $unicos) }
Write-Output "$(Get-Date -Format HH:mm:ss) horarios listos"
$unicos = @(Add-Ubicaciones $unicos)
Write-Output "$(Get-Date -Format HH:mm:ss) ubicaciones listas"
$unicos = @(Set-EnlacesBuenos $unicos)
$script:LimiteTotal = (Get-Date).AddMinutes(8)
$script:LimiteFuente = $script:LimiteTotal
$script:FallosWeb = @{}
$unicos = @(Add-Imagenes $unicos $imagenes)
Write-Output "$(Get-Date -Format HH:mm:ss) imagenes: $(@($unicos | Where-Object { $_.imagen }).Count) de $($unicos.Count)"
Save-Cache
# Los eventos conservados de antes pueden traer un tipo que ya no existe, o faltarles una correccion.
foreach ($e in $unicos) {
  $corregido = Get-Correccion $e.titulo
  $e.tipo = if ($corregido) { $corregido } else { Update-Tipo $e }
}
foreach ($e in $unicos) { $e.titulo = Format-Titulo $e.titulo }
$unicos = @(Set-Cambios $unicos $anteriores)
foreach ($e in $pasados) { $e.tipo = Update-Tipo $e }
$unicos = @(@($pasados) + $unicos | Sort-Object fecha, hora, titulo)
$js = "// Generado por actualizar.ps1 el $hoy. No editar a mano.`nconst EVENTOS = " + (ConvertTo-Json $unicos -Depth 4) + ";`n"
[IO.File]::WriteAllText("$PSScriptRoot\eventos.js", $js, (New-Object Text.UTF8Encoding $false))
Write-Output "Total: $($unicos.Count) eventos guardados en eventos.js"
# La cartelera tiene su propio tiempo; si falla, los eventos ya estan guardados.
$script:LimiteTotal = (Get-Date).AddMinutes(10)
$script:LimiteFuente = $script:LimiteTotal
try { Update-Cartelera } catch { Write-Output "Cartelera: NO SE PUDO ACTUALIZAR - $($_.Exception.Message)" }
[IO.File]::WriteAllText("$PSScriptRoot\progreso.txt", "TERMINADO a las $(Get-Date -Format HH:mm): $($unicos.Count) eventos`r`n")
