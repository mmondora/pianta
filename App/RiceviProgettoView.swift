import PiantaCore
import SwiftUI
import UniformTypeIdentifiers

/// Un file `.pianta` aperto, già confrontato con ciò che c'è qui. Finché non si conferma non cambia niente (R60).
struct Arrivo: Identifiable {
    let id = UUID()
    var pacchetto: Pacchetto?
    var situazione = Situazione.nuovo
    var differenze: [String] = []
    var errore: String?
    /// Nil se si riceve per la prima volta.
    var locale: Proprieta?
    /// Parti che si avevano e che questo file non contiene.
    var mancano: [ParteCondivisa] = []
}

extension UTType { static let progettoPianta = UTType(exportedAs: "local.pianta.progetto") }

func giorno(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT"))) }

struct RiceviProgettoView: View {
    let arrivo: Arrivo
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var errore: String?
    @State private var lavoro = false
    @State private var confermaAutore = false

    var body: some View {
        NavigationStack {
            List {
                if let e = arrivo.errore { Label(e, systemImage: "exclamationmark.triangle").accessibilityIdentifier("arrivo-esito") }
                if let k = arrivo.pacchetto { contenuto(k) }
                if let errore { Label(errore, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
            .safeAreaInset(edge: .bottom) { if arrivo.pacchetto != nil { Text("Se chiudi senza scegliere non cambia niente. Per rivedere il file dovrai aprirlo di nuovo, o fartelo rimandare.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding() } }
            .navigationTitle("Progetto ricevuto").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { chiudi() } } }
        }
        .disabled(lavoro).interactiveDismissDisabled(lavoro)
    }

    @ViewBuilder private func contenuto(_ k: Pacchetto) -> some View {
        let t = k.testa
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(k.proprieta.nome).font(.title3.bold())
                Text("Versione \(t.numero) · \(giorno(t.creata))").foregroundStyle(.secondary).accessibilityIdentifier("arrivo-versione")
                if let n = t.nota { Text(n) }
            }
            LabeledContent("Stanze", value: "\(k.proprieta.stanze.count)")
        } footer: { Text(t.destinazione == .mio ? "Viene da un tuo dispositivo: contiene tutto, e potrai modificarlo." : t.parti.isEmpty ? "Da guardare. Posizione, impianti e Wi-Fi non sono nel file." : "Da guardare. Comprende " + t.parti.map(\.nome).formatted(.list(type: .and).locale(Locale(identifier: "it_IT"))) + ".") }
        Section { Text(spiega(k)).accessibilityIdentifier("arrivo-esito"); ForEach(arrivo.differenze, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) } }
        Section { azioni(k) } footer: { if sostituisce { Text("Quello che c'è adesso resta in Versioni precedenti, e puoi tornare a com'era.") } }
    }

    private var sostituisce: Bool { switch arrivo.situazione { case .piuNuova, .partiDiverse, .conflitto, .diventaAutore, .cambiataQui: true; case .piuVecchia: siPuoTornare; default: false } }
    /// Un vecchio file dell'autore non serve a chi guarda, né il contrario.
    private var siPuoTornare: Bool { arrivo.locale.map { modello.soloLettura($0.id) } == (arrivo.pacchetto?.testa.destinazione == .altri) }
    private func spiega(_ k: Pacchetto) -> String {
        let n = k.testa.numero, ricevuto = arrivo.locale.map { modello.soloLettura($0.id) } ?? false
        func elenco(_ p: [ParteCondivisa]) -> String { p.map(\.nome).formatted(.list(type: .and).locale(Locale(identifier: "it_IT"))) }
        switch arrivo.situazione {
        case .nuovo: return "Non hai ancora questo progetto."
        case .piuNuova(let m): return (m == n ? "Hai un'altra versione \(m), che questa sostituisce." : "Tu hai la versione \(m).") + (arrivo.mancano.isEmpty ? "" : " Questa non contiene \(elenco(arrivo.mancano)): nella tua ci sono.")
        case .uguale: return "Hai già la versione \(n)."
        case .cambiataQui(let m): return "Hai già la versione \(m), ma qui il contenuto è diverso" + (ricevuto ? "." : ": l'hai cambiato dopo.") + " Il file lo riporterebbe a com'era."
        case .partiDiverse(let a, let b): return "Hai già la versione \(n)." + (a.isEmpty ? "" : " Questo file aggiunge \(elenco(a)).") + (b.isEmpty ? "" : " Non contiene più \(elenco(b)).")
        case .giaUguale: return "È già uguale a quello che hai."
        case .piuVecchia(let m): return m == n ? "Hai già superato questa versione \(n)." : "Hai già la versione \(m), più recente di questa."
        case .conflitto(let m):
            if ricevuto { return "Questo file non continua la versione\(m.map { " \($0)" } ?? "") che hai: viene da un altro dispositivo dell'autore." }
            return m == nil ? "Il progetto è diverso qui e nel file, e non so quale venga prima. Scegli quale tenere." : "Modificato su tutti e due i dispositivi. Scegli quale tenere: le modifiche non si uniscono."
        case .ridotta: return "Questo è il tuo progetto, in una copia ridotta per un'altra persona. Non ho cambiato niente."
        case .diventaAutore: return "Questo progetto finora lo guardavi soltanto. Il file ti rende autore: potrai modificarlo. Accettalo solo se il progetto è tuo."
        }
    }

    @ViewBuilder private func azioni(_ k: Pacchetto) -> some View {
        switch arrivo.situazione {
        case .nuovo: Button("Aggiungi", systemImage: "plus") { ricevi(k) }
        case .piuNuova(let m): Button("Aggiorna alla versione \(k.testa.numero)", systemImage: "arrow.down.circle") { ricevi(k) }; Button("Tieni la \(m)") { chiudi() }
        case .partiDiverse: Button("Aggiorna", systemImage: "arrow.down.circle") { ricevi(k) }; Button("Lascia com'è") { chiudi() }
        case .conflitto: Button("Usa quella arrivata", systemImage: "arrow.down.circle") { ricevi(k) }; Button("Tieni la mia", systemImage: "iphone") { tieni(k) }
        case .diventaAutore:
            Button("Diventa autore e aggiorna", systemImage: "person.badge.key") { confermaAutore = true }
                .confirmationDialog("Il progetto è tuo?", isPresented: $confermaAutore, titleVisibility: .visible) { Button("Sì, è mio") { ricevi(k) }; Button("Annulla", role: .cancel) {} } message: { Text("Se è di un'altra persona, chiedile il file per un'altra persona.") }
            Button("Lascia com'è") { chiudi() }
        case .cambiataQui: Button("Tieni com'è") { chiudi() }; Button("Usa quella del file", systemImage: "arrow.uturn.backward") { ricevi(k) }
        case .piuVecchia: Button("Ho capito") { chiudi() }; if siPuoTornare { Button("Usa comunque questa", systemImage: "arrow.uturn.backward") { fai { try await modello.ricevi(k, comunque: true) } } }
        case .uguale, .giaUguale, .ridotta: Button("Ho capito") { chiudi() }
        }
    }

    private func ricevi(_ k: Pacchetto) { fai { try await modello.ricevi(k) } }
    private func tieni(_ k: Pacchetto) { fai { try modello.tieniLaMia(k) } }
    private func fai(_ f: @escaping () async throws -> Void) {
        lavoro = true; errore = nil
        Task { do { try await f(); lavoro = false; chiudi() } catch { errore = "Non riuscito: \(error.localizedDescription)"; lavoro = false } }
    }
}

/// In cima alla pagina di un progetto ricevuto: che versione è, e come farne una propria (R59).
struct ProgettoRicevuto: View {
    let proprieta: Proprieta
    let stato: StatoCondivisione
    @Environment(ModelloApp.self) private var modello
    @State private var chiede = false
    @State private var nome = ""
    @State private var fatta: String?

    var body: some View {
        Section {
            Label {
                VStack(alignment: .leading) {
                    Text(stato.attuale.map { "Versione \($0.numero)" + ($0.ricevuta.map { ", ricevuta il \(giorno($0))" } ?? "") } ?? "Progetto ricevuto").accessibilityIdentifier("versione-ricevuta")
                    if let n = stato.attuale?.nota { Text(n).font(.footnote).foregroundStyle(.secondary) }
                }
            } icon: { Image(systemName: "eye") }
            Button("Fai una copia mia", systemImage: "plus.square.on.square") { nome = proprieta.nome + ", copia mia"; chiede = true }
        } footer: { Text("È di un'altra persona: si guarda soltanto. La copia è un progetto tuo, che puoi modificare e che non riceve gli aggiornamenti.") }
        .alert("Fai una copia mia", isPresented: $chiede) {
            TextField("Nome", text: $nome).accessibilityIdentifier("nome-copia")
            Button("Crea") { fatta = modello.copiaMia(proprieta.id, nome: nome).map { "\($0.nome) è nell'elenco delle proprietà." } }
            Button("Annulla", role: .cancel) {}
        }
        .alert("Copia creata", isPresented: Binding { fatta != nil } set: { if !$0 { fatta = nil } }) { Button("OK") {} } message: { Text(fatta ?? "") }
    }
}
