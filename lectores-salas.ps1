# Lectores del Teatro Cuyas, Telde Cultura, Buenos Aires Jazz Cafe y entrees.es.
# Sin tildes a proposito (PowerShell 5.1).

# Anio que le toca a un dia y mes publicados sin anio.
function Get-FechaSinAnio($dia, $mes) {
  $hoyD = (Get-Date).Date
  $f = New-Object DateTime ($hoyD.Year), $mes, $dia
  if ($f -lt $hoyD.AddDays(-60)) { $f = $f.AddYears(1) }
  $f.ToString('yyyy-MM-dd')
}

# Teatro Cuyas: el listado trae cada funcion con dia y hora. Una entrada por funcion.
# La web corta la conexion con el identificador habitual; admite "PlanGC/1.0".
function Get-EventosCuyas($fuente) {
  $html = Get-Texto $fuente.web 'PlanGC/1.0'
  $tarjetas = $html -split 'e-loop-item-\d+ post-\d+' | Select-Object -Skip 1
  foreach ($t in $tarjetas) {
    $m = [regex]::Match($t, '(?s)<h3[^>]*>\s*<a href="([^"]+)"[^>]*>(.*?)</a>')
    if (-not $m.Success) { continue }
    $enlace = $m.Groups[1].Value
    $titulo = ConvertTo-Limpio $m.Groups[2].Value
    $genero = [regex]::Match($t, 'genero-([\w-]+)').Groups[1].Value
    $tipo = switch ($genero) { 'musica' { 'musica' } 'talleres' { 'talleres' } default { 'teatro' } }
    foreach ($f in [regex]::Matches($t, '(?s)<li class="cuyas-funcion--(\w+)">\s*<span>\D*(\d{1,2})/(\d{1,2})</span>\s*<span>(\d{1,2}:\d\d)')) {
      if ($f.Groups[1].Value -match 'cancel|suspend|aplaz') { continue }
      $dia = Get-FechaSinAnio ([int]$f.Groups[2].Value) ([int]$f.Groups[3].Value)
      $inicio = "${dia}T$($f.Groups[4].Value.PadLeft(5, '0'))"
      ConvertTo-Evento (New-Ev $titulo $inicio $inicio $fuente.lugar $enlace $tipo '') $fuente $enlace
    }
  }
}

# Telde Cultura (plugin Events Manager): la fecha figura en cada ficha.
function Get-EventosTelde($fuente) {
  $lista = Get-Texto "$($fuente.web)/wp-json/wp/v2/event?per_page=60&_fields=link,title" | ConvertFrom-Json
  foreach ($item in @($lista | ForEach-Object { $_ })) {
    try {
      $ficha = Get-Ficha $item.link {
        param($html)
        $cuando = [regex]::Match($html, '(?s)class="em-event-when">(.*?)</section>').Groups[1].Value
        $donde = [regex]::Match($html, '(?s)class="em-event-where">(.*?)</section>').Groups[1].Value
        [pscustomobject]@{
          fechas = @([regex]::Matches($cuando, '(\d\d)\.(\d\d)\.(\d{4})') | ForEach-Object { "$($_.Groups[3].Value)-$($_.Groups[2].Value)-$($_.Groups[1].Value)" })
          hora = [regex]::Match($cuando, 'em-icon-clock em-icon"></span>\s*(\d{1,2}:\d\d)').Groups[1].Value
          lugar = ConvertTo-Limpio ([regex]::Match($donde, '(?s)<a[^>]*>(.*?)</a>').Groups[1].Value)
          categoria = ConvertTo-Limpio ([regex]::Match($html, '(?s)class="[^"]*em-event-categories"[^>]*>(.*?)</div>').Groups[1].Value)
        }
      }
    } catch { continue }
    $fechas = @($ficha.fechas)
    $titulo = ConvertTo-Limpio $item.title.rendered
    if (-not $fechas -or $titulo -match '(?i)aplazad|cancelad|suspendid') { continue }
    $hora = $ficha.hora
    $inicio = $fechas[0]
    if ($hora -and $hora -ne '00:00') { $inicio = "${inicio}T$($hora.PadLeft(5, '0'))" }
    $lugar = $ficha.lugar
    # Si el titulo no basta para clasificarlo, se usa la categoria que pone Telde.
    $tipo = Get-Tipo $titulo
    if ($tipo -eq 'otros') {
      $categoria = $ficha.categoria
      $tipo = Get-Tipo $categoria
    }
    ConvertTo-Evento (New-Ev $titulo $inicio $fechas[-1] $lugar $item.link $tipo '') $fuente $item.link
  }
}

# Buenos Aires Jazz Cafe: listado paginado; cada ficha indica "Fecha" y "Hora".
function Get-EventosJazzCafe($fuente) {
  $vistos = @{}
  foreach ($pagina in 1..5) {
    $url = if ($pagina -eq 1) { "$($fuente.web)/" } else { "$($fuente.web)/page/$pagina/" }
    try { $lista = Get-Texto $url } catch { if ($pagina -eq 1) { throw }; break }
    $futuros = 0
    foreach ($m in [regex]::Matches($lista, 'href="(https://www\.buenosairesjazzcafe\.com/eventos/(?!page/)[^"?#/]+/)"')) {
      $enlace = $m.Groups[1].Value
      if ($vistos[$enlace]) { continue }
      $vistos[$enlace] = $true
      try {
        $ficha = Get-Ficha $enlace {
          param($html)
          $texto = ConvertTo-Limpio ($html -replace '(?s)<(script|style)[^>]*>.*?</\1>', ' ')
          $f = [regex]::Match($texto, 'Fecha:\s*(\d\d)/(\d\d)/(\d{4})\s*Hora:\s*(\d{1,2}:\d\d)')
          if (-not $f.Success) { return $null }
          [pscustomobject]@{
            inicio = '{0}-{1}-{2}T{3}' -f $f.Groups[3].Value, $f.Groups[2].Value, $f.Groups[1].Value, $f.Groups[4].Value.PadLeft(5, '0')
            titulo = ConvertTo-Limpio ([regex]::Match($html, '(?s)<title>(.*?)</title>').Groups[1].Value)
            precio = [regex]::Match($texto, 'Entradas? Anticipadas?:\s*(\d+(,\d+)?)').Groups[1].Value
          }
        }
      } catch { continue }
      if (-not $ficha) { continue }
      $inicio = $ficha.inicio
      if ($inicio.Substring(0, 10) -lt (Get-Date).ToString('yyyy-MM-dd')) { continue }
      $futuros++
      $titulo = $ficha.titulo
      $titulo = $titulo -replace '\s+[\p{Pd}|]\s+Buenos Aires Jazz Caf.*$', ''
      # Los menus del local no son actividades.
      if ($titulo -match '(?i)^men. ') { continue }
      $precio = $ficha.precio
      if ($precio) { $precio = "$precio $([char]0x20AC)" }
      $tipo = if ($titulo -match '(?i)stand.?up|comedia|mon.logo|humor') { 'teatro' } else { 'musica' }
      ConvertTo-Evento (New-Ev $titulo $inicio $inicio $fuente.lugar $enlace $tipo $precio) $fuente $enlace
    }
    if (-not $futuros) { break }
  }
}

# entrees.es (venta de entradas) para las salas sin agenda legible. Solo las salas de salas.json.
# La fecha es la de "endDate". La hora que publica es la del cierre de venta, asi que no se usa.
# Se pone al final de fuentes.json: ante un repetido manda la fuente oficial.
function Get-EventosEntrees($fuente) {
  $salas = @(Get-Content "$PSScriptRoot\salas.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
  $urls = @()
  foreach ($n in 1..15) {
    try { $mapa = Get-Texto "https://entrees.es/sitemap-eventos.php?page=$n" } catch { if ($n -eq 1) { throw }; break }
    $todas = [regex]::Matches($mapa, '<loc>([^<]+)</loc>')
    if (-not $todas.Count) { break }
    $urls += @($todas | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match '/evento/.*gran-canaria' })
  }
  if (-not $urls) { throw 'el mapa del sitio no tiene eventos de Gran Canaria' }
  $hoyT = (Get-Date).ToString('yyyy-MM-dd')
  foreach ($url in @($urls | Select-Object -Unique)) {
    try { $ev = Get-Ficha $url { param($html) Select-DatosEvento (@(Get-EventoJsonLd $html)[0]) } } catch { continue }
    if (-not $ev -or $ev.eventStatus -match 'Cancelled|Postponed') { continue }
    $dia = ([string]$ev.endDate) -replace 'T.*$', ''
    # Fechas muy lejanas: entradas sin dia (visitas, bonos).
    if ($dia -lt $hoyT -or $dia -gt (Get-Date).AddMonths(14).ToString('yyyy-MM-dd')) { continue }
    $recinto = ConvertTo-Plano (ConvertTo-Limpio $ev.location.name)
    $sala = $salas | Where-Object { $recinto -match $_.patron } | Select-Object -First 1
    if (-not $sala) { continue }
    $titulo = (ConvertTo-Limpio $ev.name) -replace '(?i)\s*(\|.*|[-\s]+en (gran canaria|las palmas)\b.*)$', ''
    # Se quita la ciudad o la fecha que la web anade detras del titulo.
    $titulo = $titulo -replace '(?i)\s*\((maspalomas|teror|ingenio|arucas|telde)\)$', '' -replace '(?i)\s+-\s+(maspalomas|teror|ingenio|arucas|telde|las palmas\b.*)$', ''
    if ($titulo -match '(?i)carrozas|reserva|bono|parking') { continue }
    $tipo = Get-Tipo $titulo
    if ($tipo -notin 'musica', 'teatro', 'cultura', 'talleres') { $tipo = $sala.tipo }
    ConvertTo-Evento (New-Ev $titulo $dia $dia $sala.nombre $url $tipo '') (Add-Municipio $sala.municipio) $url
  }
}