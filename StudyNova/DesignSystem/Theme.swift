/*
IT8108-S4G1-Study-Nova/DesignSystem/Theme.swift
@author Habib Ahmed 202403596

Sprint (1)

Contains the colours and spacing similar to the Figma prototype.
Colors adapt to light and dark mode.
System Dynamic Type styles for text so it scales with the user's text setting.
*/
import SwiftUI
import UIKit

extension Color {
    // Adaptive colour that switches automatically for light and dark mode.
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    static let novaPrimary   = adaptive(light: UIColor(red: 0.13, green: 0.47, blue: 0.82, alpha: 1),
                                        dark:  UIColor(red: 0.35, green: 0.64, blue: 0.98, alpha: 1))
    static let novaAccent    = adaptive(light: UIColor(red: 0.42, green: 0.36, blue: 0.90, alpha: 1),
                                        dark:  UIColor(red: 0.60, green: 0.55, blue: 1.00, alpha: 1))
    static let novaSuccess   = Color(.systemGreen)
    static let novaDanger    = Color(.systemRed)
    static let novaWarning   = Color(.systemOrange)
    static let novaCard      = Color(.secondarySystemGroupedBackground)
    static let novaBackground = Color(.systemGroupedBackground)

    // Material type colors (pdf / slides / summary / flashcards / quiz)
    static let typePDF        = Color(.systemRed)
    static let typeSlides     = Color(.systemOrange)
    static let typeSummary    = Color(.systemPurple)
    static let typeFlashcards = Color(.systemTeal)
    static let typeQuiz       = Color(.systemBlue)

    // Quiz answer tiles (shape + color)
    static let answerColors: [Color] = [.red, .blue, .orange, .green]
}

enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    // Apple's minimum touch target.
    static let minTap: CGFloat = 44
    // Readable width for forms on iPad so text fields don't stretch edge to edge.
    static let formMaxWidth: CGFloat = 520
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum AppSettings {
    static let themeKey = "appTheme"
}
