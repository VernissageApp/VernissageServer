//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import SQLKit
import SQLiteKit

extension Status {
    struct CreateStatuses: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field(.id, .int64, .identifier(auto: false))
                .field("note", .string)
                .field("visibility", .int, .required)
                .field("sensitive", .bool, .required)
                .field("contentWarning", .varchar(100))
                .field("commentsDisabled", .bool, .required)
                .field("userId", .int64, .required, .references(User.schema, "id"))
                .field("replyToStatusId", .int64, .references(Status.schema, "id"))
                .field("createdAt", .datetime)
                .field("updatedAt", .datetime)
                .create()
            
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(Status.schema)_visibilityIndex")
                    .on(Status.schema)
                    .column("userId")
                    .column("visibility")
                    .run()
            }
        }
        
        func revert(on database: Database) async throws {
            try await database.schema(Status.schema).delete()
        }
    }
    
    struct CreateActivityPubColumns: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("isLocal", .bool, .required, .sql(.default(true)))
                .update()
            
            try await database
                .schema(Status.schema)
                .field("activityPubId", .string, .required)
                .update()
            
            try await database
                .schema(Status.schema)
                .field("activityPubUrl", .string, .required)
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("isLocal")
                .update()
            
            try await database
                .schema(Status.schema)
                .deleteField("activityPubId")
                .update()
            
            try await database
                .schema(Status.schema)
                .deleteField("activityPubUrl")
                .update()
        }
    }
    
    struct CreateReblogColumn: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("reblogId", .int64, .references(Status.schema, "id"))
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("reblogId")
                .update()
        }
    }
        
    struct CreateCounters: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("repliesCount", .int, .required, .sql(.default(0)))
                .update()
            
            try await database
                .schema(Status.schema)
                .field("reblogsCount", .int, .required, .sql(.default(0)))
                .update()
            
            try await database
                .schema(Status.schema)
                .field("favouritesCount", .int, .required, .sql(.default(0)))
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("repliesCount")
                .update()
            
            try await database
                .schema(Status.schema)
                .deleteField("reblogsCount")
                .update()
            
            try await database
                .schema(Status.schema)
                .deleteField("favouritesCount")
                .update()
        }
    }
    
    struct CreateApplicationColumn: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("application", .varchar(100))
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("application")
                .update()
        }
    }
    
    struct CreateCategoryColumn: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("categoryId", .int64, .references(Category.schema, "id"))
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("categoryId")
                .update()
        }
    }
    
    struct CreateMainReplyToStatusColumn: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("mainReplyToStatusId", .int64, .references(Status.schema, "id"))
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("mainReplyToStatusId")
                .update()
        }
    }
    
    struct AddActivityPubIdUniqueIndex: AsyncMigration {
        func prepare(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }
            
            try await database
                .schema(Status.schema)
                .unique(on: "activityPubId")
                .update()
        }
        
        func revert(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }
            
            try await database
                .schema(Status.schema)
                .deleteUnique(on: "activityPubId")
                .update()
        }
    }
    
    struct CreatePublishedAt: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("publishedAt", .datetime)
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("publishedAt")
                .update()
        }
    }
    
    struct CreateUpdatedByUserAt: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("updatedByUserAt", .datetime)
                .update()
        }
        
        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("updatedByUserAt")
                .update()
        }
    }

    struct CreatePinnedAt: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("pinnedAt", .datetime)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("pinnedAt")
                .update()
        }
    }

    struct CreatePinnedAtIndex: AsyncMigration {
        func prepare(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(Status.schema)_userId_pinnedAtIndex")
                    .on(Status.schema)
                    .column("userId")
                    .column("pinnedAt")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_userId_pinnedAtIndex")
                    .on(Status.schema)
                    .run()
            }
        }
    }
    
    struct CreateForeignIndexes: AsyncMigration {
        func prepare(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(Status.schema)_replyToStatusIdIndex")
                    .on(Status.schema)
                    .column("replyToStatusId")
                    .run()
                
                try await sqlDatabase
                    .create(index: "\(Status.schema)_reblogIdIndex")
                    .on(Status.schema)
                    .column("reblogId")
                    .run()
                
                try await sqlDatabase
                    .create(index: "\(Status.schema)_mainReplyToStatusIdIndex")
                    .on(Status.schema)
                    .column("mainReplyToStatusId")
                    .run()
                
                try await sqlDatabase
                    .create(index: "\(Status.schema)_categoryIdIndex")
                    .on(Status.schema)
                    .column("categoryId")
                    .run()
                
                try await sqlDatabase
                    .create(index: "\(Status.schema)_isLocalIndex")
                    .on(Status.schema)
                    .column("isLocal")
                    .run()
            }
        }
        
        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_replyToStatusIdIndex")
                    .on(Status.schema)
                    .run()
                
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_reblogIdIndex")
                    .on(Status.schema)
                    .run()
                
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_mainReplyToStatusIdIndex")
                    .on(Status.schema)
                    .run()
                
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_categoryIdIndex")
                    .on(Status.schema)
                    .run()
                
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_isLocalIndex")
                    .on(Status.schema)
                    .run()
            }
        }
    }
    
    struct CreateActivityPubUrlIndex: AsyncMigration {
        func prepare(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(Status.schema)_activityPubUrlIndex")
                    .on(Status.schema)
                    .column("activityPubUrl")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_activityPubUrlIndex")
                    .on(Status.schema)
                    .run()
            }
        }
    }

    struct ChangeContentWarningType: AsyncMigration {
        func prepare(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }

            try await database
                .schema(Status.schema)
                .updateField("contentWarning", .string)
                .update()

            try await database
                .schema(StatusHistory.schema)
                .updateField("contentWarning", .string)
                .update()
        }

        func revert(on database: Database) async throws {
            // SQLite only supports adding columns in ALTER TABLE statements.
            if let _ = database as? SQLiteDatabase {
                return
            }

            try await database
                .schema(Status.schema)
                .updateField("contentWarning", .varchar(100))
                .update()

            try await database
                .schema(StatusHistory.schema)
                .updateField("contentWarning", .varchar(100))
                .update()
        }
    }

    struct AddDirectConversation: AsyncMigration {
        func prepare(on database: Database) async throws {
            // SQLite requires a separate ALTER TABLE statement for each column.
            try await database.schema(Status.schema)
                .field("directConversationId", .int64, .references(DirectConversation.schema, "id", onDelete: .setNull))
                .update()

            try await database.schema(Status.schema)
                .field("replyToActivityPubId", .string)
                .update()

            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .create(index: "\(Status.schema)_directConversationIdIdIndex")
                    .on(Status.schema)
                    .column("directConversationId")
                    .column("id")
                    .run()

                try await sqlDatabase
                    .create(index: "\(Status.schema)_replyToActivityPubIdIndex")
                    .on(Status.schema)
                    .column("replyToActivityPubId")
                    .run()
            }
        }

        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_directConversationIdIdIndex")
                    .run()

                try await sqlDatabase
                    .drop(index: "\(Status.schema)_replyToActivityPubIdIndex")
                    .run()
            }

            try await database.schema(Status.schema)
                .deleteField("directConversationId")
                .update()

            try await database.schema(Status.schema)
                .deleteField("replyToActivityPubId")
                .update()
        }
    }

    struct CreateReblogUserIndex: AsyncMigration {
        func prepare(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase.raw("""
                    CREATE INDEX \(ident: "\(Status.schema)_reblogId_userIdIndex")
                    ON \(ident: Status.schema) (\(ident: "reblogId"), \(ident: "userId"))
                    WHERE \(ident: "reblogId") IS NOT NULL
                    """).run()
            }
        }

        func revert(on database: Database) async throws {
            if let sqlDatabase = database as? SQLDatabase {
                try await sqlDatabase
                    .drop(index: "\(Status.schema)_reblogId_userIdIndex")
                    .on(Status.schema)
                    .run()
            }
        }
    }

    struct AddActivityPubUpdatedAt: AsyncMigration {
        func prepare(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .field("activityPubUpdatedAt", .datetime)
                .update()
        }

        func revert(on database: Database) async throws {
            try await database
                .schema(Status.schema)
                .deleteField("activityPubUpdatedAt")
                .update()
        }
    }
}
