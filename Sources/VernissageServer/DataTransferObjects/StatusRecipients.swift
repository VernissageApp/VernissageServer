//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

/// Explicit recipients resolved to database IDs and remote actors known only by their ActivityPub URI.
typealias StatusRecipients = (userIds: Set<Int64>, actorIds: Set<String>)
