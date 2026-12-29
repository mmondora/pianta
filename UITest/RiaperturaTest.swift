import XCTest

final class RiaperturaTest: XCTestCase {
    @MainActor func testModificaChiudiRiapri() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        avviaPulita(app)
        let riga = app.staticTexts["Casa dimostrativa"].firstMatch
        XCTAssertTrue(riga.waitForExistence(timeout: 5)); riga.tap()
        XCTAssertTrue(vedi("Soggiorno", app))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '12,0' OR label CONTAINS '12.0'")).firstMatch.exists)
        foto("proprieta")
        archivio(app)
        let campo = app.descendants(matching: .any)["nota-testo"].firstMatch
        for _ in 0..<4 where !campo.isHittable { app.swipeUp() }
        campo.tap(); campo.typeText(" verificata")
        app.buttons["Salva testo"].tap()
        app.terminate(); app.launch()
        entra("Casa dimostrativa", app); archivio(app)
        let trovato = NSPredicate(format: "value CONTAINS 'verificata'")
        let dopo = app.descendants(matching: .any).matching(trovato).firstMatch
        for _ in 0..<4 where !dopo.exists { app.swipeUp() }
        XCTAssertTrue(dopo.waitForExistence(timeout: 5))
        dopo.tap(); app.typeText(" bozza")
        XCTAssertTrue(app.buttons["Salva testo"].exists)
        // Tornando alla casa il testo in corso si salva.
        indietro(app); archivio(app); XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'bozza'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Salva testo"].exists, "il testo visibile va salvato prima di condividere"); indietro(app)
        app.buttons["Condividi"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Copia per il browser"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["PDF"].waitForExistence(timeout: 10)); let cad = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'DXF ·'")).firstMatch
        for _ in 0..<4 where !cad.exists { app.swipeUp() }
        XCTAssertTrue(cad.waitForExistence(timeout: 5))
        foto("condivisione")
    }

    @MainActor func testPianoSotto() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        avviaPulita(app)
        XCTAssertTrue(app.staticTexts["versione"].label.hasPrefix("Versione 0.")); foto("versione")
        entra("Casa dimostrativa", app)
        apri("Aggiungi un piano", app)
        XCTAssertTrue(app.buttons["Aggiungi"].waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Aggiungi"].isEnabled)
        app.buttons["Sotto"].tap()
        let nome = "Cantina \(Int(Date().timeIntervalSince1970) % 100_000)"
        let campo = app.textFields["Nome del piano"]; campo.tap(); campo.typeText(nome)
        foto("piano"); app.buttons["Aggiungi"].tap()
        // Il piano nuovo diventa quello mostrato e si può rinominare.
        func mostrato(_ n: String) -> Bool { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Piano' AND label ENDSWITH %@", n)).firstMatch.waitForExistence(timeout: 5) }
        XCTAssertTrue(mostrato(nome)); foto("piani"); apri("Rinomina \(nome)", app)
        XCTAssertTrue(campo.waitForExistence(timeout: 5)); campo.tap(); campo.typeText(" bis"); app.buttons["Salva"].tap()
        XCTAssertTrue(mostrato("\(nome) bis"))
        // Si elimina solo dopo la conferma; l'ultimo piano non si può eliminare.
        apri("Elimina \(nome) bis", app); XCTAssertTrue(app.alerts.buttons["Annulla"].waitForExistence(timeout: 5)); foto("piano-elimina"); app.alerts.buttons["Annulla"].tap(); XCTAssertTrue(mostrato("\(nome) bis"))
        apri("Elimina \(nome) bis", app); XCTAssertTrue(app.alerts.buttons["Elimina"].waitForExistence(timeout: 5)); app.alerts.buttons["Elimina"].tap(); XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        gruppo("Altro", app).tap(); XCTAssertTrue(voce("Rinomina", app).waitForExistence(timeout: 5)); XCTAssertFalse(voce("Elimina ", app).exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap(); XCTAssertTrue(voce("Rinomina", app).waitForNonExistence(timeout: 5)); archivio(app)
        // Torna solo il piano, dalla versione che lo aveva.
        let versioni = app.staticTexts["Versioni precedenti"].firstMatch
        for _ in 0..<5 where !versioni.isHittable { app.swipeUp() }
        versioni.tap()
        let prima = app.buttons.matching(NSPredicate(format: "label CONTAINS 'stanze: '")).firstMatch
        for _ in 0..<4 where !prima.isHittable { app.swipeUp() }
        prima.tap(); let riporta = app.alerts.buttons["Riporta solo \(nome) bis"]; XCTAssertTrue(riporta.waitForExistence(timeout: 5)); foto("piano-riporta"); riporta.tap()
        XCTAssertTrue(mostrato("\(nome) bis"))
    }

    @MainActor func testSovrapponePiani() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Piano terra' AND NOT label CONTAINS 'Rinomina'")).firstMatch.tap()
        app.buttons["Interrato"].firstMatch.tap()
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Allinea stanze"
        apri(comando, app)
        let stato = app.staticTexts["spostamento"], pianta = app.descendants(matching: .any)["pianta-allinea"].firstMatch
        XCTAssertTrue(stato.waitForExistence(timeout: 5)); sleep(1); foto("piani-prima"); XCTAssertTrue(disegnata(pianta), "pianta vuota all'apertura")
        // 0,3 radianti sono 17 gradi: Raddrizza li toglie, poi il trascinamento si aggancia al piano di sopra.
        app.buttons["Raddrizza"].tap(); XCTAssertTrue(stato.label.contains("ruotata di 17°"), stato.label)
        let l = pianta.frame.width / 9
        let c = pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        c.press(forDuration: 0.1, thenDragTo: c.withOffset(CGVector(dx: -l * 0.95, dy: -l * 0.95)), withVelocity: .slow, thenHoldForDuration: 0.2)
        foto("piani-dopo"); XCTAssertTrue(stato.label.contains("1,41 m"), stato.label)
        app.buttons["Applica"].tap()
        XCTAssertTrue(pagina.waitForExistence(timeout: 5)); apri(comando, app)
        XCTAssertTrue(stato.waitForExistence(timeout: 5)); app.buttons["Raddrizza"].tap()
        XCTAssertFalse(app.buttons["Applica"].isEnabled)
    }

    /// Richiede `node Strumenti/server-wifi.mjs` in funzione sul Mac.
    @MainActor func testMisuraWifi() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Misura il Wi-Fi"
        apri(comando, app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Computer: '")).firstMatch.waitForExistence(timeout: 10), "server non trovato in rete")
        let misura = app.buttons["Misura qui"]; XCTAssertFalse(misura.isEnabled)
        app.descendants(matching: .any)["pianta-wifi"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(misura.isEnabled); misura.tap()
        let esito = app.staticTexts["wifi-esito"]
        XCTAssertTrue(esito.waitForExistence(timeout: 25)); foto("wifi"); print("ESITO WIFI", esito.label)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Soggiorno'")).firstMatch.exists)
        // Resta dopo la riapertura, poi si elimina.
        app.terminate(); app.launch()
        entra("Casa dimostrativa", app)
        apri(comando, app)
        let segni = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Wi-Fi ' AND label CONTAINS 'megabit'"))
        XCTAssertTrue(segni.firstMatch.waitForExistence(timeout: 5)); let n = segni.count
        XCTAssertLessThan(segni.firstMatch.frame.width, 120)
        segni.firstMatch.tap(); app.buttons["Misura di nuovo"].tap(); XCTAssertTrue(misura.isEnabled)
        // Un tocco altrove sposta l'omino e libera il segno.
        app.descendants(matching: .any)["pianta-wifi"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        segni.firstMatch.tap(); app.buttons["Elimina misura"].tap()
        XCTAssertEqual(segni.count, n - 1)
    }

    /// Come sopra. Nel simulatore la camminata è finta: si provano ricezione continua, punti e salvataggio.
    @MainActor func testWifiCamminando() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Misura il Wi-Fi"
        apri(comando, app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Computer: '")).firstMatch.waitForExistence(timeout: 10), "server non trovato in rete")
        app.buttons["Misura camminando"].tap()
        addUIInterruptionMonitor(withDescription: "fotocamera") { a in a.buttons.element(boundBy: a.buttons.count - 1).tap(); return true }
        let punti = app.staticTexts["cammino-punti"]; XCTAssertTrue(punti.waitForExistence(timeout: 10))
        sleep(9); foto("cammino")
        let n = Int(punti.label.filter(\.isNumber)) ?? 0; XCTAssertGreaterThanOrEqual(n, 3, punti.label)
        app.buttons["Termina"].tap()
        let segni = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wi-Fi ' AND label CONTAINS 'megabit'"))
        XCTAssertGreaterThanOrEqual(segni.count, n); let pianta = app.descendants(matching: .any)["pianta-wifi"].firstMatch
        // Tutti i segni devono rispondere, anche gli ultimi aggiunti.
        for i in 0..<segni.count {
            pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
            segni.element(boundBy: i).tap(); XCTAssertTrue(app.staticTexts["Misurato camminando"].waitForExistence(timeout: 2), "segno \(i)")
        }
        foto("camminata")
        app.buttons["Elimina tutta la camminata"].tap()
        let conferma = app.buttons["Elimina"].firstMatch; XCTAssertTrue(conferma.waitForExistence(timeout: 3)); foto("elimina"); conferma.tap()
        let vuota = segni.firstMatch.waitForNonExistence(timeout: 3); foto("eliminata"); XCTAssertTrue(vuota)
    }

    @MainActor func testAccessPointEConfronto() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Misura il Wi-Fi"
        apri(comando, app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Computer: '")).firstMatch.waitForExistence(timeout: 10), "server non trovato in rete")
        app.descendants(matching: .any)["pianta-wifi"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        app.buttons["Qui c'è un access point"].tap()
        let segno = app.buttons["Access point: Access point 1"]; XCTAssertTrue(segno.waitForExistence(timeout: 3)); XCTAssertLessThan(segno.frame.width, 60)
        for _ in 0..<2 {
            app.buttons["Misura camminando"].tap(); XCTAssertTrue(app.staticTexts["cammino-punti"].waitForExistence(timeout: 10))
            sleep(8); app.buttons["Termina"].tap()
        }
        foto("stanze")
        app.buttons["Wi-Fi per stanza"].tap()
        let riga = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Soggiorno' AND label CONTAINS 'Tipico' AND label CONTAINS 'prima tipico'")).firstMatch
        XCTAssertTrue(riga.waitForExistence(timeout: 5)); foto("stanze-confronto")
        app.buttons["Chiudi"].tap()
        // Resta dopo la riapertura.
        app.terminate(); app.launch()
        entra("Casa dimostrativa", app)
        apri(comando, app); XCTAssertTrue(segno.waitForExistence(timeout: 5))
    }

    /// Tocca la pianta in un punto e mira i due angoli del muro proposto.
    @MainActor private func orienta(_ app: XCUIApplication, _ x: Double = 0.2, _ y: Double = 0.45) {
        let guida = app.descendants(matching: .any)["pianta-guida"].firstMatch; XCTAssertTrue(guida.waitForExistence(timeout: 10))
        guida.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
        for n in ["Segna angolo sinistro", "Segna angolo destro"] { let b = app.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 3)); XCTAssertTrue(b.wait(for: \.isEnabled, toEqual: true, timeout: 3)); b.tap() }
    }
    /// Apre una casa dall'elenco. Con il Mac carico il primo tocco dopo l'avvio può perdersi.
    @MainActor private func entra(_ casa: String, _ app: XCUIApplication) {
        let riga = app.staticTexts[casa].firstMatch, versione = app.staticTexts["versione"]
        XCTAssertTrue(riga.waitForExistence(timeout: 10)); riga.tap()
        if !versione.waitForNonExistence(timeout: 3) { riga.tap(); XCTAssertTrue(versione.waitForNonExistence(timeout: 5)) }
    }
    /// Dove sta ogni comando della pagina della casa.
    private static let gruppi = ["gruppo-correggi": ["Allinea stanze", "Dividi una stanza", "Nomi delle stanze", "Misure con il metro", "Muri perimetrali e portanti", "Porte e finestre", "Metti il nord in alto", "Nord in alto"],
        "gruppo-aggiungi": ["Terrazzo o veranda aperta", "Scale", "Prese, luci e riscaldamento", "Misura il Wi-Fi", "Bandierine GPS"], "gruppo-casa": ["Vista 3D", "Allinea piani", "Mappa"], "Altro": ["Rinomina", "Aggiungi un piano", "Elimina", "Importa"]]
    @MainActor private func gruppo(_ g: String, _ app: XCUIApplication) -> XCUIElement { g == "Altro" ? app.navigationBars.buttons["Altro"].firstMatch : app.buttons[g].firstMatch }
    @MainActor private func voce(_ nome: String, _ app: XCUIApplication) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT identifier BEGINSWITH 'gruppo-'", nome)).firstMatch }
    @MainActor private func apri(_ nome: String, _ app: XCUIApplication) {
        guard let g = Self.gruppi.first(where: { $0.value.contains { nome.hasPrefix($0) } })?.key else {
            let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR identifier == %@", nome, nome)).firstMatch
            for _ in 0..<5 where !b.isHittable { app.swipeUp() }
            b.tap(); return
        }
        let m = gruppo(g, app); if !m.waitForExistence(timeout: 5) || !m.isHittable { app.swipeDown(); app.swipeDown() }; XCTAssertTrue(m.waitForExistence(timeout: 5))
        m.tap(); let v = voce(nome, app); XCTAssertTrue(v.waitForExistence(timeout: 5), nome); usleep(400_000); v.tap()
    }
    /// Le stanze stanno in fondo alla pagina.
    @MainActor private func vedi(_ nome: String, _ app: XCUIApplication) -> Bool {
        let s = app.staticTexts[nome].firstMatch; if s.waitForExistence(timeout: 5), s.isHittable { return true }
        for _ in 0..<5 where !(s.exists && s.isHittable) { app.swipeUp() }
        return s.exists
    }
    @MainActor private func archivio(_ app: XCUIApplication) {
        let b = app.buttons["gruppo-archivio"].firstMatch; if !b.waitForExistence(timeout: 5) || !b.isHittable { app.swipeDown(); app.swipeDown() }; XCTAssertTrue(b.waitForExistence(timeout: 5))
        b.tap(); XCTAssertTrue(app.navigationBars["Note, impianti e versioni"].waitForExistence(timeout: 5))
    }
    @MainActor private func indietro(_ app: XCUIApplication) { app.navigationBars.buttons.firstMatch.tap(); XCTAssertTrue(app.buttons["gruppo-archivio"].firstMatch.waitForExistence(timeout: 5)) }

    /// La pagina della casa sta in una schermata e ogni comando si trova nel suo gruppo.
    @MainActor func testMenuInOrdine() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch(); entra("Prova due piani", app)
        for g in ["gruppo-correggi", "gruppo-aggiungi", "gruppo-casa", "gruppo-archivio"] { XCTAssertTrue(app.buttons[g].firstMatch.waitForExistence(timeout: 5) && app.buttons[g].firstMatch.isHittable, g) }
        XCTAssertTrue(app.buttons["manca"].firstMatch.isHittable); sleep(1); foto("menu-pagina")
        for (g, voci) in Self.gruppi.sorted(by: { $0.key < $1.key }) {
            for v in voci where v != "Nord in alto" { XCTAssertFalse(voce(v, app).exists, "\(v) è nella pagina") }
            gruppo(g, app).tap(); for v in voci where v != "Nord in alto" { XCTAssertTrue(voce(v, app).waitForExistence(timeout: 5), "\(v) in \(g)") }
            usleep(400_000); foto("menu-" + g); app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap(); XCTAssertTrue(voce(voci[0], app).waitForNonExistence(timeout: 5))
        }
        archivio(app); foto("menu-archivio"); indietro(app)
    }

    @MainActor func testEsternoEMappa() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        apri("Terrazzo o veranda aperta", app)
        // La prima volta si vedono i passi, poi non più.
        let capito = app.buttons["Ho capito"]; XCTAssertTrue(capito.waitForExistence(timeout: 5)); foto("esterno-guida"); capito.tap()
        orienta(app)
        let angolo = app.buttons["Segna angolo"]
        func conta(_ n: Int) -> Bool { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Angoli: \(n)'")).firstMatch.waitForExistence(timeout: 3) }
        func segna(_ n: Int) { XCTAssertTrue(angolo.wait(for: \.isEnabled, toEqual: true, timeout: 3)); angolo.tap(); XCTAssertTrue(conta(n)); usleep(300_000) }
        XCTAssertTrue(angolo.waitForExistence(timeout: 5)); foto("esterno-primo")
        segna(1); segna(2); foto("esterno-angoli")
        // Uscendo, o se l'app si chiude, gli angoli restano: si riprende da lì.
        app.terminate(); app.launchArguments = []; app.launch()
        entra("Casa dimostrativa", app); apri("Terrazzo o veranda aperta", app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Ho ritrovato'")).firstMatch.waitForExistence(timeout: 5)); foto("esterno-ripreso")
        orienta(app, 0.12)
        XCTAssertTrue(conta(2)); segna(3); segna(4); foto("esterno-finito")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '12,00' OR label CONTAINS '12.00'")).firstMatch.exists)
        app.buttons["Ho finito, salva"].tap(); app.alerts.buttons["Salva"].tap()
        // Salvato: si torna alla pianta.
        XCTAssertTrue(angolo.waitForNonExistence(timeout: 5))
        apri("Bandierine GPS", app)
        XCTAssertTrue(capito.waitForExistence(timeout: 5)); capito.tap(); orienta(app, 0.12)
        let metti = app.buttons["Metti bandierina qui"]; XCTAssertTrue(metti.waitForExistence(timeout: 5)); foto("esterno-bandierine")
        for n in 1...4 {
            metti.tap()
            if n == 1 { XCTAssertTrue(app.buttons["Annulla bandierina"].waitForExistence(timeout: 2)) }
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Bandierina \(n) salvata'")).firstMatch.waitForExistence(timeout: 8))
        }
        app.buttons["Termina"].tap()
        XCTAssertTrue(vedi("Terrazzo", app)); foto("esterno-pianta")
        apri("Mappa", app)
        // Spente finché l'utente non le accende.
        let schema = app.descendants(matching: .any)["schema-nord"].firstMatch, apple = app.descendants(matching: .any)["mappa-apple"].firstMatch
        XCTAssertTrue(schema.waitForExistence(timeout: 5)); XCTAssertFalse(apple.exists)
        XCTAssertTrue(app.staticTexts["mappa-esito"].label.hasPrefix("Casa posizionata")); foto("esterno-schema")
        let spente = app.buttons["Mappe di Apple spente"]; XCTAssertTrue(spente.waitForExistence(timeout: 3)); spente.tap()
        let scelta = app.switches["Mappe di Apple"]; XCTAssertTrue(scelta.waitForExistence(timeout: 3)); XCTAssertEqual(scelta.value as? String, "0"); foto("esterno-impostazioni")
        scelta.switches.firstMatch.tap(); XCTAssertEqual(scelta.value as? String, "1"); app.buttons["Fine"].firstMatch.tap()
        XCTAssertTrue(apple.waitForExistence(timeout: 5)); XCTAssertFalse(schema.exists); sleep(3); foto("esterno-mappa")
    }

    /// La posizione della casa esce solo se la si chiede, ogni volta.
    @MainActor func testFilePerLaMappa() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-mappa"]; app.launch()
        entra("Prova sulla mappa", app)
        let posizione = app.switches["condividi-posizione"].firstMatch
        func apriCondividi() {
            app.buttons["Condividi"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Copia per il browser"].waitForExistence(timeout: 10))
            for _ in 0..<6 where !(posizione.exists && posizione.isHittable) { app.swipeUp() }
            XCTAssertEqual(posizione.value as? String, "0"); XCTAssertFalse(app.staticTexts["KML"].exists)
        }
        apriCondividi(); posizione.switches.firstMatch.tap(); XCTAssertTrue(app.staticTexts["KML"].waitForExistence(timeout: 5) && app.staticTexts["KMZ"].exists)
        // La terza riga può nascere sotto il bordo dello schermo.
        for _ in 0..<3 where !app.staticTexts["GeoJSON"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["GeoJSON"].exists); foto("mappa-file")
        posizione.switches.firstMatch.tap(); XCTAssertTrue(app.staticTexts["KML"].waitForNonExistence(timeout: 5) && !app.staticTexts["KMZ"].exists)
        // Lasciato acceso, alla riapertura è di nuovo spento.
        posizione.switches.firstMatch.tap(); XCTAssertTrue(app.staticTexts["KML"].waitForExistence(timeout: 5))
        // Prima scende l'elenco, poi si chiude il foglio.
        let foglio = app.staticTexts["PDF"]
        for _ in 0..<5 where foglio.exists || posizione.exists {
            let f = app.windows.firstMatch; f.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 0.05, thenDragTo: f.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            usleep(700_000)
        }
        XCTAssertTrue(app.staticTexts["Copia per il browser"].waitForNonExistence(timeout: 5)); apriCondividi()
    }

    @MainActor func testImpianti() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Prese, luci e riscaldamento"
        apri(comando, app)
        let camera = app.buttons["Misura con la fotocamera"]; XCTAssertTrue(camera.waitForExistence(timeout: 5)); camera.tap()
        let guida = app.descendants(matching: .any)["pianta-guida"].firstMatch; XCTAssertTrue(guida.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Continua senza pianta"].exists)
        guida.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45)).tap()
        for n in ["Segna angolo sinistro", "Segna angolo destro"] { let b = app.buttons[n]; XCTAssertTrue(b.waitForExistence(timeout: 3)); XCTAssertTrue(b.wait(for: \.isEnabled, toEqual: true, timeout: 3)); b.tap() }
        XCTAssertTrue(app.staticTexts["Tocca un oggetto nell'immagine"].waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Bandierina"].exists)
        // Il tocco va sull'immagine della fotocamera, non sulla pianta.
        let immagine = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        for (n, t) in ["Interruttore", "Presa", "Punto luce"].enumerated() {
            immagine.tap()
            // Il terzo è accanto al secondo: si chiede se è lo stesso, e la presa non si perde.
            if n == 2 { let altro = app.buttons["È un altro oggetto"]; XCTAssertTrue(altro.waitForExistence(timeout: 3)); XCTAssertTrue(app.buttons["Presa"].exists); foto("impianti-vicino"); altro.tap() }
            let dove = app.staticTexts["impianto-dove"]; XCTAssertTrue(dove.waitForExistence(timeout: 3))
            XCTAssertTrue(dove.label.hasPrefix("Soggiorno, a 1") && dove.label.contains("10 m da terra"), dove.label)
            if n == 0 { foto("impianti-scelta") }
            app.buttons[t].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", t + ": Soggiorno")).firstMatch.waitForExistence(timeout: 3))
        }
        foto("impianti-segnati"); app.buttons["Termina"].tap(); app.buttons["Fine"].firstMatch.tap()
        app.swipeDown(); app.swipeDown(); foto("impianti-pianta"); archivio(app)
        let riga = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Presa' AND label CONTAINS 'da terra'")).firstMatch
        for _ in 0..<5 where !riga.isHittable { app.swipeUp() }
        riga.tap(); XCTAssertTrue(app.navigationBars["Presa"].waitForExistence(timeout: 3)); app.buttons["Termostato"].tap()
        let corretta = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Termostato' AND label CONTAINS 'da terra'")).firstMatch
        XCTAssertTrue(corretta.waitForExistence(timeout: 3)); XCTAssertFalse(riga.exists); foto("impianti-elenco")
        corretta.tap(); let elimina = app.buttons["Elimina"].firstMatch; XCTAssertTrue(elimina.waitForExistence(timeout: 3)); elimina.tap()
        XCTAssertTrue(corretta.waitForNonExistence(timeout: 3))
    }

    /// Senza fotocamera basta toccare la pianta; con la fotocamera, il pavimento non visto non ferma nulla.
    @MainActor func testInterruttoreSullaPianta() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-pulita", "-prova-senza-pavimento"]; app.launch()
        entra("Casa dimostrativa", app); apri("Prese, luci e riscaldamento", app)
        let pianta = app.descendants(matching: .any)["pianta-impianti"].firstMatch, istruzione = app.staticTexts["segna-istruzione"], esito = app.staticTexts["segna-esito"]
        func tocca(_ x: Double, _ y: Double) { pianta.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        XCTAssertTrue(pianta.waitForExistence(timeout: 5)); XCTAssertTrue(istruzione.label.contains("quale stanza")); foto("segna-stanza"); tocca(0.25, 0.5)
        XCTAssertTrue(app.navigationBars["Soggiorno"].waitForExistence(timeout: 3)); foto("segna-punto"); tocca(0.95, 0.5)
        let tipo = app.buttons["Interruttore"]; XCTAssertTrue(tipo.waitForExistence(timeout: 3)); foto("segna-scelta"); tipo.tap()
        XCTAssertTrue(esito.waitForExistence(timeout: 3)); XCTAssertEqual(esito.label, "Interruttore: Soggiorno, a 1,10 m da terra, altezza abituale"); foto("segna-esito")
        // Una presa sotto l'interruttore sta nello stesso punto della pianta: si aggiunge, non lo sostituisce.
        usleep(600_000); tocca(0.95, 0.5); let altro = app.buttons["Aggiungi un altro oggetto qui"]; XCTAssertTrue(altro.waitForExistence(timeout: 3)); foto("segna-vicini"); altro.tap()
        let presa = app.buttons["Presa"]; XCTAssertTrue(presa.waitForExistence(timeout: 3)); presa.tap()
        XCTAssertTrue(esito.wait(for: \.label, toEqual: "Presa: Soggiorno, a 0,30 m da terra, altezza abituale", timeout: 3))
        // Si ritocca per spostarlo: resta uno solo.
        usleep(600_000); tocca(0.95, 0.5); XCTAssertTrue(altro.waitForExistence(timeout: 3)); app.buttons["Interruttore"].tap(); let sposta = app.buttons["Spostalo: poi tocca il punto giusto"]; XCTAssertTrue(sposta.waitForExistence(timeout: 3)); sposta.tap()
        XCTAssertTrue(istruzione.wait(for: \.label, toEqual: "Tocca il punto giusto per Interruttore", timeout: 3)); usleep(600_000); tocca(0.05, 0.5)
        XCTAssertTrue(istruzione.wait(for: \.label, toEqual: "Tocca il punto in cui si trova", timeout: 3)); foto("segna-spostato")
        app.buttons["Misura con la fotocamera"].tap(); orienta(app)
        let nota = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Non vedo ancora il pavimento'")).firstMatch; XCTAssertTrue(nota.waitForExistence(timeout: 5)); foto("senza-pavimento")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        let termostato = app.buttons["Termostato"]; XCTAssertTrue(termostato.waitForExistence(timeout: 3)); termostato.tap()
        // Appena il pavimento si vede l'altezza abituale, 1,50, lascia il posto a quella misurata.
        XCTAssertTrue(app.staticTexts["Ora vedo il pavimento: l'altezza è misurata."].waitForExistence(timeout: 5)); XCTAssertFalse(nota.exists)
        app.buttons["Termina"].tap(); app.buttons["Fine"].firstMatch.tap(); archivio(app)
        let riga = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Termostato'")).firstMatch
        for _ in 0..<5 where !riga.isHittable { app.swipeUp() }
        XCTAssertTrue(riga.label.contains("a 1,10 m da terra") && !riga.label.contains("abituale"), riga.label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Interruttore' AND label CONTAINS 'da terra'")).count, 1); foto("segna-elenco")
    }

    @MainActor func testScale() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app)
        apri("Scale", app)
        // Partenza dall'interrato: la sua stanza è provvisoria, ma basta per orientarsi.
        let scende = app.buttons["Scende a Interrato"]; XCTAssertTrue(scende.waitForExistence(timeout: 5)); foto("scale-vuote"); scende.tap()
        let inquadra = app.buttons["Inquadra il gradino"].firstMatch; XCTAssertTrue(inquadra.waitForExistence(timeout: 5)); inquadra.tap()
        func capo(_ salva: String, _ nome: String) {
            orienta(app, 0.3)
            let b = app.buttons["Segna estremo"]; XCTAssertTrue(b.waitForExistence(timeout: 5))
            for _ in 1...2 { XCTAssertTrue(b.wait(for: \.isEnabled, toEqual: true, timeout: 3)); b.tap(); usleep(300_000) }
            let gira = app.buttons["La scala gira qui"]; XCTAssertTrue(gira.waitForExistence(timeout: 3)); gira.tap(); foto(nome)
            app.buttons[salva].tap()
        }
        capo("Salva arrivo", "scale-arrivo")
        let partenza = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Partenza, Interrato'")).firstMatch
        XCTAssertTrue(partenza.waitForExistence(timeout: 5)); partenza.tap()
        // La partenza sulla pianta, toccando la rampa vista dalla scansione e due punti in cui gira.
        let indica = app.buttons["Indica sulla pianta"].firstMatch; XCTAssertTrue(indica.waitForExistence(timeout: 5)); indica.tap()
        let pianta = app.descendants(matching: .any)["pianta-scala"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1); foto("scale-rampa")
        func tocca(_ x: Double, _ y: Double) { pianta.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        // Prima a mano: gradino, verso, poi si torna indietro.
        tocca(0.12, 0.70); XCTAssertEqual(pianta.value as? String, "Punti segnati: 1"); app.buttons["Togli l'ultimo tocco"].tap(); XCTAssertEqual(pianta.value as? String, "Punti segnati: 0")
        tocca(0.55, 0.32); XCTAssertEqual(pianta.value as? String, "Bordo segnato, giri: 0")
        tocca(0.85, 0.35); tocca(0.80, 0.55); XCTAssertEqual(pianta.value as? String, "Bordo segnato, giri: 2"); foto("scale-partenza")
        app.navigationBars.buttons["Salva"].tap(); XCTAssertTrue(pianta.waitForNonExistence(timeout: 5))
        let gradini = app.textFields["scala-gradini"], alzata = app.textFields["scala-alzata"]
        XCTAssertTrue(gradini.waitForExistence(timeout: 5)); sleep(1); gradini.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)); gradini.typeText("17"); alzata.tap(); alzata.typeText("17,5")
        // Uscendo senza toccare Salva le misure restano.
        app.buttons["Fine"].tap(); apri("Scale", app); XCTAssertTrue(gradini.waitForExistence(timeout: 5)); XCTAssertEqual(gradini.value as? String, "17"); foto("scale-misure")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '2,97 m' OR label CONTAINS '2,98 m' OR value CONTAINS '2,97 m' OR value CONTAINS '2,98 m'")).firstMatch.waitForExistence(timeout: 3))
        let usa = app.buttons["Usa il dislivello della scala"]
        for _ in 0..<3 where !usa.isHittable { app.swipeUp() }
        usa.tap(); app.buttons["Cambia altezza"].firstMatch.tap(); XCTAssertTrue(usa.waitForNonExistence(timeout: 3))
        // Una misura che non torna compare in Cosa manca, e da lì si applica.
        for _ in 0..<3 where !gradini.isHittable { app.swipeDown() }
        // Il dito va alla fine del numero, altrimenti il cursore resta davanti.
        gradini.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        gradini.typeText(XCUIKeyboardKey.delete.rawValue + "8"); XCTAssertEqual(gradini.value as? String, "18"); app.buttons["Fine"].tap()
        let manca = app.buttons["manca"].firstMatch
        for _ in 0..<8 where !manca.isHittable { app.swipeUp(velocity: .slow) }
        manca.tap(); let riga = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Altezza dei piani' AND label CONTAINS '3,15 m'")).firstMatch
        for _ in 0..<3 where !riga.exists || !riga.isHittable { app.swipeUp() }
        foto("scale-altezza"); riga.tap(); app.alerts.buttons["Cambia altezza"].tap(); XCTAssertTrue(riga.waitForNonExistence(timeout: 5))
        app.buttons["Chiudi"].tap(); app.swipeDown(); app.swipeDown(); foto("scale-pianta")
    }

    @MainActor func testDividi() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-divisa"]; app.launch()
        entra("Prova stanza da dividere", app)
        foto("dividi-pagina"); apri("Dividi una stanza", app)
        let riga = app.buttons["dividi-Living"].firstMatch; XCTAssertTrue(riga.waitForExistence(timeout: 5)); XCTAssertTrue(riga.label.contains("3 ambienti")); sleep(1); foto("dividi-scegli")
        riga.tap()
        let pianta = app.descendants(matching: .any)["pianta-dividi"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1)
        XCTAssertEqual(pianta.value as? String, "Ambienti: 3"); foto("dividi-proposta")
        // Un taglio a mano nella stanza grande, poi si torna indietro.
        app.buttons["Traccia un taglio"].tap()
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.42)).tap(); pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.43)).tap()
        let quattro = expectation(for: NSPredicate(format: "value == 'Ambienti: 4'"), evaluatedWith: pianta); wait(for: [quattro], timeout: 5); foto("dividi-taglio")
        app.buttons["Torna indietro"].tap()
        let tre = expectation(for: NSPredicate(format: "value == 'Ambienti: 3'"), evaluatedWith: pianta); wait(for: [tre], timeout: 5)
        let nome = app.textFields["ambiente-3"]
        for _ in 0..<3 where !nome.isHittable { app.swipeUp() }
        nome.tap(); nome.typeText(" bagno"); foto("dividi-nomi")
        app.buttons["Dividi"].tap()
        XCTAssertTrue(app.buttons["Chiudi"].waitForExistence(timeout: 5)); app.buttons["Chiudi"].tap()
        for _ in 0..<5 where !app.staticTexts["Living 3 bagno"].isHittable { app.swipeUp() }
        XCTAssertTrue(vedi("Living 3 bagno", app)); foto("dividi-dopo")
    }

    @MainActor func testSpessoreMuro() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-muro"]; app.launch()
        entra("Prova muro centrale", app)
        if app.buttons["Piano, Primo piano"].exists { app.buttons["Piano, Primo piano"].tap(); app.buttons["Piano terra"].tap() }
        let spessore = app.buttons["spessore"].firstMatch, muri = app.descendants(matching: .any)["pianta-muri"].firstMatch
        // La sala sta sotto il muro: si spiega che cosa fare.
        apri("Muri perimetrali e portanti", app); XCTAssertTrue(muri.waitForExistence(timeout: 5))
        for _ in 0..<4 where !spessore.isHittable { app.swipeUp(velocity: .slow) }
        spessore.tap(); XCTAssertTrue(app.descendants(matching: .any)["spessore-traversa"].firstMatch.waitForExistence(timeout: 5)); foto("spessore-traversa")
        app.buttons["Annulla"].firstMatch.tap(); app.buttons["Salva"].tap(); XCTAssertTrue(muri.waitForNonExistence(timeout: 5))
        foto("spessore-pagina"); apri("Dividi una stanza", app); let riga = app.buttons["dividi-Sala"].firstMatch; XCTAssertTrue(riga.waitForExistence(timeout: 5)); XCTAssertTrue(riga.label.contains("già in Ufficio")); riga.tap()
        let pianta = app.descendants(matching: .any)["pianta-dividi"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1)
        XCTAssertEqual(pianta.value as? String, "Ambienti: 1, da togliere: 1"); foto("spessore-togli")
        app.buttons["Togli"].tap(); XCTAssertTrue(app.buttons["Chiudi"].waitForExistence(timeout: 5)); app.buttons["Chiudi"].tap()
        apri("Muri perimetrali e portanti", app); XCTAssertTrue(muri.waitForExistence(timeout: 5))
        for _ in 0..<4 where !spessore.isHittable { app.swipeUp(velocity: .slow) }
        spessore.tap()
        let cm = app.textFields["spessore-cm"]; XCTAssertTrue(cm.waitForExistence(timeout: 5)); foto("spessore-vuoto")
        let salva = app.buttons["spessore-salva"].firstMatch, noto = app.staticTexts.matching(identifier: "spessore-noto")
        XCTAssertFalse(salva.isEnabled); cm.tap(); cm.typeText("250"); XCTAssertFalse(salva.isEnabled); app.buttons["Fatto"].tap()
        // Una stima si annota e non sposta nulla.
        app.buttons["Stimato"].tap(); let minimo = app.textFields["spessore-minimo"]; XCTAssertTrue(minimo.waitForExistence(timeout: 5)); minimo.tap(); minimo.typeText("55"); app.buttons["Fatto"].tap()
        XCTAssertFalse(app.buttons["spessore-lato-0"].exists); foto("spessore-stima"); salva.tap()
        XCTAssertTrue(noto.matching(NSPredicate(format: "label CONTAINS 'stimato almeno 55 cm'")).firstMatch.waitForExistence(timeout: 5)); foto("spessore-stimato")
        spessore.tap(); XCTAssertTrue(app.buttons["Misurato"].waitForExistence(timeout: 5)); app.buttons["Misurato"].tap()
        cm.tap(); cm.typeText("40"); app.buttons["Fatto"].tap(); sleep(1); foto("spessore-anteprima")
        let scarto = app.staticTexts["spessore-scarto"]
        for _ in 0..<3 where !scarto.exists { app.swipeUp() }
        XCTAssertTrue(scarto.label.contains("dopo 0 cm")); foto("spessore-scarto")
        salva.tap(); XCTAssertTrue(muri.waitForExistence(timeout: 5)); sleep(1)
        XCTAssertTrue(noto.matching(NSPredicate(format: "label CONTAINS 'misurato 40 cm'")).firstMatch.waitForExistence(timeout: 5)); foto("spessore-dopo")
    }

    @MainActor func testCosaManca() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-manca"]; app.launch()
        entra("Prova cosa manca", app)
        let b = app.buttons["manca"].firstMatch
        for _ in 0..<8 where !b.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(b.label.contains("2 cose da controllare")); foto("manca-pagina"); b.tap()
        let pianta = app.descendants(matching: .any)["pianta-manca"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1)
        XCTAssertEqual(pianta.value as? String, "Cose da controllare: 2"); foto("manca-elenco")
        let riga = app.buttons["manca-1"].firstMatch; XCTAssertTrue(riga.label.contains("Camera")); riga.tap()
        XCTAssertTrue(app.alerts.buttons["Una vetrata"].waitForExistence(timeout: 5)); foto("manca-scelta"); app.alerts.buttons["Una vetrata"].tap()
        let una = expectation(for: NSPredicate(format: "value == 'Cose da controllare: 1'"), evaluatedWith: pianta); wait(for: [una], timeout: 5); foto("manca-dopo")
        app.buttons["Chiudi"].tap(); XCTAssertTrue(b.waitForExistence(timeout: 5)); XCTAssertTrue(b.label.contains("1 cosa da controllare"))
        // Una stanza si elimina scorrendo la sua riga, dopo una conferma.
        let camera = app.staticTexts["Camera"].firstMatch
        for _ in 0..<5 where !camera.isHittable { app.swipeUp() }
        camera.swipeLeft(); app.buttons["Elimina"].firstMatch.tap(); XCTAssertTrue(app.alerts["Eliminare Camera?"].waitForExistence(timeout: 5)); foto("manca-elimina")
        app.alerts.buttons["Elimina"].tap(); XCTAssertTrue(camera.waitForNonExistence(timeout: 5)); foto("manca-eliminata")
    }

    /// Un muro completato e troppo alto si porta all'altezza di quelli accanto.
    @MainActor func testMuroTroppoAlto() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-alto"]; app.launch(); entra("Prova muro alto", app)
        let b = app.buttons["manca"].firstMatch; for _ in 0..<8 where !b.isHittable { app.swipeUp(velocity: .slow) }; b.tap()
        let riga = app.buttons.matching(NSPredicate(format: "label CONTAINS 'troppo alto'")).firstMatch; XCTAssertTrue(riga.waitForExistence(timeout: 5)); XCTAssertTrue(riga.label.contains("1,40 m"), riga.label); foto("alto-elenco"); riga.tap()
        let si = app.alerts.buttons["Correggi"]; XCTAssertTrue(si.waitForExistence(timeout: 5)); foto("alto-chiede"); si.tap()
        XCTAssertTrue(riga.waitForNonExistence(timeout: 5)); XCTAssertFalse(app.alerts.firstMatch.exists); foto("alto-fatto")
    }

    @MainActor func testNord() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app)
        apri("Metti il nord in alto", app)
        let pianta = app.descendants(matching: .any)["pianta-nord"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1)
        XCTAssertEqual(pianta.value as? String, "Nord sconosciuto")
        let l = pianta.frame.width, h = pianta.frame.height, k = min((l - 24) / 7, (h - 24) / 3)
        // Il muro in alto del soggiorno, toccato da dentro. La bussola finta dice sempre 30°.
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.5 - 2.5 * k / l, dy: 0.5 - 1.3 * k / h)).tap(); foto("nord-muro")
        app.buttons["Leggi la bussola"].tap()
        let girata = expectation(for: NSPredicate(format: "value == 'Girata di 30°'"), evaluatedWith: pianta); wait(for: [girata], timeout: 5); foto("nord-letto")
        // Sulla pianta girata il tocco deve trovare ancora il muro giusto: quello a destra, che con 30° darebbe -60°.
        let c = cos(Double.pi / 6), s = sin(Double.pi / 6), kg = min((l - 24) / (7 * c + 3 * s), (h - 24) / (7 * s + 3 * c))
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + 3.3 * c * kg / l, dy: 0.5 + 3.3 * s * kg / h)).tap(); foto("nord-secondo")
        app.buttons["Leggi la bussola"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'non concordano'")).firstMatch.waitForExistence(timeout: 5)); foto("nord-discordi")
        XCTAssertEqual(pianta.value as? String, "Girata di -15°")
        for _ in 0..<3 where !app.buttons["Elimina lettura"].firstMatch.isHittable { app.swipeUp() }
        app.buttons["Elimina lettura"].firstMatch.tap()
        let resta = expectation(for: NSPredicate(format: "value == 'Girata di -60°'"), evaluatedWith: pianta); wait(for: [resta], timeout: 5)
        apri("Gira a destra di 1 grado", app); apri("Usa questo nord", app)
        let amano = expectation(for: NSPredicate(format: "value == 'Girata di -59°'"), evaluatedWith: pianta); wait(for: [amano], timeout: 5); foto("nord-a-mano")
        // Il nord messo a mano non si perde per una lettura di controllo, e Fine salva un giro in sospeso.
        let c2 = cos(-59 * Double.pi / 180), s2 = sin(59 * Double.pi / 180), k2 = min((l - 24) / (7 * c2 + 3 * s2), (h - 24) / (7 * s2 + 3 * c2))
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + 3.3 * c2 * k2 / l, dy: 0.5 - 3.3 * s2 * k2 / h)).tap()
        for _ in 0..<4 where !app.buttons["Leggi la bussola"].isHittable { app.swipeDown() }
        app.buttons["Leggi la bussola"].tap()
        XCTAssertTrue(app.buttons["Leggi la bussola e sostituisci"].waitForExistence(timeout: 5)); foto("nord-sostituire")
        if app.buttons["Annulla"].exists { app.buttons["Annulla"].tap() } else { pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.02)).tap() }
        XCTAssertEqual(pianta.value as? String, "Girata di -59°")
        apri("Gira a destra di 1 grado", app); app.buttons["Fine"].tap()
        let girata2 = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pianta di' AND label ENDSWITH 'nord in alto'")).firstMatch
        XCTAssertTrue(girata2.waitForExistence(timeout: 5)); foto("nord-pagina")
        // Le altre piante girano allo stesso modo e i tocchi restano giusti.
        apri("Muri perimetrali e portanti", app); XCTAssertTrue(app.descendants(matching: .any)["pianta-muri"].firstMatch.waitForExistence(timeout: 5)); sleep(1); foto("nord-muri")
    }

    /// Stufa con la sua energia, riscaldamento a pavimento, e una correzione dall'elenco (R55).
    @MainActor func testFontiDiCalore() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-pulita"]; app.launch()
        entra("Casa dimostrativa", app); apri("Prese, luci e riscaldamento", app)
        let pianta = app.descendants(matching: .any)["pianta-impianti"].firstMatch, esito = app.staticTexts["segna-esito"]
        func tocca(_ x: Double, _ y: Double) { usleep(600_000); pianta.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        func scegli(_ n: String) {
            let b = app.buttons[n].firstMatch; XCTAssertTrue(app.buttons["Interruttore"].firstMatch.waitForExistence(timeout: 5))
            for _ in 0..<6 where !(b.exists && b.isHittable) { app.swipeUp() }
            foto("calore-scelta"); b.tap()
        }
        XCTAssertTrue(pianta.waitForExistence(timeout: 5)); tocca(0.25, 0.5); XCTAssertTrue(app.navigationBars["Soggiorno"].waitForExistence(timeout: 3))
        tocca(0.95, 0.5); scegli("Stufa"); let pellet = app.alerts.buttons["A pellet"]; XCTAssertTrue(pellet.waitForExistence(timeout: 3)); foto("calore-energia"); pellet.tap()
        XCTAssertTrue(esito.waitForExistence(timeout: 3)); XCTAssertEqual(esito.label, "Stufa a pellet: Soggiorno, a 0,50 m da terra, altezza abituale")
        tocca(0.4, 0.5); scegli("Riscaldamento a pavimento")
        XCTAssertTrue(esito.wait(for: \.label, toEqual: "Riscaldamento a pavimento: Soggiorno, a 0,00 m da terra, altezza abituale", timeout: 3)); foto("calore-pianta")
        // Dall'elenco si corregge: non saperlo toglie l'energia.
        app.buttons["Fine"].firstMatch.tap(); archivio(app)
        let riga = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stufa a pellet'")).firstMatch
        for _ in 0..<5 where !(riga.exists && riga.isHittable) { app.swipeUp() }
        foto("calore-elenco"); riga.tap(); scegli("Stufa"); let ignoto = app.alerts.buttons["Non lo so"]; XCTAssertTrue(ignoto.waitForExistence(timeout: 3)); ignoto.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stufa,'")).firstMatch.waitForExistence(timeout: 5)); XCTAssertFalse(riga.exists)
    }

    /// Strati di un muro: proposta da anno e spessore, correzione, somma che non torna (M9, M10, M11).
    @MainActor func testStratiMuro() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-muro"]; app.launch(); entra("Prova muro centrale", app)
        apri("Muri perimetrali e portanti", app)
        let strati = app.buttons["strati"].firstMatch, spessore = app.buttons["spessore"].firstMatch, muri = app.descendants(matching: .any)["pianta-muri"].firstMatch
        XCTAssertTrue(muri.waitForExistence(timeout: 5))
        func scorri(_ e: XCUIElement) { let w = app.windows.firstMatch
            // A passi corti: l'elenco sotto la pianta è basso e uno scorrimento intero può saltare la riga.
            for _ in 0..<20 where !(e.exists && e.isHittable) { w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))) }  }
        scorri(spessore); spessore.tap(); app.buttons["Stimato"].tap()
        let minimo = app.textFields["spessore-minimo"], massimo = app.textFields["spessore-massimo"]; XCTAssertTrue(minimo.waitForExistence(timeout: 5))
        minimo.tap(); minimo.typeText("38"); massimo.tap(); massimo.typeText("38"); app.buttons["Fatto"].tap(); app.buttons["spessore-salva"].firstMatch.tap()
        scorri(strati); strati.tap()
        let anno = app.textFields["strati-anno"]; XCTAssertTrue(anno.waitForExistence(timeout: 5)); anno.tap(); anno.typeText("1972"); app.buttons["Fatto"].tap(); foto("strati-vuoto")
        let forati = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mattoni forati'")).firstMatch; scorri(forati); foto("strati-proposte"); forati.tap()
        for _ in 0..<4 { app.swipeDown() }
        // Tre strati ipotizzati; si corregge quello in mezzo, e la somma non torna.
        let mezzo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mattoni forati, ipotesi'")).firstMatch; XCTAssertTrue(mezzo.waitForExistence(timeout: 5)); mezzo.tap()
        let cm = app.textFields["strato-cm"]; XCTAssertTrue(cm.waitForExistence(timeout: 5)); cm.tap(); cm.typeText("45"); app.buttons["Visto"].tap(); foto("strati-uno"); app.buttons["strato-ok"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mattoni forati, visto'")).firstMatch.waitForExistence(timeout: 5))
        let dubbio = app.descendants(matching: .any)["strati-dubbio"].firstMatch; scorri(dubbio); XCTAssertTrue(dubbio.label.contains("già 45 cm"), dubbio.label); foto("strati-dubbio")
        let casa = app.buttons["Tutti i portanti della casa"].firstMatch; scorri(casa); casa.tap(); foto("strati-vale")
        app.buttons["strati-salva"].firstMatch.tap(); XCTAssertTrue(muri.waitForExistence(timeout: 5)); scorri(strati)
        XCTAssertEqual(strati.label, "Strati: 3"); strati.tap(); XCTAssertTrue(anno.waitForExistence(timeout: 5)); XCTAssertEqual(anno.value as? String, "1972")
        // Un tramezzo tipico: 10 cm in tutto, il foratino si ricava per differenza.
        app.buttons["Annulla"].firstMatch.tap(); let tramezzi = app.buttons["tramezzi"].firstMatch; XCTAssertTrue(muri.waitForExistence(timeout: 5)); scorri(tramezzi); tramezzi.tap()
        let totale = app.textFields["tramezzi-cm"]; XCTAssertTrue(totale.waitForExistence(timeout: 5)); totale.tap(); totale.typeText("10"); app.buttons["Fatto"].tap()
        app.buttons["Aggiungi uno strato"].firstMatch.tap(); XCTAssertTrue(cm.waitForExistence(timeout: 5)); foto("tramezzi-strato"); app.buttons["strato-ok"].firstMatch.tap()
        let resto = app.buttons["strati-resto"].firstMatch; XCTAssertTrue(resto.waitForExistence(timeout: 5)); foto("tramezzi-resto"); resto.tap(); XCTAssertTrue(resto.waitForNonExistence(timeout: 5))
        app.buttons["tramezzi-salva"].firstMatch.tap(); XCTAssertTrue(muri.waitForExistence(timeout: 5)); scorri(tramezzi); XCTAssertTrue(tramezzi.label.contains("misurati 10 cm, 1 strato"), tramezzi.label); foto("tramezzi-fatto")
    }

    @MainActor func testRinominaProprieta() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch(); entra("Prova due piani", app)
        func scrivi(_ n: String) {
            let c = app.alerts.textFields.firstMatch; XCTAssertTrue(c.waitForExistence(timeout: 5)); c.tap()
            c.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40) + n); app.alerts.buttons["Salva"].tap()
        }
        // Dalla pagina della casa.
        app.buttons["Altro"].firstMatch.tap(); app.buttons["Rinomina proprietà"].firstMatch.tap()
        XCTAssertEqual(app.alerts.textFields.firstMatch.value as? String, "Prova due piani"); foto("rinomina-casa"); scrivi("Casa nuova")
        XCTAssertTrue(app.navigationBars["Casa nuova"].waitForExistence(timeout: 5))
        // Dall'elenco; un nome vuoto non cambia niente.
        app.navigationBars.buttons.firstMatch.tap(); let riga = app.staticTexts["Casa nuova"]; XCTAssertTrue(riga.waitForExistence(timeout: 5))
        riga.swipeLeft(); app.buttons["Rinomina"].firstMatch.tap(); scrivi(""); XCTAssertTrue(riga.waitForExistence(timeout: 5))
        riga.swipeLeft(); app.buttons["Rinomina"].firstMatch.tap(); scrivi("Prova due piani"); XCTAssertTrue(app.staticTexts["Prova due piani"].waitForExistence(timeout: 5)); foto("rinomina-elenco")
        XCTAssertFalse(riga.exists)
    }

    @MainActor func testInfissi() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-infissi"]; app.launch(); entra("Prova infissi", app)
        apri("Porte e finestre", app)
        let righe = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'infisso-F'")), prima = righe.firstMatch; XCTAssertTrue(prima.waitForExistence(timeout: 5)); foto("infissi-vuoti")
        XCTAssertTrue(prima.label.contains("Da descrivere")); prima.tap()
        func scegli(_ campo: String, _ valore: String) { let b = app.buttons[campo].firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 5)); b.tap(); let x = app.buttons[valore].firstMatch; XCTAssertTrue(x.waitForExistence(timeout: 5), valore); x.tap() }
        scegli("infisso-telaio", "PVC"); scegli("infisso-vetri", "Doppio vetro"); scegli("infisso-oscurante", "Persiane"); foto("infisso")
        let tutte = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tutte le finestre di'")).firstMatch; for _ in 0..<4 where !(tutte.exists && tutte.isHittable) { app.swipeUp(velocity: .slow) }
        tutte.tap(); foto("infisso-vale"); app.buttons["infisso-salva"].firstMatch.tap()
        XCTAssertTrue(prima.waitForExistence(timeout: 5)); foto("infissi-fatti")
        XCTAssertEqual(righe.count, 2); for k in 0..<2 { XCTAssertTrue(righe.element(boundBy: k).label.contains("Finestra, PVC, doppio vetro, persiane"), righe.element(boundBy: k).label) }
        // Le porte non sono state toccate. Quella fra le due stanze è una sola.
        let porte = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'infisso-P'")); for _ in 0..<3 where porte.count < 2 { app.swipeUp(velocity: .slow) }
        XCTAssertEqual(porte.count, 2); for k in 0..<2 { XCTAssertTrue(porte.element(boundBy: k).label.contains("Da descrivere")) }; foto("infissi-porte")
        app.buttons["Fine"].firstMatch.tap(); XCTAssertTrue(app.buttons["gruppo-correggi"].waitForExistence(timeout: 5))
    }
    @MainActor func testNomiEMuri() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app)
        apri("Nomi delle stanze", app)
        // Toccando la stanza sulla pianta si scrive il suo nome.
        let pianta = app.descendants(matching: .any)["pianta-nomi"].firstMatch; XCTAssertTrue(pianta.waitForExistence(timeout: 5)); sleep(1)
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText(" degli ospiti"); foto("nomi"); app.buttons["Salva"].tap()
        XCTAssertTrue(vedi("Camera degli ospiti", app))
        apri("Muri perimetrali e portanti", app)
        let muri = app.descendants(matching: .any)["pianta-muri"].firstMatch; XCTAssertTrue(muri.waitForExistence(timeout: 5)); sleep(1); foto("muri-proposta")
        XCTAssertEqual(muri.value as? String, "Perimetrali: 4, portanti: 1")
        // Il divisorio è proposto portante: i tocchi lo fanno passare a tutti e due, normale, perimetrale e di nuovo portante.
        let l = muri.frame.width, h = muri.frame.height, k = min((l - 24) / 7, (h - 24) / 3)
        let divisorio = muri.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + 0.5 * k / l, dy: 0.5 - k / h)); 
        for atteso in ["Perimetrali: 5, portanti: 1", "Perimetrali: 4, portanti: 0", "Perimetrali: 5, portanti: 0", "Perimetrali: 4, portanti: 1"] {
            divisorio.tap(); XCTAssertEqual(muri.value as? String, atteso)
        }
        foto("muri-portante")
        let insieme = app.buttons["muri-entrambi"].firstMatch; for _ in 0..<4 where !insieme.isHittable { app.swipeUp(velocity: .slow) }
        insieme.tap(); XCTAssertEqual(muri.value as? String, "Perimetrali: 4, portanti: 5"); foto("muri-entrambi")
        app.buttons["Ripeti la proposta"].firstMatch.tap(); XCTAssertEqual(muri.value as? String, "Perimetrali: 4, portanti: 1")
        let sopra = app.buttons["Sovrapponi Piano terra a Interrato"]
        for _ in 0..<3 where !sopra.isHittable { app.swipeUp() }
        sopra.tap()
        // L'altro piano va prima guardato: la sua proposta non si salva alla cieca.
        XCTAssertTrue(app.alerts["Controlla prima i muri di Interrato"].waitForExistence(timeout: 5)); foto("muri-controlla")
        app.alerts.buttons["OK"].tap(); app.segmentedControls.buttons["Piano terra"].tap()
        for _ in 0..<3 where !sopra.isHittable { app.swipeUp() }
        sopra.tap()
        XCTAssertTrue(app.staticTexts["sovrapponi-esito"].waitForExistence(timeout: 10)); foto("muri-sovrapponi")
        XCTAssertTrue(app.descendants(matching: .any)["sovrapponi-pari"].firstMatch.exists); let applica = app.buttons["Applica questa"]; XCTAssertFalse(applica.isEnabled); foto("sovrapponi-pari")
        let altra = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Altra proposta'")).firstMatch
        for _ in 0..<4 where !applica.isEnabled { altra.tap() }
        for _ in 0..<4 where !altra.label.contains(", 1 di") { altra.tap() }
        applica.tap(); XCTAssertTrue(muri.waitForExistence(timeout: 5)); foto("muri-dopo")
        app.buttons["Salva"].tap(); XCTAssertTrue(muri.waitForNonExistence(timeout: 5)); foto("muri-pianta")
    }

    @MainActor func testSpostaStanza() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Allinea stanze"
        apri(comando, app)
        let applica = app.buttons["Applica"], stato = app.staticTexts["spostamento"], pianta = app.descendants(matching: .any)["pianta-allinea"].firstMatch
        XCTAssertTrue(applica.waitForExistence(timeout: 5)); XCTAssertFalse(applica.isEnabled)
        app.buttons["Camera"].firstMatch.tap()
        // Un trascinamento ampio sposta la stanza, Annulla mossa la riporta.
        pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).press(forDuration: 0.1, thenDragTo: pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.8)))
        foto("allinea"); XCTAssertTrue(applica.isEnabled, "\(stato.label) \(pianta.frame)")
        app.buttons["Annulla mossa"].tap(); XCTAssertFalse(applica.isEnabled)
        app.buttons["Sposta a destra"].tap(); app.buttons["Sposta a destra"].tap()
        XCTAssertTrue(stato.label.contains("0,02"), stato.label)
        // Spenta non tocca nulla; riaccesa porta la stanza sull'angolo, che dipende dalla larghezza a mano di M1.
        let calamita = app.descendants(matching: .any)["Calamita"].firstMatch
        calamita.tap(); XCTAssertTrue(stato.label.contains("0,02"), stato.label)
        calamita.tap(); let agganciata = stato.label; XCTAssertFalse(agganciata.contains("0,02"), agganciata)
        // Un trascinamento breve resta agganciato: 12 punti sono meno della soglia.
        let c = pianta.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5))
        c.press(forDuration: 0.1, thenDragTo: c.withOffset(CGVector(dx: 10, dy: 8)), withVelocity: .slow, thenHoldForDuration: 0.2)
        foto("calamita")
        // Il dito si è mosso di oltre 20 cm, la stanza è tornata sull'angolo.
        XCTAssertTrue(stato.label.contains("0,00"), "\(agganciata) -> \(stato.label)")
        app.buttons["Sposta a destra"].tap(); app.buttons["Sposta a destra"].tap()
        applica.tap()
        XCTAssertTrue(pagina.waitForExistence(timeout: 5)); apri(comando, app)
        XCTAssertTrue(applica.waitForExistence(timeout: 5)); XCTAssertFalse(applica.isEnabled)
        app.buttons["Camera"].firstMatch.tap(); app.buttons["Sposta a sinistra"].tap(); app.buttons["Sposta a sinistra"].tap()
        applica.tap(); XCTAssertTrue(pagina.waitForExistence(timeout: 5))
    }

    @MainActor func testMisuraAMano() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        avviaPulita(app)
        entra("Casa dimostrativa", app)
        let pagina = app.buttons["gruppo-archivio"].firstMatch, comando = "Misure con il metro"
        apri(comando, app)
        let campo = app.textFields["M1-larghezza"]
        for _ in 0..<4 where !campo.isHittable { app.swipeUp() }
        // Il simulatore può contenere la misura di una prova precedente: si svuota e se ne scrive una diversa.
        let prima = campo.value as? String ?? ""
        campo.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        campo.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        campo.typeText("375")
        XCTAssertTrue(app.staticTexts["Scrivi metri, al massimo 50"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Salva"].isEnabled)
        let nuovo = prima == "4,07" ? "4,08" : "4,07"
        campo.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + nuovo)
        foto("misure")
        XCTAssertEqual(campo.value as? String, nuovo)
        XCTAssertTrue(app.buttons["Salva"].isEnabled)
        app.buttons["Salva"].tap()
        XCTAssertTrue(pagina.waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        entra("Casa dimostrativa", app)
        apri(comando, app)
        XCTAssertTrue(app.staticTexts["Differenza massima"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !campo.exists { app.swipeUp() }
        XCTAssertEqual(campo.value as? String, nuovo)
        app.buttons["Annulla"].tap()
        app.buttons["Condividi"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["PDF"].waitForExistence(timeout: 10))
    }

    /// Vero se al centro dell'elemento c'è un disegno e non un fondo uniforme.
    /// La ripresa nel simulatore è finta, ma il percorso è quello vero: indicare dove si è, andare nella stanza, acquisirla.
    @MainActor func testRipresaIndicandoDoveSiE() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        app.buttons["Acquisisci stanze"].tap()
        let indica = app.buttons["Indica dove sei sulla pianta"]; XCTAssertTrue(indica.waitForExistence(timeout: 5)); foto("ripresa-dove"); indica.tap()
        // Tornare indietro non conferma nulla.
        XCTAssertTrue(app.buttons["Indietro"].waitForExistence(timeout: 5)); app.buttons["Indietro"].tap()
        XCTAssertTrue(indica.waitForExistence(timeout: 5)); indica.tap()
        orienta(app)
        XCTAssertTrue(app.staticTexts["L'omino è dove sei tu?"].waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Segna angolo"].exists); foto("ripresa-omino")
        app.buttons["Posizione sbagliata"].tap(); orienta(app)
        app.buttons["Sì, sono qui"].tap()
        // La ripresa non parte da sola: comincia nella stanza nuova.
        let inizia = app.buttons["Inizia stanza"]; XCTAssertTrue(inizia.waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Fine stanza"].exists); foto("ripresa-pronta")
        // Anche dopo aver confermato si può indicare un altro punto.
        app.buttons["Posizione sbagliata"].tap(); orienta(app); app.buttons["Sì, sono qui"].tap(); XCTAssertTrue(inizia.waitForExistence(timeout: 5)); inizia.tap()
        XCTAssertTrue(app.buttons["Fine stanza"].waitForExistence(timeout: 5))
        // L'app dice che cosa non è stato ancora inquadrato e, se si vuole finire lo stesso, lo ricorda.
        let guida = app.descendants(matching: .any)["guida"].firstMatch; XCTAssertTrue(guida.waitForExistence(timeout: 5)); sleep(3); foto("ripresa-guida")
        app.buttons["Fine stanza"].tap(); XCTAssertTrue(app.buttons["Continua la ripresa"].waitForExistence(timeout: 5)); foto("ripresa-manca"); app.buttons["Continua la ripresa"].tap()
        let tutto = NSPredicate(format: "label CONTAINS 'Pareti e pavimento visti'"); expectation(for: tutto, evaluatedWith: guida); waitForExpectations(timeout: 25); foto("ripresa-tutto")
        app.buttons["Fine stanza"].tap(); XCTAssertFalse(app.buttons["Finisci lo stesso"].waitForExistence(timeout: 1))
        let esito = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Stanza salvata'")).firstMatch
        XCTAssertTrue(esito.waitForExistence(timeout: 10)); foto("ripresa-esito"); XCTAssertFalse(esito.label.contains("provvisoria"), esito.label)
        app.buttons["Termina"].tap()
        XCTAssertTrue(vedi("Stanza 3", app)); foto("ripresa-pianta")
    }

    /// Una telefonata o il passaggio a un'altra app non fanno perdere ciò che è già stato ripreso.
    @MainActor func testRipresaInterrotta() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app); app.buttons["Acquisisci stanze"].tap()
        let continua = app.buttons["Continua senza riallineare"]; XCTAssertTrue(continua.waitForExistence(timeout: 5)); continua.tap()
        XCTAssertTrue(app.descendants(matching: .any)["guida"].firstMatch.waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home); XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)); app.activate()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'La ripresa si è interrotta: ho salvato'")).firstMatch.waitForExistence(timeout: 10)); foto("interrotta-esito")
        // La posizione va ritrovata prima di riprendere.
        app.buttons["Altra stanza"].tap(); XCTAssertTrue(app.buttons["Indica dove sei sulla pianta"].waitForExistence(timeout: 5)); app.buttons["Chiudi"].tap()
        XCTAssertTrue(vedi("Stanza 3", app))
        apri("Cosa manca", app); let righe = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Stanza 3'")); XCTAssertTrue(righe.firstMatch.waitForExistence(timeout: 5)); foto("interrotta-manca")
    }

    @MainActor func testEliminatiSiRecuperano() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app)
        apri("Metti il nord in alto", app)
        let gira = app.buttons["Gira a destra di 1 grado"]
        for _ in 0..<4 where !gira.isHittable { app.swipeUp() }
        gira.tap(); app.buttons["Usa questo nord"].tap()
        let elimina = app.buttons["Elimina lettura"].firstMatch
        for _ in 0..<4 where !elimina.isHittable { app.swipeDown() }
        elimina.tap(); XCTAssertTrue(elimina.waitForNonExistence(timeout: 3)); app.buttons["Fine"].tap()
        let nord = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pianta di' AND label ENDSWITH 'nord in alto'")).firstMatch
        XCTAssertTrue(app.buttons["gruppo-correggi"].firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(nord.waitForNonExistence(timeout: 5))
        // Resta recuperabile dopo aver chiuso l'app.
        app.terminate(); app.launchArguments = []; app.launch(); entra("Casa dimostrativa", app); archivio(app)
        let gruppo = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Eliminati'")).firstMatch
        for _ in 0..<8 where !gruppo.isHittable { app.swipeUp() }
        gruppo.tap(); let recupera = app.buttons["Recupera Nord indicato a mano"]
        for _ in 0..<3 where !recupera.waitForExistence(timeout: 1) || !recupera.isHittable { app.swipeUp() }
        foto("eliminati"); recupera.tap(); XCTAssertTrue(recupera.waitForNonExistence(timeout: 3))
        indietro(app); XCTAssertTrue(nord.waitForExistence(timeout: 5)); foto("eliminati-recuperato")
        // Il nord entra nei file, e si può togliere.
        app.buttons["Condividi"].firstMatch.tap(); let interruttore = app.switches["condividi-nord"].firstMatch; XCTAssertTrue(interruttore.waitForExistence(timeout: 5))
        XCTAssertTrue(interruttore.wait(for: \.isEnabled, toEqual: true, timeout: 20)); foto("condividi-nord")
    }

    @MainActor private func disegnata(_ e: XCUIElement) -> Bool {
        guard let i = e.screenshot().image.cgImage else { return false }
        let r = CGRect(x: i.width / 5, y: i.height / 5, width: i.width * 3 / 5, height: i.height * 3 / 5), n = 40
        guard let c = i.cropping(to: r), let g = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return false }
        g.draw(c, in: CGRect(x: 0, y: 0, width: n, height: n))
        let p = UnsafeBufferPointer(start: g.data!.assumingMemoryBound(to: UInt8.self), count: n * n)
        return Int(p.max()!) - Int(p.min()!) > 20
    }

    /// Il primo avvio riparte da dati nuovi; le riaperture successive trovano ciò che la prova ha salvato.
    /// Prima si vede il risultato, poi si salva; rifarlo non cambia nulla.
    @MainActor func testAllineaPiani() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app); apri("Allinea piani", app)
        let scena = app.descendants(matching: .any)["scena-casa"].firstMatch, interrato = app.switches["piano-Interrato"]
        XCTAssertTrue(scena.waitForExistence(timeout: 10) && interrato.waitForExistence(timeout: 5)); sleep(1); foto("allinea-piani-dopo")
        XCTAssertTrue(interrato.label.contains("ira di 17°"), interrato.label)
        app.buttons["Com'è ora"].tap(); sleep(1); foto("allinea-piani-prima"); app.buttons["Allineati"].tap()
        // Una posizione incerta si legge ma non è accesa.
        if interrato.label.contains("posizione da confermare") { XCTAssertEqual(interrato.value as? String, "0") }
        if interrato.value as? String == "0" { interrato.switches.firstMatch.tap(); sleep(1); XCTAssertFalse(interrato.label.contains("Resta com'è"), interrato.label) }
        app.buttons["Applica"].tap(); XCTAssertTrue(scena.waitForNonExistence(timeout: 5))
        apri("Allinea piani", app); XCTAssertTrue(interrato.waitForExistence(timeout: 5)); foto("allinea-piani-fatto")
        XCTAssertTrue(interrato.label.contains("già a posto"), interrato.label)
        app.navigationBars.buttons["Fine"].tap(); XCTAssertTrue(scena.waitForNonExistence(timeout: 5))
    }

    /// Si tocca un bordo del piano e il muro su cui deve stare, una volta per direzione. Poi l'app non lo sposta più.
    @MainActor func testMettiPiano() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-due-piani"]; app.launch()
        entra("Prova due piani", app); apri("Allinea piani", app)
        let metti = app.buttons["Metti a mano Interrato"]; XCTAssertTrue(metti.waitForExistence(timeout: 10)); metti.tap()
        let guida = app.staticTexts["metti-guida"]; XCTAssertTrue(guida.waitForExistence(timeout: 5)); XCTAssertTrue(guida.label.hasPrefix("Tocca un bordo di Interrato"), guida.label); foto("metti-prima")
        func tocca(_ n: String) { let m = app.descendants(matching: .any)[n].firstMatch; XCTAssertTrue(m.waitForExistence(timeout: 3), n); m.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        for m in ["M1", "M3"] {
            tocca("Interrato, Cantina \(m)"); XCTAssertTrue(guida.wait(for: \.label, toEqual: "Ora tocca il muro di Piano terra su cui deve stare", timeout: 3), guida.label); if m == "M1" { foto("metti-scelto") }
            tocca("Piano terra, Soggiorno \(m)"); XCTAssertTrue(guida.wait(for: \.label, toEqual: "Tocca un bordo di Interrato da allineare", timeout: 3), guida.label)
        }
        foto("metti-dopo")
        app.buttons["Salva"].tap(); XCTAssertTrue(guida.waitForNonExistence(timeout: 5))
        let interrato = app.switches["piano-Interrato"]; XCTAssertTrue(interrato.waitForExistence(timeout: 5)); foto("metti-salvato")
        XCTAssertTrue(interrato.label.contains("dove l'hai messo") && !interrato.label.contains("confermare"), interrato.label)
        app.terminate(); app.launchArguments = []; app.launch(); entra("Prova due piani", app); apri("Allinea piani", app)
        XCTAssertTrue(interrato.waitForExistence(timeout: 10)); XCTAssertTrue(interrato.label.contains("dove l'hai messo"), interrato.label)
        // Due facce opposte: in mezzo c'è un muro, di cui si può dire lo spessore. Annullando non cambia nulla.
        metti.tap(); XCTAssertTrue(guida.waitForExistence(timeout: 5)); tocca("Interrato, Cantina M1"); tocca("Piano terra, Soggiorno M2")
        let muro = app.steppers.firstMatch; XCTAssertTrue(muro.waitForExistence(timeout: 3)); muro.buttons.element(boundBy: 1).tap(); foto("metti-opposti")
        XCTAssertTrue(app.staticTexts["Muro fra i due bordi: 5 cm"].waitForExistence(timeout: 3) || muro.label.contains("5 cm"), muro.label)
        app.navigationBars.buttons["Annulla"].firstMatch.tap(); XCTAssertTrue(guida.waitForNonExistence(timeout: 5)); XCTAssertTrue(interrato.label.contains("dove l'hai messo"), interrato.label)
        metti.tap(); XCTAssertTrue(app.buttons["Lascia decidere all'app"].waitForExistence(timeout: 5)); app.buttons["Lascia decidere all'app"].tap(); XCTAssertTrue(guida.waitForNonExistence(timeout: 5))
        XCTAssertFalse(interrato.label.contains("hai messo"), interrato.label)
    }

    /// Il paesaggio è spento finché l'utente non lo accende. Nel simulatore è inventato: colline rosse a nord.
    @MainActor func testVista3D() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-mappa"]; app.launch()
        entra("Prova sulla mappa", app); apri("Vista 3D", app)
        let scena = app.descendants(matching: .any)["scena-casa"].firstMatch
        XCTAssertTrue(scena.waitForExistence(timeout: 10)); XCTAssertEqual(scena.value as? String, "senza paesaggio, su prato disegnato, con mobili"); sleep(1); foto("vista-prato")
        app.buttons["Terreno e paesaggio"].tap(); app.buttons["Accendi paesaggio e foto dall'alto"].tap()
        for n in ["Mappe di Apple", "Paesaggio nella vista 3D"] {
            let v = app.switches[n]; XCTAssertTrue(v.waitForExistence(timeout: 3)); if !v.isHittable { app.swipeUp() }
            XCTAssertEqual(v.value as? String, "0"); v.switches.firstMatch.tap(); XCTAssertEqual(v.value as? String, "1")
        }
        foto("vista-impostazioni"); app.navigationBars["Impostazioni"].buttons["Fine"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'scena-casa' AND value CONTAINS 'con paesaggio'")).firstMatch.waitForExistence(timeout: 90))
        sleep(3); foto("vista-paesaggio")
        scena.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45)).press(forDuration: 0.05, thenDragTo: scena.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.2))); sleep(1); foto("vista-girata")
    }

    /// R52: copia completa salvata in File, app vuota, e ritorno.
    @MainActor func testCopiaDeiDati() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        func copie() { app.buttons["Impostazioni"].firstMatch.tap(); let c = app.buttons["Copia dei dati"].firstMatch; XCTAssertTrue(app.switches["Mappe di Apple"].waitForExistence(timeout: 5)); for _ in 0..<4 where !(c.exists && c.isHittable) { app.swipeUp() }; c.tap() }
        copie(); let salva = app.buttons["Salva una copia di Casa dimostrativa"]; XCTAssertTrue(salva.waitForExistence(timeout: 5)); foto("copia-dati"); salva.tap()
        sleep(4); foto("copia-dove")
        let ok = app.buttons.matching(NSPredicate(format: "label IN {'Save', 'Salva', 'Move', 'Sposta'}")).firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 15)); ok.tap()
        let cambia = app.buttons.matching(NSPredicate(format: "label IN {'Replace', 'Sostituisci'}")).firstMatch; if cambia.waitForExistence(timeout: 3) { cambia.tap() }
        XCTAssertTrue(app.staticTexts["Copia salvata."].waitForExistence(timeout: 15)); app.buttons["OK"].tap()
        app.terminate(); app.launchArguments = ["-prova-vuota"]; app.launch()
        XCTAssertFalse(app.staticTexts["Casa dimostrativa"].waitForExistence(timeout: 2))
        for atteso in ["importata", "è già in questa app"] {
            if atteso == "importata" { copie() }
            app.buttons["Importa una copia"].tap(); sleep(4); foto("copia-scegli")
            let c = app.cells.matching(NSPredicate(format: "label CONTAINS 'Pianta Casa dimostrativa'")).firstMatch
            if c.waitForExistence(timeout: 10) { c.tap(); sleep(2) }
            let apri = app.buttons.matching(NSPredicate(format: "label IN {'Open', 'Apri'}")).firstMatch; XCTAssertTrue(apri.waitForExistence(timeout: 10)); apri.tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", atteso)).firstMatch.waitForExistence(timeout: 20)); foto("copia-esito"); app.buttons["OK"].tap()
        }
    }

    /// Il tetto è un piano: si sceglie, si guarda, si toglie, e ci si può mettere un oggetto.
    @MainActor func testTettoComePiano() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-tetto"]; app.launch(); entra("Prova tetto", app)
        let piano = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Piano'")).firstMatch; XCTAssertTrue(piano.waitForExistence(timeout: 5)); piano.tap()
        let voce = app.buttons["Tetto"]; XCTAssertTrue(voce.waitForExistence(timeout: 5)); foto("tetto-elenco"); voce.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pianta-tetto"].firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["Falda 1"].exists && app.staticTexts["Falda 2"].exists)
        // Sul tetto non si riprendono stanze.
        XCTAssertFalse(app.buttons["Acquisisci stanze"].exists); foto("tetto-pagina")
        // Gli strati si dicono da fuori a dentro (R57).
        let fatto = app.buttons["tetto-strati"].firstMatch; XCTAssertTrue(fatto.label.contains("Indica gli strati")); fatto.tap()
        app.buttons["Aggiungi uno strato"].firstMatch.tap(); let cm = app.textFields["strato-cm"]; XCTAssertTrue(cm.waitForExistence(timeout: 5)); cm.tap(); cm.typeText("4"); app.buttons["strato-ok"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tetto-salva"].waitForExistence(timeout: 5)); foto("tetto-strati"); app.buttons["tetto-salva"].firstMatch.tap()
        XCTAssertTrue(fatto.waitForExistence(timeout: 5)); XCTAssertTrue(fatto.label.contains("1 strato, 4 cm"), fatto.label)
        app.buttons["Vista 3D"].tap(); let scena = app.descendants(matching: .any)["scena-casa"].firstMatch; XCTAssertTrue(scena.waitForExistence(timeout: 10)); sleep(1); foto("tetto-3d")
        func valore() -> String { scena.value as? String ?? "" }
        XCTAssertTrue(valore().contains("con tetto"), valore())
        // Dall'alto si vede solo il tetto: il tocco non può che finire lì.
        app.buttons["Dall'alto"].tap(); sleep(1); foto("tetto-alto")
        app.buttons["Metti uno strumento"].tap(); app.buttons["Un oggetto che non è in Home Assistant"].firstMatch.tap(); XCTAssertTrue(app.descendants(matching: .any)["vista-metti"].firstMatch.waitForExistence(timeout: 5)); sleep(1)
        scena.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.5)).tap()
        let esito = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sul tetto, sopra Attico'")).firstMatch; XCTAssertTrue(esito.waitForExistence(timeout: 5)); foto("tetto-oggetto")
        app.buttons["Sonda o sensore"].tap(); XCTAssertTrue(app.staticTexts["vista-esito"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["vista-esito"].label.contains("Sul tetto, sopra Attico"), app.staticTexts["vista-esito"].label); sleep(1); foto("tetto-messo")
        app.segmentedControls.buttons["Attico"].tap(); sleep(1); XCTAssertFalse(valore().contains("con tetto"), valore()); foto("tetto-tolto")
        app.segmentedControls.buttons["Tetto"].tap(); sleep(1); XCTAssertTrue(valore().contains("con tetto"), valore())
        app.buttons["Cammina dentro"].tap(); sleep(1); XCTAssertFalse(valore().contains("con tetto"), valore()); foto("tetto-dentro")
        app.buttons["Esci"].tap(); app.navigationBars.buttons["Fine"].firstMatch.tap()
        // Dal tetto si condividono il rilievo intero, il tetto e ogni piano (R53).
        app.buttons["Condividi"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["DXF · Tutto il rilievo"].waitForExistence(timeout: 10)); app.swipeUp()
        for n in ["Tutto il rilievo", "Tetto", "Attico", "Piano terra"] { XCTAssertTrue(app.staticTexts["DXF · " + n].waitForExistence(timeout: 5), n) }
        XCTAssertTrue(app.staticTexts["2 piani e tetto"].exists); foto("dxf-elenco")
        let intero = app.staticTexts["DXF · Tutto il rilievo"], finestra = app.windows.firstMatch
        for _ in 0..<5 where intero.exists { finestra.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 0.05, thenDragTo: finestra.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))); usleep(700_000) }
        XCTAssertTrue(intero.waitForNonExistence(timeout: 5))
        // Tornando su un piano vero tornano i suoi comandi.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Piano'")).firstMatch.tap(); app.buttons["Attico"].tap(); XCTAssertTrue(app.buttons["Acquisisci stanze"].waitForExistence(timeout: 5))
    }

    /// Con una casa grande la mappa segue il dito e i comandi rispondono subito; in 3D si vedono anche i piani interrati.
    @MainActor func testCasaGrandeSvelta() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-grande"]; app.launch(); entra("Prova casa grande", app)
        apri("Vista 3D", app); let scena = app.descendants(matching: .any)["scena-casa"].firstMatch; XCTAssertTrue(scena.waitForExistence(timeout: 10)); sleep(1); foto("grande-3d")
        XCTAssertTrue((scena.value as? String ?? "").contains("interrati visibili: Cantina"), scena.value as? String ?? "")
        app.navigationBars.buttons["Fine"].firstMatch.tap()
        apri("Mappa", app); app.buttons["Colloca la casa sulla mappa"].firstMatch.tap(); let accendi = app.buttons["Accendi Mappe di Apple"]; XCTAssertTrue(accendi.waitForExistence(timeout: 5)); accendi.tap()
        let qui = app.buttons["La casa è qui"], mappa = app.descendants(matching: .any)["mappa-colloca"].firstMatch
        XCTAssertTrue(qui.waitForExistence(timeout: 5)); XCTAssertTrue(qui.wait(for: \.isEnabled, toEqual: true, timeout: 25)); sleep(2)
        func tempo(_ n: String, _ f: () -> Void) { let t = Date(); f(); print("TEMPO \(n)", Date().timeIntervalSince(t)) }
        let inizio = Date()
        for i in 0..<3 { tempo("trascina \(i)") { mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).press(forDuration: 0.05, thenDragTo: mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6))) } }
        tempo("gira") { app.sliders["Giro della casa"].adjust(toNormalizedSliderPosition: 0.6) }
        tempo("pizzica") { mappa.pinch(withScale: 0.7, velocity: -1) }; foto("grande-colloca")
        tempo("salva") { qui.tap(); XCTAssertTrue(qui.waitForNonExistence(timeout: 5)) }
        print("TEMPO tutto", Date().timeIntervalSince(inizio)); XCTAssertLessThan(Date().timeIntervalSince(inizio), 30)
        XCTAssertTrue(app.staticTexts["mappa-esito"].waitForExistence(timeout: 5)); app.navigationBars.buttons["Fine"].firstMatch.tap()
        apri("Vista 3D", app); XCTAssertTrue(scena.waitForExistence(timeout: 10)); sleep(6); foto("grande-3d-foto")
        // Il terreno si può anche vedere pieno, come da fuori.
        app.buttons["Terreno e paesaggio"].tap(); let mostra = app.buttons["Mostra Cantina sotto il terreno"]; XCTAssertTrue(mostra.waitForExistence(timeout: 5)); usleep(400_000); mostra.tap(); sleep(1); foto("grande-3d-pieno")
        XCTAssertFalse((scena.value as? String ?? "").contains("interrati visibili"), scena.value as? String ?? "")
    }

    /// Si entra in casa, si mettono gli strumenti dove stanno davvero e si abbinano a Home Assistant.
    @MainActor func testStrumentiIn3D() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-grande", "-prova-connessa"]; app.launch(); entra("Prova casa grande", app)
        sleep(1); foto("mobili-pianta"); apri("Vista 3D", app)
        let scena = app.descendants(matching: .any)["scena-casa"].firstMatch; XCTAssertTrue(scena.waitForExistence(timeout: 10)); sleep(1)
        func vale(_ t: String, _ c: Bool = true) { let p = NSPredicate(format: c ? "value CONTAINS %@" : "NOT value CONTAINS %@", t); XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: p, evaluatedWith: scena)], timeout: 5), .completed, "\(t): \(scena.value ?? "")") }
        func tocca(_ x: Double, _ y: Double) { scena.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        let esito = app.staticTexts["vista-esito"].firstMatch, metti = app.buttons["Metti uno strumento"]
        func terra() { let b = app.buttons["Piano, Cantina"]; XCTAssertTrue(b.waitForExistence(timeout: 5)); b.tap(); app.buttons["Piano terra"].firstMatch.tap() }
        vale("con mobili"); app.buttons["Piano terra"].firstMatch.tap(); app.buttons["Dall'alto"].tap(); sleep(1); foto("strumenti-alto")
        app.buttons["Livelli"].tap(); let mobili = app.buttons["Mobili"].firstMatch; XCTAssertTrue(mobili.waitForExistence(timeout: 5)); usleep(400_000); mobili.tap(); vale("senza mobili"); foto("strumenti-senza-mobili")
        // Un dispositivo di Home Assistant: si sceglie e si tocca dove sta.
        metti.tap(); let sonda = app.staticTexts["Sonda finta"].firstMatch; XCTAssertTrue(sonda.waitForExistence(timeout: 5)); usleep(500_000); foto("strumenti-elenco")
        // Ogni voce dice che cos'è e che cosa segna; ciò che è solo in rete resta chiuso finché non serve.
        for t in ["Stazione meteo, unità interna, Prova", "20,0° · 50% · 800 ppm", "Accende e spegne; misura potenza"] { XCTAssertTrue(app.staticTexts[t].exists, t) }
        app.swipeUp(); XCTAssertTrue(app.buttons["Mostra 1 computer e apparecchi"].waitForExistence(timeout: 5)); XCTAssertFalse(app.staticTexts["Netatmo finto"].exists)
        app.swipeDown(); XCTAssertTrue(sonda.waitForExistence(timeout: 5)); usleep(500_000); sonda.tap()
        XCTAssertTrue(app.staticTexts["Tocca dove si trova Sonda finta"].waitForExistence(timeout: 5)); sleep(1); tocca(0.42, 0.44)
        XCTAssertTrue(esito.waitForExistence(timeout: 5)); XCTAssertTrue(esito.label.hasPrefix("Sonda finta: Piano terra"), esito.label); vale("strumenti: Sonda finta"); sleep(1); foto("strumenti-messa")
        // Toccandola si riapre, già abbinata.
        tocca(0.42, 0.44); XCTAssertTrue(app.navigationBars["Sonda finta"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["Home Assistant: Sonda finta"].exists || app.buttons["impianto-casa"].label.contains("Sonda finta")); foto("strumenti-foglio")
        app.navigationBars.buttons["Annulla"].firstMatch.tap(); sleep(1)
        // Risulta al piano di sopra: prima di segnarlo qui lo chiede.
        metti.tap(); let clima = app.staticTexts["Termostato finto"].firstMatch; XCTAssertTrue(clima.waitForExistence(timeout: 5)); usleep(500_000); clima.tap(); sleep(1); tocca(0.46, 0.5)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'è quello giusto?'")).firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Salva"].exists); foto("strumenti-altrove")
        app.navigationBars.buttons["Annulla"].firstMatch.tap(); sleep(1); vale("Termostato finto", false)
        // In giardino: non sta in una stanza, e nemmeno sotto terra.
        metti.tap(); let luce = app.staticTexts["Luce finta «Luce di prova»"].firstMatch; XCTAssertTrue(luce.waitForExistence(timeout: 5)); usleep(500_000); luce.tap(); sleep(1); tocca(0.5, 0.12)
        XCTAssertTrue(esito.waitForExistence(timeout: 5)); XCTAssertTrue(esito.label.hasPrefix("Luce finta: Fuori dalle stanze, a 0,00 m"), esito.label); foto("strumenti-giardino")
        // Dentro casa, a piedi.
        app.buttons["Cammina dentro"].tap(); vale("dentro casa"); sleep(1); foto("cammina-1")
        for _ in 0..<2 { app.buttons["Avanti di un passo"].tap() }
        scena.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4)).press(forDuration: 0.05, thenDragTo: scena.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))); sleep(1); foto("cammina-2")
        metti.tap(); let altro = app.buttons["Un oggetto che non è in Home Assistant"]; XCTAssertTrue(altro.waitForExistence(timeout: 5)); usleep(500_000); altro.tap(); sleep(1); tocca(0.5, 0.35)
        XCTAssertTrue(app.navigationBars["Che cos'è?"].waitForExistence(timeout: 5)); foto("cammina-foglio"); app.buttons["Presa"].firstMatch.tap(); vale("Presa"); sleep(1); foto("cammina-3")
        app.buttons["Primo piano"].firstMatch.tap(); sleep(1); foto("cammina-piano"); app.buttons["Esci"].tap(); vale("dentro casa", false)
        app.navigationBars.buttons["Fine"].firstMatch.tap(); terra(); archivio(app); XCTAssertTrue(vedi("Sonda finta", app)); foto("strumenti-archivio")
        app.terminate(); app.launchArguments = ["-prova-connessa"]; app.launch(); entra("Prova casa grande", app); terra(); archivio(app); XCTAssertTrue(vedi("Sonda finta", app))
    }

    /// Al chiuso il GPS tarda o non risponde: la mappa non deve rincorrere la pianta all'infinito.
    @MainActor func testCollocaSenzaGPS() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-grande", "-prova-senza-gps"]; app.launch(); entra("Prova casa grande", app)
        apri("Mappa", app); app.buttons["Colloca la casa sulla mappa"].firstMatch.tap(); let accendi = app.buttons["Accendi Mappe di Apple"]; XCTAssertTrue(accendi.waitForExistence(timeout: 5)); accendi.tap()
        let mappa = app.descendants(matching: .any)["mappa-colloca"].firstMatch; XCTAssertTrue(mappa.waitForExistence(timeout: 10)); sleep(4)
        XCTAssertFalse(app.buttons["Avvicinati alla casa con due dita"].isEnabled)
        let inizio = Date(); mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).press(forDuration: 0.05, thenDragTo: mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))); foto("senza-gps")
        app.buttons["Annulla"].firstMatch.tap(); XCTAssertTrue(mappa.waitForNonExistence(timeout: 5)); print("TEMPO", Date().timeIntervalSince(inizio)); XCTAssertLessThan(Date().timeIntervalSince(inizio), 12)
    }

    /// La casa si mette sulla mappa, gli angoli si segnano dalla mappa e con il GPS (SIMULATO).
    @MainActor func testCasaEConfini() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app)
        entra("Casa dimostrativa", app); apri("Mappa", app)
        XCTAssertTrue(app.staticTexts["La casa non è ancora sulla mappa"].waitForExistence(timeout: 5)); foto("sito-vuoto")
        app.buttons["Segna gli angoli del giardino"].firstMatch.tap()
        let esito = app.staticTexts["confine-esito"], gps = app.buttons["Sono sull'angolo"]
        XCTAssertTrue(esito.waitForExistence(timeout: 5)); foto("confine-vuoto")
        for n in 1...4 { gps.tap(); XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", n == 1 ? "1 angolo" : "\(n) angoli")).firstMatch.waitForExistence(timeout: 10)); XCTAssertTrue(gps.waitForExistence(timeout: 5)) }
        XCTAssertTrue(esito.label.contains("circa 720 m²"), esito.label); foto("confine-gps")
        app.buttons["Togli l'ultimo"].tap(); XCTAssertTrue(esito.label.hasPrefix("3 angoli, circa 360 m²"), esito.label)
        app.navigationBars.buttons["Fine"].firstMatch.tap()
        app.buttons["Colloca la casa sulla mappa"].firstMatch.tap()
        let accendi = app.buttons["Accendi Mappe di Apple"]; XCTAssertTrue(accendi.waitForExistence(timeout: 5)); foto("colloca-spenta"); accendi.tap()
        let qui = app.buttons["La casa è qui"], mappa = app.descendants(matching: .any)["mappa-colloca"].firstMatch
        XCTAssertTrue(qui.waitForExistence(timeout: 5)); XCTAssertTrue(qui.wait(for: \.isEnabled, toEqual: true, timeout: 5)); sleep(2)
        app.sliders["Giro della casa"].adjust(toNormalizedSliderPosition: 0.6)
        // Il disegno si ingrandisce per combaciare con il tetto, e lo si dice.
        XCTAssertTrue(app.staticTexts["grandezza"].label.hasPrefix("Disegno a misura vera")); app.sliders["Grandezza del disegno"].adjust(toNormalizedSliderPosition: 0.7); XCTAssertTrue(app.staticTexts["grandezza"].label.contains("%"), app.staticTexts["grandezza"].label)
        mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: mappa.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.6))); sleep(3); foto("colloca")
        qui.tap(); XCTAssertTrue(qui.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["mappa-esito"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["mappa-esito"].label.hasPrefix("Casa posizionata da te") && app.staticTexts["mappa-esito"].label.contains("Disegno al")); sleep(2); foto("sito-fatto")
        app.navigationBars.buttons["Fine"].firstMatch.tap(); apri("Vista 3D", app)
        XCTAssertTrue(app.descendants(matching: .any)["scena-casa"].firstMatch.waitForExistence(timeout: 10)); sleep(6); foto("sito-3d")
        // Alla riapertura c'è ancora tutto.
        app.terminate(); app.launch(); entra("Casa dimostrativa", app); apri("Mappa", app)
        XCTAssertTrue(app.staticTexts["mappa-esito"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '3 angoli'")).firstMatch.exists)
        // Riaperto e svuotato, un contorno resta vuoto: gli angoli vecchi non tornano.
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '3 angoli'")).firstMatch.tap()
        let togli = app.buttons["Togli l'ultimo"]; XCTAssertTrue(togli.waitForExistence(timeout: 5))
        for _ in 1...3 { togli.tap() }
        sleep(1); XCTAssertFalse(esito.label.contains("angoli, circa"), esito.label); foto("confine-svuotato")
    }

    /// R58, R61: il file nasce da Condividi, e senza modifiche il numero resta.
    @MainActor func testInviaProgetto() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); avviaPulita(app); entra("Casa dimostrativa", app)
        func apriInvio() { app.buttons["Condividi"].firstMatch.tap(); let b = app.buttons["condividi-progetto"]; XCTAssertTrue(b.waitForExistence(timeout: 10)); b.tap(); XCTAssertTrue(app.staticTexts["prossima-versione"].waitForExistence(timeout: 5)) }
        apriInvio(); XCTAssertEqual(app.staticTexts["prossima-versione"].label, "Sarà la versione 1."); foto("invia-altri")
        app.buttons["crea-progetto"].tap(); let manda = app.buttons["manda-progetto"]; XCTAssertTrue(manda.waitForExistence(timeout: 10)); XCTAssertEqual(manda.label, "Manda la versione 1"); foto("invia-pronto")
        // Cambiando destinazione il file va rifatto.
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'A un altro mio dispositivo'")).firstMatch.tap(); XCTAssertTrue(app.buttons["crea-progetto"].waitForExistence(timeout: 5)); foto("invia-mio")
        app.navigationBars["Manda il progetto"].buttons["Fine"].tap(); app.terminate(); app.launch(); entra("Casa dimostrativa", app); apriInvio()
        XCTAssertTrue(app.staticTexts["prossima-versione"].label.hasPrefix("È ancora la versione 1"), app.staticTexts["prossima-versione"].label)
    }

    /// R59, R60: un progetto di un'altra persona si guarda, si aggiorna, si copia, e si torna indietro.
    @MainActor func testRiceviProgetto() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-arriva", "altri"]; app.launch()
        let aggiungi = app.buttons["Aggiungi"]; XCTAssertTrue(aggiungi.waitForExistence(timeout: 15)); foto("arrivo-nuovo"); aggiungi.tap()
        app.launchArguments = []; XCTAssertTrue(app.staticTexts["Ricevuto, versione 1"].waitForExistence(timeout: 5)); foto("arrivo-elenco")
        entra("Casa di prova", app); let v = app.staticTexts["versione-ricevuta"]; XCTAssertTrue(v.waitForExistence(timeout: 5)); XCTAssertTrue(v.label.hasPrefix("Versione 1, ricevuta il"), v.label); foto("ricevuto-pagina")
        for b in ["gruppo-correggi", "gruppo-aggiungi", "manca", "Acquisisci stanze", "Altro"] { XCTAssertFalse(app.buttons[b].exists, b) }
        app.buttons["Condividi"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Questo progetto l'hai ricevuto: può mandarlo solo chi ne è autore."].waitForExistence(timeout: 10)); XCTAssertFalse(app.buttons["condividi-progetto"].exists); foto("ricevuto-condividi")
        app.swipeDown(velocity: .fast); app.terminate(); app.launch(); entra("Casa di prova", app); archivio(app)
        XCTAssertTrue(app.staticTexts["Nota per tutti"].waitForExistence(timeout: 5)); XCTAssertFalse(app.textFields["nota-testo"].exists || app.textViews["nota-testo"].exists); foto("ricevuto-archivio")
        app.navigationBars.buttons.firstMatch.tap(); app.buttons["Fai una copia mia"].firstMatch.tap()
        let crea = app.alerts.buttons["Crea"]; XCTAssertTrue(crea.waitForExistence(timeout: 5)); foto("copia-mia"); crea.tap(); app.alerts.buttons["OK"].tap()
        app.navigationBars.buttons.firstMatch.tap(); entra("Casa di prova, copia mia", app); XCTAssertTrue(app.buttons["gruppo-correggi"].waitForExistence(timeout: 5)); XCTAssertFalse(app.staticTexts["versione-ricevuta"].exists)
        // La versione dopo.
        app.terminate(); app.launchArguments = ["-prova-arriva", "altri+"]; app.launch()
        let aggiorna = app.buttons["Aggiorna alla versione 2"]; XCTAssertTrue(aggiorna.waitForExistence(timeout: 15)); XCTAssertEqual(app.staticTexts["arrivo-esito"].label, "Tu hai la versione 1."); foto("arrivo-aggiorna"); aggiorna.tap()
        app.launchArguments = []; XCTAssertTrue(app.staticTexts["Ricevuto, versione 2"].waitForExistence(timeout: 5)); entra("Casa di prova", app); XCTAssertTrue(app.staticTexts["Stanza nuova"].waitForExistence(timeout: 5))
        archivio(app); let gruppo = app.staticTexts["Versioni precedenti"].firstMatch; XCTAssertTrue(gruppo.waitForExistence(timeout: 5)); gruppo.tap()
        let prima = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prima di ricevere la 2'")).firstMatch; XCTAssertTrue(prima.waitForExistence(timeout: 5)); foto("ricevuto-versioni"); prima.tap()
        app.alerts.buttons["Torna a com'era"].tap(); app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(v.waitForExistence(timeout: 5)); XCTAssertTrue(v.label.hasPrefix("Versione 1"), v.label); XCTAssertFalse(app.staticTexts["Stanza nuova"].exists)
    }

    /// R60: cambiato qui e nel file, decide l'utente e l'altra versione si recupera.
    @MainActor func testAggiornaEConflitto() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-prova-arriva", "mio"]; app.launch()
        let aggiungi = app.buttons["Aggiungi"]; XCTAssertTrue(aggiungi.waitForExistence(timeout: 15)); aggiungi.tap(); app.launchArguments = []
        entra("Casa di prova", app); XCTAssertTrue(app.buttons["gruppo-correggi"].waitForExistence(timeout: 5))
        app.buttons["Altro"].firstMatch.tap(); app.buttons["Rinomina proprietà"].firstMatch.tap(); let nome = app.alerts.textFields.firstMatch; XCTAssertTrue(nome.waitForExistence(timeout: 5)); nome.tap(); nome.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40) + "Casa di prova qui"); app.alerts.buttons["Salva"].tap()
        XCTAssertTrue(app.navigationBars["Casa di prova qui"].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = ["-prova-arriva", "mio+"]; app.launch(); let usa = app.buttons["Usa quella arrivata"]; XCTAssertTrue(usa.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["arrivo-esito"].label.hasPrefix("Modificato su tutti e due"), app.staticTexts["arrivo-esito"].label); XCTAssertTrue(app.buttons["Tieni la mia"].exists); foto("arrivo-conflitto"); usa.tap()
        app.launchArguments = []; entra("Casa di prova", app); XCTAssertTrue(app.staticTexts["Stanza nuova"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["gruppo-correggi"].exists)
        // Il file accettato non torna a presentarsi.
        app.terminate(); app.launch(); sleep(4); XCTAssertFalse(app.navigationBars["Progetto ricevuto"].exists); entra("Casa di prova", app)
        archivio(app); XCTAssertTrue(vedi("Versioni precedenti", app)); app.staticTexts["Versioni precedenti"].firstMatch.tap()
        let prima = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prima di ricevere la 2'")).firstMatch; XCTAssertTrue(prima.waitForExistence(timeout: 5)); prima.tap(); app.alerts.buttons["Torna a com'era"].tap(); app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Casa di prova qui"].waitForExistence(timeout: 5)); foto("conflitto-ripreso")
    }

    @MainActor private func avviaPulita(_ app: XCUIApplication) {
        app.launchArguments = ["-prova-pulita"]; app.launch(); app.launchArguments = []
    }

    @MainActor private func foto(_ nome: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = nome; a.lifetime = .keepAlways; add(a)
    }
}
