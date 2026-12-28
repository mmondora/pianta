import Foundation

/// Casa e bandierine su una mappa: KML e KMZ per Google Earth, GeoJSON per i programmi GIS.
/// Sono gli unici file che dicono dove si trova la casa: si scrivono solo su richiesta esplicita e contengono contorni, nomi, bandierine e confini, nient'altro.
public enum Cartografia {
    static let avvertenza = "Rilievo indicativo con telefono e GPS, non catastale"

    struct Area { let nome, piano: String; let indice: Int; let metriQuadri: Double; let bordo: [(lat: Double, lon: Double)] }

    /// Le stanze provvisorie restano fuori: metterle su una mappa le farebbe sembrare certe.
    static func aree(_ p: Proprieta, _ g: Georeferenza) -> [Area] {
        p.edifici.flatMap { $0.piani.sorted { $0.indice < $1.indice } }.flatMap { f in
            f.stanze.filter(\.posata).flatMap { s in
                s.superfici.filter { $0.tipo == .pavimento }.compactMap { q -> Area? in
                    var c = Geometria.contorno(q); guard c.count >= 3 else { return nil }
                    // Antiorario visto dall'alto, come chiede GeoJSON: con Z verso sud il segno si inverte.
                    let verso = c.indices.reduce(0.0) { let a = c[$1], b = c[($1 + 1) % c.count]; return $0 + a.x * b.z - b.x * a.z }
                    if verso > 0 { c.reverse() }
                    c.append(c[0])
                    return Area(nome: s.nome, piano: f.nome, indice: f.indice, metriQuadri: Geometria.area(Geometria.contorno(q)), bordo: c.map { let x = g.coordinate($0); return (x.latitudine, x.longitudine) })
                }
            }
        }
    }
    /// Chiuso e antiorario. Nil se i lati si incrociano o gli angoli sono meno di tre.
    private static func bordo(_ c: Confine) -> [(lat: Double, lon: Double)]? {
        guard c.chiuso else { return nil }
        var b = c.angoli.map { (lat: $0.latitudine, lon: $0.longitudine) }
        if b.indices.reduce(0.0, { let p = b[$1], q = b[($1 + 1) % b.count]; return $0 + (p.lon - b[0].lon) * (q.lat - b[0].lat) - (q.lon - b[0].lon) * (p.lat - b[0].lat) }) < 0 { b.reverse() }
        return b + [b[0]]
    }
    /// Le stanze che nei file non ci sono: il contorno non si inventa, ma va detto.
    public static func escluse(_ p: Proprieta) -> [String] {
        p.stanze.compactMap { s in !s.posata ? "\(s.nome) (provvisoria)" : s.superfici.contains { $0.tipo == .pavimento && Geometria.contorno($0).count >= 3 } ? nil : "\(s.nome) (senza pavimento)" }
    }
    /// Otto decimali: circa un millimetro. L'errore vero è quello del GPS ed è scritto nel file.
    private static func gradi(_ v: Double) -> String { String(format: "%.8f", locale: Locale(identifier: "en_US_POSIX"), v) }
    private static func arrotonda(_ v: Double, _ k: Double) -> Double { (v * k).rounded() / k }

    /// Nil se la casa non si può mettere su una mappa: servono bandierine abbastanza lontane fra loro.
    public static func geoJSON(_ p: Proprieta) throws -> Data? {
        guard let g = p.georeferenza else { return nil }
        func punto(_ lat: Double, _ lon: Double) -> [Double] { [arrotonda(lon, 1e8), arrotonda(lat, 1e8)] }
        var v: [[String: Any]] = aree(p, g).map { a in
            ["type": "Feature", "geometry": ["type": "Polygon", "coordinates": [a.bordo.map { punto($0.lat, $0.lon) }]],
             "properties": ["tipo": "stanza", "nome": a.nome, "piano": a.piano, "livello": a.indice, "area_m2": arrotonda(a.metriQuadri, 100), "errore_orientamento_gradi": arrotonda(g.erroreAngolo * 180 / .pi, 10), "avvertenza": avvertenza]]
        }
        v += (p.bandierine ?? []).map { b in
            ["type": "Feature", "geometry": ["type": "Point", "coordinates": punto(b.latitudine, b.longitudine)], "properties": ["tipo": "bandierina", "nome": b.nome, "errore_m": arrotonda(b.errore, 10)]]
        }
        v += (p.confini ?? []).compactMap { c in
            guard let b = bordo(c) else { return nil }
            return ["type": "Feature", "geometry": ["type": "Polygon", "coordinates": [b.map { punto($0.lat, $0.lon) }]],
                    "properties": ["tipo": c.tipo.rawValue, "nome": c.nome, "area_m2": arrotonda(c.area ?? 0, 1), "errore_m": arrotonda(c.angoli.map(\.errore).max() ?? 0, 10), "avvertenza": avvertenza]]
        }
        return try JSONSerialization.data(withJSONObject: ["type": "FeatureCollection", "features": v], options: [.sortedKeys, .prettyPrinted])
    }

    public static func kml(_ p: Proprieta) -> String? {
        guard let g = p.georeferenza else { return nil }
        let v = aree(p, g), errore = Int((g.erroreAngolo * 180 / .pi).rounded(.up))
        var t = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document><name>\(xml(p.nome))</name><description>\(xml(avvertenza)). Orientamento ± \(errore)°</description>\n"
        t += "<Style id=\"stanza\"><LineStyle><color>ff5b6e0b</color><width>2</width></LineStyle><PolyStyle><color>665b6e0b</color></PolyStyle></Style>\n"
        for f in p.edifici.flatMap({ $0.piani.sorted { $0.indice < $1.indice } }).map({ ($0.nome, $0.indice) }) {
            let sue = v.filter { $0.piano == f.0 && $0.indice == f.1 }; if sue.isEmpty { continue }
            t += "<Folder><name>\(xml(f.0))</name>\n"
            for a in sue {
                t += "<Placemark><name>\(xml(a.nome))</name><description>\(String(format: "%.1f", locale: Locale(identifier: "it_IT"), a.metriQuadri)) m²</description><styleUrl>#stanza</styleUrl><Polygon><outerBoundaryIs><LinearRing><coordinates>"
                t += a.bordo.map { "\(gradi($0.lon)),\(gradi($0.lat))" }.joined(separator: " ") + "</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>\n"
            }
            t += "</Folder>\n"
        }
        if let b = p.bandierine, !b.isEmpty {
            t += "<Folder><name>Bandierine</name>\n" + b.map { "<Placemark><name>\(xml($0.nome))</name><description>GPS ± \(Int($0.errore.rounded(.up))) m</description><Point><coordinates>\(gradi($0.longitudine)),\(gradi($0.latitudine))</coordinates></Point></Placemark>\n" }.joined() + "</Folder>\n"
        }
        let confini = (p.confini ?? []).compactMap { c in bordo(c).map { (c, $0) } }
        if !confini.isEmpty {
            t += "<Folder><name>Confini indicativi</name>\n" + confini.map { c, b in "<Placemark><name>\(xml(c.nome))</name><description>Circa \(Int((c.area ?? 0).rounded())) m², angoli indicati con la mappa o il GPS</description><styleUrl>#stanza</styleUrl><Polygon><outerBoundaryIs><LinearRing><coordinates>" + b.map { "\(gradi($0.lon)),\(gradi($0.lat))" }.joined(separator: " ") + "</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>\n" }.joined() + "</Folder>\n"
        }
        return t + "</Document></kml>\n"
    }

    /// Lo stesso KML in un file solo: un archivio ZIP con dentro soltanto "doc.kml".
    public static func kmz(_ p: Proprieta) -> Data? { kml(p).map { zip("doc.kml", Array($0.utf8)) } }

    /// ZIP con un solo file non compresso. La data è fissa, la prima che il formato ammette: stesso rilievo, stesso file.
    private static func zip(_ nome: String, _ dati: [UInt8]) -> Data {
        func b(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }
        let n = Array(nome.utf8)
        // Versione 2.0, nome UTF-8, metodo 0, ora 0, 1 gennaio 1980, CRC, due lunghezze, nome, nessun campo in più.
        let campi = b(20, 2) + b(0x0800, 2) + b(0, 2) + b(0, 2) + b(0x21, 2) + b(Int(crc32(dati)), 4) + b(dati.count, 4) + b(dati.count, 4) + b(n.count, 2) + b(0, 2)
        let locale = b(0x04034B50, 4) + campi + n + dati
        let centrale = b(0x02014B50, 4) + b(20, 2) + campi + b(0, 2 + 2 + 2) + b(0, 4) + b(0, 4) + n
        return Data(locale + centrale + b(0x06054B50, 4) + b(0, 2) + b(0, 2) + b(1, 2) + b(1, 2) + b(centrale.count, 4) + b(locale.count, 4) + b(0, 2))
    }
    static func crc32(_ dati: [UInt8]) -> UInt32 {
        ~dati.reduce(~0) { c, x in (0..<8).reduce(c ^ UInt32(x)) { v, _ in v & 1 == 1 ? v >> 1 ^ 0xEDB88320 : v >> 1 } }
    }

    /// I caratteri di controllo non sono ammessi in XML nemmeno come entità.
    static func xml(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 && $0.value != 0xFFFE && $0.value != 0xFFFF }))
            .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
