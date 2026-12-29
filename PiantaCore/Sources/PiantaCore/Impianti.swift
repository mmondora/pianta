import Foundation

/// Oggetto segnato dall'utente: il tipo è dichiarato. La posizione è misurata se lo si è toccato nell'immagine, altrimenti è indicata.
public struct Impianto: Codable, Sendable, Equatable, Identifiable {
    public enum Tipo: String, Codable, Sendable, CaseIterable {
        case interruttore, presa, puntoLuce, presaTV, presaRete, quadro, termostato, termosifone, acqua, sensore, telecamera, rete, altro
        case caldaia, pompaCalore, stufa, camino, scaldabagno, solareTermico, accumulo
        case pavimentoRadiante, ventilconvettore, climatizzatore, scaldasalviette
        public var nome: String {
            switch self {
            case .interruttore: "Interruttore"; case .presa: "Presa"; case .puntoLuce: "Punto luce"; case .presaTV: "Presa TV"; case .presaRete: "Presa di rete"
            case .quadro: "Quadro elettrico"; case .termostato: "Termostato"; case .termosifone: "Termosifone"; case .acqua: "Attacco acqua"; case .sensore: "Sonda o sensore"; case .telecamera: "Telecamera"; case .rete: "Computer o apparecchio in rete"; case .altro: "Altro"
            case .caldaia: "Caldaia"; case .pompaCalore: "Pompa di calore"; case .stufa: "Stufa"; case .camino: "Camino"; case .scaldabagno: "Scaldabagno"; case .solareTermico: "Solare termico"; case .accumulo: "Accumulo di acqua calda"
            case .pavimentoRadiante: "Riscaldamento a pavimento"; case .ventilconvettore: "Ventilconvettore"; case .climatizzatore: "Climatizzatore"; case .scaldasalviette: "Scaldasalviette"
            }
        }
    }
    /// Con che cosa scalda una fonte di calore. La dichiara l'utente (R55).
    public enum Energia: String, Codable, Sendable, CaseIterable {
        case gas, gasolio, pellet, legna, elettrica, pompaCalore
        public var nome: String {
            switch self { case .gas: "a gas"; case .gasolio: "a gasolio"; case .pellet: "a pellet"; case .legna: "a legna"; case .elettrica: "elettrica"; case .pompaCalore: "a pompa di calore" }
        }
    }
    public var id: UUID
    public var tipo: Tipo
    /// Assente se non serve chiederla o se l'utente non lo sa.
    public var energia: Energia?
    /// Testo libero, per esempio "comanda la luce del corridoio".
    public var nota: String?
    public var creato: Date
    public var pianoID: UUID
    /// Stanza in cui si trova; assente se è fuori da quelle rilevate.
    public var stanzaID: UUID?
    /// Stanza usata per orientarsi, quando l'oggetto è fuori da quelle rilevate: se si sposta, l'oggetto la segue.
    public var riferimentoID: UUID?
    /// Muro su cui si trova. Assente per soffitto e pavimento.
    public var superficieID: UUID?
    public var posizione: Punto
    /// Il dispositivo di Home Assistant a cui corrisponde. Assente se l'utente non l'ha indicato.
    public var casa: Abbinamento?
    /// Vero se la posizione è stata indicata sulla pianta o in 3D; assente se l'ha misurata la fotocamera.
    public var indicato: Bool?
    /// Vero finché l'altezza è solo quella abituale per il suo tipo.
    public var altezzaTipica: Bool?
    /// Vero se è stato messo sul tetto, sopra il piano `pianoID`: non sta in nessuna stanza, qualunque cosa ci sia sotto (R47).
    public var sulTetto: Bool?

    public init(id: UUID = UUID(), tipo: Tipo, nota: String? = nil, creato: Date, pianoID: UUID, stanzaID: UUID? = nil, riferimentoID: UUID? = nil, superficieID: UUID? = nil, posizione: Punto) {
        self.id = id; self.tipo = tipo; self.nota = nota; self.creato = creato; self.pianoID = pianoID
        self.stanzaID = stanzaID; self.riferimentoID = riferimentoID; self.superficieID = superficieID; self.posizione = posizione
    }
    /// Stanza con cui si muove.
    public var segue: UUID? { stanzaID ?? riferimentoID }
}

extension Piano {
    /// Stanza e muro di un punto toccato da `io`. Un oggetto su un muro divisorio è di chi lo sta guardando.
    public func appartenenza(_ p: Punto, visto io: Punto) -> (stanza: Stanza?, muro: Superficie?) {
        func vicina(_ s: Stanza) -> Bool {
            if stanza(in: p)?.id == s.id || s.distanzaMuri(p) < 0.4 { return true }
            return s.allAperto && s.lati.contains { Self.distanza(p, $0.a, $0.b) < 0.6 }
        }
        var s = stanza(misurata: p)
        if let mia = stanza(in: io), vicina(mia) { s = mia }
        var m: Superficie?, minima = 0.25
        for x in s?.superfici ?? [] where x.tipo == .muro {
            let (a, b) = Geometria.base(x), d = Self.distanza(p, a, b)
            if d < minima { minima = d; m = x }
        }
        return (s, m)
    }
    private static func distanza(_ p: Punto, _ a: Punto, _ b: Punto) -> Double {
        let dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz, t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.z - a.z) * dz) / l)) : 0
        return hypot(a.x + t * dx - p.x, a.z + t * dz - p.z)
    }
    /// Oggetti già segnati vicino a un punto, nella stessa stanza: può essere lo stesso, oppure quello accanto nella stessa placca.
    public static func vicini(a i: Impianto, fra tutti: [Impianto]) -> [Impianto] {
        func distanza(_ x: Impianto) -> Double {
            let p = x.posizione, q = i.posizione, piatta = hypot(p.x - q.x, p.z - q.z)
            // Un'altezza solo abituale non dice niente, e un punto toccato sulla pianta è meno preciso.
            let d: Double = x.altezzaTipica == true || i.altezzaTipica == true ? piatta : hypot(piatta, p.y - q.y)
            return x.indicato == true ? d * 0.6 : d
        }
        let suoi = tutti.filter { $0.id != i.id && $0.pianoID == i.pianoID && $0.stanzaID == i.stanzaID }
        return suoi.map { ($0, distanza($0)) }.filter { $0.1 < 0.3 }.sorted { $0.1 < $1.1 }.map(\.0)
    }
    /// Altezza da terra, rispetto al pavimento della stanza o a quello del piano.
    public func altezza(_ i: Impianto) -> Double {
        i.posizione.y - (stanze.first { $0.id == i.segue }.flatMap(Allineamento.quota) ?? quota)
    }
}

extension Impianto.Tipo {
    /// Come si presentano quando si sceglie: il calore a parte, chi lo fa separato da chi lo porta nelle stanze (R55).
    public enum Gruppo: String, Sendable, CaseIterable, Identifiable {
        case oggetti = "Impianti e oggetti", fonti = "Fonti di calore", scaldano = "Scaldano le stanze"
        public var id: String { rawValue }
        public var tipi: [Impianto.Tipo] { Impianto.Tipo.allCases.filter { $0.gruppo == self } }
    }
    public var gruppo: Gruppo {
        switch self {
        case .caldaia, .pompaCalore, .stufa, .camino, .scaldabagno, .solareTermico, .accumulo: .fonti
        case .termosifone, .pavimentoRadiante, .ventilconvettore, .climatizzatore, .scaldasalviette: .scaldano
        default: .oggetti
        }
    }
    /// Con che cosa può funzionare. Vuoto se il nome lo dice già.
    public var energie: [Impianto.Energia] {
        switch self {
        case .caldaia: [.gas, .gasolio, .pellet, .legna, .elettrica]
        case .stufa: [.pellet, .legna, .gas, .elettrica]
        case .camino: [.legna, .pellet, .gas]
        case .scaldabagno: [.gas, .elettrica, .pompaCalore]
        default: []
        }
    }
    /// Altezza abituale da terra, in metri. Vale solo finché non se ne conosce una vera, e lo si dice (G1).
    public var altezzaTipica: Double {
        switch self {
        case .pavimentoRadiante, .solareTermico: 0
        case .presa, .presaTV, .presaRete, .ventilconvettore: 0.3
        case .termosifone, .acqua, .stufa, .camino, .pompaCalore: 0.5
        case .rete, .accumulo: 0.8
        case .interruttore, .altro, .scaldasalviette: 1.1
        case .termostato, .sensore, .caldaia, .scaldabagno: 1.5
        case .quadro: 1.6
        case .puntoLuce: 1.9
        case .telecamera, .climatizzatore: 2.2
        }
    }
}

extension Piano {
    /// L'oggetto con questo tipo. Se la sua altezza è soltanto quella abituale, cambia con il tipo; un punto luce lontano dai muri sta al soffitto.
    /// `energia` vale solo se quel tipo può funzionare così.
    public func con(_ tipo: Impianto.Tipo, energia: Impianto.Energia? = nil, _ i: Impianto) -> Impianto {
        var i = i; i.tipo = tipo; i.energia = energia.flatMap { tipo.energie.contains($0) ? $0 : nil }
        // Sta sotto il pavimento della stanza, non su un muro.
        if tipo == .pavimentoRadiante { i.superficieID = nil }
        guard i.altezzaTipica == true else { return i }
        let s = stanze.first { $0.id == i.segue }, terra = s.flatMap(Allineamento.quota) ?? quota
        let cima = (s?.superfici ?? []).filter { $0.tipo == .muro }.map { $0.trasformata.origine.y + $0.altezza / 2 }.max()
        i.posizione.y = tipo == .puntoLuce && i.superficieID == nil && cima != nil ? cima! : min(terra + tipo.altezzaTipica, cima ?? .infinity)
        return i
    }
    /// Un oggetto indicato sulla pianta di una stanza, senza fotocamera (R41). Il dito non è preciso: vicino a un muro, o appena oltre, sta sul muro.
    public func impianto(sullaPianta p: Punto, stanza id: UUID, adesso: Date) -> Impianto? {
        guard let s = stanze.first(where: { $0.id == id }) else { return nil }
        let terra = s.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno), xs = s.superfici.flatMap(Geometria.contorno)
        // Senza pavimento rilevato vale l'ingombro dei muri.
        let x0 = xs.map(\.x).min() ?? 0, x1 = xs.map(\.x).max() ?? 0, z0 = xs.map(\.z).min() ?? 0, z1 = xs.map(\.z).max() ?? 0
        func interno(_ q: Punto) -> Bool {
            if terra.isEmpty { return q.x >= x0 && q.x <= x1 && q.z >= z0 && q.z <= z1 }
            return terra.contains { Geometria.contiene($0, q) }
        }
        /// Vero se dal muro, oltre il punto, resta più del doppio della sua distanza.
        func spazio(_ x: Double, _ z: Double) -> Bool {
            (1...16).allSatisfy { k in let r = 1 + Double(k) / 8; return interno(Punto(x + (p.x - x) * r, 0, z + (p.z - z) * r)) }
        }
        let dentro = interno(p)
        var q = p, muro: UUID?, minima = Double.infinity
        func accosta(_ a: Punto, _ b: Punto, _ id: UUID?) {
            let dx = b.x - a.x, dz = b.z - a.z, n = dx * dx + dz * dz; guard n > 0 else { return }
            let t = min(1, max(0, ((p.x - a.x) * dx + (p.z - a.z) * dz) / n)), x = a.x + t * dx, z = a.z + t * dz, d = hypot(x - p.x, z - p.z)
            // In un corridoio il centro resta il centro: sul muro si va solo da chiaramente più vicini a quello.
            if d < minima, d < 0.4, !dentro || d < 0.05 || spazio(x, z) { minima = d; q = Punto(x, p.y, z); muro = id }
        }
        for l in s.lati { accosta(l.a, l.b, s.allAperto ? nil : l.s.id) }
        // Un muro in comune può essere segnato solo nella stanza accanto: qui resta il bordo del pavimento.
        if minima == .infinity { for x in s.superfici where x.tipo == .pavimento { let c = Geometria.contorno(x); for k in c.indices { accosta(c[k], c[(k + 1) % c.count], nil) } } }
        guard dentro || minima < .infinity else { return nil }
        var i = Impianto(tipo: .altro, creato: adesso, pianoID: self.id, stanzaID: s.id, superficieID: muro, posizione: q)
        i.indicato = true; i.altezzaTipica = true
        return con(.altro, i)
    }
}

/// Dove sta il pavimento, fra le superfici orizzontali viste dal telefono.
public enum Pavimento {
    /// `certe`: quelle che il telefono riconosce come pavimento, anche davanti; vale la più estesa, a qualunque altezza si tenga il telefono, anche da seduti.
    /// `sotto`: quella in verticale sotto il telefono. Può essere un tavolo o un letto: conta solo se lontana quanto lo è di solito il pavimento, e cede appena se ne riconosce uno.
    public static func quota(telefono y: Double, certe: [(quota: Double, area: Double)], sotto: Double?) -> (quota: Double, certa: Bool)? {
        if let c = certe.filter({ (0.2...2.4).contains(y - $0.quota) && $0.area > 0.2 }).max(by: { $0.area < $1.area }) { return (c.quota, true) }
        return sotto.flatMap { (0.9...2.2).contains(y - $0) ? ($0, false) : nil }
    }
}

extension Impianto {
    /// Lo stesso oggetto, ora toccato nell'immagine: ciò che era solo indicato diventa misurato (R40). Una misura già presa non si tocca.
    public func misurato(da m: Impianto) -> Impianto {
        guard indicato == true || altezzaTipica == true else { return self }
        var r = self; r.stanzaID = m.stanzaID; r.riferimentoID = m.riferimentoID; r.superficieID = m.superficieID; r.indicato = nil; r.sulTetto = nil
        r.posizione = m.posizione; r.altezzaTipica = m.altezzaTipica
        return r
    }
}
