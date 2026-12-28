import Foundation
import Testing
@testable import PiantaCore

// Il KMZ si riapre qui campo per campo; con PIANTA_KMZ=<cartella> si scrivono i file per provarli con lettori veri.
private func intero(_ d: [UInt8], _ i: Int, _ n: Int) -> Int { (0..<n).reduce(0) { $0 | Int(d[i + $1]) << (8 * $1) } }

@Test func kmzContieneSoloIlKMLIdentico() throws {
    #expect(Cartografia.kmz(Dimostrativa.dueStanze()) == nil)
    var p = Dimostrativa.sullaMappa(); p.nome = "Città <&> 家"
    let kml = Array(try #require(Cartografia.kml(p)).utf8), dati = try #require(Cartografia.kmz(p)), d = Array(dati), nome = Array("doc.kml".utf8)
    // Intestazione locale: metodo 0, nome UTF-8, 1 gennaio 1980.
    #expect(intero(d, 0, 4) == 0x04034B50 && intero(d, 6, 2) == 0x0800 && intero(d, 8, 2) == 0 && intero(d, 10, 2) == 0 && intero(d, 12, 2) == 0x21)
    #expect(intero(d, 14, 4) == Int(Cartografia.crc32(kml)) && intero(d, 18, 4) == kml.count && intero(d, 22, 4) == kml.count && intero(d, 26, 2) == 7 && intero(d, 28, 2) == 0)
    let c = 37 + kml.count; #expect(Array(d[30..<37]) == nome && Array(d[37..<c]) == kml)
    // Directory centrale: ripete gli stessi campi e rimanda all'inizio del file.
    #expect(intero(d, c, 4) == 0x02014B50 && Array(d[(c + 6)..<(c + 30)]) == Array(d[4..<28]) && intero(d, c + 42, 4) == 0 && Array(d[(c + 46)..<(c + 53)]) == nome)
    let f = c + 53; #expect(d.count == f + 22 && intero(d, f, 4) == 0x06054B50 && intero(d, f + 8, 2) == 1 && intero(d, f + 10, 2) == 1 && intero(d, f + 12, 4) == 53 && intero(d, f + 16, 4) == c && intero(d, f + 20, 2) == 0)
    #expect(Cartografia.kmz(p) == dati)
}

@Test func crcComeNelloStandard() {
    #expect(Cartografia.crc32(Array("123456789".utf8)) == 0xCBF43926 && Cartografia.crc32([]) == 0)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["PIANTA_KMZ"] != nil)) func kmzEsporta() throws {
    let dir = URL(filePath: ProcessInfo.processInfo.environment["PIANTA_KMZ"]!), p = Dimostrativa.sullaMappa()
    try #require(Cartografia.kmz(p)).write(to: dir.appending(path: "mappa.kmz"))
    try Data(#require(Cartografia.kml(p)).utf8).write(to: dir.appending(path: "mappa.kml"))
    try #require(try Cartografia.geoJSON(p)).write(to: dir.appending(path: "mappa.geojson"))
}
