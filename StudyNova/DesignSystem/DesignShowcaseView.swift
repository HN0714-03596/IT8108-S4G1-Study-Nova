/*
IT8108-S4G1-Study-Nova/DesignSystem/DesignShowcaseView.swift
@author Habib Ahmed 202403596

Sprint (1)

Gallery of the system's design:
colours, type styles, buttons, text fields, the code field, cards, and avatars. 
*/


import SwiftUI

struct DesignShowcaseView: View {
    @AppStorage(AppSettings.themeKey) private var theme: AppTheme = .system
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var isLoading = false

    private let palette: [(String, Color)] = [
        ("Primary", .novaPrimary), ("Accent", .novaAccent), ("Success", .novaSuccess),
        ("Danger", .novaDanger), ("Warning", .novaWarning),
        ("PDF", .typePDF), ("Slides", .typeSlides), ("Summary", .typeSummary),
        ("Flashcards", .typeFlashcards), ("Quiz", .typeQuiz),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    Picker("Appearance", selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    SectionHeader(title: "Colours")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: Spacing.s)], spacing: Spacing.s) {
                        ForEach(palette, id: \.0) { name, color in
                            VStack(spacing: Spacing.xs) {
                                RoundedRectangle(cornerRadius: 12).fill(color).frame(height: 48)
                                Text(name).font(.caption)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    SectionHeader(title: "Type")
                    NovaCard {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            Text("Large Title").font(.largeTitle.bold())
                            Text("Title 2").font(.title2.bold())
                            Text("Headline").font(.headline)
                            Text("Body text scales with Dynamic Type.").font(.body)
                            Text("Footnote").font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    SectionHeader(title: "Buttons")
                    PrimaryButton(title: isLoading ? "Loading" : "Primary", isLoading: isLoading) {
                        isLoading = true
                        Task { try? await Task.sleep(for: .seconds(1.5)); isLoading = false }
                    }
                    SecondaryButton(title: "Secondary", systemImage: "square.and.arrow.up") {}

                    SectionHeader(title: "Text fields")
                    NovaTextField(label: "Email", text: $email, prompt: "name@student.polytechnic.bh",
                                  keyboard: .emailAddress, contentType: .emailAddress,
                                  error: email.isEmpty || email.contains("@") ? nil : "Enter a valid email.")
                    NovaTextField(label: "Password", text: $password, isSecure: true, contentType: .password)

                    SectionHeader(title: "6-digit code")
                    CodeEntryField(code: $code, autoFocus: false)
                        .frame(maxWidth: .infinity)

                    SectionHeader(title: "Cards and avatars", actionTitle: "See all") {}
                    NovaCard {
                        HStack(spacing: Spacing.m) {
                            AvatarView(name: "Habib Naser")
                            VStack(alignment: .leading) {
                                Text("Habib Naser").font(.headline)
                                Text("IT8108 Mobile Programming").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(Spacing.l)
                .readableWidth()
            }
            .background(Color.novaBackground)
            .navigationTitle("Design System")
        }
    }
}

#Preview { DesignShowcaseView() }
