//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Fluent

extension StatusActorRecipient {
    struct CreateStatusActorRecipients: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database.schema(StatusActorRecipient.schema)
                .field(.id, .int64, .identifier(auto: false))
                .field("statusId", .int64, .required, .references(Status.schema, "id", onDelete: .cascade))
                .field("activityPubProfile", .string, .required)
                .unique(on: "statusId", "activityPubProfile")
                .create()
        }

        func revert(on database: Database) async throws {
            try await database.schema(StatusActorRecipient.schema).delete()
        }
    }
}
