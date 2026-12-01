# =============================================================================
#  Enriquece el GeoJSON ya generado: tamano del yacimiento y nombre de MRDS
#
#  CORRE DESPUES DE 01_generar_datos.ps1, sobre su salida. Se hizo asi y no
#  dentro del 01 porque los dos cruces necesitan el id final del punto, que el
#  01 recien asigna al normalizar; y porque esto tarda segundos y el 01 tarda
#  25 minutos.
#
#  1. TAMANO. Sale de las capas de ArcGIS respaldadas en datos_origen, que
#     traen campos que el Excel no tiene. Como se unen, y COMPROBADO antes de
#     usarlo, no supuesto:
#       Chile      por ID2 de la capa = correlativo del id CL-NNNNN.
#                  Verificado: 7.211 de 7.227 calzan por nombre Y a menos de
#                  50 m (99,8%). Los 15 que no son el mismo deposito renombrado
#                  en el Excel ("La Coipa (Kinross)" vs "La Coipa"), a 0 m.
#       Bolivia    por orden de feature. Verificado: los 874 nombres calzan uno
#                  a uno. OJO: estan TODOS a ~403 m de la coordenada del Excel.
#                  Un desfase constante no es error de cruce, es diferencia de
#                  datum entre las dos fuentes. Se usa el cruce igual porque el
#                  nombre lo confirma, pero ese desfase esta sin resolver.
#       Australia  por orden de feature. Verificado: los 225 a 0 m exactos.
#       MRDS       ya viene en el dato, campo tamano_dep (S/M/L).
#
#     Se guarda el TEXTO ORIGINAL ademas del nivel 1-5, para que se vea de
#     donde salio. Los cortes en Mt de Australia los elegi yo y estan en
#     enriquecer.cs; no vienen del dato.
#
#  2. NOMBRE DE MRDS.
#
#     EL CRITERIO PEDIDO (ubicacion + commodity, sin mirar el nombre) SE PROBO
#     Y NO SIRVE. Medido sobre los 18.347 puntos cruzables:
#
#        radio    matches   nombre calza
#          100         76          35,5%
#          250        307          26,4%
#          500      1.061          30,5%
#         1000      3.239          42,4%
#
#     Si estuviera encontrando los mismos depositos, apretar el radio subiria
#     la coincidencia de nombre. No sube. Y el reparto de distancias se apila
#     contra el limite (1.797 de 3.239 entre 600 y 1.000 m, solo 75 bajo 100),
#     que es la firma de estar emparejando AL VECINO, no al mismo yacimiento.
#
#     Tampoco alcanza con exigir un solo candidato: el mismo registro de MRDS
#     termina asignado a varios puntos distintos. "Jarillita" se lo llevaron
#     cuatro (Munequita, Jarillas, Engreida, Nueve X) y "Carmen" dos.
#
#     POR QUE PASA: MRDS tiene error de cientos de metros a kilometros, esta
#     documentado en docs/Revision_MRDS.md, y en un distrito minero hay muchos
#     depositos del mismo commodity dentro de 1 km. No existe un umbral de
#     distancia que separe "el mismo" de "el de al lado".
#
#     LO QUE SE HACE ENTONCES: solo se publican los matches CONFIRMADOS, o sea
#     los que ademas calzan en nombre normalizado, y con asignacion UNO A UNO
#     (cada dep_id se usa una sola vez, para el punto mas cercano). El resto se
#     deja en docs/perfiles/cruce_mrds_revisar.csv como cola de revision, que
#     es justo lo que recomendaba la revision de MRDS de agosto.
#
#     Esto da menos matches que lo pedido, pero publicar los otros seria pegarle
#     el nombre equivocado a un yacimiento real en un entregable que ve el jefe.
#
#  Al terminar REGENERA LOS DOS ARCHIVOS UNICOS llamando al script 04. Va
#  enganchado aqui porque son una copia congelada que no se actualiza sola y se
#  olvida: ya paso dos veces que el entregable llevaba dias atrasado.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\08_enriquecer.ps1
#         ... -RadioM 1000     umbral de distancia del cruce
#         ... -SinHtml         no regenerar los archivos unicos
# =============================================================================
param(
    [int]$RadioM = 1000,
    [string]$DirMrds = 'C:\Users\alefo\OneDrive\Documents\Proyecto Visor\MRDS',
    # Sobre este tonelaje se marca el punto como dudoso. No se borra: se marca.
    # 10.000 Mt es del orden del mayor yacimiento conocido, asi que por encima
    # de ahi la cifra merece revision antes de creersela.
    [double]$MtSospechoso = 10000,
    # Por omision, al terminar se regeneran los dos archivos unicos. Con
    # -SinHtml no, que sirve para iterar rapido sobre el enriquecido.
    [switch]$SinHtml
)

$ErrorActionPreference = 'Stop'
$raiz    = Split-Path $PSScriptRoot -Parent
$geo     = Join-Path $raiz 'visor\datos\yacimientos.geojson'
$arcDir  = Join-Path $raiz 'datos_origen\arcgis_puntos'
$informe = Join-Path $raiz 'docs\perfiles\cruce_mrds.csv'
$csvTon  = Join-Path $raiz 'MRDS_Tonelaje - Hoja 1.csv'

if (-not (Test-Path $geo)) { throw "no esta $geo; corre antes el script 01" }

Write-Host "1/5  compilando..."
if (-not ('Enriquecer.E' -as [type])) {
    # -Path y NO concatenar los dos fuentes en un solo string: al pegarlos, los
    # "using" del segundo quedan dentro del namespace del primero y el
    # compilador los rechaza.
    Add-Type -Path @("$PSScriptRoot\mrds_mundial.cs", "$PSScriptRoot\enriquecer.cs")
}

# -------------------------------------------------- 1b. tonelaje de MRDS
# CSV aparte, con los sitios de MRDS que SI declaran recurso. Se cruza por
# dep_id, que es el numero del id del punto (MR-10000635 -> 10000635).
#
# TRES COSAS QUE HAY QUE SABER DE ESTOS DATOS, medidas sobre el propio CSV:
#
#  1. SON CIFRAS VIEJAS. El 80% es de 1970 a 1999 y solo 99 filas de 6.265 son
#     del ano 2000 en adelante. NO son reservas actuales. Por eso se guarda
#     tonelaje_anio junto al numero: sin el ano, el dato enganya.
#  2. LAS UNIDADES NO SON TODAS IGUALES. 6.107 filas son "mt ore" (toneladas
#     metricas de mineral) pero hay "kg commodity", "bbls", "liters solution"
#     y mas. Solo se usan las de MASA DE MINERAL; el resto se descarta porque
#     mezclarlas en un mismo numero seria inventar una equivalencia.
#  3. HAY VALORES IMPOSIBLES. El mayor dice 2.900.000 Mt, y 284 filas pasan de
#     10.000 Mt, que es del orden del mayor yacimiento conocido del mundo.
#     Comparando con las cifras publicadas de esos mismos depositos, varios
#     parecen estar mil veces por encima. No se borran ni se corrigen, porque
#     no tenemos con que: se marcan con tonelaje_dudoso para que el visor lo
#     advierta y se pueda auditar.
$tonMrds = @{}
$conDups = New-Object System.Collections.Generic.List[object]
$tonDescartadas = 0
$tonDudosas = 0
if (Test-Path $csvTon) {
    Write-Host "1b/5 leyendo el CSV de tonelaje..."
    # Unidades que SI son masa de mineral, con su factor a toneladas metricas.
    # "mt" en MRDS es metric tons, no megatoneladas.
    $UNID = @{ 'mt ore' = 1.0; 'mt' = 1.0; 'metric tons' = 1.0
               'short tons' = 0.907185; 'tons' = 0.907185 }
    foreach ($f in (Import-Csv $csvTon)) {
        $u = ($f.recurso_unidades + '').Trim().ToLowerInvariant()
        if (-not $UNID.ContainsKey($u)) { $tonDescartadas++; continue }
        $t = 0.0
        if (-not [double]::TryParse($f.recurso_total_mrds, [Globalization.NumberStyles]::Float,
                                    [Globalization.CultureInfo]::InvariantCulture, [ref]$t)) { $tonDescartadas++; continue }
        if ($t -le 0) { $tonDescartadas++; continue }
        $mt = $t * $UNID[$u] / 1e6
        $dudoso = ($mt -gt $MtSospechoso)
        if ($dudoso) { $tonDudosas++ }
        $anio = ''
        if ($f.recurso_anio -match '^\d{4}$') { $anio = $f.recurso_anio }
        $reg = [PSCustomObject]@{
            # redondeo a 3 decimales: por debajo de 0,001 Mt (mil toneladas) el
            # numero no aporta y alarga el archivo 283 mil veces
            Mt     = [math]::Round($mt, 3)
            Anio   = $anio
            Dudoso = $dudoso
        }
        $tonMrds[$f.dep_id.Trim()] = $reg
        [void]$conDups.Add([PSCustomObject]@{ Dups = ($f.dep_ids_dups_mrds + ''); Reg = $reg })
    }
    $directos = $tonMrds.Count

    #  4. MRDS PARTE EL MISMO DEPOSITO EN VARIAS FICHAS. La extraccion del
    #     script 07 las colapsa y se queda con un solo dep_id. Si el tonelaje
    #     venia en la ficha descartada, el punto que SI esta en el visor queda
    #     sin tonelaje: 379 depositos medidos, entre ellos varios de Estados
    #     Unidos. Por eso el dato se indexa tambien por los dep_id gemelos que
    #     el propio CSV declara en dep_ids_dups_mrds.
    #     SEGUNDA PASADA a proposito: un alias nunca puede pisar a una ficha
    #     que trae su propio tonelaje, y en la primera pasada todavia no se
    #     sabe cuales son todas.
    $alias = 0
    foreach ($r in $conDups) {
        foreach ($d in ($r.Dups -split '[;, ]+')) {
            $d = $d.Trim()
            if ($d -eq '' -or $tonMrds.ContainsKey($d)) { continue }
            $tonMrds[$d] = $r.Reg
            $alias++
        }
    }
    Write-Host ("     {0} sitios con tonelaje usable, {1} descartados por unidad o valor, {2} marcados dudosos" -f `
                $directos, $tonDescartadas, $tonDudosas)
    Write-Host ("     {0} dep_id gemelos indexados ademas, por el colapso de duplicados de MRDS" -f $alias)
} else {
    Write-Host "1b/5 AVISO: no esta '$csvTon', se sigue sin tonelaje de MRDS" -ForegroundColor Yellow
}

# ---------------------------------------------------------------- 2. tamano
Write-Host "2/5  leyendo las capas de ArcGIS..."
$cl = [Enriquecer.E]::LeerCapa((Join-Path $arcDir 'Yacimientos_Chile.geojson'),     'NOMBRE',    'TAMA' + [char]0xD1 + 'O_DEL_YACIMIENTO', 'ID2')
$bo = [Enriquecer.E]::LeerCapa((Join-Path $arcDir 'Yacimientos_Bolivia.geojson'),   'nom_depos', 'tam_depo',       '')
$au = [Enriquecer.E]::LeerCapa((Join-Path $arcDir 'Yacimientos_Australia.geojson'), 'Dep'  + [char]0xF3 + 'sito', 'Tonalaje__Mt_', '')
Write-Host ("     Chile {0} · Bolivia {1} · Australia {2}" -f $cl.Count, $bo.Count, $au.Count)

# Chile por ID2
$tamCl = @{}
foreach ($f in $cl) { if ($f[0] -ne '') { $tamCl[[int]$f[0]] = $f[2] } }
# Bolivia y Australia por orden
$tamBo = @{}; $i = 1; foreach ($f in $bo) { $tamBo[$i] = $f[2]; $i++ }
$tamAu = @{}; $i = 1; foreach ($f in $au) { $tamAu[$i] = $f[2]; $i++ }

# ---------------------------------------------------------------- 3. MRDS
Write-Host "3/5  cargando MRDS de los paises con fuente propia..."
$PAISES = @('Chile','Argentina','Peru','Bolivia','Brazil','Colombia','Uruguay','Australia')
$nM = [Enriquecer.E]::CargarMrds($DirMrds, ($PAISES -join '|'))
Write-Host ("     {0:N0} sitios de MRDS para cruzar" -f $nM)

# --- normalizacion de nombres para confirmar el match
function Norm([string]$s) {
    if ($null -eq $s) { return '' }
    $d = $s.Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object Text.StringBuilder
    foreach ($c in $d.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($c) -eq [Globalization.UnicodeCategory]::NonSpacingMark) { continue }
        if ([char]::IsLetterOrDigit($c)) { [void]$sb.Append([char]::ToLowerInvariant($c)) }
    }
    return $sb.ToString()
}
function Calza([string]$a, [string]$b) {
    if ($a -eq '' -or $b -eq '') { return $false }
    if ($a -eq $b) { return $true }
    # contencion, para "Sierra del Jardin" contra "Sierra Del Jardin Norte".
    # Se pide largo > 3 o "la" calzaria con medio pais.
    if ($a.Length -gt 3 -and $b.Length -gt 3 -and ($a.Contains($b) -or $b.Contains($a))) { return $true }
    return $false
}

# ---- pasada 1: juntar candidatos, sin escribir nada todavia.
# Hacen falta dos pasadas porque la asignacion uno a uno no se puede decidir
# viendo un punto a la vez: hay que ver todos los que pelean el mismo dep_id.
Write-Host "4/5  pasada 1, buscando candidatos..."
$cand = @{}          # id del visor -> match
$porDep = @{}        # dep_id -> lista de ids del visor que lo reclaman
$sinCom = 0; $brutos = 0; $noConfirmados = 0

foreach ($l in [IO.File]::ReadLines($geo)) {
    if ($l.IndexOf('"type":"Feature"') -lt 0) { continue }
    if ([Enriquecer.E]::Campo($l, 'fuente') -eq 'mrds') { continue }
    $com = [Enriquecer.E]::ComDe($l)
    if ($com.Count -eq 0) { $sinCom++; continue }
    $lon = 0.0; $lat = 0.0
    if (-not [Enriquecer.E]::Coord($l, [ref]$lon, [ref]$lat)) { continue }
    $x = [Enriquecer.E]::Buscar($lon, $lat, $com, [double]$RadioM)
    if ($x -eq '') { continue }
    $brutos++
    $c = $x -split "`t"
    $id  = [Enriquecer.E]::Campo($l, 'id')
    $nom = [Enriquecer.E]::Campo($l, 'nombre')
    $ok  = Calza (Norm $nom) (Norm $c[1])
    $reg = [pscustomobject]@{
        id = $id; nombre = $nom; pais = [Enriquecer.E]::Campo($l,'pais')
        dep = $c[0]; mrds = $c[1]; dist = [int]$c[2]; cands = [int]$c[3]; conf = $ok }
    if (-not $ok) { $noConfirmados++; $cand[$id] = $reg; continue }
    $cand[$id] = $reg
    if (-not $porDep.ContainsKey($c[0])) { $porDep[$c[0]] = New-Object Collections.ArrayList }
    [void]$porDep[$c[0]].Add($reg)
}

# ---- uno a uno: cada dep_id se queda con el punto mas cercano
$aceptados = @{}
$desplazados = 0
foreach ($dep in $porDep.Keys) {
    $lista = @($porDep[$dep] | Sort-Object dist)
    $aceptados[$lista[0].id] = $lista[0]
    if ($lista.Count -gt 1) { $desplazados += ($lista.Count - 1) }
}
Write-Host ("     candidatos brutos {0:N0} · confirmados por nombre {1:N0} · aceptados uno a uno {2:N0}" -f `
    $brutos, ($brutos - $noConfirmados), $aceptados.Count)

Write-Host "4b/5 pasada 2, escribiendo..."
$tmp = "$geo.tmp"
$enc = New-Object Text.UTF8Encoding($false)
$sw  = New-Object IO.StreamWriter($tmp, $false, $enc)

# OJO: $sinCom NO se reinicia aca. Lo cuenta la pasada 1 y reiniciarlo lo
# dejaba siempre en 0 en el informe.
$conTam = 0; $conNivel = 0; $conNombre = 0; $ambiguos = 0; $nLineas = 0
$filas = New-Object Collections.ArrayList
$porNivel = @{}

# Campos que agrega este script. Se quitan antes de volver a agregarlos para
# que correrlo dos veces no deje el feature con el campo repetido.
$MIOS = @('tamano_txt','tamano','tonelaje_mt','tonelaje_anio','tonelaje_dudoso',
          'nombre_mrds','mrds_id','mrds_dist_m')
$conTonMrds = 0

function Limpiar([string]$l) {
    foreach ($c in $MIOS) {
        while ($true) {
            $i = $l.IndexOf(',"' + $c + '":')
            if ($i -lt 0) { break }
            # el valor termina en la proxima coma de ese nivel o en el cierre
            $j = $i + 2 + $c.Length + 2
            if ($j -lt $l.Length -and $l[$j] -eq '"') {
                $j = $l.IndexOf('"', $j + 1) + 1
            } else {
                while ($j -lt $l.Length -and $l[$j] -ne ',' -and $l[$j] -ne '}') { $j++ }
            }
            $l = $l.Substring(0, $i) + $l.Substring($j)
        }
    }
    return $l
}

foreach ($l in [IO.File]::ReadLines($geo)) {
    if ($l.IndexOf('"type":"Feature"') -lt 0) { $sw.WriteLine($l); continue }
    $nLineas++
    $l = Limpiar $l
    $id  = [Enriquecer.E]::Campo($l, 'id')
    $extra = ''

    # --- tamano
    $txt = ''
    if ($id.Length -eq 8) {
        $pre = $id.Substring(0, 2)
        $num = 0
        if ([int]::TryParse($id.Substring(3), [ref]$num)) {
            if     ($pre -eq 'CL' -and $tamCl.ContainsKey($num)) { $txt = $tamCl[$num] }
            elseif ($pre -eq 'BO' -and $tamBo.ContainsKey($num)) { $txt = $tamBo[$num] }
            elseif ($pre -eq 'AU' -and $tamAu.ContainsKey($num)) { $txt = $tamAu[$num] }
        }
    }
    $nivel = 0
    if ($pre -eq 'AU' -and $txt -ne '') {
        $mt = 0.0
        if ([double]::TryParse($txt, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$mt)) {
            $nivel = [Enriquecer.E]::NivelMt($mt)
            if ($nivel -gt 0) { $extra += ',"tonelaje_mt":' + $txt }
            $txt = "$txt Mt"
        }
    } elseif ($txt -ne '') {
        $nivel = [Enriquecer.E]::Nivel($txt)
    }
    # MRDS ya trae su propio tamano en el dato
    if ($nivel -eq 0) {
        $td = [Enriquecer.E]::Campo($l, 'tamano_dep')
        if ($td -ne '') { $nivel = [Enriquecer.E]::Nivel($td); if ($txt -eq '') { $txt = $td } }
    }

    # --- tonelaje de MRDS. Manda sobre el S/M/L que trae el dato, porque es
    #     una cifra y no una letra. El texto original se conserva igual.
    if ($id.StartsWith('MR-')) {
        $dep = $id.Substring(3)
        if ($tonMrds.ContainsKey($dep)) {
            $t = $tonMrds[$dep]
            $extra += ',"tonelaje_mt":' + $t.Mt.ToString([Globalization.CultureInfo]::InvariantCulture)
            if ($t.Anio -ne '')  { $extra += ',"tonelaje_anio":' + $t.Anio }
            if ($t.Dudoso)       { $extra += ',"tonelaje_dudoso":true' }
            $nivel = [Enriquecer.E]::NivelMt($t.Mt)
            $txt = $t.Mt.ToString([Globalization.CultureInfo]::InvariantCulture) + ' Mt' +
                   $(if ($t.Anio -ne '') { ' (' + $t.Anio + ')' } else { '' })
            $conTonMrds++
        }
    }
    if ($txt -ne '')   { $conTam++;   $extra += ',"tamano_txt":"' + $txt.Replace('"','') + '"' }
    if ($nivel -gt 0)  { $conNivel++; $extra += ',"tamano":' + $nivel
                         if ($porNivel.ContainsKey($nivel)) { $porNivel[$nivel]++ } else { $porNivel[$nivel] = 1 } }

    # --- nombre de MRDS: solo lo ya confirmado y resuelto uno a uno
    if ($aceptados.ContainsKey($id)) {
        $a = $aceptados[$id]
        $conNombre++
        if ($a.cands -gt 1) { $ambiguos++ }
        $extra += ',"nombre_mrds":"' + $a.mrds.Replace('"','') + '"'
        $extra += ',"mrds_id":"' + $a.dep + '","mrds_dist_m":' + $a.dist
    }

    if ($extra -ne '') {
        # OJO CON LA COMA FINAL. El script 01 separa los features poniendo la
        # coma al FINAL de la linea anterior, asi que casi toda linea termina
        # en "}},". Buscar el ultimo "}}" cae ANTES de esa coma, y reconstruir
        # la linea como Substring + extra + "}}" se la comia: el GeoJSON
        # quedaba roto en el tercer renglon y el visor no cargaba nada.
        # Esto ya paso una vez; no sacar el $coma.
        $coma = ''
        $cuerpo = $l
        if ($cuerpo.EndsWith(',')) { $coma = ','; $cuerpo = $cuerpo.Substring(0, $cuerpo.Length - 1) }
        $k = $cuerpo.LastIndexOf('}}')
        $sw.WriteLine($cuerpo.Substring(0, $k) + $extra + '}}' + $coma)
    } else { $sw.WriteLine($l) }
}
$sw.Close()
Move-Item $tmp $geo -Force

# ------------------------------------------- 4c. el archivo de Estados Unidos
# Va aparte porque el visor lo carga aparte, pero sus puntos son de MRDS igual
# que los otros y tambien tienen tonelaje en el CSV. Antes este script solo
# tocaba el archivo base, asi que los 228.403 puntos de EEUU quedaban con CERO
# tonelaje: el filtro por tonelaje no servia de nada al cargarlos, y la tarea
# de limpiar EEUU apoyandose en el tonelaje no se podia ni empezar.
# Aqui NO se cruzan nombres contra MRDS: esos puntos YA son MRDS, cruzarlos
# contra si mismos no tiene sentido.
$geoUs = Join-Path $raiz 'visor\datos\yacimientos_us.geojson'
$conTonUs = 0
if ((Test-Path $geoUs) -and $tonMrds.Count -gt 0) {
    Write-Host "4c/5 enriqueciendo el archivo de Estados Unidos..."
    $tmpUs = "$geoUs.tmp"
    $swU = New-Object IO.StreamWriter($tmpUs, $false, $enc)
    foreach ($l in [IO.File]::ReadLines($geoUs)) {
        if ($l -notlike '*"type":"Feature"*') { $swU.WriteLine($l); continue }
        $l = Limpiar $l
        $id = [Enriquecer.E]::Campo($l, 'id')
        $extra = ''
        if ($id.StartsWith('MR-')) {
            $dep = $id.Substring(3)
            if ($tonMrds.ContainsKey($dep)) {
                $t = $tonMrds[$dep]
                $mtTxt = $t.Mt.ToString([Globalization.CultureInfo]::InvariantCulture)
                $extra += ',"tonelaje_mt":' + $mtTxt
                if ($t.Anio -ne '') { $extra += ',"tonelaje_anio":' + $t.Anio }
                if ($t.Dudoso)      { $extra += ',"tonelaje_dudoso":true' }
                $extra += ',"tamano_txt":"' + $mtTxt + ' Mt' +
                          $(if ($t.Anio -ne '') { ' (' + $t.Anio + ')' } else { '' }) + '"'
                $n = [Enriquecer.E]::NivelMt($t.Mt)
                if ($n -gt 0) { $extra += ',"tamano":' + $n }
                $conTonUs++
            }
        }
        if ($extra -ne '') {
            # misma trampa de la coma final que arriba; ver el comentario de alla
            $coma = ''
            $cuerpo = $l
            if ($cuerpo.EndsWith(',')) { $coma = ','; $cuerpo = $cuerpo.Substring(0, $cuerpo.Length - 1) }
            $k = $cuerpo.LastIndexOf('}}')
            $swU.WriteLine($cuerpo.Substring(0, $k) + $extra + '}}' + $coma)
        } else { $swU.WriteLine($l) }
    }
    $swU.Close()
    Move-Item $tmpUs $geoUs -Force
    Write-Host ("     {0:N0} puntos de Estados Unidos con tonelaje" -f $conTonUs)
}

# ---------------------------------------------------------------- 5. informe
Write-Host "5/5  informe"
$dirInf = Split-Path $informe -Parent
if (-not (Test-Path $dirInf)) { New-Item -ItemType Directory -Path $dirInf | Out-Null }
$sw2 = New-Object IO.StreamWriter($informe, $false, $enc)
$sw2.WriteLine("id,pais,nombre_visor,nombre_mrds,dep_id,dist_m,candidatos")
foreach ($k in ($aceptados.Keys | Sort-Object)) {
    $a = $aceptados[$k]
    $sw2.WriteLine(($a.id, ($a.pais -replace ',',' '), ($a.nombre -replace ',',' '),
                    ($a.mrds -replace ',',' '), $a.dep, $a.dist, $a.cands) -join ',')
}
$sw2.Close()

# Cola de revision: lo que el criterio pedido habria publicado y aca NO se
# publica, para que se pueda auditar la decision en vez de creerme.
$revisar = Join-Path $dirInf 'cruce_mrds_revisar.csv'
$sw3 = New-Object IO.StreamWriter($revisar, $false, $enc)
$sw3.WriteLine("id,pais,nombre_visor,nombre_mrds_descartado,dep_id,dist_m,candidatos,motivo")
foreach ($k in ($cand.Keys | Sort-Object)) {
    $a = $cand[$k]
    if ($aceptados.ContainsKey($k)) { continue }
    $motivo = if (-not $a.conf) { 'nombre no calza' } else { 'otro punto quedo mas cerca del mismo dep_id' }
    $sw3.WriteLine(($a.id, ($a.pais -replace ',',' '), ($a.nombre -replace ',',' '),
                    ($a.mrds -replace ',',' '), $a.dep, $a.dist, $a.cands, $motivo) -join ',')
}
$sw3.Close()

Write-Host ""
Write-Host ("features              : {0,8:N0}" -f $nLineas)
Write-Host ("con texto de tamano   : {0,8:N0}" -f $conTam)
Write-Host ("con nivel 1-5         : {0,8:N0}" -f $conNivel)
Write-Host ("con tonelaje de MRDS  : {0,8:N0}" -f $conTonMrds)
Write-Host ("  idem en Estados Unidos: {0,6:N0}" -f $conTonUs)
foreach ($n in ($porNivel.Keys | Sort-Object)) {
    Write-Host ("     nivel {0}           {1,8:N0}" -f $n, $porNivel[$n])
}
Write-Host ""
Write-Host ("CRUCE con MRDS, radio {0} m" -f $RadioM)
Write-Host ("  candidatos brutos (solo ubicacion y commodity) : {0,8:N0}" -f $brutos)
Write-Host ("  descartados porque el nombre no calza          : {0,8:N0}" -f $noConfirmados)
Write-Host ("  descartados por repartirse el mismo dep_id     : {0,8:N0}" -f $desplazados)
Write-Host ("  PUBLICADOS                                     : {0,8:N0}" -f $conNombre)
Write-Host ("  sin commodity, no se pueden cruzar             : {0,8:N0}" -f $sinCom)
Write-Host ""
Write-Host "publicados    : $informe"
Write-Host "cola a revisar: $revisar"

# ------------------------------------------------ 6. los archivos unicos
# Se regeneran aca, enganchados al final del enriquecido, PORQUE SE OLVIDAN.
# Son una copia congelada de los datos y del visor, no se actualizan solas, y
# ya paso dos veces que el usuario se encontro un entregable de dias atras
# creyendo que estaba al dia. Encadenarlas cuesta ~80 s al final de un proceso
# que dura media hora.
# Van DESPUES de que este script haya movido su salida a su sitio: el 04 lee
# yacimientos.geojson, y leerlo a medio escribir daria un entregable roto.
if (-not $SinHtml) {
    $s04 = Join-Path $PSScriptRoot '04_generar_html_unico.ps1'
    # Las dos llamadas van escritas enteras y no armadas desde un array: pasar
    # un array vacio a un ejecutable nativo manda un argumento vacio, que el
    # script 04 interpreta como -Pais "". Explicito y sin sorpresas.
    function Aviso([string]$que) {
        if ($LASTEXITCODE -ne 0) {
            Write-Host ("     FALLO el archivo unico ({0}), codigo {1}." -f $que, $LASTEXITCODE) -ForegroundColor Red
            Write-Host "     Los datos SI quedaron bien. Corre el script 04 a mano para ver el error." -ForegroundColor Red
        }
    }
    # Los puntos que solo se ven con el filtro de tonelaje. VA ANTES del 04,
    # que es quien los incrusta en el archivo unico, y despues del enriquecido,
    # porque el 09 mira que dep_id ya estan en el visor para no duplicarlos.
    Write-Host ""
    Write-Host "6/6  puntos que solo se ven con el filtro de tonelaje..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '09_puntos_tonelaje.ps1')
    if ($LASTEXITCODE -ne 0) {
        Write-Host ("     FALLO el script 09, codigo {0}. El visor funciona igual, pero el" -f $LASTEXITCODE) -ForegroundColor Red
        Write-Host "     modo 'solo con tonelaje' se queda sin Chile, Peru, Bolivia y companya." -ForegroundColor Red
    }

    Write-Host ""
    Write-Host "6/6  archivo unico (normal)..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File $s04
    Aviso 'normal'

    Write-Host ""
    Write-Host "6/6  archivo unico (con Estados Unidos)..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File $s04 -ConEstadosUnidos
    Aviso 'con Estados Unidos'
}
