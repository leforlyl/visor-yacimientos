# =============================================================================
#  Respaldo de las capas publicadas en ArcGIS Online -> GeoJSON
#
#  Por que existe: todas las capas del dashboard original viven en la
#  organizacion de ArcGIS Online de Geoinnova. Si caduca la licencia, se van
#  con ella. Este script las baja mientras siguen siendo publicas.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\03_exportar_arcgis.ps1
#         powershell ... -File scripts\03_exportar_arcgis.ps1 -SoloPuntos
#
#  Es REANUDABLE: si un .geojson ya existe y esta bien cerrado, lo salta.
#  Los incompletos (de una corrida cortada) los detecta y los rehace.
# =============================================================================

param(
    [switch]$SoloPuntos,          # omite los mapas geologicos (son gigantes)
    [switch]$Rehacer              # fuerza volver a bajar todo
)

$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$base = "https://services1.arcgis.com/Jv4ezovgAQ6StsZU/arcgis/rest/services"
$raiz     = Split-Path -Parent $PSScriptRoot
$outPunt  = Join-Path $raiz "datos_origen\arcgis_puntos"
$outGeo   = Join-Path $raiz "datos_origen\arcgis_geologia"
foreach ($p in @($outPunt, $outGeo)) { if (-not (Test-Path $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null } }

$PUNTOS = @(
    "Avance_Yacimientos",       # los 13.614 registros del Excel, publicados tal cual
    "Yacimientos_Chile",        # trae un campo ID que el Excel no tiene
    "Yacimientos_Argentina",
    "Yacimientos_Peru",         # campos INGEMMET: CD_PROY, UNIDAD, CATEGORIA, REF_WEB
    "Yacimientos_Peru_2",       # titular, unidad minera, tipo de mina
    "Yacimientos_Bolivia",      # UTM, tamano de deposito, ambiente geologico
    "Yacimientos_Australia"     # tonelaje Mt, edad Ma, alteracion, PDF de origen
)
# Pesados. Argentina 260 poligonos pero 47 MB; Peru ~1,2 GB; Australia 242.703.
$GEOLOGIA = @(
    "Mapa_Geologico_de_Argentina",
    "Mapa_Geologico_de_Bolivia",
    "Mapa_Geologico_de_Chile",
    "Mapa_Geologico_de_Peru",
    "Mapa_Geologico_Australia_Final"
)

$capas = if ($SoloPuntos) { $PUNTOS } else { $PUNTOS + $GEOLOGIA }

function Test-GeojsonCompleto([string]$ruta) {
    # un archivo cortado a la mitad no termina en "]}"
    if (-not (Test-Path $ruta)) { return $false }
    $fs = [IO.File]::OpenRead($ruta)
    try {
        if ($fs.Length -lt 20) { return $false }
        $fs.Seek(-8, 'End') | Out-Null
        $b = New-Object byte[] 8
        $fs.Read($b, 0, 8) | Out-Null
        return ([Text.Encoding]::ASCII.GetString($b)).TrimEnd() -match '\]\}$'
    } finally { $fs.Close() }
}

foreach ($lyr in $capas) {
    $out  = if ($GEOLOGIA -contains $lyr) { $outGeo } else { $outPunt }
    $dest = Join-Path $out "$lyr.geojson"

    if ((Test-Path $dest) -and -not $Rehacer) {
        if (Test-GeojsonCompleto $dest) {
            Write-Host ("SALTA (ya completo)  {0}  {1:N1} MB" -f $lyr, ((Get-Item $dest).Length/1MB))
            continue
        }
        Write-Host "INCOMPLETO, se rehace: $lyr" -ForegroundColor Yellow
        Remove-Item $dest -Force
    }

    try {
        $meta = Invoke-RestMethod -Uri "$base/$lyr/FeatureServer/0?f=json" -UseBasicParsing
        $cnt  = (Invoke-RestMethod -Uri "$base/$lyr/FeatureServer/0/query?where=1%3D1&returnCountOnly=true&f=json" -UseBasicParsing).count
        $page = [Math]::Min(2000, [int]$meta.maxRecordCount)
        if ($page -le 0) { $page = 1000 }
        Write-Host "== $lyr : $cnt registros, paginas de $page"

        $meta | ConvertTo-Json -Depth 20 | Set-Content -Path (Join-Path $out "$lyr._schema.json") -Encoding utf8

        $tmp = "$dest.parcial"
        $sw = New-Object IO.StreamWriter($tmp, $false, (New-Object Text.UTF8Encoding($false)))
        $sw.Write('{"type":"FeatureCollection","features":[')
        $primero = $true
        $offset = 0
        $fallos = 0
        while ($offset -lt $cnt) {
            $url = "$base/$lyr/FeatureServer/0/query?where=1%3D1&outFields=*&returnGeometry=true" +
                   "&outSR=4326&geometryPrecision=6&resultOffset=$offset&resultRecordCount=$page&f=geojson"
            $ok = $false
            for ($try = 1; $try -le 4 -and -not $ok; $try++) {
                try {
                    $j = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 240).Content | ConvertFrom-Json
                    if ($null -ne $j.features) {
                        foreach ($f in $j.features) {
                            if (-not $primero) { $sw.Write(',') }
                            $sw.Write(($f | ConvertTo-Json -Depth 20 -Compress))
                            $primero = $false
                        }
                        $ok = $true
                    }
                } catch { Start-Sleep -Seconds (2 * $try) }
            }
            if (-not $ok) { $fallos++; Write-Host "   !! fallo en offset $offset" -ForegroundColor Red }
            $offset += $page
            if ($offset % 20000 -lt $page) { Write-Host "   $offset / $cnt" }
        }
        $sw.Write(']}')
        $sw.Close()

        if ($fallos -gt 0) {
            Write-Host "   $lyr quedo con $fallos paginas perdidas; se deja como .parcial" -ForegroundColor Yellow
        } else {
            Move-Item $tmp $dest -Force
            Write-Host ("   LISTO {0} -> {1:N2} MB" -f $lyr, ((Get-Item $dest).Length/1MB)) -ForegroundColor Green
        }
    } catch {
        Write-Host "   FALLO $lyr : $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "=== RESULTADO ==="
Get-ChildItem @($outPunt, $outGeo) -Filter *.geojson -ErrorAction SilentlyContinue |
  Sort-Object Name | ForEach-Object {
    $estado = if (Test-GeojsonCompleto $_.FullName) { "ok" } else { "INCOMPLETO" }
    "{0,-38} {1,9:N2} MB  {2}" -f $_.Name, ($_.Length/1MB), $estado
}
