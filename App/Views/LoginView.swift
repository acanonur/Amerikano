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
                        LogoView(size: pt(160)).tight()
                        Text(L("app.name")).font(Theme.display(40)).foregroundStyle(Theme.primary)
                        Text(L("app.subtitle")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                        Text(L("app.tagline")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, Theme.M.l)
                    .padding(.bottom, Theme.M.s)
                    .accessibilityElement(children: .combine)

                    VStack(spacing: Theme.M.m) {
                        // Online sign-in is only offered when the build has a Firebase configuration; otherwise
                        // the buttons would lead nowhere (see Backend.swift).
                        if Backend.isConfigured {
                            SignInButtons()

                            HStack(spacing: Theme.M.m) {
                                Rectangle().fill(Theme.line).frame(height: 2)
                                Text(L("login.or")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                                Rectangle().fill(Theme.line).frame(height: 2)
                            }
                            .accessibilityHidden(true)
                        }

                        NameField(name: $guestName)

                        Button { auth.continueAsGuest(name: guestName) } label: { Text(L("login.guest")) }
                            .buttonStyle(QuietButtonStyle())

                        Text(L("login.guestNote"))
                            .font(Theme.body)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        TermsNote().padding(.top, Theme.M.s)
                    }
                }
                .padding(.horizontal, Theme.M.gutter)
                .padding(.bottom, Theme.M.xl)
                .frame(maxWidth: pt(520))
                .frame(maxWidth: .infinity)
            }
        }
        .signInErrors(auth)
    }
}

/// Where she types her name: large letters, a clear frame.
struct NameField: View {
    @Binding var name: String
    /// Ready to type as soon as it is shown.
    var asksAtOnce = false
    @FocusState private var typing: Bool

    var body: some View {
        TextField(L("login.namePlaceholder"), text: $name, prompt: Text(L("login.namePlaceholder")).foregroundColor(Theme.inkSoft))
            .font(Theme.body)
            .foregroundStyle(Theme.ink)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .focused($typing)
            .padding(.horizontal, Theme.M.l)
            .frame(minHeight: Theme.M.buttonSecondary)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                .strokeBorder(Theme.ink, lineWidth: 2))
            .onAppear { if asksAtOnce { typing = true } }
    }
}

/// "Continue with Apple" and "Continue with Google": on the first screen, and wherever a guest wants to play online.
struct SignInButtons: View {
    @EnvironmentObject var auth: AuthService

    var body: some View {
        SignInWithAppleButton(.continue, onRequest: auth.prepareApple, onCompletion: auth.handleApple)
            .signInWithAppleButtonStyle(.black)
            .frame(height: Theme.M.buttonPrimary)
            .clipShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))

        if Backend.isGoogleReady {
            Button { auth.signInWithGoogle() } label: {
                HStack(spacing: Theme.M.m) {
                    Image(decorative: "GoogleG").resizable().frame(width: pt(28), height: pt(28))
                    Text(L("login.google")).lineLimit(1)
                }
            }
            .buttonStyle(GoogleButtonStyle())
        }

        if auth.busy {
            HStack(spacing: Theme.M.s) {
                ProgressView()
                Text(L("common.loading")).font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

extension View {
    @MainActor func signInErrors(_ auth: AuthService) -> some View {
        message(L("login.errorTitle"), auth.errorMessage,
                isPresented: Binding(get: { auth.errorMessage != nil }, set: { if !$0 { auth.errorMessage = nil } }))
    }
}

/// The terms are accepted before signing in: both stores ask for that when strangers meet. It stands next to every sign-in button.
struct TermsNote: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            Text(L("login.terms"))
                .font(Theme.label)
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.M.xl) { legalLinks }
                VStack(spacing: 0) { legalLinks }
            }
        }
    }

    @ViewBuilder
    private var legalLinks: some View {
        link(L("settings.terms"), AppLinks.terms)
        link(L("settings.privacy"), AppLinks.privacyPolicy)
    }

    private func link(_ title: String, _ url: URL) -> some View {
        Button { openURL(url) } label: { Text(title).underline().lineLimit(1).frame(minHeight: Theme.M.minTap).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .font(Theme.label)
            .foregroundStyle(Theme.primary)
    }
}
