$ErrorActionPreference = "Stop"
$c = "C:\Users\alefo\AppData\Local\Temp\claude\C--Users-alefo-OneDrive-Documents-Proyecto-Visor\0cbf3b5e-9124-4538-bc9d-701da810fefe\scratchpad\xlsx\01_Consolidado.csv"
$inv = [System.Globalization.CultureInfo]::InvariantCulture

$data = Import-Csv $c -Delimiter ';' -Encoding UTF8
"### FILAS = $($data.Count)"
$cols = $data[0].PSObject.Properties.Name
"### COLUMNAS = $($cols.Count)"
""

function Num([string]$v) {
    if ($null -eq $v) { return $null }
    $v = $v.Trim()
    if ($v -eq "") { return $null }
    $v = $v -replace ',', '.'
    $d = 0.0
    if ([double]::TryParse($v, [System.Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $d }
    return $null
}

"=== 1. COMPLETITUD POR COLUMNA (no vacias) ==="
foreach ($col in $cols) {
    $n = 0
    foreach ($r in $data) { if (($r.$col) -ne $null -and ($r.$col).Trim() -ne "") { $n++ } }
    $pct = [math]::Round(100.0 * $n / $data.Count, 1)
    if ($n -gt 0) { "{0,-24} {1,6}  {2,5}%" -f $col, $n, $pct }
}
$vacias = @()
foreach ($col in $cols) {
    $n = 0
    foreach ($r in $data) { if (($r.$col) -ne $null -and ($r.$col).Trim() -ne "") { $n++; break } }
    if ($n -eq 0) { $vacias += $col }
}
"COLUMNAS 100% VACIAS ($($vacias.Count)): " + ($vacias -join ", ")
""

"=== 2. PAIS ==="
$data | Group-Object Pais | Sort-Object Count -Descending | ForEach-Object { "{0,-25} {1,6}" -f $_.Name, $_.Count }
""

"=== 3. ESTADO ==="
$data | Group-Object Estado | Sort-Object Count -Descending | ForEach-Object { "{0,-35} {1,6}" -f $_.Name, $_.Count }
""

"=== 4. TIPO DE YACIMIENTO ==="
$data | Group-Object "Tipo de yacimiento" | Sort-Object Count -Descending | Select-Object -First 30 | ForEach-Object { "{0,-45} {1,6}" -f $_.Name, $_.Count }
""

"=== 5. SUBTIPO MODELO (top 25) ==="
$data | Group-Object "Subtipo modelo" | Sort-Object Count -Descending | Select-Object -First 25 | ForEach-Object { "{0,-55} {1,6}" -f $_.Name, $_.Count }
""

"=== 6. RECURSO (campo combinado, top 25) ==="
$data | Group-Object Recurso | Sort-Object Count -Descending | Select-Object -First 25 | ForEach-Object { "{0,-30} {1,6}" -f $_.Name, $_.Count }
""

"=== 7. RECURSO_1..6 valores distintos ==="
foreach ($rc in @("RECURSO_1","RECURSO_2","RECURSO_3","RECURSO_4","RECURSO_5","RECURSO_6")) {
    $vals = $data | Where-Object { ($_.$rc).Trim() -ne "" } | Group-Object $rc | Sort-Object Count -Descending
    "--- $rc : $(($data | Where-Object { ($_.$rc).Trim() -ne '' }).Count) filas, $($vals.Count) valores distintos"
    $vals | Select-Object -First 12 | ForEach-Object { "     {0,-16} {1,6}" -f $_.Name, $_.Count }
}
""

"=== 8. COORDENADAS ==="
$sinLat = 0; $sinLon = 0; $malFmt = 0
$decLat = @{}
$bbox = @{}
$fueraRango = 0
foreach ($r in $data) {
    $latS = ($r."Latitud (Y)").Trim(); $lonS = ($r."Longitud (X)").Trim()
    if ($latS -eq "") { $sinLat++ }
    if ($lonS -eq "") { $sinLon++ }
    if ($latS -eq "" -or $lonS -eq "") { continue }
    $la = Num $latS; $lo = Num $lonS
    if ($null -eq $la -or $null -eq $lo) { $malFmt++; continue }
    if ($la -lt -90 -or $la -gt 90 -or $lo -lt -180 -or $lo -gt 180) { $fueraRango++ }
    $nd = 0
    if ($latS -match '[.,](\d+)$') { $nd = $matches[1].Length }
    $k = "$nd decimales"
    if ($decLat.ContainsKey($k)) { $decLat[$k]++ } else { $decLat[$k] = 1 }
    $p = $r.Pais.Trim()
    if (-not $bbox.ContainsKey($p)) { $bbox[$p] = @{ latmin=$la; latmax=$la; lonmin=$lo; lonmax=$lo; n=0 } }
    $b = $bbox[$p]
    if ($la -lt $b.latmin) { $b.latmin = $la }; if ($la -gt $b.latmax) { $b.latmax = $la }
    if ($lo -lt $b.lonmin) { $b.lonmin = $lo }; if ($lo -gt $b.lonmax) { $b.lonmax = $lo }
    $b.n++
}
"sin latitud = $sinLat ; sin longitud = $sinLon ; no parseables = $malFmt ; fuera de rango global = $fueraRango"
"--- decimales de latitud ---"
$decLat.GetEnumerator() | Sort-Object { [int]($_.Key -split ' ')[0] } | ForEach-Object { "{0,-16} {1,6}" -f $_.Key, $_.Value }
"--- bounding box por pais ---"
foreach ($p in ($bbox.Keys | Sort-Object)) {
    $b = $bbox[$p]
    "{0,-22} n={1,6}  lat [{2,9:N4} , {3,9:N4}]  lon [{4,10:N4} , {5,10:N4}]" -f $p, $b.n, $b.latmin, $b.latmax, $b.lonmin, $b.lonmax
}
""

"=== 9. COHERENCIA PAIS vs COORDENADA (bbox aproximado por pais) ==="
$ref = @{
  "Chile"     = @(-56.0, -17.4, -76.0, -66.3)
  "Argentina" = @(-55.2, -21.7, -73.6, -53.6)
  "Peru"      = @(-18.4,  -0.0, -81.4, -68.6)
  "Perú"      = @(-18.4,  -0.0, -81.4, -68.6)
  "Bolivia"   = @(-22.9,  -9.6, -69.7, -57.4)
  "Australia" = @(-44.0, -10.0, 112.0, 154.0)
}
$malUbic = @()
foreach ($r in $data) {
    $p = $r.Pais.Trim()
    if (-not $ref.ContainsKey($p)) { continue }
    $la = Num ($r."Latitud (Y)"); $lo = Num ($r."Longitud (X)")
    if ($null -eq $la -or $null -eq $lo) { continue }
    $b = $ref[$p]
    if ($la -lt $b[0] -or $la -gt $b[1] -or $lo -lt $b[2] -or $lo -gt $b[3]) {
        $malUbic += [PSCustomObject]@{ Pais=$p; Nombre=$r."Nombre Yacimiento"; Lat=$la; Lon=$lo; Region=$r.Region }
    }
}
"registros con coordenada fuera del bbox de su pais = $($malUbic.Count)"
$malUbic | Group-Object Pais | ForEach-Object { "  $($_.Name): $($_.Count)" }
$malUbic | Select-Object -First 25 | ForEach-Object { "   {0,-12} {1,-38} lat={2,10:N4} lon={3,11:N4}  reg={4}" -f $_.Pais, $_.Nombre, $_.Lat, $_.Lon, $_.Region }
""

"=== 10. DUPLICADOS ==="
$byName = $data | Group-Object { ($_."Nombre Yacimiento").Trim().ToUpper() } | Where-Object { $_.Count -gt 1 }
"nombres repetidos (exactos, sin importar pais) = $($byName.Count) grupos, $((($byName | Measure-Object Count -Sum).Sum) - $byName.Count) filas excedentes"
$byNamePais = $data | Group-Object { ($_.Pais).Trim().ToUpper() + "|" + ($_."Nombre Yacimiento").Trim().ToUpper() } | Where-Object { $_.Count -gt 1 }
"nombre+pais repetidos = $($byNamePais.Count) grupos, $((($byNamePais | Measure-Object Count -Sum).Sum) - $byNamePais.Count) filas excedentes"
"--- top 15 nombres mas repetidos ---"
$byName | Sort-Object Count -Descending | Select-Object -First 15 | ForEach-Object { "   {0,-40} x{1}" -f $_.Name, $_.Count }
$byCoord = $data | Where-Object { $null -ne (Num $_."Latitud (Y)") -and $null -ne (Num $_."Longitud (X)") } | Group-Object { (Num ($_."Latitud (Y)")).ToString("N5") + "|" + (Num ($_."Longitud (X)")).ToString("N5") } | Where-Object { $_.Count -gt 1 }
"coordenadas exactamente repetidas = $($byCoord.Count) grupos, $((($byCoord | Measure-Object Count -Sum).Sum) - $byCoord.Count) filas excedentes"
"--- ejemplos de coordenada repetida con distinto nombre ---"
$byCoord | Select-Object -First 10 | ForEach-Object {
    $nombres = ($_.Group | ForEach-Object { $_."Nombre Yacimiento" }) -join " / "
    "   {0}  ->  {1}" -f $_.Name, $nombres.Substring(0,[Math]::Min(110,$nombres.Length))
}
""

"=== 11. REGION / PROVINCIA por pais ==="
foreach ($p in ($data | Group-Object Pais | Sort-Object Count -Descending)) {
    $g = $p.Group
    $cr = ($g | Where-Object { ($_.Region).Trim() -ne "" }).Count
    $cp = ($g | Where-Object { ($_.Provincia).Trim() -ne "" }).Count
    "{0,-14} n={1,6}  con Region={2,6} ({3,5}%)  con Provincia={4,6} ({5,5}%)" -f $p.Name, $g.Count, $cr, [math]::Round(100.0*$cr/$g.Count,1), $cp, [math]::Round(100.0*$cp/$g.Count,1)
}
"--- Chile: regiones ---"
$data | Where-Object { $_.Pais -eq "Chile" } | Group-Object Region | Sort-Object Count -Descending | ForEach-Object { "   {0,-40} {1,6}" -f $_.Name, $_.Count }
""

"=== 12. PROYECTOS GEOINNOVA ==="
$data | Group-Object "Proyectos Geoinnova" | Sort-Object Count -Descending | ForEach-Object { "{0,-20} {1,6}" -f $_.Name, $_.Count }
$projCols = $cols | Where-Object { $_ -match '^Proyecto \d+$' }
"columnas Proyecto N = $($projCols.Count)"
$conProy = 0; $maxProy = 0; $distintos = @{}
foreach ($r in $data) {
    $k = 0
    foreach ($pc in $projCols) { $v = ($r.$pc).Trim(); if ($v -ne "") { $k++; if ($distintos.ContainsKey($v)) { $distintos[$v]++ } else { $distintos[$v] = 1 } } }
    if ($k -gt 0) { $conProy++ }
    if ($k -gt $maxProy) { $maxProy = $k }
}
"filas con al menos 1 proyecto = $conProy ; maximo de proyectos en una fila = $maxProy ; proyectos distintos = $($distintos.Count)"
"--- top 20 proyectos ---"
$distintos.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 20 | ForEach-Object { "   {0,-45} {1,5}" -f $_.Key, $_.Value }
""

"=== 13. MINERALES PRINCIPALES ==="
$conMin = ($data | Where-Object { ($_."Minerales Principales").Trim() -ne "" }).Count
"filas con minerales = $conMin ($([math]::Round(100.0*$conMin/$data.Count,1))%)"
$mset = @{}
foreach ($r in $data) {
    $v = ($r."Minerales Principales").Trim()
    if ($v -eq "") { continue }
    foreach ($m in ($v -split ',')) { $m = $m.Trim(); if ($m -ne "") { if ($mset.ContainsKey($m)) { $mset[$m]++ } else { $mset[$m] = 1 } } }
}
"minerales distintos = $($mset.Count)"
$mset.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 25 | ForEach-Object { "   {0,-28} {1,6}" -f $_.Key, $_.Value }
""

"=== 14. HIGIENE DE TEXTO ==="
foreach ($col in @("Pais","Nombre Yacimiento","Region","Provincia","Recurso","Tipo de yacimiento","Subtipo modelo","Estado")) {
    $esp = ($data | Where-Object { $_.$col -ne $null -and $_.$col -ne ($_.$col).Trim() }).Count
    $dobleEsp = ($data | Where-Object { $_.$col -match '  ' }).Count
    if ($esp -gt 0 -or $dobleEsp -gt 0) { "{0,-24} espacios extremos={1,5}  dobles espacios={2,5}" -f $col, $esp, $dobleEsp }
}
$nombresVacios = ($data | Where-Object { ($_."Nombre Yacimiento").Trim() -eq "" }).Count
"filas sin nombre de yacimiento = $nombresVacios"
$sinPais = ($data | Where-Object { ($_.Pais).Trim() -eq "" }).Count
"filas sin pais = $sinPais"
