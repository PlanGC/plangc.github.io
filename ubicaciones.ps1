# Situa cada evento en el mapa. Por orden de fiabilidad:
#   1. coordenadas publicadas en la pagina del evento
#   2. direccion publicada en la pagina del evento
#   3. nombre del local, buscado en OpenStreetMap
# Si nada sirve, el evento queda sin lat/lng y el mapa lo pone en el centro del municipio.
# El resultado de cada lugar se guarda en ubicaciones.json para no repetir la busqueda.

# Devuelve el punto si cae en Gran Canaria; si no, nada.
function New-Punto($lat, $lng, $origen) {
  $a = [double]$lat; $o = [double]$lng
  if ($a -lt 27.72 -or $a -gt 28.20 -or $o -lt -15.85 -or $o -gt -15.33) { return }
  [pscustomobject]@{ lat = [Math]::Round($a, 6); lng = [Math]::Round($o, 6); origen = $origen }
}

# Busca un texto en OpenStreetMap y solo acepta un resultado dentro del municipio.
function Find-Punto($texto, $municipio, $origen) {
  $varios = $municipio -like 'Varios*'
  $consulta = if ($varios) { "$texto, Gran Canaria" } else { "$texto, $municipio" }
  $url = 'https://nominatim.openstreetmap.org/search?format=jsonv2&limit=5&countrycodes=es&viewbox=-15.85,28.20,-15.33,27.72&bounded=1&q=' + [uri]::EscapeDataString($consulta)
  Start-Sleep -Milliseconds 1200   # condiciones de uso: como mucho una consulta por segundo
  $respuesta = Get-Texto $url | ConvertFrom-Json
  foreach ($r in @($respuesta | ForEach-Object { $_ })) {
    # Un municipio o una provincia enteros no son una ubicacion.
    if ($r.addresstype -in 'city', 'town', 'municipality', 'province', 'state', 'county', 'island', 'archipelago') { continue }
    if (-not $varios -and ([string]$r.display_name).IndexOf(", $municipio", [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
    $p = New-Punto $r.lat $r.lon $origen
    if ($p) { return $p }
  }
}

# Coordenadas o direccion que publique la propia pagina del evento.
function Find-EnPagina($html, $municipio) {
  $m = [regex]::Match($html, 'maps\.google\.com/maps\?q=(2[78]\.\d+),(-15\.\d+)')
  if (-not $m.Success) { $m = [regex]::Match($html, 'data-latlng="(2[78]\.\d+),\s*(-15\.\d+)"') }
  if ($m.Success) { $p = New-Punto $m.Groups[1].Value $m.Groups[2].Value 'coordenadas'; if ($p) { return $p } }
  # Algunas webs escriben los decimales con coma: "28,145,-15,655"
  $m = [regex]::Match($html, 'data-latlng="(2[78]),(\d+),\s*(-15),(\d+)"')
  if ($m.Success) {
    $g = $m.Groups
    $p = New-Punto "$($g[1].Value).$($g[2].Value)" "$($g[3].Value).$($g[4].Value)" 'coordenadas'
    if ($p) { return $p }
  }
  $m = [regex]::Match($html, '"streetAddress"\s*:\s*"((?:[^"\\]|\\.)+)"')
  if ($m.Success) {
    $calle = [Net.WebUtility]::HtmlDecode([regex]::Unescape($m.Groups[1].Value))
    $calle = $calle -replace '\b\d{5}\b', '' -replace '(?i)\bs/n\b', '' -replace '(?i)\bC/\s*', 'Calle ' -replace '\s+', ' '
    $calle = $calle.Trim(' ', ',', '.')
    if ($calle) { return Find-Punto $calle $municipio 'direccion' }
  }
}

# El nombre del local, tal cual y simplificado.
function Find-PorNombre($lugar, $municipio) {
  $limpio = ($lugar -replace '\([^)]*\)', '' -replace '"[^"]*"', '' -replace ',\s*\d{5}.*$', '').Trim(' ', ',')
  $variantes = @($limpio, ($limpio -replace '(?i)^Casa Consistorial', 'Ayuntamiento'), ($limpio -split ' - |, ')[0])
  foreach ($v in @($variantes | Where-Object { $_ } | Select-Object -Unique)) {
    $p = Find-Punto $v $municipio 'nombre'
    if ($p) { return $p }
  }
}

function Add-Ubicaciones($eventos) {
  $archivo = "$PSScriptRoot\ubicaciones.json"
  $guardadas = @{}
  if (Test-Path $archivo) {
    $leidas = Get-Content $archivo -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($prop in $leidas.PSObject.Properties) { $guardadas[$prop.Name] = $prop.Value }
  }
  $caduca = (Get-Date).AddDays(-30).ToString('yyyy-MM-dd')
  # Textos que no sirven para situar nada.
  $genericos = '(?i)^(en cines|partido fuera.*|varios.*|.*diferentes.*|locales sociales.*|desde .* hasta .*)$'
  $con = 0
  foreach ($e in $eventos) {
    if ($e.municipio -eq 'Fuera de la isla' -or $e.lugar -eq 'En cines') { continue }
    $lugar = [string]$e.lugar
    if ($lugar -match $genericos -or $lugar -eq $e.municipio) { $lugar = '' }
    # Sin nombre de local, cada evento se mira por separado (su pagina puede traer la direccion).
    $clave = if ($lugar) { "$lugar|$($e.municipio)" } else { "$($e.enlace)|$($e.titulo)" }
    $punto = $guardadas[$clave]
    if (-not $punto -or ($null -eq $punto.lat -and $punto.visto -lt $caduca)) {
      try {
        $punto = $null
        # Una agenda o un calendario comun no es la pagina de un evento concreto.
        $compartida = $e.enlace -match '(?i)/partidos/?$|calendario|/agenda/?$' -or $e.enlace -eq $e.fuente
        if ($e.enlace -and -not $compartida) {
          try { $punto = Find-EnPagina (Get-Texto $e.enlace) $e.municipio } catch {}
        }
        if (-not $punto -and $lugar) { $punto = Find-PorNombre $lugar $e.municipio }
        if (-not $punto) { $punto = [pscustomobject]@{ lat = $null; lng = $null; visto = (Get-Date).ToString('yyyy-MM-dd') } }
        $guardadas[$clave] = $punto
      } catch { continue }   # sin conexion: se vuelve a intentar otro dia
    }
    if ($null -ne $punto.lat) {
      $e | Add-Member -NotePropertyName lat -NotePropertyValue $punto.lat -Force
      $e | Add-Member -NotePropertyName lng -NotePropertyValue $punto.lng -Force
      $con++
    }
  }
  $orden = [ordered]@{}
  foreach ($k in @($guardadas.Keys | Sort-Object)) { $orden[$k] = $guardadas[$k] }
  [IO.File]::WriteAllText($archivo, (ConvertTo-Json $orden -Depth 3), (New-Object Text.UTF8Encoding $false))
  Write-Host "Ubicaciones: $con de $(@($eventos).Count) eventos situados en su sitio"
  $eventos
}
