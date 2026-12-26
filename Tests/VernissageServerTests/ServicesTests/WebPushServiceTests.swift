//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Fluent
import Queues
import Testing
import Vapor

@Suite("WebPushService (reblog notifications)", .serialized)
struct WebPushServiceTests {
    @Test
    func `Queued reblog push is delivered while the original author follows the booster`() async throws {
        // Arrange.
        let fixture = try await Fixture()

        // Act.
        try await fixture.service.send(webPush: fixture.payload, on: fixture.context)

        // Assert.
        #expect(fixture.recorder.requests.withLock { $0 } == 1)
    }

    @Test
    func `Queued reblog push is suppressed after the original author unfollows the booster`() async throws {
        // Arrange.
        let fixture = try await Fixture()
        try await fixture.follow.delete(on: fixture.context.application.db)

        // Act.
        try await fixture.service.send(webPush: fixture.payload, on: fixture.context)

        // Assert.
        #expect(fixture.recorder.requests.withLock { $0 } == 0)
    }

    @Test
    func `Legacy reblog push without a notification identifier is suppressed`() async throws {
        // Arrange.
        let fixture = try await Fixture()
        var payload = fixture.payload
        payload.notificationId = nil
        let decoded = try JSONDecoder().decode(WebPush.self, from: JSONEncoder().encode(payload))

        // Act.
        try await fixture.service.send(webPush: decoded, on: fixture.context)

        // Assert.
        #expect(fixture.recorder.requests.withLock { $0 } == 0)
    }

    private struct Fixture {
        let follow: Follow
        let payload: WebPush
        let context: QueueContext
        let service: WebPushService
        let recorder: WebPushRecorder

        init() async throws {
            let application = try await ApplicationManager.shared.application()
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let follow = try await application.createFollow(sourceId: owner.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: owner, note: "Public original")
            let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let notification = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .reblog,
                to: try owner.requireID(), by: try booster.requireID(), statusId: try original.requireID(), reblogStatusId: try reblog.requireID())
            try await notification.create(on: application.db)
            let subscription = try await application.createPushSubscription(
                userId: owner.requireID(),
                endpoint: "https://push.example/\(UUID().uuidString)",
                userAgentPublicKey: "key", auth: "auth"
            )
            let recorder = WebPushRecorder()

            self.follow = follow
            self.payload = try WebPush(fromUserId: booster.requireID(), toUserId: owner.requireID(), pushSubscriptionId: subscription.requireID(),
                                       notificationType: .reblog, notificationId: notification.requireID())
            self.context = application.getQueueContext(queueName: .webPush)
            self.service = WebPushService(client: RecordingWebPushClient(eventLoop: application.eventLoopGroup.next(), recorder: recorder))
            self.recorder = recorder
        }
    }
}
