import Foundation
import SwiftUI
import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import GoogleSignIn

enum AuthProvider: String, Codable { case apple, google, guest }

struct AppUser: Codable, Equatable, Identifiable {
    var uid: String
    var name: String
    var email: String?
    var provider: AuthProvider
    var id: String { uid }
    var isGuest: Bool { provider == .guest }
    var initial: String { String(name.prefix(1)).uppercased() }
}

@MainActor
final class AuthService: ObservableObject {
    @Published private(set) var user: AppUser?
    @Published var errorMessage: String?
    @Published var busy = false

    private var currentNonce: String?
    private var handle: AuthStateDidChangeListenerHandle?
    private let guestKey = "guestUser"
    private let nameKey = "displayNameOverride"

    init() {
        if Backend.isConfigured {
            handle = Auth.auth().addStateDidChangeListener { [weak self] _, fbUser in
                Task { @MainActor in self?.apply(fbUser) }
            }
        }
        if user == nil, let data = UserDefaults.standard.data(forKey: guestKey),
           let g = try? JSONDecoder().decode(AppUser.self, from: data) { user = g }
    }

    private func apply(_ fb: FirebaseAuth.User?) {
        guard let fb else {
            if user?.isGuest == false { user = nil }
            return
        }
        let provider: AuthProvider = fb.providerData.contains { $0.providerID == "apple.com" } ? .apple : .google
        let override = UserDefaults.standard.string(forKey: nameKey + fb.uid)
        user = AppUser(uid: fb.uid,
                       name: override ?? fb.displayName ?? fb.email?.components(separatedBy: "@").first ?? "Oyuncu",
                       email: fb.email, provider: provider)
    }

    // MARK: Misafir

    func continueAsGuest(name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        let g = AppUser(uid: "guest-" + UUID().uuidString, name: n.isEmpty ? "Misafir" : n, email: nil, provider: .guest)
        user = g
        if let data = try? JSONEncoder().encode(g) { UserDefaults.standard.set(data, forKey: guestKey) }
    }

    func rename(_ newName: String) {
        guard var u = user else { return }
        let n = newName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        u.name = n
        user = u
        if u.isGuest, let data = try? JSONEncoder().encode(u) { UserDefaults.standard.set(data, forKey: guestKey) }
        else { UserDefaults.standard.set(n, forKey: nameKey + u.uid) }
    }

    // MARK: Apple

    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonce()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    func handleApple(_ result: Result<ASAuthorization, Error>) {
        guard Backend.isConfigured else { errorMessage = Self.notConfigured; return }
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { errorMessage = error.localizedDescription }
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8),
                  let nonce = currentNonce else { errorMessage = "Apple girişi tamamlanamadı."; return }
            busy = true
            let fbCred = OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: cred.fullName)
            Task {
                defer { busy = false }
                do {
                    let res = try await Auth.auth().signIn(with: fbCred)
                    // Apple adı sadece ilk girişte gelir; profile yaz.
                    if res.user.displayName == nil, let n = cred.fullName?.givenName {
                        let change = res.user.createProfileChangeRequest()
                        change.displayName = n
                        try? await change.commitChanges()
                        apply(Auth.auth().currentUser)
                    }
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }

    // MARK: Google

    func signInWithGoogle() {
        guard Backend.isConfigured, let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = Self.notConfigured; return
        }
        guard let vc = Self.topViewController() else { return }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: vc)
                guard let idToken = result.user.idToken?.tokenString else { throw URLError(.badServerResponse) }
                let cred = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
                _ = try await Auth.auth().signIn(with: cred)
            } catch {
                if (error as NSError).code != GIDSignInError.canceled.rawValue { errorMessage = error.localizedDescription }
            }
        }
    }

    func signOut() {
        if Backend.isConfigured { try? Auth.auth().signOut() }
        GIDSignIn.sharedInstance.signOut()
        UserDefaults.standard.removeObject(forKey: guestKey)
        user = nil
    }

    static let notConfigured = "Online giriş henüz yapılandırılmadı. GoogleService-Info.plist dosyasını App klasörüne ekleyin (README'ye bakın)."

    // MARK: Yardımcılar

    private static func randomNonce(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in chars.randomElement()! })
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.keyWindow?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}
