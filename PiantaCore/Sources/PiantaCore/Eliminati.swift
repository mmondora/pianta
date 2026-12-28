import Foundation

/// Elementi eliminati, con le stanze a cui erano legati com'erano allora: recuperandoli tornano al loro posto anche se intanto la pianta è cambiata.
/// Resta sul telefono finché l'utente non svuota l'elenco; non entra nelle copie condivise.
public struct Eliminato: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var quando: Date
    /// Per esempio "Bandierina 2" o "Camminata Wi-Fi, 34 punti".
    public var nome: String
    public var wifi: [MisuraWifi]?
    public var accessPoint: [AccessPoint]?
    public var bandierine: [Bandierina]?
    public var impianti: [Impianto]?
    public var nord: [LetturaNord]?
    public var scale: [Scala]?
    public var confini: [Confine]?
    /// I piani di allora, con le sole stanze che servono.
    var piani: [Piano]

    /// Ciò che c'era in `prima` e non c'è più in `dopo`. Nil se non manca nulla.
    public init?(da prima: Proprieta, a dopo: Proprieta, quando: Date) {
        func persi<T: Identifiable>(_ k: KeyPath<Proprieta, [T]?>) -> [T]? where T.ID == UUID {
            let ora = Set((dopo[keyPath: k] ?? []).map(\.id)), v = (prima[keyPath: k] ?? []).filter { !ora.contains($0.id) }
            return v.isEmpty ? nil : v
        }
        id = UUID(); self.quando = quando
        wifi = persi(\.wifi); accessPoint = persi(\.accessPoint); bandierine = persi(\.bandierine); impianti = persi(\.impianti); nord = persi(\.nord); scale = persi(\.scale); confini = persi(\.confini)
        var n: [String] = []
        for (camminata, m) in Dictionary(grouping: wifi ?? [], by: \.percorsoID).sorted(by: { ($0.value[0].creata) < ($1.value[0].creata) }) {
            n.append(camminata == nil ? (m.count == 1 ? "Misura Wi-Fi" : "Misure Wi-Fi: \(m.count)") : "Camminata Wi-Fi, punti: \(m.count)")
        }
        n += (accessPoint ?? []).map(\.nome) + (bandierine ?? []).map(\.nome) + (impianti ?? []).map { i in i.titolo + (i.nota.map { ": \($0)" } ?? "") }
        n += (nord ?? []).map { $0.modo == .aMano ? "Nord indicato a mano" : "Lettura della bussola" }
        let nomi = Dictionary(prima.edifici.flatMap(\.piani).map { ($0.id, $0.nome) }, uniquingKeysWith: { a, _ in a })
        n += (scale ?? []).map { "Scala fra \(nomi[$0.bassoID] ?? "?") e \(nomi[$0.altoID] ?? "?")" }
        n += (confini ?? []).map { "\($0.nome), angoli: \($0.angoli.count)" }
        guard !n.isEmpty else { return nil }
        nome = n.count > 4 ? n.prefix(3).joined(separator: ", ") + " e altri \(n.count - 3)" : n.joined(separator: ", ")
        var servono: [UUID?] = (wifi ?? []).map(\.stanzaID)
        servono += (accessPoint ?? []).map(\.stanzaID); servono += (bandierine ?? []).map(\.stanzaID); servono += (impianti ?? []).map(\.segue)
        for l in nord ?? [] { servono.append(l.stanzaID) }
        for s in scale ?? [] { servono.append(s.partenza?.stanzaID); servono.append(s.arrivo?.stanzaID) }
        let usate = Set(servono.compactMap { $0 })
        // Le altre stanze degli stessi piani si tengono senza contenuto: dicono se intanto il piano è stato spostato o diviso.
        let conPiano = Set((wifi ?? []).map(\.pianoID) + (accessPoint ?? []).map(\.pianoID) + (impianti ?? []).map(\.pianoID) + (scale ?? []).flatMap { [$0.bassoID, $0.altoID] })
        piani = prima.edifici.flatMap(\.piani).map { f in
            guard conPiano.contains(f.id) || f.stanze.contains(where: { usate.contains($0.id) }) else { return Piano(id: f.id, nome: f.nome, indice: f.indice, quota: f.quota) }
            return Piano(id: f.id, nome: f.nome, indice: f.indice, quota: f.quota, stanze: f.stanze.map { s in var s = s; if !usate.contains(s.id) { s.superfici = []; s.oggetti = [] }; return s })
        }
    }

    /// Chi aveva già perso la stanza prima di essere eliminato la ritrova nella versione che si sta riportando: `oggi` è la casa prima del ritorno.
    public func completato(da v: Proprieta, oggi: Proprieta) -> Eliminato {
        var r = self, servono = Set<UUID>()
        let vive = Set(oggi.stanze.map(\.id)), sue = Set(v.stanze.map(\.id))
        func torna(_ id: UUID?) -> Bool { guard let id, sue.contains(id), !vive.contains(id) else { return false }; servono.insert(id); return true }
        for i in (wifi ?? []).indices where wifi![i].stanzaID == nil { if let a = v.wifi?.first(where: { $0.id == wifi![i].id }), torna(a.stanzaID) { r.wifi![i].stanzaID = a.stanzaID; r.wifi![i].posizione = a.posizione } }
        for i in (accessPoint ?? []).indices where accessPoint![i].stanzaID == nil { if let a = v.accessPoint?.first(where: { $0.id == accessPoint![i].id }), torna(a.stanzaID) { r.accessPoint![i].stanzaID = a.stanzaID; r.accessPoint![i].posizione = a.posizione } }
        for i in (impianti ?? []).indices where impianti![i].segue == nil { if let a = v.impianti?.first(where: { $0.id == impianti![i].id }), torna(a.segue) { r.impianti![i].stanzaID = a.stanzaID; r.impianti![i].riferimentoID = a.riferimentoID; r.impianti![i].superficieID = a.superficieID; r.impianti![i].posizione = a.posizione } }
        for i in (scale ?? []).indices {
            guard let a = v.scale?.first(where: { $0.id == scale![i].id }) else { continue }
            if scale![i].partenza == nil, torna(a.partenza?.stanzaID) { r.scale![i].partenza = a.partenza }
            if scale![i].arrivo == nil, torna(a.arrivo?.stanzaID) { r.scale![i].arrivo = a.arrivo }
        }
        for f in v.edifici.flatMap(\.piani) {
            guard let k = r.piani.firstIndex(where: { $0.id == f.id }) else { continue }
            let gia = Set(r.piani[k].stanze.map(\.id)); r.piani[k].stanze += f.stanze.filter { servono.contains($0.id) && !gia.contains($0.id) }
        }
        return r
    }
}

extension Proprieta {
    /// Rimette ciò che era stato eliminato, seguendo le stanze dove si trovano ora. Se una stanza non c'è più vale quella che sta nello stesso posto, come quando si elimina.
    /// Restituisce ciò che non è tornato perché il suo piano o la sua stanza non ci sono più.
    public mutating func recupera(_ e: Eliminato) -> Eliminato? {
        // La pianta di oggi, vuota: ci si riportano solo gli elementi eliminati, come quando si ripristina una versione.
        var oggi = self
        oggi.wifi = nil; oggi.accessPoint = nil; oggi.bandierine = nil; oggi.impianti = nil; oggi.nord = nil; oggi.scale = nil; oggi.confini = nil; oggi.note = []
        var allora = oggi
        allora.edifici = [Edificio(nome: "", piani: e.piani)]
        allora.wifi = e.wifi; allora.accessPoint = e.accessPoint; allora.bandierine = e.bandierine; allora.impianti = e.impianti; allora.nord = e.nord; allora.scale = e.scale; allora.confini = e.confini

        let vive = Set(stanze.map(\.id)), vecchie = Dictionary(e.piani.flatMap(\.stanze).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ora = Dictionary(edifici.flatMap(\.piani).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func ritrovata(_ id: UUID) -> Bool { vive.contains(id) || vecchie[id]?.divisaDa.map(vive.contains) ?? false }
        func piano(di stanza: UUID) -> UUID? { e.piani.first { $0.stanze.contains { $0.id == stanza } }?.id }
        let moti = Dictionary(e.piani.compactMap { f in ora[f.id].map { (f.id, Self.moto(da: f, a: $0)) } }, uniquingKeysWith: { a, _ in a })
        /// La stanza di oggi che contiene un punto già riportato nella pianta di oggi.
        func erede(_ p: Punto, _ f: UUID) -> UUID? { ora[f].flatMap { Piano(nome: "", indice: 0, quota: 0, stanze: $0.stanze.filter(\.posata)).stanza(in: p)?.id } }

        // Ciò che non ha più la sua stanza, o non l'aveva, segue il piano: lo si toglie da qui e lo si riporta a parte.
        var orfani = allora
        func sciolto(_ id: UUID?) -> Bool { id.map { !ritrovata($0) } ?? true }
        orfani.wifi = e.wifi?.filter { sciolto($0.stanzaID) }; allora.wifi = e.wifi?.filter { !sciolto($0.stanzaID) }
        orfani.accessPoint = e.accessPoint?.filter { sciolto($0.stanzaID) }; allora.accessPoint = e.accessPoint?.filter { !sciolto($0.stanzaID) }
        orfani.impianti = e.impianti?.filter { sciolto($0.segue) }; allora.impianti = e.impianti?.filter { !sciolto($0.segue) }
        orfani.bandierine = e.bandierine?.filter { $0.stanzaID.map { !ritrovata($0) } ?? false }; allora.bandierine = e.bandierine?.filter { $0.stanzaID.map(ritrovata) ?? true }
        orfani.nord = e.nord?.filter { !ritrovata($0.stanzaID) }; allora.nord = e.nord?.filter { ritrovata($0.stanzaID) }
        func perso(_ c: Scala.Capo?) -> Bool { c.map { !ritrovata($0.stanzaID) } ?? false }
        orfani.scale = e.scale?.filter { perso($0.partenza) || perso($0.arrivo) }; allora.scale = e.scale?.filter { !perso($0.partenza) && !perso($0.arrivo) }

        var r = oggi.conRete(di: allora)
        r.wifi = (r.wifi ?? []) + (orfani.wifi ?? []).compactMap { v in
            guard let t = moti[v.pianoID] else { return nil }
            var v = v; v.posizione = t.applica(v.posizione); if v.stanzaID != nil { v.stanzaID = erede(v.posizione, v.pianoID) }; return v
        }
        r.accessPoint = (r.accessPoint ?? []) + (orfani.accessPoint ?? []).compactMap { v in
            guard let t = moti[v.pianoID] else { return nil }
            var v = v; v.posizione = t.applica(v.posizione); if v.stanzaID != nil { v.stanzaID = erede(v.posizione, v.pianoID) }; return v
        }
        r.impianti = (r.impianti ?? []) + (orfani.impianti ?? []).compactMap { v in
            guard let t = moti[v.pianoID] else { return nil }
            var v = v; v.posizione = t.applica(v.posizione); if v.stanzaID != nil { v.stanzaID = erede(v.posizione, v.pianoID) }; return v
        }
        for i in r.impianti!.indices {
            let x = r.impianti![i]
            if let id = x.riferimentoID, !vive.contains(id) { r.impianti![i].riferimentoID = erede(x.posizione, x.pianoID) }
            if let m = x.superficieID, !stanze.contains(where: { $0.id == x.stanzaID && $0.superfici.contains { $0.id == m } }) { r.impianti![i].superficieID = nil }
        }
        // Senza una stanza questi perderebbero la posizione: restano fra gli eliminati finché non ce n'è una.
        r.bandierine = (r.bandierine ?? []) + (orfani.bandierine ?? []).compactMap { v in
            guard let p = v.posizione, let f = v.stanzaID.flatMap(piano(di:)), let t = moti[f] else { return nil }
            var v = v; let q = t.applica(p); guard let s = erede(q, f) else { return nil }
            v.posizione = q; v.stanzaID = s; return v
        }
        r.nord = (r.nord ?? []) + (orfani.nord ?? []).compactMap { v in
            guard let s = vecchie[v.stanzaID], let f = piano(di: s.id), let t = moti[f], let c = s.superfici.first(where: { $0.tipo == .pavimento }).map({ Geometria.puntoInterno(Geometria.contorno($0)) }) ?? Allineamento.centro([s]), let n = erede(t.applica(c), f) else { return nil }
            var v = v; v.verso = t.ruota(v.verso); v.stanzaID = n; return v
        }
        r.scale = (r.scale ?? []) + (orfani.scale ?? []).compactMap { v in
            func riporta(_ c: Scala.Capo?, _ f: UUID) -> Scala.Capo?? {
                guard var c else { return .some(nil) }
                // Un capo la cui stanza c'è ancora la segue; l'altro segue il piano e passa alla stanza che sta lì.
                let sua = stanze.first { $0.id == c.stanzaID }
                if let sua, let s = vecchie[c.stanzaID] { c.muovi((sua.collocazione ?? .identita).componi((s.collocazione ?? .identita).inversa)); return c }
                guard let t = moti[f] else { return nil }
                c.muovi(t); guard let n = erede(c.davanti, f) else { return nil }
                c.stanzaID = n; return c
            }
            guard ora[v.bassoID] != nil, ora[v.altoID] != nil, let a = riporta(v.partenza, v.bassoID), let b = riporta(v.arrivo, v.altoID) else { return nil }
            var v = v; v.partenza = a; v.arrivo = b; return v
        }

        var originali = allora
        originali.wifi = e.wifi; originali.accessPoint = e.accessPoint; originali.bandierine = e.bandierine; originali.impianti = e.impianti; originali.nord = e.nord; originali.scale = e.scale; originali.confini = e.confini
        func unisci<T: Identifiable>(_ k: WritableKeyPath<Proprieta, [T]?>) where T.ID == UUID {
            // Nell'ordine di prima.
            let gia = Set((self[keyPath: k] ?? []).map(\.id)), tornati = Dictionary((r[keyPath: k] ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let v = (self[keyPath: k] ?? []) + (originali[keyPath: k] ?? []).filter { !gia.contains($0.id) }.compactMap { tornati[$0.id] }
            self[keyPath: k] = v.isEmpty ? nil : v
        }
        unisci(\.wifi); unisci(\.accessPoint); unisci(\.bandierine); unisci(\.impianti); unisci(\.nord); unisci(\.scale); unisci(\.confini)
        // Il resto rimane fra gli eliminati: potrà tornare insieme al suo piano o alla sua stanza.
        return Eliminato(da: originali, a: self, quando: e.quando).map { var x = $0; x.id = e.id; return x }
    }

    /// Come si è mosso un piano: il movimento comune al maggior numero di stanze. Se una sola è stata ritoccata, il piano è rimasto fermo.
    private static func moto(da prima: Piano, a dopo: Piano) -> Trasformata {
        let oggi = Dictionary(dopo.stanze.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let v = prima.stanze.compactMap { s in oggi[s.id].map { ($0.collocazione ?? .identita).componi((s.collocazione ?? .identita).inversa) } }
        func uguali(_ a: Trasformata, _ b: Trasformata) -> Bool { zip(a.m, b.m).allSatisfy { abs($0 - $1) < 0.02 } }
        func voti(_ t: Trasformata) -> Int { v.count { uguali($0, t) } }
        // A parità vale restare fermi.
        return v.reduce(Trasformata.identita) { voti($1) > voti($0) ? $1 : $0 }
    }
}
