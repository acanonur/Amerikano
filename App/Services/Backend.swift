import Foundation
import FirebaseCore

/// Firebase yalnızca GoogleService-Info.plist projeye eklenmişse etkinleşir.
/// Aksi halde uygulama çevrimdışı (botlarla) modda çalışmaya devam eder; çevrimiçi ekranlar hiç gösterilmez.
enum Backend {
    static var isConfigured = false
    /// True when the "Continue with Google" button can work: Firebase is set up AND the app registers
    /// Google's reversed-client-ID URL scheme. Without the scheme the Google SDK raises an exception when
    /// the button is tapped, so the button is simply not shown (see project.yml: GOOGLE_REVERSED_CLIENT_ID).
    static var isGoogleReady = false

    static func configureIfPossible() {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        isConfigured = true
        isGoogleReady = registersGoogleScheme()
    }

    private static func registersGoogleScheme() -> Bool {
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else { return false }
        let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true }
    }

    /// What went wrong at an online table, in words that help. Technical messages are never shown.
    static func explain(_ error: Error) -> String {
        (error as? RoomError)?.errorDescription ?? L("error.network")
    }
}
