# Visor de Yacimientos Mineros

Visor y dashboard web de yacimientos mineros de **11 países** (Sudamérica y Australia).
Reemplaza el dashboard de ArcGIS Online por una página estática sin licencias, sin servidor y sin costo.

**35.456 yacimientos** de nueve fuentes que se muestran por separado y nunca se mezclan:

| Fuente | País | Puntos | De dónde salió |
|---|---|---|---|
| **SGB** · Serviço Geológico do Brasil | Brasil | 18.675 | bajada del servicio |
| **SERNAGEOMIN** | Chile | 7.227 | compilación propia |
| **SEGEMAR** | Argentina | 3.384 | compilación propia |
| **INGEMMET** | Perú | 1.777 | compilación propia |
| **SGC** · Servicio Geológico Colombiano | Colombia | 1.690 | bajada del servicio |
| USGS MRDS | Ecuador, Paraguay, Venezuela | 1.214 | CSV del USGS |
| **SERGEOMIN** | Bolivia | 874 | compilación propia |
| **DINAMIGE** | Uruguay | 390 | bajada del servicio |
| **Geoscience Australia** | Australia | 225 | compilación propia |

Los cinco bloques de la compilación propia vienen del Excel. Ese archivo **no dice fila por
fila de qué servicio salió cada dato**: la atribución es por país. Tampoco está anotada la
edición ni el año de descarga, así que de esos cinco no se puede afirmar qué tan vigentes
están. La ficha de cada punto lo dice. Los tres "bajada del servicio" se descargan directo.

Brasil, Colombia y Uruguay venían de MRDS, que el USGS dejó congelada en 2011. Pasaron a su
servicio geológico nacional, que publica datos vigentes y bastante más detallados. Los otros
tres siguen en MRDS porque no hay una fuente nacional abierta que la reemplace: el mapa
metalogenético del IIGE de Ecuador se vende en PDF, Paraguay sólo publica el catastro de
concesiones, y Venezuela no publica datos en línea.

---

## Cómo verlo en tu computador

El visor carga los datos con `fetch()`, y los navegadores **bloquean eso si abres el archivo
`index.html` directamente**. Hay que servirlo por HTTP. Para eso está el servidor incluido:

```bash
powershell -ExecutionPolicy Bypass -File scripts\02_servidor_local.ps1
```

Después abre <http://localhost:8080/>. Para cortarlo, `Ctrl+C` en esa ventana.
Si el puerto 8080 está ocupado: `-Puerto 8081`.

---

## Cómo publicarlo en GitHub Pages

1. Crea un repositorio en GitHub (puede ser privado; Pages funciona igual en cuentas con Pages habilitado).
2. Sube el proyecto. Dos opciones, ambas válidas:
   - **Todo el proyecto** (recomendado): queda versionado también el pipeline y los informes.
     El visor sale en `https://<usuario>.github.io/<repo>/visor/`.
   - **Sólo el contenido de `visor/`** en la raíz del repo, si prefieres la URL sin `/visor/`.
3. En el repo: **Settings → Pages → Source: Deploy from a branch → `main` / `(root)`**.
4. En 1–2 minutos queda publicado.

No hay que compilar nada. Es HTML, CSS, JS y un GeoJSON. Las rutas de la aplicación son
relativas, así que funciona igual en la raíz que en un subdirectorio.

> **Peso:** `datos/yacimientos.geojson` pesa ~15,7 MB. GitHub Pages lo sirve comprimido (queda
> en unos 3 a 4 MB por la red). El límite de GitHub es 100 MB por archivo, así que cabe de
> sobra, pero la primera carga ya no es instantánea en una conexión lenta.

> **Antes de publicar: revisa las licencias.** De las fuentes usadas sólo está confirmada la de
> SEGEMAR (CC BY 4.0), que ni siquiera está en uso. Las condiciones de SGB, SGC y DINAMIGE **no
> se verificaron**. Varios servicios permiten consultar pero no redistribuir.

---

## Qué hace

**Cabecera** — pestañas por país, exportar a CSV, cambio de tema claro/oscuro.

**Indicadores (KPI)** — yacimientos en la selección, países, commodities distintos, regiones,
registros con proyecto Geoinnova y porcentaje con estado operativo real.

**Filtros** (se combinan entre sí):
- Búsqueda por nombre (ignora tildes y mayúsculas)
- Región / provincia geológica / estado de Brasil
- **Fuente**: compilación propia, SGB, SGC, DINAMIGE o USGS MRDS
- Grupo de recurso: metálico, no metálico, energético, mixto, sin clasificar
- Commodity (con buscador)
- Estado operativo
- Sólo con proyecto Geoinnova

Los contadores de cada filtro son **facetados**: muestran cuántos resultados quedarían al marcar
esa opción, considerando los demás filtros activos pero no el propio.

**Mapa** — MapLibre GL JS. Los puntos se dibujan **uno a uno, sin agrupar**, para que se vea la
densidad real de cada distrito. Tres bases sin API key: estándar (Esri World Topo Map), satélite
(Esri World Imagery) y topográfico (OpenTopoMap).

El selector **Color**, arriba del mapa, cambia qué representa el color del punto:

| Modo | Qué muestra |
|---|---|
| **País** | el que viene por defecto |
| **Grupo de recurso** | metálico, no metálico, energético, mixto |
| **Estado operativo** | los seis estados más frecuentes; el resto en gris |
| **Precisión de la coordenada** | mientras más oscuro, menos precisa. Las fuentes oficiales no la declaran y van en gris |

> **La leyenda no es decorativa.** En un mapa de puntos cualquiera puede quedar pegado a
> cualquier otro, y medido con el validador de color sólo **cuatro** colores son distinguibles de
> forma confiable. Con más (el país usa once) el color orienta, pero quien identifica es la
> leyenda con los conteos, más la ficha y la tabla. Por eso la leyenda está siempre a la vista.

**Gráficos** — commodities más frecuentes, estado y distribución territorial (por país, o por
región cuando eliges un país). Se recalculan con cada filtro.

**Tabla** — ordenable por columna, paginada de 100 en 100. Al hacer clic en una fila el mapa
vuela al punto y se abre la ficha.

**Ficha de detalle** — todos los campos del registro, incluyendo el texto original del recurso y
el estado tal como venía en la fuente, más avisos automáticos cuando la coordenada es de baja
precisión o el registro no tiene nombre.

---

## Cómo actualizar los datos

Cuando cambies cualquiera de las dos fuentes, regenera el GeoJSON:

```bash
powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1
```

Lee `datos_origen\Yacimientos.xlsx` y todos los `datos_origen\mrds_paises\mrds_*_unicos.csv`,
los normaliza a un modelo común y reescribe `visor\datos\yacimientos.geojson` y
`visor\datos\calidad.json`. Necesita Excel instalado. Después vuelve a subir la carpeta a GitHub.

### Qué le hace el script a los datos

| Transformación | Detalle |
|---|---|
| **ID estable** | `CL-00001`, `AR-00001`… correlativo por país para el Excel. Con prefijo de fuente para el resto: `SGB-`, `SGC-`, `DNM-`, `MR-`. El Excel no tiene clave primaria propia. |
| **Fuente** | Cada punto queda marcado con su procedencia. Nunca se fusionan ni se deduplican entre sí, así que **un mismo yacimiento puede aparecer en dos fuentes**. |
| **Marcadores de vacío** | Los tres servicios escriben "no hay dato" como si fuera un valor (`Sin información`, `Sin_Clasificar`, `Desconocida`, `Não identificada`). Se filtran, si no el visor mostraría "Sin Clasificar" como si fuera un tipo de depósito. |
| **Coordenadas** | Descarta las inválidas (lat/lon en cero, lat = lon, fuera de rango) y las sin dato. Quedan listadas en `calidad.json`. |
| **Precisión** | Estima el error según cuántos decimales trae la latitud de origen, y lo muestra en la ficha. |
| **Estado** | Unifica los 26 valores del Excel y los 6 de MRDS en un vocabulario de 15 códigos. Conserva el original en `estado_orig`. |
| **Recurso** | Separa el texto libre en commodities (símbolos químicos), tipo de depósito y recursos industriales. Conserva el original en `recurso_orig`. |
| **Commodities de MRDS** | Vienen en inglés y con comas dentro de los nombres (`Limestone, General`), así que se reconocen por diccionario de nombre más largo a más corto, no partiendo por coma. |
| **Proyectos** | Colapsa las 38 columnas `Proyecto N` en una lista. |
| **Minerales** | Separa la lista en elementos individuales (en MRDS, `ore` + `gangue`). |

---

## Decisiones y límites conocidos

**"Con mina" no es un estado operativo.** Son 5.857 registros chilenos. No se sabe si significa
"tiene labores" o "está operando", así que se muestra tal cual, etiquetado como
*Con mina (sin detalle)*, y queda excluido del KPI "con estado operativo". Cuando se aclare,
basta cambiar el mapeo en el script.

**Los códigos romanos de Perú no tienen diccionario.** `III`, `X`, `IX`, `VIII`, `VIb`… vienen
de la compilación peruana. Se muestran tal cual y la ficha avisa que falta confirmar qué son.

**`Recurso` significa cosas distintas según el país.** En Perú contiene el tipo de depósito
(Vetas, Placer, Skarn…) en vez del commodity. El script lo detecta y lo guarda como
*tipo de depósito*, no como recurso — por eso 1.475 registros tienen ese campo.

**`Region` en Australia es geológica**, no administrativa (Yilgarn Craton, Pilbara Craton…).
La ficha la etiqueta distinto según el país.

**Colores del mapa: once, uno por país.** La paleta de referencia sólo garantiza separación
para daltonismo hasta ocho tonos, así que los tres últimos salen de fuera de ella. Por eso el
país **nunca se identifica sólo por color**: aparece en la leyenda, en las pestañas, en la
ficha y en la tabla. Los tonos se repartieron para que países vecinos no queden parecidos
(Chile azul junto a Argentina naranja, Bolivia rojo entre medio). Si en algún momento se
prefiere rigor estricto, la alternativa es dejar ocho países con color y agrupar los tres más
chicos como "Otros".

**Truncamientos en el origen.** Algunos valores argentinos vienen cortados desde el Excel
(`piedra granític`, `cuarzo, feldesp`, `vermiculita tal`, `arcilla refract`). No se corrigen
automáticamente porque no se puede adivinar el texto completo.

**Los datos de MRDS están desactualizados y así se muestran.** El USGS dejó de actualizar esa
base en 2011 y la mayoría de sus fuentes son de los años 80 y 90. Lo geológico (roca,
mineralogía, forma del cuerpo) sigue siendo válido; el estado operativo, la propiedad y la
producción no. La ficha de cada punto MRDS lo advierte y enlaza a la ficha original del USGS.
Ya sólo quedan en Ecuador, Paraguay y Venezuela: para esos tres no existe una fuente nacional
abierta que la reemplace.

**Cada país tiene una sola fuente, así que no hay solape entre fuentes.** Lo que sí existía era
el mismo depósito cargado dos veces **dentro** de un mismo origen. Se quitan **760** con una
regla conservadora: misma fuente, mismo nombre, a menos de 500 m y **la misma sustancia**.

Lo que **no** se toca, a propósito:

- **Mismo nombre pero sustancia distinta.** En Colombia hay dos "Mina Palmira" en la misma
  coordenada, una de baritina y otra de fluorita. Son dos cosas, no una repetida.
- **Nombres genéricos.** "Pedreira" en Brasil son cuatro canteras distintas, y "Minas" en
  Uruguay otro tanto. Un nombre así no identifica nada, así que no sirve para emparejar.
- **Cualquier cruce entre fuentes distintas.** Hoy no hace falta, y si algún día un país
  quedara cubierto por dos fuentes, decidir cuál manda es criterio geológico, no automático.

Cada punto eliminado queda en `datos/calidad.json` con su id, el id del que se quedó, la
distancia y el recurso, para poder auditarlo.

**`Mina` del SGB tiene el mismo problema que `Con mina`.** El SGB marca 1.207 registros como
mina sin decir si está activa. Esos quedan como *Con mina (sin detalle)*, igual que los
chilenos. Cuando sí lo dice (`situacao_mina`), se usa: *Producción* o *Paralizado*.

**DINAMIGE no publica estado operativo.** Los 413 puntos de Uruguay salen como *Sin
información*. Lo que sí trae es la **importancia** (yacimiento, depósito o indicio), que se
muestra en la ficha. Además su inventario es casi todo no metálico: de las 973 filas de origen,
sólo 5 son de "Metales y Energéticos".

**Las fuentes oficiales no declaran precisión de coordenada**, así que no se les pone
`precision_m`: estimarla desde los decimales sería inventarla. Brasil es la excepción útil,
porque sí dice **cómo** obtuvo cada coordenada ("GPS Manual", "Levantamento em carta
1:250.000"), y eso se muestra en la ficha.

**Una ficha de Uruguay quedó fuera por un error del origen.** La 315, Nueva Helvecia (Colonia),
tiene un dígito de menos en la coordenada Y (`625780` donde debería ir `6257804`) y cae en la
Antártida. Se descarta y queda listada en `calidad.json`. No se corrige: adivinar el dígito
sería inventar el dato. Lo mismo con cuatro fichas que traen el valor centinela "sin dato" del
shapefile, y con un depósito colombiano que el SGC devuelve sin geometría.

---

## Estructura

```
visor/
  index.html            estructura de la página
  css/estilos.css       estilos y paleta (claro/oscuro)
  js/app.js             toda la lógica: filtros, mapa, gráficos, tabla, ficha
  datos/
    yacimientos.geojson 36.216 puntos con sus atributos (un feature por línea)
    calidad.json        descartados, notas y valores no mapeados
scripts/
  01_generar_datos.ps1  Excel + oficiales + MRDS -> GeoJSON
  02_servidor_local.ps1 servidor de prueba
  04_generar_html_unico.ps1   archivo único para enviar (acepta -Pais y -Fuente)
  05_descargar_fuentes_oficiales.ps1   baja SGB, SGC y DINAMIGE
```

---

## Dependencias

Sólo una: **MapLibre GL JS 4.7.1** (licencia BSD-3), cargada desde unpkg.

Si se necesita que funcione **sin internet** (intranet, terreno), hay que descargar
`maplibre-gl.js` y `maplibre-gl.css` a una carpeta `lib/` y cambiar las dos rutas en
`index.html`. Los mapas base sí requieren internet en cualquier caso.

Los gráficos son HTML y CSS puro, sin librería.

## Créditos de los mapas base

Esri (World Topo Map y World Imagery) · OpenStreetMap · OpenTopoMap.
La atribución ya está en el pie de la página y en el mapa.
Para tráfico alto conviene revisar las condiciones de uso de cada proveedor.

> **Cuidado al cambiar de proveedor de teselas.** Varios servicios que antes eran libres hoy
> exigen API key y, en vez de fallar, **responden HTTP 200 con una imagen que dice
> "API KEY REQUIRED"**. Le pasa a CARTO (`basemaps.cartocdn.com`) y a los servicios Canvas de
> Esri (`World_Light_Gray_Base`, `World_Dark_Gray_Base`). Comprobar el código de estado no
> sirve: hay que **descargar dos teselas distintas y verificar que no sean idénticas**. Si
> pesan exactamente lo mismo, es la marca de agua.

En tema oscuro no se cambia de proveedor (no hay ninguno oscuro gratuito y sin clave que
funcione): se atenúa el mismo ráster con `raster-brightness-max`, `raster-saturation` y
`raster-contrast`.
