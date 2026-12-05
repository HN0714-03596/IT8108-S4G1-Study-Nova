//
//  Validators.swift
//  StudyNova
//
//  Input checks shared by register, log in, forgot password and edit
//  profile. Pure functions, so they are covered by unit tests.
//  Sprint 3
//

import Foundation

enum Validators {
    static func isValidEmail(_ email: String) -> Bool {
        let pattern = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return email.trimmed.range(of: pattern, options: .regularExpression) != nil
    }

    /// At least 8 characters, one letter and one number.
    static func passwordProblem(_ password: String) -> String? {
        if password.count < 8 { return "Use at least 8 characters." }
        if password.rangeOfCharacter(from: .letters) == nil { return "Add at least one letter." }
        if password.rangeOfCharacter(from: .decimalDigits) == nil { return "Add at least one number." }
        return nil
    }

    /// Bahrain numbers: optional +973 then 8 digits.
    static func isValidPhone(_ phone: String) -> Bool {
        let digits = phone.filter(\.isNumber)
        return digits.count == 8 || (digits.count == 11 && digits.hasPrefix("973"))
    }

    static func isValidName(_ name: String) -> Bool { name.trimmed.count >= 2 }

    static func isSixDigitCode(_ code: String) -> Bool { code.count == 6 && code.allSatisfy(\.isNumber) }
}
