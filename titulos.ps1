# Deja todos los titulos con el mismo estilo. Las listas de palabras estan en titulos.json.
# Sin tildes a proposito (Windows PowerShell 5.1).

$ReglasTitulo = Get-Content "$PSScriptRoot\titulos.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$PalabrasComunes = @{}
foreach ($p in ($ReglasTitulo.comunes -split '\s+')) { $PalabrasComunes[$p] = $true }
$Siglas = @{}
foreach ($p in ($ReglasTitulo.siglas -split '\s+')) { $Siglas[$p] = $true }

function Format-Titulo([string]$titulo) {
  $t = ($titulo -replace '\s+', ' ').Trim()
  # Sin espacios sobrantes junto a los signos: "? DE QUE VAS ?"
  $t = $t -replace "([$([char]0xBF)$([char]0xA1)(]) ", '$1' -replace ' ([?!,)])', '$1'

  $letras = [regex]::Matches($t, '\p{L}').Count
  $mayusculas = [regex]::Matches($t, '\p{Lu}').Count
  # Grito: casi todo en mayusculas, o dos palabras seguidas en mayusculas (una de 4 letras o mas).
  $grito = ($letras -gt 3 -and $mayusculas / $letras -gt 0.6) -or
    [regex]::IsMatch($t, '(?<!\p{L})(\p{Lu}{4,}[^\p{L}]+\p{Lu}{2,}|\p{Lu}{2,}[^\p{L}]+\p{Lu}{4,})(?!\p{L})')
  if ($grito) {
    $t = [regex]::Replace($t, '\p{L}+', {
      param($m)
      $p = $m.Value
      if ($p -cne $p.ToUpper()) { return $p }
      if ($Siglas.ContainsKey($p)) { return $p }
      if ($p -cmatch '^(?=[IVXL]{2,}$)X{0,3}L?X{0,3}(IX|IV|V?I{0,3})$') { return $p }
      $min = $p.ToLower()
      if ($PalabrasComunes.ContainsKey($min)) { return $min }
      $min.Substring(0, 1).ToUpper() + $min.Substring(1)
    })
  }
  # Mayuscula al empezar y despues de punto, interrogacion, guion o barra.
  $inicio = "(^[^\p{L}\d]*|[.?!|] +[^\p{L}\d]*| [-$([char]0x2013)$([char]0x2014)] +[^\p{L}\d]*|[$([char]0xBF)$([char]0xA1)])(\p{Ll})"
  if ($grito -or $t -cmatch '^[^\p{L}\d]*\p{Ll}+ ') {
    $t = [regex]::Replace($t, $inicio, { param($m) $m.Groups[1].Value + $m.Groups[2].Value.ToUpper() })
  }
  # Inicial de un nombre: "Juan A. Martin"
  $t = [regex]::Replace($t, '(?<!\p{L})\p{Ll}(?=\. \p{Lu})', { param($m) $m.Value.ToUpper() })
  $t = $t -creplace '\bVs\b', 'vs' -creplace '\bVS\b', 'vs'
  foreach ($c in $ReglasTitulo.cambios.PSObject.Properties) {
    $t = [regex]::Replace($t, "(?i)(?<!\p{L})$([regex]::Escape($c.Name))(?!\p{L})", $c.Value)
  }
  if ($grito) {
    foreach ($f in $ReglasTitulo.fijos) { $t = [regex]::Replace($t, "(?i)(?<!\p{L})$([regex]::Escape($f))(?!\p{L})", $f) }
  }
  $t
}
