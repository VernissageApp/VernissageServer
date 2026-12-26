//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ActivityPubKit
import Vapor
import Testing
import Fluent

extension ControllersTests {
    
    @Suite("Notifications (POST /notifications/marker/:id)", .serialized, .tags(.notifications))
    struct NotificationsMarkerActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Notifications list should be returned for authorized user`() async throws {
            // Arrange.
            let user1 = try await application.createUser(userName: "caringebino")
            let user2 = try await application.createUser(userName: "adamgebino")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Notifications Marker", amount: 5)
            defer {
                application.clearFiles(attachments: attachments)
            }
            try await application.favouriteStatus(user: user2, status: statuses[0])
            try await application.favouriteStatus(user: user2, status: statuses[1])
            try await application.favouriteStatus(user: user2, status: statuses[2])
            try await application.favouriteStatus(user: user2, status: statuses[3])
            try await application.favouriteStatus(user: user2, status: statuses[4])
            
            let notification = try await application.getNotification(type: .favourite, to: user1.requireID(), by: user2.requireID(), statusId: statuses[2].requireID())
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "caringebino", password: "p@ssword"),
                to: "/notifications/marker/\(notification?.stringId() ?? "")",
                method: .POST
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            
            let notificationMarker = try await application.getNotificationMarker(user: user1)
            #expect(notificationMarker != nil, "Notification marker should be created.")
            #expect(notificationMarker?.notification.id == notification?.id, "Correct notification marker should be saved.")
        }
        
        @Test
        func `Notifications marker should not be updated for unauthorized user`() async throws {
            
            // Act.
            let response = try await application.sendRequest(
                to: "/notifications/marker/63363",
                method: .POST
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }

        @Test
        func `Reading a notification does not mark the direct message as read`() async throws {
            // Arrange.
            let fixture = try await application.createDirectMessageFixture()
            let notification = try #require(try await application.getNotification(
                type: .directMessage,
                to: fixture.recipient.requireID(),
                by: fixture.author.requireID(),
                statusId: requireDirectMessageId(fixture.message.id)))

            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: fixture.recipient.userName, password: "p@ssword"),
                to: "/notifications/marker/\(notification.requireID())",
                method: .POST)

            let details = try await application.getResponse(
                as: .user(userName: fixture.recipient.userName, password: "p@ssword"),
                to: "/direct-messages/\(fixture.message.conversationId)",
                method: .GET,
                decodeTo: DirectConversationDto.self)

            let recipient = try #require(try await StatusRecipient.query(on: application.db)
                .filter(\.$status.$id == requireDirectMessageId(fixture.message.id))
                .filter(\.$user.$id == fixture.recipient.requireID())
                .first())

            // Assert.
            #expect(response.status == .ok)
            #expect(details.hasUnreadMessages)
            #expect(recipient.readAt == nil)
        }

        @Test
        func `A hidden reblog notification cannot become the notification marker`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: owner, note: "Public original")
            let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let hidden = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .reblog,
                to: try owner.requireID(), by: try booster.requireID(), statusId: try original.requireID(), reblogStatusId: try reblog.requireID())
            try await hidden.create(on: application.db)

            // Act.
            let response = try await application.sendRequest(as: .user(userName: owner.userName, password: "p@ssword"),
                to: "/notifications/marker/\(hidden.requireID())", method: .POST)

            // Assert.
            #expect(response.status == .notFound)
            #expect(try await application.getNotificationMarker(user: owner) == nil)
        }

    }
}
