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

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension ControllersTests {
    
    @Suite("Statuses (POST /statuses/:id/unreblog)", .serialized, .tags(.statuses))
    struct StatusesUnreblogActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Unreblog through another users boost should remove own boost of original`() async throws {
            // Arrange.
            let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let owner = try await application.createUser(userName: "bo" + suffix)
            let booster = try await application.createUser(userName: "bb" + suffix)
            let actor = try await application.createUser(userName: "ba" + suffix)
            let original = try await application.createStatus(user: owner, note: "Original photo")
            let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
            let ownBoost = try await application.createStatus(user: actor, note: nil, reblogId: original.requireID())
            try await application.services.statusesService.updateReblogsCount(for: original.requireID(), on: application.db)

            // Act.
            let response = try await application.getResponse(
                as: .user(userName: actor.userName, password: "p@ssword"),
                to: "/statuses/\(boost.requireID())/unreblog",
                method: .POST,
                decodeTo: StatusDto.self
            )

            // Assert.
            #expect(response.id == original.stringId())
            #expect(try await application.getStatus(id: ownBoost.requireID()) == nil)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 1)
            #expect(try await application.getStatus(id: boost.requireID()) != nil)
        }

        @Test
        func `Status should be unreblogged for orginal status`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "carinvox")
            let user2 = try await application.createUser(userName: "adamvox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unreblog", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            _ = try await application.reblogStatus(user: user2, status: statuses.first!)
            
            // Act.
            let createdStatusDto = try await application.getResponse(
                as: .user(userName: "adamvox", password: "p@ssword"),
                to: "/statuses/\(statuses.first!.requireID())/unreblog",
                method: .POST,
                decodeTo: StatusDto.self
            )
            
            // Assert.
            #expect(createdStatusDto.id != nil, "Status wasn't created.")
            #expect(createdStatusDto.reblogged == false, "Status should be marked as not reblogged.")
            #expect(createdStatusDto.reblogsCount == 0, "Reblogged count should be equal 0.")
            
            let notification = try await application.getNotification(type: .reblog, to: user1.requireID(), by: user2.requireID(), statusId: createdStatusDto.id?.toId())
            #expect(notification == nil, "Notification should be deleted.")
        }
        
        @Test
        func `Status should be unreblogged for reblog status`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "martinvox")
            let user2 = try await application.createUser(userName: "timvox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unreblog Reblog", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            _ = try await application.reblogStatus(user: user2, status: statuses.first!)
            let reblog = try await application.getStatus(reblogId: statuses.first!.requireID())
            
            // Act.
            let createdStatusDto = try await application.getResponse(
                as: .user(userName: "timvox", password: "p@ssword"),
                to: "/statuses/\(reblog!.requireID())/unreblog",
                method: .POST,
                decodeTo: StatusDto.self
            )
            
            // Assert.
            #expect(createdStatusDto.id != nil, "Status wasn't created.")
            #expect(createdStatusDto.reblogged == false, "Status should be marked as not reblogged.")
            #expect(createdStatusDto.reblogsCount == 0, "Reblogged count should be equal 0.")
        }
        
        @Test
        func `Status should return not found for not reblogged status`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "romanvox")
            _ = try await application.createUser(userName: "georgevox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unreblog Not Found", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                as: .user(userName: "georgevox", password: "p@ssword"),
                to: "/statuses/\(statuses.first!.requireID())/unreblog",
                method: .POST
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.notFound, "Response http status code should be not found (404).")
        }
        
        @Test
        func `Unauthorized should be returned for not authorized UUser`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "margotvox")
            let user2 = try await application.createUser(userName: "madamvox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unreblog Unauthorized", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            _ = try await application.reblogStatus(user: user2, status: statuses.first!)
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/statuses/\(statuses.first!.requireID())/unreblog",
                method: .POST
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }

        @Test
        func `Followers-only boost of a public status can be removed locally`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "privateunreblogowner")
            let booster = try await application.createUser(userName: "privateunreblogbooster")
            let original = try await application.createStatus(user: owner, note: "Public original")
            let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            try await application.services.statusesService.updateReblogsCount(for: original.requireID(), on: application.db)

            // Act.
            let response = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                                                              to: "/statuses/\(reblog.requireID())/unreblog", method: .POST,
                                                              decodeTo: StatusDto.self)

            // Assert.
            #expect(response.id == original.stringId())
            #expect(response.reblogged == false)
            #expect(response.reblogsCount == 0)
            #expect(try await application.getStatus(id: reblog.requireID()) == nil)
        }

        @Test
        func `Unreblog cannot resolve a foreign followers-only boost outside its audience`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let reader = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: owner, note: "Public original")
            let hidden = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let own = try await application.createStatus(user: reader, note: nil, reblogId: original.requireID())
            try await application.services.statusesService.updateReblogsCount(for: original.requireID(), on: application.db)

            // Act.
            let response = try await application.sendRequest(as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(hidden.requireID())/unreblog", method: .POST)

            // Assert.
            #expect(response.status == .forbidden)
            #expect(try await application.getStatus(id: own.requireID()) != nil)
            #expect(try await application.getStatus(id: hidden.requireID()) != nil)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 2)
        }

        @Test
        func `Unreblog can resolve a foreign followers-only boost for an approved follower`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let reader = try await application.createDirectMessageUser()
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: owner, note: "Public original")
            let visible = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let own = try await application.createStatus(user: reader, note: nil, reblogId: original.requireID())

            // Act.
            let response = try await application.getResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(visible.requireID())/unreblog", method: .POST, decodeTo: StatusDto.self)

            // Assert.
            #expect(response.id == original.stringId())
            #expect(try await application.getStatus(id: own.requireID()) == nil)
            #expect(try await application.getStatus(id: visible.requireID()) != nil)
        }

        @Test
        func `Unreblog removes an old own boost after access to its original was revoked`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let reader = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: owner, note: "Restricted original", visibility: .followers)
            let own = try await application.createStatus(user: reader, note: nil, reblogId: original.requireID())

            // Act.
            let response = try await application.sendRequest(as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(own.requireID())/unreblog", method: .POST)

            // Assert.
            #expect(response.status == .forbidden)
            #expect(try await application.getStatus(id: own.requireID()) == nil)
        }


        @Test
        func `Unreblog moves the original author's notification marker to the previous notification`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: owner, note: "Public original")
            let previous = VernissageServer.Notification(id: await ApplicationManager.shared.generateId(), notificationType: .follow,
                to: try owner.requireID(), by: try booster.requireID())
            try await previous.create(on: application.db)
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST, data: ReblogRequestDto(visibility: .public), decodeTo: StatusDto.self)
            let notification = try #require(try await application.getNotification(type: .reblog,
                                                                                  to: owner.requireID(),
                                                                                  by: booster.requireID(),
                                                                                  statusId: original.requireID()))
            _ = try await application.createNotificationMarker(user: owner, notification: notification)

            // Act.
            let response = try await application.sendRequest(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/unreblog", method: .POST)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await VernissageServer.Notification.find(notification.requireID(), on: application.db) == nil)
            #expect(try await application.getNotificationMarker(user: owner)?.$notification.id == previous.id)
        }

        @Test
        func `Undo of a followers-only boost reaches its former recipient without addressing the public`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createUser(userName: "federatedprivateundo", generateKeys: true)
            let former = try await application.createDirectMessageUser(isLocal: false)
            let newcomer = try await application.createDirectMessageUser(isLocal: false)
            former.sharedInbox = "https://boost-former.example/inbox"
            newcomer.sharedInbox = "https://boost-newcomer.example/inbox"
            try await former.save(on: application.db)
            try await newcomer.save(on: application.db)
            let follow = try await application.createFollow(sourceId: former.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: author, note: "Public original")
            let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            try await StatusRebloggerJob().dequeue(application.getQueueContext(queueName: .statusReblogger), reblog.requireID())
            let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .announce).first())
            let item = try #require(try await StatusActivityPubEventItem.query(on: application.db)
                .filter(\.$statusActivityPubEvent.$id == event.requireID()).first())
            item.isSuccess = true
            try await item.save(on: application.db)
            try await follow.delete(on: application.db)
            _ = try await application.createFollow(sourceId: newcomer.requireID(), targetId: booster.requireID(), approved: true)
            let context = application.getQueueContext(queueName: .statusUnreblogger)
            let loaded = try #require(try await application.services.statusesService.get(id: reblog.requireID(), on: application.db))
            let deletion = try await application.services.activityPubOutgoingStatusService.prepareDeletePayload(status: loaded,
                on: context.executionContext)
            let undo = try #require(deletion.unreblog)
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(reblog.requireID())/unreblog", method: .POST, decodeTo: StatusDto.self)
            try await StatusUnrebloggerJob().dequeue(context, undo)
            let undoEvent = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .unannounce).first())
            let eventContext = try #require(undoEvent.eventContext)
            let payload = try #require(try ActivityPubStatusJobDataDto(from: eventContext))
            try await ActivityPubStatusJob().dequeue(application.getQueueContext(queueName: .apStatus), payload)

            // Assert.
            #expect(try await Status.find(reblog.requireID(), on: application.db) == nil)
            let requests = DirectMessageDeliveryURLProtocol.requests
            #expect(requests.compactMap { $0.url?.absoluteString } == ["https://boost-former.example/inbox"])
            let activity = try JSONDecoder().decode(ActivityDto.self, from: #require(requests.first?.httpBody))
            #expect(activity.type == .undo)
            #expect(activity.to?.actorIds() == [booster.activityPubProfile + "/followers"])
            #expect(activity.cc?.actorIds() == [author.activityPubProfile])
            let announce = try #require(activity.object.objects().first?.object as? AnnouceDto)
            #expect(announce.to?.actorIds() == activity.to?.actorIds())
            #expect(announce.cc?.actorIds() == activity.cc?.actorIds())
            #expect(announce.id == reblog.activityPubId + "/activity")
        }

        @Test
        func `Unreblog does not expose a restricted boost when historical delivery is ambiguous`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: author, note: "Public original")
            let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            for inbox in ["https://legacy-one.example/inbox", "https://legacy-two.example/inbox"] {
                let event = StatusActivityPubEvent(id: await ApplicationManager.shared.generateId(), statusId: try original.requireID(),
                                                   userId: try booster.requireID(), type: .announce, eventContext: nil)
                try await event.create(on: application.db)
                let item = StatusActivityPubEventItem(id: await ApplicationManager.shared.generateId(),
                    statusActivityPubEventId: try event.requireID(), url: inbox)
                item.isSuccess = true
                try await item.create(on: application.db)
            }
            let context = application.getQueueContext(queueName: .statusUnreblogger)
            let loaded = try #require(try await application.services.statusesService.get(id: reblog.requireID(), on: application.db))
            let deletion = try await application.services.activityPubOutgoingStatusService.prepareDeletePayload(status: loaded,
                on: context.executionContext)
            let undo = try #require(deletion.unreblog)

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(reblog.requireID())/unreblog", method: .POST, decodeTo: StatusDto.self)
            try await StatusUnrebloggerJob().dequeue(context, undo)

            // Assert.
            #expect(try await Status.find(reblog.requireID(), on: application.db) == nil)
            #expect(undo.recipientInboxes == [])
            #expect(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .unannounce).count() == 0)
        }

    }
}
