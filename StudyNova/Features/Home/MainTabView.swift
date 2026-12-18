//
//  MainTabView.swift
//  StudyNova
//
//  App navigation for signed-in users. Uses the iOS 18+ Tab API with
//  .sidebarAdaptable: a tab bar on iPhone and a sidebar on iPad (the
//  HIG-recommended pattern for apps that run on both).
//  Tabs: Home, Groups, AI Chat, Quizzes, Profile.
//  Sprint 6 (home + navigation); each later sprint adds its tab.
//

import SwiftUI

enum AppTab: Hashable { case home, groups, chat, quizzes, profile }

struct MainTabView: View {
    @Environment(SessionStore.self) private var session
    @State private var selection: AppTab = .home
    @State private var pendingGroupCode: String?

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeView(selectedTab: $selection)
            }
            Tab("Groups", systemImage: "person.3.fill", value: AppTab.groups) {
                GroupsView(pendingCode: $pendingGroupCode)
            }
            Tab("AI Chat", systemImage: "sparkles", value: AppTab.chat) {
                ChatListView()
            }
            Tab("Quizzes", systemImage: "checklist", value: AppTab.quizzes) {
                QuizzesView()
            }
            // Simple account screen until the full Profile arrives in Sprint 16.
            Tab("Account", systemImage: "person.crop.circle.fill", value: AppTab.profile) {
                SignedInView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // studynova://join?code=123456 from a scanned group QR code
        .onOpenURL { url in
            guard url.scheme == "studynova",
                  let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "code" })?.value else { return }
            pendingGroupCode = code
            selection = .groups
        }
    }
}
