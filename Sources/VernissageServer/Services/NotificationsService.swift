//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import FluentSQL
import ActivityPubKit
import Queues

extension Application.Services {
    struct NotificationsServiceKey: StorageKey {
        typealias Value = NotificationsServiceType
    }

    var notificationsService: NotificationsServiceType {
        get {
            self.application.storage[NotificationsServiceKey.self] ?? NotificationsService()
        }
        nonmutating set {
            self.application.storage[NotificationsServiceKey.self] = newValue
        }
    }
}

@_documentation(visibility: private)
protocol NotificationsServiceType: Sendable {
    /// Creates a new notification of a specific type for a user, optionally linked to statuses, and triggers web push notifications if enabled.
    /// Reblog notifications must use createReblog so their exact audience is checked.
    ///
    /// - Parameters:
    ///   - type: The type of notification to create.
    ///   - user: The user who will receive the notification.
    ///   - byUserId: The Id of the user who triggers the notification.
    ///   - statusId: The Id of the related status (optional).
    ///   - mainStatusId: The Id of the main status for threads (optional).
    ///   - context: The execution context providing access to services, settings, and the database.
    /// - Throws: An error if notification creation or delivery fails.
    func create(type: NotificationType, to user: User, by byUserId: Int64, statusId: Int64?, mainStatusId: Int64?, on context: ExecutionContext) async throws
    
    /// Notifies the original author of a reblog only when they may see that exact reblog.
    /// - Parameters:
    ///   - reblog: The newly persisted reblog.
    ///   - original: The original status with its author loaded.
    ///   - context: The execution context for permissions, storage and delivery.
    /// - Throws: Database or notification delivery errors.
    func createReblog(reblog: Status, original: Status, on context: ExecutionContext) async throws

    /// Saves a notification using the supplied database transaction, without dispatching push jobs.
    /// Applies local-user, mute, block and deduplication checks. Nil means no notification was created.
    func createStored(type: NotificationType, to user: User, by byUserId: Int64, statusId: Int64?, mainStatusId: Int64?, on context: ExecutionContext) async throws -> Notification?

    /// Dispatches pushes for persisted notifications. Call only after committing the transaction that created them.
    func sendWebPushes(for notifications: [Notification], on context: ExecutionContext) async throws

    /// Deletes a notification of a specific type between users and updates the notification marker if needed.
    ///
    /// - Parameters:
    ///   - type: The type of notification to delete.
    ///   - userId: The recipient user Id.
    ///   - byUserId: The sender user Id.
    ///   - statusId: The Id of the related status.
    ///   - database: The database connection to use.
    /// - Throws: An error if deletion fails.
    func delete(type: NotificationType, to userId: Int64, by byUserId: Int64, statusId: Int64, on database: Database) async throws
    
    /// Removes notifications for the reblog being withdrawn and advances affected notification markers.
    /// - Parameters:
    ///   - reblog: The reblog about to be removed.
    ///   - original: The original status.
    ///   - database: The database transaction used for removal.
    /// - Throws: Database errors.
    func deleteReblog(reblog: Status, original: Status, on database: Database) async throws

    /// Retrieves a paginated list of notifications for a user, supporting various filters and sorting.
    ///
    /// - Parameters:
    ///   - userId: The user Id for whom to retrieve notifications.
    ///   - linkableParams: Parameters for pagination, filtering, and sorting.
    ///   - database: The database connection to use.
    /// - Returns: An array of notifications.
    /// - Throws: An error if fetching notifications fails.
    func list(for userId: Int64, linkableParams: LinkableParams, on database: Database) async throws -> [Notification]
    
    /// Counts the number of unread notifications for a user and returns the current notification marker.
    ///
    /// - Parameters:
    ///   - userId: The user Id for whom to count notifications.
    ///   - database: The database connection to use.
    /// - Returns: A tuple containing the count and the notification marker (if present).
    /// - Throws: An error if counting notifications fails.
    func count(for userId: Int64, on database: Database) async throws -> (count: Int, marker: NotificationMarker?)
}

/// A service for managing notifications in the system.
final class NotificationsService: NotificationsServiceType {
    func create(type: NotificationType, to user: User, by byUserId: Int64, statusId: Int64?, mainStatusId: Int64?, on context: ExecutionContext) async throws {
        guard let notification = try await self.createStored(type: type,
                                                             to: user,
                                                             by: byUserId,
                                                             statusId: statusId,
                                                             mainStatusId: mainStatusId,
                                                             on: context) else {
            return
        }

        try await sendWebPushes(for: [notification], on: context)
    }

    func createReblog(reblog: Status, original: Status, on context: ExecutionContext) async throws {
        guard original.user.isLocal, reblog.$reblog.id == original.id,
              try await context.services.statusesService.can(view: reblog, userId: original.$user.id, on: context) else {
            return
        }

        guard let notification = try await self.createStored(type: .reblog, to: original.user, by: reblog.$user.id,
                                                             statusId: original.requireID(), mainStatusId: nil,
                                                             reblogStatusId: reblog.requireID(), on: context) else {
            return
        }

        try await self.sendWebPushes(for: [notification], on: context)
    }

    public func sendWebPushes(for notifications: [Notification], on context: ExecutionContext) async throws {
        guard context.settings.cached?.isWebPushEnabled == true else {
            return
        }

        for notification in notifications {
            guard let user = try await User.find(notification.$user.id, on: context.db) else {
                continue
            }

            let webPushes = try await createWebPushes(for: notification,
                                                      toUser: user,
                                                      byUserId: notification.$byUser.id,
                                                      on: context.db)

            for webPush in webPushes {
                try await context.queues(.webPush)
                    .dispatch(WebPushSenderJob.self, webPush, maxRetryCount: 3)
            }
        }
    }

    /// Persists a notification without queue dispatch, so callers can include it in their own transaction.
    public func createStored(type: NotificationType,
                             to user: User,
                             by byUserId: Int64,
                             statusId: Int64?,
                             mainStatusId: Int64?,
                             on context: ExecutionContext) async throws -> Notification? {
        return try await self.createStored(type: type, to: user, by: byUserId, statusId: statusId,
                                           mainStatusId: mainStatusId, reblogStatusId: nil, on: context)
    }

    private func createStored(type: NotificationType,
                              to user: User,
                              by byUserId: Int64,
                              statusId: Int64?,
                              mainStatusId: Int64?,
                              reblogStatusId: Int64?,
                              on context: ExecutionContext) async throws -> Notification? {
        // Reblog notifications must be tied to the exact authorized wrapper.
        guard type != .reblog || reblogStatusId != nil else {
            return nil
        }

        // We have to add new notifications only for local users (remote users cannot sign in here).
        guard user.isLocal else {
            return nil
        }
        
        // All notifications about direct messages, including favourites, respect the recipient's conversation mute.
        if let statusId, let status = try await Status.find(statusId, on: context.db),
           let conversationId = status.$directConversation.id {
            guard let inbox = try await UserDirectConversation.query(on: context.db)
                .filter(\.$user.$id == user.requireID())
                .filter(\.$conversation.$id == conversationId)
                .first(), inbox.isMuted == false else {
                return nil
            }
        }

        // We can add notifications only when user not muted notifications.
        let userMute = try await UserMute.query(on: context.db)
            .filter(\.$user.$id == user.requireID())
            .filter(\.$mutedUser.$id == byUserId)
            .group(.or) { group in
                group
                    .filter(\.$muteEnd == nil)
                    .filter(\.$muteEnd > Date())
            }.first()
        
        if userMute?.muteNotifications == true {
            return nil
        }
        
        // We can add user interaction notifications only when user has not blocked the actor.
        if type.respectsUserBlocks {
            let userBlockedUsersService = context.services.userBlockedUsersService
            let isUserBlocked = try await userBlockedUsersService.exists(userId: user.requireID(), blockedUserId: byUserId, on: context.db)
            if isUserBlocked {
                return nil
            }
        }

        // Best-effort deduplication: skip creating the same notification within the last minute.
        // This reduces bursts caused by repeated ActivityPub deliveries or pagination reprocessing
        // of the same status. For admin notifications, this also intentionally limits alert spam.
        let duplicateQuery = try Notification.query(on: context.db)
            .filter(\.$notificationType == type)
            .filter(\.$user.$id == user.requireID())
            .filter(\.$byUser.$id == byUserId)
            .filter(\.$status.$id == statusId)
            .filter(\.$mainStatus.$id == mainStatusId)
            .filter(\.$createdAt >= Date.minuteAgo)

        if type == .reblog {
            duplicateQuery.filter(.sql(embed: Self.visibilityFilter(userId: try user.requireID())))
        }

        guard try await duplicateQuery.count() == 0 else {
            return nil
        }
        
        // Save notification to database.
        let id = context.services.snowflakeService.generate()
        let notification = try Notification(id: id,
                                            notificationType: type,
                                            to: user.requireID(),
                                            by: byUserId,
                                            statusId: statusId,
                                            mainStatusId: mainStatusId,
                                            reblogStatusId: reblogStatusId)

        try await notification.save(on: context.db)
        return notification
    }
    
    func delete(type: NotificationType, to userId: Int64, by byUserId: Int64, statusId: Int64, on database: Database) async throws {
        guard let notification = try await Notification.query(on: database)
            .filter(\.$notificationType == type)
            .filter(\.$user.$id == userId)
            .filter(\.$byUser.$id == byUserId)
            .filter(\.$status.$id == statusId)
            .first() else {
            return
        }
        
        try await self.delete(notification: notification, userId: userId, on: database)
    }

    func deleteReblog(reblog: Status, original: Status, on database: Database) async throws {
        let reblogId = try reblog.requireID()
        let notifications = try await Notification.query(on: database)
            .filter(\.$notificationType == .reblog)
            .filter(\.$user.$id == original.$user.id)
            .filter(\.$byUser.$id == reblog.$user.id)
            .filter(\.$status.$id == original.requireID())
            .group(.or) { group in
                group.filter(\.$reblogStatus.$id == reblogId)
                group.filter(\.$reblogStatus.$id == nil)
            }
            .all()

        for notification in notifications {
            try await self.delete(notification: notification, userId: original.$user.id, on: database)
        }
    }

    private func delete(notification: Notification, userId: Int64, on database: Database) async throws {
        // Id the notification exists in the NotificationMarkers table for the user, we need to change the marker for that user.
        if let notificationMarker = try await NotificationMarker.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$notification.$id == notification.requireID())
            .first() {

            // We have to download previous notification from user's notifications.
            if let previousNotification = try await Notification.query(on: database)
                .filter(\.$user.$id == userId)
                .filter(\.$id < notification.requireID())
                .filter(.sql(embed: Self.visibilityFilter(userId: userId)))
                .sort(\.$id, .descending)
                .first(), let previousNotificationId = previousNotification.id {
                
                // Set previous notification in the marker.
                notificationMarker.$notification.id = previousNotificationId
                try await notificationMarker.save(on: database)
            } else {
                // There is not previous notifications, we have to delete marker.
                try await notificationMarker.delete(on: database)
            }
        }
            
        try await notification.delete(on: database)
    }
    
    func list(for userId: Int64, linkableParams: LinkableParams, on database: Database) async throws -> [Notification] {

        var query = Notification.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(.sql(embed: Self.visibilityFilter(userId: userId)))
            .join(User.self, on: \User.$id == \Notification.$byUser.$id)
            .filter(User.self, \.$deletedAt == nil)
            .with(\.$byUser) { byUser in
                byUser
                    .with(\.$flexiFields)
                    .with(\.$roles)
            }
            .with(\.$status) { status in
                status.with(\.$attachments) { attachment in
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
            }
            .with(\.$mainStatus) { status in
                status.with(\.$attachments) { attachment in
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
            }
        
        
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
        
        let notifications = try await query
            .limit(linkableParams.limit)
            .all()

        return notifications.sorted(by: { $0.id ?? 0 > $1.id ?? 0 })
    }
    
    private func createWebPushes(for notification: Notification, toUser user: User, byUserId: Int64, on database: Database) async throws -> [WebPush] {
        let pushSubscriptions = try await PushSubscription.query(on: database)
            .filter(\.$user.$id == user.requireID())
            .all()
        
        let conversationId: String?

        if let statusId = notification.$status.id {
            conversationId = try await Status.find(statusId, on: database)?.$directConversation.id.map(String.init)
        } else {
            conversationId = nil
        }

        var webPushes: [WebPush] = []
        for pushSubscription in pushSubscriptions {
            guard pushSubscription.isEnabled(type: notification.notificationType) else {
                continue
            }
            
            try webPushes.append(WebPush(fromUserId: byUserId,
                                         toUserId: user.requireID(),
                                         pushSubscriptionId: pushSubscription.requireID(),
                                         notificationType: notification.notificationType,
                                         conversationId: conversationId,
                                         notificationId: notification.id))
        }
        
        return webPushes
    }
    
    func count(for userId: Int64, on database: Database) async throws -> (count: Int, marker: NotificationMarker?) {
        guard let marker = try await NotificationMarker.query(on: database)
            .filter(\.$user.$id == userId)
            .with(\.$notification)
            .first() else {
            return (count: 0, marker: nil)
        }

        let count = try await Notification.query(on: database)
            .filter(\.$user.$id == userId)
            .filter(\.$id > marker.$notification.id)
            .filter(.sql(embed: Self.visibilityFilter(userId: userId)))
            .count()
        
        return (count: count, marker: marker)
    }

    /// Applies current reblog audience permissions before notification pagination, counting or delivery.
    /// Notifications with an exact boost identifier must match both the original and the boosting actor.
    /// Legacy notifications identify a reblog by author and original only. The timestamp and uniqueness checks
    /// prevent an old notification from acquiring visibility through an unrelated or later boost.
    static func visibilityFilter(userId: Int64) -> SQLQueryString {
        let visibility = StatusesService.visibilityFilter(userId: userId, table: "reblog")
        let notification = Notification.schema

        return """
            (\(ident: notification).\(ident: "notificationType") <> \(bind: NotificationType.reblog.rawValue)
             OR EXISTS (
                 SELECT 1 FROM \(ident: Status.schema) AS reblog
                 WHERE reblog.\(ident: "id") = \(ident: notification).\(ident: "reblogStatusId")
                   AND reblog.\(ident: "reblogId") = \(ident: notification).\(ident: "statusId")
                   AND reblog.\(ident: "userId") = \(ident: notification).\(ident: "byUserId")
                   AND \(visibility)
             )
             OR (\(ident: notification).\(ident: "reblogStatusId") IS NULL AND EXISTS (
                 SELECT 1 FROM \(ident: Status.schema) AS reblog
                 WHERE reblog.\(ident: "reblogId") = \(ident: notification).\(ident: "statusId")
                   AND reblog.\(ident: "userId") = \(ident: notification).\(ident: "byUserId")
                   AND reblog.\(ident: "createdAt") <= \(ident: notification).\(ident: "createdAt")
                   AND \(visibility)
                   AND NOT EXISTS (
                       SELECT 1 FROM \(ident: Status.schema) AS other
                       WHERE other.\(ident: "reblogId") = reblog.\(ident: "reblogId")
                         AND other.\(ident: "userId") = reblog.\(ident: "userId")
                         AND other.\(ident: "id") <> reblog.\(ident: "id")
                   )
             )))
            """
    }

}
