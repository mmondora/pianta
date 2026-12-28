import Foundation

/// Punto segnato all'aperto con il GPS. Le coordinate sono private: non entrano nelle copie condivise.
public struct Bandierina: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var nome: String
    public var creata: Date
    public var latitudine, longitudine: Double
    /// Raggio d'errore stimato, in metri.
    public var errore: Double
    /// Lo stesso punto nelle coordinate della proprietà, dalla fotocamera. Assente se in quel momento non era noto.
    public var posizione: Punto?
    /// Stanza rispetto a cui è nota la posizione: se si sposta, la bandierina la segue.
    public var stanzaID: UUID?

    public init(id: UUID = UUID(), nome: String, creata: Date, latitudine: Double, longitudine: Double, errore: Double, posizione: Punto? = nil, stanzaID: UUID? = nil) {
        self.id = id; self.nome = nome; self.creata = creata; self.latitudine = latitudine; self.longitudine = longitudine
        self.errore = errore; self.posizione = posizione; self.stanzaID = stanzaID
    }
}

/// Metri verso est e nord attorno a un punto, ellissoide WGS84. Vale per distanze di pochi chilometri.
public struct Reticolo: Sendable, Equatable {
    public let latitudine, longitudine: Double
    let mLat, mLon: Double
    public init(latitudine: Double, longitudine: Double) {
        self.latitudine = latitudine; self.longitudine = longitudine
        let f = latitudine * .pi / 180
        mLat = 111_132.92 - 559.82 * cos(2 * f) + 1.175 * cos(4 * f)
        mLon = 111_412.84 * cos(f) - 93.5 * cos(3 * f) + 0.118 * cos(5 * f)
    }
    public func metri(_ lat: Double, _ lon: Double) -> (est: Double, nord: Double) { ((lon - longitudine) * mLon, (lat - latitudine) * mLat) }
    public func gradi(est: Double, nord: Double) -> (latitudine: Double, longitudine: Double) { (latitudine + nord / mLat, longitudine + est / mLon) }
}

/// Media delle letture GPS prese da fermi, pesata con la loro precisione.
public struct MediaGPS: Sendable {
    public static let erroreMassimo = 30.0, minimoLetture = 5
    private var letture: [(lat: Double, lon: Double, errore: Double)] = []
    public init() {}
    public var quante: Int { letture.count }

    public mutating func aggiungi(latitudine: Double, longitudine: Double, errore: Double) {
        guard latitudine.isFinite, longitudine.isFinite, errore > 0, errore <= Self.erroreMassimo else { return }
        letture.append((latitudine, longitudine, errore))
    }

    /// Le letture vicine nel tempo sbagliano tutte dalla stessa parte: ripeterle non riduce l'errore dichiarato.
    public var risultato: (latitudine: Double, longitudine: Double, errore: Double)? {
        guard quante >= Self.minimoLetture else { return nil }
        let r = Reticolo(latitudine: letture[0].lat, longitudine: letture[0].lon)
        var e = 0.0, n = 0.0, w = 0.0
        for l in letture { let q = r.metri(l.lat, l.lon), k = 1 / (l.errore * l.errore); e += k * q.est; n += k * q.nord; w += k }
        e /= w; n /= w
        let sparse = (letture.reduce(0) { let q = r.metri($1.lat, $1.lon); return $0 + pow(q.est - e, 2) + pow(q.nord - n, 2) } / Double(quante)).squareRoot()
        let g = r.gradi(est: e, nord: n)
        return (g.latitudine, g.longitudine, max(letture.map(\.errore).sorted()[quante / 2], sparse))
    }
}

/// Dove si trova la casa e com'è girata, ricavato dalle bandierine di cui si conosce anche la posizione in pianta.
public struct Georeferenza: Sendable {
    private let reticolo: Reticolo
    /// Solo per disegnare sopra una mappa: nei file esportati e nei confronti con il GPS resta 1.
    private var scala = 1.0
    let c, s: Double
    private let x0, y0, e0, n0: Double
    /// Incertezza dell'orientamento, radianti: dipende da quanto le bandierine sono precise e lontane tra loro.
    public let erroreAngolo: Double
    /// Metri fra il GPS di ogni bandierina e il punto calcolato.
    public let scarti: [UUID: Double]

    /// Nil con meno di due bandierine utili o se l'orientamento sarebbe casuale.
    public init?(_ b: [Bandierina]) {
        let u = b.compactMap { f in f.posizione.map { (f, $0) } }
        guard u.count >= 2 else { return nil }
        let r = Reticolo(latitudine: u[0].0.latitudine, longitudine: u[0].0.longitudine)
        // La pianta ha Z verso il basso: y = -z la rende destrorsa come est e nord.
        let p = u.map { (f, q) in let g = r.metri(f.latitudine, f.longitudine), e = max(f.errore, 0.5); return (id: f.id, x: q.x, y: -q.z, e: g.est, n: g.nord, w: 1 / (e * e)) }
        let w = p.reduce(0) { $0 + $1.w }
        func media(_ f: KeyPath<(id: UUID, x: Double, y: Double, e: Double, n: Double, w: Double), Double>) -> Double { p.reduce(0) { $0 + $1.w * $1[keyPath: f] } / w }
        let x0 = media(\.x), y0 = media(\.y), e0 = media(\.e), n0 = media(\.n)
        var a = 0.0, k = 0.0, leva = 0.0
        for q in p {
            let x = q.x - x0, y = q.y - y0, e = q.e - e0, n = q.n - n0
            a += q.w * (x * n - y * e); k += q.w * (x * e + y * n); leva += q.w * (x * x + y * y)
        }
        guard leva > 0, 1 / leva.squareRoot() < .pi / 4, hypot(a, k) > 0 else { return nil }
        let t = atan2(a, k), c = cos(t), s = sin(t)
        reticolo = r; self.c = c; self.s = s; self.x0 = x0; self.y0 = y0; self.e0 = e0; self.n0 = n0
        let scarti = p.map { q in
            let x = q.x - x0, y = q.y - y0
            return (q.id, hypot(c * x - s * y + e0 - q.e, s * x + c * y + n0 - q.n))
        }
        self.scarti = Dictionary(scarti, uniquingKeysWith: { a, _ in a })
        // Se le bandierine non tornano fra loro, l'errore vero è più grande di quello dichiarato dal GPS.
        let chi = zip(p, scarti).reduce(0) { $0 + $1.0.w * $1.1.1 * $1.1.1 } / Double(2 * p.count - 3)
        erroreAngolo = min(.pi, max(1, chi.squareRoot()) / leva.squareRoot())
    }

    init(reticolo: Reticolo, centro p: Punto, angolo t: Double, errore: Double, scarti: [UUID: Double]) {
        self.reticolo = reticolo; c = cos(t); s = sin(t); x0 = p.x; y0 = -p.z; e0 = 0; n0 = 0; erroreAngolo = errore; self.scarti = scarti
    }

    func ingrandita(_ k: Double) -> Georeferenza { var g = self; g.scala = k; return g }

    /// Metri a est e a sud di un altro punto della Terra, nei versi della pianta con il nord in alto.
    public func metri(_ p: Punto, da r: Reticolo) -> Punto { let q = coordinate(p), m = r.metri(q.latitudine, q.longitudine); return Punto(m.est, p.y, -m.nord) }

    public func coordinate(_ p: Punto) -> (latitudine: Double, longitudine: Double) {
        let x = (p.x - x0) * scala, y = (-p.z - y0) * scala
        return reticolo.gradi(est: c * x - s * y + e0, nord: s * x + c * y + n0)
    }
}

extension Proprieta {
    /// Legate a una stanza la cui posizione è certa: una provvisoria girerebbe la casa a caso.
    public var bandierineUtili: [Bandierina] {
        let certe = Set(stanze.filter(\.posata).map(\.id))
        return (bandierine ?? []).filter { b in b.posizione != nil && b.stanzaID.map(certe.contains) ?? false }
    }
    /// Vince la casa messa a mano sulla mappa; altrimenti la situano le bandierine.
    public var georeferenza: Georeferenza? {
        if let s = sito { return Georeferenza(s, gradi: pianoDelSito.flatMap { nord(su: $0.id) }.flatMap { $0.fonte == .aMano && $0.suo ? $0.gradi : nil } ?? s.gradi, bandierine: bandierineUtili) }
        return Georeferenza(bandierineUtili)
    }
    /// Per disegnare la casa sopra una mappa, grande come l'ha voluta l'utente.
    public var georeferenzaDisegnata: Georeferenza? { georeferenza?.ingrandita(sito?.scala ?? 1) }
}

extension Stanza {
    /// Terrazzo, veranda aperta o cortile: solo il contorno del pavimento, segnato angolo per angolo.
    public var allAperto: Bool { esterna == true }

    /// Gli angoli vanno dati in ordine lungo il bordo.
    public static func esterna(nome: String, angoli p: [Punto], adesso: Date) throws -> Stanza {
        guard p.count >= 3 else { throw ErrorePianta.nonValido("servono almeno tre angoli") }
        guard !Geometria.siIncrocia(p) else { throw ErrorePianta.nonValido("i lati si incrociano, segna gli angoli in ordine lungo il bordo") }
        guard Geometria.area(p) >= 0.5 else { throw ErrorePianta.nonValido("area troppo piccola") }
        let pavimento = Superficie.pavimento(p, provenienza: .osservato)
        var r = Stanza(nome: nome, acquisita: adesso, superfici: [pavimento]); r.esterna = true
        return r
    }
    /// I lati da allineare: i muri o, all'aperto, il bordo del pavimento.
    var lati: [(s: Superficie, a: Punto, b: Punto)] {
        guard allAperto else { return superfici.filter { $0.tipo == .muro }.map { let (a, b) = Geometria.base($0); return ($0, a, b) } }
        return superfici.filter { $0.tipo == .pavimento }.flatMap { s in let p = Geometria.contorno(s); return p.indices.map { (s, p[$0], p[($0 + 1) % p.count]) } }
    }
    fileprivate static func lato(_ p: [Punto], _ i: Int) -> Double { let q = p[(i + 1) % p.count]; return hypot(q.x - p[i].x, q.z - p[i].z) }
}

extension Superficie {
    /// Pavimento orizzontale con questo contorno, in coordinate della proprietà.
    static func pavimento(_ p: [Punto], provenienza: Provenienza) -> Superficie {
        // Larghezza e profondità si misurano lungo il lato più lungo.
        let i = p.indices.max { a, b in Stanza.lato(p, a) < Stanza.lato(p, b) }!, q = p[(i + 1) % p.count]
        let giro = atan2(-(q.z - p[i].z), q.x - p[i].x), c = cos(giro), s = sin(giro)
        let u = p.map { $0.x * c - $0.z * s }, v = p.map { $0.x * s + $0.z * c }
        let um = (u.min()! + u.max()!) / 2, vm = (v.min()! + v.max()!) / 2, y = p.reduce(0) { $0 + $1.y } / Double(p.count)
        // Piano locale XY steso sull'orizzontale: X lungo il lato, Y verso l'alto della pianta, Z in alto.
        let t = Trasformata([c, 0, -s, 0, -s, 0, -c, 0, 0, 1, 0, 0, um * c + vm * s, y, -um * s + vm * c, 1])!
        return Superficie(tipo: .pavimento, larghezza: u.max()! - u.min()!, altezza: v.max()! - v.min()!, trasformata: t,
                                   contorno: zip(u, v).map { Punto($0 - um, vm - $1, 0) }, provenienza: provenienza)
    }
}

extension Geometria {
    /// Vero se due lati non consecutivi del poligono si toccano, in pianta.
    public static func siIncrocia(_ p: [Punto]) -> Bool {
        func verso(_ a: Punto, _ b: Punto, _ c: Punto) -> Double { (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x) }
        let n = p.count
        for i in 0..<n { for j in i + 1..<n where j != i + 1 && (j + 1) % n != i {
            let a = p[i], b = p[(i + 1) % n], c = p[j], d = p[(j + 1) % n]
            let ab = max(hypot(b.x - a.x, b.z - a.z), 1e-9)
            // Due lati sulla stessa retta, come ai fianchi di un ambiente rientrante, si toccano solo se si accavallano.
            if abs(verso(a, b, c)) / ab < 1e-5, abs(verso(a, b, d)) / ab < 1e-5 {
                let t = [c, d].map { (($0.x - a.x) * (b.x - a.x) + ($0.z - a.z) * (b.z - a.z)) / ab }
                if t.max()! >= 0, t.min()! <= ab { return true }
                continue
            }
            if verso(a, b, c) * verso(a, b, d) <= 0 && verso(c, d, a) * verso(c, d, b) <= 0 { return true }
        } }
        return false
    }
}

/// Un muro intero visto da dove si trova l'utente: bastano i suoi due angoli per sapere posizione e direzione.
public struct MuroDavanti: Sendable, Equatable {
    public let stanzaID: UUID
    public let nome: String
    public let qui, sinistra, destra: Punto
    public var lunghezza: Double { hypot(destra.x - sinistra.x, destra.z - sinistra.z) }
    /// Con pochi centimetri d'errore su un muro corto la direzione sbaglia di gradi.
    public static let minimo = 1.2

    /// I muri fra cui scegliere, dal più adatto. In una stanza: prima quelli con un angolo vero alle due estremità, poi i più vicini.
    /// All'aperto: prima i lati dell'area in corso. I muri delle stanze da fuori non si propongono: la facciata non coincide con la faccia misurata.
    public static func scelte(da p: Punto, in piano: Piano, inCorso: UUID? = nil) -> [MuroDavanti] {
        let qui = piano.stanza(in: p), corso = piano.stanze.filter { $0.id == inCorso }
        if let qui, !qui.allAperto { return scelte(da: p, fra: [qui], interi: true) }
        // Un tocco poco preciso, o una stanza senza pavimento rilevato: vale la stanza accanto.
        let vicine = piano.stanze.filter { s in s.id != inCorso && !s.allAperto && s.distanzaMuri(p) < (s.superfici.contains { $0.tipo == .pavimento } ? 0.7 : 5) }
        let aperte = piano.stanze.filter { $0.allAperto }
        return scelte(da: p, fra: corso, interi: false) + scelte(da: p, fra: aperte, interi: false) + scelte(da: p, fra: vicine, interi: true)
    }

    private static func scelte(da p: Punto, fra dentro: [Stanza], interi: Bool) -> [MuroDavanti] {
        var r: [(m: MuroDavanti, veri: Bool, d: Double)] = []
        for s in dentro {
            let lati = s.lati
            for (i, l) in lati.enumerated() {
                let dx = l.b.x - l.a.x, dz = l.b.z - l.a.z, n = hypot(dx, dz)
                guard n >= minimo else { continue }
                // Da che parte del muro si è: decide quale estremità è a sinistra.
                let lato = dx * (p.z - l.a.z) - dz * (p.x - l.a.x)
                guard abs(lato) / n > 0.05 else { continue }
                let (sx, dst) = lato > 0 ? (l.a, l.b) : (l.b, l.a)
                func angolo(_ q: Punto) -> Bool {
                    lati.indices.contains { j in
                        guard j != i else { return false }
                        let o = lati[j], ox = o.b.x - o.a.x, oz = o.b.z - o.a.z, m = hypot(ox, oz)
                        guard m > 0.2, abs(dx * oz - dz * ox) / (n * m) > 0.5 else { return false }
                        return min(hypot(o.a.x - q.x, o.a.z - q.z), hypot(o.b.x - q.x, o.b.z - q.z)) < 0.25
                    }
                }
                let t = min(1, max(0, ((p.x - l.a.x) * dx + (p.z - l.a.z) * dz) / (n * n)))
                r.append((MuroDavanti(stanzaID: s.id, nome: s.nome, qui: p, sinistra: sx, destra: dst), angolo(l.a) && angolo(l.b), hypot(l.a.x + t * dx - p.x, l.a.z + t * dz - p.z)))
            }
        }
        return r.sorted { interi && $0.veri != $1.veri ? $0.veri : $0.d < $1.d }.map(\.m)
    }

    public enum Esito: Sendable, Equatable { case orientata(Trasformata), lunghezza(Double), scambiati }

    /// Dalla ripresa alla pianta. `sx` e `dx` sono gli angoli mirati, a qualsiasi altezza; `pavimento` è la sua quota nella ripresa.
    public func orienta(sinistra sx: Punto, destra dx: Punto, pavimento: Double, fotocamera f: Punto) -> Esito {
        let d = hypot(dx.x - sx.x, dx.z - sx.z), l = lunghezza
        guard d > 0.5, abs(d - l) <= max(0.25, 0.08 * l) else { return .lunghezza(d) }
        // Chi mira sta davanti al muro: dalla parte opposta gli angoli sono stati scambiati.
        guard (dx.x - sx.x) * (f.z - sx.z) - (dx.z - sx.z) * (f.x - sx.x) > 0 else { return .scambiati }
        let giro = Trasformata(rotazioneY: atan2(dx.z - sx.z, dx.x - sx.x) - atan2(destra.z - sinistra.z, destra.x - sinistra.x))
        let m = giro.applica(Punto((sx.x + dx.x) / 2, pavimento, (sx.z + dx.z) / 2))
        return .orientata(Trasformata(x: (sinistra.x + destra.x) / 2 - m.x, y: (sinistra.y + destra.y) / 2 - m.y, z: (sinistra.z + destra.z) / 2 - m.z).componi(giro))
    }
}

extension Stanza {
    /// I lati già segnati di un'area non finita, per disegnarla e per riorientarsi.
    public static func inCorso(_ p: [Punto], id: UUID) -> Stanza? {
        let lati = zip(p, p.dropFirst()).compactMap { a, b -> Superficie? in
            let l = hypot(b.x - a.x, b.z - a.z)
            guard l > 0.05 else { return nil }
            return Superficie(tipo: .muro, larghezza: l, altezza: 0.01, trasformata: Trasformata(rotazioneY: -atan2(b.z - a.z, b.x - a.x), x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + 0.005, z: (a.z + b.z) / 2))
        }
        return lati.isEmpty ? nil : Stanza(id: id, nome: "Area in corso", acquisita: .distantPast, superfici: lati)
    }
}
