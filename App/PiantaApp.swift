import SwiftUI

@main
struct PiantaApp: App {
    @State private var modello = ModelloApp()
    var body: some Scene { WindowGroup { ElencoView().environment(modello) } }
}
