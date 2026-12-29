import Foundation

// Unità: metri. Assi: X destra, Y alto, Z verso l'osservatore (destrorso, come ARKit).
// Le trasformate sono matrici 4x4 per colonne, dal sistema locale a quello della proprietà.

public enum Provenienza: String, Codable, Sendable {
    case osservato, dichiarato, ipotizzato, confermato, documentato, sconosciuto
}

public enum Affidabilita: String, Codable, Sendable { case alta, media, bassa }

public enum TipoSuperficie: String, Codable, Sendable {
    case muro, porta, finestra, apertura, pavimento
}

public struct Punto: Codable, Sendable, Equatable {
    public var x, y, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static func + (a: Punto, b: Punto) -> Punto { Punto(a.x + b.x, a.y + b.y, a.z + b.z) }
}

public struct Trasformata: Codable, Sendable, Equatable {
    /// 16 valori per colonne.
    public let m: [Double]

    public init?(_ m: [Double]) {
        guard m.count == 16, m.allSatisfy(\.isFinite) else { return nil }
        self.m = m
    }

    /// Rotazione attorno all'asse verticale (radianti) e traslazione.
    public init(rotazioneY a: Double = 0, x: Double = 0, y: Double = 0, z: Double = 0) {
        m = [cos(a), 0, -sin(a), 0, 0, 1, 0, 0, sin(a), 0, cos(a), 0, x, y, z, 1]
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        guard let t = Trasformata(try c.decode([Double].self)) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Servono 16 valori finiti")
        }
        self = t
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(m)
    }

    public static let identita = Trasformata()
    /// Rotazione attorno alla verticale, radianti.
    public var angoloY: Double { atan2(m[8], m[0]) }
    /// Applica la sola rotazione.
    public func ruota(_ p: Punto) -> Punto { let q = applica(p); return Punto(q.x - m[12], q.y - m[13], q.z - m[14]) }
    /// Rotazione attorno alla verticale che lascia fermo un punto.
    public static func rotazione(_ a: Double, attorno c: Punto) -> Trasformata {
        Trasformata(x: c.x, y: 0, z: c.z).componi(Trasformata(rotazioneY: a)).componi(Trasformata(x: -c.x, y: 0, z: -c.z))
    }

    public var origine: Punto { Punto(m[12], m[13], m[14]) }

    public func applica(_ p: Punto) -> Punto {
        Punto(m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12],
              m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
              m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14])
    }

    /// Vale per rotazioni e spostamenti, senza cambi di scala.
    public var inversa: Trasformata {
        let t = origine
        func q(_ i: Int) -> Double { -(m[i] * t.x + m[i + 1] * t.y + m[i + 2] * t.z) }
        return Trasformata([m[0], m[4], m[8], 0, m[1], m[5], m[9], 0, m[2], m[6], m[10], 0, q(0), q(4), q(8), 1]) ?? self
    }

    /// self · altra: applica prima `altra`, poi self.
    public func componi(_ altra: Trasformata) -> Trasformata {
        var r = [Double](repeating: 0, count: 16)
        for c in 0..<4 { for i in 0..<4 { for k in 0..<4 { r[c * 4 + i] += m[k * 4 + i] * altra.m[c * 4 + k] } } }
        return Trasformata(r) ?? self
    }
}

/// Larghezza e altezza, ciascuna facoltativa.
public struct Misure: Codable, Sendable, Equatable {
    public var larghezza, altezza: Double?
    public init(larghezza: Double? = nil, altezza: Double? = nil) { self.larghezza = larghezza; self.altezza = altezza }
}

public struct Superficie: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var tipo: TipoSuperficie
    public var genitoreID: UUID?
    /// Valori in uso per disegno, aree ed esportazioni: la misura a mano se c'è, altrimenti la scansione.
    public var larghezza: Double
    public var altezza: Double
    /// Misure della scansione, mai modificate. Assente se non è nota.
    public var scansione: Misure?
    /// Misure prese con metro o laser, o corrette nello Studio.
    public var aMano: Misure?
    public var trasformata: Trasformata
    /// Contorno locale, se diverso dal rettangolo larghezza x altezza.
    public var contorno: [Punto]
    public var affidabilita: Affidabilita
    /// Perimetrale, portante o tutti e due, se l'utente lo ha indicato. Solo per i muri.
    public var ruolo: RuoloMuro?
    /// Com'è fatta una porta o una finestra, se l'utente lo ha indicato.
    public var infisso: Infisso?
    /// Quanto è stata vista durante la ripresa. Assente se non è noto o per ciò che non è stato ripreso.
    public var vista: Vista?
    /// Riguarda esistenza e posizione; le misure hanno `scansione` e `aMano`.
    public var provenienza: Provenienza

    public init(id: UUID = UUID(), tipo: TipoSuperficie, genitoreID: UUID? = nil, larghezza: Double, altezza: Double,
                trasformata: Trasformata, contorno: [Punto] = [], affidabilita: Affidabilita = .media,
                provenienza: Provenienza = .osservato) {
        self.id = id; self.tipo = tipo; self.genitoreID = genitoreID
        self.larghezza = larghezza; self.altezza = altezza; self.trasformata = trasformata
        self.contorno = contorno; self.affidabilita = affidabilita; self.provenienza = provenienza
        if provenienza == .osservato { scansione = Misure(larghezza: larghezza, altezza: altezza) }
    }

    /// Un contorno irregolare non si può adattare a due sole misure.
    public var ridimensionabile: Bool {
        contorno.allSatisfy { abs(abs($0.x) - larghezza / 2) < 0.001 && abs(abs($0.y) - altezza / 2) < 0.001 }
    }

    /// Adatta la geometria. La base resta ferma; in larghezza si allunga in parti uguali dai due lati.
    mutating func ridimensiona(larghezza w: Double, altezza h: Double) throws {
        guard w != larghezza || h != altezza else { return }
        guard ridimensionabile else { throw ErrorePianta.nonValido("il contorno irregolare non si può ridimensionare") }
        if tipo != .pavimento { trasformata = trasformata.componi(Trasformata(y: (h - altezza) / 2)) }
        contorno = contorno.map { Punto($0.x * w / larghezza, $0.y * h / altezza, $0.z) }
        larghezza = w; altezza = h
    }

    /// Sostituisce le misure a mano. Una misura tolta fa tornare il valore della scansione, se è noto.
    public mutating func misura(_ v: Misure) throws {
        for x in [v.larghezza, v.altezza].compactMap({ $0 }) where !(x > 0 && x < 1000) { throw ErrorePianta.nonValido("misura impossibile") }
        // Senza scansione, togliere la misura lascerebbe un numero di origine ignota.
        guard v.larghezza != nil || aMano?.larghezza == nil || scansione?.larghezza != nil,
              v.altezza != nil || aMano?.altezza == nil || scansione?.altezza != nil
        else { throw ErrorePianta.nonValido("la scansione non è nota, scrivi una misura") }
        try ridimensiona(larghezza: v.larghezza ?? (aMano?.larghezza == nil ? larghezza : scansione?.larghezza ?? larghezza),
                         altezza: v.altezza ?? (aMano?.altezza == nil ? altezza : scansione?.altezza ?? altezza))
        aMano = v == Misure() ? nil : v
    }
}

public struct Oggetto: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var categoria: String
    public var dimensioni: Punto
    public var trasformata: Trasformata
    public var affidabilita: Affidabilita
    public var provenienza: Provenienza

    public init(id: UUID = UUID(), categoria: String, dimensioni: Punto, trasformata: Trasformata,
                affidabilita: Affidabilita = .media, provenienza: Provenienza = .osservato) {
        self.id = id; self.categoria = categoria; self.dimensioni = dimensioni
        self.trasformata = trasformata; self.affidabilita = affidabilita; self.provenienza = provenienza
    }
}

public struct Stanza: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var nome: String
    public var acquisita: Date
    public var superfici: [Superficie]
    public var oggetti: [Oggetto]
    /// Dalle coordinate della ripresa a quelle della proprietà. Le superfici la comprendono già. Assente se coincidono.
    public var collocazione: Trasformata?
    /// Sistema di coordinate della ripresa: le stanze con lo stesso valore sono coerenti fra loro. Assente fino al formato 3.
    public var riferimento: UUID?
    /// Vero per terrazzi e altri spazi aperti. Assente per le stanze.
    public var esterna: Bool?
    /// La stanza acquisita da cui questa è stata ricavata dividendola: ne condivide mappa AR e scansione originale. Assente se non è stata divisa.
    public var divisaDa: UUID?
    /// Quanto è stata allontanata dalle altre dando spessore a un muro, nelle coordinate della ripresa. Assente se non è successo.
    public var scostamento: Punto?

    public init(id: UUID = UUID(), nome: String, acquisita: Date, superfici: [Superficie] = [], oggetti: [Oggetto] = []) {
        self.id = id; self.nome = nome; self.acquisita = acquisita; self.superfici = superfici; self.oggetti = oggetti
    }
}

public struct Piano: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var nome: String
    /// Solo l'ordine, dal basso verso l'alto: non è il numero del piano.
    public var indice: Int
    /// Quota del pavimento rispetto all'origine della proprietà.
    public var quota: Double
    public var stanze: [Stanza]
    /// Spessori dei muri di questo piano indicati dall'utente. Assente se non ce ne sono.
    public var spessori: [SpessoreMuro]?
    /// Strati dei muri di questo piano indicati dall'utente. Assente se non ce ne sono.
    public var stratigrafie: [Stratigrafia]?
    /// Com'è fatto un tramezzo tipico di questo piano. Assente se l'utente non l'ha detto.
    public var tramezzi: Tramezzi?
    /// Com'è girato rispetto al nord. Solo nelle copie condivise: sul telefono il nord si calcola dalle letture.
    public var orientamento: Orientamento?
    /// Rispetto a quale piano l'ha messo l'utente. Assente se la posizione viene dal rilievo o dai calcoli dell'app.
    public var posto: PostoPiano?

    public init(id: UUID = UUID(), nome: String, indice: Int, quota: Double, stanze: [Stanza] = []) {
        self.id = id; self.nome = nome; self.indice = indice; self.quota = quota; self.stanze = stanze
    }
}

public struct Edificio: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var nome: String
    public var piani: [Piano]
    public init(id: UUID = UUID(), nome: String, piani: [Piano] = []) { self.id = id; self.nome = nome; self.piani = piani }
}

public struct Nota: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var creata: Date
    public var testo: String
    /// Testo prodotto dal riconoscimento vocale: resta invariato se `testo` viene corretto.
    public var trascrizioneOriginale: String?
    /// Nome del file audio in Allegati/.
    public var audio: String?
    public var stanzaID: UUID?
    public var superficieID: UUID?
    public var posizione: Punto?
    public var direzione: Punto?
    /// Il collegamento a stanza e superficie è `ipotizzato` finché l'utente non lo conferma.
    public var collegamento: Provenienza
    /// Una nota esce dal telefono solo se autorizzata.
    public var condivisibile: Bool

    public init(id: UUID = UUID(), creata: Date, testo: String, trascrizioneOriginale: String? = nil, audio: String? = nil,
                stanzaID: UUID? = nil, superficieID: UUID? = nil, posizione: Punto? = nil, direzione: Punto? = nil,
                collegamento: Provenienza = .ipotizzato, condivisibile: Bool = false) {
        self.id = id; self.creata = creata; self.testo = testo; self.trascrizioneOriginale = trascrizioneOriginale
        self.audio = audio; self.stanzaID = stanzaID; self.superficieID = superficieID
        self.posizione = posizione; self.direzione = direzione
        self.collegamento = collegamento; self.condivisibile = condivisibile
    }
}

public struct Proprieta: Codable, Sendable, Equatable, Identifiable {
    public static let versioneCorrente = 25

    public var versione: Int
    public var id: UUID
    public var nome: String
    public var dimostrativa: Bool
    /// Cambia a ogni salvataggio. Una copia esportata ricorda la revisione da cui parte.
    public var revisione: UUID
    public var modificata: Date
    public var edifici: [Edificio]
    public var note: [Nota]
    /// Misure della rete nei punti indicati. Assente se non ce ne sono mai state.
    public var wifi: [MisuraWifi]?
    /// Posizione indicata dall'utente. Assente se non ne ha mai indicati.
    public var accessPoint: [AccessPoint]?
    /// Punti GPS presi all'aperto. Assente se non ce ne sono mai stati.
    public var bandierine: [Bandierina]?
    /// Prese, interruttori, luci e altri oggetti indicati dall'utente. Assente se non ce ne sono mai stati.
    public var impianti: [Impianto]?
    /// Scale fra i piani. Assente se non ce ne sono mai state.
    public var scale: [Scala]?
    /// Letture della bussola, o nord indicato a mano. Assente se non ce ne sono mai state.
    public var nord: [LetturaNord]?
    /// Dove l'utente ha messo la casa sulla mappa. Assente se non l'ha mai fatto.
    public var sito: Sito?
    /// Contorni della proprietà e del giardino. Assente se non ce ne sono mai stati.
    public var confini: [Confine]?
    /// Quando è stata costruita, se l'utente lo sa: serve a proporre com'è fatto un muro.
    public var annoCostruzione: Int?
    /// Com'è fatto il tetto, da fuori a dentro. Assente se non è stato detto.
    public var tetto: StratiTetto?
    public static let anniPossibili = 1000...2100

    public init(id: UUID = UUID(), nome: String, dimostrativa: Bool = false, modificata: Date,
                edifici: [Edificio] = [], note: [Nota] = []) {
        versione = Self.versioneCorrente
        self.id = id; self.nome = nome; self.dimostrativa = dimostrativa; revisione = UUID()
        self.modificata = modificata; self.edifici = edifici; self.note = note
    }

    /// Un nome su una riga sola, senza spazi ai lati. Falso se è vuoto o uguale: allora non cambia niente.
    @discardableResult public mutating func rinomina(_ nuovo: String) -> Bool {
        let n = nuovo.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !n.isEmpty, n != nome else { return false }
        nome = n; return true
    }

    /// Inserisce un piano subito sopra o subito sotto quello indicato. Gli altri mantengono l'ordine.
    /// Restituisce l'identificatore del nuovo piano, o nil se il riferimento non esiste.
    public mutating func aggiungiPiano(nome: String, sopra: Bool, di riferimento: UUID) -> UUID? {
        for e in edifici.indices {
            guard let r = edifici[e].piani.first(where: { $0.id == riferimento }) else { continue }
            let i = r.indice + (sopra ? 1 : -1)
            if edifici[e].piani.contains(where: { $0.indice == i }) {
                for k in edifici[e].piani.indices {
                    if sopra, edifici[e].piani[k].indice >= i { edifici[e].piani[k].indice += 1 }
                    if !sopra, edifici[e].piani[k].indice <= i { edifici[e].piani[k].indice -= 1 }
                }
            }
            // La quota vera si legge dal pavimento della prima stanza acquisita.
            let nuovo = Piano(nome: nome, indice: i, quota: 0)
            edifici[e].piani.append(nuovo)
            return nuovo.id
        }
        return nil
    }

    public var stanze: [Stanza] { edifici.flatMap(\.piani).flatMap(\.stanze) }
}
