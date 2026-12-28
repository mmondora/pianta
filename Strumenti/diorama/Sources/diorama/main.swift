// Scrive il diorama di un rilievo: swift run diorama rilievo.json diorama.json
import Foundation
import PiantaCore

guard (3...4).contains(CommandLine.arguments.count) else { print("uso: diorama rilievo.json diorama.json [luogo.json]"); exit(2) }
let p = try Formato.decodifica(Data(contentsOf: URL(filePath: CommandLine.arguments[1])))
guard let d = p.diorama else { print("Nessuna stanza nel rilievo"); exit(1) }
let c = JSONEncoder(); c.outputFormatting = [.sortedKeys]
try c.encode(d).write(to: URL(filePath: CommandLine.arguments[2]), options: .atomic)
// Dove sta la casa sulla mappa: resta sul Mac.
if CommandLine.arguments.count == 4, let l = p.luogoDelDiorama { try c.encode(l).write(to: URL(filePath: CommandLine.arguments[3]), options: .atomic) }
for f in d.piani { print(f.indice, f.nome, f.stanze.count, "stanze", f.avvisi.joined(separator: ", ")) }
