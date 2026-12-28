import CoreLocation
import CoreMotion
import Observation
import PiantaCore
import SwiftUI

/// Bussola del telefono, accesa solo mentre la schermata è aperta.
@MainActor @Observable
final class Bussola: NSObject, @preconcurrency CLLocationManagerDelegate {
    struct Lettura: Equatable { let azimut, errore: Double; let magnetico: Bool }
    struct Fallita: LocalizedError { let errorDescription: String? }

    private(set) var legge = false
    @ObservationIgnored private var ultima: CLHeading?
    @ObservationIgnored private let moto = CMMotionManager()
    @ObservationIgnored private lazy var gestore: CLLocationManager = {
        // La posizione serve solo a iOS per passare dal nord magnetico a quello vero: basta quella approssimata.
        let g = CLLocationManager(); g.delegate = self; g.desiredAccuracy = kCLLocationAccuracyKilometer; g.headingFilter = kCLHeadingFilterNone; return g
    }()

    func avvia() {
        #if !targetEnvironment(simulator)
        if gestore.authorizationStatus == .notDetermined { gestore.requestWhenInUseAuthorization() }
        gestore.startUpdatingHeading(); posizione()
        if moto.isDeviceMotionAvailable { moto.deviceMotionUpdateInterval = 0.1; moto.startDeviceMotionUpdates() }
        #endif
    }
    func ferma() { gestore.stopUpdatingHeading(); gestore.stopUpdatingLocation(); moto.stopDeviceMotionUpdates(); ultima = nil }

    private var permessa: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(gestore.authorizationStatus) }
    private func posizione() { if permessa { gestore.startUpdatingLocation() } }

    /// Due secondi da fermi, con il telefono piatto.
    func leggi() async throws -> Lettura {
        legge = true; defer { legge = false }
        #if targetEnvironment(simulator)
        // Lettura SIMULATA.
        try await Task.sleep(for: .milliseconds(300)); return Lettura(azimut: 30, errore: 5, magnetico: false)
        #else
        guard CLLocationManager.headingAvailable() else { throw Fallita(errorDescription: "Questo telefono non ha la bussola.") }
        // Il nord vero arriva qualche secondo dopo la posizione.
        for _ in 0..<50 where ultima == nil || (permessa && ultima!.trueHeading < 0) { try await Task.sleep(for: .milliseconds(100)) }
        guard let prima = ultima else { throw Fallita(errorDescription: "La bussola non risponde. Muovi il telefono disegnando un 8 e riprova.") }
        let magnetico = prima.trueHeading < 0
        var x = 0.0, y = 0.0, gradi: [Double] = [], errore = 0.0
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(100))
            guard let h = ultima, h.headingAccuracy >= 0, (h.trueHeading < 0) == magnetico else { throw Fallita(errorDescription: "La bussola è disturbata. Allontanati da metallo e magneti, muovi il telefono disegnando un 8 e riprova.") }
            if let g = moto.deviceMotion?.gravity, g.z > -0.94 { throw Fallita(errorDescription: "Tieni il telefono piatto, con lo schermo verso l'alto, finché la lettura finisce.") }
            let v = magnetico ? h.magneticHeading : h.trueHeading
            x += cos(v * .pi / 180); y += sin(v * .pi / 180); gradi.append(v); errore = max(errore, h.headingAccuracy)
        }
        let m = atan2(y, x) * 180 / .pi
        guard gradi.allSatisfy({ abs(remainder($0 - m, 360)) < 4 }) else { throw Fallita(errorDescription: "Il telefono si è mosso: tienilo fermo per due secondi e riprova.") }
        guard errore <= 30 else { throw Fallita(errorDescription: "Qui la bussola sbaglia di oltre 30°. Allontanati da metallo e magneti e riprova.") }
        return Lettura(azimut: m < 0 ? m + 360 : m, errore: max(errore, 3), magnetico: magnetico)
        #endif
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { posizione() }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) { ultima = h }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        // Con un disturbo forte iOS smette di dare la direzione: l'ultima non vale più.
        if (error as? CLError)?.code == .headingFailure { ultima = nil }
    }
    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}

/// Si indica un muro sulla pianta e ci si appoggia il telefono: la bussola dice com'è girata la casa.
struct NordView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var bussola = Bussola()
    @State private var muro: Disegno.Elemento?
    /// Giro scelto a mano, non ancora salvato.
    @State private var aMano: Double?
    @State private var errore: String?
    @State private var sostituire = false
    @State private var lettura: Task<Void, Never>?

    private var proprieta: Proprieta? { modello.trova(proprietaID) }
    private var piano: Piano? { proprieta?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    private var letture: [LetturaNord] { let s = Set(piano?.stanze.map(\.id) ?? []); return (proprieta?.nord ?? []).filter { s.contains($0.stanzaID) } }

    var body: some View {
        NavigationStack {
            if let piano {
                let nord = proprieta?.nord(su: pianoID)
                VStack(spacing: 0) {
                    pianta(piano, aMano ?? nord?.gradi).frame(height: 300)
                    List {
                        Section {
                            Label(muro == nil ? "Tocca un muro libero della stanza in cui sei, restando dalla sua parte." : "Appoggia al muro blu il bordo in alto del telefono, piatto e con lo schermo verso l'alto. La freccia mostra dove deve puntare.",
                                  systemImage: muro == nil ? "1.circle.fill" : "2.circle.fill")
                            Button { if letture.contains(where: { $0.modo == .aMano }) { sostituire = true } else { leggi() } } label: {
                                Group { if bussola.legge { ProgressView("Resta fermo…") } else { Label { Text("Leggi la bussola") } icon: { Image(systemName: "location.north.line").foregroundStyle(muro == nil ? Color.secondary : .white) } } }.frame(maxWidth: .infinity)
                            }.buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(muro == nil || bussola.legge)
                            if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.footnote) }
                        } footer: { Text("Stai lontano da termosifoni, elettrodomestici, casse e custodie con magneti. Ripeti su due o tre muri: se le letture concordano, il nord è affidabile.") }
                        if let nord { Section { Text(spiegazione(nord)).font(.footnote).accessibilityIdentifier("nord-esito") } }
                        if !letture.isEmpty {
                            Section("Letture su questo piano") {
                                ForEach(letture) { l in
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(piano.stanze.first { $0.id == l.stanzaID }.map { l.modo == .aMano ? "Indicato a mano" : $0.nome } ?? "")
                                            if daSistemare(l, piano) { Text("Non conta: prima sistema la stanza in Allinea stanze.").font(.footnote).foregroundStyle(.red) }
                                            Text("Pianta girata di \(gradi(l.gradi))" + (l.modo == .aMano ? "" : " · errore stimato ± \(Int(l.errore.rounded(.up)))°") + (l.magnetico ? " · nord magnetico" : "")).font(.footnote).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button("Elimina lettura", systemImage: "trash", role: .destructive) { salva { v in v.removeAll { $0.id == l.id } } }.labelStyle(.iconOnly).buttonStyle(.borderless)
                                    }
                                }
                            }
                        }
                        Section {
                            HStack {
                                Button("Gira a sinistra di 1 grado", systemImage: "rotate.left") { gira(-1) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                                Slider(value: Binding { aMano ?? nord?.gradi ?? 0 } set: { aMano = $0.rounded() }, in: -180...180).accessibilityLabel("Giro della pianta").accessibilityValue(gradi(aMano ?? nord?.gradi ?? 0))
                                Button("Gira a destra di 1 grado", systemImage: "rotate.right") { gira(1) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                            }.buttonStyle(.borderless)
                            if aMano != nil {
                                Button("Usa questo nord", systemImage: "checkmark") { salvaAMano(piano) }
                                Button("Lascia com'era", systemImage: "arrow.uturn.backward") { aMano = nil }
                            }
                        } header: { Text("Gira a mano") } footer: { Text("Se sai già com'è girata la casa, per esempio da una mappa. Sostituisce le letture di questo piano.") }
                    }
                }
                .navigationTitle("Nord, \(piano.nome)").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { salvaAMano(piano); if aMano == nil { chiudi() } } } }
            }
        }
        .confirmationDialog("Sostituire il nord indicato a mano?", isPresented: $sostituire, titleVisibility: .visible) {
            Button("Leggi la bussola e sostituisci", role: .destructive) { leggi() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("In casa la bussola è di solito meno precisa di una mappa.") }
        .onAppear { bussola.avvia() }
        .onDisappear { lettura?.cancel(); bussola.ferma() }
    }

    private func pianta(_ piano: Piano, _ nord: Double?) -> some View {
        GeometryReader { geo in
            if let v = Inquadratura(piano, geo.size, nord: nord) {
                ZStack(alignment: .topLeading) {
                    PiantaCanvas(piano: piano, sigle: false, nomi: true, nord: nord).contentShape(.rect)
                        .onTapGesture { p in if !bussola.legge { muro = vicino(p, piano, v); errore = nil } }
                        .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome): tocca il muro a cui ti appoggi").accessibilityValue(nord.map { "Girata di \(gradi($0))" } ?? "Nord sconosciuto").accessibilityIdentifier("pianta-nord")
                        // I muri si scelgono anche con VoiceOver, dalle azioni della pianta.
                        .accessibilityActions { ForEach(muri(piano)) { m in Button("Muro \(m.sigla), \(m.stanza)") { muro = m; errore = nil } } }
                    if let muro {
                        let m = v.schermo(muro.medio), d = v.verso(muro.interno), da = CGPoint(x: m.x + d.x * 44, y: m.y + d.y * 44), a = CGPoint(x: m.x + d.x * 8, y: m.y + d.y * 8)
                        Path { $0.move(to: v.schermo(muro.a)); $0.addLine(to: v.schermo(muro.b)) }.stroke(.blue, style: StrokeStyle(lineWidth: 7, lineCap: .round)).allowsHitTesting(false)
                        Path {
                            $0.move(to: da); $0.addLine(to: a)
                            for s in [-1.0, 1] { $0.move(to: a); $0.addLine(to: CGPoint(x: a.x + d.x * 11 - s * d.y * 8, y: a.y + d.y * 11 + s * d.x * 8)) }
                        }.stroke(.blue, style: StrokeStyle(lineWidth: 4, lineCap: .round)).allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func muri(_ piano: Piano) -> [Disegno.Elemento] { Disegno(piano).elementi.filter { $0.superficie.tipo == .muro && $0.superficie.larghezza >= 0.3 } }
    /// Una stanza provvisoria può essere girata rispetto alle altre.
    private func daSistemare(_ l: LetturaNord, _ piano: Piano) -> Bool { piano.stanze.contains(where: \.posata) && piano.stanze.contains { $0.id == l.stanzaID && !$0.posata } }

    /// La faccia più vicina al dito; fra le due di uno stesso muro, quella della stanza toccata.
    private func vicino(_ p: CGPoint, _ piano: Piano, _ v: Inquadratura) -> Disegno.Elemento? {
        let q = v.punto(p, quota: piano.quota), qui = piano.stanza(in: q)?.superfici.map(\.id)
        func distanza(_ e: Disegno.Elemento) -> Double {
            let a = v.schermo(e.a), b = v.schermo(e.b), dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
            let t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) : 0
            return hypot(a.x + t * dx - p.x, a.y + t * dy - p.y)
        }
        func estranea(_ e: Disegno.Elemento) -> Bool { qui.map { !$0.contains(e.id) } ?? false }
        return muri(piano).map { ($0, distanza($0) + (estranea($0) ? 12 : 0)) }.filter { $0.1 <= 36 }.min { $0.1 < $1.1 }?.0
    }

    private func leggi() {
        guard let muro, let stanza = piano?.stanze.first(where: { $0.superfici.contains { $0.id == muro.id } }) else { return }
        errore = nil
        lettura = Task {
            do {
                let l = try await bussola.leggi()
                let suo = Set(piano?.stanze.map(\.id) ?? [])
                aMano = nil
                salva { v in
                    // Una lettura vera sostituisce il nord messo a mano su questo piano.
                    v.removeAll { $0.modo == .aMano && suo.contains($0.stanzaID) }
                    v.append(LetturaNord(stanzaID: stanza.id, verso: Punto(-muro.interno.x, 0, -muro.interno.z), azimut: l.azimut, errore: l.errore, creata: Date(), modo: .bussola, magnetico: l.magnetico))
                }
                self.muro = nil
            } catch is CancellationError {} catch { errore = error.localizedDescription }
        }
    }

    private func gira(_ g: Double) {
        let n = (aMano ?? proprieta?.nord(su: pianoID)?.gradi ?? 0).rounded() + g
        aMano = n > 180 ? n - 360 : n < -180 ? n + 360 : n
    }
    private func salvaAMano(_ piano: Piano) {
        guard let g = aMano, let s = Allineamento.riferimento(piano.stanze.contains(where: \.posata) ? piano.stanze.filter(\.posata) : piano.stanze) else { return }
        let suo = Set(piano.stanze.map(\.id))
        salva { v in
            v.removeAll { suo.contains($0.stanzaID) }
            v.append(LetturaNord(stanzaID: s.id, verso: Punto(0, 0, -1), azimut: g < 0 ? g + 360 : g, errore: 1, creata: Date(), modo: .aMano))
        }
        if errore == nil { aMano = nil }
    }
    private func salva(_ f: (inout [LetturaNord]) -> Void) { errore = modello.modificaNord(proprietaID, f) }

    private func gradi(_ g: Double) -> String { "\(Int(g.rounded()))°" }
    private func spiegazione(_ n: Nord) -> String {
        let incerto = n.errore.map { " Incertezza stimata ± \(Int($0.rounded(.up)))°." } ?? ""
        var t = switch n.fonte { case .bussola: "Nord dalla bussola.\(incerto)"; case .bandierine: "Nord dalle bandierine GPS.\(incerto)"; case .aMano: "Nord indicato a mano." }
        if !n.suo { t += " Viene da un altro piano: è giusto solo se i due piani sono già sovrapposti." }
        if n.discordanza > 10 { t += " Le letture non concordano: elimina quella sbagliata o ripetila lontano dal metallo." }
        if let c = n.contrasto { t += " Attenzione: \(c.descrizione(n)). Controlla quale è giusto." }
        return t
    }
}
