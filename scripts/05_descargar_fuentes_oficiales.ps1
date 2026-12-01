# =============================================================================
#  Descarga las fuentes OFICIALES de Brasil, Colombia y Uruguay
#
#  Reemplazan a los puntos de USGS MRDS de esos tres paises, que estan
#  congelados desde 2011. Los otros tres paises de MRDS (Ecuador, Paraguay,
#  Venezuela) se quedan en MRDS porque no existe una fuente abierta mejor.
#
#    Brasil    Servico Geologico do Brasil (SGB, ex CPRM), WFS de GeoSGB.
#              Se filtra por importancia (Deposito / Ocorrencia) y se piden
#              solo 11 campos: la capa completa trae 36.484 registros y 35
#              campos, y eso haria inmanejable el visor.
#    Colombia  Servicio Geologico Colombiano, Mapa Metalogenico 2022,
#              ArcGIS REST. 1.695 depositos.
#    Uruguay   DINAMIGE, shapefile de descarga directa. La tabla viene
#              desnormalizada (una fila por padron y por sustancia); aqui se
#              agrupa por ficha.
#
#  Este script SOLO baja y deja GeoJSON crudo en datos_origen\oficiales\, con
#  los nombres de campo tal como vienen del origen. El mapeo al modelo del
#  visor lo hace scripts\01_generar_datos.ps1, que no necesita red.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\05_descargar_fuentes_oficiales.ps1
#         ... -Solo br          (o co, o uy)
#         ... -Rehacer          (vuelve a bajar aunque el archivo ya exista)
#
#  NOTA: este .ps1 no lleva ni una tilde a proposito. PowerShell 5.1 lee los
#  .ps1 sin BOM como ANSI y corrompe los acentos. Los dos literales acentuados
#  que el filtro de Brasil necesita se arman con [char] mas abajo.
# =============================================================================

param(
    [ValidateSet("br","co","uy","todo")] [string]$Solo = "todo",
    [switch]$Rehacer
)

$ErrorActionPreference = "Stop"
$ProgressPreference    = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$raiz = Split-Path -Parent $PSScriptRoot
$dir  = Join-Path $raiz "datos_origen\oficiales"
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

# ---------------------------------------------------------------- utilidades

function Escribir-Geojson([string]$ruta, $features, [string]$nombre) {
    # Se escribe a .parcial y solo al final se renombra: si la descarga se corta
    # no queda un GeoJSON truncado que parezca bueno (nos paso con ArcGIS).
    #
    # Cada feature va en SU PROPIA LINEA. Sigue siendo JSON valido (entre los
    # elementos de un array se admite cualquier espacio en blanco), pero permite
    # que el script 01 lo lea linea por linea. Importa: ConvertFrom-Json de
    # PowerShell 5.1 tarda varios minutos con un archivo de 7 MB de una sola vez,
    # y en cambio parsear 19.000 lineas sueltas toma segundos.
    $tmp = "$ruta.parcial"
    $enc = New-Object Text.UTF8Encoding($false)      # sin BOM: el BOM rompe JSON.parse
    $sw  = New-Object IO.StreamWriter($tmp, $false, $enc)
    $sw.Write('{"type":"FeatureCollection","name":"' + $nombre + '","crs":{"type":"name","properties":{"name":"urn:ogc:def:crs:OGC:1.3:CRS84"}},"features":[')
    $primero = $true
    foreach ($f in $features) {
        if (-not $primero) { $sw.Write(',') }
        $sw.Write("`n")
        $sw.Write(($f | ConvertTo-Json -Depth 6 -Compress))
        $primero = $false
    }
    $sw.Write("`n]}")
    $sw.Close()
    if (Test-Path $ruta) { Remove-Item $ruta -Force }
    Rename-Item $tmp $ruta
    $kb = [math]::Round((Get-Item $ruta).Length / 1KB, 0)
    Write-Host ("     -> {0}  ({1} puntos, {2} KB)" -f (Split-Path $ruta -Leaf), $features.Count, $kb)
}

function Punto($lon, $lat, $props) {
    return [ordered]@{
        type     = "Feature"
        geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
        properties = $props
    }
}

# Coordenada utilizable? Los tres origenes traen basura de distinto tipo:
# el SGC devuelve NaN cuando el registro no tiene geometria, y el shapefile de
# DINAMIGE usa -1.79e308 (el centinela "sin dato" del formato shapefile).
function CoordValida($lon, $lat) {
    foreach ($v in @($lon, $lat)) {
        if ($null -eq $v) { return $false }
        $d = 0.0
        if (-not [double]::TryParse("$v", [Globalization.NumberStyles]::Float,
                [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $false }
        if ([double]::IsNaN($d) -or [double]::IsInfinity($d)) { return $false }
        if ([math]::Abs($d) -gt 1e7) { return $false }
    }
    if ([double]$lat -lt -90 -or [double]$lat -gt 90)   { return $false }
    if ([double]$lon -lt -180 -or [double]$lon -gt 180) { return $false }
    return $true
}

# Inversa de UTM (Transverse Mercator) sobre WGS84. La necesita Uruguay: su
# shapefile viene en UTM 21S y el visor trabaja en grados.
# El nombre va SIN guion a proposito: con guion PowerShell lo trata como cmdlet
# e intenta leer el argumento "-57.0" como nombre de parametro.
function Utm2Geo([double]$E, [double]$N, [double]$lon0deg, [bool]$sur) {
    $a = 6378137.0; $f = 1/298.257223563; $k0 = 0.9996
    $e2 = $f*(2-$f); $ep2 = $e2/(1-$e2)
    $x = $E - 500000.0
    $y = if ($sur) { $N - 10000000.0 } else { $N }
    $M  = $y/$k0
    $e1 = (1-[math]::Sqrt(1-$e2))/(1+[math]::Sqrt(1-$e2))
    $mu = $M/($a*(1-$e2/4-3*$e2*$e2/64-5*[math]::Pow($e2,3)/256))
    $phi1 = $mu + (3*$e1/2-27*[math]::Pow($e1,3)/32)*[math]::Sin(2*$mu) `
                + (21*$e1*$e1/16-55*[math]::Pow($e1,4)/32)*[math]::Sin(4*$mu) `
                + (151*[math]::Pow($e1,3)/96)*[math]::Sin(6*$mu)
    $s = [math]::Sin($phi1); $c = [math]::Cos($phi1); $t = [math]::Tan($phi1)
    $C1 = $ep2*$c*$c; $T1 = $t*$t
    $N1 = $a/[math]::Sqrt(1-$e2*$s*$s)
    $R1 = $a*(1-$e2)/[math]::Pow(1-$e2*$s*$s,1.5)
    $D  = $x/($N1*$k0)
    $lat = $phi1 - ($N1*$t/$R1)*($D*$D/2 - (5+3*$T1+10*$C1-4*$C1*$C1-9*$ep2)*[math]::Pow($D,4)/24 `
         + (61+90*$T1+298*$C1+45*$T1*$T1-252*$ep2-3*$C1*$C1)*[math]::Pow($D,6)/720)
    $lon = ($D - (1+2*$T1+$C1)*[math]::Pow($D,3)/6 `
         + (5-2*$C1+28*$T1-3*$C1*$C1+8*$ep2+24*$T1*$T1)*[math]::Pow($D,5)/120)/$c
    # Cada elemento va entre parentesis: en PowerShell la coma liga MAS fuerte
    # que el "+", asi que @(a, b + c) se evaluaria como (a, b) + c.
    return @( ($lat*180/[math]::PI), ($lon0deg + $lon*180/[math]::PI) )
}

# ------------------------------------------------------------------- BRASIL
function Bajar-Brasil {
    $destino = Join-Path $dir "br_sgb.geojson"
    if ((Test-Path $destino) -and -not $Rehacer) { Write-Host "  Brasil: ya existe, se omite (usa -Rehacer para rebajarlo)"; return }

    Write-Host "  Brasil: Servico Geologico do Brasil (WFS GeoSGB)..."
    $base = "https://geoservicos.sgb.gov.br/geoserver/wfs"
    $capa = "geosgb:ocorrencias_recursos_minerais"

    # Los 12 campos que usa el visor, de los 35 que trae la capa.
    # metodo_geoposicionamento va porque es la unica declaracion de exactitud
    # que da el origen ("GPS Manual", "Levantamento em carta 1:250.000"...).
    # Vale mas que estimar metros a partir de los decimales, que aqui mentiria.
    $campos = "id_ocorrencia,toponimia,uf,municipio,substancias," +
              "status_economico,situacao_mina,importancia,provincia," +
              "rochas_hospedeiras,morfologia,metodo_geoposicionamento,geom"

    # 'Deposito' y 'Ocorrencia' con sus tildes, armadas por codigo de caracter
    # para no escribir acentos en este .ps1 (ver nota de la cabecera).
    $dep = "Dep" + [char]0x00F3 + "sito"       # Deposito
    $oco = "Ocorr" + [char]0x00EA + "ncia"     # Ocorrencia
    $cql = [uri]::EscapeDataString("importancia IN ('$dep','$oco')")

    $features = New-Object Collections.ArrayList
    $sinCoord = 0
    $pagina = 5000
    $i = 0
    while ($true) {
        $url = "$base`?service=WFS&version=2.0.0&request=GetFeature&typeNames=$capa" +
               "&outputFormat=application/json&count=$pagina&startIndex=$i" +
               "&propertyName=$campos&CQL_FILTER=$cql"
        $j = Invoke-RestMethod $url -TimeoutSec 600
        if ($i -eq 0) { Write-Host ("     el servidor declara {0} registros que pasan el filtro" -f $j.numberMatched) }
        if ($null -eq $j.features -or $j.features.Count -eq 0) { break }
        foreach ($ft in $j.features) {
            if ($null -eq $ft.geometry -or $null -eq $ft.geometry.coordinates) { $sinCoord++; continue }
            if (-not (CoordValida $ft.geometry.coordinates[0] $ft.geometry.coordinates[1])) { $sinCoord++; continue }
            $p = $ft.properties
            $props = [ordered]@{}
            foreach ($n in @("id_ocorrencia","toponimia","uf","municipio","substancias",
                             "status_economico","situacao_mina","importancia","provincia",
                             "rochas_hospedeiras","morfologia","metodo_geoposicionamento")) {
                $v = $p.$n
                if ($null -ne $v -and "$v".Trim() -ne "") { $props[$n] = "$v".Trim() }
            }
            [void]$features.Add((Punto $ft.geometry.coordinates[0] $ft.geometry.coordinates[1] $props))
        }
        Write-Host ("     {0} puntos..." -f $features.Count)
        if ($j.features.Count -lt $pagina) { break }
        $i += $pagina
    }
    if ($sinCoord -gt 0) { Write-Host ("     {0} descartados por coordenada inutilizable" -f $sinCoord) -ForegroundColor Yellow }
    Escribir-Geojson $destino $features "br_sgb"
}

# ----------------------------------------------------------------- COLOMBIA
function Bajar-Colombia {
    $destino = Join-Path $dir "co_sgc.geojson"
    if ((Test-Path $destino) -and -not $Rehacer) { Write-Host "  Colombia: ya existe, se omite (usa -Rehacer para rebajarlo)"; return }

    Write-Host "  Colombia: Servicio Geologico Colombiano (Mapa Metalogenico 2022)..."
    $base = "https://srvags.sgc.gov.co/arcgis/rest/services/Mapa_Metalogenico_2022/" +
            "Mapa_Metalogenico_Colombia_2022/MapServer/1700/query"
    # OBJECTID va como respaldo del identificador: 45 registros del SGC no traen
    # CODIGO_DEPOSITO y sin esto todos terminaban compartiendo el mismo id.
    $campos = @("OBJECTID","CODIGO_DEPOSITO","ID_NOM_DEP","IG_EST","IG_DEP","IG_MUN",
                "D_PR_PAL1","D_PR_PAL2","D_PR_PAL3",
                "D_MI_PAL1","D_MI_PAL2","D_MI_PAL3",
                "D_CLAS_DEP","D_TIP_DEP1","D_ED_ERA","D_ED_PER",
                "R_RO_HUES","R_TIP_ROC","REF_DEP2022")

    $features = New-Object Collections.ArrayList
    $sinCoord = New-Object Collections.ArrayList
    $pagina = 500        # el servicio declara maxRecordCount = 1000
    $off = 0
    while ($true) {
        $url = "$base`?where=1%3D1&outFields=" + ($campos -join ',') +
               "&returnGeometry=true&outSR=4326&resultOffset=$off&resultRecordCount=$pagina&f=json"
        $j = Invoke-RestMethod $url -TimeoutSec 600
        if ($null -eq $j.features -or $j.features.Count -eq 0) { break }
        foreach ($ft in $j.features) {
            $a = $ft.attributes
            if ($null -eq $ft.geometry -or -not (CoordValida $ft.geometry.x $ft.geometry.y)) {
                [void]$sinCoord.Add("$($a.CODIGO_DEPOSITO) $($a.ID_NOM_DEP)")
                continue
            }
            $props = [ordered]@{}
            foreach ($n in $campos) {
                $v = $a.$n
                if ($null -eq $v) { continue }
                $v = "$v".Trim()
                # el SGC usa el literal "Sin informacion" en vez de dejar vacio
                if ($v -eq "" -or $v -match '^(?i)sin[ _]informaci') { continue }
                $props[$n] = $v
            }
            [void]$features.Add((Punto $ft.geometry.x $ft.geometry.y $props))
        }
        Write-Host ("     {0} puntos..." -f $features.Count)
        if ($j.features.Count -lt $pagina) { break }
        $off += $pagina
    }
    foreach ($x in $sinCoord) { Write-Host ("     sin coordenada, descartado: {0}" -f $x) -ForegroundColor Yellow }
    Escribir-Geojson $destino $features "co_sgc"
}

# ------------------------------------------------------------------ URUGUAY
function Bajar-Uruguay {
    $destino = Join-Path $dir "uy_dinamige.geojson"
    if ((Test-Path $destino) -and -not $Rehacer) { Write-Host "  Uruguay: ya existe, se omite (usa -Rehacer para rebajarlo)"; return }

    Write-Host "  Uruguay: DINAMIGE (shapefile GeoMinera)..."
    $zip = Join-Path $env:TEMP "uy_geominera.zip"
    $ext = Join-Path $env:TEMP "uy_geominera"
    Invoke-WebRequest "https://visualizadorgeominero.dinamige.gub.uy/shapefiles/GeoMinera_Dinamige.zip" `
        -OutFile $zip -UseBasicParsing -TimeoutSec 600
    if (Test-Path $ext) { Remove-Item $ext -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $ext)

    $shp = Get-ChildItem $ext -Recurse -Filter "*.shp" | Select-Object -First 1
    $dbf = [IO.Path]::ChangeExtension($shp.FullName, ".dbf")
    $cpg = [IO.Path]::ChangeExtension($shp.FullName, ".cpg")

    # --- codificacion del DBF. El de DINAMIGE declara UTF-8; si algun dia
    #     cambia, el .cpg manda. Leerlo como cp1252 produce mojibake.
    $codif = [Text.Encoding]::GetEncoding(1252)
    if (Test-Path $cpg) {
        $c = ([IO.File]::ReadAllText($cpg)).Trim()
        if ($c -match '(?i)utf-?8') { $codif = New-Object Text.UTF8Encoding($false) }
    }

    # --- DBF: cabecera y campos
    $fd = [IO.File]::OpenRead($dbf); $bd = New-Object IO.BinaryReader($fd)
    $null = $bd.ReadBytes(4)
    $nRec = $bd.ReadInt32(); $hLen = $bd.ReadInt16(); $rLen = $bd.ReadInt16()
    $fd.Seek(32,'Begin') | Out-Null
    $campos = @()
    while ($true) {
        $b = $bd.ReadByte()
        if ($b -eq 0x0D) { break }
        $r = $bd.ReadBytes(31)
        $campos += [pscustomobject]@{
            Nombre = ([Text.Encoding]::ASCII.GetString(@($b)+$r[0..9])).Trim([char]0).Trim()
            Largo  = [int]$r[15]
        }
    }
    # Importante: los largos del DBF son en BYTES, no en caracteres. Con UTF-8
    # hay que cortar el array de bytes y recien ahi decodificar cada campo.
    $fd.Seek($hLen,'Begin') | Out-Null
    $filas = New-Object Collections.ArrayList
    for ($i = 0; $i -lt $nRec; $i++) {
        $raw = $bd.ReadBytes($rLen)
        $off = 1                                     # el primer byte es la marca de borrado
        $h = @{}
        foreach ($c in $campos) {
            $h[$c.Nombre] = ($codif.GetString($raw, $off, $c.Largo)).Trim()
            $off += $c.Largo
        }
        [void]$filas.Add($h)
    }
    $bd.Close(); $fd.Close()

    # --- SHP: puntos en UTM 21S (lo dice el .prj). Se usa la geometria y no
    #     los campos Long_WGS84 / Lat_WGS84 del DBF, que vienen como texto con
    #     coma decimal y SIN SIGNO (dicen 56 donde corresponde -56).
    $fs = [IO.File]::OpenRead($shp.FullName); $bs = New-Object IO.BinaryReader($fs)
    $fs.Seek(100,'Begin') | Out-Null
    $geo = New-Object Collections.ArrayList
    while ($fs.Position -lt $fs.Length) {
        $null = $bs.ReadBytes(8)                     # cabecera de registro
        $tipo = $bs.ReadInt32()
        if ($tipo -ne 1) { break }                   # 1 = punto
        $x = $bs.ReadDouble(); $y = $bs.ReadDouble()
        [void]$geo.Add(@($x,$y))
    }
    $bs.Close(); $fs.Close()
    if ($geo.Count -ne $filas.Count) {
        throw "El shapefile de Uruguay trae $($geo.Count) geometrias y $($filas.Count) filas de tabla. No cuadran."
    }

    # --- agrupar por ficha: la tabla viene desnormalizada (una fila por padron
    #     y por sustancia), asi que 973 filas son 417 fichas reales.
    $fichas = @{}
    $malas  = @{}
    for ($i = 0; $i -lt $filas.Count; $i++) {
        $f = $filas[$i]
        $num = $f["FichaNum"]
        if ([string]::IsNullOrWhiteSpace($num)) { continue }
        if ($malas.ContainsKey($num)) { continue }
        if (-not $fichas.ContainsKey($num)) {
            # El shapefile marca "sin dato" con -1.79e308 (el minimo de un double).
            # Hay que atajarlo ANTES de convertir: la inversa de UTM lo vuelve NaN.
            if ([math]::Abs($geo[$i][0]) -gt 1e7 -or [math]::Abs($geo[$i][1]) -gt 1e8) {
                $malas[$num] = "ficha $num ($($f['LocDes']), $($f['Departamen'])): sin coordenada en el shapefile"
                continue
            }
            $ll = Utm2Geo $geo[$i][0] $geo[$i][1] (-57.0) $true
            $fichas[$num] = [ordered]@{
                FichaNum   = $num
                lat        = $ll[0]
                lon        = $ll[1]
                Categoria  = $f["Categoria"]
                GrupoMiner = $f["GrupoMiner"]
                ClaseGenet = $f["ClaseGenet"]
                Departamen = $f["Departamen"]
                LocDes     = $f["LocDes"]
                Hoja50Mil  = $f["Hoja50Mil"]
                ResumenYac = $f["ResumenYac"]
                Sustancias = New-Object Collections.ArrayList
            }
        }
        $s = $f["Sustancia"]
        if ($s -ne "" -and -not $fichas[$num].Sustancias.Contains($s)) { [void]$fichas[$num].Sustancias.Add($s) }
    }

    $features = New-Object Collections.ArrayList
    foreach ($k in ($fichas.Keys | Sort-Object { [int]$_ })) {
        $v = $fichas[$k]
        $props = [ordered]@{ FichaNum = $v.FichaNum }
        foreach ($n in @("Categoria","GrupoMiner","ClaseGenet","Departamen","LocDes","Hoja50Mil","ResumenYac")) {
            if ($v.$n -ne "") { $props[$n] = $v.$n }
        }
        if ($v.Sustancias.Count -gt 0) { $props["Sustancias"] = ($v.Sustancias -join ', ') }
        [void]$features.Add((Punto $v.lon $v.lat $props))
    }
    Write-Host ("     {0} filas de tabla -> {1} fichas" -f $filas.Count, $features.Count)
    foreach ($x in $malas.Values) { Write-Host ("     descartada: {0}" -f $x) -ForegroundColor Yellow }
    Escribir-Geojson $destino $features "uy_dinamige"
}

# --------------------------------------------------------------------- main
Write-Host ""
Write-Host "Descargando fuentes oficiales a datos_origen\oficiales\"
Write-Host ""
if ($Solo -eq "todo" -or $Solo -eq "br") { Bajar-Brasil }
if ($Solo -eq "todo" -or $Solo -eq "co") { Bajar-Colombia }
if ($Solo -eq "todo" -or $Solo -eq "uy") { Bajar-Uruguay }
Write-Host ""
Write-Host "LISTO. Ahora corre scripts\01_generar_datos.ps1 para regenerar el visor." -ForegroundColor Green
Write-Host ""
Write-Host "Licencias: SEGEMAR publica bajo CC BY 4.0, pero las condiciones de SGB," -ForegroundColor Yellow
Write-Host "SGC y DINAMIGE NO estan verificadas. Revisalas antes de republicar estos" -ForegroundColor Yellow
Write-Host "datos en una pagina publica." -ForegroundColor Yellow
