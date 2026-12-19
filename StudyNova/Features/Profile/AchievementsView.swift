//
//  AchievementsView.swift
//  StudyNova
//
//  Day streak and the trophy grid (trophies are awarded by the server
//  when quizzes are saved, see backend account.ts onAttemptCreated).
//  Sprint 15 (history, trophies and streaks)
//

import SwiftUI

struct AchievementsView: View {
    @Environment(SessionStore.self) private var session
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack(spacing: Spacing.m) {
                    StatTile(value: "\(session.user?.streak ?? 0)", label: "Day streak 🔥")
                    StatTile(value: "\(session.user?.trophyIDs.count ?? 0)/\(Trophy.all.count)", label: "Trophies")
                }
                Text("Trophies").font(.headline)
                TrophyGrid(earnedIds: Set(session.user?.trophyIDs ?? []))
            }
            .padding(Spacing.l)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Achievements")
    }
}
