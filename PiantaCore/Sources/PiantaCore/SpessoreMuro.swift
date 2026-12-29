import Foundation

/// Ciò che l'utente sa dello spessore di un muro su un piano (regole M1-M8 in SEMANTIC_MODEL.md).
/// È distinto dalla distanza fra le facce in pianta, che dipende da come sono state accostate le stanze.
public struct SpessoreMuro: Codable, Sendable, Equatable, Identifiable {
    public enum Origine: String, Codable, Sendable, CaseIterable { case misurato, stimato }
    /// Isolante, controparete o altro strato su un lato del nucleo.
    public struct Rivestimento: Codable, Sendable, Equatable {
        /// Stanza rispetto a cui è scritto `verso`: se gira o si sposta, il lato resta giusto.
        public var stanzaID: UUID
        /// Dal nucleo del muro verso il lato rivestito, nelle coordinate della ripresa di quella stanza. Vale anche per un lato che la scansione non vede.
        public var verso: Punto
        /// Nil se non è noto.
        public var spessore: Double?
        public init(stanzaID: UUID, verso: Punto, spessore: Double?) { self.stanzaID = stanzaID; self.verso = verso; self.spessore = spessore }
    }
    public var id: UUID
    /// Facce che formavano il muro quando è stato indicato.
    public var facce: [UUID]
    public var origine: Origine
    /// Spessore totale, rivestimenti compresi. Uguali se misurato; in una stima può mancarne uno o tutti e due.
    public var minimo, massimo: Double?
    public var rivestimento: Rivestimento?
    public var indicato: Date

    public init(id: UUID = UUID(), facce: [UUID] = [], origine: Origine, minimo: Double?, massimo: Double?, rivestimento: Rivestimento? = nil, indicato: Date) {
        self.id = id; self.facce = facce; self.origine = origine; self.minimo = minimo; self.massimo = massimo; self.rivestimento = rivestimento; self.indicato = indicato
    }
    public static func misurato(_ v: Double, rivestimento: Rivestimento? = nil, indicato: Date) -> SpessoreMuro { SpessoreMuro(origine: .misurato, minimo: v, massimo: v, rivestimento: rivestimento, indicato: indicato) }

    public static let possibili = 0.03...2.0, tolleranza = 0.02
    public var misura: Double? { origine == .misurato ? minimo : nil }
    public var valido: Bool {
        let v = [minimo, massimo].compactMap { $0 }
        guard v.allSatisfy(Self.possibili.contains), (minimo ?? 0) <= (massimo ?? .infinity), origine == .stimato || (minimo != nil && minimo == massimo) else { return false }
        if let r = rivestimento?.spessore, !(r > 0 && r < (massimo ?? Self.possibili.upperBound)) { return false }
        return !v.isEmpty || rivestimento != nil
    }
    public func ammette(_ v: Double) -> Bool { v >= (minimo ?? 0) - Self.tolleranza && v <= (massimo ?? .infinity) + Self.tolleranza }

    static func cm(_ v: Double) -> String { let t = String(format: "%.1f", v * 100).replacingOccurrences(of: ".", with: ","); return (t.hasSuffix(",0") ? String(t.dropLast(2)) : t) + " cm" }
    public var descrizione: String {
        let s = switch (origine, minimo, massimo) {
        case (.misurato, let v?, _): "misurato \(Self.cm(v))"
        case (_, let a?, let b?): a == b ? "stimato \(Self.cm(a))" : "stimato da \(Self.cm(a)) a \(Self.cm(b))"
        case (_, let a?, nil): "stimato almeno \(Self.cm(a))"
        case (_, nil, let b?): "stimato al massimo \(Self.cm(b))"
        default: "spessore non noto"
        }
        return s + (rivestimento.map { ", rivestito" + ($0.spessore.map { " per \(Self.cm($0))" } ?? "") } ?? "")
    }
}

extension Piano {
    /// Il muro a cui appartiene un'indicazione: uno solo, quello con più facce in comune. Dividendo un muro, l'altra parte resta senza (G3).
    func muro(di s: SpessoreMuro) -> MuroMaestro? { muro(facce: s.facce) }
    func muro(facce f: [UUID]) -> MuroMaestro? {
        let sue = Set(f)
        return muriMaestri.map { ($0, sue.intersection($0.facce).count) }.filter { $0.1 > 0 }.max { ($0.1, $0.0.lunghezza, $0.0.id.uuidString) < ($1.1, $1.0.lunghezza, $1.0.id.uuidString) }?.0
    }
    /// L'indicazione dell'utente per questo muro, la più recente.
    public func indicato(per m: MuroMaestro) -> SpessoreMuro? {
        (spessori ?? []).filter { !Set($0.facce).isDisjoint(with: m.facce) && muro(di: $0)?.facce.contains(m.id) == true }.max { $0.indicato < $1.indicato }
    }
    /// Direzione in pianta del lato rivestito.
    public func versoRivestito(_ r: SpessoreMuro.Rivestimento) -> Punto? { stanze.first { $0.id == r.stanzaID }.map { ($0.collocazione ?? .identita).ruota(r.verso) } }
    /// Un rivestimento di questo muro dalla parte di `verso`, in pianta.
    public func rivestimento(di m: MuroMaestro, verso: Punto, spessore: Double?) -> SpessoreMuro.Rivestimento? {
        stanze.first { $0.superfici.contains { $0.id == m.id } }.map { .init(stanzaID: $0.id, verso: ($0.collocazione ?? .identita).inversa.ruota(verso), spessore: spessore) }
    }

    /// Che cosa si sa dello spessore, con la sua origine. Nil se non si sa nulla.
    public func descrizioneSpessore(_ m: MuroMaestro) -> String? { indicato(per: m)?.descrizione ?? m.spessore.map { "\(SpessoreMuro.cm(($0 * 100).rounded() / 100)) in pianta, da misurare" } }

    /// Le facce dei muri segnati riportate al nucleo (M5). Quelle con un rivestimento di spessore ignoto mancano, se dall'altro lato c'è una faccia utile.
    var facceNucleo: [Disegno.Elemento] {
        var tutte = facce.filter { $0.superficie.ruolo != nil }
        guard let s = spessori, s.contains(where: { $0.rivestimento != nil }) else { return tutte }
        for m in muriMaestri {
            guard let r = indicato(per: m)?.rivestimento, let v = versoRivestito(r) else { continue }
            let fila = Set(m.facce)
            func stessoLato(_ e: Disegno.Elemento) -> Bool { e.interno.x * v.x + e.interno.z * v.z > 0 }
            if let d = r.spessore {
                tutte = tutte.map { e in
                    guard fila.contains(e.id), stessoLato(e) else { return e }
                    func arretra(_ p: Punto) -> Punto { Punto(p.x - e.interno.x * d, p.y, p.z - e.interno.z * d) }
                    return Disegno.Elemento(sigla: e.sigla, stanza: e.stanza, superficie: e.superficie, a: arretra(e.a), b: arretra(e.b), medio: arretra(e.medio), interno: e.interno, angolo: e.angolo)
                }
            } else if tutte.contains(where: { fila.contains($0.id) && !stessoLato($0) }) { tutte.removeAll { fila.contains($0.id) && stessoLato($0) } }
        }
        return tutte
    }

    /// Ciò che non torna o manca nello spessore di un muro (M3, M7).
    func dubbio(_ m: MuroMaestro) -> String? {
        let pianta = separazione(m)?.attuale, distanza = pianta.flatMap { $0 >= 0.06 ? $0 : nil }
        func cm(_ v: Double) -> String { SpessoreMuro.cm((v * 100).rounded() / 100) }
        guard let s = indicato(per: m) else { return distanza.map { "spessore da misurare, in pianta \(cm($0))" } ?? (pianta == nil ? nil : "spessore da misurare") }
        if let d = pianta, !s.ammette(d), s.minimo != nil || s.massimo != nil { return "\(s.descrizione), in pianta \(cm(max(0, d)))" }
        return s.origine == .stimato ? "\(s.descrizione), da misurare" : nil
    }
}

extension Proprieta {
    /// Annota lo spessore di un muro. Solo se è misurato e si sceglie un lato, le stanze di quel lato si spostano (M6). Falso se non si può.
    public mutating func indica(_ s: SpessoreMuro, muro: UUID, piano id: UUID, spostando lato: Int? = nil) -> Bool {
        guard s.valido, let f = edifici.flatMap(\.piani).first(where: { $0.id == id }), let m = f.muriMaestri.first(where: { $0.facce.contains(muro) }) else { return false }
        if let lato { guard let v = s.misura, separa(muro, spessore: v, lato: lato, piano: id) else { return false } }
        var s = s; s.facce = m.facce
        let vecchi = Set((f.spessori ?? []).filter { f.muro(di: $0)?.facce.contains(m.id) == true }.map(\.id)).union([s.id])
        for e in edifici.indices { for k in edifici[e].piani.indices where edifici[e].piani[k].id == id {
            // Un'altra indicazione che toccava anche questo muro resta all'altro.
            let altre = (edifici[e].piani[k].spessori ?? []).filter { !vecchi.contains($0.id) }.compactMap { x -> SpessoreMuro? in var x = x; x.facce.removeAll(where: m.facce.contains); return x.facce.isEmpty ? nil : x }
            edifici[e].piani[k].spessori = altre + [s]
        } }
        return true
    }
}

extension SpessoreMuro {
    /// La stessa indicazione dopo che le stanze sono cambiate. Nil se non resta nessuna faccia del muro.
    func riportato(da prima: [Stanza], su dopo: [Stanza]) -> SpessoreMuro? {
        let mie = Set(facce), restano = dopo.filter { !mie.isDisjoint(with: $0.superfici.map(\.id)) }
        guard !restano.isEmpty else { return nil }
        guard let r = rivestimento, !dopo.contains(where: { $0.id == r.stanzaID }) else { return self }
        var s = self; s.rivestimento = nil
        guard let vecchia = prima.first(where: { $0.id == r.stanzaID }) else { return s }
        let v = (vecchia.collocazione ?? .identita).ruota(r.verso)
        for n in restano { if let x = prima.first(where: { $0.id == n.id || $0.id == n.divisaDa }) { s.rivestimento = .init(stanzaID: n.id, verso: (x.collocazione ?? .identita).inversa.ruota(v), spessore: r.spessore); break } }
        return s
    }
}
