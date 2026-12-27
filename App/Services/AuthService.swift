import Foundation
import SwiftUI
import AuthenticationServices
import AmerikanoCore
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
    var initial: String { String(name.prefix(1)).uppercased(with: L10n.locale) }
}

@MainActor
final class AuthService: ObservableObject {
    @Published private(set) var user: AppUser?
    @Published var errorMessage: String?
    @Published var busy = false
    /// Account deletion (App Store guideline 5.1.1(v)): progress and the last error, shown by `AccountDeletionView`.
    @Published var deleting = false
    @Published var deletionError: String?

    private var currentNonce: String?
    private var handle: AuthStateDidChangeListenerHandle?
    private let guestKey = "guestUser"
    private let nameKey = "displayNameOverride"

    init() {
        if Backend.isConfigured {
            apply(Auth.auth().currentUser)                         // at once: the sign-in screen must not flash up at every start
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
        // The name she chose stays, also the one she typed as a guest. Otherwise only the first name of the account:
        // her family name, or a piece of her email address, is nobody's business at a table of strangers.
        let typed = user.flatMap { $0.isGuest && $0.name != L("common.guest") ? $0.name : nil }
        let override = UserDefaults.standard.string(forKey: nameKey + fb.uid) ?? typed
        if let typed, override == typed { UserDefaults.standard.set(typed, forKey: nameKey + fb.uid) }
        let name = Self.cleanName(override ?? NameRules.firstName(fb.displayName ?? ""))
        user = AppUser(uid: fb.uid, name: name.isEmpty ? L("common.player") : name, email: fb.email, provider: provider)
    }

    /// Names are shown to other players: drop control characters, trim, and keep them short enough for the UI.
    nonisolated static func cleanName(_ raw: String) -> String {
        var cleaned = ""
        cleaned.unicodeScalars.append(contentsOf: raw.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        })
        var s = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count > 24 { s = String(s.prefix(24)).trimmingCharacters(in: .whitespacesAndNewlines) }
        return s
    }

    // MARK: Misafir

    func continueAsGuest(name: String) {
        let n = Self.cleanName(name)
        let g = AppUser(uid: "guest-" + UUID().uuidString, name: n.isEmpty ? L("common.guest") : n, email: nil, provider: .guest)
        user = g
        if let data = try? JSONEncoder().encode(g) { UserDefaults.standard.set(data, forKey: guestKey) }
    }

    func rename(_ newName: String) {
        guard var u = user else { return }
        let n = Self.cleanName(newName)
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
            if (error as? ASAuthorizationError)?.code != .canceled { errorMessage = L("error.signIn") }
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8),
                  let nonce = currentNonce else { errorMessage = L("error.appleIncomplete"); return }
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
                } catch { errorMessage = L("error.signIn") }
            }
        }
    }

    // MARK: Google

    func signInWithGoogle() {
        guard Backend.isGoogleReady, let clientID = FirebaseApp.app()?.options.clientID else {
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
                if (error as NSError).code != GIDSignInError.canceled.rawValue { errorMessage = L("error.signIn") }
            }
        }
    }

    func signOut() {
        if Backend.isConfigured { try? Auth.auth().signOut() }
        GIDSignIn.sharedInstance.signOut()
        UserDefaults.standard.removeObject(forKey: guestKey)
        user = nil
    }

    // MARK: Hesabı silme (App Store 5.1.1(v))
    //
    // Firebase only deletes an account after a fresh sign-in, and Apple requires the Sign in with Apple token
    // to be revoked when the account is deleted. So deletion always starts with the person confirming who they
    // are again (Apple button or Google sign-in) and then runs: re-authenticate → delete online data →
    // revoke Apple token → delete the Firebase user → erase local data.

    /// Apple: called with the result of the (second) Apple sheet shown by `AccountDeletionView`.
    func deleteAccountWithApple(_ result: Result<ASAuthorization, Error>) {
        guard Backend.isConfigured else { deletionError = Self.notConfigured; return }
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { deletionError = L("error.delete") }
        case .success(let authorization):
            guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8),
                  let codeData = cred.authorizationCode, let code = String(data: codeData, encoding: .utf8),
                  let nonce = currentNonce else { deletionError = L("error.appleIncomplete"); return }
            let credential = OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: nil)
            deleting = true
            Task { await runDeletion(reauthenticateWith: credential, appleAuthorizationCode: code, disconnectGoogle: false) }
        }
    }

    /// Google: signs in again, then deletes.
    func deleteAccountWithGoogle() {
        guard Backend.isGoogleReady, let clientID = FirebaseApp.app()?.options.clientID else {
            deletionError = Self.notConfigured; return
        }
        guard let vc = Self.topViewController() else { return }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        deleting = true
        Task {
            do {
                let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: vc)
                guard let idToken = result.user.idToken?.tokenString else { throw URLError(.badServerResponse) }
                let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                               accessToken: result.user.accessToken.tokenString)
                await runDeletion(reauthenticateWith: credential, appleAuthorizationCode: nil, disconnectGoogle: true)
            } catch {
                deleting = false
                if (error as NSError).code != GIDSignInError.canceled.rawValue { deletionError = L("error.delete") }
            }
        }
    }

    private func runDeletion(reauthenticateWith credential: AuthCredential,
                             appleAuthorizationCode: String?, disconnectGoogle: Bool) async {
        defer { deleting = false }
        guard let fbUser = Auth.auth().currentUser else { deletionError = Self.notConfigured; return }
        let uid = fbUser.uid
        do {
            _ = try await fbUser.reauthenticate(with: credential)
            // Online data first: the security rules need the signed-in account to allow these deletes.
            await RoomService().deleteUserData(uid: uid)
            if let code = appleAuthorizationCode {
                // Best effort: Firebase can only revoke the Apple token once the Apple key (Team ID, Key ID,
                // private key) is entered in the Firebase console (docs/RELEASE.md, "Firebase"). Whether or not it
                // works, the account itself is always deleted, so deletion can never get stuck on this step.
                try? await Auth.auth().revokeToken(withAuthorizationCode: code)
            }
            try await fbUser.delete()
            if disconnectGoogle { try? await GIDSignIn.sharedInstance.disconnect() }
            eraseLocalData(uid: uid)
            user = nil
        } catch {
            deletionError = L("error.delete")
        }
    }

    /// Everything this phone keeps about the account (the name override, the guest profile, the blocked people and the games).
    private func eraseLocalData(uid: String) {
        UserDefaults.standard.removeObject(forKey: nameKey + uid)
        UserDefaults.standard.removeObject(forKey: guestKey)
        Blocked.clear()
        GameStore.shared.clear()
        TableMemory.phone.forget()
    }

    #if DEBUG
    /// Screenshot helper (App/Debug/ScreenshotMode.swift): pretends an Apple account is signed in so the account
    /// screens can be shown without Firebase. Does not exist in Release builds.
    func debugSignInForScreenshots(name: String) {
        user = AppUser(uid: "debug-apple", name: name, email: nil, provider: .apple)
    }
    #endif

    static var notConfigured: String { L("error.notConfigured") }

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
