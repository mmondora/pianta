import Foundation

/// Scala fra due piani. I due capi si segnano in momenti diversi, ognuno dal suo piano: nessuno deve salire guardando il telefono.
public struct Scala: Codable, Sendable, Equatable, Identifiable {
    /// Bordo di un gradino visto da un piano: il primo per la partenza, l'ultimo per l'arrivo.
    public struct Capo: Codable, Sendable, Equatable {
        public var a, b: Punto
        /// Versore orizzontale dal piano verso la scala.
        public var verso: Punto
        /// Punti in cui la scala gira, dal più vicino a questo capo.
        public var giri: [Punto]
        /// Stanza usata per orientarsi: se si sposta, il capo la segue.
        public var stanzaID: UUID
        public init(a: Punto, b: Punto, verso: Punto, giri: [Punto] = [], stanzaID: UUID) { self.a = a; self.b = b; self.verso = verso; self.giri = giri; self.stanzaID = stanzaID }

        /// `da`: dove si trova chi segna, cioè sul piano, davanti alla scala.
        public init?(bordo a: Punto, _ b: Punto, giri: [Punto] = [], da: Punto, stanzaID: UUID) {
            let l = hypot(b.x - a.x, b.z - a.z)
            guard Scala.larghezze.contains(l) else { return nil }
            var v = Punto(-(b.z - a.z) / l, 0, (b.x - a.x) / l)
            let m = Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
            if (m.x - da.x) * v.x + (m.z - da.z) * v.z < 0 { v = Punto(-v.x, 0, -v.z) }
            self.init(a: a, b: b, verso: v, giri: giri, stanzaID: stanzaID)
        }
        public var larghezza: Double { hypot(b.x - a.x, b.z - a.z) }
        public var medio: Punto { Punto((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2) }
        /// Un punto sul piano, davanti al gradino.
        var davanti: Punto { Punto(medio.x - verso.x * 0.4, medio.y, medio.z - verso.z * 0.4) }
        mutating func muovi(_ t: Trasformata) { a = t.applica(a); b = t.applica(b); giri = giri.map(t.applica); verso = t.ruota(verso) }
    }
    public static let larghezze = 0.4...5.0, gradiniPossibili = 1...60, alzatePossibili = 0.05...0.40

    public var id: UUID
    public var creata: Date
    /// Piani collegati, dal più basso al più alto.
    public var bassoID, altoID: UUID
    public var partenza, arrivo: Capo?
    /// Alzate, contate dall'utente: compresa l'ultima, che porta al piano.
    public var gradini: Int?
    /// Altezza di un gradino in metri, misurata a mano.
    public var alzata: Double?

    public init(id: UUID = UUID(), creata: Date, bassoID: UUID, altoID: UUID) { self.id = id; self.creata = creata; self.bassoID = bassoID; self.altoID = altoID }

    /// Altezza da pavimento a pavimento, solaio compreso: la scansione delle stanze non la vede.
    public var dislivello: Double? { gradini.flatMap { n in alzata.map { Double(n) * $0 } } }

    /// Linea di salita in pianta, dalla partenza all'arrivo. Nil se manca un capo.
    public var percorso: [Punto]? {
        guard let p = partenza, let q = arrivo else { return nil }
        return [p.medio] + p.giri + q.giri.reversed() + [q.medio]
    }
    static func lunghezza(_ p: [Punto]) -> Double { zip(p, p.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.z - $1.0.z) } }

    /// Un gradino comodo è profondo 25-32 cm. Molto fuori, di solito i piani non sono sovrapposti bene o manca un giro.
    public var pedataInsolita: Double? {
        guard let g = gradini, g > 1, let p = percorso else { return nil }
        let v = Self.lunghezza(p) / Double(g - 1)
        if (0.18...0.45).contains(v) { return nil }
        // Senza i pianerottoli, che non sono gradini: metà larghezza prima e dopo, e il tratto fra due giri vicini.
        guard let w = [partenza?.larghezza, arrivo?.larghezza].compactMap({ $0 }).min(), p.count > 2 else { return v }
        var piani = 1, piatto = w
        for (a, b) in zip(p.dropFirst(), p.dropFirst(2).dropLast()) { let l = hypot(b.x - a.x, b.z - a.z); if l <= 2 * w { piatto += l } else { piani += 1; piatto += w } }
        guard g - 1 - piani > 0 else { return v }
        return (0.18...0.45).contains((Self.lunghezza(p) - piatto) / Double(g - 1 - piani)) ? nil : v
    }

    /// Come si disegna su un piano: bordi e gradini, linea di salita (la freccia va sempre verso l'alto), scritta.
    public struct Segno: Sendable, Equatable {
        public let linee: [[Punto]]
        public let freccia: [Punto]
        public let scritta: String
        /// Falso se si conosce un solo capo: lunghezza e forma non sono note.
        public let completa: Bool
        public var punti: [Punto] { linee.flatMap { $0 } + freccia }
        /// Le due alette della punta.
        public var punta: [Punto] {
            guard let f = freccia.last, let d = freccia.dropLast().last else { return [] }
            let l = max(hypot(f.x - d.x, f.z - d.z), 1e-9), x = (f.x - d.x) / l * 0.2, z = (f.z - d.z) / l * 0.2
            return [Punto(f.x - x - z * 0.6, f.y, f.z - z + x * 0.6), f, Punto(f.x - x + z * 0.6, f.y, f.z - z - x * 0.6)]
        }
    }

    public func segno(su piano: UUID, altro nome: String) -> Segno? {
        let basso = piano == bassoID
        guard basso || piano == altoID else { return nil }
        let scritta = (basso ? "sale: " : "scende: ") + nome + (gradini.map { ", \($0) gradini" } ?? "")
        if let p = percorso, Self.lunghezza(p) > 0.2, let w = [partenza?.larghezza, arrivo?.larghezza].compactMap({ $0 }).min() {
            return Segno(linee: Self.fascia(p, w, gradini.map { max($0 - 1, 1) }), freccia: p, scritta: scritta, completa: true)
        }
        guard let c = basso ? partenza : arrivo else { return nil }
        let l = 1.2, fine = Punto(c.medio.x + c.verso.x * l, c.medio.y, c.medio.z + c.verso.z * l), p = basso ? [c.medio, fine] : [fine, c.medio]
        return Segno(linee: Self.fascia(p, c.larghezza, 4), freccia: p, scritta: scritta, completa: false)
    }

    private static func fascia(_ p: [Punto], _ w: Double, _ gradini: Int?) -> [[Punto]] {
        let tutta = lunghezza(p), n = min(gradini ?? max(2, Int((tutta / 0.28).rounded())), 60)
        var r: [[Punto]] = [], fatta = 0.0
        for (i, (a, b)) in zip(p, p.dropFirst()).enumerated() {
            let l = hypot(b.x - a.x, b.z - a.z)
            guard l > 0.05 else { fatta += l; continue }
            let x = (b.x - a.x) / l, z = (b.z - a.z) / l, m = w / 2
            func q(_ t: Double, _ lato: Double) -> Punto { Punto(a.x + x * t - z * lato, a.y, a.z + z * t + x * lato) }
            r += [[q(0, m), q(l, m)], [q(0, -m), q(l, -m)]]
            for k in 0...n {
                let t = Double(k) * tutta / Double(n) - fatta
                // Dove la scala gira i gradini non si conoscono: il quadrato resta vuoto.
                let da = i == 0 ? -1e-6 : m, fino = i == p.count - 2 ? l + 1e-6 : l - m
                if t >= da, t <= fino { r.append([q(t, m), q(t, -m)]) }
            }
            fatta += l
        }
        return r
    }
}

extension Proprieta {
    public func segniScale(su piano: UUID) -> [Scala.Segno] {
        let nomi = Dictionary(edifici.flatMap(\.piani).map { ($0.id, $0.nome) }, uniquingKeysWith: { a, _ in a })
        return (scale ?? []).compactMap { $0.segno(su: piano, altro: nomi[$0.bassoID == piano ? $0.altoID : $0.bassoID] ?? "altro piano") }
    }

    /// Di quanto dovrebbero salire il piano alto e quelli sopra perché il dislivello sia quello misurato sulla scala.
    public func correzione(_ s: Scala) -> Double? {
        let piani = edifici.flatMap(\.piani)
        guard let d = s.dislivello, let b = piani.first(where: { $0.id == s.bassoID }), let a = piani.first(where: { $0.id == s.altoID }), !a.stanze.isEmpty, !b.stanze.isEmpty else { return nil }
        // Conta il pavimento da cui si è segnato il capo: può essere un terrazzo con un gradino, diverso dalla quota del piano.
        func livello(_ f: Piano, _ c: Scala.Capo?) -> Double { (f.stanze.first { $0.id == c?.stanzaID } ?? f.riferimentoQuota).flatMap(f.pavimento) ?? f.quota }
        return d - (livello(a, s.arrivo) - livello(b, s.partenza))
    }

    /// Solo in altezza: le stanze restano dov'erano in pianta, e ciò che era provvisorio resta provvisorio.
    public mutating func applicaDislivello(_ s: Scala) {
        guard let d = correzione(s), let e = edifici.first(where: { $0.piani.contains { $0.id == s.altoID } }), let da = e.piani.first(where: { $0.id == s.altoID })?.indice else { return }
        for f in e.piani where f.indice >= da { muoviPiano(f, Trasformata(y: d), come: nil) }
    }
}
