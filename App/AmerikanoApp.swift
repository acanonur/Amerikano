import SwiftUI

@main
struct AmerikanoApp: App {
    @StateObject private var auth: AuthService

    init() {
        Backend.configureIfPossible()
        _auth = StateObject(wrappedValue: AuthService())
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(auth).preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var auth: AuthService
    var body: some View {
        if auth.user == nil { LoginView() } else { HomeView() }
    }
}
