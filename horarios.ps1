# Lee en la ficha de un evento de varios dias que dias hay actividad y a que horas.
# Sin tildes a proposito (Windows PowerShell 5.1). Dias: 0 = domingo ... 6 = sabado.

$MesesH = 'enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'
$DiasH = @{ domingo = 0; lunes = 1; martes = 2; miercoles = 3; jueves = 4; viernes = 5; sabado = 6 }
$ReDia = '(lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)'

function ConvertTo-Plano($s) { $s.ToLower().Normalize('FormD') -replace '\p{Mn}', '' }
function Get-NumDia($nombre) { $DiasH[($nombre -replace '^(sabado|domingo)s$', '$1')] }

function Get-Lineas($html) {
  $t = $html -replace '(?s)<(script|style|svg|head|nav|header|footer|aside)\b.*?</\1>', ' ' -replace '(?s)<!--.*?-->', ''
  $t = $t -replace '</(p|li|div|h\d|dd|dt|tr)>|<br[^>]*>', "`n" -replace '<[^>]+>', ' '
  foreach ($l in ([Net.WebUtility]::HtmlDecode($t) -split "`n")) {
    $l = ($l -replace '\s+', ' ').Trim()
    if ($l -match '(?i)^(noticias relacionadas|eventos relacionados|otras noticias)') { break }
    if ($l) { $l }
  }
}

# Fechas del evento que coinciden con "24 y 31 de diciembre".
function Get-FechasCitadas($texto, $ini, $fin) {
  foreach ($m in [regex]::Matches($texto, "((?:\d{1,2}\s*(?:,|y)\s*)*\d{1,2}) de ($($MesesH -join '|'))")) {
    $mes = [array]::IndexOf($MesesH, $m.Groups[2].Value) + 1
    foreach ($n in [regex]::Matches($m.Groups[1].Value, '\d+')) {
      for ($d = [datetime]$ini; $d -le [datetime]$fin; $d = $d.AddDays(1)) {
        if ($d.Month -eq $mes -and $d.Day -eq [int]$n.Value) { $d.ToString('yyyy-MM-dd') }
      }
    }
  }
}

function Get-Horario($html, $ini, $fin) {
  $abiertos = @{}; $cerrados = @{}; $sueltas = @{}
  $cerradas = @(); $extra = @(); $texto = @(); $dias = $null
  $general = $null
  foreach ($linea in (Get-Lineas $html)) {
    if ($linea.Length -gt 400) { $frases = $linea -split '(?<=\.)\s+' } else { $frases = @($linea) }
    foreach ($frase in $frases) {
      $p = ConvertTo-Plano $frase
      $hayHora = $p -match '\d{1,2}([:.]\d{2}|\s*h\b)| a \d{1,2} horas'
      $corta = $frase.Length -le 160

      # "Martes a sabado: 10:00 a 14:00" / "Lunes: cerrado"
      if ($p -match "^\W*(?:de )?$ReDia(?:\s*(a|y)\s*$ReDia)?\s*:\s*(.+)$") {
        $d1 = Get-NumDia $Matches[1]; $union = $Matches[2]; $d2 = $null
        if ($Matches[3]) { $d2 = Get-NumDia $Matches[3] }
        $resto = $Matches[4]
        $lista = @($d1)
        if ($union -eq 'y') { $lista += $d2 }
        elseif ($union -eq 'a') { $k = $d1; while ($k -ne $d2) { $k = ($k + 1) % 7; $lista += $k } }
        # Solo vale el primer horario: despues suele venir el del local.
        if ($lista | Where-Object { $abiertos.ContainsKey($_) -or $cerrados.ContainsKey($_) }) { continue }
        if ($resto -match 'cerrado') { foreach ($k in $lista) { $cerrados[$k] = $true }; $texto += $frase }
        elseif ($resto -match '\d') { foreach ($k in $lista) { $abiertos[$k] = $true }; $texto += $frase }
        continue
      }
      # "Domingo 20: 11:00 a 14:00"
      if ($p -match "^\W*$ReDia (\d{1,2})\s*:.*\d") {
        $num = [int]$Matches[2]; $dia = Get-NumDia $Matches[1]
        for ($d = [datetime]$ini; $d -le [datetime]$fin; $d = $d.AddDays(1)) {
          if ($d.Day -eq $num -and [int]$d.DayOfWeek -eq $dia) { $sueltas[$d.ToString('yyyy-MM-dd')] = $true; $texto += $frase }
        }
        continue
      }
      if ($p -match 'cerrad[oa]' -and $p -match '\d{1,2} de ') {
        $cerradas += @(Get-FechasCitadas $p $ini $fin); $texto += $frase; continue
      }
      # Fechas con horario especial: "25 de diciembre y 1 de enero: de 17:00 a 21:00"
      if ($corta -and $hayHora -and $p -match "^\W*(los dias )?\d{1,2}( y \d{1,2})? de ($($MesesH -join '|'))") {
        $extra += @(Get-FechasCitadas $p $ini $fin); $texto += $frase; continue
      }
      if (-not $dias -and $p -match "todos los $ReDia") { $dias = @(Get-NumDia $Matches[1]); $texto += $frase; continue }
      if (-not $dias -and $p -match '(visit|abiert|horario)' -and $p -match 'de lunes a (viernes|sabado)') {
        $dias = if ($Matches[1] -eq 'viernes') { @(1,2,3,4,5) } else { @(1,2,3,4,5,6) }
        if ($p -match 'laborables') { $cerradas += @(Get-FechasCitadas '25 de diciembre, 1 de enero, 6 de enero' $ini $fin) }
        $texto += $frase; continue
      }
      # Horario unico para todos los dias.
      if (-not $general -and $p -match 'de \d{1,2}[:.]\d{2}.{0,8}a \d{1,2}[:.]\d{2}|de \d{1,2} a \d{1,2} h') {
        if ($p -notmatch 'telefono|oficina|atencion|inscripci') {
          # De una frase larga se toma solo el tramo horario.
          $general = $frase
          $tramo = [regex]::Match($frase, '(?i)de \d{1,2}([:.]\d{2})?( ?h\.?)? a \d{1,2}([:.]\d{2})? ?(horas|h\b)').Value
          if (-not $corta -and $tramo) { $general = $tramo }
          elseif (-not $corta) { $general = $null }
        }
      }
    }
  }

  # Con horario por dias de la semana, los no citados se consideran cerrados.
  if ($abiertos.Count -ge 2) { $dias = @($abiertos.Keys | Sort-Object) }
  elseif ($cerrados.Count) { $dias = @(0..6 | Where-Object { -not $cerrados.ContainsKey($_) }) }
  # Si solo hay fechas sueltas, esas son las unicas.
  $solo = $null
  if (-not $dias -and $sueltas.Count -ge 2) { $solo = @($sueltas.Keys | Sort-Object) }
  if ($general -and -not $dias -and -not $solo) { $texto = @($general) + $texto }

  $limpio = @($texto | ForEach-Object { ($_ -replace '^[^\p{L}\d]+', '').Trim() } | Select-Object -Unique -First 8)
  [pscustomobject]@{
    dias = $dias
    solo = $solo
    cerrado = @($cerradas | Sort-Object -Unique)
    abierto = @($extra | Where-Object { $cerradas -notcontains $_ } | Sort-Object -Unique)
    horario = $limpio -join "`n"
  }
}

# En Ingenio las fechas de la web fallan a veces: manda el "del 18 al 23 de diciembre" del texto.
function Set-FechasDelTexto($evento, $html) {
  $p = ConvertTo-Plano ((Get-Lineas $html) -join ' ')
  if ($p -notmatch "\bdel (\d{1,2}) al (\d{1,2}) de ($($MesesH -join '|'))") { return }
  $mes = [array]::IndexOf($MesesH, $Matches[3]) + 1
  try {
    $ini = Get-Date -Year ([datetime]$evento.fecha).Year -Month $mes -Day ([int]$Matches[1])
    $fin = Get-Date -Year $ini.Year -Month $mes -Day ([int]$Matches[2])
  } catch { return }
  $a = $ini.ToString('yyyy-MM-dd'); $b = $fin.ToString('yyyy-MM-dd')
  # Solo si se solapa con las fechas publicadas.
  if ($a -le $evento.fechaFin -and $b -ge $evento.fecha) { $evento.fecha = $a; $evento.fechaFin = $b }
}

# Anade los datos de horario a cada evento de varios dias.
function Add-Horarios($eventos) {
  foreach ($e in $eventos) {
    if ($e.fechaFin -gt $e.fecha -and "$($e.enlace) $($e.fuente)" -notmatch 'grancanaria\.com/turismo|calendario-de-eventos') {
      try {
        $h = Get-Ficha $e.enlace -clave "horario|$($e.enlace)|$($e.fecha)|$($e.fechaFin)" -extraer {
          param($html)
          $copia = [pscustomobject]@{ fecha = $e.fecha; fechaFin = $e.fechaFin }
          if ($e.enlace -match 'ingenio\.es') {
            # Solo el articulo: fuera quedan listados de instalaciones con sus horarios.
            $articulo = [regex]::Match($html, '(?s)<article\b.*?</article>').Value
            if ($articulo) { $html = $articulo }
            Set-FechasDelTexto $copia $html
          }
          $r = Get-Horario $html $copia.fecha $copia.fechaFin
          $r | Add-Member -NotePropertyName fecha -NotePropertyValue $copia.fecha
          $r | Add-Member -NotePropertyName fechaFin -NotePropertyValue $copia.fechaFin -PassThru
        }
        $e.fecha = $h.fecha; $e.fechaFin = $h.fechaFin
        foreach ($n in 'dias', 'solo', 'cerrado', 'abierto', 'horario') {
          $e.PSObject.Properties.Remove($n)
          if ($h.$n) { $e | Add-Member -NotePropertyName $n -NotePropertyValue $h.$n -Force }
        }
      } catch { Write-Host "  Sin horario (no se pudo leer): $($e.titulo)" }
    }
    if ($e.fechaFin -ge $hoy) { $e }
  }
}
