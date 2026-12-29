import Foundation

/// DXF ASCII R12, in millimetri. X resta X; Y del disegno è -Z, così la pianta non è specchiata.
/// Un piano da solo sta a quota zero; nel rilievo intero ogni piano sta alla sua quota e su livelli suoi (R53).
public enum DXF {
    static let livelli = [("PAVIMENTI", 8), ("MURI", 7), ("MURI_PERIMETRALI", 7), ("MURI_PORTANTI", 1), ("PORTE", 30), ("FINESTRE", 5), ("APERTURE", 9), ("OGGETTI", 8), ("SCALE", 6), ("QUOTE", 3), ("NOMI", 2), ("NORD", 1)]
    static let livelliTetto = [("TETTO_FALDE", 32), ("TETTO_CONTORNI", 30), ("TETTO_NOMI", 2), ("NORD", 1)]

    public struct Fogli: Sendable {
        public struct Pianta: Sendable { public let id: UUID, nome, testo: String }
        /// Tutto il rilievo, con i piani già allineati come nella Vista 3D.
        public let intero: String
        public let tetto: String?
        /// Dall'alto, nelle coordinate del rilievo.
        public let piani: [Pianta]
        /// Vero se nel rilievo i piani non sono ancora dove li mostra il file intero.
        public let daAllineare: Bool
    }

    /// Tutti i DXF di una proprietà, dalla copia condivisibile. Nil se non c'è nessuna stanza.
    public static func fogli(_ p: Proprieta, nord: Bool) -> Fogli? {
        let sola = Scambio.copiaCondivisibile(p, nord: nord), v = sola.edifici.flatMap { $0.piani.sorted { $0.indice > $1.indice } }.filter { !$0.stanze.isEmpty }
        guard !v.isEmpty else { return nil }
        let r = p.conPianiAllineati(confermando: false), casa = r?.proprieta ?? p, copia = Scambio.copiaCondivisibile(casa, nord: nord), mossi = r?.pose.contains(where: \.mosso) == true
        // Il tetto si ricava dal rilievo: senza le letture del nord i piani si allineerebbero in un altro modo. Nella copia resta solo ciò che è condiviso.
        let tetto = casa.tettoInCasa.map { t in (t, copia.edifici.flatMap(\.piani).first { $0.id == t.copre }?.orientamento) }.map { t, o in (o == nil ? t.senzaNord : t, o) }
        return Fogli(intero: scrivi(copia, tetto: tetto?.0, daAllineare: mossi), tetto: tetto.map { scrivi($0.0, orientamento: $0.1) },
                     piani: v.map { .init(id: $0.id, nome: $0.nome, testo: scrivi($0, scale: sola.segniScale(su: $0.id))) }, daAllineare: mossi)
    }

    /// La pianta di un piano.
    public static func scrivi(_ piano: Piano, scale: [Scala.Segno] = []) -> String {
        var f = Foglio(); f.disegna(piano, scale: scale)
        // Le coordinate restano quelle del rilievo: del nord c'è la freccia.
        return file(f, livelli, [Disegno.legenda] + (piano.orientamento.map { ["Nord: " + $0.descrizione] } ?? []))
    }

    /// Il tetto da solo, alla sua altezza vera.
    public static func scrivi(_ tetto: TettoInCasa, orientamento: Orientamento? = nil) -> String {
        var f = Foglio(); f.disegna(tetto)
        if let o = orientamento { let a = tetto.falde.flatMap(\.angoli); f.freccia(o, x: a.map(\.x).max() ?? 0, z: a.map(\.z).min() ?? 0) }
        return file(f, livelliTetto, [avviso(tetto)] + (orientamento.map { ["Nord: " + $0.descrizione] } ?? []))
    }

    /// Tutto il rilievo: i piani uno sull'altro nelle coordinate della casa, ognuno alla sua quota, e il tetto se è misurato.
    static func scrivi(_ p: Proprieta, tetto: TettoInCasa?, daAllineare: Bool = false) -> String {
        var f = Foglio(), tavola: [(String, Int)] = [], note = [Disegno.legenda]
        if daAllineare { note.append("I piani qui sono allineati, nel rilievo non ancora") }
        for (nome, piano) in piani(p) {
            f.prefisso = nome + "_"; f.quota = piano.quotaPavimento
            f.disegna(piano, scale: p.segniScale(su: piano.id))
            tavola += livelli.map { (f.prefisso + $0.0, $0.1) }
            note.append("\(nome): \(piano.nome), quota \(Disegno.metri(f.quota)) m" + (piano.orientamento.map { ", nord: " + $0.descrizione } ?? ""))
            let incerte = piano.stanze.filter { !$0.posata }.map(\.nome)
            if !incerte.isEmpty { note.append("\(nome): posizione da confermare per " + incerte.joined(separator: ", ")) }
        }
        if let tetto { f.prefisso = ""; f.quota = 0; f.disegna(tetto); tavola += livelliTetto; note.append(avviso(tetto)) } else { note.append("Il tetto non c'è: non è misurato") }
        return file(f, tavola.filter { f.usati.contains($0.0) }, note)
    }

    /// I piani con almeno una stanza, dal basso, con il nome dei loro livelli: il numero li tiene distinti anche se si chiamano uguale.
    static func piani(_ p: Proprieta) -> [(nome: String, piano: Piano)] {
        p.edifici.flatMap { $0.piani.filter { !$0.stanze.isEmpty }.sorted { $0.indice < $1.indice } }.enumerated().map { i, f in
            // R12 ammette 31 caratteri fra A-Z, 0-9, _ e -: il nome più lungo dopo questo ne occupa 17.
            let n = f.nome.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil).uppercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "_" }.joined()
            return (String("\(i + 1)_\(n)".prefix(14)), f)
        }
    }

    private static func avviso(_ t: TettoInCasa) -> String {
        "Tetto ricavato dai muri di \(t.nomeCoperto): colmo \(Disegno.metri(t.colmo)) m e gronda \(Disegno.metri(t.gronda)) m dal suo pavimento. Sporgenza \(Disegno.metri(t.sporgenza)) m indicativa, non misurata"
    }

    private static func file(_ f: Foglio, _ livelli: [(String, Int)], _ note: [String]) -> String {
        var t = ""
        func c(_ codice: Int, _ v: String) { t += "\(codice)\r\n\(v)\r\n" }
        c(999, "Pianta: unita in millimetri, senza valore catastale")
        for n in note { c(999, pulito(n)) }
        c(0, "SECTION"); c(2, "HEADER"); c(9, "$ACADVER"); c(1, "AC1009"); c(0, "ENDSEC")
        c(0, "SECTION"); c(2, "TABLES")
        c(0, "TABLE"); c(2, "LTYPE"); c(70, "1")
        c(0, "LTYPE"); c(2, "CONTINUOUS"); c(70, "0"); c(3, "Solid line"); c(72, "65"); c(73, "0"); c(40, "0.000")
        c(0, "ENDTAB")
        c(0, "TABLE"); c(2, "LAYER"); c(70, "\(livelli.count)")
        for (nome, colore) in livelli { c(0, "LAYER"); c(2, nome); c(70, "0"); c(62, "\(colore)"); c(6, "CONTINUOUS") }
        c(0, "ENDTAB"); c(0, "ENDSEC")
        c(0, "SECTION"); c(2, "ENTITIES")
        t += f.t
        c(0, "ENDSEC"); c(0, "EOF")
        return t
    }

    /// Le entità del disegno, tutte alla stessa quota tranne le falde.
    struct Foglio {
        var t = "", prefisso = "", quota = 0.0
        private(set) var usati: Set<String> = []

        private mutating func c(_ codice: Int, _ v: String) { t += "\(codice)\r\n\(v)\r\n" }
        private mutating func n(_ codice: Int, _ v: Double) { c(codice, String(format: "%.3f", v)) }
        private mutating func apri(_ tipo: String, _ l: String) { usati.insert(prefisso + l); c(0, tipo); c(8, prefisso + l) }
        private mutating func punto(_ base: Int, _ p: Punto, _ z: Double?) { n(base, p.x * 1000); n(base + 10, -p.z * 1000); n(base + 20, (z ?? quota) * 1000) }
        private mutating func linea(_ a: Punto, _ b: Punto, _ l: String) { apri("LINE", l); punto(10, a, nil); punto(11, b, nil) }
        private mutating func chiusa(_ p: [Punto], _ l: String) { for i in p.indices { linea(p[i], p[(i + 1) % p.count], l) } }
        private mutating func testo(_ s: String, _ p: Punto, _ mm: Double, _ gradi: Double, _ l: String, z: Double? = nil) {
            apri("TEXT", l); punto(10, p, z); n(40, mm); c(1, pulito(s)); n(50, gradi); c(72, "1"); punto(11, p, z); c(73, "2")
        }

        mutating func disegna(_ piano: Piano, scale: [Scala.Segno]) {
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
                let livello = switch e.superficie.tipo { case .porta: "PORTE"; case .finestra: "FINESTRE"; case .apertura: "APERTURE"; default: e.superficie.ruolo?.regge == true ? "MURI_PORTANTI" : e.superficie.ruolo == .perimetrale ? "MURI_PERIMETRALI" : "MURI" }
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
            if let o = piano.orientamento, let l = Allineamento.limiti(piano.stanze) { freccia(o, x: l.x1, z: l.z0) }
        }

        /// Accanto all'angolo in alto a destra, lunga un metro.
        mutating func freccia(_ o: Orientamento, x: Double, z: Double) {
            let v = o.verso, m = Punto(x + 1.5, 0, z + 0.5), a = { (avanti: Double, lato: Double) in Punto(m.x + v.x * avanti - v.z * lato, 0, m.z + v.z * avanti + v.x * lato) }
            linea(a(-0.5, 0), a(0.5, 0), "NORD"); linea(a(0.2, 0.15), a(0.5, 0), "NORD"); linea(a(0.2, -0.15), a(0.5, 0), "NORD")
            testo("N", a(0.75, 0), 250, 0, "NORD")
        }

        /// Ogni falda è una faccia, con il contorno a parte per i programmi che non mostrano le facce.
        mutating func disegna(_ tetto: TettoInCasa) {
            for f in tetto.falde where f.angoli.count > 2 {
                let a = f.angoli
                for i in 1..<(a.count - 1) where a.count != 4 || i == 1 {
                    apri("3DFACE", "TETTO_FALDE")
                    for (k, q) in [a[0], a[i], a[i + 1], a.count == 4 ? a[3] : a[i + 1]].enumerated() { punto(10 + k, q, q.y) }
                }
                for i in a.indices { let b = a[(i + 1) % a.count]; apri("LINE", "TETTO_CONTORNI"); punto(10, a[i], a[i].y); punto(11, b, b.y) }
                let k = Double(a.count), m = Punto(a.map(\.x).reduce(0, +) / k, a.map(\.y).reduce(0, +) / k, a.map(\.z).reduce(0, +) / k)
                testo(f.nome, m, 200, 0, "TETTO_NOMI", z: m.y)
                testo("\(decimi(f.pendenza)) gradi, \(decimi(f.area)) mq", Punto(m.x, 0, m.z + 0.35), 120, 0, "TETTO_NOMI", z: m.y)
            }
            let tutti = tetto.falde.flatMap(\.angoli)
            if let x = tutti.map(\.x).min(), let X = tutti.map(\.x).max(), let z = tutti.map(\.z).max() {
                testo("Sporgenza \(Disegno.metri(tetto.sporgenza)) m indicativa, non misurata", Punto((x + X) / 2, 0, z + 0.4), 120, 0, "TETTO_NOMI", z: tutti.map(\.y).min())
            }
        }
        private func decimi(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
    }

    /// Una sola riga ASCII: R12 non prevede UTF-8, gli altri caratteri diventano \U+XXXX.
    static func pulito(_ s: String) -> String {
        s.utf16.map { u in
            u < 32 || u == 127 ? " " : u < 127 ? String(UnicodeScalar(UInt8(u))) : "\\U+" + String(format: "%04X", Int(u))
        }.joined()
    }
}
