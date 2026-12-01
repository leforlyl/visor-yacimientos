# Revisión del dataset USGS MRDS

Carpeta revisada: `MRDS/` — 37 tablas `.txt` (tab-delimited) + metadatos.
Fecha de revisión: 2026-08-06.

---

## 1. Qué es exactamente lo que llegó

Es el **volcado relacional completo de MRDS (Mineral Resources Data System) del USGS**, no un extracto resumido. Son 37 tablas ligadas por la clave `dep_id`, más 3 archivos de metadatos.

| Ítem | Valor | Fuente |
|---|---|---|
| Fecha de extracción del ZIP | **2019-03-06 12:19** | `Accession.txt` |
| Origen | `https://mrdata.usgs.gov/mrds/rdbms-tab.zip` | `Accession.txt` |
| Edición de la base | **20160315** | `mrds.met` |
| Frecuencia de actualización | **"None planned"** | `mrds.met` |
| Sitios totales (mundo) | 304.632 | `Deposits.txt` |
| Sitios en Sudamérica | 16.561 | `Location.txt` |
| **Sitios en Chile** | **4.081** | `Location.txt` |

Dato crítico del propio metadato del USGS: *"As of 2011, USGS has ceased systematic updates to MRDS"*. La base está congelada. Lo único que se tocó después de 2011 fueron ~1.700 registros de Wyoming (2016-2017), nada de Sudamérica.

### Diccionario de datos
Está todo documentado y es aprovechable directamente:
- `Datadxny.txt` — diccionario campo por campo (458 filas): nombre, tipo SQL, ancho, unidades, descripción larga.
- `schema.ini` — tipos por columna de cada tabla.
- `mrds.met` — metadato FGDC completo (linaje, exactitud, dominios controlados).

Esto sirve para generar el DDL de las tablas casi automáticamente.

### Trabajo previo ya hecho
Existe `MRDS/SouthAmerica/` con el subset sudamericano ya filtrado (mismo esquema, en CSV) más `MRDS_SouthAmerica_master.csv`: **16.561 filas × 86 columnas**, con las 37 tablas ya aplanadas a una fila por sitio. Verificado: cuadra con el conteo por país del volcado completo. Esa es la capa lista para integrar; no hay que rehacerla.

---

## 2. Vigencia: la respuesta corta es "no es información actual"

Esto es lo más importante para lo que te pidió tu jefe.

**Fechas del registro en sí (Chile, 4.081 sitios):**

| | 2002 | 2003 | 2007 | vacío |
|---|---|---|---|---|
| Año de inserción | 3.864 | — | 27 | 190 |
| Año de última actualización | — | 3.864 | — | 217 |

Ni un solo sitio chileno se ha modificado desde 2007. En toda Sudamérica el último toque es de 2014 (**1 registro**).

**Antigüedad de las fuentes citadas (referencia más reciente por sitio, Chile):**

| Década | Sitios |
|---|---|
| ≤1950s | 44 |
| 1960s | 60 |
| 1970s | 103 |
| **1980s** | **3.553** (88%) |
| 1990s | 241 |
| sin referencia fechable | 45 |

> Ojo con una trampa: si buscas años con regex en `Reference.txt` van a aparecer "2020", "2026", "2013". **No son años**, son números de informe de ENAMI — el formato es `ENAMI, 1934 & 1942, #2020`. La referencia real más nueva de Chile es de los 90.

**Estimaciones de recursos:** la más reciente es de **1997**. Sólo 237 sitios chilenos (5,8%) tienen algún dato de recursos.

**Conclusión de vigencia:** el contenido chileno de MRDS es una compilación de literatura de los años 80, cargada en 2002-2003 y extraída en 2019. Para cualquier atributo que dependa de actividad humana —estado operativo, propiedad, producción, recursos/reservas, labores— **está obsoleto y tu base gana por lejos**. El propio USGS lo advierte textualmente en el metadato.

---

## 3. Calidad geoespacial: hay que tratarla con cuidado

Este es el punto que más te va a afectar en el visor.

- **Los 4.081 sitios de Chile están etiquetados con datum NAD27.** NAD27 es un datum norteamericano; no está definido en Chile. El datum histórico que corresponde acá es PSAD56 (o SAD69). La etiqueta es simplemente incorrecta.
- Aun así, el USGS aplicó una transformación NAD27→WGS84 en bloque: el desplazamiento entre `lat_dec/lon_dec` y `wgs84_lat/wgs84_lon` es de **202 a 287 m, mediana 285 m**, prácticamente constante. Es decir, se aplicó una corrección con parámetros que no corresponden a Chile.
- **Precisión declarada:** 3.828 de 4.081 sitios no traen `loc_prec`. De los que sí: 1.000 m (100 sitios), 2.000 m (31), 5.000 m (23), 10.000 m (19), 250 m (59).
- **Precisión implícita en los decimales:** 155 sitios tienen 1 decimal de latitud (≈11 km de incertidumbre), 415 tienen 2 (≈1,1 km), 378 tienen 3 (≈110 m). Cerca del 23% de los puntos tiene resolución kilométrica.
- **64 grupos de coordenadas exactamente repetidas** (distintos `dep_id`, mismo punto).
- `Dups.txt` sólo marca 136 sitios chilenos como duplicados — muy por debajo de lo que sugieren las coordenadas repetidas y los nombres.

**Implicancia práctica:** estos puntos sirven para ubicar un sitio a escala regional o de distrito, **no** para trabajo a escala de propiedad o pertenencia minera. En el visor deberían mostrarse con un buffer o un símbolo de precisión, y nunca como coordenada autoritativa cuando exista una fuente chilena para el mismo sitio.

Además: **`state_prov` está vacío en 3.952 de 4.081 sitios (96,8%)**. No hay región ni comuna; hay que derivarlas por intersección espacial con la división político-administrativa.

---

## 4. Qué contiene realmente para Chile

**Estado de desarrollo:**

| Estado | Sitios |
|---|---|
| Past Producer | 3.011 |
| Occurrence | 501 |
| Producer | 423 |
| Prospect | 95 |
| Plant | 39 |
| Unknown | 12 |

El 74% son minas históricas cerradas. `production_size` = "S" (pequeña) en 3.238 sitios. Sólo 71 marcados como "significant". **Esto no es un catastro de la gran minería chilena: es principalmente pequeña minería y ocurrencias históricas.** Ahí está justamente su valor complementario.

**Commodities (todas las importancias):** Cu 3.031 · Au 1.194 · Ag 642 · Pb 302 · Fe 204 · Zn 197 · Mo 126 · Mn 125 · Boratos 50 · Co 42 · Caliza 34 · U 31 · Nitratos 20 · Yodo 13.

**Tipo de depósito:** Vein 2.531 · *vacío* 1.082 · Stratabound 243 · Manto 133 · Placer 32.

**Cobertura por tabla (% de los 4.081 sitios chilenos con al menos un registro):**

| Tabla | Sitios | % | Utilidad |
|---|---|---|---|
| Names (nombres alt.) | 4.081 | 100% | **Alta** — clave para hacer match con tu BD |
| Other_dbs | 4.048 | 99,2% | Media — IDs cruzados MRDS/MAS |
| Reporter | 4.050 | 99,2% | Baja |
| Rocks (litología) | 3.625 | 88,8% | **Alta** |
| Ages | 3.492 | 85,6% | **Alta** |
| Orebody (forma/dimensiones) | 3.342 | 81,9% | **Alta** |
| Materials (mineralogía) | 3.292 | 80,7% | **Alta** |
| Districts | 3.116 | 76,4% | Media |
| Workings (labores) | 1.978 | 48,5% | Media |
| Comments | 1.619 | 39,7% | **Alta** — texto libre con detalle real |
| Alteration | 950 | 23,3% | Media |
| Analytical_data | 773 | 18,9% | Media |
| Ore_control | 476 | 11,7% | Media |
| Production | 442 | 10,8% | Baja (obsoleta) |
| Ownership | 289 | 7,1% | Nula (obsoleta) |
| Structure | 278 | 6,8% | Baja |
| Resources | 237 | 5,8% | Baja (obsoleta) |
| Physiography | 106 | 2,6% | Baja |
| Tectonic | 66 | 1,6% | Baja |
| **Model (modelo de depósito)** | **40** | **1%** | Baja por cobertura |
| Land_status | 27 | 0,7% | Nula |
| Groupings | 0 | 0% | — |

**Origen del contenido chileno:** un solo compilador, **William C. Williams**, reportó 3.585 de los 4.050 sitios. Las referencias son abrumadoramente informes de **ENAMI** y del **IIG** (Instituto de Investigaciones Geológicas, antecesor de Sernageomin), muchos inéditos. Esto tiene dos lecturas: (a) el criterio es consistente en todo el país, (b) es una sola mirada, de una sola época, sin validación cruzada.

---

## 5. Riesgos concretos si se integra sin filtro

1. **Duplicación de sitios.** Si tu BD ya tiene faenas de Sernageomin, muchas van a estar también en MRDS con otro nombre y con la coordenada corrida ~300 m. Un join espacial ingenuo con tolerancia chica no las va a pillar, y con tolerancia grande va a pegar sitios distintos.
2. **Sobrescribir dato bueno con dato malo.** Estado, propiedad, producción y recursos de MRDS son de los 80-90. Nunca deben ganarle a una fuente chilena actual.
3. **Falsa precisión en el visor.** Un punto dibujado sobre una imagen satelital se lee como exacto. Estos no lo son.
4. **Falsos años en las referencias** (el caso `#2020` de ENAMI).
5. **Sin región/comuna** — hay que calcularlas.

---

## 6. Cómo lo complementaría con tu base

Regla general que propongo: **MRDS entra como fuente secundaria, jamás pisa el dato chileno.** Se modela como capa de enriquecimiento, con trazabilidad de origen campo por campo.

**Estrategia por tipo de atributo:**

| Atributo | Gana | Por qué |
|---|---|---|
| Coordenada, región, comuna | **Tu BD** | MRDS tiene error de cientos de m a km y datum mal etiquetado |
| Estado operativo, propiedad, producción, recursos | **Tu BD** | MRDS está congelado en 1997 o antes |
| Nombre principal | **Tu BD** | — |
| **Nombres alternativos / históricos** | **MRDS aporta** | 4.721 nombres para 4.081 sitios, 100% cobertura |
| **Litología y roca de caja** | **MRDS aporta** | 88,8% cobertura, dato geológico estable en el tiempo |
| **Mineralogía (ore/gangue)** | **MRDS aporta** | 80,7% cobertura |
| **Edades** | **MRDS aporta** | 85,6% cobertura |
| **Forma y dimensiones del cuerpo** | **MRDS aporta** | 81,9% cobertura |
| **Alteración, control de mena** | **MRDS aporta** | 23% y 12%, pero donde está es dato difícil de conseguir |
| **Sitios que no existen en tu BD** | **MRDS aporta** | Pequeña minería y ocurrencias históricas fuera del catastro moderno |
| Referencias bibliográficas | **MRDS aporta** | 13.981 refs, muchas de ENAMI/IIG inéditas |

**Flujo de integración sugerido (6 pasos):**

1. **Cargar el subset sudamericano** (`MRDS/SouthAmerica/`) en tablas propias con prefijo `mrds_`, respetando `dep_id` como PK. El DDL sale casi solo de `Datadxny.txt` + `schema.ini`.
2. **Normalizar geometría:** usar `wgs84_lat/wgs84_lon`, guardar también la coordenada original y el desfase, y crear un campo `precision_estimada_m` derivado de `loc_prec` cuando exista y del número de decimales cuando no.
3. **Derivar región y comuna** por intersección espacial (96,8% viene vacío).
4. **Deduplicar internamente** MRDS antes de cruzar: agrupar por coordenada redondeada + similitud de nombre (incluyendo la tabla `Names` completa), no sólo por `Dups.txt`.
5. **Cruzar contra tu BD** con un match en dos etapas: (a) espacial con radio ~500-1.000 m para absorber el desfase sistemático, (b) confirmación por nombre difuso contra *todos* los alias de `Names`, no sólo el nombre actual. Todo lo que quede ambiguo va a una cola de revisión manual, no se resuelve automático.
6. **Persistir el linaje:** por cada campo enriquecido, guardar `fuente`, `dep_id_mrds`, `fecha_fuente`. Así el visor puede mostrar de dónde salió cada dato y tu jefe puede auditarlo.

---

## 7. Lo que necesito de tu lado para seguir

Cuando subas tu base, con esto puedo cerrar el diseño de integración:

1. **Esquema y motor** (PostGIS, GeoPackage, SQL Server, Excel/shapefile).
2. **Cuántos registros tiene y qué cobertura geográfica** (¿sólo Chile? ¿todo el país o regiones específicas?).
3. **Qué fuentes la alimentan** (Sernageomin, Cochilco, catastro propio, terreno).
4. **Si ya tiene un ID estable por faena** y si alguna vez incorporó algo de MRDS (para no duplicar).
5. **Cómo se usa en el visor** — qué campos se muestran, si hay ficha de detalle, si hay filtros por commodity/estado.

Con eso armo el mapeo campo a campo y el script de carga.

---

## Notas sueltas

- En `MRDS/` hay un archivo `Coltan_Nb_Ta_MRDS_mundial.xlsx` (0,5 MB) que no forma parte del volcado original del USGS. Parece un derivado de Nb-Ta a escala mundial. Avísame si hay que considerarlo.
- `MRDS/SouthAmerica/_README_subset.txt` indica que ese subset se generó desde `E:\Work2026\Prospectivity\MRDS`. Los conteos por país coinciden con el volcado completo, así que están sincronizados.
- El archivo `MRDS.txt` de la raíz **no** es la tabla maestra completa: es el digest simplificado de 8 campos (id, nombre, estado, url, commodities, lat, lon). La información rica está en las otras 36 tablas.
