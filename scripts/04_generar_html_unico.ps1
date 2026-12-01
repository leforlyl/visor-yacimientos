# =============================================================================
#  Genera UN SOLO archivo HTML con todo adentro, para enviarlo a alguien
#
#  El visor normal pide los datos por HTTP y por eso necesita un servidor. Este
#  script arma una version con el CSS, el JavaScript y los datos ya incrustados,
#  asi el archivo se abre con doble clic en cualquier computador.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\04_generar_html_unico.ps1
#         ... -Pais Chile              solo un pais
#         ... -Fuente sernageomin      solo una fuente. Validas:
#           sernageomin, segemar, ingemmet, sergeomin, geoscience_au, sgb, sgc, dinamige, mrds
#         ... -Pais Chile -Fuente sernageomin
#         ... -ConEstadosUnidos        agrega los 228.403 puntos de EEUU
#         ... -Comprimir               datos comprimidos (pesa ~8 veces menos)
#         ... -SinComprimir            fuerza datos en claro aunque vaya EEUU
#
#  OJO CON EL PESO. Con los 54.720 puntos del archivo base queda en unos 23 MB:
#  sirve para subirlo a una nube y compartir el enlace, pero es demasiado para
#  mandarlo por correo y tarda en abrir. Para enviarlo conviene filtrarlo. El
#  visor filtrado se comporta igual, solo que parte con menos datos adentro.
#
#  ESTADOS UNIDOS: por omision NO va, y por una razon concreta. En el visor
#  servido por HTTP se piden con el boton "+ Estados Unidos", que los descarga
#  de un segundo archivo de 71,7 MB. En el archivo unico ese boton no puede
#  funcionar: se abre con doble clic y el navegador bloquea toda descarga desde
#  file://, asi que app.js lo esconde.
#  Con -ConEstadosUnidos los puntos van INCRUSTADOS, no descargados: el boton
#  sigue escondido porque ya no hace falta, y al abrirlo estan los 283.123
#  puntos de entrada. El nombre del archivo lleva _Mundial para que no pise al
#  de 24 MB, que es el que se puede mandar.
#
#  COMPRESION. -ConEstadosUnidos comprime por omision, porque sin comprimir son
#  94,8 MB y comprimido ~12 MB. Los datos van en gzip+base64 dentro del HTML y
#  los descomprime el navegador al abrirlo (DecompressionStream). Medido sobre
#  el archivo base: descomprimir 1,92 MB a 22,5 MB cuesta 305 ms, asi que el
#  comprimido no solo pesa menos, tambien ABRE ANTES: leer 12 MB del disco es
#  mucho mas rapido que leer 95.
#  El precio es que pide navegador reciente (Chrome/Edge 80, Firefox 113,
#  Safari 16.4). En uno viejo el visor avisa con un mensaje claro en vez de
#  quedarse en "Cargando..." para siempre. Por eso el archivo normal de 23 MB
#  va SIN comprimir por omision: es el que se le manda a terceros y ahi no
#  conviene poner requisitos. Se puede cambiar con -Comprimir y -SinComprimir.
#
#  COMO ESCRIBE: en flujo, linea por linea, y NO armando el HTML completo en
#  memoria. Con 95 MB lo segundo revienta: el equipo tenia 1,4 GB libres y una
#  sola operacion de texto sobre 95 MB ya pide el doble. El geojson trae un
#  feature por linea (lo escribe el script 01), asi que se puede escapar y
#  escribir linea a linea sin cargar nada entero.
#
#  Requiere internet al abrirlo (la libreria del mapa y las teselas vienen de
#  la red), pero NO requiere instalar nada ni levantar un servidor.
# =============================================================================

param(
    [string]$Pais   = "",
    [string]$Fuente = "",
    [switch]$ConEstadosUnidos,
    [switch]$Comprimir,
    [switch]$SinComprimir
)

# -ConEstadosUnidos implica comprimir: 94,8 MB sin comprimir contra ~12 MB
# comprimido, y encima abre antes. Se puede forzar lo contrario con
# -SinComprimir, que sirve para el que no tenga un navegador reciente.
$comprimido = ($Comprimir -or $ConEstadosUnidos) -and (-not $SinComprimir)

$ErrorActionPreference = "Stop"

$raiz   = Split-Path -Parent $PSScriptRoot
$vis    = Join-Path $raiz "visor"

# el nombre del archivo dice que trae, para que no se confundan dos copias
$sufijo = ""
if ($Pais   -ne "") { $sufijo += "_" + ($Pais   -replace '[^A-Za-z0-9]', '') }
if ($Fuente -ne "") { $sufijo += "_" + ($Fuente -replace '[^A-Za-z0-9]', '') }
# _Mundial y no _ConEEUU a pedido del usuario el 2026-11-10: es el archivo que
# trae todo, y asi se entiende sin explicacion al recibirlo.
if ($ConEstadosUnidos) { $sufijo += "_Mundial" }
$salida = Join-Path $raiz ("Visor_Yacimientos$sufijo.html")

foreach ($f in @("index.html", "css\estilos.css", "js\app.js",
                 "datos\yacimientos.geojson", "datos\calidad.json")) {
    if (-not (Test-Path (Join-Path $vis $f))) { throw "Falta $f. Corre antes el script 01." }
}
$rutaUs = Join-Path $vis "datos\yacimientos_us.geojson"
if ($ConEstadosUnidos -and -not (Test-Path $rutaUs)) {
    throw "Falta datos\yacimientos_us.geojson. Corre antes el script 01."
}

Write-Host "Leyendo las piezas..."
$html = [IO.File]::ReadAllText((Join-Path $vis "index.html"))
$css  = [IO.File]::ReadAllText((Join-Path $vis "css\estilos.css"))
$js   = [IO.File]::ReadAllText((Join-Path $vis "js\app.js"))
$cal  = [IO.File]::ReadAllText((Join-Path $vis "datos\calidad.json"))

# Una etiqueta de cierre de script dentro de los datos cerraria el bloque antes
# de tiempo. Para los DATOS se escapa todo "</", que ahi solo puede aparecer
# dentro de una cadena JSON.
function Escapar([string]$s) {
    return $s.Replace('</', '<\/').Replace('<!--', '<\!--')
}

# Para el CODIGO de app.js no se puede escapar todo "</": fuera de una cadena
# seria sintaxis invalida. Se escapa solo la etiqueta de cierre de script, que
# dentro de JavaScript unicamente puede estar en una cadena, un comentario o
# una expresion regular, y en los tres sitios "<\/script" significa lo mismo.
#
# ESTO NO ES TEORICO. Un comentario de app.js que explicaba este mismo problema
# escribia la etiqueta literalmente, y con eso el bloque de script se cerraba
# antes de tiempo: app.js ENTERO dejaba de ejecutarse y el archivo unico se
# quedaba en "Cargando..." con los datos ya cargados. El visor servido por HTTP
# seguia funcionando perfecto, porque ahi el .js se pide aparte y nadie lo
# incrusta. No lo saques.
function EscaparCodigo([string]$s) {
    return [regex]::Replace($s, '</(?=script)', '<\/', 'IgnoreCase')
}

# --- los patrones del filtro llevan la propiedad SIGUIENTE dentro ("pais" va
#     siempre antes de "iso", y "fuente" antes de "nombre") para que no haya
#     forma de que coincidan por casualidad con el texto de un nombre
$patPais   = if ($Pais   -ne "") { '"pais":"'   + $Pais   + '","iso":'   } else { $null }
$patFuente = if ($Fuente -ne "") { '"fuente":"' + $Fuente + '","nombre":' } else { $null }

$script:escritos = 0
$script:leidos   = 0

# Escribe un geojson entero dentro del writer, feature por feature. Mantiene la
# cabecera original del archivo (nombre y crs) en vez de inventar una.
function Escribir-Geojson {
    param([IO.StreamWriter]$sw, [string]$ruta)
    $cabeceraPuesta = $false
    $n = 0
    foreach ($linea in [IO.File]::ReadLines($ruta)) {
        $l = $linea.Trim()
        if (-not $cabeceraPuesta) {
            if ($l.Contains('"features":[')) { $sw.Write($l); $cabeceraPuesta = $true }
            continue
        }
        if (-not $l.StartsWith('{"type":"Feature"')) { continue }
        $l = $l.TrimEnd(',')
        $script:leidos++
        if ($patPais   -and -not $l.Contains($patPais))   { continue }
        if ($patFuente -and -not $l.Contains($patFuente)) { continue }
        if ($n -gt 0) { $sw.Write(",") }
        $sw.Write("`n")
        $sw.Write((Escapar $l))
        $n++
    }
    if (-not $cabeceraPuesta) { throw "El archivo $ruta no tiene la cabecera de FeatureCollection." }
    $sw.Write("`n]}")
    $script:escritos += $n
    return $n
}

# Lo mismo pero comprimido: el geojson se arma dentro de un gzip en memoria y
# lo que sale al HTML es ese gzip en base64, entre comillas.
# El base64 NO se escapa, y no hace falta: su alfabeto (A-Z a-z 0-9 + / =) no
# incluye "<", asi que nunca puede aparecer un "</script>" dentro.
# Se comprime el texto YA filtrado, no el archivo original, para que -Pais y
# -Fuente sigan funcionando igual.
function Escribir-GeojsonComprimido {
    param([IO.StreamWriter]$sw, [string]$ruta)
    $ms = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionLevel]::Optimal, $true)
    $w  = New-Object IO.StreamWriter($gz, (New-Object Text.UTF8Encoding($false)))
    $n = Escribir-Geojson -sw $w -ruta $ruta
    $w.Flush(); $w.Close(); $gz.Close()
    $bytes = $ms.ToArray()
    $ms.Dispose()
    $sw.Write('"')
    $sw.Write([Convert]::ToBase64String($bytes))
    $sw.Write('"')
    return @{ puntos = $n; bytesGz = $bytes.Length }
}

# --- AVISO DE ZONA MUERTA TEMPORAL ----------------------------------------
# En el archivo unico, iniciar() corre A MEDIA EJECUCION del script, porque los
# datos ya estan incrustados y no hay fetch que espere. Cualquier const/let de
# nivel superior declarado DESPUES de esa linea todavia no existe, y si algo
# llamado desde iniciar() lo usa, revienta con "Cannot access before
# initialization". El sintoma engaña: el archivo unico se queda en "Cargando..."
# con los datos YA cargados, y el visor servido por HTTP funciona perfecto.
# Paso dos veces (tablaPendiente y TONELAJE), asi que aqui se avisa.
# Es un AVISO y no un error: puede haber declaraciones tardias legitimas que
# iniciar() nunca toque. Pero si el archivo unico se cuelga, mira esta lista.
$lineas = $js -split "`n"
$iArranque = -1
for ($i = 0; $i -lt $lineas.Count; $i++) {
    if ($lineas[$i] -match '^if \(typeof DATOS_YAC(_GZ)? !== ') { $iArranque = $i; break }
}
if ($iArranque -ge 0) {
    $tardias = @()
    for ($i = $iArranque + 1; $i -lt $lineas.Count; $i++) {
        if ($lineas[$i] -match '^(const|let)\s+([A-Za-z_$][\w$]*)') { $tardias += $Matches[2] }
    }
    if ($tardias.Count -gt 0) {
        Write-Host ""
        Write-Host "  AVISO: hay $($tardias.Count) declaraciones de nivel superior DESPUES del arranque" -ForegroundColor Yellow
        Write-Host "  en app.js. Si alguna se usa desde iniciar(), el archivo unico se colgara en" -ForegroundColor Yellow
        Write-Host "  'Cargando...' aunque el visor servido funcione. Muevelas arriba." -ForegroundColor Yellow
        Write-Host ("  -> " + ($tardias -join ', ')) -ForegroundColor Yellow
        Write-Host ""
    }
}

Write-Host "Incrustando..."

# 1. el CSS reemplaza al <link>. Esto se hace sobre los 9 KB del index, antes
#    de meter los datos: hacerlo despues seria operar sobre 95 MB de texto.
$html = $html.Replace(
    '<link rel="stylesheet" href="css/estilos.css">',
    "<style>`n$css`n</style>")

# 2. aviso en el pie de que es una copia congelada.
#    Se usan entidades HTML (&oacute;) y no letras acentuadas: PowerShell 5.1 lee
#    este .ps1 como ANSI y cualquier tilde escrita aqui saldria corrompida.
#    Si se filtro, el aviso TIENE que decirlo: quien reciba el archivo no puede
#    creer que esta viendo la base completa cuando no es asi.
$avisoFiltro = ""
if ($Pais -ne "" -or $Fuente -ne "") {
    $que = @()
    if ($Pais   -ne "") { $que += "el pa&iacute;s <strong>$Pais</strong>" }
    if ($Fuente -ne "") { $que += "la fuente <strong>$Fuente</strong>" }
    $avisoFiltro = ' <strong>Esta copia est&aacute; filtrada</strong>: contiene s&oacute;lo ' +
                   ($que -join " y ") + ", no la base completa."
}
$avisoUs = ""
if ($ConEstadosUnidos) {
    $avisoUs = ' Incluye los <strong>228.403 puntos de Estados Unidos</strong>, que en el visor ' +
               'servido se cargan aparte con un bot&oacute;n.'
}
# Si va comprimido hay que DECIRLO, porque le pone un requisito al que lo abra.
$avisoGz = ""
if ($comprimido) {
    $avisoGz = ' Los datos van comprimidos para que el archivo pese mucho menos, as&iacute; que ' +
               'necesita un navegador reciente (Chrome o Edge 80 en adelante, Firefox 113, ' +
               'Safari 16.4).'
}
$html = $html.Replace(
    '<footer class="pie">',
    '<footer class="pie"><p><strong>Copia para revisi&oacute;n</strong>, generada el ' +
    (Get-Date -Format 'dd-MM-yyyy') +
    '. Es un archivo autocontenido: no refleja cambios posteriores de la base.' +
    $avisoFiltro + $avisoUs + $avisoGz + '</p>')

# 3. partir el HTML donde va el script y escribir las tres piezas en flujo
$marca = '<script src="js/app.js"></script>'
$corte = $html.IndexOf($marca)
if ($corte -lt 0) { throw "No se encontro '$marca' en index.html." }
$antes   = $html.Substring(0, $corte)
$despues = $html.Substring($corte + $marca.Length)
$html = $null   # ya no hace falta, que lo recoja el recolector

$sw = New-Object IO.StreamWriter($salida, $false, (New-Object Text.UTF8Encoding($false)))
try {
    $sw.Write($antes)
    $sw.Write("<script>`n/* Datos incrustados: este archivo funciona sin servidor. Generado por`n")
    $sw.Write("   scripts\04_generar_html_unico.ps1 el $(Get-Date -Format 'yyyy-MM-dd HH:mm'). */`n")

    # Los puntos que SOLO se ven con el filtro de tonelaje. Van siempre que el
    # archivo exista (lo genera el script 09): son 0,76 MB, y sin ellos ese
    # modo deja fuera Chile, Peru, Bolivia, Argentina, Brasil y Australia.
    $rutaTon = Join-Path $vis "datos\tonelaje_extra.geojson"
    $hayTon  = Test-Path $rutaTon

    if ($comprimido) {
        $sw.Write("const DATOS_YAC_GZ = ")
        $r = Escribir-GeojsonComprimido -sw $sw -ruta (Join-Path $vis "datos\yacimientos.geojson")
        $sw.Write(";`n")
        Write-Host ("     base: {0:N0} puntos, {1:N2} MB comprimidos" -f $r.puntos, ($r.bytesGz/1MB))
        if ($ConEstadosUnidos) {
            $sw.Write("const DATOS_US_GZ = ")
            $r = Escribir-GeojsonComprimido -sw $sw -ruta $rutaUs
            $sw.Write(";`n")
            Write-Host ("     Estados Unidos: {0:N0} puntos, {1:N2} MB comprimidos" -f $r.puntos, ($r.bytesGz/1MB))
        }
        if ($hayTon) {
            $sw.Write("const DATOS_TON_GZ = ")
            $r = Escribir-GeojsonComprimido -sw $sw -ruta $rutaTon
            $sw.Write(";`n")
            Write-Host ("     solo con tonelaje: {0:N0} puntos, {1:N2} MB comprimidos" -f $r.puntos, ($r.bytesGz/1MB))
        }
    } else {
        $sw.Write("const DATOS_YAC = ")
        $nBase = Escribir-Geojson -sw $sw -ruta (Join-Path $vis "datos\yacimientos.geojson")
        $sw.Write(";`n")
        Write-Host ("     base: {0:N0} puntos" -f $nBase)
        if ($ConEstadosUnidos) {
            $sw.Write("const DATOS_US = ")
            $nUs = Escribir-Geojson -sw $sw -ruta $rutaUs
            $sw.Write(";`n")
            Write-Host ("     Estados Unidos: {0:N0} puntos" -f $nUs)
        }
        if ($hayTon) {
            $sw.Write("const DATOS_TON = ")
            $nTon = Escribir-Geojson -sw $sw -ruta $rutaTon
            $sw.Write(";`n")
            Write-Host ("     solo con tonelaje: {0:N0} puntos" -f $nTon)
        }
    }
    if (-not $hayTon) {
        Write-Host "     AVISO: falta tonelaje_extra.geojson; corre scripts\09_puntos_tonelaje.ps1" -ForegroundColor Yellow
    }

    $sw.Write("const DATOS_CAL = ")
    $sw.Write((Escapar $cal))
    $sw.Write(";`n</script>`n<script>`n")
    $sw.Write((EscaparCodigo $js))
    $sw.Write("`n</script>")
    $sw.Write($despues)
} finally {
    $sw.Close()
}

if ($script:escritos -eq 0) {
    Remove-Item $salida -Force
    throw ("El filtro no dejo ningun punto. Revisa que -Pais y -Fuente esten bien escritos. " +
           "Paises validos: los que salen en las pestanas del visor. " +
           "Fuentes validas: sernageomin, segemar, ingemmet, sergeomin, geoscience_au, " +
           "sgb, sgc, dinamige, mrds.")
}

# --- COMPROBACION ESTRUCTURAL -------------------------------------------
# Cuenta las etiquetas de script del archivo generado. Si una etiqueta de
# cierre se cuela dentro de los datos o del codigo, sobra un cierre y el
# navegador corta el bloque antes de tiempo: el archivo "se genera bien",
# pesa lo esperado, y al abrirlo no funciona nada.
# Ya paso una vez (ver EscaparCodigo). Generar no es comprobar.
# Se lee por trozos con solape, para no cargar 95 MB en memoria y para que no
# se pierda una etiqueta partida justo entre dos trozos.
Write-Host "Comprobando..."
$abren = 0; $cierran = 0
$fs = [IO.File]::OpenRead($salida)
$sr = New-Object IO.StreamReader($fs)
$solape = ""
while (-not $sr.EndOfStream) {
    $buf = New-Object char[] 1048576
    $n = $sr.Read($buf, 0, $buf.Length)
    if ($n -le 0) { break }
    $trozo = $solape + (-join $buf[0..($n-1)])
    $abren   += ([regex]::Matches($trozo, '<script')).Count
    $cierran += ([regex]::Matches($trozo, '</script')).Count
    # el solape se vuelve a contar, asi que se descuenta lo que ya se conto
    if ($solape -ne "") {
        $abren   -= ([regex]::Matches($solape, '<script')).Count
        $cierran -= ([regex]::Matches($solape, '</script')).Count
    }
    $solape = $trozo.Substring([Math]::Max(0, $trozo.Length - 16))
}
$sr.Close(); $fs.Close()

if ($abren -ne $cierran) {
    throw ("ARCHIVO ROTO: $abren etiquetas <script> y $cierran de cierre. " +
           "Sobra o falta un cierre, asi que el navegador va a cortar un bloque " +
           "antes de tiempo y el visor no va a funcionar. Lo mas probable es que " +
           "una etiqueta de cierre se haya colado en los datos o en app.js. " +
           "Revisa EscaparCodigo y Escapar en este mismo script.")
}
Write-Host ("     {0} bloques de script, bien cerrados" -f $abren)

$mb = [math]::Round((Get-Item $salida).Length / 1MB, 2)
Write-Host ""
Write-Host "  LISTO: $salida" -ForegroundColor Green
Write-Host ("  Contiene: {0:N0} puntos de {1:N0}" -f $script:escritos, $script:leidos)
Write-Host "  Peso: $mb MB"
Write-Host ""
if ($mb -gt 60) {
    Write-Host "  AVISO GRANDE: $mb MB. Esto ya no se manda por ningun correo, y al" -ForegroundColor Yellow
    Write-Host "  abrirlo el navegador tiene que interpretar todos esos MB de una vez." -ForegroundColor Yellow
    Write-Host "  Pruebalo antes de pasarselo a alguien." -ForegroundColor Yellow
    Write-Host ""
} elseif ($mb -gt 10) {
    Write-Host "  AVISO: $mb MB es mucho para mandar por correo y tarda en abrir." -ForegroundColor Yellow
    Write-Host "  Para una copia mas liviana, filtra. Por ejemplo:" -ForegroundColor Yellow
    Write-Host "     -Pais Chile" -ForegroundColor Yellow
    Write-Host "     -Fuente sernageomin" -ForegroundColor Yellow
    Write-Host "     -Pais Brasil -Fuente sgb" -ForegroundColor Yellow
    Write-Host "  La copia filtrada avisa en el pie que no es la base completa." -ForegroundColor Yellow
    Write-Host ""
}
Write-Host "  Para enviarlo: subelo a una nube y comparte el enlace."
Write-Host "  Muchos correos corporativos bloquean los adjuntos .html, asi que"
Write-Host "  conviene el enlace o comprimirlo en .zip antes de adjuntar."
Write-Host "  Quien lo reciba solo tiene que abrirlo con doble clic (necesita internet)."
