import Network
import PiantaCore
import SwiftUI

/// Punti misurati, access point e colore di ogni stanza secondo il valore tipico. Fra un punto e l'altro non si stima nulla.
struct WifiView: View {
    let proprietaID: UUID
    let pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var cerca = CercaComputer()
    @State private var qui: Punto?
    @State private var sceltaID: UUID?
    @State private var fase: String?
    @State private var errore: String?
    /// Vero solo se è fallita la prova, non il salvataggio.
    @State private var senzaRisposta = false
    @State private var daSalvare: MisuraWifi?
    @State private var conferma = false
    @State private var scriviIndirizzo = false
    @Environment(\.scenePhase) private var scena
    @State private var prova: Task<Void, Never>?
    @State private var cammino = CamminoWifi()
    @State private var avvio = false
    private var cammina: Bool { cammino.fase != .spento }
    @State private var accessPointID: UUID?
    @State private var rinomina = false
    @State private var nome = ""
    @State private var riepilogo = false
    /// Access point com'erano all'ultimo orientamento: se era sbagliato, si torna qui.
    @State private var accessPointSicuri: [AccessPoint] = []
    @State private var daEliminare: UUID?
    /// Nil: tutte. Le misure da fermi si vedono sempre.
    @State private var camminataID: UUID?
    /// Solo se la ricerca automatica non trova il computer.
    @AppStorage("wifiIndirizzo") private var indirizzo = ""

    private var piano: Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    private var misure: [MisuraWifi] { (modello.trova(proprietaID)?.wifi ?? []).filter { $0.pianoID == pianoID } }
    private var accessPoint: [AccessPoint] { (modello.trova(proprietaID)?.accessPoint ?? []).filter { $0.pianoID == pianoID } }
    private var camminate: [CamminataWifi] { CamminataWifi.elenco(misure) }
    private var visibili: [MisuraWifi] {
        // Mentre si cammina si vede solo la camminata in corso.
        if cammina || camminataInSospeso { return cammino.punti }
        return misure.filter { $0.percorsoID == nil || camminataID == nil || $0.percorsoID == camminataID }
    }
    /// Gli stessi dati del riepilogo. Le misure da fermi colorano le stanze solo se non ci sono camminate.
    private var tinte: [UUID: Color] {
        guard let piano else { return [:] }
        let c = visibili.filter { $0.percorsoID != nil }
        return RiepilogoWifi.perStanza(c.isEmpty && camminate.isEmpty ? visibili : c, in: piano).mapValues(\.giudizio.colore)
    }
    private var manuale: String { indirizzo.trimmingCharacters(in: .whitespaces) }
    private var computer: (nome: String, indirizzo: NWEndpoint)? {
        cerca.trovato ?? (MisuraWifi.indirizzoLocale(manuale) ? (manuale, .hostPort(host: NWEndpoint.Host(manuale), port: ProvaWifi.porta)) : nil)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if cammino.fase == .cerca { Fotocamera(sessione: cammino.sessione) } else if let piano { mappa(piano) }
                // Altezza fissa: se il pannello cresce, la pianta si sposta sotto il dito.
                Group { if cammina { pannelloCammino } else { pannello } }.padding().frame(maxWidth: .infinity, alignment: .leading).frame(height: 290).background(.bar)
            }
            .navigationTitle("Wi-Fi · \(piano?.nome ?? "")").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !cammina && !camminate.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu("Camminate", systemImage: "square.3.layers.3d") {
                            Picker("Camminata", selection: $camminataID) { Text("Tutte").tag(UUID?.none); ForEach(camminate) { Text(nomeCamminata($0)).tag(Optional($0.id)) } }
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) { Button("Wi-Fi per stanza", systemImage: "list.bullet.rectangle") { riepilogo = true } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { if fermaCammino() { chiudi() } } }
            }
        }
        .sheet(isPresented: $riepilogo) { if let piano { RiepilogoWifiView(piano: piano, camminate: camminate, scelta: camminataID) } }
        .alert("Nome dell'access point", isPresented: $rinomina) {
            TextField("Nome", text: $nome)
            Button("Salva") {
                let n = nome.trimmingCharacters(in: .whitespacesAndNewlines)
                if !n.isEmpty { errore = modello.modificaAccessPoint(proprietaID) { a in if let i = a.firstIndex(where: { $0.id == accessPointID }) { a[i].nome = n } } }
            }
            Button("Annulla", role: .cancel) {}
        }
        // Un dettaglio aperto deve riguardare ciò che si vede in pianta.
        .onChange(of: camminataID) { if !visibili.contains(where: { $0.id == sceltaID }) { sceltaID = nil } }
        .onChange(of: cammino.fase) { if cammino.fase == .misura { accessPointSicuri = accessPoint } }
        .confirmationDialog("Eliminare tutta la camminata?", isPresented: Binding { daEliminare != nil } set: { if !$0 { daEliminare = nil } }, titleVisibility: .visible, presenting: daEliminare) { c in
            Button("Elimina", role: .destructive) {
                errore = modello.modificaWifi(proprietaID) { $0.removeAll { $0.percorsoID == c } }
                if errore == nil { sceltaID = nil; camminataID = camminate.first?.id }
            }
            Button("Annulla", role: .cancel) {}
        } message: { c in Text(camminate.first { $0.id == c }.map { "\(nomeCamminata($0)), punti: \($0.misure.count). Potrai recuperarla da Eliminati." } ?? "") }
        .onAppear { camminataID = camminate.first?.id; cerca.avvia(); UIApplication.shared.isIdleTimerDisabled = true }
        .task { try? await Task.sleep(for: .seconds(5)); if cerca.trovato == nil { scriviIndirizzo = true } }
        // Con l'app sospesa la prova darebbe un numero falso.
        .onChange(of: scena) { if scena == .background { fermaCammino() }; if scena == .background, fase != nil { prova?.cancel(); errore = "Prova annullata: tieni Pianta aperta fino alla fine." } }
        .confirmationDialog("Qui il Wi-Fi non arriva?", isPresented: $conferma, titleVisibility: .visible) {
            Button("Sì, segna il punto") { if let qui { salva(nuova(nil, qui, nil)) } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Segnalo solo se in questo punto il telefono perde il Wi-Fi. Se il Wi-Fi c'è, il problema è il computer.") }
        .onDisappear { prova?.cancel(); fermaCammino(); cerca.ferma(); UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func mappa(_ piano: Piano) -> some View {
        GeometryReader { geo in
            let nord = modello.trova(proprietaID)?.nord(su: piano.id)?.gradi
            if let v = Inquadratura(piano, geo.size, nord: nord) {
                ZStack(alignment: .topLeading) {
                    PiantaCanvas(piano: piano, tinte: tinte, nord: nord)
                        // Tocco e area solo sul disegno: messi sul contenitore, coprirebbero anche i segni.
                        .contentShape(.rect)
                        .onTapGesture { p in
                            if cammina { cammino.tocco(v.punto(p, quota: piano.quota)); return }
                            guard !occupato else { return }
                            // Dopo una camminata SwiftUI passa alla pianta anche tocchi fatti al centro di un segno: lo si riconosce dalla distanza.
                            if tocca(p, v) { return }
                            errore = nil; senzaRisposta = false; sceltaID = nil; accessPointID = nil
                            qui = v.punto(p, quota: piano.quota)
                        }
                        .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome)").accessibilityIdentifier("pianta-wifi")
                    ForEach(visibili) { m in
                        let q = v.schermo(m.posizione)
                        // offset e non position: così anche VoiceOver tocca il segno e non il centro della pianta.
                        Button { sceltaID = m.id; accessPointID = nil; qui = nil; errore = nil; senzaRisposta = false } label: { SegnoWifi(misura: m, scelto: m.id == sceltaID) }
                            .buttonStyle(StileSegno()).disabled(occupato || cammina)
                            .frame(width: m.percorsoID == nil ? 90 : 22, height: m.percorsoID == nil ? 30 : 22).offset(x: q.x - (m.percorsoID == nil ? 45 : 11), y: q.y - (m.percorsoID == nil ? 15 : 11))
                    }
                    ForEach(accessPoint) { a in
                        let q = v.schermo(a.posizione)
                        Button { accessPointID = a.id; sceltaID = nil; qui = nil; errore = nil } label: {
                            Image(systemName: "wifi.router.fill").font(.callout).foregroundStyle(.white).frame(width: 32, height: 32)
                                .background(.purple, in: .rect(cornerRadius: 8)).overlay { RoundedRectangle(cornerRadius: 8).stroke(a.id == accessPointID ? .blue : .white, lineWidth: a.id == accessPointID ? 3 : 1) }
                        }
                        .buttonStyle(StileSegno()).disabled(occupato || cammina).accessibilityLabel("Access point: \(a.nome)").offset(x: q.x - 16, y: q.y - 16)
                    }
                    if let qui = cammina ? cammino.posizione ?? cammino.primo : qui {
                        Image(systemName: "figure.stand").font(.title2.bold()).foregroundStyle(.white).padding(8).background(.blue, in: .circle)
                            .position(v.schermo(qui)).accessibilityLabel("La tua posizione").allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private var pannello: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let m = misure.first(where: { $0.id == sceltaID }) {
                        dettaglio(m)
                    } else if let a = accessPoint.first(where: { $0.id == accessPointID }) {
                        dettaglio(a)
                    } else if let fase {
                        ProgressView("\(fase) Resta fermo dove sei.")
                    } else {
                        Text(qui == nil ? "Tocca la pianta per misurare un punto o per indicare un access point." : "Resta in questo punto, con il telefono in mano.")
                        if let qui, !occupato { menuAccessPoint(qui) }
                    }
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.footnote) }
                    if let daSalvare { Button("Riprova a salvare") { salva(daSalvare) } }
                    if camminataInSospeso {
                        Button("Riprova a salvare la camminata") { fermaCammino() }
                        Button("Scarta la camminata", role: .destructive) { cammino.svuota(); errore = nil }
                    }
                    if qui != nil, fase == nil, daSalvare == nil, senzaRisposta || computer == nil { Button("Qui il Wi-Fi non arriva") { conferma = true } }
                    if let c = computer { Label("Computer: \(c.nome)", systemImage: "desktopcomputer").font(.footnote).foregroundStyle(.secondary) }
                    else { Label("Cerco il computer sulla rete di casa…", systemImage: "magnifyingglass").font(.footnote).foregroundStyle(.secondary) }
                    if cerca.trovato == nil && scriviIndirizzo {
                        TextField("Oppure scrivi il suo indirizzo", text: $indirizzo).textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        if !manuale.isEmpty && computer == nil { Text("Serve un indirizzo della rete di casa, per esempio 192.168.1.20 o nome.local.").font(.footnote) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button { if let qui, let computer { misura(qui, computer) } } label: { Label("Misura qui", systemImage: "mappin").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).disabled(qui == nil || computer == nil || occupato)
                Button(action: iniziaCammino) { Label("Cammina", systemImage: "figure.walk").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).disabled(computer == nil || occupato).accessibilityLabel("Misura camminando")
            }.controlSize(.extraLarge)
        }
    }

    private var occupato: Bool { fase != nil || daSalvare != nil || avvio || camminataInSospeso }
    private var camminataInSospeso: Bool { !cammina && !cammino.punti.isEmpty }

    private var pannelloCammino: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch cammino.fase {
            case .carica: ProgressView("Carico la mappa delle stanze…")
            case .cerca: Text("Inquadra una stanza già acquisita di questo piano, muovendo piano il telefono: devo riconoscere dove sei.")
            case .primoPunto: Text("Tocca sulla pianta il punto in cui sei.")
            case .secondoPunto: Text("Ora raggiungi un punto lontano almeno 4 metri, anche in un'altra stanza, e tocca dove sei arrivato.")
            default:
                Text("Cammina piano, con la fotocamera scoperta. Passa in ogni stanza.")
                HStack {
                    Text(cammino.adesso.map { "\(numeroWifi($0)) Mbit/s" } ?? "–").font(.title.bold().monospacedDigit())
                    Spacer(); Text("Punti: \(cammino.punti.count)").monospacedDigit().accessibilityIdentifier("cammino-punti")
                }
            }
            if cammino.fase == .misura {
                if let p = cammino.posizione { menuAccessPoint(p) }
                if let errore { Text(errore).font(.footnote).foregroundStyle(.red) }
            }
            if let a = cammino.avviso { Label(a, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red) }
            Spacer(minLength: 0)
            HStack {
                if cammino.fase == .cerca || cammino.fase == .misura {
                    Button { posizioneSbagliata() } label: { Text(cammino.fase == .cerca ? "Indico io dove sono" : "Posizione sbagliata").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                }
                Button { fermaCammino() } label: { Text("Termina").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
            }.controlSize(.extraLarge)
        }
    }

    /// Seleziona il segno sotto il dito, se c'è. Le misure da ferme hanno un segno largo, con il numero.
    private func tocca(_ p: CGPoint, _ v: Inquadratura) -> Bool {
        func distanza(_ x: Punto) -> CGFloat { let q = v.schermo(x); return hypot(q.x - p.x, q.y - p.y) }
        if let a = accessPoint.min(by: { distanza($0.posizione) < distanza($1.posizione) }), distanza(a.posizione) <= 16 {
            accessPointID = a.id; sceltaID = nil
        } else if let m = visibili.filter({ m in
            let q = v.schermo(m.posizione)
            return m.percorsoID == nil ? abs(q.x - p.x) <= 30 && abs(q.y - p.y) <= 13 : distanza(m.posizione) <= 12
        }).min(by: { distanza($0.posizione) < distanza($1.posizione) }) {
            sceltaID = m.id; accessPointID = nil
        } else { return false }
        qui = nil; errore = nil; senzaRisposta = false
        return true
    }

    private func posizioneSbagliata() {
        if cammino.fase == .misura, accessPoint != accessPointSicuri {
            let prima = accessPointSicuri
            errore = modello.modificaAccessPoint(proprietaID, conserva: false) { $0.removeAll { $0.pianoID == pianoID }; $0 += prima }
        }
        cammino.indicaAMano()
    }

    private func iniziaCammino() {
        guard let piano, let computer else { return }
        errore = nil; senzaRisposta = false; qui = nil; sceltaID = nil; accessPointID = nil; avvio = true
        // La mappa più recente fra le stanze già sistemate: con una posizione provvisoria i punti finirebbero altrove.
        let mappa = piano.stanze.filter(\.posata).sorted { $0.acquisita > $1.acquisita }.lazy.compactMap { s in modello.archivio.mappa(di: s, proprieta: proprietaID).map { (file: $0, stanza: s) } }.first
        Task { errore = await cammino.avvia(piano: piano, mappa: mappa, computer: computer); avvio = false }
    }

    /// Falso se i punti non sono stati salvati: restano sullo schermo, da riprovare.
    @discardableResult
    private func fermaCammino() -> Bool {
        let messaggio = cammino.termina(), nuovi = cammino.punti
        guard !nuovi.isEmpty else { if let messaggio { errore = messaggio }; return true }
        if let e = modello.modificaWifi(proprietaID, { $0 += nuovi }) { errore = e; return false }
        cammino.svuota(); errore = messaggio; camminataID = nuovi[0].percorsoID
        return true
    }

    @ViewBuilder private func menuAccessPoint(_ p: Punto) -> some View {
        if accessPoint.isEmpty { Button("Qui c'è un access point", systemImage: "wifi.router") { aggiungiAccessPoint(p) } }
        else {
            Menu {
                Button("Nuovo access point") { aggiungiAccessPoint(p) }
                ForEach(accessPoint) { a in
                    Button("Sposta qui \(a.nome)") {
                        errore = modello.modificaAccessPoint(proprietaID) { v in if let i = v.firstIndex(where: { $0.id == a.id }) { v[i].posizione = p; v[i].stanzaID = piano?.stanza(vicina: p)?.id } }
                        if errore == nil { qui = nil; accessPointID = a.id }
                    }
                }
            } label: { Label("Qui c'è un access point", systemImage: "wifi.router") }
        }
    }

    private func aggiungiAccessPoint(_ p: Punto) {
        let usati = Set(accessPoint.map(\.nome)), n = (1...).first { !usati.contains("Access point \($0)") }!
        let a = AccessPoint(pianoID: pianoID, stanzaID: piano?.stanza(vicina: p)?.id, posizione: p, nome: "Access point \(n)")
        errore = modello.modificaAccessPoint(proprietaID) { $0.append(a) }
        if errore == nil { qui = nil; accessPointID = a.id }
    }

    private func dettaglio(_ a: AccessPoint) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(a.nome).font(.headline)
            Text("Posizione indicata da te" + (piano?.stanze.first { $0.id == a.stanzaID }.map { ", \($0.nome)" } ?? "")).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 24) {
                Button("Rinomina", systemImage: "pencil") { nome = a.nome; rinomina = true }
                Button("Elimina access point", systemImage: "trash", role: .destructive) {
                    errore = modello.modificaAccessPoint(proprietaID) { $0.removeAll { $0.id == a.id } }
                    if errore == nil { accessPointID = nil }
                }
            }.font(.callout)
        }
    }

    private func dettaglio(_ m: MisuraWifi) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(luogo(m)) · \(m.giudizio.rawValue)").font(.headline)
            if let r = m.ricezione {
                Text("Ricezione \(numeroWifi(r)) Mbit/s" + (m.invio.map { " · invio \(numeroWifi($0)) Mbit/s" } ?? "")).accessibilityIdentifier("wifi-esito")
                if let t = m.ritardo { Text("Ritardo \(numeroWifi(t)) ms" + (m.ritardoPeggiore.map { ", a tratti \(numeroWifi($0)) ms" } ?? "")) }
                if m.percorsoID != nil { Text("Misurato camminando") }
            } else { Text(m.percorsoID == nil ? "Segnato da te: il Wi-Fi non arriva." : "Camminando, qui il Wi-Fi non c'era.") }
            Text(m.creata.formatted(date: .abbreviated, time: .shortened) + (m.computer.map { " · \($0)" } ?? "")).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 24) {
            Button("Misura di nuovo", systemImage: "arrow.clockwise") { qui = m.posizione; sceltaID = nil; errore = nil }
            Button("Elimina misura", systemImage: "trash", role: .destructive) {
                errore = modello.modificaWifi(proprietaID) { $0.removeAll { $0.id == m.id } }
                if errore == nil { sceltaID = nil }
            }
            }.font(.callout)
            if let c = m.percorsoID {
                Button("Elimina tutta la camminata", systemImage: "trash", role: .destructive) { daEliminare = c }.font(.callout)
            }
        }
    }

    private func luogo(_ m: MisuraWifi) -> String {
        guard let nome = piano?.stanze.first(where: { $0.id == m.stanzaID })?.nome else { return "Punto misurato" }
        return piano?.stanza(in: m.posizione)?.id == m.stanzaID ? nome : "Vicino a \(nome)"
    }

    private func misura(_ p: Punto, _ c: (nome: String, indirizzo: NWEndpoint)) {
        errore = nil; senzaRisposta = false; fase = "Mi collego…"
        prova = Task {
            defer { fase = nil }
            do { salva(nuova(try await ProvaWifi.misura(c.indirizzo) { fase = $0 }, p, c.nome)) }
            catch { if !Task.isCancelled { errore = error.localizedDescription; senzaRisposta = true } }
        }
    }

    private func nuova(_ e: ProvaWifi.Esito?, _ p: Punto, _ computer: String?) -> MisuraWifi {
        MisuraWifi(pianoID: pianoID, stanzaID: piano?.stanza(vicina: p)?.id, posizione: p, creata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()),
                   ricezione: e?.ricezione, invio: e?.invio, ritardo: e?.ritardo, ritardoPeggiore: e?.ritardoPeggiore, computer: computer)
    }

    private func salva(_ m: MisuraWifi) {
        errore = modello.modificaWifi(proprietaID) { $0.append(m) }
        // Se il salvataggio fallisce il risultato resta, da riprovare.
        if errore == nil { daSalvare = nil; senzaRisposta = false; qui = nil; sceltaID = m.id } else { daSalvare = m }
    }
}

/// Come lo stile semplice, ma da disabilitato non sbiadisce: durante la camminata i segni si devono leggere.
private struct StileSegno: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(.rect).opacity(configuration.isPressed ? 0.6 : 1) }
}

/// Colore, simbolo e numero: il colore da solo non basta a distinguere.
private struct SegnoWifi: View {
    let misura: MisuraWifi
    let scelto: Bool
    var body: some View {
        // I punti di una camminata sono fitti: solo simbolo e colore, il numero si legge toccandoli.
        HStack(spacing: 2) { Image(systemName: misura.giudizio.icona); if misura.percorsoID == nil, let r = misura.ricezione { Text(numeroWifi(r)) } }
            .font(misura.percorsoID == nil ? .caption2.bold() : .system(size: 9, weight: .bold)).foregroundStyle(.black)
            .padding(.horizontal, misura.percorsoID == nil ? 6 : 0).padding(.vertical, misura.percorsoID == nil ? 4 : 0)
            .frame(width: misura.percorsoID == nil ? nil : 20, height: misura.percorsoID == nil ? nil : 20)
            .background(misura.giudizio.colore, in: .capsule).overlay { Capsule().stroke(scelto ? Color.blue : .black.opacity(0.4), lineWidth: scelto ? 3 : 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wi-Fi \(misura.giudizio.rawValue)" + (misura.ricezione.map { ", \(numeroWifi($0)) megabit al secondo" } ?? ""))
    }
}
