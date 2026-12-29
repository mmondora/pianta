import Foundation

/// A quale dispositivo di Home Assistant corrisponde un oggetto segnato in casa. Solo il riferimento: le misure restano là.
public struct Abbinamento: Codable, Sendable, Equatable {
    /// Identificatore del dispositivo, oppure «entita:…» per un comando che non ha un dispositivo suo.
    public var id: String
    public var nome: String
    public init(id: String, nome: String) { self.id = id; self.nome = nome }
}

/// L'elenco dei dispositivi di Home Assistant, preparato dal Mac: il telefono non conosce né l'indirizzo né la chiave.
public struct CasaConnessa: Codable, Sendable, Equatable {
    public struct Dispositivo: Codable, Sendable, Equatable, Identifiable {
        public let id, nome: String
        /// Stanza indicata in Home Assistant.
        public let area: String?
        public let modello: String?
        /// Che cosa misura o comanda, con i nomi di Home Assistant: «temperature», «light», «climate»…
        public let classi: [String]
        /// Per riconoscerlo (R43), in parole preparate dal Mac: l'altro nome con cui lo si può conoscere, che cos'è, che cosa fa, quanto segnava quando l'elenco è stato fatto.
        public var alias, piano, marca, cosa, gruppo, fa, adesso: String?
        /// Le stanze del rilievo in cui sta, secondo Home Assistant.
        public var stanze: [UUID]?
        public init(id: String, nome: String, area: String? = nil, modello: String? = nil, classi: [String]) { self.id = id; self.nome = nome; self.area = area; self.modello = modello; self.classi = classi }

        /// Le sue stanze che nel rilievo ci sono ancora. `nil`: non si sa, e vale il nome dell'area.
        func stanze(note: [UUID: String]?) -> [UUID]? {
            guard let stanze, !stanze.isEmpty, let note else { return stanze }
            let v = stanze.filter { note[$0] != nil }; return v.isEmpty ? nil : v
        }
        /// Risulta in un'altra stanza, che nel rilievo c'è: prima di segnarlo qui lo si chiede.
        public func altrove(da stanza: UUID?, note: [UUID: String]) -> Bool {
            guard let stanza, let v = stanze(note: note), !v.isEmpty else { return false }; return !v.contains(stanza)
        }
        public var inRete: Bool { classi.contains("rete") }
        /// Gli elenchi più vecchi non dicono il gruppo: si ricava da ciò che misura.
        public var famiglia: String {
            if let gruppo { return gruppo }
            return switch tipo { case .sensore: "Sonde e meteo"; case .interruttore, .puntoLuce: "Luci e interruttori"; case .presa: "Prese comandate"; case .termostato: "Clima"; case .telecamera: "Porte e sicurezza"; case .rete: "Computer e apparecchi in rete"; default: "Altro" }
        }

        public var abbinamento: Abbinamento { Abbinamento(id: id, nome: nome) }
        /// Una proposta: il tipo si può sempre cambiare.
        public var tipo: Impianto.Tipo {
            let c = Set(classi)
            if c.contains("rete") { return .rete }
            if c.contains("camera") { return .telecamera }
            if c.contains("climate") { return .termostato }
            if c.contains("light") { return .puntoLuce }
            if !c.isDisjoint(with: Self.ambiente) { return .sensore }
            if !c.isDisjoint(with: ["media_player", "tv", "speaker"]) { return .altro }
            if gruppo == "Prese comandate" { return .presa }
            if c.contains("switch") { return modello?.lowercased().contains("plug") == true ? .presa : .interruttore }
            return c.isDisjoint(with: Self.contatori) ? .altro : .sensore
        }
        private static let ambiente: Set = ["temperature", "humidity", "carbon_dioxide", "pm25", "pm10", "aqi", "moisture", "motion", "occupancy", "smoke", "gas", "soil_moisture", "door", "window", "sound_pressure", "atmospheric_pressure"]
        private static let contatori: Set = ["power", "energy", "wind_speed", "precipitation", "water", "gas_consumo", "illuminance"]
        private static let parole = [("temperature", "temperatura"), ("humidity", "umidità"), ("carbon_dioxide", "CO₂"), ("sound_pressure", "rumore"), ("atmospheric_pressure", "pressione"), ("pm25", "polveri"), ("motion", "movimento"), ("occupancy", "presenza"), ("door", "porta"), ("window", "finestra"), ("moisture", "acqua"), ("smoke", "fumo"), ("gas", "gas"), ("gas_consumo", "consumo di gas"), ("soil_moisture", "umidità del terreno"), ("water", "consumo d'acqua"), ("power", "potenza"), ("energy", "energia"), ("climate", "clima"), ("light", "luce"), ("switch", "comando"), ("camera", "immagini"), ("tv", "televisore"), ("speaker", "audio"), ("media_player", "audio e video"), ("wind_speed", "vento"), ("precipitation", "pioggia"), ("rete", "in rete"), ("cover", "tapparella"), ("lock", "serratura"), ("fan", "ventilazione")]
        public var misure: String { Self.parole.filter { classi.contains($0.0) }.map(\.1).joined(separator: ", ") }
    }
    public var versione = 1
    public let creato: Date
    public let dispositivi: [Dispositivo]
    public init(creato: Date, dispositivi: [Dispositivo]) { self.creato = creato; self.dispositivi = dispositivi }

    public static func leggi(_ d: Data) -> CasaConnessa? {
        let c = JSONDecoder(); c.dateDecodingStrategy = .secondsSince1970
        guard let v = try? c.decode(CasaConnessa.self, from: d), v.versione == 1 else { return nil }
        return v
    }
    public struct Gruppo: Sendable, Equatable, Identifiable { public let nome: String; public let dispositivi: [Dispositivo]; public var id: String { nome } }
    /// Prima ciò che sta nella stanza in cui si segna, poi i gruppi, a cominciare da quello del tipo già scelto. Computer e apparecchi in rete stanno per ultimi: sono tanti e non misurano niente.
    /// `note`: come si chiamano le stanze del rilievo.
    public func gruppi(stanza: UUID? = nil, nome: String? = nil, tipo: Impianto.Tipo? = nil, cerca: String = "", note: [UUID: String]? = nil) -> [Gruppo] {
        func n(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let parole = n(cerca).split(separator: " ").map(String.init)
        func trovato(_ d: Dispositivo) -> Bool {
            let campi: [String?] = [d.nome, d.alias, d.cosa, d.marca, d.modello, d.area, d.piano, d.fa, d.misure, d.famiglia]
            let sue = (d.stanze ?? []).compactMap { note?[$0] }, t = n((campi.compactMap { $0 } + sue).joined(separator: " "))
            return parole.allSatisfy(t.contains)
        }
        func qui(_ d: Dispositivo) -> Bool {
            if d.inRete { return false }
            if let stanza, let v = d.stanze(note: note) { return v.contains(stanza) }
            guard let a = d.area, let nome else { return false }; return n(a) == n(nome)
        }
        let v = dispositivi.filter(trovato), ordine = ["Sonde e meteo", "Luci e interruttori", "Prese comandate", "Clima", "TV e audio", "Elettrodomestici", "Energia", "Porte e sicurezza", "Altro", "Computer e apparecchi in rete"]
        let primo: String? = switch tipo { case .sensore: ordine[0]; case .interruttore, .puntoLuce: ordine[1]; case .presa: ordine[2]; case .termostato: ordine[3]; case .presaTV: ordine[4]; case .telecamera: ordine[7]; case .rete, .presaRete: ordine[9]; case let t? where t.gruppo != .oggetti: ordine[3]; default: nil }
        func peso(_ g: String) -> Int { g == primo ? -1 : ordine.firstIndex(of: g) ?? 8 }
        // L'elenco arriva già in ordine alfabetico.
        let resto = Dictionary(grouping: v.filter { !qui($0) }, by: \.famiglia).map { Gruppo(nome: $0.key, dispositivi: $0.value) }.sorted { (peso($0.nome), $0.nome) < (peso($1.nome), $1.nome) }
        let suoi = v.filter(qui)
        return (suoi.isEmpty ? [] : [Gruppo(nome: Self.inStanza, dispositivi: suoi)]) + resto
    }
    public static let inStanza = "In questa stanza"
}

extension Impianto {
    /// Come si chiama in casa: il nome che ha in Home Assistant, altrimenti che cos'è.
    public var titolo: String { casa?.nome ?? cosa }
    /// Il tipo, e con che cosa funziona se si sa: "Stufa a pellet", "Scaldabagno elettrico".
    public var cosa: String { energia.map { "\(tipo.nome) \($0 == .elettrica && tipo == .scaldabagno ? "elettrico" : $0.nome)" } ?? tipo.nome }
}

extension Proprieta {
    /// Come si muove un piano passando da questo rilievo a `altra`, la stessa casa con i piani allineati.
    public func mossa(di piano: UUID, verso altra: Proprieta) -> Trasformata {
        guard let a = edifici.flatMap(\.piani).first(where: { $0.id == piano })?.stanze.first, let b = altra.stanze.first(where: { $0.id == a.id }) else { return .identita }
        return (b.collocazione ?? .identita).componi((a.collocazione ?? .identita).inversa)
    }
    /// L'oggetto messo in un punto di questa casa. `da`: verso chi guarda, un po' staccato dalla superficie, per sapere di quale stanza è un muro divisorio.
    public func impianto(_ tipo: Impianto.Tipo, casa: Abbinamento? = nil, in p: Punto, visto da: Punto, piano: UUID, id: UUID = UUID(), adesso: Date) -> Impianto? {
        guard let f = edifici.flatMap(\.piani).first(where: { $0.id == piano }) else { return nil }
        let a = f.appartenenza(p, visto: da), certe = f.stanze.filter(\.posata)
        var i = Impianto(id: id, tipo: tipo, creato: adesso, pianoID: piano, stanzaID: a.stanza?.id, riferimentoID: a.stanza == nil ? Allineamento.riferimento(certe.isEmpty ? f.stanze : certe)?.id : nil, superficieID: a.muro?.id, posizione: p)
        i.casa = casa; i.indicato = true; return i
    }
}

extension Piano {
    /// Dove disegnare un oggetto in 3D: se è su un muro, sulla faccia dalla parte della sua stanza. Il rilievo conosce il muro come un foglio, il disegno gli dà 10 cm.
    public func davanti(_ i: Impianto) -> Punto {
        guard let s = stanze.first(where: { $0.id == i.stanzaID }), let m = s.superfici.first(where: { $0.id == i.superficieID && $0.tipo == .muro }) else { return i.posizione }
        let (a, b) = Geometria.base(m), l = hypot(b.x - a.x, b.z - a.z); guard l > 0.01 else { return i.posizione }
        var n = Punto(-(b.z - a.z) / l, 0, (b.x - a.x) / l); let c = Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
        func dentro(_ k: Double) -> Bool { s.superfici.contains { $0.tipo == .pavimento && Geometria.contiene(Geometria.contorno($0), Punto(c.x + n.x * k, 0, c.z + n.z * k)) } }
        if !dentro(0.2) { guard dentro(-0.2) else { return i.posizione }; n = Punto(-n.x, 0, -n.z) }
        let d = (i.posizione.x - a.x) * n.x + (i.posizione.z - a.z) * n.z; guard d < 0.06 else { return i.posizione }
        return Punto(i.posizione.x + n.x * (0.06 - d), i.posizione.y, i.posizione.z + n.z * (0.06 - d))
    }
    /// In giardino, e non su un muro o in una stanza: lì in 3D il terreno è rimpicciolito quanto il disegno è ingrandito sulla mappa (R36).
    public func sulTerreno(_ p: Punto) -> Bool { stanza(in: p) == nil && stanze.allSatisfy { $0.distanzaMuri(p) > 0.6 } }
}
