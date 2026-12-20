//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Fluent
import JWT
import Testing
import Vapor

extension ControllersTests {

    @Suite("Account (access sessions)", .serialized, .tags(.account))
    struct AccessSessionTests {
        var application: Application!

        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }

        @Test
        func `Access token should identify its refresh session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionissued")

            // Act.
            let credentials = try await self.login(user)

            // Assert.
            let accessToken = try #require(credentials.accessToken)
            let refreshToken = try #require(credentials.refreshToken)
            let payload = try await application.jwt.keys.verify(accessToken, as: UserPayload.self)
            let session = try await application.getRefreshToken(token: refreshToken)
            #expect(payload.sessionId == session.stringId())
            #expect(payload.id == user.stringId())
        }

        @Test
        func `Access token in cookie should authorize an active session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessioncookieaccess")
            let body = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword", useCookies: true)
            let loginResponse = try await application.sendRequest(to: "/account/login", method: .POST, body: body)
            let cookie = try #require(loginResponse.headers.setCookie?[Constants.accessTokenName])

            // Act.
            let response = try await application.sendRequest(to: "/account/email/verified", method: .GET,
                                                             headers: ["Cookie": "\(Constants.accessTokenName)=\(cookie.string)"])

            // Assert.
            #expect(response.status == .ok)
        }

        @Test
        func `Expired access token should not authorize an API request`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionexpiredjwt")
            let credentials = try await self.login(user)
            var payload = credentials.userPayload
            payload.exp = Date().addingTimeInterval(-60)
            let expiredToken = try await application.jwt.keys.sign(payload)

            // Act.
            let response = try await application.sendRequest(to: "/account/email/verified", method: .GET,
                                                             headers: ["Authorization": "Bearer \(expiredToken)"])

            // Assert.
            #expect(response.status == .unauthorized)
        }

        @Test
        func `Legacy access token without a session should not authorize an API request`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionlegacyjwt")
            let credentials = try await self.login(user)
            var payload = credentials.userPayload
            payload.sessionId = nil
            let legacyToken = try await application.jwt.keys.sign(payload)

            // Act.
            let response = try await application.sendRequest(to: "/account/email/verified", method: .GET,
                                                             headers: ["Authorization": "Bearer \(legacyToken)"])

            // Assert.
            #expect(response.status == .unauthorized)
        }

        @Test
        func `Access token should not authorize a different account session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionfirstowner")
            let otherUser = try await application.createUser(userName: "sessionsecondowner")
            let credentials = try await self.login(user)
            let otherCredentials = try await self.login(otherUser)
            var payload = credentials.userPayload
            payload.sessionId = otherCredentials.userPayload.sessionId
            let mismatchedToken = try await application.jwt.keys.sign(payload)

            // Act.
            let response = try await application.sendRequest(to: "/account/email/verified", method: .GET,
                                                             headers: ["Authorization": "Bearer \(mismatchedToken)"])

            // Assert.
            #expect(response.status == .unauthorized)
        }

        @Test
        func `Expired refresh session should invalidate its access token`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionexpired")
            let credentials = try await self.login(user)
            let refreshToken = try #require(credentials.refreshToken)
            let session = try await application.getRefreshToken(token: refreshToken)
            session.expiryDate = Date().addingTimeInterval(-60)
            try await session.save(on: application.db)

            // Act.
            let status = try await self.accessStatus(credentials)

            // Assert.
            #expect(status == .unauthorized)
        }

        @Test
        func `Deleted refresh session should invalidate its access token`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessiondeleted")
            let credentials = try await self.login(user)
            let refreshToken = try #require(credentials.refreshToken)
            let session = try await application.getRefreshToken(token: refreshToken)
            try await session.delete(on: application.db)

            // Act.
            let status = try await self.accessStatus(credentials)

            // Assert.
            #expect(status == .unauthorized)
        }

        @Test
        func `Blocked account should not authorize an API request with an active session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionblocked")
            let credentials = try await self.login(user)
            user.isBlocked = true
            try await user.save(on: application.db)

            // Act.
            let status = try await self.accessStatus(credentials)

            // Assert.
            #expect(status == .forbidden)
        }

        @Test
        func `Unapproved account should not authorize an API request with an active session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionunapproved")
            let credentials = try await self.login(user)
            user.isApproved = false
            try await user.save(on: application.db)

            // Act.
            let status = try await self.accessStatus(credentials)

            // Assert.
            #expect(status == .forbidden)
        }

        @Test
        func `Unapproved account should not refresh an active session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionrefreshunapproved")
            let credentials = try await self.login(user)
            user.isApproved = false
            try await user.save(on: application.db)

            // Act.
            let status = try await self.refreshStatus(credentials)

            // Assert.
            #expect(status == .forbidden)
        }

        @Test
        func `Deleted account should not authorize an API request with an active session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessiondeleteduser")
            let credentials = try await self.login(user)
            try await user.delete(on: application.db)

            // Act.
            let status = try await self.accessStatus(credentials)

            // Assert.
            #expect(status == .unauthorized)
        }

        @Test
        func `Current database roles should determine authorization`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessioncurrentrole")
            try await application.attach(user: user, role: Role.administrator)
            let credentials = try await self.login(user)
            let role = try #require(await application.getRole(code: Role.administrator))
            try await user.$roles.detach(role, on: application.db)

            // Act.
            let response = try await application.sendRequest(to: "/roles", method: .GET, headers: self.headers(credentials))

            // Assert.
            #expect(response.status == .forbidden)
        }

        @Test
        func `Access session should remain valid for a user without roles`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionwithoutroles")
            let credentials = try await self.login(user)
            let tokensService = application.services.tokensService

            // Act.
            let payload = try await tokensService.validateAccessSession(for: credentials.userPayload, on: application.db)

            // Assert.
            #expect(payload.id == user.stringId())
            #expect(payload.roles.isEmpty)
        }

        @Test
        func `Access session should include all current roles`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionmultipleroles")
            try await application.attach(user: user, role: Role.administrator)
            try await application.attach(user: user, role: Role.moderator)
            let credentials = try await self.login(user)
            let tokensService = application.services.tokensService

            // Act.
            let payload = try await tokensService.validateAccessSession(for: credentials.userPayload, on: application.db)

            // Assert.
            #expect(Set(payload.roles) == [Role.administrator, Role.moderator])
        }

        @Test
        func `Access session should exclude deleted roles`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessiondeletedrole")
            let deletedRole = try await application.createRole(code: "deleted-session-role")
            try await user.$roles.attach(deletedRole, on: application.db)
            try await application.attach(user: user, role: Role.member)
            let credentials = try await self.login(user)
            try await deletedRole.delete(on: application.db)
            let tokensService = application.services.tokensService

            // Act.
            let payload = try await tokensService.validateAccessSession(for: credentials.userPayload, on: application.db)

            // Assert.
            #expect(payload.roles == [Role.member])
        }

        @Test
        func `Access session should return current account information and retain signed session claims`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionupdatedprofile")
            let destinationUser = try await application.createUser(userName: "sessionmovedprofile")
            let credentials = try await self.login(user)
            user.name = nil
            user.email = nil
            user.locale = "pl_PL"
            user.$movedTo.id = destinationUser.id
            try await user.save(on: application.db)
            let tokensService = application.services.tokensService

            // Act.
            let payload = try await tokensService.validateAccessSession(for: credentials.userPayload, on: application.db)

            // Assert.
            #expect(payload.name == nil)
            #expect(payload.email == nil)
            #expect(payload.locale == "pl_PL")
            #expect(payload.isMovedTo == true)
            #expect(payload.sessionId == credentials.userPayload.sessionId)
            #expect(payload.exp == credentials.userPayload.exp)
            #expect(payload.scopes == credentials.userPayload.scopes)
            #expect(payload.application == credentials.userPayload.application)
        }

        @Test
        func `Refresh token rotation should preserve the session identifier`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionrotation")
            let credentials = try await self.login(user)
            let body = RefreshTokenDto(refreshToken: try #require(credentials.refreshToken))

            // Act.
            let refreshed = try await application.getResponse(to: "/account/refresh-token", method: .POST,
                                                               data: body, decodeTo: AccessTokenDto.self)

            // Assert.
            #expect(refreshed.userPayload.sessionId == credentials.userPayload.sessionId)
            #expect(refreshed.refreshToken != credentials.refreshToken)
            #expect(try await self.accessStatus(refreshed) == .ok)
            #expect(try await self.accessStatus(credentials) == .ok)
        }

        @Test
        func `Existing refresh token should issue a session-bound access token after upgrade`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionlegacyrefresh")
            let session = try RefreshToken(id: application.services.snowflakeService.generate(), userId: user.requireID(),
                                            token: UUID().uuidString, expiryDate: Date().addingTimeInterval(3600))
            try await session.create(on: application.db)
            let body = RefreshTokenDto(refreshToken: session.token)

            // Act.
            let credentials = try await application.getResponse(to: "/account/refresh-token", method: .POST,
                                                                 data: body, decodeTo: AccessTokenDto.self)

            // Assert.
            #expect(credentials.userPayload.sessionId == session.stringId())
            #expect(try await self.accessStatus(credentials) == .ok)
        }

        @Test
        func `Logout should revoke only the current bearer session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionlogout")
            let credentials = try await self.login(user)
            let secondSession = try await self.login(user)

            // Act.
            let response = try await application.sendRequest(to: "/account/logout", method: .POST, headers: self.headers(credentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
            #expect(try await self.accessStatus(secondSession) == .ok)
        }

        @Test
        func `Logout with expired access cookie should revoke the refresh session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionlogoutcookie")
            let credentials = try await self.login(user)
            var payload = credentials.userPayload
            payload.exp = Date().addingTimeInterval(-60)
            let expiredToken = try await application.jwt.keys.sign(payload)
            let refreshToken = try #require(credentials.refreshToken)
            let headers: HTTPHeaders = ["Cookie": "\(Constants.accessTokenName)=\(expiredToken); \(Constants.refreshTokenName)=\(refreshToken)"]

            // Act.
            let response = try await application.sendRequest(to: "/account/logout", method: .POST, headers: headers)

            // Assert.
            #expect(response.status == .ok)
            #expect(response.headers.setCookie?[Constants.accessTokenName]?.maxAge == 0)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Logout with refresh token in body should revoke the session`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionlogoutbody")
            let credentials = try await self.login(user)
            let body = RefreshTokenDto(refreshToken: try #require(credentials.refreshToken))

            // Act.
            let response = try await application.sendRequest(to: "/account/logout", method: .POST,
                                                             headers: ["Cookie": "\(Constants.refreshTokenName)="], body: body)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Revoking all refresh tokens should invalidate all access sessions`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionrevokeall")
            let credentials = try await self.login(user)
            let secondSession = try await self.login(user)

            // Act.
            let response = try await application.sendRequest(to: "/account/refresh-token/\(user.userName)", method: .DELETE,
                                                             headers: self.headers(credentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.accessStatus(secondSession) == .unauthorized)
            #expect(try await self.refreshStatus(secondSession) == .forbidden)
        }

        @Test
        func `Assigning a role should invalidate existing sessions`() async throws {

            // Arrange.
            let administrator = try await application.createUser(userName: "sessionassignadmin")
            try await application.attach(user: administrator, role: Role.administrator)
            let adminCredentials = try await self.login(administrator)
            let user = try await application.createUser(userName: "sessionassigntarget")
            let credentials = try await self.login(user)

            // Act.
            let response = try await application.sendRequest(to: "/users/\(user.userName)/connect/\(Role.moderator)", method: .POST,
                                                             headers: self.headers(adminCredentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Removing a role should invalidate existing sessions`() async throws {

            // Arrange.
            let administrator = try await application.createUser(userName: "sessionremoveadmin")
            try await application.attach(user: administrator, role: Role.administrator)
            let adminCredentials = try await self.login(administrator)
            let user = try await application.createUser(userName: "sessionremovetarget")
            try await application.attach(user: user, role: Role.moderator)
            let credentials = try await self.login(user)

            // Act.
            let response = try await application.sendRequest(to: "/users/\(user.userName)/disconnect/\(Role.moderator)", method: .POST,
                                                             headers: self.headers(adminCredentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Assigning an existing role should preserve active sessions`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionexistingrole")
            try await application.attach(user: user, role: Role.administrator)
            let credentials = try await self.login(user)

            // Act.
            let response = try await application.sendRequest(to: "/users/\(user.userName)/connect/\(Role.administrator)", method: .POST,
                                                             headers: self.headers(credentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .ok)
        }

        @Test
        func `Reenabling an account should not restore previously revoked sessions`() async throws {

            // Arrange.
            let moderator = try await application.createUser(userName: "sessionblockmoderator")
            try await application.attach(user: moderator, role: Role.moderator)
            let moderatorCredentials = try await self.login(moderator)
            let user = try await application.createUser(userName: "sessionblocktarget")
            let credentials = try await self.login(user)
            let blocked = try await application.sendRequest(to: "/users/\(user.userName)/disable", method: .POST,
                                                            headers: self.headers(moderatorCredentials))
            try #require(blocked.status == .ok)

            // Act.
            let response = try await application.sendRequest(to: "/users/\(user.userName)/enable", method: .POST,
                                                             headers: self.headers(moderatorCredentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Changing password should revoke all existing sessions`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionchangepassword")
            let credentials = try await self.login(user)
            let secondSession = try await self.login(user)
            let body = ChangePasswordRequestDto(currentPassword: "p@ssword", newPassword: "newP@ssword")

            // Act.
            let response = try await application.sendRequest(to: "/account/password", method: .PUT, headers: self.headers(credentials), body: body)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.accessStatus(secondSession) == .unauthorized)
            #expect(try await self.refreshStatus(secondSession) == .forbidden)
        }

        @Test
        func `Resetting password should revoke existing sessions`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessionresetpassword", forgotPasswordGuid: "SESSIONRESETGUID", forgotPasswordDate: Date())
            let credentials = try await self.login(user)
            let body = ForgotPasswordConfirmationRequestDto(forgotPasswordGuid: "SESSIONRESETGUID", password: "newP@ssword")

            // Act.
            let response = try await application.sendRequest(to: "/account/forgot/confirm", method: .POST, body: body)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Disabling two factor authentication should revoke existing sessions`() async throws {

            // Arrange.
            let user = try await application.createUser(userName: "sessiondisable2fa")
            let code = try await self.enableTwoFactorAuthentication(for: user)
            let credentials = try await self.login(user, code: code)
            var headers = try self.headers(credentials)
            headers.add(name: Constants.twoFactorTokenHeader, value: code)

            // Act.
            let response = try await application.sendRequest(to: "/account/disable-2fa", method: .POST, headers: headers)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
        }

        @Test
        func `Moderator disabling two factor authentication should revoke the target sessions`() async throws {

            // Arrange.
            let moderator = try await application.createUser(userName: "session2famoderator")
            try await application.attach(user: moderator, role: Role.moderator)
            let moderatorCredentials = try await self.login(moderator)
            let user = try await application.createUser(userName: "session2fatarget")
            let code = try await self.enableTwoFactorAuthentication(for: user)
            let credentials = try await self.login(user, code: code)

            // Act.
            let response = try await application.sendRequest(to: "/users/\(user.userName)/disable-2fa", method: .POST,
                                                             headers: self.headers(moderatorCredentials))

            // Assert.
            #expect(response.status == .ok)
            #expect(try await self.accessStatus(credentials) == .unauthorized)
            #expect(try await self.refreshStatus(credentials) == .forbidden)
            #expect(try await self.accessStatus(moderatorCredentials) == .ok)
        }

        private func login(_ user: User, code: String? = nil) async throws -> AccessTokenDto {
            let body = LoginRequestDto(userNameOrEmail: user.userName, password: "p@ssword")
            return try await application.getResponse(to: "/account/login", method: .POST,
                                                     headers: [Constants.twoFactorTokenHeader: code ?? ""], data: body, decodeTo: AccessTokenDto.self)
        }

        private func headers(_ credentials: AccessTokenDto) throws -> HTTPHeaders {
            let accessToken = try #require(credentials.accessToken)
            return ["Authorization": "Bearer \(accessToken)"]
        }

        private func accessStatus(_ credentials: AccessTokenDto) async throws -> HTTPResponseStatus {
            let response = try await application.sendRequest(to: "/account/email/verified", method: .GET, headers: self.headers(credentials))
            return response.status
        }

        private func refreshStatus(_ credentials: AccessTokenDto) async throws -> HTTPResponseStatus {
            let body = RefreshTokenDto(refreshToken: try #require(credentials.refreshToken))
            let response = try await application.sendRequest(to: "/account/refresh-token", method: .POST, body: body)
            return response.status
        }

        private func enableTwoFactorAuthentication(for user: User) async throws -> String {
            let tokenService = TwoFactorTokensService()
            let twoFactorToken = try tokenService.generate(for: user, withId: application.services.snowflakeService.generate())
            try await twoFactorToken.create(on: application.db)
            user.twoFactorEnabled = true
            try await user.update(on: application.db)

            let codes = try tokenService.generateTokens(key: twoFactorToken.key)
            return try #require(codes.dropFirst().first)
        }
    }
}
