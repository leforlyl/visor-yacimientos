# =============================================================================
#  Visor de Yacimientos Mineros - Generacion de datos
#
#  Une VARIAS fuentes en un solo GeoJSON, cada punto marcado con su procedencia.
#  Nunca se fusionan ni se deduplican entre si: tienen calidad y vigencia muy
#  distintas y el visor permite filtrar por fuente.
#
#    1. datos_origen\Yacimientos.xlsx          -> compilacion propia, que se publica
#                                                 como CINCO fuentes, una por servicio
#                                                 geologico nacional (ver $EXCEL_FUENTE):
#                                                 "sernageomin"   Chile
#                                                 "segemar"       Argentina
#                                                 "ingemmet"      Peru
#                                                 "sergeomin"     Bolivia
#                                                 "geoscience_au" Australia
#    2. datos_origen\oficiales\br_sgb.geojson  -> "sgb"        Servico Geologico do Brasil
#    3. datos_origen\oficiales\co_sgc.geojson  -> "sgc"        Servicio Geologico Colombiano
#    4. datos_origen\oficiales\uy_dinamige...  -> "dinamige"   DINAMIGE Uruguay
#    5. datos_origen\mrds_paises\*.csv         -> "mrds"       USGS, SOLO Ecuador,
#                                                 Paraguay y Venezuela
#
#  Brasil, Colombia y Uruguay salieron de MRDS (congelado desde 2011) y pasaron a
#  su servicio geologico nacional. Los otros tres siguen en MRDS porque no existe
#  una fuente abierta mejor. La lista esta en $MRDS_OMITIR, mas abajo.
#
#  Los tres GeoJSON oficiales los baja scripts\05_descargar_fuentes_oficiales.ps1.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1
#
#  NOTA: este script evita literales con tildes a proposito. PowerShell 5.1 lee
#  los .ps1 sin BOM como ANSI y rompe los acentos. Todo lo que sale con tilde
#  viene del CSV o del GeoJSON (que si se leen como UTF-8) o lo pone el front-end
#  desde un codigo.
# =============================================================================

$ErrorActionPreference = "Stop"
$inv = [System.Globalization.CultureInfo]::InvariantCulture

$raiz    = Split-Path -Parent $PSScriptRoot
$xlsx    = Join-Path $raiz "datos_origen\Yacimientos.xlsx"
if (-not (Test-Path $xlsx)) { $xlsx = "C:\Users\alefo\Downloads\Yacimientos.xlsx" }
$dirMrds = Join-Path $raiz "datos_origen\mrds_paises"
$dirOfi  = Join-Path $raiz "datos_origen\oficiales"
$tmpCsv  = Join-Path $env:TEMP "yacimientos_consolidado.csv"
$destDir = Join-Path $raiz "visor\datos"
$dest    = Join-Path $destDir "yacimientos.geojson"
# Estados Unidos va en archivo aparte y se carga solo si el usuario lo pide.
# Son 228.403 puntos y 71 MB: el 88% de MRDS. Metidos en el archivo base harian
# que el visor tardara en abrir para todos, incluso para quien solo mira Chile,
# y el HTML autocontenido del script 04 quedaria imposible de mandar por correo.
$destUs  = Join-Path $destDir "yacimientos_us.geojson"
$destQa  = Join-Path $raiz "visor\datos\calidad.json"

if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Path $destDir -Force | Out-Null }

# ---------------------------------------------------------------- utilidades
function Deacc([string]$s) {
    if ([string]::IsNullOrEmpty($s)) { return "" }
    $n = $s.Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $n.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($ch)
        }
    }
    return $sb.ToString()
}
function Key([string]$s) { return (Deacc $s).ToLower().Trim() -replace '\s+', ' ' }
function Clean([string]$s) {
    if ($null -eq $s) { return "" }
    return ($s -replace '\s+', ' ').Trim()
}
function Num([string]$v) {
    if ($null -eq $v) { return $null }
    $v = $v.Trim(); if ($v -eq "") { return $null }
    $v = $v -replace ',', '.'
    $d = 0.0
    if ([double]::TryParse($v, [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $d }
    return $null
}

# ------------------------------------------------------- 1. Excel -> CSV
Write-Host "1/5  Leyendo Excel..."
$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false; $xl.DisplayAlerts = $false
$wb = $xl.Workbooks.Open($xlsx, 0, $true)
$ws = $wb.Worksheets.Item("Consolidado")
$ws.Copy()
$nwb = $xl.ActiveWorkbook
if (Test-Path $tmpCsv) { Remove-Item $tmpCsv -Force }
$nwb.SaveAs($tmpCsv, 62)   # xlCSVUTF8
$nwb.Close($false); $wb.Close($false); $xl.Quit()
[void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl); [GC]::Collect()

# EL SEPARADOR LO DECIDE WINDOWS, NO ESTE SCRIPT.
# Excel escribe el CSV con el separador de lista de la configuracion regional
# del equipo. Aqui estaba fijo en ';' y el dia que esa configuracion paso a
# ',' (9-11-2026) el script se rompio EN SILENCIO: Import-Csv devolvio una
# sola columna por fila, ninguna fila tenia Latitud, las 13.616 se descartaron
# "por coordenada" y salio un visor con 41.231 puntos en vez de 54.720, SIN
# Chile, Argentina, Peru, Bolivia ni Australia. No dio ningun error.
# Por eso ahora se detecta mirando la cabecera, y se comprueba que las columnas
# que de verdad hacen falta esten ahi.
$cabecera = Get-Content $tmpCsv -TotalCount 1
$nComa = ([regex]::Matches($cabecera, ',')).Count
$nPyC  = ([regex]::Matches($cabecera, ';')).Count
$delim = if ($nPyC -gt $nComa) { ';' } else { ',' }
Write-Host ("     separador detectado: '{0}'  ({1} comas, {2} punto y coma en la cabecera)" -f $delim, $nComa, $nPyC)

$data = Import-Csv $tmpCsv -Delimiter $delim -Encoding UTF8
Write-Host "     $($data.Count) filas leidas"

# Red de seguridad: si las columnas clave no aparecen, PARAR. Seguir sin ellas
# produce un entregable que parece correcto y no lo es, que es peor que un
# error. Se comprueba por coincidencia parcial porque los encabezados reales
# llevan sufijo ("Latitud (Y)", "Longitud (X)").
$cols = @($data[0].PSObject.Properties.Name)
foreach ($req in @('Pais', 'Latitud', 'Longitud')) {
    if (-not ($cols -match [regex]::Escape($req))) {
        throw ("El CSV que genero Excel no trae la columna '$req'. Se leyeron " +
               "$($data.Count) filas con $($cols.Count) columnas usando el separador '$delim'. " +
               "Suele ser el separador de lista de Windows: revisa " +
               "Configuracion regional, o la hoja 'Consolidado' del Excel. " +
               "Columnas vistas: " + (($cols | Select-Object -First 8) -join ' | '))
    }
}

# ------------------------------------------------------- 2. Diccionarios
# Simbolos quimicos reconocidos (clave = minusculas sin tilde)
$SIMBOLOS = @{}
foreach ($s in @("Cu","Au","Ag","Fe","Pb","Zn","Mo","Mn","W","Sb","Ni","Co","Cr","As","V","Cd","Sn","Hg","U","Li","B","Ti","Bi","Te","Se","Al","K","Na","Mg","Ca","S","P","I","Re","Pt","Pd","Zr","Nb","Ta","Ba","Sr","Be","Ge","Ga","In","Tl","Th","Rb","Cs","F","Y","Sc","Hf")) {
    $SIMBOLOS[$s.ToLower()] = $s
}
# Alias de texto -> simbolo
$ALIAS = @{
    "litio"="Li"; "berilo"="Be"; "espodumeno"="Li"; "columbita"="Nb"; "bismutina"="Bi";
    "torita"="Th"; "electrum"="Au"; "boratos"="B"; "borato"="B"; "oro"="Au"; "plata"="Ag";
    "cobre"="Cu"; "hierro"="Fe"; "plomo"="Pb"; "zinc"="Zn"; "estano"="Sn"; "antimonio"="Sb";
    "manganeso"="Mn"; "molibdeno"="Mo"; "wolframio"="W"; "tungsteno"="W"; "uranio"="U";
    "etr"="REE"; "ree"="REE"; "tierras raras"="REE"; "egp"="PGE"; "pge"="PGE";
    "kcl"="K"; "na2so4"="Na"; "sales de na"="Na"; "sulfato de na"="Na"; "tho2"="Th";
    "etr+y"="REE"; "etr-th"="REE"; "u-th-etr"="REE"; "coal"="Carbon"
}
# ---------------------------------------------------------------------------
# Elementos escritos con su nombre, para resolver frases descriptivas.
#
# POR QUE EXISTE ESTO: SERNAGEOMIN anota los salares como "Compuestos de Litio",
# "Compuestos de Potasio", "Compuestos de Boro". Ninguna de esas frases era un
# simbolo ni estaba en $ALIAS, asi que el elemento se perdia y el punto quedaba
# SIN NINGUN commodity. Resultado: el Salar de Atacama no aparecia al filtrar
# por Li, y en su ficha solo se veia el grupo "No metalico".
$ELEMENTO = @{
    "litio"="Li";      "potasio"="K";     "sodio"="Na";      "boro"="B"
    "calcio"="Ca";     "azufre"="S";      "enxofre"="S";     "aluminio"="Al"
    "magnesio"="Mg";   "hierro"="Fe";     "ferro"="Fe";      "fosforo"="P"
    "bario"="Ba";      "estroncio"="Sr";  "cobre"="Cu";      "plomo"="Pb"
    "zinc"="Zn";       "cinc"="Zn";       "oro"="Au";        "plata"="Ag"
    "manganeso"="Mn";  "titanio"="Ti";    "cromo"="Cr";      "niquel"="Ni"
    "cobalto"="Co";    "molibdeno"="Mo";  "estano"="Sn";     "antimonio"="Sb"
    "bismuto"="Bi";    "uranio"="U";      "torio"="Th";      "berilio"="Be"
    "circonio"="Zr";   "zirconio"="Zr";   "niobio"="Nb";     "tantalio"="Ta"
    "vanadio"="V";     "mercurio"="Hg";   "arsenico"="As";   "fluor"="F"
    "cadmio"="Cd";     "selenio"="Se";    "wolframio"="W";   "tungsteno"="W"
    "platino"="Pt";    "paladio"="Pd"
}
# "<forma quimica> de <elemento>". Asi escribe SERNAGEOMIN los salares y la SGC
# varios no metalicos ("Cloruro de Sodio-NaCl").
$FORMA_QUIMICA = @("compuestos","compuesto","sulfatos","sulfato","carbonatos","carbonato",
                   "cloruros","cloruro","oxidos","oxido","nitratos","nitrato",
                   "silicatos","silicato","fosfatos","fosfato","sales","sal")
# Minerales y frases sueltas cuyo commodity es inequivoco pero que no son ni un
# simbolo ni "<forma> de <elemento>"
$ALIAS_FRASE = @{
    "baritina"="Ba";            "barita"="Ba";           "fosforita"="P"
    "rocas fosforicas"="P";     "roca fosforica"="P"
    "fosfato"="P";              "fosfatos"="P"
    "uranio en rocas volcanicas"="U"
    "uranio en rocas sedimentarias"="U"

    # Minerales de mena: el nombre no lleva el elemento adentro, asi que no hay
    # forma de deducirlo por patron. Solo van los INEQUIVOCOS, o sea aquellos
    # cuyo unico sentido economico es ese elemento.
    "scheelita"="W";   "sheelita"="W";    "scheelite"="W"     # CaWO4, la mena de tungsteno
    "wolframita"="W";  "volframita"="W";  "wolframite"="W"
    "magnesita"="Mg";  "magnesite"="Mg"                        # MgCO3
    "fluorita"="F";    "fluorite"="F";    "fluorina"="F"       # CaF2
    "ilmenita"="Ti";   "ilmenite"="Ti"                         # FeTiO3
    "rutilo"="Ti";     "rutile"="Ti"                           # TiO2
    "apatita"="P";     "apatite"="P"
    "celestina"="Sr";  "celestita"="Sr";  "celestite"="Sr"     # SrSO4
    "hematita"="Fe";   "hematite"="Fe";   "magnetita"="Fe";  "magnetite"="Fe"
    "casiterita"="Sn"; "cassiterita"="Sn";"cassiterite"="Sn"   # SnO2
    "galena"="Pb"                                              # PbS
    "cinabrio"="Hg";   "cinnabar"="Hg"                         # HgS
    "cromita"="Cr";    "chromite"="Cr"                         # FeCr2O4
    "molibdenita"="Mo";"molybdenite"="Mo"                      # MoS2
    "espodumenio"="Li"                                         # grafia portuguesa
}
# ---------------------------------------------------------------------------
# COMMODITIES CON NOMBRE, que no son simbolos quimicos.
#
# El visor YA tenia tres asi: REE, PGE y Carbon. O sea que esto no es un
# modelo nuevo, es el mismo patron. Lo decidio el usuario el 2026-10-24.
#
# POR QUE NO SE MAPEAN AL ELEMENTO: el diamante y el grafito son carbono, pero
# mapearlos a C seria el mismo error que no cometer con la turmalina. Se
# explotan COMO MINERAL, no como mena del elemento; nadie busca "un yacimiento
# de carbono" cuando busca diamantes, y el grafito quedaria mezclado con el
# carbon mineral, que es otro mercado.
#
# NO entran los aridos (arena, grava, granito, brita, marmol, arcilla comun):
# son 12.351 puntos brasilenos y dejarian el filtro de commodities dominado
# por arena y grava, que es justo lo que nadie filtra. Siguen visibles por
# recurso_orig y por el grupo "no metalico".
#
# Tampoco entra el cuarzo (~1.100 puntos) porque el texto mezcla cosas
# distintas: "Quartzito" es roca de construccion y "Quartzo rosa" o "hialino"
# son material de gema. Habria que separarlos primero.
$COMMODITY_NOMBRE = @{
    "diamante"="Diamante";   "diamond"="Diamante"
    "grafita"="Grafito";     "grafito"="Grafito";   "graphite"="Grafito"
    "grafito-c"="Grafito"
    "talco"="Talco";         "talc"="Talco";        "talc-soapstone"="Talco"
    "silica"="Silice"
    "yeso"="Yeso";           "gesso"="Yeso";        "gypsum"="Yeso"
    "gypsum-anhydrite"="Yeso"
    "asbesto"="Asbesto";     "asbestos"="Asbesto";  "amianto"="Asbesto"
    "mica"="Mica"
    # Una sola etiqueta para todas las piedras preciosas, en vez de una por
    # piedra: son pocas cada una y asi el filtro no se llena de variedades.
    "esmeralda"="Gemas";     "esmeralda_gema"="Gemas"
    "turmalina"="Gemas";     "tourmaline"="Gemas"
    "granada"="Gemas";       "garnet"="Gemas"
    "gema"="Gemas";          "gemstone"="Gemas"
    "semiprecious gemstone"="Gemas"
    "zafiro"="Gemas";        "sapphire"="Gemas"
    "rubi"="Gemas";          "ruby"="Gemas";        "jade"="Gemas"
    "crisoberilo"="Gemas";   "alexandrita"="Gemas"
    "agua marinha"="Gemas";  "morganita"="Gemas";   "topazio"="Gemas"
    "calcedonia gemologica"="Gemas"
}
# Sigue sin mapearse la PIRITA: son 5 sitios en MRDS y es ambigua, se exploto
# por azufre y no como mena de hierro. Tampoco N, Cl, Br ni Ra, por volumen.

# Saca el simbolo de una frase descriptiva. "" si no reconoce nada.
#
# OJO, ESTO ES IMPORTANTE: lo que sale de aqui se suma a `commodities` pero NO
# cuenta para decidir si el deposito es metalico o no. El Salar de Atacama tiene
# litio y aun asi SERNAGEOMIN lo clasifica como industrial (RMI). Esa
# clasificacion es del origen y no se toca: lo unico que hacemos es agregar que
# ademas el elemento es Li.
function Simbolo-DeFrase([string]$k) {
    if ($k -eq "") { return "" }
    if ($ELEMENTO.ContainsKey($k))    { return $ELEMENTO[$k] }
    if ($ALIAS_FRASE.ContainsKey($k)) { return $ALIAS_FRASE[$k] }
    # commodities con nombre (Diamante, Grafito, Gemas...). Van despues de los
    # elementos para que, si alguna vez un nombre chocara con un simbolo, gane
    # el simbolo y no cambie nada de lo que ya funcionaba.
    if ($COMMODITY_NOMBRE.ContainsKey($k)) { return $COMMODITY_NOMBRE[$k] }
    if ($k -match '^(.+?) de (.+)$') {
        $forma = $matches[1].Trim()
        # "oxido de hierro para pigmentos" -> se queda con "hierro"
        $elem  = (($matches[2] -split ' para | con | y ')[0]).Trim()
        if (($FORMA_QUIMICA -contains $forma) -and $ELEMENTO.ContainsKey($elem)) {
            return $ELEMENTO[$elem]
        }
    }
    return ""
}

# Junta los simbolos normales con los sacados de frases, sin repetir. Se llama
# DESPUES de calcular el grupo, a proposito (ver el comentario de arriba).
#
# OJO CON LA COMA DEL return. PowerShell DESENVUELVE los arrays de un solo
# elemento al devolverlos desde una funcion: sin la coma, `return @("Li")`
# entrega el string "Li" suelto, y despues ConvertTo-Json escribe
#   "commodities":"Li"   en vez de   "commodities":["Li"]
# Esto ya rompio 12.018 registros una vez. La coma fuerza que salga el array
# entero como UN solo objeto.
#
# Y NO envolver la llamada con @(): la coma y el @() se SUMAN y queda
# [["Cu"]] en vez de ["Cu"]. Una de las dos, no las dos.
function Unir-Simbolos($simb, $extra) {
    if ($null -eq $extra -or $extra.Count -eq 0) { return ,@($simb) }
    $t = New-Object Collections.ArrayList
    foreach ($x in $simb)  { [void]$t.Add($x) }
    foreach ($x in $extra) { [void]$t.Add($x) }
    return ,@($t | Select-Object -Unique)
}
# ---------------------------------------------------------------------------

# Terminos que son TIPO DE DEPOSITO, no commodity (sobre todo Peru)
$TIPO_DEP = @(
    "vetas","veta","placer","aluviales","epitermal","epitermales","skarn","polimetalicos",
    "porfido","porfidos","orogenicos","metamorfogenicos","mississippi valley","iocg",
    "sedex","sulfuro masivo","kuroko","mantos","diseminado","stockwork","cuerpo","brechas",
    "uranio en rocas volcanicas","oxidos de fe-cu-au","bonanza","intrusivos"
)
# Fragmentos que aparecen al partir por parentesis y no son un recurso aparte:
# "ARENA (GRUESA/FINA)" -> arena + gruesa + fina ; "PIEDRA (CONSTRUCCION)" -> piedra + construccion
$FRAGMENTO = @("fina","gruesa","construccion","mediana")
# Terminos no metalicos / industriales
$NO_MET = @(
    "aridos","arena","arenas","arcilla","arcillas","marmol","caolin","granito","tosca",
    "caliza","calizas","dolomia","dolomias","dolomita","yeso","sal","halita","bentonita",
    "diatomita","perlita","pumicita","travertino","onix","agata","talco","grafito","mica",
    "micas","moscovita","muscovita","feldespato","feldespatos","cuarzo","silice",
    "recursos siliceos","rocas ornamentales","rocas de construccion","piedra","hormigon",
    "grava","canto rodado","coquinas","basalto","gneis","esquisto","filita","anfibolita",
    "tonalita","gabro","andesita","arenisca","cuarcita","toba","ignimbritas","conglomerados",
    "serpentinita","asbesto","sepiolita","illita","alunita","pirofilita","zeolitas",
    "vermiculita","magnesita","celestina","baritina","fluorita","azufre","caliche","turba",
    "broza","suelo seleccion","calcrete","ocres","corindon","granate","andalusita",
    "cordieritita","kinzigita","dioptasa","piedra laja","laterita","calcita","fosfatos",
    "compuestos de azufre","sulfatos de calcio","sulfato de sodio","carbonatos de calcio",
    "rocas fosforicas","vidrios volcanicos","rocas magnesianas","sulfatos de aluminio",
    "compuestos de boro","compuestos de sodio","compuestos de litio","compuestos de potasio",
    "arena silicea","piedra granitica","no especificado","otros","dolomias","gres"
)
$ENERGETICO = @("carbon","carbon antracita","carbon bituminoso","coal","turba","hulla")

# Estado -> codigo canonico
$ESTADO = @{
    "con mina"="con_mina";
    "en exploracion"="exploracion"; "exploracion"="exploracion"; "s_exploracion"="exploracion";
    "explor"="exploracion"; "explor s"="exploracion"; "prospect"="exploracion";
    "exploracionavz"="exploracion_avanzada";
    "produccion"="produccion"; "activa"="produccion";
    "en desarrollo"="desarrollo"; "desarrollo"="desarrollo";
    "factibilidad"="factibilidad"; "pfeas"="factibilidad";
    "inactivo"="paralizado"; "paralizado"="paralizado";
    "cierre"="cierre";
    "abandonada"="abandonado"; "abandon"="abandonado";
    "explotacion antigua"="explotacion_antigua";
    "ampliacion"="ampliacion"; "expans"="ampliacion";
    "sin informacion"="sin_informacion"
}
# Tipo de yacimiento chileno
$TIPO_YAC = @{ "rmm"="metalica"; "rmi"="industrial";
               "mineria metalica"="metalica"; "mineria no metalica"="industrial" }

$PAIS_ISO = @{ "Chile"="CL"; "Argentina"="AR"; "Peru"="PE"; "Bolivia"="BO"; "Australia"="AU"
               "Brasil"="BR"; "Colombia"="CO"; "Ecuador"="EC"; "Paraguay"="PY"
               "Uruguay"="UY"; "Venezuela"="VE" }

# El bloque del Excel se publica como cinco fuentes, una por servicio geologico
# nacional, en vez de una sola "geoinnova".
#
# OJO: el Excel NO trae ninguna columna que diga de que servicio salio cada
# fila. La atribucion es por pais y se apoya en lo que confirmo el usuario
# (2026-10-11): los cinco bloques vienen del servicio geologico nacional de
# cada pais. No esta registrada la edicion ni el ano de descarga de ninguno.
# Si alguna fila entrara con otro origen, quedaria mal etiquetada.
$EXCEL_FUENTE = [ordered]@{ "CL"="sernageomin"; "AR"="segemar"; "PE"="ingemmet"
                            "BO"="sergeomin";   "AU"="geoscience_au" }
# Reserva para una fila de pais no reconocido: se queda con la etiqueta vieja.
$EXCEL_OTRA    = "geoinnova"
$FUENTES_EXCEL = @($EXCEL_OTRA) + @($EXCEL_FUENTE.Values)

# ---------------------------------------------------- diccionarios MRDS (ingles)
# archivo -> nombre de pais, codigo y caja envolvente aproximada para control
$MRDS_PAIS = @{
    "uruguay"   = @{ pais="Uruguay";   bbox=@(-35.1, -30.0, -58.5, -53.0) }
    "brasil"    = @{ pais="Brasil";    bbox=@(-34.0,   5.3, -74.1, -34.7) }
    "paraguay"  = @{ pais="Paraguay";  bbox=@(-27.7, -19.2, -62.7, -54.2) }
    "ecuador"   = @{ pais="Ecuador";   bbox=@( -5.1,   1.7, -92.1, -75.1) }  # incluye Galapagos
    "colombia"  = @{ pais="Colombia";  bbox=@( -4.3,  13.5, -82.1, -66.8) }  # -82 incluye San Andres
    "venezuela" = @{ pais="Venezuela"; bbox=@(  0.6,  12.3, -73.4, -59.8) }
}
# Paises que YA NO se leen de MRDS porque tienen fuente oficial propia.
# Si alguna vez quieres volver a verlos desde MRDS, saca el pais de esta lista.
# Los CSV por pais de datos_origen\mrds_paises\ quedaron todos obsoletos: ahora
# MRDS entra por una sola via, el mrds_mundial.geojson que arma el script 07
# desde el volcado relacional completo. Esa via deduplica con Dups.txt (84.301
# pares colapsados con union-find) y trae continente, tamano de deposito y
# commodity principal, cosas que los CSV no tenian. Si se dejaran las dos,
# Ecuador, Paraguay y Venezuela saldrian duplicados.
$MRDS_OMITIR = @("brasil", "colombia", "uruguay", "ecuador", "paraguay", "venezuela")

# MRDS mundial, ya en el modelo del visor. Se concatena tal cual en la
# escritura, sin volver a normalizar punto por punto: son 248.881 features y
# pasarlos por el bucle de PowerShell agregaria horas.
$MRDS_MUNDIAL = Join-Path $raiz "datos_origen\oficiales\mrds_mundial.geojson"

# Continente por pais. Los puntos de MRDS ya lo traen del script 07; esto es
# para los que salen del Excel y de los servicios nacionales, que antes no lo
# necesitaban porque eran solo once paises. Ahora el visor filtra por
# continente y lo tienen que traer todos.
$CONTINENTE = @{
    "Chile"="America del Sur"; "Argentina"="America del Sur"; "Peru"="America del Sur"
    "Bolivia"="America del Sur"; "Brasil"="America del Sur"; "Colombia"="America del Sur"
    "Uruguay"="America del Sur"; "Venezuela"="America del Sur"; "Ecuador"="America del Sur"
    "Paraguay"="America del Sur"; "Australia"="Oceania"
}
# dev_stat de MRDS -> codigo canonico del visor
$MRDS_ESTADO = @{
    "producer"="produccion"; "past producer"="explotacion_antigua";
    "prospect"="exploracion"; "occurrence"="ocurrencia";
    "plant"="planta"; "unknown"="sin_informacion"
}
# Nombres de commodity de MRDS -> simbolo quimico. Lo que no esta aqui se guarda
# como texto; no se inventa un simbolo.
$MRDS_SIMB = @{
    "gold"="Au"; "silver"="Ag"; "iron"="Fe"; "copper"="Cu"; "lead"="Pb"; "zinc"="Zn";
    "aluminum"="Al"; "manganese"="Mn"; "tin"="Sn"; "platinum"="Pt"; "molybdenum"="Mo";
    "tungsten"="W"; "titanium"="Ti"; "nickel"="Ni"; "uranium"="U"; "zirconium"="Zr";
    "chromium"="Cr"; "niobium (columbium)"="Nb"; "palladium"="Pd"; "ree"="REE";
    "tantalum"="Ta"; "beryllium"="Be"; "antimony"="Sb"; "lithium"="Li"; "cobalt"="Co";
    "thorium"="Th"; "vanadium"="V"; "mercury"="Hg"; "cadmium"="Cd"; "osmium"="Os";
    "bismuth"="Bi"; "pge"="PGE"; "potassium"="K"; "iridium"="Ir"; "rhodium"="Rh";
    "sodium"="Na"; "cesium"="Cs"; "gallium"="Ga"; "germanium"="Ge"; "ruthenium"="Ru";
    "arsenic"="As"; "calcium"="Ca"; "boron-borates"="B"; "fluorine-fluorite"="F";
    "barium-barite"="Ba"; "phosphorus-phosphates"="P"; "sulfur"="S"; "sulfur-pyrite"="S";
    "bromine"="Br"
}
# Commodities no metalicos / industriales de MRDS (se guardan como texto)
$MRDS_NOMET = @(
    "mica","diamond","dimension","stone","limestone","kaolin","quartz","gemstone","marble",
    "clay","sand and gravel","talc-soapstone","silica","crushed/broken","brick clay",
    "asbestos","gypsum-anhydrite","graphite","travertine","diatomite","dolomite","halite",
    "feldspar","fire clay (refractory)","vermiculite","high calcium","rock asphalt",
    "bentonite","kyanite","garnet","corundum","pumice","semiprecious gemstone","zeolites",
    "wollastonite","volcanic materials","mineral pigments","pigment","magnesite"
)
# Calificadores que acompanan a otro commodity ("Limestone, General",
# "Stone, Dimension"): se ignoran para no ensuciar la lista de recursos.
$MRDS_IGNORA = @("general","construction","dimension","crushed/broken","high calcium")
$MRDS_ENER = @("coal","petroleum (oil)")
# Terminos de planta/proceso: no son un recurso del yacimiento
$MRDS_PROCESO = @("metal","contained or metal","refiner","smelter","ferromanganese",
                  "ferrochrome","ferrosilicon","sulfuric acid","sulfides")

# Todos los nombres conocidos, los mas largos primero: asi "sulfur-pyrite" gana
# sobre "sulfur" y "brick clay" sobre "clay".
$MRDS_TODOS = @()
$MRDS_TODOS += $MRDS_SIMB.Keys
$MRDS_TODOS += $MRDS_NOMET
$MRDS_TODOS += $MRDS_ENER
$MRDS_TODOS += $MRDS_PROCESO
$MRDS_TODOS += $MRDS_IGNORA
$MRDS_TODOS = @($MRDS_TODOS | Sort-Object { $_.Length } -Descending)

function Cap([string]$s) {
    # los nombres del diccionario estan en minuscula para poder comparar;
    # para mostrarlos se les sube la primera letra
    if ([string]::IsNullOrEmpty($s)) { return $s }
    return $s.Substring(0,1).ToUpper() + $s.Substring(1)
}

function Split-Mrds([string]$txt) {
    # No se puede partir por coma: varios nombres de MRDS la llevan dentro
    # ("Limestone, General"). Se busca por diccionario, del nombre mas largo al
    # mas corto, borrando lo que ya se reconocio.
    $res = @{ simbolos = New-Object Collections.ArrayList
              textos   = New-Object Collections.ArrayList
              energia  = $false; proceso = $false }
    if ([string]::IsNullOrWhiteSpace($txt)) { return $res }
    $resto = Key $txt
    foreach ($n in $MRDS_TODOS) {
        if ($resto.Contains($n)) {
            $resto = $resto.Replace($n, " ")
            if     ($MRDS_SIMB.ContainsKey($n)) { [void]$res.simbolos.Add($MRDS_SIMB[$n]) }
            elseif ($MRDS_IGNORA  -contains $n) { }
            elseif ($MRDS_PROCESO -contains $n) { $res.proceso = $true }
            elseif ($MRDS_ENER    -contains $n) { $res.energia = $true; [void]$res.textos.Add((Cap $n)) }
            else                                { [void]$res.textos.Add((Cap $n)) }
        }
    }
    return $res
}

# ------------------------------------- diccionarios de las fuentes oficiales
# Las claves van normalizadas con Key(): minusculas y SIN tildes. Asi se pueden
# escribir en ASCII puro aunque el dato venga acentuado (ver nota de cabecera).

# --- Brasil (SGB). Los nombres de sustancia vienen en portugues.
$PT_SIMB = @{
    "ouro"="Au"; "prata"="Ag"; "cobre"="Cu"; "ferro"="Fe"; "chumbo"="Pb"; "zinco"="Zn";
    "manganes"="Mn"; "estanho"="Sn"; "tungstenio"="W"; "niquel"="Ni"; "cobalto"="Co";
    "cromo"="Cr"; "molibdenio"="Mo"; "aluminio"="Al"; "titanio"="Ti"; "uranio"="U";
    "torio"="Th"; "litio"="Li"; "berilio"="Be"; "niobio"="Nb"; "tantalo"="Ta";
    "zirconio"="Zr"; "vanadio"="V"; "antimonio"="Sb"; "bismuto"="Bi"; "mercurio"="Hg";
    "arsenio"="As"; "platina"="Pt"; "paladio"="Pd"; "bario"="Ba"; "boro"="B";
    "fluor"="F"; "fosforo"="P"; "enxofre"="S"; "potassio"="K"; "sodio"="Na";
    "magnesio"="Mg"; "calcio"="Ca"; "cadmio"="Cd"; "selenio"="Se"; "telurio"="Te";
    "estroncio"="Sr"; "galio"="Ga"; "germanio"="Ge"; "indio"="In"; "cesio"="Cs";
    "rubidio"="Rb"; "escandio"="Sc"; "hafnio"="Hf"; "renio"="Re"; "itrio"="Y";
    "terras raras"="REE"; "elementos terras raras"="REE";
    "metais do grupo da platina"="PGE"; "grupo da platina"="PGE"
}
# Combustibles. Van aparte porque definen el grupo "energetico".
$PT_ENER = @("carvao","carvao mineral","linhito","turfa","petroleo","gas natural",
             "folhelho carbonoso","folhelho pirobetuminoso","xisto betuminoso",
             "areia betuminosa")
# status_economico que no necesitan mirar situacao_mina
$BR_ESTADO = @{ "nao explotado"="no_explotado"; "indeterminado"="sin_informacion" }

# --- Colombia (SGC). IG_EST viene como "Productor - Cielo abierto": la primera
#     parte es el estado y la segunda el tipo de labor. El origen tiene mayusculas
#     y espacios inconsistentes, pero Key() los normaliza.
$CO_ESTADO = @{
    "productor"             = "produccion"
    "productor pasado"      = "explotacion_antigua"
    "prospecto"             = "exploracion"
    "prospecto desarrollado"= "exploracion_avanzada"
    "ocurrencia"            = "ocurrencia"
}
# Marcadores de "no hay dato" que los tres origenes escriben como si fueran un
# valor. Si no se filtran, el visor muestra "Sin Clasificar" como si fuera un
# tipo de deposito real.
$VACIOS = @("sin informacion","sin clasificar","sin dato","desconocida","desconocido",
            "no identificada","no identificado","indeterminada","indeterminado","n/a",
            "nao identificada","nao identificado","nao informado")   # las tres ultimas, de Brasil
function EsVacio([string]$v) {
    if ([string]::IsNullOrWhiteSpace($v)) { return $true }
    return ($VACIOS -contains (Key ($v -replace '_', ' ')))
}
# Deja el texto presentable: cambia los guiones bajos del SGC por espacios.
function Pres([string]$v) { return (Clean (($v -replace '_', ' '))) }

# NOTA: la sigla de unidad federativa de Brasil (RS, MG, BA...) se guarda tal
# cual. El nombre completo lo pone el front-end en REGION_LABEL, porque varios
# llevan tilde ("Para", "Sao Paulo", "Maranhao") y en este .ps1 no se pueden
# escribir acentos.

function Split-Sgb([string]$txt) {
    # El campo "substancias" del SGB si se puede partir por coma: ninguno de los
    # 168 nombres distintos la lleva dentro (al reves que MRDS).
    $res = @{ simbolos      = New-Object Collections.ArrayList
              simbolosTexto = New-Object Collections.ArrayList
              textos        = New-Object Collections.ArrayList
              energia       = $false }
    if ([string]::IsNullOrWhiteSpace($txt)) { return $res }
    foreach ($tok in ($txt -split ',')) {
        $t = Clean $tok
        if ($t -eq "") { continue }
        $k = Key $t
        if ($PT_SIMB.ContainsKey($k)) { [void]$res.simbolos.Add($PT_SIMB[$k]); continue }
        if ($PT_ENER -contains $k)    { $res.energia = $true }
        $sf = Simbolo-DeFrase $k
        if ($sf -ne "") { [void]$res.simbolosTexto.Add($sf) }
        [void]$res.textos.Add($t)
    }
    return $res
}

function Split-Sgc([string]$txt) {
    # El SGC escribe "Nombre-Simbolo": "Oro-Au", "Cinc-Zn", "Aluminio-Al_Bauxita".
    # Si lo que va despues del primer guion (y antes de un "_") es un simbolo
    # conocido, se usa; si no, se guarda el nombre como texto. Los valores sin
    # guion ("Calizas", "Carbon", "Arena") pasan por los diccionarios de siempre.
    $res = @{ simbolo = ""; simboloTexto = ""; texto = ""; energia = $false }
    $t = Clean $txt
    if ($t -eq "") { return $res }
    $nombre = $t
    if ($t -match '^(.+?)-(.+)$') {
        $nombre = Clean $matches[1]
        $sim = (Clean $matches[2]) -replace '_.*$', ''
        if ($SIMBOLOS.ContainsKey((Key $sim))) { $res.simbolo = $SIMBOLOS[(Key $sim)]; return $res }
    }
    $nombre = $nombre -replace '_', ' '
    $k = Key $nombre
    if ($SIMBOLOS.ContainsKey($k)) { $res.simbolo = $SIMBOLOS[$k]; return $res }
    if ($ALIAS.ContainsKey($k))    { $res.simbolo = $ALIAS[$k];    return $res }
    foreach ($e in $ENERGETICO) { if ($k -like "*$e*") { $res.energia = $true; break } }
    # "Cloruro de Sodio-NaCl" -> Na, "Baritina-BaSO4" -> Ba, "Fosfato-PO43-" -> P.
    # Queda ademas como texto, igual que antes: el elemento se suma, no reemplaza
    $res.simboloTexto = Simbolo-DeFrase $k
    $res.texto = Clean $nombre
    return $res
}

function Grupo-Simple($simb, $txts, [bool]$energia) {
    # Mismo criterio que se usa con MRDS: lo que no esta en el diccionario de
    # simbolos cuenta como no metalico. No se inventa una clasificacion.
    if ($energia) { return "energetico" }
    if ($simb.Count -gt 0 -and $txts.Count -gt 0) { return "mixto" }
    if ($simb.Count -gt 0) { return "metalico" }
    if ($txts.Count -gt 0) { return "no_metalico" }
    return "sin_clasificar"
}

# ------------------------------------------------------- 3. Parseo de recursos
function Split-Recurso([string]$txt) {
    # Devuelve hashtable: simbolos[], textos[], tipos[]
    $res = @{ simbolos      = New-Object Collections.ArrayList
              simbolosTexto = New-Object Collections.ArrayList
              textos        = New-Object Collections.ArrayList
              tipos         = New-Object Collections.ArrayList }
    if ([string]::IsNullOrWhiteSpace($txt)) { return $res }

    # codigos chilenos pegados: CUAU, PBZNAUCUAG, etc.
    $t = $txt.Trim()
    if ($t -match '^[A-Z]{4,}$' -and $t.Length % 2 -eq 0) {
        $ok = $true; $tmp = @()
        for ($i = 0; $i -lt $t.Length; $i += 2) {
            $par = $t.Substring($i, 2).ToLower()
            if ($SIMBOLOS.ContainsKey($par)) { $tmp += $SIMBOLOS[$par] } else { $ok = $false; break }
        }
        if ($ok) { foreach ($x in $tmp) { [void]$res.simbolos.Add($x) }; return $res }
    }

    foreach ($tok in ($txt -split '[,;/()\r\n]')) {
        $tk = Clean $tok
        $tk = $tk -replace '^[\s\-]+', '' -replace '[\s\-]+$', ''   # quita guiones sueltos de los bordes
        if ($tk -eq "") { continue }
        # separar guiones solo si todos los lados son simbolos (Cu-Mo, Ni-Cu-PGE)
        $sub = @($tk)
        if ($tk -match '-') {
            $partes = @($tk -split '-' | ForEach-Object { Clean $_ } | Where-Object { $_ -ne "" })
            $todosSimb = $partes.Count -gt 0
            foreach ($p in $partes) { if (-not ($SIMBOLOS.ContainsKey((Key $p)) -or $ALIAS.ContainsKey((Key $p)))) { $todosSimb = $false; break } }
            if ($todosSimb) { $sub = $partes }
        }
        foreach ($p in $sub) {
            $k = Key $p
            if ($k -eq "") { continue }
            if ($SIMBOLOS.ContainsKey($k))   { [void]$res.simbolos.Add($SIMBOLOS[$k]); continue }
            if ($ALIAS.ContainsKey($k))      { [void]$res.simbolos.Add($ALIAS[$k]);    continue }
            # "Compuestos de Litio" -> Li, pero SIN continue: la frase tiene que
            # seguir su camino para quedar igual que antes en recursos_txt o en
            # tipo_deposito. Lo unico que se agrega es el elemento.
            $sf = Simbolo-DeFrase $k
            if ($sf -ne "") { [void]$res.simbolosTexto.Add($sf) }
            # rescata simbolos embebidos en frases largas:
            # "Porfidos Cu-Mo", "Au (Pb-Zn-Cu) relacionados con intrusivos",
            # "Sulfuro masivo volcanogenico de Cu-Zn-Pb-Au-Ag"
            $capturados = @()
            foreach ($m in [regex]::Matches($p, '\b([A-Z][a-z]?)\b')) {
                $ks = $m.Groups[1].Value.ToLower()
                if ($SIMBOLOS.ContainsKey($ks)) {
                    [void]$res.simbolos.Add($SIMBOLOS[$ks])
                    $capturados += $m.Groups[1].Value
                }
            }
            $esTipo = $false
            foreach ($d in $TIPO_DEP) { if ($k -like "*$d*") { $esTipo = $true; break } }
            if ($esTipo) { [void]$res.tipos.Add((Clean $p)); continue }
            # si al sacar los simbolos ya no queda ninguna letra, era solo notacion
            # quimica con puntuacion (ej. "Au-" de "Au-(Cu)"): no es un recurso aparte
            $residuo = $p
            foreach ($cap in $capturados) { $residuo = $residuo -replace ('\b' + [regex]::Escape($cap) + '\b'), '' }
            if ($residuo -notmatch '\p{L}') { continue }
            if ($FRAGMENTO -contains $k) { continue }
            [void]$res.textos.Add((Clean $p))
        }
    }
    return $res
}

function Grupo-Recurso($simbolos, $textos) {
    $hayMet = $simbolos.Count -gt 0
    $hayNoMet = $false; $hayEner = $false
    foreach ($t in $textos) {
        $k = Key $t
        foreach ($e in $ENERGETICO) { if ($k -like "*$e*") { $hayEner = $true } }
        foreach ($n in $NO_MET)     { if ($k -like "*$n*") { $hayNoMet = $true } }
    }
    if ($hayEner) { return "energetico" }
    if ($hayMet -and $hayNoMet) { return "mixto" }
    if ($hayMet) { return "metalico" }
    if ($hayNoMet) { return "no_metalico" }
    return "sin_clasificar"
}

# ------------------------------------------------------- 4. Transformacion
Write-Host "2/5  Normalizando..."
$features = New-Object Collections.ArrayList
$qa = @{ sin_coordenada = New-Object Collections.ArrayList
         coordenada_sospechosa = New-Object Collections.ArrayList
         sin_nombre = 0
         estado_no_mapeado = @{}
         total = 0 }
$corr = @{}

# Barra de progreso. Se refresca cada 250 filas y no en cada una: Write-Progress
# tiene costo propio y llamarlo 13.614 veces se nota.
$nFilas = $data.Count
foreach ($r in $data) {
    $qa.total++
    if ($qa.total % 250 -eq 0) {
        Write-Progress -Id 1 -Activity "Visor de Yacimientos" -Status "Paso 2 de 5: normalizando el Excel" `
            -CurrentOperation ("fila $($qa.total) de $nFilas") `
            -PercentComplete ([math]::Min(99, 100 * $qa.total / $nFilas))
    }
    $pais = Clean $r.Pais
    $cod  = if ($PAIS_ISO.ContainsKey($pais)) { $PAIS_ISO[$pais] } else { "XX" }
    if (-not $corr.ContainsKey($cod)) { $corr[$cod] = 0 }
    $corr[$cod]++
    $id = "{0}-{1:d5}" -f $cod, $corr[$cod]

    $nombre = Clean $r."Nombre Yacimiento"
    $sinNombre = ($nombre -eq "" -or (Key $nombre) -eq "sin nombre" -or (Key $nombre) -eq "s/n")
    if ($sinNombre) { $qa.sin_nombre++; if ($nombre -eq "") { $nombre = "Sin nombre" } }

    # --- coordenadas
    $latS = Clean $r."Latitud (Y)"; $lonS = Clean $r."Longitud (X)"
    $lat = Num $latS; $lon = Num $lonS
    $coordOk = $true; $motivo = ""
    if ($null -eq $lat -or $null -eq $lon) { $coordOk = $false; $motivo = "sin coordenada" }
    elseif ($lat -eq 0 -or $lon -eq 0)     { $coordOk = $false; $motivo = "latitud o longitud en cero" }
    elseif ($lat -eq $lon)                 { $coordOk = $false; $motivo = "latitud igual a longitud" }
    elseif ($lat -lt -90 -or $lat -gt 90 -or $lon -lt -180 -or $lon -gt 180) { $coordOk = $false; $motivo = "fuera de rango" }

    if (-not $coordOk) {
        [void]$qa.coordenada_sospechosa.Add([pscustomobject]@{ id=$id; pais=$pais; nombre=$nombre; lat=$lat; lon=$lon; motivo=$motivo })
        continue   # no entra al GeoJSON, queda listado en calidad.json
    }

    # precision estimada a partir de los decimales de la latitud original
    $nd = 0
    if ($latS -match '[.,](\d+)$') { $nd = $matches[1].Length }
    $precision = switch ($nd) { 0 {111000} 1 {11100} 2 {1110} 3 {111} 4 {11} default {1} }

    # --- recursos
    $simb = New-Object Collections.ArrayList
    $txts = New-Object Collections.ArrayList
    $tipos = New-Object Collections.ArrayList
    # 1) columnas ya normalizadas RECURSO_1..6 (solo Chile las tiene)
    foreach ($n in 1..6) {
        $v = Clean $r."RECURSO_$n"
        if ($v -ne "") { $k = Key $v; if ($SIMBOLOS.ContainsKey($k)) { [void]$simb.Add($SIMBOLOS[$k]) } elseif ($ALIAS.ContainsKey($k)) { [void]$simb.Add($ALIAS[$k]) } else { [void]$txts.Add($v) } }
    }
    # 2) texto libre del campo Recurso
    $p = Split-Recurso (Clean $r.Recurso)
    foreach ($x in $p.simbolos) { [void]$simb.Add($x) }
    foreach ($x in $p.textos)   { [void]$txts.Add($x) }
    foreach ($x in $p.tipos)    { [void]$tipos.Add($x) }

    $simb  = @($simb  | Select-Object -Unique)
    $txts  = @($txts  | Select-Object -Unique)
    $tipos = @($tipos | Select-Object -Unique)
    # el grupo se calcula ANTES de sumar los simbolos sacados de frases, para que
    # "Compuestos de Litio" siga siendo no metalico como dice SERNAGEOMIN
    $grupo = Grupo-Recurso $simb $txts
    $simb  = Unir-Simbolos $simb $p.simbolosTexto

    # --- estado
    $estRaw = Clean $r.Estado
    $estCod = "sin_informacion"
    if ($estRaw -ne "") {
        $k = Key $estRaw
        if ($ESTADO.ContainsKey($k)) { $estCod = $ESTADO[$k] }
        else { $estCod = "otro"; if ($qa.estado_no_mapeado.ContainsKey($estRaw)) { $qa.estado_no_mapeado[$estRaw]++ } else { $qa.estado_no_mapeado[$estRaw] = 1 } }
    }

    # --- tipo de yacimiento
    $tipoRaw = Clean $r."Tipo de yacimiento"
    $tipoCod = ""
    if ($tipoRaw -ne "") {
        $k = Key $tipoRaw
        if ($TIPO_YAC.ContainsKey($k)) { $tipoCod = $TIPO_YAC[$k] }
        elseif ($tipoRaw -match '^[IVX]+[a-c]?$') { $tipoCod = "codigo_pe" }   # romanos peruanos sin diccionario
        else { $tipoCod = "otro" }
    }

    # --- minerales
    $minerales = @()
    $mRaw = Clean $r."Minerales Principales"
    if ($mRaw -ne "") { $minerales = @($mRaw -split ',' | ForEach-Object { Clean $_ } | Where-Object { $_ -ne "" } | Select-Object -Unique) }

    # --- proyectos Geoinnova
    $proyectos = @()
    foreach ($n in 1..38) {
        $v = Clean $r."Proyecto $n"
        if ($v -ne "") { $proyectos += $v }
    }
    $proyectos = @($proyectos | Select-Object -Unique)

    # --- region (en Australia es provincia geologica, no administrativa)
    $region = Clean $r.Region
    $provincia = Clean $r.Provincia

    # --- subtipo modelo (solo util en Australia; en Chile dice "Sin Informacion")
    $modelo = Clean $r."Subtipo modelo"
    if ((Key $modelo) -eq "sin informacion") { $modelo = "" }

    $props = [ordered]@{
        id        = $id
        fuente    = $(if ($EXCEL_FUENTE.Contains($cod)) { $EXCEL_FUENTE[$cod] } else { $EXCEL_OTRA })
        nombre    = $nombre
        pais      = $pais
        iso       = $cod
    }
    if ($region -ne "")    { $props.region    = $region }
    if ($provincia -ne "") { $props.provincia = $provincia }
    $props.estado     = $estCod
    if ($estRaw -ne "")  { $props.estado_orig = $estRaw }
    if ($tipoCod -ne "") { $props.tipo = $tipoCod }
    if ($tipoRaw -ne "") { $props.tipo_orig = $tipoRaw }
    if ($simb.Count  -gt 0) { $props.commodities = $simb }
    if ($txts.Count  -gt 0) { $props.recursos_txt = $txts }
    if ($tipos.Count -gt 0) { $props.tipo_deposito = $tipos }
    $props.grupo = $grupo
    if ((Clean $r.Recurso) -ne "") { $props.recurso_orig = (Clean $r.Recurso) }
    if ($modelo -ne "")         { $props.modelo = $modelo }
    if ($minerales.Count -gt 0) { $props.minerales = $minerales }
    if ($proyectos.Count -gt 0) { $props.proyectos = $proyectos }
    $props.precision_m = $precision
    if ($sinNombre) { $props.sin_nombre = $true }

    [void]$features.Add([ordered]@{
        type = "Feature"
        geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
        properties = $props
    })
}

$nGeo = $features.Count   # cuantos salieron del Excel, antes de sumar las otras fuentes
Write-Host "     $nGeo puntos validos, $($qa.coordenada_sospechosa.Count) descartados por coordenada"

# ------------------------------------------- 4b. Fuente 2: CSV de USGS MRDS
# Seis paises que no estan en el Excel. Se agregan como fuente aparte, nunca
# fusionados con la compilacion propia: son mas antiguos y de menor precision.
$nMrds = 0
$qa.mrds_fuera_de_bbox = New-Object Collections.ArrayList
$qa.mrds_notas = New-Object Collections.ArrayList
if (Test-Path $dirMrds) {
    Write-Host "2b/5 Leyendo CSV de MRDS..."
    foreach ($arch in (Get-ChildItem $dirMrds -Filter "mrds_*_unicos.csv" | Sort-Object Name)) {
        if ($arch.BaseName -notmatch '^mrds_(.+)_unicos$') { continue }
        $slug = $matches[1]
        if (-not $MRDS_PAIS.ContainsKey($slug)) { Write-Host "   pais desconocido: $slug"; continue }
        if ($MRDS_OMITIR -contains $slug) {
            Write-Host ("     {0,-11} se omite: ahora viene de su servicio geologico nacional" -f $MRDS_PAIS[$slug].pais)
            continue
        }
        $pais = $MRDS_PAIS[$slug].pais
        $bb   = $MRDS_PAIS[$slug].bbox      # latMin, latMax, lonMin, lonMax
        $cod  = $PAIS_ISO[$pais]
        $filas = Import-Csv $arch.FullName -Encoding UTF8
        $n = 0

        foreach ($r in $filas) {
            $depId = Clean $r.dep_id
            $id = "MR-$depId"
            $nombre = Clean $r.site_name
            if ($nombre -eq "") { $nombre = "Sin nombre" }

            $lat = Num $r.latitude; $lon = Num $r.longitude
            if ($null -eq $lat -or $null -eq $lon) {
                [void]$qa.coordenada_sospechosa.Add([pscustomobject]@{
                    id=$id; pais=$pais; nombre=$nombre; lat=$lat; lon=$lon; motivo="sin coordenada" })
                continue
            }
            if ($lat -lt $bb[0] -or $lat -gt $bb[1] -or $lon -lt $bb[2] -or $lon -gt $bb[3]) {
                [void]$qa.mrds_fuera_de_bbox.Add([pscustomobject]@{
                    id=$id; pais=$pais; nombre=$nombre; lat=$lat; lon=$lon })
            }

            $nd = 0
            if ((Clean $r.latitude) -match '[.,](\d+)$') { $nd = $matches[1].Length }
            $precision = switch ($nd) { 0 {111000} 1 {11100} 2 {1110} 3 {111} 4 {11} default {1} }

            # --- recursos: commod1/2/3 por diccionario
            $crudo = @($r.commod1, $r.commod2, $r.commod3 | ForEach-Object { Clean $_ } | Where-Object { $_ -ne "" })
            $p = Split-Mrds ($crudo -join ', ')
            $simb = @($p.simbolos | Select-Object -Unique)
            $txts = @($p.textos   | Select-Object -Unique)
            $grupo = if     ($p.energia)                                  { "energetico" }
                     elseif ($simb.Count -gt 0 -and $txts.Count -gt 0)     { "mixto" }
                     elseif ($simb.Count -gt 0)                            { "metalico" }
                     elseif ($txts.Count -gt 0)                            { "no_metalico" }
                     else                                                  { "sin_clasificar" }

            # --- estado
            $devRaw = Clean $r.dev_stat
            $estCod = "sin_informacion"
            if ($devRaw -ne "") {
                $k = Key $devRaw
                if ($MRDS_ESTADO.ContainsKey($k)) { $estCod = $MRDS_ESTADO[$k] }
                else { $estCod = "otro"; if ($qa.estado_no_mapeado.ContainsKey($devRaw)) { $qa.estado_no_mapeado[$devRaw]++ } else { $qa.estado_no_mapeado[$devRaw] = 1 } }
            }

            # --- minerales: ore + gangue
            $minerales = @()
            foreach ($campo in @($r.ore, $r.gangue)) {
                $v = Clean $campo
                if ($v -ne "") { $minerales += @($v -split ',' | ForEach-Object { Clean $_ } | Where-Object { $_ -ne "" }) }
            }
            $minerales = @($minerales | Select-Object -Unique)

            $tipoDep = @()
            if ((Clean $r.dep_type) -ne "") { $tipoDep = @(Clean $r.dep_type) }

            $nota = ""
            if ($r.PSObject.Properties.Name -contains 'nota') { $nota = Clean $r.nota }
            if ($nota -ne "") {
                [void]$qa.mrds_notas.Add([pscustomobject]@{ id=$id; pais=$pais; nombre=$nombre; nota=$nota })
            }

            $props = [ordered]@{
                id     = $id
                fuente = "mrds"
                nombre = $nombre
                pais   = $pais
                iso    = $cod
            }
            if ((Clean $r.state)  -ne "") { $props.region    = (Clean $r.state) }
            if ((Clean $r.county) -ne "") { $props.provincia = (Clean $r.county) }
            $props.estado = $estCod
            if ($devRaw -ne "") { $props.estado_orig = $devRaw }
            if ($simb.Count  -gt 0) { $props.commodities   = $simb }
            if ($txts.Count  -gt 0) { $props.recursos_txt  = $txts }
            if ($tipoDep.Count -gt 0) { $props.tipo_deposito = $tipoDep }
            $props.grupo = $grupo
            if ($crudo.Count -gt 0)      { $props.recurso_orig = ($crudo -join ', ') }
            if ((Clean $r.model) -ne "") { $props.modelo = (Clean $r.model) }
            if ($minerales.Count -gt 0)  { $props.minerales = $minerales }
            if ((Clean $r.oper_type) -ne "" -and (Key $r.oper_type) -ne "unknown") { $props.operacion = (Clean $r.oper_type) }
            if ((Clean $r.work_type) -ne "") { $props.labores = (Clean $r.work_type) }
            if ((Clean $r.prod_size) -ne "") { $props.tamano_prod = (Clean $r.prod_size) }
            if ((Clean $r.url) -ne "")   { $props.url = (Clean $r.url) }
            if ($nota -ne "")            { $props.nota = $nota }
            $props.precision_m = $precision

            [void]$features.Add([ordered]@{
                type = "Feature"
                geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
                properties = $props
            })
            $n++; $nMrds++
        }
        Write-Host ("     {0,-11} {1,5} puntos" -f $pais, $n)
    }
    Write-Host "     MRDS total: $nMrds puntos ($($qa.mrds_fuera_de_bbox.Count) fuera de su caja envolvente)"
} else {
    Write-Host "2b/5 (sin carpeta datos_origen\mrds_paises, se omite la fuente MRDS)"
}

# ------------------- 4c. Fuentes oficiales: Brasil (SGB), Colombia (SGC), Uruguay (DINAMIGE)
# Los tres GeoJSON los deja scripts\05_descargar_fuentes_oficiales.ps1 con los
# nombres de campo del origen. Aqui solo se mapean al modelo del visor.
#
# Ninguna de las tres declara la precision de la coordenada en los campos que
# bajamos, asi que NO se les pone precision_m: poner un numero estimado a partir
# de los decimales seria inventarlo. Brasil si dice como obtuvo cada coordenada
# y eso se guarda tal cual en metodo_coord.

$nOfi = [ordered]@{}
$qa.oficial_fuera_de_bbox = New-Object Collections.ArrayList
$qa.oficial_no_mapeado    = @{}

function Anotar-NoMapeado($fuente, $campo, $valor) {
    if ($valor -eq "") { return }
    $k = "$fuente.$campo"
    if (-not $qa.oficial_no_mapeado.ContainsKey($k)) { $qa.oficial_no_mapeado[$k] = @{} }
    if ($qa.oficial_no_mapeado[$k].ContainsKey($valor)) { $qa.oficial_no_mapeado[$k][$valor]++ }
    else { $qa.oficial_no_mapeado[$k][$valor] = 1 }
}

function Leer-Oficial([string]$archivo) {
    # El script 05 deja UN FEATURE POR LINEA, y aqui se parsea linea a linea.
    # No es capricho: ConvertFrom-Json sobre el archivo completo tarda varios
    # minutos en PowerShell 5.1 con los 7 MB de Brasil, y asi baja a segundos.
    $ruta = Join-Path $dirOfi $archivo
    if (-not (Test-Path $ruta)) {
        Write-Host "     falta $archivo (corre antes scripts\05_descargar_fuentes_oficiales.ps1)" -ForegroundColor Yellow
        return $null
    }
    $res = New-Object Collections.ArrayList
    foreach ($linea in [IO.File]::ReadLines($ruta)) {
        # la coma separadora queda al final de cada linea menos la ultima.
        # El filtro lleva la coma dentro a proposito: sin ella, la cabecera
        # {"type":"FeatureCollection"... tambien pasaria el StartsWith.
        $l = $linea.Trim().TrimEnd(',')
        if (-not $l.StartsWith('{"type":"Feature",')) { continue }
        [void]$res.Add(($l | ConvertFrom-Json))
    }
    if ($res.Count -eq 0) {
        Write-Host "     $archivo no trajo features (bajalo de nuevo con el script 05)" -ForegroundColor Yellow
        return $null
    }
    return [pscustomobject]@{ features = $res }
}

function Chequear-Bbox($id, $pais, $nombre, $lat, $lon, $bb) {
    if ($lat -lt $bb[0] -or $lat -gt $bb[1] -or $lon -lt $bb[2] -or $lon -gt $bb[3]) {
        [void]$qa.oficial_fuera_de_bbox.Add([pscustomobject]@{
            id=$id; pais=$pais; nombre=$nombre; lat=$lat; lon=$lon })
        return $false
    }
    return $true
}

if (Test-Path $dirOfi) {
    Write-Host "2c/5 Leyendo fuentes oficiales (Brasil, Colombia, Uruguay)..."

    # ---------------------------------------------------------------- BRASIL
    $gj = Leer-Oficial "br_sgb.geojson"
    if ($null -ne $gj) {
        $bb = $MRDS_PAIS["brasil"].bbox
        $n = 0
        $leidos = 0
        $total  = $gj.features.Count
        Write-Host ("     Brasil: $total registros, esto toma unos minutos...")
        foreach ($ft in $gj.features) {
            # Brasil es con diferencia el bloque mas pesado. Sin este aviso el
            # script parece colgado durante varios minutos.
            $leidos++
            if ($leidos % 2500 -eq 0) { Write-Host ("       {0} de {1}..." -f $leidos, $total) }
            if ($leidos % 250 -eq 0) {
                Write-Progress -Id 1 -Activity "Visor de Yacimientos" -Status "Paso 3 de 5: leyendo Brasil (SGB)" `
                    -CurrentOperation ("registro $leidos de $total") `
                    -PercentComplete ([math]::Min(99, 100 * $leidos / $total))
            }
            $p   = $ft.properties
            $lon = [double]$ft.geometry.coordinates[0]
            $lat = [double]$ft.geometry.coordinates[1]
            $id  = "SGB-" + (Clean $p.id_ocorrencia)

            $nombre = Clean $p.toponimia
            $sinNombre = ($nombre -eq "")
            if ($sinNombre) { $nombre = "Sin nombre"; $qa.sin_nombre++ }
            if (-not (Chequear-Bbox $id "Brasil" $nombre $lat $lon $bb)) { continue }

            # --- recursos
            $crudo = Clean $p.substancias
            $sp    = Split-Sgb $crudo
            $simb  = @($sp.simbolos | Select-Object -Unique)
            $txts  = @($sp.textos   | Select-Object -Unique)
            $grupo = Grupo-Simple $simb $txts $sp.energia
            $simb  = Unir-Simbolos $simb $sp.simbolosTexto

            # --- estado: "Mina" por si solo no dice si opera, igual que el
            #     "Con mina" chileno. Solo situacao_mina lo aclara.
            $stRaw  = Clean $p.status_economico
            $sitRaw = Clean $p.situacao_mina
            $kSt    = Key $stRaw
            $estCod = "sin_informacion"
            $estOrig = $stRaw
            if ($kSt -eq "mina") {
                $kSit = Key $sitRaw
                if     ($kSit -like "ativo*")   { $estCod = "produccion" }
                elseif ($kSit -like "inativo*") { $estCod = "paralizado" }
                else                            { $estCod = "con_mina" }
                if ($sitRaw -ne "") { $estOrig = "$stRaw / $sitRaw" }
            }
            elseif ($kSt -eq "garimpo") {
                $estCod = "garimpo"
                if ($sitRaw -ne "") { $estOrig = "$stRaw / $sitRaw" }
            }
            elseif ($BR_ESTADO.ContainsKey($kSt)) { $estCod = $BR_ESTADO[$kSt] }
            elseif ($stRaw -ne "") { $estCod = "otro"; Anotar-NoMapeado "sgb" "status_economico" $stRaw }

            $props = [ordered]@{
                id     = $id
                fuente = "sgb"
                nombre = $nombre
                pais   = "Brasil"
                iso    = "BR"
            }
            if ((Clean $p.uf)        -ne "") { $props.region    = (Clean $p.uf) }
            if ((Clean $p.municipio) -ne "") { $props.provincia = (Clean $p.municipio) }
            $props.estado = $estCod
            if ($estOrig -ne "") { $props.estado_orig = $estOrig }
            if ($simb.Count -gt 0) { $props.commodities  = $simb }
            if ($txts.Count -gt 0) { $props.recursos_txt = $txts }
            if (-not (EsVacio $p.morfologia)) { $props.tipo_deposito = @(Clean $p.morfologia) }
            $props.grupo = $grupo
            if ($crudo -ne "") { $props.recurso_orig = $crudo }
            if (-not (EsVacio $p.importancia))        { $props.importancia    = (Clean $p.importancia) }
            if (-not (EsVacio $p.provincia))          { $props.provincia_geol = (Clean $p.provincia) }
            if (-not (EsVacio $p.rochas_hospedeiras)) { $props.roca_huesped   = (Clean $p.rochas_hospedeiras) }
            if ((Clean $p.metodo_geoposicionamento) -ne "") { $props.metodo_coord = (Clean $p.metodo_geoposicionamento) }
            if ($sinNombre) { $props.sin_nombre = $true }

            [void]$features.Add([ordered]@{
                type = "Feature"
                geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
                properties = $props
            })
            $n++
        }
        $nOfi["sgb"] = $n
        Write-Host ("     {0,-11} {1,6} puntos  (Servico Geologico do Brasil)" -f "Brasil", $n)
    }

    # -------------------------------------------------------------- COLOMBIA
    $gj = Leer-Oficial "co_sgc.geojson"
    if ($null -ne $gj) {
        $bb = $MRDS_PAIS["colombia"].bbox
        $n = 0
        foreach ($ft in $gj.features) {
            $p   = $ft.properties
            $lon = [double]$ft.geometry.coordinates[0]
            $lat = [double]$ft.geometry.coordinates[1]
            # 45 registros del SGC no traen CODIGO_DEPOSITO; para esos se usa el
            # OBJECTID del servicio, que si es unico. Sin este respaldo los 45
            # compartian el id "SGC-" y el visor no podia distinguirlos.
            $cod = (Clean $p.CODIGO_DEPOSITO) -replace '^DEP-', ''
            if ($cod -eq "") { $cod = "oid" + (Clean $p.OBJECTID) }
            $id  = "SGC-" + $cod

            $nombre = Clean $p.ID_NOM_DEP
            $sinNombre = ($nombre -eq "")
            if ($sinNombre) { $nombre = "Sin nombre"; $qa.sin_nombre++ }
            if (-not (Chequear-Bbox $id "Colombia" $nombre $lat $lon $bb)) { continue }

            # --- recursos: hasta tres productos principales, en formato "Oro-Au"
            $simb = New-Object Collections.ArrayList
            $simbTxt = New-Object Collections.ArrayList
            $txts = New-Object Collections.ArrayList
            $crudo = @(); $energia = $false
            foreach ($c in @($p.D_PR_PAL1, $p.D_PR_PAL2, $p.D_PR_PAL3)) {
                $v = Clean $c
                if ($v -eq "") { continue }
                $crudo += $v
                $r = Split-Sgc $v
                if ($r.energia) { $energia = $true }
                if ($r.simboloTexto -ne "") { [void]$simbTxt.Add($r.simboloTexto) }
                if ($r.simbolo -ne "") { [void]$simb.Add($r.simbolo) }
                elseif ($r.texto -ne "") { [void]$txts.Add($r.texto) }
            }
            $simb  = @($simb | Select-Object -Unique)
            $txts  = @($txts | Select-Object -Unique)
            $grupo = Grupo-Simple $simb $txts $energia
            $simb  = Unir-Simbolos $simb $simbTxt

            # --- minerales: "Calcita-CaCO3" -> "Calcita"
            $minerales = @()
            foreach ($c in @($p.D_MI_PAL1, $p.D_MI_PAL2, $p.D_MI_PAL3)) {
                if (EsVacio $c) { continue }
                $v = Clean $c
                if ($v -match '^(.+?)-') { $v = Clean $matches[1] }
                $minerales += (Pres $v)
            }
            $minerales = @($minerales | Select-Object -Unique)

            # --- estado: "Productor - Cielo abierto" = estado + tipo de labor
            $estRaw = Clean $p.IG_EST
            $estCod = "sin_informacion"; $oper = ""
            if ($estRaw -ne "") {
                $partes = @($estRaw -split '\s*-\s*', 2)
                $base   = Key $partes[0]
                if ($partes.Count -gt 1) { $oper = Clean $partes[1] }
                if ($CO_ESTADO.ContainsKey($base)) { $estCod = $CO_ESTADO[$base] }
                else { $estCod = "otro"; Anotar-NoMapeado "sgc" "IG_EST" $estRaw }
            }

            # --- edad del deposito
            $edad = @()
            foreach ($c in @($p.D_ED_ERA, $p.D_ED_PER)) {
                if (-not (EsVacio $c)) { $edad += (Pres $c) }
            }

            # --- roca huesped
            $roca = @()
            foreach ($c in @($p.R_RO_HUES, $p.R_TIP_ROC)) {
                if (-not (EsVacio $c)) { $roca += (Pres $c) }
            }

            $props = [ordered]@{
                id     = $id
                fuente = "sgc"
                nombre = $nombre
                pais   = "Colombia"
                iso    = "CO"
            }
            # IG_DEP viene como "05-Antioquia": el numero es el codigo DANE
            if ((Clean $p.IG_DEP) -ne "") { $props.region    = ((Clean $p.IG_DEP) -replace '^\d+\s*-\s*', '') }
            if ((Clean $p.IG_MUN) -ne "") { $props.provincia = (Clean $p.IG_MUN) }
            $props.estado = $estCod
            if ($estRaw -ne "") { $props.estado_orig = $estRaw }
            if ($simb.Count -gt 0) { $props.commodities  = $simb }
            if ($txts.Count -gt 0) { $props.recursos_txt = $txts }
            if (-not (EsVacio $p.D_TIP_DEP1)) { $props.tipo_deposito = @(Pres $p.D_TIP_DEP1) }
            $props.grupo = $grupo
            if ($crudo.Count -gt 0) { $props.recurso_orig = ($crudo -join ', ') }
            if (-not (EsVacio $p.D_CLAS_DEP)) { $props.modelo = (Pres $p.D_CLAS_DEP) }
            if ($minerales.Count -gt 0) { $props.minerales   = $minerales }
            if ($oper -ne "")           { $props.operacion   = $oper }
            if ($roca.Count -gt 0)      { $props.roca_huesped = ($roca -join ' / ') }
            if ($edad.Count -gt 0)      { $props.edad        = ($edad -join ' / ') }
            if ((Clean $p.REF_DEP2022) -ne "") { $props.referencia = (Clean $p.REF_DEP2022) }
            if ($sinNombre) { $props.sin_nombre = $true }

            [void]$features.Add([ordered]@{
                type = "Feature"
                geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
                properties = $props
            })
            $n++
        }
        $nOfi["sgc"] = $n
        Write-Host ("     {0,-11} {1,6} puntos  (Servicio Geologico Colombiano)" -f "Colombia", $n)
    }

    # --------------------------------------------------------------- URUGUAY
    $gj = Leer-Oficial "uy_dinamige.geojson"
    if ($null -ne $gj) {
        $bb = $MRDS_PAIS["uruguay"].bbox
        $n = 0
        foreach ($ft in $gj.features) {
            $p   = $ft.properties
            $lon = [double]$ft.geometry.coordinates[0]
            $lat = [double]$ft.geometry.coordinates[1]
            $id  = "DNM-" + (Clean $p.FichaNum)

            # DINAMIGE no trae un campo de nombre: lo mas cercano es la localidad
            $nombre = Clean $p.LocDes
            $sinNombre = ($nombre -eq "")
            if ($sinNombre) { $nombre = "Sin nombre"; $qa.sin_nombre++ }
            if (-not (Chequear-Bbox $id "Uruguay" $nombre $lat $lon $bb)) { continue }

            # Las sustancias vienen en espanol, asi que sirve el parser del Excel
            $crudo = Clean $p.Sustancias
            $sp    = Split-Recurso $crudo
            $simb  = @($sp.simbolos | Select-Object -Unique)
            $txts  = @($sp.textos   | Select-Object -Unique)
            $grupo = Grupo-Recurso $simb $txts
            # faltaba esta linea y por eso una Fluorita uruguaya se quedaba sin F:
            # era el unico consumidor de Split-Recurso que no juntaba simbolosTexto
            $simb  = Unir-Simbolos $simb $sp.simbolosTexto

            $props = [ordered]@{
                id     = $id
                fuente = "dinamige"
                nombre = $nombre
                pais   = "Uruguay"
                iso    = "UY"
            }
            if ((Clean $p.Departamen) -ne "") { $props.region = (Clean $p.Departamen) }
            # DINAMIGE no publica estado operativo en esta capa. Se deja explicito
            # en vez de deducirlo de Categoria, que es importancia, no operacion.
            $props.estado = "sin_informacion"
            if ($simb.Count -gt 0) { $props.commodities  = $simb }
            if ($txts.Count -gt 0) { $props.recursos_txt = $txts }
            $props.grupo = $grupo
            if ($crudo -ne "") { $props.recurso_orig = $crudo }
            # ClaseGenet ("Magmatica-Efusiva", "Metamorfica", "Sedimentaria") es el
            # origen del deposito: eso si es un modelo. GrupoMiner es la clasificacion
            # de recurso que usa DINAMIGE y va aparte, porque a veces contradice al
            # grupo que este script deduce desde la sustancia.
            if (-not (EsVacio $p.ClaseGenet)) { $props.modelo      = (Clean $p.ClaseGenet) }
            if (-not (EsVacio $p.GrupoMiner)) { $props.tipo_orig   = (Clean $p.GrupoMiner) }
            if (-not (EsVacio $p.Categoria))  { $props.importancia = (Clean $p.Categoria) }
            if (-not (EsVacio $p.Hoja50Mil))  { $props.carta       = (Clean $p.Hoja50Mil) }
            if ($sinNombre) { $props.sin_nombre = $true }

            [void]$features.Add([ordered]@{
                type = "Feature"
                geometry = [ordered]@{ type = "Point"; coordinates = @([math]::Round($lon,6), [math]::Round($lat,6)) }
                properties = $props
            })
            $n++
        }
        $nOfi["dinamige"] = $n
        Write-Host ("     {0,-11} {1,6} puntos  (DINAMIGE)" -f "Uruguay", $n)
    }

    $totOfi = 0; foreach ($v in $nOfi.Values) { $totOfi += $v }
    Write-Host ("     Oficiales total: {0} puntos ({1} descartados por caer fuera de su pais)" -f $totOfi, $qa.oficial_fuera_de_bbox.Count)
} else {
    Write-Host "2c/5 (sin carpeta datos_origen\oficiales, se omiten las fuentes oficiales)"
    $totOfi = 0
}

# --------------------------------------- 4d. Quitar duplicados DENTRO de cada fuente
#
#  OJO CON EL ALCANCE. Esto NO cruza fuentes entre si: hoy cada pais tiene
#  exactamente una fuente, asi que no hay solape posible. Lo que se limpia aqui
#  es el mismo deposito cargado dos veces DENTRO de un mismo origen.
#
#  Se exige que coincidan las TRES cosas: fuente, nombre y sustancia. Si el
#  nombre coincide pero la sustancia no, se dejan los dos: pueden ser dos
#  ocurrencias distintas en el mismo lugar (en Brasil hay varias "Fazenda X"
#  con una de tungsteno y otra de muscovita, y son cosas distintas).
#
#  Los nombres genericos no sirven para emparejar: "Pedreira" (cantera) o "Mina"
#  son cuatro sitios distintos, no cuatro copias del mismo.

$UMBRAL_M = 500      # dos registros del mismo nombre y sustancia a menos de esto
$GENERICO = @("mina","minas","pedreira","cantera","canteras","garimpo","lavra","jazida",
              "ocorrencia","ocurrencia","prospecto","deposito","mina velha","no indicado",
              "sin nombre","s/n")

function EsNombreGenerico([string]$n) {
    $k = Key $n
    if ($k.Length -le 4) { return $true }      # siglas y abreviaturas no identifican
    return ($GENERICO -contains $k)
}
function FirmaSustancia([string]$r) {
    if ([string]::IsNullOrWhiteSpace($r)) { return "(sin dato)" }
    # sin pipeline ni Sort-Object: esto se llama decenas de miles de veces y un
    # Sort-Object por llamada hacia que esta fase tardara mas que todo el resto
    # del script junto.
    $partes = $r -split '[,;/]'
    $lim = New-Object Collections.Generic.List[string]
    foreach ($x in $partes) { $t = Key $x; if ($t -ne "") { $lim.Add($t) } }
    $lim.Sort()
    return ($lim -join '|')
}

Write-Host "2d/5 Buscando duplicados dentro de cada fuente..."
$qa.duplicados = New-Object Collections.ArrayList
$fuera = @{}        # id de los que se van

# Se precalcula TODO lo caro una sola vez por punto (nombre normalizado, firma
# de sustancias, coordenadas). Antes se recalculaba dentro del bucle anidado,
# o sea k*k veces por grupo, y por eso esta fase se arrastraba.
$grupos = @{}
foreach ($f in $features) {
    $p = $f.properties
    if ($p.sin_nombre) { continue }
    if (EsNombreGenerico $p.nombre) { continue }
    $k = $p.fuente + "||" + (Key $p.nombre)
    if (-not $grupos.ContainsKey($k)) { $grupos[$k] = New-Object Collections.ArrayList }
    [void]$grupos[$k].Add([pscustomobject]@{
        f     = $f
        firma = FirmaSustancia $p.recurso_orig
        lat   = [double]$f.geometry.coordinates[1]
        lon   = [double]$f.geometry.coordinates[0]
    })
}

foreach ($k in $grupos.Keys) {
    $g = $grupos[$k]
    if ($g.Count -lt 2) { continue }
    $quitado = New-Object bool[] $g.Count
    for ($i = 0; $i -lt $g.Count; $i++) {
        if ($quitado[$i]) { continue }
        $cosLat = [math]::Cos($g[$i].lat * [math]::PI / 180)
        for ($j = $i + 1; $j -lt $g.Count; $j++) {
            if ($quitado[$j]) { continue }
            if ($g[$i].firma -ne $g[$j].firma) { continue }
            $dLat = ($g[$i].lat - $g[$j].lat) * 111320
            $dLon = ($g[$i].lon - $g[$j].lon) * 111320 * $cosLat
            $d = [math]::Sqrt($dLat*$dLat + $dLon*$dLon)
            if ($d -gt $UMBRAL_M) { continue }
            $quitado[$j] = $true
            $pq = $g[$j].f.properties
            $fuera[$pq.id] = $true
            [void]$qa.duplicados.Add([pscustomobject]@{
                id_quitado   = $pq.id
                id_que_queda = $g[$i].f.properties.id
                fuente       = $pq.fuente
                pais         = $pq.pais
                nombre       = $pq.nombre
                distancia_m  = [math]::Round($d, 1)
                recurso      = $pq.recurso_orig
            })
        }
    }
}

if ($fuera.Count -gt 0) {
    $limpio = New-Object Collections.ArrayList
    foreach ($f in $features) { if (-not $fuera.ContainsKey($f.properties.id)) { [void]$limpio.Add($f) } }
    # recalcular cuantos quedan por fuente, para el reporte de calidad
    $nGeo = 0; $nMrds = 0
    $nOfiLimpio = [ordered]@{}
    foreach ($f in $limpio) {
        $fu = $f.properties.fuente
        # $FUENTES_EXCEL son las cinco del bloque propio mas la de reserva, asi
        # que no sirve comparar contra un literal: hay que mirar si esta en el set
        if     ($FUENTES_EXCEL -contains $fu) { $nGeo++ }
        elseif ($fu -eq "mrds")               { $nMrds++ }
        else {
            if ($nOfiLimpio.Contains($fu)) { $nOfiLimpio[$fu]++ } else { $nOfiLimpio[$fu] = 1 }
        }
    }
    $nOfi = $nOfiLimpio
    $features = $limpio
}
Write-Host ("     {0} duplicados quitados, quedan {1} puntos" -f $fuera.Count, $features.Count)

# Continente a todo lo que no lo traiga. Se hace en un solo lugar, aca, en vez
# de en cada sitio donde se arman las propiedades: son cuatro bloques
# distintos (Excel, MRDS por CSV, oficiales, y los que vienen del script 07) y
# repetir la linea en los cuatro es como se olvida uno.
$sinCont = 0
foreach ($f in $features) {
    if ($f.properties.continente) { continue }
    $pp = $f.properties.pais
    if ($CONTINENTE.ContainsKey($pp)) { $f.properties.continente = $CONTINENTE[$pp] }
    else { $sinCont++ }
}
if ($sinCont -gt 0) { Write-Host "     OJO: $sinCont puntos quedaron sin continente" }

# ------------------------------------------------------- 5. Escritura
Write-Host "3/5  Escribiendo GeoJSON..."
$enc = New-Object Text.UTF8Encoding($false)
$sw = New-Object IO.StreamWriter($dest, $false, $enc)
$sw.Write('{"type":"FeatureCollection","name":"yacimientos","crs":{"type":"name","properties":{"name":"urn:ogc:def:crs:OGC:1.3:CRS84"}},"features":[')
$primero = $true
$nEsc = 0; $nTot = $features.Count
foreach ($f in $features) {
    $nEsc++
    if ($nEsc % 500 -eq 0) {
        Write-Progress -Id 1 -Activity "Visor de Yacimientos" -Status "Paso 5 de 5: escribiendo el GeoJSON" `
            -CurrentOperation ("punto $nEsc de $nTot") `
            -PercentComplete ([math]::Min(99, 100 * $nEsc / $nTot))
    }
    if (-not $primero) { $sw.Write(',') }
    # Un feature por linea. Es JSON valido igual (entre los elementos de un
    # array se admite cualquier espacio en blanco) y permite que el script 04
    # filtre por pais o por fuente leyendo linea a linea, sin parsear 16 MB.
    $sw.Write("`n")
    $sw.Write(($f | ConvertTo-Json -Depth 6 -Compress))
    $primero = $false
}
# --- MRDS mundial: se copian las lineas tal cual, sin parsear ni reserializar.
# El script 07 ya las dejo con los mismos nombres de campo, asi que esto es
# concatenacion pura. Estados Unidos se desvia al archivo aparte.
$nMundial = 0; $nUs = 0
$swUs = $null
if (Test-Path $MRDS_MUNDIAL) {
    Write-Host "     agregando MRDS mundial..."
    $swUs = New-Object IO.StreamWriter($destUs, $false, $enc)
    $swUs.Write('{"type":"FeatureCollection","name":"yacimientos_us","crs":{"type":"name","properties":{"name":"urn:ogc:def:crs:OGC:1.3:CRS84"}},"features":[')
    $primeroUs = $true
    foreach ($linea in [IO.File]::ReadLines($MRDS_MUNDIAL)) {
        if ($linea.Length -lt 10) { continue }
        if ($linea.Contains('"pais":"Estados Unidos"')) {
            if (-not $primeroUs) { $swUs.Write(',') }
            $swUs.Write("`n"); $swUs.Write($linea)
            $primeroUs = $false; $nUs++
        } else {
            if (-not $primero) { $sw.Write(',') }
            $sw.Write("`n"); $sw.Write($linea)
            $primero = $false; $nMundial++
        }
    }
    $swUs.Write("`n]}")
    $swUs.Close()
}

$sw.Write("`n]}")
$sw.Close()
if ($nMundial -gt 0) {
    Write-Host ("     MRDS mundial: {0:N0} puntos al archivo base, {1:N0} de EEUU aparte" -f $nMundial, $nUs)
}

Write-Host "4/5  Escribiendo reporte de calidad..."

# Desglose del bloque del Excel por servicio geologico, para el pie del visor.
# Se recuenta sobre $features, asi da igual si hubo duplicados quitados o no.
# El orden es el del diccionario, no alfabetico, para que el pie se lea parejo.
$nExcel = [ordered]@{}
foreach ($isoE in $EXCEL_FUENTE.Keys) { $nExcel[$EXCEL_FUENTE[$isoE]] = 0 }
$nExcelOtra = 0
foreach ($f in $features) {
    $fu = $f.properties.fuente
    if    ($nExcel.Contains($fu))  { $nExcel[$fu]++ }
    elseif ($fu -eq $EXCEL_OTRA)   { $nExcelOtra++ }
}
# Solo aparece si de verdad quedo alguna fila con pais no reconocido
if ($nExcelOtra -gt 0) { $nExcel[$EXCEL_OTRA] = $nExcelOtra }

$qaOut = [ordered]@{
    generado            = (Get-Date -Format "yyyy-MM-dd HH:mm")
    origen              = Split-Path $xlsx -Leaf
    filas_excel         = $qa.total
    puntos_geoinnova    = $nGeo
    puntos_excel        = $nExcel
    puntos_mrds         = $nMrds + $nMundial + $nUs
    puntos_oficiales    = $nOfi
    # $features son solo los que pasaron por el bucle de normalizacion; MRDS
    # mundial se concatena en la escritura, asi que hay que sumarlo aparte o
    # el pie del visor queda corto.
    puntos_publicados   = $features.Count + $nMundial
    puntos_estados_unidos = $nUs
    puntos_mrds_mundial   = $nMundial
    sin_nombre          = $qa.sin_nombre
    descartados         = @($qa.coordenada_sospechosa)
    estados_no_mapeados = $qa.estado_no_mapeado
    mrds_fuera_de_bbox  = @($qa.mrds_fuera_de_bbox)
    mrds_notas          = @($qa.mrds_notas)
    oficial_fuera_de_bbox = @($qa.oficial_fuera_de_bbox)
    oficial_no_mapeado    = $qa.oficial_no_mapeado
    duplicados_quitados   = @($qa.duplicados)
}
$sw2 = New-Object IO.StreamWriter($destQa, $false, $enc)
$sw2.Write(($qaOut | ConvertTo-Json -Depth 6))
$sw2.Close()

Write-Progress -Id 1 -Activity "Visor de Yacimientos" -Completed
$mb = [math]::Round((Get-Item $dest).Length / 1MB, 2)
Write-Host "5/5  LISTO"
Write-Host "     $dest  ($mb MB)"
Write-Host "     $destQa"
