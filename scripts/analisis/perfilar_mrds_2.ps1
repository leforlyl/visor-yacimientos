$ErrorActionPreference = "Stop"
$d = "C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS"

# Chile dep_id set
$CL = @{}
$r = [System.IO.File]::OpenText("$d\Location.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 12) { continue }
    if ($f[4].Trim('"') -eq "Chile") { $CL[$f[1].Trim('"')] = $true }
}
$r.Close()

"### 1. Other_dbs para Chile: que bases externas se referencian"
$dbn = @{}
$r = [System.IO.File]::OpenText("$d\Other_dbs.txt")
$hdr = ($r.ReadLine() -split "`t"); $n = $hdr.Count
"header Other_dbs: " + ($hdr -join " | ")
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne $n) { continue }
    if (-not $CL.ContainsKey($f[1].Trim('"'))) { continue }
    $k = $f[4].Trim('"') + "  [" + $f[3].Trim('"') + "]"
    if ($dbn.ContainsKey($k)) { $dbn[$k]++ } else { $dbn[$k] = 1 }
}
$r.Close()
$dbn.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object { "{0,-60} {1,6}" -f $_.Key, $_.Value }
""

"### 2. Desplazamiento lat/lon original vs WGS84 en Chile (metros aprox)"
$shifts = New-Object System.Collections.ArrayList
$decimals = @{}
$r = [System.IO.File]::OpenText("$d\Coords.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 17) { continue }
    if (-not $CL.ContainsKey($f[1].Trim('"'))) { continue }
    $la = $f[3].Trim('"'); $lo = $f[4].Trim('"'); $wla = $f[6].Trim('"'); $wlo = $f[7].Trim('"')
    if ($la -eq "" -or $wla -eq "") { continue }
    $dlat = ([double]$wla - [double]$la) * 111320
    $dlon = ([double]$wlo - [double]$lo) * 111320 * [math]::Cos([double]$la * [math]::PI / 180)
    $null = $shifts.Add([math]::Sqrt($dlat*$dlat + $dlon*$dlon))
    # decimales de la coordenada original
    $nd = 0
    if ($la -match '\.(\d+)$') { $nd = $matches[1].Length }
    $key = "$nd decimales"
    if ($decimals.ContainsKey($key)) { $decimals[$key]++ } else { $decimals[$key] = 1 }
}
$r.Close()
$sorted = $shifts | Sort-Object
"n=$($sorted.Count)  min=$([math]::Round($sorted[0],1)) m  mediana=$([math]::Round($sorted[[int]($sorted.Count/2)],1)) m  max=$([math]::Round($sorted[-1],1)) m"
"--- decimales en lat original (proxy de precision) ---"
$decimals.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-16} {1,6}" -f $_.Key, $_.Value }
""

"### 3. Referencias de Chile con anio 2000+ (muestra)"
$r = [System.IO.File]::OpenText("$d\Reference.txt")
$null = $r.ReadLine()
$c = 0
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 11) { continue }
    if (-not $CL.ContainsKey($f[1].Trim('"'))) { continue }
    $txt = $f[4].Trim('"')
    if ($txt -match '\b(20[0-2]\d)\b') {
        $c++
        if ($c -le 25) { "  " + $txt.Substring(0, [math]::Min(160, $txt.Length)) }
    }
}
$r.Close()
"total refs Chile con anio 2000+ = $c"
""

"### 4. Reporter / origen de los registros de Chile"
$rep = @{}
$r = [System.IO.File]::OpenText("$d\Reporter.txt")
$hdr = ($r.ReadLine() -split "`t"); $n = $hdr.Count
"header Reporter: " + ($hdr -join " | ")
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne $n) { continue }
    if (-not $CL.ContainsKey($f[1].Trim('"'))) { continue }
    $k = $f[3].Trim('"')
    if ($rep.ContainsKey($k)) { $rep[$k]++ } else { $rep[$k] = 1 }
}
$r.Close()
$rep.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 12 | ForEach-Object { "{0,-45} {1,6}" -f $_.Key, $_.Value }
""

"### 5. Estado/region (state_prov) de los sitios de Chile"
$sp = @{}
$r = [System.IO.File]::OpenText("$d\Location.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 12) { continue }
    if ($f[4].Trim('"') -ne "Chile") { continue }
    $k = $f[5].Trim('"'); if ($k -eq "") { $k = "(vacio)" }
    if ($sp.ContainsKey($k)) { $sp[$k]++ } else { $sp[$k] = 1 }
}
$r.Close()
$sp.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-40} {1,6}" -f $_.Key, $_.Value }
""

"### 6. Recursos declarados para Chile (Resources.txt) - muestra"
$r = [System.IO.File]::OpenText("$d\Resources.txt")
$hdr = ($r.ReadLine() -split "`t"); $n = $hdr.Count
"header Resources: " + ($hdr -join " | ")
$c = 0
$yrs = @{}
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne $n) { continue }
    if (-not $CL.ContainsKey($f[1].Trim('"'))) { continue }
    $c++
    $y = $f[2].Trim('"'); if ($y -eq "") { $y = "(vacio)" }
    if ($yrs.ContainsKey($y)) { $yrs[$y]++ } else { $yrs[$y] = 1 }
}
$r.Close()
"filas Chile = $c ; anio del estimado:"
$yrs.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,5}" -f $_.Key, $_.Value }
