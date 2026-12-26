//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ExtendedConfiguration
import Fluent
import Vapor
import VaporTesting
import Testing

extension ControllersTests {
    
    @Suite("Account (POST /account/forgot/token)", .serialized, .tags(.account))
    struct TokenActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Forgot password token should be generated for active user`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "johnred")
            let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: "johnred@testemail.com", redirectBaseUrl: "http://localhost:4200")
            
            // Act.
            let response = try await application.sendRequest(
                to: "/account/forgot/token",
                method: .POST,
                body: forgotPasswordRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            #expect(try await application.getUser(id: user.requireID())?.forgotPasswordGuid != nil)
        }

        @Test
        func `Configured instance address should be accepted`() async throws {
            // Arrange.
            let user = try await application.createUser(userName: "forgotcanonical")
            let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: "forgotcanonical@testemail.com",
                redirectBaseUrl: "http://localhost:8080/")

            // Act.
            let response = try await application.sendRequest(to: "/account/forgot/token", method: .POST, body: forgotPasswordRequestDto)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getUser(id: user.requireID())?.forgotPasswordGuid != nil)
        }

        @Test(arguments: [
            "https://evil.example",
            "http://localhost.evil.example:8080",
            "http://localhost:8080@evil.example",
            "http://user@localhost:8080",
            "https://localhost:8080",
            "http://localhost:8081",
            "http://127.0.0.1:4200",
            "http://localhost:4200/other",
            "http://localhost:8080/other",
            "http://localhost:8080?next=https://evil.example",
            "http://localhost:8080#reset",
            "http://localhost:8080/../",
            "//localhost:8080",
            "javascript:alert(1)"
        ])
        func `Invalid redirect base URL should not replace an existing password reset token`(redirectBaseUrl: String) async throws {
            // Arrange.
            let userName = "forgotinvalid" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let token = UUID().uuidString
            let user = try await application.createUser(userName: userName, forgotPasswordGuid: token, forgotPasswordDate: Date())
            let userId = try user.requireID()
            let previousUser = try #require(try await application.getUser(id: userId))
            let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: "\(userName)@testemail.com", redirectBaseUrl: redirectBaseUrl)

            // Act.
            let response = try await application.getErrorResponse(to: "/account/forgot/token", method: .POST, data: forgotPasswordRequestDto)

            // Assert.
            #expect(response.status == .badRequest)
            #expect(response.error.code == "invalidRedirectBaseUrl")
            let savedUser = try #require(try await application.getUser(id: userId))
            #expect(savedUser.forgotPasswordGuid == token)
            #expect(savedUser.forgotPasswordDate == previousUser.forgotPasswordDate)
        }

        @Test
        func `Equivalent production redirect should generate an email using the canonical configured address`() async throws {
            try await self.withConfiguredApplication(baseAddress: "https://vernissage.example/gallery/", environment: .production) { app in
                // Arrange.
                let email = "forgotnormalized@testemail.com"
                let user = try await app.createUser(userName: "forgotnormalized", email: email)
                let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: email, redirectBaseUrl: "HTTPS://VERNISSAGE.EXAMPLE:443/gallery")

                // Act.
                let response = try await app.sendRequest(to: "/account/forgot/token", method: .POST, body: forgotPasswordRequestDto)

                // Assert.
                #expect(response.status == .ok)
                let savedUser = try #require(try await app.getUser(id: user.requireID()))
                let token = try #require(savedUser.forgotPasswordGuid)
                let delivery = try #require(try await EmailDelivery.query(on: app.db).filter(\.$toAddress == email).first())
                #expect(delivery.body.contains("href='https://vernissage.example/gallery/reset-password?token=\(token)'"))
            }
        }

        @Test
        func `Production should reject a local development port and should not generate or send a reset token`() async throws {
            try await self.withConfiguredApplication(baseAddress: "http://localhost:8080", environment: .production) { app in
                // Arrange.
                let email = "forgotproduction@testemail.com"
                let user = try await app.createUser(userName: "forgotproduction", email: email)
                let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: email, redirectBaseUrl: "http://localhost:4200")

                // Act.
                let response = try await app.getErrorResponse(to: "/account/forgot/token", method: .POST, data: forgotPasswordRequestDto)

                // Assert.
                #expect(response.status == .badRequest)
                #expect(response.error.code == "invalidRedirectBaseUrl")
                let savedUser = try #require(try await app.getUser(id: user.requireID()))
                #expect(savedUser.forgotPasswordGuid == nil)
                #expect(savedUser.forgotPasswordDate == nil)
                #expect(try await EmailDelivery.query(on: app.db).filter(\.$toAddress == email).count() == 0)
            }
        }

        @Test
        func `Development should accept port 4200 on the configured loopback host`() async throws {
            try await self.withConfiguredApplication(baseAddress: "http://127.0.0.1:8080", environment: .development) { app in
                // Arrange.
                let email = "forgotdevelopment@testemail.com"
                let user = try await app.createUser(userName: "forgotdevelopment", email: email)
                let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: email, redirectBaseUrl: "http://127.0.0.1:4200/")

                // Act.
                let response = try await app.sendRequest(to: "/account/forgot/token", method: .POST, body: forgotPasswordRequestDto)

                // Assert.
                #expect(response.status == .ok)
                let savedUser = try #require(try await app.getUser(id: user.requireID()))
                let token = try #require(savedUser.forgotPasswordGuid)
                let delivery = try #require(try await EmailDelivery.query(on: app.db).filter(\.$toAddress == email).first())
                #expect(delivery.body.contains("href='http://127.0.0.1:4200/reset-password?token=\(token)'"))
            }
        }

        @Test
        func `Development should reject port 4200 for a non-loopback instance`() async throws {
            try await self.withConfiguredApplication(baseAddress: "https://vernissage.example", environment: .development) { app in
                // Arrange.
                let email = "forgotexternalsite@testemail.com"
                let user = try await app.createUser(userName: "forgotexternalsite", email: email)
                let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: email, redirectBaseUrl: "https://vernissage.example:4200")

                // Act.
                let response = try await app.getErrorResponse(to: "/account/forgot/token", method: .POST, data: forgotPasswordRequestDto)

                // Assert.
                #expect(response.status == .badRequest)
                #expect(response.error.code == "invalidRedirectBaseUrl")
                #expect(try await app.getUser(id: user.requireID())?.forgotPasswordGuid == nil)
                #expect(try await EmailDelivery.query(on: app.db).filter(\.$toAddress == email).count() == 0)
            }
        }
        
        @Test
        func `Forgot password token should not be generated if email not exists`() async throws {
            
            // Arrange.
            let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: "not-exists@testemail.com", redirectBaseUrl: "http://localhost:4200")
            
            // Act.
            let response = try await application.sendRequest(
                to: "/account/forgot/token",
                method: .POST,
                body: forgotPasswordRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.notFound, "Response http status code should be not found (404).")
        }
        
        @Test
        func `Forgot password token should not be generated if user is blocked`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "wikired", isBlocked: true)
            let forgotPasswordRequestDto = ForgotPasswordRequestDto(email: "wikired@testemail.com", redirectBaseUrl: "http://localhost:4200")
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/account/forgot/token",
                method: .POST,
                data: forgotPasswordRequestDto
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
            #expect(errorResponse.error.code == "userAccountIsBlocked", "Error code should be equal 'userAccountIsBlocked'.")
        }

        private func withConfiguredApplication(baseAddress: String, environment: Environment,
                                               test: (Application) async throws -> Void) async throws {
            let directory = application.directory
            try await withApp(configure: { app in
                app.directory = directory
                try await app.configure()

                // Use the isolated testing database and queue driver while exercising a different runtime environment.
                let settingsFromDb = try await app.services.settingsService.get(on: app.db)
                let settings = ApplicationSettings(basedOn: settingsFromDb, baseAddress: baseAddress,
                                                   domain: URL(string: baseAddress)?.host ?? "")
                app.settings.set(settings, for: ApplicationSettings.self)
                app.environment = environment
            }, test)
        }
    }
}
