//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor

struct ForgotPasswordRequestDto {
    /// Email which has been used during registration.
    var email: String
    
    /// Base URL of the web application. It must match the configured instance address.
    var redirectBaseUrl: String
}

extension ForgotPasswordRequestDto: Content { }

extension ForgotPasswordRequestDto: Validatable {
    static func validations(_ validations: inout Validations) {
        validations.add("email", as: String.self, is: .email)
        validations.add("redirectBaseUrl", as: String.self, is: .url)
    }
}

extension ForgotPasswordRequestDto {
    /// Validates the requested reset destination and returns the canonical server-controlled base URL.
    /// Local development and testing also allow the web application's port on the configured loopback host.
    func validatedRedirectBaseUrl(baseAddress: String, environment: Environment) throws -> String {
        guard var allowed = Self.normalizedBaseUrl(baseAddress) else {
            throw Abort(.internalServerError, reason: "The configured instance base address is invalid.")
        }

        guard let requested = Self.normalizedBaseUrl(self.redirectBaseUrl) else {
            throw ForgotPasswordError.invalidRedirectBaseUrl
        }

        if requested != allowed,
           environment == .development || environment == .testing,
           ["localhost", "127.0.0.1", "[::1]", "::1"].contains(allowed.host ?? ""),
           requested.port == 4200 {
            allowed.port = 4200
        }

        // Compare complete URL components rather than a textual prefix and use only the trusted address in the email.
        guard requested == allowed, let redirectBaseUrl = allowed.string else {
            throw ForgotPasswordError.invalidRedirectBaseUrl
        }

        return redirectBaseUrl
    }

    private static func normalizedBaseUrl(_ address: String) -> URLComponents? {
        guard var components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host?.lowercased(), host.isEmpty == false,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.port.map({ (1...65535).contains($0) }) ?? true else {
            return nil
        }

        components.scheme = scheme
        components.host = host

        if components.port == (scheme == "https" ? 443 : 80) {
            components.port = nil
        }

        if components.percentEncodedPath.hasSuffix("/") {
            components.percentEncodedPath.removeLast()
        }

        return components.url != nil ? components : nil
    }
}
