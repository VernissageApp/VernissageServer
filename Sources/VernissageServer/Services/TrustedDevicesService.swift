//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Crypto
import Fluent
import Vapor

extension Application.Services {
    struct TrustedDevicesServiceKey: StorageKey {
        typealias Value = TrustedDevicesServiceType
    }

    var trustedDevicesService: TrustedDevicesServiceType {
        get {
            self.application.storage[TrustedDevicesServiceKey.self] ?? TrustedDevicesService()
        }
        nonmutating set {
            self.application.storage[TrustedDevicesServiceKey.self] = newValue
        }
    }
}

@_documentation(visibility: private)
protocol TrustedDevicesServiceType: Sendable {
    /// Issues a token and removes expired or replaced tokens for the user.
    ///
    /// The caller must verify the user's TOTP code before issuing a token.
    /// - Parameters:
    ///   - id: Unique identifier for the trusted device.
    ///   - userId: Identifier of the user whose device is being remembered.
    ///   - previousToken: Existing device token to replace, if present.
    ///   - database: Database transaction used to persist the device.
    /// - Returns: The new token for the cookie, with its expiration date. Only its hash is stored in the database.
    /// - Throws: Database errors.
    func issue(id: Int64, userId: Int64, replacing previousToken: String?, on database: Database) async throws -> TrustedDeviceToken

    /// Checks whether a device token is still valid for the specified user.
    /// - Parameters:
    ///   - token: Device token received from the client.
    ///   - userId: Identifier of the user signing in.
    ///   - database: Database to perform the lookup on.
    /// - Returns: True if the token belongs to the user and has not expired.
    /// - Throws: Database errors.
    func isTrusted(_ token: String, for userId: Int64, on database: Database) async throws -> Bool

    /// Revokes all remembered devices for the specified user.
    /// - Parameters:
    ///   - userId: Identifier of the user whose devices should be revoked.
    ///   - database: Database transaction used to revoke the devices.
    /// - Throws: Database errors.
    func revoke(for userId: Int64, on database: Database) async throws
}

/// Token returned to the client after successfully remembering a device.
struct TrustedDeviceToken: Sendable {
    let value: String
    let expiryDate: Date
}

/// A service for managing trusted devices used during two-factor authentication.
final class TrustedDevicesService: TrustedDevicesServiceType {

    func issue(id: Int64, userId: Int64, replacing previousToken: String?, on database: Database) async throws -> TrustedDeviceToken {
        let now = Date()
        let expiryDate = now.addingTimeInterval(30 * 24 * 60 * 60)
        var generator = SystemRandomNumberGenerator()
        let value = [UInt8].random(count: 32, using: &generator).hexEncodedString()

        let devices = TrustedDevice.query(on: database).filter(\.$user.$id == userId)
        let previousTokenHash = previousToken.map(self.hash)
        try await devices.group(.or) { group in
            group.filter(\.$expiryDate <= now)
            if let previousTokenHash {
                group.filter(\.$tokenHash == previousTokenHash)
            }
        }.delete()

        let device = TrustedDevice(id: id, userId: userId, tokenHash: self.hash(value), expiryDate: expiryDate)
        try await device.create(on: database)
        return TrustedDeviceToken(value: value, expiryDate: expiryDate)
    }

    func isTrusted(_ token: String, for userId: Int64, on database: Database) async throws -> Bool {
        try await TrustedDevice.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$tokenHash == self.hash(token))
            .filter(\.$expiryDate > Date())
            .first() != nil
    }

    func revoke(for userId: Int64, on database: Database) async throws {
        try await TrustedDevice.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()
    }

    private func hash(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).hexEncodedString()
    }
}
