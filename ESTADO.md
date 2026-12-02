# Estado del proyecto

Última actualización: 2026-10-14.

## Hecho

| | |
|---|---|
| ✅ | **Diagnóstico de MRDS** (USGS). 37 tablas perfiladas completas. Ver `docs/Revision_MRDS.md`. |
| ✅ | **Diagnóstico de la base propia.** 13.614 filas x 56 columnas. Ver `docs/Revision_BD_Yacimientos.md`. |
| ✅ | **Ingeniería inversa del dashboard de ArcGIS.** Definición completa en `datos_origen/arcgis_definiciones/`. |
| ✅ | **Pipeline de datos.** `scripts/01_generar_datos.ps1` une nueve fuentes en un GeoJSON. 35.456 puntos publicados. |
| ✅ | **Visor funcionando.** Mapa, KPIs, filtros combinables con conteo facetado, gráficos, tabla ordenable y paginada, ficha de detalle, exportar CSV, tema claro/oscuro, responsive. |
| ✅ | **Respaldo de las 7 capas de puntos de ArcGIS** a GeoJSON, con sus esquemas de campos. |
| ✅ | **Búsqueda de fuentes oficiales para los seis países de MRDS** (octubre 2026). Se probó servicio por servicio; el resultado está más abajo. |
| ✅ | **Brasil, Colombia y Uruguay migrados a su servicio geológico nacional.** `scripts/05_descargar_fuentes_oficiales.ps1`. |
| ✅ | **La compilación propia abierta en cinco fuentes** (2026-10-14), una por servicio geológico nacional, en vez de un solo `geoinnova`. Son nueve fuentes en total. |
| ✅ | **Antártida fuera** (2026-11-10). Pedido del jefe. `Antarctica` entró a `$EXCLUIDOS` en el script 07, así que no se borra del origen: volver a meterla es quitar una palabra de esa lista. Verificado sobre los archivos publicados: **0 puntos bajo los 60° S**. |

## Las fuentes, y por qué cada una

| Fuente | País | Puntos | Vigencia |
|---|---|---|---|
| `sgb` | Brasil | **18.675** | servicio vivo |
| `sernageomin` | Chile | **7.227** | del Excel. **Año de descarga no registrado** |
| `segemar` | Argentina | **3.384** | del Excel. **Año de descarga no registrado** |
| `ingemmet` | Perú | **1.777** | del Excel. **Año de descarga no registrado** |
| `sgc` | Colombia | **1.690** | Mapa Metalogénico, edición 2022 |
| `mrds` | Ecuador · Venezuela · Paraguay | **1.214** | **congelada en 2011** |
| `sergeomin` | Bolivia | **874** | del Excel. **Año de descarga no registrado** |
| `dinamige` | Uruguay | **390** | cobertura GeoMinera |
| `geoscience_au` | Australia | **225** | del Excel. **Año de descarga no registrado** |

Las cinco "del Excel" eran una sola fuente `geoinnova` hasta el 2026-10-14. Se abrieron por
servicio geológico porque el dato es de ellos. **Ojo con un límite real**: el Excel no trae
ninguna columna que diga de qué servicio salió cada fila, así que la atribución es **por país**,
apoyada en lo que confirmó el usuario el 2026-10-11. El diccionario está en `$EXCEL_FUENTE`
dentro del script 01, y una fila de país no reconocido se queda con la etiqueta vieja
`geoinnova` en vez de inventarle un servicio.

**Total: 35.456 puntos**, después de quitar 760 duplicados internos (ver abajo).

### Lo que se ganó al migrar

| País | Antes (MRDS) | Ahora | |
|---|---|---|---|
| Brasil | 1.998 | **19.353** | roca hospedante, encajante, morfología, alteración, provincia geológica, método de la coordenada |
| Colombia | 983 | **1.694** | hasta 5 minerales principales y 5 secundarios, ganga, alteraciones, edad, roca huésped y **la cita bibliográfica de cada dato** |
| Uruguay | 257 | **413** | clase genética, departamento, carta 1:50.000. Casi todo no metálico: sólo 5 filas de "Metales y Energéticos" |

### Por qué tres países siguen en MRDS

Se buscó alternativa para los seis y para estos tres no la hay abierta:

- **Ecuador.** El Mapa Metalogenético del IIGE (edición 2019) tiene 157 depósitos y se vende en
  PDF/TIFF por USD 10. No hay descarga abierta. El geovisor de ARCERNNR no respondió. Nota
  incómoda: MRDS tiene 577 puntos de Ecuador, más que el mapa oficial, aunque viejos.
- **Paraguay.** El Viceministerio de Minas y Energía publica en ArcGIS Online concesiones (3),
  permisos (37), solicitudes (122), canteras (152) y geología (61 polígonos). Las canteras son
  un registro de permisos, no un inventario geológico. Los mapas del sitio son imágenes PNG.
- **Venezuela.** INGEOMIN no publica datos en línea; su propia documentación dice que hay que
  ir a una oficina. El hub de la Academia Nacional de Ingeniería no tiene capas de yacimientos.

## Duplicados

**No hay solape entre fuentes**: cada país tiene exactamente una. Lo que se limpia es el mismo
depósito cargado dos veces **dentro** de un mismo origen.

Regla (sección `4d` del script 01): misma fuente, mismo nombre, a menos de 500 m y **la misma
sustancia**. Las tres condiciones juntas. Se quitaron **760**:

| Fuente | Quitados | | Distancia | Casos |
|---|---|---|---|---|
| SGB (Brasil) | 678 | | misma coordenada exacta | 109 |
| Compilación propia | 53 | | menos de 100 m | 150 |
| DINAMIGE | 22 | | entre 100 y 500 m | 501 |
| SGC | 4 | | | |
| MRDS | 3 | | | |

**Lo que se dejó a propósito**, aunque comparta nombre y coordenada:

- Sustancia distinta. Las dos "Mina Palmira" de Colombia están en la misma coordenada, pero una
  es de baritina y la otra de fluorita. Son dos cosas distintas.
- Nombres genéricos ("Pedreira", "Minas", "Lavra"). No identifican nada.

Todo lo quitado queda en `calidad.json` con su id, el id del que se quedó, la distancia y el
recurso.

**Medición de densidad, por si vuelve el tema del ruido visual:** los puntos están bien
repartidos, 13.749 celdas de ~11 km ocupadas y sólo **7 celdas** con 50 o más puntos. Quitar
duplicados no cambia lo que se ve. Si el visor se siente cargado, la palanca es la cantidad:
Brasil solo aporta el 53%. Opciones medidas: sacar los garimpos (-5.010), dejar sólo
"Depósito" (-6.537), o las dos.

## Comentarios de revisión (2026-10-19)

Tres observaciones externas sobre el visor, y qué se hizo con cada una:

| Comentario | Qué resultó ser | Estado |
|---|---|---|
| "No se ven depósitos de Li en Chile" | Cierto. Había 139 puntos con Li y **ninguno en Chile** | Arreglado |
| "En Salar de Atacama no aparecen los commodities, sólo Minería No Metálica" | **El mismo problema.** El Salar de Atacama sí está, con 5 registros, y dos dicen `Compuestos de Litio`. Esa frase no se traducía a `Li`, así que el punto quedaba sin ningún commodity | Arreglado |
| "Generar opciones para cambiar el color, no sólo por país" | Función que no existía | Hecho: selector con 4 modos |

**La causa de los dos primeros era una sola:** el script no entendía las frases
`"<forma química> de <elemento>"`. Lo arregla `Simbolo-DeFrase`. Afectaba a ~590 puntos de
todas las fuentes, no sólo a Chile. Ojo con lo que **no** cambió: el `grupo` sigue siendo el que
dice el origen, así que el Salar de Atacama se mantiene como no metálico (SERNAGEOMIN lo
clasifica RMI). Lo único que se agrega es de qué elemento se trata.

**Límite de cobertura que esto NO arregla:** el Excel sólo trae **2 registros de litio para
Chile**, los dos del Salar de Atacama. Maricunga y Pedernales están, pero anotados como
`Compuestos de Boro`. Si se espera ver más litio chileno, falta en el origen, no en el visor.

Lo que ganó cada elemento que antes se perdía: Ba 394 · P 384 · Al 316 · Ca 281 · S 160 ·
Na 54 · B 33 · K 22 · **Li 148 (2 en Chile, antes 0)**. En total 592 puntos que antes no tenían
ningún commodity ahora sí.

### Segunda tanda: minerales de mena (2026-10-20)

Al preguntar el usuario si la estandarización ya estaba lista, se revisó de nuevo y apareció
**otra clase de caso**: minerales cuyo nombre no contiene el elemento, así que ningún patrón los
deduce. El más llamativo, **`Scheelita` con 85 puntos sin tungsteno** (CaWO₄ es LA mena de W).

Se mapearon sólo los inequívocos, en `$ALIAS_FRASE`: scheelita y wolframita → W · magnesita → Mg ·
fluorita → F · rutilo e ilmenita → Ti · apatita → P · celestina → Sr · hematita y magnetita → Fe ·
espodumênio → Li. Más casiterita, galena, cinabrio, cromita y molibdenita, que hoy no aparecen
pero son del mismo tipo. Resultado: W 589→681 · Ti 192→220 · F 86→126 · Mg 0→57 · Sr 0→2.

| Lo que queda abierto | Puntos | Por qué no se decidió solo |
|---|---|---|
| **Gemas**: turmalina, granada, crisoberilo, esmeralda, água marinha, morganita, topacio | ~200 | Se explotan **como piedra**, no como mena. Poner B en una turmalina o Be en una esmeralda diría que ahí se produce boro o berilio, y es falso |
| **`Magnesite` de MRDS** | 7 | MRDS lo tiene **a propósito** en la lista de industriales desde el diagnóstico original. Queda inconsistente con magnesita→Mg de las otras fuentes |
| **¿La scheelita debería ser metálica?** | ~130 | El `grupo` sigue siendo el del origen. En el Salar de Atacama eso se justifica (SERNAGEOMIN lo marca RMI), pero en Brasil **no hay clasificación del origen que respetar**: ese "no metálico" lo deduce el propio script |
| **`Fluorita` de DINAMIGE** | 1 | Ya arreglado en el script (le faltaba `Unir-Simbolos`), pero **no regenerado**: no vale 29 minutos por un punto. Entra en la próxima corrida |

**Lo que se rompió en el camino, y cómo:** la primera corrida dejó `commodities` como texto
(`"Li"`) en vez de lista (`["Li"]`) en 12.018 registros, porque en PowerShell una función que
devuelve un array de un solo elemento lo desenvuelve. Está anotado en `CLAUDE.md` entre las
trampas del entorno. Se arregló con `return ,@(...)` y se corrigió el archivo ya generado sin
repetir los 29 minutos, porque el contenido estaba bien y lo único malo era la forma.

## Puntos en el mar (2026-10-21)

Un comentario externo señaló **`MR-10063748`, "Isla De La Plata"**, que aparece flotando en el
Pacífico frente a Ecuador. Lo primero verificado: **el CSV de MRDS trae exactamente
`-1,27557 / -81,00818`**, o sea que el error viene del origen y no del pipeline.

Al revisarlo se descubrió que **el único control de coordenadas que existía era una caja
rectangular por país**, y una caja no sirve para esto: el rectángulo de Chile incluye medio
Pacífico. Se agregó `scripts/06_revisar_costa.ps1`, que hace el test real punto-dentro-de-polígono
contra la línea de costa de Natural Earth 1:10m. Corre en ~25 s sobre los 35.456 puntos y **no
modifica nada**: escribe `docs/perfiles/revision_costa.csv`.

Resultado: **186 de 35.456 puntos caen fuera de tierra firme**, y la mayoría **no son errores**.

| Clasificación | Puntos | Qué significa |
|---|---|---|
| `borde de costa` | 81 | A menos de 1.500 m. Cabe entero en el error de la capa de referencia |
| `nombre de cuerpo de agua` | 39 | Bahía, laguna, canal, seno. Los mapeó así el propio origen |
| `nombre de isla` | 37 | El nombre dice isla, y la capa 1:10m no trae islas chicas |
| `hidrocarburo costa afuera` | 20 | Campos de petróleo y gas. **Están en el mar porque son costa afuera** |
| `REVISAR` | 9 | Sin explicación |

De los 9 sin explicación, **al menos 4 son falsos positivos que la regla del nombre no atrapó**:
`AR-00300 Gneis Martín García` (Isla Martín García), `SGB-49890 Itacupim` (Ilha de Itacupim),
`SGB-17809 Ne de Madre de Deus` (isla de la bahía) y `SGB-56213 Furo da Marinha` (un furo es un
canal). Los que sí parecen error de coordenada son **`AU-00025 Kanmantoo` (20,7 km),
`SGB-63736 Tijucas` (8,5 km) y `SGB-73363 Meio de Área` (4,4 km)**.

**Nada se corrigió, y es a propósito.** Mismo criterio que la ficha 315 de Uruguay: no hay con qué
reconstruir la coordenada. Se verificó que el Excel **no tiene columnas UTM** (de la 19 a la 56 son
todas `Proyecto N`), así que el registro no contiene coordenada alternativa. Moverlos sería
inventar y borrarlos a ciegas se llevaría los campos costa afuera, que son reales.

> **Decisión del usuario (2026-10-21): dejar los datos como están.** No se marca ni se descarta
> nada en el visor. El script 06 queda como control permanente, para volver a correrlo después de
> cada regeneración y ver si aparecen puntos nuevos en el mar.

**Hallazgo aparte, en el Excel propio:** la celda de Kanmantoo guarda la longitud `138` entera, con
latitud `-35,05`. No es redondeo de la exportación (se comprobó: formato de celda con 5 decimales y
13.062 de 13.615 filas conservan más de 2). Hay **12 filas más con latitud y longitud de grado
entero**, ~111 km de error: 3 de Argentina (`Cantera Saqui`, `Las Tunas`, `Río de los Sauces`) y 9
de Australia (`Tomingley`, `Bluebird`, `Lady Bountiful`, `Gidgee`, `Wolfe Basin`, `Hays Creek`,
`Napier Range`, `Lady Annie`, `Coomalie`). Caen en tierra, así que no salen en el informe de costa.

Son fuente propia, o sea que se podrían arreglar en el Excel, pero **el usuario decidió dejarlas
tal cual** (2026-10-21): siguen en el visor con su `precision_m` marcando 111 km, que es lo que la
ficha ya avisa. Si alguna vez se corrigen, la lista con el número de fila está arriba.

## MRDS mundial y filtro por continente (2026-10-24)

Comentarios del jefe. De los seis, en esta tanda se cerraron el 2 y el 5, y quedó empezado el 3.

**Boro en salares (punto 2).** De los 33 puntos con boro, **24 están en algo con nombre de salar,
laguna o lago, y 20 de esos no tienen ningún registro de litio a 25 km** en nuestra base: incluye
Maricunga, Pedernales, Ascotán (×6), Surire, Cauchari, Tincalayu y Loma Blanca. Los únicos cuatro
con litio al lado son Atacama, Hombre Muerto, Llullaillaco y Diabillos. Se verificó que **no es un
problema de procesamiento nuestro**: en la capa cruda de ArcGIS, Pedernales y Ascotán traen
`RECURSO_1 = "Compuestos de Boro"` y `RECURSO_2` a `RECURSO_6` en null. La laguna viene en el dato
de SERNAGEOMIN. Afirmar que esos salares tienen litio **necesita una fuente de salmueras que no
tenemos**; lo verificable es sólo que nuestra base no lo registra.

**MRDS mundial (punto 5).** Nuevo `scripts/07_extraer_mrds_mundial.ps1`. De 304.623 sitios quedan
**248.881** tras colapsar duplicados y sacar los ocho países que ya tienen fuente propia o
nacional. El visor pasó de 35.456 a **54.720 puntos** en el archivo base, con 167 países y 56
commodities distintos (antes 49).

| Continente | Puntos |
|---|---|
| América del Sur | 36.194 |
| América del Norte | 6.032 |
| Asia | 5.054 |
| Europa | 3.193 |
| África | 2.596 |
| Caribe | 1.064 |
| Oceanía | 585 |

**Estados Unidos va aparte**, en `yacimientos_us.geojson`: 228.403 puntos y 71 MB, el 88% de MRDS.
Se carga **bajo demanda**, con el botón "+ Estados Unidos" al final de la fila de continentes
(ver más abajo, 2026-10-26).

**Lo que se arregló de paso:** MRDS escribe los países en inglés y archiva los territorios de
ultramar bajo la metrópoli, así que `France` aparecía en Sudamérica, Oceanía y el Caribe. Ahora
son Guayana Francesa (167), Nueva Caledonia (50), Antillas Francesas (42) y Groenlandia (15).

### Commodities con nombre, y cierre de la decisión de las gemas (2026-10-24)

El filtro de commodities confundía dos cosas, "elemento químico" y "commodity", y por eso se caían
minerales industriales que sí se transan. **El visor ya tenía tres commodities que no son símbolos
(`REE`, `PGE` y `Carbon`)**, así que agregar más sigue un patrón existente, no cambia el modelo.

Decidido por el usuario: entran **siete industriales** más un token único **`Gemas`**.

| Token | Base | EEUU |
|---|---|---|
| Gemas | 507 | 1.692 |
| Diamante | 505 | 45 |
| Grafito | 355 | 429 |
| Talco | 303 | 1.022 |
| Silice | 267 | 1.743 |
| Yeso | 258 | 1.370 |
| Asbesto | 202 | 670 |
| Mica | 93 | 3.896 |

**No se mapean al elemento a propósito.** El diamante y el grafito son carbono, pero se explotan
como mineral y no como mena del elemento; mapearlos a `C` sería el mismo error que ya se decidió no
cometer con la turmalina, y además mezclaría el grafito con el carbón mineral. De paso, esto cierra
la decisión de las gemas que venía abierta: ya no hay que discutir si una esmeralda "produce
berilio", porque no se mapea a ningún elemento.

Resultado: **los puntos sin commodity de las fuentes nacionales bajaron de 16.832 a 15.897**, o sea
935 ganaron clasificación, y los de MRDS con símbolo subieron de 157.632 a 166.780. Los tokens
distintos pasaron de 56 a 65.

**Arreglado de paso:** `Carbon` existía en los datos desde antes (34 puntos) pero **no tenía
etiqueta** y se mostraba pelado. Y `comTexto` habría escrito "Diamante (Diamante)", porque arma el
texto como `símbolo (nombre)`; ahora no repite cuando el token ya es el nombre.

**Lo que quedó fuera, a propósito:**

| | Puntos | Por qué |
|---|---|---|
| **Cuarzo** | ~1.100 | El texto mezcla cosas distintas: `Quartzito` es roca de construcción y `Quartzo rosa` o `hialino` son material de gema. Hay que separarlos antes |
| **Áridos** (arena, grava, granito, brita, mármol) | 12.351 | Dejarían el filtro dominado por arena y grava. Siguen visibles por `recurso_orig` y por el grupo |
| **Pirita** | 5 en MRDS | Ambigua: se explotó por azufre, no como mena de hierro |
| **N, Cl, Br, Ra** | pocos | Son elementos de verdad pero con muy poco volumen |
| **`Salgema`** | 21 | Sal gema en portugués, debería ser Na. Detectado tarde, entra en la próxima pasada |

## Color por commodity, tamaño y cruce con MRDS (2026-10-26)

### Color por commodity (punto 3 del jefe) — hecho

Modo nuevo en `MODOS_COLOR`, nueve commodities con color y el resto en gris. La paleta es un
**subconjunto de la de país**, que ya estaba validada con 11 colores: quitar colores sólo puede
quitar pares, así que el peor par de un subconjunto es por fuerza igual o mejor. No hubo que
volver a pasar el validador. Verificado: los cinco modos suman exactamente 54.720.

El commodity principal sale de `com_principal` (MRDS lo declara con `import = Primary`, 15.993
puntos) y, donde no está, del **primero de la lista**, que es el orden en que lo anotó el origen.
Eso último es un supuesto y está dicho en la nota del propio visor.

**Arreglado de paso:** las opciones del selector de color estaban escritas a mano en el HTML, así
que el modo nuevo quedaba invisible aunque estuviera programado. Ahora salen de `MODOS_COLOR`.

### Tamaño del símbolo (punto 4) — hecho, con cobertura baja

Casilla "Tamaño según yacimiento" en la barra del mapa. Escala 1 a 5 y el símbolo escala por
**área, no por radio**, porque la percepción de tamaño va con el área.

**Sólo 9.012 de 54.720 puntos (16%) declaran tamaño.** El resto queda en el tamaño normal a
propósito: un punto sin dato no debe verse ni grande ni chico.

De dónde sale, y **comprobado antes de usarlo**:

| Fuente | Cómo se une | Verificación |
|---|---|---|
| Chile | por `ID2` de la capa de ArcGIS = correlativo del id | **7.211 de 7.227 (99,8%)** calzan por nombre Y a menos de 50 m |
| Bolivia | por orden de feature | los 874 nombres calzan uno a uno |
| Australia | por orden de feature | los 225 a 0 m exactos |
| MRDS | ya venía en el dato (`tamano_dep`) | — |

**Hallazgo aparte:** los 874 puntos de Bolivia están **todos a ~403 m** de la coordenada del
Excel. Un desfase constante no es error de cruce, es diferencia de datum entre las dos fuentes.
Queda sin resolver.

Los cortes en Mt de Australia (menos de 1 = 1, 1 a 10 = 2, 10 a 100 = 3, 100 a 1.000 = 4, más = 5)
**los elegí yo, no vienen del dato**. Se guarda siempre el texto original junto al nivel.

### Cruce con MRDS (punto 1) — el criterio pedido NO funciona

Lo pedido era match por ubicación y commodity, con el nombre como resultado. **Se programó, se
midió y hay que decir que no sirve.** Sobre los 18.347 puntos cruzables:

| Radio | Matches | Nombre calza |
|---|---|---|
| 100 m | 76 | 35,5% |
| 250 m | 307 | 26,4% |
| 500 m | 1.061 | 30,5% |
| 1.000 m | 3.239 | 42,4% |

Si encontrara los mismos depósitos, **apretar el radio subiría la coincidencia. No sube.** Y las
distancias se apilan contra el límite (1.797 de 3.239 entre 600 y 1.000 m, sólo 75 bajo 100 m),
que es la firma de estar emparejando **al vecino**.

Tampoco alcanza con exigir un solo candidato: el mismo registro de MRDS termina repartido entre
varios puntos. `Jarillita` se lo llevaron cuatro (Muñequita, Jarillas, Engreída, Nueve X) y
`Carmen` dos. Y hubo intercambios: `Japonesa` quedó con "Sierra Del Jardin" mientras el verdadero
`Sierra del Jardín` quedaba con "Rebote".

**Por qué pasa:** MRDS tiene error de cientos de metros a kilómetros, ya estaba documentado en
`docs/Revision_MRDS.md`, y en un distrito minero hay muchos depósitos del mismo commodity dentro
de 1 km. No existe umbral de distancia que separe "el mismo" de "el de al lado".

**Lo que se publicó en cambio:** sólo los **1.332 confirmados**, o sea los que además calzan en
nombre normalizado y con asignación uno a uno. Los 1.907 descartados quedan en
`docs/perfiles/cruce_mrds_revisar.csv` con el motivo, para poder auditar la decisión. Es lo que
recomendaba la revisión de MRDS de agosto: nombre como confirmación y cola de revisión manual.

Publicar los otros 1.907 habría sido pegarle el nombre equivocado a un yacimiento real en un
entregable que ve el jefe.

| País | Matches publicados |
|---|---|
| Chile | 1.070 |
| Bolivia | 122 |
| Brasil | 87 |
| Colombia | 37 |
| Perú | 8 |
| Argentina | 7 |
| Australia | 1 |

### Carga bajo demanda de Estados Unidos (2026-10-26) — hecho

Botón "+ Estados Unidos · 228.403 puntos (71 MB)" al final de la fila de continentes. Al pulsarlo
se baja `yacimientos_us.geojson`, se concatena y se rehacen pestañas y filtros. Probado de punta a
punta: el visor pasa de 54.720 a **283.123 puntos** y América del Norte de 6.032 a 233.645.

**No aparece en el archivo único del script 04**, porque ese se abre con doble clic y `fetch` no
funciona sobre `file://`. Quien necesite Estados Unidos usa el visor servido por HTTP.

**Rendimiento medido con los 283.123 cargados**, memoria 106 MB:

| Acción | Tiempo |
|---|---|
| Filtrar a América del Sur | 382 ms |
| Filtrar a América del Norte | 2,6 s |
| Volver a "Todo el mundo" | 3,5 s |

Ojo con cómo leer esos números: **miden el filtrado y el DOM, no el dibujado del mapa**, porque en
este entorno MapLibre no llega a cargar. En un navegador normal hay que sumarle el `setData` de
283 mil features, así que será más lento que eso. Es tolerable para algo que se pide a mano, pero
no sería tolerable si viniera cargado por omisión, que es justo por lo que va aparte.

Detalle que puede confundir: al cargar Estados Unidos, el Caribe sube de 1.064 a 1.793 y Oceanía
de 585 a 646. No es un error, son Puerto Rico, las Islas Vírgenes, Guam y Samoa: MRDS los pone con
país "United States" y su continente real.

## Tonelaje de MRDS y filtro por tonelaje (2026-11-09)

Segunda tanda de comentarios del jefe. De los cinco, se cerró el del tonelaje.

Entra `MRDS_Tonelaje - Hoja 1.csv` (6.265 sitios de MRDS que declaran recurso) por el script 08,
cruzando por `dep_id` contra el número del id del punto (`MR-10000635` → `10000635`).

| | Antes | Ahora |
|---|---|---|
| Puntos con tonelaje | 225 (sólo Australia) | **2.802** |
| Puntos con nivel de tamaño 1-5 | 9.012 | **11.171** |
| Filtro por tonelaje | no existía | seis tramos |

**Cruce medido:** de los 6.265 del CSV cruzan **3.939 (63%)**, 2.602 con el archivo base y 1.337
más con Estados Unidos. Los 2.326 que no cruzan son sobre todo de los **ocho países que el visor
excluye de MRDS** por tener fuente propia: Perú 633, Australia 352, Bolivia 304, Chile 228,
Brasil 205. Consecuencia práctica: filtrar por tonelaje y Chile a la vez da cero, y no es un
error.

### Tres cosas de estos datos que hay que decir siempre

1. **Son cifras históricas.** El 80% del CSV es de 1970 a 1999 y sólo 99 filas de 6.265 son de
   2000 en adelante. **No son reservas actuales.** Por eso se guarda `tonelaje_anio` y el texto
   que ve el usuario lo lleva: "50 Mt (1982)".
2. **Hay valores imposibles.** El mayor declara 2.900.000 Mt y 284 filas pasan de 10.000 Mt, que
   es del orden del mayor yacimiento conocido. Contra las cifras publicadas de esos mismos
   depósitos, varios parecen estar mil veces por encima. **No se borran ni se corrigen**, no hay
   con qué: se marcan con `tonelaje_dudoso` (147 puntos en el visor) para poder auditarlos. El
   umbral es el parámetro `-MtSospechoso` del script 08.
3. **Las unidades no son homogéneas.** 6.107 filas son `mt ore`, pero hay `kg commodity`,
   `bbls`, `liters solution`. Se usan **sólo las de masa de mineral** y se descartan 86 filas:
   mezclarlas sería inventar una equivalencia.

### Filtro

Seis tramos con los **mismos cortes que la escala de tamaño del símbolo** (ver `NivelMt` en
`enriquecer.cs`), para que el filtro y el tamaño cuenten la misma historia. "Sin tonelaje
declarado" es un tramo propio y no el resto implícito, porque son 51.918 de 54.720 puntos.
Verificado: los tramos suman exactamente 54.720 y el filtro se combina bien con los demás.

**Corrección a lo que se creía:** no existía un filtro por tonelaje. Lo que había era la casilla
"Tamaño según yacimiento", que cambia el símbolo pero no filtra. Ahora están las dos cosas.

## El apartado Estado: qué se decidió (2026-11-09)

Revisado a petición del jefe. **El campo mezcla dos preguntas distintas**, y por eso se lee raro:

- **Estado operativo de verdad** (20.686 puntos): Producción, Paralizado, Exploración,
  Explotación antigua, Desarrollo, Cierre, Exploración avanzada, Abandonado, Ampliación,
  Factibilidad.
- **Tipo de sitio, que no es un estado** (26.581): Ocurrencia 6.668, No explotado 6.621, Con mina
  sin detalle 6.987, Minería artesanal 4.821, Planta de proceso 1.484.
- Más 7.442 sin información y 11 en "Otro".

**Minería artesanal** son los 4.821 puntos que el Serviço Geológico do Brasil marca como
*garimpo*: minería artesanal e informal, normalmente de oro en cauces y aluviones. **Todos son
de Brasil.** No se borran, son datos reales; el problema es que estén en el campo equivocado.

**La etiqueta decía "Garimpo (minería artesanal)" hasta el 2026-12-02**, y el usuario pidió que
quedara sólo **"Minería artesanal"**, que es como se lee hoy en el filtro, en la leyenda del
mapa y en la ficha. Lo que NO cambió: la clave interna sigue siendo `garimpo` (está en los datos
y renombrarla obligaría a regenerar sin ganar nada), y la ficha sigue mostrando la píldora
`origen: Garimpo`, que es la palabra textual de la fuente y no una etiqueta nuestra.

Se revisó si estos puntos se podían agrupar con minería artesanal de otros países y **no se
puede**: ninguna de las otras ocho fuentes la marca. Lo más parecido son 242 depósitos peruanos
de tipo `placer`, pero eso describe el tipo de depósito y no quién lo explota, así que meterlos
ahí sería inventar.

**Se propuso separar el campo en dos y el usuario decidió no hacerlo** (2026-11-09), sólo
arreglar los dos defectos encontrados. **Los dos están arreglados y regenerados (2026-11-10):**

1. **"Past Producer" de MRDS estaba mal clasificado**: iba a `paralizado` cuando existe
   `explotacion_antigua`, que es justo eso. Eran **3.769 puntos**, y era incoherente porque los
   "Productor pasado" del SGC colombiano sí iban a `explotacion_antigua`. Corregido en
   `estadoMap`, en `scripts/mrds_mundial.cs`. Medido en el archivo actual: `explotacion_antigua`
   pasó de 385 a **4.154** y `paralizado` quedó en **2.608**.
2. **Los puntos de MRDS no guardaban `estado_orig`**, al revés que todas las demás fuentes.
   Ahora sí: verificado, **20.476 de 20.476** lo traen, así que la clasificación se puede
   auditar sin volver al origen.

## Pendiente

| Prioridad | Tarea | Nota |
|---|---|---|
| **Alta** | **Limpiar puntos de Estados Unidos** | Pedido del jefe: empezar por el tonelaje y revisar los valores que más se repiten, para separar depósitos de lo que no lo es. Ya hay 1.337 puntos de EEUU con tonelaje para apoyarse. |
| Media | **Boro, litio y la empresa derivada de SQM** | Investigación externa, no está en los datos del proyecto. Hay que separar lo publicado de lo verificable en nuestra base. Ver el punto 2 de `docs/Estado_comentarios.md`. |
| **Alta** | **Decidir si se recorta Brasil** | Sólo si al mirar el visor molesta el amontonamiento. Números arriba. |
| Media | **Rendimiento del script 01** | Tarda ~29 min. Tiene barra de progreso nativa, y `scripts/ver_progreso.ps1` para seguirlo desde otra ventana. |
| Media | ~~Verificar licencias~~ | **Resuelto**: el visor es de uso interno, no público. Ojo: GitHub Pages es público, así que dejó de ser la vía recomendada. |
| Media | **Fuentes oficiales para Chile, Argentina, Perú, Bolivia y Australia** | **Cerrado por ahora**: el usuario confirmó que esos datos ya vienen de los servicios geológicos nacionales. No migrar sin que lo pida. |
| Media | **Terminar el respaldo de los mapas geológicos** | Ver aviso abajo. `scripts/03_exportar_arcgis.ps1` es reanudable. |
| **Alta** | **Mapas geológicos dentro del visor** | **Lo único que queda de la lista del jefe.** El usuario dijo que él pasa las capas (2026-10-26), así que no empezar hasta tenerlas. Inventario y bloqueo, abajo. |
| Media | **Aprovechar los campos extra de las capas de ArcGIS** | Parcialmente hecho: el tonelaje de Australia y el tamaño de Chile y Bolivia ya entran por el script 08. Quedan edad de Australia, titular y unidad minera de Perú, UTM de Bolivia. |
| Media | **Saneamiento del Excel** | Plan de 12 pasos en `docs/Revision_BD_Yacimientos.md` § 6. |
| Baja | **Rendimiento del script 01** | Tarda unos diez minutos. El cuello no es el parseo JSON (6 s para 19.353 features) sino el bucle de normalización. Se le puso barra de progreso; optimizarlo de verdad requiere sacar las llamadas a función del bucle. |

## Archivo único: dos versiones (2026-10-26)

`scripts/04_generar_html_unico.ps1` se reescribió. Ahora escribe **en flujo**, línea por línea
con un `StreamWriter`, en vez de armar el HTML entero en memoria: con 95 MB lo segundo no cabe
(el equipo tenía 1,4 GB libres y una sola operación de texto sobre 95 MB pide el doble).

| Archivo | Peso | Puntos | Para qué |
|---|---|---|---|
| `Visor_Yacimientos.html` | 24,61 MB | 54.718 | **El que se manda.** Por enlace de nube, nunca adjunto |
| `Visor_Yacimientos_Mundial.html` (`-ConEstadosUnidos`) | 12,89 MB | 283.121 | Trae Estados Unidos dentro. Va comprimido, por eso pesa menos que el otro |

Los dos llevan además 1.719 puntos que sólo aparecen al activar "Sólo con tonelaje" y que no
cuentan en las cifras de arriba (ver el script 09). El archivo mundial se llamaba
`_ConEEUU` hasta el 2026-11-10.

Medido abriendo el de 95 MB: **21 s hasta quedar usable** (13,3 de carga + 7,6 de arranque),
284 MB de memoria del navegador, y entre 0,2 y 1,0 s por cambio de continente. Generarlos tarda
15 s y 65 s. Probado servido por HTTP, **no con doble clic**, que es el uso real.

**El botón de Estados Unidos nunca aparece en el archivo único**, en ninguna de las dos
versiones. En la de 23 MB porque descargaría un segundo archivo y `file://` lo bloquea; en la de
95 MB porque los puntos ya vienen dentro y no hay nada que pedir.

El archivo único **no se regenera solo**: hay que correr el script 04 después de cada cambio, y
hay que abrirlo para comprobarlo. Ver las trampas 37, 38 y 39 de `CLAUDE.md`.

## Mapas geológicos: qué hay y qué falta (verificado 2026-10-26)

Los archivos NO están en esta carpeta, están en
`C:\Users\alefo\OneDrive\Documents\Proyecto Visor\datos_origen\arcgis\`. Acá sólo quedaron los
`_schema.json`. Se comprobó uno por uno si el GeoJSON cierra bien:

| Capa | Peso | Estado |
|---|---|---|
| Argentina | 47,2 MB | Completo |
| Chile | 34,2 MB | Completo |
| Bolivia | 10,0 MB | Completo |
| Perú | **1.146 MB** | **Corrupto.** Se cortó a media coordenada: termina en `[-69.758` |
| Australia | — | Nunca se exportó. 242.703 polígonos |

El de Perú no se puede reparar, hay que volver a exportarlo (`scripts/03_exportar_arcgis.ps1`
es reanudable) o descartarlo. Ocupa 1,15 GB sin servir para nada:

```powershell
Remove-Item "C:\Users\alefo\OneDrive\Documents\Proyecto Visor\datos_origen\arcgis\Mapa_Geologico_de_Peru.geojson"
```

**Por qué no se puede meter tal cual en el visor:** son 322.803 polígonos. El visor carga los
54.720 puntos como un GeoJSON entero en memoria, y eso con polígonos de esta escala no se
sostiene. Hace falta tesela vectorial (PMTiles o similar), y la herramienta que las genera
(`tippecanoe`) no está en el equipo ni corre en Windows sin WSL. **Eso es el bloqueo real, no el
código del visor.**

## Preguntas abiertas

1. **¿Qué significan los códigos romanos peruanos** de `Tipo de yacimiento`? (III, X, IX, VIII, VIb, VIc, IV, V, I, XI). Hoy se muestran tal cual con un aviso en la ficha.
2. **¿`Con Mina` significa "tiene labores" o "está operando"?** Son 5.857 registros chilenos. Hoy se etiqueta *Con mina (sin detalle)* y queda fuera del KPI de estado operativo. **El mismo problema aparece ahora en Brasil**: 1.207 registros que el SGB marca como `Mina` sin decir si está activa.
3. **¿De qué año es cada bloque de la compilación propia?** Ya se sabe el servicio (SERNAGEOMIN, SEGEMAR, INGEMMET, SERGEOMIN, Geoscience Australia) y así aparece en el visor, pero **no la edición ni la fecha de descarga**. Sin eso no se puede decir qué tan vigente está ninguno de los cinco, ni decidir si alguno conviene volver a bajar como se hizo con Brasil.
4. **¿Las 1.120 filas `SIN NOMBRE`** son ocurrencias reales sin nombre conocido, o registros incompletos?
5. **¿Hay que meter los mapas geológicos en el visor?**
6. **¿Qué se hace con la duplicación entre fuentes?** Hoy ninguna fuente se cruza contra otra, así que un mismo yacimiento puede salir dos veces. Es visible a propósito. Jerarquizarlas es una decisión de criterio.

## Control de calidad

Todo lo descartado queda listado en `visor/datos/calidad.json`, nunca se pierde en silencio.

**Descartes de las fuentes oficiales:**

| | |
|---|---|
| `DEP-5562` La Cumbre (Quinchía, Risaralda) | el SGC lo devuelve sin geometría |
| fichas 86, 133, 528, 586 de DINAMIGE | el shapefile trae el centinela "sin dato" en vez de coordenada |
| ficha 315 de DINAMIGE, Nueva Helvecia (Colonia) | **le falta un dígito a la coordenada Y** (`625780` donde debería ir `6257804`), así que cae en la Antártida. Es un error del origen. Se descarta y no se corrige: adivinar el dígito sería inventar el dato |

**Lo que se revisó y está bien:** los tres depósitos colombianos de San Andrés y Providencia
caen a -81,7° de longitud, fuera de la Colombia continental, pero son territorio colombiano
legítimo. La caja envolvente se abrió hasta -82 por ellos.

**Del Excel:** 74 filas descartadas por coordenada inválida (lat o lon en cero, lat = lon, o
sin dato).

**De MRDS**, las notas de revisión se conservan en el campo `nota`. El control por caja
envolvente confirmó los dos casos ya marcados como `coordenada_en_el_mar_revisar`
(`MR-10279475` Olinda en Brasil y `MR-10303931` Atlántida en Uruguay), pero **ambos
desaparecieron del visor** al migrar esos dos países a su fuente oficial.

## Cifras de referencia

- **35.456 puntos en 11 países**, de nueve fuentes que no se mezclan.
- `yacimientos.geojson` pesa ~15,7 MB (~3 a 4 MB comprimido por la red).
- Excel de origen: 13.614 filas.
- La capa de Brasil se descarga **filtrada**: de los 36.484 registros del SGB se traen los
  19.353 clasificados como depósito u ocurrencia. Quedan fuera 16.000 indicios e
  indeterminados, y 23 campos de los 35.
