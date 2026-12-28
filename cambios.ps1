# Compara lo que se acaba de leer con lo ya publicado: actividades canceladas, aplazadas o cambiadas.
# Sin tildes a proposito (Windows PowerShell 5.1). Necesita horarios.ps1.

$ReEstado = '(cancelad[oa]|suspendid[oa]|aplazad[oa]|pospuest[oa])'
# Solo como aviso, al principio, al final o entre signos: "CANCELADO - Titulo", "Titulo (aplazado)".
$ReAviso = "(?i)^\W*$ReEstado\b\s*[:\-|\u00B7.!)\]\u2013]+\s*|\s*[(\[*]+\s*$ReEstado\b[^)\]]*[)\]*]+|\s*[:\-|\u00B7\u2013]\s*$ReEstado\W*$|\s+(?-i:CANCELAD[OA]|SUSPENDID[OA]|APLAZAD[OA]|POSPUEST[OA])\W*$"

function Get-Estado($titulo, $situacion) {
  $aviso = [regex]::Match($titulo, $ReAviso).Value
  if ($situacion -match 'Cancelled' -or $aviso -match 'cancelad') { return 'Cancelado' }
  if ($aviso -match 'suspendid') { return 'Suspendido' }
  if ($situacion -match 'Postponed' -or $aviso) { return 'Aplazado' }
}

function Remove-Estado($titulo) {
  $t = ([regex]::Replace($titulo, $ReAviso, '')).Trim()
  if ($t) { $t } else { $titulo }
}

function Get-ClaveEvento($e) { "$($e.enlace)|$(ConvertTo-Plano $e.titulo)" }

function Set-Cambios($eventos, $anteriores) {
  $hoyT = (Get-Date).ToString('yyyy-MM-dd')
  $limite = (Get-Date).AddDays(-7).ToString('yyyy-MM-dd')
  $antes = @{}; $ahora = @{}
  foreach ($e in $anteriores) { $k = Get-ClaveEvento $e; $antes[$k] = @($antes[$k] | Where-Object { $_ }) + $e }
  foreach ($e in $eventos) { $k = Get-ClaveEvento $e; $ahora[$k] = 1 + $ahora[$k] }

  foreach ($e in $eventos) {
    $k = Get-ClaveEvento $e
    $previos = @($antes[$k] | Where-Object { $_ })
    if ($e.estado) {
      # Lo que ya estaba cancelado antes de publicarse no se anuncia.
      if (-not $previos) { continue }
      if (-not ($previos | Where-Object { $_.estado })) { Write-Host "$($e.estado.ToUpper()): $($e.titulo) ($($e.fecha))" }
      $e
      continue
    }
    # Con varias funciones del mismo titulo no se sabe cual ha cambiado: solo se actualizan los datos.
    if ($previos.Count -eq 1 -and $ahora[$k] -eq 1 -and $e.fecha -eq $e.fechaFin -and $previos[0].fecha -eq $previos[0].fechaFin) {
      $o = $previos[0]
      $cambio = [ordered]@{}
      if ($o.fecha -ne $e.fecha) { $cambio.fecha = $o.fecha }
      if ($o.hora -and $e.hora -and $o.hora -ne $e.hora) { $cambio.hora = $o.hora }
      $l1 = ConvertTo-Plano ([string]$o.lugar); $l2 = ConvertTo-Plano ([string]$e.lugar)
      if ($l1 -and $l2 -and -not $l1.Contains($l2) -and -not $l2.Contains($l1)) { $cambio.lugar = $o.lugar }
      $e.PSObject.Properties.Remove('cambio')
      if ($cambio.Count) {
        Write-Host "CAMBIO: $($e.titulo): $($o.fecha) $($o.hora) $($o.lugar) -> $($e.fecha) $($e.hora) $($e.lugar)"
        $cambio.visto = $hoyT
        $e | Add-Member -NotePropertyName cambio -NotePropertyValue ([pscustomobject]$cambio)
      } elseif ($o.cambio -and $o.cambio.visto -gt $limite) {
        # El aviso se mantiene una semana.
        $e | Add-Member -NotePropertyName cambio -NotePropertyValue $o.cambio
      }
    }
    $e
  }
  foreach ($k in $antes.Keys) {
    if (-not $ahora[$k]) { foreach ($o in $antes[$k]) { Write-Host "YA NO FIGURA: $($o.titulo) ($($o.fecha))" } }
  }
}
