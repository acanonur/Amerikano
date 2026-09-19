import Foundation
import FirebaseCore

/// Firebase yalnızca GoogleService-Info.plist projeye eklenmişse etkinleşir.
/// Aksi halde uygulama çevrimdışı (botlarla) modda çalışmaya devam eder.
enum Backend {
    static var isConfigured = false

    static func configureIfPossible() {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        isConfigured = true
    }
}
