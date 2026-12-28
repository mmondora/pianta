import Foundation

/// Pianta di un piano in DXF ASCII R12, in millimetri. X resta X; Y del disegno è -Z, così la pianta non è specchiata.
public enum DXF {
    static let livelli = [("PAVIMENTI", 8), ("MURI", 7), ("MURI_PERIMETRALI", 7), ("MURI_PORTANTI", 1), ("PORTE", 30), ("FINESTRE", 5), ("APERTURE", 9), ("OGGETTI", 8), ("SCALE", 6), ("QUOTE", 3), ("NOMI", 2), ("NORD", 1)]

    public static func scrivi(_ piano: Piano, scale: [Scala.Segno] = []) -> String {
        var t = ""
        func c(_ codice: Int, _ v: String) { t += "\(codice)\r\n\(v)\r\n" }
        func n(_ codice: Int, _ v: Double) { c(codice, String(format: "%.3f", v)) }
        func punto(_ base: Int, _ p: Punto) { n(base, p.x * 1000); n(base + 10, -p.z * 1000); n(base + 20, 0) }
        func linea(_ a: Punto, _ b: Punto, _ l: String) { c(0, "LINE"); c(8, l); punto(10, a); punto(11, b) }
        func chiusa(_ p: [Punto], _ l: String) { for i in p.indices { linea(p[i], p[(i + 1) % p.count], l) } }
        func testo(_ s: String, _ p: Punto, _ mm: Double, _ gradi: Double, _ l: String) {
            c(0, "TEXT"); c(8, l); punto(10, p); n(40, mm); c(1, pulito(s)); n(50, gradi); c(72, "1"); punto(11, p); c(73, "2")
        }

        c(999, "Pianta: unita in millimetri, senza valore catastale")
        c(999, pulito(Disegno.legenda))
        // Le coordinate restano quelle del rilievo: del nord c'è la freccia.
        if let o = piano.orientamento { c(999, pulito("Nord: " + o.descrizione)) }
        c(0, "SECTION"); c(2, "HEADER"); c(9, "$ACADVER"); c(1, "AC1009"); c(0, "ENDSEC")
        c(0, "SECTION"); c(2, "TABLES")
        c(0, "TABLE"); c(2, "LTYPE"); c(70, "1")
        c(0, "LTYPE"); c(2, "CONTINUOUS"); c(70, "0"); c(3, "Solid line"); c(72, "65"); c(73, "0"); n(40, 0)
        c(0, "ENDTAB")
        c(0, "TABLE"); c(2, "LAYER"); c(70, "\(livelli.count)")
        for (nome, colore) in livelli { c(0, "LAYER"); c(2, nome); c(70, "0"); c(62, "\(colore)"); c(6, "CONTINUOUS") }
        c(0, "ENDTAB"); c(0, "ENDSEC")
        c(0, "SECTION"); c(2, "ENTITIES")
        for st in piano.stanze {
            let pavimenti = st.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno)
            for p in pavimenti { chiusa(p, "PAVIMENTI") }
            for o in st.oggetti {
                let x = o.dimensioni.x / 2, z = o.dimensioni.z / 2
                chiusa([Punto(-x, 0, -z), Punto(x, 0, -z), Punto(x, 0, z), Punto(-x, 0, z)].map(o.trasformata.applica), "OGGETTI")
            }
            if let p = pavimenti.first {
                testo(st.nome, Geometria.puntoInterno(p), 200, 0, "NOMI")
            }
        }
        for e in Disegno(piano).elementi {
            let livello = switch e.superficie.tipo { case .porta: "PORTE"; case .finestra: "FINESTRE"; case .apertura: "APERTURE"; default: e.superficie.ruolo == .portante ? "MURI_PORTANTI" : e.superficie.ruolo == .perimetrale ? "MURI_PERIMETRALI" : "MURI" }
            linea(e.a, e.b, livello)
            // Le quote di porte e finestre stanno più all'interno, per non coprire quella del muro.
            let d = e.superficie.tipo == .muro ? 0.18 : 0.40
            testo("\(e.sigla) \(e.quota)", Punto(e.medio.x + e.interno.x * d, 0, e.medio.z + e.interno.z * d), 100, -e.angolo * 180 / .pi, "QUOTE")
        }
        for s in scale {
            for l in s.linee { for (a, b) in zip(l, l.dropFirst()) { linea(a, b, "SCALE") } }
            for l in [s.freccia, s.punta] { for (a, b) in zip(l, l.dropFirst()) { linea(a, b, "SCALE") } }
            if let p = s.freccia.first { testo(s.scritta, p, 120, 0, "NOMI") }
        }
        if let o = piano.orientamento, let l = Allineamento.limiti(piano.stanze) {
            // Accanto all'angolo in alto a destra, lunga un metro.
            let v = o.verso, m = Punto(l.x1 + 1.5, 0, l.z0 + 0.5), a = { (avanti: Double, lato: Double) in Punto(m.x + v.x * avanti - v.z * lato, 0, m.z + v.z * avanti + v.x * lato) }
            linea(a(-0.5, 0), a(0.5, 0), "NORD"); linea(a(0.2, 0.15), a(0.5, 0), "NORD"); linea(a(0.2, -0.15), a(0.5, 0), "NORD")
            testo("N", a(0.75, 0), 250, 0, "NORD")
        }
        c(0, "ENDSEC"); c(0, "EOF")
        return t
    }

    /// Una sola riga ASCII: R12 non prevede UTF-8, gli altri caratteri diventano \U+XXXX.
    static func pulito(_ s: String) -> String {
        s.utf16.map { u in
            u < 32 || u == 127 ? " " : u < 127 ? String(UnicodeScalar(UInt8(u))) : "\\U+" + String(format: "%04X", Int(u))
        }.joined()
    }
}
