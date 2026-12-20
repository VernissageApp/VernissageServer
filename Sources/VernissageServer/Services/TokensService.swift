//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import FluentSQL

extension Application.Services {
    struct TokensServiceKey: StorageKey {
        typealias Value = TokensServiceType
    }

    var tokensService: TokensServiceType {
        get {
            self.application.storage[TokensServiceKey.self] ?? TokensService()
        }
        nonmutating set {
            self.application.storage[TokensServiceKey.self] = newValue
        }
    }
}

@_documentation(visibility: private)
protocol TokensServiceType: Sendable {

    /// Creates new access and refresh tokens for a user.
    /// - Parameters:
    ///   - user: The user entity for whom tokens are generated.
    ///   - useCookies: Whether to use cookies for token delivery.
    ///   - useLongAccessToken: Whether to use a long-lived access token.
    ///   - application: The application for which the token is generated.
    ///   - scopes: Array of scopes assigned to the token.
    ///   - request: The Vapor request context.
    /// - Returns: Entity ``AccessTokens`` containing all generated tokens and metadata.
    /// - Throws: Errors related to token creation or database operations.
    func createAccessTokens(forUser user: User,
                            useCookies: Bool?,
                            useLongAccessToken: Bool,
                            useApplication application: String?,
                            useScopes scopes: [String]?,
                            on request: Request) async throws -> AccessTokens

    /// Updates (refreshes) existing access and refresh tokens.
    /// - Parameters:
    ///   - refreshToken: The current refresh token value identifying the session.
    ///   - regenerateRefreshToken: Whether to generate a new refresh token.
    ///   - useCookies: Whether to use cookies for token delivery.
    ///   - useLongAccessToken: Whether to use a long-lived access token.
    ///   - application: The application for which the token is generated.
    ///   - scopes: Array of scopes assigned to the token.
    ///   - request: The Vapor request context.
    /// - Returns: Entity ``AccessTokens`` containing refreshed tokens and metadata.
    /// - Throws: Errors related to token validation, creation, or database operations.
    func updateAccessTokens(refreshToken: String,
                            regenerateRefreshToken: Bool?,
                            useCookies: Bool?,
                            useLongAccessToken: Bool,
                            useApplication application: String?,
                            useScopes scopes: [String]?,
                            on request: Request) async throws -> AccessTokens

    /// Validates the server-side session belonging to a signed access token.
    /// - Parameters:
    ///   - payload: Verified JWT payload.
    ///   - database: Database used to check the session and current account.
    /// - Returns: The authenticated payload with current account information and roles.
    /// - Throws: Unauthorized if the session is invalid, or forbidden if the account is blocked or unapproved.
    func validateAccessSession(for payload: UserPayload, on database: Database) async throws -> UserPayload

    /// Revokes the session identified by the credentials supplied to the logout endpoint.
    /// - Parameter request: The incoming request containing the access or refresh token.
    /// - Throws: Database errors.
    func revokeCurrentSession(on request: Request) async throws

    /// Locks the account row before a transactional change that affects authorization.
    /// - Parameters:
    ///   - userId: Identifier of the account to lock.
    ///   - database: The active database transaction.
    /// - Throws: Database errors.
    func lockUser(userId: Int64, on database: Database) async throws

    /// Revokes all active sessions of the specified user within an account transaction.
    /// - Parameters:
    ///   - userId: Identifier of the user whose sessions are to be revoked.
    ///   - database: Database transaction used to update the sessions.
    /// - Throws: Database errors.
    func revokeRefreshTokens(forUserId userId: Int64, on database: Database) async throws
}

/// A service for managing authorization tokens.
final class TokensService: TokensServiceType {

    private struct AccessSessionRow: Decodable {
        let userName: String
        let name: String?
        let email: String?
        let locale: String
        let movedToUserId: Int64?
        let isBlocked: Bool
        let isApproved: Bool
        let roleCode: String?
    }

    private let refreshTokenTime: TimeInterval = 30 * 24 * 60 * 60      // 30 days
    private let shortAccessTokenTime: TimeInterval = 60 * 60            // 1 hour
    private let longAccessTokenTime: TimeInterval = 7 * 24 * 60 * 60    // 7 days
    
    private func validateRefreshToken(refreshToken: String, on database: Database) async throws -> RefreshToken {
        let refreshTokenFromDb = try await RefreshToken.query(on: database).filter(\.$token == refreshToken).first()

        guard let refreshToken = refreshTokenFromDb else {
            throw EntityNotFoundError.refreshTokenNotFound
        }

        if refreshToken.revoked {
            throw RefreshTokenError.refreshTokenRevoked
        }

        let currentDate = Date()
        if refreshToken.expiryDate <= currentDate {
            throw RefreshTokenError.refreshTokenExpired
        }
        
        return refreshToken
    }
    
    public func createAccessTokens(forUser user: User,
                                   useCookies: Bool? = false,
                                   useLongAccessToken: Bool = false,
                                   useApplication application: String?,
                                   useScopes scopes: [String]? = nil,
                                   on request: Request) async throws -> AccessTokens {
        let userId = try user.requireID()

        return try await request.db.transaction { database in
            // Serialize new sessions with account changes and session revocation.
            try await self.lockUser(userId: userId, on: database)
            let currentUser = try await self.getActiveUser(userId: userId, on: database)

            guard currentUser.password == user.password, currentUser.twoFactorEnabled == user.twoFactorEnabled else {
                throw Abort(.unauthorized)
            }

            let refreshTokenExpirationDate = Date().addingTimeInterval(self.refreshTokenTime)
            let id = request.application.services.snowflakeService.generate()
            let refreshToken = try await self.createRefreshToken(id: id, forUser: currentUser,
                                                                 with: refreshTokenExpirationDate, on: database)

            return try await self.createAccessTokens(forUser: currentUser,
                                                     session: refreshToken,
                                                     useCookies: useCookies,
                                                     useLongAccessToken: useLongAccessToken,
                                                     application: application,
                                                     scopes: scopes,
                                                     on: request)
        }
    }
    
    public func updateAccessTokens(refreshToken: String,
                                   regenerateRefreshToken: Bool? = true,
                                   useCookies: Bool? = false,
                                   useLongAccessToken: Bool = false,
                                   useApplication application: String?,
                                   useScopes scopes: [String]? = nil,
                                   on request: Request) async throws -> AccessTokens {
        let session = try await self.validateRefreshToken(refreshToken: refreshToken, on: request.db)
        let userId = session.$user.id
        let sessionId = try session.requireID()

        return try await request.db.transaction { database in
            // Revalidate the original refresh token under the account lock before rotating it.
            try await self.lockUser(userId: userId, on: database)
            let currentSession = try await self.validateRefreshToken(refreshToken: refreshToken, on: database)
            guard currentSession.id == sessionId, currentSession.$user.id == userId else {
                throw Abort(.unauthorized)
            }

            let currentUser = try await self.getActiveUser(userId: userId, on: database)
            let refreshTokenExpirationDate = Date().addingTimeInterval(self.refreshTokenTime)
            try await self.updateRefreshToken(forToken: currentSession,
                                              with: refreshTokenExpirationDate,
                                              regenerate: regenerateRefreshToken == true,
                                              on: database)

            return try await self.createAccessTokens(forUser: currentUser,
                                                     session: currentSession,
                                                     useCookies: useCookies,
                                                     useLongAccessToken: useLongAccessToken,
                                                     application: application,
                                                     scopes: scopes,
                                                     on: request)
        }
    }
    
    public func validateAccessSession(for payload: UserPayload, on database: Database) async throws -> UserPayload {
        guard let userId = payload.id.toId(), let sessionId = payload.sessionId?.toId() else {
            throw Abort(.unauthorized)
        }

        guard let sql = database as? SQLDatabase else {
            throw Abort(.internalServerError, reason: "Session validation requires SQL.")
        }

        let now = Date()

        // Read the session, account and roles from one database snapshot. Left joins also support users without roles.
        let rows = try await sql.raw("""
            SELECT
                \(ident: "u").\(ident: "userName"),
                \(ident: "u").\(ident: "name"),
                \(ident: "u").\(ident: "email"),
                \(ident: "u").\(ident: "locale"),
                \(ident: "u").\(ident: "movedToUserId"),
                \(ident: "u").\(ident: "isBlocked"),
                \(ident: "u").\(ident: "isApproved"),
                \(ident: "r").\(ident: "code") AS \(ident: "roleCode")
            FROM \(ident: RefreshToken.schema) \(ident: "s")
                INNER JOIN \(ident: User.schema) \(ident: "u")
                    ON \(ident: "u").\(ident: "id") = \(ident: "s").\(ident: "userId")
                LEFT JOIN \(ident: UserRole.schema) \(ident: "ur")
                    ON \(ident: "ur").\(ident: "userId") = \(ident: "u").\(ident: "id")
                LEFT JOIN \(ident: Role.schema) \(ident: "r")
                    ON \(ident: "r").\(ident: "id") = \(ident: "ur").\(ident: "roleId")
                    AND (\(ident: "r").\(ident: "deletedAt") IS NULL OR \(ident: "r").\(ident: "deletedAt") > \(bind: now))
            WHERE
                \(ident: "s").\(ident: "id") = \(bind: sessionId)
                AND \(ident: "s").\(ident: "userId") = \(bind: userId)
                AND \(ident: "s").\(ident: "revoked") = \(bind: false)
                AND \(ident: "s").\(ident: "expiryDate") > \(bind: now)
                AND (\(ident: "u").\(ident: "deletedAt") IS NULL OR \(ident: "u").\(ident: "deletedAt") > \(bind: now))
            """).all(decoding: AccessSessionRow.self)

        guard let user = rows.first else {
            throw Abort(.unauthorized)
        }

        try self.validateAccountState(isBlocked: user.isBlocked, isApproved: user.isApproved)

        // Keep the signed session and OAuth claims while updating account information from the database.
        var currentPayload = payload
        currentPayload.roles = rows.compactMap(\.roleCode)
        currentPayload.userName = user.userName
        currentPayload.name = user.name
        currentPayload.email = user.email
        currentPayload.locale = user.locale
        currentPayload.isMovedTo = user.movedToUserId != nil

        return currentPayload
    }

    public func revokeCurrentSession(on request: Request) async throws {
        // A valid access token identifies the session even if the refresh token has been rotated.
        if let accessToken = UserAuthenticator.getAccessToken(request: request),
           let payload = try? await request.jwt.verify(accessToken, as: UserPayload.self),
           let sessionId = payload.sessionId?.toId(), let userId = payload.id.toId() {
            try await self.revokeSession(sessionId: sessionId, userId: userId, on: request.db)
            return
        }

        // Logout must also work when the access token has expired.
        let refreshToken: String? = if let cookie = request.cookies[Constants.refreshTokenName], !cookie.string.isEmpty {
            cookie.string
        } else {
            (try? request.content.decode(RefreshTokenDto.self))?.refreshToken
        }
        if let refreshToken, !refreshToken.isEmpty,
           let session = try await RefreshToken.query(on: request.db)
                .filter(\.$token == refreshToken)
                .first() {
            try await self.revokeSession(sessionId: session.requireID(), userId: session.$user.id, on: request.db)
        }
    }

    private func revokeSession(sessionId: Int64, userId: Int64, on database: Database) async throws {
        try await database.transaction { transaction in
            try await self.lockUser(userId: userId, on: transaction)
            try await RefreshToken.query(on: transaction)
                .filter(\.$id == sessionId)
                .filter(\.$user.$id == userId)
                .set(\.$revoked, to: true)
                .update()
        }
    }

    public func revokeRefreshTokens(forUserId userId: Int64, on database: Database) async throws {
        try await self.lockUser(userId: userId, on: database)
        try await RefreshToken.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$revoked == false)
            .set(\.$revoked, to: true)
            .update()
    }

    private func getActiveUser(userId: Int64, on database: Database) async throws -> User {
        guard let user = try await User.query(on: database)
            .filter(\.$id == userId)
            .with(\.$roles)
            .first() else {
            throw EntityNotFoundError.userNotFound
        }

        try self.validateAccountState(isBlocked: user.isBlocked, isApproved: user.isApproved)

        return user
    }

    private func validateAccountState(isBlocked: Bool, isApproved: Bool) throws {
        if isBlocked {
            throw LoginError.userAccountIsBlocked
        }

        if !isApproved {
            throw LoginError.userAccountIsNotApproved
        }
    }

    public func lockUser(userId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            throw Abort(.internalServerError, reason: "Session persistence requires SQL.")
        }

        // Acquire the account write lock before reading or changing sessions on PostgreSQL and SQLite.
        try await sql.raw("""
            UPDATE \(ident: User.schema) SET \(ident: "updatedAt") = \(ident: "updatedAt")
            WHERE \(ident: "id") = \(bind: userId)
            """).run()
    }

    private func createRefreshToken(id: Int64, forUser user: User, with expirationDate: Date, on database: Database) async throws -> RefreshToken {
        guard let userId = user.id else {
            throw RefreshTokenError.userIdNotSpecified
        }

        let token = String.createRandomString(length: 40)
        let refreshToken = RefreshToken(id: id, userId: userId, token: token, expiryDate: expirationDate)

        try await refreshToken.save(on: database)
        return refreshToken
    }
    
    private func createXsrfToken() -> String {
        return String.createRandomString(length: 64)
    }

    private func updateRefreshToken(forToken refreshToken: RefreshToken, with expirationDate: Date, regenerate: Bool, on database: Database) async throws {
        refreshToken.token = regenerate ? String.createRandomString(length: 40) : refreshToken.token
        refreshToken.expiryDate = expirationDate

        try await refreshToken.save(on: database)
    }
    
    private func createAccessTokens(forUser user: User,
                                    session: RefreshToken,
                                    useCookies: Bool?,
                                    useLongAccessToken: Bool,
                                    application: String?,
                                    scopes: [String]?,
                                    on request: Request) async throws -> AccessTokens {

        guard let userId = user.id else {
            throw Abort(.unauthorized)
        }
        
        let accessTokenExpirationDate = Date().addingTimeInterval(useLongAccessToken ? self.longAccessTokenTime : self.shortAccessTokenTime)
        let baseImagesPath = request.application.services.storageService.getBaseImagesPath(on: request.executionContext)
        let avatarUrl = self.getAvatarUrl(user: user, baseImagesPath: baseImagesPath)
        let headerUrl = self.getHeaderUrl(user: user, baseImagesPath: baseImagesPath)

        let authorizationPayload = UserPayload(
            id: "\(userId)",
            sessionId: String(try session.requireID()),
            userName: user.userName,
            email: user.email,
            name: user.name,
            exp: accessTokenExpirationDate,
            avatarUrl: avatarUrl,
            headerUrl: headerUrl,
            roles: user.roles.map { $0.code },
            scopes: scopes,
            application: application ?? Constants.applicationName,
            locale: user.locale,
            isMovedTo: user.$movedTo.id != nil
        )

        let accessToken = try await request.jwt.sign(authorizationPayload)

        return AccessTokens(accessToken: accessToken,
                            refreshToken: session.token,
                            xsrfToken: self.createXsrfToken(),
                            accessTokenExpirationDate: accessTokenExpirationDate,
                            refreshTokenExpirationDate: session.expiryDate,
                            userPayload: authorizationPayload,
                            useCookies: useCookies == true)
    }
    
    private func getAvatarUrl(user: User, baseImagesPath: String) -> String? {
        guard let avatarFileName = user.avatarFileName else {
            return nil
        }
        
        return baseImagesPath.finished(with: "/") + avatarFileName
    }
    
    private func getHeaderUrl(user: User, baseImagesPath: String) -> String? {
        guard let headerFileName = user.headerFileName else {
            return nil
        }
        
        return baseImagesPath.finished(with: "/") + headerFileName
    }
}
