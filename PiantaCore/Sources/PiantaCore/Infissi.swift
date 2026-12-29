import Foundation

/// Com'è fatta una finestra o una porta. La scansione ne vede forma e posto: il resto lo dichiara l'utente (R56).
public struct Infisso: Codable, Sendable, Equatable {
    public enum Genere: String, Codable, Sendable, CaseIterable {
        case finestra, portafinestra, porta, portone
        public var nome: String { switch self { case .finestra: "Finestra"; case .portafinestra: "Portafinestra"; case .porta: "Porta"; case .portone: "Portone o basculante" } }
        /// Un portone o una porta possono non avere vetri: allora conta se sono coibentati.
        public var haVetri: Bool { self != .portone }
        public var haPannello: Bool { self == .porta || self == .portone }
    }
    public enum Telaio: String, Codable, Sendable, CaseIterable {
        case legno, legnoAlluminio, alluminio, pvc, acciaio, altro
        public var nome: String { switch self { case .legno: "Legno"; case .legnoAlluminio: "Legno e alluminio"; case .alluminio: "Alluminio"; case .pvc: "PVC"; case .acciaio: "Acciaio"; case .altro: "Altro" } }
    }
    public enum Oscurante: String, Codable, Sendable, CaseIterable {
        case nessuno, tapparella, venezianaEsterna, venezianaInterna, persiane, scuri, tendaEsterna, altro
        public var nome: String {
            switch self { case .nessuno: "Nessuno"; case .tapparella: "Tapparella esterna"; case .venezianaEsterna: "Veneziana esterna"; case .venezianaInterna: "Veneziana interna"; case .persiane: "Persiane"; case .scuri: "Scuri"; case .tendaEsterna: "Tenda esterna"; case .altro: "Altro" }
        }
    }
    public var genere: Genere
    /// Ciò che l'utente non sa resta assente: non è la stessa cosa di «nessuno».
    public var telaio: Telaio?
    /// Quante lastre: 1 semplice, 2 doppio, 3 triplo. Zero se è cieca.
    public var vetri: Int?
    public var oscurante: Oscurante?
    public var coibentato: Bool?
    /// W/(m² K), dell'infisso intero, copiata dal documento del produttore. L'app non la stima.
    public var trasmittanza: Double?
    public var indicato: Date
    public init(_ genere: Genere, telaio: Telaio? = nil, vetri: Int? = nil, oscurante: Oscurante? = nil, coibentato: Bool? = nil, trasmittanza: Double? = nil, indicato: Date) {
        self.genere = genere; self.telaio = telaio; self.vetri = vetri; self.oscurante = oscurante; self.coibentato = coibentato; self.trasmittanza = trasmittanza; self.indicato = indicato
    }
    public static let possibili = 0.1...8.0
    var valido: Bool { (vetri.map((0...4).contains) ?? true) && (trasmittanza.map(Self.possibili.contains) ?? true) }
    public static func nome(vetri: Int) -> String { switch vetri { case 0: "Senza vetri"; case 1: "Vetro semplice"; case 2: "Doppio vetro"; case 3: "Triplo vetro"; default: "\(vetri) vetri" } }
    /// "Finestra, legno e alluminio, triplo vetro, veneziana esterna".
    public var descrizione: String {
        ([genere.nome] + [telaio?.nome, vetri.map(Self.nome(vetri:)), oscurante.map { $0 == .nessuno ? "Senza oscurante" : $0.nome }, coibentato.map { $0 ? "Coibentato" : "Non coibentato" }].compactMap { $0?.prefix(3) == "PVC" ? $0 : $0?.lowercased() }).joined(separator: ", ")
    }
}

extension Piano {
    /// Un'apertura nel muro: una sola anche se la vedono le stanze ai due lati.
    public struct Vano: Sendable, Identifiable {
        public var id: UUID { faccia.id }
        public let faccia: Disegno.Elemento
        public let facce: [UUID]
        /// Dà all'aperto, o verso qualcosa che non è rilevato.
        public let esterno: Bool
        public let infisso: Infisso?
        public var tipo: TipoSuperficie { faccia.superficie.tipo }
        /// Un punto di partenza, che l'utente corregge.
        public var genereProposto: Infisso.Genere { tipo == .finestra ? .finestra : tipo == .apertura ? .portone : .porta }
    }

    /// Porte e finestre del piano. Un passaggio senza porta conta solo verso l'esterno: può essere un portone ripreso aperto.
    public var vani: [Vano] {
        let pavimenti = pavimentiInterni
        var restano = Disegno(self).elementi.filter { [.porta, .finestra, .apertura].contains($0.superficie.tipo) }, r: [Vano] = []
        while let m = restano.first {
            let g = restano.filter { $0.id == m.id || Self.affiancate(m, $0) != nil }, presi = Set(g.map(\.id))
            restano.removeAll { presi.contains($0.id) }
            // Se una stanza vede una porta e l'altra solo il varco, è una porta.
            let f = g.first { $0.superficie.tipo != .apertura } ?? m, fuori = daFuori(m, pavimenti)
            guard f.superficie.tipo != .apertura || fuori else { continue }
            r.append(Vano(faccia: f, facce: g.map(\.id), esterno: fuori, infisso: g.compactMap(\.superficie.infisso).max { $0.indicato < $1.indicato }))
        }
        return r
    }

    var pavimentiInterni: [[Punto]] { stanze.filter { !$0.allAperto }.flatMap(\.superfici).filter { $0.tipo == .pavimento }.map(Geometria.contorno) }
    /// Dall'altra parte non c'è una stanza, in almeno due punti su tre.
    func daFuori(_ m: Disegno.Elemento, _ pavimenti: [[Punto]]) -> Bool {
        [0.2, 0.5, 0.8].count { t in
            let x = m.a.x + (m.b.x - m.a.x) * t, z = m.a.z + (m.b.z - m.a.z) * t
            return ![0.75, 1.25].contains { d in pavimenti.contains { Geometria.contiene($0, Punto(x - m.interno.x * d, 0, z - m.interno.z * d)) } }
        } >= 2
    }
}

extension Proprieta {
    /// Dice com'è fatto un infisso, visto da tutti e due i lati. Nil lo toglie. Non cambia misure. Falso se non si può.
    public mutating func indica(_ i: Infisso?, vano: UUID, piano id: UUID) -> Bool {
        guard i?.valido ?? true, let v = edifici.flatMap(\.piani).first(where: { $0.id == id })?.vani.first(where: { $0.facce.contains(vano) }) else { return false }
        for e in edifici.indices { for f in edifici[e].piani.indices where edifici[e].piani[f].id == id {
            for s in edifici[e].piani[f].stanze.indices { for k in edifici[e].piani[f].stanze[s].superfici.indices where v.facce.contains(edifici[e].piani[f].stanze[s].superfici[k].id) { edifici[e].piani[f].stanze[s].superfici[k].infisso = i } }
        } }
        return true
    }
    /// Le altre finestre, o le altre porte interne, ancora da descrivere. Una portafinestra, una porta verso l'esterno e un portone si dicono uno per uno: di solito sono diversi fra loro.
    public func vaniSimili(a vano: UUID, genere: Infisso.Genere, piano id: UUID, ovunque: Bool) -> [(piano: UUID, vano: Piano.Vano)] {
        let piani = edifici.flatMap(\.piani)
        guard let v = piani.first(where: { $0.id == id })?.vani.first(where: { $0.facce.contains(vano) }), genere == v.genereProposto, v.tipo == .finestra || (v.tipo == .porta && !v.esterno) else { return [] }
        return piani.filter { ovunque || $0.id == id }.flatMap { f in f.vani.filter { !$0.facce.contains(vano) && $0.tipo == v.tipo && $0.esterno == v.esterno && $0.infisso == nil }.map { (f.id, $0) } }
    }
    /// Passa la descrizione a quelle simili. La trasmittanza no: dipende anche dalla grandezza. Restituisce quante ne ha riempite.
    public mutating func estendiInfisso(da vano: UUID, piano id: UUID, ovunque: Bool) -> Int {
        guard var i = edifici.flatMap(\.piani).first(where: { $0.id == id })?.vani.first(where: { $0.facce.contains(vano) })?.infisso else { return 0 }
        let simili = vaniSimili(a: vano, genere: i.genere, piano: id, ovunque: ovunque); i.trasmittanza = nil
        return simili.count { indica(i, vano: $0.vano.id, piano: $0.piano) }
    }
}

/// Strati del tetto, da fuori a dentro (R57). Il tetto si ricava dai muri e non si salva: ciò che ne dice l'utente sì.
public struct StratiTetto: Codable, Sendable, Equatable {
    public var strati: [Strato]
    public var indicati: Date
    public init(strati: [Strato], indicati: Date) { self.strati = strati; self.indicati = indicati }
    var valido: Bool { Stratigrafia(strati: strati, indicata: indicati).valida }
    public var descrizione: String {
        let (v, completa) = Stratigrafia(strati: strati, indicata: indicati).somma
        return (strati.count == 1 ? "1 strato" : "\(strati.count) strati") + (v > 0 ? ", \(completa ? "" : "almeno ")\(SpessoreMuro.cm(v))" : "")
    }
}
