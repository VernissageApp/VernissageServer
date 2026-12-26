//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Fluent

/// An explicitly addressed actor whose local user record was unavailable when the status arrived.
final class StatusActorRecipient: Model, @unchecked Sendable {
    static let schema: String = "StatusActorRecipients"

    @ID(custom: .id, generatedBy: .user)
    var id: Int64?

    @Parent(key: "statusId")
    var status: Status

    @Field(key: "activityPubProfile")
    var activityPubProfile: String

    init() { }

    convenience init(id: Int64, statusId: Int64, activityPubProfile: String) {
        self.init()
        self.id = id
        self.$status.id = statusId
        self.activityPubProfile = activityPubProfile
    }
}
