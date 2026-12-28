import Foundation

/// Due piani le cui altezze non tornano: si sovrappongono, oppure la scala misurata dice un'altra cosa.
public struct ContrastoAltezza: Sendable, Equatable {
    public enum Rimedio: Sendable, Equatable {
        /// La scala è misurata: vale il suo dislivello.
        case scala(Scala)
        /// Nessuna scala misurata: il piano basso, con quelli sotto, scende di questi metri finché i piani si toccano.
        case allontana(Double)
        /// I dati si contraddicono: nessuno spostamento li mette d'accordo.
        case controlla
    }
    public let bassoID, altoID: UUID
    public let basso, alto: String
    /// Da pavimento a pavimento, com'è ora nel rilievo.
    public let distanza: Double
    /// Altezza delle pareti che entrano nel piano sopra, se ce ne sono.
    public let pareti: Double?
    /// Dislivelli misurati sulle scale fra questi due piani, come li ha scritti l'utente. Più di uno se non concordano.
    public let scale: [Double]
    public let rimedio: Rimedio

    public var descrizione: String {
        var t = distanza < 0 ? "\(alto) risulta \(Disegno.metri(-distanza)) m sotto \(basso)" : "\(alto) risulta \(Disegno.metri(distanza)) m sopra \(basso)"
        if let pareti { t += ", ma sotto ci sono pareti alte \(Disegno.metri(pareti)) m" }
        if scale.count > 1 { t += "; le scale danno \(scale.map { Disegno.metri($0) }.joined(separator: " e ")) m" } else if let v = scale.first { t += "; la scala dà \(Disegno.metri(v)) m" }
        return t
    }
}

extension Proprieta {
    /// Sotto questi valori la differenza sta nell'imprecisione della scansione.
    static let tolleranzaPiani = 0.10, tolleranzaScala = 0.05

    /// Ciò che non torna in altezza fra questo piano e gli altri della stessa casa.
    public func contrastiAltezza(su id: UUID) -> [ContrastoAltezza] {
        guard let e = edifici.first(where: { $0.piani.contains { $0.id == id } }) else { return [] }
        // I terrazzi non hanno soffitto, e un piano senza pavimenti non ha quota.
        let piani = e.piani.filter { f in f.stanze.contains { !$0.allAperto } && Allineamento.riferimento(f.stanze).flatMap(Allineamento.quota) != nil }.sorted { $0.indice < $1.indice }
        var r: [ContrastoAltezza] = []
        for (i, b) in piani.enumerated() { for (j, a) in piani.enumerated() where j > i && (a.id == id || b.id == id) {
            guard let qb = b.riferimentoQuota.flatMap(Allineamento.quota), let qa = a.riferimentoQuota.flatMap(Allineamento.quota) else { continue }
            let vani = Set((scale ?? []).flatMap { [$0.partenza?.stanzaID, $0.arrivo?.stanzaID] }.compactMap { $0 }), tipica = b.altezzaTipica(senza: vani) ?? piani.compactMap { $0.altezzaTipica(senza: vani) }.max()
            let urto = j == i + 1 ? Self.urto(b, a, vani, tipica) : nil
            let misurate = (scale ?? []).filter { $0.bassoID == b.id && $0.altoID == a.id }.compactMap { s in correzione(s).map { (s, $0) } }
            let diversa = misurate.max { abs($0.1) < abs($1.1) }.flatMap { abs($0.1) >= Self.tolleranzaScala ? $0 : nil }
            guard urto != nil || diversa != nil else { continue }
            // Si confrontano le correzioni: i capi possono stare in stanze a quote diverse.
            let discordi = (misurate.map(\.1).max() ?? 0) - (misurate.map(\.1).min() ?? 0) >= Self.tolleranzaScala
            let rimedio: ContrastoAltezza.Rimedio
            if discordi { rimedio = .controlla }
            else if let (s, c) = diversa { rimedio = (j == i + 1 ? Self.urto(b, a, vani, tipica, alzato: c) : nil) == nil ? .scala(s) : .controlla }
            else if let urto, misurate.isEmpty, !scavalcato(b, a, e) { rimedio = .allontana(urto.entra) }
            else { rimedio = .controlla }
            r.append(ContrastoAltezza(bassoID: b.id, altoID: a.id, basso: b.nome, alto: a.nome, distanza: qa - qb, pareti: urto?.pareti, scale: (discordi ? misurate : Array(misurate.prefix(1))).compactMap(\.0.dislivello), rimedio: rimedio))
        } }
        return r
    }

    /// Di quanto le pareti del piano basso entrano nel piano alto, dove le stanze stanno davvero una sopra l'altra:
    /// piani sfalsati e doppie altezze sono normali. In un vano scala le pareti attraversano il solaio: vale l'altezza delle altre stanze.
    /// `vani`: stanze in cui parte o arriva una scala. `alzato`: come sarebbe con il piano alto spostato in su.
    static func urto(_ b: Piano, _ a: Piano, _ vani: Set<UUID>, _ tipica: Double?, alzato: Double = 0) -> (entra: Double, pareti: Double)? {
        var r: (entra: Double, pareti: Double)?
        for s in b.stanze where !s.allAperto { for t in a.stanze where !t.allAperto {
            guard let qs = b.pavimento(di: s), let qt = a.pavimento(di: t), var h = s.altezzaPareti else { continue }
            if s.vanoScala || vani.contains(s.id) { guard let n = tipica else { continue }; if h > 1.25 * n { h = n } }
            let entra = qs + h - (qt + alzato)
            if entra > max(tolleranzaPiani, r?.entra ?? 0), Allineamento.sovrapposizione(s, Punto(0, 0, 0), t) >= 1 { r = (entra, h) }
        } }
        return r
    }
    /// Vero se una scala misurata collega un piano che scenderebbe a uno che resta fermo: allontanarli la smentirebbe.
    private func scavalcato(_ b: Piano, _ a: Piano, _ e: Edificio) -> Bool {
        let i = Dictionary(e.piani.map { ($0.id, $0.indice) }, uniquingKeysWith: { x, _ in x })
        return (scale ?? []).contains { s in s.dislivello != nil && (i[s.bassoID].map { $0 <= b.indice } ?? false) && (i[s.altoID].map { $0 >= a.indice } ?? false) }
    }

    /// Solo in altezza: in pianta non cambia nulla e ciò che era provvisorio resta provvisorio. Falso se non c'è nulla da applicare.
    @discardableResult public mutating func applica(_ c: ContrastoAltezza) -> Bool {
        switch c.rimedio {
        case .scala(let s): applicaDislivello(s); return true
        case .controlla: return false
        case .allontana(let d):
            guard let e = edifici.first(where: { $0.piani.contains { $0.id == c.bassoID } }), let da = e.piani.first(where: { $0.id == c.bassoID })?.indice else { return false }
            for f in e.piani where f.indice <= da { muoviPiano(f, Trasformata(y: -d), come: nil) }
            return true
        }
    }

    /// Il nord letto su questo piano e quello letto su un altro, se non sono compatibili: una lettura è sbagliata o un piano è girato.
    public func nordDiscorde(su id: UUID) -> String? {
        guard let e = edifici.first(where: { $0.piani.contains { $0.id == id } }), let mio = nord(su: id), mio.suo else { return nil }
        // Letture dello stesso piano che discordano allargano l'errore: non devono nascondere il disaccordo.
        let altri = e.piani.filter { $0.id != id }.compactMap { f in nord(su: f.id).flatMap { n in n.suo ? (f.nome, abs(Nord.normale(n.gradi - mio.gradi)), (n.strumento ?? n.errore ?? 0) + (mio.strumento ?? mio.errore ?? 0)) : nil } }
        return altri.filter { $0.1 > max(10, $0.2) }.max { $0.1 < $1.1 }.map { "differisce di \(Int($0.1.rounded()))° da quello di \($0.0)" }
    }
}
