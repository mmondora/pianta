import PiantaCore
import RoomPlan
import simd

extension Punto { init(_ v: simd_float3) { self.init(Double(v.x), Double(v.y), Double(v.z)) } }

extension Trasformata {
    init?(_ t: simd_float4x4) {
        self.init([t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [Double($0.x), Double($0.y), Double($0.z), Double($0.w)] })
    }
}

extension Affidabilita {
    init(_ c: CapturedRoom.Confidence) {
        switch c { case .high: self = .alta; case .medium: self = .media; case .low: self = .bassa; @unknown default: self = .bassa }
    }
}

/// USDZ parametrico dalla scansione originale. Fuori dal thread principale: può richiedere tempo.
@concurrent func esportaUSDZ(_ originale: URL, nome: String) async throws -> URL {
    let stanza = try JSONDecoder().decode(CapturedRoom.self, from: Data(contentsOf: originale))
    // Cartella propria: due stanze possono avere lo stesso nome.
    let cartella = FileManager.default.temporaryDirectory.appending(path: stanza.identifier.uuidString)
    try? FileManager.default.removeItem(at: cartella)
    try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
    let dest = cartella.appending(path: nome + ".usdz")
    try stanza.export(to: dest, exportOptions: .parametric)
    return dest
}

extension CapturedRoom {
    var superficiPianta: [Superficie] { (walls + doors + windows + openings + floors).compactMap(Self.superficie) }

    private static func superficie(_ s: Surface) -> Superficie? {
        let tipo: TipoSuperficie
        switch s.category {
        case .wall: tipo = .muro
        case .door: tipo = .porta
        case .window: tipo = .finestra
        case .opening: tipo = .apertura
        case .floor: tipo = .pavimento
        @unknown default: return nil
        }
        guard s.dimensions.x > 0, s.dimensions.y > 0, let t = Trasformata(s.transform) else { return nil }
        return Superficie(id: s.identifier, tipo: tipo, genitoreID: s.parentIdentifier, larghezza: Double(s.dimensions.x),
                          altezza: Double(s.dimensions.y), trasformata: t, contorno: s.polygonCorners.map(Punto.init),
                          affidabilita: Affidabilita(s.confidence))
    }

    func stanza(nome: String, adesso: Date) -> Stanza {
        Stanza(id: identifier, nome: nome, acquisita: adesso, superfici: superficiPianta, oggetti: objects.compactMap { o in
            guard let t = Trasformata(o.transform) else { return nil }
            return Oggetto(id: o.identifier, categoria: Self.nome(o.category), dimensioni: Punto(o.dimensions), trasformata: t, affidabilita: Affidabilita(o.confidence))
        })
    }

    private static func nome(_ c: Object.Category) -> String {
        switch c {
        case .storage: "mobile contenitore"
        case .refrigerator: "frigorifero"
        case .stove: "piano cottura"
        case .bed: "letto"
        case .sink: "lavandino"
        case .washerDryer: "lavatrice o asciugatrice"
        case .toilet: "wc"
        case .bathtub: "vasca"
        case .oven: "forno"
        case .dishwasher: "lavastoviglie"
        case .table: "tavolo"
        case .sofa: "divano"
        case .chair: "sedia"
        case .fireplace: "camino"
        case .television: "televisore"
        case .stairs: "scala"
        @unknown default: "oggetto"
        }
    }
}
