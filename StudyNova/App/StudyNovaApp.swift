//
//  StudyNovaApp.swift
//  StudyNova
//
//  App entry point. Configures Firebase once, creates the shared
//  SessionStore and hands it to every screen through the environment.
//  Sprint 1 (project foundation)
//

import SwiftUI
import FirebaseCore

@main
struct StudyNovaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session = SessionStore()
    @AppStorage(AppSettings.themeKey) private var theme: AppTheme = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .preferredColorScheme(theme.colorScheme)
                .tint(.novaPrimary)
        }
    }
}

/// Firebase must be configured before any Firebase API is touched,
/// so it lives in the app delegate's launch callback.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        return true
    }
}
