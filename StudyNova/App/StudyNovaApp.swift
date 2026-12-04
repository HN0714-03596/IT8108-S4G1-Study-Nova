/*  
IT8108-S4G1-Study-Nova/App/StudyNovaApp.swift
@author Habib Ahmed 202403596

Sprint (1)

App's @main and start point.
Configure Firebase once and create shared SessionStore.
*/


import SwiftUI
import FirebaseCore

@main
struct StudyNovaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppSettings.themeKey) private var theme: AppTheme = .system

    var body: some Scene {
        WindowGroup {
            DesignShowcaseView()
                .preferredColorScheme(theme.colorScheme)
                .tint(.novaPrimary)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        return true
    }
}
