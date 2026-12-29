import Foundation
import Testing
@testable import PiantaCore

private let ieri = Date(timeIntervalSince1970: 1_700_000_100)

@Test func R56_gliInfissiSiDiconoUnaVoltaSola() throws {
    var p = Dimostrativa.infissi(); let terra = p.edifici[0].piani[0].id, primo = p.edifici[0].piani[1].id, misure = p.stanze.flatMap(\.superfici).map(\.larghezza)
    func vani(_ k: Int) -> [Piano.Vano] { p.edifici[0].piani[k].vani }
    // La porta fra due stanze è una sola; il varco conta perché dà all'esterno.
    #expect(vani(0).count == 5 && vani(0).filter(\.esterno).count == 4 && vani(1).count == 3)
    let interna = try #require(vani(0).first { $0.tipo == .porta && !$0.esterno }), varco = try #require(vani(0).first { $0.tipo == .apertura })
    #expect(interna.facce.count == 2 && varco.genereProposto == .portone)
    let f = try #require(vani(0).first { $0.tipo == .finestra })
    let i = Infisso(.finestra, telaio: .pvc, vetri: 2, oscurante: .persiane, trasmittanza: 1.3, indicato: ieri), a = p.indica(i, vano: f.id, piano: terra)
    #expect(a && i.descrizione == "Finestra, PVC, doppio vetro, persiane" && Infisso(.portone, coibentato: true, indicato: ieri).descrizione == "Portone o basculante, coibentato")
    // Una finestra già descritta non si tocca, e la trasmittanza non passa: dipende dalla grandezza.
    let su = try #require(vani(1).first { $0.tipo == .finestra }), mia = Infisso(.finestra, telaio: .legno, indicato: ieri), b = p.indica(mia, vano: su.id, piano: primo); #expect(b)
    #expect(p.vaniSimili(a: f.id, genere: .finestra, piano: terra, ovunque: false).count == 1 && p.vaniSimili(a: f.id, genere: .finestra, piano: terra, ovunque: true).count == 2)
    let n = p.estendiInfisso(da: f.id, piano: terra, ovunque: true); #expect(n == 2)
    #expect(vani(0).filter { $0.tipo == .finestra }.map(\.infisso?.telaio) == [.pvc, .pvc] && vani(0).compactMap(\.infisso?.trasmittanza) == [1.3])
    #expect(vani(1).first { $0.id == su.id }?.infisso == mia && vani(1).filter { $0.tipo == .porta }.allSatisfy { $0.infisso == nil })
    // La porta si descrive da un lato e vale da tutti e due. Porte esterne, portoni e portefinestre si dicono uno per uno.
    let c = p.indica(Infisso(.porta, telaio: .legno, vetri: 0, indicato: ieri), vano: interna.facce[1], piano: terra); #expect(c)
    #expect(p.stanze.flatMap(\.superfici).filter { interna.facce.contains($0.id) }.allSatisfy { $0.infisso?.vetri == 0 } && p.vaniSimili(a: interna.id, genere: .porta, piano: terra, ovunque: true).count == 1)
    let esterna = try #require(vani(0).first { $0.tipo == .porta && $0.esterno })
    #expect(p.vaniSimili(a: esterna.id, genere: .porta, piano: terra, ovunque: true).isEmpty && p.vaniSimili(a: varco.id, genere: .portone, piano: terra, ovunque: true).isEmpty && p.vaniSimili(a: f.id, genere: .portafinestra, piano: terra, ovunque: true).isEmpty)
    // Valori impossibili non entrano, e un muro non è un infisso.
    let no = p.indica(Infisso(.finestra, vetri: 9, indicato: ieri), vano: f.id, piano: terra), muro = p.indica(i, vano: p.stanze[0].superfici[0].id, piano: terra); #expect(!no && !muro)
    #expect(p.stanze.flatMap(\.superfici).map(\.larghezza) == misure)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    // Un ripristino non perde ciò che si è detto dopo.
    var vecchia = p; let tolta = vecchia.indica(nil, vano: f.id, piano: terra); #expect(tolta && vecchia.conRete(di: p).stanze == p.stanze)
}

@Test func R57_gliStratiDelTettoSiSalvanoDaSoli() throws {
    var p = Dimostrativa.conTetto(); let prima = p
    p.tetto = StratiTetto(strati: [Strato(.tegoleLaterizio, origine: .visto), Strato(.fibraLegno, spessore: 0.08, origine: .documento), Strato(.assito, spessore: 0.025, origine: .visto)], indicati: ieri)
    #expect(p.tetto?.descrizione == "3 strati, almeno 10,5 cm" && p.tettoInCasa == prima.tettoInCasa)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p && prima.conRete(di: p).tetto == p.tetto)
    // Senza la scheda del prodotto non si inventa quanto isolano.
    #expect([Strato.Materiale.fibraLegno, .assito, .tegoleCemento, .tegoleLaterizio, .tegoleGres, .guaina].allSatisfy { $0.conducibilita == nil })
    var no = p; no.tetto?.strati[1].spessore = 9; #expect(throws: (any Error).self) { try Formato.valida(no) }
    // Prima della versione 25 non c'erano né strati del tetto né infissi.
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(prima)) as? [String: Any]); j["versione"] = 24
    let q = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(q.versione == Proprieta.versioneCorrente && q.edifici == prima.edifici && q.tetto == nil)
}

@Test func M15_unMuroPuòAvereDueRuoli() throws {
    var p = Dimostrativa.muroCentrale(); let f = p.edifici[0].piani[1], proposti = f.ruoliProposti
    p.segnaMuri(proposti, piano: f.id); let soli = p.edifici[0].piani[1]
    p.segnaMuri(proposti.mapValues { $0 == .perimetrale ? .entrambi : $0 }, piano: f.id); let tutti = p.edifici[0].piani[1]
    #expect(tutti.muriMaestri.map(\.lunghezza) == soli.muriMaestri.map(\.lunghezza) && tutti.muriMaestri.allSatisfy(\.ruolo.regge) && tutti.muriMaestri.count(where: \.ruolo.esterno) == soli.muriMaestri.count(where: \.ruolo.esterno))
    // Lo stesso muro si riconosce su un altro piano anche se lì è segnato in modo meno completo.
    let m = try #require(tutti.muriMaestri.first { $0.ruolo == .entrambi }); #expect(tutti.corrispondente(di: m, su: soli)?.id == m.id)
    #expect((Sovrapposizione.scarto(tutti, da: soli) ?? 9) < 1e-9 && Sovrapposizione.proposte(tutti, su: soli).contains { $0.coincidenti > 0.99 * $0.totale })
    #expect(!RuoloMuro.perimetrale.simile(a: .portante) && RuoloMuro.entrambi.simile(a: .portante) && RuoloMuro.entrambi.simile(a: .perimetrale))
    // Gli strati di un perimetrale valgono anche per chi in più è portante, non per un portante interno.
    var misti = proposti; for id in m.facce { misti[id] = .entrambi }; p.segnaMuri(misti, piano: f.id)
    let simili = p.muriSenzaStrati(come: m.id, piano: f.id, ovunque: false); #expect(!simili.isEmpty && simili.allSatisfy { $0.muro.ruolo == .perimetrale })
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}
