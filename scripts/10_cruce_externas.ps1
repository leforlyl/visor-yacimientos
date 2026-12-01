# =============================================================================
#  Cruce de las bases del USGS por tipo de deposito contra los puntos del visor
#
#  QUE HACE Y QUE NO HACE
#
#  NO toca el visor. Solo escribe un informe en docs\perfiles\ para que una
#  persona decida que hacer. Cruzar por cercania y nombre tiene margen de error
#  y nadie ha fijado todavia que distancia se acepta.
#
#  DE DONDE SALEN LOS DATOS
#
#  mrdata.usgs.gov publica una base por tipo de deposito, cada una con ley,
#  tonelaje y coordenadas. Se bajan con 10a_bajar_externas.ps1 a
#  datos_origen\externas\. Son del USGS, dominio publico.
#
#  OJO CON LAS FECHAS: son bases viejas, de 2008 y 2009 segun el tipo. No son
#  reservas actuales. Sirven para contrastar y para tapar huecos, no para
#  decir "hoy este yacimiento tiene tanto".
#
#  OJO CON EL dep_id: la base de porfidos trae una columna dep_id, pero es su
#  propio numero interno (286, 311), NO el dep_id de MRDS (de ocho digitos).
#  No sirve para cruzar directo, por eso se cruza por coordenada y nombre.
#
#  QUE SIGNIFICA CADA NUMERO
#
#  oreton es tonelaje de mineral en millones de toneladas, igual unidad que el
#  tonelaje_mt del visor. Comprobado contra casos conocidos: Chuquicamata
#  21.277 y El Teniente 20.731, que es el orden correcto para esos dos.
#  La base de lateritas separa recurso y reserva en columnas distintas, y ahi
#  se guarda cual es cual en la columna tipo_mt_ext.
#
#  Uso:  powershell -ExecutionPolicy Bypass -File scripts\10_cruce_externas.ps1
#        powershell ... -RadioM 1000
# =============================================================================
param(
    [double]$RadioM = 2000,
    [string]$Externas = ''
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
if ($Externas -eq '') { $Externas = Join-Path $raiz 'datos_origen\externas' }
$salida  = Join-Path $raiz 'docs\perfiles\cruce_externas.csv'
$resumen = Join-Path $raiz 'docs\perfiles\cruce_externas_resumen.csv'

if (-not (Test-Path $Externas)) { throw "falta '$Externas'; corre antes 10a_bajar_externas.ps1" }
$dirSalida = Split-Path $salida -Parent
if (-not (Test-Path $dirSalida)) { New-Item -ItemType Directory -Path $dirSalida -Force | Out-Null }

# --------------------------------------------------------------- utilidades
# El CSV va en ASCII puro: nada de acentos ni simbolos. Abrirlo en Excel o en
# QGIS con cp1252 y ver caracteres rotos ya costo tiempo antes.
$acentos = @{
    'a'='aaaaa'; 'e'='eeee'; 'i'='iiii'; 'o'='ooooo'; 'u'='uuuu'; 'n'='n'; 'c'='c'
}
function Ascii([string]$s) {
    if ($null -eq $s) { return '' }
    $n = $s.Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $n.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -eq [Globalization.UnicodeCategory]::NonSpacingMark) { continue }
        if ([int]$ch -lt 32 -or [int]$ch -gt 126) { [void]$sb.Append(' ') } else { [void]$sb.Append($ch) }
    }
    # las comas se van: el CSV es separado por comas y no vale la pena citar
    ($sb.ToString() -replace ',', ' ') -replace '\s+', ' '
}
function Clave([string]$s) {
    (Ascii $s).ToLowerInvariant() -replace '[^a-z0-9]', ''
}
function Num([string]$s) {
    $v = 0.0
    if ([double]::TryParse(($s + '').Trim(), [Globalization.NumberStyles]::Float,
                           [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $v }
    return $null
}
# Distancia en metros. Equirectangular, que a estas distancias no se distingue
# de la haversine y cuesta la mitad.
function DistM([double]$la1, [double]$lo1, [double]$la2, [double]$lo2) {
    $r = 6371000.0
    $p = [Math]::PI / 180.0
    $x = ($lo2 - $lo1) * $p * [Math]::Cos(($la1 + $la2) * 0.5 * $p)
    $y = ($la2 - $la1) * $p
    $r * [Math]::Sqrt($x * $x + $y * $y)
}

# ------------------------------------------------- 1. puntos del visor
Write-Host "1/4  leyendo los puntos del visor..."
$reCoord = [regex]'"coordinates":.(-?[0-9.]+),(-?[0-9.]+).'
$reId    = [regex]'"id":"([^"]*)"'
$reNom   = [regex]'"nombre":"([^"]*)"'
$rePais  = [regex]'"pais":"([^"]*)"'
$reFue   = [regex]'"fuente":"([^"]*)"'
$reTon   = [regex]'"tonelaje_mt":(-?[0-9.eE+]+)'

$pts = New-Object System.Collections.Generic.List[object]
# Rejilla de 0,25 grados para no comparar cada deposito contra 285 mil puntos.
$rejilla = @{}
function CeldaClave([double]$la, [double]$lo) {
    "{0}|{1}" -f [Math]::Floor($la * 4), [Math]::Floor($lo * 4)
}

foreach ($g in @('visor\datos\yacimientos.geojson',
                 'visor\datos\yacimientos_us.geojson',
                 'visor\datos\tonelaje_extra.geojson')) {
    $p = Join-Path $raiz $g
    if (-not (Test-Path $p)) { Write-Host ("     falta {0}, se sigue sin el" -f $g); continue }
    $n = 0
    $sr = New-Object System.IO.StreamReader($p)
    try {
        while (($l = $sr.ReadLine()) -ne $null) {
            $mc = $reCoord.Match($l)
            if (-not $mc.Success) { continue }
            $mi = $reId.Match($l)
            if (-not $mi.Success) { continue }
            $lon = [double]$mc.Groups[1].Value
            $lat = [double]$mc.Groups[2].Value
            $mt  = $reTon.Match($l)
            $o = [PSCustomObject]@{
                Id     = $mi.Groups[1].Value
                Nombre = $reNom.Match($l).Groups[1].Value
                Pais   = $rePais.Match($l).Groups[1].Value
                Fuente = $reFue.Match($l).Groups[1].Value
                Lat    = $lat
                Lon    = $lon
                Mt     = $(if ($mt.Success) { [double]$mt.Groups[1].Value } else { $null })
                Clave  = Clave $reNom.Match($l).Groups[1].Value
            }
            $pts.Add($o)
            $k = CeldaClave $lat $lon
            if (-not $rejilla.ContainsKey($k)) { $rejilla[$k] = New-Object System.Collections.Generic.List[object] }
            $rejilla[$k].Add($o)
            $n++
        }
    } finally { $sr.Close() }
    Write-Host ("     {0,-40} {1,8:N0} puntos" -f (Split-Path $g -Leaf), $n)
}
Write-Host ("     total en el indice: {0:N0}" -f $pts.Count)

# ------------------------------------------------- 2. depositos externos
Write-Host "2/4  leyendo las bases del USGS..."
# nombre de carpeta -> etiqueta y tipo de deposito
$BASES = @(
    @{ dir = 'porcu';     et = 'usgs_porfidos_cu';   desc = 'Porfidos de cobre' },
    @{ dir = 'vms';       et = 'usgs_vms';           desc = 'Sulfuros masivos volcanogenicos' },
    @{ dir = 'sedcu';     et = 'usgs_cu_sedim';      desc = 'Cobre sedimentario' },
    @{ dir = 'sedznpb';   et = 'usgs_znpb_sedim';    desc = 'Zinc y plomo sedimentario' },
    @{ dir = 'podchrome'; et = 'usgs_cromita';       desc = 'Cromita podiforme' },
    @{ dir = 'laterite';  et = 'usgs_ni_laterita';   desc = 'Lateritas de niquel y cobalto' }
)

$ext = New-Object System.Collections.Generic.List[object]
foreach ($b in $BASES) {
    $f = Join-Path $Externas ("{0}\{0}\main.csv" -f $b.dir)
    if (-not (Test-Path $f)) { $f = Join-Path $Externas ("{0}\main.csv" -f $b.dir) }
    if (-not (Test-Path $f)) { Write-Host ("     falta {0}, se salta" -f $b.dir); continue }
    $n = 0
    foreach ($row in (Import-Csv $f)) {
        $la = Num $row.latitude
        $lo = Num $row.longitude
        if ($null -eq $la -or $null -eq $lo) { continue }
        if ($la -eq 0 -and $lo -eq 0) { continue }

        # oreton en casi todas; lateritas separa recurso y reserva
        $mt = $null; $tipo = ''
        if ($row.PSObject.Properties.Name -contains 'oreton') {
            $mt = Num $row.oreton; $tipo = 'mineral (oreton)'
        }
        if ($null -eq $mt -and ($row.PSObject.Properties.Name -contains 'resrc_ton')) {
            $mt = Num $row.resrc_ton
            if ($null -ne $mt) { $tipo = 'recurso' + $(if (($row.resrc_std + '') -ne '') { ' ' + (Ascii $row.resrc_std) } else { '' }) }
        }
        if ($null -eq $mt -and ($row.PSObject.Properties.Name -contains 'reserv_ton')) {
            $mt = Num $row.reserv_ton
            if ($null -ne $mt) { $tipo = 'reserva' + $(if (($row.reserv_std + '') -ne '') { ' ' + (Ascii $row.reserv_std) } else { '' }) }
        }
        if ($null -eq $mt -or $mt -le 0) { continue }

        $ext.Add([PSCustomObject]@{
            Fuente = $b.et
            Nombre = $row.depname
            Pais   = $row.country
            Lat    = $la
            Lon    = $lo
            Mt     = $mt
            Tipo   = $tipo
            Clave  = Clave $row.depname
        })
        $n++
    }
    Write-Host ("     {0,-22} {1,6:N0} depositos con tonelaje" -f $b.desc, $n)
}
Write-Host ("     total externo: {0:N0}" -f $ext.Count)

# ------------------------------------------------- 3. cruce
Write-Host ("3/4  cruzando, radio {0:N0} m..." -f $RadioM)
$gradoLat = $RadioM / 111320.0
$filas = New-Object System.Collections.Generic.List[string]
$filas.Add('fuente_ext,nombre_ext,pais_ext,lat_ext,lon_ext,mt_ext,tipo_mt_ext,' +
           'id_visor,nombre_visor,pais_visor,fuente_visor,dist_m,calce_nombre,mt_visor,razon_mt,sugerencia')

$cuenta = @{ AGREGAR = 0; COMPLETAR = 0; COMPARAR = 0; REVISAR = 0 }
$porFuente = @{}
$inv = [Globalization.CultureInfo]::InvariantCulture

foreach ($e in $ext) {
    # celdas vecinas que puedan contener algo dentro del radio
    $dLat = $gradoLat
    $cosLat = [Math]::Max(0.15, [Math]::Cos($e.Lat * [Math]::PI / 180.0))
    $dLon = $gradoLat / $cosLat
    $la0 = [Math]::Floor(($e.Lat - $dLat) * 4); $la1 = [Math]::Floor(($e.Lat + $dLat) * 4)
    $lo0 = [Math]::Floor(($e.Lon - $dLon) * 4); $lo1 = [Math]::Floor(($e.Lon + $dLon) * 4)

    $mejor = $null; $mejorD = [double]::MaxValue; $mejorCalce = ''
    for ($a = $la0; $a -le $la1; $a++) {
        for ($o = $lo0; $o -le $lo1; $o++) {
            $k = "{0}|{1}" -f $a, $o
            if (-not $rejilla.ContainsKey($k)) { continue }
            foreach ($p in $rejilla[$k]) {
                $d = DistM $e.Lat $e.Lon $p.Lat $p.Lon
                if ($d -gt $RadioM) { continue }
                # el nombre manda sobre la distancia: un calce exacto a 1.800 m
                # vale mas que un desconocido a 50 m
                $calce = 'no'
                if ($p.Clave.Length -gt 2 -and $e.Clave.Length -gt 2) {
                    if ($p.Clave -eq $e.Clave) { $calce = 'exacto' }
                    elseif ($p.Clave.Contains($e.Clave) -or $e.Clave.Contains($p.Clave)) { $calce = 'parcial' }
                }
                $rank = $(switch ($calce) { 'exacto' { 0 } 'parcial' { 1 } default { 2 } })
                $rankMejor = $(switch ($mejorCalce) { 'exacto' { 0 } 'parcial' { 1 } 'no' { 2 } default { 3 } })
                if ($rank -lt $rankMejor -or ($rank -eq $rankMejor -and $d -lt $mejorD)) {
                    $mejor = $p; $mejorD = $d; $mejorCalce = $calce
                }
            }
        }
    }

    $sug = ''
    if ($null -eq $mejor) {
        $sug = 'AGREGAR'
    } elseif ($mejorCalce -eq 'no') {
        $sug = 'REVISAR'
    } elseif ($null -eq $mejor.Mt) {
        $sug = 'COMPLETAR'
    } else {
        $sug = 'COMPARAR'
    }
    $cuenta[$sug]++
    if (-not $porFuente.ContainsKey($e.Fuente)) { $porFuente[$e.Fuente] = @{ AGREGAR=0; COMPLETAR=0; COMPARAR=0; REVISAR=0 } }
    $porFuente[$e.Fuente][$sug]++

    # Razon entre el tonelaje externo y el nuestro. Va con cuatro cifras
    # significativas y NO redondeada a dos decimales: con dos, todo caso en que
    # el nuestro es mucho mayor (Mocoa, 283 contra 589.000) salia como "0" y se
    # perdia justo la diferencia que interesa ver.
    $razon = ''
    if ($null -ne $mejor -and $null -ne $mejor.Mt -and $mejor.Mt -gt 0) {
        $razon = ($e.Mt / $mejor.Mt).ToString('G4', $inv)
    }

    $filas.Add(( '{0},{1},{2},{3},{4},{5},{6},{7},{8},{9},{10},{11},{12},{13},{14},{15}' -f `
        $e.Fuente, (Ascii $e.Nombre), (Ascii $e.Pais),
        $e.Lat.ToString('0.#####', $inv), $e.Lon.ToString('0.#####', $inv),
        $e.Mt.ToString('0.###', $inv), $e.Tipo,
        $(if ($mejor) { $mejor.Id } else { '' }),
        $(if ($mejor) { Ascii $mejor.Nombre } else { '' }),
        $(if ($mejor) { Ascii $mejor.Pais } else { '' }),
        $(if ($mejor) { $mejor.Fuente } else { '' }),
        $(if ($mejor) { [math]::Round($mejorD).ToString($inv) } else { '' }),
        $(if ($mejor) { $mejorCalce } else { '' }),
        $(if ($mejor -and $null -ne $mejor.Mt) { $mejor.Mt.ToString('0.###', $inv) } else { '' }),
        $razon, $sug ))
}

# ------------------------------------------------- 4. escribir
Write-Host "4/4  escribiendo el informe..."
[IO.File]::WriteAllLines($salida, $filas, (New-Object Text.UTF8Encoding($false)))

$res = New-Object System.Collections.Generic.List[string]
$res.Add('fuente,agregar,completar,comparar,revisar,total')
foreach ($k in ($porFuente.Keys | Sort-Object)) {
    $c = $porFuente[$k]
    $t = $c.AGREGAR + $c.COMPLETAR + $c.COMPARAR + $c.REVISAR
    $res.Add(('{0},{1},{2},{3},{4},{5}' -f $k, $c.AGREGAR, $c.COMPLETAR, $c.COMPARAR, $c.REVISAR, $t))
}
[IO.File]::WriteAllLines($resumen, $res, (New-Object Text.UTF8Encoding($false)))

Write-Host ""
Write-Host ("  informe : {0}" -f $salida)
Write-Host ("  resumen : {0}" -f $resumen)
Write-Host ""
Write-Host ("  AGREGAR   (no hay punto nuestro cerca)          : {0,6:N0}" -f $cuenta.AGREGAR)
Write-Host ("  COMPLETAR (hay punto y esta sin tonelaje)       : {0,6:N0}" -f $cuenta.COMPLETAR)
Write-Host ("  COMPARAR  (hay punto y ya tiene tonelaje)       : {0,6:N0}" -f $cuenta.COMPARAR)
Write-Host ("  REVISAR   (hay punto cerca pero el nombre no calza): {0,6:N0}" -f $cuenta.REVISAR)
