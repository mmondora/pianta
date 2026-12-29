import Foundation

/// Dove puntava il telefono in una stanza e che cosa diceva la bussola. È legata alla stanza: se la stanza gira, gira con lei.
public struct LetturaNord: Codable, Sendable, Equatable, Identifiable {
    public enum Modo: String, Codable, Sendable { case bussola, aMano }
    public var id: UUID
    public var stanzaID: UUID
    /// Direzione in pianta, nelle coordinate della proprietà.
    public var verso: Punto
    /// La stessa direzione rispetto al nord, in gradi da 0 a 360, in senso orario.
    public var azimut: Double
    /// Errore stimato, in gradi.
    public var errore: Double
    public var creata: Date
    public var modo: Modo
    /// Vero se riferita al nord magnetico, perché mancava la posizione per correggerlo.
    public var magnetico: Bool

    public init(id: UUID = UUID(), stanzaID: UUID, verso: Punto, azimut: Double, errore: Double, creata: Date, modo: Modo, magnetico: Bool = false) {
        self.id = id; self.stanzaID = stanzaID; self.verso = verso; self.azimut = azimut; self.errore = errore; self.creata = creata; self.modo = modo; self.magnetico = magnetico
    }

    /// Di quanto girare la pianta in senso orario perché il nord stia in alto, fra -180 e 180.
    public var gradi: Double { Nord.normale(azimut - atan2(verso.x, -verso.z) * 180 / .pi) }
}

public struct Nord: Sendable, Equatable {
    public enum Fonte: String, Codable, Sendable, Equatable { case bussola, bandierine, aMano }
    /// Di quanto girare la pianta in senso orario perché il nord stia in alto, fra -180 e 180.
    public let gradi: Double
    /// Incertezza in gradi. Nil se il nord è stato indicato a mano.
    public let errore: Double?
    public let fonte: Fonte
    /// Falso se viene da un altro piano: vale solo se i piani sono già sovrapposti.
    public let suo: Bool
    /// La lettura più lontana dalla media, in gradi.
    public let discordanza: Double
    /// Un'altra fonte dello stesso piano che dice cose diverse, oltre le incertezze dichiarate.
    public var contrasto: Contrasto?
    /// Vero se almeno una lettura è riferita al nord magnetico, che in Italia dista qualche grado da quello vero.
    public var magnetico = false
    /// Errore della lettura più precisa, senza contare quanto le letture discordano fra loro.
    public var strumento: Double?
    public struct Contrasto: Sendable, Equatable {
        public let fonte: Fonte
        /// Differenza in gradi, positiva.
        public let gradi: Double
        public static func nome(_ f: Fonte) -> String { switch f { case .bussola: "bussola"; case .bandierine: "bandierine GPS"; case .aMano: "indicazione a mano" } }
        /// Per esempio "bandierine GPS e bussola differiscono di 40°".
        public func descrizione(_ n: Nord) -> String { "\(Self.nome(n.fonte)) e \(Self.nome(fonte)) differiscono di \(Int(gradi.rounded()))°" }
    }

    static func normale(_ g: Double) -> Double { let r = (g + 180).truncatingRemainder(dividingBy: 360); return (r < 0 ? r + 360 : r) - 180 }

    /// Media sugli angoli, pesata con la precisione. Nil se le letture si annullano.
    static func media(_ l: [LetturaNord]) -> (gradi: Double, discordanza: Double)? {
        var x = 0.0, y = 0.0, w = 0.0
        for v in l { let k = 1 / (v.errore * v.errore), a = v.gradi * .pi / 180; x += k * cos(a); y += k * sin(a); w += k }
        guard w > 0, hypot(x, y) / w > 1e-3 else { return nil }
        let m = atan2(y, x) * 180 / .pi
        return (m, l.map { abs(normale($0.gradi - m)) }.max() ?? 0)
    }
}

extension Proprieta {
    /// Il nord di un piano. Vince ciò che è stato rilevato su quel piano; fra bussola e bandierine, il più preciso.
    public func nord(su piano: UUID) -> Nord? {
        let mie = edifici.flatMap(\.piani).first { $0.id == piano }?.stanze ?? [], sue = Set(mie.map(\.id))
        // Una stanza provvisoria può essere girata di 90° rispetto al piano: conta solo se è provvisorio tutto il piano.
        let certe = Set(stanze.filter(\.posata).map(\.id)).union(mie.contains(where: \.posata) ? [] : sue)
        let letture = (nord ?? []).filter { certe.contains($0.stanzaID) }
        /// La casa collocata sulla mappa vale come nord indicato a mano, se è l'indicazione più recente.
        func daSito(_ l: [LetturaNord], suo: Bool) -> Nord? {
            guard let s = sito, sue.contains(s.stanzaID) == suo, !l.contains(where: { $0.creata > s.creato }) else { return nil }
            return Nord(gradi: s.gradi, errore: nil, fonte: .aMano, suo: suo, discordanza: 0)
        }
        func daLetture(_ l: [LetturaNord], suo: Bool) -> Nord? {
            if let m = l.filter({ $0.modo == .aMano }).max(by: { $0.creata < $1.creata }) { return Nord(gradi: m.gradi, errore: nil, fonte: .aMano, suo: suo, discordanza: 0) }
            guard let m = Nord.media(l) else { return nil }
            // Più letture vicine non riducono l'errore: il ferro attorno le sposta tutte.
            var n = Nord(gradi: m.gradi, errore: max(l.map(\.errore).min() ?? 180, m.discordanza), fonte: .bussola, suo: suo, discordanza: m.discordanza)
            n.magnetico = l.contains(where: \.magnetico); n.strumento = l.map(\.errore).min(); return n
        }
        func daBandierine(suo: Bool) -> Nord? {
            // Piani non ancora sovrapposti non vanno mescolati nello stesso calcolo.
            guard let g = Georeferenza(bandierineUtili.filter { ($0.stanzaID.map(sue.contains) ?? false) == suo }) else { return nil }
            return Nord(gradi: g.gradi, errore: g.erroreAngolo * 180 / .pi, fonte: .bandierine, suo: suo, discordanza: 0)
        }
        for suo in [true, false] {
            let l = letture.filter { sue.contains($0.stanzaID) == suo }
            let mani = l.filter { $0.modo == .aMano }
            let r = [daSito(mani, suo: suo) ?? daLetture(mani, suo: suo), daLetture(l.filter { $0.modo != .aMano }, suo: suo), daBandierine(suo: suo)].compactMap { $0 }
            if var m = r.min(by: { ($0.errore ?? 0) < ($1.errore ?? 0) }) {
                // Vince la più precisa, ma un disaccordo si dichiara (G5).
                m.contrasto = r.filter { $0.fonte != m.fonte }.map { (Nord.Contrasto(fonte: $0.fonte, gradi: abs(Nord.normale($0.gradi - m.gradi))), ($0.errore ?? 0) + (m.errore ?? 0)) }
                    .filter { $0.0.gradi > max(10, $0.1) }.max { $0.0.gradi < $1.0.gradi }?.0
                return m
            }
            // Un progetto ricevuto non ha le letture: porta solo com'è girato ogni piano.
            if suo, let o = edifici.flatMap(\.piani).first(where: { $0.id == piano })?.orientamento { return Nord(gradi: o.gradi, errore: o.errore, fonte: o.fonte, suo: o.suo, discordanza: 0) }
        }
        return nil
    }
}

extension Georeferenza {
    /// Di quanto girare la pianta in senso orario perché il nord stia in alto, fra -180 e 180.
    public var gradi: Double { atan2(-s, c) * 180 / .pi }
}

extension Proprieta {
    /// Il nord da scrivere nei file. Nil anche quando il piano è tutto provvisorio e il nord viene da un altro: potrebbe essere girato di 90° o più.
    public func orientamento(di piano: UUID) -> Orientamento? {
        guard let n = nord(su: piano), n.suo || edifici.flatMap(\.piani).first(where: { $0.id == piano })?.stanze.contains(where: \.posata) == true else { return nil }
        return Orientamento(n)
    }
}

/// Com'è girato un piano rispetto al nord, per le copie condivise: solo l'angolo e da dove viene, senza letture, date o coordinate.
public struct Orientamento: Codable, Sendable, Equatable {
    /// Di quanto girare la pianta in senso orario perché il nord stia in alto, fra -180 e 180.
    public let gradi: Double
    /// Incertezza in gradi. Assente se il nord è stato indicato a mano.
    public let errore: Double?
    public let fonte: Nord.Fonte
    /// Falso se viene da un altro piano.
    public let suo: Bool
    /// Ciò che va saputo prima di fidarsi: disaccordi, nord magnetico, piani da sovrapporre.
    public let avviso: String?

    public init(gradi: Double, errore: Double?, fonte: Nord.Fonte, suo: Bool = true, avviso: String? = nil) { self.gradi = gradi; self.errore = errore; self.fonte = fonte; self.suo = suo; self.avviso = avviso }
    public init(_ n: Nord) {
        var a: [String] = []
        if !n.suo { a.append("giusto solo se i piani sono già sovrapposti") }
        if n.magnetico { a.append("riferito al nord magnetico") }
        if let c = n.contrasto { a.append(c.descrizione(n)) } else if n.discordanza > 10 { a.append("le letture differiscono fino a \(Int(n.discordanza.rounded()))° dalla media") }
        self.init(gradi: n.gradi, errore: n.errore, fonte: n.fonte, suo: n.suo, avviso: a.isEmpty ? nil : a.joined(separator: ", "))
    }
    /// Verso del nord in pianta, coordinate della proprietà.
    public var verso: Punto { let a = gradi * .pi / 180; return Punto(-sin(a), 0, -cos(a)) }
    /// Il punto con il nord in alto.
    public func gira(_ p: Punto) -> Punto { let a = gradi * .pi / 180, c = cos(a), s = sin(a); return Punto(p.x * c - p.z * s, p.y, p.x * s + p.z * c) }
    /// Per esempio "bussola, errore stimato ± 8°".
    public var descrizione: String {
        [Nord.Contrasto.nome(fonte) + (suo ? "" : " di un altro piano"), errore.map { "errore stimato ± \(Int($0.rounded(.up)))°" }, avviso].compactMap { $0 }.joined(separator: ", ")
    }
}
