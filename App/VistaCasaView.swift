import PiantaCore
import SwiftUI

/// Tutta la casa in 3D, con i piani uno sopra l'altro, i confini e il paesaggio. Ci si cammina dentro e ci si mettono gli strumenti; pianta e misure non cambiano.
struct VistaCasaView: View {
    let proprietaID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @AppStorage(Impostazioni.mappeApple) private var mappeApple = false
    @AppStorage(Impostazioni.paesaggio) private var paesaggio = false
    @State private var scena: ScenaCasa?
    @State private var piani: [Piano] = []
    @State private var pose: [PosaPiano] = []
    @State private var finoA: UUID?
    @State private var interrati = true
    @State private var sfondo: URL?
    @State private var foto = false
    @State private var avanzamento: Double?
    @State private var errore: String?
    /// Riprovare riavvia il solo compito della vista: chiudendola o spegnendo il paesaggio si ferma.
    @State private var tentativo = 0
    @State private var impostazioni = false
    @State private var mappa = false
    @State private var allinea = false
    @AppStorage(Impostazioni.mobili) private var mobili = true
    @AppStorage(Impostazioni.strumenti) private var strumenti = true
    @State private var guida = Sguardo()
    /// La casa mostrata, con i piani già allineati, e quanto si è mosso ogni piano rispetto al rilievo.
    @State private var casa: Proprieta?
    @State private var mosse: [UUID: Trasformata] = [:]
    /// Nelle coordinate della casa mostrata.
    @State private var tetto: TettoInCasa?
    /// Il piano in cui si cammina.
    @State private var cammino: UUID?
    @State private var scelta = false
    @State private var daMettere: DaMettere?
    @State private var aperto: Impianto?
    @State private var esito: String?
    private enum DaMettere {
        case nuovo(CasaConnessa.Dispositivo?), sposta(Impianto)
        var nome: String { switch self { case .nuovo(let d): d?.nome ?? "l'oggetto"; case .sposta(let i): i.titolo } }
    }

    private var ferma: Bool { modello.soloLettura(proprietaID) }
    private var situata: Bool { modello.trova(proprietaID).flatMap(ScenaCasa.origine) != nil }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                if let scena { ScenaView(scena: scena, finoA: guida.dentro ? cammino : finoA, paesaggio: sfondo, interrati: interrati, mobili: mobili, strumenti: strumenti, segni: modello.trova(proprietaID)?.impianti ?? [], posti: posti, guida: guida).ignoresSafeArea(edges: .bottom) } else { ContentUnavailableView("Niente da mostrare", systemImage: "house", description: Text("Serve almeno una stanza con il pavimento.")) }
                VStack(spacing: 8) {
                    if let avanzamento { ProgressView(value: avanzamento) { Text("Scarico il paesaggio, solo questa volta").font(.footnote) }.padding(10).background(.regularMaterial, in: .rect(cornerRadius: 12)) }
                    if let errore { HStack { Label(errore, systemImage: "exclamationmark.triangle.fill").font(.footnote); Button("Riprova") { tentativo += 1 } }.padding(10).background(.regularMaterial, in: .rect(cornerRadius: 12)) }
                    Spacer()
                    if let esito { Label(esito, systemImage: "checkmark.circle.fill").font(.footnote).padding(8).background(.regularMaterial, in: .rect(cornerRadius: 10)).accessibilityIdentifier("vista-esito") }
                    if scena != nil { comandi }
                    if !guida.dentro, daMettere == nil, esito == nil, let t = nota { Text(t).font(.caption).padding(8).background(.regularMaterial, in: .rect(cornerRadius: 10)).accessibilityIdentifier("vista-nota") }
                    if guida.dentro {
                        if piani.count > 1 { Picker("Piano in cui cammini", selection: Binding { cammino } set: { if let f = $0 { entra(piano: f) } }) { ForEach(piani) { Text($0.nome).tag(Optional($0.id)) } }.pickerStyle(.segmented).padding(6).background(.regularMaterial, in: .rect(cornerRadius: 12)) }
                    } else if piani.count > 1 || tetto != nil {
                        Picker("Piani visibili", selection: $finoA) {
                            // Fino al tetto è tutta la casa; fino all'ultimo piano si vede quello senza tetto.
                            if tetto == nil { Text("Tutta").tag(UUID?.none) }
                            ForEach(tetto == nil ? piani.dropLast() : piani[...]) { Text($0.nome).tag(Optional($0.id)) }
                            if tetto != nil { Text(TettoInCasa.nome).tag(UUID?.none) }
                        }.pickerStyle(.segmented).padding(6).background(.regularMaterial, in: .rect(cornerRadius: 12))
                    }
                    if foto || sfondo != nil { Text([foto ? "Terreno: Mappe di Apple." : nil, sfondo == nil ? nil : Paesaggio.fonti].compactMap { $0 }.joined(separator: " ")).font(.system(size: 9)).padding(4).background(.thinMaterial, in: .rect(cornerRadius: 6)) }
                }.padding(.horizontal).padding(.vertical, 8)
            }
            .navigationTitle("Vista 3D").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Terreno e paesaggio", systemImage: "mountain.2") {
                        if let v = scena?.interrati, !v.isEmpty { Toggle("Mostra \(v.formatted(.list(type: .and).locale(Locale(identifier: "it_IT")))) sotto il terreno", systemImage: "square.3.layers.3d.bottom.filled", isOn: $interrati) }
                        if !ferma { Button(situata ? "Sposta la casa sulla mappa" : "Colloca la casa sulla mappa", systemImage: "mappin.and.ellipse") { mappa = true } }
                        Button(paesaggio && mappeApple ? "Impostazioni" : "Accendi paesaggio e foto dall'alto", systemImage: "gearshape") { impostazioni = true }
                        if !ferma, pose.contains(where: \.mosso) { Button("Allinea piani", systemImage: "square.stack.3d.up") { allinea = true } }
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Livelli", systemImage: "square.3.layers.3d") {
                        Toggle("Mobili", systemImage: "sofa", isOn: $mobili)
                        Toggle("Strumenti e impianti", systemImage: "sensor", isOn: $strumenti)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } }
            }
        }
        .onAppear { guida.alTocco = toccato }
        .onChange(of: strumenti) { if !strumenti { annulla() } }
        .sheet(isPresented: $scelta) {
            NavigationStack {
                SceltaDispositivo(connessi: modello.connessi(proprietaID), scelto: nil, senza: "Un oggetto che non è in Home Assistant") { d in strumenti = true; esito = nil; daMettere = .nuovo(d); guida.mette = true }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annulla") { scelta = false } } }
            }
        }
        .sheet(item: $aperto) { i in foglio(i) }
        .task(id: Chiave(p: senzaStrumenti, paesaggio: paesaggio, mappe: mappeApple, tentativo: tentativo)) { costruisci(); await completa() }
        .sheet(isPresented: $impostazioni) { ImpostazioniView().presentationDetents([.large]) }
        .fullScreenCover(isPresented: $mappa) { MappaView(proprietaID: proprietaID, piano: modello.trova(proprietaID)?.pianoDelSito) }
        .fullScreenCover(isPresented: $allinea) { AllineaPianiView(proprietaID: proprietaID) }
    }
    /// Mettere uno strumento non rifà la casa né riscarica la foto.
    private var senzaStrumenti: Proprieta? { var p = modello.trova(proprietaID); p?.impianti = nil; return p }

    @ViewBuilder private var comandi: some View {
        if let daMettere {
            HStack { Label("Tocca dove si trova \(daMettere.nome)", systemImage: "hand.tap").font(.subheadline.bold()); Spacer(); Button("Annulla") { annulla() } }.padding(12).background(.regularMaterial, in: .rect(cornerRadius: 12)).accessibilityIdentifier("vista-metti")
        }
        if guida.dentro, daMettere == nil, esito == nil { Text("Trascina per guardarti attorno, tocca il pavimento per andarci.").font(.caption).padding(8).background(.regularMaterial, in: .rect(cornerRadius: 10)) }
        HStack(spacing: 10) {
            if guida.dentro {
                Button("Esci", systemImage: "arrow.up.left.and.arrow.down.right") { guida.esci() }
                Button("Indietro di un passo", systemImage: "arrow.down") { guida.cammina(-0.5) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                Button("Avanti di un passo", systemImage: "arrow.up") { guida.cammina(0.5) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                Menu("Vai in un'altra stanza", systemImage: "door.left.hand.open") { ForEach(stanze(cammino)) { s in Button(s.nome) { entra(s) } } }.labelStyle(.iconOnly)
            } else {
                Button("Cammina dentro", systemImage: "figure.walk") { entra(piano: finoA ?? modello.trova(proprietaID)?.pianoTerra?.id ?? piani.last?.id) }
                Button("Dall'alto", systemImage: "arrow.down.to.line") { guida.dallAlto() }.labelStyle(.iconOnly)
            }
            if daMettere == nil, !ferma { Button("Metti uno strumento", systemImage: "mappin.and.ellipse") { scelta = true }.labelStyle(.iconOnly) }
        }.buttonStyle(.borderedProminent).controlSize(.large)
    }

    // MARK: camminare

    /// Le stanze in cui si può stare, dalla più grande.
    private func stanze(_ piano: UUID?) -> [Stanza] {
        (casa?.edifici.flatMap(\.piani).first { $0.id == piano }?.stanze ?? []).filter { s in s.superfici.contains { $0.tipo == .pavimento } }.sorted { (Geometria.areaPavimento($0) ?? 0) > (Geometria.areaPavimento($1) ?? 0) }
    }
    private func entra(piano: UUID?) { let v = stanze(piano); if let s = v.first(where: { !$0.allAperto && $0.posata }) ?? v.first { cammino = piano; entra(s) } }
    private func entra(_ s: Stanza) { if let c = s.superfici.first(where: { $0.tipo == .pavimento }).map(Geometria.contorno) { guida.entra(c, piano: cammino) } }

    // MARK: strumenti

    /// Dove si disegna ogni strumento nella casa mostrata.
    private var posti: [UUID: Punto] {
        guard let p = modello.trova(proprietaID), let scena else { return [:] }
        let piani = Dictionary(p.edifici.flatMap(\.piani).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return Dictionary((p.impianti ?? []).map { i in
            let f = piani[i.pianoID], q = (mosse[i.pianoID] ?? .identita).applica(f?.davanti(i) ?? i.posizione)
            return (i.id, i.stanzaID == nil && f?.sulTerreno(i.posizione) == true && i.sulTetto != true ? scena.terreno(q, vero: false) : q)
        }, uniquingKeysWith: { a, _ in a })
    }
    private func annulla() { daMettere = nil; guida.mette = false }
    private func toccato(_ t: Sguardo.Tocco) {
        guard let p = modello.trova(proprietaID) else { return }
        let dove: (Punto, Punto, UUID); var inAlto = false
        switch t {
        case .strumento(let id):
            let i = p.impianti?.first { $0.id == id }
            if ferma { esito = i.map { "\($0.titolo): \(luogo($0))" } } else { esito = nil; aperto = i }
            return
        case .superficie(let q, _, TettoInCasa.id):
            guard let f = tetto?.copre else { return }
            let k = (mosse[f] ?? .identita).inversa.applica(Punto(q.x, q.y - ScenaCasa.rialzo, q.z)); dove = (k, k, f); inAlto = true
        case .superficie(let q, let visto, let f): let m = (mosse[f] ?? .identita).inversa; dove = (m.applica(q), m.applica(visto), f)
        case .terreno(let q):
            guard let f = p.pianoTerra?.id, let scena else { return }
            // Sulla foto rimpicciolita si tocca un punto: nel rilievo vanno i metri veri.
            let lontano = casa?.edifici.flatMap(\.piani).first { $0.id == f }?.sulTerreno(q) == true
            let k = (mosse[f] ?? .identita).inversa.applica(lontano ? scena.terreno(q, vero: true) : q); dove = (k, k, f)
        }
        guard let d = daMettere else { return }
        let adesso = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())
        switch d {
        case .nuovo(let x):
            guard let i = inAlto ? p.impiantoSulTetto(x?.tipo ?? .altro, casa: x?.abbinamento, in: dove.0, piano: dove.2, adesso: adesso) : p.impianto(x?.tipo ?? .altro, casa: x?.abbinamento, in: dove.0, visto: dove.1, piano: dove.2, adesso: adesso) else { return }
            annulla()
            // Se risulta in un'altra stanza lo si chiede, senza impedirlo.
            if let x, modello.connessi(proprietaID, stanza: i.stanzaID).altrove(x) == nil { salva(i) } else { aperto = i }
        case .sposta(let v):
            guard var i = inAlto ? p.impiantoSulTetto(v.tipo, casa: v.casa, in: dove.0, piano: dove.2, id: v.id, adesso: v.creato) : p.impianto(v.tipo, casa: v.casa, in: dove.0, visto: dove.1, piano: dove.2, id: v.id, adesso: v.creato) else { return }
            i.nota = v.nota
            // Toccando il pavimento sotto l'oggetto se ne indica il punto, non l'altezza.
            if v.altezzaTipica == true, i.superficieID == nil, !inAlto { i.altezzaTipica = true; i = p.edifici.flatMap(\.piani).first { $0.id == i.pianoID }?.con(i.tipo, energia: i.energia, i) ?? i }
            annulla(); salva(i)
        }
    }
    @discardableResult private func salva(_ i: Impianto) -> String? {
        let e = modello.modificaImpianti(proprietaID) { v in if let k = v.firstIndex(where: { $0.id == i.id }) { v[k] = i } else { v.append(i) } }
        if let e { errore = e } else { esito = "\(i.titolo): \(luogo(i))" }
        return e
    }
    private func luogo(_ i: Impianto) -> String {
        modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == i.pianoID }.map { luogoImpianto(i, in: $0) + (i.sulTetto == true ? "" : ", " + $0.nome) } ?? ""
    }
    private func foglio(_ i: Impianto) -> some View {
        let p = modello.trova(proprietaID), gia = p?.impianti?.contains { $0.id == i.id } == true
        return SceltaImpianto(esistente: gia ? i : nil, dove: luogo(i), connessi: modello.connessi(proprietaID, stanza: i.stanzaID, tranne: i.id), daConfermare: !gia && i.casa != nil ? i : nil,
                              sposta: gia ? { n, c in var j = i; j.nota = n; j.casa = c; esito = nil; daMettere = .sposta(j); guida.mette = true } : nil) { t, e, n, c in
            var j = p?.edifici.flatMap(\.piani).first { $0.id == i.pianoID }?.con(t, energia: e, i) ?? i; j.tipo = t; j.nota = n; j.casa = c; return salva(j)
        } elimina: { esito = nil; return modello.modificaImpianti(proprietaID) { $0.removeAll { $0.id == i.id } } }
    }

    private struct Chiave: Equatable { let p: Proprieta?; let paesaggio, mappe: Bool; let tentativo: Int }

    /// Ciò che manca perché la vista sia quella vera.
    private var nota: String? {
        var t: [String] = []
        if !ferma, pose.contains(where: \.mosso) { t.append("I piani qui sono già allineati, nel rilievo non ancora: usa Allinea piani per salvarli così.") }
        let dubbi = pose.filter { !$0.avvisi.isEmpty }.map { "\($0.nome): \($0.avvisi.joined(separator: ", "))" }
        if !dubbi.isEmpty { t.append(dubbi.joined(separator: ". ") + ".") }
        if !situata { if !ferma { t.append("Per vedere terreno e paesaggio colloca la casa sulla mappa.") } } else if !paesaggio || !mappeApple { t.append((paesaggio ? "La foto dall'alto si accende" : mappeApple ? "Il paesaggio si accende" : "Paesaggio e foto dall'alto si accendono") + " nelle impostazioni.") }
        return t.isEmpty ? nil : t.joined(separator: "\n")
    }

    private func costruisci() {
        guard let p = modello.trova(proprietaID) else { return }
        let r = p.conPianiAllineati(confermando: false), casa = r?.proprieta ?? p
        self.casa = casa; mosse = Dictionary(p.edifici.flatMap(\.piani).map { ($0.id, p.mossa(di: $0.id, verso: casa)) }, uniquingKeysWith: { a, _ in a })
        pose = r?.pose ?? []; tetto = casa.tettoInCasa; scena = ScenaCasa(casa, tetto: tetto); foto = false; if !paesaggio || !situata { sfondo = nil }
        piani = (casa.edificioPrincipale?.piani ?? []).filter { !$0.stanze.isEmpty }.sorted { $0.quota < $1.quota }
        if let c = cammino, !piani.contains(where: { $0.id == c }) { guida.esci(); cammino = nil }
        if let f = finoA, !(tetto == nil ? piani.dropLast() : piani[...]).contains(where: { $0.id == f }) { finoA = nil }
    }

    private func completa() async {
        errore = nil; avanzamento = nil
        guard let p = modello.trova(proprietaID), let scena, let o = ScenaCasa.origine(p) else { sfondo = nil; return }
        if mappeApple, !foto {
            do { let f = try await ScenaCasa.foto(lat: o.latitudine, lon: o.longitudine, lato: ScenaCasa.latoTerreno(p)); if Task.isCancelled { return }; scena.stendi(f); foto = true } catch { if Task.isCancelled { return }; errore = "Foto dall'alto non disponibile: serve la rete." }
        }
        guard paesaggio else { sfondo = nil; return }
        let cartella = modello.archivio.cartella(proprietaID), gia = Paesaggio.file(cartella, lat: o.latitudine, lon: o.longitudine)
        if FileManager.default.fileExists(atPath: gia.path) { sfondo = gia; return }
        avanzamento = 0; defer { if !Task.isCancelled { avanzamento = nil } }
        do { let u = try await Paesaggio.prepara(cartella, lat: o.latitudine, lon: o.longitudine) { v in await MainActor.run { if !Task.isCancelled { avanzamento = v } } }; if !Task.isCancelled { sfondo = u } } catch is CancellationError {} catch { if !Task.isCancelled { errore = error.localizedDescription } }
    }
}

/// Mette i piani uno sopra l'altro. Prima si vede il risultato, poi si salva (G4).
struct AllineaPianiView: View {
    let proprietaID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var fermi: Set<UUID> = []
    @State private var scena: ScenaCasa?
    @State private var pose: [PosaPiano] = []
    /// Che cosa farebbe un piano spento se lo si accendesse.
    @State private var spente: [UUID: PosaPiano] = [:]
    @State private var proposta: Proprieta?
    @State private var errore: String?
    @State private var mostra = Mostra.dopo
    @State private var pronto = false
    @State private var aMano: AMano?
    @State private var ultimo: AMano?
    private enum Mostra: String, CaseIterable { case prima = "Com'è ora", dopo = "Allineati" }

    private var daSpostare: [PosaPiano] { pose.filter { $0.mosso && !fermi.contains($0.id) } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let scena { ScenaView(scena: scena, finoA: nil, terreno: false).frame(maxHeight: .infinity) }
                Picker("Che cosa vedi", selection: $mostra) { ForEach(Mostra.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).padding(8)
                List {
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                    ForEach(pose.reversed()) { q in
                        let s = spente[q.id], avvisi = s?.avvisi ?? q.avvisi
                        Toggle(isOn: Binding { fermi.isDisjoint(with: insieme(q.id)) } set: { if $0 { fermi.subtract(insieme(q.id)) } else { fermi.formUnion(insieme(q.id)) } }) {
                            VStack(alignment: .leading) {
                                Text(q.nome)
                                Text(s.map { $0.mosso ? "Resta com'è. Se lo accendi: \($0.descrizione)" : "Resta com'è" } ?? q.descrizione.prefix(1).uppercased() + q.descrizione.dropFirst()).font(.footnote).foregroundStyle(.secondary)
                                if !avvisi.isEmpty { Label(avvisi.joined(separator: ", "), systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange) }
                            }
                        }.disabled(insieme(q.id).contains { id in pose.contains { $0.id == id && $0.motivo == .riferimento } }).accessibilityIdentifier("piano-\(q.nome)")
                        Button("Metti a mano \(q.nome)", systemImage: "hand.draw") { if let p = modello.trova(proprietaID) { aMano = AMano(id: q.id, prima: p) } }
                    }
                    Section {} footer: { Text("Con il piano si muove tutto ciò che contiene. Per tornare indietro apri Note, impianti e versioni; per ritoccare a mano, Allinea stanze.") }
                }.frame(height: 330)
            }
            .navigationTitle("Allinea piani").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    if pronto && daSpostare.isEmpty { Button("Fine") { chiudi() } } else { Button("Applica") { applica() }.disabled(proposta == nil) }
                }
            }
        }
        .onAppear {
            guard !pronto, let p = modello.trova(proprietaID) else { return }
            // Una posizione trovata solo a occhio si propone, ma la accende l'utente.
            fermi = incerti(p); calcola(); pronto = true
        }
        .fullScreenCover(item: $aMano, onDismiss: tornato) { MettiPianoView(proprietaID: proprietaID, pianoID: $0.id) }
        .onChange(of: fermi) { if pronto { calcola() } }
        .onChange(of: mostra) { disegna() }
        .onChange(of: aMano?.id) { if let aMano { ultimo = aMano } }
    }

    private struct AMano: Identifiable { let id: UUID; let prima: Proprieta }
    /// Dopo aver messo un piano a mano si accende lui, e si spengono solo quelli diventati incerti: le altre scelte restano.
    private func tornato() {
        guard let m = ultimo, let p = modello.trova(proprietaID), p != m.prima else { return }
        fermi.subtract(p.legati(a: m.id)); fermi.formUnion(incerti(p).subtracting(incerti(m.prima))); calcola()
    }
    /// I piani messi dall'utente uno rispetto all'altro si muovono, o restano, insieme.
    private func insieme(_ id: UUID) -> Set<UUID> { modello.trova(proprietaID)?.legati(a: id) ?? [id] }
    private func incerti(_ p: Proprieta) -> Set<UUID> { p.posePiani.filter { $0.motivo == .circa }.reduce(into: []) { $0.formUnion(p.legati(a: $1.id)) } }
    private func calcola() {
        guard let r = modello.trova(proprietaID)?.conPianiAllineati(fermi: fermi, confermando: false) else { return }
        pose = r.pose; proposta = r.proprieta
        spente = Dictionary(uniqueKeysWithValues: fermi.compactMap { id in modello.trova(proprietaID)?.conPianiAllineati(fermi: fermi.subtracting(insieme(id)), confermando: false)?.pose.first { $0.id == id }.map { (id, $0) } })
        disegna()
    }
    /// Solo qui le stanze provvisorie dei piani spostati diventano confermate: l'utente ha visto dove vanno.
    private func applica() {
        guard let p = modello.trova(proprietaID)?.conPianiAllineati(fermi: fermi)?.proprieta else { return }
        if modello.salva(p) { chiudi() } else { errore = modello.errore ?? "Non salvato"; modello.errore = nil }
    }
    private func disegna() { scena = (mostra == .dopo ? proposta : modello.trova(proprietaID)).flatMap { ScenaCasa($0) } }
}
