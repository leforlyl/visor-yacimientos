# =============================================================================
#  Revisa que ningun yacimiento quede en el mar
#
#  POR QUE EXISTE ESTO: el unico control de coordenadas que tenia el pipeline
#  era una CAJA RECTANGULAR por pais (ver $MRDS_PAIS en 01_generar_datos.ps1).
#  Una caja no sirve para esto: el rectangulo de Chile incluye medio Pacifico,
#  asi que un punto podia caer en mar abierto y pasar el control sin problema.
#  Este script hace el test de verdad, punto dentro de poligono contra la linea
#  de costa.
#
#  CAPA DE REFERENCIA: Natural Earth 1:10m (dominio publico), tierra firme mas
#  islas menores. La baja este mismo script a datos_origen\geografia\.
#
#  LIMITE MEDIDO DE ESA CAPA, y es importante: a escala 1:10m las islas chicas
#  NO EXISTEN. Se comprobo una por una que la capa no trae Isla Grevy, ni Ilha
#  de Mare, ni Isla de la Plata, ni Isla Martin Garcia (cero anillos en esas
#  coordenadas), mientras que Chiloe si esta, con 367 vertices. Ademas la costa
#  viene generalizada: un punto sobre Chiloe puede medir ~970 m "mar adentro"
#  solo por el trazado grueso. O sea que este script NO prueba que un punto
#  este mal: prueba que hay que mirarlo.
#
#  POR ESO NO CORRIGE NI BORRA NADA. Solo clasifica y reporta. Mover un punto
#  exigiria inventarle una coordenada que el origen no da, y borrarlo a ciegas
#  se llevaria por delante yacimientos reales: los campos de petroleo de la
#  cuenca de Sergipe-Alagoas estan en el mar PORQUE SON COSTA AFUERA.
#
#  Uso:   powershell -ExecutionPolicy Bypass -File scripts\06_revisar_costa.ps1
#         ... -Tolerancia 1500      metros de costa que se dan por buenos
#         ... -SoloRevisar          lista unicamente lo que queda sin explicar
# =============================================================================
param(
    [int]$Tolerancia = 1500,
    [switch]$SoloRevisar
)

$ErrorActionPreference = 'Stop'
$raiz    = Split-Path $PSScriptRoot -Parent
$dirGeo  = Join-Path $raiz 'datos_origen\geografia'
$puntos  = Join-Path $raiz 'visor\datos\yacimientos.geojson'
$salida  = Join-Path $raiz 'docs\perfiles\revision_costa.csv'

if (-not (Test-Path $puntos)) { throw "no esta $puntos, hay que correr 01_generar_datos.ps1 primero" }
if (-not (Test-Path $dirGeo)) { New-Item -ItemType Directory -Path $dirGeo | Out-Null }

# ------------------------------------------------- 1. capa de costa
$base = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/'
foreach ($f in @('ne_10m_land.geojson', 'ne_10m_minor_islands.geojson')) {
    $dest = Join-Path $dirGeo $f
    if (Test-Path $dest) { continue }
    Write-Host "1/4  bajando $f ..."
    Invoke-WebRequest -Uri ($base + $f) -OutFile $dest -UseBasicParsing -TimeoutSec 300
}

# ------------------------------------------------- 2. motor
# El nucleo va en C#: PowerShell no aguanta 35 mil puntos contra medio millon
# de vertices de costa, y ConvertFrom-Json sobre los 10 MB de Natural Earth es
# inviable en PS 5.1. Por eso tambien el GeoJSON se lee con un lector propio.
Write-Host "2/4  compilando el test mar/tierra..."
$cs = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace VisorCosta {

public class Anillo {
    public double[] X;
    public double[] Y;
    public double MinX, MaxX, MinY, MaxY;
}

public static class Costa {

    static List<Anillo> anillos = new List<Anillo>();
    static Dictionary<int, List<int>> malla = new Dictionary<int, List<int>>();
    const double CELDA = 0.5;

    public static int Cargar(string path) {
        string s = File.ReadAllText(path);
        int antes = anillos.Count;
        int i = 0;
        while (true) {
            int k = s.IndexOf("\"coordinates\"", i, StringComparison.Ordinal);
            if (k < 0) break;
            int b = s.IndexOf('[', k);
            if (b < 0) break;
            i = LeerCoords(s, b);
        }
        return anillos.Count - antes;
    }

    // Lector de arrays anidados por profundidad de corchete. El par [x,y] es
    // siempre el nivel mas hondo, o sea el unico array que contiene numeros
    // sueltos; el array que contiene pares es un anillo. Asi sirve igual para
    // Polygon y para MultiPolygon, sin saber cual es cual.
    static int LeerCoords(string s, int inicio) {
        int prof = 0;
        bool[] tuvoNum = new bool[64];
        int[] nPares = new int[64];
        List<double> nums = new List<double>();
        List<double> rx = new List<double>();
        List<double> ry = new List<double>();
        int i = inicio, n = s.Length;

        while (i < n) {
            char c = s[i];
            if (c == '[') {
                prof++;
                if (prof >= 63) return i;
                tuvoNum[prof] = false;
                nPares[prof] = 0;
                i++;
            } else if (c == ']') {
                if (tuvoNum[prof]) {
                    if (nums.Count >= 2) { rx.Add(nums[0]); ry.Add(nums[1]); }
                    nums.Clear();
                    if (prof - 1 >= 1) nPares[prof - 1]++;
                } else if (nPares[prof] > 0) {
                    if (rx.Count >= 4) Agregar(rx, ry);
                    rx.Clear(); ry.Clear();
                }
                prof--;
                i++;
                if (prof == 0) return i;
            } else if (c == '-' || (c >= '0' && c <= '9')) {
                int j = i;
                while (j < n) {
                    char d = s[j];
                    if (d == '-' || d == '+' || d == '.' || d == 'e' || d == 'E' ||
                        (d >= '0' && d <= '9')) j++;
                    else break;
                }
                double v;
                double.TryParse(s.Substring(i, j - i), NumberStyles.Float,
                                CultureInfo.InvariantCulture, out v);
                nums.Add(v);
                tuvoNum[prof] = true;
                i = j;
            } else {
                i++;
            }
        }
        return i;
    }

    static void Agregar(List<double> rx, List<double> ry) {
        Anillo a = new Anillo();
        a.X = rx.ToArray();
        a.Y = ry.ToArray();
        a.MinX = a.MaxX = a.X[0];
        a.MinY = a.MaxY = a.Y[0];
        for (int i = 1; i < a.X.Length; i++) {
            if (a.X[i] < a.MinX) a.MinX = a.X[i];
            if (a.X[i] > a.MaxX) a.MaxX = a.X[i];
            if (a.Y[i] < a.MinY) a.MinY = a.Y[i];
            if (a.Y[i] > a.MaxY) a.MaxY = a.Y[i];
        }
        anillos.Add(a);
    }

    static int Clave(int cx, int cy) { return cx * 100000 + cy; }

    public static void Indexar() {
        malla.Clear();
        for (int k = 0; k < anillos.Count; k++) {
            Anillo a = anillos[k];
            int x0 = (int)Math.Floor(a.MinX / CELDA), x1 = (int)Math.Floor(a.MaxX / CELDA);
            int y0 = (int)Math.Floor(a.MinY / CELDA), y1 = (int)Math.Floor(a.MaxY / CELDA);
            for (int cx = x0; cx <= x1; cx++)
                for (int cy = y0; cy <= y1; cy++) {
                    int kk = Clave(cx, cy);
                    if (!malla.ContainsKey(kk)) malla[kk] = new List<int>();
                    malla[kk].Add(k);
                }
        }
    }

    // Par-impar: el punto esta en tierra si lo contiene un numero IMPAR de
    // anillos. Asi los agujeros, o sea los lagos grandes, salen gratis. Y basta
    // revisar los anillos cuya caja contiene al punto, porque los demas aportan
    // un numero par de cruces, es decir cero.
    public static bool EnTierra(double lon, double lat) {
        int kk = Clave((int)Math.Floor(lon / CELDA), (int)Math.Floor(lat / CELDA));
        List<int> cand;
        if (!malla.TryGetValue(kk, out cand)) return false;
        int dentro = 0;
        for (int c = 0; c < cand.Count; c++) {
            Anillo a = anillos[cand[c]];
            if (lon < a.MinX || lon > a.MaxX || lat < a.MinY || lat > a.MaxY) continue;
            bool d = false;
            double[] X = a.X; double[] Y = a.Y;
            int n = X.Length;
            for (int i = 0, j = n - 1; i < n; j = i++) {
                if (((Y[i] > lat) != (Y[j] > lat)) &&
                    (lon < (X[j] - X[i]) * (lat - Y[i]) / (Y[j] - Y[i]) + X[i])) d = !d;
            }
            if (d) dentro++;
        }
        return (dentro % 2) == 1;
    }

    static double DistSeg(double px, double py, double ax, double ay,
                          double bx, double by, double kx) {
        double dx = (bx - ax) * kx, dy = by - ay;
        double wx = (px - ax) * kx, wy = py - ay;
        double L = dx * dx + dy * dy;
        double t = (L <= 0) ? 0 : (wx * dx + wy * dy) / L;
        if (t < 0) t = 0; else if (t > 1) t = 1;
        double ex = wx - t * dx, ey = wy - t * dy;
        return Math.Sqrt(ex * ex + ey * ey);
    }

    // Distancia a la costa en metros. Exacta cerca de tierra, que es donde
    // importa; lejos puede quedar corta y da lo mismo, ahi ya esta clarisimo.
    public static double DistCosta(double lon, double lat, double radioGrados) {
        double kx = Math.Cos(lat * Math.PI / 180.0);
        double mejor = double.MaxValue;
        int c0 = (int)Math.Floor((lon - radioGrados) / CELDA);
        int c1 = (int)Math.Floor((lon + radioGrados) / CELDA);
        int r0 = (int)Math.Floor((lat - radioGrados) / CELDA);
        int r1 = (int)Math.Floor((lat + radioGrados) / CELDA);
        HashSet<int> vistos = new HashSet<int>();
        for (int cx = c0; cx <= c1; cx++)
            for (int cy = r0; cy <= r1; cy++) {
                List<int> cand;
                if (!malla.TryGetValue(Clave(cx, cy), out cand)) continue;
                for (int c = 0; c < cand.Count; c++) {
                    if (!vistos.Add(cand[c])) continue;
                    Anillo a = anillos[cand[c]];
                    double[] X = a.X; double[] Y = a.Y;
                    for (int i = 0, j = X.Length - 1; i < X.Length; j = i++) {
                        double d = DistSeg(lon, lat, X[j], Y[j], X[i], Y[i], kx);
                        if (d < mejor) mejor = d;
                    }
                }
            }
        if (mejor == double.MaxValue) return -1;
        return mejor * 111320.0;
    }

    public static int NAnillos() { return anillos.Count; }

    // Cuantos anillos de la capa contienen al punto. Si da 0 en una isla
    // conocida, es que la capa no trae esa isla.
    public static int AnillosQueContienen(double lon, double lat) {
        int kk = Clave((int)Math.Floor(lon / CELDA), (int)Math.Floor(lat / CELDA));
        List<int> cand;
        if (!malla.TryGetValue(kk, out cand)) return 0;
        int cont = 0;
        for (int c = 0; c < cand.Count; c++) {
            Anillo a = anillos[cand[c]];
            if (lon < a.MinX || lon > a.MaxX || lat < a.MinY || lat > a.MaxY) continue;
            cont++;
        }
        return cont;
    }

    // ----------------------------------------------------------- lectura
    public static string Campo(string linea, string nombre) {
        string pat = "\"" + nombre + "\":\"";
        int k = linea.IndexOf(pat, StringComparison.Ordinal);
        if (k < 0) return "";
        int i = k + pat.Length;
        StringBuilder sb = new StringBuilder();
        while (i < linea.Length) {
            char c = linea[i];
            if (c == '\\') { i += 2; sb.Append(' '); continue; }
            if (c == '"') break;
            sb.Append(c);
            i++;
        }
        return sb.ToString();
    }

    public static string Ascii(string s) {
        string d = s.Normalize(NormalizationForm.FormD);
        StringBuilder sb = new StringBuilder();
        foreach (char c in d) {
            if (CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark) continue;
            if (c < 128) sb.Append(c); else sb.Append(' ');
        }
        return sb.ToString().Replace(",", " ").Replace(";", " ").Trim();
    }

    // Devuelve una linea por punto que cayo en el mar, con los campos crudos.
    // El total revisado va en la primera linea.
    public static string[] Revisar(string pathPuntos) {
        List<string> salida = new List<string>();
        int total = 0, mar = 0;
        using (StreamReader sr = new StreamReader(pathPuntos, Encoding.UTF8)) {
            string linea;
            while ((linea = sr.ReadLine()) != null) {
                int k = linea.IndexOf("\"coordinates\":[", StringComparison.Ordinal);
                if (k < 0) continue;
                int b = k + 15;
                int coma = linea.IndexOf(',', b);
                int cierra = linea.IndexOf(']', coma);
                if (coma < 0 || cierra < 0) continue;
                double lon, lat;
                if (!double.TryParse(linea.Substring(b, coma - b), NumberStyles.Float,
                                     CultureInfo.InvariantCulture, out lon)) continue;
                if (!double.TryParse(linea.Substring(coma + 1, cierra - coma - 1),
                                     NumberStyles.Float, CultureInfo.InvariantCulture, out lat)) continue;
                total++;
                if (EnTierra(lon, lat)) continue;
                mar++;
                double dist = DistCosta(lon, lat, 1.0);
                salida.Add(string.Join("\t", new string[] {
                    Campo(linea, "id"),
                    Campo(linea, "fuente"),
                    Ascii(Campo(linea, "pais")),
                    Ascii(Campo(linea, "nombre")),
                    lon.ToString("F6", CultureInfo.InvariantCulture),
                    lat.ToString("F6", CultureInfo.InvariantCulture),
                    Ascii(Campo(linea, "grupo")),
                    Ascii(Campo(linea, "recurso_orig")),
                    dist.ToString("F0", CultureInfo.InvariantCulture) }));
            }
        }
        salida.Insert(0, total + "\t" + mar);
        return salida.ToArray();
    }
}
}
'@
Add-Type -TypeDefinition $cs -Language CSharp

$n1 = [VisorCosta.Costa]::Cargar((Join-Path $dirGeo 'ne_10m_land.geojson'))
$n2 = [VisorCosta.Costa]::Cargar((Join-Path $dirGeo 'ne_10m_minor_islands.geojson'))
[VisorCosta.Costa]::Indexar()
Write-Host ("     capa de costa: {0} anillos de tierra firme + {1} de islas menores" -f $n1, $n2)

# Control de cordura. Si esto falla, el detector esta roto y el resto del
# informe no vale nada, asi que se aborta.
$ctrl = @(
    @{ n = 'Santiago';     lon = -70.6693; lat = -33.4489; esperado = $true  },
    @{ n = 'Chuquicamata'; lon = -68.9000; lat = -22.3000; esperado = $true  },
    @{ n = 'Sao Paulo';    lon = -46.6333; lat = -23.5505; esperado = $true  },
    @{ n = 'Castro';       lon = -73.7650; lat = -42.4800; esperado = $true  },
    @{ n = 'Pacifico';     lon = -85.0000; lat = -20.0000; esperado = $false },
    @{ n = 'Atlantico';    lon = -30.0000; lat = -20.0000; esperado = $false }
)
foreach ($c in $ctrl) {
    $r = [VisorCosta.Costa]::EnTierra($c.lon, $c.lat)
    if ($r -ne $c.esperado) { throw "control de cordura fallido en $($c.n): dio $r" }
}
Write-Host "     control de cordura: los 6 puntos de referencia dan bien"

# ------------------------------------------------- 3. revision
Write-Host "3/4  revisando puntos..."
$t0 = Get-Date
$lineas = [VisorCosta.Costa]::Revisar($puntos)
$cab = $lineas[0].Split("`t")
Write-Host ("     {0} puntos revisados en {1:N1} s" -f $cab[0], ((Get-Date) - $t0).TotalSeconds)

# ------------------------------------------------- 4. clasificacion
# El nombre y el recurso explican casi todo. Las reglas van de la mas segura a
# la mas floja, y la etiqueta dice EN QUE SE APOYA, no "esta bien" o "esta mal".
$ISLA = @('isla','ilha','islote','ilhota','cayo','cay','island','archipielago','arquipelago')
$AGUA = @('bahia','baia','golfo','laguna','lagoa','estuario','enseada','canal','seno','ria')

$filas = New-Object Collections.ArrayList
foreach ($l in $lineas[1..($lineas.Count - 1)]) {
    $c = $l.Split("`t")
    $nombreK = $c[3].ToLower()
    $dist = [double]$c[8]

    $clase = ''
    if     ($c[6] -eq 'energetico')                                   { $clase = 'hidrocarburo costa afuera' }
    elseif ($ISLA | Where-Object { $nombreK -like "*$_*" })           { $clase = 'nombre de isla' }
    elseif ($AGUA | Where-Object { $nombreK -like "*$_*" })           { $clase = 'nombre de cuerpo de agua' }
    elseif ($dist -le $Tolerancia)                                    { $clase = 'borde de costa' }
    else                                                              { $clase = 'REVISAR' }

    [void]$filas.Add([pscustomobject]@{
        id = $c[0]; fuente = $c[1]; pais = $c[2]; nombre = $c[3]
        lon = $c[4]; lat = $c[5]; grupo = $c[6]; recurso = $c[7]
        dist_costa_m = [int]$dist; clasificacion = $clase })
}

$orden = @('REVISAR','nombre de isla','nombre de cuerpo de agua','hidrocarburo costa afuera','borde de costa')
$filas = $filas | Sort-Object @{E={$orden.IndexOf($_.clasificacion)}}, @{E='dist_costa_m';D=$true}

Write-Host "4/4  escribiendo informe..."
$dirSal = Split-Path $salida -Parent
if (-not (Test-Path $dirSal)) { New-Item -ItemType Directory -Path $dirSal | Out-Null }
# CSV solo ASCII: ya viene normalizado desde C#
$sw = New-Object IO.StreamWriter($salida, $false, (New-Object Text.UTF8Encoding($false)))
$sw.WriteLine("id,fuente,pais,nombre,lon,lat,grupo,recurso,dist_costa_m,clasificacion")
foreach ($f in $filas) {
    $sw.WriteLine(($f.id, $f.fuente, $f.pais, $f.nombre, $f.lon, $f.lat,
                   $f.grupo, $f.recurso, $f.dist_costa_m, $f.clasificacion) -join ',')
}
$sw.Close()

Write-Host ""
Write-Host ("EN EL MAR: {0} de {1} puntos" -f $cab[1], $cab[0])
$filas | Group-Object clasificacion | Sort-Object @{E={$orden.IndexOf($_.Name)}} |
    ForEach-Object { Write-Host ("  {0,-28} {1,4}" -f $_.Name, $_.Count) }
Write-Host ""
Write-Host "Sin explicacion, hay que mirarlos a mano:"
$filas | Where-Object { $_.clasificacion -eq 'REVISAR' } |
    Select-Object id, pais, nombre, recurso, lon, lat, dist_costa_m |
    Format-Table -AutoSize | Out-String -Width 160 | Write-Host

if (-not $SoloRevisar) { Write-Host "informe completo: $salida" }
