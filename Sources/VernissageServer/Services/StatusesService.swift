//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import FluentSQL
import Queues
import ActivityPubKit
import SwiftGD

extension Application.Services {
    struct StatusesServiceKey: StorageKey {
        typealias Value = StatusesServiceType
    }

    var statusesService: StatusesServiceType {
        get {
            self.application.storage[StatusesServiceKey.self] ?? StatusesService()
        }
        nonmutating set {
            self.application.storage[StatusesServiceKey.self] = newValue
        }
    }
}

@_documentation(visibility: private)
protocol StatusesServiceType: Sendable {
    /// Retrieves a status by its ActivityPub Id.
    ///
    /// - Parameters:
    ///   - activityPubId: The ActivityPub identifier of the status.
    ///   - database: The database to query against.
    /// - Returns: The matching status or nil if not found.
    /// - Throws: An error if the database query fails.
    func get(activityPubId: String, on database: Database) async throws -> Status?

    /// Retrieves a status by its internal Id.
    ///
    /// - Parameters:
    ///   - id: The internal identifier of the status.
    ///   - database: The database to query against.
    /// - Returns: The matching status or nil if not found.
    /// - Throws: An error if the database query fails.
    func get(id: Int64, on database: Database) async throws -> Status?

    /// Retrieves multiple statuses by an array of internal Ids.
    ///
    /// - Parameters:
    ///   - ids: An array of internal status identifiers.
    ///   - database: The database to query against.
    /// - Returns: An array of matching statuses.
    /// - Throws: An error if the database query fails.
    func get(ids: [Int64], on database: Database) async throws -> [Status]

    /// Retrieves all statuses for a given user.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - database: The database to query against.
    /// - Returns: An array of statuses for the user.
    /// - Throws: An error if the database query fails.
    func all(userId: Int64, on database: Database) async throws -> [Status]

    /// Counts the total number of statuses for a given user.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - database: The database to query against.
    /// - Returns: The count of statuses.
    /// - Throws: An error if the database query fails.
    func count(for userId: Int64, on database: Database) async throws -> Int

    /// Counts statuses based on whether only comments should be counted.
    ///
    /// - Parameters:
    ///   - onlyComments: If true, count only comments; otherwise, count only non-comments.
    ///   - database: The database to query against.
    /// - Returns: The count of statuses or comments.
    /// - Throws: An error if the database query fails.
    func count(onlyComments: Bool, on database: Database) async throws -> Int

    /// Returns number of seconds user has to wait before creating a new status according to anti-flood limits.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - isSilent: `true` for silent status creation mode, `false` for regular mode.
    ///   - isComment: `true` when new status is a comment (has `replyToStatusId`), `false` otherwise.
    ///   - context: The execution context for database and services.
    /// - Returns: Number of seconds to wait. `0` means creating a new status is allowed now.
    /// - Throws: An error if the database query fails.
    func antiFloodSecondsToWait(userId: Int64, isSilent: Bool, isComment: Bool, on context: ExecutionContext) async throws -> Double

    /// Counts statuses pinned by the given user and eligible for ActivityPub `featured` collection.
    ///
    /// Eligible statuses are public, not replies, not reblogs, and with `pinnedAt` set.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - database: The database to query against.
    /// - Returns: The count of pinned statuses visible in ActivityPub `featured`.
    /// - Throws: An error if the database query fails.
    func countFeatured(userId: Int64, on database: Database) async throws -> Int

    /// Retrieves the history of a status by its Id.
    ///
    /// - Parameters:
    ///   - id: The internal identifier of the original status.
    ///   - database: The database to query against.
    /// - Returns: An array of status history entries.
    /// - Throws: An error if the database query fails.
    func get(history id: Int64, on database: Database) async throws -> [StatusHistory]

    /// Creates a NoteDto based on a given status and optionally a reply status.
    ///
    /// - Parameters:
    ///   - status: The base status to create the note from.
    ///   - replyToStatus: An optional status that this note is replying to.
    ///   - context: The execution context for database and services.
    /// - Returns: A NoteDto representing the status.
    /// - Throws: An error if the operation fails.
    func note(basedOn status: Status, replyToStatus: Status?, on context: ExecutionContext) async throws -> NoteDto

    /// Persists the explicit audience of an incoming followers-only status within the caller's transaction.
    /// - Parameters:
    ///   - status: The newly persisted status or reblog.
    ///   - recipients: The known recipient user identifiers and unresolved explicit actor identifiers.
    ///   - context: The execution context providing the database transaction.
    /// - Throws: Database errors.
    func createRecipients(status: Status, recipients: StatusRecipients, on context: ExecutionContext) async throws

    /// Returns the current remote inboxes authorized to receive a followers-only status.
    /// - Parameters:
    ///   - status: The followers-only status with loaded mentions.
    ///   - context: The execution context for database operations.
    /// - Returns: The distinct remote inbox URLs of approved followers and explicitly mentioned users.
    /// - Throws: Database errors.
    func followersOnlyInboxes(for status: Status, on context: ExecutionContext) async throws -> Set<String>

    /// Returns the distinct destinations to which an existing boost was previously delivered or attempted.
    /// Reads delivery history before removing a boost so an Undo or Delete cannot expand its audience.
    /// - Parameters:
    ///   - status: The existing boost that is being removed.
    ///   - context: The execution context for database operations.
    /// - Returns: The previously contacted remote inboxes.
    /// - Throws: Database errors.
    func reblogDeliveryInboxes(for status: Status, on context: ExecutionContext) async throws -> [String]

    /// Converts a status into an activity exposed in its owner's public ActivityPub outbox.
    ///
    /// Regular statuses are represented as `Create` activities and reblogs as `Announce` activities.
    /// The status and relations required by the generated activity must be eager-loaded.
    ///
    /// - Parameters:
    ///   - status: Status to convert.
    ///   - context: Execution context used while creating an embedded ActivityPub note.
    /// - Returns: ActivityPub object representing the outbox activity.
    /// - Throws: An error if the status cannot be converted.
    func outboxActivity(for status: Status, on context: ExecutionContext) async throws -> ObjectDto

    /// Updates the status count and related counters for a user.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - database: The database to update.
    /// - Throws: An error if the update fails.
    func updateStatusCount(for userId: Int64, on database: Database) async throws

    /// Sends a status to the appropriate timelines and recipients.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to send.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(status statusId: Int64, on context: ExecutionContext) async throws

    /// Sends an update for an existing status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to update.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(update statusId: Int64, on context: ExecutionContext) async throws

    /// Sends a reblog action for a status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to reblog.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(reblog statusId: Int64, on context: ExecutionContext) async throws

    /// Sends an unreblog action based on the given ActivityPub unreblog data.
    ///
    /// - Parameters:
    ///   - activityPubUnreblog: The data representing the unreblog activity.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(unreblog activityPubUnreblog: ActivityPubUnreblogDto, on context: ExecutionContext) async throws

    /// Sends a pin action for a status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to pin.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(pin statusId: Int64, on context: ExecutionContext) async throws

    /// Sends an unpin action for a status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to unpin.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(unpin statusId: Int64, on context: ExecutionContext) async throws

    /// Sends a favourite action for a status favourite ID.
    ///
    /// - Parameters:
    ///   - statusFavouriteId: The internal identifier of the status favourite.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(favourite statusFavouriteId: Int64, on context: ExecutionContext) async throws

    /// Sends an unfavourite action based on the given data.
    ///
    /// - Parameters:
    ///   - statusFavouriteDto: The data representing the unfavourite action.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if sending fails.
    func send(unfavourite statusFavouriteDto: StatusUnfavouriteJobDto, on context: ExecutionContext) async throws

    /// Downloads supported image attachments for an incoming direct message, without timelines or notifications.
    ///
    /// The caller connects these detached attachments while atomically storing the message and its audience.
    /// Unsupported media are skipped; a note without supported attachments returns an empty array.
    ///
    /// - Parameters:
    ///   - note: The ActivityPub note containing attachment URLs and media metadata.
    ///   - userId: The message author's identifier, assigned as the owner of the downloaded attachments.
    ///   - context: The execution context providing access to the database, storage and media services.
    /// - Returns: Saved attachments not yet connected to a status, ordered as in the note's attachment list.
    /// - Throws: An error if downloading, processing or saving an attachment fails.
    func downloadDirectMessageAttachments(note: NoteDto, userId: Int64, on context: ExecutionContext) async throws -> [Attachment]

    /// Creates a new status based on a NoteDto.
    ///
    /// - Parameters:
    ///   - noteDto: The NoteDto containing status information.
    ///   - userId: The user identifier creating the status.
    ///   - visibility: Explicit status visibility parsed from ActivityPub addressing.
    ///   - recipients: Known recipient user identifiers and unresolved explicit actor identifiers of a followers-only note.
    ///   - context: The execution context for database and services.
    /// - Returns: The created Status.
    /// - Throws: An error if creation fails.
    func create(basedOn noteDto: NoteDto,
                userId: Int64,
                visibility: StatusVisibility,
                recipients: StatusRecipients,
                on context: ExecutionContext) async throws -> Status

    /// Creates a new status based on a StatusRequestDto.
    ///
    /// - Parameters:
    ///   - statusRequestDto: The request data for the status.
    ///   - user: The user creating the status.
    ///   - request: The current HTTP request.
    /// - Returns: The created Status.
    /// - Throws: An error if creation fails.
    func create(basedOn statusRequestDto: StatusRequestDto, user: User, on request: Request) async throws -> Status

    /// Updates an existing status based on a NoteDto, preserving history.
    ///
    /// - Parameters:
    ///   - status: The status to update.
    ///   - noteDto: The NoteDto containing updated data.
    ///   - recipients: The explicit audience of a followers-only note, or nil when the update omits addressing.
    ///   - context: The execution context for database and services.
    /// - Returns: The status after processing, with stale explicit edit versions ignored.
    /// - Throws: An error if the update fails.
    func update(status: Status,
                basedOn noteDto: NoteDto,
                recipients: StatusRecipients?,
                on context: ExecutionContext) async throws -> Status

    /// Updates an existing status based on a StatusRequestDto, preserving history.
    ///
    /// - Parameters:
    ///   - status: The status to update.
    ///   - statusRequestDto: The request data containing updated information.
    ///   - request: The current HTTP request.
    /// - Returns: The updated Status.
    /// - Throws: An error if the update fails.
    func update(status: Status, basedOn statusRequestDto: StatusRequestDto, on request: Request) async throws -> Status

    /// Creates status entries on the local timeline for followers of a user.
    ///
    /// - Parameters:
    ///   - userId: The user whose followers will receive the status.
    ///   - status: The status to propagate.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if the operation fails.
    func createOnLocalTimeline(followersOf userId: Int64, status: Status, on context: ExecutionContext) async throws

    /// Creates status entries on the local timeline for users following hashtags used in the status.
    ///
    /// - Parameters:
    ///   - status: The status whose hashtags define recipients.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if the operation fails.
    func createOnLocalTimelineForHashtagsFollowers(status: Status, on context: ExecutionContext) async throws

    /// Creates status entries on the local timeline for explicitly mentioned local users.
    ///
    /// - Parameters:
    ///   - userIds: Local user identifiers that should receive the status.
    ///   - status: The status to propagate.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if the operation fails.
    func createOnLocalTimeline(mentionedUsers userIds: [Int64], status: Status, on context: ExecutionContext) async throws

    /// Converts a status to a Data Transfer Object (DTO).
    ///
    /// - Parameters:
    ///   - status: The status to convert.
    ///   - attachments: Attachments associated with the status.
    ///   - attachUserInteractions: Whether to include user interaction flags.
    ///   - context: The execution context for database and services.
    /// - Returns: The converted StatusDto.
    func convertToDto(status: Status, attachments: [Attachment], attachUserInteractions: Bool, on context: ExecutionContext) async -> StatusDto

    /// Converts multiple statuses to DTOs.
    ///
    /// - Parameters:
    ///   - statuses: The statuses to convert.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of StatusDto objects.
    func convertToDtos(statuses: [Status], on context: ExecutionContext) async -> [StatusDto]

    /// Converts multiple status histories to DTOs.
    ///
    /// - Parameters:
    ///   - statusHistories: The status histories to convert.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of StatusDto objects.
    func convertToDtos(statusHistories: [StatusHistory], on context: ExecutionContext) async -> [StatusDto]

    /// Converts multiple status ActivityPub events to DTOs.
    ///
    /// - Parameters:
    ///   - statusActivityPubEvents: The status ActivityPub events to convert.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of StatusDto objects.
    func convertToDtos(statusActivityPubEvents: [StatusActivityPubEvent], on context: ExecutionContext) async -> [StatusActivityPubEventDto]

    /// Converts multiple status ActivityPub event items to DTOs.
    ///
    /// - Parameters:
    ///   - statusActivityPubEventItems: The status ActivityPub event items to convert.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of StatusDto objects.
    func convertToDtos(statusActivityPubEventItems: [StatusActivityPubEventItem], on context: ExecutionContext) async -> [StatusActivityPubEventItemDto]

    /// Determines if a user can view a status.
    ///
    /// - Parameters:
    ///   - status: The status to check.
    ///   - userId: The user identifier (optional).
    ///   - context: The execution context for database and services.
    /// - Returns: True if the user can view the status; otherwise false.
    /// - Throws: An error if the check fails.
    func can(view status: Status, userId: Int64?, on context: ExecutionContext) async throws -> Bool

    /// Filters statuses and reblogs according to the current viewer's access rights in a single database query.
    /// - Parameters:
    ///   - statuses: Statuses to check, in response order.
    ///   - userId: The viewer, or nil for anonymous access.
    ///   - context: The execution context for database operations.
    /// - Returns: The statuses the viewer is authorized to see.
    /// - Throws: Database errors.
    func visible(statuses: [Status], userId: Int64?, on context: ExecutionContext) async throws -> [Status]

    /// Retrieves the original status given a status Id.
    ///
    /// - Parameters:
    ///   - id: The status identifier.
    ///   - database: The database to query against.
    /// - Returns: The original ``Status`` or nil if not found.
    /// - Throws: An error if the database query fails.
    func getOrginalStatus(id: Int64, on database: Database) async throws -> Status?

    /// Retrieves the user's reblog of the requested status. A foreign reblog must be visible before resolving its original.
    ///
    /// - Parameters:
    ///   - id: The original status or reblog identifier.
    ///   - userId: The user removing their reblog.
    ///   - context: The execution context for database and permission checks.
    /// - Returns: The user's reblog, or nil if not found.
    /// - Throws: Forbidden when the requested foreign reblog is inaccessible, or database errors.
    func getReblogStatus(id: Int64, userId: Int64, on context: ExecutionContext) async throws -> Status?

    /// Retrieves the main status in a chain of comments.
    ///
    /// - Parameters:
    ///   - id: The status identifier.
    ///   - context: The execution context for database and services.
    /// - Returns: The main ``Status`` if found; otherwise nil.
    /// - Throws: An error if the database query fails.
    func getMainStatus(for: Int64?, on context: ExecutionContext) async throws -> Status?

    /// Deletes all statuses owned by a user.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if any deletion fails.
    func delete(owner userId: Int64, on context: ExecutionContext) async throws

    /// Deletes a status by its identifier.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to delete.
    ///   - context: The execution context for database and services.
    /// - Throws: An error if deletion fails.
    func delete(id statusId: Int64, on context: ExecutionContext) async throws

    /// Updates the reblogs count for the given status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status.
    ///   - database: The database to update.
    /// - Throws: An error if the update fails.
    func updateReblogsCount(for statusId: Int64, on database: Database) async throws

    /// Updates the favourites count for the given status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status.
    ///   - database: The database to update.
    /// - Throws: An error if the update fails.
    func updateFavouritesCount(for statusId: Int64, on database: Database) async throws

    /// Updates the replies count for the given status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status.
    ///   - database: The database to update.
    /// - Throws: An error if the update fails.
    func updateRepliesCount(for statusId: Int64, on database: Database) async throws

    /// Retrieves statuses for a user with pagination and filtering.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - linkableParams: Pagination and filter parameters.
    ///   - context: The execution context for database and services.
    /// - Returns: A paginated result of statuses.
    /// - Throws: An error if the query fails.
    func statuses(for userId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<Status>

    /// Counts public activities exposed in a local actor's ActivityPub outbox.
    ///
    /// - Parameters:
    ///   - userId: Local actor identifier.
    ///   - database: Database to query.
    /// - Returns: Number of public, locally-created statuses in the outbox.
    /// - Throws: A database error.
    func countOutbox(userId: Int64, on database: Database) async throws -> Int

    /// Retrieves public activities exposed in a local actor's ActivityPub outbox.
    ///
    /// Results are ordered by their immutable Snowflake identifier in reverse chronological order.
    /// One extra item may be requested by the caller to determine whether another cursor page exists.
    ///
    /// - Parameters:
    ///   - userId: Local actor identifier.
    ///   - maxId: Optional exclusive upper cursor.
    ///   - limit: Maximum number of statuses to return.
    ///   - database: Database to query.
    /// - Returns: Public, locally-created statuses with relations required for ActivityPub serialization.
    /// - Throws: A database error.
    func outbox(userId: Int64, maxId: Int64?, limit: Int, on database: Database) async throws -> [Status]

    /// Retrieves paginated statuses pinned by the given user for ActivityPub `featured` collection.
    ///
    /// Returned statuses are public, not replies, not reblogs, sorted by creation date descending,
    /// and include all relations required to serialize full `NoteDto`.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - page: The page number for pagination.
    ///   - size: The number of items per page.
    ///   - database: The database to query against.
    /// - Returns: A paginated list (`Page<Status>`) of featured statuses.
    /// - Throws: An error if the query fails.
    func featured(userId: Int64, page: Int, size: Int, on database: Database) async throws -> Page<Status>

    /// Retrieves all statuses pinned by the given user for ActivityPub `featured` collection.
    ///
    /// Returned statuses are public, not replies, not reblogs, sorted by creation date descending,
    /// and include all relations required to serialize full `NoteDto`.
    ///
    /// - Parameters:
    ///   - userId: The user identifier.
    ///   - database: The database to query against.
    /// - Returns: A list of featured statuses.
    /// - Throws: An error if the query fails.
    func featured(userId: Int64, on database: Database) async throws -> [Status]

    /// Retrieves public statuses with pagination and filtering.
    ///
    /// - Parameters:
    ///   - linkableParams: Pagination and filter parameters.
    ///   - context: The execution context for database and services.
    /// - Returns: A paginated result of public statuses.
    /// - Throws: An error if the query fails.
    func statuses(linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<Status>

    /// Retrieves ancestor statuses in a comment chain.
    ///
    /// - Parameters:
    ///   - statusId: The status identifier.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of ancestor statuses.
    /// - Throws: An error if the query fails.
    func ancestors(for statusId: Int64, on context: ExecutionContext) async throws -> [Status]

    /// Retrieves descendant statuses in a comment chain.
    ///
    /// - Parameters:
    ///   - statusId: The status identifier.
    ///   - context: The execution context for database and services.
    /// - Returns: An array of descendant statuses.
    /// - Throws: An error if the query fails.
    func descendants(for statusId: Int64, on context: ExecutionContext) async throws -> [Status]

    /// Retrieves a paginated list of users who have reblogged the specified status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to check.
    ///   - linkableParams: Pagination and filter parameters.
    ///   - context: The execution context for database and services.
    /// - Returns: A paginated result containing users who reblogged the status.
    /// - Throws: An error if the query fails.
    func reblogged(statusId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<User>

    /// Retrieves a paginated list of users who have favourited the specified status.
    ///
    /// - Parameters:
    ///   - statusId: The internal identifier of the status to check.
    ///   - linkableParams: Pagination and filter parameters.
    ///   - context: The execution context for database and services.
    /// - Returns: A paginated result containing users who favourited the status.
    /// - Throws: An error if the query fails.
    func favourited(statusId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<User>

    /// Removes a status from all user timelines.
    ///
    /// - Parameters:
    ///   - statusId: The status identifier.
    ///   - database: The database to update.
    /// - Throws: An error if the operation fails.
    func unlist(statusId: Int64, on database: Database) async throws

    /// Extracts status mentions from a note string.
    ///
    /// - Parameters:
    ///   - statusId: The status identifier.
    ///   - note: The content string to parse mentions from (optional).
    ///   - context: The execution context for database and services.
    /// - Returns: The mention entities and identifiers of the users resolved from the note.
    func getStatusMentions(statusId: Int64,
                           note: String?,
                           on context: ExecutionContext) async -> (mentions: [StatusMention], userIds: Set<Int64>)

    /// Extracts status hashtags from a note string.
    ///
    /// - Parameters:
    ///   - statusId: The status identifier.
    ///   - note: The content string to parse hashtags from (optional).
    ///   - context: The execution context for database and services.
    /// - Returns: An array of StatusHashtag objects.
    func getStatusHashtags(statusId: Int64, note: String?, on context: ExecutionContext) async -> [StatusHashtag]
    
    func getCommentatorsSharedInboxes(statusId: Int64?, on context: ExecutionContext) async throws -> [String]
}

/// A service for managing statuses in the system.
final class StatusesService: StatusesServiceType {

    func get(activityPubId: String, on database: Database) async throws -> Status? {
        // Keep the activityPubId/activityPubUrl lookup split into two simple queries.
        // A single OR predicate made PostgreSQL scan many cached Statuses rows instead
        // of reliably using the separate indexes on activityPubId and activityPubUrl.
        let status = try await Status.query(on: database)
            .with(\.$user)
            .filter(\.$activityPubId == activityPubId)
            .first()
        
        if status != nil {
            return status
        }
        
        // Fall back to activityPubUrl because some remote servers expose different
        // values for a note's ActivityPub id and public URL.
        return try await Status.query(on: database)
            .with(\.$user)
            .filter(\.$activityPubUrl == activityPubId)
            .first()
    }

    func get(id: Int64, on database: Database) async throws -> Status? {
        return try await Status.query(on: database)
            .filter(\.$id == id)
            .with(\.$user)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .with(\.$category)
            .first()
    }

    func all(userId: Int64, on database: Database) async throws -> [Status] {
        return try await Status.query(on: database)
            .filter(\.$user.$id == userId)
            .with(\.$user)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .with(\.$category)
            .all()
    }

    func get(ids: [Int64], on database: Database) async throws -> [Status] {
        return try await Status.query(on: database)
            .filter(\.$id ~~ ids)
            .with(\.$user)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .with(\.$category)
            .all()
    }

    func count(for userId: Int64, on database: Database) async throws -> Int {
        return try await Status.query(on: database).filter(\.$user.$id == userId).count()
    }

    func countOutbox(userId: Int64, on database: Database) async throws -> Int {
        return try await self.outboxBaseQuery(userId: userId, on: database).count()
    }

    func outbox(userId: Int64, maxId: Int64?, limit: Int, on database: Database) async throws -> [Status] {
        var query = self.outboxBaseQuery(userId: userId, on: database)

        if let maxId {
            query = query.filter(\.$id < maxId)
        }

        return try await query
            .sort(\.$id, .descending)
            .limit(limit)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .with(\.$category)
            .with(\.$user)
            .with(\.$replyToStatus) { replyToStatus in
                replyToStatus.with(\.$user)
            }
            .with(\.$reblog) { reblog in
                reblog.with(\.$user)
            }
            .all()
    }

    private func outboxBaseQuery(userId: Int64, on database: Database) -> QueryBuilder<Status> {
        return Status.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$isLocal == true)
            .filter(\.$visibility ~~ [.public, .quietPublic])
            .filter(.sql(embed: Self.visibilityFilter(userId: nil)))
    }

    func count(onlyComments: Bool, on database: Database) async throws -> Int {
        var query = Status.query(on: database)
            .filter(\.$reblog.$id == nil)
            .filter(\.$isLocal == true)

        if onlyComments {
            query = query.filter(\.$replyToStatus.$id != nil)
        } else {
            query = query.filter(\.$replyToStatus.$id == nil)
        }

        return try await query.count()
    }

    func antiFloodSecondsToWait(userId: Int64, isSilent: Bool, isComment: Bool, on context: ExecutionContext) async throws -> Double {
        if isComment {
            return 0
        }

        let applicationSettings = context.settings.cached
        let minimumSecondsBetweenRegularStatuses = applicationSettings?.minimumSecondsBetweenRegularStatuses ?? 60
        let minimumSecondsBetweenSilentStatuses = applicationSettings?.minimumSecondsBetweenSilentStatuses ?? 1
        let minimumSecondsBetweenNewStatuses = isSilent ? minimumSecondsBetweenSilentStatuses : minimumSecondsBetweenRegularStatuses

        // Value <= 0 means that anti-flood limit is disabled.
        if minimumSecondsBetweenNewStatuses <= 0 {
            return 0
        }

        if let latestStatus = try await Status.query(on: context.db)
            .filter(\.$user.$id == userId)
            .filter(\.$replyToStatus.$id == nil)
            .sort(\.$createdAt, .descending)
            .first(),
           let latestStatusCreatedAt = latestStatus.createdAt {
            let timeIntervalFromLastStatus = Date().timeIntervalSince(latestStatusCreatedAt)
            let remainingTimeInterval = TimeInterval(minimumSecondsBetweenNewStatuses) - timeIntervalFromLastStatus

            guard remainingTimeInterval > 0 else {
                return 0
            }

            return remainingTimeInterval
        }

        return 0
    }

    func countFeatured(userId: Int64, on database: Database) async throws -> Int {
        return try await self.featuredBaseQuery(userId: userId, on: database).count()
    }

    func featured(userId: Int64, page: Int, size: Int, on database: Database) async throws -> Page<Status> {
        return try await self.featuredQuery(userId: userId, on: database)
            .paginate(PageRequest(page: page, per: size))
    }

    func featured(userId: Int64, on database: Database) async throws -> [Status] {
        return try await self.featuredQuery(userId: userId, on: database).all()
    }

    func get(history id: Int64, on database: Database) async throws -> [StatusHistory] {
        return try await StatusHistory.query(on: database)
            .filter(\.$orginalStatus.$id == id)
            .with(\.$user)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .with(\.$category)
            .sort(\.$createdAt, .descending)
            .all()
    }

    private func featuredBaseQuery(userId: Int64, on database: Database) -> QueryBuilder<Status> {
        return Status.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$visibility ~~ [.public, .quietPublic])
            .filter(\.$replyToStatus.$id == nil)
            .filter(\.$reblog.$id == nil)
            .filter(\.$pinnedAt != nil)
    }

    private func featuredQuery(userId: Int64, on database: Database) -> QueryBuilder<Status> {
        return self.featuredBaseQuery(userId: userId, on: database)
            .sort(\.$createdAt, .descending)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$user)
            .with(\.$category)
    }

    func note(basedOn status: Status, replyToStatus: Status?, on context: ExecutionContext) async throws -> NoteDto {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)

        let applicationSettings = context.settings.cached
        let baseAddress = applicationSettings?.baseAddress ?? ""

        let hashtags = status.hashtags.map({ NoteTagDto(from: $0, baseAddress: baseAddress) })
        let restrictedRecipients = status.visibility == .followers ? try await self.mentionedUsers(for: status, on: context) : []
        let mentions: [NoteTagDto] = if status.visibility == .followers {
            restrictedRecipients.map { NoteTagDto(userName: $0.account, activityPubProfile: $0.activityPubProfile) }
        } else {
            try await self.getNoteMentions(statusMentions: status.mentions, on: context)
        }

        let categories: [NoteTagDto] = if let category = status.category {
            [NoteTagDto(category: category.name, baseAddress: baseAddress)]
        } else {
            []
        }

        var tags = hashtags + mentions + categories
        let cc: ComplexType<ActorDto>
        let to: ComplexType<ActorDto>

        if status.$directConversation.id != nil {
            // Explicit message recipients are authoritative. Never inherit a parent's audience or followers.
            let recipients = try await StatusRecipient.query(on: context.db)
                .filter(\.$status.$id == status.requireID())
                .with(\.$user)
                .sort(\.$id)
                .all()
            to = .multiple(recipients.filter { $0.recipientType == .to }.map { ActorDto(id: $0.user.activityPubProfile) })
            cc = .multiple(recipients.filter { $0.recipientType == .cc }.map { ActorDto(id: $0.user.activityPubProfile) })

            for recipient in recipients where tags.contains(where: { $0.href == recipient.user.activityPubProfile }) == false {
                tags.append(NoteTagDto(userName: recipient.user.account, activityPubProfile: recipient.user.activityPubProfile))
            }
        } else if status.visibility == .followers {
            // A restricted note must not address the public collection, even when it is a reply.
            to = .multiple([ActorDto(id: "\(status.user.activityPubProfile)/followers")])
            cc = .multiple(restrictedRecipients.map { ActorDto(id: $0.activityPubProfile) })
        } else {
            cc = self.createCc(status: status, replyToStatus: replyToStatus)
            to = self.createTo(status: status, replyToStatus: replyToStatus)
        }

        // Sort and map attachments connected with status.
        let attachmentDtos = status.attachments.sorted().map({ MediaAttachmentDto(from: $0, baseImagesPath: baseImagesPath) })

        let userNameMaps = status.mentions.toDictionary()
        let noteHtml = status.note?.html(baseAddress: baseAddress, wrapInParagraph: true, userNameMaps: userNameMaps)
        let published = status.isLocal ? status.createdAt?.toISO8601String() : (status.publishedAt?.toISO8601String() ?? status.createdAt?.toISO8601String())
        let updated = status.updatedByUserAt ?? status.createdAt != status.updatedAt ? status.updatedAt?.toISO8601String() : nil

        let noteDto = NoteDto(id: status.activityPubId,
                              summary: status.contentWarning,
                              inReplyTo: replyToStatus?.activityPubId ?? status.replyToActivityPubId,
                              published: published,
                              updated: updated,
                              url: status.activityPubUrl,
                              attributedTo: status.user.activityPubProfile,
                              to: to,
                              cc: cc,
                              sensitive: status.sensitive,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: noteHtml,
                              attachment: attachmentDtos,
                              tag: .multiple(tags))

        return noteDto
    }

    func outboxActivity(for status: Status, on context: ExecutionContext) async throws -> ObjectDto {
        let actor = status.user

        if let reblog = status.reblog {
            guard let visibility = status.visibility.announceVisibility else {
                throw EntityForbiddenError.statusForbidden
            }
            let audience = visibility.audience(actorId: actor.activityPubProfile, originalActorId: reblog.user.activityPubProfile)
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                       type: .announce,
                                       id: "\(status.activityPubId)/activity",
                                       actor: .single(ActorDto(id: actor.activityPubProfile)),
                                       to: audience.to,
                                       cc: audience.cc,
                                       object: .single(ObjectDto(id: reblog.activityPubId)),
                                       summary: nil,
                                       signature: nil,
                                       published: status.createdAt?.toISO8601String())
            return ObjectDto(id: activity.id, type: .announce, object: activity)
        }

        let note = try await self.note(basedOn: status,
                                       replyToStatus: status.replyToStatus,
                                       on: context)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(note.id)/activity",
                                   actor: .single(ActorDto(id: actor.activityPubProfile)),
                                   to: note.to,
                                   cc: note.cc,
                                   object: .single(ObjectDto(id: note.id, type: .note, object: note)),
                                   summary: nil,
                                   signature: nil,
                                   published: note.published)
        return ObjectDto(id: activity.id, type: .create, object: activity)
    }

    func updateStatusCount(for userId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            return
        }

        // Update total status counter.
        try await sql.raw("""
            UPDATE \(ident: User.schema)
            SET \(ident: "statusesCount") = (SELECT count(1) FROM \(ident: Status.schema) WHERE \(ident: "userId") = \(bind: userId))
            WHERE \(ident: "id") = \(bind: userId)
        """).run()

        // Update statuses with photos.
        try await sql.raw("""
            UPDATE \(ident: User.schema)
            SET \(ident: "photosCount") = (SELECT count(1) FROM (SELECT DISTINCT \(ident: "statusId") FROM \(ident: Attachment.schema) WHERE \(ident: "userId") = \(bind: userId) AND \(ident: "statusId") IS NOT NULL) AS \(ident: "sub"))
            WHERE \(ident: "id") = \(bind: userId)
        """).run()
    }

    func send(status statusId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: statusId, on: context.application.db) else {
            throw Abort(.notFound)
        }

        // DirectMessagesService already saves its private delivery event and notifications atomically.
        guard status.$directConversation.id == nil else {
            return
        }

        // When status is response for other status (comment) we are sending the notification to parent status owner.
        let replyToStatusId = status.$replyToStatus.id
        if let replyToStatusId {
            try await self.notifyOwnerAboutComment(toStatusId: replyToStatusId, by: status.user.requireID(), on: context)
        }

        switch status.visibility {
        case .public, .followers:
            if let replyToStatusId {
                // Comments have to be send to orginal status user followers or orginal status remote server.
                guard let commentedStatus = try await self.get(id: replyToStatusId, on: context.application.db) else {
                    break
                }

                // We have to get first status in the tree.
                let mainStatus = try await self.getMainStatus(for: replyToStatusId, on: context)
                let firstStatus = mainStatus ?? commentedStatus

                if firstStatus.isLocal {
                    // Comments have to be send to the same servers where orginal status has been send,
                    // and to all users which already commented the status.
                    try await self.scheduleStatusSend(status: status,
                                                      mainStatus: mainStatus,
                                                      sharedInbox: nil,
                                                      followersOf: firstStatus.user.requireID(),
                                                      type: .create,
                                                      on: context)
                } else {
                    // When orginal status is from remote server we have to send comment only to this remote server,
                    // and to all users which already commented the status.
                    try await self.scheduleStatusSend(status: status,
                                                      mainStatus: mainStatus,
                                                      sharedInbox: firstStatus.user.sharedInbox ?? firstStatus.user.userInbox,
                                                      followersOf: nil,
                                                      type: .create,
                                                      on: context)
                }
            } else {
                let ownerUserId = try status.user.requireID()

                // Create status on owner timeline if it does not exist yet.
                try await self.createOnUserOwnerTimeline(ownerUserId: ownerUserId, statusId: statusId, on: context)

                // Create statuses on local followers timeline.
                try await self.createOnLocalTimeline(followersOf: ownerUserId, status: status, on: context)
                try await self.createOnLocalTimelineForHashtagsFollowers(status: status, on: context)

                // Create mention notifications.
                try await self.createMentionNotifications(status: status, on: context)

                // Create statuses (with images) on remote followers timeline.
                try await self.scheduleStatusSend(status: status,
                                                  mainStatus: nil,
                                                  sharedInbox: nil,
                                                  followersOf: status.user.requireID(),
                                                  type: .create,
                                                  on: context)
            }
        case .mentioned:
            if replyToStatusId == nil {
                let userIds = try await self.getMentionedUsers(for: status, on: context)
                for userId in userIds {
                    let newUserStatusId = context.application.services.snowflakeService.generate()
                    let userStatus = UserStatus(id: newUserStatusId, type: .mention, userId: userId, statusId: statusId)
                    try await userStatus.create(on: context.application.db)
                }
            }
        case .quietPublic:
            // Quiet public statuses are visible only on user's profile.
            break
        }
    }

    func send(update statusId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: statusId, on: context.application.db) else {
            throw Abort(.notFound)
        }

        // Send notifications about update to local users who boosted the status.
        try await sendUpdateNotifications(for: status, on: context)

        switch status.visibility {
        case .public, .quietPublic, .followers:
            // Update statuses (with images) on remote followers timeline.
            try await self.scheduleStatusSend(status: status,
                                              mainStatus: nil,
                                              sharedInbox: nil,
                                              followersOf: status.user.requireID(),
                                              type: .update,
                                              on: context)
        case .mentioned:
            break
        }
    }

    func send(reblog statusId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: statusId, on: context.application.db) else {
            throw Abort(.notFound)
        }

        guard let originalId = status.$reblog.id,
              let original = try await Status.query(on: context.db).filter(\.$id == originalId).with(\.$user).first(),
              original.canReblog(by: status.$user.id, visibility: status.visibility) else {
            return
        }

        switch status.visibility {
        case .public, .quietPublic, .followers:
            // Create reblogged statuses on local followers timeline.
            try await self.createOnLocalTimeline(followersOf: status.user.requireID(), status: status, on: context)

            // Create mention notifications.
            try await self.createMentionNotifications(status: status, on: context)

            // The outgoing worker serializes the boost's own audience.
            try await self.scheduleAnnounceSend(status: status, original: original, on: context)
        case .mentioned:
            break
        }
    }

    func send(unreblog activityPubUnreblog: ActivityPubUnreblogDto, on context: ExecutionContext) async throws {
        let visibility = activityPubUnreblog.visibility ?? .public
        guard visibility != .followers || activityPubUnreblog.recipientInboxes?.isEmpty == false else {
            return
        }

        guard let originalStatus = try await Status.query(on: context.db)
            .filter(\.$id == activityPubUnreblog.orginalStatusId).with(\.$user).first() else {
            throw Abort(.notFound)
        }

        guard originalStatus.reblogRetractionVisibility(by: activityPubUnreblog.userId, visibility: visibility) == visibility else {
            return
        }

        try await self.scheduleUnannounceSend(activityPubUnreblog: activityPubUnreblog, originalAuthor: originalStatus.user, on: context)
    }

    func send(pin statusId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: statusId, on: context.db) else {
            throw Abort(.notFound)
        }

        // Skip outdated jobs when the status has already been unpinned.
        guard status.pinnedAt != nil else {
            return
        }

        switch status.visibility {
        case .public, .quietPublic:
            try await self.scheduleCollectionSend(status: status, type: .pin, on: context)
        case .followers, .mentioned:
            break
        }
    }

    func send(unpin statusId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: statusId, on: context.db) else {
            throw Abort(.notFound)
        }

        // Skip outdated jobs when the status has already been pinned again.
        guard status.pinnedAt == nil else {
            return
        }

        switch status.visibility {
        case .public, .quietPublic:
            try await self.scheduleCollectionSend(status: status, type: .unpin, on: context)
        case .followers, .mentioned:
            break
        }
    }

    func send(favourite statusFavouriteId: Int64, on context: ExecutionContext) async throws {
        let statusFavourite = try await StatusFavourite.query(on: context.db)
            .filter(\.$id == statusFavouriteId)
            .with(\.$user)
            .with(\.$status) { status in
                status.with(\.$user)
            }
            .first()

        guard let statusFavourite else {
            throw Abort(.notFound)
        }

        switch statusFavourite.status.visibility {
        case .public, .quietPublic, .followers:
            // Create favourite statuses on remote servers.
            try await self.scheduleFavouriteSend(statusFavourite: statusFavourite, on: context)
        case .mentioned:
            if statusFavourite.status.$directConversation.id != nil {
                try await self.scheduleFavouriteSend(statusFavourite: statusFavourite, on: context)
            }
        }
    }

    func send(unfavourite statusFavouriteDto: StatusUnfavouriteJobDto, on context: ExecutionContext) async throws {
        let status = try await Status.query(on: context.db)
            .filter(\.$id == statusFavouriteDto.statusId)
            .with(\.$user)
            .first()

        guard let status else {
            throw Abort(.notFound)
        }

        let user = try await User.query(on: context.db)
            .filter(\.$id == statusFavouriteDto.userId)
            .first()

        guard let user else {
            throw Abort(.notFound)
        }

        switch status.visibility {
        case .public, .quietPublic, .followers:
            // Create favourite statuses on remote servers.
            try await self.scheduleUnfavouriteSend(statusFavouriteId: statusFavouriteDto.statusFavouriteId, user: user, status: status, on: context)
        case .mentioned:

            if status.$directConversation.id != nil {
                try await self.scheduleUnfavouriteSend(statusFavouriteId: statusFavouriteDto.statusFavouriteId,
                                                      user: user, status: status, on: context)
            }
        }
    }

    public func downloadDirectMessageAttachments(note: NoteDto, userId: Int64, on context: ExecutionContext) async throws -> [Attachment] {
        var attachments: [Attachment] = []

        for (index, media) in (note.attachment ?? []).enumerated() {
            if let attachment = try await saveAttachment(attachment: media, userId: userId, order: index, on: context) {
                attachments.append(attachment)
            }
        }

        return attachments
    }

    func create(basedOn noteDto: NoteDto,
                userId: Int64,
                visibility: StatusVisibility,
                recipients: StatusRecipients,
                on context: ExecutionContext) async throws -> Status {

        // First we need to check if status with same activityPubId already exists in the database.
        let statusFromDatabase = try await self.get(activityPubId: noteDto.id, on: context.db)
        if let statusFromDatabase {
            context.logger.info("Status '\(noteDto.id)' already exists in the database.")
            return statusFromDatabase
        }

        var replyToStatus: Status? = nil
        if let replyToActivityPubId = noteDto.inReplyTo {
            context.logger.info("Downloading commented status '\(replyToActivityPubId)' from local database.")
            if let parent = try await self.get(activityPubId: replyToActivityPubId, on: context.db) {
                replyToStatus = try await self.getOrginalStatus(id: parent.requireID(), on: context.db)
            }

            if replyToStatus == nil {
                context.logger.info("Status '\(replyToActivityPubId)' cannot found in local database. Adding comment has been terminated.")
                throw StatusError.cannotAddCommentWithoutCommentedStatus
            }
        }

        var savedAttachments: [Attachment] = []
        if let attachments = noteDto.attachment {
            for (index, attachment) in attachments.enumerated() {
                if let attachmentEntity = try await self.saveAttachment(attachment: attachment, userId: userId, order: index, on: context) {
                    savedAttachments.append(attachmentEntity)
                }
            }
        }

        let userNames = noteDto.tag?.mentions() ?? []
        let hashtags = noteDto.tag?.hashtags() ?? []
        let emojis = noteDto.tag?.emojis() ?? []
        let categories = noteDto.tag?.categories() ?? []

        context.logger.info("Downloading emojis (count: \(emojis.count)) for status '\(noteDto.id)' to application storage.")
        let downloadedEmojis = try await self.downloadEmojis(emojis: emojis, on: context)

        // We can save also main status when we are adding new comment.
        let mainStatus = try await self.getMainStatus(for: replyToStatus?.id, on: context)

        let category = try await self.getCategory(basedOn: hashtags, and: categories, on: context)
        let exifService = context.services.exifService
        let newStatusId = context.application.services.snowflakeService.generate()

        let status = Status(id: newStatusId,
                            isLocal: false,
                            userId: userId,
                            note: noteDto.content ?? "",
                            activityPubId: noteDto.id,
                            activityPubUrl: noteDto.url,
                            application: nil,
                            categoryId: category?.id,
                            visibility: visibility,
                            sensitive: noteDto.sensitive ?? false,
                            contentWarning: noteDto.summary,
                            replyToStatusId: replyToStatus?.id,
                            mainReplyToStatusId: mainStatus?.id ?? replyToStatus?.id,
                            publishedAt: noteDto.published?.fromISO8601String())

        // A newly imported note may already contain an edit version from the originating server.
        status.activityPubUpdatedAt = noteDto.updatedDate
        status.updatedByUserAt = status.activityPubUpdatedAt

        let attachmentsFromDatabase = savedAttachments
        let replyToStatusFromDatabase = replyToStatus

        let statusHashtags = try await getStatusHashtags(status: status, hashtags: hashtags, on: context)
        let statusMentions = try await getStatusMentions(status: status, userNames: userNames, on: context)

        // Re-check just before the insert transaction. Another worker may have inserted
        // this status while we were downloading attachments/emojis.
        if let existingStatus = try await self.get(activityPubId: noteDto.id, on: context.db) {
            context.logger.info("Status '\(noteDto.id)' already exists in the database (found before transaction).")
            return existingStatus
        }

        context.logger.info("Saving status '\(noteDto.id)' in the database.")
        do {
            try await context.application.db.transaction { database in
                // Save status in database.
                try await status.save(on: database)

                // Connect attachments with new status.
                for attachment in attachmentsFromDatabase {
                    attachment.$status.id = status.id
                    try await attachment.save(on: database)
                }

                // Update cemera/lens/film timelines metadata.
                try await exifService.synchronize(
                    statusId: status.requireID(),
                    previousAttachments: [],
                    attachments: attachmentsFromDatabase,
                    previousVisibility: nil,
                    visibility: status.visibility,
                    on: context.with(transaction: database)
                )

                // Create hashtags based on note.
                for statusHashtag in statusHashtags {
                    try await statusHashtag.save(on: database)
                }

                // Create mentions based on note.
                for statusMention in statusMentions {
                    try await statusMention.save(on: database)
                }

                if status.visibility == .followers {
                    try await self.createRecipients(status: status, recipients: recipients, on: context.with(transaction: database))
                }

                // Create emojis based on note.
                for emoji in emojis {
                    if let emojiId = emoji.id, let fileName = downloadedEmojis[emojiId] {
                        // Create and save emoji entity.
                        let newStatusEmojiId = context.application.services.snowflakeService.generate()
                        let statusEmoji = try StatusEmoji(id: newStatusEmojiId,
                                                          statusId: status.requireID(),
                                                          activityPubId: emojiId,
                                                          name: emoji.name,
                                                          mediaType: emoji.icon?.mediaType ?? fileName.mimeType ?? "image/png",
                                                          fileName: fileName)

                        try await statusEmoji.save(on: database)
                    }
                }

                // We have to update number of statuses replies.
                if let replyToStatusId = replyToStatusFromDatabase?.id {
                    try await self.updateRepliesCount(for: replyToStatusId, on: database)
                }

                context.logger.info("Status '\(noteDto.id)' saved in the database.")
            }
        } catch {
            if let databaseError = error as? any DatabaseError,
               databaseError.isConstraintFailure,
               let existingStatus = try await self.get(activityPubId: noteDto.id, on: context.db) {
                // Another worker/thread could insert the same remote status in parallel.
                context.logger.warning("Status '\(noteDto.id)' already exists in the database (inserted concurrently).")
                return existingStatus
            }

            throw error
        }

        // We can add notification to status owner about new comment.
        if let replyToStatus, let statusFromDatabase = try await self.get(id: newStatusId, on: context.application.db) {
            try await self.notifyOwnerAboutComment(toStatusId: replyToStatus.requireID(), by: statusFromDatabase.user.requireID(), on: context)
            context.logger.info("Notification (mention) about new comment to user '\(replyToStatus.user.activityPubProfile)' added to database.")
        }

        return status
    }

    func create(basedOn statusRequestDto: StatusRequestDto, user: User, on request: Request) async throws -> Status {
        let userId = try user.requireID()
        let replyToStatusId: Int64?

        // Replies always belong to the original status, even if a client sends a boost ID.
        if let parentId = statusRequestDto.replyToStatusId?.toId() {
            guard let requestedParent = try await Status.find(parentId, on: request.db) else {
                throw EntityNotFoundError.statusNotFound
            }

            guard try await self.can(view: requestedParent, userId: userId, on: request.executionContext) else {
                throw EntityForbiddenError.statusForbidden
            }

            replyToStatusId = requestedParent.$reblog.id ?? parentId
        } else {
            replyToStatusId = nil
        }

        // Verify attachments ids.
        var attachments: [Attachment] = []
        for attachmentId in statusRequestDto.attachmentIds {
            guard let attachmentId = attachmentId.toId() else {
                throw StatusError.incorrectAttachmentId
            }

            let attachment = try await Attachment.query(on: request.db)
                .filter(\.$id == attachmentId)
                .filter(\.$user.$id == userId)
                .filter(\.$status.$id == nil)
                .with(\.$originalFile)
                .with(\.$smallFile)
                .with(\.$exif)
                .with(\.$license)
                .with(\.$location) { location in
                    location.with(\.$country)
                }
                .first()

            guard let attachment else {
                throw EntityNotFoundError.attachmentNotFound
            }

            attachments.append(attachment)
        }

        // We can save also main status when we are adding new comment.
        let statusesService = request.application.services.statusesService
        let mainStatus = try await statusesService.getMainStatus(for: replyToStatusId, on: request.executionContext)

        let baseAddress = request.application.settings.cached?.baseAddress ?? ""
        let attachmentsFromDatabase = attachments
        let statusId = request.application.services.snowflakeService.generate()
        let exifService = request.application.services.exifService

        let status = Status(id: statusId,
                            isLocal: true,
                            userId: userId,
                            note: statusRequestDto.note,
                            baseAddress: baseAddress,
                            userName: user.userName,
                            application: request.applicationName,
                            categoryId: statusRequestDto.categoryId?.toId(),
                            visibility: statusRequestDto.visibility.translate(),
                            sensitive: statusRequestDto.sensitive,
                            contentWarning: statusRequestDto.contentWarning,
                            commentsDisabled: statusRequestDto.commentsDisabled,
                            replyToStatusId: replyToStatusId,
                            mainReplyToStatusId: mainStatus?.id ?? replyToStatusId,
                            publishedAt: Date())

        let (statusMentions, mentionedUserIds) = try await statusesService.getStatusMentions(
            statusId: status.requireID(),
            note: status.note,
            on: request.executionContext
        )
        let statusHashtags = try await statusesService.getStatusHashtags(statusId: status.requireID(), note: status.note, on: request.executionContext)

        // Save status and attachments into database (in one transaction).
        try await request.db.transaction { database in
            try await status.create(on: database)

            for (index, attachment) in attachmentsFromDatabase.enumerated() {
                attachment.$status.id = status.id
                attachment.order = index

                try await attachment.save(on: database)
            }

            // Update cemera/lens/film timelines metadata.
            try await exifService.synchronize(
                statusId: status.requireID(),
                previousAttachments: [],
                attachments: attachmentsFromDatabase,
                previousVisibility: nil,
                visibility: status.visibility,
                on: request.executionContext.with(transaction: database)
            )

            for statusHashtag in statusHashtags {
                try await statusHashtag.save(on: database)
            }

            for statusMention in statusMentions {
                try await statusMention.save(on: database)
            }

            if status.visibility == .followers {
                try await self.createMentionRecipients(status: status, userIds: mentionedUserIds,
                    on: request.executionContext.with(transaction: database))
            }

            // We have to update number of user's statuses counter.
            try await request.application.services.statusesService.updateStatusCount(for: userId, on: database)

            // We have to update number of statuses replies.
            if let replyToStatusId {
                try await request.application.services.statusesService.updateRepliesCount(for: replyToStatusId, on: database)
            }
        }

        let statusFromDatabase = try await request.application.services.statusesService.get(id: status.requireID(), on: request.db)
        guard let statusFromDatabase else {
            throw EntityNotFoundError.statusNotFound
        }

        return statusFromDatabase
    }

    func update(status: Status,
                basedOn noteDto: NoteDto,
                recipients: StatusRecipients?,
                on context: ExecutionContext) async throws -> Status {
        let activityPubUpdatedAt = noteDto.updatedDate
        guard status.canApplyActivityPubUpdate(updatedAt: activityPubUpdatedAt) else {
            return status
        }

        let statusId = try status.requireID()
        let userNames = noteDto.tag?.mentions() ?? []
        let hashtags = noteDto.tag?.hashtags() ?? []
        let emojis = noteDto.tag?.emojis() ?? []
        let categories = noteDto.tag?.categories() ?? []

        let statusHashtags = try await getStatusHashtags(status: status, hashtags: hashtags, on: context)
        let statusMentions = try await getStatusMentions(status: status, userNames: userNames, on: context)
        let category = try await self.getCategory(basedOn: hashtags, and: categories, on: context)

        context.logger.info("Downloading emojis (count: \(emojis.count)) for status '\(noteDto.id)' to application storage.")
        let downloadedEmojis = try await self.downloadEmojis(emojis: emojis, on: context)

        var savedAttachments: [Attachment] = []
        if let attachments = noteDto.attachment {
            for (index, attachment) in attachments.enumerated() {
                if let attachmentEntity = try await self.saveAttachment(attachment: attachment, userId: status.$user.id, order: index, on: context) {
                    savedAttachments.append(attachmentEntity)
                }
            }
        }

        context.logger.info("Saving status '\(noteDto.id)' in the database (with history).")
        let attachmentsFromDatabase = savedAttachments
        let exifService = context.services.exifService

        let wasUpdated = try await context.db.transaction { database in
            guard let sql = database as? SQLDatabase else {
                throw Abort(.internalServerError, reason: "ActivityPub status updates require SQL.")
            }

            // Acquire the row's write lock before reading its current version. This works on SQLite and PostgreSQL.
            try await sql.raw("""
                UPDATE \(ident: Status.schema) SET \(ident: "updatedAt") = \(ident: "updatedAt")
                WHERE \(ident: "id") = \(bind: statusId)
                """).run()

            guard let status = try await self.get(id: statusId, on: database) else {
                throw StatusError.incorrectStatusId
            }

            guard status.canApplyActivityPubUpdate(updatedAt: activityPubUpdatedAt) else {
                return false
            }

            // Copy status data to history table.
            let newStatusHistoryId = context.application.services.snowflakeService.generate()
            let statusHistory = try StatusHistory(id: newStatusHistoryId, from: status)

            var exifHistories: [ExifHistory] = []
            let attachmentHistories = status.attachments.map {
                let newAttachmentHistoryId = context.application.services.snowflakeService.generate()

                if let exif = $0.exif {
                    let newExifHistoryId = context.application.services.snowflakeService.generate()
                    let exifHistory = ExifHistory(id: newExifHistoryId, attachmentHistoryId: newAttachmentHistoryId, from: exif)
                    exifHistories.append(exifHistory)
                }

                return AttachmentHistory(id: newAttachmentHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
            }

            let statusHashtagHistories = status.hashtags.map {
                let newStatusHashtagHistoryId = context.application.services.snowflakeService.generate()
                return StatusHashtagHistory(id: newStatusHashtagHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
            }

            let statusMentionHistories = status.mentions.map {
                let newStatusMentionHistoryId = context.application.services.snowflakeService.generate()
                return StatusMentionHistory(id: newStatusMentionHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
            }

            let statusEmojiHistories = status.emojis.map {
                let newStatusEmojiHistoryId = context.application.services.snowflakeService.generate()
                return StatusEmojiHistory(id: newStatusEmojiHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
            }

            let previousAttachmentsFromDatabase = status.attachments
            let previousVisibility = status.visibility

            // Save status history in database.
            try await statusHistory.save(on: database)

            // Save attachment histories with new status history.
            for attachmentHistory in attachmentHistories {
                try await attachmentHistory.save(on: database)
            }

            // Save attachment exif histories with new status history.
            for exifHistory in exifHistories {
                try await exifHistory.save(on: database)
            }

            // Create hashtags histories.
            for statusHashtagHistory in statusHashtagHistories {
                try await statusHashtagHistory.save(on: database)
            }

            // Create mentions histories.
            for statusMentionHistory in statusMentionHistories {
                try await statusMentionHistory.save(on: database)
            }

            // Create emojis based on note.
            for statusEmojiHistory in statusEmojiHistories {
                try await statusEmojiHistory.save(on: database)
            }

            // Update data in orginal status table row.
            status.note = noteDto.content ?? ""
            status.sensitive = noteDto.sensitive ?? false
            status.contentWarning = noteDto.summary
            status.updatedByUserAt = activityPubUpdatedAt ?? Date()
            if let activityPubUpdatedAt {
                status.activityPubUpdatedAt = activityPubUpdatedAt
            }
            status.$category.id = category?.id

            // Save changes in orginal status.
            try await status.save(on: database)

            // Delete old attachments (clearing statusId, attachment will be deleted by bacground job).
            for attachment in status.attachments {
                attachment.$status.id = nil
                try await attachment.save(on: database)
            }

            // Connect attachments with new status.
            for attachment in attachmentsFromDatabase {
                attachment.$status.id = status.id
                try await attachment.save(on: database)
            }

            // Update cemera/lens/film timelines metadata.
            try await exifService.synchronize(
                statusId: status.requireID(),
                previousAttachments: previousAttachmentsFromDatabase,
                attachments: attachmentsFromDatabase,
                previousVisibility: previousVisibility,
                visibility: status.visibility,
                on: context.with(transaction: database)
            )

            // Synchronize hashtags by diff to avoid unnecessary deletes/inserts.
            let hashtagsByNormalized = Dictionary(uniqueKeysWithValues: statusHashtags.map { ($0.hashtagNormalized, $0) })
            let existingHashtags = try await StatusHashtag.query(on: database)
                .filter(\.$status.$id == status.requireID())
                .all()

            let existingNormalized = Set(existingHashtags.map(\.hashtagNormalized))
            let desiredNormalized = Set(hashtagsByNormalized.keys)

            let normalizedToDelete = existingNormalized.subtracting(desiredNormalized)
            if normalizedToDelete.isEmpty == false {
                try await StatusHashtag.query(on: database)
                    .filter(\.$status.$id == status.requireID())
                    .filter(\.$hashtagNormalized ~~ Array(normalizedToDelete))
                    .delete()
            }

            let normalizedToInsert = desiredNormalized.subtracting(existingNormalized)
            for normalized in normalizedToInsert {
                if let statusHashtag = hashtagsByNormalized[normalized] {
                    try await statusHashtag.save(on: database)
                }
            }

            // Delete old mentions.
            try await status.mentions.delete(on: database)

            // Create mentions based on note.
            for statusMention in statusMentions {
                try await statusMention.save(on: database)
            }

            if status.visibility == .followers, let recipients {
                let transactionContext = context.with(transaction: database)
                try await self.synchronizeMentionRecipients(status: status, userIds: recipients.userIds, on: transactionContext)
                try await self.synchronizeActorRecipients(status: status, actorIds: recipients.actorIds, on: transactionContext)
            }

            // Delete old emojis.
            try await status.emojis.delete(on: database)

            // Create emojis based on note.
            for emoji in emojis {
                if let emojiId = emoji.id, let fileName = downloadedEmojis[emojiId] {
                    // Create and save emoji entity.
                    let newStatusEmojiId = context.application.services.snowflakeService.generate()
                    let statusEmoji = try StatusEmoji(id: newStatusEmojiId,
                                                      statusId: status.requireID(),
                                                      activityPubId: emojiId,
                                                      name: emoji.name,
                                                      mediaType: emoji.icon?.mediaType ?? fileName.mimeType ?? "image/png",
                                                      fileName: fileName)

                    try await statusEmoji.save(on: database)
                }
            }
            return true
        }

        guard let statusAfterUpdate = try await self.get(id: statusId, on: context.db) else {
            throw StatusError.incorrectStatusId
        }

        // Send notifications only for updates that were actually applied.
        if wasUpdated {
            try await sendUpdateNotifications(for: statusAfterUpdate, on: context)
        }

        return statusAfterUpdate
    }

    func update(status: Status, basedOn statusRequestDto: StatusRequestDto, on request: Request) async throws -> Status {
        let snowflakeService = request.application.services.snowflakeService

        // Copy status data to history table.
        let newStatusHistoryId = snowflakeService.generate()
        let statusHistory = try StatusHistory(id: newStatusHistoryId, from: status)

        var exifHistories: [ExifHistory] = []
        let attachmentHistories = status.attachments.map {
            let newAttachmentHistoryId = snowflakeService.generate()

            if let exif = $0.exif {
                let newExifHistoryId = snowflakeService.generate()
                let exifHistory = ExifHistory(id: newExifHistoryId, attachmentHistoryId: newAttachmentHistoryId, from: exif)
                exifHistories.append(exifHistory)
            }

            return AttachmentHistory(id: newAttachmentHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
        }

        let statusHashtagHistories = status.hashtags.map {
            let newStatusHashtagHistoryId = snowflakeService.generate()
            return StatusHashtagHistory(id: newStatusHashtagHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
        }

        let statusMentionHistories = status.mentions.map {
            let newStatusMentionHistoryId = snowflakeService.generate()
            return StatusMentionHistory(id: newStatusMentionHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
        }

        let statusEmojiHistories = status.emojis.map {
            let newStatusEmojiHistoryId = snowflakeService.generate()
            return StatusEmojiHistory(id: newStatusEmojiHistoryId, statusHistoryId: newStatusHistoryId, from: $0)
        }

        let statusHashtags = try await self.getStatusHashtags(statusId: status.requireID(), note: statusRequestDto.note, on: request.executionContext)
        let (statusMentions, mentionedUserIds) = try await self.getStatusMentions(
            statusId: status.requireID(),
            note: statusRequestDto.note,
            on: request.executionContext
        )

        // Verify attachments ids.
        var attachments: [Attachment] = []
        for attachmentId in statusRequestDto.attachmentIds {
            guard let attachmentId = attachmentId.toId() else {
                throw StatusError.incorrectAttachmentId
            }

            let attachment = try await Attachment.query(on: request.db)
                .filter(\.$id == attachmentId)
                .filter(\.$user.$id == status.$user.id)
                .group(.or) { group in
                    group
                        .filter(\.$status.$id == nil)
                        .filter(\.$status.$id == status.id)
                }
                .with(\.$originalFile)
                .with(\.$smallFile)
                .with(\.$exif)
                .with(\.$license)
                .with(\.$location) { location in
                    location.with(\.$country)
                }
                .first()

            guard let attachment else {
                throw EntityNotFoundError.attachmentNotFound
            }

            attachments.append(attachment)
        }

        request.logger.info("Saving status '\(status.stringId() ?? "")' in the database (with history).")
        let exifHistoriesToSave = exifHistories
        let previousAttachmentsFromDatabase = status.attachments
        let attachmentsFromDatabase = attachments
        let previousVisibility = status.visibility
        let exifService = request.application.services.exifService

        try await request.db.transaction { database in
            // Save status history in database.
            try await statusHistory.save(on: database)

            // Save attachment histories with new status history.
            for attachmentHistory in attachmentHistories {
                try await attachmentHistory.save(on: database)
            }

            // Save attachment exif histories with new status history.
            for exifHistory in exifHistoriesToSave {
                try await exifHistory.save(on: database)
            }

            // Create hashtags histories.
            for statusHashtagHistory in statusHashtagHistories {
                try await statusHashtagHistory.save(on: database)
            }

            // Create mentions histories.
            for statusMentionHistory in statusMentionHistories {
                try await statusMentionHistory.save(on: database)
            }

            // Create emojis based on note.
            for statusEmojiHistory in statusEmojiHistories {
                try await statusEmojiHistory.save(on: database)
            }

            // Update data in orginal status table row.
            status.note = statusRequestDto.note
            status.sensitive = statusRequestDto.sensitive
            status.contentWarning = statusRequestDto.contentWarning
            status.updatedByUserAt = Date()
            status.$category.id = statusRequestDto.categoryId?.toId()

            // Save changes in orginal status.
            try await status.save(on: database)

            // Delete old attachments (clearing statusId, attachment will be deleted by bacground job).
            for attachment in status.attachments {
                attachment.$status.id = nil
                try await attachment.save(on: database)
            }

            // Connect attachments with new status.
            for (index, attachment) in attachmentsFromDatabase.enumerated() {
                attachment.$status.id = status.id
                attachment.order = index

                try await attachment.save(on: database)
            }

            // Update cemera/lens/film timelines metadata.
            try await exifService.synchronize(
                statusId: status.requireID(),
                previousAttachments: previousAttachmentsFromDatabase,
                attachments: attachmentsFromDatabase,
                previousVisibility: previousVisibility,
                visibility: status.visibility,
                on: request.executionContext.with(transaction: database)
            )

            // Delete old hashtags.
            try await status.hashtags.delete(on: database)

            // Create hashtags based on note.
            for statusHashtag in statusHashtags {
                try await statusHashtag.save(on: database)
            }

            // Delete old mentions.
            try await status.mentions.delete(on: database)

            // Create mentions based on note.
            for statusMention in statusMentions {
                try await statusMention.save(on: database)
            }

            if status.visibility == .followers {
                try await self.synchronizeMentionRecipients(status: status, userIds: mentionedUserIds,
                                                            on: request.executionContext.with(transaction: database))
            }
        }

        guard let statusAfterUpdate = try await self.get(id: status.requireID(), on: request.db) else {
            throw StatusError.incorrectStatusId
        }

        return statusAfterUpdate
    }

    func createOnLocalTimeline(followersOf userId: Int64, status: Status, on context: ExecutionContext) async throws {
        let userBlockedUsersService = context.services.userBlockedUsersService
        let size = 100
        var page = 0

        let reblogStatus: Status? = if let reblogId = status.$reblog.id {
            try await self.get(id: reblogId, on: context.db)
        } else {
            nil
        }

        while true {
            let result = try await Follow.query(on: context.db)
                .filter(\.$target.$id == userId)
                .filter(\.$approved == true)
                .join(User.self, on: \Follow.$source.$id == \User.$id)
                .filter(User.self, \.$isLocal == true)
                .sort(\.$id, .ascending)
                .paginate(PageRequest(page: page, per: size))

            if result.items.isEmpty {
                break
            }

            for follow in result.items {
                var shouldAddToUserTimeline = true
                let followerId = follow.$source.id

                let userMute = try await self.getUserMute(userId: followerId, mutedUserId: userId, on: context)

                // We shoudn't add status if it's regular status and user is muting statuses from that user.
                if reblogStatus == nil && userMute.muteStatuses == true {
                    shouldAddToUserTimeline = false
                }

                // We shoudn't add status if it's regular status and user is blocked from that user.
                let isUserBlocked = try await userBlockedUsersService.exists(userId: followerId, blockedUserId: userId, on: context.db)
                if isUserBlocked {
                    shouldAddToUserTimeline = false
                }

                // We shouldn't add status if it's a reblog status and user is muting reblogs from that user.
                if reblogStatus != nil && userMute.muteReblogs == true {
                    shouldAddToUserTimeline = false
                }

                if let reblogStatus {

                    // We shound't add status if it's a reblog of status of user who is muted.
                    let reblogUserMute = try await self.getUserMute(userId: followerId, mutedUserId: reblogStatus.$user.id, on: context)
                    if reblogUserMute.muteStatuses == true {
                        shouldAddToUserTimeline = false
                    }

                    // We shouldn't add status if it's a reblog of status of user who is blocked.
                    let isReblogUserBlocked = try await userBlockedUsersService.exists(userId: followerId,
                                                                                       blockedUserId: reblogStatus.$user.id,
                                                                                       on: context.db)

                    if isReblogUserBlocked {
                        shouldAddToUserTimeline = false
                    }
                }

                // Add to timeline only when picture has not been visible in the user's timeline before.
                let alreadyExistsInUserTimeline = await self.alreadyExistsInUserTimeline(userId: followerId, status: status, on: context)
                if alreadyExistsInUserTimeline {
                    shouldAddToUserTimeline = false
                }

                if shouldAddToUserTimeline {
                    let newUserStatusId = context.application.services.snowflakeService.generate()
                    let userStatus = try UserStatus(id: newUserStatusId,
                                                    type: reblogStatus != nil ? .reblog : .follow,
                                                    userId: followerId,
                                                    statusId: status.requireID())

                    try await userStatus.create(on: context.application.db)
                }
            }

            page += 1
        }
    }

    func createOnLocalTimelineForHashtagsFollowers(status: Status, on context: ExecutionContext) async throws {
        let userBlockedUsersService = context.services.userBlockedUsersService
        let userBlockedDomainsService = context.services.userBlockedDomainsService
        let size = 100
        var page = 0

        // Hashtag followers mechanism should work only for public statuses.
        guard status.visibility == .public else {
            return
        }

        // The function should operate only on the main/original status.
        guard status.$reblog.id == nil, status.$replyToStatus.id == nil else {
            context.logger.warning("Status '\(status.stringId() ?? "")' is not the main/original status. Hashtag followers timeline skipped.")
            return
        }

        let statusId = try status.requireID()
        let hashtags = try await StatusHashtag.query(on: context.db)
            .filter(\.$status.$id == statusId)
            .all()

        let hashtagsNormalized = Array(Set(hashtags.map(\.hashtagNormalized)))
        if hashtagsNormalized.isEmpty {
            return
        }

        let statusUser = try await User.query(on: context.db)
            .filter(\.$id == status.$user.id)
            .first()

        var processedFollowerIds: Set<Int64> = []

        while true {
            let result = try await UserFollowedHashtag.query(on: context.db)
                .filter(\.$hashtagNormalized ~~ hashtagsNormalized)
                .join(User.self, on: \UserFollowedHashtag.$user.$id == \User.$id)
                .filter(User.self, \.$isLocal == true)
                .sort(\.$id, .ascending)
                .paginate(PageRequest(page: page, per: size))

            if result.items.isEmpty {
                break
            }

            for userFollowedHashtag in result.items {
                let followerId = userFollowedHashtag.$user.id

                if processedFollowerIds.contains(followerId) {
                    continue
                }

                processedFollowerIds.insert(followerId)
                var shouldAddToUserTimeline = true

                let userMute = try await self.getUserMute(userId: followerId, mutedUserId: status.$user.id, on: context)

                // We shoudn't add status if user is muting statuses from that user.
                if userMute.muteStatuses == true {
                    shouldAddToUserTimeline = false
                }

                // We shoudn't add status if it's regular status and user is blocked from that user.
                let isUserBlocked = try await userBlockedUsersService.exists(userId: followerId,
                                                                             blockedUserId: status.$user.id,
                                                                             on: context.db)
                if isUserBlocked {
                    shouldAddToUserTimeline = false
                }

                if let statusUser {
                    if let userUrl = URL(string: statusUser.activityPubProfile) {
                        let isStatusUserDomainBlocked = try await userBlockedDomainsService.exists(userId: followerId,
                                                                                                    url: userUrl,
                                                                                                    on: context.db)
                        if isStatusUserDomainBlocked {
                            shouldAddToUserTimeline = false
                        }
                    }
                }

                // Add to timeline only when picture has not been visible in the user's timeline before.
                let alreadyExistsInUserTimeline = await self.alreadyExistsInUserTimeline(userId: followerId, status: status, on: context)
                if alreadyExistsInUserTimeline {
                    shouldAddToUserTimeline = false
                }

                if shouldAddToUserTimeline {
                    let newUserStatusId = context.application.services.snowflakeService.generate()
                    let userStatus = UserStatus(id: newUserStatusId,
                                                type: .hashtag,
                                                userId: followerId,
                                                statusId: statusId)

                    try await userStatus.create(on: context.application.db)
                }
            }

            page += 1
        }
    }

    func createOnLocalTimeline(mentionedUsers userIds: [Int64], status: Status, on context: ExecutionContext) async throws {
        let statusId = try status.requireID()
        let uniqueUserIds = Set(userIds)

        for userId in uniqueUserIds where userId != status.$user.id {
            let alreadyExists = try await UserStatus.query(on: context.db)
                .filter(\.$status.$id == statusId)
                .filter(\.$user.$id == userId)
                .first() != nil

            if alreadyExists {
                continue
            }

            let newUserStatusId = context.services.snowflakeService.generate()
            let userStatus = UserStatus(id: newUserStatusId,
                                        type: .mention,
                                        userId: userId,
                                        statusId: statusId)

            try await userStatus.create(on: context.db)
        }
    }

    public func reblogged(statusId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<User> {
        var queryBuilder = Status.query(on: context.db)
            .with(\.$user) { user in
                user
                    .with(\.$flexiFields)
                    .with(\.$roles)
            }
            .filter(\.$reblog.$id == statusId)
            .filter(.sql(embed: Self.visibilityFilter(userId: context.userId)))

        if let minId = linkableParams.minId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        }
        else if let maxId = linkableParams.maxId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        }
        else if let sinceId = linkableParams.sinceId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            queryBuilder = queryBuilder
                .sort(\.$createdAt, .descending)
        }

        let reblogs = try await queryBuilder
            .limit(linkableParams.limit)
            .all()

        let sortedReblogs = reblogs.sorted(by: { $0.id ?? 0 > $1.id ?? 0 })

        return LinkableResult(
            maxId: sortedReblogs.last?.stringId(),
            minId: sortedReblogs.first?.stringId(),
            data: sortedReblogs.map({ $0.user })
        )
    }

    public func favourited(statusId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<User> {
        var queryBuilder = StatusFavourite.query(on: context.db)
            .with(\.$user) { user in
                user
                    .with(\.$flexiFields)
                    .with(\.$roles)
            }
            .filter(\.$status.$id == statusId)

        if let minId = linkableParams.minId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        }
        else if let maxId = linkableParams.maxId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        }
        else if let sinceId = linkableParams.sinceId?.toId() {
            queryBuilder = queryBuilder
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            queryBuilder = queryBuilder
                .sort(\.$createdAt, .descending)
        }

        let reblogs = try await queryBuilder
            .limit(linkableParams.limit)
            .all()

        let sortedReblogs = reblogs.sorted(by: { $0.id ?? 0 > $1.id ?? 0 })

        return LinkableResult(
            maxId: sortedReblogs.last?.stringId(),
            minId: sortedReblogs.first?.stringId(),
            data: sortedReblogs.map({ $0.user })
        )
    }

    private func getUserMute(userId: Int64, mutedUserId: Int64, on context: ExecutionContext) async throws -> UserMute {
        let userMute = try await UserMute.query(on: context.db)
            .filter(\.$user.$id == userId)
            .filter(\.$mutedUser.$id == mutedUserId)
            .group(.or) { group in
                group
                    .filter(\.$muteEnd == nil)
                    .filter(\.$muteEnd > Date())
            }
            .first()

        if let userMute {
            return userMute
        }

        let id = context.services.snowflakeService.generate()
        return UserMute(id: id, userId: userId, mutedUserId: mutedUserId, muteStatuses: false, muteReblogs: false, muteNotifications: false)
    }

    private func alreadyExistsInUserTimeline(userId: Int64, status: Status, on context: ExecutionContext) async -> Bool {
        guard let orginalStatusId = status.$reblog.id ?? status.id else {
            return false
        }

        // Check if user alredy have orginal status (picture) on timeline (as orginal picture or reblogged).
        let statuses = try? await UserStatus.query(on: context.db)
            .join(Status.self, on: \UserStatus.$status.$id == \Status.$id)
            .filter(\.$user.$id == userId)
            .group(.or) { group in
                group
                    .filter(Status.self, \.$id == orginalStatusId)
                    .filter(Status.self, \.$reblog.$id == orginalStatusId)
            }
            .count()

        return (statuses ?? 0) > 0
    }

    /// Create notification about new comment to status (for comment/status owner only).
    private func notifyOwnerAboutComment(toStatusId: Int64, by userId: Int64, on context: ExecutionContext) async throws {
        guard let status = try await self.get(id: toStatusId, on: context.db) else {
            return
        }

        let mainStatus = try await self.getMainStatus(for: toStatusId, on: context)

        let notificationsService = context.services.notificationsService
        try await notificationsService.create(type: .newComment,
                                              to: status.user,
                                              by: userId,
                                              statusId: mainStatus?.id ?? status.id,
                                              mainStatusId: nil,
                                              on: context)
    }

    private func createMentionNotifications(status: Status, on context: ExecutionContext) async throws {
        let users: [User]
        if status.visibility == .followers {
            users = try await self.mentionedUsers(for: status, on: context)
        } else {
            users = try await status.mentions.asyncMap { mention in
                try await User.query(on: context.db)
                    .group(.or) { group in
                        group
                            .filter(\.$userNameNormalized == mention.userNameNormalized)
                            .filter(\.$accountNormalized == mention.userNameNormalized)
                    }
                    .first()
            }.compactMap { $0 }
        }

        let notificationsService = context.services.notificationsService
        for user in users {
            // Create notification for the mentioned user.
            try await notificationsService.create(type: .mention,
                                                  to: user,
                                                  by: status.$user.id,
                                                  statusId: status.requireID(),
                                                  mainStatusId: nil,
                                                  on: context)
        }
    }

    private func scheduleFavouriteSend(statusFavourite: StatusFavourite, on context: ExecutionContext) async throws {
        let isDirectMessage = statusFavourite.status.$directConversation.id != nil

        if isDirectMessage {
            guard statusFavourite.user.isLocal, statusFavourite.status.user.isLocal == false,
                  try await self.can(view: statusFavourite.status, userId: statusFavourite.$user.id, on: context) else {
                return
            }
        }

        let inbox = isDirectMessage ? statusFavourite.status.user.userInbox
            : (statusFavourite.status.user.sharedInbox ?? statusFavourite.status.user.userInbox)
        guard let inbox else {
            if isDirectMessage {
                throw DirectMessageError.recipientUnavailable
            }

            context.logger.warning("Favourite: '\(statusFavourite.stringId() ?? "")' cannot be send to inbox. Missing shared and user inboxes.")
            return
        }

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService
        let statusId = try statusFavourite.status.requireID()
        let userId = try statusFavourite.user.requireID()
        let statusFavouriteId = statusFavourite.stringId()

        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId, statusFavouriteId: statusFavouriteId)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: statusId,
                                                            userId: userId,
                                                            type: .like,
                                                            eventContext: eventContextString)

        let newStatusActivityPubEventItemId = snowflakeService.generate()
        let statusActivityPubEventItem = StatusActivityPubEventItem(id: newStatusActivityPubEventItemId,
                                                                    statusActivityPubEventId: newStatusActivityPubEventId,
                                                                    url: inbox)

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItem.create(on: database)
        }

        // Dispatch new queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext, maxRetryCount: isDirectMessage ? 3 : 0)
    }

    private func scheduleUnfavouriteSend(statusFavouriteId: String, user: User, status: Status, on context: ExecutionContext) async throws {
        let isDirectMessage = status.$directConversation.id != nil

        if isDirectMessage {
            guard user.isLocal, status.user.isLocal == false,
                  try await self.can(view: status, userId: user.requireID(), on: context) else {
                return
            }
        }

        let inbox = isDirectMessage ? status.user.userInbox : (status.user.sharedInbox ?? status.user.userInbox)
        guard let inbox else {
            if isDirectMessage {
                throw DirectMessageError.recipientUnavailable
            }

            context.logger.warning("Unfavourite: '\(statusFavouriteId)' cannot be send to inbox. Missing shared and user inboxes.")
            return
        }

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService
        let statusId = try status.requireID()
        let userId = try user.requireID()

        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId, statusFavouriteId: statusFavouriteId)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: statusId,
                                                            userId: userId,
                                                            type: .unlike,
                                                            eventContext: eventContextString)

        let newStatusActivityPubEventItemId = snowflakeService.generate()
        let statusActivityPubEventItem = StatusActivityPubEventItem(id: newStatusActivityPubEventItemId,
                                                                    statusActivityPubEventId: newStatusActivityPubEventId,
                                                                    url: inbox)

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItem.create(on: database)
        }

        // Dispatch new queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext, maxRetryCount: isDirectMessage ? 3 : 0)
    }

    func followersOnlyInboxes(for status: Status, on context: ExecutionContext) async throws -> Set<String> {
        let followsService = context.services.followsService
        let followers = try await followsService.getFollowersOfSharedInboxes(followersOf: status.$user.id, on: context)
        let mentions = try await self.mentionedUsers(for: status, on: context)
        let mentionedInboxes = mentions.filter { $0.isLocal == false }.compactMap { $0.sharedInbox ?? $0.userInbox }
        return Set(followers + mentionedInboxes)
    }

    func reblogDeliveryInboxes(for status: Status, on context: ExecutionContext) async throws -> [String] {
        let reblogId = try status.requireID()
        guard let originalId = status.$reblog.id else {
            return []
        }

        let events = try await StatusActivityPubEvent.query(on: context.db)
            .filter(\.$reblogStatusId == reblogId)
            .filter(\.$type == .announce)
            .all(\.$id)

        var eventIds = events
        if events.isEmpty, let createdAt = status.createdAt {
            // Previous releases associated Announce events with the original only.
            let legacyEvents = try await StatusActivityPubEvent.query(on: context.db)
                .filter(\.$status.$id == originalId)
                .filter(\.$user.$id == status.$user.id)
                .filter(\.$type == .announce)
                .filter(\.$reblogStatusId == nil)
                .all()

            let matchingEvents = legacyEvents.filter { event in
                guard let eventContext = event.eventContext,
                      let payload = try? ActivityPubStatusJobDataDto(from: eventContext) else {
                    return false
                }
                return payload.activityPubReblog?.activityPubStatusId == status.activityPubId
            }
            eventIds += try matchingEvents.map { try $0.requireID() }

            // Successful legacy events discarded their payloads. A unique event and boost can still be correlated.
            if matchingEvents.isEmpty, legacyEvents.count == 1,
               let legacy = legacyEvents.first, legacy.eventContext == nil,
               let eventCreatedAt = legacy.createdAt, eventCreatedAt >= createdAt,
               try await Status.query(on: context.db)
                .filter(\.$reblog.$id == originalId)
                .filter(\.$user.$id == status.$user.id)
                .count() == 1 {
                eventIds.append(try legacy.requireID())
            }
        }

        guard eventIds.isEmpty == false else {
            return []
        }

        return try await StatusActivityPubEventItem.query(on: context.db)
            .filter(\.$statusActivityPubEvent.$id ~~ eventIds)
            .group(.or) { group in
                group.filter(\.$isSuccess == true)
                if events.isEmpty == false {
                    // Include an in-flight delivery or a response lost after sending; legacy attempts were less precise.
                    group.group(.and) { attempted in
                        attempted.filter(\.$startAt != nil)
                        attempted.filter(\.$isSuspended != true)
                    }
                }
            }
            .field(\.$url)
            .unique()
            .all(\.$url)
    }

    private func mentionedUsers(for status: Status, on context: ExecutionContext) async throws -> [User] {
        guard let sql = context.db as? SQLDatabase else {
            throw Abort(.internalServerError, reason: "Status recipient lookup requires SQL.")
        }

        let statusId = try status.requireID()
        let userIds = try await sql.raw("""
            SELECT \(ident: "userId") FROM \(ident: StatusRecipient.schema)
            WHERE \(ident: "statusId") = \(bind: statusId)
            UNION
            SELECT \(ident: "userId") FROM \(ident: UserStatus.schema)
            WHERE \(ident: "statusId") = \(bind: statusId) AND \(ident: "userStatusType") = \(bind: UserStatusType.mention.rawValue)
            """).all(decodingColumn: "userId", as: Int64.self)

        guard userIds.isEmpty == false else {
            return []
        }

        return try await User.query(on: context.db).filter(\.$id ~~ userIds).all()
    }

    func createRecipients(status: Status, recipients: StatusRecipients, on context: ExecutionContext) async throws {
        try await self.createMentionRecipients(status: status, userIds: recipients.userIds, on: context)
        try await self.createActorRecipients(status: status, actorIds: recipients.actorIds, on: context)
    }

    private func createActorRecipients(status: Status, actorIds: Set<String>, on context: ExecutionContext) async throws {
        guard actorIds.isEmpty == false else {
            return
        }

        let statusId = try status.requireID()
        let recipients = actorIds.map { actorId in
            StatusActorRecipient(id: context.services.snowflakeService.generate(), statusId: statusId, activityPubProfile: actorId)
        }
        try await recipients.create(on: context.db)
    }

    private func synchronizeActorRecipients(status: Status, actorIds: Set<String>, on context: ExecutionContext) async throws {
        let statusId = try status.requireID()
        let existingIds = Set(try await StatusActorRecipient.query(on: context.db)
            .filter(\.$status.$id == statusId)
            .all(\.$activityPubProfile))
        let removedIds = existingIds.subtracting(actorIds)

        if removedIds.isEmpty == false {
            try await StatusActorRecipient.query(on: context.db)
                .filter(\.$status.$id == statusId)
                .filter(\.$activityPubProfile ~~ Array(removedIds))
                .delete()
        }

        try await self.createActorRecipients(status: status, actorIds: actorIds.subtracting(existingIds), on: context)
    }

    private func createMentionRecipients(status: Status, userIds: Set<Int64>, on context: ExecutionContext) async throws {
        let statusId = try status.requireID()
        let recipients = userIds.subtracting([status.$user.id]).map { userId in
            StatusRecipient(id: context.services.snowflakeService.generate(), statusId: statusId, userId: userId, recipientType: .cc)
        }

        if recipients.isEmpty == false {
            try await recipients.create(on: context.db)
        }
    }

    private func synchronizeMentionRecipients(status: Status, userIds: Set<Int64>, on context: ExecutionContext) async throws {
        let statusId = try status.requireID()
        let desiredIds = userIds.subtracting([status.$user.id])
        let existing = try await StatusRecipient.query(on: context.db)
            .filter(\.$status.$id == statusId)
            .all()
        let existingIds = Set(existing.map { $0.$user.id })
        let removedIds = existingIds.subtracting(desiredIds)

        if removedIds.isEmpty == false {
            try await StatusRecipient.query(on: context.db)
                .filter(\.$status.$id == statusId)
                .filter(\.$user.$id ~~ Array(removedIds))
                .delete()
        }

        try await self.createMentionRecipients(status: status, userIds: desiredIds.subtracting(existingIds), on: context)

        // Older mention timeline entries also grant access. Remove grants that the edited status no longer includes.
        let legacyMentions = UserStatus.query(on: context.db)
            .filter(\.$status.$id == statusId)
            .filter(\.$userStatusType == .mention)
        if desiredIds.isEmpty == false {
            legacyMentions.filter(\.$user.$id !~ Array(desiredIds))
        }
        try await legacyMentions.delete()
    }

    private func scheduleStatusSend(status: Status,
                                    mainStatus: Status?,
                                    sharedInbox: String?,
                                    followersOf userId: Int64?,
                                    type: StatusActivityPubEventType,
                                    on context: ExecutionContext) async throws {
        let followsService = context.services.followsService

        let sharedInboxesSet: Set<String>
        if status.visibility == .followers {
            // A followers-only reply is addressed to its own audience, not the thread's audience.
            sharedInboxesSet = try await self.followersOnlyInboxes(for: status, on: context)
        } else {
            let commonSharedInbox = sharedInbox.map { [$0] } ?? []
            let followersSharedInboxes = try await followsService.getFollowersOfSharedInboxes(followersOf: userId, on: context)
            let commentatorsSharedInboxes = try await self.getCommentatorsSharedInboxes(statusId: mainStatus?.requireID(), on: context)
            sharedInboxesSet = Set(commonSharedInbox + followersSharedInboxes + commentatorsSharedInboxes)
        }

        // Removed blocked instances from shared inboxes where status should be sent.
        let audienceOwnerId = status.visibility == .followers ? status.$user.id : userId
        let filteredSharedInboxes = await self.removeBlockedDomains(from: Array(sharedInboxesSet), userId: audienceOwnerId, on: context)

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService
        let statusId = try status.requireID()
        let userId = try status.user.requireID()

        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: statusId,
                                                            userId: userId,
                                                            type: type,
                                                            eventContext: eventContextString)

        let statusActivityPubEventItems = filteredSharedInboxes.map {
            let newStatusActivityPubEventItemId = snowflakeService.generate()
            return StatusActivityPubEventItem(id: newStatusActivityPubEventItemId, statusActivityPubEventId: newStatusActivityPubEventId, url: $0)
        }

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItems.create(on: database)
        }

        // Dispatch new queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext)
    }

    public func getCommentatorsSharedInboxes(statusId: Int64?, on context: ExecutionContext) async throws -> [String] {
        guard let statusId else {
            return []
        }

        let commentatorsSharedInboxes = try await Status.query(on: context.db)
            .filter(\.$mainReplyToStatus.$id == statusId)
            .join(User.self, on: \Status.$user.$id == \User.$id)
            .filter(User.self, \.$isLocal == false)
            .filter(User.self, \.$sharedInbox != nil)
            .field(User.self, \.$sharedInbox)
            .unique()
            .all()

        let commentatorsUserInboxes = try await Status.query(on: context.db)
            .filter(\.$mainReplyToStatus.$id == statusId)
            .join(User.self, on: \Status.$user.$id == \User.$id)
            .filter(User.self, \.$isLocal == false)
            .filter(User.self, \.$sharedInbox == nil)
            .filter(User.self, \.$userInbox != nil)
            .field(User.self, \.$userInbox)
            .unique()
            .all()

        let sharedInboxes = try commentatorsSharedInboxes.map({ try $0.joined(User.self).sharedInbox })
        let userInboxes = try commentatorsUserInboxes.map({ try $0.joined(User.self).userInbox })

        return (sharedInboxes + userInboxes).compactMap { $0 }
    }

    private func scheduleAnnounceSend(status: Status, original: Status, on context: ExecutionContext) async throws {
        let followsService = context.services.followsService
        let userId = status.$user.id
        let reblogStatusId = try original.requireID()

        // Notify the original author and the approved remote followers of the boosting actor.
        let followersSharedInboxes = try await followsService.getFollowersOfSharedInboxes(followersOf: userId, on: context)
        var inboxes = Set(followersSharedInboxes)
        if original.user.isLocal == false, let inbox = original.user.sharedInbox ?? original.user.userInbox {
            inboxes.insert(inbox)
        }
        let filteredSharedInboxes = await self.removeBlockedDomains(from: Array(inboxes), userId: userId, on: context)

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService

        // Create DTO with announce information used to reblog.
        let activityPubReblog = ActivityPubReblogDto(activityPubStatusId: status.activityPubId,
                                                     activityPubProfile: status.user.activityPubProfile,
                                                     published: status.createdAt ?? Date(),
                                                     activityPubReblogProfile: original.user.activityPubProfile,
                                                     activityPubReblogStatusId: original.activityPubId)

        // Prepare status ActivityPub event information.
        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId, activityPubReblog: activityPubReblog)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: reblogStatusId,
                                                            userId: userId,
                                                            type: .announce,
                                                            eventContext: eventContextString)

        statusActivityPubEvent.reblogStatusId = try status.requireID()

        let statusActivityPubEventItems = filteredSharedInboxes.map {
            let newStatusActivityPubEventItemId = snowflakeService.generate()
            return StatusActivityPubEventItem(id: newStatusActivityPubEventItemId, statusActivityPubEventId: newStatusActivityPubEventId, url: $0)
        }

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItems.create(on: database)
        }

        // Dispatch new queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext)
    }

    private func scheduleUnannounceSend(activityPubUnreblog: ActivityPubUnreblogDto, originalAuthor: User,
                                        on context: ExecutionContext) async throws {
        let followsService = context.services.followsService

        // Restricted Undo is delivered only to previously contacted inboxes.
        let followersSharedInboxes: [String]
        if let recipientInboxes = activityPubUnreblog.recipientInboxes {
            followersSharedInboxes = recipientInboxes
        } else {
            let followers = try await followsService.getFollowersOfSharedInboxes(followersOf: activityPubUnreblog.userId, on: context)
            var inboxes = Set(followers)
            if originalAuthor.isLocal == false, let inbox = originalAuthor.sharedInbox ?? originalAuthor.userInbox {
                inboxes.insert(inbox)
            }
            followersSharedInboxes = Array(inboxes)
        }

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService
        let statusId = activityPubUnreblog.orginalStatusId
        let userId = activityPubUnreblog.userId

        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId, activityPubUnreblog: activityPubUnreblog)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: statusId,
                                                            userId: userId,
                                                            type: .unannounce,
                                                            eventContext: eventContextString)

        statusActivityPubEvent.reblogStatusId = activityPubUnreblog.statusId

        let statusActivityPubEventItems = followersSharedInboxes.map {
            let newStatusActivityPubEventItemId = snowflakeService.generate()
            return StatusActivityPubEventItem(id: newStatusActivityPubEventItemId, statusActivityPubEventId: newStatusActivityPubEventId, url: $0)
        }

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItems.create(on: database)
        }

        // Dispatch new queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext)
    }

    private func scheduleCollectionSend(status: Status, type: StatusActivityPubEventType, on context: ExecutionContext) async throws {
        let followsService = context.services.followsService

        // Calculate followers shared inboxes (shared inbox preferred, user inbox fallback).
        let followersSharedInboxes = try await followsService.getFollowersOfSharedInboxes(followersOf: status.$user.id, on: context)

        // Removed blocked instances from inboxes where event should be sent.
        let filteredSharedInboxes = await self.removeBlockedDomains(from: Array(Set(followersSharedInboxes)), userId: status.$user.id, on: context)

        // Create array with integration information.
        let snowflakeService = context.services.snowflakeService
        let statusId = try status.requireID()
        let userId = try status.user.requireID()

        let newStatusActivityPubEventId = snowflakeService.generate()
        let eventContext = ActivityPubStatusJobDataDto(statusActivityPubEventId: newStatusActivityPubEventId)
        let eventContextString = try eventContext.encode()

        let statusActivityPubEvent = StatusActivityPubEvent(id: newStatusActivityPubEventId,
                                                            statusId: statusId,
                                                            userId: userId,
                                                            type: type,
                                                            eventContext: eventContextString)

        let statusActivityPubEventItems = filteredSharedInboxes.map {
            let newStatusActivityPubEventItemId = snowflakeService.generate()
            return StatusActivityPubEventItem(id: newStatusActivityPubEventItemId, statusActivityPubEventId: newStatusActivityPubEventId, url: $0)
        }

        // Save integration information into database.
        try await context.db.transaction { database in
            try await statusActivityPubEvent.create(on: database)
            try await statusActivityPubEventItems.create(on: database)
        }

        // Dispatch queue which will send real network requests to calculated inboxes.
        try await context
            .queues(.apStatus)
            .dispatch(ActivityPubStatusJob.self, eventContext)
    }

    func convertToDtos(statuses: [Status], on context: ExecutionContext) async -> [StatusDto] {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""

        guard let statuses = try? await self.visible(statuses: statuses, userId: context.userId, on: context) else {
            return []
        }

        let reblogIds = statuses.compactMap { $0.$reblog.id }
        let reblogStatuses = reblogIds.isEmpty ? [] : (try? await self.get(ids: reblogIds, on: context.db)) ?? []

        let allStatusIds = statuses.compactMap { $0.id } + reblogIds
        let favouritedStatuses = try? await self.statusesAreFavourited(statusIds: allStatusIds, on: context)
        let rebloggedStatuses = try? await self.statusesAreReblogged(statusIds: allStatusIds, on: context)
        let bookmarkedStatuses = try? await self.statusesAreBookmarked(statusIds: allStatusIds, on: context)
        let featuredStatuses = try? await self.statusesAreFeatured(statusIds: allStatusIds, on: context)

        let statusDtos = await statuses.asyncMap { status in
            var reblogDto: StatusDto? = nil
            if let reblogStatus = reblogStatuses.first(where: { $0.id == status.$reblog.id }) {

                // Sort and map attachments placed in rebloged status.
                let reblogAttachmentDtos = reblogStatus.attachments.sorted().map({ AttachmentDto(from: $0, baseImagesPath: baseImagesPath) })
                let userNameMaps = status.mentions.toDictionary()

                reblogDto = StatusDto(from: reblogStatus,
                                      userNameMaps: userNameMaps,
                                      baseAddress: baseAddress,
                                      baseImagesPath: baseImagesPath,
                                      attachments: reblogAttachmentDtos,
                                      reblog: nil,
                                      isFavourited: favouritedStatuses?.contains(where: { $0 == reblogStatus.id }) ?? false,
                                      isReblogged: rebloggedStatuses?.contains(where: { $0 == reblogStatus.id }) ?? false,
                                      isBookmarked: bookmarkedStatuses?.contains(where: { $0 == reblogStatus.id }) ?? false,
                                      isFeatured: featuredStatuses?.contains(where: { $0 == reblogStatus.id }) ?? false)
            }

            // Sort and map attachment in status.
            let attachmentDtos = status.attachments.sorted().map({ AttachmentDto(from: $0, baseImagesPath: baseImagesPath) })
            let userNameMaps = status.mentions.toDictionary()

            return StatusDto(from: status,
                             userNameMaps: userNameMaps,
                             baseAddress: baseAddress,
                             baseImagesPath: baseImagesPath,
                             attachments: attachmentDtos,
                             reblog: reblogDto,
                             isFavourited: favouritedStatuses?.contains(where: { $0 == status.id }) ?? false,
                             isReblogged: rebloggedStatuses?.contains(where: { $0 == status.id }) ?? false,
                             isBookmarked: bookmarkedStatuses?.contains(where: { $0 == status.id }) ?? false,
                             isFeatured: featuredStatuses?.contains(where: { $0 == status.id }) ?? false)
        }

        return statusDtos
    }

    func convertToDto(status: Status, attachments: [Attachment], attachUserInteractions: Bool, on context: ExecutionContext) async -> StatusDto {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""

        let attachmentDtos = attachments.sorted().map({ AttachmentDto(from: $0, baseImagesPath: baseImagesPath) })
        let userNameMaps = status.mentions.toDictionary()

        let isFavourited = attachUserInteractions ? (try? await self.statusIsFavourited(statusId: status.requireID(), on: context)) : nil
        let isReblogged = attachUserInteractions ? (try? await self.statusIsReblogged(statusId: status.requireID(), on: context)) : nil
        let isBookmarked = attachUserInteractions ? (try? await self.statusIsBookmarked(statusId: status.requireID(), on: context)) : nil
        let isFeatured = attachUserInteractions ? (try? await self.statusIsFeatured(statusId: status.requireID(), on: context)) : nil

        var reblogDto: StatusDto?
        if let reblogId = status.$reblog.id,
           let reblog = try? await self.get(id: reblogId, on: context.db),
           reblog.$reblog.id == nil,
           (try? await self.can(view: reblog, userId: context.userId, on: context)) == true {
            reblogDto = await self.convertToDto(status: reblog, attachments: reblog.attachments, attachUserInteractions: attachUserInteractions, on: context)
        }

        return StatusDto(from: status,
                         userNameMaps: userNameMaps,
                         baseAddress: baseAddress,
                         baseImagesPath: baseImagesPath,
                         attachments: attachmentDtos,
                         reblog: reblogDto,
                         isFavourited: isFavourited ?? false,
                         isReblogged: isReblogged ?? false,
                         isBookmarked: isBookmarked ?? false,
                         isFeatured: isFeatured ?? false)
    }

    func convertToDtos(statusHistories: [StatusHistory], on context: ExecutionContext) async -> [StatusDto] {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""

        let statusDtos = statusHistories.map { statusHistory in
            // Sort and map attachment in status.
            let attachmentDtos = statusHistory.attachments.sorted().map({ AttachmentDto(from: $0, baseImagesPath: baseImagesPath) })
            let userNameMaps = statusHistory.mentions.toDictionary()

            return StatusDto(from: statusHistory,
                             userNameMaps: userNameMaps,
                             baseAddress: baseAddress,
                             baseImagesPath: baseImagesPath,
                             attachments: attachmentDtos,
                             reblog: nil,
                             isFavourited: false,
                             isReblogged: false,
                             isBookmarked: false,
                             isFeatured: false)
        }

        return statusDtos
    }

    func convertToDtos(statusActivityPubEvents: [StatusActivityPubEvent], on context: ExecutionContext) async -> [StatusActivityPubEventDto] {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""

        let statusActivityPubEventDtos = statusActivityPubEvents.map { statusActivityPubEvent in
            return StatusActivityPubEventDto(id: statusActivityPubEvent.stringId(),
                                             user: UserDto(from: statusActivityPubEvent.user, baseImagesPath: baseImagesPath, baseAddress: baseAddress),
                                             statusId: "\(statusActivityPubEvent.$status.id)",
                                             type: StatusActivityPubEventTypeDto.from(statusActivityPubEvent.type),
                                             result: StatusActivityPubEventResultDto.from(statusActivityPubEvent.result),
                                             errorMessage: statusActivityPubEvent.errorMessage,
                                             attempts: statusActivityPubEvent.attempts,
                                             startAt: statusActivityPubEvent.startAt,
                                             endAt: statusActivityPubEvent.endAt,
                                             createdAt: statusActivityPubEvent.createdAt,
                                             updatedAt: statusActivityPubEvent.updatedAt,
                                             statusActivityPubEventItems: nil
            )
        }

        return statusActivityPubEventDtos
    }

    func convertToDtos(statusActivityPubEventItems: [StatusActivityPubEventItem], on context: ExecutionContext) async -> [StatusActivityPubEventItemDto] {
        let statusActivityPubEventItemDtos = statusActivityPubEventItems.map { statusActivityPubEventItem in
            return StatusActivityPubEventItemDto(
                id: statusActivityPubEventItem.stringId(),
                url: statusActivityPubEventItem.url,
                isSuccess: statusActivityPubEventItem.isSuccess,
                isSuspended: statusActivityPubEventItem.isSuspended,
                errorMessage: statusActivityPubEventItem.errorMessage,
                startAt: statusActivityPubEventItem.startAt,
                endAt: statusActivityPubEventItem.endAt,
                createdAt: statusActivityPubEventItem.createdAt,
                updatedAt: statusActivityPubEventItem.updatedAt
            )
        }

        return statusActivityPubEventItemDtos
    }

    func can(view status: Status, userId: Int64?, on context: ExecutionContext) async throws -> Bool {
        return try await self.visible(statuses: [status], userId: userId, on: context).isEmpty == false
    }

    func visible(statuses: [Status], userId: Int64?, on context: ExecutionContext) async throws -> [Status] {
        // Ordinary public statuses and the viewer's own statuses need no extra database lookup.
        let uncheckedStatuses = statuses.filter { status in
            status.$reblog.id != nil || (status.visibility.isPublic == false && status.$user.id != userId)
        }
        let uncheckedIds = Set(try uncheckedStatuses.map { try $0.requireID() })
        guard uncheckedIds.isEmpty == false else {
            return statuses
        }

        let visibleIds = Set(try await Status.query(on: context.db)
            .filter(\.$id ~~ Array(uncheckedIds))
            .filter(.sql(embed: Self.visibilityFilter(userId: userId)))
            .all(\.$id))

        return try statuses.filter { status in
            let id = try status.requireID()
            return uncheckedIds.contains(id) == false || visibleIds.contains(id)
        }
    }

    /// Applies the same audience check to a status and its original, including existing reblogs.
    /// EXISTS keeps the original query's cardinality and can be used before pagination.
    static func visibilityFilter(userId: Int64?, table: String = Status.schema) -> SQLQueryString {
        let audience = Self.audienceFilter(table: table, userId: userId)
        let originalAudience = Self.audienceFilter(table: "original", userId: userId)

        return """
            (\(audience) AND (
                \(ident: table).\(ident: "reblogId") IS NULL OR EXISTS (
                    SELECT 1 FROM \(ident: Status.schema) AS \(ident: "original")
                    WHERE \(ident: "original").\(ident: "id") = \(ident: table).\(ident: "reblogId")
                      AND \(ident: "original").\(ident: "reblogId") IS NULL
                      AND \(originalAudience)
                )
            ))
            """
    }

    /// Checks ownership, approved follower relationships and explicit recipients.
    /// Historical mentions have no recipient rows. Unknown remote actors are matched by their canonical actor ID.
    /// Direct conversations use recorded recipients rather than mention-based grants.
    private static func audienceFilter(table: String, userId: Int64?) -> SQLQueryString {
        let publicVisibility: SQLQueryString = """
            \(ident: table).\(ident: "visibility") IN (
                \(bind: StatusVisibility.public.rawValue), \(bind: StatusVisibility.quietPublic.rawValue))
            """
        guard let userId else {
            return publicVisibility
        }

        return """
            (\(publicVisibility)
             OR \(ident: table).\(ident: "userId") = \(bind: userId)
             OR (\(ident: table).\(ident: "visibility") = \(bind: StatusVisibility.followers.rawValue) AND EXISTS (
                 SELECT 1 FROM \(ident: Follow.schema) AS f
                 WHERE f.\(ident: "sourceId") = \(bind: userId)
                   AND f.\(ident: "targetId") = \(ident: table).\(ident: "userId")
                   AND f.\(ident: "approved") = \(bind: true)
             ))
             OR (\(ident: table).\(ident: "visibility") IN (
                     \(bind: StatusVisibility.followers.rawValue), \(bind: StatusVisibility.mentioned.rawValue))
                 AND \(ident: table).\(ident: "directConversationId") IS NULL AND EXISTS (
                 SELECT 1 FROM \(ident: UserStatus.schema) AS m
                 WHERE m.\(ident: "statusId") = \(ident: table).\(ident: "id")
                   AND m.\(ident: "userId") = \(bind: userId)
                   AND m.\(ident: "userStatusType") = \(bind: UserStatusType.mention.rawValue)
             ))
             OR (\(ident: table).\(ident: "visibility") = \(bind: StatusVisibility.followers.rawValue)
                 AND \(ident: table).\(ident: "isLocal") = \(bind: false)
                 AND \(ident: table).\(ident: "directConversationId") IS NULL AND EXISTS (
                 SELECT 1 FROM \(ident: StatusActorRecipient.schema) AS ar
                 JOIN \(ident: User.schema) AS recipient ON recipient.\(ident: "activityPubProfile") = ar.\(ident: "activityPubProfile")
                 WHERE ar.\(ident: "statusId") = \(ident: table).\(ident: "id")
                   AND recipient.\(ident: "id") = \(bind: userId)
                   AND recipient.\(ident: "isLocal") = \(bind: false)
                   AND recipient.\(ident: "deletedAt") IS NULL
             ))
             OR ((\(ident: table).\(ident: "visibility") = \(bind: StatusVisibility.followers.rawValue)
                 OR (\(ident: table).\(ident: "visibility") = \(bind: StatusVisibility.mentioned.rawValue)
                     AND \(ident: table).\(ident: "directConversationId") IS NOT NULL)) AND EXISTS (
                 SELECT 1 FROM \(ident: StatusRecipient.schema) AS r
                 WHERE r.\(ident: "statusId") = \(ident: table).\(ident: "id")
                   AND r.\(ident: "userId") = \(bind: userId)
             )))
            """
    }

    func getOrginalStatus(id: Int64, on database: Database) async throws -> Status? {
        let status = try await self.get(id: id, on: database)
        guard let status else {
            return nil
        }

        guard let reblogId = status.$reblog.id else {
            return status
        }

        return try await self.get(id: reblogId, on: database)
    }

    func getReblogStatus(id: Int64, userId: Int64, on context: ExecutionContext) async throws -> Status? {
        guard let requested = try await Status.find(id, on: context.db) else {
            return nil
        }

        // Users may always remove their own reblog, including after losing access to its original.
        if requested.$reblog.id != nil, requested.$user.id == userId {
            return try await self.get(id: id, on: context.db)
        }

        // A foreign reblog is an alias for its original only when the viewer may see that reblog.
        if requested.$reblog.id != nil, try await self.can(view: requested, userId: userId, on: context) == false {
            throw EntityForbiddenError.statusForbidden
        }

        let originalId = requested.$reblog.id ?? id
        guard let reblog = try await Status.query(on: context.db)
            .filter(\.$reblog.$id == originalId)
            .filter(\.$user.$id == userId)
            .first() else {
            return nil
        }

        return try await self.get(id: reblog.requireID(), on: context.db)
    }

    /// Function is returning main status in chain of the comments. When status is already main status then nil is returned.
    func getMainStatus(for id: Int64?, on context: ExecutionContext) async throws -> Status? {
        guard let id else {
            return nil
        }

        let ancestors = try await self.allAncestors(for: id, on: context)
        return ancestors.first
    }

    func updateReblogsCount(for statusId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            return
        }

        try await sql.raw("""
            UPDATE \(ident: Status.schema)
            SET \(ident: "reblogsCount") = (SELECT count(1) FROM \(ident: Status.schema) WHERE \(ident: "reblogId") = \(bind: statusId))
            WHERE \(ident: "id") = \(bind: statusId)
        """).run()
    }

    func updateFavouritesCount(for statusId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            return
        }

        try await sql.raw("""
            UPDATE \(ident: Status.schema)
            SET \(ident: "favouritesCount") = (SELECT count(1) FROM \(ident: StatusFavourite.schema) WHERE \(ident: "statusId") = \(bind: statusId))
            WHERE \(ident: "id") = \(bind: statusId)
        """).run()
    }

    func updateRepliesCount(for statusId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            return
        }

        try await sql.raw("""
            UPDATE \(ident: Status.schema)
            SET \(ident: "repliesCount") = (SELECT count(1) FROM \(ident: Status.schema) WHERE \(ident: "replyToStatusId") = \(bind: statusId))
            WHERE \(ident: "id") = \(bind: statusId)
        """).run()
    }

    func delete(owner userId: Int64, on context: ExecutionContext) async throws {
        let statuses = try await Status.query(on: context.db)
            .filter(\.$user.$id == userId)
            .field(\.$id)
            .all()

        var errorOccurred = false
        for status in statuses {
            do {
                try await self.delete(id: status.requireID(), on: context)
            } catch {
                errorOccurred = true
                await context.logger.store("Failed to delete status: '\(status.stringId() ?? "<unkown>")'.", error, on: context.application)
            }
        }

        if errorOccurred {
            throw StatusError.cannotDeleteStatus
        }
    }

    func delete(id statusId: Int64, on context: ExecutionContext) async throws {
        let database = context.db
        let status = try await Status.query(on: database)
            .filter(\.$id == statusId)
            .with(\.$attachments) { attachment in
                attachment.with(\.$exif)
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$emojis)
            .first()

        guard let status else {
            throw EntityNotFoundError.statusNotFound
        }

        // We have to delete all statuses that reblogged this status.
        let reblogs = try await Status.query(on: database)
            .filter(\.$reblog.$id == statusId)
            .all()

        // Public threads are removed recursively; direct-message replies remain in the conversation.
        let replies = try await Status.query(on: database)
            .filter(\.$replyToStatus.$id == statusId)
            .all()

        // We have to delete status from all users timelines.
        let statusTimelines = try await UserStatus.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete all status featured.
        let statusFeatured = try await FeaturedStatus.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete all status reports (direct and thread-main references).
        let statusReports = try await Report.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$status.$id == statusId)
                    .filter(\.$mainStatus.$id == statusId)
            }
            .all()

        // We have to delete all status bookmarks.
        let statusBookmarks = try await StatusBookmark.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete all status favourites.
        let statusFavourites = try await StatusFavourite.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete from trending statuses.
        let statusTrending = try await TrendingStatus.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete all timeline markers which point to this status.
        let timelineMarkers = try await TimelineMarker.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()

        // We have to delete all status histories.
        let statusHistories = try await StatusHistory.query(on: database)
            .filter(\.$orginalStatus.$id == statusId)
            .all()

        let statusHistoryIds = try statusHistories.map { try $0.requireID() }
        let attachmentHistories = try await AttachmentHistory.query(on: database)
            .filter(\.$statusHistory.$id ~~ statusHistoryIds)
            .all()

        let hashtagHistories = try await StatusHashtagHistory.query(on: database)
            .filter(\.$statusHistory.$id ~~ statusHistoryIds)
            .all()

        let mentionHistories = try await StatusMentionHistory.query(on: database)
            .filter(\.$statusHistory.$id ~~ statusHistoryIds)
            .all()

        let emojiHistories = try await StatusEmojiHistory.query(on: database)
            .filter(\.$statusHistory.$id ~~ statusHistoryIds)
            .all()

        // Delete all status ActivityPub events connected with status.
        let statusActivityPubEvents = try await StatusActivityPubEvent.query(on: database)
            .filter(\.$status.$id == statusId)
            .all()
        let statusActivityPubEventIds = try statusActivityPubEvents.map { try $0.requireID() }

        try await database.transaction { transaction in
            let transactionContext = context.with(transaction: transaction)

            if let conversationId = status.$directConversation.id {
                try await context.services.directMessagesService.preserveDeletedMessage(
                    status: status,
                    conversationId: conversationId,
                    on: transactionContext)
            }

            // Delete all status ActivityPub event items connected with event connected with status.
            try await StatusActivityPubEventItem.query(on: transaction)
                .filter(\.$statusActivityPubEvent.$id ~~ statusActivityPubEventIds)
                .delete()

            // Delete all status ActivityPub events connected with status.
            try await statusActivityPubEvents.delete(on: transaction)

            // We are disconnecting attachment histories from the status history. Attachment and files will be deleted by ClearAttachmentsJob.
            for attachmentHisotry in attachmentHistories {
                attachmentHisotry.$statusHistory.id = nil
                try await attachmentHisotry.save(on: transaction)
            }

            // First we need to delete all status histories children.
            try await emojiHistories.delete(on: transaction)
            try await mentionHistories.delete(on: transaction)
            try await hashtagHistories.delete(on: transaction)

            // We deleted all histories children, now we can delete status histories.
            try await statusHistories.delete(on: transaction)

            // Update camera/lens/film relationships and amounts before disconnecting attachments.
            try await context.services.exifService.synchronize(
                statusId: status.requireID(),
                previousAttachments: status.attachments,
                attachments: [],
                previousVisibility: status.visibility,
                visibility: nil,
                on: transactionContext
            )

            // We are disconnecting attachment from the status. Attachment and files will be deleted by ClearAttachmentsJob.
            for attachment in status.attachments {
                attachment.$status.id = nil
                try await attachment.save(on: transaction)
            }

            try await reblogs.asyncForEach { reblog in
                try await self.delete(id: reblog.requireID(), on: transactionContext)
            }

            if status.$directConversation.id != nil {
                // Read replies after taking the conversation lock, including replies committed during deletion setup.
                let directReplies = try await Status.query(on: transaction)
                    .filter(\.$replyToStatus.$id == statusId)
                    .all()

                // Keep the remote parent reference, while removing the foreign key to the deleted status.
                for reply in directReplies {
                    reply.replyToActivityPubId = status.activityPubId
                    reply.$replyToStatus.id = nil
                    try await reply.save(on: transaction)
                }

                // Edited replies retain their own parent foreign keys in history, even after the live reply is detached.
                // Preserve those versions, clearing only references to the message being deleted.
                try await StatusHistory.query(on: transaction)
                    .filter(\.$replyToStatus.$id == statusId)
                    .set(\.$replyToStatus.$id, to: nil)
                    .update()

                try await StatusHistory.query(on: transaction)
                    .filter(\.$mainReplyToStatus.$id == statusId)
                    .set(\.$mainReplyToStatus.$id, to: nil)
                    .update()
            } else {
                try await replies.asyncForEach { reply in
                    try await self.delete(id: reply.requireID(), on: transactionContext)
                }
            }

            try await statusTimelines.delete(on: transaction)
            try await statusFeatured.delete(on: transaction)
            try await statusReports.delete(on: transaction)
            try await statusBookmarks.delete(on: transaction)
            try await statusFavourites.delete(on: transaction)
            try await statusTrending.delete(on: transaction)
            try await timelineMarkers.delete(on: transaction)

            // Reload after deleting descendant statuses, including notifications tied to exact reblogs.
            let notifications = try await Notification.query(on: transaction)
                .group(.or) { group in
                    group.filter(\.$status.$id == statusId)
                    group.filter(\.$mainStatus.$id == statusId)
                    group.filter(\.$reblogStatus.$id == statusId)
                }
                .all()
            let notificationIds = try notifications.map { try $0.requireID() }
            try await NotificationMarker.query(on: transaction)
                .filter(\.$notification.$id ~~ notificationIds)
                .delete()
            try await notifications.delete(on: transaction)

            try await status.hashtags.delete(on: transaction)
            try await status.mentions.delete(on: transaction)
            try await status.emojis.delete(on: transaction)
            try await status.delete(on: transaction)
        }

        // We have to update number of user's statuses counter.
        try await self.updateStatusCount(for: status.$user.id, on: database)

        // We have to update number of statuses replies.
        if let replyToStatusId = status.$replyToStatus.id {
            try await self.updateRepliesCount(for: replyToStatusId, on: database)
        }
    }

    func statuses(for userId: Int64, linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<Status> {
        var query = Status.query(on: context.db)
            .group(.or) { group in
                group
                    .filter(\.$visibility ~~ [.public, .quietPublic])
                    .filter(\.$user.$id == userId)
            }
            .filter(.sql(embed: Self.visibilityFilter(userId: userId)))
            .sort(\.$createdAt, .descending)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$user)

        if let minId = linkableParams.minId?.toId() {
            query = query
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        } else if let maxId = linkableParams.maxId?.toId() {
            query = query
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        } else if let sinceId = linkableParams.sinceId?.toId() {
            query = query
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            query = query
                .sort(\.$createdAt, .descending)
        }

        let statuses = try await query
            .limit(linkableParams.limit)
            .all()

        return LinkableResult(
            maxId: statuses.last?.stringId(),
            minId: statuses.first?.stringId(),
            data: statuses
        )
    }

    func statuses(linkableParams: LinkableParams, on context: ExecutionContext) async throws -> LinkableResult<Status> {
        var query = Status.query(on: context.db)
            .filter(\.$visibility ~~ [.public, .quietPublic])
            .filter(.sql(embed: Self.visibilityFilter(userId: nil)))
            .sort(\.$createdAt, .descending)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$category)
            .with(\.$user)

        if let minId = linkableParams.minId?.toId() {
            query = query
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        }
        else if let maxId = linkableParams.maxId?.toId() {
            query = query
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        }
        else if let sinceId = linkableParams.sinceId?.toId() {
            query = query
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            query = query
                .sort(\.$createdAt, .descending)
        }

        let statuses = try await query
            .limit(linkableParams.limit)
            .all()

        return LinkableResult(
            maxId: statuses.last?.stringId(),
            minId: statuses.first?.stringId(),
            data: statuses
        )
    }

    func ancestors(for statusId: Int64, on context: ExecutionContext) async throws -> [Status] {
        let statuses = try await self.allAncestors(for: statusId, on: context)
        return try await self.visible(statuses: statuses, userId: context.userId, on: context)
    }

    private func allAncestors(for statusId: Int64, on context: ExecutionContext) async throws -> [Status] {
        guard let currentStatus = try await Status.query(on: context.db)
            .filter(\.$id == statusId)
            .first() else {
            return []
        }

        guard let replyToStatusId = currentStatus.$replyToStatus.id else {
            return []
        }

        var list: [Status] = []
        var visitedIds: Set<Int64> = [statusId]
        var currentReplyToStatusId: Int64? = replyToStatusId

        while let currentStatusId = currentReplyToStatusId {
            // Corrupt or federated parent links must not make context traversal loop forever.
            guard visitedIds.insert(currentStatusId).inserted else {
                break
            }

            if let ancestor = try await self.get(id: currentStatusId, on: context.db) {
                list.insert(ancestor, at: 0)
                currentReplyToStatusId = ancestor.$replyToStatus.id
            } else {
                currentReplyToStatusId = nil
            }
        }

        return list
    }

    func descendants(for statusId: Int64, on context: ExecutionContext) async throws -> [Status] {
        var visitedIds: Set<Int64> = [statusId]

        let statuses = try await descendants(for: statusId, visitedIds: &visitedIds, on: context)
        return try await self.visible(statuses: statuses, userId: context.userId, on: context)
    }

    func unlist(statusId: Int64, on database: Database) async throws {
        try await UserStatus.query(on: database)
            .filter(\.$status.$id == statusId)
            .delete()
    }

    func getStatusMentions(statusId: Int64,
                           note: String?,
                           on context: ExecutionContext) async -> (mentions: [StatusMention], userIds: Set<Int64>) {
        let userNames = note?.getUserNames() ?? []
        let normalizedNames = Set(userNames.map { $0.uppercased() })
        guard normalizedNames.isEmpty == false else {
            return ([], [])
        }

        // Resolve existing local and remote accounts together before attempting remote discovery.
        let existingUsers = (try? await User.query(on: context.db)
            .group(.or) { group in
                group.filter(\.$userNameNormalized ~~ Array(normalizedNames))
                group.filter(\.$accountNormalized ~~ Array(normalizedNames))
            }
            .field(\.$id)
            .field(\.$userNameNormalized)
            .field(\.$accountNormalized)
            .field(\.$url)
            .all()) ?? []

        var resolvedUsers: [String: User] = [:]
        var ambiguousNames: Set<String> = []
        for user in existingUsers {
            for name in Set([user.userNameNormalized, user.accountNormalized]).intersection(normalizedNames) {
                if let resolved = resolvedUsers[name], resolved.id != user.id {
                    ambiguousNames.insert(name)
                } else {
                    resolvedUsers[name] = user
                }
            }
        }

        let activityPubDownloadUserService = context.services.activityPubDownloadUserService
        for name in normalizedNames.subtracting(resolvedUsers.keys).subtracting(ambiguousNames) {
            if let originalName = userNames.first(where: { $0.uppercased() == name }),
               let user = try? await activityPubDownloadUserService.downloadIfMissing(userName: originalName, on: context) {
                resolvedUsers[name] = user
            }
        }

        var statusMentions: [StatusMention] = []
        var mentionedUserIds: Set<Int64> = []
        for userName in userNames {
            let normalizedName = userName.uppercased()
            let user = ambiguousNames.contains(normalizedName) ? nil : resolvedUsers[normalizedName]
            let newStatusMentionId = context.services.snowflakeService.generate()
            let statusMention = StatusMention(id: newStatusMentionId, statusId: statusId, userName: userName, userUrl: user?.url)
            statusMentions.append(statusMention)

            if let userId = user?.id {
                mentionedUserIds.insert(userId)
            }
        }

        return (statusMentions, mentionedUserIds)
    }

    func getStatusHashtags(statusId: Int64, note: String?, on context: ExecutionContext) async -> [StatusHashtag] {
        let hashtags = note?.getHashtags() ?? []
        var statusHashtags: [StatusHashtag] = []

        for hashtag in hashtags {
            let newStatusHastagId = context.services.snowflakeService.generate()
            let statusHashtag = StatusHashtag(id: newStatusHastagId, statusId: statusId, hashtag: hashtag)
            statusHashtags.append(statusHashtag)
        }

        return statusHashtags
    }

    private func statusIsReblogged(statusId: Int64, on context: ExecutionContext) async throws -> Bool {
        guard let authorizationPayloadId = context.userId else {
            return false
        }

        let amountOfStatuses = try await Status.query(on: context.db)
            .filter(\.$reblog.$id == statusId)
            .filter(\.$user.$id == authorizationPayloadId)
            .count()

        return amountOfStatuses > 0
    }

    private func statusesAreReblogged(statusIds: [Int64], on context: ExecutionContext) async throws -> [Int64] {
        guard let authorizationPayloadId = context.userId else {
            return []
        }

        let rebloggedStatuses = try await Status.query(on: context.db)
            .filter(\.$reblog.$id ~~ statusIds)
            .filter(\.$user.$id == authorizationPayloadId)
            .field(\.$reblog.$id)
            .all()

        return rebloggedStatuses.compactMap({ $0.$reblog.id })
    }

    private func statusIsFavourited(statusId: Int64, on context: ExecutionContext) async throws -> Bool {
        guard let authorizationPayloadId = context.userId else {
            return false
        }

        let amountOfFavourites = try await StatusFavourite.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$status.$id == statusId)
            .count()

        return amountOfFavourites > 0
    }

    private func statusesAreFavourited(statusIds: [Int64], on context: ExecutionContext) async throws -> [Int64] {
        guard let authorizationPayloadId = context.userId else {
            return []
        }

        let favouritedStatuses = try await StatusFavourite.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$status.$id ~~ statusIds)
            .field(\.$status.$id)
            .all()

        return favouritedStatuses.map({ $0.$status.id })
    }

    private func statusIsBookmarked(statusId: Int64, on context: ExecutionContext) async throws -> Bool {
        guard let authorizationPayloadId = context.userId else {
            return false
        }

        let amountOfBookmarks = try await StatusBookmark.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$status.$id == statusId)
            .count()

        return amountOfBookmarks > 0
    }

    private func statusesAreBookmarked(statusIds: [Int64], on context: ExecutionContext) async throws -> [Int64] {
        guard let authorizationPayloadId = context.userId else {
            return []
        }

        let bookmarkedStatuses = try await StatusBookmark.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$status.$id ~~ statusIds)
            .field(\.$status.$id)
            .all()

        return bookmarkedStatuses.map({ $0.$status.id })
    }

    private func statusIsFeatured(statusId: Int64, on context: ExecutionContext) async throws -> Bool {
        let amount = try await FeaturedStatus.query(on: context.db)
            .filter(\.$status.$id == statusId)
            .count()

        return amount > 0
    }

    private func statusesAreFeatured(statusIds: [Int64], on context: ExecutionContext) async throws -> [Int64] {
        guard let authorizationPayloadId = context.userId else {
            return []
        }

        let featuredStatuses = try await FeaturedStatus.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$status.$id ~~ statusIds)
            .field(\.$status.$id)
            .all()

        return featuredStatuses.map({ $0.$status.id })
    }

    private func getMentionedUsers(for status: Status, on context: ExecutionContext) async throws -> [Int64] {
        var userIds: [Int64] = []

        for mention in status.mentions {
            let user = try await User.query(on: context.db)
                .group(.or) { group in
                    group
                        .filter(\.$userNameNormalized == mention.userNameNormalized)
                        .filter(\.$accountNormalized == mention.userNameNormalized)
                }
                .filter(\.$isLocal == true)
                .first()

            guard let user else {
                continue
            }

            try userIds.append(user.requireID())
        }

        return userIds
    }

    func getCategory(basedOn hashtags: [NoteTagDto], and categories: [NoteTagDto], on context: ExecutionContext) async throws -> Category? {
        let alwaysCalculateCategory = context.settings.cached?.alwaysCalculateCategory ?? false
        
        // First we can return category base on it's name.
        let categoryFromDatabase = try await self.getCategoryFromDatabase(categories: categories, on: context)
        
        // When we don't need to recalculate category and we've found category we can return it.
        if alwaysCalculateCategory == false, let categoryFromDatabase {
            return categoryFromDatabase
        }

        // When we cannot find category based on the name (from tag) then we can calculate based on the hashtags.
        let hashtagString = hashtags.map { $0.name }
        let calculatedCategory = try await getCategory(basedOn: hashtagString, on: context.db)

        // We are retutning calculated category or category from database when we cannot calculate new category.
        return calculatedCategory ?? categoryFromDatabase
    }

    private func createOnUserOwnerTimeline(ownerUserId: Int64, statusId: Int64, on context: ExecutionContext) async throws {
        let ownerStatusFromDatabase = try await UserStatus.query(on: context.application.db)
            .filter(\.$user.$id == ownerUserId)
            .filter(\.$status.$id == statusId)
            .first()

        guard ownerStatusFromDatabase == nil else {
            return
        }

        let ownerUserStatusId = context.application.services.snowflakeService.generate()
        let ownerUserStatus = UserStatus(id: ownerUserStatusId, type: .owner, userId: ownerUserId, statusId: statusId)
        try await ownerUserStatus.create(on: context.application.db)
    }

    private func getCategory(basedOn hashtags: [String], on database: Database) async throws -> Category? {
        guard hashtags.count > 0 else {
            return nil
        }

        let hashtagsNormalized = hashtags.map { $0.uppercased().replacingOccurrences(of: "#", with: "").trimmingCharacters(in: [" "]) }
        let categoryQuery = try await Category.query(on: database)
            .join(CategoryHashtag.self, on: \Category.$id == \CategoryHashtag.$category.$id)
            .filter(CategoryHashtag.self, \.$hashtagNormalized ~~ hashtagsNormalized)
            .filter(Category.self, \.$isEnabled == true)
            .sort(Category.self, \.$priority, .ascending)
            .first()

        return categoryQuery
    }
    
    private func getCategoryFromDatabase(categories: [NoteTagDto], on context: ExecutionContext) async throws -> Category? {
        if let category = categories.first {
            let categoryNormalized = category.name.uppercased().trimmingCharacters(in: [" "])
            if let categoryFromDatabase = try await Category.query(on: context.db)
                .filter(\.$nameNormalized == categoryNormalized)
                .first() {
                return categoryFromDatabase
            }
        }
        
        return nil
    }

    private func saveAttachment(attachment: MediaAttachmentDto, userId: Int64, order: Int, on context: ExecutionContext) async throws -> Attachment? {
        guard attachment.mediaType.starts(with: "image/") else {
            return nil
        }

        let temporaryFileService = context.services.temporaryFileService
        let storageService = context.services.storageService

        var temporaryFiles: [URL] = []
        var storedFiles: [String] = []
        let savedAttachment: Attachment

        do {
            // Save image to temp folder.
            context.logger.info("Saving attachment '\(attachment.url)' to temporary folder.")
            let tmpOriginalFileUrl = try await temporaryFileService.save(url: attachment.url, toFolder: nil, on: context)
            temporaryFiles.append(tmpOriginalFileUrl)

            // Create image in the memory.
            context.logger.info("Opening image '\(attachment.url)' in memory.")
            guard let image = Image.create(path: tmpOriginalFileUrl) else {
                throw AttachmentError.createResizedImageFailed
            }

            // Read Exif orientation.
            let orientation = ImageOrientation(fileUrl: tmpOriginalFileUrl, on: context.application)

            // Rotate based on orientation before creating the resized copy.
            guard let rotatedImage = image.rotate(basedOn: orientation) else {
                throw AttachmentError.imageRotationFailed
            }

            // Resize image.
            context.logger.info("Resizing image '\(attachment.url)'.")
            guard let resized = rotatedImage.resizedTo(width: 800) else {
                throw AttachmentError.imageResizeFailed
            }

            // Get fileName from URL.
            let fileName = attachment.url.fileName
            let originalFileName = attachment.originalImagePreserved
                ? try OriginalImageFile.storageFileName(for: tmpOriginalFileUrl, fallbackFileName: fileName)
                : fileName

            let applicationSettings = context.settings.cached
            let imageQuality = applicationSettings?.imageQuality ?? Constants.imageQuality

            // Save resized image in temp folder.
            context.logger.info("Saving resized image '\(fileName)' in temporary folder.")
            let tmpSmallFileUrl = try temporaryFileService.temporaryPath(based: fileName, on: context)
            temporaryFiles.append(tmpSmallFileUrl)
            resized.write(to: tmpSmallFileUrl, quality: imageQuality)

            // Prepare the optional HDR variant before creating any objects in storage.
            var tmpOriginalHdrFileUrl: URL?
            if let hdrImageUrl = attachment.hdrImageUrl {
                context.logger.info("Saving attachment HDR image '\(hdrImageUrl)' to temporary folder.")
                let url = try await temporaryFileService.save(url: hdrImageUrl, toFolder: nil, on: context)
                temporaryFiles.append(url)
                tmpOriginalHdrFileUrl = url
            }

            // Save original image.
            context.logger.info("Saving original image '\(tmpOriginalFileUrl)' in storage provider.")
            let savedOriginalFileName = try await storageService.save(fileName: originalFileName, url: tmpOriginalFileUrl, on: context)
            storedFiles.append(savedOriginalFileName)

            // Save small image.
            context.logger.info("Saving resized image '\(tmpSmallFileUrl)' in storage provider.")
            let savedSmallFileName = try await storageService.save(fileName: fileName, url: tmpSmallFileUrl, on: context)
            storedFiles.append(savedSmallFileName)

            var savedOriginalHdrFileName: String?
            if let tmpOriginalHdrFileUrl {
                context.logger.info("Saving original HDR image '\(tmpOriginalHdrFileUrl)' in storage provider.")
                let hdrFileName = try await storageService.save(fileName: tmpOriginalHdrFileUrl.lastPathComponent,
                                                                url: tmpOriginalHdrFileUrl,
                                                                on: context)
                storedFiles.append(hdrFileName)
                savedOriginalHdrFileName = hdrFileName
            }

            // Prepare records to save in the database.
            let originalFileInfoId = context.application.services.snowflakeService.generate()
            let originalFileInfo = FileInfo(id: originalFileInfoId,
                                            fileName: savedOriginalFileName,
                                            width: image.size.width,
                                            height: image.size.height)

            let smallFileInfoId = context.application.services.snowflakeService.generate()
            let smallFileInfo = FileInfo(id: smallFileInfoId,
                                         fileName: savedSmallFileName,
                                         width: resized.size.width,
                                         height: resized.size.height)

            var originalHdrFileInfo: FileInfo?
            if let savedOriginalHdrFileName {
                let originalHdrFileInfoId = context.application.services.snowflakeService.generate()
                originalHdrFileInfo = FileInfo(id: originalHdrFileInfoId,
                                               fileName: savedOriginalHdrFileName,
                                               width: image.size.width,
                                               height: image.size.height)
            }

            savedAttachment = try await self.persistAttachment(
                attachment: attachment,
                userId: userId,
                order: order,
                files: (originalFileInfo, smallFileInfo, originalHdrFileInfo),
                on: context
            )
        } catch {
            // Run rollback even if the importing task was cancelled.
            await Task { [temporaryFiles, storedFiles] in
                await self.cleanUpAttachmentFiles(temporaryFiles: temporaryFiles, storedFiles: storedFiles, on: context)
            }.value
            throw error
        }

        await self.cleanUpAttachmentFiles(temporaryFiles: temporaryFiles, storedFiles: [], on: context)
        return savedAttachment
    }

    private func persistAttachment(
        attachment: MediaAttachmentDto,
        userId: Int64,
        order: Int,
        files: (original: FileInfo, small: FileInfo, hdr: FileInfo?),
        on context: ExecutionContext
    ) async throws -> Attachment {
        let (originalFileInfo, smallFileInfo, originalHdrFileInfo) = files

        // Get location id.
        var locationId: Int64? = nil
        if let geonameId = attachment.location?.geonameId {
            locationId = try await Location.query(on: context.application.db).filter(\.$geonameId == geonameId).first()?.id
        }

        let attachmentId = context.application.services.snowflakeService.generate()
        let attachmentEntity = try Attachment(id: attachmentId,
                                              userId: userId,
                                              originalFileId: originalFileInfo.requireID(),
                                              smallFileId: smallFileInfo.requireID(),
                                              originalHdrFileId: originalHdrFileInfo?.id,
                                              description: attachment.name,
                                              blurhash: attachment.blurhash,
                                              locationId: locationId,
                                              order: order,
                                              originalImagePreserved: attachment.originalImagePreserved)

        // Save attachment and file records in one transaction.
        context.logger.info("Saving attachment '\(attachment.url)' in database.")
        try await context.application.db.transaction { database in
            try await originalFileInfo.save(on: database)
            try await smallFileInfo.save(on: database)
            if let originalHdrFileInfo {
                try await originalHdrFileInfo.save(on: database)
            }
            try await attachmentEntity.save(on: database)

            let id = context.application.services.snowflakeService.generate()
            if let exifDto = attachment.exif,
               let exif = Exif(id: id,
                               make: exifDto.make,
                               model: exifDto.model,
                               lens: exifDto.lens,
                               createDate: exifDto.createDate,
                               focalLenIn35mmFilm: exifDto.focalLenIn35mmFilm,
                               fNumber: exifDto.fNumber,
                               exposureTime: exifDto.exposureTime,
                               photographicSensitivity: exifDto.photographicSensitivity,
                               film: exifDto.film,
                               latitude: exifDto.latitude,
                               longitude: exifDto.longitude,
                               flash: exifDto.flash,
                               focalLength: exifDto.focalLength) {
                // Save exif data from extension.
                try await attachmentEntity.$exif.create(exif, on: database)
            } else if let exifDataDto = attachment.exifData,
                      let exif = Exif(id: id, exifData: exifDataDto) {
                // Save exif data from FEP.
                try await attachmentEntity.$exif.create(exif, on: database)
            }

            context.logger.info("Attachment '\(attachment.url)' saved in database.")
        }

        return attachmentEntity
    }

    private func cleanUpAttachmentFiles(temporaryFiles: [URL], storedFiles: [String], on context: ExecutionContext) async {
        let storageService = context.services.storageService
        let temporaryFileService = context.services.temporaryFileService

        for fileName in storedFiles {
            do {
                try await storageService.delete(fileName: fileName, on: context)
            } catch {
                context.logger.warning("Could not remove attachment file '\(fileName)' from storage: \(error)")
            }
        }

        for url in temporaryFiles {
            do {
                try await temporaryFileService.delete(url: url, on: context)
            } catch {
                context.logger.warning("Could not remove temporary attachment file '\(url)': \(error)")
            }
        }
    }

    private func createCc(status: Status, replyToStatus: Status?) -> ComplexType<ActorDto> {
        if let replyToStatusActivityPubProfile = replyToStatus?.user.activityPubProfile,
           replyToStatusActivityPubProfile != status.user.activityPubProfile {

            // For reply statuses we are always sending 'Unlisted'. For that kind #Public have to be specified in the cc field,
            // "followers" have to be send in the "to" field.
            return .multiple([
                    ActorDto(id: "https://www.w3.org/ns/activitystreams#Public"),
                    ActorDto(id: replyToStatusActivityPubProfile)])
        }

        // For regular statuses #Public have "to" be specified in to field.
        return .multiple([ActorDto(id: "\(status.user.activityPubProfile)/followers")])
    }

    private func createTo(status: Status, replyToStatus: Status?) -> ComplexType<ActorDto> {
        if let replyToStatusActivityPubProfile = replyToStatus?.user.activityPubProfile,
           replyToStatusActivityPubProfile != status.user.activityPubProfile {

            // For reply statuses we are always sending 'Unlisted'. For that kind #Public have to be specified in the cc field,
            // "followers" have to be send in the "to" field.
            return .multiple([ActorDto(id: "\(status.user.activityPubProfile)/followers")])
        }

        // For regular statuses #Public have to be specified in "to" field.
        return .multiple([ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")])
    }

    private func downloadEmojis(emojis: [NoteTagDto], on context: ExecutionContext) async throws-> [String: String] {
        let storageService = context.application.services.storageService
        var downloadedEmojis: [String: String] =  [:]

        for emoji in emojis {
            if let url = emoji.icon?.url, let emojiId = emoji.id {
                let fileName = try await storageService.download(url: url, on: context)
                downloadedEmojis[emojiId] = fileName
            }
        }

        return downloadedEmojis
    }

    private func getNoteMentions(statusMentions: [StatusMention], on context: ExecutionContext) async throws -> [NoteTagDto] {
        var mentions: [NoteTagDto] = []
        for mention in statusMentions {
            let mentionedUser = try await User.query(on: context.db)
                .group(.or) { queryGroup in
                    queryGroup.filter(\.$userNameNormalized == mention.userNameNormalized)
                    queryGroup.filter(\.$accountNormalized == mention.userNameNormalized)
                }
                .first()

            if let mentionedUser {
                mentions.append(NoteTagDto(userName: mentionedUser.account, activityPubProfile: mentionedUser.activityPubProfile))
            }
        }

        return mentions
    }

    private func getStatusMentions(status: Status, userNames: [NoteTagDto], on context: ExecutionContext) async throws -> [StatusMention] {
        let activityPubDownloadUserService = context.services.activityPubDownloadUserService
        var statusMentions: [StatusMention] = []

        for userName in userNames {
            let newStatusMentionId = context.application.services.snowflakeService.generate()

            let user: User? = if let activityubProfile = userName.href {
                try? await activityPubDownloadUserService.downloadIfNeeded(activityPubProfile: activityubProfile, on: context)
            } else {
                nil
            }

            let statusMention = try StatusMention(id: newStatusMentionId, statusId: status.requireID(), userName: userName.name, userUrl: user?.url)
            statusMentions.append(statusMention)
        }

        return statusMentions
    }

    private func getStatusHashtags(status: Status, hashtags: [NoteTagDto], on context: ExecutionContext) async throws -> [StatusHashtag] {
        var statusHashtags: [StatusHashtag] = []

        for hashtag in hashtags {
            let newStatusHashtagId = context.application.services.snowflakeService.generate()
            let statusHashtag = try StatusHashtag(id: newStatusHashtagId, statusId: status.requireID(), hashtag: hashtag.name)

            // Add to list of hastags only unique hashtags.
            if statusHashtags.contains(where: { $0.hashtagNormalized == statusHashtag.hashtagNormalized }) == false {
                statusHashtags.append(statusHashtag)
            }
        }

        return statusHashtags
    }

    private func sendUpdateNotifications(for status: Status, on context: ExecutionContext) async throws {
        let notificationsService = context.services.notificationsService

        let size = 100
        var page = 0

        // We have to download ancestors when status is comment (in notifications screen we can show main photo which is favourited).
        let ancestors = try await self.allAncestors(for: status.requireID(), on: context)

        // We have to iterate by boosts and send update notifications.
        while true {
            let result = try await Status.query(on: context.db)
                .with(\.$user)
                .filter(\.$reblog.$id == status.requireID())
                .sort(\.$id, .ascending)
                .paginate(PageRequest(page: page, per: size))

            if result.items.isEmpty {
                break
            }

            for reblogStatus in result.items {
                try await notificationsService.create(type: .update,
                                                      to: reblogStatus.user,
                                                      by: status.user.requireID(),
                                                      statusId: status.requireID(),
                                                      mainStatusId: ancestors.first?.id,
                                                      on: context)
            }

            page += 1
        }
    }

    private func removeBlockedDomains(from urls: [String], userId: Int64?, on context: ExecutionContext) async -> [String] {
        // Download all blocked domains (for instance and user).
        let instanceBlockedDomains = await self.getInstanceBlockedDomains(on: context)
        let userBlockedDomains = await self.getUserBlockedDomains(for: userId, on: context)
        let allBlockedDomains = instanceBlockedDomains + userBlockedDomains

        // Remove from urls all urls which contains blocked domains.
        let filteredUrls = urls.compactMap { url in
            allBlockedDomains.contains(url.host) ? nil : url
        }

        return filteredUrls
    }

    private func getInstanceBlockedDomains(on context: ExecutionContext) async -> [String] {
        let instanceBlockedDomainsKey = String(describing: [InstanceBlockedDomain].self)

        // First we can get instance blocked domains from memory cache.
        if let instanceBlockedDomainsFromCache: [String] = try? await context.cache.get(instanceBlockedDomainsKey) {
            return instanceBlockedDomainsFromCache
        }

        // If we don't have it in the cache we have to download them from database.
        guard let instanceBlockedDomainsFromDatabase = try? await InstanceBlockedDomain.query(on: context.db).all() else {
            return []
        }

        // And store it in the cache for next requests.
        let instanceBlockedDomains = instanceBlockedDomainsFromDatabase.map { $0.domain }
        try? await context.cache.set(instanceBlockedDomainsKey, to: instanceBlockedDomains, expiresIn: .minutes(60))

        return instanceBlockedDomains
    }

    private func getUserBlockedDomains(for userId: Int64?, on context: ExecutionContext) async -> [String] {
        guard let userId else {
            return []
        }

        if let userBlockedDomains = try? await UserBlockedDomain.query(on: context.db).filter(\.$user.$id == userId).all() {
            return userBlockedDomains.map { $0.domain }
        }

        return []
    }

    /// Visits each status once, including hidden branches, so existing cycles cannot exhaust context requests.
    private func descendants(for statusId: Int64, visitedIds: inout Set<Int64>, on context: ExecutionContext) async throws -> [Status] {
        let directStatuses = try await Status.query(on: context.db)
            .filter(\.$replyToStatus.$id == statusId)
            .with(\.$user)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$category)
            .with(\.$user)
            .sort(\.$createdAt, .ascending)
            .all()

        var statuses: [Status] = []
        var unvisitedStatuses: [Status] = []

        for status in directStatuses {
            guard visitedIds.insert(try status.requireID()).inserted else {
                continue
            }

            unvisitedStatuses.append(status)

            statuses.append(status)
        }

        // Traverse every branch, including replies hidden from the requesting user,
        // because a visible status may be a descendant of a hidden one.
        for status in unvisitedStatuses {
            let subStatuses = try await descendants(for: status.requireID(), visitedIds: &visitedIds, on: context)
            statuses = statuses + subStatuses
        }

        return statuses
    }

}
