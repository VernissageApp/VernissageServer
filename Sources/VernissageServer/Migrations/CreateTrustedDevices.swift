//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Fluent
import SQLKit

extension TrustedDevice {
    struct CreateTrustedDevices: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database.schema(TrustedDevice.schema)
                .field(.id, .int64, .identifier(auto: false))
                .field("userId", .int64, .required, .references(User.schema, "id", onDelete: .cascade))
                .field("tokenHash", .string, .required)
                .field("expiryDate", .datetime, .required)
                .unique(on: "tokenHash", name: "TrustedDevicesTokenHashUnique")
                .create()

            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase.create(index: "TrustedDevicesUserIdIndex")
                    .on(TrustedDevice.schema)
                    .column("userId")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            try await database.schema(TrustedDevice.schema).delete()
        }
    }
}
