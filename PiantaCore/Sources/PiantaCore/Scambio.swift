import Foundation

public enum Scambio {
    static let inizio = "<script id=\"pianta-dati\" type=\"application/json\">", fine = "</script>"

    /// Copia condivisibile: le note non autorizzate e i riferimenti all'audio vengono eliminati, non nascosti.
    /// Del nord esce solo l'angolo di ogni piano, e solo se `nord` è vero.
    public static func copiaCondivisibile(_ p: Proprieta, nord: Bool = true) -> Proprieta {
        var c = p
        for e in c.edifici.indices { for f in c.edifici[e].piani.indices { c.edifici[e].piani[f].orientamento = nord ? p.orientamento(di: c.edifici[e].piani[f].id) : nil } }
        // Misure e access point della rete di casa e coordinate GPS non escono dal telefono.
        c.wifi = nil; c.accessPoint = nil; c.bandierine = nil; c.nord = nil; c.sito = nil; c.confini = nil
        // Prese, quadri e note relative dicono molto della casa: per ora non si condividono.
        c.impianti = nil; c.annoCostruzione = nil
        c.note = p.note.filter(\.condivisibile).map { var n = $0; n.audio = nil; n.trascrizioneOriginale = nil; return n }
        return c
    }

    /// Inserisce la copia condivisibile nel modello HTML autonomo.
    public static func html(_ p: Proprieta, modello: String, nord: Bool = true) throws -> String {
        guard let a = modello.range(of: inizio), let b = modello.range(of: fine, range: a.upperBound..<modello.endIndex)
        else { throw ErrorePianta.datiAssenti }
        // "<" come escape JSON: nessun testo dell'utente può chiudere lo script.
        let json = String(decoding: try Formato.codifica(copiaCondivisibile(p, nord: nord)), as: UTF8.self)
            .replacingOccurrences(of: "<", with: "\\u003c")
        return modello.replacingCharacters(in: a.upperBound..<b.lowerBound, with: json)
    }

    public static func leggi(html: String) throws -> Proprieta {
        guard let a = html.range(of: inizio), let b = html.range(of: fine, range: a.upperBound..<html.endIndex)
        else { throw ErrorePianta.datiAssenti }
        return try Formato.decodifica(Data(html[a.upperBound..<b.lowerBound].utf8))
    }

    /// Riporta nel rilievo locale le modifiche fatte nel browser: nomi, geometria delle superfici, testi e note nuove.
    /// Lo Studio non elimina nulla, quindi ciò che manca nella copia resta com'è sul telefono.
    /// Se il telefono è andato avanti dopo l'esportazione restituisce `conflitto`: decide l'utente.
    public static func unisci(_ esterna: Proprieta, in locale: Proprieta, forza: Bool = false) throws -> Proprieta {
        guard esterna.id == locale.id else { throw ErrorePianta.proprietaDiversa }
        guard forza || esterna.revisione == locale.revisione else { throw ErrorePianta.conflitto }
        try Formato.valida(esterna)
        var r = locale
        r.nome = esterna.nome
        let stanze = Dictionary(uniqueKeysWithValues: esterna.stanze.map { ($0.id, $0) })
        func famiglia(_ s: Stanza, _ tutte: [Stanza]) -> Set<UUID> { let r = s.divisaDa ?? s.id; return Set(tutte.filter { $0.id == r || $0.divisaDa == r }.map(\.id)) }
        // Se una parte è stata solo eliminata, le altre sono ancora quelle della copia.
        // Divisa, o ritagliata perché un pezzo era già in un'altra stanza.
        func pavimenti(_ s: Stanza) -> Set<UUID> { Set(s.superfici.filter { $0.tipo == .pavimento }.map(\.id)) }
        let divise = Set(locale.stanze.filter { s in stanze[s.id].map { !famiglia(s, locale.stanze).isSubset(of: famiglia(s, esterna.stanze)) || s.divisaDa != $0.divisaDa || pavimenti(s) != pavimenti($0) } ?? false }.map(\.id))
        for e in r.edifici.indices { for p in r.edifici[e].piani.indices { for s in r.edifici[e].piani[p].stanze.indices {
            guard let nuova = stanze[r.edifici[e].piani[p].stanze[s].id] else { continue }
            // Se nel frattempo è stata divisa, la copia descrive ancora la stanza intera.
            if divise.contains(nuova.id) { continue }
            r.edifici[e].piani[p].stanze[s].nome = nuova.nome
            // Se dopo l'esportazione la stanza è stata spostata sul telefono, resta dov'è: con lei si sono mossi oggetti, scale e misure.
            let qui = r.edifici[e].piani[p].stanze[s].collocazione ?? .identita, la = nuova.collocazione ?? .identita
            let spostata = qui == la ? nil : qui.componi(la.inversa)
            let superfici = Dictionary(uniqueKeysWithValues: nuova.superfici.map { ($0.id, $0) })
            for k in r.edifici[e].piani[p].stanze[s].superfici.indices {
                guard let n = superfici[r.edifici[e].piani[p].stanze[s].superfici[k].id] else { continue }
                try riporta(n, spostata: spostata, in: &r.edifici[e].piani[p].stanze[s].superfici[k])
            }
        } } }
        for n in esterna.note {
            if let i = r.note.firstIndex(where: { $0.id == n.id }) {
                if r.note[i].condivisibile { r.note[i].testo = n.testo }
                continue
            }
            var n = n
            if let id = n.stanzaID, let fuori = stanze[id], divise.contains(id) || !r.stanze.contains(where: { $0.id == id }) {
                // La nota segue il suo muro, che può essere passato a un altro ambiente della stessa stanza acquisita.
                let radice = fuori.divisaDa ?? id, sue = r.stanze.filter { $0.id == radice || $0.divisaDa == radice }
                if let s = sue.first(where: { $0.superfici.contains { $0.id == n.superficieID } }) { n.stanzaID = s.id }
                // Era una parte a sé, eliminata sul telefono: non è delle sorelle.
                else if fuori.divisaDa != nil, !sue.contains(where: { $0.id == id }), sue.contains(where: { $0.divisaDa != nil }) { n.superficieID = nil }
                else { n.superficieID = nil; if !sue.contains(where: { $0.id == id }), let s = sue.first(where: { $0.id == radice }) ?? sue.first { n.stanzaID = s.id } }
            }
            // La stanza è stata eliminata sul telefono: la nota resta, senza stanza.
            if let id = n.stanzaID, stanze[id] != nil, !r.stanze.contains(where: { $0.id == id }) { n.stanzaID = nil; n.superficieID = nil; n.audio = nil; n.trascrizioneOriginale = nil; r.note.append(n); continue }
            guard let stanza = r.stanze.first(where: { $0.id == n.stanzaID }),
                  n.superficieID == nil || stanza.superfici.contains(where: { $0.id == n.superficieID })
            else { throw ErrorePianta.nonValido("nota collegata a un elemento inesistente") }
            n.audio = nil; n.trascrizioneOriginale = nil
            r.note.append(n)
        }
        try Formato.valida(r)
        return r
    }

    /// La scansione resta quella del telefono: dalla copia arrivano solo misure a mano e posizione.
    private static func riporta(_ n: Superficie, spostata: Trasformata?, in s: inout Superficie) throws {
        try s.ridimensiona(larghezza: n.larghezza, altezza: n.altezza)
        s.trasformata = spostata?.componi(n.trasformata) ?? n.trasformata
        if spostata == nil || n.provenienza != .osservato { s.provenienza = n.provenienza }
        // Le copie nel formato 1 non dichiarano le correzioni: si riconoscono perché diverse dalla scansione.
        var m = n.aMano ?? Misure()
        if let v = s.scansione?.larghezza, m.larghezza == nil, v != s.larghezza { m.larghezza = s.larghezza }
        if let v = s.scansione?.altezza, m.altezza == nil, v != s.altezza { m.altezza = s.altezza }
        s.aMano = m == Misure() ? nil : m
    }
}
