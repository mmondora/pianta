import PiantaCore
import SwiftUI

extension Impianto.Tipo {
    var icona: String {
        switch self {
        case .interruttore: "lightswitch.on"; case .presa: "poweroutlet.type.l"; case .puntoLuce: "lightbulb"; case .presaTV: "tv"; case .presaRete: "network"
        case .quadro: "bolt.square"; case .termostato: "thermometer.medium"; case .termosifone: "heater.vertical"; case .acqua: "drop"; case .sensore: "sensor"; case .telecamera: "video"; case .rete: "desktopcomputer"; case .altro: "questionmark"
        case .caldaia: "flame"; case .pompaCalore: "fan"; case .stufa: "fireplace"; case .camino: "fireplace.fill"; case .scaldabagno: "drop.degreesign"; case .solareTermico: "sun.max"; case .accumulo: "cylinder"
        case .pavimentoRadiante: "heat.waves"; case .ventilconvettore: "wind"; case .climatizzatore: "air.conditioner.horizontal"; case .scaldasalviette: "heater.vertical.fill"
        }
    }
    var colore: Color {
        if gruppo == .fonti { return .red }; if gruppo == .scaldano { return .pink }
        return switch self { case .interruttore: .indigo; case .presa: .orange; case .puntoLuce: .yellow; case .presaTV, .presaRete: .teal; case .quadro: .red; case .termostato: .pink; case .acqua: .blue; case .sensore: .cyan; case .telecamera: .purple; case .rete: .brown; default: .gray }
    }
}

/// "Che cos'è?": pulsanti grandi, da usare con una mano. Il tipo lo decide sempre l'utente.
struct SceltaImpianto: View {
    /// L'oggetto già segnato, se se ne è toccato uno.
    let esistente: Impianto?
    let dove: String
    let connessi: Connessi
    /// Un oggetto nuovo di cui si sa già che cos'è, ma da confermare.
    var daConfermare: Impianto?
    /// Riceve nota e abbinamento scritti fin qui: spostandolo non si perdono.
    var sposta: ((String?, Abbinamento?) -> Void)?
    let scegli: (Impianto.Tipo, Impianto.Energia?, String?, Abbinamento?) -> String?
    let elimina: () -> String?
    @State private var nota: String
    @State private var casa: Abbinamento?
    @State private var proposto: Impianto.Tipo?
    /// Scelto un tipo che può funzionare in più modi: prima di salvare si chiede quale.
    @State private var conCheCosa: Impianto.Tipo?
    @State private var errore: String?
    @Environment(\.dismiss) private var chiudi

    init(esistente: Impianto?, dove: String, connessi: Connessi, daConfermare: Impianto? = nil, sposta: ((String?, Abbinamento?) -> Void)? = nil, scegli: @escaping (Impianto.Tipo, Impianto.Energia?, String?, Abbinamento?) -> String?, elimina: @escaping () -> String?) {
        self.esistente = esistente; self.dove = dove; self.connessi = connessi; self.daConfermare = daConfermare; self.sposta = sposta; self.scegli = scegli; self.elimina = elimina
        let noto = esistente ?? daConfermare
        _casa = State(initialValue: noto?.casa); _proposto = State(initialValue: noto?.tipo)
        _nota = State(initialValue: esistente?.nota ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text((esistente == nil ? "" : "Già segnato. ") + dove).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("impianto-dove")
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                    TextField("Nota facoltativa, prima di scegliere", text: $nota).textFieldStyle(.roundedBorder)
                    if connessi.elenco != nil || casa != nil {
                        NavigationLink { SceltaDispositivo(connessi: connessi, tipo: proposto, scelto: casa?.id, senza: "Nessun abbinamento") { d in if let d { casa = d.abbinamento; if esistente == nil { proposto = d.tipo } } else { casa = nil } } } label: {
                            Label(casa.map { "Home Assistant: \(connessi.dispositivo($0)?.nomi ?? $0.nome)" } ?? "Abbina a Home Assistant", systemImage: "link").frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                        }.buttonStyle(.bordered).accessibilityIdentifier("impianto-casa")
                        if let d = connessi.dispositivo(casa) {
                            VStack(alignment: .leading, spacing: 4) {
                                SchedaDispositivo(d: d, connessi: connessi, conNome: false, letto: connessi.elenco?.creato)
                                if let altrove = connessi.altrove(d) { Label { Text("In Home Assistant risulta in \(altrove): è quello giusto?").foregroundStyle(Color.primary) } icon: { Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange) }.font(.footnote.bold()) }
                            }.padding(.horizontal, 4).accessibilityElement(children: .combine).accessibilityIdentifier("impianto-scheda")
                        }
                    }
                    if let sposta { Button { chiudi(); sposta(pulita, casa) } label: { Label("Spostalo: poi tocca il punto giusto", systemImage: "arrow.up.and.down.and.arrow.left.and.right").frame(maxWidth: .infinity, minHeight: 34, alignment: .leading) }.buttonStyle(.bordered) }
                    ForEach(Impianto.Tipo.Gruppo.allCases) { g in
                        Text(g.rawValue).font(.headline).padding(.top, 4).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(g.tipi, id: \.self) { t in
                                Button { if t.energie.isEmpty { salva(t) } else { conCheCosa = t } } label: {
                                    Label(t.nome, systemImage: t.icona).frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                                }.buttonStyle(.bordered).tint(t == proposto ? .blue : .primary)
                            }
                        }
                    }
                }.padding()
            }
            .alert(conCheCosa.map { "\($0.nome): con che cosa funziona?" } ?? "", isPresented: Binding { conCheCosa != nil } set: { if !$0 { conCheCosa = nil } }, presenting: conCheCosa) { t in
                ForEach(t.energie, id: \.self) { e in Button(e.nome.prefix(1).uppercased() + e.nome.dropFirst()) { salva(t, e) } }
                Button("Non lo so") { salva(t) }
                Button("Annulla", role: .cancel) {}
            }
            .navigationTitle(esistente.map { connessi.dispositivo($0.casa)?.nome ?? $0.titolo } ?? "Che cos'è?").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                if let t = proposto { ToolbarItem(placement: .confirmationAction) { Button("Salva") { salva(t, esistente?.tipo == t ? esistente?.energia : nil) } } }
                if esistente != nil { ToolbarItem(placement: .destructiveAction) { Button("Elimina", role: .destructive) { errore = elimina(); if errore == nil { chiudi() } } } }
            }
        }.presentationDetents([.medium, .large])
    }
    private var pulita: String? { let n = nota.trimmingCharacters(in: .whitespacesAndNewlines); return n.isEmpty ? nil : n }
    private func salva(_ t: Impianto.Tipo, _ e: Impianto.Energia? = nil) { errore = scegli(t, e, pulita, connessi.dispositivo(casa)?.abbinamento ?? casa); if errore == nil { chiudi() } }
}

/// L'elenco di Home Assistant e ciò che si sa di dove si sta segnando.
struct Connessi {
    /// Assente se il Mac non l'ha portato.
    let elenco: CasaConnessa?
    let stanzaID: UUID?
    let stanza: String?
    /// «Stanza, piano» del rilievo.
    let nomi: [UUID: String]
    /// Dove sono già stati messi, per identificatore.
    let messi: [String: String]

    /// Dove sta oggi: con i nomi del rilievo se si sa quale stanza è, altrimenti con quelli di Home Assistant.
    func dove(_ d: CasaConnessa.Dispositivo) -> String {
        let mie = (d.stanze ?? []).compactMap { nomi[$0] }
        if !mie.isEmpty { return mie.joined(separator: " o ") }
        return d.area.map { [$0, d.piano].compactMap { $0 }.joined(separator: ", ") + " in Home Assistant" } ?? "Home Assistant non dice in che stanza sta"
    }
    /// La sua stanza, se non è quella in cui si sta segnando.
    func altrove(_ d: CasaConnessa.Dispositivo) -> String? {
        d.altrove(da: stanzaID, note: nomi) ? dove(d) : nil
    }
    func dispositivo(_ a: Abbinamento?) -> CasaConnessa.Dispositivo? { a.flatMap { a in elenco?.dispositivi.first { $0.id == a.id } } }
    static func quando(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "it_IT"))) }
}

/// Un dispositivo raccontato a chi lo cerca con gli occhi: che cos'è, dove sta, che cosa fa e quanto segnava.
struct SchedaDispositivo: View {
    let d: CasaConnessa.Dispositivo
    let connessi: Connessi
    var conNome = true
    /// Quando sono stati letti i valori, se non lo dice già l'elenco.
    var letto: Date?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if conNome { Text(d.nomi).font(.headline).foregroundStyle(Color.primary) }
            Text([d.cosa ?? d.modello, d.marca].compactMap { $0 }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Color.primary)
            if !d.inRete || d.area != nil { riga("mappin", connessi.dove(d)) }
            if let f = d.fa ?? (d.misure.isEmpty ? nil : d.misure) { riga("info.circle", f) }
            if let a = d.adesso { riga("gauge.with.dots.needle.33percent", letto.map { "\(a) (letto il \(Connessi.quando($0)))" } ?? a) }
            if let m = connessi.messi[d.id] { Label("Già segnato in \(m)", systemImage: "checkmark.circle.fill").font(.footnote.bold()).foregroundStyle(.green) }
        }
    }
    private func riga(_ icona: String, _ t: String) -> some View { Label(t, systemImage: icona).font(.footnote).foregroundStyle(Color(.secondaryLabel)) }
}

extension CasaConnessa.Dispositivo {
    /// Il nome, con l'altro con cui lo si può conoscere.
    var nomi: String { nome + (alias.map { " «\($0)»" } ?? "") }
}

/// I dispositivi di Home Assistant, prima quelli della stanza. L'elenco arriva dal Mac: qui non ci sono indirizzi né chiavi.
struct SceltaDispositivo: View {
    let connessi: Connessi
    /// Che cosa si sta segnando, se si sa già.
    var tipo: Impianto.Tipo?
    let scelto: String?
    /// Come si chiama la scelta di non abbinare.
    let senza: String
    let scegli: (CasaConnessa.Dispositivo?) -> Void
    @State private var cerca = ""
    @State private var rete = false
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        List {
            Section { Button(senza, systemImage: "mappin") { scegli(nil); chiudi() } } footer: { if let e = connessi.elenco { Text("Valori letti il \(Connessi.quando(e.creato)). L'elenco lo aggiorna il Mac.") } }
            if let e = connessi.elenco {
                let gruppi = e.gruppi(stanza: connessi.stanzaID, nome: connessi.stanza, tipo: tipo, cerca: cerca, note: connessi.nomi)
                ForEach(gruppi) { g in
                    let inRete = g.dispositivi.allSatisfy(\.inRete)
                    Section {
                        // Sono tanti e non misurano niente: si aprono solo se servono.
                        if inRete, cerca.isEmpty, !rete { Button("Mostra \(g.dispositivi.count) computer e apparecchi", systemImage: "desktopcomputer") { rete = true } }
                        else { ForEach(g.dispositivi) { riga($0) } }
                    } header: { Text(g.nome == CasaConnessa.inStanza ? connessi.stanza ?? g.nome : g.nome) }
                }
                if gruppi.isEmpty { ContentUnavailableView.search(text: cerca) }
            } else { Section {} footer: { Text("Non c'è ancora l'elenco di Home Assistant: lo porta il Mac.") } }
        }
        .searchable(text: $cerca, prompt: "Cerca: temperatura, luce, garage…")
        .navigationTitle("Quale dispositivo?").navigationBarTitleDisplayMode(.inline)
    }
    private func riga(_ d: CasaConnessa.Dispositivo) -> some View {
        Button { scegli(d); chiudi() } label: {
            Label { SchedaDispositivo(d: d, connessi: connessi) } icon: { Image(systemName: d.id == scelto ? "checkmark" : icona(d)) }
        }
    }
    private func icona(_ d: CasaConnessa.Dispositivo) -> String {
        switch d.famiglia { case "TV e audio": d.classi.contains("speaker") ? "hifispeaker" : "tv"; case "Elettrodomestici": "washer"; case "Energia": "bolt"; default: d.tipo == .altro ? "app.connected.to.app.below.fill" : d.tipo.icona }
    }
}

extension ModelloApp {
    /// Dove sono già gli oggetti abbinati, per identificatore di Home Assistant.
    func messi(_ id: UUID, tranne: UUID? = nil) -> [String: String] {
        guard let p = trova(id) else { return [:] }
        return Dictionary((p.impianti ?? []).filter { $0.id != tranne }.compactMap { i in i.casa.map { a in (a.id, p.stanze.first { $0.id == i.stanzaID }?.nome ?? p.edifici.flatMap(\.piani).first { $0.id == i.pianoID }?.nome ?? "casa") } }, uniquingKeysWith: { a, _ in a })
    }
}

/// Dopo un tocco: se lì vicino c'è già qualcosa, prima si chiede se è lo stesso oggetto. Mai sovrascrivere in silenzio.
struct FoglioOggetto: View {
    let ripresa: RipresaEsterna
    let nuovo: Impianto
    @State private var scelto: Impianto?
    @State private var vicini: [Impianto]
    @Environment(\.dismiss) private var chiudi

    init(ripresa: RipresaEsterna, nuovo: Impianto) {
        self.ripresa = ripresa; self.nuovo = nuovo
        let v = ripresa.vicini(a: nuovo)
        _vicini = State(initialValue: v); _scelto = State(initialValue: v.isEmpty ? nuovo : nil)
    }

    var body: some View {
        if let i = scelto {
            SceltaImpianto(esistente: i.id == nuovo.id ? nil : i, dove: ripresa.luogo(i), connessi: ripresa.connessi(i)) { ripresa.salva(i, tipo: $0, energia: $1, nota: $2, casa: $3) } elimina: { ripresa.elimina(i) }
        } else {
            NavigationStack {
                List {
                    Section { Button("È un altro oggetto", systemImage: "plus") { scelto = nuovo } }
                    Section("Oppure correggi quello già segnato") {
                        ForEach(vicini) { v in Button { scelto = v.misurato(da: nuovo) } label: { Label(v.titolo + (v.nota.map { ": \($0)" } ?? ""), systemImage: v.tipo.icona) } }
                    }
                }
                .navigationTitle("Qui c'è già qualcosa").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } } }
            }.presentationDetents([.medium, .large])
        }
    }
}

/// Oggetti segnati su un piano, nella pagina della casa.
struct ElencoImpianti: View {
    let proprietaID: UUID
    let piano: Piano
    let impianti: [Impianto]
    var body: some View {
        Section("Impianti") { ForEach(impianti) { RigaImpianto(proprietaID: proprietaID, piano: piano, impianto: $0) } }
    }
}

/// Ogni riga ha il suo foglio: attaccato alla sezione si ripeterebbe su tutte le righe e si chiuderebbe da solo.
private struct RigaImpianto: View {
    let proprietaID: UUID
    let piano: Piano
    let impianto: Impianto
    @Environment(ModelloApp.self) private var modello
    @State private var aperto = false

    var body: some View {
        let i = impianto
        Button { if !modello.soloLettura(proprietaID) { aperto = true } } label: {
            HStack {
                Image(systemName: i.tipo.icona).foregroundStyle(i.tipo.colore).frame(width: 28)
                VStack(alignment: .leading) {
                    Text(i.titolo + (i.nota.map { ": \($0)" } ?? "")).foregroundStyle(.primary)
                    Text((i.casa == nil ? "" : "\(i.cosa) · ") + luogoImpianto(i, in: piano)).font(.footnote).foregroundStyle(Color(.secondaryLabel))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $aperto) {
            SceltaImpianto(esistente: i, dove: luogoImpianto(i, in: piano), connessi: modello.connessi(proprietaID, stanza: i.stanzaID, tranne: i.id)) { t, e, n, c in
                modello.modificaImpianti(proprietaID) { v in if let k = v.firstIndex(where: { $0.id == i.id }) { v[k] = piano.con(t, energia: e, v[k]); v[k].nota = n; v[k].casa = c } }
            } elimina: { modello.modificaImpianti(proprietaID) { $0.removeAll { $0.id == i.id } } }
        }
    }
}

func luogoImpianto(_ i: Impianto, in piano: Piano) -> String {
    if i.sulTetto == true { return "Sul tetto, sopra \(piano.nome)" }
    let h = piano.altezza(i).formatted(.number.precision(.fractionLength(2)))
    return [piano.stanze.first { $0.id == i.stanzaID }?.nome ?? "Fuori dalle stanze", "a \(h) m da terra", i.altezzaTipica == true ? "altezza abituale" : i.indicato == true ? "indicata a mano" : nil].compactMap { $0 }.joined(separator: ", ")
}
