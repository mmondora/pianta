import PiantaCore
import SwiftUI

/// Scale che partono o arrivano a un piano. Ogni capo si segna dal suo piano, da fermi.
struct ScaleView: View {
    let proprietaID: UUID
    let pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var ripresa: RipresaEsterna?
    /// Capo da segnare: prima si sceglie come.
    @State private var come: SegnaScalaView.Scopo?
    @State private var pianta: SegnaScalaView.Scopo?
    /// Misure scritte e non ancora salvate: si salvano anche uscendo.
    @State private var testi: [UUID: Testi] = [:]

    struct Testi: Equatable {
        var gradini: String, alzata: String, errore: String?
        init(_ s: Scala) {
            gradini = s.gradini.map(String.init) ?? ""
            alzata = s.alzata.map { ($0 * 100).formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(Locale(identifier: "it_IT"))) } ?? ""
        }
        func cambiati(_ s: Scala) -> Bool { let v = Testi(s); return gradini != v.gradini || alzata != v.alzata }
    }

    var body: some View {
        let p = modello.trova(proprietaID), piani = (p?.edifici ?? []).flatMap(\.piani).sorted { $0.indice > $1.indice }
        let qui = piani.first { $0.id == pianoID }, altri = piani.filter { $0.id != pianoID }
        NavigationStack {
            List {
                Section {
                    Label("Con pianerottoli intermedi segnala sulla pianta: da una rampa la successiva non si vede. Una scala per ogni coppia di piani.", systemImage: "map").font(.callout)
                    Label("Non salire guardando lo schermo: segna la partenza, metti via il telefono, sali e poi segna l'arrivo.", systemImage: "exclamationmark.triangle").font(.callout)
                }
                ForEach((p?.scale ?? []).filter { $0.bassoID == pianoID || $0.altoID == pianoID }) { s in
                    RigaScala(proprietaID: proprietaID, scala: s, piani: piani, testi: Binding { testi[s.id] ?? Testi(s) } set: { testi[s.id] = $0 }, salva: { salva(s) }) { if salvaTutte() { come = .init(scala: s, alto: $0) } }
                }
                Section("Nuova scala da \(qui?.nome ?? "questo piano")") {
                    ForEach(altri) { f in
                        let sale = f.indice > (qui?.indice ?? 0)
                        Button(sale ? "Sale a \(f.nome)" : "Scende a \(f.nome)", systemImage: sale ? "arrow.up.right" : "arrow.down.right") {
                            if salvaTutte() { come = .init(scala: Scala(creata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()), bassoID: sale ? pianoID : f.id, altoID: sale ? f.id : pianoID), alto: !sale) }
                        }
                    }
                    if altri.isEmpty { Text("Prima aggiungi l'altro piano, con \"Aggiungi un piano\". Può essere ancora vuoto.") }
                }
            }
            .navigationTitle("Scale").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { if salvaTutte() { chiudi() } } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } }
            }
        }
        .confirmationDialog(come.map { "Capo in \($0.alto ? "alto" : "basso") della scala, a \(nomePiano($0))" } ?? "", isPresented: Binding { come != nil } set: { if !$0 { come = nil } }, titleVisibility: .visible, presenting: come) { c in
            if conPianta(c) { Button("Indica sulla pianta") { pianta = c } }
            Button("Inquadra il gradino") { ripresa = segna(c.scala, alto: c.alto) }
            Button("Annulla", role: .cancel) {}
        } message: { c in Text(conPianta(c) ? "Sulla pianta non serve essere sul posto." : "\(nomePiano(c)) non ha ancora una pianta.") }
        .sheet(item: $pianta) { SegnaScalaView(proprietaID: proprietaID, scopo: $0) }
        .fullScreenCover(item: $ripresa) { EsternoView(ripresa: $0) }
    }

    private func nomePiano(_ c: SegnaScalaView.Scopo) -> String { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == (c.alto ? c.scala.altoID : c.scala.bassoID) }?.nome ?? "altro piano" }
    private func conPianta(_ c: SegnaScalaView.Scopo) -> Bool { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == (c.alto ? c.scala.altoID : c.scala.bassoID) }?.stanze.isEmpty == false }
    private func salvaTutte() -> Bool { (modello.trova(proprietaID)?.scale ?? []).reduce(true) { ok, s in salva(s) && ok } }

    /// Falso se ciò che è scritto non è valido o non è stato salvato: l'errore compare sotto i campi.
    @discardableResult private func salva(_ s: Scala) -> Bool {
        guard var t = testi[s.id], t.cambiati(s) else { testi[s.id] = nil; return true }
        let g = t.gradini.trimmingCharacters(in: .whitespaces), a = t.alzata.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let n = Int(g), v = Double(a).map { $0 / 100 }
        if !g.isEmpty, n.map(Scala.gradiniPossibili.contains) != true { t.errore = "Scrivi il numero di gradini, da 1 a 60." }
        else if !a.isEmpty, v.map(Scala.alzatePossibili.contains) != true { t.errore = "L'altezza di un gradino va scritta in centimetri, da 5 a 40." }
        else if modello.modifica(proprietaID, { p in if let i = p.scale?.firstIndex(where: { $0.id == s.id }) { p.scale![i].gradini = n; p.scale![i].alzata = v } }) { testi[s.id] = nil; return true }
        else { t.errore = "Non salvato: riprova." }
        testi[s.id] = t; return false
    }

    private func segna(_ s: Scala, alto: Bool) -> RipresaEsterna {
        RipresaEsterna(modello: modello, proprietaID: proprietaID, pianoID: alto ? s.altoID : s.bassoID, scopo: .scala(s, alto: alto))
    }
}

private struct RigaScala: View {
    let proprietaID: UUID
    let scala: Scala
    let piani: [Piano]
    @Binding var testi: ScaleView.Testi
    let salva: () -> Void
    let segna: (Bool) -> Void
    @Environment(ModelloApp.self) private var modello
    @State private var errore: String?
    @State private var elimina = false
    @State private var applica = false

    private func nome(_ id: UUID) -> String { piani.first { $0.id == id }?.nome ?? "altro piano" }

    var body: some View {
        Section("\(nome(scala.bassoID)) → \(nome(scala.altoID))") {
            capo("Partenza", nome(scala.bassoID), fatto: scala.partenza, alto: false)
            capo("Arrivo", nome(scala.altoID), fatto: scala.arrivo, alto: true)
            HStack { Text("Gradini di tutte le rampe, compreso l'ultimo"); TextField("numero", text: $testi.gradini).keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityIdentifier("scala-gradini") }
            HStack { Text("Altezza di un gradino, cm"); TextField("con il metro", text: $testi.alzata).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("scala-alzata") }
            ForEach(rampe) { r in
                Text("La scansione vede una rampa \(r.nome) larga \(Disegno.metri(r.rampa.larghezza)) m, lunga \(Disegno.metri(r.rampa.lunghezza)) m, che sale di \(Disegno.metri(r.rampa.altezza)) m. Dividi l'altezza per i gradini di quella rampa e confronta con il metro.").font(.footnote).foregroundStyle(.secondary)
            }
            if testi.cambiati(scala) { Button("Salva misure", action: salva) }
            if let errore = testi.errore ?? errore { Text(errore).foregroundStyle(.red) }
            if let d = scala.dislivello {
                LabeledContent("Da pavimento a pavimento", value: "\(Disegno.metri(d)) m").accessibilityIdentifier("scala-dislivello")
                if let c = correzione, abs(c) >= 0.01 {
                    Text("Nel rilievo ora sono \(Disegno.metri(d - c)) m: lo spessore del solaio non era misurato.").font(.footnote).foregroundStyle(.secondary)
                    Button("Usa il dislivello della scala") { applica = true }
                }
            }
            if let v = scala.pedataInsolita {
                Label("In pianta ogni gradino sarebbe profondo \(Int((v * 100).rounded())) cm: controlla il numero di gradini, i punti in cui la scala gira e la sovrapposizione dei piani in Allinea stanze.", systemImage: "exclamationmark.triangle").font(.footnote)
            }
            Button("Elimina scala", role: .destructive) { elimina = true }
        }
        .buttonStyle(.borderless)
        .confirmationDialog("Eliminare la scala?", isPresented: $elimina, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { errore = modello.eliminaScala(scala.id, di: proprietaID) }
        } message: { Text("Potrai recuperarla da Eliminati, nella pagina della casa.") }
        .confirmationDialog("Cambiare l'altezza di \(nome(scala.altoID))?", isPresented: $applica, titleVisibility: .visible) {
            Button("Cambia altezza") { errore = modello.modifica(proprietaID) { $0.applicaDislivello(scala) } ? nil : "Non salvato: riprova." }
        } message: { Text("\(nome(scala.altoID)) e i piani sopra si spostano di \(Disegno.metri(correzione ?? 0)) m in altezza. In pianta non cambia nulla.") }
    }

    private struct Vista: Identifiable { let nome: String; let rampa: Rampa; var id: UUID { rampa.id } }
    /// Solo le rampe nella stanza da cui parte la scala, o in cui arriva.
    private var rampe: [Vista] {
        let s = Set([scala.partenza?.stanzaID, scala.arrivo?.stanzaID].compactMap { $0 })
        return piani.filter { $0.id == scala.bassoID || $0.id == scala.altoID }.flatMap { f in f.rampe.filter { s.contains($0.stanzaID) }.map { Vista(nome: "a \(f.nome)", rampa: $0) } }
    }
    private var correzione: Double? { modello.trova(proprietaID)?.correzione(scala) }

    @ViewBuilder private func capo(_ titolo: String, _ piano: String, fatto: Scala.Capo?, alto: Bool) -> some View {
        Button { segna(alto) } label: {
            HStack {
                Image(systemName: fatto == nil ? "circle.dashed" : "checkmark.circle.fill").foregroundStyle(fatto == nil ? .orange : .green)
                VStack(alignment: .leading) {
                    Text("\(titolo), \(piano)").foregroundStyle(.primary)
                    Text(fatto.map { "Segnata, larga \(Disegno.metri($0.larghezza)) m. Tocca per rifarla." } ?? "Da segnare quando sei a \(piano).").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }.accessibilityElement(children: .combine)
    }
}
