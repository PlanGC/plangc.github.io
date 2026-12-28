# Descargas con limites de tiempo y memoria de las fichas ya leidas (cache.json).
# Sin tildes a proposito (Windows PowerShell 5.1).

$script:FallosWeb = @{}                 # fallos de red seguidos de cada web
$script:EsperaWeb = @{}                 # segundos perdidos en cada web en toda la actualizacion
$script:Incompleta = $false             # alguna pagina de la fuente actual no se pudo leer
$script:LimiteFuente = [datetime]::MaxValue
$script:LimiteTotal = [datetime]::MaxValue

function Get-Texto($url, $agente = 'Mozilla/5.0 (compatible; PlanGC)', $codificacion = [Text.Encoding]::UTF8) {
  $web = ([uri]$url).Host
  if ($script:FallosWeb[$web] -ge 3) { $script:Incompleta = $true; throw "$web no responde: se deja para manana" }
  # Algunas webs dejan colgadas las peticiones si reciben muchas: no se insiste mas de minuto y medio.
  if ($script:EsperaWeb[$web] -ge 90) { $script:Incompleta = $true; throw "$web va muy lenta: se deja para manana" }
  $ahora = Get-Date
  if ($ahora -gt $script:LimiteFuente -or $ahora -gt $script:LimiteTotal) { $script:Incompleta = $true; throw 'sin tiempo: se deja para manana' }
  Start-Sleep -Milliseconds 250   # para no saturar las webs
  $tmp = [IO.Path]::GetTempFileName()
  try {
    $http = & curl.exe -s -f -L -w '%{http_code}' --retry 1 --retry-delay 3 --connect-timeout 15 --max-time 40 -A $agente -o $tmp $url
    $codigo = $LASTEXITCODE
    $segundos = ((Get-Date) - $ahora).TotalSeconds
    if ($segundos -gt 15) { $script:EsperaWeb[$web] = $segundos + $script:EsperaWeb[$web] }
    # 22 es que la web responde con un error (por ejemplo, la pagina ya no existe).
    if ($codigo -eq 22 -and $http -match '^(404|410)$') { $script:FallosWeb[$web] = 0; throw 'PAGINA BORRADA' }
    if ($codigo -eq 22) { $script:FallosWeb[$web] = 0; throw "No se pudo descargar (curl $codigo)" }
    if ($codigo -ne 0) {
      $script:FallosWeb[$web] = 1 + $script:FallosWeb[$web]
      $script:Incompleta = $true
      throw "No se pudo descargar (curl $codigo)"
    }
    $script:FallosWeb[$web] = 0
    [IO.File]::ReadAllText($tmp, $codificacion)
  } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
}

$ArchivoCache = "$PSScriptRoot\cache.json"
$script:Cache = @{}
if (Test-Path $ArchivoCache) {
  $leida = Get-Content $ArchivoCache -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($p in $leida.PSObject.Properties) { $script:Cache[$p.Name] = $p.Value }
}

# Cada cuantos dias se vuelve a leer una ficha. Se reparte para que no caduquen todas a la vez.
function Test-Vigente($entrada, $clave) {
  $hoyD = (Get-Date).Date
  $edad = ($hoyD - [datetime]$entrada.visto).Days
  if ($edad -le 0) { return $true }
  $reparto = 0
  foreach ($c in $clave.ToCharArray()) { $reparto += [int]$c }
  if ($null -eq $entrada.datos) { return $edad -lt (14 + $reparto % 7) }
  $fechas = @([regex]::Matches((ConvertTo-Json $entrada.datos -Depth 5 -Compress), '20\d\d-\d\d-\d\d') | ForEach-Object { $_.Value })
  if ($fechas) {
    # Por si se cancela o cambia: lo de las dos proximas semanas se comprueba cada dia y lo demas, cada tres.
    $desde = $hoyD.ToString('yyyy-MM-dd'); $hasta = $hoyD.AddDays(14).ToString('yyyy-MM-dd')
    if ($clave -notlike 'imagen|*') {
      if ($fechas | Where-Object { $_ -ge $desde -and $_ -le $hasta }) { return $false }
      if ($fechas | Where-Object { $_ -ge $desde }) { return $edad -lt 3 }
    }
    if (-not ($fechas | Where-Object { $_ -ge $desde })) { return $edad -lt (30 + $reparto % 15) }
  }
  $edad -lt (6 + $reparto % 5)
}

# Devuelve lo que $extraer saca de la pagina; la descarga solo si no esta guardado o ha caducado.
function Get-Ficha($url, [scriptblock]$extraer, $agente = 'Mozilla/5.0 (compatible; PlanGC)', $clave = $url, $codificacion = [Text.Encoding]::UTF8) {
  $hoyT = (Get-Date).ToString('yyyy-MM-dd')
  $entrada = $script:Cache[$clave]
  if ($entrada) {
    $entrada.usado = $hoyT
    if (Test-Vigente $entrada $clave) { return $entrada.datos }
  }
  $incompletaAntes = $script:Incompleta
  try { $html = Get-Texto $url $agente $codificacion }
  catch {
    # Si la pagina ya no existe, el evento se ha retirado.
    if ($_.Exception.Message -eq 'PAGINA BORRADA') { $script:Cache.Remove($clave); throw }
    # Si no se puede releer, vale lo que se leyo la ultima vez.
    if ($entrada) { $script:Incompleta = $incompletaAntes; return $entrada.datos }
    throw
  }
  $datos = & $extraer $html
  $script:Cache[$clave] = [pscustomobject]@{ visto = $hoyT; usado = $hoyT; datos = $datos }
  $datos
}

# De los datos JSON-LD de un evento, solo los campos que se usan.
function Select-DatosEvento($ev) {
  if (-not $ev) { return $null }
  $sitio = @($ev.location)[0]
  [pscustomobject]@{
    name = $ev.name; startDate = $ev.startDate; endDate = $ev.endDate; url = [string]$ev.url; eventStatus = [string]$ev.eventStatus
    location = [pscustomobject]@{ name = $sitio.name; address = [pscustomobject]@{ addressLocality = [string]$sitio.address.addressLocality } }
    offers = [pscustomobject]@{ price = [string]@($ev.offers)[0].price }
  }
}

# Guarda la memoria y olvida lo que hace mas de 45 dias que no aparece.
function Save-Cache {
  $limite = (Get-Date).AddDays(-45).ToString('yyyy-MM-dd')
  $lineas = foreach ($k in @($script:Cache.Keys | Sort-Object)) {
    if ($script:Cache[$k].usado -lt $limite) { continue }
    "$(ConvertTo-Json ([string]$k)):$(ConvertTo-Json $script:Cache[$k] -Depth 6 -Compress)"
  }
  [IO.File]::WriteAllText($ArchivoCache, "{`n" + (@($lineas) -join ",`n") + "`n}`n", (New-Object Text.UTF8Encoding $false))
}
