// Nucleo de 07_extraer_mrds_mundial.ps1. Va en C# porque son ~1,2 millones de
// filas repartidas en cinco tablas y PowerShell no da.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace MrdsMundial {

public class Sitio {
    public string Id, Nombre, Estado, EstadoOrig, Pais, Iso, Continente, TamDep, TamProd;
    public double Lon, Lat;
    public int Decimales;
    public List<string> Simbolos = new List<string>();
    public List<string> Textos = new List<string>();
    public string Principal = "";
    public bool Metal, NoMetal, Energia;
}

public static class M {

    // ---------------------------------------------------------- union-find
    static Dictionary<string, string> padre = new Dictionary<string, string>();

    static string Raiz(string a) {
        string r = a;
        while (padre[r] != r) r = padre[r];
        while (padre[a] != r) { string s = padre[a]; padre[a] = r; a = s; }
        return r;
    }

    static void Unir(string a, string b) {
        if (!padre.ContainsKey(a)) padre[a] = a;
        if (!padre.ContainsKey(b)) padre[b] = b;
        string ra = Raiz(a), rb = Raiz(b);
        if (ra != rb) padre[ra] = rb;
    }

    public static string Canon(string id) {
        return padre.ContainsKey(id) ? Raiz(id) : id;
    }

    // ---------------------------------------------------------- utilidades
    static string Q(string s) {
        if (s == null) return "";
        s = s.Trim();
        if (s.Length >= 2 && s[0] == '"' && s[s.Length - 1] == '"')
            s = s.Substring(1, s.Length - 2);
        return s.Trim();
    }

    static string Esc(string s) {
        StringBuilder sb = new StringBuilder();
        foreach (char c in s) {
            if (c == '"') sb.Append("\\\"");
            else if (c == '\\') sb.Append("\\\\");
            else if (c < 32) sb.Append(' ');
            else sb.Append(c);
        }
        return sb.ToString();
    }

    // ------------------------------------------------- codigo -> simbolo
    // REGLA: se mapea a simbolo SOLO si el modelo del visor ya tiene ese
    // simbolo. Lo demas queda como texto en recurso_orig, igual que las gemas.
    // Por eso N (nitrogeno), Cl, Br, Ra y Si no entran: no estan en $SIMBOLOS
    // del script 01 y agregarlos cambiaria el modelo sin que nadie lo pida.
    static Dictionary<string, string> SIMB = new Dictionary<string, string>();
    static HashSet<string> SIN_SIMBOLO = new HashSet<string>();

    static void Mapa(string codigos, string simbolo) {
        foreach (string c in codigos.Split(' '))
            if (c.Length > 0) SIMB[c] = simbolo;
    }

    static M() {
        // elementos cuyo codigo MRDS es el simbolo en mayuscula
        string[] directos = { "AU","Au", "AG","Ag", "CU","Cu", "PB","Pb", "ZN","Zn",
            "FE","Fe", "U","U", "MN","Mn", "W","W", "CR","Cr", "V","V", "MO","Mo",
            "BA","Ba", "F","F", "HG","Hg", "SB","Sb", "AL","Al", "P","P", "SN","Sn",
            "NI","Ni", "AS","As", "BE","Be", "CO","Co", "S","S", "TI","Ti", "TH","Th",
            "BI","Bi", "MG","Mg", "CA","Ca", "ZR","Zr", "NB","Nb", "B","B", "TA","Ta",
            "LI","Li", "K","K", "CD","Cd", "TE","Te", "SR","Sr", "NA","Na", "SE","Se",
            "RE","Re", "TL","Tl", "GE","Ge", "GA","Ga", "IN","In", "I","I", "CS","Cs",
            "RB","Rb", "SC","Sc", "HF","Hf" };
        for (int i = 0; i < directos.Length; i += 2) SIMB[directos[i]] = directos[i + 1];

        // variantes industriales del mismo elemento
        Mapa("AL_C AL_CLY", "Al");
        Mapa("FE_P FE_PYR", "Fe");
        Mapa("CR_F", "Cr");
        Mapa("TI_M TI_P TI_HM TI_I TI_R", "Ti");
        Mapa("ZN_R ZN_S", "Zn");
        Mapa("PB_R PB_S", "Pb");
        Mapa("AU_R", "Au");
        Mapa("AG_R", "Ag");
        Mapa("W_C W_R", "W");
        Mapa("MN_F", "Mn");
        Mapa("NI_S NI_R NI_L", "Ni");
        Mapa("CU_O CU_S", "Cu");
        Mapa("SN_T", "Sn");
        Mapa("TA_S", "Ta");
        Mapa("S_P S_A", "S");
        Mapa("K_P", "K");
        Mapa("MG_C", "Mg");
        Mapa("NA_H NA_S NA_SS NA_SC", "Na");   // halita, sal, sulfato y carbonato de sodio
        // familias que el visor ya trata como grupo
        Mapa("PGE PGE_IR PGE_OS PGE_RH PGE_RU", "PGE");  // Ir, Os, Rh y Ru no estan en el modelo
        Mapa("PGE_PT", "Pt");
        Mapa("PGE_PD", "Pd");
        Mapa("REE REE_CE REE_Y", "REE");
        Mapa("COA COA_L COA_B COA_S COA_A", "Carbon");

        // Commodities con NOMBRE, no simbolo. El visor ya tenia tres asi
        // (REE, PGE y Carbon), asi que esto sigue el patron en vez de
        // inventar uno. Decidido por el usuario el 2026-10-24.
        //
        // No se mapean al elemento a proposito: el diamante y el grafito son
        // carbono, pero se explotan COMO MINERAL y no como mena del elemento.
        // Mapear GEM_D a C diria que ahi se produce carbono, y ademas lo
        // mezclaria con el carbon mineral, que es otro mercado.
        Mapa("GEM_D", "Diamante");
        Mapa("GRF", "Grafito");
        Mapa("TLC", "Talco");
        Mapa("SIL", "Silice");            // SIL_F y SIL_T son ferrosilicio y tripoli, otra cosa
        Mapa("GYP GYP_A", "Yeso");
        Mapa("ASB", "Asbesto");
        Mapa("MIC", "Mica");
        // Una sola etiqueta para todas las piedras preciosas
        Mapa("GEM GEM_E GEM_R GEM_SA GEM_J GEM_SP ABR_G", "Gemas");
    }

    // Lo usa enriquecer.cs para cruzar con los mismos simbolos que se
    // publicaron, en vez de mantener una segunda tabla que se desincronice.
    public static string SimboloDe(string code) {
        return SIMB.ContainsKey(code) ? SIMB[code] : "";
    }

    public static string CodigosSinSimbolo() {
        List<string> l = new List<string>(SIN_SIMBOLO);
        l.Sort();
        return string.Join(" ", l.ToArray());
    }

    // ------------------------------------------------------------- paises
    // MRDS escribe los paises en ingles. El visor los guarda en ASCII y pone
    // los acentos en pantalla con PAIS_LABEL de app.js, asi que aca van sin
    // tildes a proposito. Lo que no este en la tabla se deja tal cual y sale
    // listado al final del script 07 para poder agregarlo.
    //
    // De paso se arregla basura del propio MRDS: "Bahamas, the" y
    // "Bahamas, The" son dos paises distintos para la base, y son uno.
    static Dictionary<string, string> PAIS = new Dictionary<string, string>();

    static void P(string ingles, string espanol) { PAIS[ingles] = espanol; }

    static void CargarPaises() {
        P("United States","Estados Unidos");   P("Mexico","Mexico");
        // Los ocho con fuente nacional no entran en la extraccion normal, pero
        // el script 09 corre esta misma tuberia sin exclusiones para sacar los
        // depositos con tonelaje. Sin traducir, Brasil llegaba como "Brazil" y
        // habria abierto una pestanya de pais aparte en el visor.
        P("Brazil","Brasil");                  P("Peru","Peru");
        P("Chile","Chile");                    P("Argentina","Argentina");
        P("Bolivia","Bolivia");                P("Colombia","Colombia");
        P("Uruguay","Uruguay");                P("Australia","Australia");
        P("Canada","Canada");                  P("Russia","Rusia");
        P("China","China");                    P("India","India");
        P("South Africa","Sudafrica");         P("France","Francia");
        P("Costa Rica","Costa Rica");          P("Cuba","Cuba");
        P("Japan","Japon");                    P("Iran","Iran");
        P("Philippines","Filipinas");          P("Jamaica","Jamaica");
        P("Panama","Panama");                  P("Kazakhstan","Kazajistan");
        P("Zimbabwe","Zimbabue");              P("Honduras","Honduras");
        P("Turkey","Turquia");                 P("Thailand","Tailandia");
        P("Laos","Laos");                      P("Algeria","Argelia");
        P("New Zealand","Nueva Zelanda");      P("Egypt","Egipto");
        P("Guatemala","Guatemala");            P("Germany","Alemania");
        P("Spain","Espana");                   P("Somalia","Somalia");
        P("Suriname","Surinam");               P("Italy","Italia");
        P("Korea, South","Corea del Sur");     P("Korea, North","Corea del Norte");
        P("Morocco","Marruecos");              P("Zambia","Zambia");
        P("Malaysia","Malasia");               P("Ukraine","Ucrania");
        P("Dominican Republic","Republica Dominicana");
        P("Sweden","Suecia");                  P("Guyana","Guyana");
        P("Congo (Kinshasa)","Republica Democratica del Congo");
        P("Congo (Brazzaville)","Republica del Congo");
        P("United Kingdom","Reino Unido");     P("Indonesia","Indonesia");
        P("Burma","Myanmar");                  P("Finland","Finlandia");
        P("Papua New Guinea","Papua Nueva Guinea");
        P("Norway","Noruega");                 P("Namibia","Namibia");
        P("Ghana","Ghana");                    P("Haiti","Haiti");
        P("Tunisia","Tunez");                  P("Nicaragua","Nicaragua");
        P("Tanzania","Tanzania");              P("Greece","Grecia");
        P("Madagascar","Madagascar");          P("Uzbekistan","Uzbekistan");
        P("Poland","Polonia");                 P("Libya","Libia");
        P("Cambodia","Camboya");               P("Iraq","Irak");
        P("Pakistan","Pakistan");              P("Albania","Albania");
        P("Romania","Rumania");                P("Serbia","Serbia");
        P("Kyrgyzstan","Kirguistan");          P("Hungary","Hungria");
        P("Ethiopia","Etiopia");               P("Taiwan","Taiwan");
        P("Saudi Arabia","Arabia Saudita");    P("El Salvador","El Salvador");
        P("Botswana","Botsuana");              P("Austria","Austria");
        P("Tajikistan","Tayikistan");          P("Portugal","Portugal");
        P("Czech Republic","Republica Checa"); P("Vietnam","Vietnam");
        P("Mozambique","Mozambique");          P("Guinea","Guinea");
        P("Bulgaria","Bulgaria");              P("Afghanistan","Afganistan");
        P("Uganda","Uganda");                  P("Israel","Israel");
        P("Bosnia and Herzegovina","Bosnia y Herzegovina");
        P("Sierra Leone","Sierra Leona");      P("Ireland","Irlanda");
        P("Mali","Mali");                      P("Kenya","Kenia");
        P("Cote D'Ivoire","Costa de Marfil");  P("Belgium","Belgica");
        P("Armenia","Armenia");                P("Slovakia","Eslovaquia");
        P("Georgia","Georgia");                P("Netherlands","Paises Bajos");
        P("Liberia","Liberia");                P("Jordan","Jordania");
        P("Sri Lanka","Sri Lanka");            P("Macedonia","Macedonia del Norte");
        P("Denmark","Dinamarca");              P("Niger","Niger");
        P("Gabon","Gabon");                    P("Burkina Faso","Burkina Faso");
        P("Sudan","Sudan");                    P("Nigeria","Nigeria");
        P("Senegal","Senegal");                P("Mongolia","Mongolia");
        P("Cyprus","Chipre");                  P("Angola","Angola");
        P("Malawi","Malaui");                  P("Azerbaijan","Azerbaiyan");
        P("Swaziland","Esuatini");             P("Slovenia","Eslovenia");
        P("Mauritania","Mauritania");          P("Saint Lucia","Santa Lucia");
        P("Fiji","Fiyi");                      P("Cameroon","Camerun");
        P("Syria","Siria");                    P("Burundi","Burundi");
        P("Belize","Belice");                  P("Croatia","Croacia");
        P("Saint Kitts and Nevis","San Cristobal y Nieves");
        P("Togo","Togo");                      P("Montenegro","Montenegro");
        P("Turkmenistan","Turkmenistan");      P("Bahamas, the","Bahamas");
        P("Bahamas, The","Bahamas");           P("Gambia, the","Gambia");
        P("Gambia, The","Gambia");             P("Rwanda","Ruanda");
        P("Antigua and Barbuda","Antigua y Barbuda");
        P("Western Sahara","Sahara Occidental");
        P("Oman","Oman");                      P("Nauru","Nauru");
        P("Estonia","Estonia");                P("Belarus","Bielorrusia");
        P("Switzerland","Suiza");              P("Solomon Islands","Islas Salomon");
        P("Nepal","Nepal");                    P("Luxembourg","Luxemburgo");
        P("Bangladesh","Banglades");           P("Lesotho","Lesoto");
        P("Dominica","Dominica");              P("Benin","Benin");
        P("Antarctica","Antartida");           P("Vanuatu","Vanuatu");
        P("United Arab Emirates","Emiratos Arabes Unidos");
        P("Trinidad and Tobago","Trinidad y Tobago");
        P("Singapore","Singapur");
        P("Saint Vincent and the Grenadines","San Vicente y las Granadinas");
        P("Qatar","Catar");                    P("Palau","Palaos");
        P("Lithuania","Lituania");             P("Lebanon","Libano");
        P("Iceland","Islandia");               P("Barbados","Barbados");
        P("Bahrain","Barein");                 P("Latvia","Letonia");
        P("Moldova","Moldavia");               P("Greenland","Groenlandia");
        P("Yemen","Yemen");                    P("Chad","Chad");
        P("Eritrea","Eritrea");                P("Djibouti","Yibuti");
        P("Central African Republic","Republica Centroafricana");
        P("Equatorial Guinea","Guinea Ecuatorial");
        P("Guinea-Bissau","Guinea-Bisau");     P("Bhutan","Butan");
        P("Grenada","Granada");                P("Seychelles","Seychelles");
        P("Mauritius","Mauricio");             P("Comoros","Comoras");
        P("New Caledonia","Nueva Caledonia");  P("Kuwait","Kuwait");
    }

    // MRDS archiva los territorios de ultramar bajo la metropoli, asi que
    // "France" sale en Sudamerica y en Oceania, y "Denmark" en America del
    // Norte. En un mapa eso se lee como error. El continente lo da la propia
    // base, asi que la desambiguacion no inventa nada: solo separa lo que ya
    // estaba separado en el dato.
    public static string AfinarPais(string pais, string continente) {
        if (pais == "Francia") {
            if (continente == "America del Sur") return "Guayana Francesa";
            if (continente == "Oceania")         return "Nueva Caledonia";
            if (continente == "Caribe")          return "Antillas Francesas";
        }
        if (pais == "Dinamarca" && continente == "America del Norte") return "Groenlandia";
        if (pais == "Paises Bajos" && continente == "America del Sur") return "Antillas Neerlandesas";
        return pais;
    }

    static HashSet<string> paisSinTraducir = new HashSet<string>();

    public static string TraducirPais(string ingles) {
        if (PAIS.Count == 0) CargarPaises();
        if (PAIS.ContainsKey(ingles)) return PAIS[ingles];
        if (ingles.Length > 0) paisSinTraducir.Add(ingles);
        return ingles;
    }

    public static string PaisesSinTraducir() {
        List<string> l = new List<string>(paisSinTraducir);
        l.Sort();
        return l.Count == 0 ? "(ninguno)" : string.Join(" | ", l.ToArray());
    }

    // --------------------------------------------------------- continentes
    static Dictionary<string, string> CONT = new Dictionary<string, string>() {
        {"NA","America del Norte"}, {"CR","Caribe"}, {"SA","America del Sur"},
        {"EU","Europa"}, {"AF","Africa"}, {"AS","Asia"}, {"OC","Oceania"},
        {"AN","Antartida"}
    };

    // "Past Producer" va a explotacion_antigua y NO a paralizado, que es donde
    // estaba (3.769 puntos). Paralizado significa "estuvo operando y hoy esta
    // detenido"; explotacion_antigua, "produjo en el pasado", que es justo lo
    // que dice Past Producer. Ademas estaba incoherente con el resto: los
    // "Productor pasado" del SGC colombiano si iban a explotacion_antigua, asi
    // que el mismo concepto caia en dos sitios segun la fuente, inflando
    // Paralizado y dejando Explotacion antigua en 385 cuando son miles.
    static Dictionary<string, string> estadoMap = new Dictionary<string, string>() {
        {"Producer","produccion"}, {"Past Producer","explotacion_antigua"},
        {"Occurrence","ocurrencia"}, {"Prospect","exploracion"},
        {"Unknown","sin_informacion"}, {"Plant","planta"}
    };

    // =====================================================================
    public static string Correr(string dirMrds, string paisesExcluidos,
                                string salida, string salidaDesc) {
        HashSet<string> excl = new HashSet<string>();
        foreach (string p in paisesExcluidos.Split('|'))
            if (p.Length > 0) excl.Add(p);

        // ---- 1. duplicados declarados
        int pares = 0;
        using (StreamReader sr = new StreamReader(Path.Combine(dirMrds, "Dups.txt"))) {
            sr.ReadLine();
            string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 3) continue;
                string a = Q(c[1]), b = Q(c[2]);
                if (a.Length == 0 || b.Length == 0) continue;
                Unir(a, b); pares++;
            }
        }

        // ---- 2. pais y continente
        Dictionary<string, string> pais = new Dictionary<string, string>();
        Dictionary<string, string> cont = new Dictionary<string, string>();
        using (StreamReader sr = new StreamReader(Path.Combine(dirMrds, "Location.txt"))) {
            sr.ReadLine();
            string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 5) continue;
                string id = Q(c[1]);
                if (id.Length == 0 || pais.ContainsKey(id)) continue;
                pais[id] = Q(c[4]);
                string r = Q(c[3]);
                cont[id] = CONT.ContainsKey(r) ? CONT[r] : "";
            }
        }

        // ---- 3. tamano del deposito
        Dictionary<string, string> tamDep = new Dictionary<string, string>();
        Dictionary<string, string> tamPrd = new Dictionary<string, string>();
        using (StreamReader sr = new StreamReader(Path.Combine(dirMrds, "Deposits.txt"))) {
            sr.ReadLine();
            string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 25) continue;
                string id = Q(c[1]);
                if (id.Length == 0) continue;
                string d = Q(c[24]), p = Q(c[22]);
                if (d.Length > 0 && !tamDep.ContainsKey(id)) tamDep[id] = d;
                if (p.Length > 0 && !tamPrd.ContainsKey(id)) tamPrd[id] = p;
            }
        }

        // ---- 4. sitios con coordenada, ya colapsados por grupo de duplicados
        Dictionary<string, Sitio> sitios = new Dictionary<string, Sitio>();
        int leidos = 0, sinCoord = 0, fueraPais = 0, colapsados = 0;
        using (StreamReader sr = new StreamReader(Path.Combine(dirMrds, "MRDS.txt"))) {
            sr.ReadLine();
            string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 8) continue;
                leidos++;
                string id = Q(c[1]);
                double lon, lat;
                string slon = Q(c[6]), slat = Q(c[7]);
                if (!double.TryParse(slon, NumberStyles.Float, CultureInfo.InvariantCulture, out lon) ||
                    !double.TryParse(slat, NumberStyles.Float, CultureInfo.InvariantCulture, out lat)) {
                    sinCoord++; continue;
                }
                if (lon == 0 && lat == 0) { sinCoord++; continue; }
                if (lat < -90 || lat > 90 || lon < -180 || lon > 180) { sinCoord++; continue; }

                string p = pais.ContainsKey(id) ? pais[id] : "";
                if (p.Length == 0 || excl.Contains(p)) { fueraPais++; continue; }

                string g = Canon(id);
                if (sitios.ContainsKey(g)) { colapsados++; continue; }

                Sitio s = new Sitio();
                s.Id = "MR-" + id;
                s.Nombre = Q(c[2]);
                if (s.Nombre.Length == 0) s.Nombre = "Sin nombre";
                string de = Q(c[3]);
                s.Estado = estadoMap.ContainsKey(de) ? estadoMap[de] : "sin_informacion";
                // El texto original se guarda, igual que hacen TODAS las demas
                // fuentes. Antes no se guardaba y los 20.478 puntos de MRDS
                // eran los unicos cuya clasificacion no se podia auditar sin
                // volver al volcado original.
                s.EstadoOrig = de;
                s.Lon = lon; s.Lat = lat;
                s.Continente = cont.ContainsKey(id) ? cont[id] : "";
                // el continente va ANTES: AfinarPais lo necesita para separar
                // los territorios de ultramar de la metropoli
                s.Pais = AfinarPais(TraducirPais(p), s.Continente);
                s.TamDep = tamDep.ContainsKey(id) ? tamDep[id] : "";
                s.TamProd = tamPrd.ContainsKey(id) ? tamPrd[id] : "";
                int pt = slat.IndexOf('.');
                s.Decimales = (pt < 0) ? 0 : (slat.Length - pt - 1);
                sitios[g] = s;
            }
        }

        // ---- 5. commodities, agregadas al representante del grupo
        using (StreamReader sr = new StreamReader(Path.Combine(dirMrds, "Commodity.txt"))) {
            sr.ReadLine();
            string l;
            while ((l = sr.ReadLine()) != null) {
                string[] c = l.Split('\t');
                if (c.Length < 8) continue;
                string g = Canon(Q(c[1]));
                Sitio s;
                if (!sitios.TryGetValue(g, out s)) continue;
                string nombre = Q(c[3]), code = Q(c[4]), tipo = Q(c[5]), imp = Q(c[7]);

                if (tipo == "Metallic") s.Metal = true;
                else if (tipo == "Non-metallic") s.NoMetal = true;
                else if (tipo == "Energy") s.Energia = true;

                if (SIMB.ContainsKey(code)) {
                    string sim = SIMB[code];
                    if (!s.Simbolos.Contains(sim)) s.Simbolos.Add(sim);
                    if (imp == "Primary" && s.Principal.Length == 0) s.Principal = sim;
                } else {
                    if (code.Length > 0) SIN_SIMBOLO.Add(code);
                    if (nombre.Length > 0 && !s.Textos.Contains(nombre)) s.Textos.Add(nombre);
                }
            }
        }

        // ---- 6. escritura, un feature por linea
        int escritos = 0;
        Dictionary<string, int> porCont = new Dictionary<string, int>();
        Dictionary<string, int> porPais = new Dictionary<string, int>();
        int conTam = 0, conSimb = 0, conPrincipal = 0;

        using (StreamWriter sw = new StreamWriter(salida, false, new UTF8Encoding(false))) {
            foreach (KeyValuePair<string, Sitio> kv in sitios) {
                Sitio s = kv.Value;

                string grupo;
                if (s.Energia && !s.Metal && !s.NoMetal) grupo = "energetico";
                else if (s.Metal && s.NoMetal)            grupo = "mixto";
                else if (s.Metal)                         grupo = "metalico";
                else if (s.NoMetal)                       grupo = "no_metalico";
                else                                      grupo = "";

                // precision a partir de los decimales de la latitud, igual que el script 01
                int prec;
                switch (s.Decimales) {
                    case 0: prec = 111000; break;
                    case 1: prec = 11100; break;
                    case 2: prec = 1110; break;
                    case 3: prec = 111; break;
                    case 4: prec = 11; break;
                    default: prec = 1; break;
                }

                StringBuilder b = new StringBuilder(380);
                b.Append("{\"type\":\"Feature\",\"geometry\":{\"type\":\"Point\",\"coordinates\":[");
                b.Append(s.Lon.ToString("0.#####", CultureInfo.InvariantCulture)).Append(',');
                b.Append(s.Lat.ToString("0.#####", CultureInfo.InvariantCulture));
                b.Append("]},\"properties\":{\"id\":\"").Append(s.Id);
                b.Append("\",\"fuente\":\"mrds\",\"nombre\":\"").Append(Esc(s.Nombre));
                b.Append("\",\"pais\":\"").Append(Esc(s.Pais));
                if (s.Continente.Length > 0) b.Append("\",\"continente\":\"").Append(s.Continente);
                b.Append("\",\"estado\":\"").Append(s.Estado).Append('"');
                if (s.EstadoOrig != null && s.EstadoOrig.Length > 0) {
                    b.Append(",\"estado_orig\":\"").Append(Esc(s.EstadoOrig)).Append('"');
                }

                if (s.Simbolos.Count > 0) {
                    conSimb++;
                    b.Append(",\"commodities\":[");
                    for (int i = 0; i < s.Simbolos.Count; i++) {
                        if (i > 0) b.Append(',');
                        b.Append('"').Append(s.Simbolos[i]).Append('"');
                    }
                    b.Append(']');
                }
                if (s.Principal.Length > 0) {
                    conPrincipal++;
                    b.Append(",\"com_principal\":\"").Append(s.Principal).Append('"');
                }
                if (grupo.Length > 0) b.Append(",\"grupo\":\"").Append(grupo).Append('"');
                if (s.Textos.Count > 0)
                    b.Append(",\"recurso_orig\":\"").Append(Esc(string.Join(", ", s.Textos.ToArray()))).Append('"');
                if (s.TamDep.Length > 0) {
                    conTam++;
                    b.Append(",\"tamano_dep\":\"").Append(s.TamDep).Append('"');
                }
                if (s.TamProd.Length > 0)
                    b.Append(",\"tamano_prod\":\"").Append(s.TamProd).Append('"');
                b.Append(",\"precision_m\":").Append(prec).Append("}}");

                sw.WriteLine(b.ToString());
                escritos++;

                string k = s.Continente.Length > 0 ? s.Continente : "(sin continente)";
                if (!porCont.ContainsKey(k)) porCont[k] = 0;
                porCont[k]++;
                if (!porPais.ContainsKey(s.Pais)) porPais[s.Pais] = 0;
                porPais[s.Pais]++;
            }
        }

        // ---- 7. informe
        using (StreamWriter sw = new StreamWriter(salidaDesc, false, new UTF8Encoding(false))) {
            sw.WriteLine("pais,continente,puntos");
            foreach (KeyValuePair<string, int> kv in porPais) {
                string cc = "";
                sw.WriteLine(kv.Key.Replace(",", " ") + "," + cc + "," + kv.Value);
            }
        }

        List<string> res = new List<string>();
        res.Add("pares_dup\t" + pares);
        res.Add("filas_mrds\t" + leidos);
        res.Add("sin_coordenada\t" + sinCoord);
        res.Add("pais_excluido_o_vacio\t" + fueraPais);
        res.Add("colapsados_por_duplicado\t" + colapsados);
        res.Add("escritos\t" + escritos);
        res.Add("con_simbolo\t" + conSimb);
        res.Add("con_com_principal\t" + conPrincipal);
        res.Add("con_tamano_deposito\t" + conTam);
        res.Add("---");
        foreach (KeyValuePair<string, int> kv in porCont) res.Add(kv.Key + "\t" + kv.Value);
        return string.Join("\n", res.ToArray());
    }
}
}
