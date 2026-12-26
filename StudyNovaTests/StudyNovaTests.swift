//
//  StudyNovaTests.swift
//  StudyNovaTests
//
//  Created by Mohammed Habib on 04/12/2026.
//

import XCTest
@testable import StudyNova
import Testing
import Foundation


struct ValidatorTests {
    @Test(arguments: ["a@b.co", "habib@student.polytechnic.bh", "dr.x@polytechnic.bh"])
    func validEmails(_ email: String) { #expect(Validators.isValidEmail(email)) }

    @Test(arguments: ["", "no-at-sign", "a@b", "@polytechnic.bh"])
    func invalidEmails(_ email: String) { #expect(!Validators.isValidEmail(email)) }

    @Test func passwordRules() {
        #expect(Validators.passwordProblem("short1") != nil)
        #expect(Validators.passwordProblem("onlyletters") != nil)
        #expect(Validators.passwordProblem("12345678") != nil)
        #expect(Validators.passwordProblem("study2026") == nil)
    }

    @Test func phones() {
        #expect(Validators.isValidPhone("33124567"))
        #expect(Validators.isValidPhone("+973 3312 4567"))
        #expect(!Validators.isValidPhone("1234"))
    }

    @Test func codes() {
        #expect(Validators.isSixDigitCode("482913"))
        #expect(!Validators.isSixDigitCode("48291"))
        #expect(!Validators.isSixDigitCode("48291a"))
    }
}

struct RoleTests {
    @Test func facultyDetectedFromEmail() {
        #expect(UserRole.from(email: "tutor@polytechnic.bh") == .faculty)
        #expect(UserRole.from(email: "202402329@student.polytechnic.bh") == .student)
        #expect(UserRole.from(email: "someone@gmail.com") == .student)
    }

    @Test func permissions() {
        #expect(UserRole.faculty.canCreateGroups)
        #expect(!UserRole.student.canCreateGroups)
        #expect(!UserRole.guest.canUseAIChat)
        #expect(UserRole.admin.canUseAdmin)
        #expect(!UserRole.faculty.canUseAdmin)
        #expect(!UserRole.admin.canCreateGroups)
    }
}

struct QRTests {
    @Test func parsesCodes() {
        #expect(QRCodeView.code(from: "studynova://join?code=123456") == "123456")
        #expect(QRCodeView.code(from: "studynova://live?code=654321") == "654321")
        #expect(QRCodeView.code(from: "123456") == "123456")
        #expect(QRCodeView.code(from: "https://example.com") == nil)
    }

    @Test func generatesImage() {
        #expect(QRCodeView.makeImage("studynova://join?code=123456") != nil)
    }
}

/// Fake auth service so view models can be tested without the network.
final class FakeAuth: AuthServicing, @unchecked Sendable {
    var shouldFail = false
    var signInCalls = 0
    func signIn(email: String, password: String) async throws {
        signInCalls += 1
        if shouldFail { throw AppError.message("Invalid email or password.") }
    }
    func sendCode(email: String, purpose: CodePurpose) async throws {
        if shouldFail { throw AppError.message("Email not found") }
    }
    func verifyCode(email: String, code: String, purpose: CodePurpose) async throws -> String {
        if code != "123456" { throw AppError.message("Invalid code") }
        return "token"
    }
    func register(email: String, password: String, name: String, phone: String, token: String) async throws {}
    func resetPassword(email: String, token: String, newPassword: String) async throws {}
    func signInAsGuest() async throws {}
    func signOut() throws {}
}

@MainActor
struct LoginViewModelTests {
    @Test func cannotSubmitInvalidForm() async {
        let auth = FakeAuth()
        let vm = LoginViewModel(auth: auth)
        vm.email = "bad"
        vm.password = "x"
        await vm.logIn()
        #expect(auth.signInCalls == 0)
    }

    @Test func showsErrorAndClearsPassword() async {
        let auth = FakeAuth()
        auth.shouldFail = true
        let vm = LoginViewModel(auth: auth)
        vm.email = "a@student.polytechnic.bh"
        vm.password = "wrong123"
        await vm.logIn()
        #expect(vm.errorMessage == "Invalid email or password.")
        #expect(vm.password.isEmpty)
    }
}

@MainActor
struct ForgotPasswordTests {
    @Test func fullFlow() async {
        let vm = ForgotPasswordViewModel(auth: FakeAuth())
        vm.email = "a@student.polytechnic.bh"
        await vm.next()
        #expect(vm.step == .code)
        vm.code = "000000"
        await vm.next()
        #expect(vm.fieldError == "Invalid code")
        vm.code = "123456"
        await vm.next()
        #expect(vm.step == .newPassword)
        vm.newPassword = "study2026"; vm.confirmPassword = "study2026"
        await vm.next()
        #expect(vm.step == .done)
    }
    
    @Test func unknownEmail() async {
        let auth = FakeAuth(); auth.shouldFail = true
        let vm = ForgotPasswordViewModel(auth: auth)
        vm.email = "nobody@student.polytechnic.bh"
        await vm.next()
        #expect(vm.step == .email)
        #expect(vm.fieldError == "Email not found")
    }
    
    final class StudyNovaTests: XCTestCase {
        
        override func setUpWithError() throws {
            // Put setup code here. This method is called before the invocation of each test method in the class.
        }
        
        override func tearDownWithError() throws {
            // Put teardown code here. This method is called after the invocation of each test method in the class.
        }
        
        func testExample() throws {
            // This is an example of a functional test case.
            // Use XCTAssert and related functions to verify your tests produce the correct results.
            // Any test you write for XCTest can be annotated as throws and async.
            // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
            // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions afterwards.
            // XCTest Documentation
            // https://developer.apple.com/documentation/xctest
        }
        
        func testPerformanceExample() throws {
            // This is an example of a performance test case.
            self.measure {
                // Put the code you want to measure the time of here.
            }
        }
        
    }
}
