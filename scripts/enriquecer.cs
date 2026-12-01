// Nucleo de 08_enriquecer.ps1. Dos cosas: el tamano del yacimiento desde las
// capas de ArcGIS, y el cruce contra MRDS para traer el nombre del deposito.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace Enriquecer {

public class Sitio {
    public string Id, Nombre;
    public double Lon, Lat;
    public HashSet<string> Com = new HashSet<string>();
}

public static class E {

    // ------------------------------------------------------- utilidades
    static string Q(string s) {
        if (s == null) return "";
        s = s.Trim();
        if (s.Length >= 2 && s[0] == '"' && s[s.Length - 1] == '"')
            s = s.Substring(1, s.Length - 2);
        return s.Trim();
    }

    public static string Campo(string l, string k) {
        string pat = "\"" + k + "\":\"";
        int i = l.IndexOf(pat, StringComparison.Ordinal);
        if (i < 0) return "";
        int a = i + pat.Length;
        int b = l.IndexOf('"', a);
        return (b > a) ? l.Substring(a, b - a) : "";
    }

    static bool LeerCoord(string l, out double lon, out double lat) {
        lon = 0; lat = 0;
        int k = l.IndexOf("\"coordinates\":[", StringComparison.Ordinal);
        if (k < 0) return false;
        int b = k + 15;
        int coma = l.IndexOf(',', b);
        int cie = l.IndexOf(']', coma);
        if (coma < 0 || cie < 0) return false;
        return double.TryParse(l.Substring(b, coma - b), NumberStyles.Float, CultureInfo.InvariantCulture, out lon)
            && double.TryParse(l.Substring(coma + 1, cie - coma - 1), NumberStyles.Float, CultureInfo.InvariantCulture, out lat);
    }

    static List<string> LeerCommodities(string l) {
        List<string> r = new List<string>();
        int k = l.IndexOf("\"commodities\":[", StringComparison.Ordinal);
        if (k < 0) return r;
        int i = k + 15;
        while (i < l.Length && l[i] != ']') {
            if (l[i] == '"') {
                int b = l.IndexOf('"', i + 1);
                if (b < 0) break;
                r.Add(l.Substring(i + 1, b - i - 1));
                i = b + 1;
            } else i++;
        }
        return r;
    }

    // =====================================================================
    //  1. TAMANO DEL YACIMIENTO
    //
    //  Escala comun 1 a 5. Las fuentes no hablan el mismo idioma: Chile tiene
    //  nueve niveles de texto, Bolivia tres, MRDS S/M/L y Australia toneladas.
    //  Se guarda SIEMPRE el texto original ademas del numero, para que se vea
    //  de donde salio y nadie tenga que creerle a la escala.
    //
    //  Los cortes de Australia (Mt) los elegi yo, no vienen del dato:
    //      menos de 1 Mt = 1 | 1 a 10 = 2 | 10 a 100 = 3 | 100 a 1000 = 4 | mas = 5
    // =====================================================================
    static Dictionary<string, int> ESCALA = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase) {
        {"artesanal",1}, {"muy pequeno",1}, {"muy pequeno - pequeno",2},
        {"pequeno",2}, {"pequeno - mediano",2},
        {"mediano",3}, {"mediano - grande",4},
        {"grande",4}, {"grande - muy grande",5}, {"muy grande",5},
        {"s",2}, {"m",3}, {"l",4}
    };

    static string Deacc(string s) {
        string d = s.Normalize(NormalizationForm.FormD);
        StringBuilder sb = new StringBuilder();
        foreach (char c in d) {
            if (CharUnicodeInfo.GetUnicodeCategory(c) == UnicodeCategory.NonSpacingMark) continue;
            sb.Append(c);
        }
        // La capa de Bolivia llega con mojibake donde iba la enye, asi que
        // "Pequeno" aparece con el caracter de reemplazo o con un signo de
        // pregunta. Se normalizan los dos a n para que la escala lo reconozca.
        // OJO: el caracter de reemplazo va por CODIGO y no como literal.
        // PowerShell 5.1 lee este .cs sin BOM como ANSI, y el literal se le
        // parte en tres: "Too many characters in character literal".
        char REEMPLAZO = (char)0xFFFD;
        return sb.ToString().Replace(REEMPLAZO, 'n').Replace('?', 'n').Trim();
    }

    public static int Nivel(string texto) {
        if (texto == null) return 0;
        string k = Deacc(texto.Trim().ToLowerInvariant());
        if (k.Length == 0) return 0;
        if (ESCALA.ContainsKey(k)) return ESCALA[k];
        return 0;
    }

    public static int NivelMt(double mt) {
        if (mt <= 0)    return 0;
        if (mt < 1)     return 1;
        if (mt < 10)    return 2;
        if (mt < 100)   return 3;
        if (mt < 1000)  return 4;
        return 5;
    }

    // Lee una capa de ArcGIS. Vienen con TODO en una sola linea, asi que hay
    // que partir por features y no leer por lineas.
    public static List<string[]> LeerCapa(string path, string campoNombre, string campoTam, string campoId) {
        string txt = File.ReadAllText(path);
        List<string[]> r = new List<string[]>();
        string[] trozos = txt.Split(new string[] { "{\"type\":\"Feature\"" }, StringSplitOptions.None);
        for (int i = 1; i < trozos.Length; i++) {
            string t = trozos[i];
            double lon, lat;
            if (!LeerCoord(t, out lon, out lat)) continue;
            string nom = Campo(t, campoNombre);
            string tam = Campo(t, campoTam);
            if (tam.Length == 0) {
                // numerico, sin comillas
                string pat = "\"" + campoTam + "\":";
                int k = t.IndexOf(pat, StringComparison.Ordinal);
                if (k >= 0) {
                    int a = k + pat.Length, b = a;
                    while (b < t.Length && (char.IsDigit(t[b]) || t[b] == '.' || t[b] == '-')) b++;
                    if (b > a) tam = t.Substring(a, b - a);
                }
            }
            string id = "";
            if (campoId.Length > 0) {
                string pat = "\"" + campoId + "\":";
                int k = t.IndexOf(pat, StringComparison.Ordinal);
                if (k >= 0) {
                    int a = k + pat.Length, b = a;
                    while (b < t.Length && char.IsDigit(t[b])) b++;
                    if (b > a) id = t.Substring(a, b - a);
                }
            }
            r.Add(new string[] { id, nom, tam,
                lon.ToString(CultureInfo.InvariantCulture), lat.ToString(CultureInfo.InvariantCulture) });
        }
        return r;
    }

    // =====================================================================
    //  2. CRUCE CONTRA MRDS
    //
    //  Criterio del jefe: match por ubicacion (umbral de distancia) Y por
    //  commodity. El nombre es el RESULTADO, no una condicion, asi que no se
    //  puede usar para confirmar: por eso se exige que compartan al menos un
    //  commodity, o cualquier par de puntos cercanos calzaria.
    // =====================================================================
    static List<Sitio> mrds = new List<Sitio>();
    static Dictionary<long, List<int>> malla = new Dictionary<long, List<int>>();
    const double CELDA = 0.05;   // ~5,5 km

    static long Clave(int cx, int cy) { return (long)cx * 1000000L + cy; }

    public static int CargarMrds(string dir, string paisesCsv) {
        HashSet<string> quiero = new HashSet<string>();
        foreach (string p in paisesCsv.Split('|')) if (p.Length > 0) quiero.Add(p);

        Dictionary<string, string> pais = new Dictionary<string, string>();
        using (StreamReader sr = new StreamReader(Path.Combine(dir, "Location.txt"))) {
            sr.ReadLine(); string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 5) continue;
                string id = Q(c[1]);
                if (id.Length == 0 || pais.ContainsKey(id)) continue;
                pais[id] = Q(c[4]);
            }
        }

        Dictionary<string, Sitio> porId = new Dictionary<string, Sitio>();
        using (StreamReader sr = new StreamReader(Path.Combine(dir, "MRDS.txt"))) {
            sr.ReadLine(); string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 8) continue;
                string id = Q(c[1]);
                string p = pais.ContainsKey(id) ? pais[id] : "";
                if (!quiero.Contains(p)) continue;
                double lon, lat;
                if (!double.TryParse(Q(c[6]), NumberStyles.Float, CultureInfo.InvariantCulture, out lon)) continue;
                if (!double.TryParse(Q(c[7]), NumberStyles.Float, CultureInfo.InvariantCulture, out lat)) continue;
                if (lon == 0 && lat == 0) continue;
                Sitio s = new Sitio();
                s.Id = id; s.Nombre = Q(c[2]); s.Lon = lon; s.Lat = lat;
                porId[id] = s;
            }
        }

        // commodities, con el mismo criterio de simbolo que el script 07
        using (StreamReader sr = new StreamReader(Path.Combine(dir, "Commodity.txt"))) {
            sr.ReadLine(); string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 8) continue;
                Sitio s;
                if (!porId.TryGetValue(Q(c[1]), out s)) continue;
                string code = Q(c[4]);
                string sim = MrdsMundial.M.SimboloDe(code);
                if (sim.Length > 0) s.Com.Add(sim);
            }
        }

        mrds.Clear(); malla.Clear();
        foreach (KeyValuePair<string, Sitio> kv in porId) {
            int idx = mrds.Count;
            mrds.Add(kv.Value);
            int cx = (int)Math.Floor(kv.Value.Lon / CELDA);
            int cy = (int)Math.Floor(kv.Value.Lat / CELDA);
            long k = Clave(cx, cy);
            if (!malla.ContainsKey(k)) malla[k] = new List<int>();
            malla[k].Add(idx);
        }
        return mrds.Count;
    }

    // Devuelve "depId\tnombre\tdistancia\tcandidatos" o "" si no hay match.
    public static string Buscar(double lon, double lat, List<string> com, double radioM) {
        if (com.Count == 0) return "";
        double kx = Math.Cos(lat * Math.PI / 180.0);
        double radioGrados = radioM / 111320.0;
        int c0 = (int)Math.Floor((lon - radioGrados / Math.Max(kx, 0.01)) / CELDA);
        int c1 = (int)Math.Floor((lon + radioGrados / Math.Max(kx, 0.01)) / CELDA);
        int r0 = (int)Math.Floor((lat - radioGrados) / CELDA);
        int r1 = (int)Math.Floor((lat + radioGrados) / CELDA);

        int mejor = -1; double mejorD = double.MaxValue; int cand = 0;
        for (int cx = c0; cx <= c1; cx++)
            for (int cy = r0; cy <= r1; cy++) {
                List<int> lst;
                if (!malla.TryGetValue(Clave(cx, cy), out lst)) continue;
                foreach (int i in lst) {
                    Sitio s = mrds[i];
                    double dx = (s.Lon - lon) * kx * 111320.0;
                    double dy = (s.Lat - lat) * 111320.0;
                    double d = Math.Sqrt(dx * dx + dy * dy);
                    if (d > radioM) continue;
                    bool comparte = false;
                    foreach (string x in com) if (s.Com.Contains(x)) { comparte = true; break; }
                    if (!comparte) continue;
                    cand++;
                    if (d < mejorD) { mejorD = d; mejor = i; }
                }
            }
        if (mejor < 0) return "";
        return mrds[mejor].Id + "\t" + mrds[mejor].Nombre + "\t" +
               mejorD.ToString("F0", CultureInfo.InvariantCulture) + "\t" + cand;
    }

    public static List<string> ComDe(string linea) { return LeerCommodities(linea); }

    public static bool Coord(string linea, out double lon, out double lat) {
        return LeerCoord(linea, out lon, out lat);
    }
}
}
