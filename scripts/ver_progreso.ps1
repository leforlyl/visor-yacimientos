# =============================================================================
#  Barra de progreso para seguir una corrida de 01_generar_datos.ps1
#
#  Si corres el script 01 directamente en una consola, ya ves la barra nativa de
#  PowerShell arriba y NO necesitas esto. Este vigilante sirve cuando el 01 corre
#  en segundo plano o con la salida redirigida a un archivo, que es cuando no se
#  ve nada.
#
#  Uso:
#     # ventana 1: lanzar el pipeline guardando la salida
#     powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1 > corrida.log
#
#     # ventana 2: mirar como va
#     powershell -ExecutionPolicy Bypass -File scripts\ver_progreso.ps1 -Log corrida.log
#
#  Con -Una muestra el estado una sola vez y termina, en vez de quedarse mirando.
# =============================================================================

param(
    [string]$Log      = "",
    [int]   $Refresco = 5,
    [switch]$Una
)

$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $PSScriptRoot
if ($Log -eq "") { $Log = Join-Path $raiz "corrida.log" }

# Cada fase, con el peso que tiene dentro del total. Los pesos salen de medir
# una corrida completa: normalizar el Excel y leer Brasil se llevan casi todo.
$FASES = @(
    @{ marca = "1/5";  nombre = "Leyendo el Excel";              ini =  0; fin =  4 },
    @{ marca = "2/5";  nombre = "Normalizando el Excel";         ini =  4; fin = 48 },
    @{ marca = "2b/5"; nombre = "Leyendo MRDS";                  ini = 48; fin = 51 },
    @{ marca = "2c/5"; nombre = "Leyendo las fuentes oficiales"; ini = 51; fin = 86 },
    @{ marca = "2d/5"; nombre = "Buscando duplicados";           ini = 86; fin = 90 },
    @{ marca = "3/5";  nombre = "Escribiendo el GeoJSON";        ini = 90; fin = 97 },
    @{ marca = "4/5";  nombre = "Escribiendo el reporte";        ini = 97; fin = 99 },
    @{ marca = "5/5";  nombre = "Listo";                         ini =100; fin =100 }
)

function Barra([double]$pct, [int]$ancho = 46) {
    $pct = [math]::Max(0, [math]::Min(100, $pct))
    $lleno = [int][math]::Round($ancho * $pct / 100)
    return "[" + ("#" * $lleno) + ("." * ($ancho - $lleno)) + "]"
}

$inicio = $null
while ($true) {
    if (-not (Test-Path $Log)) {
        Write-Host "`r  esperando a que aparezca $Log ..." -NoNewline
        if ($Una) { Write-Host ""; break }
        Start-Sleep -Seconds $Refresco
        continue
    }
    if ($null -eq $inicio) { $inicio = (Get-Item $Log).CreationTime }

    $lineas = @(Get-Content $Log -ErrorAction SilentlyContinue)
    $fase = $FASES[0]
    foreach ($f in $FASES) {
        foreach ($l in $lineas) { if ($l.TrimStart().StartsWith($f.marca)) { $fase = $f; break } }
    }

    # sub-progreso: las lineas "  N de M..." que imprime la lectura de Brasil
    $pct = $fase.ini
    $detalle = ""
    $ultimaSub = $lineas | Where-Object { $_ -match '^\s+(\d+) de (\d+)\.\.\.' } | Select-Object -Last 1
    if ($ultimaSub -and $fase.marca -eq "2c/5") {
        $n = [double]$matches[1]; $m = [double]$matches[2]
        $pct = $fase.ini + ($fase.fin - $fase.ini) * ($n / $m)
        $detalle = "  ($([int]$n) de $([int]$m))"
    } elseif ($fase.marca -eq "5/5") {
        $pct = 100
    } else {
        $pct = $fase.ini + ($fase.fin - $fase.ini) / 2     # a mitad de la fase
    }

    $transcurrido = (Get-Date) - $inicio
    $eta = ""
    if ($pct -gt 3 -and $pct -lt 100) {
        $totalEst = $transcurrido.TotalSeconds * 100 / $pct
        $restan = [TimeSpan]::FromSeconds([math]::Max(0, $totalEst - $transcurrido.TotalSeconds))
        $eta = "   faltan ~{0:mm\:ss}" -f $restan
    }

    Clear-Host
    Write-Host ""
    Write-Host "  Visor de Yacimientos - generacion de datos"
    Write-Host "  ------------------------------------------------------------"
    Write-Host ""
    Write-Host ("  {0} {1,5:n1}%" -f (Barra $pct), $pct)
    Write-Host ""
    Write-Host ("  Fase      : {0}{1}" -f $fase.nombre, $detalle)
    Write-Host ("  Van       : {0:hh\:mm\:ss}{1}" -f $transcurrido, $eta)
    Write-Host ""
    Write-Host "  Ultimas lineas:"
    $lineas | Select-Object -Last 6 | ForEach-Object { Write-Host ("    " + $_) }
    Write-Host ""

    if ($fase.marca -eq "5/5") { Write-Host "  TERMINADO" -ForegroundColor Green; break }
    if ($Una) { break }
    Start-Sleep -Seconds $Refresco
}
