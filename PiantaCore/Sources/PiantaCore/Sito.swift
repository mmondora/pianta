import Foundation

/// Dove l'utente ha messo la casa su una mappa e com'è girata. Vale anche come nord indicato a mano per il suo piano (R25): se poi lo si cambia dalla schermata del nord, conta l'indicazione più recente per entrambi.
/// Come le bandierine è privato: non entra nelle copie condivise.
public struct Sito: Codable, Sendable, Equatable {
    public var latitudine, longitudine: Double
    /// Lo stesso punto nelle coordinate della proprietà. Segue la stanza, se si sposta.
    public var posizione: Punto
    public var stanzaID: UUID
    /// Direzione del nord in pianta, nelle coordinate della proprietà. Gira con la stanza.
    public var verso: Punto
    public var creato: Date
    /// Quanto è ingrandito il disegno sulla mappa per farlo combaciare con il tetto. Assente se è a misura vera. Le misure della casa non cambiano mai.
    public var scala: Double?
    public static let scale = 0.8...1.5
    /// Di quanto girare la pianta in senso orario perché il nord stia in alto.
    public var gradi: Double { Nord.normale(-atan2(verso.x, -verso.z) * 180 / .pi) }
    public init(latitudine: Double, longitudine: Double, posizione: Punto, stanzaID: UUID, gradi: Double, scala: Double = 1, creato: Date) {
        self.scala = abs(scala - 1) < 0.001 ? nil : min(Self.scale.upperBound, max(Self.scale.lowerBound, scala))
        let a = gradi * .pi / 180; verso = Punto(-sin(a), 0, -cos(a))
        self.latitudine = latitudine; self.longitudine = longitudine; self.posizione = posizione; self.stanzaID = stanzaID; self.creato = creato
    }
}

/// Contorno della proprietà o del giardino, un angolo alla volta. È un'indicazione dell'utente, mai un confine catastale.
public struct Confine: Codable, Sendable, Equatable, Identifiable {
    public enum Tipo: String, Codable, Sendable, CaseIterable {
        case proprieta, giardino
        public var nome: String { self == .proprieta ? "Proprietà" : "Giardino" }
    }
    public struct Angolo: Codable, Sendable, Equatable {
        public enum Fonte: String, Codable, Sendable { case mappa, gps }
        public var latitudine, longitudine: Double
        /// Raggio d'errore stimato, in metri.
        public var errore: Double
        public var fonte: Fonte
        public init(latitudine: Double, longitudine: Double, errore: Double, fonte: Fonte) { self.latitudine = latitudine; self.longitudine = longitudine; self.errore = errore; self.fonte = fonte }
    }
    public var id: UUID
    public var nome: String
    public var tipo: Tipo
    public var angoli: [Angolo]
    public var creato: Date
    public init(id: UUID = UUID(), nome: String, tipo: Tipo, angoli: [Angolo] = [], creato: Date) { self.id = id; self.nome = nome; self.tipo = tipo; self.angoli = angoli; self.creato = creato }

    /// Metri a est e a sud di `r`: gli stessi versi della pianta con il nord in alto.
    public func contorno(_ r: Reticolo) -> [Punto] { angoli.map { let q = r.metri($0.latitudine, $0.longitudine); return Punto(q.est, 0, -q.nord) } }
    private var suo: [Punto] { angoli.first.map { contorno(Reticolo(latitudine: $0.latitudine, longitudine: $0.longitudine)) } ?? [] }
    public var chiuso: Bool { let p = suo; return p.count >= 3 && !Geometria.siIncrocia(p) }
    /// Area indicativa in m². Nil finché il contorno non si chiude senza incroci.
    public var area: Double? { chiuso ? Geometria.area(suo) : nil }

    /// Gli angoli si danno camminando lungo il bordo. Se così i lati si incrociano, il nuovo va fra i due dove allunga meno il giro.
    public mutating func aggiungi(_ a: Angolo) {
        let prima = angoli
        angoli.append(a)
        guard angoli.count > 3, !chiuso else { return }
        let r = Reticolo(latitudine: a.latitudine, longitudine: a.longitudine), p = Confine(nome: "", tipo: tipo, angoli: prima, creato: creato).contorno(r)
        func l(_ a: Punto, _ b: Punto) -> Double { hypot(a.x - b.x, a.z - b.z) }
        let o = Punto(0, 0, 0)
        for i in p.indices.sorted(by: { a, b in func costo(_ i: Int) -> Double { let j = (i + 1) % p.count; return l(p[i], o) + l(o, p[j]) - l(p[i], p[j]) }; return costo(a) < costo(b) }) {
            var v = self; v.angoli = prima; v.angoli.insert(a, at: i + 1)
            if v.chiuso { angoli = v.angoli; return }
        }
    }
}

extension Georeferenza {
    /// La casa messa a mano sulla mappa.
    /// `bandierine`: quelle legate alla pianta, per dire quanto distano dal punto in cui le mette questa posizione.
    public init(_ s: Sito, gradi: Double, bandierine: [Bandierina] = []) {
        let nuda = Georeferenza(reticolo: Reticolo(latitudine: s.latitudine, longitudine: s.longitudine), centro: s.posizione, angolo: -gradi * .pi / 180, errore: .pi / 180, scarti: [:])
        let v = bandierine.compactMap { b in b.posizione.map { p in let q = nuda.coordinate(p), m = Reticolo(latitudine: b.latitudine, longitudine: b.longitudine).metri(q.latitudine, q.longitudine); return (b.id, hypot(m.est, m.nord)) } }
        self.init(reticolo: Reticolo(latitudine: s.latitudine, longitudine: s.longitudine), centro: s.posizione, angolo: -gradi * .pi / 180, errore: .pi / 180, scarti: Dictionary(v, uniquingKeysWith: { a, _ in a }))
    }
}

extension Proprieta {
    /// Il piano su cui si misura la posizione della casa: lo stesso che resta fermo in Allinea piani.
    public var pianoDelSito: Piano? {
        let tutti = edifici.flatMap(\.piani)
        if let s = sito, let f = tutti.first(where: { $0.stanze.contains { $0.id == s.stanzaID } }) { return f }
        return pianoDiRiferimento
    }

    /// Mette il centro del piano in questo punto della mappa. Quel giro è anche il nord del piano: da una mappa è più preciso che con la bussola in casa.
    /// Le letture della bussola restano: se non concordano, l'app lo dice (G5).
    public mutating func colloca(latitudine: Double, longitudine: Double, gradi: Double, scala: Double = 1, adesso: Date) -> Bool {
        guard let f = pianoDelSito, let c = Allineamento.centro(f.interne), let s = Allineamento.riferimento(f.stanze.contains(where: \.posata) ? f.stanze.filter(\.posata) : f.stanze) else { return false }
        sito = Sito(latitudine: latitudine, longitudine: longitudine, posizione: c, stanzaID: s.id, gradi: gradi, scala: scala, creato: adesso)
        return true
    }

    /// Bandierine che stanno troppo lontano da dove le mette la casa collocata a mano: una delle due indicazioni è sbagliata (G5).
    public var bandierineDiscordi: [(nome: String, metri: Double)] {
        guard sito != nil, let g = georeferenza else { return [] }
        return bandierineUtili.compactMap { b in g.scarti[b.id].flatMap { $0 > b.errore + 5 ? (b.nome, $0) : nil } }
    }

    /// La stanza a cui era legata la casa non c'è più: passa a un'altra, prima sullo stesso piano. Posizione e verso sono coordinate comuni e non cambiano.
    mutating func riaggancia(piano: UUID) {
        guard sito != nil, let e = edifici.first(where: { $0.piani.contains { $0.id == piano } }) ?? edifici.first, let i = e.piani.first(where: { $0.id == piano })?.indice ?? e.piani.first?.indice else { return }
        let v = e.piani.filter { !$0.stanze.isEmpty }.min { abs($0.indice - i) < abs($1.indice - i) }
        if let s = v.flatMap({ Allineamento.riferimento($0.stanze.contains(where: \.posata) ? $0.stanze.filter(\.posata) : $0.stanze) }) { sito!.stanzaID = s.id } else { sito = nil }
    }
}
