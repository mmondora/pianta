import Foundation

/// Il tetto come piano sopra l'ultimo (R47). Si ricava ogni volta dai muri e non si salva: se cambiano le misure cambia anche lui.
public struct TettoInCasa: Sendable, Equatable {
    /// Lo stesso in ogni casa: serve a scegliere il tetto dove si sceglie un piano.
    public static let id = UUID(uuidString: "7E770000-0000-4000-8000-000000000047")!
    public static let nome = "Tetto"

    public struct Falda: Sendable, Equatable {
        /// "Falda sud", o "Falda 1" se il nord non è noto.
        public let nome: String
        /// Nelle coordinate del piano coperto, in giro.
        public let angoli: [Punto]
        /// Gradi.
        public let pendenza: Double
        /// Da che parte scende: gradi in senso orario dal nord.
        public let esposizione: Double?
        /// Superficie vera, lungo la pendenza, sporgenza compresa. m².
        public let area: Double
    }
    /// Il piano che copre.
    public let copre: UUID
    public let nomeCoperto: String
    public let falde: [Falda]
    public let sporgenza: Double
    /// Altezze dal pavimento del piano coperto, m.
    public let colmo, gronda: Double

    /// `q`: da un punto del disegno, con l'altezza da terra, a uno del piano.
    init(_ t: Tetto, copre f: Piano, nord: Double?, _ q: ([Double]) -> Punto) {
        copre = f.id; nomeCoperto = f.nome; sporgenza = t.sporgenza
        let z = t.facce.joined().map { $0[2] }; colmo = z.max()!; gronda = z.min()!
        let v = zip(t.facce, t.pendenze).map { faccia, gradi -> (p: [Punto], gradi: Double, verso: Double?, area: Double) in
            let p = faccia.map(q), alto = p.max { $0.y < $1.y }!.y, basso = p.min { $0.y < $1.y }!.y
            // Dal centro del lato alto a quello del lato basso.
            func medio(_ y: Double) -> Punto { let l = p.filter { abs($0.y - y) < 0.02 }; return Punto(l.map(\.x).reduce(0, +) / Double(l.count), y, l.map(\.z).reduce(0, +) / Double(l.count)) }
            let a = medio(alto), b = medio(basso), d = Punto(b.x - a.x, 0, b.z - a.z)
            let piana = abs(p.indices.reduce(0.0) { let m = p[$1], n = p[($1 + 1) % p.count]; return $0 + (m.x * n.z - n.x * m.z) / 2 })
            let verso = nord.map { g -> Double in let c = cos(g * .pi / 180), s = sin(g * .pi / 180), k = atan2(d.x * c - d.z * s, -(d.x * s + d.z * c)) * 180 / .pi; return k < 0 ? k + 360 : k }
            return (p, gradi, verso, piana / cos(gradi * .pi / 180))
        }
        falde = v.enumerated().map { i, k in
            let punti = ["nord", "nord-est", "est", "sud-est", "sud", "sud-ovest", "ovest", "nord-ovest"]
            return Falda(nome: "Falda " + (k.verso.map { punti[Int(($0 / 45).rounded()) % 8] } ?? "\(i + 1)"), angoli: k.p, pendenza: k.gradi, esposizione: k.verso, area: k.area)
        }
    }

    /// Lo stesso tetto senza niente che dica dov'è il nord.
    var senzaNord: Self { Self(copre: copre, nomeCoperto: nomeCoperto, falde: falde.enumerated().map { i, f in Falda(nome: "Falda \(i + 1)", angoli: f.angoli, pendenza: f.pendenza, esposizione: nil, area: f.area) }, sporgenza: sporgenza, colmo: colmo, gronda: gronda) }
    private init(copre: UUID, nomeCoperto: String, falde: [Falda], sporgenza: Double, colmo: Double, gronda: Double) {
        self.copre = copre; self.nomeCoperto = nomeCoperto; self.falde = falde; self.sporgenza = sporgenza; self.colmo = colmo; self.gronda = gronda
    }

    /// Vero se il punto sta sul tetto, e non sotto o in giardino. Nelle coordinate del piano coperto.
    func contiene(_ p: Punto) -> Bool {
        falde.contains { f in
            guard Geometria.contiene(f.angoli, p) else { return false }
            let a = f.angoli[0], b = f.angoli[1], c = f.angoli[2], u = Punto(b.x - a.x, b.y - a.y, b.z - a.z), w = Punto(c.x - a.x, c.y - a.y, c.z - a.z)
            let n = Punto(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x); guard abs(n.y) > 1e-6 else { return false }
            return abs(p.y - (a.y - (n.x * (p.x - a.x) + n.z * (p.z - a.z)) / n.y)) < 0.3
        }
    }

    /// Visto dall'alto, con lo stesso disegno degli altri piani: una "stanza" per falda, senza muri.
    public var pianta: Piano {
        Piano(id: Self.id, nome: Self.nome, indice: 0, quota: 0, stanze: falde.map { f in
            var s = Stanza(nome: f.nome, acquisita: .distantPast, superfici: [.pavimento(f.angoli.map { Punto($0.x, 0, $0.z) }, provenienza: .ipotizzato)]); s.oggetti = []; return s
        })
    }
}

extension Proprieta {
    /// Un oggetto appoggiato sul tetto: segue il piano coperto, ma non sta in una stanza.
    public func impiantoSulTetto(_ tipo: Impianto.Tipo, casa: Abbinamento? = nil, in p: Punto, piano: UUID, id: UUID = UUID(), adesso: Date) -> Impianto? {
        guard let f = edifici.flatMap(\.piani).first(where: { $0.id == piano }) else { return nil }
        let certe = f.stanze.filter(\.posata)
        var i = Impianto(id: id, tipo: tipo, creato: adesso, pianoID: piano, stanzaID: nil, riferimentoID: Allineamento.riferimento(certe.isEmpty ? f.stanze : certe)?.id, superficieID: nil, posizione: p)
        i.casa = casa; i.indicato = true; i.sulTetto = true; return i
    }
}
