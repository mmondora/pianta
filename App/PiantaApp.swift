import SwiftUI
import UIKit

@main
struct PiantaApp: App {
    @State private var modello = ModelloApp()
    var body: some Scene {
        WindowGroup { ElencoView().environment(modello).onOpenURL(perform: apri).task { try? await Task.sleep(for: .seconds(2)); modello.riprendiArrivo { Self.sopra == nil } } }
    }

    /// Un file `.pianta` aperto da File, AirDrop o Messaggi. Con una schermata aperta si apre da solo quando la si chiude.
    private func apri(_ u: URL) {
        if modello.arrivato == nil, var v = Self.sopra {
            while let w = v.presentedViewController { v = w }
            let a = UIAlertController(title: "È arrivato un progetto", message: "Si apre da solo quando chiudi questa schermata. Per ora non ho cambiato niente.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default)); v.present(a, animated: true)
        }
        modello.apri(u) { Self.sopra == nil }
    }
    /// La schermata aperta sopra le pagine, se c'è.
    private static var sopra: UIViewController? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first?.presentedViewController }
}
