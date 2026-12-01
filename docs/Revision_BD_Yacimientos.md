# Revisión de la base de datos `Yacimientos.xlsx`

Archivo: `C:\Users\alefo\Downloads\Yacimientos.xlsx` (2,85 MB, modificado 2026-08-04)
Estructura: **una sola hoja `Consolidado`, 13.614 filas × 56 columnas**. Sin tablas de Excel, sin tablas dinámicas, sin hojas ocultas.
Fecha de revisión: 2026-08-06.

---

## 1. Lo primero: esto no es una base, son cinco apiladas

El hallazgo estructural más importante. Las 13.614 filas son **cinco compilaciones nacionales independientes, cada una con su propio esquema, su propio vocabulario y sus propias columnas llenas**, puestas una debajo de otra en la misma hoja. Casi ninguna columna significa lo mismo en los cinco países.

**Cobertura real por país (% de filas con dato):**

| Campo | 🇨🇱 Chile (7.327) | 🇦🇷 Argentina (3.404) | 🇵🇪 Perú (1.784) | 🇧🇴 Bolivia (874) | 🇦🇺 Australia (225) |
|---|---|---|---|---|---|
| Coordenadas | 99,2% | 99,5% ⚠️ | 100% | 100% | 100% |
| Region | 95,9% | **0%** | **0%** | **0%** | 100% ⚠️ |
| Provincia | 95,9% | **0%** | **0%** | **0%** | **0%** |
| Recurso | 99,1% | 99,9% | 92,2% ⚠️ | 100% | 100% |
| RECURSO_1..6 | 99,0% | **0%** | **0%** | **0%** | **0%** |
| Minerales Principales | 69,0% | **0%** | **0%** | **0%** | **0%** |
| Tipo de yacimiento | 95,9% ⚠️ | **0%** | 93,2% ⚠️ | **0%** | **0%** |
| Subtipo modelo | **0%** ⚠️ | **0%** | **0%** | **0%** | 100% |
| Estado | 96,7% ⚠️ | **0%** | 52,9% ⚠️ | **0%** | **0%** |

En la práctica:
- **Chile** es la única compilación completa: región, provincia, recursos normalizados, mineralogía, estado. Es el 54% de las filas y el 90% del contenido útil.
- **Argentina y Bolivia** son sólo cuatro campos: país, nombre, coordenada y recurso. Nada más.
- **Perú** trae estado y tipo, pero en un esquema propio que no conversa con el chileno.
- **Australia** es la única con modelo de depósito real, y su "Region" no es administrativa.

### Las ⚠️ una por una

**`Recurso` significa cosas distintas según el país.** En Chile, Argentina, Bolivia y Australia contiene el commodity (`Cu`, `Au`, `Fe`). En **Perú contiene el tipo de depósito**: los valores más frecuentes son `Vetas` (476), `Placer` (243), `Epitermales indiferenciados` (104), `Skarn` (72), `Polimetálicos con superposición epitermal` (70). Es la misma columna con dos semánticas incompatibles. Cualquier filtro por commodity en el visor va a dar resultados falsos para Perú.

**`Tipo de yacimiento` también.** En Chile son códigos Sernageomin: `RMM` (metálica, 5.705) y `RMI` (industrial, 1.321). En **Perú son números romanos** (`III` 647, `X` 533, `IX` 256, `VIII`, `VIb`, `VIc`, `IV`, `V`, `I`, `XI`) más 147 filas con texto (`MINERÍA METÁLICA`, `MINERÍA NO METÁLICA`). Dos codificaciones sin diccionario, en la misma columna. **Necesito que me digas qué significan los romanos peruanos** — no puedo deducirlo del archivo.

**`Subtipo modelo` está vacío de contenido para Chile.** Los 7.327 registros chilenos dicen literalmente `Sin Información`. Los únicos modelos reales son los 225 de Australia (`Orogénico` 81, `VMS` 20, `Sedimentario` 18, `Stratiforme` 15, `SEDEX` 11, `Pegmatita LCT` 9, `IOCG` 8, `Komatiítico` 8, `BIF`, `Carbonatita`…). O sea: **la columna existe pero para Chile no aporta nada**.

**`Region` en Australia es geológica, no administrativa**: `Yilgarn Craton`, `Cobar Basin`, `Lachlan Orogen`, `Pilbara Craton`. Mezclarla con `Región de Atacama` en el mismo campo rompe cualquier filtro territorial.

**`Estado` tiene 26 valores para lo que deberían ser ~6 categorías**, y son dialectos por país:

| Chile | Perú |
|---|---|
| Con Mina 5.882 · En exploración 861 · Sin Información 166 · En desarrollo 64 · Explotación antigua 53 | Exploracion 389 · Inactivo 138 · Produccion 130 · Cierre 81 · Activa 67 · Paralizado 47 · ExploracionAvz 39 · Desarrollo 20 · Abandonada 17 · S_Exploracion 11 |

`En exploración` (Chile) y `Exploracion` (Perú) son el mismo estado escrito distinto. Y hay 18 filas chilenas con códigos sueltos de otro origen: `PROSPECT` (45), `P` (7), `F` (4), `EXPLOR S`, `EXPLOR`, `ABANDON`, `PFEAS`, `EXPANS`. Además `Con Mina` no es un estado operativo, es un flag de presencia — no dice si opera, está paralizada o cerrada.

---

## 2. Problemas de modelo de datos

**No hay clave primaria.** Ninguna columna identifica unívocamente un yacimiento. Y el nombre no sirve como clave: hay **919 grupos de homónimos separados por más de 5 km** (distintos yacimientos, mismo nombre). `Santa Rosa` aparece 41 veces, `San Pedro` 38, `Rosario` 37, `Fortuna` 35, `Esperanza` 32. Esto es el bloqueador #1 para cruzar con MRDS o con cualquier otra fuente: sin ID estable, cada re-carga vuelve a empezar de cero.

**Las 38 columnas `Proyecto 1..38` son un antipatrón.** Sólo 26 filas de 13.614 (0,2%) tienen algún proyecto. La fila más cargada usa las 38. Hay 75 proyectos distintos. Esto debería ser una tabla hija `yacimiento_proyecto`, no 38 columnas que están 99,8% vacías. Además el flag `Proyectos Geoinnova` está desincronizado: dice `Si` en 22 filas pero hay 26 con proyecto — **4 registros con proyecto marcados como `No`**: *Farola (Altair)*, *La Coipa (Kinross)*, *Manto Verde* y *El Soldado*.

**`RECURSO_1..6` es la normalización correcta pero quedó a medio hacer.** Es exactamente lo que hay que hacer con `Recurso` (descomponerlo en elementos atómicos), y está bien resuelto: 57 valores distintos en `RECURSO_1`, todos símbolos limpios. Pero **sólo se aplicó a Chile**. Los otros 6.287 registros siguen sólo con el texto libre.

**El campo `Recurso` mezcla tres conceptos.** De 13.404 valores, **5.437 (40%) no son elementos químicos**, y hay 475 valores no elementales distintos. Se mezclan:
- commodities (`Cu`, `Au-(Cu)`)
- morfología/modelo (`Vetas`, `Placer`, `Skarn`, `Epitermales alta sulfuración`)
- roca industrial (`Áridos`, `arena`, `arcilla`, `mármol`, `caolín`, `granito`, `tosca`)
- minerales (`Cuarzo`, `Baritina`, `berilo`)

Con cuatro separadores distintos conviviendo: `-` (2.489 filas), `(` (2.062), `,` (1.267), `;` (891), `/` (19). Y sin orden canónico: existen `Au, Cu` (146) y `Cu, Au` (122) como valores separados, siendo lo mismo. También hay minúsculas/mayúsculas inconsistentes (`arena` vs `Áridos`, `arcilla` vs `Arcillas`).

**Granularidad inconsistente.** Varias filas argentinas no son un yacimiento sino un grupo: hay una fila cuyo nombre es `Morro Oeste-; Don Ricardo, Don José, La Buyi, ; Prudencia, Don Issac, Cerro Morro Nº1,; Loma Blanca, San José, Ojo de Agua, ; Hermana Blanca, Arroyo con agua,; Escondida y Virgen María`. Eso son ~13 minas en un registro, y además coexiste con filas individuales para varias de ellas en la misma coordenada.

---

## 3. Calidad de los datos

**Coordenadas**
- 58 filas sin coordenada + 1 no parseable.
- **15 registros argentinos con coordenada inválida**: 13 con `lat = 0` (caen en el Golfo de Guinea), 1 con `lon = 0`, y `Santa Catalina` con `lat = lon = -23,3886` (copiar-pegar). Listados completos en el anexo del final.
- Precisión muy dispar: 42 filas con **0 decimales** de latitud (≈111 km de incertidumbre), 133 con 1 decimal (≈11 km), 274 con 2 (≈1,1 km). Son ~450 puntos que no deberían dibujarse como punto exacto en el visor.
- En el otro extremo, 2.253 filas con 8 decimales y 205 con 7: precisión falsa, arrastrada de una exportación GIS. Milímetros no significan nada acá.
- El grueso (10.143) tiene 5 decimales (≈1 m), que es lo razonable.

**Duplicados**
- **1.120 filas sin nombre utilizable**: `SIN NOMBRE` (1.097), `S/N` (22), 1 en blanco. Un 8,2% de la base.
- Nombre+país repetido: 1.079 grupos (2.279 filas excedentes) entre los registros con nombre. De esos, **151 grupos están todos dentro de 5 km → candidatos a duplicado real**; los otros 919 son homónimos legítimos.
- **976 pares de registros a menos de 250 m entre sí**, incluyendo pares con nombres distintos que probablemente son la misma faena: `Lucero`/`Cabeza de Vaca`, `Farellones`/`Sierra Alta`, `Democracia I y II`/`Hortensia`, `Estero La Mina`/`La Mina` (150 m), `Vetas Durazno`/`Veta Valenciana` (196 m).
- 153 grupos con coordenada exactamente idéntica (205 filas excedentes), varios con el mismo nombre repetido tal cual (`Abundancia`/`Abundancia`).

**Higiene menor**
- 7 nombres con espacios dobles, 94 valores de `Recurso` con espacios dobles.
- `Región del Libertador General Bernardo OHiggins` — falta el apóstrofo (O'Higgins).
- 301 registros chilenos sin región.

---

## 4. Lo que está bien (y es bastante)

No quiero que el listado de problemas tape lo que vale:

- **13.614 sitios en 5 países, con 7.327 en Chile — casi el doble que los 4.081 de MRDS.** Y son sitios modernos, no una compilación de los 80.
- **Mineralogía chilena de verdad**: 5.057 registros con minerales, **374 minerales distintos** identificados. Cuarzo 3.249, Calcita 1.875, Crisocola 1.734, Calcopirita 1.729, Oro 1.597, Atacamita 984, Especularita 630. Este nivel de detalle mineralógico no existe en ninguna base pública chilena consolidada.
- **Región y provincia al 95,9% en Chile** — MRDS tiene esto vacío en el 96,8% de sus registros chilenos. Acá tu base gana por goleada.
- **`RECURSO_1..6` es el diseño correcto** y ya está aplicado a Chile. Sólo hay que extenderlo.
- La cobertura regional chilena es coherente con la geología del país: Atacama 2.094, Coquimbo 1.160, Antofagasta 1.074, RM 556, Valparaíso 490, Tarapacá 368.

---

## 5. Preview: cómo se cruza con MRDS

Corrí un match espacial preliminar entre tus 7.270 sitios chilenos con coordenada y los 4.081 de MRDS Chile:

| Radio | Sitios tuyos con un punto MRDS cerca | % |
|---|---|---|
| 250 m | 238 | 3,3% |
| 500 m | 846 | 11,6% |
| 1.000 m | 2.736 | 37,6% |

**Cómo leer esto, con cuidado:** el salto de 11,6% a 37,6% entre 500 m y 1 km **no** significa que el 37,6% sea coincidencia real. En distritos densos como Atacama o Coquimbo, casi cualquier punto tiene un vecino dentro de 1 km sin ser el mismo yacimiento. La cifra creíble está más cerca del rango 500 m–1 km, y **sólo se confirma cruzando nombres**, no distancia sola. Esto valida la estrategia de match en dos etapas que propuse en el informe de MRDS: primero espacial amplio para absorber el desfase sistemático de ~285 m de MRDS, después confirmación por nombre difuso contra todos los alias de la tabla `Names`.

Lo relevante: **el solape es bajo**. La mayoría de tus sitios chilenos no está en MRDS, y buena parte de MRDS no está en tu base. Son fuentes más complementarias que redundantes, que es exactamente lo que buscaba tu jefe.

---

## 6. Qué haría, en orden

**Prioridad 1 — habilitantes (sin esto no se puede cruzar nada)**
1. **Asignar un ID estable y permanente a cada registro** (ej. `CL-000001`). Es el bloqueador principal.
2. **Corregir las 15 coordenadas argentinas inválidas** y decidir qué hacer con las 58 filas sin coordenada.
3. **Separar `Recurso` en dos campos**: `commodity` (normalizado) y `tipo_deposito`. Sin esto, Perú queda inutilizable para filtros por mineral.

**Prioridad 2 — normalización**
4. Extender `RECURSO_1..6` a Argentina, Perú, Bolivia y Australia (o mejor: convertirlo en tabla hija `yacimiento_recurso`, sin límite de 6).
5. **Unificar `Estado`** a un vocabulario controlado único de ~6 valores, con mapeo desde los 26 actuales. Decidir qué hacer con `Con Mina`, que no es un estado.
6. **Separar `Region`** en `region_administrativa` y `provincia_geologica` (para no mezclar Atacama con Yilgarn Craton).
7. Conseguir el diccionario de los romanos peruanos y mapear `Tipo de yacimiento` a una clasificación única.

**Prioridad 3 — limpieza**
8. Revisar los **151 grupos candidatos a duplicado** y los **976 pares a <250 m**. Esto requiere criterio geológico, no se puede automatizar del todo.
9. Resolver las 1.120 filas `SIN NOMBRE` (¿se eliminan? ¿se les da un identificador de ocurrencia?).
10. Decidir la granularidad de las filas argentinas que agrupan varias minas.
11. Marcar la precisión de cada coordenada (los ~450 puntos de baja precisión no pueden dibujarse igual que los de 5 decimales).
12. Mover los 38 `Proyecto N` a tabla hija y corregir el flag de los 4 registros desincronizados.

---

## 7. Lo que necesito que me confirmes

1. **¿Qué significan los números romanos del `Tipo de yacimiento` peruano?** (III, X, IX, VIII, VIb, VIc, IV, V, I, XI)
2. **¿De dónde salió cada compilación nacional?** Sernageomin para Chile, ¿SEGEMAR para Argentina, INGEMMET para Perú, SERGEOMIN para Bolivia, Geoscience Australia? Esto define qué tan actualizado está cada bloque y cuál gana en un conflicto.
3. **¿`Con Mina` significa "tiene labores" o "está operando"?** Cambia por completo cómo se muestra en el visor.
4. **¿Las 1.120 filas `SIN NOMBRE` son ocurrencias reales sin nombre conocido, o registros incompletos?**
5. **¿En qué motor va a vivir esto?** (PostGIS sería lo natural para el visor). De eso depende si diseño el modelo relacional completo o algo más plano.

---

## Anexo — Los 15 registros argentinos con coordenada inválida

| Nombre | Latitud | Longitud | Problema |
|---|---|---|---|
| Arenera Claromecó | 0,0000 | -60,0061 | lat = 0 |
| Arenera Roque | 0,0000 | -62,7356 | lat = 0 |
| Don José | 0,0000 | -58,5778 | lat = 0 |
| Dottori I | 0,0000 | -62,8414 | lat = 0 |
| El Jabalí | 0,0000 | -62,7497 | lat = 0 |
| El Tata | 0,0000 | -58,3006 | lat = 0 |
| La Choza del Arcobaleno | 0,0000 | -59,7311 | lat = 0 |
| La Tricolor | 0,0000 | -62,8089 | lat = 0 |
| Las Tres Plantas | 0,0000 | -58,4469 | lat = 0 |
| Los Dos Mosqueteros | 0,0000 | -58,8522 | lat = 0 |
| Monviso Forestal | 0,0000 | -58,5744 | lat = 0 |
| Punta Florida | 0,0000 | -58,9575 | lat = 0 |
| Ischilín | 0,0000 | -64,3317 | lat = 0 |
| Veta 25 de mayo | -23,3719 | 0,0000 | lon = 0 |
| Santa Catalina | -23,3886 | -23,3886 | lat = lon (copiar-pegar) |
