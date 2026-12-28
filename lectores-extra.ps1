# Lectores de teatros, deporte, conciertos y cine. Sin tildes a proposito (PowerShell 5.1).

$MesesC = 'ENE','FEB','MAR','ABR','MAY','JUN','JUL','AGO','SEP','OCT','NOV','DIC'
$MesesL = 'enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'

function New-Ev($nombre, $inicio, $fin, $lugar, $url, $tipo, $precio, $situacion) {
  [pscustomobject]@{ name = $nombre; startDate = $inicio; endDate = $fin; location = [pscustomobject]@{ name = $lugar }; url = $url; tipo = $tipo; precio = $precio; eventStatus = $situacion }
}
function Add-Municipio($nombre) { [pscustomobject]@{ municipio = $nombre } }

# Teatro Perez Galdos y Auditorio Alfredo Kraus (misma web).
function Get-EventosTeatro($fuente) {
  $origen = ([uri]$fuente.web).GetLeftPart('Authority')
  $html = Get-Texto $fuente.web
  # Desde los servidores de GitHub esta web responde otra pagina: se prueba con otro identificador.
  if ($html -notmatch '<article class="event-card">') { $html = Get-Texto $fuente.web 'PlanGC/1.0' }
  if ($html -notmatch '<article class="event-card">') {
    Write-Host "  $($fuente.lugar): pagina sin eventos ($($html.Length) caracteres, titulo '$([regex]::Match($html, '(?s)<title>(.*?)</title>').Groups[1].Value.Trim())')"
  }
  foreach ($a in [regex]::Matches($html, '(?s)<article class="event-card">.*?</article>')) {
    $fechas = @([regex]::Matches([regex]::Match($a.Value, '<time class="event-card__date">(.*?)</time>').Groups[1].Value, "(\d{2}) ($($MesesC -join '|')) (\d{4})") | ForEach-Object {
      '{0}-{1:D2}-{2}' -f $_.Groups[3].Value, ([array]::IndexOf($MesesC, $_.Groups[2].Value) + 1), $_.Groups[1].Value })
    $titulo = ConvertTo-Limpio ([regex]::Match($a.Value, '(?s)<h2 class="event-card__title">(.*?)</h2>').Groups[1].Value)
    $ruta = [regex]::Match($a.Value, 'href="(/evento/[^"]+)"').Groups[1].Value
    if (-not $fechas -or -not $titulo -or $titulo -match '(?i)fila 0|donativo') { continue }
    $sub = ConvertTo-Limpio ([regex]::Match($a.Value, '(?s)<h3 class="event-card__subtitle">(.*?)</h3>').Groups[1].Value)
    $plano = "$titulo $sub".Normalize('FormD') -replace '\p{Mn}', ''
    $tipo = 'teatro'
    if ($plano -match '(?i)concierto|orquesta|sinfoni|filarmoni|jazz|quartet|cuarteto|recital|festival internacional de musica|en concierto') { $tipo = 'musica' }
    elseif ($fuente.tipo -eq 'musica' -and $plano -notmatch '(?i)teatro|humor|comedia|musical|danza|ballet|magia') { $tipo = 'musica' }
    ConvertTo-Evento (New-Ev $titulo $fechas[0] $fechas[-1] $fuente.lugar "$origen$ruta" $tipo '') $fuente $fuente.web
  }
}

# CB Gran Canaria, primer equipo. La web no pone el anio en los partidos pendientes.
function Get-EventosGranca($fuente) {
  $html = Get-Texto $fuente.web
  $hoyD = Get-Date
  $inicioTemporada = if ($hoyD.Month -ge 8) { $hoyD.Year } else { $hoyD.Year - 1 }
  foreach ($li in ($html -split '<li class="game-row"' | Select-Object -Skip 1)) {
    if ($li -notmatch '^[^>]*data-show="upcoming"') { continue }
    $li = ($li -split '</li>')[0]
    $equipos = @([regex]::Matches($li, '<span class="game-row-team-name">(.*?)</span>') | ForEach-Object { ConvertTo-Limpio $_.Groups[1].Value })
    $fecha = [regex]::Match($li, "class=`"game-row-date`">(\d{1,2}) ($($MesesL -join '|'))")
    $hora = [regex]::Match($li, 'class="game-row-time">(\d{1,2}):(\d{2})<')
    # Sin hora confirmada no se publica.
    if ($equipos.Count -ne 2 -or -not $fecha.Success -or -not $hora.Success) { continue }
    $mes = [array]::IndexOf($MesesL, $fecha.Groups[2].Value) + 1
    $anio = if ($mes -ge 8) { $inicioTemporada } else { $inicioTemporada + 1 }
    $inicio = '{0}-{1:D2}-{2:D2}T{3}:{4}' -f $anio, $mes, [int]$fecha.Groups[1].Value, $hora.Groups[1].Value, $hora.Groups[2].Value
    $enCasa = $equipos[0] -match 'Gran Canaria'
    $sede = if ($enCasa) { 'Gran Canaria Arena' } else { "Partido fuera (en casa de $($equipos[0]))" }
    $muni = if ($enCasa) { 'Las Palmas de Gran Canaria' } else { 'Fuera de la isla' }
    ConvertTo-Evento (New-Ev "Baloncesto: $($equipos[0]) - $($equipos[1])" $inicio $inicio $sede $fuente.web 'deporte' '') (Add-Municipio $muni) $fuente.web
  }
}

# UD Las Palmas: datos incrustados en la pagina de partidos.
function Get-EventosUdlp($fuente) {
  $html = Get-Texto $fuente.web
  $json = [regex]::Match($html, '(?s)<script id="__NEXT_DATA__"[^>]*>(.*?)</script>').Groups[1].Value | ConvertFrom-Json
  $pila = New-Object System.Collections.Stack
  $pila.Push($json)
  $vistos = @{}
  while ($pila.Count) {
    $o = $pila.Pop()
    if ($o -is [array]) { foreach ($x in $o) { if ($x) { $pila.Push($x) } }; continue }
    if ($o -isnot [pscustomobject]) { continue }
    if (-not ($o.PSObject.Properties['homeTeam'] -and $o.PSObject.Properties['awayTeam'])) {
      foreach ($p in $o.PSObject.Properties) { if ($p.Value) { $pila.Push($p.Value) } }
      continue
    }
    # Sin hora confirmada no se publica.
    if ($vistos[$o.id] -or -not $o.time -or [string]$o.date -notmatch '^\d{4}-\d\d-\d\d') { continue }
    $vistos[$o.id] = $true
    $dia = $Matches[0]
    if ([string]$o.time -match 'T\d\d:\d\d.*Z$') {
      $zona = [TimeZoneInfo]::FindSystemTimeZoneById('GMT Standard Time')
      $inicio = [TimeZoneInfo]::ConvertTimeFromUtc(([datetime]$o.time).ToUniversalTime(), $zona).ToString("yyyy-MM-dd'T'HH:mm")
    } elseif ([string]$o.time -match '(\d{1,2}):(\d{2})') { $inicio = "${dia}T$($Matches[1]):$($Matches[2])" }
    else { continue }
    $enCasa = $o.homeTeam.shortName -match 'Las Palmas'
    $sede = if ($enCasa) { 'Estadio Gran Canaria' } else { "Partido fuera (en casa de $($o.homeTeam.shortName))" }
    $muni = if ($enCasa) { 'Las Palmas de Gran Canaria' } else { 'Fuera de la isla' }
    $url = "$(([uri]$fuente.web).GetLeftPart('Authority'))/partidos/$($o.slug)"
    ConvertTo-Evento (New-Ev "Futbol: $($o.homeTeam.shortName) - $($o.awayTeam.shortName)" $inicio $inicio $sede $url 'deporte' '') (Add-Municipio $muni) $url
  }
}

# Conciertos, incluidas salas pequenas: se lee la ficha de cada concierto de la provincia
# que figura en el mapa del sitio. Hacen falta fecha, hora y sala, y que no este cancelado.
function Get-EventosConciertos($fuente) {
  $municipios = @{}
  foreach ($m in (Get-Content "$PSScriptRoot\fuentes.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })) { $municipios[$m.municipio] = $true }
  $mapa = Get-Texto 'https://conciertos.club/sitemap-conciertos.xml'
  $urls = @([regex]::Matches($mapa, '<loc>(https://conciertos\.club/las-palmas/conciertos/\d[^<]+)</loc>') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
  if (-not $urls) { throw 'el mapa del sitio no tiene conciertos' }
  foreach ($url in $urls) {
    try { $ev = Get-Ficha $url { param($html) Select-DatosEvento (@(Get-EventoJsonLd $html)[0]) } } catch { continue }
    if (-not $ev) { continue }
    $pueblo = ([string]$ev.location.address.addressLocality).Trim()
    $sala = ConvertTo-Limpio $ev.location.name
    if (-not $municipios[$pueblo]) { continue }
    if (-not $sala -or $sala -match '(?i)por confirmar' -or [string]$ev.startDate -notmatch 'T\d\d:\d\d') { continue }
    # El nombre viene como "Artista en Sala (Ciudad, Provincia)".
    $titulo = ([string]$ev.name) -replace ' en [^()]+\([^()]*\)\s*$', ''
    $precio = [string]$ev.offers.price
    if ($precio -match '^\d' -and [double]($precio -replace ',', '.') -gt 0) { $precio = "Desde $precio $([char]0x20AC)" } else { $precio = '' }
    ConvertTo-Evento (New-Ev $titulo $ev.startDate $ev.startDate $sala $url 'musica' $precio $ev.eventStatus) (Add-Municipio $pueblo) $url
  }
}
# Estrenos de cine en Espana, semana actual y las cinco siguientes.
function Get-EventosCine($fuente) {
  $viernes = (Get-Date).Date
  while ($viernes.DayOfWeek -ne 'Friday') { $viernes = $viernes.AddDays(-1) }
  foreach ($semana in 0..5) {
    $url = "$($fuente.web)es/week-$($viernes.AddDays(7 * $semana).ToString('yyyy-MM-dd'))/"
    $html = Get-Texto $url
    foreach ($c in ($html -split 'class="card entity-card' | Select-Object -Skip 1)) {
      $t = [regex]::Match($c, '<a class="meta-title-link" href="([^"]+)">(.*?)</a>')
      $f = [regex]::Match($c, "<span class=`"date`">(\d{1,2}) de ($($MesesL -join '|')) de (\d{4})</span>")
      if (-not $t.Success -or -not $f.Success) { continue }
      $dia = '{0}-{1:D2}-{2:D2}' -f $f.Groups[3].Value, ([array]::IndexOf($MesesL, $f.Groups[2].Value) + 1), [int]$f.Groups[1].Value
      $enlace = 'https://www.sensacine.com' + $t.Groups[1].Value
      ConvertTo-Evento (New-Ev "Estreno: $(ConvertTo-Limpio $t.Groups[2].Value)" $dia $dia 'En cines' $enlace 'cultura' '') (Add-Municipio 'Varios municipios') $enlace
    }
  }
}

# Quita el mismo evento publicado por dos fuentes (gana la primera de la lista).
function Remove-Duplicados($eventos) {
  $vistos = @{}
  foreach ($e in $eventos) {
    $palabras = @(($e.titulo.ToLower().Normalize('FormD') -replace '\p{Mn}', '') -split '[^a-z0-9]+' | Where-Object { $_.Length -gt 3 -and $_ -notin 'concierto','teatro','estreno','gran','canaria','palmas','festival' })
    $clave = "$($e.fecha)|$($e.municipio)"
    $repetido = $false
    foreach ($otro in $vistos[$clave]) {
      if ($otro.titulo -eq $e.titulo -and $otro.hora -eq $e.hora) { $repetido = $true; break }
      if ($e.hora -and $otro.hora -and $e.hora -ne $otro.hora) { continue }
      $comunes = @($palabras | Where-Object { $otro.palabras -contains $_ }).Count
      $menor = [Math]::Min($palabras.Count, $otro.palabras.Count)
      if ($menor -gt 0 -and $comunes -ge [Math]::Min(2, $menor)) { $repetido = $true; break }
    }
    if ($repetido) { continue }
    if (-not $vistos[$clave]) { $vistos[$clave] = @() }
    $vistos[$clave] += [pscustomobject]@{ titulo = $e.titulo; hora = $e.hora; palabras = $palabras }
    $e
  }
}
