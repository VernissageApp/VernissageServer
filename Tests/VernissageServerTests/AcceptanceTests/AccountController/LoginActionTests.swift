//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Fluent
import Vapor
import Testing

extension ControllersTests {
    
    @Suite("Account (POST /account/login)", .serialized, .tags(.account))
    struct LoginActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `User with correct credentials should be signed in by username`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "nickfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "nickfury", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            #expect(accessTokenDto.accessToken != nil, "Access token should exist in response")
            #expect(accessTokenDto.refreshToken != nil, "Refresh token should exist in response")
            #expect(accessTokenDto.accessToken!.count > 0, "Access token should be returned for correct credentials")
            #expect(accessTokenDto.refreshToken!.count > 0, "Refresh token should be returned for correct credentials")
        }
        
        @Test
        func `User with correct credentials should be signed in by email`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "rickfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "rickfury@testemail.com", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            #expect(accessTokenDto.accessToken != nil, "Access token should exist in response")
            #expect(accessTokenDto.refreshToken != nil, "Refresh token should exist in response")
            #expect(accessTokenDto.accessToken!.count > 0, "Access token should be returned for correct credentials")
            #expect(accessTokenDto.refreshToken!.count > 0, "Refresh token should be returned for correct credentials")
        }
        
        @Test
        func `User with correct credentials should be signed in by username with use cookie`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "teworfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "teworfury", password: "p@ssword", useCookies: true, trustMachine: false)
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            #expect(accessTokenDto.accessToken == nil, "Access token should not exist in response")
            #expect(accessTokenDto.refreshToken == nil, "Refresh token should not exist in response")
            #expect(response.headers.setCookie?[Constants.accessTokenName] != nil, "Access token should exists in cookies")
            #expect(response.headers.setCookie?[Constants.refreshTokenName] != nil, "Access token should exists in cookies")
            #expect(response.headers.setCookie?[Constants.isMachineTrustedName] == nil, "Is machine token should not exists in cookies")
            
            #expect(response.headers.setCookie![Constants.accessTokenName]!.string.count > 0, "Access token should be returned for correct credentials")
            #expect(response.headers.setCookie![Constants.refreshTokenName]!.string.count > 0, "Refresh token should be returned for correct credentials")
        }
        
        @Test
        func `Login without 2FA should not issue a trusted device token`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "vobofury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "vobofury", password: "p@ssword", useCookies: true, trustMachine: true)
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            #expect(response.headers.setCookie?[Constants.isMachineTrustedName] == nil)
        }

        @Test
        func `Unrecognized device should require a two factor code`() async throws {

            // Arrange.
            let (user, _) = try await self.createUserWithTwoFactorAuthentication(userName: "unrecognizeddevicefury")
            let userId = try user.requireID()
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)
            let headers: HTTPHeaders = ["Cookie": "\(Constants.isMachineTrustedName)=\(UUID().uuidString)"]

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, headers: headers, body: login)

            // Assert.
            #expect(response.status == .preconditionRequired)
            let userAfterFailedLogin = try #require(await User.find(userId, on: application.db))
            #expect(userAfterFailedLogin.lastLoginDate == nil)
        }

        @Test
        func `Login with a backup code should not issue a trusted device token`() async throws {

            // Arrange.
            let (user, twoFactorToken) = try await self.createUserWithTwoFactorAuthentication(userName: "backupdevicefury")
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)
            let codes = try TwoFactorTokensService().generateTokens(key: twoFactorToken.key)
            let backupCode = try #require(twoFactorToken.backupTokens.first { !codes.contains($0) })

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST,
                                                             headers: [Constants.twoFactorTokenHeader: backupCode], body: login)

            // Assert.
            #expect(response.status == .ok)
            #expect(response.headers.setCookie?[Constants.isMachineTrustedName] == nil)
        }

        @Test
        func `Login with a valid TOTP code should issue a trusted device token`() async throws {

            // Arrange.
            let (user, twoFactorToken) = try await self.createUserWithTwoFactorAuthentication(userName: "enrolldevicefury")
            let userId = try user.requireID()
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)
            let codes = try TwoFactorTokensService().generateTokens(key: twoFactorToken.key)
            let code = try #require(codes.dropFirst().first)

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST,
                                                             headers: [Constants.twoFactorTokenHeader: code], body: login)

            // Assert.
            try #require(response.status == .ok)
            let cookie = try #require(response.headers.setCookie?[Constants.isMachineTrustedName])
            #expect(cookie.isHTTPOnly)
            let storedDevice = try #require(await TrustedDevice.query(on: application.db)
                .filter(\.$user.$id == userId).first())
            #expect(storedDevice.tokenHash != cookie.string)
            let cookieExpiry = try #require(cookie.expires)
            #expect(abs(cookieExpiry.timeIntervalSince(storedDevice.expiryDate)) < 2)
            let isTrusted = try await application.services.trustedDevicesService.isTrusted(cookie.string, for: userId, on: application.db)
            #expect(isTrusted)
        }

        @Test
        func `Trusted device token should not authorize another account`() async throws {

            // Arrange.
            let (owner, _) = try await self.createUserWithTwoFactorAuthentication(userName: "ownerdevicefury")
            let (otherUser, _) = try await self.createUserWithTwoFactorAuthentication(userName: "otherdevicefury")
            let device = try await self.createTrustedDevice(for: owner)
            let login = LoginRequestDto(userNameOrEmail: otherUser.userName, password: "p@ssword", useCookies: true, trustMachine: true)

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST,
                                                             headers: ["Cookie": "\(Constants.isMachineTrustedName)=\(device.value)"], body: login)

            // Assert.
            #expect(response.status == .preconditionRequired)
        }

        @Test
        func `Trusted device should sign in without renewing its token`() async throws {

            // Arrange.
            let (user, _) = try await self.createUserWithTwoFactorAuthentication(userName: "trusteddevicefury")
            let device = try await self.createTrustedDevice(for: user)
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST,
                                                             headers: ["Cookie": "\(Constants.isMachineTrustedName)=\(device.value)"], body: login)

            // Assert.
            #expect(response.status == .ok)
            #expect(response.headers.setCookie?[Constants.isMachineTrustedName] == nil)
        }

        @Test
        func `Trusted device with a stale TOTP code should sign in without renewing its token`() async throws {

            // Arrange.
            let (user, _) = try await self.createUserWithTwoFactorAuthentication(userName: "staledevicefury")
            let device = try await self.createTrustedDevice(for: user)
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)
            let headers: HTTPHeaders = ["Cookie": "\(Constants.isMachineTrustedName)=\(device.value)",
                                        Constants.twoFactorTokenHeader: "expired"]

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, headers: headers, body: login)

            // Assert.
            #expect(response.status == .ok)
            #expect(response.headers.setCookie?[Constants.isMachineTrustedName] == nil)
        }

        @Test
        func `Trusted device with a valid TOTP code should replace its token`() async throws {

            // Arrange.
            let (user, twoFactorToken) = try await self.createUserWithTwoFactorAuthentication(userName: "renewdevicefury")
            let userId = try user.requireID()
            let device = try await self.createTrustedDevice(for: user)
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)
            let codes = try TwoFactorTokensService().generateTokens(key: twoFactorToken.key)
            let code = try #require(codes.dropFirst().first)
            let headers: HTTPHeaders = ["Cookie": "\(Constants.isMachineTrustedName)=\(device.value)",
                                        Constants.twoFactorTokenHeader: code]

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, headers: headers, body: login)

            // Assert.
            try #require(response.status == .ok)
            let renewedCookie = try #require(response.headers.setCookie?[Constants.isMachineTrustedName])
            #expect(renewedCookie.string != device.value)
            let oldDeviceStillTrusted = try await application.services.trustedDevicesService.isTrusted(device.value, for: userId, on: application.db)
            #expect(oldDeviceStillTrusted == false)
            let renewedDeviceTrusted = try await application.services.trustedDevicesService.isTrusted(renewedCookie.string, for: userId, on: application.db)
            #expect(renewedDeviceTrusted)
        }

        @Test
        func `Expired trusted device should require a two factor code`() async throws {

            // Arrange.
            let (user, _) = try await self.createUserWithTwoFactorAuthentication(userName: "expireddevicefury")
            let userId = try user.requireID()
            let device = try await self.createTrustedDevice(for: user)
            let storedDevice = try #require(await TrustedDevice.query(on: application.db)
                .filter(\.$user.$id == userId).first())
            storedDevice.expiryDate = Date().addingTimeInterval(-60)
            try await storedDevice.update(on: application.db)
            let login = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true, trustMachine: true)

            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST,
                                                             headers: ["Cookie": "\(Constants.isMachineTrustedName)=\(device.value)"], body: login)

            // Assert.
            #expect(response.status == .preconditionRequired)
        }

        @Test
        func `Access token should contains basic information about user`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "stevenfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "stevenfury@testemail.com", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            
            #expect(accessTokenDto.accessToken != nil, "Access token should exist in response")
            let authorizationPayload = try await application.jwt.keys.verify(accessTokenDto.accessToken!, as: UserPayload.self)
            #expect(authorizationPayload.email == user.email, "Email should be included in JWT access token")
            #expect(authorizationPayload.id == user.stringId(), "User id should be included in JWT access token")
            #expect(authorizationPayload.name == user.name, "Name should be included in JWT access token")
            #expect(authorizationPayload.userName == user.userName, "User name should be included in JWT access token")
        }
        
        @Test
        func `Access token should contains information about user roles`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "yokofury")
            try await application.attach(user: user, role: Role.administrator)
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "yokofury@testemail.com", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            
            #expect(accessTokenDto.accessToken != nil, "Access token should exist in response")
            let authorizationPayload = try await application.jwt.keys.verify(accessTokenDto.accessToken!, as: UserPayload.self)
            #expect(authorizationPayload.roles[0] == Role.administrator, "User roles should be included in JWT access token")
        }
        
        @Test
        func `Last signed date should be updated after login`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "tobyfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "tobyfury", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let user = try await application.getUser(userName: "tobyfury")
            #expect(user.lastLoginDate != nil, "Last login date should be updated after login.")
        }
        
        @Test
        func `User with incorrect password should not be signed in`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "martafury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "martafury", password: "incorrect")
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/account/login",
                method: .POST,
                data: loginRequestDto
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.badRequest, "Response http status code should be bad request (400).")
            #expect(errorResponse.error.code == "invalidLoginCredentials", "Error code should be equal 'invalidLoginCredentials'.")
        }
        
        @Test
        func `User with not confirmed account should be signed in`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "josefury", emailWasConfirmed: false)
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "josefury", password: "p@ssword")
            
            // Act.
            let response = try await application.sendRequest(
                to: "/account/login",
                method: .POST,
                body: loginRequestDto)
            
            // Assert.
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let accessTokenDto = try response.content.decode(AccessTokenDto.self)
            #expect(accessTokenDto.accessToken != nil, "Access token should exist in response")
            #expect(accessTokenDto.refreshToken != nil, "Refresh token should exist in response")
            #expect(accessTokenDto.accessToken!.count > 0, "Access token should be returned for correct credentials")
            #expect(accessTokenDto.refreshToken!.count > 0, "Refresh token should be returned for correct credentials")
        }
        
        @Test
        func `User with blocked account should not be signed in`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "tomfury", isBlocked: true)
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "tomfury", password: "p@ssword")
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/account/login",
                method: .POST,
                data: loginRequestDto
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
            #expect(errorResponse.error.code == "userAccountIsBlocked", "Error code should be equal 'userAccountIsBlocked'.")
        }
        
        @Test
        func `User with not approved account should not be signed in`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "georgefury", isApproved: false)
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "georgefury", password: "p@ssword")
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/account/login",
                method: .POST,
                data: loginRequestDto
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
            #expect(errorResponse.error.code == "userAccountIsNotApproved", "Error code should be equal 'userAccountIsBlocked'.")
        }
        
        @Test
        func `Account should be temporary blocked after five failed login attempts`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "wojciechfury")
            let loginRequestDto = LoginRequestDto(userNameOrEmail: "wojciechfury", password: "incorrect")
            
            // Act.
            _ = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            _ = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            _ = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            _ = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)
            _ = try await application.sendRequest(to: "/account/login", method: .POST, body: loginRequestDto)

            let errorResponse = try await application.getErrorResponse(
                to: "/account/login",
                method: .POST,
                data: loginRequestDto
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.badRequest, "Response http status code should be bad request (400).")
            #expect(errorResponse.error.code == "loginAttemptsExceeded", "Error code should be equal 'loginAttemptsExceeded'.")
        }

        private func createUserWithTwoFactorAuthentication(userName: String) async throws -> (User, TwoFactorToken) {
            let user = try await application.createUser(userName: userName)
            let twoFactorToken = try application.services.twoFactorTokensService.generate(
                for: user, withId: application.services.snowflakeService.generate()
            )
            try await twoFactorToken.create(on: application.db)

            user.twoFactorEnabled = true
            try await user.update(on: application.db)

            return (user, twoFactorToken)
        }

        private func createTrustedDevice(for user: User) async throws -> TrustedDeviceToken {
            try await application.services.trustedDevicesService.issue(
                id: application.services.snowflakeService.generate(), userId: user.requireID(), replacing: nil, on: application.db
            )
        }
    }
}
