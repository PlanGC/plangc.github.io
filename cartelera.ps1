# Cartelera de los cines de la isla (lista en cines.json): genera cartelera.js.
# Sin tildes a proposito (Windows PowerShell 5.1). Necesita cache.ps1 y titulos.ps1.
# Publicine da varios dias de los Yelmo y OCine; Artesiete publica sus sesiones en su propia web.

$DiasCartelera = 7

function Get-ClavePelicula($titulo) {
  $t = $titulo.ToLower().Normalize('FormD') -replace '\p{Mn}', ''
  (($t -replace '\([^)]*\)', ' ' -replace '\b(vose|vo|3d|atmos)\b', ' ' -replace '[^a-z0-9]+', ' ')).Trim()
}

# compra: pagina de venta de esa sesion. ficha: pagina de la pelicula, de donde sale la sinopsis.
function New-Sesion($titulo, $fecha, $hora, $version, $genero, $duracion, $compra, $ficha, $sinopsis, $imagen) {
  [pscustomobject]@{ titulo = $titulo; fecha = $fecha; hora = $hora; version = $version; genero = $genero; duracion = $duracion; compra = $compra; ficha = $ficha; sinopsis = $sinopsis; imagen = $imagen }
}

# Publicine guarda el enlace de venta del cine codificado al final de "data-href".
function ConvertFrom-EnlaceVenta($codigo) {
  if (-not $codigo) { return '' }
  try {
    $u = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($codigo + ('=' * ((4 - $codigo.Length % 4) % 4))))
    if ($u -match '^https://[^\s"<>]+$') { $u } else { '' }
  } catch { '' }
}

function Get-Sinopsis($url) {
  try {
    $f = Get-Ficha $url {
      param($html)
      $texto = [Net.WebUtility]::HtmlDecode(($html -replace '(?s)<(script|style)[^>]*>.*?</\1>', ' ' -replace '<[^>]+>', '|' -replace '(\|\s*)+', '|'))
      [pscustomobject]@{ sinopsis = [regex]::Match($texto, 'SINOPSIS\|([^|]{20,})\|').Groups[1].Value.Trim() }
    } -codificacion ([Text.Encoding]::GetEncoding(1252))
    $f.sinopsis
  } catch { '' }
}

# Solo se muestra lo que cambia la forma de ver la pelicula.
function Get-Version($texto) {
  $v = @()
  if ($texto -match '(?i)\bVOSE\b') { $v += 'VOSE' } elseif ($texto -match '(?i)\bVO\b') { $v += 'VO' }
  if ($texto -match '(?i)\b3D\b') { $v += '3D' }
  if ($texto -match '(?i)screenx') { $v += 'ScreenX' }
  if ($texto -match '(?i)atmos') { $v += 'Atmos' }
  $v -join ' '
}

function Get-SesionesPublicine($cine) {
  $html = Get-Texto $cine.url -codificacion ([Text.Encoding]::GetEncoding(1252))
  $ayer = (Get-Date).Date.AddDays(-1)
  foreach ($bloque in ($html -split "class='cartellera'" | Select-Object -Skip 1)) {
    $titulo = [Net.WebUtility]::HtmlDecode([regex]::Match($bloque, '<a title="([^"]+)"').Groups[1].Value)
    if (-not $titulo) { continue }
    $texto = [Net.WebUtility]::HtmlDecode(($bloque -replace '<[^>]+>', '|' -replace '(\|\s*)+', '|'))
    $genero = [regex]::Match($texto, "G.NERO\|([^|]+)\|").Groups[1].Value.Trim()
    $duracion = [regex]::Match($texto, '\|(\d+) min').Groups[1].Value
    $pagina = [regex]::Match($bloque, "href='(/pelicula/\d+/[a-z0-9-]+)'").Groups[1].Value
    if ($pagina) { $pagina = "https://www.publicine.net$pagina" }
    $imagen = [regex]::Match($bloque, "data-src='(/img/pel/[^']+)'").Groups[1].Value
    if ($imagen) { $imagen = "https://www.publicine.net$imagen" }
    foreach ($dia in ($bloque -split "class='box_dia'" | Select-Object -Skip 1)) {
      $f = [regex]::Match($dia, '(\d\d)/(\d\d)')
      if (-not $f.Success) { continue }
      $fecha = Get-Date -Year $ayer.Year -Month ([int]$f.Groups[2].Value) -Day ([int]$f.Groups[1].Value)
      if ($fecha.Date -lt $ayer) { $fecha = $fecha.AddYears(1) }
      foreach ($h in [regex]::Matches($dia, "(?s)(?:data-href='/venda/\d+/\d+/([A-Za-z0-9+/=]+)'[^>]*>\s*<div )?class='horari_pelicula'>\s*(\d\d)\.(\d\d)\s*(?:<div class='versio_pelicula'>([^<]*)</div>)?")) {
        New-Sesion $titulo $fecha.ToString('yyyy-MM-dd') "$($h.Groups[2].Value):$($h.Groups[3].Value)" (Get-Version $h.Groups[4].Value) $genero $duracion (ConvertFrom-EnlaceVenta $h.Groups[1].Value) $pagina '' $imagen
      }
    }
  }
}

function Get-SesionesArtesiete($cine) {
  $html = Get-Texto $cine.url
  $json = [regex]::Match($html, "(?s):fullsessionsinfo='(.*?)'").Groups[1].Value
  if (-not $json) { throw 'la web no trae las sesiones' }
  $lista = [Net.WebUtility]::HtmlDecode($json) | ConvertFrom-Json | ForEach-Object { $_ }
  # La direccion de cada sesion se forma igual que en su web.
  $sala = [Net.WebUtility]::HtmlDecode([regex]::Match($html, "(?s):theaters='(.*?)'").Groups[1].Value) | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.ID_Centro -eq 1 } | Select-Object -First 1
  $base = if ($sala.redireccionar -eq 1 -and $sala.urlredir -match '^https://') { ([string]$sala.urlredir).TrimEnd('/') } else { '' }
  $carteles = [Net.WebUtility]::HtmlDecode([regex]::Match($html, 'postersurl=["'']([^"'']+)').Groups[1].Value).Trim('"').Replace('\/', '/')
  foreach ($s in $lista) {
    if ([string]$s.HoraCine -notmatch '^(\d{4}-\d\d-\d\d) (\d\d:\d\d)') { continue }
    $dia = $Matches[1]; $hora = $Matches[2]
    $compra = ''
    if ($base -and $s.ID_Pase) {
      $compra = "$base/Session/$($sala.ID_Centro)/$([uri]::EscapeDataString($sala.Nombre))/$($s.ID_Espectaculo)/$([uri]::EscapeDataString(($s.NombreEspectaculo -replace '[?\u00BF]', '')))/$($s.ID_Pase)"
    }
    $imagen = ''
    if ($carteles -and $s.Cartel) { $imagen = (New-Object Uri ([uri]$cine.url), "$carteles$([uri]::EscapeDataString($s.Cartel))").AbsoluteUri -replace '^http://', 'https://' }
    New-Sesion (($s.NombreEspectaculo -replace '\s+', ' ').Trim()) $dia $hora (Get-Version "$($s.NombreEspectaculo) $($s.NombreFormato)") ([string]$s.NombreGenero) ([string]$s.Duracion) $compra '' (([string]$s.Sinopsis -replace '\s+', ' ').Trim()) $imagen
  }
}

# Titulos bien escritos (eCartelera), para las peliculas que solo se ven en un cine que escribe en mayusculas.
function Get-TitulosBuenos($url) {
  try {
    $html = Get-Texto $url
    foreach ($m in [regex]::Matches($html, '<p class="tit"><a[^>]*>([^<]+)</a>')) { [Net.WebUtility]::HtmlDecode($m.Groups[1].Value) }
  } catch { }
}

function Update-Cartelera {
  $archivo = "$PSScriptRoot\cartelera.js"
  $cines = @(Get-Content "$PSScriptRoot\cines.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
  $anterior = $null
  if (Test-Path $archivo) {
    $anterior = ((Get-Content $archivo -Raw -Encoding UTF8) -replace '(?s)^.*?const CARTELERA = ', '' -replace ';\s*$', '') | ConvertFrom-Json
  }
  $desde = (Get-Date).ToString('yyyy-MM-dd')
  $hasta = (Get-Date).AddDays($DiasCartelera - 1).ToString('yyyy-MM-dd')

  $todas = @(); $buenos = @{}
  $script:LimiteFuente = $script:LimiteTotal
  foreach ($cine in $cines) {
    $script:Incompleta = $false; $script:FallosWeb = @{}
    $sesiones = @()
    try {
      $sesiones = if ($cine.lector -eq 'artesiete') { @(Get-SesionesArtesiete $cine) } else { @(Get-SesionesPublicine $cine) }
      $sesiones = @($sesiones | Where-Object { $_.fecha -ge $desde -and $_.fecha -le $hasta })
      if (-not $sesiones) { throw 'la web no devolvio sesiones' }
      Write-Output "Cine $($cine.nombre): $($sesiones.Count) sesiones"
      if ($cine.titulos) { foreach ($t in @(Get-TitulosBuenos $cine.titulos)) { $buenos[(Get-ClavePelicula $t)] = $t } }
    } catch {
      # Se conservan las sesiones anteriores de ese cine que aun no han pasado.
      $sesiones = @(foreach ($p in @($anterior.peliculas)) {
        foreach ($s in @($p.sesiones)) {
          if ($s.c -eq $cine.id -and $s.f -ge $desde) { New-Sesion $p.titulo $s.f $s.h $s.v $p.genero $p.duracion $s.u '' $p.sinopsis $p.imagen }
        }
      })
      Write-Output "Cine $($cine.nombre): NO SE PUDO LEER, se conservan $($sesiones.Count) sesiones - $($_.Exception.Message)"
    }
    foreach ($s in $sesiones) { $s | Add-Member -NotePropertyName cine -NotePropertyValue $cine.id -Force; $s | Add-Member -NotePropertyName origen -NotePropertyValue $cine.lector -Force }
    $todas += $sesiones
  }
  if (-not $todas) { Write-Output 'Cartelera vacia: cartelera.js no se modifica.'; return }

  $peliculas = foreach ($g in ($todas | Group-Object { Get-ClavePelicula $_.titulo })) {
    # Titulo: el de Publicine; si no, el de eCartelera; si no, el del cine con el estilo de la app.
    $de = @($g.Group | Where-Object { $_.origen -eq 'publicine' })
    $titulo = if ($de) { $de[0].titulo } elseif ($buenos[$g.Name]) { $buenos[$g.Name] } else { Format-Titulo $g.Group[0].titulo }
    $titulo = ($titulo -replace '\s*\([^)]*\)\s*$', '').Trim()
    # Publicine escribe "Jumanji. Mundo abierto" donde va "Jumanji: Mundo abierto".
    $titulo = ([regex]'(?<=\p{L}{3}|\d)\. ').Replace($titulo, ': ', 1)
    $ficha = @($de + $g.Group)[0]
    if ($ficha.genero -eq 'Animacion') { $ficha.genero = 'Animaci' + [char]0xF3 + 'n' }
    $vistas = @{}
    $lista = foreach ($s in ($g.Group | Sort-Object fecha, hora, cine)) {
      $k = "$($s.cine)|$($s.fecha)|$($s.hora)|$($s.version)"
      if (-not $vistas[$k]) { $vistas[$k] = $true; [pscustomobject]@{ c = $s.cine; f = $s.fecha; h = $s.hora; v = $s.version; u = $s.compra } }
    }
    $url = @($g.Group | Where-Object { $_.ficha })[0].ficha
    $sinopsis = if ($url) { Get-Sinopsis $url } else { '' }
    if (-not $sinopsis) { $sinopsis = @($g.Group | Where-Object { $_.sinopsis })[0].sinopsis }
    [pscustomobject]@{ titulo = $titulo; genero = $ficha.genero; duracion = $ficha.duracion; sinopsis = [string]$sinopsis; imagen = [string]@($de + $g.Group | Where-Object { $_.imagen })[0].imagen; sesiones = @($lista) }
  }
  $datos = [pscustomobject]@{
    leido = $desde
    cines = @($cines | ForEach-Object { [pscustomobject]@{ id = $_.id; nombre = $_.nombre; municipio = $_.municipio; direccion = $_.direccion; lat = $_.lat; lng = $_.lng; alias = $_.alias; web = $_.web } })
    peliculas = @($peliculas | Sort-Object titulo)
  }
  $js = "// Generado por cartelera.ps1. No editar a mano.`nconst CARTELERA = " + (ConvertTo-Json $datos -Depth 6 -Compress) + ";`n"
  [IO.File]::WriteAllText($archivo, $js, (New-Object Text.UTF8Encoding $false))
  Write-Output "Cartelera: $(@($peliculas).Count) peliculas guardadas en cartelera.js"
}
