# =============================================================================
#  Hoja de contacto con todas las banderas, para revisarlas de una sola vez
#
#  Las banderas van dibujadas a mano en SVG dentro de visor\js\app.js y son
#  167 paises. Mirarlas una por una en el visor, cambiando de continente,
#  es inviable. Esto genera una pagina con todas juntas, grandes y chicas,
#  en fondo claro y oscuro.
#
#  NO duplica las banderas: las EXTRAE de app.js, asi que lo que se ve aca es
#  exactamente lo que dibuja el visor. Si se corrige una bandera, se vuelve a
#  correr esto y la hoja queda al dia.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\revisar_banderas.ps1
#  Deja:  docs\revision_banderas.html   (se abre con doble clic)
# =============================================================================

$ErrorActionPreference = "Stop"

$raiz = Split-Path -Parent $PSScriptRoot
$appJs = Join-Path $raiz "visor\js\app.js"
$salida = Join-Path $raiz "docs\revision_banderas.html"

if (-not (Test-Path $appJs)) { throw "No esta visor\js\app.js en $appJs" }

$txt = [IO.File]::ReadAllText($appJs)

# --- recortar los dos bloques que hacen falta, por sus marcas de inicio y fin.
#     Se busca el cierre concreto de cada uno y no "el primer };" que aparezca,
#     porque adentro hay objetos y funciones que tambien cierran asi.
function Recortar([string]$todo, [string]$desde, [string]$hasta) {
    $i = $todo.IndexOf($desde)
    if ($i -lt 0) { throw "No se encontro el bloque que empieza con: $desde" }
    $j = $todo.IndexOf($hasta, $i)
    if ($j -lt 0) { throw "No se encontro el cierre: $hasta" }
    return $todo.Substring($i, $j - $i + $hasta.Length)
}

$bloqueIso = Recortar $txt "const PAIS_ISO = {" "`n};"
$bloqueBand = Recortar $txt "const BANDERA = (() => {" "`n})();"
$bloqueLabel = Recortar $txt "const PAIS_LABEL = {" "`n};"

# esc() y banderaSvg() tambien viven en app.js, pero son cortas y dependen de
# cosas del visor, asi que aca van sus equivalentes minimos.
$js = @"
$bloqueLabel
const paisLabel = p => PAIS_LABEL[p] || p;
$bloqueIso
$bloqueBand
let _n = 0;
function banderaSvg(iso, titulo) {
  const d = BANDERA[iso];
  if (!d) return '';
  const uid = 'bnd' + (++_n);
  return '<svg class="bandera" viewBox="0 0 30 20" role="img" aria-label="Bandera de ' +
         (titulo || iso) + '">' + d.replace(/@UID@/g, uid) + '</svg>';
}

// un pais por bandera; si dos paises comparten dibujo (Guayana Francesa y las
// Antillas Francesas usan la de Francia) se listan los dos, para que se vea
const porIso = {};
Object.keys(PAIS_ISO).forEach(p => {
  const i = PAIS_ISO[p];
  (porIso[i] = porIso[i] || []).push(paisLabel(p));
});

const cont = document.getElementById('hoja');
Object.keys(BANDERA).sort().forEach(iso => {
  const nombres = porIso[iso] || ['(ningun pais usa este codigo)'];
  const d = document.createElement('figure');
  d.className = 'celda' + (porIso[iso] ? '' : ' huerfana');
  d.innerHTML = '<div class="tiras">' +
      '<span class="chico">' + banderaSvg(iso, iso) + '</span>' +
      '<span class="grande">' + banderaSvg(iso, iso) + '</span></div>' +
      '<figcaption><b>' + iso + '</b><br>' + nombres.join('<br>') + '</figcaption>';
  cont.appendChild(d);
});
document.getElementById('cuenta').textContent =
  Object.keys(BANDERA).length + ' dibujos para ' + Object.keys(PAIS_ISO).length + ' paises';
"@

$html = @"
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>Revision de banderas - Visor de Yacimientos</title>
<style>
  :root { --fondo:#fcfcfb; --texto:#23221f; --borde:#dcdbd4; --panel:#fff; }
  body.oscuro { --fondo:#1b1a18; --texto:#eceae4; --borde:#3a3835; --panel:#232220; }
  body { margin:0; padding:20px 24px 60px; background:var(--fondo); color:var(--texto);
         font:14px/1.45 system-ui, "Segoe UI", sans-serif; }
  h1 { font-size:19px; margin:0 0 4px; }
  p.sub { margin:0 0 6px; color:#8a877e; font-size:13px; }
  .aviso { max-width:780px; margin:12px 0 18px; padding:10px 13px; border:1px solid var(--borde);
           border-radius:7px; background:var(--panel); font-size:13px; }
  .barra { margin:0 0 18px; }
  button { font:inherit; font-size:13px; padding:6px 13px; border:1px solid var(--borde);
           border-radius:6px; background:var(--panel); color:var(--texto); cursor:pointer; }
  #hoja { display:grid; gap:12px;
          grid-template-columns:repeat(auto-fill, minmax(150px, 1fr)); }
  .celda { margin:0; padding:9px; border:1px solid var(--borde); border-radius:7px;
           background:var(--panel); text-align:center; }
  .celda.huerfana { border-color:#d08b1f; }
  .tiras { display:flex; align-items:center; justify-content:center; gap:10px; min-height:44px; }
  /* el tamano chico es EL DEL VISOR: 16x11. Si una bandera solo se entiende en
     el grande, a ese tamano no sirve y hay que simplificarla mas */
  .chico svg { width:16px; height:11px; }
  .grande svg { width:48px; height:32px; }
  svg.bandera { border-radius:1.5px; box-shadow:0 0 0 .5px rgba(125,125,125,.65); }
  figcaption { margin-top:7px; font-size:12px; line-height:1.3; }
  figcaption b { font-size:13px; }
</style>
</head>
<body>
<h1>Revision de banderas</h1>
<p class="sub" id="cuenta"></p>
<div class="aviso">
  <strong>Son simplificadas a proposito.</strong> En el visor se ven a 16x11 px
  (el tamano de la izquierda en cada celda), donde los escudos, las caras de los
  soles y los textos no se distinguen. El de la derecha esta a 48x32 solo para
  poder revisarlas; <strong>si una bandera solo se entiende en el grande, a ese
  tamano no sirve</strong>. En las pestanas del visor la bandera va siempre al
  lado del nombre del pais, nunca sola.
  <br><br>
  Generado el $(Get-Date -Format 'dd-MM-yyyy HH:mm') desde <code>visor\js\app.js</code>.
  Para actualizarla: <code>scripts\revisar_banderas.ps1</code>.
</div>
<div class="barra"><button type="button" id="btnTema">Cambiar a fondo oscuro</button></div>
<div id="hoja"></div>
<script>
$js
document.getElementById('btnTema').onclick = function () {
  document.body.classList.toggle('oscuro');
  this.textContent = document.body.classList.contains('oscuro')
    ? 'Cambiar a fondo claro' : 'Cambiar a fondo oscuro';
};
</script>
</body>
</html>
"@

$dir = Split-Path -Parent $salida
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
[IO.File]::WriteAllText($salida, $html, (New-Object Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "  LISTO: $salida" -ForegroundColor Green
Write-Host "  Abrelo con doble clic. Trae el boton para ver las banderas en fondo oscuro."
Write-Host ""
