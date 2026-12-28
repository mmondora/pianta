import Foundation
import Network
import PiantaCore
import Synchronization

/// Prova la rete verso `Strumenti/server-wifi.mjs`. Usa solo il Wi-Fi: mai la rete cellulare né il cavo USB.
enum ProvaWifi {
    static let porta: NWEndpoint.Port = 47800, servizio = "_pianta-wifi._tcp"
    static let durata = 3.0

    struct Esito: Sendable { let ricezione, invio, ritardo, ritardoPeggiore: Double }

    static func parametri() -> NWParameters {
        let tcp = NWProtocolTCP.Options(); tcp.noDelay = true
        let p = NWParameters(tls: nil, tcp: tcp)
        // Il simulatore usa la rete del Mac, che può essere via cavo.
        #if !targetEnvironment(simulator)
        p.requiredInterfaceType = .wifi
        #endif
        return p
    }

    static func misura(_ e: NWEndpoint, fase: @MainActor @Sendable (String) -> Void) async throws -> Esito {
        await fase("Ritardo…"); let r = try await ritardo(e)
        await fase("Ricezione…"); let g = try await ricezione(e)
        await fase("Invio…"); let s = try await invio(e)
        return Esito(ricezione: g, invio: s, ritardo: r.0, ritardoPeggiore: r.1)
    }

    private static func ritardo(_ e: NWEndpoint) async throws -> (Double, Double) {
        let c = try await Canale(e, comando: "ritardo", limite: 5); defer { c.chiudi() }
        var v: [Double] = [], sospeso = 0.0
        for _ in 0..<40 {
            let t = ContinuousClock.now
            guard (try? await c.invia(Data([1]))) != nil, let d = try? await c.ricevi(), !d.isEmpty else {
                try Task.checkCancellation()
                guard c.scaduto else { throw Errore.interrotta }
                // La risposta in attesa allo scadere è durata almeno così: è il caso peggiore, non va persa.
                sospeso = (ContinuousClock.now - t) / .milliseconds(1); v.append(sospeso); break
            }
            v.append((ContinuousClock.now - t) / .milliseconds(1))
            if c.scaduto { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        guard sospeso < 6000, let a = MisuraWifi.percentile(v, 0.5), let b = MisuraWifi.percentile(v, 0.95) else { throw Errore.interrotta }
        return (a, max(b, sospeso))
    }

    private static func ricezione(_ e: NWEndpoint) async throws -> Double {
        let c = try await Canale(e, comando: "giu", limite: durata); defer { c.chiudi() }
        let t0 = ContinuousClock.now
        var n = 0, v: [(t: Double, byte: Int)] = []
        while let d = try? await c.ricevi(), !d.isEmpty { n += d.count; v.append(((ContinuousClock.now - t0) / .seconds(1), n)) }
        return MisuraWifi.velocita(v, fine: try controlla(c, t0))
    }

    private static func invio(_ e: NWEndpoint) async throws -> Double {
        let c = try await Canale(e, comando: "su", limite: durata); defer { c.chiudi() }
        let t0 = ContinuousClock.now, blocco = Data((0..<65536).map { _ in UInt8.random(in: 0...255) })
        async let manda: Void = { while !Task.isCancelled, (try? await c.invia(blocco)) != nil {} }()
        // Contano i byte arrivati al computer, non quelli messi in coda dal telefono.
        var v: [(t: Double, byte: Int)] = [], resto = ""
        while let d = try? await c.ricevi(), !d.isEmpty {
            var righe = (resto + String(decoding: d, as: UTF8.self)).components(separatedBy: "\n")
            resto = righe.removeLast()
            if let n = righe.last.flatMap({ Int($0) }) { v.append(((ContinuousClock.now - t0) / .seconds(1), n)) }
        }
        let fine = Result { try controlla(c, t0) }
        c.chiudi(); await manda
        return MisuraWifi.velocita(v, fine: try fine.get())
    }

    /// Un trasferimento finito prima del limite, o con l'app sospesa nel mezzo, non è una velocità.
    private static func controlla(_ c: Canale, _ t0: ContinuousClock.Instant) throws -> Double {
        try Task.checkCancellation()
        let t = (ContinuousClock.now - t0) / .seconds(1)
        guard c.scaduto, t < durata + 1 else { throw Errore.interrotta }
        return max(durata, t)
    }

    enum Errore: LocalizedError {
        case irraggiungibile, interrotta
        var errorDescription: String? {
            switch self {
            case .irraggiungibile: "Il computer non risponde. Controlla che il telefono sia sul Wi-Fi di casa, che il server sia avviato e che Pianta possa usare la rete locale (Impostazioni, Privacy e sicurezza, Rete locale)."
            case .interrotta: "Collegamento caduto durante la prova. Riprova nello stesso punto."
            }
        }
    }

    /// Una connessione che si chiude da sola allo scadere del limite: nessuna attesa resta appesa.
    private final class Canale: Sendable {
        private let c: NWConnection
        private let limiteRaggiunto = Mutex(false)
        /// Vero se la connessione è stata chiusa dal proprio limite di tempo e non da un guasto.
        var scaduto: Bool { limiteRaggiunto.withLock { $0 } }
        private static let coda = DispatchQueue(label: "pianta.wifi")

        init(_ e: NWEndpoint, comando: String, limite: Double) async throws {
            let c = NWConnection(to: e, using: ProvaWifi.parametri()); self.c = c
            let aperta = await withTaskCancellationHandler {
                await withCheckedContinuation { (k: CheckedContinuation<Bool, Never>) in
                    // Tutto sulla stessa coda seriale: si risponde una volta sola.
                    nonisolated(unsafe) var risposto = false
                    @Sendable func rispondi(_ ok: Bool) { if !risposto { risposto = true; k.resume(returning: ok) } }
                    c.stateUpdateHandler = { s in
                        switch s { case .ready: rispondi(true); case .failed, .cancelled: rispondi(false); default: break }
                    }
                    c.start(queue: Self.coda)
                    Self.coda.asyncAfter(deadline: .now() + 6) { if !risposto { c.cancel(); rispondi(false) } }
                }
            } onCancel: { c.cancel() }
            guard aperta else { c.cancel(); try Task.checkCancellation(); throw Errore.irraggiungibile }
            try await invia(Data("PIANTA1 \(comando)\n".utf8))
            Self.coda.asyncAfter(deadline: .now() + limite) { [weak self] in self?.limiteRaggiunto.withLock { $0 = true }; c.cancel() }
        }

        func invia(_ d: Data) async throws {
            try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, any Error>) in
                c.send(content: d, completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } })
            }
        }
        /// Dati vuoti: l'altro lato ha chiuso.
        func ricevi() async throws -> Data {
            try await withCheckedThrowingContinuation { k in
                c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { d, _, _, e in
                    if let d, !d.isEmpty { k.resume(returning: d) } else if let e { k.resume(throwing: e) } else { k.resume(returning: Data()) }
                }
            }
        }
        func chiudi() { c.cancel() }
    }
}

/// Cerca in rete il computer che ha avviato il server.
@MainActor @Observable
final class CercaComputer {
    private(set) var trovato: (nome: String, indirizzo: NWEndpoint)?
    private var cerca: NWBrowser?

    func avvia() {
        guard cerca == nil else { return }
        let b = NWBrowser(for: .bonjour(type: ProvaWifi.servizio, domain: nil), using: ProvaWifi.parametri())
        b.browseResultsChangedHandler = { [weak self] r, _ in
            let e = r.map(\.endpoint).sorted { "\($0)" < "\($1)" }.first
            MainActor.assumeIsolated {
                // Dove il Wi-Fi non arriva il computer sparisce: si tiene l'ultimo, così la prova si può fare e fallisce davvero.
                if let e, case .service(let nome, _, _, _) = e { self?.trovato = (nome, e) }
            }
        }
        b.start(queue: .main); cerca = b
    }
    func ferma() { cerca?.cancel(); cerca = nil }
}
