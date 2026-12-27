import SwiftUI
import UIKit

@main
struct AmerikanoApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var settings: AppSettings

    init() {
        Theme.unit = UIDevice.current.userInterfaceIdiom == .pad ? 1.3 : 1
        SecondTap.start()
        #if DEBUG
        ScreenshotMode.resetDefaults()   // Debug builds only; see App/Debug/ScreenshotMode.swift
        WhatIsRead.start()
        #endif
        Backend.configureIfPossible()
        #if DEBUG
        Together.start()
        #endif
        let authService = AuthService()
        _auth = StateObject(wrappedValue: authService)
        _settings = StateObject(wrappedValue: AppSettings.shared)
        #if DEBUG
        ScreenshotMode.configure(auth: authService, settings: AppSettings.shared)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(settings)
                .environment(\.locale, settings.locale)
                .tint(Theme.primary)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    var body: some View {
        #if DEBUG
        if let screen = ScreenshotMode.screen, let content = ScreenshotMode.content(for: screen) {
            content
        } else {
            normal
        }
        #else
        normal
        #endif
    }

    @ViewBuilder private var normal: some View {
        Group { if auth.user == nil { LoginView() } else { HomeView() } }
            .preferredColorScheme(.light)
    }
}
