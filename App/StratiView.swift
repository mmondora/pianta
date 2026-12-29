import PiantaCore
import SwiftUI

/// Com'è fatto dentro un muro: gli strati li dichiara l'utente, ognuno con la sua origine. Niente si sposta.
struct StratiView: View {
    let proprietaID, pianoID, muroID: UUID
    /// Ruoli come sono sullo schermo dei muri, per piano: si salvano solo con Salva.
    let ruoli: [UUID: [UUID: RuoloMuro]]
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var strati: [Strato] = []
    @State private var lato = 0
    @State private var anno = ""
    @State private var vale = Vale.questo
    private enum Vale: Hashable { case questo, piano, casa }
    @State private var letto = false
    @State private var fallito = false
    /// Una proposta che sostituirebbe strati già scritti: prima si chiede.
    @State private var sostituisci: TipoMuro?
    @FocusState private var scrive: Bool

    private struct Dati { let piano: Piano; let muro: Piano.MuroMaestro; let separazione: Separazione?; let nord: Double? }
    private var dati: Dati? {
        guard let p = modello.trova(proprietaID), let g = p.edifici.flatMap(\.piani).first(where: { $0.id == pianoID }) else { return nil }
        let f = ruoli[pianoID].map(g.con) ?? g
        guard let m = f.muriMaestri.first(where: { $0.facce.contains(muroID) }) else { return nil }
        return Dati(piano: f, muro: m, separazione: f.separazione(m), nord: p.nord(su: pianoID)?.gradi)
    }
    private func verso(_ d: Dati, _ l: Int) -> Punto {
        let v = d.separazione?.verso ?? Disegno(d.piano).elementi.first { $0.id == d.muro.id }?.interno ?? Punto(0, 0, 1)
        return l == 0 ? v : Punto(-v.x, 0, -v.z)
    }
    /// "A sud, Living".
    private func parte(_ d: Dati, _ l: Int) -> String {
        let nomi = d.piano.stanze.filter { d.separazione?.lati[l].contains($0.id) == true }.map(\.nome).prefix(2).joined(separator: ", ")
        return SpessoreView.parte(d.separazione?.verso, d.nord, l) + (nomi.isEmpty ? "" : ", \(nomi)")
    }
    private var annoScritto: Int? { Int(anno.trimmingCharacters(in: .whitespaces)).flatMap { Proprieta.anniPossibili.contains($0) ? $0 : nil } }
    private var annoSbagliato: Bool { !anno.trimmingCharacters(in: .whitespaces).isEmpty && annoScritto == nil }
    private func scritta(_ d: Dati) -> Stratigrafia {
        let da = d.piano.rivestimento(di: d.muro, verso: verso(d, lato), spessore: nil)
        return Stratigrafia(facce: d.muro.facce, da: da, strati: strati, indicata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()))
    }

    var body: some View {
        let d = dati
        NavigationStack {
            Group { if let d { contenuto(d) } else { ContentUnavailableView("Muro non trovato", systemImage: "square.dashed") } }
                .navigationTitle("Strati del muro").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Salva") { if let d { salva(d) } }.disabled(d == nil || annoSbagliato).accessibilityIdentifier("strati-salva") }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
                }
        }
        .onAppear(perform: leggi)
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "Gli strati non si possono applicare a questo muro.") }
        .alert("Sostituire gli strati già scritti?", isPresented: Binding { sostituisci != nil } set: { if !$0 { sostituisci = nil } }, presenting: sostituisci) { t in
            Button("Sostituisci", role: .destructive) { strati = t.strati }; Button("Annulla", role: .cancel) {}
        } message: { Text("Al loro posto ci sarà l'ipotesi «\($0.nome)».") }
    }

    private func contenuto(_ d: Dati) -> some View {
        let s = scritta(d), noto = d.piano.indicato(per: d.muro), proposte = TipoMuro.compatibili(anno: annoScritto, spessore: noto)
        return List {
            Section {
                LabeledContent("Spessore", value: d.piano.descrizioneSpessore(d.muro) ?? "non indicato")
                HStack { Text("Anno di costruzione"); TextField("Non so", text: $anno).keyboardType(.numberPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityIdentifier("strati-anno") }
                if annoSbagliato { Text("Scrivi l'anno con quattro cifre.").font(.footnote).foregroundStyle(.red) }
            } footer: { Text("L'iPhone vede solo la superficie: gli strati li scrivi tu. L'anno vale per tutta la casa.") }
            Section {
                Picker("Comincia da", selection: $lato) { ForEach(0..<2, id: \.self) { Text(parte(d, $0)).tag($0) } }.accessibilityIdentifier("strati-lato")
                ElencoStrati(strati: $strati, primo: .mattonePieno)
            } header: { Text("Strati, uno dopo l'altro") } footer: { if strati.count > 1 { Text("Finisce \(SpessoreView.parte(d.separazione?.verso, d.nord, 1 - lato).lowercased()). Tieni premuto uno strato per spostarlo, scorri a sinistra per eliminarlo.") } }
            if !strati.isEmpty { esito(d, s) }
            if !strati.isEmpty { altri(d) }
            if annoScritto != nil || noto != nil {
                Section {
                    ForEach(proposte) { t in
                        Button { if strati.isEmpty { strati = t.strati } else { sostituisci = t } } label: {
                            VStack(alignment: .leading) { Text(t.nome).foregroundStyle(Color.primary); Text("\(t.descrizione). Dispersione tipica \(Self.numero(t.trasmittanza)) W/m²K").font(.footnote).foregroundStyle(Color(.secondaryLabel)) }
                        }.accessibilityElement(children: .combine)
                    }
                    if proposte.isEmpty { Text("Nessun tipo diffuso va d'accordo con questo anno e questo spessore.").foregroundStyle(.secondary) }
                } header: { Text("Muri diffusi in Italia compatibili") } footer: { Text("Sono solo ipotesi: toccane una per partire da lì, poi correggi ciò che scopri. Fonte: \(TipoMuro.fonte).") }
            }
            Section("Come scoprirli, dal meno invasivo") {
                Text("1. Pratica edilizia in Comune e relazione «Legge 10», se c'è.\n2. Punti già aperti: cassonetti, muri senza intonaco, tracce, scatole elettriche a corrente staccata.\n3. Termocamera d'inverno: mostra dove il muro cambia, non gli spessori.\n4. Un piccolo foro con endoscopio, fatto da chi sa evitare cavi e tubi.").font(.footnote)
                Text("Non usare questi dati per forare, demolire o fare calcoli strutturali.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func esito(_ d: Dati, _ s: Stratigrafia) -> some View {
        let (v, completa) = s.somma, esterno = d.muro.ruolo == .perimetrale
        Section {
            LabeledContent(completa ? "Totale" : "Totale di quelli noti", value: Self.cm(v)).accessibilityElement(children: .combine).accessibilityIdentifier("strati-totale")
            if let x = d.piano.dubbioStrati(s, di: d.muro) { Label("Non torna: \(x).", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange).accessibilityIdentifier("strati-dubbio") }
            RestoStrati(strati: $strati, totale: d.piano.indicato(per: d.muro))
            if let u = s.trasmittanza(versoEsterno: esterno) { LabeledContent("Dispersione calcolata", value: "\(Self.numero(u)) W/m²K").accessibilityElement(children: .combine).accessibilityIdentifier("strati-u") }
            else { Text("Per calcolare la dispersione serve " + Array(NSOrderedSet(array: s.mancano)).compactMap { $0 as? String }.joined(separator: ", ") + ".").font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("strati-manca") }
        } footer: { Text((s.certa ? "" : "Contiene ipotesi. ") + "È una stima con valori indicativi, \(esterno ? "verso l'esterno" : "fra due stanze"): più è bassa, meno calore passa. Non vale come certificazione.") }
    }

    /// Quanti altri muri aspettano gli stessi strati: su questo piano e in tutta la casa.
    private func quanti() -> (Int, Int) {
        guard var p = modello.trova(proprietaID) else { return (0, 0) }
        if let r = ruoli[pianoID] { p.segnaMuri(r, piano: pianoID) }
        let v = p.muriSenzaStrati(come: muroID, piano: pianoID, ovunque: true)
        return (v.filter { $0.piano == pianoID }.count, v.count)
    }
    @ViewBuilder private func altri(_ d: Dati) -> some View {
        let (qui, ovunque) = quanti()
        let nome = d.muro.ruolo == .perimetrale ? "perimetrali" : "portanti"
        if ovunque > 0 {
            Section {
                Picker("Vale per", selection: $vale) {
                    Text("Solo questo muro").tag(Vale.questo)
                    if qui > 0 { Text("Tutti i \(nome) di \(d.piano.nome)").tag(Vale.piano) }
                    if ovunque > qui { Text("Tutti i \(nome) della casa").tag(Vale.casa) }
                }.pickerStyle(.inline).labelsHidden()
            } header: { Text("Vale per") } footer: { Text("Gli altri prendono gli stessi materiali. Gli spessori solo se hanno lo stesso totale. Chi ha già i suoi strati resta com'è.") }
        }
    }

    static func numero(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "it_IT"))) }
    static func cm(_ v: Double) -> String { (v * 100).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "it_IT"))) + " cm" }

    private func leggi() {
        guard !letto, let d = dati else { return }
        letto = true; anno = modello.trova(proprietaID)?.annoCostruzione.map(String.init) ?? ""
        guard let s = d.piano.strati(di: d.muro) else { return }
        strati = s.strati
        if let v = s.da.flatMap(d.piano.versoRivestito) { let p = verso(d, 0); lato = v.x * p.x + v.z * p.z > 0 ? 0 : 1 }
    }
    private func salva(_ d: Dati) {
        var fatto = false; let s = scritta(d), a = annoScritto
        if modello.modifica(proprietaID, { p in if let r = ruoli[pianoID] { p.segnaMuri(r, piano: pianoID) }; p.annoCostruzione = a; fatto = p.indica(s, muro: d.muro.id, piano: pianoID); if fatto, vale != .questo { _ = p.estendiStrati(da: d.muro.id, piano: pianoID, ovunque: vale == .casa) } }), fatto { chiudi() } else { fallito = true }
    }
}

/// Gli strati in ordine, da toccare per correggerli.
struct ElencoStrati: View {
    @Binding var strati: [Strato]
    /// Il materiale proposto quando se ne aggiunge uno.
    let primo: Strato.Materiale
    @State private var aperto: Strato?
    var body: some View {
        ForEach(strati) { x in
            Button { aperto = x } label: {
                HStack {
                    VStack(alignment: .leading) { Text(x.materiale.nome).foregroundStyle(Color.primary); Text(x.origine.nome).font(.footnote).foregroundStyle(x.origine == .ipotesi ? Color.orange : Color(.secondaryLabel)) }
                    Spacer(); Text(x.spessore.map(StratiView.cm) ?? "? cm").foregroundStyle(Color(.secondaryLabel))
                }
            }.accessibilityElement(children: .combine)
        }.onMove { strati.move(fromOffsets: $0, toOffset: $1) }.onDelete { strati.remove(atOffsets: $0) }
        Button("Aggiungi uno strato", systemImage: "plus") { aperto = Strato(primo, origine: .visto) }
            .sheet(item: $aperto) { s in StratoView(strato: s, nuovo: !strati.contains { $0.id == s.id }) { n in if let k = strati.firstIndex(where: { $0.id == n.id }) { strati[k] = n } else { strati.append(n) } } }
    }
}

/// Quanto resta per l'unico strato senza spessore: si usa solo toccandolo.
struct RestoStrati: View {
    @Binding var strati: [Strato]
    let totale: SpessoreMuro?
    var body: some View {
        if let r = Stratigrafia(strati: strati, indicata: .now).resto(su: totale) {
            Button { if let k = strati.firstIndex(where: { $0.id == r.strato.id }) { strati[k].spessore = r.metri } } label: {
                VStack(alignment: .leading) { Text("Per differenza restano \(StratiView.cm(r.metri))"); Text("Tocca per usarli come spessore di «\(r.strato.materiale.nome)».").font(.footnote).foregroundStyle(Color(.secondaryLabel)) }
            }.accessibilityIdentifier("strati-resto")
        }
    }
}

/// Un tramezzo tipico: si dice una volta sola, per il piano o per la casa (M14).
struct TramezziView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var cm = ""
    @State private var strati: [Strato] = []
    @State private var ovunque = true
    @State private var letto = false
    @State private var fallito = false
    @FocusState private var scrive: Bool

    private var piani: [Piano] { modello.trova(proprietaID)?.edifici.flatMap(\.piani) ?? [] }
    private var metri: Double? { Double(cm.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")).map { $0 / 100 } }
    private var sbagliato: Bool { !cm.trimmingCharacters(in: .whitespaces).isEmpty && metri.map(SpessoreMuro.possibili.contains) != true }
    private var scritti: Tramezzi { Tramezzi(spessore: metri, strati: strati, indicati: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())) }

    var body: some View {
        let nome = piani.first { $0.id == pianoID }?.nome ?? ""
        NavigationStack {
            List {
                Section {
                    HStack { Text("Spessore misurato"); TextField("Non so", text: $cm).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityIdentifier("tramezzi-cm"); Text("cm").foregroundStyle(.secondary) }
                    if sbagliato { Text("Scrivi i centimetri, da 3 a 200.").font(.footnote).foregroundStyle(.red) }
                } footer: { Text("Intonaci compresi: si misura sullo stipite di una porta. Vale per i muri interni che non hai segnato come perimetrali o portanti.") }
                Section {
                    ElencoStrati(strati: $strati, primo: .foratino)
                    RestoStrati(strati: $strati, totale: sbagliato ? nil : scritti.totale)
                    if !sbagliato, !strati.isEmpty, let d = scritti.dubbio { Label("Non torna: \(d).", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange).accessibilityIdentifier("tramezzi-dubbio") }
                } header: { Text("Strati, uno dopo l'altro") }
                if piani.count > 1 {
                    Section { Picker("Vale per", selection: $ovunque) { Text("Tutta la casa").tag(true); Text("Solo \(nome)").tag(false) }.pickerStyle(.inline).labelsHidden() } header: { Text("Vale per") } footer: { if ovunque { Text("Sostituisce ciò che avevi scritto per i tramezzi degli altri piani.") } }
                }
                Section { Text("È una descrizione: le stanze non si spostano.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Tramezzi").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { salva() }.disabled(sbagliato).accessibilityIdentifier("tramezzi-salva") }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
        }
        .onAppear {
            guard !letto else { return }; letto = true
            guard let t = piani.first(where: { $0.id == pianoID })?.tramezzi else { return }
            cm = t.spessore.map { ($0 * 100).formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(Locale(identifier: "it_IT"))) } ?? ""; strati = t.strati
            // Se gli altri piani dicono altro, correggere questo non li cambia da solo.
            ovunque = piani.allSatisfy { x in x.tramezzi.map { $0.spessore == t.spessore && $0.strati.map(\.materiale) == t.strati.map(\.materiale) && $0.strati.map(\.spessore) == t.strati.map(\.spessore) } ?? false }
        }
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "Controlla spessore e strati.") }
    }
    private func salva() {
        var fatto = false; let t = scritti
        if modello.modifica(proprietaID, { p in fatto = p.indicaTramezzi(t, piano: pianoID, ovunque: ovunque) }), fatto { chiudi() } else { fallito = true }
    }
}

/// Uno strato: materiale, spessore e come lo si sa.
private struct StratoView: View {
    @State var strato: Strato
    let nuovo: Bool
    let fatto: (Strato) -> Void
    @State private var cm = ""
    @State private var lambda = ""
    @FocusState private var scrive: Bool
    @Environment(\.dismiss) private var chiudi

    private func numero(_ t: String) -> Double? { Double(t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    private var spessore: Double? { numero(cm).map { $0 / 100 } }
    private var valido: Bool {
        (cm.isEmpty || spessore.map(Strato.possibili.contains) == true) && (lambda.isEmpty || numero(lambda).map(Strato.conducibili.contains) == true)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                Picker("Materiale", selection: $strato.materiale) { ForEach(Strato.Materiale.allCases, id: \.self) { Text($0.nome).tag($0) } }.pickerStyle(.navigationLink).accessibilityIdentifier("strato-materiale")
                HStack { Text("Spessore"); TextField("Non so", text: $cm).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityIdentifier("strato-cm"); Text("cm").foregroundStyle(.secondary) }
                } footer: { if let t = strato.materiale.precisazione { Text(t) } }
                Section("Come lo sai") {
                    Picker("Come lo sai", selection: $strato.origine) { Text("Visto").tag(Strato.Origine.visto); Text("Documento").tag(Strato.Origine.documento); Text("Ipotesi").tag(Strato.Origine.ipotesi) }.pickerStyle(.segmented)
                }
                if strato.materiale != .aria {
                    Section {
                        HStack { Text("Conducibilità λ"); TextField(strato.materiale.conducibilita.map { StratiView.numero($0) } ?? "Non so", text: $lambda).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityIdentifier("strato-lambda"); Text("W/mK").foregroundStyle(.secondary) }
                    } footer: { Text(strato.materiale.conducibilita == nil ? "Facoltativa. È sulla scheda del prodotto: senza, l'app non calcola la dispersione." : "Facoltativa: se la lasci vuota vale quella indicativa in grigio.") }
                }
                if !valido { Text("Controlla i numeri: lo spessore va da 0,1 a 200 cm.").font(.footnote).foregroundStyle(.red) }
            }
            .navigationTitle(nuovo ? "Nuovo strato" : "Strato").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("OK") { var s = strato; s.spessore = spessore; s.conducibilita = s.materiale == .aria ? nil : numero(lambda); fatto(s); chiudi() }.disabled(!valido).accessibilityIdentifier("strato-ok") }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
        }
        .onAppear {
            func t(_ v: Double?, _ k: Double) -> String { v.map { ($0 * k).formatted(.number.precision(.fractionLength(0...3)).grouping(.never).locale(Locale(identifier: "it_IT"))) } ?? "" }
            cm = t(strato.spessore, 100); lambda = t(strato.conducibilita, 1)
        }
    }
}
