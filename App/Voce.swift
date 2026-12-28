import AVFoundation
import Speech

enum ErroreVoce: LocalizedError {
    case microfonoNegato, linguaAssente, registrazione
    var errorDescription: String? {
        switch self {
        case .microfonoNegato: "Consenti il microfono in Impostazioni per registrare le note."
        case .linguaAssente: "La trascrizione in italiano non è disponibile su questo dispositivo."
        case .registrazione: "La registrazione non è partita."
        }
    }
}

@MainActor
final class Registratore {
    private var registratore: AVAudioRecorder?

    func avvia(in url: URL) async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw ErroreVoce.microfonoNegato }
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try s.setActive(true)
        let r = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1])
        guard r.record() else { throw ErroreVoce.registrazione }
        registratore = r
    }

    func ferma() {
        registratore?.stop(); registratore = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

enum Trascrizione {
    /// Riconoscimento sul dispositivo. La prima volta iOS può dover scaricare il modello linguistico da Apple; l'audio non esce.
    static func testo(di url: URL) async throws -> String {
        guard let lingua = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: "it-IT")) else { throw ErroreVoce.linguaAssente }
        let t = DictationTranscriber(locale: lingua, preset: .longDictation)
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        let analizzatore = SpeechAnalyzer(modules: [t])
        async let risultato = t.results.reduce(into: "") { $0 += String($1.text.characters) }
        if let fine = try await analizzatore.analyzeSequence(from: AVAudioFile(forReading: url)) {
            try await analizzatore.finalizeAndFinish(through: fine)
        } else {
            await analizzatore.cancelAndFinishNow()
        }
        return try await risultato.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
