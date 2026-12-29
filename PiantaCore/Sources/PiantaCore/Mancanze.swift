import Foundation

/// Qualcosa che nel rilievo manca o va controllato. Si ricava dai dati salvati: non dice nulla di ciò che la scansione non ha visto e non ha lasciato traccia.
public struct Mancanza: Sendable, Equatable, Identifiable {
    public enum Tipo: String, Sendable { case parete, pavimento, accesso, incerte, nonViste, provvisoria, doppia, ripetuta, spessore, strati, scala, altezza, nord, nordPiani, muroAlto }
    public let tipo: Tipo
    /// Nil per ciò che riguarda il piano intero.
    public let stanzaID: UUID?
    public let stanza: String
    /// Dove, in pianta.
    public var tratti: [[Punto]] = []
    /// L'altra stanza, per i pezzi ripresi due volte.
    public var altra: String?
    /// Che cosa non torna, se il tipo non basta a dirlo.
    public var dettaglio: String?
    /// Per i piani che non tornano in altezza.
    public var contrasto: ContrastoAltezza?
    /// Il muro da correggere, quando è uno solo.
    public var superficieID: UUID?
    /// Il ruolo del muro, per gli spessori.
    public var ruolo: RuoloMuro?
    public var lunghezza: Double { tratti.reduce(0) { $0 + hypot($1[1].x - $1[0].x, $1[1].z - $1[0].z) } }
    public var id: String { "\(tipo.rawValue) \(stanzaID?.uuidString ?? "") \(tratti.first.map { "\($0[0].x) \($0[0].z)" } ?? "")\(contrasto.map { " \($0.bassoID) \($0.altoID)" } ?? "")" }
}

extension Piano {
    static let paretePiccola = 0.4

    /// Tratti del bordo di una stanza dove non c'è né una parete né un passaggio, né un'altra stanza subito oltre.
    public func paretiMancanti(_ st: Stanza) -> [[Punto]] {
        guard !st.allAperto else { return [] }
        // Una stanza ancora da sistemare è disegnata in un posto qualsiasi: non dice nulla sulle altre.
        let sicure = stanze.filter { $0.id == st.id || $0.posata }
        let verticali = sicure.flatMap(\.superfici).filter { $0.tipo != .pavimento }.map(Geometria.base)
        let vicine = sicure.filter { $0.id != st.id && !$0.allAperto }.flatMap(\.superfici).filter { $0.tipo == .pavimento }.map(Geometria.contorno)
        return st.superfici.filter { $0.tipo == .pavimento }.flatMap { x -> [[Punto]] in
            let p = Divisione.semplice(Geometria.contorno(x))
            return p.indices.flatMap { i -> [[Punto]] in
                let a = p[i], b = p[(i + 1) % p.count], l = hypot(b.x - a.x, b.z - a.z)
                guard l >= Self.paretePiccola else { return [] }
                let u = Punto((b.x - a.x) / l, 0, (b.z - a.z) / l), passi = max(1, Int((l / 0.05).rounded()))
                // Di lato si tollerano 25 cm, ma una parete non copre ciò che sta oltre la sua fine.
                func copre(_ v: (Punto, Punto), _ q: Punto) -> Bool {
                    let t = [v.0, v.1].map { ($0.x - q.x) * u.x + ($0.z - q.z) * u.z }
                    return t.min()! <= 0.05 && t.max()! >= -0.05 && Divisione.distanza(q, v.0, v.1) < 0.25
                }
                func punto(_ t: Double) -> Punto { Punto(a.x + u.x * t, a.y, a.z + u.z * t) }
                let fuori = Geometria.contiene(p, Punto(punto(l / 2).x - u.z * 0.02, 0, punto(l / 2).z + u.x * 0.02)) ? -1.0 : 1
                let parallele = verticali.filter { v in
                    let k = max(hypot(v.1.x - v.0.x, v.1.z - v.0.z), 1e-9)
                    return abs((v.1.x - v.0.x) * u.z - (v.1.z - v.0.z) * u.x) / k < 0.35
                }
                var r: [[Punto]] = [], inizio: Double?
                for k in 0...passi {
                    let t = (Double(k) + 0.5) * l / Double(passi), q = punto(t)
                    let chiuso = k == passi || parallele.contains { copre($0, q) }
                        || [0.15, 0.4].contains { d in vicine.contains { Geometria.contiene($0, Punto(q.x - u.z * d * fuori, 0, q.z + u.x * d * fuori)) } }
                    let bordo = Double(k) * l / Double(passi)
                    if !chiuso { if inizio == nil { inizio = bordo } }
                    else if let da = inizio { if bordo - da >= Self.paretePiccola { r.append([punto(da), punto(bordo)]) }; inizio = nil }
                }
                return r
            }
        }
    }

    /// Una porta o un'apertura, anche rilevata dalla stanza accanto.
    private func accessibile(_ st: Stanza) -> Bool {
        let bordi = st.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno)
        return stanze.filter { $0.id == st.id || $0.posata }.contains { s in s.superfici.filter { $0.tipo == .porta || $0.tipo == .apertura }.contains { v in
            if s.id == st.id { return true }
            // Deve stare in una parete di questa stanza, non accanto al suo angolo.
            let o = v.trasformata.origine, (a, b) = Geometria.base(v), k = max(hypot(b.x - a.x, b.z - a.z), 1e-9)
            return bordi.contains { p in p.indices.contains { i in
                let c = p[i], d = p[(i + 1) % p.count], l = max(hypot(d.x - c.x, d.z - c.z), 1e-9), u = Punto((d.x - c.x) / l, 0, (d.z - c.z) / l)
                return abs((b.x - a.x) * u.z - (b.z - a.z) * u.x) / k < 0.35 && (0...l).contains((o.x - c.x) * u.x + (o.z - c.z) * u.z) && Divisione.distanza(o, c, d) < 0.6
            } }
        } }
    }

    func mancanzeStanze() -> [Mancanza] {
        stanze.filter { !$0.allAperto }.flatMap { s -> [Mancanza] in
            func m(_ t: Mancanza.Tipo, _ tratti: [[Punto]] = []) -> Mancanza { Mancanza(tipo: t, stanzaID: s.id, stanza: s.nome, tratti: tratti) }
            // Quelle poco sicure sono già segnalate.
            let tratti = s.superfici.filter { ($0.vista?.esito == .mai || $0.vista?.esito == .parziale) && $0.tipo == .muro && $0.affidabilita != .bassa && $0.provenienza != .confermato && $0.larghezza >= 0.5 && $0.aMano == nil }.map { let b = Geometria.base($0); return [b.0, b.1] }
            let poche = tratti.isEmpty ? [] : [m(.nonViste, tratti)]
            let nonViste = poche + s.muriTroppoAlti.map { x in
                var v = m(.muroAlto, [[Geometria.base(x.muro).0, Geometria.base(x.muro).1]]); v.superficieID = x.muro.id; v.dettaglio = Disegno.metri(x.altezza) + " m"; return v
            }
            // Finché la posizione è provvisoria non ha senso confrontarla con le vicine.
            guard s.posata else { return [m(.provvisoria)] + nonViste }
            guard s.superfici.contains(where: { $0.tipo == .pavimento }) else { return [m(.pavimento)] + nonViste }
            var r = paretiMancanti(s).map { m(.parete, [$0]) }
            if !accessibile(s) { r.append(m(.accesso)) }
            let incerte = s.superfici.filter { $0.tipo == .muro && $0.affidabilita == .bassa && $0.provenienza != .confermato && $0.larghezza >= 0.5 && $0.aMano == nil }.map { let b = Geometria.base($0); return [b.0, b.1] }
            if !incerte.isEmpty { r.append(m(.incerte, incerte)) }
            r += nonViste
            if let d = Divisione(s, altre: stanze) {
                let doppie = d.aree.indices.compactMap { d.doppia($0) }
                if let x = doppie.first { r.append(Mancanza(tipo: doppie.count < d.aree.count ? .doppia : .ripetuta, stanzaID: s.id, stanza: s.nome, altra: x.nome)) }
            }
            return r
        }
    }
}

public enum Completamento: String, Sendable, CaseIterable { case muro, vetrata, aperto }

extension Proprieta {
    /// Ciò che manca su un piano: prima le pareti, dalla più lunga.
    public func mancanze(su id: UUID) -> [Mancanza] {
        let tutti = edifici.flatMap(\.piani)
        guard let f = tutti.first(where: { $0.id == id }), f.stanze.contains(where: { !$0.allAperto }) else { return [] }
        let s = f.mancanzeStanze()
        var r = s.filter { $0.tipo == .parete }.sorted { $0.lunghezza > $1.lunghezza } + s.filter { $0.tipo != .parete }
        func piano(_ t: Mancanza.Tipo, _ tratti: [[Punto]] = []) { r.append(Mancanza(tipo: t, stanzaID: nil, stanza: f.nome, tratti: tratti)) }
        let facce = f.facce
        for m in f.muriMaestri where m.ruolo == .portante || f.indicato(per: m) != nil { if let d = f.dubbio(m), let g = facce.first(where: { $0.id == m.id }) { r.append(Mancanza(tipo: .spessore, stanzaID: nil, stanza: f.nome, tratti: [[g.a, g.b]], dettaglio: d, ruolo: m.ruolo)) } }
        for m in f.muriMaestri { if let t = f.strati(di: m), let d = f.dubbioStrati(t, di: m), let g = facce.first(where: { $0.id == m.id }) { r.append(Mancanza(tipo: .strati, stanzaID: nil, stanza: f.nome, tratti: [[g.a, g.b]], dettaglio: d, ruolo: m.ruolo)) } }
        if tutti.count(where: { !$0.stanze.isEmpty }) > 1 {
            // I capi danno la posizione, i gradini il dislivello: servono tutti e due.
            let sue = (scale ?? []).filter { $0.bassoID == id || $0.altoID == id }, segnate = sue.filter { $0.partenza != nil && $0.arrivo != nil }
            if segnate.isEmpty { piano(.scala) } else if !segnate.contains(where: { $0.dislivello != nil }) { r.append(Mancanza(tipo: .scala, stanzaID: nil, stanza: f.nome, dettaglio: "mancano numero e altezza dei gradini")) }
        }
        r += contrastiAltezza(su: id).map { Mancanza(tipo: .altezza, stanzaID: nil, stanza: f.nome, dettaglio: $0.descrizione, contrasto: $0) }
        if let d = nordDiscorde(su: id) { r.append(Mancanza(tipo: .nordPiani, stanzaID: nil, stanza: f.nome, dettaglio: d)) }
        if let n = nord(su: id) { if let c = n.contrasto { r.append(Mancanza(tipo: .nord, stanzaID: nil, stanza: f.nome, dettaglio: c.descrizione(n))) } else if n.suo, n.discordanza > 10 { r.append(Mancanza(tipo: .nord, stanzaID: nil, stanza: f.nome, dettaglio: "le letture differiscono fino a \(Int(n.discordanza.rounded()))° dalla media")) } } else { piano(.nord) }
        return r
    }

    /// L'utente ha controllato le pareti riconosciute con poca sicurezza, o quelle viste solo in parte.
    public mutating func confermaIncerte(_ stanza: UUID, nonViste: Bool = false) {
        for e in edifici.indices { for f in edifici[e].piani.indices { for s in edifici[e].piani[f].stanze.indices where edifici[e].piani[f].stanze[s].id == stanza {
            for k in edifici[e].piani[f].stanze[s].superfici.indices where edifici[e].piani[f].stanze[s].superfici[k].tipo == .muro && (nonViste ? [.mai, .parziale].contains(edifici[e].piani[f].stanze[s].superfici[k].vista?.esito) && edifici[e].piani[f].stanze[s].superfici[k].affidabilita != .bassa : edifici[e].piani[f].stanze[s].superfici[k].affidabilita == .bassa) { edifici[e].piani[f].stanze[s].superfici[k].provenienza = .confermato }
        } } }
    }

    /// Elimina una stanza. Ciò che conteneva passa a quella che occupa lo stesso posto; altrimenti resta sul piano senza stanza,
    /// tranne ciò che senza stanza non ha senso: capi delle scale, letture del nord e posizione in pianta delle bandierine.
    public mutating func elimina(_ id: UUID) -> Bool {
        for e in edifici.indices { for f in edifici[e].piani.indices { guard let i = edifici[e].piani[f].stanze.firstIndex(where: { $0.id == id }) else { continue }
            let prima = edifici[e].piani[f].stanze
            defer { edifici[e].piani[f].spessori = edifici[e].piani[f].spessori?.compactMap { $0.riportato(da: prima, su: edifici[e].piani[f].stanze) } }
            defer { edifici[e].piani[f].stratigrafie = edifici[e].piani[f].stratigrafie?.compactMap { $0.riportata(da: prima, su: edifici[e].piani[f].stanze) } }
            let via = edifici[e].piani[f].stanze.remove(at: i), resto = Piano(nome: "", indice: 0, quota: 0, stanze: edifici[e].piani[f].stanze.filter(\.posata))
            func erede(_ p: Punto?) -> Stanza? { p.flatMap(resto.stanza(in:)) }
            for n in note.indices where note[n].stanzaID == id { note[n].stanzaID = erede(note[n].posizione)?.id; note[n].superficieID = nil }
            for n in (wifi ?? []).indices where wifi![n].stanzaID == id { wifi![n].stanzaID = erede(wifi![n].posizione)?.id }
            for n in (accessPoint ?? []).indices where accessPoint![n].stanzaID == id { accessPoint![n].stanzaID = erede(accessPoint![n].posizione)?.id }
            for n in (impianti ?? []).indices where impianti![n].stanzaID == id { impianti![n].stanzaID = erede(impianti![n].posizione)?.id; impianti![n].superficieID = nil }
            for n in (impianti ?? []).indices where impianti![n].riferimentoID == id { impianti![n].riferimentoID = erede(impianti![n].posizione)?.id }
            for n in (scale ?? []).indices {
                if let c = scale![n].partenza, c.stanzaID == id { if let s = erede(c.davanti) { scale![n].partenza!.stanzaID = s.id } else { scale![n].partenza = nil } }
                if let c = scale![n].arrivo, c.stanzaID == id { if let s = erede(c.davanti) { scale![n].arrivo!.stanzaID = s.id } else { scale![n].arrivo = nil } }
            }
            // La direzione letta vale ancora se un'altra stanza sta nello stesso posto.
            let centro = via.superfici.first { $0.tipo == .pavimento }.map { Geometria.puntoInterno(Geometria.contorno($0)) } ?? Allineamento.centro([via])
            if let s = erede(centro) { for n in (nord ?? []).indices where nord![n].stanzaID == id { nord![n].stanzaID = s.id } }
            nord?.removeAll { $0.stanzaID == id }; if nord?.isEmpty == true { nord = nil }
            for n in (bandierine ?? []).indices where bandierine![n].stanzaID == id {
                if let s = erede(bandierine![n].posizione) ?? erede(centro) { bandierine![n].stanzaID = s.id } else { bandierine![n].stanzaID = nil; bandierine![n].posizione = nil }
            }
            // La casa resta dov'è sulla mappa finché ha un'altra stanza.
            if sito?.stanzaID == id { riaggancia(piano: edifici[e].piani[f].id) }
            pulisciPosti()
            return true
        } }
        return false
    }

    /// Elimina un piano con le sue stanze e ciò che vi era stato segnato. Le note restano, senza stanza. Falso se è l'unico: una casa ha almeno un piano.
    public mutating func eliminaPiano(_ id: UUID) -> Bool {
        guard let e = edifici.firstIndex(where: { $0.piani.contains { $0.id == id } }), edifici[e].piani.count > 1, let f = edifici[e].piani.first(where: { $0.id == id }) else { return false }
        for s in f.stanze { _ = elimina(s.id) }
        edifici[e].piani.removeAll { $0.id == id }; pulisciPosti()
        wifi?.removeAll { $0.pianoID == id }; if wifi?.isEmpty == true { wifi = nil }
        accessPoint?.removeAll { $0.pianoID == id }; if accessPoint?.isEmpty == true { accessPoint = nil }
        impianti?.removeAll { $0.pianoID == id }; if impianti?.isEmpty == true { impianti = nil }
        scale?.removeAll { $0.bassoID == id || $0.altoID == id }; if scale?.isEmpty == true { scale = nil }
        return true
    }

    /// Vero se sul piano c'è ancora qualcosa di segnato, anche senza stanze.
    public func segnato(su id: UUID) -> Bool {
        (wifi ?? []).contains { $0.pianoID == id } || (accessPoint ?? []).contains { $0.pianoID == id } || (impianti ?? []).contains { $0.pianoID == id } || (scale ?? []).contains { $0.bassoID == id || $0.altoID == id }
    }

    /// I piani che questa versione aveva e la casa di oggi non ha più.
    public func pianiMancanti(in oggi: Proprieta) -> [Piano] {
        let ora = Set(oggi.edifici.flatMap(\.piani).map(\.id)), case_ = Set(oggi.edifici.map(\.id))
        return edifici.filter { case_.contains($0.id) }.flatMap(\.piani).filter { !ora.contains($0.id) }
    }

    /// Riporta un solo piano da una versione precedente: tutto il resto della casa rimane com'è oggi. Ciò che vi era segnato torna dagli eliminati.
    public mutating func riportaPiano(_ id: UUID, da v: Proprieta) -> Bool {
        guard var f = v.pianiMancanti(in: self).first(where: { $0.id == id }), let sua = v.edifici.first(where: { $0.piani.contains { $0.id == id } }), let e = edifici.firstIndex(where: { $0.id == sua.id }) else { return false }
        let vive = Set(stanze.map(\.id)); f.stanze.removeAll { vive.contains($0.id) }
        let tornate = Set(f.stanze.map(\.id)); func torna(_ s: UUID?) -> Bool { s.map(tornate.contains) ?? false }
        if edifici[e].piani.contains(where: { $0.indice == f.indice }) { for k in edifici[e].piani.indices where edifici[e].piani[k].indice >= f.indice { edifici[e].piani[k].indice += 1 } }
        f.posto = nil; edifici[e].piani.append(f); riportaPosti(da: v)
        // Note, bandierine e luci dei piani vicini ritrovano il legame perso con il piano.
        for n in note.indices where note[n].stanzaID == nil { if let a = v.note.first(where: { $0.id == note[n].id }), torna(a.stanzaID) { note[n].stanzaID = a.stanzaID; note[n].superficieID = a.superficieID } }
        for n in (bandierine ?? []).indices where bandierine![n].posizione == nil { if let a = v.bandierine?.first(where: { $0.id == bandierine![n].id }), torna(a.stanzaID) { bandierine![n].stanzaID = a.stanzaID; bandierine![n].posizione = a.posizione } }
        for n in (impianti ?? []).indices where impianti![n].riferimentoID == nil { if let a = v.impianti?.first(where: { $0.id == impianti![n].id }), torna(a.riferimentoID) { impianti![n].riferimentoID = a.riferimentoID } }
        return true
    }

    /// Chiude un tratto senza parete con ciò che indica l'utente. Falso se la stanza non ha pareti da cui prendere l'altezza.
    public mutating func completa(_ stanza: UUID, tratto: [Punto], come c: Completamento) -> Bool {
        guard tratto.count == 2 else { return false }
        let a = tratto[0], b = tratto[1], l = hypot(b.x - a.x, b.z - a.z)
        for e in edifici.indices { for f in edifici[e].piani.indices { guard let i = edifici[e].piani[f].stanze.firstIndex(where: { $0.id == stanza }) else { continue }
            let altezze = edifici[e].piani[f].stanze[i].superfici.filter { $0.tipo == .muro }.map(\.altezza).sorted()
            guard l > 0.05, !altezze.isEmpty else { return false }
            let terra = (a.y + b.y) / 2, solita = altezze[altezze.count / 2]
            func posto(_ h: Double) -> Trasformata { Trasformata(rotazioneY: -atan2(b.z - a.z, b.x - a.x), x: (a.x + b.x) / 2, y: terra + h / 2, z: (a.z + b.z) / 2) }
            var muro = Superficie(tipo: .muro, larghezza: l, altezza: solita, trasformata: posto(solita), provenienza: .dichiarato)
            // L'altezza la dicono i muri a cui si attacca: sotto un tetto inclinato quella più comune nella stanza sarebbe sbagliata (R48).
            if let k = edifici[e].piani[f].stanze[i].altezza(di: muro) { muro.altezza = k; muro.trasformata = posto(k) }
            edifici[e].piani[f].stanze[i].superfici.append(muro)
            // Come nella scansione, vetrate e aperture stanno in un muro.
            if c != .muro { edifici[e].piani[f].stanze[i].superfici.append(Superficie(tipo: c == .vetrata ? .finestra : .apertura, genitoreID: muro.id, larghezza: l, altezza: muro.altezza, trasformata: muro.trasformata, provenienza: .dichiarato)) }
            return true
        } }
        return false
    }

    /// Porta un muro completato dall'app all'altezza di quelli a cui si attacca. Falso se non c'è niente da correggere.
    public mutating func abbassa(muro id: UUID, in stanza: UUID) -> Bool {
        for e in edifici.indices { for f in edifici[e].piani.indices { guard let i = edifici[e].piani[f].stanze.firstIndex(where: { $0.id == stanza }) else { continue }
            let s = edifici[e].piani[f].stanze[i]
            guard let x = s.muriTroppoAlti.first(where: { $0.muro.id == id }), let k = s.superfici.firstIndex(where: { $0.id == id }) else { return false }
            // Ciò che sta nel muro non può uscirne in alto.
            for j in [k] + s.superfici.indices.filter({ s.superfici[$0].genitoreID == id }) {
                let v = s.superfici[j], h = x.muro.base + x.altezza - v.base
                if h > 0.1, h < v.altezza { try? edifici[e].piani[f].stanze[i].superfici[j].ridimensiona(larghezza: v.larghezza, altezza: h) }
            }
            return true
        } }
        return false
    }
}

extension Superficie {
    /// L'altezza l'ha messa l'app completando la stanza: né la scansione né il metro l'hanno misurata.
    var altezzaStimata: Bool { tipo == .muro && provenienza == .dichiarato && scansione?.altezza == nil && aMano?.altezza == nil }
    var base: Double { trasformata.origine.y - altezza / 2 }
    /// Quota locale della cima a una distanza dal centro.
    func cima(in x: Double) -> Double {
        guard contorno.count >= 3 else { return altezza / 2 }
        let v = contorno.indices.compactMap { i -> Double? in
            let p = contorno[i], q = contorno[(i + 1) % contorno.count], k = min(max(x, min(p.x, q.x)), max(p.x, q.x)); guard abs(k - x) < 0.02 else { return nil }
            return abs(q.x - p.x) < 1e-6 ? max(p.y, q.y) : p.y + (q.y - p.y) * (k - p.x) / (q.x - p.x)
        }
        return v.max() ?? altezza / 2
    }
}

extension Stanza {
    /// L'altezza che un muro deve avere perché continui quelli misurati a cui si attacca, m. Solo se si attacca da tutti e due i lati.
    /// Se concordano è la loro; altrimenti com'è fatta la cima non si sa, e basta che non superi il più alto.
    func altezza(di m: Superficie) -> Double? {
        let (a, b) = Geometria.base(m)
        func vicino(_ p: Punto) -> Double? {
            superfici.filter { $0.tipo == .muro && $0.id != m.id && !$0.altezzaStimata && $0.larghezza > 0.01 }.compactMap { x -> (d: Double, h: Double)? in
                let (c, e) = Geometria.base(x), t = min(1, max(0, ((p.x - c.x) * (e.x - c.x) + (p.z - c.z) * (e.z - c.z)) / (x.larghezza * x.larghezza)))
                let d = hypot(c.x + (e.x - c.x) * t - p.x, c.z + (e.z - c.z) * t - p.z), h = x.trasformata.origine.y + x.cima(in: (t - 0.5) * x.larghezza) - m.base
                return d < 0.35 && h > 0.2 ? (d, h) : nil
            }.min { $0.d < $1.d }?.h
        }
        guard let x = vicino(a), let y = vicino(b) else { return nil }
        return abs(x - y) < 0.2 ? (x + y) / 2 : min(m.altezza, max(x, y))
    }
    /// Muri completati dall'app che superano quelli misurati a cui si attaccano da tutti e due i lati.
    var muriTroppoAlti: [(muro: Superficie, altezza: Double)] {
        superfici.filter { $0.altezzaStimata && $0.contorno.isEmpty }.compactMap { m in
            guard let h = altezza(di: m), h < m.altezza - 0.35 else { return nil }
            // Una finestra misurata con il metro che non ci starebbe dice che il muro è davvero alto.
            guard !superfici.contains(where: { $0.genitoreID == m.id && $0.aMano?.altezza != nil && $0.base + $0.altezza > m.base + h + 0.01 }) else { return nil }
            return (m, h)
        }
    }
}
