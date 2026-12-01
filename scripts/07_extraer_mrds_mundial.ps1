# =============================================================================
#  Extrae MRDS mundial al modelo del visor
#
#  Lee el volcado relacional completo del USGS (37 tablas) que esta en
#  ..\Proyecto Visor\MRDS\ y deja un GeoJSON de un feature por linea, ya con
#  los nombres de campo del visor, para que 01_generar_datos.ps1 lo concatene
#  sin volver a procesarlo punto por punto.
#
#  QUE RESUELVE, Y POR QUE ASI:
#
#  1. DUPLICADOS. Dups.txt trae 84.301 pares, no grupos. Si A=B y B=C los tres
#     son el mismo sitio, asi que hay que armar componentes conexas con
#     union-find; contar pares da mal. Medido: 304.623 sitios bajan a 264.362
#     (13,2% menos). Estados Unidos solo: 266.600 -> 228.646. Mexico pierde
#     33,4% y Sudafrica 20,9%.
#
#  2. PAISES QUE NO ENTRAN. Chile, Argentina, Peru, Bolivia y Australia ya
#     vienen del Excel propio, y Brasil, Colombia y Uruguay de sus servicios
#     geologicos. MRDS esta congelado desde 2011, asi que para esos ocho seria
#     dato peor y duplicado. Entra solo lo que no tenemos.
#
#  3. COMMODITIES. Se usa Commodity.txt y NO el campo code_list de MRDS.txt,
#     porque code_list mezcla simbolos (AU, CU) con codigos que no lo son
#     (SDG arena y grava, STN_C roca triturada). Commodity.txt ademas trae
#     commod_tp (Metallic / Non-metallic / Energy), que alimenta el grupo, e
#     import (Primary), que da el commodity principal para el color.
#
#     REGLA DE MAPEO: codigo -> simbolo SOLO si el modelo del visor ya tiene
#     ese simbolo. Lo que no, queda como texto en recurso_orig. Por eso N
#     (nitrogeno), Cl, Br, Ra y Si no se mapean: no estan en $SIMBOLOS del
#     script 01 y meterlos cambiaria el modelo sin que nadie lo haya pedido.
#     El script lista al final los codigos que quedaron sin simbolo.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\07_extraer_mrds_mundial.ps1
# =============================================================================
#  Los tres parametros de abajo existen para UN uso concreto: el script 09
#  necesita los puntos de los ocho paises que esta extraccion deja fuera, para
#  poder mostrar en el modo "solo con tonelaje" los depositos del Excel que
#  viven en Chile, Peru, Bolivia y companya. Se corre con -Excluir Antarctica
#  y una salida aparte, se saca de ahi lo que hace falta y el archivo grande se
#  borra. SIN parametros el script hace exactamente lo de siempre.
param(
    [string]$DirMrds = 'C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS',
    [string[]]$Excluir,
    [string]$Salida,
    [string]$SalidaDesc
)

$ErrorActionPreference = 'Stop'
$raiz   = Split-Path $PSScriptRoot -Parent
$salida = if ($Salida)     { $Salida }     else { Join-Path $raiz 'datos_origen\oficiales\mrds_mundial.geojson' }
$desc   = if ($SalidaDesc) { $SalidaDesc } else { Join-Path $raiz 'docs\perfiles\mrds_mundial_por_pais.csv' }

foreach ($t in @('MRDS.txt','Location.txt','Dups.txt','Commodity.txt','Deposits.txt')) {
    $p = Join-Path $DirMrds $t
    if (-not (Test-Path $p)) { throw "falta $p" }
}
foreach ($d in @((Split-Path $salida -Parent), (Split-Path $desc -Parent))) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
}

Write-Host "1/3  compilando..."
if (-not ('MrdsMundial.M' -as [type])) {
    Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\mrds_mundial.cs" -Raw) -Language CSharp
}

# Los ocho que ya tienen fuente propia o nacional, mas los nombres como los
# escribe MRDS en Location.txt (en ingles).
#
# ANTARCTICA va fuera por pedido del jefe (2026-11-09). Son solo 2 puntos,
# "Mount Ruker Banded Iron-Formation" y "Mt Stinear Iron", los dos de hierro.
# No se borran del origen: se dejan fuera de la extraccion, asi que volver a
# meterlos es quitar una palabra de esta lista.
$EXCLUIDOS = @('Chile','Argentina','Peru','Bolivia','Australia',
               'Brazil','Colombia','Uruguay','Antarctica')
if ($PSBoundParameters.ContainsKey('Excluir')) { $EXCLUIDOS = @($Excluir) }
Write-Host ("     excluidos: {0}" -f $(if ($EXCLUIDOS.Count) { $EXCLUIDOS -join ', ' } else { '(ninguno)' }))
Write-Host ("     salida:    {0}" -f $salida)

Write-Host "2/3  leyendo las cinco tablas y deduplicando..."
$t0 = Get-Date
$r = [MrdsMundial.M]::Correr($DirMrds, ($EXCLUIDOS -join '|'), $salida, $desc)
Write-Host ("     listo en {0:N1} s" -f ((Get-Date) - $t0).TotalSeconds)

Write-Host "3/3  resumen"
$enCab = $true
$cont = New-Object Collections.ArrayList
foreach ($l in ($r -split "`n")) {
    if ($l -eq '---') { $enCab = $false; continue }
    $c = $l -split "`t"
    if ($enCab) { Write-Host ("     {0,-26} {1,10:N0}" -f $c[0], [int]$c[1]); continue }
    [void]$cont.Add([pscustomobject]@{ continente = $c[0]; puntos = [int]$c[1] })
}
Write-Host ""
$cont | Sort-Object puntos -Descending | Format-Table -AutoSize | Out-String -Width 80 | Write-Host

$mb = (Get-Item $salida).Length / 1MB
Write-Host ("archivo: {0}  ({1:N1} MB)" -f $salida, $mb)
Write-Host ""
Write-Host "codigos de commodity que quedaron SIN simbolo (van como texto):"
Write-Host ("  " + [MrdsMundial.M]::CodigosSinSimbolo())
