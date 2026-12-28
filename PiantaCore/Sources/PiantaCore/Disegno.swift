import Foundation

/// Pianta quotata di un piano: stesse sigle e stesse quote nell'app, nel PDF e nel DXF.
public struct Disegno: Sendable {
    public struct Elemento: Sendable, Identifiable {
        public var id: UUID { superficie.id }
        public let sigla: String
        public let stanza: String
        public let superficie: Superficie
        /// Estremi della base e punto medio, nel piano XZ.
        public let a, b, medio: Punto
        /// Versore XZ verso l'interno della stanza: le quote stanno da quel lato.
        public let interno: Punto
        /// Inclinazione del testo con Z verso il basso, sempre leggibile.
        public let angolo: Double
        public var quota: String { Disegno.conOrigine(superficie.larghezza, aMano: superficie.aMano?.larghezza, scansione: superficie.scansione?.larghezza) }
        public var quotaAltezza: String { Disegno.conOrigine(superficie.altezza, aMano: superficie.aMano?.altezza, scansione: superficie.scansione?.altezza) }
    }

    public let elementi: [Elemento]

    public init(_ piano: Piano) {
        var conta: [TipoSuperficie: Int] = [:], r: [Elemento] = []
        for st in piano.stanze {
            let pavimenti = st.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno)
            let punti = pavimenti.first ?? st.superfici.map(\.trasformata.origine)
            let n = Double(max(punti.count, 1))
            let centro = Punto(punti.reduce(0) { $0 + $1.x } / n, 0, punti.reduce(0) { $0 + $1.z } / n)
            for s in st.superfici {
                let lettera: String
                switch s.tipo { case .muro: lettera = "M"; case .porta: lettera = "P"; case .finestra: lettera = "F"; case .apertura: lettera = "A"; case .pavimento: continue }
                conta[s.tipo, default: 0] += 1
                let (a, b) = Geometria.base(s), dx = b.x - a.x, dz = b.z - a.z, l = max(hypot(dx, dz), 1e-9)
                let m = Punto((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
                var v = Punto(-dz / l, 0, dx / l)
                let dentro = { (k: Double) in pavimenti.contains { Geometria.contiene($0, Punto(m.x + v.x * k, 0, m.z + v.z * k)) } }
                // Nelle stanze a L il centro può stare dal lato sbagliato: decide il pavimento, se distingue i due lati.
                let avanti = dentro(0.15), dietro = dentro(-0.15)
                if avanti != dietro ? dietro : (centro.x - m.x) * v.x + (centro.z - m.z) * v.z < 0 { v = Punto(-v.x, 0, -v.z) }
                var g = atan2(dz, dx)
                if g > .pi / 2 + 1e-9 { g -= .pi } else if g <= -.pi / 2 + 1e-9 { g += .pi }
                r.append(Elemento(sigla: "\(lettera)\(conta[s.tipo]!)", stanza: st.nome, superficie: s, a: a, b: b, medio: m, interno: v, angolo: g))
            }
        }
        elementi = r
    }

    /// "4,00": due decimali con la virgola, indipendente dalla lingua del dispositivo.
    public static func metri(_ v: Double) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",") }

    /// Per le misure a mano: conserva i millimetri, se ci sono.
    public static func metriEsatti(_ v: Double) -> String {
        let t = String(format: "%.3f", v).replacingOccurrences(of: ".", with: ",")
        return t.hasSuffix("0") ? String(t.dropLast()) : t
    }

    public static let legenda = "* valore inserito a mano, ? non misurato, ricavato dalla pianta o di origine non nota, gli altri vengono dalla scansione LiDAR"
    static func conOrigine(_ v: Double, aMano: Double?, scansione: Double?) -> String {
        if let aMano { return metriEsatti(aMano) + "*" }
        return metri(v) + (scansione == nil ? "?" : "")
    }

    /// Legge metri scritti con virgola o punto. Rifiuta ciò che non è un numero o supera 50 m: di solito sono centimetri.
    public static func leggiMetri(_ t: String) -> Double? {
        let s = t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }), let v = Double(s), v > 0, v <= 50 else { return nil }
        return v
    }

    /// Differenze fra scansione e misure a mano: è l'errore del rilievo, non una stima.
    public static func confronto(_ superfici: [Superficie]) -> (misure: Int, medio: Double, massimo: Double)? {
        let d = superfici.flatMap { s in
            [(s.scansione?.larghezza, s.aMano?.larghezza), (s.scansione?.altezza, s.aMano?.altezza)]
                .compactMap { a, b in a.flatMap { a in b.map { abs(a - $0) } } }
        }
        guard let m = d.max() else { return nil }
        return (d.count, d.reduce(0, +) / Double(d.count), m)
    }
}
