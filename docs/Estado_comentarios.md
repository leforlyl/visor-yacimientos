# Comentarios de revisión del visor: estado

Actualizado el 26 de octubre de 2026.

Seis comentarios recibidos. **Cinco están cerrados y uno sigue pendiente.**

| # | Comentario | Estado |
|---|---|---|
| 1 | Cruzar la base MRDS con la del visor (por ubicación y commodity) para generar una columna con el nombre de los depósitos | Hecho, pero el criterio pedido **no identifica los mismos depósitos** |
| 2 | Revisar los yacimientos de boro que estén en salares e investigar si también contienen litio | Revisado. **No se puede afirmar que tengan litio con los datos que hay** |
| 3 | Agregar categoría de color por commodity | Hecho |
| 4 | Generar una simbología por tonelaje, variando el tamaño del símbolo | Hecho, con cobertura baja |
| 5 | Incluir la base MRDS para el resto de los países y agregar filtro por continente | Hecho |
| 6 | Agregar capa de mapa geológico | **Pendiente** |

Dos de los puntos cerrados no dieron el resultado que se esperaba. Van primero, con el detalle
de por qué, porque es información que cambia qué se puede concluir de los datos.

---

## 1. Cruce con MRDS para traer el nombre de los depósitos

**Se programó, se midió, y el criterio pedido no funciona.**

La idea era emparejar cada punto del visor con el registro de MRDS más cercano que compartiera
commodity, y usar el nombre de MRDS como resultado. Sobre los 18.347 puntos cruzables:

| Radio de búsqueda | Pares encontrados | Coincide el nombre |
|---|---|---|
| 100 m | 76 | 35,5% |
| 250 m | 307 | 26,4% |
| 500 m | 1.061 | 30,5% |
| 1.000 m | 3.239 | 42,4% |

**Cómo se sabe que no son los mismos depósitos.** Si el método encontrara el mismo yacimiento,
apretar el radio tendría que subir la coincidencia de nombres. No sube. Además las distancias se
apilan contra el límite: de los 3.239 pares a 1.000 m, 1.797 están entre 600 y 1.000 m y sólo 75
bajo 100 m. Eso es la firma de estar emparejando con el vecino, no con el mismo.

Tampoco alcanzó con exigir que hubiera un solo candidato. El mismo registro de MRDS terminaba
repartido entre varios puntos (`Jarillita` se lo llevaron cuatro, `Carmen` dos), y hubo
intercambios directos: `Japonesa` quedó con el nombre "Sierra Del Jardin" mientras el verdadero
`Sierra del Jardín` quedaba con "Rebote".

**La causa.** MRDS tiene error de posición de cientos de metros a kilómetros, cosa que ya estaba
documentada en la revisión de agosto, y en un distrito minero hay muchos depósitos del mismo
commodity dentro de un kilómetro. No existe umbral de distancia que separe "el mismo" de "el de
al lado".

**Qué se publicó.** Sólo los **1.332 pares confirmados**, es decir, los que además coinciden en
nombre normalizado y con asignación uno a uno. Los otros 1.907 quedaron en
`docs/perfiles/cruce_mrds_revisar.csv` con el motivo de descarte, para poder auditar la decisión.

| País | Nombres publicados |
|---|---|
| Chile | 1.070 |
| Bolivia | 122 |
| Brasil | 87 |
| Colombia | 37 |
| Perú | 8 |
| Argentina | 7 |
| Australia | 1 |

Publicar los 1.907 restantes habría significado ponerle el nombre equivocado a yacimientos
reales.

---

## 2. Boro en salares y su relación con el litio

**Lo que se puede afirmar con los datos que hay:**

De los 33 puntos con boro, **24 están en algo con nombre de salar, laguna o lago**, y **20 de
esos no tienen ningún registro de litio a 25 km** en nuestra base. Entre ellos Maricunga,
Pedernales, Ascotán (seis registros), Surire, Cauchari, Tincalayu y Loma Blanca.

Los únicos cuatro con litio registrado al lado son Atacama, Hombre Muerto, Llullaillaco y
Diabillos.

**Se verificó que no es un problema de procesamiento nuestro.** En la capa original de ArcGIS,
Pedernales y Ascotán traen `RECURSO_1 = "Compuestos de Boro"` y los campos `RECURSO_2` a
`RECURSO_6` vacíos. La ausencia de litio viene del dato de origen, no de cómo lo procesamos.

**Lo que NO se puede afirmar.** Que esos salares contengan litio. Decirlo requiere una fuente de
química de salmueras que no tenemos. Lo único verificable hoy es que **nuestra base no lo
registra**, que es distinto de que no exista.

Hay un límite de cobertura conocido y anterior a esta revisión: el Excel de origen sólo trae dos
registros de litio para Chile, los dos del Salar de Atacama.

> **Sugerencia, no está hecha:** si se quiere responder la pregunta de verdad, hay que
> incorporar una fuente de análisis de salmueras. Queda a decisión de quien corresponda.

---

## 3. Color por commodity

**Hecho.** El selector de color del mapa tiene ahora cinco modos: país, grupo, estado,
**commodity** y precisión. El modo nuevo colorea nueve commodities y deja el resto en gris.

La paleta es un subconjunto de la de país, que ya estaba validada para contraste, así que no
hubo que volver a validarla. Verificado: los cinco modos suman exactamente los 54.720 puntos.

**Cómo se elige el commodity principal de cada punto.** Cuando MRDS lo declara explícitamente
(campo `import = Primary`, 15.993 puntos) se usa ese. Cuando no, se toma **el primero de la
lista**, que es el orden en que lo anotó la fuente original. Esto último es un supuesto, y está
dicho en la nota del propio visor para que nadie lo lea como un dato confirmado.

---

## 4. Simbología por tonelaje

**Hecho.** Casilla "Tamaño según yacimiento" en la barra del mapa. El tamaño va en escala de 1 a
5 y el símbolo crece por **área, no por radio**, porque la percepción de magnitud sigue al área.

**Cobertura baja, y hay que tenerlo presente al mirar el mapa: sólo 9.012 de 54.720 puntos (el
16%) declaran tamaño.** El resto queda del tamaño normal a propósito, porque un punto sin dato no
debe verse ni grande ni chico.

De dónde sale el tamaño, y cómo se comprobó el cruce antes de usarlo:

| Fuente | Cruce | Resultado |
|---|---|---|
| Chile | Por código `ID2` | 7.211 de 7.227 (99,8%) |
| Bolivia | Por orden de registro | Los 874 nombres coinciden |
| Australia | Por orden de registro | 225 puntos, a 0 m de distancia |

**Dos cosas que conviene saber.** Los puntos de Bolivia están todos a unos 403 m de la
coordenada del Excel. Un desfase constante no es error de cruce, es diferencia de datum entre
las dos fuentes, y queda sin resolver. Y los cortes en millones de toneladas para Australia
(menos de 1 = nivel 1, de 1 a 10 = nivel 2, de 10 a 100 = nivel 3, de 100 a 1.000 = nivel 4, más
de 1.000 = nivel 5) **los elegí yo, no vienen del dato**. El texto original se guarda siempre
junto al nivel, así que se puede revisar.

---

## 5. MRDS para el resto de los países y filtro por continente

**Hecho.** De 304.623 sitios de MRDS quedaron **248.881** tras colapsar duplicados y excluir los
ocho países que ya tienen fuente propia o nacional (Argentina, Australia, Bolivia, Brasil, Chile,
Colombia, Perú y Uruguay), para no contar dos veces el mismo yacimiento.

| | Antes | Ahora |
|---|---|---|
| Puntos | 35.456 | **54.720** |
| Países | 11 | **167** |
| Commodities distintos | 49 | 64 |

El filtro por continente está arriba de la fila de países, con América primero, que es de lo que
trata el visor.

**Estados Unidos va aparte, y es a propósito.** Son 228.403 puntos y 71 MB, el 88% de todo MRDS.
Cargarlos siempre haría lento el visor incluso para quien sólo mira Chile. Hay dos formas de
verlos:

- En el visor servido, con el botón "+ Estados Unidos" al final de la fila de continentes.
- En un archivo único aparte, `Visor_Yacimientos_Mundial.html`, de 12,89 MB y 283.121 puntos, que
  ya los trae dentro. Pesa la mitad que el otro porque los datos van comprimidos, y por lo mismo
  tarda unos segundos más en abrir y necesita un navegador reciente (Chrome o Edge 80 en
  adelante, Firefox 113, Safari 16.4).

El otro archivo es `Visor_Yacimientos.html`, 24,61 MB con los 54.718 puntos y sin Estados Unidos.
Abre al instante y funciona en cualquier navegador.

---

## 6. Capa de mapa geológico

**Pendiente.** Es el único de los seis que queda abierto. Está a la espera de las capas.

**Lo que hay hoy**, verificado archivo por archivo:

| Capa | Peso | Estado |
|---|---|---|
| Argentina | 47,2 MB | Completo |
| Chile | 34,2 MB | Completo |
| Bolivia | 10,0 MB | Completo |
| Perú | 1.146 MB | **Corrupto**, la exportación se cortó a media coordenada |
| Australia | sin exportar | 242.703 polígonos |

**Dónde está la dificultad.** En total son 322.803 polígonos. El visor hoy carga sus 54.720
puntos como un archivo completo en memoria, y con polígonos de esa escala eso no se sostiene.
Hace falta convertirlos a teselas vectoriales, y la herramienta estándar para hacerlo
(`tippecanoe`) no está instalada en el equipo ni funciona en Windows sin una capa de
compatibilidad. **El bloqueo son los datos y las herramientas, no el código del visor.**

---

## Preguntas abiertas que necesitan respuesta de alguien con criterio minero

Ninguna de estas se puede resolver mirando los datos. Hoy el visor las muestra tal cual, con su
etiqueta honesta, sin interpretarlas.

1. **¿Qué significan los códigos romanos peruanos** del campo "Tipo de yacimiento"? (III, X, IX,
   VIII, VIb, VIc, IV, V, I, XI). Se muestran como vienen, con un aviso en la ficha.
2. **¿`Con Mina` quiere decir "tiene labores" o "está operando"?** Son 5.857 registros chilenos.
   Hoy se etiqueta como "Con mina (sin detalle)" y queda fuera del indicador de estado operativo.
   El mismo problema aparece en Brasil, con 1.207 registros que el Servicio Geológico marca como
   "Mina" sin decir si está activa.
3. **¿Conviene recortar Brasil?** Son 18.675 puntos, el 34% del visor, y se amontonan en el mapa.
   Medido: quitar los garimpos son 5.010 puntos menos, dejar sólo los clasificados como
   "Depósito" son 6.537 menos. Es decisión de quien corresponda, porque significa descartar datos.
