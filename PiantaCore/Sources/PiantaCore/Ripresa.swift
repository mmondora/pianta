import Foundation

/// Orientamento indicato a mano: l'utente ha toccato la pianta dove si trovava e ha mirato i due angoli di un muro.
public struct Ancora: Sendable, Equatable {
    /// La stanza in cui ci si è orientati.
    public let stanza: Stanza
    /// Dalle coordinate della ripresa, com'erano in quel momento, a quelle della proprietà.
    public let versoPianta: Trasformata
    /// Falso se l'altezza della ripresa è solo presunta: in quel caso vale il pavimento della stanza di partenza.
    public let pavimentoVisto: Bool
    public init(stanza: Stanza, versoPianta: Trasformata, pavimentoVisto: Bool) { self.stanza = stanza; self.versoPianta = versoPianta; self.pavimentoVisto = pavimentoVisto }
}

/// Da che cosa si ricava la posizione di una stanza appena ripresa.
public enum Legame: Sendable {
    /// Ripresa nuova, senza nulla in comune con le altre.
    case nessuno
    /// La stanza ripresa prima, nella stessa serie.
    case dopo(Stanza, Raccordo)
    /// Il punto indicato sulla pianta.
    case indicato(Ancora, Raccordo)
}

public struct EsitoRipresa: Sendable, Equatable {
    /// La posizione rispetto alle altre stanze va controllata a mano.
    public let provvisoria: Bool
    /// Vicina a un muro a cui è stato dato uno spessore: non si sa da che parte stia.
    public let oltreIlMuro: Bool
}

extension Proprieta {
    /// Aggiunge al piano una stanza appena ripresa e la mette al suo posto, con le note prese durante la ripresa. Nil se il piano non c'è più.
    public mutating func inserisci(_ nuova: Stanza, note ids: [UUID] = [], piano: UUID, legame: Legame) -> EsitoRipresa? {
        guard let e = edifici.firstIndex(where: { $0.piani.contains { $0.id == piano } }), let f = edifici[e].piani.firstIndex(where: { $0.id == piano }) else { return nil }
        var stanza = nuova, t: Trasformata?, come = Provenienza.ipotizzato, base: Stanza?
        switch legame {
        case .nessuno: t = Allineamento.collocazioneIniziale(stanza, piano: piano, in: self)
        case .dopo(let prima, let r): (t, come) = r.colloca(dopo: prima); base = prima; stanza.scostamento = prima.scostamento
        case .indicato(let a, let r):
            let (v, c) = r.colloca(su: a); t = v; come = c; base = a.stanza
            // Altezza presunta: i due pavimenti si considerano alla stessa quota.
            if !a.pavimentoVisto, let q = Allineamento.quota(a.stanza), let mia = Allineamento.quota(stanza) {
                t = Trasformata(y: q - v.applica(Punto(0, mia, 0)).y).componi(v)
            }
        }
        var oltre = false
        // Quanto la stanza di partenza è stata allontanata dando spessore a un muro, nelle coordinate di questa ripresa: serve alle stanze successive.
        if case .indicato = legame, let t, let o = base?.scostamento { stanza.scostamento = t.inversa.ruota((base?.collocazione ?? .identita).ruota(o)) }
        if let t, let base {
            var posta = stanza; Allineamento.colloca(&posta, t, come: nil)
            if posta.oltreIlMuro(da: base, in: edifici[e].piani[f].stanze) { come = .ipotizzato; oltre = true }
        }
        // Gli identificatori finali possono differire da quelli visti dal vivo: il raggio si ricalcola sul risultato.
        for i in note.indices where ids.contains(note[i].id) {
            note[i].stanzaID = stanza.id
            note[i].superficieID = note[i].posizione.flatMap { o in note[i].direzione.flatMap { Geometria.superficieColpita(da: o, verso: $0, in: stanza.superfici) } }
            if let t { Allineamento.muovi(&note[i], t) }
        }
        if let t {
            Allineamento.colloca(&stanza, t, come: come)
            // Anche se per caso non si è mossa, una posizione incerta resta da controllare.
            if come == .ipotizzato { for i in stanza.superfici.indices { stanza.superfici[i].provenienza = .ipotizzato }; for i in stanza.oggetti.indices { stanza.oggetti[i].provenienza = .ipotizzato } }
        }
        if !edifici[e].piani[f].stanze.flatMap(\.superfici).contains(where: { $0.tipo == .pavimento }), let q = Allineamento.quota(stanza) { edifici[e].piani[f].quota = q }
        edifici[e].piani[f].stanze.append(stanza)
        return EsitoRipresa(provvisoria: t != nil && come == .ipotizzato, oltreIlMuro: oltre)
    }
}
