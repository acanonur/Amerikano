import SwiftUI
import AuthenticationServices

/// "Hesabı sil" (App Store guideline 5.1.1(v)).
///
/// Two deliberate steps, in the app's usual style (big words, one thing to tap at a time):
/// 1. she confirms the decision in a dialog that says what is deleted;
/// 2. she proves who she is again with Apple or Google, which Firebase requires before it deletes an account.
/// The account is deleted as soon as step 2 succeeds, and the app returns to the sign-in screen by itself.
struct AccountDeletionView: View {
    @EnvironmentObject var auth: AuthService
    let onClose: () -> Void

    @State private var asking = false
    @State private var confirmed: Bool

    /// `startConfirmed` only exists so the screenshot tool can show the second step directly.
    init(onClose: @escaping () -> Void, startConfirmed: Bool = false) {
        self.onClose = onClose
        _confirmed = State(initialValue: startConfirmed)
    }

    var body: some View {
        ShellScreen(title: L("account.delete"), onBack: auth.deleting ? nil : onClose) {
            ShellSection(title: L("account.deleteTitle")) {
                Text(L("account.deleteBody"))
                    .font(Theme.body)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if auth.deleting {
                HStack(spacing: Theme.M.m) {
                    ProgressView()
                    Text(L("account.deleting")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                }
                .padding(Theme.M.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelBackground()
            } else if confirmed {
                verifyStep
            } else {
                Button { asking = true } label: { Text(L("account.delete")) }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
            }
        }
        .confirmationDialog(L("account.deleteTitle"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("account.deleteConfirm"), role: .destructive) { confirmed = true }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("account.deleteBody"))
        }
        .alert(L("account.failedTitle"),
               isPresented: Binding(get: { auth.deletionError != nil }, set: { if !$0 { auth.deletionError = nil } })) {
            Button(L("common.ok"), role: .cancel) {}
        } message: {
            Text(auth.deletionError ?? "")
        }
    }

    /// Step 2: Apple accounts see the Apple button, Google accounts a Google button.
    private var verifyStep: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            if auth.user?.provider == .apple {
                Text(L("account.verifyApple"))
                    .font(Theme.bodyStrong)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                SignInWithAppleButton(.continue, onRequest: auth.prepareApple, onCompletion: auth.deleteAccountWithApple)
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: Theme.M.buttonPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))
            } else {
                Text(L("account.verifyGoogle"))
                    .font(Theme.bodyStrong)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button { auth.deleteAccountWithGoogle() } label: { Text(L("account.verifyGoogleButton")) }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
            }
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground()
    }
}
