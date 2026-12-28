import ARKit
import Network
import Observation
import PiantaCore
import SwiftUI
import Synchronization

/// Misura il Wi-Fi mentre si cammina. La posizione viene dalla fotocamera: ARKit riconosce le stanze già acquisite
/// grazie alla mappa salvata, oppure si orienta con due tocchi sulla pianta. Nessuna immagine viene salvata.
@MainActor @Observable
final class CamminoWifi {
    enum Fase: Equatable { case spento, carica, cerca, primoPunto, secondoPunto, misura }

    private(set) var fase = Fase.spento
    /// In coordinate della pianta. Nil quando la posizione non è sicura.
    private(set) var posizione: Punto?
    private(set) var adesso: Double?
    private(set) var punti: [MisuraWifi] = []
    private(set) var primo: Punto?
    private(set) var avviso: String?
    private(set) var rete = RaccoltaWifi.Rete.attiva
    let sessione = ARSession()

    private var piano: Piano?
    private var computer = ""
    private var percorso = UUID()
    private var versoPianta: Trasformata?
    private var collocazione = Trasformata.identita
    private var primoFotocamera: Punto?
    private var ignoraFino: TimeInterval = 0
    private var raccolta = RaccoltaWifi()
    private var flusso: FlussoWifi?
    private var ciclo: Task<Void, Never>?
    private var finestra: [(t: Double, byte: Int)] = []
    private var mappa: ARWorldMap?
    /// Punti già presi quando ci si è orientati l'ultima volta: i successivi dipendono da quell'orientamento.
    private var sicuri = 0
    private var ultimoFotogramma: TimeInterval = 0
    private var ultimoBuono = 0.0
    private var ultimaPosa: Punto?

    func avvia(piano: Piano, mappa: (file: URL, stanza: Stanza)?, computer: (nome: String, indirizzo: NWEndpoint)) async -> String? {
        #if !targetEnvironment(simulator)
        guard await AVCaptureDevice.requestAccess(for: .video) else { return "Per sapere dove sei serve la fotocamera: consentila in Impostazioni." }
        guard ARWorldTrackingConfiguration.isSupported else { return "Questo dispositivo non può seguire la posizione." }
        #endif
        let mio = UUID()
        self.piano = piano; self.computer = computer.nome; percorso = mio; punti = []; sicuri = 0; self.mappa = nil; azzera(); avviso = nil
        #if targetEnvironment(simulator)
        versoPianta = .identita; fase = .misura
        #else
        fase = .carica
        var letta: MappaAR?
        if let u = mappa?.file { letta = await Task.detached { MappaAR(u) }.value }
        // Nel frattempo l'utente può aver terminato.
        guard fase == .carica, percorso == mio else { return nil }
        self.mappa = letta?.ar; collocazione = mappa?.stanza.collocazione ?? .identita
        orienta(mappa != nil && letta == nil ? "Non riesco a leggere la mappa delle stanze." : nil)
        #endif
        flusso = FlussoWifi(computer.indirizzo)
        ciclo = Task { [weak self] in
            while !Task.isCancelled { self?.passo(); try? await Task.sleep(for: .milliseconds(100)) }
        }
        return nil
    }

    private func azzera() { raccolta = RaccoltaWifi(); finestra = []; posizione = nil; adesso = nil; ultimaPosa = nil }

    /// Riconosce il posto dalla mappa oppure, senza mappa, chiede due tocchi.
    private func orienta(_ motivo: String?) {
        azzera(); sicuri = punti.count
        guard let mappa else { duePunti(motivo); return }
        let c = ARWorldTrackingConfiguration(); c.initialWorldMap = mappa
        avviaSessione(c); versoPianta = collocazione; avviso = motivo; fase = .cerca
    }

    private func duePunti(_ motivo: String?) {
        azzera(); avviaSessione(ARWorldTrackingConfiguration())
        versoPianta = nil; primo = nil; primoFotocamera = nil; avviso = motivo; fase = .primoPunto
    }

    /// Scelto dall'utente: il posto non viene riconosciuto, oppure l'omino è nel punto sbagliato.
    func indicaAMano() {
        // I punti presi con l'orientamento sbagliato si tolgono; quelli precedenti restano.
        let tolti = fase == .misura ? punti.count - sicuri : 0
        punti.removeLast(tolti)
        duePunti(tolti > 0 ? "Ho tolto i punti presi nella posizione sbagliata: \(tolti)." : nil)
    }

    private func avviaSessione(_ c: ARWorldTrackingConfiguration) {
        ignoraFino = sessione.currentFrame?.timestamp ?? 0
        sessione.run(c, options: [.resetTracking, .removeExistingAnchors])
    }

    /// Tocco sulla pianta durante l'orientamento a mano.
    func tocco(_ p: Punto) {
        guard fase == .primoPunto || fase == .secondoPunto else { return }
        guard let f = fotocamera() else { avviso = "Muovi piano il telefono e inquadra la stanza, poi tocca di nuovo."; return }
        avviso = nil
        guard fase == .secondoPunto, let a = primoFotocamera, let A = primo else { primoFotocamera = f; primo = p; fase = .secondoPunto; return }
        if let t = Allineamento.daDuePunti(fotocamera: a, f, pianta: A, p) { versoPianta = t; primo = nil; sicuri = punti.count; azzera(); ultimoBuono = ProcessInfo.processInfo.systemUptime; fase = .misura }
        else { primo = nil; primoFotocamera = nil; fase = .primoPunto; avviso = "I due punti sono troppo vicini o non tornano con il percorso fatto. Ricomincia: tocca dove sei adesso." }
    }

    /// Posizione della fotocamera, solo se ARKit la considera affidabile.
    private func fotocamera() -> Punto? {
        #if targetEnvironment(simulator)
        // Camminata SIMULATA in tondo a circa 1 m/s, per provare il resto senza fotocamera.
        let t = ProcessInfo.processInfo.systemUptime * 0.8
        return Punto(2 + 1.4 * cos(t), 1.4, 1.5 + 1.1 * sin(t))
        #else
        guard let f = sessione.currentFrame, f.timestamp > ignoraFino, case .normal = f.camera.trackingState else { return nil }
        return Punto(simd_make_float3(f.camera.transform.columns.3))
        #endif
    }

    private func passo() {
        guard let flusso, let piano else { return }
        let f = fotocamera(), t = ProcessInfo.processInfo.systemUptime
        if fase == .cerca, f != nil { fase = .misura; avviso = nil; ultimoBuono = t }
        guard fase == .misura, let versoPianta else { return }
        #if !targetEnvironment(simulator)
        let ora = sessione.currentFrame?.timestamp ?? 0, fermo = ora == ultimoFotogramma
        ultimoFotogramma = ora
        // Fotocamera coperta, interrotta o posizione che salta: ARKit può ripartire spostato di metri, quindi ci si riorienta.
        let salto = f.flatMap { q in ultimaPosa.map { hypot(q.x - $0.x, q.z - $0.z) > 1 } } ?? false
        if f != nil && !fermo { ultimoBuono = t; ultimaPosa = f }
        if salto || t - ultimoBuono > 2 { orienta("Ho perso la posizione. I punti già presi restano."); return }
        #endif
        posizione = f.map { var p = versoPianta.applica($0); p.y = piano.quota; return p }
        let s = flusso.stato
        rete = s.rete
        finestra.append((t, s.byte)); finestra.removeAll { $0.t < t - 1.5 }
        adesso = rete == .attiva && finestra.count > 5 ? Double(s.byte - finestra[0].byte) * 8 / (t - finestra[0].t) / 1_000_000 : nil
        avviso = f == nil ? "Posizione persa: rallenta e inquadra la stanza."
            : s.rifiutato ? "\(computer) rifiuta il collegamento: riavvia il server Wi-Fi."
            : rete == .muta ? "\(computer) non risponde: segnale troppo debole, oppure computer spento."
            : rete == .assente ? "Qui il Wi-Fi non arriva." : nil
        // Prima del primo dato ricevuto non c'è nulla da misurare.
        guard s.byte > 0 || rete == .assente else { return }
        for x in raccolta.campione(t: t, byte: s.byte, p: posizione, rete: rete) {
            punti.append(MisuraWifi(pianoID: piano.id, stanzaID: piano.stanza(vicina: x.posizione)?.id, posizione: x.posizione,
                                    creata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()), ricezione: x.ricezione, computer: computer, percorsoID: percorso))
        }
    }

    /// Ferma tutto. Restituisce un messaggio se alcuni tratti non si possono attribuire.
    func termina() -> String? {
        guard fase != .spento else { return nil }
        ciclo?.cancel(); ciclo = nil; flusso?.chiudi(); flusso = nil; sessione.pause()
        let persi = raccolta.sospesi.count
        fase = .spento; azzera(); avviso = nil; primo = nil; mappa = nil
        return persi == 0 ? nil : "Alla fine \(computer) non rispondeva: tratti non salvati \(persi), perché non si sa se la causa è il Wi-Fi o il computer."
    }
    func svuota() { punti = [] }
}

/// Ricezione continua dal computer: conta solo i byte e si ricollega da sola.
final class FlussoWifi: Sendable {
    private struct Dati {
        var byte = 0, wifi = true, chiuso = false
        /// Collegato solo dal primo dato ricevuto: una connessione aperta e muta non dice nulla.
        var collegato = false
        var ultimoByte = 0.0, aperture = 0
        var c: NWConnection?
    }
    private let dati = Mutex(Dati())
    private let indirizzo: NWEndpoint
    private let coda = DispatchQueue(label: "pianta.flusso")
    private let percorso: NWPathMonitor

    init(_ e: NWEndpoint) {
        indirizzo = e
        #if targetEnvironment(simulator)
        percorso = NWPathMonitor()
        #else
        percorso = NWPathMonitor(requiredInterfaceType: .wifi)
        #endif
        percorso.pathUpdateHandler = { [weak self] p in self?.dati.withLock { $0.wifi = p.status == .satisfied } }
        percorso.start(queue: coda); coda.async { self.collega() }
    }

    private static var adesso: Double { ProcessInfo.processInfo.systemUptime }

    /// Senza dati da 1,5 secondi il computer è considerato muto, anche se la connessione sembra aperta.
    var stato: (byte: Int, rete: RaccoltaWifi.Rete, rifiutato: Bool) {
        dati.withLock { d in (d.byte, !d.wifi ? .assente : d.collegato && Self.adesso - d.ultimoByte < 1.5 ? .attiva : .muta, d.wifi && d.aperture >= 3) }
    }

    private func collega() {
        guard !dati.withLock({ $0.chiuso }) else { return }
        let c = NWConnection(to: indirizzo, using: ProvaWifi.parametri())
        dati.withLock { $0.c = c; $0.collegato = false; $0.ultimoByte = Self.adesso }
        c.stateUpdateHandler = { [weak self] s in
            guard let self else { return }
            switch s {
            case .ready:
                dati.withLock { $0.aperture += 1 }
                c.send(content: Data("PIANTA1 flusso\n".utf8), completion: .contentProcessed { _ in }); leggi(c)
            case .failed: c.cancel()
            case .cancelled: riprova(c)
            default: break
            }
        }
        c.start(queue: coda)
        controlla(c)
    }

    /// Una connessione che non si apre o si blocca va abbandonata: altrimenti resta appesa anche quando il segnale torna.
    private func controlla(_ c: NWConnection) {
        coda.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, dati.withLock({ $0.c === c }) else { return }
            if Self.adesso - dati.withLock({ $0.ultimoByte }) > 3 { c.cancel() } else { controlla(c) }
        }
    }

    private func riprova(_ c: NWConnection) {
        let ancora = dati.withLock { d in guard d.c === c else { return false }; d.collegato = false; d.c = nil; return !d.chiuso }
        if ancora { coda.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.collega() } }
    }

    private func leggi(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] d, _, fine, e in
            guard let self else { return }
            if let d, !d.isEmpty { dati.withLock { $0.byte += d.count; $0.collegato = true; $0.aperture = 0; $0.ultimoByte = Self.adesso } }
            if fine || e != nil { c.cancel() } else { leggi(c) }
        }
    }

    func chiudi() {
        percorso.cancel()
        dati.withLock { d in d.chiuso = true; return d.c }?.cancel()
    }
}

/// Immagine della fotocamera, solo mentre si cerca la posizione.
struct Fotocamera: UIViewRepresentable {
    let sessione: ARSession
    func makeUIView(context: Context) -> ARSCNView { let v = ARSCNView(); v.session = sessione; return v }
    func updateUIView(_ v: ARSCNView, context: Context) {}
}
