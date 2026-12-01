$ErrorActionPreference = "Stop"
$c = "C:\Users\alefo\AppData\Local\Temp\claude\C--Users-alefo-OneDrive-Documents-Proyecto-Visor\0cbf3b5e-9124-4538-bc9d-701da810fefe\scratchpad\xlsx\01_Consolidado.csv"
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$data = Import-Csv $c -Delimiter ';' -Encoding UTF8

function Num([string]$v) {
    if ($null -eq $v) { return $null }
    $v = $v.Trim(); if ($v -eq "") { return $null }
    $v = $v -replace ',', '.'
    $d = 0.0
    if ([double]::TryParse($v, [System.Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $d }
    return $null
}

"=== A. TIPO DE YACIMIENTO x PAIS ==="
$t = @{}
foreach ($r in $data) {
    $k = ($r."Tipo de yacimiento").Trim(); if ($k -eq "") { $k = "(vacio)" }
    $p = $r.Pais.Trim()
    if (-not $t.ContainsKey($k)) { $t[$k] = @{} }
    if ($t[$k].ContainsKey($p)) { $t[$k][$p]++ } else { $t[$k][$p] = 1 }
}
"{0,-24} {1}" -f "TIPO", "detalle por pais"
foreach ($k in ($t.Keys | Sort-Object { -($t[$_].Values | Measure-Object -Sum).Sum })) {
    $det = ($t[$k].GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "  "
    "{0,-24} {1}" -f $k, $det
}
""

"=== B. ESTADO x PAIS ==="
$t = @{}
foreach ($r in $data) {
    $k = ($r.Estado).Trim(); if ($k -eq "") { $k = "(vacio)" }
    $p = $r.Pais.Trim()
    if (-not $t.ContainsKey($k)) { $t[$k] = @{} }
    if ($t[$k].ContainsKey($p)) { $t[$k][$p]++ } else { $t[$k][$p] = 1 }
}
foreach ($k in ($t.Keys | Sort-Object { -($t[$_].Values | Measure-Object -Sum).Sum })) {
    $det = ($t[$k].GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "  "
    "{0,-24} {1}" -f $k, $det
}
""

"=== C. SUBTIPO MODELO x PAIS (agregado) ==="
$t = @{}
foreach ($r in $data) {
    $k = ($r."Subtipo modelo").Trim()
    $cat = if ($k -eq "") { "(vacio)" } elseif ($k -eq "Sin Información") { "Sin Información" } else { "con modelo real" }
    $p = $r.Pais.Trim()
    if (-not $t.ContainsKey($cat)) { $t[$cat] = @{} }
    if ($t[$cat].ContainsKey($p)) { $t[$cat][$p]++ } else { $t[$cat][$p] = 1 }
}
foreach ($k in $t.Keys) {
    $det = ($t[$k].GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "  "
    "{0,-20} {1}" -f $k, $det
}
""

"=== D. MINERALES PRINCIPALES x PAIS ==="
foreach ($g in ($data | Group-Object Pais | Sort-Object Count -Descending)) {
    $n = ($g.Group | Where-Object { ($_."Minerales Principales").Trim() -ne "" }).Count
    "{0,-14} {1,6} / {2,6}  ({3,5}%)" -f $g.Name, $n, $g.Count, [math]::Round(100.0*$n/$g.Count,1)
}
""

"=== E. RECURSO: clasificacion del contenido ==="
$elem = @("Cu","Au","Ag","Fe","Pb","Zn","Mo","Mn","W","Sb","Ni","Co","Cr","As","V","Cd","Sn","Hg","U","Li","B","Ti","Bi","Te","Se","Al","K","Na","Mg","Ca","S","P","I","Re","Pt","Pd","Zr","Nb","Ta","REE")
$catCount = @{ "solo elementos"=0; "no elemental"=0; "vacio"=0 }
$noElem = @{}
foreach ($r in $data) {
    $v = ($r.Recurso).Trim()
    if ($v -eq "") { $catCount["vacio"]++; continue }
    $partes = $v -split '[,\-/()]' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }
    $todos = $true
    foreach ($p in $partes) { if ($elem -notcontains $p) { $todos = $false; break } }
    if ($todos) { $catCount["solo elementos"]++ }
    else {
        $catCount["no elemental"]++
        if ($noElem.ContainsKey($v)) { $noElem[$v]++ } else { $noElem[$v] = 1 }
    }
}
$catCount.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0,-18} {1,6}" -f $_.Key, $_.Value }
"--- valores NO elementales mas frecuentes (mezcla de conceptos) ---"
$noElem.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 25 | ForEach-Object { "   {0,-38} {1,5}" -f $_.Key, $_.Value }
"valores no elementales distintos = $($noElem.Count)"
""

"=== F. DUPLICADOS excluyendo SIN NOMBRE / S/N ==="
$named = $data | Where-Object { $n = ($_."Nombre Yacimiento").Trim().ToUpper(); $n -ne "" -and $n -ne "SIN NOMBRE" -and $n -ne "S/N" }
"filas con nombre util = $($named.Count)  (sin nombre util = $($data.Count - $named.Count))"
$g = $named | Group-Object { ($_.Pais).Trim().ToUpper() + "|" + ($_."Nombre Yacimiento").Trim().ToUpper() } | Where-Object { $_.Count -gt 1 }
"grupos nombre+pais repetido = $($g.Count) ; filas excedentes = $((($g | Measure-Object Count -Sum).Sum) - $g.Count)"
"--- de esos grupos, cuantos estan a mas de 5 km entre si (probablemente sitios distintos con el mismo nombre) ---"
$mismoNombreLejos = 0; $mismoNombreCerca = 0
foreach ($grp in $g) {
    $pts = @()
    foreach ($r in $grp.Group) { $la = Num $r."Latitud (Y)"; $lo = Num $r."Longitud (X)"; if ($null -ne $la -and $null -ne $lo) { $pts += ,@($la,$lo) } }
    if ($pts.Count -lt 2) { continue }
    $maxd = 0.0
    for ($i=0; $i -lt $pts.Count; $i++) {
        for ($j=$i+1; $j -lt $pts.Count; $j++) {
            $dy = ($pts[$j][0]-$pts[$i][0])*111320
            $dx = ($pts[$j][1]-$pts[$i][1])*111320*[math]::Cos($pts[$i][0]*[math]::PI/180)
            $d = [math]::Sqrt($dy*$dy+$dx*$dx)
            if ($d -gt $maxd) { $maxd = $d }
        }
    }
    if ($maxd -gt 5000) { $mismoNombreLejos++ } else { $mismoNombreCerca++ }
}
"   mismo nombre, todos dentro de 5 km  = $mismoNombreCerca  (candidatos a duplicado real)"
"   mismo nombre, separados >5 km       = $mismoNombreLejos  (homonimos, sitios distintos)"
""

"=== G. DUPLICADOS ESPACIALES (<250 m) dentro de la propia base ==="
$pts = @()
$idx = 0
foreach ($r in $data) {
    $idx++
    $la = Num $r."Latitud (Y)"; $lo = Num $r."Longitud (X)"
    if ($null -eq $la -or $null -eq $lo -or ($la -eq 0 -and $lo -eq 0)) { continue }
    if ($la -eq 0 -or $lo -eq 0) { continue }
    $pts += [PSCustomObject]@{ i=$idx; la=$la; lo=$lo; nom=($r."Nombre Yacimiento").Trim(); pais=$r.Pais.Trim() }
}
"puntos validos = $($pts.Count)"
$cell = 0.0025   # ~275 m
$grid = @{}
foreach ($p in $pts) {
    $k = "$([math]::Floor($p.la/$cell))|$([math]::Floor($p.lo/$cell))"
    if (-not $grid.ContainsKey($k)) { $grid[$k] = New-Object System.Collections.ArrayList }
    $null = $grid[$k].Add($p)
}
$pares = 0
$ejemplos = New-Object System.Collections.ArrayList
foreach ($k in $grid.Keys) {
    $parts = $k -split '\|'
    $gx = [int]$parts[0]; $gy = [int]$parts[1]
    $cand = New-Object System.Collections.ArrayList
    for ($a=-1; $a -le 1; $a++) { for ($b=-1; $b -le 1; $b++) {
        $kk = "$($gx+$a)|$($gy+$b)"
        if ($grid.ContainsKey($kk)) { $null = $cand.AddRange($grid[$kk]) }
    } }
    foreach ($p in $grid[$k]) {
        foreach ($q in $cand) {
            if ($q.i -le $p.i) { continue }
            $dy = ($q.la-$p.la)*111320
            $dx = ($q.lo-$p.lo)*111320*[math]::Cos($p.la*[math]::PI/180)
            $d = [math]::Sqrt($dy*$dy+$dx*$dx)
            if ($d -lt 250) {
                $pares++
                if ($ejemplos.Count -lt 15) { $null = $ejemplos.Add(("{0,-30} <-> {1,-30} {2,6:N0} m  [{3}]" -f $p.nom, $q.nom, $d, $p.pais)) }
            }
        }
    }
}
"pares de registros a menos de 250 m entre si = $pares"
$ejemplos | ForEach-Object { "   $_" }
""

"=== H. PREVIEW: solape espacial con MRDS (Chile) ==="
$mrds = Import-Csv "C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS\SouthAmerica\MRDS_SouthAmerica_master.csv" | Where-Object { $_.country -eq 'Chile' }
$mp = @()
foreach ($m in $mrds) {
    $la = Num $m.latitude; $lo = Num $m.longitude
    if ($null -ne $la -and $null -ne $lo) { $mp += [PSCustomObject]@{ la=$la; lo=$lo; nom=$m.name } }
}
"puntos MRDS Chile = $($mp.Count)"
$mgrid = @{}
$mcell = 0.01
foreach ($p in $mp) {
    $k = "$([math]::Floor($p.la/$mcell))|$([math]::Floor($p.lo/$mcell))"
    if (-not $mgrid.ContainsKey($k)) { $mgrid[$k] = New-Object System.Collections.ArrayList }
    $null = $mgrid[$k].Add($p)
}
foreach ($radio in @(250, 500, 1000)) {
    $hit = 0
    foreach ($p in ($pts | Where-Object { $_.pais -eq 'Chile' })) {
        $gx = [math]::Floor($p.la/$mcell); $gy = [math]::Floor($p.lo/$mcell)
        $found = $false
        for ($a=-1; $a -le 1 -and -not $found; $a++) { for ($b=-1; $b -le 1 -and -not $found; $b++) {
            $kk = "$([int]($gx+$a))|$([int]($gy+$b))"
            if (-not $mgrid.ContainsKey($kk)) { continue }
            foreach ($q in $mgrid[$kk]) {
                $dy = ($q.la-$p.la)*111320
                $dx = ($q.lo-$p.lo)*111320*[math]::Cos($p.la*[math]::PI/180)
                if ([math]::Sqrt($dy*$dy+$dx*$dx) -lt $radio) { $found = $true; break }
            }
        } }
        if ($found) { $hit++ }
    }
    $tot = ($pts | Where-Object { $_.pais -eq 'Chile' }).Count
    "radio {0,5} m -> {1,5} de {2} sitios chilenos tuyos tienen un punto MRDS cerca ({3}%)" -f $radio, $hit, $tot, [math]::Round(100.0*$hit/$tot,1)
}
