# Visor de Yacimientos Mineros

Visor y dashboard web de yacimientos mineros de **11 países de Sudamérica más Australia**.
Reemplaza el dashboard de ArcGIS Online por una página estática: sin licencias, sin servidor y
sin costo de mantención.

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

Los cinco bloques de la compilación propia salieron del Excel, que no registra fila por fila de
qué servicio vino cada dato: **la atribución es por país** y tampoco está anotada la edición ni
el año de descarga, así que de esos cinco no se puede afirmar qué tan vigentes están. Los tres
"bajada del servicio" sí se descargan directo con `scripts\05_...`, con fecha conocida.

Cada país tiene **una sola fuente**, así que no hay solape entre ellas. Lo que sí se limpia es
el mismo depósito cargado dos veces dentro de un mismo origen: se quitaron 760 duplicados, y
cada uno queda listado con su motivo en `visor/datos/calidad.json`.

En el mapa **el color es el país**. La fuente se filtra desde el panel izquierdo y se ve en la
tabla y en la ficha, donde además cada punto lleva un aviso que dice de dónde salió el dato y
qué limitaciones tiene.

Brasil, Colombia y Uruguay venían de MRDS, la base del USGS congelada desde 2011, y pasaron a
su servicio geológico nacional. Ecuador, Paraguay y Venezuela siguen en MRDS porque no hay una
fuente nacional abierta que la reemplace.

---

## Arrancar en 1 paso

```bash
powershell -ExecutionPolicy Bypass -File scripts\02_servidor_local.ps1
```

Luego abre <http://localhost:8080/>. Para cortarlo, `Ctrl+C` en esa ventana.

> **No sirve abrir `visor/index.html` directamente.** El visor carga los datos con `fetch()` y
> el navegador lo bloquea en archivos locales. Tiene que ir por HTTP.

---

## Qué hay en cada carpeta

| Carpeta | Qué es |
|---|---|
| **`visor/`** | La aplicación. Es lo único que se publica. Manual propio en [visor/README.md](visor/README.md). |
| **`scripts/`** | `01` une todas las fuentes y genera los datos · `02` servidor de prueba · `03` respalda las capas de ArcGIS · `04` arma el archivo único para enviar · `05` baja las fuentes oficiales de Brasil, Colombia y Uruguay · `analisis/` los perfilados del diagnóstico. |
| **`datos_origen/`** | El Excel fuente, los tres GeoJSON oficiales (`oficiales/`), los CSV de MRDS, el respaldo de las capas de puntos de ArcGIS y la definición del dashboard original. |
| **`docs/`** | Los dos informes de diagnóstico y las salidas crudas de los perfilados. |
| **`CLAUDE.md`** | Contexto técnico para retomar con Claude Code. **Léelo si vas a tocar código.** |
| **`ESTADO.md`** | Qué está hecho, qué falta y las preguntas abiertas. |

---

## Retomar el trabajo con Claude Code

Abre **esta carpeta** como directorio de trabajo:

```bash
cd "C:\Users\alefo\OneDrive\Documents\Visor Yacimientos"
claude
```

Claude Code lee `CLAUDE.md` automáticamente al arrancar, así que ya llega con el contexto:
la estructura, el modelo de datos, las trampas de los datos, las restricciones del equipo
(no hay Python ni Node, sí Excel) y las decisiones de diseño que hay que respetar.

Después parte por `ESTADO.md` para ver en qué quedó.

---

## Actualizar los datos

**Si sólo cambiaste el Excel**, basta regenerar:

```bash
powershell -ExecutionPolicy Bypass -File scripts\01_generar_datos.ps1
```

Lee todas las fuentes, las normaliza a un modelo común y reescribe
`visor/datos/yacimientos.geojson` y `visor/datos/calidad.json`. Necesita Excel instalado y **no
necesita internet**. Tarda unos diez minutos: va imprimiendo por dónde va.

**Si quieres refrescar las fuentes oficiales** (Brasil, Colombia, Uruguay), corre antes:

```bash
powershell -ExecutionPolicy Bypass -File scripts\05_descargar_fuentes_oficiales.ps1 -Rehacer
```

Baja los tres servicios a `datos_origen/oficiales/`. Sin `-Rehacer` respeta lo que ya está
descargado. Con `-Solo br`, `-Solo co` o `-Solo uy` baja uno solo. Después hay que correr el 01.

Detalle de qué le hace a los datos en [visor/README.md](visor/README.md).

Para sumar otro país de MRDS basta dejar su CSV como `mrds_<pais>_unicos.csv` en
`datos_origen/mrds_paises/` y agregar el país a `$MRDS_PAIS` dentro del script 01 (nombre y
caja envolvente para el control de coordenadas). El visor arma solo las pestañas y los filtros.

---

## Enviárselo a alguien

```bash
powershell -ExecutionPolicy Bypass -File scripts\04_generar_html_unico.ps1
```

Genera **`Visor_Yacimientos.html`** en la raíz: un archivo único con el CSS, el JavaScript y los
datos incrustados. Se abre con **doble clic**, sin servidor y sin instalar nada. Necesita
internet (la librería del mapa y las teselas vienen de la red).

> **Con los 36.216 puntos el archivo pesa unos 16 MB.** Eso sirve para subirlo a una nube y
> mandar el enlace, pero es demasiado para un correo y tarda en abrir.

Para una copia más liviana, fíltrala:

```bash
powershell -ExecutionPolicy Bypass -File scripts\04_generar_html_unico.ps1 -Pais Chile
```

Acepta `-Pais` (el nombre tal como sale en las pestañas del visor), `-Fuente`
(`sernageomin`, `segemar`, `ingemmet`, `sergeomin`, `geoscience_au`, `sgb`, `sgc`, `dinamige`,
`mrds`) o los dos juntos. El archivo sale con el
filtro en el nombre, y **el pie avisa que está filtrado**, para que nadie lo confunda con la
base completa.

Cómo hacérselo llegar:

| Vía | Cuándo |
|---|---|
| **Subirlo a una nube y compartir el enlace** | Lo más simple y lo que mejor funciona con el archivo completo. |
| Comprimirlo en `.zip` y adjuntarlo | Sólo con una copia filtrada. Además muchos servidores corporativos **bloquean los adjuntos `.html`**. |
| GitHub Pages (ver abajo) | Si quieres un enlace permanente que se actualice solo. |

El archivo lleva en el pie la fecha de generación y el aviso de que es una copia congelada, para
que nadie lo confunda con la versión viva.

## Publicar: el visor ya está en línea

**<https://leforlyl.github.io/visor-yacimientos/>**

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

**Si cambiaron los datos y no sólo la presentación**, la cadena completa es
`01_generar_datos.ps1` → `08_enriquecer.ps1` → `11_publicar.ps1 -SinHtml`. El 01 tarda unos 29
minutos. El script 11 avisa si detecta que los datos podrían estar atrasados, pero **no los
regenera solo**: dispararlo sin querer sería caro.

---

## Documentos de diagnóstico

- **[docs/Revision_BD_Yacimientos.md](docs/Revision_BD_Yacimientos.md)** — análisis de la base
  propia: cobertura por país, los problemas de modelo (cinco esquemas apilados, columnas con
  doble significado, falta de clave primaria) y un plan de saneamiento en 12 pasos.
- **[docs/Revision_MRDS.md](docs/Revision_MRDS.md)** — análisis del Mineral Resources Data
  System del USGS: qué contiene, por qué su información está congelada desde los años 80-90, y
  cómo complementaría la base propia sin contaminarla.
