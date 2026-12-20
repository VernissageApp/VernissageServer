//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Fluent
import Vapor

final class TrustedDevice: Model, @unchecked Sendable {
    static let schema = "TrustedDevices"

    @ID(custom: .id, generatedBy: .user)
    var id: Int64?

    @Parent(key: "userId")
    var user: User

    @Field(key: "tokenHash")
    var tokenHash: String

    @Field(key: "expiryDate")
    var expiryDate: Date

    init() { }

    convenience init(id: Int64, userId: Int64, tokenHash: String, expiryDate: Date) {
        self.init()
        self.id = id
        self.$user.id = userId
        self.tokenHash = tokenHash
        self.expiryDate = expiryDate
    }
}
