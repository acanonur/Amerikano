import Foundation

/// Public web pages that the stores require (terms of use, privacy policy and support).
///
/// They are served by GitHub Pages from the `docs/` folder (see docs/RELEASE.md, "Web pages").
/// To host them on another domain, change the URLs here and in the Android app (screens/Parts.kt), AND the matching
/// fields in App Store Connect and Play Console.
enum AppLinks {
    static let terms = URL(string: "https://acanonur.github.io/Amerikano/terms.html")!
    static let privacyPolicy = URL(string: "https://acanonur.github.io/Amerikano/privacy.html")!
    static let support = URL(string: "https://acanonur.github.io/Amerikano/support.html")!
}
