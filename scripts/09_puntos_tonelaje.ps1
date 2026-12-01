# =============================================================================
#  Puntos que SOLO se ven con el filtro "Solo con tonelaje"
#
#  QUE PROBLEMA RESUELVE
#
#  El Excel 'MRDS_Tonelaje - Hoja 1.csv' trae 6.265 depositos con tonelaje,
#  pero el visor solo mostraba 3.879 de ellos. El resto falta por una razon
#  deliberada: en Chile, Peru, Bolivia, Argentina, Brasil, Colombia, Uruguay y
#  Australia el visor usa la fuente nacional y deja MRDS fuera, para no contar
#  dos veces el mismo yacimiento. El tonelaje viaja en la ficha de MRDS, asi
#  que se iba con ella. Son 1.806 depositos.
#
#  Este script los recupera, pero SIN meterlos en la base normal: van a un
#  archivo aparte marcado con "solo_ton":true, y el visor solo los suma cuando
#  se activa el modo "Solo con tonelaje". Con el modo apagado, la base sigue
#  siendo exactamente la de siempre y los contadores no se mueven.
#
#  POR QUE NO SE CONSTRUYEN LOS PUNTOS DESDE EL PROPIO EXCEL
#
#  Porque habria que traducir pais, asignar continente, mapear commodities y
#  normalizar el estado otra vez, y cualquier diferencia con el criterio del
#  script 07 daria puntos que se ven distintos al resto sin motivo. Se corre el
#  script 07 con -Excluir Antarctica, que entrega los mismos puntos por la
#  misma tuberia, y de ahi se saca lo que hace falta.
#
#  LO QUE NO SE AGREGA, Y POR QUE
#
#   - Los que ya estan en el visor (3.879). Ya llevan su tonelaje.
#   - Las fichas repetidas de un deposito que ya esta. MRDS parte el mismo
#     yacimiento en varias fichas; agregarlas seria dibujar dos puntos para una
#     sola mina. Se comparan GRUPOS de duplicados, no dep_id sueltos.
#   - Las filas cuyo recurso no es masa de mineral (kilos de metal, barriles,
#     litros de solucion). Sin un numero en Mt no pueden tener tamanyo.
#
#  AVISO QUE HAY QUE TENER PRESENTE
#
#  Estos puntos son de MRDS, congelado en 2011. Para Chile o Peru puede haber
#  un punto de MRDS al lado del punto de SERNAGEOMIN o INGEMMET para la misma
#  mina. No se fusionan porque cruzarlos por cercania y nombre tiene margen de
#  error y nadie ha decidido todavia que distancia se acepta. Por eso llevan
#  fuente "mrds" a la vista, y por eso solo aparecen en este modo.
#
#  Uso:  powershell -ExecutionPolicy Bypass -File scripts\09_puntos_tonelaje.ps1
# =============================================================================
param(
    [string]$DirMrds  = 'C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS',
    # GeoJSON de MRDS sin exclusiones. Si no se pasa o no existe, se genera en
    # la carpeta temporal y se borra al terminar: son 90 MB que no vale la pena
    # dejar en OneDrive.
    [string]$Completo = '',
    [double]$MtSospechoso = 10000
)

$ErrorActionPreference = 'Stop'
$raiz    = Split-Path $PSScriptRoot -Parent
$csvTon  = Join-Path $raiz 'MRDS_Tonelaje - Hoja 1.csv'
$geoBase = Join-Path $raiz 'visor\datos\yacimientos.geojson'
$geoUs   = Join-Path $raiz 'visor\datos\yacimientos_us.geojson'
$salida  = Join-Path $raiz 'visor\datos\tonelaje_extra.geojson'

# Mismos cortes que Enriquecer.E.NivelMt en enriquecer.cs. Si cambian alla,
# cambian aca: un punto del archivo extra tiene que verse igual que uno de la
# base con el mismo tonelaje.
function NivelMt([double]$mt) {
    if ($mt -le 0)   { return 0 }
    if ($mt -lt 1)   { return 1 }
    if ($mt -lt 10)  { return 2 }
    if ($mt -lt 100) { return 3 }
    if ($mt -lt 1000){ return 4 }
    return 5
}

# ---------------------------------------------------------------------------
#  COORDENADAS QUE CAEN EN OTRO CONTINENTE
#
#  Diez de los 1.729 puntos venian con la coordenada mal en el origen. Se
#  detectaron comparando cada punto con una caja generosa de su propio pais
#  (los ocho que entran aca), y se borran a pedido del usuario el 2026-11-10,
#  que vio dos de ellos en el mapa.
#
#  NO SE CORRIGEN, SE BORRAN. En ocho de los diez el error es el signo dado
#  vuelta y "arreglarlo" seria facil, pero seria yo decidiendo donde va un
#  yacimiento sin tener con que comprobarlo. Si alguien quiere recuperarlos,
#  el dato original esta intacto en MRDS y aca queda el dep_id.
#
#  Lo que esta mal en cada uno, medido contra la ubicacion publicada:
#    10182986 Wonarah (AU)          lon 14.03   cae en Namibia; la real es ~135.9 E
#    10183202 Big Bell (AU)         lat +27.33  cae en China; deberia ser -27.33
#    10183508 Darlot (AU)           lat +27.95  cae en China; deberia ser -27.95
#    10400132 Almacen (PE)          lon y lat con el signo cambiado
#    10400130 Aguila (PE)           lon y lat con el signo cambiado
#    10400138 Antapaccay (PE)       lon y lat con el signo cambiado
#    10400142 Cerro Negro (PE)      lon y lat con el signo cambiado
#    10400139 Canariaco (PE)        lon y lat con el signo cambiado
#    10133580 La Granja (PE)        lat +7.15   deberia ser negativa
#    10182217 La Cascajera Pesca (CO) lat -5.63 deberia ser positiva
#
#  Christmas Island (10134370 y 10305101) NO esta en esta lista: esta en el
#  oceano Indico de verdad y es territorio australiano, o sea que el punto
#  esta bien puesto aunque quede lejos del continente.
$COORD_MALA = @(
    '10182986', '10183202', '10183508',
    '10400132', '10400130', '10400138', '10400142', '10400139', '10133580',
    '10182217'
)

if (-not (Test-Path $csvTon))  { throw "falta '$csvTon'" }
if (-not (Test-Path $geoBase)) { throw "falta '$geoBase'; corre antes los scripts 01 y 08" }

# --------------------------------------------------------- 1. leer el Excel
Write-Host "1/4  leyendo el Excel de tonelaje..."
# Mismas unidades y mismo criterio que el script 08. Si cambian alla, cambian
# aca: son el mismo dato visto dos veces.
$UNID = @{ 'mt ore' = 1.0; 'mt' = 1.0; 'metric tons' = 1.0
           'short tons' = 0.907185; 'tons' = 0.907185 }

# El separador lo decide Windows al guardar desde Excel, no el script. Se
# detecta leyendo la cabecera; dar por hecho ';' ya costo una vez un visor
# entero sin Chile ni Argentina.
$cab = Get-Content $csvTon -TotalCount 1
$nComa = ([regex]::Matches($cab, ',')).Count
$nPyC  = ([regex]::Matches($cab, ';')).Count
$delim = if ($nPyC -gt $nComa) { ';' } else { ',' }
Write-Host ("     separador detectado: '{0}'" -f $delim)

$ton    = @{}   # dep_id -> datos del tonelaje
$grupo  = @{}   # dep_id -> clave del grupo de duplicados
$nFilas = 0; $desc = 0; $dudosas = 0
foreach ($f in (Import-Csv $csvTon -Delimiter $delim)) {
    $nFilas++
    $u = ($f.recurso_unidades + '').Trim().ToLowerInvariant()
    if (-not $UNID.ContainsKey($u)) { $desc++; continue }
    $t = 0.0
    if (-not [double]::TryParse($f.recurso_total_mrds, [Globalization.NumberStyles]::Float,
                                [Globalization.CultureInfo]::InvariantCulture, [ref]$t)) { $desc++; continue }
    if ($t -le 0) { $desc++; continue }

    $mt = $t * $UNID[$u] / 1e6
    $dud = ($mt -gt $MtSospechoso)
    if ($dud) { $dudosas++ }
    $anio = ''
    if ($f.recurso_anio -match '^\d{4}$') { $anio = $f.recurso_anio }

    $dep = ($f.dep_id + '').Trim()
    $reg = [PSCustomObject]@{ Mt = [math]::Round($mt, 3); Anio = $anio; Dudoso = $dud }
    $ton[$dep] = $reg
    # El grupo lo encabeza el dep_id de la fila; sus gemelos apuntan al mismo.
    $grupo[$dep] = $dep
    foreach ($d in (($f.dep_ids_dups_mrds + '') -split '[;, ]+')) {
        $d = $d.Trim()
        if ($d -eq '') { continue }
        if (-not $grupo.ContainsKey($d)) { $grupo[$d] = $dep }
        if (-not $ton.ContainsKey($d))   { $ton[$d]   = $reg }
    }
}
Write-Host ("     {0} filas, {1} descartadas por unidad o valor, {2} marcadas dudosas" -f $nFilas, $desc, $dudosas)

# ------------------------------------- 2. que grupos ya estan en el visor
Write-Host "2/4  viendo cuales ya estan en el visor..."
$reId = [regex]'"id":"MR-([0-9]+)"'
$yaEsta = New-Object System.Collections.Generic.HashSet[string]
foreach ($g in @($geoBase, $geoUs)) {
    if (-not (Test-Path $g)) { continue }
    $sr = New-Object System.IO.StreamReader($g)
    try {
        while (($l = $sr.ReadLine()) -ne $null) {
            $m = $reId.Match($l)
            if (-not $m.Success) { continue }
            $dep = $m.Groups[1].Value
            if ($grupo.ContainsKey($dep)) { [void]$yaEsta.Add($grupo[$dep]) }
        }
    } finally { $sr.Close() }
}
Write-Host ("     {0} grupos del Excel ya representados en el visor" -f $yaEsta.Count)

# ---------------------------------------------- 3. MRDS sin exclusiones
$borrarAlFinal = $false
if ($Completo -eq '' -or -not (Test-Path $Completo)) {
    $Completo = Join-Path $env:TEMP ('mrds_completo_{0}.geojson' -f $PID)
    $borrarAlFinal = $true
    Write-Host "3/4  extrayendo MRDS sin exclusiones (hace falta para los ocho paises)..."
    $s07 = Join-Path $PSScriptRoot '07_extraer_mrds_mundial.ps1'
    & powershell -NoProfile -ExecutionPolicy Bypass -File $s07 -DirMrds $DirMrds `
        -Excluir Antarctica -Salida $Completo -SalidaDesc (Join-Path $env:TEMP ('mrds_paises_{0}.csv' -f $PID)) | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Completo)) { throw "fallo el script 07, codigo $LASTEXITCODE" }
} else {
    Write-Host "3/4  usando el MRDS completo que ya estaba"
}

# ------------------------------------------------- 4. escribir los extra
Write-Host "4/4  escribiendo los puntos que faltaban..."
$escritos = 0
$malas    = 0
$porPais  = @{}
$hechos   = New-Object System.Collections.Generic.HashSet[string]
$inv      = [Globalization.CultureInfo]::InvariantCulture
$rePais   = [regex]'"pais":"([^"]*)"'

$sw = New-Object System.IO.StreamWriter($salida, $false, (New-Object System.Text.UTF8Encoding($false)))
$sr = New-Object System.IO.StreamReader($Completo)
try {
    $sw.WriteLine('{"type":"FeatureCollection","name":"tonelaje_extra","crs":{"type":"name","properties":{"name":"urn:ogc:def:crs:OGC:1.3:CRS84"}},"features":[')
    while (($l = $sr.ReadLine()) -ne $null) {
        $m = $reId.Match($l)
        if (-not $m.Success) { continue }
        $dep = $m.Groups[1].Value
        if (-not $grupo.ContainsKey($dep)) { continue }      # no tiene tonelaje
        if ($COORD_MALA -contains $dep) { $malas++; continue }
        $g = $grupo[$dep]
        if ($yaEsta.Contains($g))  { continue }              # ya se ve en el visor
        if ($hechos.Contains($g))  { continue }              # ya lo escribimos
        [void]$hechos.Add($g)

        $t = $ton[$dep]
        $mtTxt = $t.Mt.ToString($inv)
        $nivel = NivelMt $t.Mt

        $add = ',"tonelaje_mt":' + $mtTxt
        if ($t.Anio -ne '') { $add += ',"tonelaje_anio":' + $t.Anio }
        if ($t.Dudoso)      { $add += ',"tonelaje_dudoso":true' }
        $add += ',"tamano_txt":"' + $mtTxt + ' Mt' + $(if ($t.Anio -ne '') { ' (' + $t.Anio + ')' } else { '' }) + '"'
        $add += ',"tamano":' + $nivel
        # La marca que hace que el visor los esconda salvo en modo tonelaje.
        $add += ',"solo_ton":true'

        # La linea termina en }} (cierra properties y cierra feature). Se
        # inserta antes del cierre de properties, o sea antes de los dos.
        $i = $l.LastIndexOf('}}')
        if ($i -lt 0) { continue }
        $sw.WriteLine($l.Substring(0, $i) + $add + '}},')
        $escritos++

        $mp = $rePais.Match($l)
        $pa = if ($mp.Success) { $mp.Groups[1].Value } else { '(sin pais)' }
        if (-not $porPais.ContainsKey($pa)) { $porPais[$pa] = 0 }
        $porPais[$pa]++
    }
} finally {
    $sr.Close()
    $sw.Close()
}

# La ultima linea quedo con coma de mas. Se arregla reescribiendo el final.
if ($escritos -gt 0) {
    $fs = New-Object System.IO.FileStream($salida, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite)
    try {
        # Retrocede sobre el salto de linea y la coma final.
        $pos = $fs.Length - 1
        while ($pos -ge 0) {
            $fs.Position = $pos
            $b = $fs.ReadByte()
            if ($b -ne 10 -and $b -ne 13) { break }
            $pos--
        }
        if ($pos -ge 0) {
            $fs.Position = $pos
            if ($fs.ReadByte() -eq 44) { $fs.SetLength($pos) }   # 44 = coma
        }
        $fs.Position = $fs.Length
        $w = New-Object System.IO.StreamWriter($fs, (New-Object System.Text.UTF8Encoding($false)))
        $w.WriteLine(); $w.WriteLine(']}'); $w.Flush(); $w.Close()
    } finally { $fs.Dispose() }
} else {
    Add-Content -Path $salida -Value ']}' -Encoding UTF8
}

if ($borrarAlFinal -and (Test-Path $Completo)) { Remove-Item $Completo -Force }

# ------------------------------------------------------------ comprobacion
# Un parseo entero, que es lo unico que detecta de verdad un JSON cortado.
Add-Type -AssemblyName System.Web.Extensions
$js = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$js.MaxJsonLength = [int]::MaxValue
$gj = $js.DeserializeObject((Get-Content $salida -Raw))
$n  = $gj['features'].Count
if ($n -ne $escritos) { throw "el archivo dice $n features y se escribieron $escritos" }

Write-Host ""
Write-Host ("  LISTO: {0}" -f $salida)
Write-Host ("  {0} puntos que solo se ven con el filtro de tonelaje, {1:N2} MB" -f `
            $n, ((Get-Item $salida).Length / 1MB))
Write-Host ("  {0} descartados por coordenada que cae en otro continente (ver COORD_MALA)" -f $malas)
if ($malas -ne $COORD_MALA.Count) {
    Write-Host ("  AVISO: la lista COORD_MALA tiene {0} dep_id y se descartaron {1}." -f $COORD_MALA.Count, $malas) -ForegroundColor Yellow
    Write-Host "  Alguno ya no aparece en MRDS o cambio de dep_id; conviene revisarlo." -ForegroundColor Yellow
}
Write-Host ""
Write-Host "  por pais:"
$porPais.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 12 |
    ForEach-Object { Write-Host ("     {0,-26} {1,6:N0}" -f $_.Key, $_.Value) }
