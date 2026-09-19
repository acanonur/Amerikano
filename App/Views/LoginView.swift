import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @EnvironmentObject var auth: AuthService
    @State private var guestName = ""

    var body: some View {
        ZStack {
            Theme.felt.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Text("🃏").font(.system(size: 72))
                Text("Amerikano").font(.system(size: 42, weight: .heavy, design: .rounded)).foregroundStyle(Theme.gold)
                Text("Küt • Seri • Arabitiş").foregroundStyle(.white.opacity(0.7))
                Spacer()
                SignInWithAppleButton(.signIn, onRequest: auth.prepareApple, onCompletion: auth.handleApple)
                    .signInWithAppleButtonStyle(.white).frame(height: 50).clipShape(RoundedRectangle(cornerRadius: 12))
                Button { auth.signInWithGoogle() } label: {
                    HStack { Image(systemName: "g.circle.fill"); Text("Google ile devam et") }.frame(height: 30)
                }
                .buttonStyle(PrimaryButtonStyle(tint: .white))
                Divider().overlay(.white.opacity(0.3)).padding(.vertical, 4)
                TextField("Misafir adı", text: $guestName).textFieldStyle(.roundedBorder).foregroundStyle(.black)
                Button("Misafir olarak oyna (sadece botlarla)") { auth.continueAsGuest(name: guestName) }
                    .buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.25), text: .white))
                if auth.busy { ProgressView().tint(.white) }
            }
            .padding(24)
        }
        .alert("Giriş yapılamadı", isPresented: Binding(get: { auth.errorMessage != nil }, set: { if !$0 { auth.errorMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(auth.errorMessage ?? "") }
    }
}
