$ErrorActionPreference = "Stop"
$d = "C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS"

function Get-Header([string]$path) {
    $r = [System.IO.File]::OpenText($path)
    $h = $r.ReadLine()
    $r.Close()
    return ($h -split "`t")
}

function Read-Rows([string]$path) {
    $r = [System.IO.File]::OpenText($path)
    $header = ($r.ReadLine() -split "`t")
    $n = $header.Count
    while ($null -ne ($line = $r.ReadLine())) {
        $f = $line -split "`t"
        if ($f.Count -eq $n) {
            for ($i = 0; $i -lt $n; $i++) { $f[$i] = $f[$i].Trim('"') }
            Write-Output (,$f)
        }
    }
    $r.Close()
}

$SA = @{}
foreach ($c in @("Argentina","Bolivia","Brazil","Chile","Colombia","Ecuador","Falkland Islands","French Guiana","Guyana","Paraguay","Peru","Suriname","Uruguay","Venezuela")) { $SA[$c] = $true }

# ---------- Location ----------
$countryCount = @{}      # country -> count of dep_id (distinct)
$depCountry = @{}        # dep_id -> country (SA only)
$seen = @{}
$rows = 0
$r = [System.IO.File]::OpenText("$d\Location.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 12) { continue }
    $rows++
    $dep = $f[1].Trim('"')
    $country = $f[4].Trim('"')
    if ($country -eq "") { $country = "(sin pais)" }
    $key = "$dep|$country"
    if (-not $seen.ContainsKey($key)) {
        $seen[$key] = $true
        if ($countryCount.ContainsKey($country)) { $countryCount[$country]++ } else { $countryCount[$country] = 1 }
    }
    if ($SA.ContainsKey($country)) { $depCountry[$dep] = $country }
}
$r.Close()

"### LOCATION: filas=$rows  dep_id_SA=$($depCountry.Count)  paises=$($countryCount.Count)"
""
"--- Top 25 paises (sitios distintos) ---"
$countryCount.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 25 | ForEach-Object { "{0,-30} {1,8}" -f $_.Key, $_.Value }
""
"--- Sudamerica ---"
$countryCount.GetEnumerator() | Where-Object { $SA.ContainsKey($_.Key) } | Sort-Object Value -Descending | ForEach-Object { "{0,-30} {1,8}" -f $_.Key, $_.Value }
""

# Chile dep_id set
$CL = @{}
foreach ($k in $depCountry.Keys) { if ($depCountry[$k] -eq "Chile") { $CL[$k] = $true } }
"### CHILE: sitios = $($CL.Count)"
""

# ---------- Deposits ----------
$devCL = @{}; $devSA = @{}
$insYrCL = @{}; $updYrCL = @{}
$insYrSA = @{}; $updYrSA = @{}
$depTypeCL = @{}
$recTpCL = @{}
$prodSizeCL = @{}
$sigCL = 0
$firstProdCL = @{}
$discYrCL = @{}
$totalDeposits = 0
$r = [System.IO.File]::OpenText("$d\Deposits.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 30) { continue }
    $totalDeposits++
    $dep = $f[1].Trim('"')
    $isCL = $CL.ContainsKey($dep)
    $isSA = $depCountry.ContainsKey($dep)
    if (-not $isSA) { continue }
    $dev = $f[3].Trim('"'); if ($dev -eq "") { $dev = "(vacio)" }
    $ins = $f[27].Trim('"'); $upd = $f[29].Trim('"')
    $iy = if ($ins -match '(\d{4})') { $matches[1] } else { "(vacio)" }
    $uy = if ($upd -match '(\d{4})') { $matches[1] } else { "(vacio)" }
    if ($devSA.ContainsKey($dev)) { $devSA[$dev]++ } else { $devSA[$dev] = 1 }
    if ($insYrSA.ContainsKey($iy)) { $insYrSA[$iy]++ } else { $insYrSA[$iy] = 1 }
    if ($updYrSA.ContainsKey($uy)) { $updYrSA[$uy]++ } else { $updYrSA[$uy] = 1 }
    if ($isCL) {
        if ($devCL.ContainsKey($dev)) { $devCL[$dev]++ } else { $devCL[$dev] = 1 }
        if ($insYrCL.ContainsKey($iy)) { $insYrCL[$iy]++ } else { $insYrCL[$iy] = 1 }
        if ($updYrCL.ContainsKey($uy)) { $updYrCL[$uy]++ } else { $updYrCL[$uy] = 1 }
        $dt = $f[4].Trim('"'); if ($dt -eq "") { $dt = "(vacio)" }
        if ($depTypeCL.ContainsKey($dt)) { $depTypeCL[$dt]++ } else { $depTypeCL[$dt] = 1 }
        $rt = $f[2].Trim('"'); if ($rt -eq "") { $rt = "(vacio)" }
        if ($recTpCL.ContainsKey($rt)) { $recTpCL[$rt]++ } else { $recTpCL[$rt] = 1 }
        $ps = $f[22].Trim('"'); if ($ps -eq "") { $ps = "(vacio)" }
        if ($prodSizeCL.ContainsKey($ps)) { $prodSizeCL[$ps]++ } else { $prodSizeCL[$ps] = 1 }
        if ($f[21].Trim('"') -eq "Y") { $sigCL++ }
        $fp = $f[11].Trim('"'); if ($fp -ne "") { if ($firstProdCL.ContainsKey($fp)) { $firstProdCL[$fp]++ } else { $firstProdCL[$fp] = 1 } }
        $dy = $f[16].Trim('"'); if ($dy -ne "") { if ($discYrCL.ContainsKey($dy)) { $discYrCL[$dy]++ } else { $discYrCL[$dy] = 1 } }
    }
}
$r.Close()

"### DEPOSITS total mundial = $totalDeposits"
""
"--- Chile: development status ---"
$devCL.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-25} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: record type ---"
$recTpCL.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-25} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: deposit type (top 15) ---"
$depTypeCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object { "{0,-45} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: production size ---"
$prodSizeCL.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
"significant (Y) = $sigCL"
""
"--- Chile: anio de INSERCION del registro ---"
$insYrCL.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: anio de ULTIMA ACTUALIZACION del registro ---"
$updYrCL.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
""
"--- Sudamerica: anio de ULTIMA ACTUALIZACION ---"
$updYrSA.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: primer anio de produccion (top 12) ---"
$firstProdCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 12 | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
""
"--- Chile: anio de descubrimiento (top 12) ---"
$discYrCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 12 | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
""

# ---------- Coords ----------
$datumCL = @{}; $withCoordCL = @{}; $precCL = @{}; $elevCL = 0
$dupCoordKey = @{}
$r = [System.IO.File]::OpenText("$d\Coords.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 17) { continue }
    $dep = $f[1].Trim('"')
    if (-not $CL.ContainsKey($dep)) { continue }
    $dt = $f[5].Trim('"'); if ($dt -eq "") { $dt = "(vacio)" }
    if ($datumCL.ContainsKey($dt)) { $datumCL[$dt]++ } else { $datumCL[$dt] = 1 }
    $la = $f[6].Trim('"'); $lo = $f[7].Trim('"')
    if ($la -ne "" -and $lo -ne "") {
        $withCoordCL[$dep] = $true
        $k = "$([math]::Round([double]$la,4))|$([math]::Round([double]$lo,4))"
        if ($dupCoordKey.ContainsKey($k)) { $dupCoordKey[$k]++ } else { $dupCoordKey[$k] = 1 }
    }
    $p = $f[9].Trim('"'); if ($p -eq "") { $p = "(vacio)" }
    if ($precCL.ContainsKey($p)) { $precCL[$p]++ } else { $precCL[$p] = 1 }
    if ($f[11].Trim('"') -ne "") { $elevCL++ }
}
$r.Close()
"### COORDS Chile: sitios con coordenada WGS84 = $($withCoordCL.Count) de $($CL.Count)"
"registros con elevacion = $elevCL"
"--- datum original ---"
$datumCL.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-20} {1,6}" -f $_.Key, $_.Value }
"--- precision de ubicacion (top 10) ---"
$precCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 10 | ForEach-Object { "{0,-40} {1,6}" -f $_.Key, $_.Value }
$dupPts = ($dupCoordKey.GetEnumerator() | Where-Object { $_.Value -gt 1 } | Measure-Object).Count
"coordenadas repetidas exactas (grupos) = $dupPts"
""

# ---------- Commodity ----------
$comCL = @{}; $comPrimCL = @{}
$r = [System.IO.File]::OpenText("$d\Commodity.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 12) { continue }
    $dep = $f[1].Trim('"')
    if (-not $CL.ContainsKey($dep)) { continue }
    $c = $f[3].Trim('"')
    $imp = $f[7].Trim('"')
    if ($comCL.ContainsKey($c)) { $comCL[$c]++ } else { $comCL[$c] = 1 }
    if ($imp -eq "Primary") { if ($comPrimCL.ContainsKey($c)) { $comPrimCL[$c]++ } else { $comPrimCL[$c] = 1 } }
}
$r.Close()
"### COMMODITY Chile - top 20 (todas las importancias)"
$comCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 20 | ForEach-Object { "{0,-28} {1,6}" -f $_.Key, $_.Value }
"--- top 15 primarias ---"
$comPrimCL.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object { "{0,-28} {1,6}" -f $_.Key, $_.Value }
""

# ---------- Reference: anios citados ----------
$refYrCL = @{}
$refCountCL = 0
$maxYrPerDep = @{}
$r = [System.IO.File]::OpenText("$d\Reference.txt")
$null = $r.ReadLine()
while ($null -ne ($line = $r.ReadLine())) {
    $f = $line -split "`t"
    if ($f.Count -ne 11) { continue }
    $dep = $f[1].Trim('"')
    if (-not $CL.ContainsKey($dep)) { continue }
    $refCountCL++
    $txt = $f[4]
    $ms = [regex]::Matches($txt, '\b(18\d{2}|19\d{2}|20[0-2]\d)\b')
    $best = 0
    foreach ($m in $ms) { $y = [int]$m.Groups[1].Value; if ($y -gt $best) { $best = $y } }
    if ($best -gt 0) {
        $dec = [string]([math]::Floor($best/10)*10) + "s"
        if ($refYrCL.ContainsKey($dec)) { $refYrCL[$dec]++ } else { $refYrCL[$dec] = 1 }
        if (-not $maxYrPerDep.ContainsKey($dep) -or $maxYrPerDep[$dep] -lt $best) { $maxYrPerDep[$dep] = $best }
    }
}
$r.Close()
"### REFERENCIAS Chile: $refCountCL registros"
"--- decada de la referencia citada ---"
$refYrCL.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
"--- decada de la referencia MAS RECIENTE por sitio ---"
$byDec = @{}
foreach ($k in $maxYrPerDep.Keys) { $dec = [string]([math]::Floor($maxYrPerDep[$k]/10)*10) + "s"; if ($byDec.ContainsKey($dec)) { $byDec[$dec]++ } else { $byDec[$dec] = 1 } }
$byDec.GetEnumerator() | Sort-Object Name | ForEach-Object { "{0,-10} {1,6}" -f $_.Key, $_.Value }
"sitios de Chile sin referencia fechable = $($CL.Count - $maxYrPerDep.Count)"
""

# ---------- Cobertura de tablas para Chile ----------
"### COBERTURA POR TABLA (sitios de Chile con al menos 1 registro)"
$tables = @{
  "Ages.txt"=19; "Alteration.txt"=10; "Analytical_data.txt"=8; "Comments.txt"=9; "Conc_proc.txt"=9;
  "Districts.txt"=8; "Dups.txt"=5; "Groupings.txt"=8; "Holdings.txt"=8; "Land_status.txt"=9;
  "Materials.txt"=9; "Model.txt"=12; "Names.txt"=9; "Ore_control.txt"=9; "Orebody.txt"=26;
  "Other_dbs.txt"=12; "Ownership.txt"=15; "Physiography.txt"=15; "Production.txt"=17;
  "Production_detail.txt"=19; "Reporter.txt"=12; "Resource_detail.txt"=16; "Resources.txt"=22;
  "Rocks.txt"=16; "Structure.txt"=10; "Tectonic.txt"=9; "Workings.txt"=24
}
foreach ($t in ($tables.Keys | Sort-Object)) {
    $path = "$d\$t"
    if (-not (Test-Path $path)) { continue }
    $hdr = (Get-Header $path)
    $n = $hdr.Count
    $set = @{}; $cnt = 0
    $rr = [System.IO.File]::OpenText($path)
    $null = $rr.ReadLine()
    while ($null -ne ($line = $rr.ReadLine())) {
        $f = $line -split "`t"
        if ($f.Count -ne $n) { continue }
        $dep = $f[1].Trim('"')
        if ($CL.ContainsKey($dep)) { $cnt++; $set[$dep] = $true }
    }
    $rr.Close()
    $pct = [math]::Round(100.0 * $set.Count / $CL.Count, 1)
    "{0,-24} filas={1,7}  sitios={2,6}  ({3,5}% de Chile)" -f $t, $cnt, $set.Count, $pct
}
