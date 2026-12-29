import PiantaCore
import SwiftUI

/// Che cosa si sa dello spessore di un muro su questo piano. Solo una misura sposta le stanze, e si vede prima quali.
struct SpessoreView: View {
    let proprietaID, pianoID, muroID: UUID
    /// Ruoli come sono sullo schermo dei muri, per piano: si salvano solo con Salva.
    let ruoli: [UUID: [UUID: RuoloMuro]]
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var origine = SpessoreMuro.Origine.misurato
    @State private var misura = ""
    @State private var minimo = ""
    @State private var massimo = ""
    /// 0 e 1 sono i due lati del muro; nil se non c'è o non si sa.
    @State private var rivestito: Int?
    @State private var strato = ""
    /// Lato scelto dall'utente; finché è nil vale quello che il confronto distingue, se lo distingue.
    @State private var lato: Int?
    @State private var letto = false
    @State private var fallito = false
    @FocusState private var scrive: Bool

    private var proprieta: Proprieta? { modello.trova(proprietaID) }
    private var nord: Double? { proprieta?.nord(su: pianoID)?.gradi }

    private struct Dati { let piano: Piano; let muro: Piano.MuroMaestro; let separazione: Separazione?; let vicino: Piano?; let altrove: [(piano: String, testo: String)] }
    private var dati: Dati? {
        let tutti = (proprieta?.edifici ?? []).flatMap(\.piani).map { f in ruoli[f.id].map(f.con) ?? f }
        guard let f = tutti.first(where: { $0.id == pianoID }), let m = f.muriMaestri.first(where: { $0.facce.contains(muroID) }) else { return nil }
        // Il piano più vicino con i muri segnati fa da confronto.
        let vicini = tutti.filter { $0.id != f.id }.sorted { abs($0.indice - f.indice) < abs($1.indice - f.indice) }
        let altrove = vicini.compactMap { k in f.corrispondente(di: m, su: k).flatMap { k.descrizioneSpessore($0) }.map { (k.nome, $0) } }
        return Dati(piano: f, muro: m, separazione: f.separazione(m), vicino: vicini.first { Sovrapposizione.scarto(f, da: $0) != nil }, altrove: altrove)
    }

    // MARK: Ciò che è scritto

    /// Metri; nil se il campo è vuoto o non è un numero di centimetri.
    private func metri(_ t: String) -> Double? { Double(t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")).map { $0 / 100 } }
    private func sbagliato(_ t: String) -> Bool { !t.trimmingCharacters(in: .whitespaces).isEmpty && !(metri(t).map(SpessoreMuro.possibili.contains) ?? false) }
    private func scritto(_ d: Dati) -> SpessoreMuro? {
        let campi = origine == .misurato ? [misura] : [minimo, massimo]
        guard !campi.contains(where: sbagliato), rivestito == nil || strato.isEmpty || metri(strato) != nil else { return nil }
        let r = rivestito.flatMap { d.piano.rivestimento(di: d.muro, verso: versoLato(d, $0), spessore: metri(strato)) }, ora = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())
        let s = origine == .misurato ? metri(misura).map { SpessoreMuro.misurato($0, rivestimento: r, indicato: ora) } : SpessoreMuro(origine: .stimato, minimo: metri(minimo), massimo: metri(massimo), rivestimento: r, indicato: ora)
        return s.flatMap { $0.valido ? $0 : nil }
    }
    /// Dal muro verso quel lato, in pianta. Se si vede una faccia sola, il primo lato è quello della stanza.
    private func versoLato(_ d: Dati, _ l: Int) -> Punto {
        let v = d.separazione?.verso ?? Disegno(d.piano).elementi.first { $0.id == d.muro.id }?.interno ?? Punto(0, 0, 1)
        return l == 0 ? v : Punto(-v.x, 0, -v.z)
    }
    private func leggi() {
        guard !letto, let d = dati else { return }
        letto = true
        guard let s = d.piano.indicato(per: d.muro) else { return }
        func cm(_ v: Double?) -> String { v.map { ($0 * 100).formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(Locale(identifier: "it_IT"))) } ?? "" }
        origine = s.origine; if s.origine == .misurato { misura = cm(s.minimo) } else { minimo = cm(s.minimo); massimo = cm(s.massimo) }
        if let r = s.rivestimento, let v = d.piano.versoRivestito(r) { strato = cm(r.spessore); let p = versoLato(d, 0); rivestito = v.x * p.x + v.z * p.z > 0 ? 0 : 1 }
    }

    // MARK: Che cosa si sposta

    /// Vero se la misura cambia la distanza fra le facce in pianta.
    private func sposta(_ d: Dati) -> Bool {
        guard let v = scritto(d)?.misura, let s = d.separazione, s.traverse.isEmpty, let a = s.attuale else { return false }
        return Separazione.ammessi.contains(v) && abs(a - v) > 0.005
    }
    private func spostato(_ d: Dati, _ l: Int) -> Piano? {
        guard let s = scritto(d), let v = s.misura, let x = d.separazione, let t = x.mossa(v, lato: l) else { return nil }
        var f = d.piano
        for i in f.stanze.indices where x.lati[l].contains(f.stanze[i].id) { Allineamento.colloca(&f.stanze[i], t, come: nil) }
        // Il confronto tiene conto del rivestimento appena scritto.
        var nuovo = s; nuovo.facce = d.muro.facce; let vecchio = d.piano.indicato(per: d.muro)?.id
        f.spessori = (f.spessori ?? []).filter { $0.id != vecchio } + [nuovo]
        return f
    }
    private func scarto(_ d: Dati, _ f: Piano?) -> Double? { f.flatMap { f in d.vicino.flatMap { Sovrapposizione.scarto(f, da: $0) } } }
    /// Nil se il confronto con l'altro piano non distingue i due lati (G4).
    private func distinto(_ d: Dati) -> Int? {
        guard let a = scarto(d, spostato(d, 0)), let b = scarto(d, spostato(d, 1)), abs(a - b) > 0.02 else { return nil }
        return a < b ? 0 : 1
    }

    private func nomi(_ d: Dati, _ l: Int) -> String {
        guard let s = d.separazione else { return "" }
        return d.piano.stanze.filter { s.lati[l].contains($0.id) }.map(\.nome).formatted(.list(type: .and).locale(Locale(identifier: "it_IT")))
    }
    /// "A nord", se si sa dov'è il nord.
    private func parte(_ d: Dati, _ l: Int) -> String {
        Self.parte(d.separazione?.verso, nord, l)
    }
    static func parte(_ verso: Punto?, _ nord: Double?, _ l: Int) -> String {
        guard let v = verso else { return l == 0 ? "Verso l'interno" : "Verso l'esterno" }
        guard let nord else { return l == 0 ? "Da una parte" : "Dall'altra" }
        let g = nord * .pi / 180, s = l == 0 ? 1.0 : -1, x = s * (v.x * cos(g) - v.z * sin(g)), y = s * (v.x * sin(g) + v.z * cos(g))
        return abs(y) >= abs(x) ? (y < 0 ? "A nord" : "A sud") : (x > 0 ? "A est" : "A ovest")
    }

    var body: some View {
        let d = dati, muove = d.map(sposta) ?? false, l = lato ?? d.flatMap { muove ? distinto($0) : nil }
        NavigationStack {
            Group { if let d { contenuto(d, muove, l) } else { ContentUnavailableView("Muro non trovato", systemImage: "square.dashed") } }
                .navigationTitle("Spessore del muro").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Salva") { if let d { salva(d, muove ? l : nil) } }.disabled(d.flatMap(scritto) == nil || (muove && l == nil)).accessibilityIdentifier("spessore-salva") }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
                }
        }
        .onAppear(perform: leggi)
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "Lo spessore non si può applicare a questo muro.") }
    }

    private func contenuto(_ d: Dati, _ muove: Bool, _ l: Int?) -> some View {
        let nuovo = muove ? l.flatMap { spostato(d, $0) } : nil, mosse = nuovo == nil ? [] : l.map { d.separazione?.lati[$0] ?? [] } ?? []
        return VStack(spacing: 0) {
            PiantaCanvas(piano: nuovo ?? d.piano, tinte: Dictionary(mosse.map { ($0, .blue) }, uniquingKeysWith: { a, _ in a }), sigle: false, nomi: true, ruoli: true, traccia: d.vicino?.tracciaMaestri ?? [], nord: nord)
                .frame(height: scrive ? 200 : 300).accessibilityElement().accessibilityLabel("Pianta di \(d.piano.nome)\(nuovo == nil ? "" : " con il nuovo spessore")")
            List {
                valori(d)
                strati(d)
                if muove { lati(d, l, nuovo) }
                Section { Text("Si salvano anche i ruoli dei muri di questo piano. Se le stanze si spostano, mobili, note, misure e scale le seguono. Per tornare indietro apri Note, impianti e versioni.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    private func campo(_ nome: String, _ t: Binding<String>, _ id: String) -> some View {
        HStack { Text(nome); TextField("0", text: t).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityLabel("\(nome), centimetri").accessibilityIdentifier(id); Text("cm").foregroundStyle(.secondary) }
    }

    private func valori(_ d: Dati) -> some View {
        Section {
            Picker("Come lo sai", selection: $origine) { Text("Misurato").tag(SpessoreMuro.Origine.misurato); Text("Stimato").tag(SpessoreMuro.Origine.stimato) }.pickerStyle(.segmented)
            if origine == .misurato { campo("Spessore totale", $misura, "spessore-cm") } else { campo("Almeno", $minimo, "spessore-minimo"); campo("Al massimo", $massimo, "spessore-massimo") }
            if (origine == .misurato ? [misura] : [minimo, massimo]).contains(where: sbagliato) { Text("Scrivi i centimetri, da 3 a 200.").font(.footnote).foregroundStyle(.red) }
            else if let a = metri(minimo), let b = metri(massimo), origine == .stimato, a > b { Text("Il minimo supera il massimo.").font(.footnote).foregroundStyle(.red) }
            if let x = d.separazione, !x.traverse.isEmpty {
                Label("\(x.traverse.formatted(.list(type: .and).locale(Locale(identifier: "it_IT")))): sta da tutte e due le parti del muro. Lo spessore si annota, ma la pianta cambia solo dopo Dividi una stanza.", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange).accessibilityIdentifier("spessore-traversa")
            } else if let v = scritto(d)?.misura, d.separazione?.attuale != nil, !Separazione.ammessi.contains(v) {
                Label("Si annota, ma l'app sposta le stanze solo per spessori da 5 a 70 cm.", systemImage: "info.circle").font(.footnote)
            }
            if let a = d.separazione?.attuale { LabeledContent("Ora in pianta", value: a < 0.06 ? "le stanze si toccano" : "\(Int((a * 100).rounded())) cm").font(.footnote) }
            ForEach(d.altrove, id: \.piano) { x in LabeledContent(x.piano, value: x.testo).font(.footnote).accessibilityIdentifier("spessore-altrove") }
        } footer: {
            Text((origine == .misurato ? "Misura in un passaggio, isolante e finiture compresi." : "Basta uno dei due valori. Una stima si annota e non sposta le stanze.") + (d.altrove.isEmpty ? "" : " Lo spessore può cambiare da un piano all'altro: quello degli altri è solo per confronto."))
        }
    }

    private func strati(_ d: Dati) -> some View {
        Section {
            Picker("Lato", selection: $rivestito) {
                Text("Nessuno, o non so").tag(Int?.none)
                ForEach(0..<2, id: \.self) { k in Text(parte(d, k)).tag(Int?.some(k)) }
            }.accessibilityIdentifier("rivestimento-lato")
            if rivestito != nil { campo("Il suo spessore, se lo sai", $strato, "rivestimento-cm") }
            if rivestito != nil, !strato.isEmpty, scritto(d) == nil, metri(misura) != nil || metri(minimo) != nil || metri(massimo) != nil { Text("Dev'essere più sottile del muro intero.").font(.footnote).foregroundStyle(.red) }
        } header: { Text("Isolante o controparete") } footer: { Text("I piani si confrontano sulla parte portante del muro: sapere da che lato è rivestito evita spostamenti sbagliati.") }
    }

    private func lati(_ d: Dati, _ l: Int?, _ nuovo: Piano?) -> some View {
        Section {
            if l == nil { Label(d.vicino.map { "Il confronto con \($0.nome) non dice quale lato spostare: scegli tu." } ?? "Scegli quale lato spostare.", systemImage: "hand.point.up.left").font(.footnote).accessibilityIdentifier("spessore-scegli") }
            ForEach(0..<2, id: \.self) { k in
                Button { lato = k } label: { HStack { VStack(alignment: .leading) { Text(parte(d, k)); Text(nomi(d, k)).font(.footnote).foregroundStyle(.secondary) }; Spacer(); if k == l { Image(systemName: "checkmark") } } }
                    .foregroundStyle(.primary).accessibilityAddTraits(k == l ? .isSelected : []).accessibilityIdentifier("spessore-lato-\(k)")
            }
        } header: { Text("Si spostano le stanze, in blu") } footer: {
            if let f = d.vicino, let prima = scarto(d, d.piano) {
                Text("Distanza media dai muri di \(f.nome), in grigio: \(Int((prima * 100).rounded())) cm" + (scarto(d, nuovo).map { ", dopo \(Int(($0 * 100).rounded())) cm." } ?? ".")).accessibilityIdentifier("spessore-scarto")
            }
        }
    }

    private func salva(_ d: Dati, _ l: Int?) {
        guard let s = scritto(d) else { return }
        var fatto = false
        if modello.modifica(proprietaID, { p in if let r = ruoli[pianoID] { p.segnaMuri(r, piano: pianoID) }; fatto = p.indica(s, muro: d.muro.id, piano: pianoID, spostando: l) }), fatto { chiudi() } else { fallito = true }
    }
}
