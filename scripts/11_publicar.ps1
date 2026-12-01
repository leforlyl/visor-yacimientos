# =============================================================================
#  Publica el visor: regenera los entregables, guarda el cambio y lo sube
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\11_publicar.ps1
#         ... -Mensaje "arregla el filtro de tonelaje"
#         ... -SinHtml      no regenera los dos .html (solo si no cambio nada
#                           que vaya adentro de ellos)
#         ... -SinSubir     deja el commit hecho pero no lo empuja a GitHub
#
#  POR QUE EXISTE: despues de tocar el visor hay TRES cosas que actualizar, y
#  ninguna se actualiza sola. Ya paso dos veces que un entregable fuera de dias
#  atras sin que nadie se diera cuenta.
#
#      1. visor/            se actualiza solo al editarlo. No hace falta nada.
#      2. los dos .html     son una copia congelada. Hay que correr el 04.
#      3. GitHub Pages      no ve nada hasta que haya commit y push.
#
#  Este script hace el 2 y el 3 en una pasada, en ese orden, que es el unico
#  orden correcto: si se sube antes de regenerar, el repositorio queda con el
#  visor nuevo y los entregables viejos.
#
#  LO QUE ESTE SCRIPT NO HACE, Y ES A PROPOSITO: no regenera los datos. Eso es
#  el script 01 y tarda ~29 minutos, asi que dispararlo sin querer seria caro.
#  Si detecta que los datos pueden estar viejos, AVISA y sigue, porque puede
#  ser perfectamente correcto (tocar un color no necesita regenerar nada).
#
#  La cadena completa, cuando si cambian los datos, es:
#      01_generar_datos.ps1   ->  08_enriquecer.ps1  ->  11_publicar.ps1
#  El 08 ya encadena el 09 y las dos llamadas al 04, asi que viniendo de ahi
#  este script se puede correr con -SinHtml.
# =============================================================================
param(
    [string]$Mensaje = "",
    [switch]$SinHtml,
    [switch]$SinSubir
)

$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $PSScriptRoot
Set-Location $raiz

function Paso([string]$t) { Write-Host ""; Write-Host $t -ForegroundColor Cyan }
function Mal ([string]$t) { Write-Host ("     " + $t) -ForegroundColor Red }
function Ojo ([string]$t) { Write-Host ("     " + $t) -ForegroundColor Yellow }
function Bien([string]$t) { Write-Host ("     " + $t) -ForegroundColor Green }

# --------------------------------------------------------- 0. comprobaciones
Paso "0/3  comprobando el repositorio..."

if (-not (Test-Path (Join-Path $raiz ".git"))) {
    Mal "Esta carpeta no es un repositorio git. Corre primero: git init"
    exit 1
}

$remoto = git remote get-url origin 2>$null
if (-not $remoto) {
    Mal "No hay remoto configurado. Falta:"
    Mal "  git remote add origin https://github.com/USUARIO/REPOSITORIO.git"
    exit 1
}
Write-Host ("     remoto: {0}" -f $remoto)

# Identidad. Sin esto el commit falla a medio camino, y es mejor decirlo ahora.
$quien = git config user.email
if (-not $quien) {
    Mal "Falta el correo de git en este repositorio. Configuralo con:"
    Mal "  git config user.email ""usuario@users.noreply.github.com"""
    exit 1
}
Write-Host ("     como:   {0}" -f $quien)

# Aviso de datos viejos. NO bloquea: cambiar un color no necesita regenerar
# nada, y parar el proceso por eso seria un estorbo. Solo lo dice.
$geo = Join-Path $raiz "visor\datos\yacimientos.geojson"
$s01 = Join-Path $raiz "scripts\01_generar_datos.ps1"
if ((Test-Path $geo) -and (Test-Path $s01)) {
    if ((Get-Item $s01).LastWriteTime -gt (Get-Item $geo).LastWriteTime) {
        Ojo "AVISO: 01_generar_datos.ps1 es mas nuevo que yacimientos.geojson."
        Ojo "Si tocaste como se arman los datos, corre el 01 y el 08 antes de este."
        Ojo "Si solo cambiaste el visor, ignora esto."
    }
}

# --------------------------------------------------- 1. los dos entregables
#
#  OJO CON REGENERARLOS PORQUE SI. El script 04 escribe la fecha y hora de
#  generacion DENTRO del HTML, asi que el archivo sale distinto en cada corrida
#  aunque el visor no haya cambiado una coma. Como pesan 24 y 13 MB, hacerlo a
#  ciegas mete 37 MB nuevos en el historial de git CADA VEZ que se publica, y el
#  historial no se puede achicar despues sin reescribirlo entero.
#
#  Por eso se regeneran solo si cambio algo que va adentro de ellos, y eso se
#  decide con dos preguntas:
#    a) hay cambios sin guardar en visor/ o en los datos?
#    b) el ultimo commit que toco esas entradas es mas nuevo que el ultimo que
#       toco los .html? (cubre el caso de que alguien guardara un cambio del
#       visor sin regenerar los entregables)
#  Si las dos dan que no, los .html que ya estan en el repositorio YA son los
#  correctos y volver a escribirlos solo gasta espacio.
$ENTRADAS = @("visor/index.html", "visor/css", "visor/js", "visor/datos")
$motivo = ""
$sucios = @(git status --porcelain -- $ENTRADAS)
if ($sucios.Count -gt 0) {
    $motivo = "{0} archivo(s) del visor cambiaron y no estan guardados" -f $sucios.Count
} else {
    $tEnt  = git log -1 --format=%ct -- $ENTRADAS
    $tHtml = git log -1 --format=%ct -- "Visor_Yacimientos.html"
    if (-not $tHtml) {
        $motivo = "los .html todavia no estan en el repositorio"
    } elseif ($tEnt -and ([int64]$tEnt -gt [int64]$tHtml)) {
        $motivo = "el visor se guardo despues que los .html, estan atrasados"
    }
}

if ($SinHtml) {
    Paso "1/3  archivos unicos: saltados por -SinHtml"
} elseif ($motivo -eq "") {
    Paso "1/3  archivos unicos: ya estan al dia, no se tocan"
    Write-Host "     regenerarlos sin motivo meteria 37 MB al historial de git."
} else {
    Paso "1/3  regenerando los dos archivos unicos..."
    Write-Host ("     motivo: {0}" -f $motivo)
    $s04 = Join-Path $PSScriptRoot "04_generar_html_unico.ps1"

    # Las dos llamadas van escritas enteras, igual que en el script 08: armar
    # los argumentos desde un array manda un argumento vacio cuando el array
    # esta vacio, y el 04 lo lee como -Pais "".
    Write-Host "     normal (sin Estados Unidos)..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File $s04
    if ($LASTEXITCODE -ne 0) { Mal ("FALLO el archivo unico normal, codigo {0}. No se sube nada." -f $LASTEXITCODE); exit 1 }

    Write-Host "     mundial (con Estados Unidos)..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File $s04 -ConEstadosUnidos
    if ($LASTEXITCODE -ne 0) { Mal ("FALLO el archivo unico mundial, codigo {0}. No se sube nada." -f $LASTEXITCODE); exit 1 }

    foreach ($h in @("Visor_Yacimientos.html", "Visor_Yacimientos_Mundial.html")) {
        $p = Join-Path $raiz $h
        if (Test-Path $p) { Bien ("{0,-34} {1:N2} MB" -f $h, ((Get-Item $p).Length / 1MB)) }
    }
}

# ------------------------------------------------------------- 2. el commit
Paso "2/3  guardando el cambio..."

git add -A
if ($LASTEXITCODE -ne 0) { Mal "fallo git add"; exit 1 }

$pendientes = @(git diff --cached --name-only)
if ($pendientes.Count -eq 0) {
    Bien "No hay nada que guardar: el repositorio ya esta al dia."
    Write-Host ""
    exit 0
}

Write-Host ("     {0} archivo(s):" -f $pendientes.Count)
$pendientes | Select-Object -First 12 | ForEach-Object { Write-Host ("       " + $_) }
if ($pendientes.Count -gt 12) { Write-Host ("       ... y {0} mas" -f ($pendientes.Count - 12)) }

if ($Mensaje -eq "") { $Mensaje = "Actualiza el visor" }
git commit -q -m $Mensaje
if ($LASTEXITCODE -ne 0) { Mal "fallo git commit"; exit 1 }
Bien ("commit: " + (git log --oneline -1))

# --------------------------------------------------------------- 3. el push
if ($SinSubir) {
    Paso "3/3  subida: saltada por -SinSubir"
    Ojo "El commit esta hecho pero GitHub Pages NO se entero. Para subirlo: git push"
    Write-Host ""
    exit 0
}

Paso "3/3  subiendo a GitHub..."
Write-Host "     puede tardar varios minutos si cambiaron los geojson grandes."

# NO PONER 2>&1 ACA, Y ESTA PROBADO QUE ROMPE. git escribe por stderr aunque
# todo vaya bien: avisa del tamano de los archivos grandes y la linea "To
# https://github.com/..." tambien sale por ahi. En PowerShell 5.1, redirigir el
# stderr de un ejecutable nativo envuelve cada linea en un ErrorRecord
# (NativeCommandError), y con $ErrorActionPreference = "Stop" eso corta el
# script DESPUES de haber subido bien. Paso en la primera corrida: el push
# funciono, el commit llego a GitHub, y el script murio con codigo 1.
# Se deja que git escriba directo a la consola y se mira SOLO $LASTEXITCODE.
$ErrorActionPreference = "Continue"
git push origin HEAD
$codigoPush = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($codigoPush -ne 0) {
    Mal ("FALLO el push, codigo {0}." -f $codigoPush)
    Mal "El commit quedo guardado en local, asi que no se perdio nada."
    Mal "Si el error habla del correo, saca la direccion de GitHub, Settings, Emails."
    exit 1
}

$url = $remoto -replace '^https://github\.com/', '' -replace '\.git$', ''
$usuario, $repo = $url -split '/', 2

Write-Host ""
Bien "Listo."
Write-Host ("     repositorio : https://github.com/{0}" -f $url)
if ($usuario -and $repo) {
    Write-Host ("     pagina      : https://{0}.github.io/{1}/" -f $usuario, $repo)
}
Write-Host "     La pagina tarda entre uno y tres minutos en reconstruirse."
Write-Host ""
