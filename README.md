# Visor de Yacimientos Mineros

**<https://leforlyl.github.io/visor-yacimientos/>**

Visor y dashboard web de yacimientos minerales. Reemplaza un dashboard de ArcGIS Online por una
página estática: sin licencias, sin servidor y sin costo de mantención.

| | |
|---|---|
| Puntos en el archivo base | **54.718** |
| Puntos de Estados Unidos, que se cargan aparte | **228.403** |
| Puntos ocultos que sólo salen con el filtro de tonelaje | **1.719** |
| Países | **166** (167 con Estados Unidos cargado) |
| Commodities distintos | **64** |
| Fuentes de datos, que no se mezclan entre sí | **9** |
| Yacimientos con tonelaje declarado | **2.911** |
| Yacimientos con nivel de tamaño 1 a 5 | **11.196** |

---

## Las fuentes

Cada país tiene **una sola fuente**, así que no hay solape entre ellas.

| Fuente | País | Puntos | De dónde salió |
|---|---|---|---|
| USGS **MRDS** | Ecuador, Paraguay, Venezuela y el resto del mundo | 20.476 | volcado del USGS |
| **SGB** · Serviço Geológico do Brasil | Brasil | 18.675 | bajada del servicio |
| **SERNAGEOMIN** | Chile | 7.227 | compilación propia |
| **SEGEMAR** | Argentina | 3.384 | compilación propia |
| **INGEMMET** | Perú | 1.777 | compilación propia |
| **SGC** · Servicio Geológico Colombiano | Colombia | 1.690 | bajada del servicio |
| **SERGEOMIN** | Bolivia | 874 | compilación propia |
| **DINAMIGE** | Uruguay | 390 | bajada del servicio |
| **Geoscience Australia** | Australia | 225 | compilación propia |

Por continente, en el archivo base:

| Continente | Puntos |
|---|---|
| América del Sur | 36.194 |
| América del Norte | 6.032 |
| Asia | 5.054 |
| Europa | 3.193 |
| África | 2.596 |
| Caribe | 1.064 |
| Oceanía | 585 |

### Lo que hay que saber de estas fuentes

**MRDS está congelada.** El propio metadato del USGS dice que desde 2011 dejaron de
actualizarla de forma sistemática. En Chile ningún registro se modificó desde 2007 y el 88% de
las fuentes que cita son de los años 80. Por eso el visor usa el servicio geológico nacional
siempre que existe, y MRDS sólo donde no hay alternativa abierta. Brasil, Colombia y Uruguay
venían de MRDS y ya migraron. Ecuador, Paraguay y Venezuela siguen ahí porque no hay fuente
nacional abierta que la reemplace.

**Los cinco bloques de la compilación propia salieron de un Excel** que no registra fila por
fila de qué servicio vino cada dato: **la atribución es por país**. Tampoco está anotada la
edición ni el año de descarga, así que de esos cinco no se puede afirmar qué tan vigentes están.
Los tres "bajada del servicio" sí se descargan directo con el script 05, con fecha conocida.

**Duplicados.** Lo que se limpia es el mismo depósito cargado dos veces dentro de un mismo
origen, con una regla estricta: misma fuente, mismo nombre, a menos de 500 m y la misma
sustancia. Se quitaron 760, y cada uno queda listado con su motivo en `visor/datos/calidad.json`.
Nada se descarta en silencio.

---

## Arrancar en 1 paso

```bash
powershell -ExecutionPolicy Bypass -File scripts\02_servidor_local.ps1
```

Luego abre <http://localhost:8080/>. Para cortarlo, `Ctrl+C` en esa ventana.

> **No sirve abrir `visor/index.html` directamente.** El visor carga los datos con `fetch()` y
> el navegador lo bloquea en archivos locales. Tiene que ir por HTTP.

---

## Qué tiene el visor

- Mapa con tres fondos (estándar, satélite y topográfico).
- Indicadores arriba: cantidad, países, commodities distintos, regiones.
- Filtros combinables por continente, país, grupo, estado, commodity, fuente y tonelaje. Se
  actualizan entre ellos y muestran cuántos puntos quedan en cada opción.
- Gráficos, tabla ordenable y paginada, ficha de detalle al hacer clic en un punto.
- Exportar a CSV, tema claro y oscuro, funciona en pantalla chica.
- Cinco formas de colorear: por país, grupo, estado, commodity principal y precisión de la
  coordenada.
- Casilla **"Sólo con tonelaje (tamaño por Mt)"**: filtra a los que declaran tonelaje, los
  dibuja de tamaño proporcional y suma 1.719 puntos que el resto del tiempo están ocultos.

**Estados Unidos se carga solo al entrar a América del Norte.** Son 228.403 puntos, el 88% de
todo MRDS. No hay que pulsar nada: basta elegir ese continente y llegan. El botón sigue estando
para traerlos desde cualquier parte.

**Por qué no se cargan al arrancar.** No es por la descarga, que es barata: el servidor comprime
y `yacimientos_us.geojson` viaja en 7,6 MB aunque en disco pese 78,9. El problema es el
navegador. Medido sobre un ciclo completo de filtrado (filtrar, KPIs, conteos, regiones,
gráficos y mapa):

| Puntos cargados | Por cada cambio de filtro |
|---|---|
| 54.718 (sin Estados Unidos) | **158 ms** |
| 235.710 (sin las ocurrencias de EEUU) | 527 ms |
| 283.121 (todo) | **854 ms** |

Y eso es sólo el JavaScript, sin contar el dibujado del mapa. Como el uso normal es mirar
Sudamérica, el visor arranca liviano y sólo se pone pesado si de verdad vas a Estados Unidos.

Dato que salió de ahí y conviene no olvidar: **limpiar los puntos de Estados Unidos no arregla
la lentitud.** Botar los 47.411 marcados como ocurrencia baja de 854 a 527 ms, o sea sigue
lento. Vale la pena hacerlo por calidad del dato, que es lo que se pidió, pero no como solución
de rendimiento.

### Sobre las cifras de tonelaje

Tres cosas que conviene decir siempre, porque cambian cómo se leen:

1. **Son históricas, no son reservas actuales.** El 80% es de entre 1970 y 1999. El visor
   muestra siempre el año junto al número, por ejemplo "50 Mt (1982)".
2. **Hay valores imposibles.** Al cruzarlas contra las bases del USGS aparecieron 29 casos donde
   nuestra cifra es mil veces mayor, que es la firma de un error de unidades. No se corrigen a
   ciegas: quedan marcados para auditar.
3. **Sólo se usan las filas en masa de mineral.** Las que vienen en kilos de metal, barriles o
   litros de solución se descartan, porque mezclarlas sería inventar una equivalencia.

---

## Qué hay en cada carpeta

| Carpeta | Qué es |
|---|---|
| **`visor/`** | La aplicación. Manual propio en [visor/README.md](visor/README.md). |
| **`scripts/`** | La cadena de procesos. Detalle abajo. |
| **`datos_origen/`** | El Excel fuente, los GeoJSON de los servicios oficiales, los CSV de MRDS, las bases externas del USGS, el respaldo de las capas de ArcGIS y la definición del dashboard original. |
| **`docs/`** | Los informes de diagnóstico, el resumen del proyecto y las salidas de los perfilados. |
| **`CLAUDE.md`** | Contexto técnico y 49 trampas documentadas del entorno y los datos. **Léelo si vas a tocar código.** |
| **`ESTADO.md`** | Qué está hecho, qué falta y las decisiones abiertas. |

### Los scripts

| | Qué hace | Cuánto tarda |
|---|---|---|
| `01_generar_datos.ps1` | Une las nueve fuentes y reescribe `yacimientos.geojson` y `calidad.json` | ~29 min |
| `02_servidor_local.ps1` | Servidor HTTP mínimo para probar | |
| `03_exportar_arcgis.ps1` | Respalda las capas de ArcGIS Online a GeoJSON. Es reanudable | |
| `04_generar_html_unico.ps1` | Arma el archivo único para enviar por correo o nube | 15 s / 65 s |
| `05_descargar_fuentes_oficiales.ps1` | Baja SGB, SGC y DINAMIGE. Necesita internet | |
| `06_revisar_costa.ps1` | Control mar/tierra contra la línea de costa real. **No corrige nada**, reporta | ~25 s |
| `07_extraer_mrds_mundial.ps1` | Extrae MRDS para el mundo, excluyendo los países con fuente propia | |
| `08_enriquecer.ps1` | Agrega tonelaje y tamaño. Encadena el 09 y las dos llamadas al 04 | |
| `09_puntos_tonelaje.ps1` | Genera los 1.719 puntos que sólo salen con el filtro de tonelaje | |
| `10_cruce_externas.ps1` | Cruza las bases del USGS contra el visor. **No toca el visor**, escribe un informe | |
| `11_publicar.ps1` | Regenera los entregables, guarda el cambio y lo sube a GitHub | |

Además `enriquecer.cs` y `mrds_mundial.cs`, que son las partes pesadas en C# compilado dentro de
los scripts porque PowerShell solo era demasiado lento, y `ver_progreso.ps1` para seguir el
script 01 desde otra ventana.

---

## Publicar: el visor ya está en línea

Repositorio público en <https://github.com/leforlyl/visor-yacimientos>, servido por GitHub Pages
desde la raíz de `main`. El `index.html` de la raíz es sólo un redirector a `visor/`, y el
archivo `.nojekyll` evita que GitHub procese el sitio con Jekyll.

**Después de cambiar cualquier cosa del visor, un solo comando:**

```bash
powershell -ExecutionPolicy Bypass -File scripts\11_publicar.ps1 -Mensaje "que cambiaste"
```

Hace las tres cosas que **no se actualizan solas**, y en el único orden correcto:

| | |
|---|---|
| 1 | Regenera `Visor_Yacimientos.html` y `Visor_Yacimientos_Mundial.html`, pero **sólo si hace falta**. El script 04 les escribe la fecha adentro, así que regenerarlos sin motivo metería 37 MB al historial de git en cada publicación. |
| 2 | `git add` y `git commit` |
| 3 | `git push`. Pages se reconstruye solo, entre uno y tres minutos. |

Acepta `-SinHtml` (si vienes del script 08, que ya los regeneró) y `-SinSubir` (deja el commit
hecho sin empujarlo).

---

## Actualizar los datos

**La cadena completa**, cuando cambian los datos y no sólo la presentación:

```bash
powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1
```

```bash
powershell -ExecutionPolicy Bypass -File scripts\08_enriquecer.ps1
```

```bash
powershell -ExecutionPolicy Bypass -File scripts\11_publicar.ps1 -SinHtml -Mensaje "datos al dia"
```

El 01 lee todas las fuentes, las normaliza a un modelo común y reescribe
`visor/datos/yacimientos.geojson` y `visor/datos/calidad.json`. Necesita Excel instalado y **no
necesita internet**. Tarda unos 29 minutos e imprime por dónde va. El 08 agrega el tonelaje y el
tamaño, y ya encadena el 09 y las dos llamadas al 04, por eso el 11 va con `-SinHtml`.

**Si quieres refrescar las fuentes oficiales** (Brasil, Colombia, Uruguay), corre antes:

```bash
powershell -ExecutionPolicy Bypass -File scripts\05_descargar_fuentes_oficiales.ps1 -Rehacer
```

Sin `-Rehacer` respeta lo que ya está descargado. Con `-Solo br`, `-Solo co` o `-Solo uy` baja
uno solo. Después hay que correr el 01.

**Para sumar otro país de MRDS** basta dejar su CSV como `mrds_<pais>_unicos.csv` en
`datos_origen/mrds_paises/` y agregar el país a `$MRDS_PAIS` dentro del script 01 (nombre y caja
envolvente para el control de coordenadas). El visor arma solo las pestañas y los filtros.

**Después de cualquier regeneración conviene correr el control de costa:**

```bash
powershell -ExecutionPolicy Bypass -File scripts\06_revisar_costa.ps1
```

No modifica nada, escribe `docs/perfiles/revision_costa.csv` para ver si aparecieron puntos
nuevos cayendo en el mar.

---

## Enviárselo a alguien como archivo

Ahora que hay un enlace permanente, esto sirve sobre todo para quien no pueda abrir el sitio.

| Archivo | Peso | Puntos |
|---|---|---|
| `Visor_Yacimientos.html` | 24,61 MB | 54.718 |
| `Visor_Yacimientos_Mundial.html` | 12,89 MB | 283.121 |

```bash
powershell -ExecutionPolicy Bypass -File scripts\04_generar_html_unico.ps1
```

Genera un archivo único con el CSS, el JavaScript y los datos incrustados. Se abre con **doble
clic**, sin servidor y sin instalar nada. Necesita internet, porque la librería del mapa y las
teselas vienen de la red.

El mundial (`-ConEstadosUnidos`) pesa la mitad aunque trae cinco veces más datos, porque lleva
los datos comprimidos por dentro. A cambio tarda unos segundos más en abrir y necesita un
navegador reciente (Chrome o Edge 80, Firefox 113, Safari 16.4).

**El botón de Estados Unidos nunca aparece en el archivo único.** En el de 24 MB porque
descargaría un segundo archivo y `file://` lo bloquea; en el mundial porque los puntos ya vienen
dentro y no hay nada que pedir.

Para una copia más liviana, fíltrala:

```bash
powershell -ExecutionPolicy Bypass -File scripts\04_generar_html_unico.ps1 -Pais Chile
```

Acepta `-Pais` (el nombre tal como sale en las pestañas), `-Fuente` (`sernageomin`, `segemar`,
`ingemmet`, `sergeomin`, `geoscience_au`, `sgb`, `sgc`, `dinamige`, `mrds`) o los dos juntos. El
archivo sale con el filtro en el nombre y **el pie avisa que está filtrado**, para que nadie lo
confunda con la base completa.

El archivo lleva en el pie la fecha de generación y el aviso de que es una copia congelada.

---

## Retomar el trabajo con Claude Code

Abre **esta carpeta** como directorio de trabajo:

```bash
cd "C:\Users\alefo\OneDrive\Documents\Visor Yacimientos"
```

```bash
claude
```

Claude Code lee `CLAUDE.md` automáticamente al arrancar, así que llega con el contexto: la
estructura, el modelo de datos, las trampas de los datos y del entorno, y las decisiones de
diseño que hay que respetar. Después parte por `ESTADO.md` para ver en qué quedó.

---

## Documentación

- **[docs/Resumen_proyecto_completo.md](docs/Resumen_proyecto_completo.md)** — el proyecto
  entero en lenguaje sencillo, de agosto a noviembre de 2026: qué se hizo, qué no funcionó y
  por qué, y qué queda pendiente.
- **[docs/Revision_BD_Yacimientos.md](docs/Revision_BD_Yacimientos.md)** — análisis de la base
  propia: cobertura por país, los problemas de modelo (cinco esquemas apilados, columnas con
  doble significado, falta de clave primaria) y un plan de saneamiento en 12 pasos.
- **[docs/Revision_MRDS.md](docs/Revision_MRDS.md)** — análisis del Mineral Resources Data
  System del USGS: qué contiene, por qué está congelado, y cómo complementa la base propia sin
  contaminarla.
- **[docs/Estado_comentarios.md](docs/Estado_comentarios.md)** — en qué quedó cada comentario de
  revisión del visor.

---

## Cómo se trabaja en este proyecto

Hay una regla que explica varias decisiones que de otro modo parecerían incompletas:

**Nunca se corrige un dato inventando el valor correcto.**

Cuando aparece una coordenada equivocada, se descarta el punto o se deja marcado, pero no se
mueve a donde "debería" estar. Cuando aparece un tonelaje imposible, se marca para auditar, no
se borra ni se cambia. Cuando un cruce da un resultado dudoso, se publican sólo los casos
confirmados y el resto queda en un archivo de revisión con el motivo de cada descarte.

La razón es que es un entregable que otras personas usan para tomar decisiones. Poner el nombre
equivocado en un yacimiento real, o una cifra inventada, es peor que dejar el campo vacío
diciendo que no se sabe.

Dos consecuencias prácticas, visibles en todo el proyecto: **todo lo que se descarta queda
registrado** en `visor/datos/calidad.json`, y **cuando un método no funciona se dice que no
funciona**, con la medición que lo demuestra, en vez de entregar igual el resultado.

El desarrollo se hizo con asistencia de inteligencia artificial (Claude Code). Las decisiones,
el criterio geológico y la revisión del resultado son humanos.
