#if DEBUG
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

/// An online table without any real account (UITests/PlaysTogetherTests.swift). Started with `-together Anna`,
/// the app talks to Google's emulator of Firebase on this computer instead of to Google's servers, and signs in there by itself
/// as Anna. Everything else is the app as it is. The same for Android is in android/app/src/together.
enum Together {
    static func start() {
        guard let name = UserDefaults.standard.string(forKey: "together") else { return }
        let options = FirebaseOptions(googleAppID: "1:123456789012:ios:0123456789abcdef", gcmSenderID: "123456789012")
        options.projectID = "demo-amerikano"
        options.apiKey = "A-key-that-only-the-emulator-can-accept"
        FirebaseApp.configure(options: options)
        Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9099)
        let settings = Firestore.firestore().settings
        settings.host = "127.0.0.1:8080"
        settings.isSSLEnabled = false                           // `useEmulator` changes only the address
        Firestore.firestore().settings = settings
        Backend.isConfigured = true
        guard Auth.auth().currentUser == nil else { return }
        // The emulator takes the contents of a Google sign-in as they are.
        let google = #"{"sub": "\#(name)", "email": "\#(name)@example.com", "email_verified": true, "name": "\#(name) Familyname"}"#
        Auth.auth().signIn(with: GoogleAuthProvider.credential(withIDToken: google, accessToken: "none")) { _, error in
            if let error { NSLog("Together: not signed in: %@", String(describing: error)) }
        }
    }
}
#endif
