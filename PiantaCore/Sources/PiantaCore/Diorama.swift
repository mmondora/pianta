import Foundation

/// La casa da mostrare in un altro programma (domotica, televisore): i piani uno sopra l'altro, con un solo nord.
/// Contiene forme e nomi delle stanze e gli oggetti che l'utente ha abbinato a Home Assistant: niente arredi, altri impianti, note, Wi-Fi, posizione o date.
public struct Diorama: Codable, Sendable, Equatable {
    public struct Ambiente: Codable, Sendable, Equatable {
        public let id: UUID, nome: String, contorni: [[[Double]]], mq: Double, provvisoria, allAperto: Bool
    }
    /// Un dispositivo di Home Assistant al suo posto: metri nel disegno e altezza da terra.
    public struct Strumento: Codable, Sendable, Equatable { public let id: UUID, nome, tipo, dispositivo: String, x, y, h: Double; public let stanza: UUID? }
    public struct Livello: Codable, Sendable, Equatable {
        public let indice: Int, nome: String
        /// Ciò che va saputo prima di fidarsi della posizione di questo piano.
        public let avvisi: [String]
        public let stanze: [Ambiente]
        /// Segmenti [x1, y1, x2, y2].
        public let muri, porte, finestre: [[Double]]
        public let rampe: [[[Double]]]
        /// Assente se non ce ne sono.
        public let strumenti: [Strumento]?
    }
    public var versione = 1
    /// Gradi in senso orario dall'alto del disegno al nord. Assente se il rilievo non ha un nord.
    public let nord: Double?
    /// Dal più basso. Metri, x a destra, y in basso, muri paralleli agli assi, origine al centro del piano di riferimento.
    public let piani: [Livello]
    /// Assente se i muri dell'ultimo piano non dicono com'è.
    public let tetto: Tetto?
}

public struct LuogoDelDiorama: Codable, Sendable, Equatable { public let x, y, latitudine, longitudine, gradi: Double
    /// Proprietà e giardino segnati dall'utente, nelle coordinate del disegno.
    public let confini: [Bordo]
    public struct Bordo: Codable, Sendable, Equatable { public let tipo: String, p: [[Double]] }
}

extension Proprieta {
    /// Come si passa dal rilievo al disegno: giro, nord, posa e trasformata di ogni piano.
    private var disegno: (giro: Double, nord: (gradi: Double, suo: Bool)?, pose: [PosaPiano], piani: [UUID: Trasformata])? {
        let pose = posePiani
        guard let e = edificioPrincipale, let q = pose.first(where: { $0.motivo == .riferimento }), let rif = e.piani.first(where: { $0.id == q.id }) else { return nil }
        // Muri paralleli agli assi e nord il più possibile in alto.
        let n = nord(su: rif.id), v = (n?.gradi ?? 0) + rif.inclinazioneMuri, giro = (n?.gradi ?? 0) - (v - 90 * (v / 90).rounded())
        let ruota = Trasformata(rotazioneY: -giro * .pi / 180), r = rif.interne.flatMap(\.pianta).map(ruota.applica)
        let cx = (r.map(\.x).min()! + r.map(\.x).max()!) / 2, cz = (r.map(\.z).min()! + r.map(\.z).max()!) / 2
        return (giro, n.map { ($0.gradi, $0.suo) }, pose, Dictionary(pose.map { ($0.id, Trasformata(x: -cx, z: -cz).componi(ruota).componi($0.trasformata)) }, uniquingKeysWith: { a, _ in a }))
    }
    /// Il punto del disegno che sta a una latitudine e longitudine, e di quanto girare il disegno in senso orario perché il nord stia in alto.
    /// Serve al Mac per stendere sotto la casa la foto giusta: non fa parte del diorama e non si pubblica.
    public var luogoDelDiorama: LuogoDelDiorama? {
        guard let s = sito, let f = pianoDelSito, let t = disegno?.piani[f.id] else { return nil }
        let p = t.applica(s.posizione), q = t.applica(Punto(s.posizione.x + s.verso.x, s.posizione.y, s.posizione.z + s.verso.z))
        let g = Nord.normale(-atan2(q.x - p.x, -(q.z - p.z)) * 180 / .pi), a = g * .pi / 180, r = Reticolo(latitudine: s.latitudine, longitudine: s.longitudine)
        let bordi = (confini ?? []).filter { $0.angoli.count > 2 }.map { c in LuogoDelDiorama.Bordo(tipo: c.tipo.rawValue, p: c.contorno(r).map { m in [m.x * cos(a) + m.z * sin(a) + p.x, -m.x * sin(a) + m.z * cos(a) + p.z].map { ($0 * 10).rounded() / 10 } }) }
        return .init(x: p.x, y: p.z, latitudine: s.latitudine, longitudine: s.longitudine, gradi: g, confini: bordi)
    }
    /// Solo l'edificio con più stanze. I piani sono messi dove li metterebbe Allinea piani, senza toccare il rilievo.
    public var diorama: Diorama? { conDisegno()?.diorama }
    /// Il tetto come piano della casa (R47), nelle coordinate del piano che copre: resta al suo posto anche se i piani non sono ancora allineati.
    public var tettoInCasa: TettoInCasa? {
        // Senza una cima inclinata non c'è tetto, e non serve allineare tutta la casa per saperlo.
        guard let f = pianoSottoIlTetto, f.stanze.contains(where: { $0.superfici.contains { $0.tipo == .muro && $0.contorno.count > 3 } }) else { return nil }
        // Stanze a quote diverse: un'altezza sola per tutte, quella del pavimento principale.
        let suolo = f.riferimentoQuota.flatMap(Allineamento.quota) ?? f.quota
        guard let (d, piani) = conDisegno(suolo: suolo), let t = d.tetto, let k = piani[f.id]?.inversa else { return nil }
        return TettoInCasa(t, copre: f, nord: nord(su: f.id)?.gradi) { let q = k.applica(Punto($0[0], 0, $0[1])); return Punto(q.x, suolo + $0[2], q.z) }
    }
    /// `suolo`: quota da cui misurare il tetto. Senza, dal pavimento di ogni stanza, perché nel diorama un piano è piatto.
    private func conDisegno(suolo: Double? = nil) -> (diorama: Diorama, piani: [UUID: Trasformata])? {
        guard let e = edificioPrincipale, let disegno else { return nil }
        let pose = disegno.pose, giro = disegno.giro, n = disegno.nord
        let livelli = pose.compactMap { q -> Diorama.Livello? in
            guard let f = e.piani.first(where: { $0.id == q.id }) else { return nil }
            guard let tutto = disegno.piani[q.id] else { return nil }
            func t(_ p: Punto) -> [Double] { let g = tutto.applica(p); return [g.x, g.z].map { ($0 * 100).rounded() / 100 } }
            func lati(_ k: TipoSuperficie) -> [[Double]] { f.stanze.flatMap { s in s.superfici.filter { $0.tipo == k }.map { let b = Geometria.base($0); return t(b.0) + t(b.1) } } }
            let strumenti = (impianti ?? []).filter { $0.pianoID == f.id }.compactMap { i in i.casa.map { a -> Diorama.Strumento in let g = t(i.posizione); return .init(id: i.id, nome: a.nome, tipo: i.tipo.rawValue, dispositivo: a.id, x: g[0], y: g[1], h: (f.altezza(i) * 100).rounded() / 100, stanza: i.stanzaID) } }
            return Diorama.Livello(indice: f.indice, nome: f.nome, avvisi: q.avvisi + (q.motivo == .riferimento && n?.suo == false ? ["nord preso da altrove"] : []),
                stanze: f.stanze.compactMap { s in
                    let c = s.superfici.filter { $0.tipo == .pavimento }.map { Geometria.contorno($0).map(t) }
                    return c.isEmpty ? nil : Diorama.Ambiente(id: s.id, nome: s.nome, contorni: c, mq: ((Geometria.areaPavimento(s) ?? 0) * 10).rounded() / 10, provvisoria: !s.posata, allAperto: s.allAperto)
                }, muri: lati(.muro), porte: lati(.porta) + lati(.apertura), finestre: lati(.finestra), rampe: f.rampe.map { $0.angoli.map(t) }, strumenti: strumenti.isEmpty ? nil : strumenti)
        }
        return (Diorama(nord: n.map { ((giro - $0.gradi) * 10).rounded() / 10 }, piani: livelli, tetto: tetto(e, livelli, disegno.piani, suolo)), disegno.piani)
    }
    /// I piani al chiuso, dal più alto.
    private static func chiusi(_ e: Edificio) -> [Piano] { e.piani.filter { f in f.stanze.contains { !$0.allAperto && $0.posata } }.sorted { $0.indice > $1.indice } }
    private var pianoSottoIlTetto: Piano? { edificioPrincipale.flatMap { Self.chiusi($0).first } }
    /// Copre l'ultimo piano al chiuso. La pianta è quella dei due piani più alti: il sottotetto è spesso rilevato solo in parte.
    private func tetto(_ e: Edificio, _ livelli: [Diorama.Livello], _ dove: [UUID: Trasformata], _ unico: Double?) -> Tetto? {
        let alti = Self.chiusi(e)
        guard let f = alti.first, let t = dove[f.id] else { return nil }
        let tratti = f.stanze.filter { !$0.allAperto && $0.posata }.flatMap { s -> [Tetto.Tratto] in
            guard let suolo = unico ?? s.superfici.first(where: { $0.tipo == .pavimento })?.trasformata.origine.y else { return [] }
            return Tetto.tratti(s, suolo: suolo) { t.applica($0) }
        }
        let forme = alti.prefix(2).map { p in (livelli.first { $0.indice == p.indice }?.stanze ?? []).filter { !$0.allAperto && !$0.provvisoria }.compactMap(\.contorni.first) }
        // La superficie si conta su un piano solo, il più grande; gli ingombri su entrambi.
        func area(_ v: [[[Double]]]) -> Double { v.reduce(0) { let a = $1.map { $0[0] }, b = $1.map { $0[1] }; return $0 + (a.max()! - a.min()!) * (b.max()! - b.min()!) } }
        guard let grande = forme.max(by: { area($0) < area($1) }) else { return nil }
        return Tetto(piano: f.indice, tratti: tratti, pianta: grande, ingombro: forme.joined().joined().map { $0 })
    }
}
