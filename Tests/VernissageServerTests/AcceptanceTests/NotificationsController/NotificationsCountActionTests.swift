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
    
    @Suite("Notifications (GET /notifications/count)", .serialized, .tags(.notifications))
    struct NotificationsCountActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Notifications list should be returned for authorized user`() async throws {
            // Arrange.
            let user1 = try await application.createUser(userName: "carinboren")
            let user2 = try await application.createUser(userName: "adamboren")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Notifications Count", amount: 5)
            defer {
                application.clearFiles(attachments: attachments)
            }
            try await application.favouriteStatus(user: user2, status: statuses[0])
            try await application.favouriteStatus(user: user2, status: statuses[1])
            try await application.favouriteStatus(user: user2, status: statuses[2])
            try await application.favouriteStatus(user: user2, status: statuses[3])
            try await application.favouriteStatus(user: user2, status: statuses[4])
            
            let notification = try await application.getNotification(type: .favourite, to: user1.requireID(), by: user2.requireID(), statusId: statuses[2].requireID())
            _ = try await application.createNotificationMarker(user: user1, notification: notification!)
            
            // Act.
            let notificationsCount = try await application.getResponse(
                as: .user(userName: "carinboren", password: "p@ssword"),
                to: "/notifications/count",
                method: .GET,
                decodeTo: NotificationsCountDto.self
            )
            
            // Assert.
            #expect(notificationsCount.amount == 2, "Counter should return two unreaded notifications.")
        }
        
        @Test
        func `Notifications count should not be returned for unauthorized user`() async throws {
            
            // Act.
            let response = try await application.sendRequest(
                to: "/notifications/count",
                method: .GET
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }

        @Test
        func `Unread notification count excludes hidden legacy reblogs`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: owner, note: "Public original")
            let markerNotification = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .follow,
                to: try owner.requireID(), by: try booster.requireID())
            try await markerNotification.create(on: application.db)
            _ = try await application.createNotificationMarker(user: owner, notification: markerNotification)
            _ = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let hidden = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .reblog,
                to: try owner.requireID(), by: try booster.requireID(), statusId: try original.requireID())
            try await hidden.create(on: application.db)
            let visible = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .favourite,
                to: try owner.requireID(), by: try booster.requireID(), statusId: try original.requireID())
            try await visible.create(on: application.db)

            // Act.
            let result = try await application.getResponse(as: .user(userName: owner.userName, password: "p@ssword"),
                to: "/notifications/count", method: .GET, decodeTo: NotificationsCountDto.self)

            // Assert.
            #expect(result.amount == 1)
        }

    }
}
