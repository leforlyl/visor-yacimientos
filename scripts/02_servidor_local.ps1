# =============================================================================
#  Servidor web local para probar el visor
#  El visor carga los datos con fetch(), y eso no funciona abriendo el .html
#  directamente (el navegador lo bloquea). Este script levanta un servidor
#  minimo en http://localhost:8080/
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\02_servidor_local.ps1
#         ... -Puerto 8081   si el 8080 esta ocupado
#         ... -Gzip          comprime el texto. NO usar en localhost: esta
#                            medido que ahi sale mas lento. Ver COMPRESION.
#  Cortar con Ctrl+C.
# =============================================================================

param([int]$Puerto = 8080, [switch]$Gzip)

$raiz = Join-Path (Split-Path -Parent $PSScriptRoot) "visor"
if (-not (Test-Path $raiz)) { Write-Error "No existe la carpeta visor en $raiz"; exit 1 }

$MIME = @{
    ".html"="text/html; charset=utf-8"; ".css"="text/css; charset=utf-8"
    ".js"="application/javascript; charset=utf-8"; ".json"="application/json; charset=utf-8"
    ".geojson"="application/geo+json; charset=utf-8"; ".png"="image/png"
    ".jpg"="image/jpeg"; ".svg"="image/svg+xml; charset=utf-8"; ".ico"="image/x-icon"
    ".webp"="image/webp"; ".pmtiles"="application/octet-stream"
}

# ---------------------------------------------------------------- COMPRESION
# APAGADA POR OMISION, Y ESTA MEDIDO POR QUE.
#
# El geojson son 22,6 MB y comprime 11,6 veces: queda en 1,95 MB. Parece una
# mejora obvia, pero en localhost NO LO ES. Medido contra este mismo servidor,
# ya precomprimido y sirviendo de memoria (dos intentos cada uno, en caliente):
#
#     crudo, 22,6 MB ....  200 ms
#     gzip,  1,95 MB .... 1001 ms
#
# En loopback no hay ancho de banda que ahorrar, asi que los MB que no se
# mandan no compran nada, y en cambio el navegador tiene que descomprimir los
# 22,6 MB y vacia el socket mas lento. El servidor pasa de enviar en ~200 ms a
# quedarse 1 s esperando. Antes de prenderlo, medir, no suponer.
#
# Sirve cuando el visor se publica en una red de verdad (un servidor de la
# empresa, una nube), donde mandar 22,6 MB si cuesta. Para eso esta el
# parametro:  -Gzip
$COMPRIMIBLE = @(".html", ".css", ".js", ".json", ".geojson", ".svg")

# Comprimir los 22,6 MB toma ~886 ms, asi que se hace UNA vez y se guarda en
# memoria. La clave incluye la fecha de modificacion: si se regenera el
# geojson con el script 01 y el servidor sigue arriba, se vuelve a comprimir
# solo. Sin eso, el servidor seguiria sirviendo los datos viejos.
$cacheGz = @{}

function Comprimir([byte[]]$datos) {
    $ms = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionLevel]::Optimal, $true)
    $gz.Write($datos, 0, $datos.Length)
    $gz.Close()
    return $ms.ToArray()
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Puerto)
try { $listener.Start() }
catch { Write-Error "No se pudo abrir el puerto $Puerto. Probablemente ya esta en uso. Prueba: -Puerto 8081"; exit 1 }

# Con -Gzip se comprime de entrada lo que pide TODA carga del visor. Si se
# dejara para el primer pedido, ese pedido pagaria los ~886 ms del geojson, y
# como el servidor atiende una conexion a la vez tambien demoraria todo lo demas
# que el navegador pidio en paralelo. Mejor pagarlo aca, antes de avisar que
# esta listo. Los yacimientos de Estados Unidos NO van: son 71 MB, se piden solo
# si alguien aprieta el boton, y comprimirlos aca demoraria el arranque a todos.
if ($Gzip) {
    Write-Host "  Precomprimiendo..." -ForegroundColor DarkGray
    foreach ($rel in @("index.html", "css\estilos.css", "js\app.js",
                       "datos\yacimientos.geojson", "datos\calidad.json")) {
        $p = [System.IO.Path]::GetFullPath((Join-Path $raiz $rel))
        if (-not (Test-Path $p -PathType Leaf)) { continue }
        $i = Get-Item $p
        if ($i.Length -le 4096) { continue }
        $cacheGz["$p|$($i.LastWriteTimeUtc.Ticks)"] = Comprimir ([System.IO.File]::ReadAllBytes($p))
    }
}

Write-Host ""
Write-Host "  Visor disponible en:  http://localhost:$Puerto/" -ForegroundColor Green
Write-Host "  Sirviendo:            $raiz"
if ($Gzip) {
    Write-Host "  Compresion:           gzip, de memoria (22,6 MB -> 1,95 MB)" -ForegroundColor Yellow
    Write-Host "                        en localhost esto va MAS LENTO. Ver el comentario del script."
} else {
    Write-Host "  Compresion:           apagada (en localhost sale mas rapido asi)"
}
Write-Host "  Ctrl+C para detener."
Write-Host ""

try {
    while ($true) {
        $cli = $listener.AcceptTcpClient()
        try {
            $ns = $cli.GetStream()
            $ns.ReadTimeout = 5000

            # ---- leer la peticion (solo necesitamos la primera linea)
            $buf = New-Object byte[] 8192
            $leidos = $ns.Read($buf, 0, $buf.Length)
            if ($leidos -le 0) { $cli.Close(); continue }
            $req = [System.Text.Encoding]::ASCII.GetString($buf, 0, $leidos)
            $linea = ($req -split "`r`n")[0]
            $partes = $linea -split ' '
            if ($partes.Count -lt 2) { $cli.Close(); continue }
            $ruta = [System.Uri]::UnescapeDataString(($partes[1] -split '\?')[0])

            if ($ruta -eq "/") { $ruta = "/index.html" }
            if ($ruta.EndsWith("/")) { $ruta += "index.html" }
            # el visor puede quedar bajo /visor/ al publicarse; aceptamos ambos
            if ($ruta -like "/visor/*") { $ruta = $ruta.Substring(6) }

            $rel = $ruta.TrimStart('/') -replace '/', '\'
            $archivo = Join-Path $raiz $rel

            # evita salir de la carpeta raiz
            $full = [System.IO.Path]::GetFullPath($archivo)
            $rootFull = [System.IO.Path]::GetFullPath($raiz)
            $dentro = $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)

            # El navegador avisa en Accept-Encoding si entiende gzip. Se lee
            # del mismo buffer de 8 KB que ya trajo la peticion: las cabeceras
            # entran de sobra ahi. Si no aparece, se manda crudo y listo.
            $aceptaGz = $Gzip -and ($req -match '(?im)^Accept-Encoding:.*\bgzip\b')

            if ($dentro -and (Test-Path $full -PathType Leaf)) {
                $info = Get-Item $full
                $ext = [System.IO.Path]::GetExtension($full).ToLower()
                $tipo = if ($MIME.ContainsKey($ext)) { $MIME[$ext] } else { "application/octet-stream" }
                $crudo = $info.Length

                # OJO CON EL ORDEN. Primero la cache, DESPUES el disco.
                # La version anterior hacia ReadAllBytes y recien ahi miraba la
                # cache: leia los 22,6 MB del geojson en CADA pedido para
                # tirarlos a la basura y mandar la copia comprimida. Eso solo
                # costaba 1,7 s por pedido, y encima desde una carpeta de
                # OneDrive. Si se toca este bloque, que el disco siga siendo el
                # ultimo recurso.
                # Bajo 4 KB no se comprime: lo que ahorra se lo come la cabecera
                # y el trabajo de descomprimir.
                $cron = [Diagnostics.Stopwatch]::StartNew()
                $deCache = $false
                $bytes = $null
                $cabGz = ""
                if ($aceptaGz -and ($COMPRIMIBLE -contains $ext) -and $crudo -gt 4096) {
                    $clave = "$full|$($info.LastWriteTimeUtc.Ticks)"
                    $deCache = $cacheGz.ContainsKey($clave)
                    if (-not $cacheGz.ContainsKey($clave)) {
                        # se limpia lo viejo del mismo archivo, para no dejar en
                        # memoria todas las versiones de un geojson de 22 MB
                        @($cacheGz.Keys) | Where-Object { $_ -like "$full|*" } |
                            ForEach-Object { $cacheGz.Remove($_) }
                        $cacheGz[$clave] = Comprimir ([System.IO.File]::ReadAllBytes($full))
                    }
                    $bytes = $cacheGz[$clave]
                    $cabGz = "Content-Encoding: gzip`r`nVary: Accept-Encoding`r`n"
                }
                if ($null -eq $bytes) { $bytes = [System.IO.File]::ReadAllBytes($full) }

                $cab = "HTTP/1.1 200 OK`r`nContent-Type: $tipo`r`nContent-Length: $($bytes.Length)`r`n" +
                       $cabGz +
                       "Cache-Control: no-cache`r`nAccess-Control-Allow-Origin: *`r`nConnection: close`r`n`r`n"
                $cabB = [System.Text.Encoding]::ASCII.GetBytes($cab)
                $msArmar = $cron.ElapsedMilliseconds
                $ns.Write($cabB, 0, $cabB.Length)
                $ns.Write($bytes, 0, $bytes.Length)
                $ns.Flush()
                # el tiempo va en el log a proposito: es la unica forma de ver
                # si la cache esta acertando sin tener que medir desde afuera
                if ($cabGz -ne "") {
                    Write-Host ("  200  {0}  ({1:N0} KB gzip, era {2:N0} KB)  armar {3} ms, enviar {4} ms{5}" -f `
                        $ruta, ($bytes.Length/1KB), ($crudo/1KB), $msArmar,
                        ($cron.ElapsedMilliseconds - $msArmar), $(if ($deCache) { "" } else { "  COMPRIMIDO AHORA" }))
                } else {
                    Write-Host ("  200  {0}  ({1:N0} KB)  {2} ms" -f $ruta, ($bytes.Length/1KB), $cron.ElapsedMilliseconds)
                }
            } else {
                $cuerpo = [System.Text.Encoding]::UTF8.GetBytes("404 - no encontrado: $ruta")
                $cab = "HTTP/1.1 404 Not Found`r`nContent-Type: text/plain; charset=utf-8`r`n" +
                       "Content-Length: $($cuerpo.Length)`r`nConnection: close`r`n`r`n"
                $cabB = [System.Text.Encoding]::ASCII.GetBytes($cab)
                $ns.Write($cabB, 0, $cabB.Length)
                $ns.Write($cuerpo, 0, $cuerpo.Length)
                Write-Host ("  404  {0}" -f $ruta) -ForegroundColor DarkYellow
            }
            $ns.Flush()
        } catch {
            # conexion cortada por el navegador: normal, se ignora
        } finally {
            $cli.Close()
        }
    }
} finally {
    $listener.Stop()
    Write-Host "Servidor detenido."
}
