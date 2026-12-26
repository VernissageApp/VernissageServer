//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent

/// An authenticator that verifies the JWT and its associated server-side session.
///
/// Reads the token from the `access-token` cookie or the `Authorization: Bearer` header.
struct UserAuthenticator: AsyncRequestAuthenticator {
    typealias User = UserPayload
    
    func authenticate(request: Vapor.Request) async throws {
        guard let accessToken = Self.getAccessToken(request: request) else {
            return
        }
        
        let authorizationPayload = try await request.jwt.verify(accessToken, as: UserPayload.self)
        let tokensService = request.application.services.tokensService
        let currentPayload = try await tokensService.validateAccessSession(for: authorizationPayload, on: request.db)

        request.auth.login(currentPayload)
    }
    
    static func getAccessToken(request: Vapor.Request) -> String? {
        if let cookieAccessToken = request.cookies[Constants.accessTokenName], cookieAccessToken.string.isEmpty == false {
            return cookieAccessToken.string
        }
        
        if let bearerAuthorization = request.headers.bearerAuthorization {
            return bearerAuthorization.token
        }
        
        return nil
    }
}
