import Foundation

/// Quanto di una superficie è stato visto durante la ripresa. Assente se non è noto.
public struct Vista: Codable, Sendable, Equatable {
    /// `coperta`: visto tutto ciò che si poteva, ma una parte sta dietro un mobile.
    public enum Esito: String, Codable, Sendable { case intera, coperta, parziale, mai }
    /// `profondita`: il sensore ha misurato punti lì. `inquadratura`: la fotocamera era rivolta lì, senza conferma del sensore.
    public enum Metodo: String, Codable, Sendable { case profondita, inquadratura }
    public var esito: Esito
    public var metodo: Metodo
    public init(esito: Esito, metodo: Metodo) { self.esito = esito; self.metodo = metodo }
}

/// Un pezzo non ancora visto, o un lato della stanza dove non è stata riconosciuta una parete.
public struct Zona: Sendable, Equatable {
    public enum Tipo: Sendable { case parete, pavimento, vuoto }
    public enum Parte: Sendable { case alta, bassa }
    public let tipo: Tipo
    public let superficieID: UUID?
    public let centro: Punto
    /// m².
    public let area: Double
    public let parte: Parte?
}

/// Ciò che la ripresa ha visto, a cubetti nello spazio: resta valido anche se RoomPlan intanto corregge i muri.
/// Le coordinate sono quelle della ripresa: a ogni stanza si ricomincia.
public struct Copertura: Sendable {
    static let passo = 0.15, tassello = 0.4
    /// Oltre, il LiDAR non è affidabile.
    public static let portata = 5.0
    /// Sotto quest'area un buco non merita di essere segnalato.
    static let trascurabile = 0.35

    private struct Cella: Hashable { let x, y, z: Int32 }
    private var toccate: Set<Cella> = [], viste: Set<Cella> = []
    /// Vale il sensore appena dà dati: le inquadrature senza conferma non si contano più.
    public private(set) var metodo = Vista.Metodo.inquadratura

    public init() {}
    public var vuota: Bool { toccate.isEmpty }

    private static func cella(_ p: Punto) -> Cella? {
        guard [p.x, p.y, p.z].allSatisfy({ $0.isFinite && abs($0) < 1000 }) else { return nil }
        return Cella(x: Int32((p.x / passo).rounded(.down)), y: Int32((p.y / passo).rounded(.down)), z: Int32((p.z / passo).rounded(.down)))
    }

    private mutating func segna(_ punti: [Punto]) {
        for p in punti {
            guard let c = Self.cella(p), toccate.insert(c).inserted else { continue }
            // Anche i cubetti accanto: muri e punti misurati non coincidono al centimetro.
            for i in Int32(-1)...1 { for j in Int32(-1)...1 { for k in Int32(-1)...1 { viste.insert(Cella(x: c.x + i, y: c.y + j, z: c.z + k)) } } }
        }
    }

    /// Punti misurati dal sensore di profondità.
    public mutating func misurati(_ punti: [Punto]) {
        guard !punti.isEmpty else { return }
        if metodo == .inquadratura { self = Copertura(); metodo = .profondita }
        segna(punti)
    }

    /// Senza sensore: segna dove cadono i raggi della fotocamera sulle superfici riconosciute, fermandosi ai mobili.
    public mutating func inquadrati(da o: Punto, verso raggi: [Punto], superfici: [Superficie], oggetti: [Oggetto]) {
        guard metodo == .inquadratura else { return }
        segna(raggi.compactMap { d in
            let l = (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot(); guard l > 1e-9 else { return nil }
            let u = Punto(d.x / l, d.y / l, d.z / l)
            var t = Self.portata, colpo: Punto?
            for s in superfici where s.tipo == .muro || s.tipo == .pavimento {
                let m = s.trasformata.inversa, a = m.applica(o), v = m.ruota(u)
                // Di striscio non si misura nulla.
                guard abs(v.z) > 1e-6, case let k = -a.z / v.z, k > 0.05, k < t, case let q = Punto(a.x + v.x * k, a.y + v.y * k, 0), Self.dentro(s, q) else { continue }
                // Attraverso un'apertura si vede oltre.
                if s.tipo == .muro, superfici.contains(where: { $0.tipo == .apertura && $0.contiene(s.trasformata.applica(q)) }) { continue }
                t = k; colpo = abs(v.z) > 0.26 ? s.trasformata.applica(q) : nil
            }
            for x in oggetti where Self.colpisce(x, da: o, verso: u, entro: t) { return nil }
            return colpo
        })
    }

    static func dentro(_ s: Superficie, _ q: Punto) -> Bool {
        guard abs(q.x) <= s.larghezza / 2 + 1e-9, abs(q.y) <= s.altezza / 2 + 1e-9 else { return s.contorno.count >= 3 && Geometria.contiene(s.contorno.map { Punto($0.x, 0, $0.y) }, Punto(q.x, 0, q.y)) }
        return s.contorno.count < 3 || Geometria.contiene(s.contorno.map { Punto($0.x, 0, $0.y) }, Punto(q.x, 0, q.y))
    }

    private static func colpisce(_ x: Oggetto, da o: Punto, verso u: Punto, entro t: Double) -> Bool {
        let m = x.trasformata.inversa, a = m.applica(o), v = m.ruota(u)
        var da = 0.0, fino = t
        for (p, d, l) in [(a.x, v.x, x.dimensioni.x / 2), (a.y, v.y, x.dimensioni.y / 2), (a.z, v.z, x.dimensioni.z / 2)] {
            if abs(d) < 1e-9 { if abs(p) > l { return false }; continue }
            let k = [(-l - p) / d, (l - p) / d].sorted()
            da = max(da, k[0]); fino = min(fino, k[1])
        }
        return da < fino && da < t - 0.05
    }

    /// I pezzi non visti di una superficie e il giudizio complessivo.
    public func esamina(_ s: Superficie, superfici: [Superficie], oggetti: [Oggetto]) -> (zone: [Zona], esito: Vista.Esito) {
        let n = max(1, Int((s.larghezza / Self.tassello).rounded())), m = max(1, Int((s.altezza / Self.tassello).rounded()))
        let w = s.larghezza / Double(n), h = s.altezza / Double(m)
        let raggio = hypot(s.larghezza, s.altezza) / 2, centro = s.trasformata.origine
        func vicino(_ c: Punto, _ r: Double) -> Bool { let d = Punto(c.x - centro.x, c.y - centro.y, c.z - centro.z); return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot() <= raggio + r }
        let aperture = s.tipo != .muro ? [] : superfici.filter { $0.tipo != .muro && $0.tipo != .pavimento && vicino($0.trasformata.origine, hypot($0.larghezza, $0.altezza) / 2 + 0.3) }.map { (inversa: $0.trasformata.inversa, x: $0.larghezza / 2, y: $0.altezza / 2) }
        let mobili = oggetti.map(Scatola.init).filter { vicino($0.centro, $0.raggio + Self.accostato) }
        let versi = Self.interno(s, superfici).map { s.trasformata.ruota(Punto(0, 0, $0 * Self.accostato)) }
        var manca = Set<Int>(), punti: [Int: Punto] = [:], visti = 0, coperti = 0
        for j in 0..<m { for i in 0..<n {
            let q = Punto(-s.larghezza / 2 + (Double(i) + 0.5) * w, -s.altezza / 2 + (Double(j) + 0.5) * h, 0)
            guard Self.dentro(s, q) else { continue }
            let p = s.trasformata.applica(q)
            // Vetri, porte e passaggi non si misurano: il sensore li attraversa.
            if aperture.contains(where: { let q = $0.inversa.applica(p); return abs(q.z) < 0.3 && abs(q.x) <= $0.x && abs(q.y) <= $0.y }) { continue }
            if let c = Self.cella(p), viste.contains(c) { visti += 1 }
            else if mobili.contains(where: { m in versi.contains { m.tocca(p, $0) } }) { coperti += 1 }
            else { manca.insert(j * n + i); punti[j * n + i] = p }
        } }
        var zone: [Zona] = [], piccole: [Zona] = []
        while let primo = manca.min() {
            // Un gruppo di tasselli vicini è un solo pezzo da inquadrare.
            var gruppo = [primo], k = 0; manca.remove(primo)
            while k < gruppo.count {
                let g = gruppo[k], i = g % n; k += 1
                for (v, ok) in [(g - 1, i > 0), (g + 1, i < n - 1), (g - n, true), (g + n, true)] where ok && manca.remove(v) != nil { gruppo.append(v) }
            }
            let area = Double(gruppo.count) * w * h
            let t = Double(gruppo.count), c = gruppo.map { punti[$0]! }.reduce(Punto(0, 0, 0)) { Punto($0.x + $1.x / t, $0.y + $1.y / t, $0.z + $1.z / t) }
            let righe = gruppo.map { $0 / n }, parte: Zona.Parte? = s.tipo == .pavimento || m < 3 ? nil : righe.min()! >= m / 2 ? .alta : righe.max()! < (m + 1) / 2 ? .bassa : nil
            // Il centro di un pezzo ad anello può cadere dove si è già visto: si mira il tassello più vicino.
            func distanza(_ p: Punto) -> Double { let d = Punto(p.x - c.x, p.y - c.y, p.z - c.z); return d.x * d.x + d.y * d.y + d.z * d.z }
            let mira = gruppo.map { punti[$0]! }.min { distanza($0) < distanza($1) }!
            let z = Zona(tipo: s.tipo == .pavimento ? .pavimento : .parete, superficieID: s.id, centro: mira, area: area, parte: parte)
            if area >= Self.trascurabile { zone.append(z) } else { piccole.append(z) }
        }
        // Mai vista e senza mobili davanti: resta da inquadrare anche se è piccola.
        if visti == 0, coperti == 0, zone.isEmpty, let z = piccole.max(by: { $0.area < $1.area }) { zone.append(z) }
        return (zone, visti == 0 && !zone.isEmpty ? .mai : !zone.isEmpty ? .parziale : coperti > 0 ? .coperta : .intera)
    }

    /// Un mobile con la trasformata inversa già pronta: si confronta con centinaia di tasselli.
    private struct Scatola {
        let inversa: Trasformata, x, y, z, raggio: Double, centro: Punto
        init(_ o: Oggetto) {
            inversa = o.trasformata.inversa; x = o.dimensioni.x / 2 + 0.05; y = o.dimensioni.y / 2 + 0.05; z = o.dimensioni.z / 2 + 0.05
            raggio = (x * x + y * y + z * z).squareRoot(); centro = o.trasformata.origine
        }
        /// Vero se il tratto da `p` lungo `v` (metri) tocca il mobile.
        func tocca(_ p: Punto, _ v: Punto) -> Bool {
            let a = inversa.applica(p), d = inversa.ruota(v); var da = 0.0, fino = 1.0
            for (q, k, l) in [(a.x, d.x, x), (a.y, d.y, y), (a.z, d.z, z)] {
                if abs(k) < 1e-9 { if abs(q) > l { return false }; continue }
                let t0 = (-l - q) / k, t1 = (l - q) / k
                da = max(da, min(t0, t1)); fino = min(fino, max(t0, t1))
            }
            return da <= fino
        }
    }
    /// Quanto può distare un mobile accostato. Oltre, nello spazio che resta si vede il muro.
    static let accostato = 0.35

    /// Da che parte della superficie sta la stanza: +1 o -1 lungo Z locale, tutte e due se non si sa.
    private static func interno(_ s: Superficie, _ superfici: [Superficie]) -> [Double] {
        guard s.tipo == .muro else { return [s.trasformata.ruota(Punto(0, 0, 1)).y >= 0 ? 1 : -1] }
        let pavimenti = superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno)
        let lati = [1.0, -1].filter { l in let q = s.trasformata.applica(Punto(0, 0, l * 0.3)); return pavimenti.contains { Geometria.contiene($0, q) } }
        return lati.isEmpty ? [1, -1] : lati
    }

    /// Tutto ciò che resta da vedere in una stanza, compresi i lati in cui non c'è ancora una parete.
    public func mancanti(superfici: [Superficie], oggetti: [Oggetto]) -> (zone: [Zona], esiti: [UUID: Vista.Esito], vuoti: [[Punto]]) {
        var zone: [Zona] = [], esiti: [UUID: Vista.Esito] = [:]
        for s in superfici where s.tipo == .muro || s.tipo == .pavimento { let r = esamina(s, superfici: superfici, oggetti: oggetti); zone += r.zone; esiti[s.id] = r.esito }
        let st = Stanza(nome: "", acquisita: Date(timeIntervalSince1970: 0), superfici: superfici), senza = !superfici.contains { $0.tipo == .pavimento }
        let vuoti = (senza ? Self.latiAperti(superfici) : Piano(nome: "", indice: 0, quota: 0, stanze: [st]).paretiMancanti(st)).filter { hypot($0[1].x - $0[0].x, $0[1].z - $0[0].z) >= 0.8 }
        for v in vuoti { zone.append(Zona(tipo: .vuoto, superficieID: nil, centro: Punto((v[0].x + v[1].x) / 2, v[0].y + 1.3, (v[0].z + v[1].z) / 2), area: hypot(v[1].x - v[0].x, v[1].z - v[0].z) * 2.5, parte: nil)) }
        return (zone, esiti, vuoti)
    }

    /// Senza pavimento il bordo non si conosce: si uniscono le estremità di muri diversi rimaste libere.
    static func latiAperti(_ superfici: [Superficie]) -> [[Punto]] {
        let muri = superfici.filter { $0.tipo == .muro }.map(Geometria.base)
        var libere = muri.indices.flatMap { i in [muri[i].0, muri[i].1].filter { p in !muri.indices.contains { $0 != i && Divisione.distanza(p, muri[$0].0, muri[$0].1) < 0.5 } }.map { (muro: i, p: $0) } }
        var r: [[Punto]] = []
        while let a = libere.popLast() {
            func d(_ q: Punto) -> Double { hypot(q.x - a.p.x, q.z - a.p.z) }
            guard let k = libere.indices.filter({ libere[$0].muro != a.muro }).min(by: { d(libere[$0].p) < d(libere[$1].p) }) else { continue }
            r.append([a.p, libere.remove(at: k).p])
        }
        return r
    }

    /// Scrive su ogni superficie della stanza quanto è stata vista. Senza nemmeno un dato non si dice nulla.
    public func annota(_ st: inout Stanza) {
        guard !vuota else { return }
        let e = mancanti(superfici: st.superfici, oggetti: st.oggetti).esiti
        for i in st.superfici.indices { if let x = e[st.superfici[i].id] { st.superfici[i].vista = Vista(esito: x, metodo: metodo) } }
    }
}

extension Superficie {
    /// Vero se un punto, a meno dello spessore di un muro, cade in questa superficie.
    func contiene(_ p: Punto) -> Bool { let q = trasformata.inversa.applica(p); return abs(q.z) < 0.3 && abs(q.x) <= larghezza / 2 && abs(q.y) <= altezza / 2 }
}

/// Dice che cosa inquadrare adesso. Tiene lo stesso bersaglio finché non è stato visto e rinuncia a ciò che non si riesce a vedere.
public struct Guida: Sendable {
    public enum Azione: Sendable, Equatable { case voltati, destra, sinistra, alza, abbassa, avvicinati, fermo }
    public struct Consiglio: Sendable, Equatable { public let azione: Azione; public let zona: Zona }
    private var bersaglio: Punto?, da: Double?, area = 0.0, saltati: [(centro: Punto, dove: Punto)] = []
    /// Dopo tanti secondi con il bersaglio al centro, qualcosa lo nasconde.
    static let pazienza = 6.0

    public init() {}
    /// L'utente vuole riprovare: si ripropone tutto.
    public mutating func riprova() { self = Guida() }

    private static func distanza(_ a: Punto, _ b: Punto) -> Double { let d = Punto(a.x - b.x, a.y - b.y, a.z - b.z); return (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot() }

    /// `verso`: dove guarda la fotocamera. Nil se non resta nulla da vedere, o nulla che si riesca a vedere.
    public mutating func aggiorna(t: Double, camera o: Punto, verso f: Punto, zone: [Zona]) -> Consiglio? {
        // Da un altro punto ciò che era nascosto può vedersi.
        saltati.removeAll { Self.distanza($0.dove, o) > 1 }
        let utili = zone.filter { z in !saltati.contains { Self.distanza($0.centro, z.centro) < 0.6 } }
        func angoli(_ z: Zona) -> (lato: Double, alto: Double, l: Double) {
            let d = Punto(z.centro.x - o.x, z.centro.y - o.y, z.centro.z - o.z), a = atan2(f.x * d.z - f.z * d.x, f.x * d.x + f.z * d.z)
            return (a, atan2(d.y, hypot(d.x, d.z)) - atan2(f.y, hypot(f.x, f.z)), Self.distanza(o, z.centro))
        }
        // Il più comodo: poco da girare, vicino e grande.
        func fatica(_ z: Zona) -> Double { let a = angoli(z); return abs(a.lato) + abs(a.alto) + a.l * 0.15 - min(z.area, 4) * 0.1 }
        let prima = bersaglio.flatMap { b in utili.filter { Self.distanza($0.centro, b) < 0.8 }.min { Self.distanza($0.centro, b) < Self.distanza($1.centro, b) } }
        guard let z = prima ?? utili.min(by: { fatica($0) < fatica($1) }) else { bersaglio = nil; da = nil; return nil }
        if prima == nil { da = nil }
        bersaglio = z.centro
        let a = angoli(z), g = Double.pi / 180
        let azione: Azione = abs(a.lato) > 120 * g && a.l > 0.5 ? .voltati : abs(a.lato) > 20 * g && a.l > 0.5 ? (a.lato > 0 ? .destra : .sinistra) : a.alto > 22 * g ? .alza : a.alto < -22 * g ? .abbassa : a.l > 4.5 ? .avvicinati : .fermo
        guard azione == .fermo else { da = nil; return Consiglio(azione: azione, zona: z) }
        // Finché il pezzo si riduce la ripresa sta avanzando.
        if da == nil || z.area < area - 0.05 { da = t; area = z.area }
        if t - da! > Self.pazienza { saltati.append((z.centro, o)); bersaglio = nil; da = nil; return aggiorna(t: t, camera: o, verso: f, zone: zone) }
        return Consiglio(azione: .fermo, zona: z)
    }
}
