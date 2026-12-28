import ARKit
import Observation
import PiantaCore
import RoomPlan

/// Una sola ARSession per tutte le stanze. RoomPlan azzera comunque l'origine a ogni stanza: `Raccordo` misura di quanto.
/// Alla riapertura si riparte dalla mappa AR salvata, che è nelle coordinate dell'ultima stanza.
@MainActor @Observable
final class Acquisizione {
    enum Fase: Equatable { case preparazione, rilocalizzazione, pronta, ripresa, elaborazione, errore(String)
        /// `pronta`: si sa dove ci si trova e si può andare nella stanza da acquisire. La ripresa comincia lì, non prima.
        /// L'esito della stanza resta visibile: i messaggi delle note non lo sostituiscono.
        case traStanze(esito: String, riuscita: Bool)
    }

    private(set) var fase = Fase.preparazione
    private(set) var suggerimento = ""
    private(set) var registrando = false
    private(set) var messaggio: String?
    private(set) var muri = 0
    /// Ciò che si sa della stanza in corso, per la mappa sullo schermo.
    struct Quadro { var superfici: [Superficie] = [], esiti: [UUID: Vista.Esito] = [:], vuoti: [[Punto]] = [], dove: Punto?, verso: Punto?, consiglio: Guida.Consiglio?, zone = 0, metodo = Vista.Metodo.inquadratura }
    private(set) var quadro = Quadro()
    private var copertura = Copertura()
    private var guida = Guida()
    private var osservazione: Task<Void, Never>?
    private var zone: [Zona] = []
    /// La ripresa si è interrotta: si salva ciò che era già stato ripreso.
    private(set) var interruzione = false
    /// Perché RoomPlan ha chiuso da solo, se lo dice.
    private var motivo: String?

    /// Assente nel simulatore, dove la ripresa è finta.
    let vista: RoomCaptureView?
    private let ar = ARSession()
    private let modello: ModelloApp
    private let proprietaID: UUID
    private let pianoID: UUID
    private let ponte = Ponte()
    private let registratore = Registratore()
    private var dalVivo: [Superficie] = []
    private var mobili: [Oggetto] = []
    private var noteDellaStanza: [UUID] = []
    private var notaInCorso: Nota?
    private var attesa: Task<Void, Never>?
    private var chiusa = false
    /// Dopo un'interruzione ARKit può ripartire con un'origine diversa: prima di riusare le coordinate serve la mappa salvata.
    private(set) var allineamentoIncerto = false
    private var sorveglianza: Task<Void, Never>?
    /// Ultima posizione vista e quante letture di fila sono incerte. Si azzerano quando cambiano le coordinate: quel salto non è una perdita.
    private var posto: simd_float3?
    private var limitati = 0
    private var raccordo = Raccordo()
    private var ascolto: Task<Void, Never>?
    /// Serie di riprese concatenate in corso. Nil solo per i rilievi fino al formato 3.
    private var riferimento: UUID?
    /// I fotogrammi fino a questo istante appartengono alla sessione precedente.
    private var ignoraFino: TimeInterval = 0
    /// Eventi di posizione, solo sul telefono: servono a capire le stanze fuori posto.
    private var diario: [String] = []

    /// L'utente sta indicando sulla pianta dove si trova.
    private(set) var orientamento: RipresaEsterna?
    /// Posizione indicata a mano, valida finché non si salva una stanza o si perde la posizione.
    private var ancora: Ancora?
    /// Manca la mappa per riconoscere le stanze da solo: resta l'indicazione sulla pianta.
    private(set) var senzaMappa = false
    /// Vero se la posizione in uso l'ha indicata l'utente.
    var indicata: Bool { ancora != nil }

    /// L'ultima stanza salvata nella serie in corso: la mappa e `raccordo` sono nelle sue coordinate.
    private var ultimaID: UUID?
    private var ultima: Stanza? { modello.trova(proprietaID)?.stanze.first { $0.id == ultimaID } }

    private func file(_ nome: String) -> URL { modello.archivio.mappa(nome, di: proprietaID) }

    init(modello: ModelloApp, proprietaID: UUID, pianoID: UUID) {
        self.modello = modello; self.proprietaID = proprietaID; self.pianoID = pianoID
        #if targetEnvironment(simulator)
        vista = nil
        #else
        vista = RoomCaptureView(frame: .zero, arSession: ar)
        #endif
        ponte.padrone = self
        vista?.captureSession.delegate = ponte
    }

    func avvia() async {
        guard fase == .preparazione else { return }
        #if !targetEnvironment(simulator)
        guard await AVCaptureDevice.requestAccess(for: .video) else { fase = .errore("Consenti la fotocamera in Impostazioni."); return }
        sorveglia()
        #endif
        // Un piano vuoto non ha nulla da inquadrare: si parte da capo e lo si sovrappone dopo.
        let stanze = modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID }?.stanze.filter { !$0.allAperto } ?? []
        if let ultima = stanze.max(by: { $0.acquisita < $1.acquisita }) { riferimento = ultima.riferimento; ultimaID = ultima.id; rilocalizza() } else { ricomincia() }
    }

    /// Si tocca la pianta e si mirano due angoli: serve quando il riconoscimento automatico non riesce.
    func orienta() {
        guard fase == .rilocalizzazione || staAspettando, orientamento == nil else { return }
        attesa?.cancel(); fase = .rilocalizzazione
        orientamento = RipresaEsterna(modello: modello, proprietaID: proprietaID, pianoID: pianoID, scopo: .stanza, sessione: ar)
    }
    func orientata(_ conferma: Bool) {
        guard let r = orientamento else { return }
        let a = conferma ? r.ancora : nil
        // La sessione AR continua: le coordinate della ripresa restano quelle in cui ci si è orientati.
        r.chiudi(); orientamento = nil
        guard let a else { rilocalizza(); return }
        ancora = a; riferimento = UUID(); allineamentoIncerto = false; raccordo.azzera(); posto = nil; limitati = 0; fase = .pronta
    }
    func iniziaStanza() { if fase == .pronta { altraStanza() } }

    func altraStanza() { if allineamentoIncerto { rilocalizza() } else { riprendi() } }

    /// App in secondo piano, fotogrammi fermi o rilocalizzazione in corso rendono incerte le coordinate.
    func interrotta() {
        guard fase != .rilocalizzazione else { return }
        allineamentoIncerto = true
        // Ciò che è stato ripreso fin qui è ancora nelle coordinate giuste: si chiude subito la stanza e lo si tiene.
        if fase == .ripresa { interruzione = true; fineStanza() }
    }

    /// Fra una stanza e l'altra, con la posizione nota.
    private var staAspettando: Bool { switch fase { case .traStanze, .pronta: true; default: false } }

    private func sorveglia() {
        sorveglianza = Task { [weak self] in
            var ultimo: TimeInterval = 0, fermi = 0, stato = ""
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                guard let f = ar.currentFrame, f.timestamp > ignoraFino else { continue }
                fermi = f.timestamp == ultimo ? fermi + 1 : 0
                ultimo = f.timestamp
                if fermi >= 6 { interrotta() }
                if case .limited(.relocalizing) = f.camera.trackingState { interrotta() }
                // Tra due stanze la posizione si perde se la fotocamera è coperta o si muove troppo: succede con il telefono in mano lungo il fianco.
                let q = simd_make_float3(f.camera.transform.columns.3), salto = posto.map { simd_distance($0, q) } ?? 0
                posto = q
                if case .normal = f.camera.trackingState { limitati = 0 } else { limitati += 1 }
                if staAspettando, limitati >= 4 || salto > 1 { interrotta() }
                let nuovo = "\(fase) \(f.camera.trackingState) incerto=\(allineamentoIncerto)"
                if nuovo != stato || salto > 0.7 {
                    stato = nuovo
                    diario.append(String(format: "%.2f x=%.2f y=%.2f z=%.2f salto=%.2f ", f.timestamp, q.x, q.y, q.z, salto) + nuovo)
                }
            }
        }
    }

    /// La mappa dell'ultima stanza o, se la sua ripresa si è interrotta, di quella prima nella stessa serie.
    private func mappaDellaSerie() -> URL? {
        guard let ultima else { return nil }
        if let u = modello.archivio.mappa(di: ultima, proprieta: proprietaID) { return u }
        let prima = (modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID }?.stanze ?? []).filter { $0.riferimento != nil && $0.riferimento == ultima.riferimento && $0.id != ultima.id && $0.acquisita <= ultima.acquisita }.sorted { $0.acquisita > $1.acquisita }
        for s in prima { let u = file((s.divisaDa ?? s.id).uuidString); if FileManager.default.fileExists(atPath: u.path) { ultimaID = s.id; return u } }
        // Una serie senza nessuna mappa: vale quella di un'altra stanza del piano, che porta con sé la propria serie.
        let altre = (modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID }?.stanze ?? []).filter { !$0.allAperto && $0.posata && $0.riferimento != ultima.riferimento }.sorted { $0.acquisita > $1.acquisita }
        for s in altre { if let u = modello.archivio.mappa(di: s, proprieta: proprietaID) { ultimaID = s.id; return u } }
        return nil
    }

    private func rilocalizza() {
        guard let u = mappaDellaSerie(), let d = try? Data(contentsOf: u), let mappa = try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: d) else {
            // Su un piano senza stanze non c'è nulla da indicare: si riparte.
            guard modello.trova(proprietaID)?.edifici.flatMap(\.piani).first(where: { $0.id == pianoID })?.stanze.contains(where: { !$0.allAperto }) == true else { ricomincia(); return }
            // Senza mappa l'app non può riconoscere nulla: si indica sulla pianta.
            attesa?.cancel(); ancora = nil; senzaMappa = true; fase = .rilocalizzazione; return
        }
        ancora = nil; senzaMappa = false
        let c = ARWorldTrackingConfiguration()
        c.initialWorldMap = mappa
        ar.run(c, options: [.resetTracking, .removeExistingAnchors])
        fase = .rilocalizzazione
        let vecchio = ar.currentFrame?.timestamp ?? 0
        attesa?.cancel()
        attesa = Task {
            // Con una mappa iniziale ARKit resta "limited" fino all'aggancio. I fotogrammi precedenti non contano.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
                if let f = ar.currentFrame, f.timestamp > vecchio, case .normal = f.camera.trackingState { allineamentoIncerto = false; raccordo.azzera(); riferimento = ultima?.riferimento; posto = nil; limitati = 0; fase = .pronta; return }
            }
        }
    }

    /// Riprende senza agganciarsi alle stanze precedenti: nuovo sistema di coordinate, posizione da sistemare in Allinea stanze.
    func ricomincia() {
        attesa?.cancel()
        riferimento = UUID(); ultimaID = nil; ancora = nil; allineamentoIncerto = false; raccordo.azzera()
        // Una sessione mai partita non va azzerata: ci pensa RoomPlan ad avviarla.
        if let f = ar.currentFrame {
            ignoraFino = f.timestamp
            ar.run(ARWorldTrackingConfiguration(), options: [.resetTracking, .removeExistingAnchors])
        }
        riprendi()
    }

    private func riprendi() {
        salvaDiario()
        dalVivo = []; mobili = []; noteDellaStanza = []; muri = 0; quadro = Quadro(); copertura = Copertura(); guida = Guida(); zone = []; interruzione = false; motivo = nil; messaggio = nil; suggerimento = "Inquadra lentamente le pareti"
        fase = .ripresa
        #if targetEnvironment(simulator)
        // Ripresa SIMULATA: l'utente ha camminato fino alla stanza nuova e RoomPlan azzera l'origine dov'è il telefono.
        raccordo.inizia((0, Self.telefonoFinto)); _ = raccordo.fotogramma(t: 0.016, p: Punto(0, 0, 0))
        let finta = Self.stanzaFinta(nomeLibero); dalVivo = finta.superfici; mobili = finta.oggetti; muri = 4
        #else
        raccordo.inizia(ar.currentFrame.map { ($0.timestamp, Punto(simd_make_float3($0.camera.transform.columns.3))) }, verso: ar.currentFrame.flatMap(Self.verso))
        vista?.captureSession.run(configuration: .init())
        ascolta()
        #endif
        osserva()
    }

    /// Tre volte al secondo segna ciò che la fotocamera vede e aggiorna la guida.
    private func osserva() {
        osservazione?.cancel()
        osservazione = Task { [weak self] in
            var giro = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(330))
                guard let self, !Task.isCancelled, fase == .ripresa else { return }
                // Finché l'origine può ancora saltare, le coordinate non sono quelle della stanza.
                guard !raccordo.inAscolto, let s = sguardo() else { continue }
                if !s.misurati.isEmpty { copertura.misurati(s.misurati) } else { copertura.inquadrati(da: s.dove, verso: s.raggi, superfici: dalVivo, oggetti: mobili) }
                if giro % 3 == 0 {
                    // In una stanza grande e piena il calcolo è lungo: non deve fermare lo schermo.
                    let c = copertura, s = dalVivo, o = mobili
                    let m = await Task.detached(priority: .userInitiated) { c.mancanti(superfici: s, oggetti: o) }.value
                    guard !Task.isCancelled, fase == .ripresa else { return }
                    zone = m.zone; quadro.esiti = m.esiti; quadro.vuoti = m.vuoti; quadro.superfici = s; quadro.zone = m.zone.count; quadro.metodo = copertura.metodo
                }
                giro += 1
                quadro.dove = s.dove; quadro.verso = s.verso
                quadro.consiglio = guida.aggiorna(t: s.t, camera: s.dove, verso: s.verso, zone: zone)
            }
        }
    }

    private struct Sguardo { let t: Double, dove, verso: Punto, raggi, misurati: [Punto] }

    #if targetEnvironment(simulator)
    /// Fotocamera SIMULATA al centro della stanza: gira un po' da sola, poi segue la guida.
    private var angoloFinto = 0.0
    private var altoFinto = 0.0
    private var passiFinti = 0
    private func sguardo() -> Sguardo? {
        guard let c = Allineamento.centro([Stanza(nome: "", acquisita: .now, superfici: dalVivo)]), let q = dalVivo.first(where: { $0.tipo == .pavimento })?.trasformata.origine.y else { return nil }
        let o = Punto(c.x, q + 1.5, c.z); passiFinti += 1
        // Dopo il primo avviso l'utente finto asseconda i consigli.
        if seguiGuida, let z = quadro.consiglio?.zona.centro { angoloFinto = atan2(z.z - o.z, z.x - o.x); altoFinto = atan2(z.y - o.y, hypot(z.x - o.x, z.z - o.z)) } else if passiFinti < 7 { angoloFinto += 0.3 }
        func raggio(_ a: Double, _ b: Double) -> Punto { Punto(cos(b) * cos(a), sin(b), cos(b) * sin(a)) }
        let r = stride(from: -0.42, through: 0.42, by: 0.06).flatMap { a in stride(from: -0.56, through: 0.56, by: 0.07).map { raggio(angoloFinto + a, altoFinto + $0) } }
        return Sguardo(t: Double(passiFinti) * 0.33, dove: o, verso: raggio(angoloFinto, altoFinto), raggi: r, misurati: [])
    }
    #else
    private func sguardo() -> Sguardo? {
        guard let f = ar.currentFrame, f.timestamp > ignoraFino, case .normal = f.camera.trackingState else { return nil }
        let t = f.camera.transform, k = f.camera.intrinsics, r = f.camera.imageResolution, o = Punto(simd_make_float3(t.columns.3))
        /// Dal pixel alla direzione, con un passo di un metro lungo l'asse della fotocamera.
        func raggio(_ x: Float, _ y: Float) -> simd_float3 { simd_float3((x - k[2][0]) / k[0][0], -(y - k[2][1]) / k[1][1], -1) }
        func mondo(_ v: simd_float3) -> simd_float3 { simd_make_float3(t * simd_float4(v, 0)) }
        let raggi = stride(from: Float(0.05), to: 1, by: 0.1).flatMap { u in stride(from: Float(0.05), to: 1, by: 0.1).map { v in Punto(mondo(raggio(u * Float(r.width), v * Float(r.height)))) } }
        // RoomPlan non garantisce la profondità: se c'è vale più dell'inquadratura.
        let misurati = f.sceneDepth.map { Self.punti($0) { x, y, d in let p = mondo(raggio(x * Float(r.width), y * Float(r.height)) * d) + simd_make_float3(t.columns.3); return Punto(p) } } ?? []
        return Sguardo(t: f.timestamp, dove: o, verso: Punto(-simd_make_float3(t.columns.2)), raggi: raggi, misurati: misurati)
    }

    /// Un punto ogni 8 pixel, scartando quelli di bassa affidabilità o oltre la portata.
    private static func punti(_ d: ARDepthData, _ mondo: (Float, Float, Float) -> Punto) -> [Punto] {
        let m = d.depthMap, c = d.confidenceMap
        guard CVPixelBufferGetPixelFormatType(m) == kCVPixelFormatType_DepthFloat32, CVPixelBufferLockBaseAddress(m, .readOnly) == kCVReturnSuccess else { return [] }
        defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        if let c { guard CVPixelBufferLockBaseAddress(c, .readOnly) == kCVReturnSuccess else { return [] } }
        defer { if let c { CVPixelBufferUnlockBaseAddress(c, .readOnly) } }
        guard let b = CVPixelBufferGetBaseAddress(m) else { return [] }
        let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), passo = CVPixelBufferGetBytesPerRow(m)
        let cb = c.flatMap { CVPixelBufferGetWidth($0) == w && CVPixelBufferGetHeight($0) == h ? CVPixelBufferGetBaseAddress($0) : nil }, cp = c.map(CVPixelBufferGetBytesPerRow) ?? 0
        var r: [Punto] = []
        for y in stride(from: 4, to: h, by: 8) { for x in stride(from: 4, to: w, by: 8) {
            let z = b.load(fromByteOffset: y * passo + x * 4, as: Float32.self)
            guard z.isFinite, z > 0.1, Double(z) <= Copertura.portata else { continue }
            if let cb, cb.load(fromByteOffset: y * cp + x, as: UInt8.self) < UInt8(ARConfidenceLevel.medium.rawValue) { continue }
            r.append(mondo((Float(x) + 0.5) / Float(w), (Float(y) + 0.5) / Float(h), z))
        } }
        return r
    }
    #endif

    /// L'utente ha chiesto di finire, ma resta qualcosa da vedere.
    private(set) var daCompletare: String?
    /// Con "Continua" si torna a riprendere la stessa stanza.
    private var seguiGuida = false
    func chiediFine() {
        guard fase == .ripresa else { return }
        guard !copertura.vuota || !dalVivo.isEmpty, let m = Self.riassunto(zone) else { fineStanza(); return }
        daCompletare = m
    }
    func continua() { daCompletare = nil; seguiGuida = true; guida.riprova() }

    /// Che cosa resta da vedere, a parole. Nil se nulla.
    private static func riassunto(_ z: [Zona]) -> String? {
        let pareti = Set(z.filter { $0.tipo == .parete }.compactMap(\.superficieID)).count, vuoti = z.count { $0.tipo == .vuoto }
        var r: [String] = []
        if pareti > 0 { r.append(pareti == 1 ? "una parete da completare" : "\(pareti) pareti da completare") }
        if vuoti > 0 { r.append(vuoti == 1 ? "un lato senza parete" : "\(vuoti) lati senza parete") }
        if z.contains(where: { $0.tipo == .pavimento }) { r.append("una parte di pavimento") }
        return r.isEmpty ? nil : "Resta da vedere: " + r.joined(separator: ", ") + "."
    }

    #if targetEnvironment(simulator)
    private static let telefonoFinto = RipresaEsterna.finta.inversa.applica(Punto(2, 1.4, 4.5))
    /// Stanza SIMULATA accanto al soggiorno dimostrativo, nelle coordinate della ripresa.
    private static func stanzaFinta(_ nome: String) -> Stanza {
        var s = Dimostrativa.studio(); s.nome = nome
        Allineamento.colloca(&s, RipresaEsterna.finta.componi(Trasformata(x: telefonoFinto.x, y: telefonoFinto.y, z: telefonoFinto.z)).inversa, come: nil)
        s.collocazione = nil; return s
    }
    #endif

    /// Direzione orizzontale della fotocamera, radianti. Nil se guarda quasi in verticale.
    private static func verso(_ f: ARFrame) -> Double? {
        let v = -simd_make_float3(f.camera.transform.columns.2)
        return hypot(v.x, v.z) > 0.3 ? Double(atan2(v.z, v.x)) : nil
    }

    /// Segue ogni fotogramma finché RoomPlan non ha azzerato l'origine, o per pochi secondi.
    private func ascolta() {
        ascolto?.cancel()
        ascolto = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, raccordo.inAscolto else { return }
                if let f = ar.currentFrame, let s = raccordo.fotogramma(t: f.timestamp, p: Punto(simd_make_float3(f.camera.transform.columns.3)), verso: Self.verso(f)) {
                    diario.append(String(format: "%.2f raccordo x=%.3f y=%.3f z=%.3f intervallo=%.3f incerto=%d", f.timestamp, s.spostamento.x, s.spostamento.y, s.spostamento.z, s.intervallo, raccordo.incerto ? 1 : 0))
                    correggiNote(s.spostamento)
                }
                try? await Task.sleep(for: .milliseconds(5))
            }
        }
    }

    /// Le note iniziate prima dell'azzeramento passano alle coordinate nuove.
    private func correggiNote(_ d: Punto) {
        func sposta(_ n: inout Nota) { n.posizione = n.posizione.map { Punto($0.x - d.x, $0.y - d.y, $0.z - d.z) } }
        if notaInCorso != nil { sposta(&notaInCorso!) }
        let ids = noteDellaStanza
        if !ids.isEmpty { modello.modifica(proprietaID) { p in for i in p.note.indices where ids.contains(p.note[i].id) { sposta(&p.note[i]) } } }
    }

    func fineStanza() {
        guard fase == .ripresa else { return }
        fermaNota()
        raccordo.termina()
        osservazione?.cancel(); daCompletare = nil; seguiGuida = false
        diario.append("copertura metodo=\(copertura.metodo.rawValue) zone=\(zone.count) pavimento=\(dalVivo.contains { $0.tipo == .pavimento } ? 1 : 0)")
        fase = .elaborazione
        #if targetEnvironment(simulator)
        Task { do { try await aggiungi(Self.stanzaFinta(nomeLibero), curve: false) } catch { fallita(error) } }
        #else
        vista?.captureSession.stop(pauseARSession: false)
        #endif
    }

    private func salvaDiario() {
        guard !diario.isEmpty else { return }
        let u = modello.archivio.allegati(proprietaID).appending(path: "diario-posizione.txt")
        let prima = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
        try? Data((prima.suffix(200_000) + diario.joined(separator: "\n") + "\n").utf8).write(to: u, options: .atomic)
        diario = []
    }

    func chiudi() {
        salvaDiario()
        fermaNota()
        chiusa = true
        attesa?.cancel(); sorveglianza?.cancel(); ascolto?.cancel(); osservazione?.cancel(); registratore.ferma(); orientamento?.chiudi(); vista?.captureSession.stop(pauseARSession: true); ar.pause()
    }

    // MARK: note vocali

    func alternaNota() async { if registrando { fermaNota() } else { await avviaNota() } }

    private func avviaNota() async {
        guard fase == .ripresa, notaInCorso == nil else { return }
        // La posa si prende al tocco, prima di eventuali richieste di consenso.
        var n = Nota(creata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()), testo: Nota.daTrascrivere)
        n.audio = n.id.uuidString + ".m4a"
        if let t = ar.currentFrame?.camera.transform {
            n.posizione = Punto(simd_make_float3(t.columns.3)); n.direzione = Punto(-simd_make_float3(t.columns.2))
        }
        notaInCorso = n
        do {
            try await registratore.avvia(in: modello.archivio.allegati(proprietaID).appending(path: n.audio!))
            // Durante la richiesta del microfono la stanza può essere finita.
            guard fase == .ripresa, !chiusa else { registratore.ferma(); notaInCorso = nil; return }
            registrando = true; messaggio = bersaglio(n, in: dalVivo).map { "Nota su: \($0.tipo.rawValue)" } ?? "Nota sulla stanza"
        } catch { notaInCorso = nil; messaggio = error.localizedDescription }
    }

    private func fermaNota() {
        guard let n = notaInCorso, registrando else { return }
        registratore.ferma(); registrando = false; notaInCorso = nil
        guard modello.modifica(proprietaID, { $0.note.append(n) }) else { return }
        noteDellaStanza.append(n.id)
        messaggio = "Nota salvata, trascrizione in corso"
        Task { messaggio = await modello.trascrivi(n.id, di: proprietaID) ?? "Nota trascritta" }
    }

    private func bersaglio(_ n: Nota, in s: [Superficie]) -> Superficie? {
        guard let o = n.posizione, let d = n.direzione, let id = Geometria.superficieColpita(da: o, verso: d, in: s) else { return nil }
        return s.first { $0.id == id }
    }

    // MARK: eventi RoomPlan

    fileprivate func aggiornata(_ r: CapturedRoom) {
        guard fase == .ripresa else { return }
        let s = r.stanza(nome: "", adesso: .distantPast)
        dalVivo = s.superfici; mobili = s.oggetti; muri = r.walls.count
    }

    fileprivate func istruzione(_ i: RoomCaptureSession.Instruction) {
        suggerimento = switch i {
        case .moveCloseToWall: "Avvicinati alla parete"
        case .moveAwayFromWall: "Allontanati dalla parete"
        case .slowDown: "Rallenta"
        case .turnOnLight: "Accendi la luce"
        case .lowTexture: "Inquadra una zona con più dettagli"
        case .normal: "Continua così"
        @unknown default: ""
        }
    }

    fileprivate func terminata(_ dati: CapturedRoomData, errore: String?) async {
        guard !chiusa else { return }
        // RoomPlan può chiudere da solo: troppo caldo, stanza troppo grande, posizione persa.
        if fase == .ripresa || errore != nil { interruzione = true; motivo = errore }
        fermaNota()
        raccordo.termina()
        osservazione?.cancel(); daCompletare = nil; seguiGuida = false
        fase = .elaborazione
        do {
            let finale = try await RoomBuilder(options: [.beautifyObjects]).capturedRoom(from: dati)
            guard !finale.walls.isEmpty else { throw ErrorePianta.nonValido("nessuna parete riconosciuta" + (errore.map { " (\($0))" } ?? "")) }
            let cartella = modello.archivio.allegati(proprietaID)
            // Originale di RoomPlan, conservato accanto al modello modificabile.
            try JSONEncoder().encode(finale).write(to: cartella.appending(path: "\(finale.identifier).roomplan.json"), options: .atomic)
            // La posizione persa dopo la fine non tocca i dati già ripresi: impedisce solo di salvare la mappa e di proseguire senza ritrovarla.
            try await aggiungi(finale.stanza(nome: nomeLibero, adesso: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())), curve: finale.walls.contains { $0.curve != nil })
        } catch { fallita(error) }
    }

    private var nomeLibero: String {
        let nomi = Set((modello.trova(proprietaID)?.stanze ?? []).map(\.nome))
        return "Stanza \(((nomi.count + 1)...).first { !nomi.contains("Stanza \($0)") }!)"
    }
    private func fallita(_ e: any Error) { fase = .traStanze(esito: "Stanza non acquisita, va ripetuta. \(e.localizedDescription)", riuscita: false) }

    /// Mette la stanza al suo posto e la salva.
    private func aggiungi(_ nuova: Stanza, curve: Bool) async throws {
        var stanza = nuova; stanza.riferimento = riferimento
        copertura.annota(&stanza)
        // Il punto indicato vale più della stanza ripresa per ultima, che può essere di un altro giorno.
        let legame: Legame = if let ancora { .indicato(ancora, raccordo) } else if let ultima { .dopo(ultima, raccordo) } else { .nessuno }
        var posto: EsitoRipresa?
        guard modello.modifica(proprietaID, { posto = $0.inserisci(stanza, note: noteDellaStanza, piano: pianoID, legame: legame) }), let posto else { throw ErrorePianta.nonValido("stanza non salvata") }
        raccordo.azzera(); ancora = nil; ultimaID = stanza.id
        var esito = await salvaMappa()
        if interruzione { esito = "La ripresa si è interrotta\(motivo.map { " (\($0))" } ?? ""): ho salvato quello che avevi già ripreso. Se manca molto, elimina la stanza e ripetila." }
        if !stanza.superfici.contains(where: { $0.tipo == .pavimento }) { esito += " Non ho riconosciuto il pavimento." }
        if posto.oltreIlMuro { esito += " È vicina al muro a cui hai dato uno spessore." }
        if posto.provvisoria { esito += " La posizione rispetto alle altre è provvisoria: sistemala poi in Correggi la pianta, Allinea stanze." }
        if !posto.provvisoria, let f = modello.trova(proprietaID)?.edifici.flatMap(\.piani).first(where: { $0.id == pianoID }), let s = f.stanze.first(where: { $0.id == stanza.id }) {
            let vuoti = f.paretiMancanti(s).reduce(0) { $0 + hypot($1[1].x - $1[0].x, $1[1].z - $1[0].z) }
            if vuoti > 0 { esito += " Non ho visto circa \(Disegno.metri(vuoti)) m di pareti: li trovi in Cosa manca." }
        }
        if curve { esito += " Le pareti curve sono approssimate con tratti dritti." }
        fase = .traStanze(esito: esito, riuscita: true)
    }

    private func salvaMappa() async -> String {
        let senza = "Stanza salvata. Non sono riuscito a salvare la mappa: se riprendi più tardi, indica sulla pianta dove sei."
        #if targetEnvironment(simulator)
        return senza // Senza fotocamera ARKit non risponde.
        #else
        guard !allineamentoIncerto, let ultimaID else { return senza }
        do {
            let dati = try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, any Error>) in
                ar.getCurrentWorldMap { @Sendable mappa, errore in
                    guard let mappa else { c.resume(throwing: errore ?? ErrorePianta.datiAssenti); return }
                    c.resume(with: Result { try NSKeyedArchiver.archivedData(withRootObject: mappa, requiringSecureCoding: true) })
                }
            }
            try dati.write(to: file(ultimaID.uuidString), options: .atomic)
            // Le mappe occupano decine di MB: di ogni serie resta solo l'ultima.
            let altre = (modello.trova(proprietaID)?.stanze ?? []).filter { $0.riferimento == riferimento && $0.id != ultimaID }.map(\.id.uuidString)
            for n in altre + [riferimento?.uuidString ?? "ar"] { try? FileManager.default.removeItem(at: file(n)) }
            return "Stanza salvata."
        } catch { return senza }
        #endif
    }
}

/// RoomPlan chiama il delegato fuori dal main actor.
private final class Ponte: RoomCaptureSessionDelegate, @unchecked Sendable {
    @MainActor weak var padrone: Acquisizione?

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) { Task { @MainActor in padrone?.aggiornata(room) } }
    func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
        // Enum senza dati associati, non dichiarato Sendable dall'SDK.
        nonisolated(unsafe) let i = instruction
        Task { @MainActor in padrone?.istruzione(i) }
    }
    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) {
        let e = error?.localizedDescription
        Task { @MainActor in await padrone?.terminata(data, errore: e) }
    }
}

extension Nota { static let daTrascrivere = "Nota vocale da trascrivere" }

extension ModelloApp {
    /// Restituisce il messaggio d'errore, o nil se riuscita. L'audio resta sempre disponibile.
    func trascrivi(_ notaID: UUID, di id: UUID) async -> String? {
        guard let audio = trova(id)?.note.first(where: { $0.id == notaID })?.audio else { return "Nota senza audio" }
        do {
            let testo = try await Trascrizione.testo(di: archivio.allegati(id).appending(path: audio))
            guard !testo.isEmpty else { return "Nessuna voce riconosciuta: l'audio è conservato" }
            modifica(id) { p in
                guard let i = p.note.firstIndex(where: { $0.id == notaID }) else { return }
                p.note[i].trascrizioneOriginale = testo
                // Un testo scritto a mano ha la precedenza.
                if p.note[i].testo == Nota.daTrascrivere && bozze[notaID] == nil { p.note[i].testo = testo }
            }
            return nil
        } catch { return "Trascrizione non riuscita, audio conservato: \(error.localizedDescription)" }
    }
}
