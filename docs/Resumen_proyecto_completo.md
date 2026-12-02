# Visor de Yacimientos: resumen del proyecto

De agosto a noviembre de 2026.

Documento de contexto, escrito en lenguaje sencillo. Sirve para dos cosas: dar el panorama
completo a quien retome el trabajo, y apoyar el informe de práctica profesional.

Las cifras que aparecen están verificadas en los archivos del proyecto. Lo pendiente y lo que
es sugerencia se dice así, no se mezcla con lo hecho.

---

## 1. De dónde partió todo

La empresa tenía un tablero de yacimientos minerales publicado en ArcGIS Online. Funcionaba,
pero dependía de una licencia para poder mantenerse, así que cada cambio quedaba atado a eso.

El encargo tuvo dos partes que se fueron encadenando:

1. Revisar una base de datos del servicio geológico de Estados Unidos (MRDS) que había llegado,
   ver qué tan buena era, qué tan actual, y cómo podía complementar la base propia.
2. Construir un visor web propio que reemplazara al tablero de ArcGIS, sin licencias, con
   mapa, indicadores, filtros, gráficos y tabla.

El resultado es una página web publicada en **<https://leforlyl.github.io/visor-yacimientos/>**,
que hoy muestra 54.718 yacimientos de 166 países, más otros 228.403 de Estados Unidos que se
cargan aparte.

---

## 2. Qué había antes de empezar: el diagnóstico de las bases

Antes de construir nada hubo que entender con qué se contaba. Esta revisión produjo dos
informes que siguen siendo la referencia del proyecto.

### La base MRDS de Estados Unidos

Son 37 tablas con 304.632 yacimientos de todo el mundo. La revisión respondió directamente la
pregunta del jefe sobre si era información actual.

**No lo es.** El propio metadato del USGS dice que desde 2011 dejaron de actualizarla de forma
sistemática. En Chile, ni un solo registro se ha modificado desde 2007, y el 88% de las fuentes
que cita son de los años 80.

Eso no la hace inútil, pero sí define para qué sirve: cobertura mundial y datos descriptivos,
no vigencia. Esa conclusión marcó todo el diseño posterior, porque explica por qué el visor
prefiere siempre el dato nacional cuando existe.

### La base propia en Excel

Son 13.614 filas en una sola hoja. El hallazgo más importante fue estructural: **no es una
base, son cinco apiladas**. Chile, Argentina, Perú, Bolivia y Australia, cada una con su propio
esquema, su propio vocabulario y sus propias columnas llenas, puestas una debajo de la otra.

Los problemas concretos que había que resolver antes de poder mostrar nada:

- **La misma columna significa cosas distintas según el país.** La columna "Recurso" contiene
  el mineral en cuatro países, pero en Perú contiene el tipo de depósito (vetas, placer,
  skarn). Cualquier filtro por mineral habría dado resultados falsos para Perú.
- **"Tipo de yacimiento" tiene dos codificaciones sin diccionario**: códigos de SERNAGEOMIN en
  Chile y números romanos en Perú. Los romanos siguen sin resolverse hasta hoy.
- **El campo "Estado" tenía 26 valores para lo que deberían ser seis categorías**, y eran
  dialectos por país. "En exploración" en Chile y "Exploracion" en Perú son lo mismo escrito
  distinto.
- **No había clave que identificara a cada yacimiento.** El nombre no sirve: hay 919 grupos de
  yacimientos distintos que comparten nombre y están a más de 5 km. "Santa Rosa" aparece 41
  veces.
- **38 columnas llamadas "Proyecto 1" a "Proyecto 38"**, de las cuales sólo 26 filas de 13.614
  tienen algo.

Varias de estas cosas no se podían arreglar sin inventar datos, así que quedaron registradas y
el visor las muestra con su aviso correspondiente. Otras se normalizaron en el proceso que arma
los datos.

---

## 3. El visor: qué es y qué tiene

Se armó una cadena de procesos que toma todas las fuentes, las normaliza, las unifica y produce
el archivo que consume la página web.

- Mapa con los yacimientos, con tres fondos distintos (estándar, satélite y topográfico).
- Indicadores arriba (cantidad, países, minerales distintos, regiones).
- Filtros combinables por continente, país, grupo, estado, mineral, fuente y tonelaje, que se
  van actualizando entre ellos y muestran cuántos puntos quedan en cada opción.
- Gráficos, tabla ordenable y paginada, ficha de detalle al hacer clic en un punto.
- Exportar a CSV, tema claro y oscuro, y funciona en pantalla chica.
- Cinco formas de colorear el mapa: por país, por grupo, por estado, por mineral principal y
  por precisión de la coordenada.

**Dos decisiones de fondo que conviene conocer:**

Los datos de cada país vienen de **una sola fuente**, nunca mezcladas. Así, si un país tiene
servicio geológico propio, se usa ese y no MRDS, que está congelada desde 2011.

El visor también se entrega como **un archivo único** que se abre con doble clic, sin necesidad
de servidor ni instalación, para poder mandárselo a alguien que no tiene nada configurado.

---

## 4. De dónde salen los datos, y por qué

### Migrar países a su servicio geológico nacional

Se buscó fuente oficial abierta para los seis países que venían de MRDS, y se encontró para
tres. El cambio fue grande:

| País | Antes (MRDS, congelada en 2011) | Ahora | Qué se ganó |
|---|---|---|---|
| Brasil | 1.998 | 19.353 | roca hospedante, morfología, alteración, provincia geológica |
| Colombia | 983 | 1.694 | hasta 5 minerales principales y secundarios, edad, y la cita bibliográfica de cada dato |
| Uruguay | 257 | 413 | clase genética, departamento, carta 1:50.000 |

Para los otros tres no hay alternativa abierta, y se dejó documentado por qué: Ecuador vende su
mapa metalogenético en PDF por 10 dólares, Paraguay publica permisos y no un inventario
geológico, y Venezuela dice en su propia documentación que hay que ir presencialmente a una
oficina.

También se separó la base propia en cinco fuentes, una por servicio geológico nacional, en vez
de aparecer todas como un único origen genérico. Con un límite que quedó dicho: el Excel no
trae ninguna columna que indique de qué servicio salió cada fila, así que la atribución es por
país.

Más adelante se incorporó MRDS para el resto del mundo. El visor pasó de 35.456 a 54.720
puntos y de 11 a 167 países, con filtro por continente. Estados Unidos va aparte, con un botón,
porque son 228.403 puntos y el 88% de toda la base: cargarlos siempre haría lento el visor para
quien sólo mira Chile.

De paso hubo que limpiar los nombres de países, porque MRDS archiva los territorios de ultramar
bajo la metrópoli y Francia aparecía en Sudamérica, Oceanía y el Caribe a la vez. Ahora
aparecen como Guayana Francesa, Nueva Caledonia, Antillas Francesas y Groenlandia.

### Duplicados

El jefe señaló que los yacimientos repetidos ensucian la visualización. Se revisó y resultó que
no hay cruce entre fuentes, porque cada país tiene exactamente una. Lo que sí había era el mismo
yacimiento cargado dos veces dentro de una misma fuente.

Se quitaron 760, con una regla estricta: misma fuente, mismo nombre, a menos de 500 metros y
**la misma sustancia**, las cuatro condiciones juntas. Se dejaron a propósito los que comparten
nombre y coordenada pero son cosas distintas (las dos "Mina Palmira" de Colombia están en el
mismo punto, pero una es de baritina y la otra de fluorita), y los nombres genéricos tipo
"Pedreira" o "Minas", que no identifican nada.

Todo lo que se quitó quedó listado en un archivo de control de calidad, con el motivo.

---

## 5. Control de las coordenadas

Llegó un comentario sobre un punto que aparecía flotando en el Pacífico frente a Ecuador. Lo
primero que se verificó fue que la coordenada equivocada viene de la fuente original, no del
proceso propio.

Al revisarlo se descubrió que el único control que existía era una caja rectangular por país, y
una caja no sirve para esto, porque el rectángulo de Chile incluye medio océano Pacífico. Se
armó un control nuevo que compara cada punto contra la línea de costa real.

Resultado: 186 de 35.456 puntos caen fuera de tierra firme, y **la mayoría no son errores**. 81
están en el borde de la costa, dentro del margen de error del mapa de referencia, 39 tienen
nombre de bahía o laguna, 37 tienen nombre de isla, y 20 son campos de petróleo y gas que están
en el mar porque son costa afuera. Sólo 9 quedaron sin explicación, y de esos al menos 4 también
resultaron ser islas.

**No se corrigió ninguno, a propósito.** No hay con qué reconstruir la coordenada correcta. El
control quedó instalado para volver a correrlo después de cada actualización.

Después, al incorporar puntos nuevos, aparecieron **diez con coordenadas equivocadas**, dos de
ellos de Australia que se veían en el océano Índico y sobre África. Esos sí se eliminaron,
porque eran puntos agregados y no datos ya publicados, pero tampoco se corrigieron. Se dejaron
a propósito dos puntos de la Isla de Navidad, que parecen fuera de lugar pero están bien,
porque es territorio australiano en el Índico.

Los puntos de la Antártida se sacaron a pedido del jefe. No se borraron del archivo de origen,
se dejaron fuera del proceso que arma el visor, así que volver a incluirlos es quitar una
palabra de una lista.

---

## 6. La clasificación de los minerales

Se encontró y corrigió un problema que afectaba a casi 600 puntos: el proceso no entendía
frases como "Compuestos de Litio", así que el Salar de Atacama quedaba sin ningún mineral
asociado. Al arreglarlo, el litio en Chile pasó de 0 a 2 registros, que son los que de verdad
hay en el Excel.

Después apareció otro tipo de caso: minerales cuyo nombre no contiene el elemento, así que
ningún patrón los deduce. El más llamativo, 85 puntos de scheelita sin tungsteno, siendo que la
scheelita es la mena principal de tungsteno.

Y una decisión de criterio que vale la pena mencionar: **las gemas no se mapean a su elemento
químico**. Poner boro en una turmalina o berilio en una esmeralda diría que ahí se produce boro
o berilio, y es falso. Se explotan como piedra. Se creó una categoría propia para ellas, junto
con otros minerales industriales que sí se transan pero no son un elemento, como el grafito, el
talco o el yeso.

---

## 7. El cruce de nombres con MRDS, que no funcionó

Se pidió emparejar cada punto del visor con el yacimiento más cercano de MRDS que compartiera
mineral, para traer el nombre. **Se programó, se midió, y hubo que decir que el criterio no
sirve.**

La forma de saberlo: si el método estuviera encontrando el mismo yacimiento, achicar el radio de
búsqueda debería subir la coincidencia de nombres. No sube. Y las distancias se apilan contra el
límite, que es la señal de estar emparejando con el vecino y no con el mismo.

La causa estaba documentada desde el diagnóstico: MRDS tiene error de posición de cientos de
metros a kilómetros, y en un distrito minero hay muchos yacimientos del mismo mineral dentro de
un kilómetro. No existe distancia que separe "el mismo" de "el de al lado". Hubo casos de
nombres intercambiados entre yacimientos reales.

Se publicaron sólo los 1.332 pares confirmados, los que además coinciden en nombre. Los otros
1.907 quedaron en un archivo de revisión con el motivo de descarte. Publicarlos habría
significado ponerle el nombre equivocado a yacimientos reales en algo que ve el jefe.

---

## 8. El boro y el litio

Se pidió revisar los yacimientos de boro que están en salares e investigar si también tienen
litio. De los 33 puntos con boro, 24 están en algo con nombre de salar o laguna, y 20 de esos no
tienen ningún registro de litio a 25 kilómetros en nuestra base.

Se verificó que no es un problema de procesamiento propio: en la capa original, Pedernales y
Ascotán traen "Compuestos de Boro" y los demás campos de recurso vacíos.

**Lo que no se puede afirmar es que esos salares no tengan litio.** Lo único verificable es que
nuestra base no lo registra, que es distinto. Responder la pregunta de verdad requiere una
fuente de química de salmueras que el proyecto no tiene, así que el tema sigue abierto.

---

## 9. El tonelaje

El jefe pidió que los yacimientos se vieran de distinto tamaño en el mapa según cuánto mineral
tienen. Fue el tema más largo del proyecto, y el que más trabajo de revisión de datos exigió.

### El filtro de tamaño no funcionaba

Todos los puntos se veían iguales, por una instrucción que la librería del mapa rechazaba en
silencio, sin dar ningún error visible. Se corrigió y se comprobó midiendo los círculos
realmente dibujados en pantalla: un yacimiento de 0,1 millones de toneladas se dibuja de 2
píxeles y uno de 10.000 millones de toneladas, de 11. Antes todos medían lo mismo.

De paso apareció que una casilla anterior, "Tamaño según yacimiento", tenía el mismo defecto y
**nunca había funcionado** desde que se creó. Se eliminó.

### Por qué aparecían 2.802 yacimientos y no 6.265

El Excel de tonelaje trae 6.265 yacimientos, pero en el visor sólo aparecían 2.802 con ese dato.
Se revisó y la diferencia quedó completamente explicada:

(Después de los arreglos que se describen más abajo la cifra subió a **2.911**, que es la que
tiene el visor hoy. Las 2.802 son el punto de partida de esta revisión.)

| Situación | Cantidad |
|---|---|
| Filas que no se pueden usar (unidades que no son masa de mineral) | 86 |
| Están en el visor y ahora muestran su tonelaje | 3.879 |
| Son de países donde el visor no usa MRDS, porque ya tiene fuente nacional | 1.806 |
| Son registros duplicados del mismo yacimiento | 486 |
| Sin explicación | 8 |

El caso de los 1.806 es de diseño, no un error: esos yacimientos sí están en el visor, pero con
el registro de su servicio geológico nacional, que no trae tonelaje. Consecuencia práctica que
conviene saber: filtrar por tonelaje y Chile a la vez da cero.

Además se descubrió que 379 yacimientos tenían el dato y no lo mostraban, por una diferencia de
código interno entre dos tablas. Se corrigió en el origen del proceso.

También se agregaron **1.719 puntos que sólo aparecen al activar el filtro**, y que mientras
está apagado no existen para el visor. Se hizo así porque muchos son el mismo yacimiento que ya
está, con una coordenada menos precisa, y cargarlos siempre los duplicaría visualmente.

### Tres cosas que hay que decir siempre de estas cifras

1. **Son históricas, no son reservas actuales.** El 80% es de entre 1970 y 1999, y sólo 99 filas
   de 6.265 son del año 2000 en adelante. Por eso el visor muestra siempre el año junto al
   número, por ejemplo "50 Mt (1982)".
2. **Hay valores imposibles.** La cifra mayor declara 2.900.000 millones de toneladas, y 284
   filas superan las 10.000, que es el orden del yacimiento más grande que se conoce.
3. **Las unidades no son todas iguales.** La mayoría está en millones de toneladas de mineral,
   pero hay filas en kilos de metal, en barriles y en litros de solución. Se usan sólo las de
   masa de mineral, porque mezclarlas sería inventar una equivalencia.

### La búsqueda de bases externas más actualizadas

La conclusión honesta es que **no existe una base gratuita, mundial, georreferenciada y actual
con tonelaje por yacimiento**. La más nueva y grande que se encontró (ICMM, de septiembre de
2025) no publica el tonelaje en su versión abierta. Lo que sí tiene tonelaje actualizado es
comercial y se paga.

Lo que sí se consiguió abierto fueron **siete bases del servicio geológico de Estados Unidos**,
una por tipo de yacimiento, con 2.874 yacimientos con tonelaje entre todas. También se intentó
bajar la base australiana OZMIN, pero el archivo publicado resultó tener sólo depósitos de
carbón de 2012 y no la base completa. Se descartó y quedó anotado.

### El cruce, y lo que reveló

Se compararon esos 2.874 yacimientos contra los 284.840 puntos del visor, por ubicación (a menos
de 2 kilómetros) y por nombre. El resultado quedó en un archivo para revisar, **sin tocar el
visor**:

| Qué se encontró | Cuántos |
|---|---|
| Tenemos el punto, está sin tonelaje y la fuente externa lo tiene | 621 (286 con el nombre idéntico) |
| Tenemos el punto y ya tiene tonelaje, así que se pueden comparar | 256 |
| No tenemos ningún punto cerca | 1.597 |
| Hay un punto cerca pero el nombre no coincide | 400 |

De los 254 que se pudieron comparar de verdad:

| Qué tan parecidos son los dos números | Casos |
|---|---|
| Coinciden, mismo orden de magnitud | 110 |
| La fuente externa es diez veces mayor | 63 |
| **El nuestro es mil veces mayor** | **29** |
| El nuestro es cien veces mayor | 20 |
| Otros | 32 |

Los 29 no están mal al azar: están mal por un factor de mil exacto, que es la firma típica de un
**error de unidades**, confundir toneladas con miles de toneladas.

| Yacimiento | Fuente externa | Nuestro dato |
|---|---|---|
| Río Tinto, España | 334 Mt | 231.000 Mt |
| Viscaria, Suecia | 30 Mt | 30.000 Mt |
| Sotiel, España | 75 Mt | 41.000 Mt |
| Lyon Lake, Canadá | 3,7 Mt | 3.660 Mt |

Y falla al revés también, con cifras demasiado bajas: Escondida aparece con 662 Mt cuando la
fuente externa dice 11.158, y Quebrada Blanca con 77 contra 1.090.

Antes de este cruce la sospecha de que había cifras exageradas existía, pero se apoyaba en un
criterio propio débil ("más de 10.000 Mt parece mucho"), que no sirve porque hay yacimientos
reales que superan esa cifra, como Chuquicamata y El Teniente. Ahora el problema está
contrastado contra una fuente independiente, que es muy distinto.

**Nada se cargó al visor.** La recomendación entregada, todavía sin decidir, fue empezar por los
286 que calzan por nombre exacto y están sin tonelaje, que es el grupo de menor riesgo, y usar
los 256 de comparación como lista de auditoría del dato que ya tenemos, no como reemplazo.

---

## 10. El campo "Estado" 

El jefe pidió revisar el campo "Estado" porque se leía raro. Al revisarlo quedó claro por qué:
**mezcla dos preguntas distintas**.

- **Estado operativo de verdad** (unos 20.700 puntos): Producción, Paralizado, Exploración,
  Explotación antigua, Cierre, Desarrollo.
- **Tipo de sitio, que no es un estado** (unos 26.600): Ocurrencia, No explotado, Con mina sin
  detalle, Minería artesanal, Planta de proceso.

Se propuso separar el campo en dos y **se decidió no hacerlo**, sólo arreglar dos defectos
concretos, que quedaron corregidos y comprobados:

1. Los yacimientos que MRDS marca como "productor pasado" caían en "Paralizado", cuando existe
   la categoría "Explotación antigua", que es exactamente eso. Eran 3.769 puntos, y era
   incoherente porque el mismo concepto en los datos colombianos sí iba a "Explotación antigua".
   Corregido: esa categoría pasó de 385 a 4.154 puntos.
2. Los puntos de MRDS no guardaban el texto original del estado, a diferencia de todas las demás
   fuentes, así que no se podía auditar su clasificación. Ahora los 20.476 lo guardan.

---

## 11. Cómo está el visor hoy, en números

| | |
|---|---|
| Puntos en el archivo principal | 54.718 |
| Puntos de Estados Unidos, aparte | 228.403 |
| Puntos ocultos que sólo salen con el filtro de tonelaje | 1.719 |
| Países | 166 (167 con Estados Unidos cargado) |
| Minerales distintos | 64 |
| Fuentes de datos, que no se mezclan entre sí | 9 |
| Yacimientos con tonelaje declarado | 2.911 |
| Yacimientos con nivel de tamaño 1 a 5 | 11.196 |

**Las nueve fuentes:**

| Fuente | País | Puntos |
|---|---|---|
| Serviço Geológico do Brasil | Brasil | 18.675 |
| SERNAGEOMIN | Chile | 7.227 |
| SEGEMAR | Argentina | 3.384 |
| INGEMMET | Perú | 1.777 |
| Servicio Geológico Colombiano | Colombia | 1.690 |
| MRDS (USGS) | Ecuador, Venezuela, Paraguay y el resto del mundo | 1.214 más los mundiales |
| SERGEOMIN | Bolivia | 874 |
| DINAMIGE | Uruguay | 390 |
| Geoscience Australia | Australia | 225 |

**Los dos archivos que se entregan:**

| Archivo | Peso | Puntos |
|---|---|---|
| `Visor_Yacimientos.html` | 24,61 MB | 54.718 |
| `Visor_Yacimientos_Mundial.html` | 12,89 MB | 283.121 |

El mundial pesa menos aunque tiene cinco veces más datos, porque los lleva comprimidos por
dentro. A cambio tarda unos segundos más en abrir y necesita un navegador reciente.

---

## 12. Lo que queda pendiente

| Prioridad | Tarea | Por qué no está hecho |
|---|---|---|
| Alta | Limpiar los puntos de Estados Unidos | Son 228.403 y hay que separar los que son depósitos de los que no. Pedido del jefe |
| Alta | Decidir qué hacer con el cruce de bases externas | La recomendación está entregada, falta la decisión |
| Alta | Meter los mapas geológicos al visor | Bloqueado por los datos y las herramientas, no por el programa |
| Media | Boro, litio y la empresa derivada de SQM | Requiere una fuente de análisis de salmueras que el proyecto no tiene |
| Media | Decidir si se recorta Brasil | Son 18.675 puntos, el 34% del visor, y se amontonan en el mapa. Recortar significa descartar datos reales |
| Media | Saneamiento del Excel de origen | Hay un plan de 12 pasos en el informe de revisión |

**Sobre los mapas geológicos**, que es lo único de la primera lista del jefe que sigue abierto:
en total son 322.803 polígonos. El archivo de Perú se exportó corrupto y pesa 1,1 GB sin servir,
y el de Australia nunca se exportó. Además, con esa cantidad de polígonos no basta con cargarlos
como están, hay que convertirlos a un formato de mapa por teselas, y la herramienta estándar
para eso no funciona en este equipo sin instalar una capa de compatibilidad.

---

## 13. Herramientas y forma de trabajo

### Con qué está hecho

Todo el proyecto usa herramientas gratuitas y sin licencia, que era uno de los motivos del
encargo:

| Para qué | Herramienta |
|---|---|
| Procesar y unir las fuentes | PowerShell, que ya viene en Windows |
| Las partes pesadas del proceso | C# compilado dentro de los mismos scripts, porque PowerShell solo era muy lento |
| El mapa | MapLibre GL JS, librería de mapas de código abierto |
| El visor | HTML, CSS y JavaScript sin frameworks |
| Los datos | GeoJSON, formato estándar de datos geográficos |

No se usó Python ni Node.js porque **no estaban instalados en el equipo** y no se quiso depender
de instalar nada. Esa restricción condicionó varias decisiones técnicas.

### Se trabajó con asistencia de inteligencia artificial

El desarrollo se hizo con **Claude Code (Anthropic)**, un asistente de IA que trabaja sobre los
archivos del proyecto desde la terminal. Conviene dejarlo dicho con claridad, y también cómo se
repartió el trabajo, porque no es lo mismo.

**Lo que hizo la herramienta de IA:**

- Escribir el código: los diez scripts de procesamiento, el visor completo y los informes.
- Analizar los datos y cuantificar: contar, cruzar, medir distancias, detectar inconsistencias.
- Documentar cada decisión y dejar registrado lo que se descartaba.

**Lo que no hizo, y es la parte que define el resultado:**

- **Las decisiones fueron todas humanas.** Qué países migrar, qué hacer con los duplicados, si
  separar el campo "Estado" en dos, si borrar o conservar los puntos con coordenada dudosa, si
  recortar Brasil, qué mostrarle al jefe. En varios casos la recomendación de la herramienta fue
  una y la decisión fue otra.
- **El criterio geológico y minero lo puso la persona.** Qué fuente es mejor para cada país, qué
  significa que un yacimiento esté "con mina", por qué una gema no es una mena, qué diferencia
  hay entre recurso y reserva.
- **La detección de errores en el visor fue humana.** El defecto más importante de todo el
  proyecto, el filtro de tamaño que no funcionaba, lo encontró la persona mirando el mapa, no la
  herramienta. Lo mismo con los dos puntos de Australia que estaban fuera del continente.

Ese último punto es el más relevante para entender cómo se trabajó. La herramienta había dado
por buena su propia verificación del mapa, y estaba equivocada: el entorno donde la hacía no
llegaba a dibujar la página, así que comprobaba que "no había error" y no que funcionara. Hizo
falta que una persona abriera el visor de verdad para que el problema apareciera.

El proyecto además tiene instrucciones explícitas escritas por la persona para acotar cómo
trabaja la herramienta, entre ellas una regla central: **no afirmar como hecho nada que no esté
verificado**, y entregar las mejoras o supuestos siempre marcados como propuesta, para que la
decisión la tome la persona. Eso es lo que explica el criterio de la sección siguiente.

---

## 14. El criterio de trabajo

Hay una regla que se aplicó de forma consistente y que explica varias decisiones que de otro
modo parecerían incompletas:

**Nunca se corrige un dato inventando el valor correcto.**

Cuando apareció una coordenada equivocada, se descartó el punto o se dejó marcado, pero no se
movió a donde "debería" estar. Cuando apareció un tonelaje imposible, se marcó para auditar, no
se borró ni se cambió. Cuando el cruce de nombres dio un resultado dudoso, se publicaron sólo
los casos confirmados y el resto quedó en un archivo de revisión con el motivo de cada descarte.

La razón es que es un entregable que otras personas usan para tomar decisiones. Poner el nombre
equivocado en un yacimiento real, o una cifra inventada, es peor que dejar el campo vacío
diciendo que no se sabe.

Dos consecuencias prácticas de esa regla, que se ven en todo el proyecto:

- **Todo lo que se descarta queda registrado** en un archivo de control de calidad, nunca se
  pierde en silencio.
- **Cuando un método no funciona, se dice que no funciona**, con la medición que lo demuestra,
  en vez de entregar igual el resultado. Pasó con el cruce de nombres y con el filtro de tamaño,
  y en los dos casos lo que se entregó fue mejor por eso.
