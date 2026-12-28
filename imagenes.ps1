# Imagen de cada evento (la que publica su propia web) y enlaces que sustituyen a los que fallan.
# Sin tildes a proposito (Windows PowerShell 5.1). Necesita cache.ps1 y horarios.ps1.

# De un <img>, la version mas ligera que aun se ve bien en una tarjeta (600 px o mas).
function Get-MejorTamano($img) {
  $origen = [regex]::Match($img, '\ssrc=["'']([^"'']+)').Groups[1].Value
  $mejor = $null
  foreach ($m in [regex]::Matches($img, '(https?://[^\s,"'']+)\s+(\d+)w')) {
    $ancho = [int]$m.Groups[2].Value
    if ($ancho -ge 600 -and (-not $mejor -or $ancho -lt $mejor.ancho)) { $mejor = @{ ancho = $ancho; url = $m.Groups[1].Value } }
  }
  if ($mejor) { $mejor.url } else { $origen }
}

function Find-Imagen($html, $pagina) {
  $web = ([uri]$pagina).Host
  $url = ''
  if ($web -match 'auditorioalfredokraus|teatroperezgaldos') {
    $url = [regex]::Match($html, 'https://api\.auditorioteatrolaspalmasgc\.es/storage/\d+/[^\s"&]+').Value
  } elseif ($web -match 'entrees\.es') {
    # La imagen de "og:image" no existe en su servidor; la de los datos del evento, si.
    $url = [regex]::Match($html, '"image"\s*:\s*\[?\s*"([^"]+)"').Groups[1].Value
  } else {
    foreach ($m in [regex]::Matches($html, '(?i)<meta\b[^>]*["''](?:og:image|twitter:image)["''][^>]*>')) {
      $url = [regex]::Match($m.Value, '(?i)\scontent=(["''])(.*?)\1').Groups[2].Value
      if ($url) { break }
    }
    if (-not $url) { $url = [regex]::Match($html, '"image"\s*:\s*\[?\s*"([^"]+)"').Groups[1].Value }
    if (-not $url) {
      foreach ($m in [regex]::Matches($html, '(?i)<img\b[^>]*/wp-content/uploads/[^>]*>')) {
        if ($m.Value -match '(?i)logo|unnamed|icon|-uai-|\.svg') { continue }
        $url = Get-MejorTamano $m.Value
        break
      }
    }
  }
  $url = [Net.WebUtility]::HtmlDecode($url).Replace('\/', '/').Trim()
  if (-not $url) { return '' }
  try { $url = (New-Object Uri ([uri]$pagina), $url).AbsoluteUri } catch { return '' }
  # WordPress: si la pagina ofrece una copia mas pequena de la misma imagen, se usa esa.
  if ($url -match '^(.+/wp-content/uploads/.+?)(?:-scaled)?(\.\w+)$') {
    $copias = [regex]::Matches($html.Replace('\/', '/'), [regex]::Escape($Matches[1]) + '-(\d+)x\d+' + [regex]::Escape($Matches[2]))
    $copia = $copias | Where-Object { [int]$_.Groups[1].Value -ge 600 } | Sort-Object { [int]$_.Groups[1].Value } | Select-Object -First 1
    if ($copia) { $url = $copia.Value }
  }
  # SensaCine: el cartel en tamano de tarjeta.
  $url = $url -replace '(acsta\.net)/img/', '$1/c_310_420/img/' -replace '^http://', 'https://'
  if ($url -notmatch '^https://' -or $url -match '(?i)logo|\.svg') { return '' }
  $url
}

# $previas: imagen ya conocida de cada enlace. Solo se abren las paginas de los eventos nuevos.
function Add-Imagenes($eventos, $previas = @{}) {
  foreach ($e in $eventos) {
    if ($e.enlace -and $previas[$e.enlace]) {
      $e | Add-Member -NotePropertyName imagen -NotePropertyValue $previas[$e.enlace] -Force
      continue
    }
    # Las paginas comunes a muchos eventos no tienen la imagen de cada uno.
    if (-not $e.enlace -or $e.enlace -eq $e.fuente -or $e.enlace -match 'grancanaria\.com/turismo|google\.com/search|/partidos/|calendario-de-eventos') { continue }
    try {
      $pagina = $e.enlace
      $agente = if ($pagina -match 'cuyas|salainsular|galdos|kraus') { 'PlanGC/1.0' } else { 'Mozilla/5.0 (compatible; PlanGC)' }
      $f = Get-Ficha $pagina {
        param($html)
        $imagen = [string](Find-Imagen $html $pagina)
        # Estas webs responden a veces sin el contenido: no se guarda, para probar otra vez al dia siguiente.
        if (-not $imagen -and $pagina -match 'galdos|kraus') { throw 'ficha sin contenido' }
        [pscustomobject]@{ imagen = $imagen }
      } $agente "imagen|$pagina"
      $e.PSObject.Properties.Remove('imagen')
      if ($f.imagen) { $e | Add-Member -NotePropertyName imagen -NotePropertyValue $f.imagen -Force }
    } catch { }
  }
  $eventos
}

# Las fichas de la agenda del Cabildo dan error en su propia web. Se enlaza la pagina escrita en
# enlaces.json o, si no hay ninguna, una busqueda con el nombre del evento.
function Set-EnlacesBuenos($eventos) {
  $lista = @(Get-Content "$PSScriptRoot\enlaces.json" -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
  foreach ($e in $eventos) {
    if ("$($e.fuente) $($e.enlace)" -notmatch 'grancanaria\.com/turismo') { continue }
    $t = ConvertTo-Plano $e.titulo
    $bueno = @($lista | Where-Object { $t.Contains((ConvertTo-Plano $_.titulo)) })[0]
    $e.enlace = if ($bueno) { $bueno.enlace } else { 'https://www.google.com/search?q=' + [uri]::EscapeDataString("$($e.titulo) Gran Canaria $($e.fecha.Substring(0, 4))") }
  }
  $eventos
}
