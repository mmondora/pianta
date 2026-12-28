import PiantaCore
import SwiftUI

/// Valori per stanza di una camminata, da soli o confrontati con quelli di un'altra.
struct RiepilogoWifiView: View {
    let piano: Piano
    let camminate: [CamminataWifi]
    @Environment(\.dismiss) private var chiudi
    @State private var unaID: UUID?
    @State private var altraID: UUID?

    init(piano: Piano, camminate: [CamminataWifi], scelta: UUID?) {
        self.piano = piano; self.camminate = camminate
        // In partenza: quella mostrata in pianta e la precedente.
        let i = camminate.firstIndex { $0.id == scelta } ?? 0
        _unaID = State(initialValue: camminate.indices.contains(i) ? camminate[i].id : nil)
        _altraID = State(initialValue: camminate.indices.contains(i + 1) ? camminate[i + 1].id : nil)
    }

    /// In ordine di data, qualunque sia l'ordine di scelta: "prima" è sempre la più vecchia.
    private var coppia: [CamminataWifi] { camminate.filter { $0.id == unaID || $0.id == altraID }.sorted { $0.inizio < $1.inizio } }
    private var dopo: CamminataWifi? { coppia.last }
    private var prima: CamminataWifi? { coppia.count == 2 ? coppia.first : nil }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Camminata", selection: $unaID) { ForEach(camminate) { Text(nomeCamminata($0)).tag(Optional($0.id)) } }
                    if camminate.count > 1 {
                        Picker("Confronta con", selection: $altraID) {
                            Text("Nessuna").tag(UUID?.none)
                            ForEach(camminate.filter { $0.id != unaID }) { Text(nomeCamminata($0)).tag(Optional($0.id)) }
                        }
                    }
                }
                if let dopo {
                    let a = RiepilogoWifi.perStanza(dopo.misure, in: piano), b = prima.map { RiepilogoWifi.perStanza($0.misure, in: piano) } ?? [:]
                    Section {
                        ForEach(piano.stanze) { s in riga(s.nome, a[s.id], b[s.id]) }
                        let fuori = dopo.misure.count - a.values.reduce(0) { $0 + $1.punti }
                        if fuori > 0 { Text("Punti fuori dalle stanze: \(fuori)").foregroundStyle(.secondary) }
                    } header: { Text("Ricezione, Mbit/s · \(nomeCamminata(dopo))") } footer: {
                        Text("Valore tipico: metà dei punti va più veloce, metà più piano. Il minimo mostra le zone deboli che il valore tipico nasconde." + (prima == nil ? "" : " Le differenze piccole, o con meno di \(RiepilogoWifi.minimoPunti) punti, non sono significative."))
                    }
                    if let prima, prima.misure.first?.computer != dopo.misure.first?.computer {
                        Label("Le due camminate usano computer diversi: il confronto può ingannare.", systemImage: "exclamationmark.triangle").font(.footnote)
                    }
                }
            }
            .onChange(of: unaID) { if altraID == unaID { altraID = nil } }
            .navigationTitle("Wi-Fi per stanza").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { chiudi() } } }
        }
    }

    @ViewBuilder private func riga(_ nome: String, _ a: RiepilogoWifi?, _ b: RiepilogoWifi?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(nome).font(.headline)
            if let a {
                Text("Tipico \(numeroWifi(a.tipico)) · minimo \(numeroWifi(a.minimo)) · punti \(a.punti)")
                if let b {
                    let (testo, icona, colore): (String, String, Color) = switch RiepilogoWifi.esito(prima: b, dopo: a) {
                    case .migliore: ("Migliorata", "arrow.up.circle.fill", .green)
                    case .peggiore: ("Peggiorata", "arrow.down.circle.fill", .red)
                    case .uguale: ("Senza differenze chiare", "equal.circle.fill", .gray)
                    case .pochiPunti: ("Pochi punti per confrontare", "questionmark.circle.fill", .gray)
                    }
                    Label { Text("\(testo): prima tipico \(numeroWifi(b.tipico)), minimo \(numeroWifi(b.minimo))") } icon: { Image(systemName: icona).foregroundStyle(colore) }.font(.footnote)
                }
            } else { Text("Non misurata").foregroundStyle(.secondary) }
        }.accessibilityElement(children: .combine)
    }
}

func nomeCamminata(_ c: CamminataWifi) -> String { c.inizio.formatted(.dateTime.day().month().hour().minute().second()) }
func numeroWifi(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(v < 10 ? 1 : 0))) }

extension MisuraWifi.Giudizio {
    var colore: Color { switch self { case .buono: .green; case .medio: .yellow; case .debole: .orange; case .assente: .red } }
    var icona: String { switch self { case .buono: "checkmark"; case .medio: "minus"; case .debole: "exclamationmark"; case .assente: "wifi.slash" } }
}
