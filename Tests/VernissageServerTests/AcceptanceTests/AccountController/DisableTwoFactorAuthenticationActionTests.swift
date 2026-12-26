//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import JWT
import Vapor
import Testing

extension ControllersTests {
    
    @Suite("Account (POST /account/disable-2fa)", .serialized, .tags(.account))
    struct DisableTwoFactorAuthenticationActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Two factor token should be disabled for authorized user with correct token`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "markusbiolik")
            let twoFactorTokenDto = try await application.getResponse(
                as: .user(userName: "markusbiolik", password: "p@ssword"),
                to: "/account/get-2fa-token",
                method: .GET,
                decodeTo: TwoFactorTokenDto.self
            )
            
            let twoFactorTokensService = TwoFactorTokensService()
            let tokens = try twoFactorTokensService.generateTokens(key: twoFactorTokenDto.key)
            
            _ = try await application.sendRequest(
                as: .user(userName: "markusbiolik", password: "p@ssword"),
                to: "/account/enable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: tokens.first ?? ""]
            )
            let userId = try user.requireID()
            let deviceToken = try await application.services.trustedDevicesService.issue(
                id: application.services.snowflakeService.generate(), userId: userId, replacing: nil, on: application.db
            )
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "markusbiolik", password: "p@ssword", token: tokens.first),
                to: "/account/disable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: tokens.last ?? ""]
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let deviceStillTrusted = try await application.services.trustedDevicesService.isTrusted(deviceToken.value, for: userId, on: application.db)
            #expect(deviceStillTrusted == false)
        }
        
        @Test
        func `Two factor token should not be disabled for authorized user with incorrect token`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "ronaldbiolik")
            let twoFactorTokenDto = try await application.getResponse(
                as: .user(userName: "ronaldbiolik", password: "p@ssword"),
                to: "/account/get-2fa-token",
                method: .GET,
                decodeTo: TwoFactorTokenDto.self
            )
            
            let twoFactorTokensService = TwoFactorTokensService()
            let tokens = try twoFactorTokensService.generateTokens(key: twoFactorTokenDto.key)
            
            _ = try await application.sendRequest(
                as: .user(userName: "ronaldbiolik", password: "p@ssword"),
                to: "/account/enable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: tokens.first ?? ""]
            )
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "ronaldbiolik", password: "p@ssword", token: tokens.first),
                to: "/account/disable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: "444333"]
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
        }
        
        @Test
        func `Two factor token should not be disabled for authorized user without header`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "enyabiolik")
            let twoFactorTokenDto = try await application.getResponse(
                as: .user(userName: "enyabiolik", password: "p@ssword"),
                to: "/account/get-2fa-token",
                method: .GET,
                decodeTo: TwoFactorTokenDto.self
            )
            
            let twoFactorTokensService = TwoFactorTokensService()
            let tokens = try twoFactorTokensService.generateTokens(key: twoFactorTokenDto.key)
            
            _ = try await application.sendRequest(
                as: .user(userName: "enyabiolik", password: "p@ssword"),
                to: "/account/enable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: tokens.first ?? ""]
            )
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "enyabiolik", password: "p@ssword", token: tokens.first),
                to: "/account/disable-2fa",
                method: .POST
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.badRequest, "Response http status code should be bad request (400).")
        }
        
        @Test
        func `Two factor token should not be disabled for unauthorized user`() async throws {
            // Act.
            let response = try await application.sendRequest(
                to: "/account/disable-2fa",
                method: .POST,
                headers: [ Constants.twoFactorTokenHeader: "12321"]
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }
    }
}
