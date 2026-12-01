# Contexto del proyecto — Visor de Yacimientos Mineros

Este archivo es para Claude Code. Léelo completo antes de tocar nada.

## Qué es esto

Un visor/dashboard web de yacimientos mineros de **once países**: Chile, Argentina, Perú,
Bolivia y Australia (compilación propia, abierta por servicio geológico), más Brasil, Colombia, Uruguay, Ecuador, Paraguay y
Venezuela (fuentes externas).
Reemplaza un dashboard de ArcGIS Online que requiere licencia de ArcGIS Pro para mantenerse.
El reemplazo es **estático** (HTML + CSS + JS + un GeoJSON), pensado para GitHub Pages: sin
servidor, sin licencia, sin costo.

Dashboard original (referencia, puede caducar):
<https://www.arcgis.com/apps/dashboards/60c210c2186d4ef385711fb9a92584d5>

El usuario trabaja en Geoinnova, es de perfil geológico/SIG, y escribe en español de Chile.

## Estructura

```
CLAUDE.md                      este archivo
README.md                      cómo arrancar
ESTADO.md                      qué está hecho, qué falta, decisiones abiertas
visor/                         LA APLICACIÓN (esto es lo que se publica)
  index.html · css/estilos.css · js/app.js
  datos/yacimientos.geojson    35.456 puntos generados por el script 01 (~15,4 MB)
  datos/calidad.json           registros descartados y valores no mapeados
  README.md                    manual del visor (uso, despliegue, decisiones)
scripts/
  01_generar_datos.ps1         une todas las fuentes -> GeoJSON limpio. Tarda ~10 min.
  02_servidor_local.ps1        servidor HTTP mínimo para probar (puerto 8080)
  03_exportar_arcgis.ps1       respalda las capas de ArcGIS Online a GeoJSON
  04_generar_html_unico.ps1    arma Visor_Yacimientos.html: un solo archivo con
                               CSS, JS y datos dentro, para abrir con doble clic
  05_descargar_fuentes_oficiales.ps1
                               baja SGB (Brasil), SGC (Colombia) y DINAMIGE (Uruguay)
                               a datos_origen/oficiales/. Necesita internet.
  06_revisar_costa.ps1         control mar/tierra contra la línea de costa real.
                               NO corrige ni borra nada: clasifica y reporta a
                               docs/perfiles/revision_costa.csv. Tarda ~25 s.
  07_extraer_mrds_mundial.ps1  MRDS mundial -> datos_origen/oficiales/mrds_mundial.geojson
  mrds_mundial.cs              su núcleo en C#. Tarda ~13 s para 248.881 puntos.
  08_enriquecer.ps1            CORRE DESPUÉS DEL 01, sobre su salida: agrega el tamaño
  enriquecer.cs                del yacimiento y el nombre de MRDS. Es idempotente.
  analisis/                    scripts de perfilado usados en el diagnóstico
datos_origen/
  geografia/                   línea de costa Natural Earth 1:10m, la baja el script 06
                               (ne_10m_land 9,7 MB + ne_10m_minor_islands 1,3 MB)
  Yacimientos.xlsx             FUENTE 1. Hoja única "Consolidado", 13.614 x 56.
  oficiales/                   FUENTES 2-4, las baja el script 05:
                                 br_sgb.geojson      19.353 (Serviço Geológico do Brasil)
                                 co_sgc.geojson       1.694 (Servicio Geológico Colombiano)
                                 uy_dinamige.geojson    413 (DINAMIGE)
                               Un feature por línea, a propósito (ver más abajo).
  mrds_paises/                 FUENTE 5. Seis CSV de USGS MRDS, pero sólo se leen
                               tres: Ecuador, Paraguay y Venezuela. Los de Brasil,
                               Colombia y Uruguay quedaron obsoletos y están en
                               $MRDS_OMITIR dentro del script 01.
  arcgis_puntos/               respaldo de las 7 capas de puntos de ArcGIS + sus esquemas
  arcgis_geologia/             esquemas de los mapas geológicos (los .geojson no se
                               versionan: pesan cientos de MB; se rebajan con el script 03)
  arcgis_definiciones/         JSON del dashboard y los webmaps originales
docs/
  Revision_MRDS.md             análisis del dataset USGS MRDS
  Revision_BD_Yacimientos.md   análisis de la base propia (problemas y saneamiento)
  perfiles/                    salidas crudas de los perfilados (evidencia)
```

## Cómo correr las cosas

```bash
powershell -ExecutionPolicy Bypass -File scripts\02_servidor_local.ps1   # luego http://localhost:8080/
powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1    # regenerar datos
```

Hay un `.claude/launch.json` con la configuración `visor`, así que también sirve
`preview_start` con `{"name": "visor"}`. El script sirve la carpeta `visor/` como raíz, o sea
que la app queda en `http://localhost:8080/`.

**El mapa necesita que el panel del navegador esté visible.** MapLibre no completa la carga del
estilo si la pestaña no está compositando, así que `isStyleLoaded()` se queda en `false` y las
capas nunca se agregan. No es un bug de la app: si al verificar ves el mapa a medias, muestra
el panel y recarga.

**Teselas: HTTP 200 no significa que la tesela sirva.** CARTO (`basemaps.cartocdn.com`) y los
servicios Canvas de Esri (`World_Light_Gray_Base`, `World_Dark_Gray_Base`) hoy exigen API key y
devuelven **200 con una imagen que dice "API KEY REQUIRED"**. Esto ya costó una ronda de
depuración. Para validar un proveedor nuevo hay que **bajar dos teselas distintas y comparar
su tamaño o su hash**: si son idénticas, es la marca de agua. Los tres que están en uso
(Esri World Topo Map, Esri World Imagery, OpenTopoMap) están verificados así.

**El visor NO funciona abriendo `visor/index.html` directamente.** Usa `fetch()` y el navegador
lo bloquea en `file://`. Siempre por HTTP. La excepción es el archivo único que genera el
script 04: ahí los datos van incrustados en `DATOS_YAC` / `DATOS_CAL` y `app.js` los toma de
ahí en vez de pedirlos, así que ese sí se abre con doble clic. Es el mismo `app.js`, no una
copia: hay un `if (typeof DATOS_YAC !== 'undefined')` al inicio de la sección de carga.

## Restricciones del entorno — importante

- **No hay Python ni Node instalados.** Todo el tooling es PowerShell 5.1. Si necesitas algo
  que requiera Node (por ejemplo `tippecanoe` para teselas vectoriales), hay que instalarlo o
  buscar otra vía.
- **Excel sí está instalado** y el script 01 lo usa vía COM para leer el .xlsx.
- **PowerShell 5.1 lee los `.ps1` sin BOM como ANSI y rompe los acentos.** Por eso los scripts
  evitan literales con tilde. Cuando necesites comparar texto acentuado usa la función `Key()`
  (quita tildes y normaliza). Cuando necesites *emitir* algo con tilde, emite un **código ASCII**
  (`no_metalico`, `exploracion`) y deja que el JavaScript lo convierta en etiqueta legible.
  Los mapas de etiquetas están en `js/app.js`: `ESTADO_LABEL`, `GRUPO_LABEL`, `TIPO_LABEL`,
  `COMMODITY_LABEL` (símbolo → nombre del elemento), `FUENTE_LABEL`, `REGION_LABEL`.
- **Frases tipo "Compuestos de Litio".** SERNAGEOMIN anota los salares así, y antes esas frases
  no dejaban ningún commodity: el Salar de Atacama no aparecía al filtrar por `Li`. Lo resuelve
  `Simbolo-DeFrase` en el script 01 (`$ELEMENTO`, `$FORMA_QUIMICA`, `$ALIAS_FRASE`). **Lo que
  sale de ahí se suma a `commodities` pero NO cambia el `grupo`**: el Salar de Atacama tiene
  litio y aun así SERNAGEOMIN lo clasifica como industrial (RMI), y esa clasificación es del
  origen. Por eso el grupo se calcula antes de llamar a `Unir-Simbolos`.
  **El dato guardado es siempre el código ASCII**; el nombre con tilde vive sólo en el front.
  Ojo con el CSV exportado: va en ASCII puro por regla del usuario, así que ahí salen los
  símbolos pelados (`Cu`), nunca `Cu (Cobre)`.
- **En PowerShell las variables no distinguen mayúsculas**: `$iso` y `$ISO` son la misma. Esto
  ya causó un bug (una tabla hash sobrescrita por su propio valor dentro del bucle). Cuidado al
  nombrar.
- **Una función que devuelve un array de UN elemento lo desenvuelve.** `return @("Li")` entrega
  el string suelto, y después `ConvertTo-Json` escribe `"commodities":"Li"` en vez de
  `"commodities":["Li"]`. **Esto ya rompió 12.018 registros una vez** (`Unir-Simbolos`). Se
  arregla con la coma: `return ,@(...)`. **La coma y un `@()` en la llamada NO se combinan**: se
  suman y queda `[["Li"]]`. Una de las dos, nunca las dos. Si tocas una función que devuelve
  listas, revisa el JSON de salida, no sólo que el script corra.
- Los archivos de salida se escriben con `StreamWriter` + `UTF8Encoding($false)` para que **no
  lleven BOM**: un JSON con BOM revienta `JSON.parse`.
- **Windows no tiene los emoji de bandera.** Segoe UI Emoji los omite a propósito, así que 🇨🇱
  se ve como las letras "CL". Por eso las banderas de las pestañas de país son **SVG dibujados
  a mano** en el diccionario `BANDERA` de `app.js`, no emoji ni imágenes de una CDN (el visor
  tiene que funcionar sin red y el archivo único tiene que ser autocontenido). Si agregas un
  país, su bandera entra sola con sólo sumarla a `BANDERA` con su código ISO. Dos de ellas
  (Brasil y Australia) usan `clipPath`, y el id lleva un contador porque dos clipPath con el
  mismo id en un documento se pisan.

## Color del mapa: cuántos colores se pueden usar de verdad

Hay un selector **Color** sobre el mapa con cuatro modos (`MODOS_COLOR` en `app.js`): país,
grupo de recurso, estado operativo y precisión de la coordenada.

**Dato duro, medido, no opinión.** Un mapa de puntos es el caso difícil del color: cualquier
punto puede quedar pegado a cualquier otro, así que hay que distinguir **todos** los pares, no
sólo los vecinos. Se pasaron las paletas por el validador de la guía de visualización (ΔE en
OKLab con simulación de daltonismo, los dos temas, todos los pares) y se buscó por fuerza bruta
la mejor combinación posible de la paleta del proyecto:

| Colores (gris incluido) | Peor par, visión normal | ¿pasa el piso duro de 15? |
|---|---|---|
| 4 | 17,0 | sí |
| 5 | 14,2 | no |
| 6 | 11,9 | no |
| 7 | 10,6 | no |
| 8 | 9,8 | no |

O sea: **más de cuatro colores en un mapa ya no son distinguibles de forma confiable**, y no hay
orden de la paleta que lo arregle. El color por país (11 colores, peor par 7,1) ya era así antes
y se dejó igual para no cambiarle el mapa a quien ya lo conoce.

Consecuencia de diseño, que hay que respetar: **la leyenda con los conteos no es decorativa**.
Es parte de cómo se lee el mapa. La categoría se repite además en la ficha y en la tabla. Nunca
dejar que el color sea lo único que identifica. Si se agrega un modo nuevo, correr el validador
antes de elegir los tonos, no después.

`precision` es el único modo **ordinal** (de poco a mucho error), así que lleva una rampa de un
solo tono. El tema claro admite como máximo 5 escalones sin que dos queden indistinguibles, por
eso los dos peores comparten color.

## Las nueve fuentes

El GeoJSON une cinco orígenes de archivo que se publican como **nueve fuentes**, y cada punto
lleva la suya en `fuente`. Nunca se fusionan ni se deduplican entre sí: tienen calidad y
vigencia muy distintas.

| `fuente` | Qué es | País | Puntos |
|---|---|---|---|
| `sgb` | Serviço Geológico do Brasil, capa de ocorrências de GeoSGB | Brasil | 18.675 |
| `sernageomin` | Serv. Nacional de Geología y Minería. **Del Excel** | Chile | 7.227 |
| `segemar` | Serv. Geológico Minero Argentino. **Del Excel** | Argentina | 3.384 |
| `ingemmet` | Inst. Geológico, Minero y Metalúrgico. **Del Excel** | Perú | 1.777 |
| `sgc` | Servicio Geológico Colombiano, Mapa Metalogénico 2022 | Colombia | 1.690 |
| `mrds` | USGS Mineral Resources Data System | Ecuador, Paraguay, Venezuela | 1.214 |
| `sergeomin` | Servicio Geológico Minero. **Del Excel** | Bolivia | 874 |
| `dinamige` | DINAMIGE, cobertura GeoMinera | Uruguay | 390 |
| `geoscience_au` | Geoscience Australia. **Del Excel** | Australia | 225 |

Las cinco marcadas **"del Excel"** eran una sola fuente `geoinnova` hasta el 2026-10-14. Se
abrieron por servicio geológico a pedido del usuario, porque el dato es de ellos. **Límite
importante que hay que seguir declarando**: el Excel no trae ninguna columna que diga de qué
servicio salió cada fila, así que la atribución es **por país** (diccionario `$EXCEL_FUENTE` en
el script 01), apoyada en lo que el usuario confirmó el 2026-10-11. Tampoco está registrada la
edición ni el año de descarga de ninguno de los cinco, y la ficha del visor lo dice. Una fila
de país no reconocido se queda con `geoinnova` en vez de inventarle un servicio.

**No proponer migrar esos cinco** sin que el usuario lo pida.

**Cada país tiene exactamente una fuente**, así que hoy NO hay solape entre fuentes. Si alguna
vez se agrega una segunda fuente a un país que ya tiene una, aparece el problema de decidir
cuál manda, y eso es criterio del usuario, no del script.

Hay un filtro de fuente en el panel izquierdo y cada ficha lleva un aviso que dice de dónde
salió el dato y qué limitaciones tiene.

### Por qué tres países salieron de MRDS

**MRDS está congelado desde 2011** y la mayoría de sus fuentes son de los años 80 y 90
(el diagnóstico está en `docs/Revision_MRDS.md`). Brasil, Colombia y Uruguay pasaron a su
servicio geológico nacional, que publica datos vigentes y mucho más ricos. La ganancia fue
grande: Brasil pasó de 1.998 puntos a 19.353, Colombia de 983 a 1.694, Uruguay de 257 a 413.

**Ecuador, Paraguay y Venezuela siguen en MRDS** porque se buscó alternativa y no la hay
abierta: el Mapa Metalogenético del IIGE de Ecuador tiene 157 depósitos y se vende en PDF por
USD 10; Paraguay sólo publica concesiones y canteras en ArcGIS Online, no un inventario
geológico; Venezuela no publica datos en línea (INGEOMIN pide ir a una oficina). Antes de
volver a buscar, revisa que eso siga siendo cierto, pero no inventes una fuente.

**No le subas la jerarquía a MRDS.** Si algún día se cruzan con los datos propios, la regla
está en `docs/Revision_MRDS.md` § 6: MRDS aporta geología (litología, mineralogía, edades,
forma del cuerpo) y nombres alternativos; nunca pisa coordenada, estado, propiedad ni producción.

### Cómo se bajan las fuentes oficiales

`scripts/05_descargar_fuentes_oficiales.ps1` deja los tres GeoJSON crudos, con los nombres de
campo del origen. El script 01 hace el mapeo al modelo y **no necesita internet**. Para rebajar
todo: `-Rehacer`. Para uno solo: `-Solo br|co|uy`.

Endpoints (verificados funcionando):

- Brasil, WFS: `https://geoservicos.sgb.gov.br/geoserver/wfs`, capa `geosgb:ocorrencias_recursos_minerais`.
  La capa completa son 36.484 registros y 35 campos; se filtra por `importancia IN ('Depósito','Ocorrência')`
  y se piden 12 campos. Si traes los 36.484 completos, el GeoJSON se va sobre los 40 MB.
- Colombia, ArcGIS REST: `https://srvags.sgc.gov.co/arcgis/rest/services/Mapa_Metalogenico_2022/Mapa_Metalogenico_Colombia_2022/MapServer/1700`.
  `maxRecordCount` es 1000, hay que paginar con `resultOffset`. **`f=geojson` devuelve vacío**:
  usa `f=json` (Esri) y arma la geometría a mano.
- Uruguay, shapefile directo: `https://visualizadorgeominero.dinamige.gub.uy/shapefiles/GeoMinera_Dinamige.zip`.

**Licencias NO verificadas.** De las fuentes revisadas sólo se confirmó la de SEGEMAR
(Argentina, CC BY 4.0), que ni siquiera está en uso. Antes de publicar estos datos en una
página pública hay que leer las condiciones de SGB, SGC y DINAMIGE.

## Modelo de datos del GeoJSON

Una feature por yacimiento. Propiedades (las vacías se omiten):

| Campo | Qué es |
|---|---|
| `id` | clave estable, con prefijo por fuente: `CL-00001`/`AR-00001`… (propia), `SGB-<id>`, `SGC-<n>`, `DNM-<ficha>`, `MR-<dep_id>` |
| `fuente` | `sernageomin` · `segemar` · `ingemmet` · `sergeomin` · `geoscience_au` · `sgb` · `sgc` · `dinamige` · `mrds`. Las cinco primeras salen del Excel via `$EXCEL_FUENTE` |
| `nombre`, `pais`, `iso` | identificación |
| `region`, `provincia` | en Australia `region` es **provincia geológica**; en Brasil es la **sigla de UF** (`RS`, `MG`…), que `REGION_LABEL` traduce en el front |
| `estado` | código normalizado; `estado_orig` guarda el texto original |
| `tipo` / `tipo_orig` | `metalica`/`industrial` (RMM/RMI de Chile), `codigo_pe` (romanos peruanos). En Uruguay va `tipo_orig` **sin** `tipo`: DINAMIGE sólo da el texto |
| `importancia` | depósito / ocurrencia / indicio, tal como lo dice el origen. Sólo SGB y DINAMIGE |
| `commodities[]` | símbolos químicos normalizados |
| `tipo_deposito[]` | Vetas, Placer, Skarn, morfología del cuerpo… |
| `recursos_txt[]` | recursos industriales y textos no resueltos |
| `recurso_orig` | el texto del origen, sin tocar |
| `grupo` | `metalico` / `no_metalico` / `energetico` / `mixto` / `sin_clasificar` |
| `modelo`, `minerales[]`, `proyectos[]` | atributos opcionales |
| `roca_huesped` | SGB (`rochas_hospedeiras`) y SGC (`R_RO_HUES` + `R_TIP_ROC`) |
| `edad` | sólo SGC: era y periodo del depósito |
| `provincia_geol` | sólo SGB: provincia geológica (São Francisco, Borborema…) |
| `referencia` | sólo SGC: la cita bibliográfica de donde el SGC tomó el dato |
| `carta` | sólo DINAMIGE: hoja 1:50.000 |
| `precision_m` | error estimado según los decimales de la latitud de origen. **Sólo las cinco del Excel y `mrds`**; las fuentes oficiales no declaran precisión y poner un número sería inventarlo |
| `metodo_coord` | sólo SGB: cómo obtuvo el origen la coordenada ("GPS Manual", "Levantamento em carta 1:250.000"). Reemplaza a `precision_m` y dice bastante más |
| `sin_nombre` | true si el origen decía SIN NOMBRE, S/N o venía vacío |
| `operacion` | MRDS (`oper_type`) y SGC (el "Cielo abierto"/"Subterráneo" de `IG_EST`) |
| `labores`, `tamano_prod` | sólo MRDS (`work_type`, `prod_size`) |
| `url` | sólo MRDS: ficha original en mrdata.usgs.gov |
| `nota` | sólo MRDS: marca de revisión que venía en el CSV de origen |

## Trampas de los datos — no las redescubras

Están documentadas a fondo en `docs/Revision_BD_Yacimientos.md`. Las críticas:

1. **El Excel son cinco compilaciones nacionales apiladas**, no una base homogénea. Cada país
   tiene columnas distintas llenas.
2. **`Recurso` significa cosas distintas según el país.** En Perú contiene el **tipo de
   depósito**, no el commodity. El script 01 lo detecta y lo separa.
3. **Los códigos romanos peruanos** (`III`, `X`, `IX`, `VIII`, `VIb`…) de `Tipo de yacimiento`
   **no tienen diccionario**. Se muestran tal cual y la ficha avisa. Falta preguntar.
4. **`Con Mina`** (5.857 registros chilenos) **no es un estado operativo** y no se sabe si
   significa "tiene labores" o "está operando". Se muestra como *Con mina (sin detalle)* y se
   excluye del KPI de estado operativo. No inventes su significado.
5. **El Excel no tiene clave primaria.** El nombre no sirve: hay 919 grupos de homónimos
   separados por más de 5 km. El `id` lo asigna el script 01 según el orden de filas, así que
   **si reordenas el Excel, los id cambian**. Si eso importa, hay que persistir el mapeo.
6. **74 filas se descartan** por coordenada inválida (lat o lon en cero, lat = lon, o sin dato).
   Quedan listadas en `visor/datos/calidad.json`, no se pierden silenciosamente.
7. **Precisión dispar**: ~450 puntos tienen error de kilómetros y 2.253 traen 8 decimales de
   precisión falsa. Por eso existe `precision_m` y el aviso en la ficha.
8. Hay valores **truncados en el origen** (`piedra granític`, `cuarzo, feldesp`,
   `vermiculita tal`). No se corrigen porque no se puede adivinar el texto completo.

Y las de las fuentes oficiales, encontradas al integrarlas:

9. **Los tres orígenes escriben "no hay dato" como si fuera un valor**: `Sin información`,
   `Sin_Clasificar`, `Desconocida`, `Indeterminada`, `Não identificada`. Si no se filtran, el
   visor muestra "Sin Clasificar" como si fuera un tipo de depósito real. Para eso está la
   lista `$VACIOS` y la función `EsVacio()` en el script 01. **Si sumas una fuente nueva,
   revisa qué literal usa para el vacío y agrégalo.**
10. **El DBF de DINAMIGE es UTF-8**, lo dice su `.cpg`. Leerlo como cp1252 produce mojibake
    (`MagmÃ¡tica`) que parece del origen pero lo pone uno. Además **los largos de campo del
    DBF son en bytes, no en caracteres**: hay que cortar el array de bytes y recién ahí
    decodificar cada campo.
11. **Los campos `Long_WGS84` / `Lat_WGS84` del DBF de Uruguay vienen SIN SIGNO** (dicen
    `56,29157` donde corresponde `-56.29157`) y con coma decimal. Por eso se usa la geometría
    del `.shp`, que está en UTM 21S y se convierte con `Utm2Geo()`. Coinciden dentro de 12 m.
12. **El shapefile de Uruguay marca "sin coordenada" con `-1.79e308`** (el mínimo de un double).
    Hay que atajarlo **antes** de convertir, porque la inversa de UTM lo vuelve `NaN` y un `NaN`
    pasa todas las comparaciones de rango. Son 4 fichas.
13. **Una ficha de Uruguay tiene un dígito de menos en la coordenada Y** (`625780` donde debería
    ir `6257804`): la ficha 315, Nueva Helvecia, Colonia, que cae en la Antártida. Es un error
    del origen. Se descarta y queda en `calidad.json`, **no se corrige**: adivinar el dígito
    sería inventar el dato.
14. **San Andrés y Providencia** están a -81,7° de longitud, bastante fuera de la Colombia
    continental. La caja envolvente de Colombia va hasta -82 por eso. Si la aprietas, pierdes
    tres depósitos legítimos.
15. **El SGB repite el mismo valor en `situacao_mina` y `situacao_garimpo`.** No es un error de
    lectura, viene así. Basta con uno.
16. **`Mina` del SGB es el mismo problema que `Con Mina` de Chile**: dice que hay una mina, no
    que esté operando. Sólo `situacao_mina` (`Ativo(a)`/`Inativo(a)`) lo aclara, y está vacío
    en 1.207 de los registros marcados como mina. Esos quedan en `con_mina`.
17. **Las sustancias del SGB vienen en portugués** y sí se pueden partir por coma (ninguno de
    los 168 nombres distintos la lleva dentro, al revés que MRDS). El diccionario es `$PT_SIMB`.
18. **El SGC escribe los productos como `Nombre-Símbolo`** (`Oro-Au`, `Cinc-Zn`) y a veces con
    sufijo (`Aluminio-Al_Bauxita`). Lo resuelve `Split-Sgc()`. Las fórmulas que no son símbolo
    simple (`Fosfato-PO43-`, `Caolinita-Al2Si2O5(OH)4`) se guardan como texto, no se fuerzan.

Y las del control de coordenadas, encontradas al revisar los puntos que caen en el mar:

19. **La caja envolvente por país NO es un control de coordenadas.** El rectángulo de Chile
    incluye medio Pacífico, así que un punto en mar abierto lo pasa sin problema. El control de
    verdad es el script 06. Hoy hay **186 de 35.456 puntos fuera de tierra firme**.
20. **Que un punto esté en el mar no significa que esté mal.** Medido sobre esos 186: 20 son
    **campos de petróleo y gas costa afuera** de la cuenca de Sergipe-Alagoas (`Campo de
    Guaricema`, `Caioba`, `Camorim`, `Robalo`…), que están en el mar porque son costa afuera.
    Borrarlos por caer en agua sería borrar yacimientos reales.
21. **Natural Earth 1:10m no trae las islas chicas, y eso genera falsos positivos.** Comprobado
    anillo por anillo: la capa **no tiene** Isla Grevy, Ilha de Maré, Isla de la Plata ni Isla
    Martín García (cero anillos en esas coordenadas), mientras que Chiloé sí está, con 367
    vértices. Además la costa viene generalizada: un punto sobre Chiloé puede medir ~970 m "mar
    adentro" sólo por el trazado grueso. Por eso el script 06 **reporta, no borra**, y por eso
    existe el margen `-Tolerancia` (1.500 m por defecto).
22. **El Excel guarda `138` como longitud de Kanmantoo** (Australia, `AU-00025`), con latitud
    `-35,05`. No es redondeo de la exportación: el formato de celda muestra 5 decimales y 13.062
    de 13.615 filas conservan más de 2, o sea que el camino Excel -> CSV -> GeoJSON **no pierde
    precisión**. El dato llega así del origen. Hay **12 filas más con latitud Y longitud de grado
    entero** (3 de Argentina, 9 de Australia), o sea ~111 km de error; ésas caen en tierra y por
    eso no salen en el informe de costa. **El Excel no tiene columnas UTM** (de la 19 a la 56 son
    todas `Proyecto N`), así que no hay coordenada alternativa en el registro con la que
    reconstruirlas. Se arreglan en el Excel o no se arreglan.

Y las de MRDS mundial, al integrarlo:

23. **`Dups.txt` son PARES, no grupos.** 84.301 filas. Si A=B y B=C los tres son el mismo sitio,
    así que hay que armar componentes conexas con union-find; contar pares da mal. Medido:
    304.623 sitios bajan a **264.362** (13,2% menos). Estados Unidos 266.600 → 228.646. México
    pierde **33,4%** y Sudáfrica 20,9%. Y `rel_type` viene **vacío en las 84.300**, así que la
    tabla no dice de qué tipo de duplicado se trata.
24. **No se usa `code_list` de `MRDS.txt`, se usa `Commodity.txt`.** `code_list` mezcla símbolos
    (`AU`, `CU`) con códigos que no lo son (`SDG` arena y grava, `STN_C` roca triturada): si se
    usa, el visor cree que "arena" es un elemento. `Commodity.txt` además trae `commod_tp`
    (Metallic / Non-metallic / Energy), que alimenta el `grupo`, e `import` (`Primary`), que da
    el **commodity principal** y resuelve de qué color pintar un punto con tres commodities.
25. **Regla de mapeo: código → símbolo SOLO si el modelo ya tiene ese símbolo.** Por eso N, Cl,
    Br, Ra y Si quedan como texto: no están en `$SIMBOLOS` y agregarlos cambiaría el modelo sin
    que nadie lo pida. El script 07 lista al final los códigos que quedaron sin símbolo.
25b. **La lista de commodities NO es sólo la tabla periódica, y nunca lo fue.** Ya existían `REE`,
    `PGE` y `Carbon`. En 2026-10-24 se sumaron, por decisión del usuario, siete industriales
    (`Diamante`, `Grafito`, `Talco`, `Silice`, `Yeso`, `Asbesto`, `Mica`) y un `Gemas` único.
    **No se mapean al elemento a propósito**: el diamante y el grafito son carbono, pero se
    explotan como mineral y no como mena, igual que la turmalina. Las tablas están en
    `$COMMODITY_NOMBRE` (script 01) y en `Mapa(...)` dentro de `mrds_mundial.cs`; si tocas una,
    toca la otra. **Al agregar uno nuevo hay que poner su etiqueta en `COMMODITY_LABEL` de
    `app.js`**, o se muestra pelado: eso le pasó a `Carbon` durante meses. Y ojo con el
    paréntesis: la lista del filtro arma su etiqueta aparte de `comTexto()`, así que **hay dos
    lugares** donde se evita el "Diamante (Diamante)".
26. **MRDS escribe los países en inglés y archiva los territorios de ultramar bajo la metrópoli.**
    `France` salía en Sudamérica (Guayana Francesa), Oceanía (Nueva Caledonia) y el Caribe, y
    `Denmark` en América del Norte (Groenlandia). Lo separa `AfinarPais()` usando el continente,
    que lo da la propia base. También trae `Bahamas, the` y `Bahamas, The` como dos países.
27. **Estados Unidos va en `yacimientos_us.geojson`, aparte.** Son 228.403 puntos y 78,9 MB, el
    88% de MRDS. En el archivo base el HTML autocontenido del script 04 pasaría de 24,6 MB a más
    de 90. **Se cargan solos al entrar a América del Norte** (el `onclick` de esa pestaña), no al
    arrancar, y el botón queda para pedirlos desde cualquier parte. **El cuello no es la red
    sino el navegador**, y está medido: por la red son 7,6 MB gracias a la compresión del
    servidor, pero un ciclo de filtrado pasa de **158 ms con 54.718 puntos a 854 ms con 283.121**
    (235.710 da 527). Se probó cargarlos siempre y hubo que deshacerlo.
50. **Limpiar los puntos de Estados Unidos NO arregla la lentitud.** Medido antes de hacerlo:
    botar los 47.411 marcados como `ocurrencia` deja el ciclo de filtrado en 527 ms contra 854,
    y botar además los 80.624 sin commodity (163.391 puntos en total, el 42% menos) sólo llega a
    511 ms. El salto de verdad está en no tener Estados Unidos cargado: 158 ms. La limpieza vale
    la pena por calidad del dato, que es para lo que se pidió, pero no como solución de
    rendimiento.
51. **No cachear valores calculados en una propiedad nueva de los features.** Se intentó guardar
    el tramo de tonelaje en `p._rt` para no recalcularlo en cada filtrado. Salió **más lento**:
    recalcularlo sobre los 283.121 cuesta 67 ms y leer la propiedad cacheada, 103. Agregar
    propiedades a cientos de miles de objetos ya creados los saca de su forma optimizada en V8 y
    el acceso pasa a ser por diccionario. Si hace falta un valor derivado, que lo escriba el
    script que genera el GeoJSON, no el navegador.
28. **Los puntos de MRDS mundial NO pasan por el bucle de normalización del script 01.** El
    script 07 ya los deja con los nombres de campo finales y el 01 los concatena tal cual en la
    escritura. Si pasaran por el bucle, la corrida se iría de 25 minutos a horas. La contra es
    que **tampoco pasan por la deduplicación del 01**, y por eso el 07 excluye los ocho países
    que ya tienen fuente propia o nacional.

Y las del enriquecimiento posterior (script 08):

29. **CADA LÍNEA DEL GEOJSON TERMINA EN COMA**, porque el script 01 separa los features poniendo
    la coma al final de la línea anterior. Si vas a reconstruir una línea buscando el último
    `}}`, ese `}}` está **antes** de la coma y te la comes: el archivo queda roto en el tercer
    renglón y el visor no carga nada. Ya pasó. Ver `$coma` en el script 08.
    **Y OJO CON CÓMO SE VALIDA**: probar cada línea por separado con `TrimEnd(',')` da 0 errores
    aunque falten todas las comas. Hay que parsear el archivo **entero** (`JavaScriptSerializer`
    con `MaxJsonLength` en el máximo tarda 2,8 s para 22 MB).
30. **El cruce con MRDS por ubicación + commodity no identifica el mismo depósito.** Medido: al
    apretar el radio de 1.000 a 100 m la coincidencia de nombre **no sube** (42% → 35%), y las
    distancias se apilan contra el límite. Está emparejando al vecino. Tampoco basta exigir un
    solo candidato: el mismo `dep_id` se lo reparten varios puntos. Por eso el script 08 publica
    **sólo los confirmados por nombre y con asignación uno a uno** (1.332 de 3.239 candidatos) y
    deja el resto en `docs/perfiles/cruce_mrds_revisar.csv`.
31. **Los puntos de Bolivia están a ~403 m constantes entre el Excel y la capa de ArcGIS.** Los
    874 nombres calzan uno a uno, así que no es error de cruce: es diferencia de datum entre las
    dos fuentes. Sin resolver.
32. **Las capas de `arcgis_puntos/` vienen con TODO en una sola línea.** Hay que partir por
    `{"type":"Feature"`, no leer por líneas. Y 55 features de Chile traen `"geometry":null`, por
    eso la capa da 7.271 utilizables de 7.326.
33. **Todo hijo de `.cab` necesita su `grid-area`.** La cabecera es un grid con áreas nombradas.
    Cuando se agregó `.fila-cont` (la fila de continentes) sin asignarle área, el navegador la
    auto-colocó en una fila nueva de la PRIMERA columna, la estiró a 1.060px y dejó la columna de
    las pestañas de país en **0px de ancho**: cada país caía en su propio renglón y la cabecera
    medía 804px de alto, tapando el mapa completo al abrir. No da error en consola y el visor
    funciona, sólo se ve mal, así que no lo detecta ninguna validación de datos: hay que medir
    `getBoundingClientRect()` de la cabecera. Si se agrega otra fila a `.cab`, agregarla también
    a `grid-template-areas`.

34. **Comprimir con gzip en localhost sale MÁS LENTO, está medido.** Parece la mejora obvia (22,6 MB
    bajan a 1,95 MB, factor 11,6) y es al revés: contra el propio servidor, precomprimido y
    sirviendo de memoria, el crudo tarda 200 ms y el gzip 1.001 ms. En loopback no hay ancho de
    banda que ahorrar, así que los MB que no se mandan no compran nada, y encima el navegador
    tiene que descomprimir los 22,6 MB y vacía el socket más lento. Por eso
    `02_servidor_local.ps1` lo trae apagado y detrás de `-Gzip`, que sí sirve si algún día el
    visor se publica en una red de verdad.
35. **El costo de pintar no estaba donde parecía.** Medido con `performance.now()` por etapa, no
    a ojo: la leyenda del mapa se llevaba 328 ms porque `claveColor()` consultaba el tema leyendo
    `getAttribute` del documento una vez por punto, 54.720 veces. La tabla se llevaba otros
    400-600 ms ordenando las 54.720 filas enteras para mostrar 100, y lo repetía en cada clic del
    paginador. Antes de optimizar cualquier cosa acá, medir por etapa: dos de las tres cosas que
    yo di por lentas no lo eran, y `Intl.Collator` reutilizado resultó MÁS lento que
    `localeCompare` suelto (153 ms contra 59 en la columna de id).

36. **El campo `iso` del GeoJSON sirve para 8 países de 167, no para todos.** Lo traía la
    compilación propia de Geoinnova; los puntos de MRDS mundial no lo traen. Como el país se
    recorre entero quedándose con el último valor visto, los puntos de MRDS pisaban el `iso` con
    vacío: Venezuela, Ecuador y Paraguay **tenían bandera dibujada desde el principio y no la
    mostraban**, y nadie lo notó porque no da error. Por eso la bandera sale ahora de la tabla
    `PAIS_ISO` en `app.js`, por nombre de país. Antes de usar cualquier campo del dato, medir
    cuántos puntos lo traen de verdad: `iso`, `region` y `estado` no están parejos entre fuentes.

37. **El archivo único arranca SÍNCRONO y el visor servido no. Un `let` declarado abajo lo rompe.**
    Servido por HTTP, `iniciar()` corre dentro del `.then()` del fetch, o sea después de que el
    script entero se ejecutó. En el archivo único del script 04 los datos van incrustados y
    `iniciar()` corre **en medio** del script: cualquier `let`/`const` de nivel superior declarado
    más abajo que esa línea está en zona muerta temporal y tira *"Cannot access X before
    initialization"*. Pasó con `tablaPendiente`: **el visor servido funcionaba perfecto y el
    archivo único quedaba en "Cargando…" para siempre**, con los datos ya cargados, así que
    parecía un cuelgue y no un error. Todo estado nuevo que use algo llamado desde `iniciar()` va
    declarado arriba, junto a `let map = null, mapListo = false`.
38. **El archivo único NO se regenera solo.** Es una copia congelada: hay que correr el script 04
    después de cada cambio en `app.js`, `index.html`, `estilos.css` o los datos. El usuario
    detectó que llevaba seis días atrasado. **Y hay que probarlo cargado, no sólo generarlo**: la
    trampa 37 y la trampa 29 (la coma del GeoJSON) sólo se ven abriéndolo. Como está fuera de
    `visor\`, el servidor local no lo sirve; para probarlo, copiarlo a `visor\_tmp_unico.html`,
    abrirlo por HTTP y borrar la copia después.

39. **El script 04 escribe en flujo, no armando el HTML en memoria. No lo cambies de vuelta.**
    Con `-ConEstadosUnidos` el archivo son 95 MB, y el equipo tenía 1,4 GB libres: una sola
    operación de texto de PowerShell sobre 95 MB pide el doble y lo tumba. Por eso los reemplazos
    de CSS y pie se hacen sobre los 9 KB del index **antes** de meter los datos, y el geojson se
    copia línea por línea con un `StreamWriter`. Se puede porque el script 01 escribe un feature
    por línea; escapar `</` línea a línea es seguro porque nunca cruza un salto de línea.
    Medido: 23 MB en 15 s, 95 MB en 65 s, sin agotar la memoria.

40. **Nunca escribas la etiqueta de cierre de script literalmente en `app.js`, ni en un
    comentario.** El script 04 incrusta el `.js` tal cual dentro de un bloque de script del HTML,
    así que ese texto cierra el bloque antes de tiempo **aunque esté dentro de `/* */`**. Pasó
    con un comentario que explicaba justamente este problema: `app.js` entero dejaba de
    ejecutarse, el archivo único se quedaba en "Cargando…" con los datos ya presentes, y el
    visor servido por HTTP seguía perfecto porque ahí el `.js` se pide aparte. El síntoma
    engaña: parece un cuelgue de los datos y es un error de parseo. Ahora el script 04 escapa
    `</script` con `EscaparCodigo` y **comprueba que las etiquetas abiertas y cerradas cuadren**
    antes de dar el archivo por bueno. Esa comprobación es la que faltaba: generar no es
    comprobar, y pesar lo esperado no prueba nada.
41. **El archivo único con Estados Unidos va COMPRIMIDO: 94,8 MB contra 12,4 MB.** Los datos se
    incrustan en gzip+base64 y los descomprime el navegador con `DecompressionStream`. Medido:
    leer el archivo baja de 13,3 s a 1,1 s, la memoria de 284 MB a 131 MB, y descomprimir los
    dos juegos cuesta 5,9 s, así que el total baja de ~21 s a ~8 s. El base64 a bytes se hace
    con un bucle de `charCodeAt`, que **mide 24 ms contra 193 ms** del data URI que parece la
    vía nativa; no lo cambies por intuición. El archivo normal de 23 MB va **sin comprimir** a
    propósito: es el que se manda a terceros y comprimir le pondría de requisito un navegador
    reciente (Chrome/Edge 80, Firefox 113, Safari 16.4).

42. **El separador del CSV que escribe Excel lo decide WINDOWS, no el script.** `SaveAs` usa el
    separador de lista de la configuración regional del equipo. El script 01 lo tenía fijo en
    `;`, y el día que esa configuración del equipo pasó a `,` (9-11-2026) **se rompió en
    silencio**: `Import-Csv` devolvió una sola columna por fila, ninguna traía Latitud, las
    13.616 filas del Excel se descartaron "por coordenada" y salió un visor de 41.231 puntos
    **sin Chile, Argentina, Perú, Bolivia ni Australia**. Exit code 0, ni un aviso, y los
    entregables se generaron igual. Ahora el script detecta el separador leyendo la cabecera y
    **se detiene con un error claro** si faltan las columnas de país, latitud o longitud. Un
    fallo ruidoso es infinitamente mejor que un entregable que parece correcto.
43. **La trampa 37 mordió una segunda vez, con `TONELAJE`.** Mismo patrón: `const` de nivel
    superior declarado después del arranque, usado por `construirFiltrosFijos()` que se llama
    desde `iniciar()`. El archivo único se quedaba en "Cargando…" con los datos ya cargados y el
    visor servido funcionaba perfecto. Por eso el script 04 **ahora avisa** de toda declaración
    de nivel superior posterior al arranque, con sus nombres. Si el archivo único se cuelga, esa
    lista es el primer sitio donde mirar. Y por eso **hay que abrir el archivo único**: el visor
    servido no reproduce este fallo jamás.
44. **En MapLibre, `["zoom"]` sólo vale como entrada del `interpolate` MÁS EXTERNO de la
    propiedad.** Envolverlo en un `["*", interpolateDeZoom, factor]` para escalar el radio parece
    lo natural y es lo que tenía `radioPuntos()`, pero la especificación lo rechaza:
    `'"zoom" expression may only be used as input to a top-level "step" or "interpolate"
    expression'`. Lo grave es **cómo falla**: `setPaintProperty` descarta el valor y deja el
    anterior, sin romper nada visible, así que las casillas "Tamaño según yacimiento" y "Sólo con
    tonelaje" filtraban bien y **no cambiaban ni un píxel**. Medido: con la expresión mala los
    cuatro puntos de prueba (0,1 / 10 / 1.000 / 10.000 Mt) quedan idénticos; con el
    `interpolate` del zoom arriba y el `["*"]` dentro de cada parada dan 2, 5, 9 y 11 px de
    diámetro a zoom 3. Si en el estilo INICIAL va la expresión mala, además el mapa no termina
    de cargar nunca. Regla: el zoom arriba, la multiplicación dentro de cada parada.
45. **El panel de navegador integrado va OCULTO: `requestAnimationFrame` no dispara y MapLibre
    nunca termina de cargar ahí.** `document.hidden` es `true`, se midieron 0 frames en 500 ms,
    `map.on('load')` no llega, `mapListo` se queda en `false` y toda llamada a
    `setPaintProperty`, `setData` o `fitBounds` se salta sin ruido. O sea que **comprobar ahí
    "que el mapa funciona" no prueba absolutamente nada** sobre el dibujo; sólo sirve para leer
    el DOM, los contadores y el valor que devuelven las funciones. Para probar el mapa de verdad
    sin navegador visible: página de prueba propia que **reemplace `requestAnimationFrame` por
    `setTimeout` antes de cargar la librería**, cree el mapa con `preserveDrawingBuffer: true`,
    escuche `map.on('error')` y mida los círculos leyendo los píxeles del canvas. Así se cazó la
    trampa 44.

46. **En PowerShell los nombres de variable NO distinguen mayúsculas.** Un contador `$excl = 0`
    pisó la lista `$EXCL` de países, y a partir de ahí `$EXCL -contains 'Peru'` daba falso
    siempre. El script no falla: clasifica mal y sigue, que es peor. Pasó analizando el cruce del
    Excel de tonelaje y dio un reparto por países que no tenía sentido. Si una comparación
    "imposible" da falso, lo primero que hay que mirar es si otra variable del script se llama
    igual con otras mayúsculas.
47. **`S.base` ya era el mapa base.** Al separar el conjunto visible iba a llamar `S.base` al
    array de puntos, y eso habría roto los botones Estándar / Satélite / Topográfico sin tocarlos.
    Los nombres quedaron `S.todosBase` (lo que se ve siempre), `S.extraTon` (lo que se suma con el
    modo tonelaje) y `S.todos` (la unión, que es lo único que lee el resto del código). Antes de
    agregar un campo a `S`, buscarlo en todo `app.js`.
48. **`2>&1` sobre un ejecutable nativo mata el script aunque el comando funcione.** En
    PowerShell 5.1, redirigir el stderr de un `.exe` envuelve cada línea en un `ErrorRecord`
    (`NativeCommandError`), y con `$ErrorActionPreference = "Stop"` eso corta el script. Pasó con
    `git push 2>&1` en el script 11: **el push subió bien, el commit llegó a GitHub, y el script
    murió con código 1**. Git escribe por stderr hasta cuando todo va bien (los avisos de archivos
    grandes y la propia línea `To https://github.com/...`). Dejar que el ejecutable escriba
    directo a la consola y mirar **sólo `$LASTEXITCODE`**, guardándolo en una variable antes de
    que otra cosa lo pise.
49. **El script 04 escribe la fecha y hora DENTRO del HTML generado.** O sea que los dos
    entregables salen distintos en cada corrida aunque el visor no haya cambiado una coma. Como
    pesan 24 y 13 MB, regenerarlos a ciegas antes de cada `git commit` mete **37 MB nuevos en el
    historial cada vez**, y el historial no se achica después sin reescribirlo entero. Por eso el
    script 11 sólo los regenera si cambió algo que va adentro de ellos: mira si hay cambios sin
    guardar en `visor/` o en los datos, y si el último commit que tocó esas entradas es más nuevo
    que el que tocó los `.html`.

## Decisiones de diseño que hay que respetar

- **Nunca afirmar como hecho algo que no consta.** Si un dato es ambiguo (como `Con Mina`), se
  muestra tal cual con su etiqueta honesta, no se interpreta. Esto es un requisito explícito del
  usuario y aplica sobre todo a entregables que verán terceros.
- **El visor SÍ se publica, desde el 2026-11-16.** Está en
  <https://leforlyl.github.io/visor-yacimientos/>, repositorio público. Antes esta nota decía lo
  contrario (uso interno, nunca público) y eso ya no rige: el usuario decidió publicarlo porque
  **los datos son todos de fuentes públicas**. Ojo con el matiz: esa es su decisión, no una
  verificación de los términos de redistribución de cada servicio geológico. **No volver a
  plantearlo**, ya se le advirtió una vez antes de subir.
- **Después de tocar el visor hay que correr el script 11.** Nada se actualiza solo: los dos
  `.html` son una copia congelada y GitHub Pages no ve nada hasta que haya commit y push. El
  script 11 hace las tres cosas en el orden correcto. El archivo único del script 04 sigue
  existiendo para quien necesite mandar un archivo en vez de un enlace.
- **El archivo que se le manda al jefe va SIEMPRE completo, con los once países.** El script 04
  acepta `-Pais` y `-Fuente` para copias livianas, pero no se usan para ese entregable.
- **Deduplicación: sólo dentro de una misma fuente, y sólo con tres coincidencias.** La regla
  está en la sección `4d` del script 01: misma `fuente`, mismo nombre normalizado, a menos de
  `$UMBRAL_M` (500 m) y **la misma firma de sustancias**. Si el nombre coincide pero la
  sustancia no, **se dejan los dos**: pueden ser dos ocurrencias distintas en el mismo sitio.
  Los nombres genéricos (`$GENERICO`) y los de 4 caracteres o menos no sirven para emparejar.
  Todo lo quitado se lista en `calidad.json` con su id, su reemplazo y la distancia.
  **No subas el umbral ni relajes la condición de sustancia sin preguntar.**
- **Color del mapa: sólo tres tonos categóricos más gris.** Vienen de la paleta de referencia de
  la skill `dataviz` (`#2a78d6` / `#eb6834` / `#1baf7a`, con sus pasos oscuros
  `#3987e5` / `#d95926` / `#199e70`). Son los únicos slots documentados como válidos para
  *todos* los pares en daltonismo. `mixto` comparte el azul del metálico a propósito; el valor
  exacto queda visible en la ficha y en el CSV. **No agregues un cuarto color sin validar.**
- **Los gráficos son de serie única**, HTML y CSS puro, sin librería. Un solo color evita el
  problema de separación cromática por completo.
- **Una sola dependencia externa**: MapLibre GL JS 4.7.1 desde unpkg. Si se necesita uso sin
  internet, hay que vendorizarla en `lib/` (ver README del visor).
- **Mapas base sin API key**: Esri World Topo Map (estándar), Esri World Imagery (satélite) y
  OpenTopoMap. Atribución en el pie y en el mapa. CARTO se sacó porque hoy exige API key.
- **El color del punto es el PAÍS**, once tonos, y nunca es el único identificador: el país
  aparece también en las pestañas, la leyenda, la tabla y la ficha. Los puntos no se distinguen
  por fuente en el mapa, se distinguen con el filtro de fuente y en la ficha.
- **CSV: sólo ASCII.** Regla global del usuario. Aplica también al exportador del visor, que
  normaliza con un helper propio (no con `deacc()`, que además pasa a minúsculas y arruinaría
  los nombres propios). Sin tildes, sin raya/em dash, sin punto medio, y sin BOM, que con
  ASCII puro no hace falta.
- **Nada de raya/em dash en textos para humanos.** Otra regla del usuario: usar coma o paréntesis.

## Estado actual

Ver `ESTADO.md`. Resumen: el visor funciona y está probado; falta publicarlo en GitHub Pages,
decidir si se incorporan los mapas geológicos, y responder cinco preguntas de negocio.
