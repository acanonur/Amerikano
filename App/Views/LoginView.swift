import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    @State private var guestName = ""

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: Theme.M.l) {
                    VStack(spacing: Theme.M.s) {
                        LogoView(size: 160)
                        Text(L("app.name")).font(Theme.display(40)).foregroundStyle(Theme.primary)
                        Text(L("app.subtitle")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                        Text(L("app.tagline")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, Theme.M.l)
                    .accessibilityElement(children: .combine)

                    VStack(spacing: Theme.M.m) {
                        SignInWithAppleButton(.continue, onRequest: auth.prepareApple, onCompletion: auth.handleApple)
                            .signInWithAppleButtonStyle(.black)
                            .frame(height: Theme.M.buttonPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))

                        Button { auth.signInWithGoogle() } label: { Text(L("login.google")) }
                            .buttonStyle(SecondaryButtonStyle())

                        HStack(spacing: Theme.M.m) {
                            Rectangle().fill(Theme.line).frame(height: 2)
                            Text(L("login.or")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                            Rectangle().fill(Theme.line).frame(height: 2)
                        }
                        .accessibilityHidden(true)

                        TextField(L("login.namePlaceholder"), text: $guestName)
                            .font(Theme.body)
                            .foregroundStyle(Theme.ink)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .padding(.horizontal, Theme.M.l)
                            .frame(minHeight: Theme.M.buttonSecondary)
                            .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                                .strokeBorder(Theme.ink, lineWidth: 2))

                        Button { auth.continueAsGuest(name: guestName) } label: { Text(L("login.guest")) }
                            .buttonStyle(QuietButtonStyle())

                        Text(L("login.guestNote"))
                            .font(Theme.body)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        if auth.busy {
                            HStack(spacing: Theme.M.s) {
                                ProgressView()
                                Text(L("common.loading")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.M.gutter)
                .padding(.bottom, Theme.M.xl)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
        .alert(L("login.errorTitle"),
               isPresented: Binding(get: { auth.errorMessage != nil }, set: { if !$0 { auth.errorMessage = nil } })) {
            Button(L("common.ok"), role: .cancel) {}
        } message: { Text(auth.errorMessage ?? "") }
    }
}
