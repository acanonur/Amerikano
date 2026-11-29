import Foundation

/// Public web pages that the App Store requires (privacy policy and support).
///
/// They are served by GitHub Pages from the `docs/` folder (see docs/RELEASE.md, "Web pages").
/// To host them on another domain, change the two URLs here AND the matching fields in App Store Connect.
enum AppLinks {
    static let privacyPolicy = URL(string: "https://acanonur.github.io/Amerikano/privacy.html")!
    static let support = URL(string: "https://acanonur.github.io/Amerikano/support.html")!
}
