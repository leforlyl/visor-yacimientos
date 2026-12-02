/* =========================================================================
   Visor de Yacimientos Mineros — lógica de la aplicación
   Sin dependencias salvo MapLibre GL JS. Todo el filtrado es en memoria.
   ========================================================================= */
'use strict';

/* ------------------------------------------------------------ etiquetas */
const ESTADO_LABEL = {
  produccion:          'Producción',
  desarrollo:          'Desarrollo',
  factibilidad:        'Factibilidad',
  ampliacion:          'Ampliación',
  exploracion:         'Exploración',
  exploracion_avanzada:'Exploración avanzada',
  ocurrencia:          'Ocurrencia',
  planta:              'Planta de proceso',
  paralizado:          'Paralizado / Inactivo',
  cierre:              'Cierre',
  abandonado:          'Abandonado',
  explotacion_antigua: 'Explotación antigua',
  con_mina:            'Con mina (sin detalle)',
  /* La clave interna sigue siendo `garimpo` y NO se toca: es el valor que
     escribe el script 01 y que está en los 4.821 puntos del GeoJSON, así que
     renombrarla obligaría a regenerar los datos para no ganar nada. Lo que
     cambia es lo que se lee, que decía "Garimpo (minería artesanal)".
     En la ficha sigue apareciendo la píldora "origen: Garimpo", que es la
     palabra textual del Serviço Geológico do Brasil. Eso no es una etiqueta
     nuestra: es el dato de la fuente, y se muestra igual en las nueve. */
  garimpo:             'Minería artesanal',
  no_explotado:        'No explotado',
  sin_informacion:     'Sin información',
  otro:                'Otro'
};

const GRUPO_LABEL = {
  metalico:       'Metálico',
  mixto:          'Metálico + industrial',
  no_metalico:    'No metálico / Industrial',
  energetico:     'Energético',
  sin_clasificar: 'Sin clasificar'
};

const TIPO_LABEL = {
  metalica:   'Minería metálica',
  industrial: 'Minería no metálica',
  codigo_pe:  'Código Perú (sin diccionario)',
  otro:       'Otro'
};

/* Nombre de cada commodity, para quien no se sabe los símbolos de memoria.
   Son los 53 símbolos que puede emitir $SIMBOLOS en el script 01, más REE y
   PGE, que no son elementos sino grupos. Hoy en los datos aparecen 48; los
   otros están por si alguna fuente nueva los trae.
   En W va "Tungsteno", que es como se le dice en la minería chilena, y no
   "Wolframio", que es el nombre IUPAC. El script 01 acepta los dos al leer. */
const COMMODITY_LABEL = {
  Au: 'Oro',        Ag: 'Plata',      Cu: 'Cobre',      Fe: 'Hierro',
  Pb: 'Plomo',      Zn: 'Zinc',       Mo: 'Molibdeno',  Mn: 'Manganeso',
  W:  'Tungsteno',  Sb: 'Antimonio',  Ni: 'Níquel',     Co: 'Cobalto',
  Cr: 'Cromo',      As: 'Arsénico',   V:  'Vanadio',    Cd: 'Cadmio',
  Sn: 'Estaño',     Hg: 'Mercurio',   U:  'Uranio',     Li: 'Litio',
  B:  'Boro',       Ti: 'Titanio',    Bi: 'Bismuto',    Te: 'Teluro',
  Se: 'Selenio',    Al: 'Aluminio',   K:  'Potasio',    Na: 'Sodio',
  Mg: 'Magnesio',   Ca: 'Calcio',     S:  'Azufre',     P:  'Fósforo',
  I:  'Yodo',       Re: 'Renio',      Pt: 'Platino',    Pd: 'Paladio',
  Zr: 'Circonio',   Nb: 'Niobio',     Ta: 'Tantalio',   Ba: 'Bario',
  Sr: 'Estroncio',  Be: 'Berilio',    Ge: 'Germanio',   Ga: 'Galio',
  In: 'Indio',      Tl: 'Talio',      Th: 'Torio',      Rb: 'Rubidio',
  Cs: 'Cesio',      F:  'Flúor',      Y:  'Itrio',      Sc: 'Escandio',
  Hf: 'Hafnio',
  /* Commodities que NO son símbolos químicos. Siempre hubo: la lista nunca fue
     sólo tabla periódica. Se escriben con el nombre completo, así que comTexto
     muestra "Diamante" y no "Diamante (Diamante)". */
  REE: 'Tierras raras',        // no es un elemento: es el grupo completo
  PGE: 'Grupo del platino',    // idem: Pt, Pd, Rh, Ru, Ir, Os
  Carbon: 'Carbón mineral',    // faltaba la etiqueta y se mostraba pelado
  /* El diamante y el grafito son carbono, pero se explotan COMO MINERAL, no
     como mena del elemento. Mapearlos a C diría que ahí se produce carbono y
     además los mezclaría con el carbón, que es otro mercado. Mismo criterio
     que ya se usó para no poner B en la turmalina. */
  Diamante: 'Diamante',   Grafito: 'Grafito',   Talco: 'Talco',
  Silice:   'Sílice',     Yeso:    'Yeso',      Asbesto: 'Asbesto',
  Mica:     'Mica',
  Gemas:    'Gemas'            // esmeralda, turmalina, granada, zafiro, rubí, jade
};
const comLabel = c => COMMODITY_LABEL[c] || '';
/* "Au (Oro)" para buscar y para el title; si no hay nombre, sólo el símbolo.
   Los commodities con nombre (Diamante, Grafito, Gemas) se llaman igual que su
   etiqueta, así que ahí no se repite: quedaría "Diamante (Diamante)". */
const comTexto = c => {
  const l = comLabel(c);
  return (!l || l === c) ? c : `${c} (${l})`;
};

/* Los datos guardan el país en ASCII y acá se le ponen las tildes. Es la
   convención del proyecto desde que existía un solo país con tilde (Perú), y
   se mantiene ahora que son 164: el GeoJSON queda limpio de acentos y el
   problema de codificación no se arrastra a los scripts de PowerShell. Lo que
   no esté en esta tabla se muestra tal cual, así que agregar un país nunca
   rompe nada. */
const PAIS_LABEL = {
  Peru: 'Perú', Mexico: 'México', Canada: 'Canadá', Japon: 'Japón',
  Iran: 'Irán', Panama: 'Panamá', Sudafrica: 'Sudáfrica', Turquia: 'Turquía',
  Espana: 'España', Kazajistan: 'Kazajistán', Haiti: 'Haití', Tunez: 'Túnez',
  Uzbekistan: 'Uzbekistán', Pakistan: 'Pakistán', Rumania: 'Rumanía',
  Kirguistan: 'Kirguistán', Hungria: 'Hungría', Etiopia: 'Etiopía',
  Taiwan: 'Taiwán', Tayikistan: 'Tayikistán', Afganistan: 'Afganistán',
  Mali: 'Malí', Belgica: 'Bélgica', Niger: 'Níger', Gabon: 'Gabón',
  Sudan: 'Sudán', Azerbaiyan: 'Azerbaiyán', Camerun: 'Camerún',
  Turkmenistan: 'Turkmenistán', Libano: 'Líbano', Barein: 'Baréin',
  Oman: 'Omán', Banglades: 'Bangladés', Butan: 'Bután', Antartida: 'Antártida',
  'Paises Bajos': 'Países Bajos', 'Republica Checa': 'República Checa',
  'Republica Dominicana': 'República Dominicana',
  'Republica Centroafricana': 'República Centroafricana',
  'Republica Democratica del Congo': 'República Democrática del Congo',
  'Republica del Congo': 'República del Congo',
  'Emiratos Arabes Unidos': 'Emiratos Árabes Unidos',
  'Islas Salomon': 'Islas Salomón', 'Santa Lucia': 'Santa Lucía',
  'San Cristobal y Nieves': 'San Cristóbal y Nieves',
  'Guinea-Bisau': 'Guinea-Bisáu'
};
const paisLabel = p => PAIS_LABEL[p] || p;

/* Código de país para elegir la bandera.
   POR QUÉ NO SALE DEL DATO: sólo 8 de los 167 países traen `iso` en el
   GeoJSON. Los traía la compilación propia de Geoinnova, pero los puntos de
   MRDS mundial no, y como el país se recorre entero quedándose con el último
   valor visto, los puntos de MRDS pisaban el `iso` con vacío. Por eso
   Venezuela, Ecuador y Paraguay NO mostraban bandera aunque la tenían
   dibujada desde el principio. Resolverlo en el dato obligaba a regenerar los
   22 MB; acá es una tabla y se arregla igual.
   Lo que no esté en esta tabla simplemente no lleva bandera, no se rompe. */
const PAIS_ISO = {
  // América del Sur
  Argentina: 'AR', Bolivia: 'BO', Brasil: 'BR', Chile: 'CL', Colombia: 'CO',
  Ecuador: 'EC', Guyana: 'GY', 'Guayana Francesa': 'GF', Paraguay: 'PY',
  Peru: 'PE', Surinam: 'SR', Uruguay: 'UY', Venezuela: 'VE',
  // América del Norte y Central
  Belice: 'BZ', Canada: 'CA', 'Costa Rica': 'CR', 'El Salvador': 'SV',
  // Estados Unidos no está en el archivo base: aparece sólo al pulsar su botón
  // en el visor servido, o si el archivo único se generó con -ConEstadosUnidos.
  // Sin esta línea era el único país de los 168 que salía sin bandera.
  'Estados Unidos': 'US',
  Groenlandia: 'GL', Guatemala: 'GT', Honduras: 'HN', Mexico: 'MX',
  Nicaragua: 'NI', Panama: 'PA',
  // Caribe
  'Antigua y Barbuda': 'AG', 'Antillas Francesas': 'GF', Bahamas: 'BS',
  Barbados: 'BB', Cuba: 'CU', Dominica: 'DM', Haiti: 'HT', Jamaica: 'JM',
  'Paises Bajos': 'NL', 'Republica Dominicana': 'DO',
  'San Cristobal y Nieves': 'KN', 'San Vicente y las Granadinas': 'VC',
  'Santa Lucia': 'LC', 'Trinidad y Tobago': 'TT',
  // Europa
  Albania: 'AL', Alemania: 'DE', Austria: 'AT', Belgica: 'BE',
  Bielorrusia: 'BY', 'Bosnia y Herzegovina': 'BA', Bulgaria: 'BG',
  Croacia: 'HR', Dinamarca: 'DK', Eslovaquia: 'SK', Eslovenia: 'SI',
  Espana: 'ES', Estonia: 'EE', Finlandia: 'FI', Francia: 'FR', Georgia: 'GE',
  Grecia: 'GR', Hungria: 'HU', Irlanda: 'IE', Islandia: 'IS', Italia: 'IT',
  Lituania: 'LT', Luxemburgo: 'LU', 'Macedonia del Norte': 'MK',
  Montenegro: 'ME', Noruega: 'NO', Polonia: 'PL', Portugal: 'PT',
  'Reino Unido': 'GB', 'Republica Checa': 'CZ', Rumania: 'RO', Rusia: 'RU',
  Serbia: 'RS', Suecia: 'SE', Suiza: 'CH', Ucrania: 'UA',
  // Asia
  Afganistan: 'AF', 'Arabia Saudita': 'SA', Armenia: 'AM', Azerbaiyan: 'AZ',
  Banglades: 'BD', Barein: 'BH', Camboya: 'KH', Catar: 'QA', China: 'CN',
  Chipre: 'CY', 'Corea del Norte': 'KP', 'Corea del Sur': 'KR',
  'Emiratos Arabes Unidos': 'AE', Filipinas: 'PH', India: 'IN',
  Indonesia: 'ID', Irak: 'IQ', Iran: 'IR', Israel: 'IL', Japon: 'JP',
  Jordania: 'JO', Kazajistan: 'KZ', Kirguistan: 'KG', Laos: 'LA',
  Libano: 'LB', Malasia: 'MY', Mongolia: 'MN', Myanmar: 'MM', Nepal: 'NP',
  Oman: 'OM', Pakistan: 'PK', Singapur: 'SG', Siria: 'SY', 'Sri Lanka': 'LK',
  Tailandia: 'TH', Taiwan: 'TW', Tayikistan: 'TJ', Turkmenistan: 'TM',
  Turquia: 'TR', Uzbekistan: 'UZ', Vietnam: 'VN',
  // África
  Angola: 'AO', Argelia: 'DZ', Benin: 'BJ', Botsuana: 'BW',
  'Burkina Faso': 'BF', Burundi: 'BI', Camerun: 'CM', 'Costa de Marfil': 'CI',
  Egipto: 'EG', Esuatini: 'SZ', Etiopia: 'ET', Gabon: 'GA', Gambia: 'GM',
  Ghana: 'GH', Guinea: 'GN', Kenia: 'KE', Lesoto: 'LS', Liberia: 'LR',
  Libia: 'LY', Madagascar: 'MG', Malaui: 'MW', Mali: 'ML', Marruecos: 'MA',
  Mauritania: 'MR', Mozambique: 'MZ', Namibia: 'NA', Niger: 'NE',
  Nigeria: 'NG', 'Republica del Congo': 'CG',
  'Republica Democratica del Congo': 'CD', Ruanda: 'RW',
  'Sahara Occidental': 'EH', Senegal: 'SN', 'Sierra Leona': 'SL',
  Somalia: 'SO', Sudafrica: 'ZA', Sudan: 'SD', Tanzania: 'TZ', Togo: 'TG',
  Tunez: 'TN', Uganda: 'UG', Zambia: 'ZM', Zimbabue: 'ZW',
  // Oceanía y Antártida
  Antartida: 'AQ', Australia: 'AU', Fiyi: 'FJ', 'Islas Salomon': 'SB',
  Nauru: 'NR', 'Nueva Caledonia': 'NC', 'Nueva Zelanda': 'NZ', Palaos: 'PW',
  'Papua Nueva Guinea': 'PG', Vanuatu: 'VU'
};
const isoDePais = p => PAIS_ISO[p] || '';

/* Continentes. El orden NO es alfabético: va primero América, que es de lo
   que trata el visor, y después el resto por cantidad de puntos. */
const CONT_LABEL = {
  'America del Sur': 'América del Sur',
  'America del Norte': 'América del Norte',
  'Caribe': 'Caribe', 'Europa': 'Europa', 'Asia': 'Asia',
  'Africa': 'África', 'Oceania': 'Oceanía', 'Antartida': 'Antártida'
};
const CONT_ORDEN = ['America del Sur', 'America del Norte', 'Caribe',
                    'Europa', 'Asia', 'Africa', 'Oceania', 'Antartida'];
const contLabel = c => CONT_LABEL[c] || c;
/* Cuántas pestañas de país se muestran antes de cortar. Con 164 países la
   fila se vuelve inservible; con un continente elegido casi nunca se llega. */
const MAX_TABS_PAIS = 16;

/* Banderas, dibujadas a mano en SVG.
   Por qué no emoji: Windows NO trae los emoji de bandera (Segoe UI Emoji los
   omite a propósito), así que 🇨🇱 se vería como las letras "CL". Y por qué no
   imágenes de una CDN: el visor tiene que funcionar sin red y el archivo único
   del script 04 tiene que ser autocontenido.

   SON SIMPLIFICADAS, y con 167 países lo son bastante. Van a 16x11 px, donde
   el detalle fino no se ve:
   - los soles de Argentina y Uruguay son un disco amarillo, sin rayos ni cara
   - los escudos y emblemas (Ecuador, Paraguay, México, España, Portugal,
     Arabia Saudita, Sri Lanka, Nepal…) son una marca mínima al centro
   - la Union Jack va sin los desplazamientos de la cruz de San Patricio
   - los textos en árabe de Irak, Arabia Saudita y Afganistán no se dibujan
   Varias quedan casi iguales entre sí: Colombia y Ecuador, Indonesia y Mónaco,
   Chad y Rumanía, Irlanda y Costa de Marfil. Lo que de verdad las separa es el
   escudo o la proporción, que a este tamaño no existen. AL LADO VA SIEMPRE EL
   NOMBRE DEL PAÍS: la bandera acompaña, nunca es lo único que identifica.
   El viewBox es 30x20 para todas aunque las proporciones reales no sean ésas
   (Suiza y Nepal son las que más sufren): importa más que las pestañas queden
   parejas.
   @UID@ se reemplaza por un id único en cada llamada: dos clipPath con el mismo
   id en un documento se pisan.

   Las piezas (bH, bV, disco…) viven dentro de la función para no ocupar
   nombres tan genéricos en el resto del archivo. */
const BANDERA = (() => {
  const fon = c => `<rect width="30" height="20" fill="${c}"/>`;
  // franjas horizontales y verticales de igual ancho. El 0.06 de más es para
  // que no quede una línea del fondo entre franja y franja al redondear.
  const bH = (...c) => { const h = 20 / c.length;
    return c.map((x, i) => `<rect y="${+(h * i).toFixed(3)}" width="30" height="${+(h + 0.06).toFixed(3)}" fill="${x}"/>`).join(''); };
  const bV = (...c) => { const w = 30 / c.length;
    return c.map((x, i) => `<rect x="${+(w * i).toFixed(3)}" width="${+(w + 0.06).toFixed(3)}" height="20" fill="${x}"/>`).join(''); };
  const disco = (c, cx = 15, cy = 10, r = 4) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${c}"/>`;
  const estrella = (c, cx = 15, cy = 10, r = 4) => {
    const p = [];
    for (let i = 0; i < 10; i++) {
      const rr = i % 2 ? r * 0.4 : r, a = (-90 + i * 36) * Math.PI / 180;
      p.push(+(cx + rr * Math.cos(a)).toFixed(2) + ',' + +(cy + rr * Math.sin(a)).toFixed(2));
    }
    return `<polygon fill="${c}" points="${p.join(' ')}"/>`;
  };
  // La media luna se hace con dos discos: el de encima va del color del fondo
  // y recorta al de abajo. Es exacto y evita una máscara SVG por bandera, pero
  // OBLIGA a pasarle el color de fondo correcto; sobre una franja, el de esa
  // franja, no el de la bandera.
  const luna = (c, bg, cx = 15, cy = 10, r = 4) =>
    disco(c, cx, cy, r) + disco(bg, +(cx + r * 0.33).toFixed(2), cy, +(r * 0.82).toFixed(2));
  const triIzq = (c, w = 12) => `<polygon points="0,0 ${w},10 0,20" fill="${c}"/>`;
  const cruzN = (bg, c, borde) => fon(bg) +
    (borde ? `<rect x="7.4" width="7.2" height="20" fill="${borde}"/><rect y="6.4" width="30" height="7.2" fill="${borde}"/>` : '') +
    `<rect x="9" width="4" height="20" fill="${c}"/><rect y="8" width="30" height="4" fill="${c}"/>`;
  // Union Jack. Se usa entera (Reino Unido) o como cantón (Nueva Zelanda, Fiyi).
  const uJack = (w, h, id) =>
    `<defs><clipPath id="${id}"><rect width="${w}" height="${h}"/></clipPath></defs>` +
    `<rect width="${w}" height="${h}" fill="#00247d"/>` +
    `<g clip-path="url(#${id})" fill="none">` +
    `<path d="M0 0 L${w} ${h} M${w} 0 L0 ${h}" stroke="#fff" stroke-width="${+(h * .22).toFixed(2)}"/>` +
    `<path d="M0 0 L${w} ${h} M${w} 0 L0 ${h}" stroke="#cf142b" stroke-width="${+(h * .1).toFixed(2)}"/>` +
    `<path d="M${w / 2} 0 V${h} M0 ${h / 2} H${w}" stroke="#fff" stroke-width="${+(h * .34).toFixed(2)}"/>` +
    `<path d="M${w / 2} 0 V${h} M0 ${h / 2} H${w}" stroke="#cf142b" stroke-width="${+(h * .2).toFixed(2)}"/></g>`;

  return {
  CL: '<rect width="30" height="10" fill="#fff"/><rect y="10" width="30" height="10" fill="#d52b1e"/>' +
      '<rect width="10" height="10" fill="#0039a6"/>' +
      '<polygon fill="#fff" points="5,2.4 5.85,4.84 8.42,4.89 6.37,6.44 7.12,8.91 5,7.44 2.88,8.91 3.63,6.44 1.58,4.89 4.15,4.84"/>',

  AR: '<rect width="30" height="20" fill="#74acdf"/><rect y="6.67" width="30" height="6.66" fill="#fff"/>' +
      '<circle cx="15" cy="10" r="2.1" fill="#f6b40e"/>',

  PE: '<rect width="30" height="20" fill="#d91023"/><rect x="10" width="10" height="20" fill="#fff"/>',

  CO: '<rect width="30" height="10" fill="#fcd116"/><rect y="10" width="30" height="5" fill="#003893"/>' +
      '<rect y="15" width="30" height="5" fill="#ce1126"/>',

  EC: '<rect width="30" height="10" fill="#ffdd00"/><rect y="10" width="30" height="5" fill="#034ea2"/>' +
      '<rect y="15" width="30" height="5" fill="#ed1c24"/>' +
      '<ellipse cx="15" cy="10" rx="2.1" ry="2.8" fill="#9fd3f0" stroke="#7a5c2e" stroke-width="0.5"/>' +
      '<circle cx="15" cy="9.2" r="0.8" fill="#7a5c2e"/>',

  BO: '<rect width="30" height="6.67" fill="#d52b1e"/><rect y="6.67" width="30" height="6.66" fill="#f9e300"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#007934"/>',

  VE: '<rect width="30" height="6.67" fill="#ffcc00"/><rect y="6.67" width="30" height="6.66" fill="#00247d"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#cf142b"/><g fill="#fff">' +
      '<circle cx="19.71" cy="7.7" r="0.55"/><circle cx="18.77" cy="9.09" r="0.55"/>' +
      '<circle cx="17.43" cy="10.1" r="0.55"/><circle cx="15.84" cy="10.63" r="0.55"/>' +
      '<circle cx="14.16" cy="10.63" r="0.55"/><circle cx="12.57" cy="10.1" r="0.55"/>' +
      '<circle cx="11.23" cy="9.09" r="0.55"/><circle cx="10.29" cy="7.7" r="0.55"/></g>',

  UY: '<rect width="30" height="20" fill="#fff"/><g fill="#0038a8">' +
      '<rect x="10" y="2.22" width="20" height="2.22"/><rect x="10" y="6.67" width="20" height="2.22"/>' +
      '<rect y="11.11" width="30" height="2.22"/><rect y="15.56" width="30" height="2.22"/></g>' +
      '<circle cx="5" cy="4.44" r="1.9" fill="#fcd116"/>',

  PY: '<rect width="30" height="6.67" fill="#d52b1e"/><rect y="6.67" width="30" height="6.66" fill="#fff"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#0038a8"/>' +
      '<circle cx="15" cy="10" r="2" fill="#fff" stroke="#009b3a" stroke-width="0.6"/>' +
      '<circle cx="15" cy="10" r="0.8" fill="#f9e300"/>',

  BR: '<defs><clipPath id="@UID@"><circle cx="15" cy="10" r="4.2"/></clipPath></defs>' +
      '<rect width="30" height="20" fill="#009b3a"/>' +
      '<polygon points="15,2.5 27,10 15,17.5 3,10" fill="#fedf00"/>' +
      '<circle cx="15" cy="10" r="4.2" fill="#002776"/>' +
      // la banda va cóncava hacia arriba: baja en el medio y sube en las puntas,
      // como en la bandera real. Los extremos caen justo sobre el borde del
      // disco y el clip se come lo que sobresale
      '<path d="M 10.86 10.73 Q 15 14.87 19.14 10.73" stroke="#fff" stroke-width="1.3" fill="none" clip-path="url(#@UID@)"/>',

  AU: '<defs><clipPath id="@UID@"><rect width="15" height="10"/></clipPath></defs>' +
      '<rect width="30" height="20" fill="#00247d"/>' +
      '<g clip-path="url(#@UID@)" fill="none">' +
      '<path d="M0 0 L15 10 M15 0 L0 10" stroke="#fff" stroke-width="2.2"/>' +
      '<path d="M0 0 L15 10 M15 0 L0 10" stroke="#cf142b" stroke-width="1"/>' +
      '<path d="M7.5 0 V10 M0 5 H15" stroke="#fff" stroke-width="3.4"/>' +
      '<path d="M7.5 0 V10 M0 5 H15" stroke="#cf142b" stroke-width="2"/></g>' +
      '<g fill="#fff"><circle cx="7.5" cy="15" r="1.7"/><circle cx="22" cy="5" r="0.95"/>' +
      '<circle cx="25.6" cy="9.2" r="0.95"/><circle cx="22" cy="14.6" r="0.95"/>' +
      '<circle cx="18.7" cy="9.6" r="0.8"/><circle cx="23.2" cy="7.2" r="0.5"/></g>',

  /* ------------------------------------------------ resto de América del Sur */
  GY: fon('#009e49') + '<polygon points="0,0 26,10 0,20" fill="#fff"/>' +
      '<polygon points="0,1.6 23.5,10 0,18.4" fill="#fcd116"/>' +
      '<polygon points="0,0 13,10 0,20" fill="#000"/>' +
      '<polygon points="0,2.2 10.4,10 0,17.8" fill="#ce1126"/>',
  // Guayana Francesa y las Antillas Francesas izan la bandera de Francia
  GF: bV('#002395', '#fff', '#ed2939'),
  SR: fon('#377e3f') + '<rect y="4" width="30" height="12" fill="#fff"/>' +
      '<rect y="6" width="30" height="8" fill="#b40a2d"/>' + estrella('#ecc81d', 15, 10, 3),

  /* --------------------------------------------- América del Norte y Central */
  MX: bV('#006847', '#fff', '#ce1126') +
      '<circle cx="15" cy="10" r="2.3" fill="none" stroke="#8c6239" stroke-width="0.7"/>' +
      disco('#6b4423', 15, 10, 1.1),
  CA: fon('#fff') + '<rect width="7.5" height="20" fill="#d52b1e"/>' +
      '<rect x="22.5" width="7.5" height="20" fill="#d52b1e"/>' +
      '<path fill="#d52b1e" d="M15 4.2l1.1 2.4 2.1-.5-.7 2.3 2.4.3-1.6 1.6 2.9 2-3.5.6.3 1.3-2.9-.5.3 2.5h-.8l.3-2.5-2.9.5.3-1.3-3.5-.6 2.9-2-1.6-1.6 2.4-.3-.7-2.3 2.1.5z"/>',
  CR: fon('#002b7f') + '<rect y="3.33" width="30" height="13.34" fill="#fff"/>' +
      '<rect y="6.67" width="30" height="6.66" fill="#ce1126"/>',
  PA: fon('#fff') + '<rect x="15" width="15" height="10" fill="#da121a"/>' +
      '<rect y="10" width="15" height="10" fill="#072357"/>' +
      estrella('#072357', 7.5, 5, 2.6) + estrella('#da121a', 22.5, 15, 2.6),
  HN: fon('#fff') + '<rect width="30" height="6.67" fill="#0073cf"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#0073cf"/>' +
      estrella('#0073cf', 15, 10, 1.2) + estrella('#0073cf', 11.2, 8, 1.2) +
      estrella('#0073cf', 18.8, 8, 1.2) + estrella('#0073cf', 11.2, 12, 1.2) +
      estrella('#0073cf', 18.8, 12, 1.2),
  GT: bV('#4997d0', '#fff', '#4997d0') +
      '<path d="M12.6 8.4l2.4-1.4 2.4 1.4" stroke="#4e8b3c" stroke-width="0.8" fill="none"/>' +
      '<rect x="11.6" y="9.6" width="6.8" height="0.9" fill="#8c6239"/>',
  NI: fon('#fff') + '<rect width="30" height="6.67" fill="#0067c6"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#0067c6"/>' +
      '<polygon points="15,7.4 18.4,12.6 11.6,12.6" fill="#9ecbe8" stroke="#0067c6" stroke-width="0.4"/>',
  SV: fon('#fff') + '<rect width="30" height="6.67" fill="#0f47af"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#0f47af"/>' +
      '<polygon points="15,7.6 18.2,12.4 11.8,12.4" fill="none" stroke="#0f47af" stroke-width="0.7"/>',
  BZ: fon('#003f87') + '<rect width="30" height="2.6" fill="#ce1126"/>' +
      '<rect y="17.4" width="30" height="2.6" fill="#ce1126"/>' +
      disco('#fff', 15, 10, 5.2) + disco('#2e8b57', 15, 10, 1.7),
  // 13 franjas y el cantón a escala; las 50 estrellas se insinúan con cuatro
  // filas de puntos, que a 16x11 px es todo lo que cabe
  US: bH('#b22234', '#fff', '#b22234', '#fff', '#b22234', '#fff', '#b22234',
         '#fff', '#b22234', '#fff', '#b22234', '#fff', '#b22234') +
      '<rect width="12" height="10.77" fill="#3c3b6e"/>' +
      '<g fill="#fff"><circle cx="1.7" cy="1.6" r=".52"/><circle cx="4.1" cy="1.6" r=".52"/>' +
      '<circle cx="6.5" cy="1.6" r=".52"/><circle cx="8.9" cy="1.6" r=".52"/>' +
      '<circle cx="2.9" cy="3.3" r=".52"/><circle cx="5.3" cy="3.3" r=".52"/>' +
      '<circle cx="7.7" cy="3.3" r=".52"/><circle cx="10.1" cy="3.3" r=".52"/>' +
      '<circle cx="1.7" cy="5" r=".52"/><circle cx="4.1" cy="5" r=".52"/>' +
      '<circle cx="6.5" cy="5" r=".52"/><circle cx="8.9" cy="5" r=".52"/>' +
      '<circle cx="2.9" cy="6.7" r=".52"/><circle cx="5.3" cy="6.7" r=".52"/>' +
      '<circle cx="7.7" cy="6.7" r=".52"/><circle cx="10.1" cy="6.7" r=".52"/>' +
      '<circle cx="1.7" cy="8.4" r=".52"/><circle cx="4.1" cy="8.4" r=".52"/>' +
      '<circle cx="6.5" cy="8.4" r=".52"/><circle cx="8.9" cy="8.4" r=".52"/></g>',
  GL: fon('#fff') + '<rect y="10" width="30" height="10" fill="#d00c33"/>' +
      '<defs><clipPath id="@UID@g"><circle cx="11" cy="10" r="5"/></clipPath></defs>' +
      '<g clip-path="url(#@UID@g)"><rect x="6" y="5" width="10" height="5" fill="#d00c33"/>' +
      '<rect x="6" y="10" width="10" height="5" fill="#fff"/></g>',

  /* ------------------------------------------------------------------ Caribe */
  CU: bH('#002a8f', '#fff', '#002a8f', '#fff', '#002a8f') + triIzq('#cb1515', 12) +
      estrella('#fff', 4.2, 10, 2.6),
  JM: fon('#000') + '<polygon points="0,0 15,10 30,0" fill="#009b3a"/>' +
      '<polygon points="0,20 15,10 30,20" fill="#009b3a"/>' +
      '<path d="M0 0 L30 20 M30 0 L0 20" stroke="#fed100" stroke-width="3" fill="none"/>',
  DO: fon('#002d62') + '<rect x="15" width="15" height="10" fill="#ce1126"/>' +
      '<rect y="10" width="15" height="10" fill="#ce1126"/>' +
      '<rect x="12.6" width="4.8" height="20" fill="#fff"/>' +
      '<rect y="7.6" width="30" height="4.8" fill="#fff"/>' + disco('#5c8a3c', 15, 10, 1.9),
  HT: bH('#00209f', '#d21034') + '<rect x="11" y="6.4" width="8" height="7.2" fill="#fff"/>' +
      disco('#d21034', 15, 10, 1.3),
  LC: fon('#66ccff') + '<polygon points="15,3.6 21.5,16.4 8.5,16.4" fill="#fff"/>' +
      '<polygon points="15,5.4 20,16.4 10,16.4" fill="#000"/>' +
      '<polygon points="15,10.4 20.6,16.8 9.4,16.8" fill="#ffce00"/>',
  KN: fon('#009e49') + '<polygon points="30,0 30,20 0,20" fill="#ce1126"/>' +
      '<path d="M0 20 L30 0" stroke="#ffcd00" stroke-width="7.5" fill="none"/>' +
      '<path d="M0 20 L30 0" stroke="#000" stroke-width="5" fill="none"/>' +
      estrella('#fff', 9.5, 13.5, 1.8) + estrella('#fff', 20.5, 6.5, 1.8),
  BS: bH('#00abc9', '#ffc72c', '#00abc9') + triIzq('#000', 11),
  AG: fon('#ce1126') + '<polygon points="3.5,0 26.5,0 15,20" fill="#fff"/>' +
      '<polygon points="5.4,0 24.6,0 15,16.8" fill="#0072c6"/>' +
      '<polygon points="7.2,0 22.8,0 15,13.6" fill="#000"/>' +
      '<path d="M9 0a6 6 0 0 0 12 0z" fill="#fcd116"/>',
  DM: fon('#006b3f') +
      '<g fill="none"><path d="M15 0V20M0 10H30" stroke="#fcd116" stroke-width="5"/>' +
      '<path d="M15 0V20M0 10H30" stroke="#000" stroke-width="3.3"/>' +
      '<path d="M15 0V20M0 10H30" stroke="#fff" stroke-width="1.6"/></g>' +
      disco('#d41c30', 15, 10, 4),
  BB: bV('#00267f', '#ffc726', '#00267f') +
      '<g fill="#000"><rect x="14.3" y="6.6" width="1.4" height="7.4"/>' +
      '<rect x="11.6" y="5.2" width="1.2" height="3.2"/><rect x="17.2" y="5.2" width="1.2" height="3.2"/>' +
      '<rect x="11.6" y="7.6" width="6.8" height="1.1"/></g>',
  TT: fon('#ce1126') + '<path d="M0 0 L30 20" stroke="#fff" stroke-width="8.5" fill="none"/>' +
      '<path d="M0 0 L30 20" stroke="#000" stroke-width="5.5" fill="none"/>',
  VC: fon('#0058a8') + '<rect x="8" width="14" height="20" fill="#fcd116"/>' +
      '<rect x="22" width="8" height="20" fill="#009e60"/>' +
      '<g fill="#009e60"><polygon points="12,6.6 13.4,9.4 12,12.2 10.6,9.4"/>' +
      '<polygon points="18,6.6 19.4,9.4 18,12.2 16.6,9.4"/>' +
      '<polygon points="15,10.8 16.4,13.6 15,16.4 13.6,13.6"/></g>',
  NL: bH('#ae1c28', '#fff', '#21468b'),

  /* ------------------------------------------------------------------ Europa */
  RU: bH('#fff', '#0039a6', '#d52b1e'),
  FR: bV('#002395', '#fff', '#ed2939'),
  DE: bH('#000', '#dd0000', '#ffce00'),
  ES: fon('#aa151b') + '<rect y="5" width="30" height="10" fill="#f1bf00"/>' +
      '<rect x="8.2" y="7.2" width="4.6" height="5.6" rx="0.7" fill="#ad1519" stroke="#8a6d3b" stroke-width="0.4"/>',
  IT: bV('#009246', '#fff', '#ce2b37'),
  UA: bH('#005bbb', '#ffd500'),
  SE: cruzN('#006aa7', '#fecc00'),
  GB: uJack(30, 20, '@UID@'),
  FI: cruzN('#fff', '#003580'),
  NO: cruzN('#ba0c2f', '#00205b', '#fff'),
  GR: bH('#0d5eaf', '#fff', '#0d5eaf', '#fff', '#0d5eaf', '#fff', '#0d5eaf', '#fff', '#0d5eaf') +
      '<rect width="11.2" height="11.2" fill="#0d5eaf"/>' +
      '<rect x="4.45" width="2.3" height="11.2" fill="#fff"/>' +
      '<rect y="4.45" width="11.2" height="2.3" fill="#fff"/>',
  PL: bH('#fff', '#dc143c'),
  AL: fon('#e41e20') +
      '<path fill="#000" d="M15 5.4l-2.8-1.4 1 2.5-3.3.5 2.4 1.7-1.7 1.4 2.6.6-.8 1.6 2.4-.3-.5 1.7 1.7-1 1.7 1-.5-1.7 2.4.3-.8-1.6 2.6-.6-1.7-1.4 2.4-1.7-3.3-.5 1-2.5z"/>',
  RO: bV('#002b7f', '#fcd116', '#ce1126'),
  RS: bH('#c6363c', '#0c4076', '#fff') +
      '<rect x="8.6" y="6.6" width="4.4" height="5.4" rx="0.6" fill="#c6363c" stroke="#edb92e" stroke-width="0.5"/>',
  HU: bH('#ce2939', '#fff', '#477050'),
  AT: bH('#ed2939', '#fff', '#ed2939'),
  CZ: bH('#fff', '#d7141a') + triIzq('#11457e', 14),
  PT: fon('#da291c') + '<rect width="12" height="20" fill="#046a38"/>' +
      disco('#ffe900', 12, 10, 3.3) + disco('#da291c', 12, 10, 2) + disco('#fff', 12, 10, 1),
  BG: bH('#fff', '#00966e', '#d62612'),
  BA: fon('#002395') + '<polygon points="7,0 23,0 23,20" fill="#fecb00"/>' +
      estrella('#fff', 9, 3, 1.3) + estrella('#fff', 13, 7, 1.3) +
      estrella('#fff', 17, 11, 1.3) + estrella('#fff', 21, 15, 1.3),
  IE: bV('#169b62', '#fff', '#ff883e'),
  BE: bV('#000', '#fae042', '#ed2939'),
  GE: fon('#fff') + '<rect x="12.6" width="4.8" height="20" fill="#ff0000"/>' +
      '<rect y="7.6" width="30" height="4.8" fill="#ff0000"/>' +
      '<g fill="#ff0000"><rect x="4.6" y="4.1" width="2.8" height="0.9"/><rect x="5.55" y="3.15" width="0.9" height="2.8"/>' +
      '<rect x="22.6" y="4.1" width="2.8" height="0.9"/><rect x="23.55" y="3.15" width="0.9" height="2.8"/>' +
      '<rect x="4.6" y="15" width="2.8" height="0.9"/><rect x="5.55" y="14.05" width="0.9" height="2.8"/>' +
      '<rect x="22.6" y="15" width="2.8" height="0.9"/><rect x="23.55" y="14.05" width="0.9" height="2.8"/></g>',
  SK: bH('#fff', '#0b4ea2', '#ee1c25') +
      '<rect x="8.4" y="6.6" width="4.6" height="5.6" rx="0.6" fill="#ee1c25" stroke="#fff" stroke-width="0.5"/>',
  MK: fon('#d20000') +
      '<g stroke="#ffe600" stroke-width="2.2"><path d="M15 10L0 0M15 10L30 0M15 10L0 20M15 10L30 20' +
      'M15 10L15 0M15 10L15 20M15 10L0 10M15 10L30 10"/></g>' + disco('#ffe600', 15, 10, 3.4),
  SI: bH('#fff', '#0000a0', '#de0000') +
      '<polygon points="9,6.4 12.4,6.4 10.7,11.4" fill="#fff" stroke="#0000a0" stroke-width="0.5"/>',
  HR: bH('#ff0000', '#fff', '#171796') +
      '<g><rect x="11.8" y="7" width="6.4" height="6" fill="#fff" stroke="#171796" stroke-width="0.4"/>' +
      '<g fill="#ff0000"><rect x="11.8" y="7" width="1.6" height="1.5"/><rect x="15" y="7" width="1.6" height="1.5"/>' +
      '<rect x="13.4" y="8.5" width="1.6" height="1.5"/><rect x="16.6" y="8.5" width="1.6" height="1.5"/>' +
      '<rect x="11.8" y="10" width="1.6" height="1.5"/><rect x="15" y="10" width="1.6" height="1.5"/>' +
      '<rect x="13.4" y="11.5" width="1.6" height="1.5"/><rect x="16.6" y="11.5" width="1.6" height="1.5"/></g></g>',
  ME: fon('#c40308') + '<rect x="1" y="1" width="28" height="18" fill="none" stroke="#d4af37" stroke-width="1.7"/>' +
      disco('#d4af37', 15, 10, 2.6),
  BY: fon('#c8313e') + '<rect y="13.33" width="30" height="6.67" fill="#007c30"/>' +
      '<rect width="4.2" height="20" fill="#fff"/>' +
      '<g fill="#c8313e"><rect x="1.1" y="1" width="2" height="2"/><rect x="1.1" y="5" width="2" height="2"/>' +
      '<rect x="1.1" y="9" width="2" height="2"/><rect x="1.1" y="13" width="2" height="2"/>' +
      '<rect x="1.1" y="17" width="2" height="2"/></g>',
  EE: bH('#0072ce', '#000', '#fff'),
  CH: fon('#da291c') + '<rect x="12.8" y="5" width="4.4" height="10" fill="#fff"/>' +
      '<rect x="10" y="7.8" width="10" height="4.4" fill="#fff"/>',
  LU: bH('#ed2939', '#fff', '#00a1de'),
  DK: cruzN('#c8102e', '#fff'),
  LT: bH('#fdb913', '#006a44', '#c1272d'),
  IS: cruzN('#02529c', '#dc1e35', '#fff'),

  /* -------------------------------------------------------------------- Asia */
  CN: fon('#de2910') + estrella('#ffde00', 6, 5.4, 3.1) + estrella('#ffde00', 11.6, 2.3, 1.1) +
      estrella('#ffde00', 13.6, 4.7, 1.1) + estrella('#ffde00', 13.6, 7.7, 1.1) +
      estrella('#ffde00', 11.6, 10, 1.1),
  IN: bH('#ff9933', '#fff', '#138808') +
      '<circle cx="15" cy="10" r="2.7" fill="none" stroke="#000080" stroke-width="0.6"/>' +
      disco('#000080', 15, 10, 0.7),
  JP: fon('#fff') + disco('#bc002d', 15, 10, 5),
  IR: bH('#239f40', '#fff', '#da0000') + disco('#da0000', 15, 10, 1.9),
  PH: bH('#0038a8', '#ce1126') + triIzq('#fff', 13) + disco('#fcd116', 4.4, 10, 1.7) +
      estrella('#fcd116', 1.8, 4, 1) + estrella('#fcd116', 1.8, 16, 1) + estrella('#fcd116', 11.2, 10, 1),
  KZ: fon('#00afca') + '<g stroke="#fec50c" stroke-width="1.6"><path d="M15 9L4 4M15 9L26 4M15 9L6 14M15 9L24 14M15 9L15 2"/></g>' +
      disco('#fec50c', 15, 9, 3.2) +
      '<path d="M9 15q6 3 12 0" stroke="#fec50c" stroke-width="1.1" fill="none"/>',
  TR: fon('#e30a17') + luna('#fff', '#e30a17', 12.8, 10, 3.8) + estrella('#fff', 19.4, 10, 1.9),
  TH: fon('#a51931') + '<rect y="3.33" width="30" height="13.34" fill="#f4f5f8"/>' +
      '<rect y="6.67" width="30" height="6.66" fill="#2d2a4a"/>',
  LA: fon('#ce1126') + '<rect y="5" width="30" height="10" fill="#002868"/>' + disco('#fff', 15, 10, 3.4),
  KR: fon('#fff') +
      '<defs><clipPath id="@UID@k"><circle cx="15" cy="10" r="4"/></clipPath></defs>' +
      '<g clip-path="url(#@UID@k)"><rect x="11" y="6" width="8" height="4" fill="#cd2e3a"/>' +
      '<rect x="11" y="10" width="8" height="4" fill="#0047a0"/></g>' +
      '<g fill="#000"><rect x="4" y="3.4" width="4" height="0.7"/><rect x="4" y="4.7" width="4" height="0.7"/>' +
      '<rect x="22" y="3.4" width="4" height="0.7"/><rect x="22" y="4.7" width="4" height="0.7"/>' +
      '<rect x="4" y="15.3" width="4" height="0.7"/><rect x="4" y="16.6" width="4" height="0.7"/>' +
      '<rect x="22" y="15.3" width="4" height="0.7"/><rect x="22" y="16.6" width="4" height="0.7"/></g>',
  MY: bH('#cc0001', '#fff', '#cc0001', '#fff', '#cc0001', '#fff', '#cc0001') +
      '<rect width="15" height="11.43" fill="#010066"/>' +
      luna('#ffcc00', '#010066', 6.4, 5.6, 2.7) + estrella('#ffcc00', 10.9, 5.6, 1.6),
  ID: bH('#ce1126', '#fff'),
  MM: bH('#fecb00', '#34b233', '#ea2839') + estrella('#fff', 15, 10, 4.2),
  UZ: bH('#0099b5', '#fff', '#1eb53a') +
      '<rect y="6.3" width="30" height="0.8" fill="#ce1126"/>' +
      '<rect y="12.9" width="30" height="0.8" fill="#ce1126"/>' +
      luna('#fff', '#0099b5', 5.4, 3.3, 2.1) + estrella('#fff', 10, 2.2, 0.9) +
      estrella('#fff', 10, 5, 0.9) + estrella('#fff', 13, 3.6, 0.9),
  KH: fon('#032ea1') + '<rect y="5" width="30" height="10" fill="#e00025"/>' +
      '<g fill="#fff"><rect x="10.8" y="12.1" width="8.4" height="1.2"/>' +
      '<polygon points="15,5.8 16.7,11.9 13.3,11.9"/><polygon points="11.6,7.6 12.9,11.9 10.3,11.9"/>' +
      '<polygon points="18.4,7.6 19.7,11.9 17.1,11.9"/></g>',
  IQ: bH('#ce1126', '#fff', '#000') + '<rect x="10.6" y="9" width="8.8" height="2" fill="#007a3d"/>',
  PK: fon('#01411c') + '<rect width="7.5" height="20" fill="#fff"/>' +
      luna('#fff', '#01411c', 17.6, 10.6, 4) + estrella('#fff', 22.6, 7.2, 1.8),
  KG: fon('#e8112d') + '<g stroke="#ffef00" stroke-width="1.5"><path d="M15 10L3 3M15 10L27 3M15 10L3 17M15 10L27 17M15 10L15 1M15 10L15 19M15 10L1 10M15 10L29 10"/></g>' +
      disco('#ffef00', 15, 10, 3.5) + '<circle cx="15" cy="10" r="2.2" fill="none" stroke="#e8112d" stroke-width="0.5"/>',
  SA: fon('#006c35') + '<rect x="6.5" y="6.6" width="17" height="1.7" fill="#fff"/>' +
      '<rect x="6.5" y="9.4" width="17" height="1.2" fill="#fff"/>' +
      '<rect x="6.5" y="12.6" width="17" height="1.1" fill="#fff"/>',
  TW: fon('#fe0000') + '<rect width="15" height="10" fill="#000095"/>' +
      '<g stroke="#fff" stroke-width="1.1"><path d="M7.5 5L7.5 1M7.5 5L7.5 9M7.5 5L4 5M7.5 5L11 5M7.5 5L5 2.5M7.5 5L10 7.5M7.5 5L10 2.5M7.5 5L5 7.5"/></g>' +
      disco('#fff', 7.5, 5, 2.3),
  TJ: fon('#cc0000') + '<rect y="5.7" width="30" height="8.6" fill="#fff"/>' +
      '<rect y="14.3" width="30" height="5.7" fill="#006600"/>' +
      '<path d="M11.5 11.4h7v-0.9l-1.2-1.8-2.3 1.4-2.3-1.4-1.2 1.8z" fill="#f8c300"/>',
  VN: fon('#da251d') + estrella('#ffff00', 15, 10, 5.2),
  AF: bV('#000', '#d32011', '#007a36') + disco('#fff', 15, 10, 2.5),
  IL: fon('#fff') + '<rect y="3" width="30" height="2.3" fill="#0038b8"/>' +
      '<rect y="14.7" width="30" height="2.3" fill="#0038b8"/>' +
      '<g fill="none" stroke="#0038b8" stroke-width="0.8">' +
      '<polygon points="15,6.4 18.4,12.3 11.6,12.3"/><polygon points="15,13.6 11.6,7.7 18.4,7.7"/></g>',
  AM: bH('#d90012', '#0033a0', '#f2a800'),
  JO: bH('#000', '#fff', '#007a3d') + triIzq('#ce1126', 12) + estrella('#fff', 4.4, 10, 1.5),
  LK: fon('#ffbe29') + '<rect x="1.2" y="1.2" width="27.6" height="17.6" fill="#8d153a"/>' +
      '<rect x="2.4" y="2.4" width="4.6" height="15.2" fill="#00534e"/>' +
      '<rect x="7.4" y="2.4" width="4.6" height="15.2" fill="#eb7400"/>' +
      '<rect x="14.2" y="5" width="1.6" height="10" fill="#ffbe29"/>' + disco('#ffbe29', 19.6, 10, 2.4),
  KP: fon('#ed1c27') + '<rect width="30" height="4" fill="#024fa2"/>' +
      '<rect y="16" width="30" height="4" fill="#024fa2"/>' +
      '<rect y="4" width="30" height="1.2" fill="#fff"/>' +
      '<rect y="14.8" width="30" height="1.2" fill="#fff"/>' +
      disco('#fff', 10.5, 10, 3.5) + estrella('#ed1c27', 10.5, 10, 2.5),
  MN: bV('#c4272f', '#015197', '#c4272f') +
      '<g fill="#f9cf02"><circle cx="5" cy="5.2" r="1.1"/><polygon points="5,7.2 6.3,9.8 3.7,9.8"/>' +
      '<rect x="3.7" y="10.8" width="2.6" height="1"/><rect x="3.7" y="12.8" width="2.6" height="1"/>' +
      '<rect x="3.7" y="14.8" width="2.6" height="1"/></g>',
  CY: fon('#fff') +
      '<path fill="#d57800" d="M10.6 7.6l3.4-1.2 4.4 1.3 3.2 1.9-1.6 2.1-3.4 1-3.8-1.3-2.8-1.4z"/>' +
      '<path d="M12.6 13.6q2.4 2.2 4.8 0" stroke="#4e5b31" stroke-width="0.8" fill="none"/>',
  AZ: bH('#00b5e2', '#ef3340', '#509e2f') + luna('#fff', '#ef3340', 13.6, 10, 2.3) +
      estrella('#fff', 17.4, 10, 1.3),
  SY: bH('#ce1126', '#fff', '#000') + estrella('#007a3d', 11, 10, 1.9) + estrella('#007a3d', 19, 10, 1.9),
  TM: fon('#28ae66') + '<rect x="3.4" width="4.2" height="20" fill="#c1272d"/>' +
      luna('#fff', '#28ae66', 13.4, 6.6, 2.5) + estrella('#fff', 17.4, 4.6, 0.9) +
      estrella('#fff', 18.6, 7, 0.9) + estrella('#fff', 17.4, 9.4, 0.9),
  OM: fon('#fff') + '<rect y="6.67" width="30" height="6.66" fill="#db161b"/>' +
      '<rect y="13.33" width="30" height="6.67" fill="#008000"/>' +
      '<rect width="8" height="20" fill="#db161b"/>' + disco('#fff', 4, 4, 1.5),
  NP: fon('#fff') +
      '<polygon points="3,1.4 3,18.6 17.4,18.6 7.6,10.6 19.4,10.6 3,1.4" fill="#dc143c" stroke="#003893" stroke-width="1.3" stroke-linejoin="round"/>' +
      disco('#fff', 7, 14.8, 1.3) + disco('#fff', 7.8, 5.6, 1.2),
  BD: fon('#006a4e') + disco('#f42a41', 13.4, 10, 4.7),
  BH: fon('#fff') +
      '<polygon points="9,0 12,2 9,4 12,6 9,8 12,10 9,12 12,14 9,16 12,18 9,20 30,20 30,0" fill="#ce1126"/>',
  QA: fon('#fff') +
      '<polygon points="9,0 12,2 9,4 12,6 9,8 12,10 9,12 12,14 9,16 12,18 9,20 30,20 30,0" fill="#8d1b3d"/>',
  LB: fon('#fff') + '<rect width="30" height="5" fill="#ed1c24"/>' +
      '<rect y="15" width="30" height="5" fill="#ed1c24"/>' +
      '<polygon points="15,5.8 18.6,13.2 11.4,13.2" fill="#00a850"/>' +
      '<rect x="14.4" y="12.8" width="1.2" height="1.8" fill="#00a850"/>',
  SG: bH('#ef3340', '#fff') + luna('#fff', '#ef3340', 6.6, 5, 2.7) +
      estrella('#fff', 11.4, 3.4, 0.9) + estrella('#fff', 13, 5.6, 0.9) + estrella('#fff', 11.4, 7.6, 0.9),
  AE: '<rect width="7.5" height="20" fill="#ce1126"/>' +
      '<rect x="7.5" width="22.5" height="6.67" fill="#00732f"/>' +
      '<rect x="7.5" y="6.67" width="22.5" height="6.66" fill="#fff"/>' +
      '<rect x="7.5" y="13.33" width="22.5" height="6.67" fill="#000"/>',

  /* ------------------------------------------------------------------ África */
  ZA: '<rect width="30" height="10" fill="#de3831"/><rect y="10" width="30" height="10" fill="#002395"/>' +
      '<path d="M-1 0.8 L13 10 L-1 19.2 M13 10 H30" fill="none" stroke="#fff" stroke-width="7.2"/>' +
      '<path d="M-1 2.6 L11.4 10 L-1 17.4 M11.4 10 H30" fill="none" stroke="#007a4d" stroke-width="4"/>' +
      '<polygon points="0,0.6 9.4,10 0,19.4" fill="#000"/>' +
      '<polygon points="0,3.2 6,10 0,16.8" fill="#ffb612"/>',
  ZW: bH('#319208', '#ffd200', '#de2010', '#000', '#de2010', '#ffd200', '#319208') +
      '<polygon points="0,0 11,10 0,20" fill="#fff"/>' + estrella('#de2010', 4, 10, 2.7),
  DZ: bV('#006233', '#fff') + luna('#d21034', '#fff', 15.4, 10, 3.5) + estrella('#d21034', 18.8, 10, 1.7),
  EG: bH('#ce1126', '#fff', '#000') +
      '<path fill="#c09300" d="M15 7.4l2.6 1.3-1.1 2.4h-3l-1.1-2.4z"/>',
  SO: fon('#4189dd') + estrella('#fff', 15, 10, 5.6),
  MA: fon('#c1272d') + estrella('#006233', 15, 10, 4.6),
  ZM: fon('#198a00') + '<rect x="19" y="10" width="3.3" height="10" fill="#de2010"/>' +
      '<rect x="22.3" y="10" width="3.3" height="10" fill="#000"/>' +
      '<rect x="25.6" y="10" width="3.4" height="10" fill="#ef7d00"/>' +
      '<path fill="#ef7d00" d="M21.6 3.2l2.6 2 2.6-2-1.5 4.4h-2.2z"/>',
  CD: fon('#007fff') + '<path d="M-2 18 L32 2" stroke="#f7d618" stroke-width="6" fill="none"/>' +
      '<path d="M-2 18 L32 2" stroke="#ce1021" stroke-width="3.6" fill="none"/>' +
      estrella('#f7d618', 4.6, 4.4, 2.5),
  NA: fon('#003580') + '<polygon points="30,0 30,20 0,20" fill="#009543"/>' +
      '<path d="M0 20 L30 0" stroke="#fff" stroke-width="8.5" fill="none"/>' +
      '<path d="M0 20 L30 0" stroke="#d21034" stroke-width="5" fill="none"/>' +
      disco('#ffce00', 6.6, 5, 2.2),
  GH: bH('#ce1126', '#fcd116', '#006b3f') + estrella('#000', 15, 10, 2.7),
  TN: fon('#e70013') + disco('#fff', 15, 10, 5) + luna('#e70013', '#fff', 14.4, 10, 3) +
      estrella('#e70013', 16.4, 10, 1.5),
  TZ: fon('#1eb53a') + '<polygon points="30,0 30,20 0,20" fill="#00a3dd"/>' +
      '<path d="M0 20 L30 0" stroke="#fcd116" stroke-width="8.5" fill="none"/>' +
      '<path d="M0 20 L30 0" stroke="#000" stroke-width="5" fill="none"/>',
  MG: '<rect width="10" height="20" fill="#fff"/>' +
      '<rect x="10" width="20" height="10" fill="#fc3d32"/>' +
      '<rect x="10" y="10" width="20" height="10" fill="#007e3a"/>',
  LY: fon('#000') + '<rect width="30" height="5" fill="#e70013"/>' +
      '<rect y="15" width="30" height="5" fill="#239e46"/>' +
      luna('#fff', '#000', 13.8, 10, 2.7) + estrella('#fff', 17.4, 10, 1.4),
  ET: bH('#078930', '#fcdd09', '#da121a') + disco('#0f47af', 15, 10, 4.2) + estrella('#fcdd09', 15, 10, 2.7),
  BW: fon('#75aadb') + '<rect y="7.2" width="30" height="5.6" fill="#fff"/>' +
      '<rect y="8.4" width="30" height="3.2" fill="#000"/>',
  MZ: bH('#007168', '#000', '#fcd116') +
      '<rect y="6.1" width="30" height="0.8" fill="#fff"/>' +
      '<rect y="13.1" width="30" height="0.8" fill="#fff"/>' +
      triIzq('#d21034', 11) + estrella('#fff', 4, 10, 2.3),
  GN: bV('#ce1126', '#fcd116', '#009460'),
  UG: bH('#000', '#fcdc04', '#d90000', '#000', '#fcdc04', '#d90000') +
      disco('#fff', 15, 10, 4.2) + disco('#d90000', 15, 10, 1.5),
  SL: bH('#1eb53a', '#fff', '#0072c6'),
  CI: bV('#f77f00', '#fff', '#009e60'),
  KE: fon('#fff') + '<rect width="30" height="6" fill="#000"/>' +
      '<rect y="7" width="30" height="6" fill="#bb0000"/>' +
      '<rect y="14" width="30" height="6" fill="#006600"/>' +
      '<ellipse cx="15" cy="10" rx="2.1" ry="4.2" fill="#fff" stroke="#bb0000" stroke-width="0.6"/>',
  ML: bV('#14b53a', '#fcd116', '#ce1126'),
  LR: bH('#bf0a30', '#fff', '#bf0a30', '#fff', '#bf0a30', '#fff', '#bf0a30') +
      '<rect width="11.5" height="11.43" fill="#002868"/>' + estrella('#fff', 5.75, 5.7, 3.1),
  GA: bH('#009e60', '#fcd116', '#3a75c4'),
  BF: bH('#ef2b2d', '#009e49') + estrella('#fcd116', 15, 10, 3.1),
  NE: bH('#e05206', '#fff', '#0db02b') + disco('#e05206', 15, 10, 2.7),
  SD: bH('#d21034', '#fff', '#000') + triIzq('#007229', 11),
  NG: bV('#008751', '#fff', '#008751'),
  SN: bV('#00853f', '#fdef42', '#e31b23') + estrella('#00853f', 15, 10, 2.7),
  AO: bH('#ce1126', '#000') +
      '<circle cx="15" cy="10" r="2.7" fill="none" stroke="#f9d616" stroke-width="0.8"/>' +
      '<rect x="10.8" y="9.4" width="8.4" height="1.2" fill="#f9d616"/>',
  MW: bH('#000', '#ce1126', '#339e35') + '<path fill="#ce1126" d="M10.8 6.2a4.2 4.2 0 0 1 8.4 0z"/>',
  MR: fon('#006233') + '<rect width="30" height="2.4" fill="#cd2a3e"/>' +
      '<rect y="17.6" width="30" height="2.4" fill="#cd2a3e"/>' +
      '<path d="M9.6 8.4a5.4 5.4 0 0 0 10.8 0" fill="none" stroke="#ffc400" stroke-width="1.7"/>' +
      estrella('#ffc400', 15, 7.2, 1.7),
  CG: fon('#009543') + '<polygon points="18,0 30,0 12,20 0,20" fill="#fbde4a"/>' +
      '<polygon points="30,0 30,20 12,20" fill="#dc241f"/>',
  SZ: fon('#3e5eb9') + '<rect y="3.6" width="30" height="12.8" fill="#ffd900"/>' +
      '<rect y="5.2" width="30" height="9.6" fill="#b10c0c"/>' +
      '<rect x="7" y="9.2" width="16" height="1.7" fill="#fff" stroke="#000" stroke-width="0.4"/>',
  CM: bV('#007a5e', '#ce1126', '#fcd116') + estrella('#fcd116', 15, 10, 2.7),
  BI: fon('#1eb53a') + '<polygon points="0,0 30,0 15,10" fill="#ce1126"/>' +
      '<polygon points="0,20 30,20 15,10" fill="#ce1126"/>' +
      '<path d="M0 0 L30 20 M30 0 L0 20" stroke="#fff" stroke-width="3.6" fill="none"/>' +
      disco('#fff', 15, 10, 4.3) + estrella('#ce1126', 15, 7.6, 1.3) +
      estrella('#ce1126', 12.9, 11.4, 1.3) + estrella('#ce1126', 17.1, 11.4, 1.3),
  TG: bH('#006a4e', '#ffce00', '#006a4e', '#ffce00', '#006a4e') +
      '<rect width="12" height="12" fill="#d21034"/>' + estrella('#fff', 6, 6, 3.1),
  RW: fon('#00a1de') + '<rect y="11" width="30" height="4.5" fill="#fad201"/>' +
      '<rect y="15.5" width="30" height="4.5" fill="#20603d"/>' + disco('#e5be01', 24, 5.4, 2.3),
  EH: bH('#000', '#fff', '#007a3d') + triIzq('#c4111b', 11) +
      luna('#c4111b', '#fff', 18.6, 10, 2.5) + estrella('#c4111b', 22, 10, 1.4),
  LS: fon('#fff') + '<rect width="30" height="5" fill="#00209f"/>' +
      '<rect y="15" width="30" height="5" fill="#009543"/>' +
      '<path fill="#000" d="M12.3 12.6h5.4L15 7.2z"/>',
  BJ: '<rect width="10" height="20" fill="#008751"/>' +
      '<rect x="10" width="20" height="10" fill="#fcd116"/>' +
      '<rect x="10" y="10" width="20" height="10" fill="#e8112d"/>',
  GM: fon('#fff') + '<rect width="30" height="6" fill="#ce1126"/>' +
      '<rect y="7" width="30" height="6" fill="#0c1c8c"/>' +
      '<rect y="14" width="30" height="6" fill="#3a7728"/>',

  /* ------------------------------------------------------ Oceanía y Antártida */
  NZ: fon('#00247d') + uJack(15, 10, '@UID@nz') +
      estrella('#cc142b', 22, 5, 1.4) + estrella('#cc142b', 25.6, 9.4, 1.4) +
      estrella('#cc142b', 22, 14.6, 1.4) + estrella('#cc142b', 18.8, 9.8, 1.2),
  PG: fon('#ce1126') + '<polygon points="0,0 0,20 30,20" fill="#000"/>' +
      '<path fill="#fcd116" d="M19 4.6l5.6 1 3.4-1.8-1.6 3.6 2.4 1-4.4 1-1.8 2.6-1-2.6-3.4-1z"/>' +
      '<g fill="#fff"><circle cx="7" cy="6" r="1.1"/><circle cx="4" cy="11" r="1.1"/>' +
      '<circle cx="10" cy="12.4" r="1.1"/><circle cx="7" cy="17" r="1.1"/>' +
      '<circle cx="5.4" cy="13.8" r="0.7"/></g>',
  NC: bH('#002b7f', '#ed1c24', '#009543') + disco('#fbde4a', 15, 10, 4.2) +
      '<path d="M15 5.8v8.4M10.8 10h8.4" stroke="#000" stroke-width="0.8" fill="none"/>',
  FJ: fon('#68bfe5') + uJack(15, 10, '@UID@fj') +
      '<rect x="19" y="4.8" width="7.4" height="9.4" rx="1" fill="#fff" stroke="#ce1126" stroke-width="0.5"/>' +
      '<rect x="19" y="4.8" width="7.4" height="2.2" fill="#ce1126"/>' +
      '<rect x="22.3" y="7" width="0.8" height="7.2" fill="#ce1126"/>',
  NR: fon('#002b7f') + '<rect y="9.2" width="30" height="1.6" fill="#ffc726"/>' +
      estrella('#fff', 8, 14.6, 2.5),
  SB: fon('#0051ba') + '<polygon points="0,20 30,20 30,0" fill="#215b33"/>' +
      '<path d="M0 20 L30 0" stroke="#fcd116" stroke-width="2.3" fill="none"/>' +
      '<g fill="#fff"><circle cx="4.4" cy="3" r="1"/><circle cx="10.4" cy="3" r="1"/>' +
      '<circle cx="4.4" cy="8" r="1"/><circle cx="10.4" cy="8" r="1"/><circle cx="7.4" cy="5.5" r="1"/></g>',
  PW: fon('#4aadd6') + disco('#ffde00', 12.4, 10, 5),
  VU: fon('#d21034') + '<rect y="10" width="30" height="10" fill="#009543"/>' +
      '<path d="M0 10 H30" stroke="#000" stroke-width="3" fill="none"/>' +
      '<path d="M0 10 H30" stroke="#fdce12" stroke-width="1.4" fill="none"/>' +
      '<polygon points="0,0 13,10 0,20" fill="#000"/>' +
      '<path d="M4.6 8.4q2.4 1.6 0 3.2" stroke="#fdce12" stroke-width="0.9" fill="none"/>',
  AQ: fon('#3a7ca8') +
      '<path fill="#fff" d="M15 4.4c4.2 0 7.2 2.3 7.2 5.6s-3 5.6-7.2 5.6-7.2-2.3-7.2-5.6 3-5.6 7.2-5.6z"/>'
  };
})();
let _nBandera = 0;
function banderaSvg(iso, titulo) {
  const d = BANDERA[iso];
  if (!d) return '';
  const uid = 'bnd' + (++_nBandera);
  return `<svg class="bandera" viewBox="0 0 30 20" role="img" aria-label="Bandera de ${esc(titulo || iso)}">` +
         d.replace(/@UID@/g, uid) + '</svg>';
}

/* El SGB identifica el estado brasileño por su sigla (RS, MG, BA…). Aquí se
   traduce sólo para mostrar: el dato guardado sigue siendo la sigla. Se hace en
   el front y no en el script de datos porque varios nombres llevan tilde y
   PowerShell 5.1 los corrompe dentro de un .ps1. */
const REGION_LABEL = {
  AC: 'Acre', AL: 'Alagoas', AP: 'Amapá', AM: 'Amazonas', BA: 'Bahía',
  CE: 'Ceará', DF: 'Distrito Federal', ES: 'Espírito Santo', GO: 'Goiás',
  MA: 'Maranhão', MT: 'Mato Grosso', MS: 'Mato Grosso do Sul', MG: 'Minas Gerais',
  PA: 'Pará', PB: 'Paraíba', PR: 'Paraná', PE: 'Pernambuco', PI: 'Piauí',
  RJ: 'Río de Janeiro', RN: 'Río Grande do Norte', RS: 'Río Grande do Sul',
  RO: 'Rondônia', RR: 'Roraima', SC: 'Santa Catarina', SP: 'São Paulo',
  SE: 'Sergipe', TO: 'Tocantins'
};
const regionLabel = r => (r && REGION_LABEL[r]) || r;

/* Las fuentes NO se mezclan ni se deduplican entre sí: tienen calidad y
   vigencia muy distintas. Cada país tiene exactamente una, así que hoy ningún
   yacimiento puede salir dos veces por venir de dos orígenes distintos.

   Las cinco primeras son el bloque que estaba en el Excel propio. Se abrió por
   servicio geológico nacional en vez de dejarlo como una sola "Compilación
   Geoinnova", porque el dato es de ellos. Ojo con una cosa: el Excel no trae
   una columna que diga de qué servicio salió cada fila, así que la atribución
   es por país, y no está registrada la edición ni el año de descarga.

   MRDS es del USGS y está congelada desde 2011: sólo queda para Ecuador,
   Paraguay y Venezuela, donde no hay nada mejor disponible de forma abierta. */
const FUENTE_LABEL = {
  sernageomin:   'SERNAGEOMIN · Chile',
  segemar:       'SEGEMAR · Argentina',
  ingemmet:      'INGEMMET · Perú',
  sergeomin:     'SERGEOMIN · Bolivia',
  geoscience_au: 'Geoscience Australia',
  sgb:           'SGB · Serv. Geológico de Brasil',
  sgc:           'SGC · Serv. Geológico Colombiano',
  dinamige:      'DINAMIGE · Uruguay',
  mrds:          'USGS MRDS',
  geoinnova:     'Compilación Geoinnova'   // reserva: fila de país no reconocido
};
/* Versión corta, para la columna de la tabla y para el pie */
const FUENTE_CORTA = {
  sernageomin: 'SERNAGEOMIN', segemar: 'SEGEMAR', ingemmet: 'INGEMMET',
  sergeomin: 'SERGEOMIN', geoscience_au: 'Geoscience AU',
  sgb: 'SGB', sgc: 'SGC', dinamige: 'DINAMIGE', mrds: 'MRDS',
  geoinnova: 'Geoinnova'
};
/* Nombre completo del servicio y su país, para el aviso de la ficha */
const SERVICIO_EXCEL = {
  sernageomin:   ['Servicio Nacional de Geología y Minería (SERNAGEOMIN)', 'Chile'],
  segemar:       ['Servicio Geológico Minero Argentino (SEGEMAR)', 'Argentina'],
  ingemmet:      ['Instituto Geológico, Minero y Metalúrgico (INGEMMET)', 'Perú'],
  sergeomin:     ['Servicio Geológico Minero (SERGEOMIN)', 'Bolivia'],
  geoscience_au: ['Geoscience Australia', 'Australia']
};

/* Color por grupo. Sólo tres tonos categóricos (los tres primeros slots de la
   paleta de referencia, los únicos validados para todos los pares) más el gris
   neutro para "sin dato". "Mixto" comparte el azul del metálico porque contiene
   metales; el valor exacto sigue visible en la ficha y en la tabla.          */
const COLOR = {
  claro:  { s1: '#2a78d6', s2: '#eb6834', s3: '#1baf7a', gris: '#898781' },
  oscuro: { s1: '#3987e5', s2: '#d95926', s3: '#199e70', gris: '#898781' }
};
/* COLOR sigue usándose para la barra de los gráficos (serie única, slot 1). */

/* Color del punto = PAÍS.
   Son 11 países y la paleta de referencia sólo garantiza separación para
   daltonismo hasta 8 tonos, así que los tres últimos salen de fuera de ella.
   Por eso el país nunca se identifica sólo por color: aparece en la leyenda,
   en las pestañas, en la ficha y en la tabla. Los tonos se repartieron para
   que países vecinos nunca queden con colores parecidos. */
const COLOR_PAIS = {
  claro: {
    Chile:'#2a78d6', Argentina:'#eb6834', Brasil:'#1baf7a', Peru:'#eda100',
    Bolivia:'#e34948', Colombia:'#e87ba4', Venezuela:'#4a3aa7', Ecuador:'#008300',
    Paraguay:'#8a5a2b', Uruguay:'#00868f', Australia:'#6b6b68'
  },
  oscuro: {
    Chile:'#3987e5', Argentina:'#d95926', Brasil:'#199e70', Peru:'#c98500',
    Bolivia:'#e66767', Colombia:'#d55181', Venezuela:'#9085e9', Ecuador:'#1a9e1a',
    Paraguay:'#b07a42', Uruguay:'#1aa0a8', Australia:'#9a9a95'
  }
};
const paisColor = () => COLOR_PAIS[temaOscuro() ? 'oscuro' : 'claro'];

/* ---------------------------------------------------------------- MODOS DE COLOR

   Por qué los conjuntos de color son los que son, y no otros:

   Un mapa de puntos es el caso difícil para el color. En un gráfico de barras
   sólo hay que distinguir las barras vecinas; acá CUALQUIER punto puede quedar
   pegado a cualquier otro, así que hay que distinguir TODOS los pares.

   Las paletas se pasaron por el validador de la guía de visualización, que mide
   la separación real entre colores (ΔE en OKLab, con simulación de daltonismo),
   en los dos temas y con todos los pares. El resultado, buscando por fuerza
   bruta la mejor combinación posible de la paleta del proyecto:

       4 colores (gris incluido) -> peor par 17,0   PASA el piso duro de 15
       5 colores                 -> peor par 14,2   ya no pasa
       6 colores                 -> peor par 11,9
       7 colores                 -> peor par 10,6
       8 colores                 -> peor par  9,8

   O sea: en un mapa NO se pueden tener más de cuatro colores de verdad
   distinguibles. Por eso cada modo usa el mejor conjunto que arrojó la búsqueda
   para su cantidad de categorías, y por eso la leyenda con los conteos está
   SIEMPRE en pantalla y la categoría se repite en la ficha y en la tabla: el
   color acompaña, nunca es lo único que identifica.

   El color por país (11 colores, peor par 7,1) ya era así antes de esto y se
   deja igual para no cambiarle el mapa a quien ya lo conoce.

   "Precisión" es el único que NO es categórico sino ordinal (poco a mucho
   error), así que lleva una rampa de un solo tono, validada aparte. */
const GRIS_SIN_DATO = '#898781';

const MODOS_COLOR = {
  pais: {
    label: 'País',
    prop: 'pais',
    colores: COLOR_PAIS,
    etiqueta: v => paisLabel(v),
    resto: 'Otro país',
    nota: 'El color indica el país.'
  },
  grupo: {
    label: 'Grupo de recurso',
    prop: 'grupo',
    // conjunto validado: gris + azul + amarillo + magenta + verde (peor par 14,2)
    colores: {
      claro:  { metalico:'#2a78d6', no_metalico:'#eda100', mixto:'#e87ba4', energetico:'#008300' },
      oscuro: { metalico:'#3987e5', no_metalico:'#c98500', mixto:'#d55181', energetico:'#008300' }
    },
    etiqueta: v => GRUPO_LABEL[v] || v,
    resto: 'Sin clasificar',
    nota: 'El color indica si el recurso es metálico, no metálico, energético o mixto.'
  },
  estado: {
    label: 'Estado operativo',
    prop: 'estado',
    // conjunto validado: gris + azul + naranjo + aqua + amarillo + magenta + verde
    // (peor par 10,6). Son los seis estados más frecuentes; el resto, más los
    // "sin información", caen al gris. La leyenda dice cuántos son.
    colores: {
      claro:  { produccion:'#008300', con_mina:'#2a78d6', no_explotado:'#eda100',
                garimpo:'#1baf7a', paralizado:'#eb6834', exploracion:'#e87ba4' },
      oscuro: { produccion:'#008300', con_mina:'#3987e5', no_explotado:'#c98500',
                garimpo:'#199e70', paralizado:'#d95926', exploracion:'#d55181' }
    },
    etiqueta: v => ESTADO_LABEL[v] || v,
    resto: 'Sin información y otros',
    nota: 'El color indica el estado operativo. Los estados menos frecuentes y los ' +
          'que no lo declaran van en gris.'
  },
  commodity: {
    label: 'Commodity principal',
    prop: 'com_color',
    /* Nueve colores. Son un SUBCONJUNTO de la paleta de país, que ya estaba
       validada con 11: quitar colores sólo puede quitar pares, así que el peor
       par de este subconjunto es por fuerza igual o mejor que el 7,1 de aquél.
       Por eso no hace falta volver a pasar el validador.

       Son los nueve commodities principales más frecuentes. Cubren 24.800 de
       los 37.348 puntos que tienen commodity; el resto cae al gris junto con
       los que no tienen ninguno. Ag y W están empatados (1.011 contra 1.010),
       así que entran los dos en vez de inventar un desempate. */
    colores: {
      claro:  { Au:'#eda100', Cu:'#eb6834', Fe:'#e34948', Ag:'#00868f',
                Pb:'#4a3aa7', Mn:'#8a5a2b', Al:'#2a78d6', P:'#1baf7a',
                W:'#e87ba4' },
      oscuro: { Au:'#c98500', Cu:'#d95926', Fe:'#e66767', Ag:'#1aa0a8',
                Pb:'#9085e9', Mn:'#b07a42', Al:'#3987e5', P:'#199e70',
                W:'#d55181' }
    },
    etiqueta: v => comTexto(v),
    resto: 'Otros y sin commodity',
    nota: 'El color indica el commodity principal. MRDS declara cuál lo es; en las demás ' +
          'fuentes se toma el primero que anotó el origen, así que ahí es un supuesto. ' +
          'Los commodities menos frecuentes y los puntos sin ninguno van en gris.'
  },
  precision: {
    label: 'Precisión de la coordenada',
    prop: 'precision_m',
    // ORDINAL: rampa azul de un solo tono, de poco a mucho error. Validada con
    // validateOrdinal: 5 pasos es el máximo que admite el tema claro sin que dos
    // escalones queden indistinguibles, así que los dos peores comparten color.
    colores: {
      claro:  { 1:'#86b6ef', 11:'#5598e7', 111:'#2a78d6', 1110:'#1c5cab',
                11100:'#104281', 111000:'#104281' },
      oscuro: { 1:'#cde2fb', 11:'#86b6ef', 111:'#3987e5', 1110:'#256abf',
                11100:'#184f95', 111000:'#184f95' }
    },
    etiqueta: v => precisionCorta(Number(v)),
    resto: 'No declarada',
    nota: 'Mientras más oscuro, menos precisa es la coordenada. Las fuentes oficiales ' +
          'no declaran precisión y por eso van en gris: no es que sea mala, es que no se sabe.',
    ordinal: true
  }
};
const modoColor = () => MODOS_COLOR[S.color] || MODOS_COLOR.pais;
/* Tabla de colores del modo activo en el tema activo */
const coloresActivos = () => modoColor().colores[temaOscuro() ? 'oscuro' : 'claro'];
/* La clave con la que se agrupa un punto (el valor si tiene color propio, o el
   gris del "resto") se calcula dentro de pintarMapa, con el modo y la paleta
   ya resueltos fuera del bucle. Acá había una función claveColor() que los
   resolvía por punto y costaba 328 ms: se quitó para no dejar dos versiones
   de la misma regla que puedan separarse con el tiempo. La regla tiene que
   seguir coincidiendo con el `match` de MapLibre en pinturaPuntos(), que manda
   todo lo no listado al color por defecto. */

/* Mapas base SIN API key.
   Ojo: CARTO (basemaps.cartocdn.com) ya no sirve teselas libres. Responde
   HTTP 200 pero devuelve una imagen con la marca "API KEY REQUIRED", así que
   un chequeo de código de estado no basta: hay que comparar dos teselas
   distintas y ver que no sean idénticas. Lo mismo pasa con los servicios
   Canvas de Esri (World_Light_Gray_Base / World_Dark_Gray_Base).
   Los de abajo están verificados devolviendo teselas reales y distintas. */
const BASES = {
  estandar: {
    tiles: ['https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}'],
    attr: '© Esri, OpenStreetMap y colaboradores', maxzoom: 19
  },
  satelite: {
    tiles: ['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'],
    attr: 'Imágenes © Esri', maxzoom: 19
  },
  topo: {
    tiles: ['https://a.tile.opentopomap.org/{z}/{x}/{y}.png',
            'https://b.tile.opentopomap.org/{z}/{x}/{y}.png',
            'https://c.tile.opentopomap.org/{z}/{x}/{y}.png'],
    attr: '© OpenTopoMap, © OpenStreetMap', maxzoom: 17
  }
};

/* ------------------------------------------------------------ utilidades */
const $  = s => document.querySelector(s);
const $$ = s => Array.from(document.querySelectorAll(s));
const nf = new Intl.NumberFormat('es-CL');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c =>
  ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const deacc = s => String(s ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

function precisionTexto(m) {
  if (m == null) return '—';
  if (m <= 1)     return '~1 m (5+ decimales)';
  if (m <= 11)    return '~11 m (4 decimales)';
  if (m <= 111)   return '~110 m (3 decimales)';
  if (m <= 1110)  return '~1,1 km (2 decimales)';
  if (m <= 11100) return '~11 km (1 decimal)';
  return '~111 km (sin decimales)';
}
/* Ojo con el null: las fuentes oficiales no declaran precisión de coordenada, y
   sin este guardia `null <= 1` da true en JS y se mostraría "1 m", que sería
   justo la lectura más optimista y más falsa. */
const precisionCorta = m =>
  m == null ? '—' :
  m <= 1 ? '1 m' : m <= 11 ? '11 m' : m <= 111 ? '110 m' : m <= 1110 ? '1,1 km' : m <= 11100 ? '11 km' : '111 km';

/* ------------------------------------------------------------- estado UI */
const S = {
  todos: [],           // el conjunto que lee TODO el resto del visor
  todosBase: [],       // lo que se ve siempre
  extraTon: [],        // sólo se suman con "sólo con tonelaje" (ver recomponerTodos)
  filtradas: [],
  continente: '',
  pais: '',
  region: '',
  fuentes: new Set(),
  grupos: new Set(),
  commodities: new Set(),
  estados: new Set(),
  tonelajes: new Set(),
  soloTonelaje: false,   // ver ESCALA_TON: filtra y cambia el tamaño a la vez
  geoinnova: false,
  texto: '',
  base: 'estandar',
  color: 'pais',       // por qué se colorea el punto: ver MODOS_COLOR
  pagina: 1,
  porPagina: 100,
  orden: 'nombre',
  ordenAsc: true,
  seleccion: null
};
let map = null, mapListo = false;

/* Estado de la tabla. VA ACÁ ARRIBA Y NO JUNTO A pintarTabla(), que es donde
   se usa, por una razón concreta:

   El visor arranca de dos maneras. Servido por HTTP, iniciar() corre dentro
   del .then() del fetch, o sea DESPUÉS de que el script entero se ejecutó.
   En el archivo único del script 04 los datos van incrustados, así que
   iniciar() corre EN MEDIO del script. Un `let` declarado más abajo todavía
   no existe en ese momento (zona muerta temporal) y revienta con "Cannot
   access before initialization".

   Pasó de verdad: el archivo único quedaba en "Cargando…" para siempre
   mientras el visor servido funcionaba perfecto. No da error en consola de
   forma visible y los datos SÍ estaban cargados, así que parece un cuelgue.
   Todo estado nuevo que use algo llamado desde iniciar() va acá arriba. */
let tablaPendiente = null;
// orden ya calculado, para no rehacerlo al cambiar de página. `ref` es la
// identidad del arreglo: aplicar() crea uno nuevo en cada filtro, así que
// comparar la referencia basta para saber si el orden sigue valiendo.
let ordenCache = { ref: null, col: null, asc: null, filas: null };

/* Tramos del filtro de tonelaje. Mismos cortes que la escala de tamaño 1 a 5
   (ver NivelMt en enriquecer.cs), para que el filtro y el tamaño del símbolo
   cuenten la misma historia y no una cada uno.
   'nada' es un tramo propio y no "todo lo demás": de 54.718 puntos sólo 2.802
   declaran tonelaje, así que sin ese tramo el filtro sería inservible.
   VA ACÁ ARRIBA por lo dicho justo encima: construirFiltrosFijos() lo usa, y
   esa función se llama desde iniciar(). Declarado más abajo, el archivo único
   se quedaba en "Cargando…" con los datos ya cargados, y el visor servido
   funcionaba perfecto. Pasó, y es la segunda vez. */
const TONELAJE = [
  { k: 'mt1', et: 'Menos de 1 Mt',     min: 0,    max: 1 },
  { k: 'mt2', et: 'De 1 a 10 Mt',      min: 1,    max: 10 },
  { k: 'mt3', et: 'De 10 a 100 Mt',    min: 10,   max: 100 },
  { k: 'mt4', et: 'De 100 a 1.000 Mt', min: 100,  max: 1000 },
  { k: 'mt5', et: 'Más de 1.000 Mt',   min: 1000, max: Infinity },
  { k: 'nada', et: 'Sin tonelaje declarado', min: null, max: null }
];

/* Acá estaba FACTOR_TAM, los factores de la casilla "Tamaño según yacimiento"
   ({1:0.75, 2:0.95, 3:1.25, 4:1.55, 5:1.9}). Se quitó junto con la casilla el
   2026-11-10. El campo `tamano` del dato sigue existiendo y se muestra en la
   ficha; lo único que se fue es la escala del símbolo por nivel. */

/* Escala del modo "Sólo con tonelaje": el radio sale del tonelaje REAL, no del
   nivel 1 a 5. Con los niveles, un yacimiento de 1.100 Mt y uno de 3.000 se
   verían idénticos, que es justo lo que este modo quiere distinguir.
   Las paradas van por órdenes de magnitud y no en lineal: entre 0,1 Mt y
   10.000 Mt hay cinco órdenes, y una escala lineal dejaría todo del mismo
   tamaño menos cuatro gigantes. Son los mismos cortes de los tramos del
   filtro, así que las dos cosas siguen contando la misma historia.
   Acá arriba por la trampa de siempre: lo usa radioPuntos(), que cuelga de
   iniciar(). */
const ESCALA_TON = [0.1, 0.65, 1, 0.9, 10, 1.2, 100, 1.55, 1000, 2, 10000, 2.5];

/* Paradas del radio por zoom, sin multiplicar: zoom, radio en píxeles. Misma
   razón para estar acá arriba: las lee radioPuntos(). */
const ZOOM_RADIO = [[2, 2], [4, 2.8], [7, 4], [11, 6], [15, 9]];

const temaOscuro = () => {
  const t = document.documentElement.getAttribute('data-theme');
  if (t) return t === 'dark';
  return window.matchMedia('(prefers-color-scheme: dark)').matches;
};
const paleta = () => temaOscuro() ? COLOR.oscuro : COLOR.claro;

/* ============================================================ 1. CARGA
   Dos modos:
   - normal: pide los datos por HTTP (servidor local o GitHub Pages)
   - archivo único: el script 04 genera un HTML con los datos ya incrustados en
     DATOS_YAC / DATOS_CAL, y entonces no se pide nada. Así el archivo se abre
     con doble clic, sin servidor. */
function pintarPie(q) {
  if (!q) return;
  const g = q.puntos_geoinnova != null ? q.puntos_geoinnova : q.puntos_publicados;
  const partes = [];
  // puntos_excel es un objeto {fuente: n} con el bloque propio abierto por
  // servicio geológico. Si no viene (calidad.json antiguo) se cae al total.
  const ex = Object.entries(q.puntos_excel || {}).filter(([, n]) => n);
  if (ex.length) {
    partes.push(ex.map(([f, n]) => `${nf.format(n)} de ${FUENTE_CORTA[f] || f}`).join(' + ') +
                ` (${nf.format(g)} de las ${nf.format(q.filas_excel)} filas del Excel)`);
  } else {
    partes.push(`${nf.format(g)} propios (de ${nf.format(q.filas_excel)} filas del Excel)`);
  }
  // puntos_oficiales es un objeto {fuente: n}; se desglosa para que se vea de
  // dónde salió cada bloque y no quede todo bajo un total opaco
  Object.entries(q.puntos_oficiales || {}).forEach(([f, n]) => {
    if (n) partes.push(`${nf.format(n)} de ${FUENTE_CORTA[f] || f}`);
  });
  if (q.puntos_mrds) partes.push(`${nf.format(q.puntos_mrds)} de MRDS`);
  $('#pieCalidad').textContent =
    ` ${partes.join(' + ')} = ${nf.format(q.puntos_publicados)} publicados · ` +
    `${nf.format(q.descartados.length)} descartados por coordenada · generado ${q.generado}.`;
}

/* El color por commodity necesita UN commodity por punto, pero MapLibre pinta
   leyendo propiedades del feature, no valores calculados. Así que se calcula
   una vez al cargar y se guarda como propiedad.

   De dónde sale: MRDS declara cuál es el principal (`import = Primary`) y eso
   se respeta. Las demás fuentes no lo declaran, así que se usa el PRIMERO de
   la lista, que es el orden en que lo escribió el origen ("Cu-Au" en el Excel,
   las sustancias del SGB). Es un supuesto, no un dato: con 15.993 de 54.720
   declarados, el resto es heurística y conviene no olvidarlo. */
function calcularComPrincipal(lista) {
  (lista || S.todos).forEach(f => {
    const p = f.properties;
    const v = p.com_principal || (p.commodities && p.commodities[0]);
    if (v) p.com_color = v;
  });
}

/* --------------------------------------------- QUÉ SE VE Y QUÉ NO SE VE

   S.todosBase es la base de siempre: los 54.718 puntos, más Estados Unidos si
   se pidió.

   S.extraTon son 1.729 depósitos del Excel de tonelaje que NO estaban en el
   visor. Viven en los ocho países donde usamos la fuente nacional (Chile,
   Perú, Bolivia, Argentina, Brasil, Colombia, Uruguay y Australia) y por eso
   MRDS queda excluido ahí: el tonelaje viajaba en la ficha de MRDS y se iba
   con ella. Existen y tienen tonelaje, pero no pueden estar en el visor
   normal porque serían un segundo punto para minas que ya están con su fuente
   nacional. Por eso aparecen SÓLO con el modo de tonelaje activado, que es
   justamente cuando interesa ver todo lo que declara toneladas.

   S.todos es la unión que corresponda y es lo único que lee el resto del
   código: así las veinte funciones que recorren S.todos no se enteran de nada.
   Con el modo apagado, S.todos ES S.todosBase (el mismo array, sin copiar), y
   los contadores siguen diciendo 54.718 de 54.718. */
function recomponerTodos() {
  S.todos = (S.soloTonelaje && S.extraTon.length)
    ? S.todosBase.concat(S.extraTon)
    : S.todosBase;
}

function fijarTodos(features) {
  S.todosBase = features;
  recomponerTodos();
}

/* Rehacer las listas de filtros reescribe su HTML, así que las casillas
   marcadas vuelven en blanco mientras los Set de S siguen llenos. Sin esto,
   activar el modo tonelaje con un commodity marcado dejaba el filtro puesto
   pero invisible, que es la peor de las dos opciones. */
function restaurarMarcados() {
  $$('input[data-f]').forEach(i => {
    const f = i.dataset.f;
    const set = f === 'grupo' ? S.grupos : f === 'estado' ? S.estados
              : f === 'fuente' ? S.fuentes : f === 'tonelaje' ? S.tonelajes
              : S.commodities;
    i.checked = set.has(i.value);
  });
}

/* Se llama al activar o desactivar el modo tonelaje: cambia el conjunto, así
   que las pestañas de país y las listas de filtros hay que rehacerlas. */
function rehacerPorConjunto() {
  recomponerTodos();
  construirTabs();
  construirFiltrosFijos();
  restaurarMarcados();
}

/* ------------------------------------------------- ESTADOS UNIDOS APARTE
   228.403 puntos, el 88% de todo MRDS. En disco son 78,9 MB y por eso durante
   mucho tiempo se pidieron a mano, con un botón: cargarlos siempre habría
   hecho lento el arranque para quien sólo quiere mirar Chile.

   LA RED YA NO ES EL PROBLEMA, Y ESTÁ MEDIDO. Servido por HTTP el archivo no
   viaja crudo: el servidor lo comprime. Medido contra GitHub Pages, pidiendo
   el archivo con Accept-Encoding y leyendo el Content-Length de la respuesta:

       yacimientos.geojson ....... 23,4 MB en disco ->  2,1 MB en el cable
       yacimientos_us.geojson .... 78,9 MB en disco ->  7,6 MB en el cable

   EL PROBLEMA ES EL NAVEGADOR, NO LA DESCARGA. Con Estados Unidos dentro son
   283.121 puntos en memoria, y cada cambio de filtro recorre el arreglo
   entero varias veces. Medido en el visor servido, un ciclo completo de
   filtrado (filtrar, KPIs, conteos, regiones, gráficos, mapa):

       54.718 puntos  (sin Estados Unidos) ..........  158 ms
       235.710 puntos (sin las ocurrencias de EEUU) .  527 ms
       283.121 puntos (todo) ........................  854 ms

   Y esos números son sólo el JavaScript: el dibujado real del mapa se suma
   encima y no se pudo medir acá (ver la trampa 45 de CLAUDE.md).

   POR ESO NO SE CARGA AL ARRANCAR. Se trae solo al entrar a América del
   Norte, que es donde hace falta, y el 99% del uso (Sudamérica) se queda en
   los 158 ms. El botón sigue existiendo para pedirlo desde cualquier parte y
   como indicador de progreso.

   Se probó y se descartó: botar los 47.411 puntos de Estados Unidos marcados
   como ocurrencia. Baja de 854 a 527 ms, o sea sigue lento. Limpiarlos vale
   la pena por calidad del dato, pero no es la solución a la lentitud.

   Una vez cargado se queda: no hay forma de sacarlo sin recargar la página, y
   es a propósito, porque volver a bajarlo cuesta más que tenerlo de más. */
let usCargado = false, usCargando = false;

function textoBotonUs() {
  const b = $('#btnUs');
  if (usCargado)  { b.textContent = 'Estados Unidos cargado'; b.disabled = true; b.classList.add('ok'); return; }
  if (usCargando) { b.textContent = 'Cargando Estados Unidos...'; b.disabled = true; return; }
  b.textContent = '+ Estados Unidos · 228.403 puntos';
  b.disabled = false;
}

function prepararBotonUs() {
  const b = $('#btnUs');
  // En el archivo único no hay de dónde bajarlo: los datos van incrustados y
  // se abre con doble clic, así que fetch no sirve. Ahí el botón no va.
  // Las DOS formas del archivo único cuentan: con los datos en claro
  // (DATOS_YAC) y comprimidos (DATOS_YAC_GZ). Si se mira sólo la primera, en
  // el archivo comprimido el botón aparece y falla al pulsarlo.
  if (typeof DATOS_YAC !== 'undefined' || typeof DATOS_YAC_GZ !== 'undefined') {
    b.hidden = true; return;
  }
  b.hidden = false;
  textoBotonUs();
  /* El botón sirve para traerlo desde cualquier parte sin tener que ir a
     América del Norte, y para reintentar si la descarga falló.
     NO se dispara una carga automática acá: ver el bloque de arriba, cargarlo
     al arrancar deja el visor en 854 ms por cambio de filtro contra 158. */
  b.addEventListener('click', cargarEstadosUnidos);
}

function cargarEstadosUnidos() {
  if (usCargado || usCargando) return;
  usCargando = true; textoBotonUs();
  const t0 = performance.now();
  fetch('datos/yacimientos_us.geojson')
    .then(r => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.json(); })
    .then(gj => {
      calcularComPrincipal(gj.features);
      // concat y no push(...spread): con 228 mil elementos el spread revienta
      // la pila de argumentos
      fijarTodos(S.todosBase.concat(gj.features));
      usCargado = true; usCargando = false;
      construirTabs();
      construirFiltrosFijos();
      restaurarMarcados();
      textoBotonUs();          // si falta, el botón se queda en "Cargando..."
      aplicar(false);
      console.log('Estados Unidos: ' + gj.features.length +
                  ' puntos en ' + Math.round(performance.now() - t0) + ' ms');
    })
    .catch(e => {
      usCargando = false;
      textoBotonUs();
      $('#btnUs').textContent = 'No se pudo cargar: ' + e.message;
    });
}

/* Descomprime un gzip que viene escrito en base64 dentro del propio HTML.
   El archivo único con Estados Unidos sin comprimir pesa 94,8 MB; comprimido
   son ~12 MB y además abre antes, porque leer 12 MB del disco es mucho más
   rápido que leer 95 y descomprimir cuesta poco.
   Medido sobre el archivo base (1,92 MB comprimidos a 22,5 MB):
     base64 a bytes .... 24 ms
     descomprimir ..... 305 ms
     parsear .......... 326 ms
   El bucle de charCodeAt gana por lejos a pasar el base64 por un data URI,
   que parece la vía "nativa" y tardó 193 ms contra 24. Está medido, no lo
   cambies por intuición.
   El base64 no necesita escaparse: su alfabeto (A-Z a-z 0-9 + / =) no incluye
   el signo menor-que, así que no puede aparecer dentro una etiqueta de cierre
   de script. OJO: no escribas esa etiqueta literalmente acá ni en ningún otro
   comentario de este archivo. El script 04 incrusta este .js tal cual dentro
   de un bloque de script del HTML, y el texto literal lo cierra antes de
   tiempo aunque esté dentro de un comentario. Pasó exactamente así: app.js
   entero dejaba de ejecutarse y el archivo único se quedaba en "Cargando…"
   con los datos ya presentes. */
function descomprimirDatos(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  const flujo = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
  return new Response(flujo).json();
}

/* Arranque del archivo único COMPRIMIDO. Es asíncrono, así que no sufre la
   trampa del `let` declarado más abajo que mata al archivo único sin
   comprimir (ver el comentario de tablaPendiente). */
async function arrancarComprimido() {
  try {
    if (typeof DecompressionStream === 'undefined') {
      throw new Error('Este navegador no sabe descomprimir los datos (le falta DecompressionStream).');
    }
    const base = await descomprimirDatos(DATOS_YAC_GZ);
    let todo = base.features;
    if (typeof DATOS_US_GZ !== 'undefined') {
      const us = await descomprimirDatos(DATOS_US_GZ);
      // concat y no push(...spread): con 228 mil elementos el spread revienta
      // la pila de argumentos
      todo = todo.concat(us.features);
      usCargado = true;
    }
    fijarTodos(todo);
    if (typeof DATOS_TON_GZ !== 'undefined') {
      S.extraTon = (await descomprimirDatos(DATOS_TON_GZ)).features;
      calcularComPrincipal(S.extraTon);
    }
    calcularComPrincipal();
    iniciar();
    $('#cargando').hidden = true;
    if (typeof DATOS_CAL !== 'undefined') pintarPie(DATOS_CAL);
  } catch (e) {
    // Que diga QUÉ pasa y QUÉ hacer. Fallar en silencio con la pantalla de
    // "Cargando..." eterna es lo peor que puede hacer un archivo que alguien
    // recibió por correo.
    $('#cargando').innerHTML =
      '<div style="max-width:560px;text-align:center">' +
      '<p><strong>No se pudieron descomprimir los datos.</strong></p>' +
      '<p style="font-size:13px">' + esc(e.message) + '</p>' +
      '<p style="font-size:13px">Este archivo guarda los datos comprimidos para pesar ocho ' +
      'veces menos, y para abrirlo hace falta un navegador reciente: Chrome o Edge 80 en ' +
      'adelante, Firefox 113, Safari 16.4. Prueba con otro navegador, o pide la versión sin ' +
      'comprimir.</p></div>';
  }
}

if (typeof DATOS_YAC_GZ !== 'undefined') {
  arrancarComprimido();
} else if (typeof DATOS_YAC !== 'undefined') {
  let todoPlano = DATOS_YAC.features;
  /* DATOS_US sólo existe si el archivo único se generó con -ConEstadosUnidos.
     Ahí los 228.403 puntos vienen YA incrustados, no se descargan: por eso se
     concatenan acá y el botón queda escondido (no hay nada que pedir).
     `concat` y no `push(...spread)`: con 228 mil elementos el spread revienta
     la pila de argumentos. */
  if (typeof DATOS_US !== 'undefined') {
    todoPlano = todoPlano.concat(DATOS_US.features);
    usCargado = true;
  }
  fijarTodos(todoPlano);
  // Los puntos que sólo se ven con el filtro de tonelaje (ver recomponerTodos).
  if (typeof DATOS_TON !== 'undefined') {
    S.extraTon = DATOS_TON.features;
    calcularComPrincipal(S.extraTon);
  }
  calcularComPrincipal();
  iniciar();
  $('#cargando').hidden = true;
  if (typeof DATOS_CAL !== 'undefined') pintarPie(DATOS_CAL);
} else {
  fetch('datos/yacimientos.geojson')
    .then(r => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.json(); })
    .then(gj => {
      fijarTodos(gj.features);
      calcularComPrincipal();
      iniciar();
      $('#cargando').hidden = true;
    })
    .catch(e => {
      $('#cargando').innerHTML =
        '<div style="max-width:520px;text-align:center">' +
        '<p><strong>No se pudieron cargar los datos.</strong></p>' +
        '<p style="font-size:13px">' + esc(e.message) + '</p>' +
        '<p style="font-size:13px">Este visor necesita servirse por HTTP. Ejecuta ' +
        '<code>scripts\\02_servidor_local.ps1</code> y abre <code>http://localhost:8080/</code>. ' +
        'Si lo que quieres es abrirlo con doble clic, usa el archivo único que genera ' +
        '<code>scripts\\04_generar_html_unico.ps1</code>.</p></div>';
    });

  /* Los puntos que sólo se ven con el filtro de tonelaje van aparte (0,76 MB)
     y se piden en paralelo: no hacen falta para dibujar el mapa, así que no
     tienen por qué retrasar el arranque. Si el archivo no está, el visor
     funciona igual y el modo tonelaje se queda con lo que ya tenía. */
  fetch('datos/tonelaje_extra.geojson')
    .then(r => r.ok ? r.json() : null)
    .then(gj => {
      if (!gj || !gj.features) return;
      S.extraTon = gj.features;
      calcularComPrincipal(S.extraTon);
      // por si alguien alcanzó a marcar la casilla antes de que llegaran
      if (S.soloTonelaje) { rehacerPorConjunto(); aplicar(true); }
    })
    .catch(() => {});

  fetch('datos/calidad.json').then(r => r.ok ? r.json() : null).then(pintarPie).catch(() => {});
}

/* ========================================================= 2. ARRANQUE */
function iniciar() {
  // el tema va primero: los puntos de color de los filtros y el mapa base dependen de él
  try {
    const g = localStorage.getItem('visor-tema');
    if (g) document.documentElement.setAttribute('data-theme', g);
  } catch (_) {}

  construirTabs();
  construirFiltrosFijos();
  // una sola vez: engancha el click. construirTabs() se vuelve a llamar al
  // cargar Estados Unidos y engancharlo ahí lo dejaría con dos listeners.
  prepararBotonUs();
  enlazarEventos();
  iniciarMapa();
  aplicar(true);
}

/* Dos filas de pestañas: continente arriba, país abajo.
   POR QUÉ: hasta que se sumó MRDS mundial eran 11 países y cabían todos en
   una fila. Ahora son 164 y la fila sola es inservible, así que el continente
   acota la lista de países. Y aun dentro de un continente se corta en
   MAX_TABS_PAIS, porque Europa y África pasan de 40. Lo que queda afuera no
   se pierde: el buscador y el resto de los filtros siguen viendo todo. */
function construirTabs() {
  construirSelectorColor();
  construirTabsContinente();
  construirTabsPais();
}

/* Las opciones del selector de color salen de MODOS_COLOR, no del HTML. Así
   agregar un modo es tocar un solo lugar. */
function construirSelectorColor() {
  const sel = $('#selColor');
  sel.innerHTML = Object.keys(MODOS_COLOR)
    .map(k => `<option value="${k}">${esc(MODOS_COLOR[k].label)}</option>`).join('');
  sel.value = S.color;
}

function construirTabsContinente() {
  const cont = $('#tabsCont');
  cont.innerHTML = '';
  const cnt = {};
  S.todos.forEach(f => {
    const c = f.properties.continente;
    if (c) cnt[c] = (cnt[c] || 0) + 1;
  });
  const mk = (val, txt, n) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.cont = val;
    b.innerHTML = esc(txt) + '<span class="n">' + nf.format(n) + '</span>';
    if (val === S.continente) b.classList.add('on');
    b.onclick = () => {
      if (S.continente === val) return;
      S.continente = val;
      // al cambiar de continente el país elegido deja de tener sentido
      S.pais = ''; S.region = ''; S.pagina = 1;
      $$('#tabsCont button').forEach(x => x.classList.toggle('on', x.dataset.cont === val));
      construirTabsPais();
      aplicar(true);
      /* Estados Unidos se trae acá, al entrar a su continente, y no al
         arrancar. Ver el bloque ESTADOS UNIDOS APARTE más abajo: cargarlo
         siempre deja el visor en 854 ms por cambio de filtro contra 158 sin
         él, y el 99% de las veces lo que se mira es Sudamérica. Así no hay
         que pulsar ningún botón y el uso normal sigue siendo rápido. */
      if (val === 'America del Norte') cargarEstadosUnidos();
    };
    return b;
  };
  cont.appendChild(mk('', 'Todo el mundo', S.todos.length));
  CONT_ORDEN.filter(c => cnt[c]).forEach(c => cont.appendChild(mk(c, contLabel(c), cnt[c])));
}

function construirTabsPais() {
  const cont = $('#tabsPais');
  cont.innerHTML = '';
  const mk = (val, txt, n, iso) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.pais = val;
    b.innerHTML = banderaSvg(iso, txt) + esc(txt) + '<span class="n">' + nf.format(n) + '</span>';
    if (val === S.pais) b.classList.add('on');
    b.onclick = () => {
      S.pais = val; S.region = ''; S.pagina = 1;
      $$('#tabsPais button').forEach(x => x.classList.toggle('on', x.dataset.pais === val));
      aplicar(true);
    };
    return b;
  };

  // los países salen de los datos y se ordenan por cantidad, así la pestaña
  // no hay que tocarla cuando se suman fuentes o países nuevos.
  // El código para la bandera sale de PAIS_ISO y NO del campo `iso` del dato:
  // sólo 8 de los 167 países lo traen, y los puntos de MRDS lo pisaban con
  // vacío. Ver el comentario de PAIS_ISO.
  const cnt = {};
  let enContinente = 0;
  S.todos.forEach(f => {
    const p = f.properties;
    if (S.continente && p.continente !== S.continente) return;
    enContinente++;
    cnt[p.pais] = (cnt[p.pais] || 0) + 1;
  });

  cont.appendChild(mk('', 'Todos', enContinente));
  const orden = Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a] || a.localeCompare(b, 'es'));
  orden.slice(0, MAX_TABS_PAIS)
    .forEach(p => cont.appendChild(mk(p, paisLabel(p), cnt[p], isoDePais(p))));

  const resto = orden.length - MAX_TABS_PAIS;
  if (resto > 0) {
    const s = document.createElement('span');
    s.className = 'tabs-mas';
    s.textContent = `y ${resto} país${resto === 1 ? '' : 'es'} más, usa el buscador`;
    cont.appendChild(s);
  }
}

function construirFiltrosFijos() {
  // Fuente — sólo aparece si hay más de una en los datos.
  // Se ordena por cantidad, igual que las pestañas de país. Ordenar por el
  // código dejaba la lista en un orden que no dice nada ("dinamige" primero
  // por la d), y ahora que son nueve se nota.
  const cntF = {};
  S.todos.forEach(f => cntF[f.properties.fuente] = (cntF[f.properties.fuente] || 0) + 1);
  const fuentes = Object.keys(cntF).sort((a, b) =>
    cntF[b] - cntF[a] || (FUENTE_LABEL[a] || a).localeCompare(FUENTE_LABEL[b] || b, 'es'));
  const cajaFuente = $('#fFuente');
  if (fuentes.length > 1) {
    cajaFuente.innerHTML = fuentes.map(x =>
      `<label class="op"><input type="checkbox" data-f="fuente" value="${esc(x)}">` +
      `<span class="et">${esc(FUENTE_LABEL[x] || x)}</span><span class="n" data-cnt-fuente="${esc(x)}"></span></label>`
    ).join('');
  } else {
    cajaFuente.closest('.grupo-filtro').hidden = true;
  }

  // Grupo de recurso — orden fijo, no se recicla
  // sin punto de color: en el mapa el color es el país, no el recurso
  const orden = ['metalico', 'mixto', 'no_metalico', 'energetico', 'sin_clasificar'];
  $('#fGrupo').innerHTML = orden.map(g =>
    `<label class="op"><input type="checkbox" data-f="grupo" value="${g}">` +
    `<span class="et">${esc(GRUPO_LABEL[g])}</span><span class="n" data-cnt-grupo="${g}"></span></label>`
  ).join('');

  // Estado — orden lógico del ciclo de vida
  const ordenEstado = ['produccion', 'ampliacion', 'desarrollo', 'factibilidad',
    'exploracion_avanzada', 'exploracion', 'ocurrencia', 'paralizado', 'cierre',
    'abandonado', 'explotacion_antigua', 'planta', 'garimpo', 'con_mina',
    'no_explotado', 'sin_informacion', 'otro'];
  const presentes = new Set(S.todos.map(f => f.properties.estado));
  $('#fEstado').innerHTML = ordenEstado.filter(e => presentes.has(e)).map(e =>
    `<label class="op"><input type="checkbox" data-f="estado" value="${e}">` +
    `<span class="et">${esc(ESTADO_LABEL[e] || e)}</span><span class="n" data-cnt-estado="${e}"></span></label>`
  ).join('');

  // Tonelaje — tramos fijos, en orden de magnitud y no por cantidad: es una
  // escala, y ordenarla por frecuencia la volvería ilegible
  $('#fTonelaje').innerHTML = TONELAJE.map(r =>
    `<label class="op"><input type="checkbox" data-f="tonelaje" value="${r.k}">` +
    `<span class="et">${esc(r.et)}</span><span class="n" data-cnt-ton="${r.k}"></span></label>`
  ).join('');

  // Commodity — por frecuencia global
  const cnt = {};
  S.todos.forEach(f => (f.properties.commodities || []).forEach(x => cnt[x] = (cnt[x] || 0) + 1));
  const lista = Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a] || a.localeCompare(b));
  // data-com lleva símbolo Y nombre, si no escribir "oro" en el buscador de la
  // lista no encontraría nada. El nombre va en un span aparte para que se lea
  // como secundario y para que, si no cabe, se corte el nombre y no el símbolo
  $('#fCommodity').innerHTML = lista.map(x => {
    // Los commodities con nombre (Diamante, Gemas, Grafito) se llaman igual
    // que su etiqueta, así que ahí no va el paréntesis: quedaría
    // "Diamante (Diamante)". Sílice sí lo lleva, porque el token va sin tilde.
    const l = comLabel(x);
    const n = (l === x) ? '' : l;
    return `<label class="op" data-com="${esc(deacc(comTexto(x)))}" title="${esc(comTexto(x))}">` +
      `<input type="checkbox" data-f="commodity" value="${esc(x)}">` +
      `<span class="et">${esc(x)}${n ? ` <span class="sub">(${esc(n)})</span>` : ''}</span>` +
      `<span class="n" data-cnt-com="${esc(x)}"></span></label>`;
  }).join('');
}

function enlazarEventos() {
  document.addEventListener('change', e => {
    const f = e.target.dataset && e.target.dataset.f;
    if (!f) return;
    const set = f === 'grupo' ? S.grupos : f === 'estado' ? S.estados
              : f === 'fuente' ? S.fuentes : f === 'tonelaje' ? S.tonelajes
              : S.commodities;
    e.target.checked ? set.add(e.target.value) : set.delete(e.target.value);
    S.pagina = 1; aplicar();
  });

  let deb;
  $('#fBuscar').addEventListener('input', e => {
    clearTimeout(deb);
    deb = setTimeout(() => { S.texto = deacc(e.target.value.trim()); S.pagina = 1; aplicar(); }, 180);
  });

  $('#fCommodityBuscar').addEventListener('input', e => {
    const q = deacc(e.target.value.trim());
    $$('#fCommodity .op').forEach(el => {
      el.style.display = !q || el.dataset.com.includes(q) ? '' : 'none';
    });
  });

  $('#fRegion').addEventListener('change', e => { S.region = e.target.value; S.pagina = 1; aplicar(true); });
  $('#fGeoinnova').addEventListener('change', e => { S.geoinnova = e.target.checked; S.pagina = 1; aplicar(); });

  $('#btnLimpiar').onclick = () => {
    S.region = ''; S.texto = ''; S.geoinnova = false;
    S.grupos.clear(); S.commodities.clear(); S.estados.clear(); S.fuentes.clear();
    S.tonelajes.clear();
    S.soloTonelaje = false;
    $('#chkSoloTonelaje').checked = false;
    aplicarTamano();
    S.pagina = 1;
    $('#fBuscar').value = ''; $('#fCommodityBuscar').value = ''; $('#fGeoinnova').checked = false;
    $$('#fCommodity .op').forEach(el => el.style.display = '');
    // el conjunto vuelve a ser el normal, así que las listas se rehacen; va
    // ANTES de desmarcar, porque rehacerlas crea casillas nuevas en blanco
    rehacerPorConjunto();
    $$('input[data-f]').forEach(i => i.checked = false);
    aplicar(true);
  };

  $('#btnExportar').onclick = exportarCSV;

  $('#btnTema').onclick = () => {
    const nuevo = temaOscuro() ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', nuevo);
    try { localStorage.setItem('visor-tema', nuevo); } catch (_) {}
    refrescarTema();
  };

  $('#segBase').addEventListener('click', e => {
    const b = e.target.closest('button'); if (!b) return;
    S.base = b.dataset.base;
    $$('#segBase button').forEach(x => x.classList.toggle('on', x === b));
    aplicarBase();
  });

  $('#selColor').addEventListener('change', e => { S.color = e.target.value; aplicarColor(); });

  /* Sólo con tonelaje. Cambia QUÉ se ve y CÓMO se ve, así que hay que rehacer
     el filtrado entero (aplicar) y no sólo repintar el radio. Se recentra el
     mapa al activarlo: pasar de 54.718 puntos a unos pocos miles repartidos
     por el mundo deja la vista anterior sin sentido.
     Además CAMBIA EL CONJUNTO: entran los 1.729 depósitos del Excel que viven
     en los países donde MRDS está excluido (ver recomponerTodos), así que las
     pestañas de país y las listas de filtros hay que rehacerlas. */
  $('#chkSoloTonelaje').addEventListener('change', e => {
    S.soloTonelaje = e.target.checked;
    S.pagina = 1;
    rehacerPorConjunto();
    aplicarTamano();
    aplicar(true);
  });

  $('#fichaCerrar').onclick = () => { $('#ficha').hidden = true; S.seleccion = null; };
  document.addEventListener('keydown', e => { if (e.key === 'Escape') $('#fichaCerrar').click(); });

  $$('#tabla thead th[data-orden]').forEach(th => {
    th.onclick = () => {
      const k = th.dataset.orden;
      if (S.orden === k) S.ordenAsc = !S.ordenAsc; else { S.orden = k; S.ordenAsc = true; }
      pintarTabla();
    };
  });
}

/* ======================================================== 3. FILTRADO */
function pasa(f, excepto) {
  const p = f.properties;
  if (S.continente && p.continente !== S.continente) return false;
  if (S.pais && p.pais !== S.pais) return false;
  if (S.region && p.region !== S.region) return false;
  if (S.geoinnova && !(p.proyectos && p.proyectos.length)) return false;
  if (S.texto && !deacc(p.nombre).includes(S.texto)) return false;
  if (excepto !== 'fuente' && S.fuentes.size && !S.fuentes.has(p.fuente)) return false;
  if (excepto !== 'grupo' && S.grupos.size && !S.grupos.has(p.grupo)) return false;
  if (excepto !== 'estado' && S.estados.size && !S.estados.has(p.estado)) return false;
  if (excepto !== 'commodity' && S.commodities.size) {
    const cs = p.commodities;
    if (!cs || !cs.some(x => S.commodities.has(x))) return false;
  }
  // El modo de la barra del mapa: deja sólo lo que declara tonelaje. Va fuera
  // del `excepto` a propósito: no es un filtro de la lista lateral, así que
  // tiene que acotar también los contadores de los demás filtros.
  if (S.soloTonelaje && p.tonelaje_mt === undefined) return false;
  if (excepto !== 'tonelaje' && S.tonelajes.size && !S.tonelajes.has(rangoTonelaje(p))) return false;
  return true;
}

/* TONELAJE se declara arriba del todo, junto al resto del estado, no acá.
   Ver el comentario de tablaPendiente: construirFiltrosFijos() lo usa y se
   llama desde iniciar(), que en el archivo único corre a media ejecución del
   script. Declarado acá abajo reventaba el archivo único y el visor servido
   seguía perfecto. */
function rangoTonelaje(p) {
  const t = p.tonelaje_mt;
  if (t === undefined || t === null) return 'nada';
  for (const r of TONELAJE) {
    if (r.min === null) continue;
    if (t >= r.min && t < r.max) return r.k;
  }
  return 'nada';
}

/* Texto del tonelaje para la ficha.
   EL AÑO VA SIEMPRE QUE EXISTA, y no es un adorno: el 80% de estas cifras es
   de 1970 a 1999 y sólo 99 de 6.265 son de 2000 en adelante. Sin el año se
   leen como si fueran reservas actuales, y no lo son.
   SOBRE LA ETIQUETA "cifra dudosa, revisar": existía y se quitó a pedido del
   usuario el 2026-11-10, porque el archivo se le muestra al jefe. Marcaba las
   285 cifras que pasan de 10.000 Mt (el orden del mayor yacimiento conocido),
   que comparadas con las publicadas de esos mismos depósitos parecen estar
   mil veces por encima.
   EL DATO SIGUE AHÍ: `tonelaje_dudoso` se guarda igual en el GeoJSON y lo
   escribe el script 08 con -MtSospechoso. Devolver el aviso es descomentar
   las cuatro líneas de abajo. Lo que NO hay que hacer es borrar el campo del
   dato: sin él no se puede auditar cuáles eran. */
function tonelajeTexto(p) {
  const t = p.tonelaje_mt;
  if (t === undefined || t === null) return '';
  // bajo 10 Mt los decimales dicen algo; por encima sobran y confunden con
  // el separador de miles
  const n = t < 10 ? t.toLocaleString('es-CL', { maximumFractionDigits: 3 }) : nf.format(Math.round(t));
  let s = `<strong>${n} Mt</strong>`;
  if (p.tonelaje_anio) s += ` <span class="pill">dato de ${p.tonelaje_anio}</span>`;
  // if (p.tonelaje_dudoso) {
  //   const aviso = 'El origen declara una cifra muy por encima del mayor yacimiento conocido. ' +
  //                 'Está sin verificar y no se ha corregido.';
  //   s += ` <span class="pill aviso" title="${esc(aviso)}">cifra dudosa, revisar</span>`;
  // }
  return s;
}

function aplicar(recentrar) {
  S.filtradas = S.todos.filter(f => pasa(f));
  pintarKPIs();
  pintarConteos();
  pintarRegiones();
  pintarGraficos();
  pintarMapa(recentrar);
  pintarTablaPronto();   // va después del mapa y en el cuadro siguiente, a propósito
  const nPaises = new Set(S.filtradas.map(f => f.properties.pais)).size;
  $('#cabSub').textContent =
    `${nf.format(S.filtradas.length)} de ${nf.format(S.todos.length)} yacimientos` +
    (S.pais ? ` · ${paisLabel(S.pais)}`
            : ` · ${nPaises} ${nPaises === 1 ? 'país' : 'países'}`);
}

/* ============================================================ 4. KPIs */
function pintarKPIs() {
  const F = S.filtradas;
  const com = new Set(), reg = new Set(), pais = new Set();
  let geo = 0, conEstado = 0;
  F.forEach(f => {
    const p = f.properties;
    (p.commodities || []).forEach(c => com.add(c));
    if (p.region) reg.add(p.pais + '|' + p.region);
    pais.add(p.pais);
    if (p.proyectos && p.proyectos.length) geo++;
    if (p.estado !== 'sin_informacion' && p.estado !== 'con_mina') conEstado++;
  });
  const pct = F.length ? Math.round(100 * conEstado / F.length) : 0;
  const tiles = [
    { v: nf.format(F.length), k: 'Yacimientos', d: F.length === S.todos.length ? 'sin filtros' : `de ${nf.format(S.todos.length)} en total` },
    { v: nf.format(pais.size), k: pais.size === 1 ? 'País' : 'Países', d: '&nbsp;' },
    { v: nf.format(com.size), k: 'Commodities distintos', d: 'identificados' },
    { v: nf.format(reg.size), k: 'Regiones', d: 'con al menos un registro' },
    { v: nf.format(geo), k: 'Con proyecto Geoinnova', d: '&nbsp;' },
    { v: pct + '%', k: 'Con estado operativo', d: 'excluye “Con mina” y sin dato' }
  ];
  $('#kpis').innerHTML = tiles.map(t =>
    `<div class="kpi"><div class="v">${t.v}</div><div class="k">${t.k}</div><div class="d">${t.d}</div></div>`
  ).join('');
}

/* ================================================== 5. CONTEOS FACETAS */
/* CONTEO FACETADO: cuántos puntos quedarían en cada opción si se marcara.
   Para cada dimensión hay que contar aplicando TODOS los demás filtros menos
   el suyo, que es lo que hacía `pasa(f, excepto)`.

   POR QUÉ NO SE LLAMA A `pasa` CINCO VECES, QUE ES LO QUE HACÍA ANTES. Con
   Estados Unidos cargado son 283.121 puntos, así que eran 1,4 millones de
   llamadas y cada una repetía las mismas comprobaciones de continente, país,
   región, texto y proyecto. Medido: 324 ms por cada cambio de filtro, el paso
   más caro de todo el visor, más que dibujar el mapa.

   Ahora es UN recorrido: por cada punto se calcula una vez si pasa la parte
   común y una vez cada dimensión, y los cinco conteos se arman combinando
   esos booleanos. Tiene que dar exactamente lo mismo que `pasa`, así que si
   se toca `pasa` hay que tocar esto: son la misma regla escrita dos veces, y
   eso es el precio de la velocidad acá. */
function pintarConteos() {
  const porGrupo = {}, porEstado = {}, porCom = {}, porFuente = {}, porTon = {};
  const hayFuente = S.fuentes.size, hayGrupo = S.grupos.size,
        hayEstado = S.estados.size, hayCom = S.commodities.size,
        hayTon = S.tonelajes.size;
  const todos = S.todos;
  for (let i = 0; i < todos.length; i++) {
    const p = todos[i].properties;

    // La parte común: lo que no depende de qué dimensión se esté contando.
    // Si falla, este punto no suma en ninguno de los cinco conteos.
    if (S.continente && p.continente !== S.continente) continue;
    if (S.pais && p.pais !== S.pais) continue;
    if (S.region && p.region !== S.region) continue;
    if (S.geoinnova && !(p.proyectos && p.proyectos.length)) continue;
    if (S.texto && !deacc(p.nombre).includes(S.texto)) continue;
    // El modo de la barra del mapa acota también los contadores, igual que en
    // `pasa`: no es un filtro de la lista lateral.
    if (S.soloTonelaje && p.tonelaje_mt === undefined) continue;

    const cs = p.commodities;
    // El tramo se calcula siempre: hace falta para contar porTon aunque no
    // haya ningún tramo marcado.
    const rTon = rangoTonelaje(p);
    const okFuente = !hayFuente || S.fuentes.has(p.fuente);
    const okGrupo  = !hayGrupo  || S.grupos.has(p.grupo);
    const okEstado = !hayEstado || S.estados.has(p.estado);
    const okCom    = !hayCom    || (cs ? cs.some(x => S.commodities.has(x)) : false);
    const okTon    = !hayTon    || S.tonelajes.has(rTon);

    if (okFuente && okEstado && okCom && okTon) porGrupo[p.grupo]   = (porGrupo[p.grupo]   || 0) + 1;
    if (okFuente && okGrupo  && okCom && okTon) porEstado[p.estado] = (porEstado[p.estado] || 0) + 1;
    if (okGrupo  && okEstado && okCom && okTon) porFuente[p.fuente] = (porFuente[p.fuente] || 0) + 1;
    if (okFuente && okGrupo  && okEstado && okCom) porTon[rTon]     = (porTon[rTon]        || 0) + 1;
    if (okFuente && okGrupo  && okEstado && okTon && cs) {
      for (let j = 0; j < cs.length; j++) porCom[cs[j]] = (porCom[cs[j]] || 0) + 1;
    }
  }
  const set = (sel, mapa) => $$(sel).forEach(el => {
    const k = el.dataset.cntGrupo || el.dataset.cntEstado || el.dataset.cntCom ||
              el.dataset.cntFuente || el.dataset.cntTon;
    const n = mapa[k] || 0;
    el.textContent = nf.format(n);
    el.closest('.op').style.opacity = n ? '' : '.45';
  });
  set('[data-cnt-grupo]', porGrupo);
  set('[data-cnt-estado]', porEstado);
  set('[data-cnt-com]', porCom);
  set('[data-cnt-fuente]', porFuente);
  set('[data-cnt-ton]', porTon);

  $('#cntGrupo').textContent = S.grupos.size ? `(${S.grupos.size})` : '';
  $('#cntEstado').textContent = S.estados.size ? `(${S.estados.size})` : '';
  $('#cntCommodity').textContent = S.commodities.size ? `(${S.commodities.size})` : '';
  $('#cntFuente').textContent = S.fuentes.size ? `(${S.fuentes.size})` : '';
  $('#cntTonelaje').textContent = S.tonelajes.size ? `(${S.tonelajes.size})` : '';
}

function pintarRegiones() {
  const sel = $('#fRegion');
  const base = S.todos.filter(f => !S.pais || f.properties.pais === S.pais);
  const cnt = {};
  base.forEach(f => { const r = f.properties.region; if (r) cnt[r] = (cnt[r] || 0) + 1; });
  // se ordena por la etiqueta visible, no por el código (RS va en "Río Grande…")
  const nombres = Object.keys(cnt).sort((a, b) => regionLabel(a).localeCompare(regionLabel(b), 'es'));
  const previo = S.region;
  sel.innerHTML = '<option value="">Todas</option>' +
    nombres.map(r => `<option value="${esc(r)}">${esc(regionLabel(r))} (${nf.format(cnt[r])})</option>`).join('');
  sel.value = nombres.includes(previo) ? previo : '';
  if (sel.value !== previo) S.region = sel.value;
  sel.disabled = nombres.length === 0;
}

/* ========================================================= 6. GRÁFICOS */
/* El largo de la barra es proporcional al valor, tomando como 100% el mayor de
   la lista (no el total), que es lo que deja ver las diferencias.
   El piso de 0,8% es sólo para que un valor diminuto no desaparezca; por debajo
   de ahí varias barras empatan y hay que mirar el número, que va siempre al
   lado. El CSS además garantiza 3 px con min-width.
   OJO: `.fill` necesita `display:block` en el CSS. Es un <span>, y un elemento
   inline ignora el width: sin eso todas las barras se dibujan con 0 px. */
function barras(destino, filas, total, sufijo) {
  const el = $(destino);
  if (!filas.length) { el.innerHTML = '<p class="vacio">Sin datos para esta selección.</p>'; return; }
  const max = Math.max(...filas.map(f => f.n));
  el.innerHTML = filas.map(f => {
    const pct = total ? (100 * f.n / total).toFixed(1).replace('.', ',') : '0';
    // f.tip es opcional: la usa el gráfico de commodities para que al pasar el
    // mouse sobre "Au" salga también "Oro", sin alargar la etiqueta
    const nom = f.tip || f.et;
    return `<div class="barra" data-tip="${esc(nom)}: ${nf.format(f.n)} (${pct}%)">
      <span class="et" title="${esc(nom)}">${esc(f.et)}</span>
      <span class="pista"><span class="fill" style="width:${Math.max(0.8, 100 * f.n / max)}%"></span></span>
      <span class="v">${nf.format(f.n)}</span>
    </div>`;
  }).join('') + (sufijo || '');
}

function pintarGraficos() {
  const F = S.filtradas, T = F.length;

  const com = {};
  F.forEach(f => (f.properties.commodities || []).forEach(c => com[c] = (com[c] || 0) + 1));
  const comOrd = Object.entries(com)
    .map(([et, n]) => ({ et, n, tip: comTexto(et) }))
    .sort((a, b) => b.n - a.n);
  const resto = comOrd.slice(12).reduce((s, x) => s + x.n, 0);
  barras('#grCommodity', comOrd.slice(0, 12), T,
    resto ? `<p class="vacio">+ ${nf.format(resto)} apariciones en otros ${comOrd.length - 12} commodities.</p>` : '');

  const est = {};
  F.forEach(f => { const e = f.properties.estado; est[e] = (est[e] || 0) + 1; });
  barras('#grEstado',
    Object.entries(est).map(([k, n]) => ({ et: ESTADO_LABEL[k] || k, n })).sort((a, b) => b.n - a.n), T);

  const porRegion = !!S.pais;
  $('#grTerrTitulo').textContent = porRegion ? 'Por región' : 'Por país';
  const terr = {};
  F.forEach(f => {
    const p = f.properties;
    const k = porRegion ? (regionLabel(p.region) || 'Sin región') : paisLabel(p.pais);
    terr[k] = (terr[k] || 0) + 1;
  });
  const terrOrd = Object.entries(terr).map(([et, n]) => ({ et, n })).sort((a, b) => b.n - a.n);
  const restoT = terrOrd.slice(14).reduce((s, x) => s + x.n, 0);
  barras('#grTerritorio', terrOrd.slice(0, 14), T,
    restoT ? `<p class="vacio">+ ${nf.format(restoT)} en otras ${terrOrd.length - 14} zonas.</p>` : '');
}

/* ============================================================ 7. TABLA */
/* La tabla se pinta en el cuadro siguiente, no junto con el mapa.
   POR QUÉ: ordenar los 54.720 nombres cuesta ~600 ms y la tabla está al final
   de la página, fuera de pantalla al abrir. Hacerlo antes de mostrar el mapa
   retrasaba lo único que sí se ve. Si llegan dos cambios de filtro seguidos,
   el segundo reemplaza al primero y no se ordena dos veces.
   El paginador llama a pintarTabla() directo, sin pasar por acá: ahí la tabla
   es lo que el usuario está mirando y tiene que responder al toque.
   `tablaPendiente` y `ordenCache` se declaran arriba del todo, no acá; ver el
   comentario donde están. */
function pintarTablaPronto() {
  if (tablaPendiente !== null) clearTimeout(tablaPendiente);
  tablaPendiente = setTimeout(() => { tablaPendiente = null; pintarTabla(); }, 0);
}

function pintarTabla() {
  const key = S.orden, asc = S.ordenAsc ? 1 : -1;

  let filas;
  if (ordenCache.ref === S.filtradas && ordenCache.col === key && ordenCache.asc === asc) {
    filas = ordenCache.filas;
  } else {
    filas = S.filtradas.slice().sort((a, b) => {
      let x = a.properties[key], y = b.properties[key];
      if (typeof x === 'number' || typeof y === 'number') return ((x || 0) - (y || 0)) * asc;
      return String(x ?? '').localeCompare(String(y ?? ''), 'es') * asc;
    });
    ordenCache = { ref: S.filtradas, col: key, asc: asc, filas: filas };
  }

  const paginas = Math.max(1, Math.ceil(filas.length / S.porPagina));
  if (S.pagina > paginas) S.pagina = paginas;
  const desde = (S.pagina - 1) * S.porPagina;
  const vista = filas.slice(desde, desde + S.porPagina);

  $('#cntTabla').textContent = `(${nf.format(filas.length)})`;
  $('#tabla tbody').innerHTML = vista.map(f => {
    const p = f.properties;
    // en la tabla el símbolo va solo, por espacio; el nombre sale al pasar el mouse
    const coms = (p.commodities || []).slice(0, 6)
                   .map(c => `<span class="pill" title="${esc(comTexto(c))}">${esc(c)}</span>`).join('') ||
                 (p.tipo_deposito ? `<span class="pill">${esc(p.tipo_deposito[0])}</span>` : '<span class="pill">—</span>');
    return `<tr data-id="${esc(p.id)}">
      <td class="id">${esc(p.id)}</td>
      <td>${esc(p.nombre)}</td>
      <td>${esc(paisLabel(p.pais))}</td>
      <td>${esc(regionLabel(p.region) || '—')}</td>
      <td>${coms}</td>
      <td>${esc(ESTADO_LABEL[p.estado] || p.estado)}</td>
      <td><span class="pill">${esc(FUENTE_CORTA[p.fuente] || p.fuente)}</span></td>
      <td class="num">${precisionCorta(p.precision_m)}</td>
    </tr>`;
  }).join('') || '<tr><td colspan="8" class="vacio">Ningún yacimiento cumple los filtros.</td></tr>';

  $$('#tabla tbody tr[data-id]').forEach(tr => {
    tr.onclick = () => {
      const f = S.filtradas.find(x => x.properties.id === tr.dataset.id);
      if (f) { abrirFicha(f); if (map) map.flyTo({ center: f.geometry.coordinates, zoom: 12 }); }
    };
  });

  $('#paginacion').innerHTML = filas.length > S.porPagina
    ? `<button type="button" id="pgAnt" ${S.pagina === 1 ? 'disabled' : ''}>‹</button>
       <span>${S.pagina} / ${paginas}</span>
       <button type="button" id="pgSig" ${S.pagina === paginas ? 'disabled' : ''}>›</button>`
    : '';
  if ($('#pgAnt')) $('#pgAnt').onclick = () => { S.pagina--; pintarTabla(); };
  if ($('#pgSig')) $('#pgSig').onclick = () => { S.pagina++; pintarTabla(); };
}

/* ============================================================= 8. MAPA */

/* El color del punto depende del modo elegido (ver MODOS_COLOR). El borde blanco
   (o negro en modo oscuro) separa los puntos cuando se amontonan, que es lo
   normal en los distritos. */
/* ------------------------------------------------- TAMAÑO DEL SÍMBOLO
   Dos escalas multiplicadas: el zoom (como siempre) y el tonelaje, cuando el
   modo "sólo con tonelaje" está activo.

   POR QUÉ MULTIPLICAR Y NO SUMAR: el radio base ya depende del zoom, y sumar
   un número fijo haría que a zoom 2 un yacimiento grande tapara media
   cordillera. Multiplicando, la proporción entre grande y chico se mantiene
   en todos los zooms.

   AQUÍ HUBO UNA SEGUNDA ESCALA, por el nivel 1 a 5 del yacimiento, que movía
   la casilla "Tamaño según yacimiento". Se quitó con la casilla el 2026-11-10:
   decía lo mismo que el tonelaje pero con un nivel en vez del dato real, y
   sólo 11.171 de 54.718 puntos declaraban ese nivel. El campo `tamano` sigue
   en los datos y en la ficha, así que devolverla es volver a poner el `match`.

   ZOOM_RADIO se declara arriba del todo, con el resto del estado, por la
   trampa de siempre: lo usa radioPuntos(), que cuelga de iniciar().

   DÓNDE VA EL ["zoom"]: MapLibre sólo acepta ["zoom"] como entrada del
   interpolate MÁS EXTERNO de la propiedad. Envolverlo en un ["*"] parece lo
   natural y de hecho es lo que había acá, pero la especificación lo rechaza:
   '"zoom" expression may only be used as the input to a top-level "step" or
   "interpolate" expression'. setPaintProperty entonces descarta el valor sin
   avisar en pantalla y el radio se queda en el anterior, así que las casillas
   de tamaño parecían no hacer nada. Por eso ahora el interpolate del zoom
   queda arriba y la multiplicación va DENTRO de cada parada: el resultado
   numérico es idéntico y la expresión sí es válida. */
function radioPuntos() {
  /* Con "sólo con tonelaje" todos los puntos visibles declaran Mt, así que el
     radio sale del tonelaje real. El coalesce y el max son por los que
     declaran 0 o un tonelaje ínfimo: sin ellos caerían fuera de la primera
     parada. Sin el modo activo, el radio depende sólo del zoom. */
  let factor = null;
  if (S.soloTonelaje) {
    factor = ['interpolate', ['linear'],
      ['max', ['coalesce', ['get', 'tonelaje_mt'], 0.01], 0.01]
    ].concat(ESCALA_TON);
  }

  const e = ['interpolate', ['linear'], ['zoom']];
  ZOOM_RADIO.forEach(([z, r]) => e.push(z, factor ? ['*', r, factor] : r));
  return e;
}

function aplicarTamano() {
  if (!mapListo) return;
  map.setPaintProperty('puntos', 'circle-radius', radioPuntos());
}

function pinturaPuntos() {
  const m = modoColor();
  const cp = coloresActivos();
  const match = ['match', ['get', m.prop]];
  // en "precisión" la propiedad es numérica, así que la clave del match tiene
  // que ir como número: con el string de la clave del objeto no calzaría nada
  Object.keys(cp).forEach(k => { match.push(m.ordinal ? Number(k) : k, cp[k]); });
  // todo lo no listado cae acá: el "resto" de la leyenda
  match.push(S.color === 'pais' ? (temaOscuro() ? '#52514e' : '#c3c2b7') : GRIS_SIN_DATO);
  return {
    'circle-color': match,
    'circle-stroke-color': temaOscuro() ? 'rgba(0,0,0,.55)' : 'rgba(255,255,255,.85)'
  };
}

function aplicarColor() {
  const m = modoColor();
  $('#notaColor').textContent = m.nota;
  if (mapListo) {
    map.setPaintProperty('puntos', 'circle-color', pinturaPuntos()['circle-color']);
  }
  pintarMapa(false);
}

function iniciarMapa() {
  const fuentes = {}, capas = [];
  Object.entries(BASES).forEach(([k, b]) => {
    fuentes['base-' + k] = { type: 'raster', tiles: b.tiles, tileSize: 256, maxzoom: b.maxzoom, attribution: b.attr };
    capas.push({
      id: 'capa-base-' + k, type: 'raster', source: 'base-' + k,
      layout: { visibility: k === S.base ? 'visible' : 'none' }
    });
  });

  map = new maplibregl.Map({
    container: 'mapa',
    style: { version: 8, sources: fuentes, layers: capas },
    center: [-69, -28], zoom: 3.4, attributionControl: { compact: true }
  });
  map.addControl(new maplibregl.NavigationControl({ visualizePitch: false }), 'top-right');
  map.addControl(new maplibregl.ScaleControl({ maxWidth: 110, unit: 'metric' }), 'bottom-left');
  map.addControl(new maplibregl.FullscreenControl(), 'top-right');

  map.on('load', () => {
    // Sin agrupación: se dibujan los 17.995 puntos uno a uno. Es justo lo que
    // deja ver la densidad real de cada distrito, y MapLibre lo mueve sin
    // problema a este volumen.
    map.addSource('yac', {
      type: 'geojson',
      data: { type: 'FeatureCollection', features: [] }
    });

    map.addLayer({
      id: 'puntos', type: 'circle', source: 'yac',
      paint: Object.assign({
        'circle-radius': radioPuntos(),
        'circle-stroke-width': ['interpolate', ['linear'], ['zoom'], 4, 0.5, 8, 1, 12, 1.5],
        'circle-opacity': .9
      }, pinturaPuntos())
    });

    map.on('click', 'puntos', e => {
      const p = e.features[0].properties;
      const f = S.todos.find(x => x.properties.id === p.id);
      if (f) abrirFicha(f);
    });
    map.on('mouseenter', 'puntos', () => map.getCanvas().style.cursor = 'pointer');
    map.on('mouseleave', 'puntos', () => map.getCanvas().style.cursor = '');

    mapListo = true;
    pintarMapa(true);
  });
}

function pintarMapa(recentrar) {
  /* La leyenda sale del modo de color activo y sólo con lo que está en
     pantalla. No es decorativa: con más de cuatro colores el color por sí solo
     ya no basta para identificar (ver MODOS_COLOR), así que esto es parte de
     cómo se lee el mapa, no un adorno. */
  const m = modoColor();
  const cp = coloresActivos();
  const cnt = {};
  let nResto = 0;
  /* Acá iba claveColor(f.properties), que por dentro llama a coloresActivos()
     y ése a temaOscuro(), que lee getAttribute del documento. Con 54.720
     puntos eran 54.720 lecturas del DOM y el conteo tardaba 328 ms, más que
     descargar el archivo entero. El modo y la paleta ya están resueltos acá
     arriba en `m` y `cp`, así que el bucle sólo mira el objeto. 12 ms.
     Tiene que seguir dando lo mismo que claveColor: valor si tiene color
     propio, null si cae al gris del "resto". */
  const prop = m.prop;
  const n = S.filtradas.length;
  for (let i = 0; i < n; i++) {
    const v = S.filtradas[i].properties[prop];
    if (v === undefined || v === null || v === '' || cp[v] === undefined) { nResto++; }
    else { const k = String(v); cnt[k] = (cnt[k] || 0) + 1; }
  }
  // en el modo ordinal el orden es la rampa, no la cantidad: si se ordenara por
  // frecuencia la escala de precisión saldría desordenada y no se leería
  const claves = Object.keys(cnt).sort((a, b) => m.ordinal
    ? Number(a) - Number(b)
    : (cnt[b] - cnt[a] || a.localeCompare(b, 'es')));
  let html = claves.map(k =>
    `<span><i style="background:${cp[k]}"></i>${esc(m.etiqueta(k))} <b>${nf.format(cnt[k])}</b></span>`
  ).join('');
  if (nResto) {
    const gris = S.color === 'pais' ? (temaOscuro() ? '#52514e' : '#c3c2b7') : GRIS_SIN_DATO;
    html += `<span><i style="background:${gris}"></i>${esc(m.resto)} <b>${nf.format(nResto)}</b></span>`;
  }
  $('#leyenda').innerHTML = html;

  if (!mapListo) return;
  map.getSource('yac').setData({ type: 'FeatureCollection', features: S.filtradas });

  if (recentrar && S.filtradas.length) {
    let x1 = 180, y1 = 90, x2 = -180, y2 = -90;
    S.filtradas.forEach(f => {
      const [x, y] = f.geometry.coordinates;
      if (x < x1) x1 = x; if (x > x2) x2 = x;
      if (y < y1) y1 = y; if (y > y2) y2 = y;
    });
    if (x1 <= x2 && y1 <= y2) {
      map.fitBounds([[x1, y1], [x2, y2]], { padding: 55, maxZoom: 11, duration: 700 });
    }
  }
}

function aplicarBase() {
  if (!map) return;
  // No hay ningún mapa base oscuro gratuito y sin clave que sirva, así que en
  // tema oscuro se atenúa el mismo ráster en vez de cambiar de proveedor.
  const osc = temaOscuro();
  Object.keys(BASES).forEach(k => {
    const id = 'capa-base-' + k;
    if (!map.getLayer(id)) return;
    map.setLayoutProperty(id, 'visibility', k === S.base ? 'visible' : 'none');
    map.setPaintProperty(id, 'raster-brightness-max', osc ? 0.55 : 1);
    map.setPaintProperty(id, 'raster-saturation', osc ? -0.35 : 0);
    map.setPaintProperty(id, 'raster-contrast', osc ? -0.15 : 0);
  });
}

function refrescarTema() {
  aplicarBase();
  if (mapListo) {
    const pin = pinturaPuntos();
    map.setPaintProperty('puntos', 'circle-color', pin['circle-color']);
    map.setPaintProperty('puntos', 'circle-stroke-color', pin['circle-stroke-color']);
  }
  construirFiltrosFijos();
  $$('input[data-f="fuente"]').forEach(i => i.checked = S.fuentes.has(i.value));
  $$('input[data-f="grupo"]').forEach(i => i.checked = S.grupos.has(i.value));
  $$('input[data-f="estado"]').forEach(i => i.checked = S.estados.has(i.value));
  $$('input[data-f="commodity"]').forEach(i => i.checked = S.commodities.has(i.value));
  aplicar();
}

/* ============================================================= 9. FICHA */
function abrirFicha(f) {
  const p = f.properties;
  S.seleccion = p.id;
  $('#fichaTitulo').textContent = p.nombre;

  const fila = (k, v) => v ? `<dt>${k}</dt><dd>${v}</dd>` : '';
  const lista = a => (a || []).map(x => `<span class="pill">${esc(x)}</span>`).join(' ');
  const [lon, lat] = f.geometry.coordinates;

  let html = '<dl>';
  html += fila('Identificador', `<code>${esc(p.id)}</code>`);
  html += fila('Fuente', esc(FUENTE_LABEL[p.fuente] || p.fuente));
  html += fila('País', esc(paisLabel(p.pais)));
  html += fila(p.pais === 'Australia' ? 'Provincia geológica' : 'Región', esc(p.region));
  html += fila('Provincia / comuna', esc(p.provincia));
  html += fila('Estado', esc(ESTADO_LABEL[p.estado] || p.estado) +
    (p.estado_orig && p.estado_orig !== ESTADO_LABEL[p.estado]
      ? ` <span class="pill">origen: ${esc(p.estado_orig)}</span>` : ''));
  // se muestra aunque no haya código: DINAMIGE sólo trae el texto del origen
  html += fila('Clasificación', p.tipo
    ? esc(TIPO_LABEL[p.tipo] || p.tipo) +
      (p.tipo_orig ? ` <span class="pill">${esc(p.tipo_orig)}</span>` : '')
    : esc(p.tipo_orig));
  html += fila('Importancia', esc(p.importancia));
  html += fila('Grupo de recurso', esc(GRUPO_LABEL[p.grupo] || p.grupo));
  // en la ficha hay espacio, así que el nombre va escrito, no sólo en el title
  html += fila('Commodities', (p.commodities || [])
    .map(c => `<span class="pill">${esc(comTexto(c))}</span>`).join(' '));
  html += fila('Tipo de depósito', lista(p.tipo_deposito));
  html += fila('Modelo', esc(p.modelo));
  html += fila('Otros recursos indicados', lista(p.recursos_txt));
  html += fila('Texto original del recurso', esc(p.recurso_orig));
  html += fila('Minerales principales', lista(p.minerales));
  html += fila('Roca huésped', esc(p.roca_huesped));
  html += fila('Edad', esc(p.edad));
  html += fila('Provincia geológica', esc(p.provincia_geol));
  html += fila('Proyectos Geoinnova', lista(p.proyectos));
  html += fila('Tipo de operación', esc(p.operacion));
  html += fila('Labores', esc(p.labores));
  html += fila('Tamaño de producción', esc(p.tamano_prod));
  html += fila('Tonelaje', tonelajeTexto(p));
  html += fila('Tamaño declarado', esc(p.tamano_txt));
  html += fila('Carta 1:50.000', esc(p.carta));
  html += fila('Coordenadas (WGS84)', `${lat.toFixed(5)}, ${lon.toFixed(5)}`);
  // sólo la compilación propia y MRDS permiten estimar precisión por decimales;
  // Brasil en cambio declara cómo obtuvo la coordenada, que dice bastante más
  html += fila('Precisión estimada', p.precision_m != null ? precisionTexto(p.precision_m) : '');
  html += fila('Origen de la coordenada', esc(p.metodo_coord));
  html += fila('Referencia', esc(p.referencia));
  html += fila('Nota de revisión', esc(p.nota));
  html += fila('Ficha original', p.url
    ? `<a href="${esc(p.url)}" target="_blank" rel="noopener">Ver en USGS MRDS</a>` : '');
  html += '</dl>';

  const OFICIAL = {
    sgb: ['Serviço Geológico do Brasil (SGB)',
          'Capa de ocorrências de recursos minerais de GeoSGB. Se descargaron sólo los registros ' +
          'clasificados como depósito u ocurrencia; los indicios y los indeterminados quedaron fuera.'],
    sgc: ['Servicio Geológico Colombiano (SGC)',
          'Mapa Metalogénico de Colombia, edición 2022. Cada registro trae abajo la referencia ' +
          'bibliográfica de donde el SGC tomó el dato.'],
    dinamige: ['DINAMIGE (Uruguay)',
          'Cobertura GeoMinera. La tabla de origen viene desnormalizada por padrón y sustancia; ' +
          'aquí está agrupada por ficha.']
  };
  if (OFICIAL[p.fuente]) {
    html += `<div class="aviso"><strong>Dato oficial de ${esc(OFICIAL[p.fuente][0])}.</strong>
      ${esc(OFICIAL[p.fuente][1])} Se bajó directamente del servicio, sin pasar por la
      compilación en Excel.</div>`;
  }

  /* Los cinco bloques del Excel. La atribución al servicio es por país y la
     declaró el usuario; el archivo no la registra fila por fila, y tampoco dice
     de qué edición ni de qué año es cada bloque. El aviso lo dice tal cual para
     que nadie le suponga una vigencia que no está confirmada. */
  if (SERVICIO_EXCEL[p.fuente]) {
    html += `<div class="aviso"><strong>Dato de ${esc(SERVICIO_EXCEL[p.fuente][0])}</strong>,
      el servicio geológico de ${esc(SERVICIO_EXCEL[p.fuente][1])}, recogido en la compilación
      propia de Geoinnova. <strong>No está registrada la edición ni el año en que se descargó</strong>,
      así que no se puede afirmar qué tan vigente está.</div>`;
  }

  if (p.fuente === 'dinamige') {
    html += `<div class="aviso">DINAMIGE no publica el estado operativo en esta capa, por eso
      aparece como <em>Sin información</em>. Lo que sí trae es la <strong>importancia</strong>
      (yacimiento, depósito o indicio), más arriba en la ficha.</div>`;
  }

  if (p.estado === 'con_mina' && p.fuente === 'sgb') {
    html += `<div class="aviso">El SGB marca este registro como <strong>mina</strong> pero no dice
      si está activa o inactiva. Igual que el <em>Con mina</em> chileno, no se puede dar por
      supuesto que esté operando.</div>`;
  }

  if (p.fuente === 'mrds') {
    html += `<div class="aviso"><strong>Dato de USGS MRDS, no de la compilación propia.</strong>
      El USGS dejó de actualizar esta base en 2011 y la mayoría de sus fuentes son de los años
      80 y 90. Lo geológico (roca, mineralogía, forma del cuerpo) se mantiene válido; el estado
      operativo, la propiedad y la producción están desactualizados. La exactitud de la
      coordenada es variable y el propio USGS la declara así. Se mantiene sólo en Ecuador,
      Paraguay y Venezuela, donde no hay una fuente nacional abierta que la reemplace.</div>`;
  }

  if (p.precision_m >= 1110) {
    html += `<div class="aviso"><strong>Coordenada de baja precisión.</strong> El origen sólo trae
      ${p.precision_m >= 11100 ? 'uno o ningún decimal' : 'dos decimales'}, así que la ubicación real
      puede estar a ${precisionCorta(p.precision_m)} del punto dibujado. No la uses para trabajo de terreno.</div>`;
  }
  if (p.sin_nombre) {
    html += `<div class="aviso">Este registro no tiene nombre en la base de origen.</div>`;
  }
  if (p.pais === 'Peru' && p.tipo_orig && /^[IVX]+[a-c]?$/.test(p.tipo_orig)) {
    html += `<div class="aviso">El código <strong>${esc(p.tipo_orig)}</strong> viene de la compilación
      peruana y todavía no tiene diccionario. Falta confirmar qué significa.</div>`;
  }

  $('#fichaCuerpo').innerHTML = html;
  $('#ficha').hidden = false;
}

/* ============================================================ 10. CSV
   El CSV sale en ASCII puro, sin tildes ni símbolos: es lo que aguanta sin
   romperse al abrirlo en Excel o QGIS en Windows, donde la codificación por
   defecto sigue siendo cp1252. Los acentos quedan en el visor, no en el
   archivo. Por eso también se usa la etiqueta corta de la fuente, que no
   lleva el punto medio. */
function exportarCSV() {
  const cols = ['id', 'fuente', 'nombre', 'pais', 'region', 'provincia', 'provincia_geol',
    'estado', 'estado_orig', 'importancia', 'tipo', 'tipo_orig', 'grupo', 'commodities',
    'tipo_deposito', 'recursos_txt', 'recurso_orig', 'modelo', 'minerales', 'roca_huesped',
    'edad', 'proyectos', 'operacion', 'labores', 'tamano_prod', 'carta', 'referencia',
    'nota', 'url', 'metodo_coord', 'precision_m', 'latitud', 'longitud'];
  // ojo: deacc() además pasa a minúsculas, así que aquí se normaliza aparte
  // para no destrozar los nombres propios ("São Paulo" -> "Sao Paulo", no "sao paulo")
  const ascii = s => String(s).normalize('NFD').replace(/[̀-ͯ]/g, '')
    .replace(/[‐-―−]/g, '-')   // guiones largos y raya (em dash)
    .replace(/[‘’]/g, "'")
    .replace(/[“”]/g, '"')
    .replace(/[·•]/g, '-')          // punto medio y viñeta
    .replace(/[^\x20-\x7E]/g, '');            // lo que quede fuera de ASCII imprimible
  const q = v => {
    const s = ascii(Array.isArray(v) ? v.join(' | ') : (v ?? ''));
    return /[";\r\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s;
  };
  const filas = S.filtradas.map(f => {
    const p = f.properties, [lon, lat] = f.geometry.coordinates;
    return cols.map(c =>
      c === 'latitud' ? q(lat.toFixed(6)) :
      c === 'longitud' ? q(lon.toFixed(6)) :
      c === 'region' ? q(regionLabel(p.region)) :
      c === 'estado' ? q(ESTADO_LABEL[p.estado] || p.estado) :
      c === 'grupo' ? q(GRUPO_LABEL[p.grupo] || p.grupo) :
      c === 'fuente' ? q(FUENTE_CORTA[p.fuente] || p.fuente) :
      q(p[c])).join(';');
  });
  const csv = cols.join(';') + '\r\n' + filas.join('\r\n');
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  a.download = `yacimientos_${S.pais ? deacc(S.pais) + '_' : ''}${S.filtradas.length}.csv`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}
