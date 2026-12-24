//
//  HomeView.swift
//  StudyNova
//
//  Home dashboard (design doc Feature 4): greeting, quick actions
//  (Upload File / Generate), Uploaded Materials, Generated Materials and
//  My Groups. All lists update live from Firestore. On iPad the
//  sections flow into an adaptive grid.
//  Sprint 6 (home + navigation)
//

import SwiftUI
internal import FirebaseFirestoreInternal

enum HomeRoute: Hashable {
    case upload, generate([String]), generated(GeneratedMaterial), material(StudyMaterial), allMaterials, allGenerated, planner, focus
}

@MainActor
@Observable
final class HomeViewModel {
    var materials: [StudyMaterial] = []
    var generated: [GeneratedMaterial] = []
    var groups: [StudyGroup] = []
    var events: [StudyEvent] = []
    var errorMessage: String?

    func listen() async {
        // Four live queries running side by side; each ends when the view goes away.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.listenMaterials() }
            group.addTask { await self.listenGenerated() }
            group.addTask { await self.listenGroups() }
            group.addTask { await self.listenEvents() }
        }
    }

    var nextEvents: [StudyEvent] { Array(PlannerCalendar.upcoming(events).prefix(3)) }

    // Reads Firestore directly (FS.listen) so Home works on its own,
    // before the upload and group services exist.
    private func listenMaterials() async {
        do {
            let query = FS.materials(try FS.uid).order(by: "createdAt", descending: true)
            for try await items in FS.listen(query, as: StudyMaterial.self) { materials = items }
        } catch { errorMessage = error.localizedDescription }
    }
    private func listenGenerated() async {
        do {
            let query = FS.generated(try FS.uid).order(by: "createdAt", descending: true)
            for try await items in FS.listen(query, as: GeneratedMaterial.self) { generated = items }
        } catch { errorMessage = error.localizedDescription }
    }
    private func listenGroups() async {
        do {
            let query = FS.groups.whereField("memberIds", arrayContains: try FS.uid)
            for try await items in FS.listen(query, as: StudyGroup.self) { groups = items }
        } catch { errorMessage = error.localizedDescription }
    }
    private func listenEvents() async {
        do {
            for try await items in try PlannerService().eventsStream() {
                events = items
                await ReminderService.sync(items)
            }
        } catch { errorMessage = error.localizedDescription }
    }
}

struct HomeView: View {
    @Binding var selectedTab: AppTab
    @Environment(SessionStore.self) private var session
    @State private var vm = HomeViewModel()
    @State private var path: [HomeRoute] = []

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    header
                    quickActions
                    plannerSection
                    uploadedSection
                    generatedSection
                    groupsSection
                }
                .padding(Spacing.m)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(Color.novaBackground)
            .navigationTitle("Home")
            .toolbarTitleDisplayMode(.inline)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .upload: UploadView()
                case .material(let m): MaterialPreviewView(material: m)
                case .allMaterials: ManageFilesView()
                case .generate(let ids): GenerateView(preselected: Set(ids))
                case .generated(let item): GeneratedMaterialView(item: item)
                case .allGenerated: GeneratedListView(items: vm.generated)
                case .planner: PlannerView()
                case .focus: FocusTimerView(course: nil)
                }
            }
            .task { await vm.listen() }
            // Finishes a focus session that ended while the app was closed.
            .onAppear { FocusTimer.shared.refresh() }
            .errorAlert($vm.errorMessage)
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.m) {
            AvatarView(name: session.user?.name ?? "", size: 48)
            VStack(alignment: .leading) {
                Text(greeting).font(.subheadline).foregroundStyle(.secondary)
                Text(session.user?.name ?? "").font(.title2.bold())
            }
            Spacer()
            if let streak = session.user?.streak, streak > 0 {
                Label("\(streak)", systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("\(streak) day streak")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var focusSubtitle: String {
        switch FocusTimer.shared.state.status {
        case .idle: "Study timer"
        case .running: "Timer running"
        case .paused: "Timer paused"
        }
    }

    private var quickActions: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible())], spacing: Spacing.m) {
            QuickActionCard(title: "Upload File", subtitle: "PDF, slides, docs", icon: "arrow.up.doc.fill", color: .novaPrimary) {
                path.append(.upload)
            }
            QuickActionCard(title: "Generate", subtitle: "Summaries & quizzes", icon: "wand.and.stars", color: .novaAccent) {
                path.append(.generate([]))
            }
            QuickActionCard(title: "Focus", subtitle: focusSubtitle, icon: "timer", color: .novaSuccess) {
                path.append(.focus)
            }
            QuickActionCard(title: "Planner", subtitle: "Exams & reminders", icon: "calendar", color: .novaWarning) {
                path.append(.planner)
            }
        }
    }

    private var plannerSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Up Next", actionTitle: "Open planner") { path.append(.planner) }
            if vm.nextEvents.isEmpty {
                Button { path.append(.planner) } label: {
                    EmptyRow(text: "Plan your exams and study sessions, and get reminders.", icon: "calendar.badge.plus")
                }
                .buttonStyle(.plain)
            } else {
                ForEach(vm.nextEvents) { event in
                    Button { path.append(.planner) } label: { NextEventCard(event: event) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var uploadedSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Uploaded Materials", actionTitle: vm.materials.isEmpty ? nil : "See all") {
                path.append(.allMaterials)
            }
            if vm.materials.isEmpty {
                EmptyRow(text: "No files yet. Upload your first lecture to get started.", icon: "tray")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.m) {
                        ForEach(vm.materials.prefix(10)) { material in
                            Button { path.append(.material(material)) } label: {
                                FileTile(name: material.name, icon: material.kind.icon, color: material.kind.color, detail: material.sizeText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var generatedSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Generated Materials", actionTitle: vm.generated.isEmpty ? nil : "See all") {
                path.append(.allGenerated)
            }
            if vm.generated.isEmpty {
                EmptyRow(text: "Generate a summary, flashcards or a quiz from your files.", icon: "sparkles")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.m) {
                        ForEach(vm.generated.prefix(10)) { item in
                            Button { path.append(.generated(item)) } label: {
                                FileTile(name: item.title, icon: item.type.icon, color: item.type.color, detail: item.type.title)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var groupsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "My Groups", actionTitle: "See all") { selectedTab = .groups }
            if vm.groups.isEmpty {
                EmptyRow(text: "Join a group with a 6-digit code or QR code from your tutor.", icon: "person.3")
            } else {
                ForEach(vm.groups.prefix(3)) { group in
                    Button { selectedTab = .groups } label: { GroupRow(group: group) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Small reusable pieces used across Home, Groups and Profile

struct QuickActionCard: View {
    let title: String, subtitle: String, icon: String, color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: icon).font(.title2).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(color.gradient, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity)
            .background(Color.novaCard, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityHint(subtitle)
    }
}

struct FileTile: View {
    let name: String, icon: String, color: Color, detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(color.opacity(0.12), in: .rect(cornerRadius: 12))
            Text(name).font(.subheadline.weight(.medium)).lineLimit(2)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 130)
        .padding(Spacing.s)
        .background(Color.novaCard, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct EmptyRow: View {
    let text: String, icon: String
    var body: some View {
        NovaCard {
            Label(text, systemImage: icon).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct NextEventCard: View {
    let event: StudyEvent
    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: event.kind.icon).font(.title3).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(event.kind.color.gradient, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.headline).lineLimit(1)
                Text(event.startsAt.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(event.startsAt.formatted(.relative(presentation: .named)))
                .font(.caption.weight(.semibold)).foregroundStyle(event.kind.color)
        }
        .padding(Spacing.m)
        .background(Color.novaCard, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct GroupRow: View {
    let group: StudyGroup
    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(String(group.courseCode.prefix(2)))
                .font(.headline).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.novaPrimary.gradient, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(group.courseCode) \(group.name)").font(.headline).lineLimit(1)
                Text("\(group.ownerName) · \(group.memberCount) members").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(Spacing.m)
        .background(Color.novaCard, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
