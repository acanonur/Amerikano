import SwiftUI

@main
struct AmerikanoApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var settings: AppSettings

    init() {
        Backend.configureIfPossible()
        _auth = StateObject(wrappedValue: AuthService())
        _settings = StateObject(wrappedValue: AppSettings.shared)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(settings)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(.light)
                .tint(Theme.primary)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        if auth.user == nil { LoginView() } else { HomeView() }
    }
}
