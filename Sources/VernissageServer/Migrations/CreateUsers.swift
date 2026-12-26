//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import SQLKit
import SQLiteKit

extension User {
    struct CreateUsers: AsyncMigration {

        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field(.id, .int64, .identifier(auto: false))
                .field("isLocal", .bool, .required)
                .field("userName", .varchar(50), .required)
                .field("account", .string, .required)
                .field("activityPubProfile", .string, .required)
                .field("email", .string)
                .field("name", .varchar(100))
                .field("password", .varchar(100))
                .field("salt", .varchar(100))
                .field("emailWasConfirmed", .bool)
                .field("isBlocked", .bool, .required)
                .field("isApproved", .bool, .required)
                .field("locale", .varchar(5), .required)
                .field("emailConfirmationGuid", .string)
                .field("gravatarHash", .string)
                .field("privateKey", .string)
                .field("publicKey", .string)
                .field("manuallyApprovesFollowers", .bool)
                .field("forgotPasswordGuid", .varchar(100))
                .field("forgotPasswordDate", .datetime)
                .field("bio", .varchar(500))
                .field("userNameNormalized", .varchar(50), .required)
                .field("accountNormalized", .string, .required)
                .field("emailNormalized", .string)
                .field("activityPubProfileNormalized", .string, .required)
                .field("avatarFileName", .varchar(100))
                .field("reason", .varchar(500))
                .field("createdAt", .datetime)
                .field("updatedAt", .datetime)
                .field("deletedAt", .datetime)
                .unique(on: "userName")
                .unique(on: "account")
                .unique(on: "email")
                .create()

            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(User.schema)_userNameIndex")
                    .on(User.schema)
                    .column("userNameNormalized")
                    .run()

                try await sqlDatabase
                    .create(index: "\(User.schema)_accountIndex")
                    .on(User.schema)
                    .column("accountNormalized")
                    .run()

                try await sqlDatabase
                    .create(index: "\(User.schema)_emailIndex")
                    .on(User.schema)
                    .column("emailNormalized")
                    .run()

                try await sqlDatabase
                    .create(index: "\(User.schema)_activityPubProfileIndex")
                    .on(User.schema)
                    .column("activityPubProfileNormalized")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            try await database.schema(User.schema).delete()
        }
    }

    struct UsersHeaderField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("headerFileName", .string)
                .update()

            try await database
                .schema(User.schema)
                .field("statusesCount", .int, .required, .sql(.default(0)))
                .update()

            try await database
                .schema(User.schema)
                .field("followersCount", .int, .required, .sql(.default(0)))
                .update()
            try await database
                .schema(User.schema)
                .field("followingCount", .int, .required, .sql(.default(0)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("headerFileName")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("statusesCount")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("followersCount")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("followingCount")
                .update()
        }
    }

    struct AddSharedInboxUrl: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("sharedInbox", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("sharedInbox")
                .update()
        }
    }

    struct AddUserInboxUrl: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("userInbox", .string)
                .update()

            try await database
                .schema(User.schema)
                .field("userOutbox", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("userInbox")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("userOutbox")
                .update()
        }
    }

    struct ChangeBioLength: AsyncMigration {
        func prepare(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }

            try await database
                .schema(User.schema)
                .updateField("bio", .varchar(10_000))
                .update()
        }

        func revert(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }

            try await database
                .schema(User.schema)
                .updateField("bio", .varchar(500))
                .update()
        }
    }

    struct CreateQueryNormalized: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("queryNormalized", .string, .required, .sql(.default("")))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("queryNormalized")
                .update()
        }
    }

    struct CreateLastLoginDate: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("lastLoginDate", .datetime)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("lastLoginDate")
                .update()
        }
    }

    struct CreateTwoFactorEnabledField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("twoFactorEnabled", .bool, .required, .sql(.default(false)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("twoFactorEnabled")
                .update()
        }
    }

    struct AddUrl: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("url", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("url")
                .update()
        }
    }

    struct AddPhotosCount: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("photosCount", .int, .required, .sql(.default(0)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("photosCount")
                .update()
        }
    }

    struct AddUserTypeField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("userType", .int, .required, .sql(.default(1)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("userType")
                .update()
        }
    }

    struct CreatePublishedAt: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("publishedAt", .datetime)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("publishedAt")
                .update()
        }
    }

    struct AddIsSupporterField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("isSupporter", .bool, .required, .sql(.default(false)))
                .update()

            try await database
                .schema(User.schema)
                .field("isSupporterFlagEnabled", .bool, .required, .sql(.default(false)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("isSupporterFlagEnabled")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("isSupporter")
                .update()
        }
    }

    struct AddIncludeInSearchEngines: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("includePublicPostsInSearchEngines", .bool, .required, .sql(.default(false)))
                .update()

            try await database
                .schema(User.schema)
                .field("includeProfilePageInSearchEngines", .bool, .required, .sql(.default(false)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("includePublicPostsInSearchEngines")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("includeProfilePageInSearchEngines")
                .update()
        }
    }

    struct AddMovedToField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("movedToUserId", .int64, .references(User.schema, "id"))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("movedToUserId")
                .update()
        }
    }

    struct AddDeletionAttemptsFields: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("lastDeletionAttemptAt", .datetime)
                .update()

            try await database
                .schema(User.schema)
                .field("deletionAttemptsCount", .int)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("deletionAttemptsCount")
                .update()

            try await database
                .schema(User.schema)
                .deleteField("lastDeletionAttemptAt")
                .update()
        }
    }

    struct AddFeaturedField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("featured", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("featured")
                .update()
        }
    }
    
    struct CreateMovedToUserIdIndex: AsyncMigration {
        func prepare(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(User.schema)_movedToUserIdIndex")
                    .on(User.schema)
                    .column("movedToUserId")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(User.schema)_movedToUserIdIndex")
                    .on(User.schema)
                    .run()
            }
        }
    }

    struct AddIsSuppressedField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("isSuppressed", .bool, .required, .sql(.default(false)))
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("isSuppressed")
                .update()
        }
    }

    struct ClearDeletedLocalUserDetails: AsyncMigration {
        func prepare(on database: Database) async throws {
            // Clear contact and profile details of already deleted local accounts without retaining a copy.
            try await User.query(on: database)
                .withDeleted()
                .filter(\.$isLocal == true)
                .filter(\.$deletedAt != nil)
                .set([
                    "email": .null,
                    "emailNormalized": .null,
                    "name": .null,
                    "bio": .null,
                    "reason": .null,
                    "queryNormalized": .bind("")
                ])
                .update()
        }

        func revert(on database: Database) async throws {
            // Cleared contact and profile details cannot be recovered.
        }
    }

    struct AddUserFollowersField: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .field("userFollowers", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(User.schema)
                .deleteField("userFollowers")
                .update()
        }
    }
}
