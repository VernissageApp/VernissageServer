//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ActivityPubKit
import Fluent
import Queues
import Testing
import Vapor

@Suite("ActivityPubOutgoingStatusService (Create)", .serialized)
struct ActivityPubOutgoingStatusServiceTests {
    var application: Application!

    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }

    @Test
    func `Restricted delivery queued before unfollow does not send the note`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federationrevokedowner", generateKeys: true)
        let follower = try await application.createDirectMessageUser(isLocal: false)
        let follow = try await application.createFollow(sourceId: follower.requireID(), targetId: owner.requireID(), approved: true)
        let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
        let senderContext = application.getQueueContext(queueName: .statusSender)
        try await StatusCreaterJob().dequeue(senderContext, status.requireID())
        let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == status.requireID())
            .filter(\.$type == .create)
            .first())
        try await follow.delete(on: application.db)
        let session = DirectMessageDeliveryURLProtocol.session()
        defer { session.invalidateAndCancel() }
        let originalService = application.services.activityPubOutgoingStatusService
        application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
        defer { application.services.activityPubOutgoingStatusService = originalService }
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubStatusJob().dequeue(context, ActivityPubStatusJobDataDto(statusActivityPubEventId: event.requireID()))

        // Assert.
        #expect(DirectMessageDeliveryURLProtocol.requests.isEmpty)
        let item = try #require(try await StatusActivityPubEventItem.query(on: application.db)
            .filter(\.$statusActivityPubEvent.$id == event.requireID()).first())
        #expect(item.isSuccess == false)
    }

    @Test
    func `Queued unannounce for a restricted reblog without a delivery snapshot is rejected before delivery`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "queuedundooriginal")
        let booster = try await application.createUser(userName: "queuedundobooster", generateKeys: true)
        let status = try await application.createStatus(user: owner, note: "Public original")
        let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: status.requireID())
        let payload = try ActivityPubUnreblogDto(activityPubStatusId: reblog.activityPubId, activityPubProfile: booster.activityPubProfile,
                                                published: Date(), activityPubReblogProfile: owner.activityPubProfile,
                                                activityPubReblogStatusId: status.activityPubId, statusId: reblog.requireID(),
                                                userId: booster.requireID(), orginalStatusId: status.requireID(), visibility: .followers)
        let event = try await application.createStatusActivityPubEvent(statusId: status.requireID(), userId: booster.requireID(),
                                                                        type: .unannounce, numberOfSuccessItems: 0)
        let context = application.getQueueContext(queueName: .apStatus)
        let jobPayload = try ActivityPubStatusJobDataDto(statusActivityPubEventId: event.requireID(), activityPubUnreblog: payload)

        // Act.
        try await ActivityPubStatusJob().dequeue(context, jobPayload)

        // Assert.
        let saved = try #require(try await StatusActivityPubEvent.find(event.id, on: application.db))
        #expect(saved.result == .failed)
    }
}
