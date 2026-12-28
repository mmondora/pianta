import Foundation

/// RoomPlan sposta l'origine sulla fotocamera ogni volta che inizia una stanza, anche se la sessione AR resta la stessa.
/// Osservato su iPhone: cambia solo la posizione, non l'orientamento.
/// Confrontando l'ultimo fotogramma prima e il primo dopo si ricava lo spostamento fra le due stanze.
public struct Raccordo: Sendable {
    /// Dalle coordinate attuali a quelle dell'ultima stanza salvata. Si accumula se nel mezzo una stanza è fallita.
    public private(set) var totale = Punto(0, 0, 0)
    /// Salto non trovato, oppure troppo tempo fra i due fotogrammi: la posizione va controllata a mano.
    public private(set) var incerto = false
    private var ultimo: (t: Double, p: Punto)?
    /// Direzione della fotocamera nell'ultimo fotogramma, radianti. Nil se guardava quasi in verticale.
    private var verso: Double?
    private var scadenza = 0.0
    private var lontano = false

    public struct Salto: Sendable { public let spostamento: Punto; public let intervallo: Double }

    public init() {}

    /// Le coordinate attuali sono quelle dell'ultima stanza salvata.
    public mutating func azzera() { self = Raccordo() }

    /// Da chiamare subito prima di avviare la stanza.
    /// Senza un fotogramma non si può misurare nulla.
    public mutating func inizia(_ f: (t: Double, p: Punto)?, verso v: Double? = nil) {
        verso = v; ultimo = f; scadenza = (f?.t ?? 0) + 5
        // Da vicino all'origine un azzeramento sposta di pochi centimetri: non trovarlo non è un problema.
        lontano = f.map { lunghezza($0.p) > 0.15 } ?? true
        if f == nil { incerto = true }
    }

    /// Fine dell'ascolto. L'origine si azzera sempre: se il salto non si è visto, è sfuggito.
    public mutating func termina() {
        if ultimo != nil && lontano { incerto = true }
        ultimo = nil
    }

    /// Posizione e provenienza di una stanza ripresa dopo essersi orientati a mano sulla pianta: è indicata dall'utente, non riconosciuta.
    public func colloca(su a: Ancora) -> (Trasformata, Provenienza) {
        (a.versoPianta.componi(Trasformata(x: totale.x, y: totale.y, z: totale.z)), incerto || !a.stanza.posata ? .ipotizzato : .dichiarato)
    }

    /// Posizione e provenienza della stanza nuova, a partire dalla precedente e dalle sue eventuali correzioni a mano.
    public func colloca(dopo s: Stanza) -> (Trasformata, Provenienza) {
        let t = (s.collocazione ?? .identita).componi(Trasformata(x: totale.x, y: totale.y, z: totale.z))
        let p = s.superfici.map(\.provenienza)
        // Un singolo muro corretto nello Studio non dice com'è stata posizionata la stanza.
        return (t, incerto || p.contains(.ipotizzato) ? .ipotizzato : p.contains(.dichiarato) && p.allSatisfy { $0 == .dichiarato || $0 == .confermato } ? .dichiarato : .osservato)
    }

    public var inAscolto: Bool { ultimo != nil }

    /// Restituisce il salto quando lo trova; poi smette di ascoltare fino alla stanza successiva.
    public mutating func fotogramma(t: Double, p: Punto, verso v: Double? = nil) -> Salto? {
        guard let u = ultimo, t > u.t else { return nil }
        guard t <= scadenza else { termina(); return nil }
        let dt = t - u.t, d = Punto(u.p.x - p.x, u.p.y - p.y, u.p.z - p.z)
        // Più di quanto si muova una mano, e arrivo vicino all'origine: le piccole correzioni di ARKit non contano.
        let l = lunghezza(d), arrivo = lunghezza(p)
        guard l > 0.05 + 1.5 * min(dt, 0.3), arrivo < 0.15 + 2 * dt || (l > 1 && dt < 0.1 && arrivo < 1) else { ultimo = (t, p); verso = v; return nil }
        totale = totale + d
        if dt > 0.3 { incerto = true }
        // Si compensa solo lo spostamento: se è cambiata anche la direzione, più di quanto giri una mano, la posizione non è affidabile.
        if let a = verso, let v, abs(atan2(sin(v - a), cos(v - a))) > 0.15 + 3 * dt { incerto = true }
        ultimo = nil
        return Salto(spostamento: d, intervallo: dt)
    }

    private func lunghezza(_ p: Punto) -> Double { (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() }
}
