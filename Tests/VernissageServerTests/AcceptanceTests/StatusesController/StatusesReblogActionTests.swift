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
    
    @Suite("Statuses (POST /statuses/:id/reblog)", .serialized, .tags(.statuses))
    struct StatusesReblogActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Reblog of boosted status should reference original status`() async throws {
            // Arrange.
            let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let owner = try await application.createUser(userName: "bo" + suffix)
            let booster = try await application.createUser(userName: "bb" + suffix)
            let actor = try await application.createUser(userName: "ba" + suffix)
            let original = try await application.createStatus(user: owner, note: "Original photo")
            let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())

            // Act.
            let response = try await application.getResponse(
                as: .user(userName: actor.userName, password: "p@ssword"),
                to: "/statuses/\(boost.requireID())/reblog",
                method: .POST,
                data: ReblogRequestDto(visibility: .public),
                decodeTo: StatusDto.self
            )

            // Assert.
            let saved = try #require(try await Status.query(on: application.db)
                .filter(\.$user.$id == actor.requireID())
                .filter(\.$reblog.$id != nil).first())
            #expect(saved.$reblog.id == original.id)
            #expect(response.id == original.stringId())
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 2)
            #expect(try await application.getStatus(id: boost.requireID())?.reblogsCount == 0)
        }

        @Test
        func `Status should be reblogged for authorized user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "caringrox")
            let user2 = try await application.createUser(userName: "adamgrox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Reblog", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            // Act.
            let createdStatusDto = try await application.getResponse(
                as: .user(userName: "adamgrox", password: "p@ssword"),
                to: "/statuses/\(statuses.first!.requireID())/reblog",
                method: .POST,
                data: ReblogRequestDto(visibility: .public),
                decodeTo: StatusDto.self
            )
            
            // Assert.
            #expect(createdStatusDto.id != nil, "Status wasn't created.")
            #expect(createdStatusDto.reblogged == true, "Status should be marked as reblogged.")
            #expect(createdStatusDto.reblogsCount == 1, "Reblogged count should be equal 1.")
            
            let notification = try await application.getNotification(type: .reblog, to: user1.requireID(), by: user2.requireID(), statusId: createdStatusDto.id?.toId())
            #expect(notification != nil, "Notification should be added.")
        }
        
        @Test
        func `Forbidden should be returned for status with mentioned visibility`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "brosgrox")
            let user2 = try await application.createUser(userName: "ingagrox")
            
            let attachment = try await application.createAttachment(user: user1)
            let status = try await application.createLegacyMentionedStatus(user: user1, note: "Note 1", attachmentIds: [attachment.stringId()!])
            _ = try await application.createUserStatus(type: .mention, user: user2, status: status)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                as: .user(userName: "ingagrox", password: "p@ssword"),
                to: "/statuses/\(status.requireID())/reblog",
                method: .POST,
                data: ReblogRequestDto(visibility: .public)
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
        }
        
        @Test
        func `Not found should be returned if status not exists`() async throws {
            
            // Arrange.
            _ = try await application.createUser(userName: "maxgrox")
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                as: .user(userName: "maxgrox", password: "p@ssword"),
                to: "/statuses/123456789/reblog",
                method: .POST,
                data: ReblogRequestDto(visibility: .public)
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.notFound, "Response http status code should be not found (404).")
        }
        
        @Test
        func `Unauthorized should be returned for not authorized user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "moiquegrox")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Reblog Unauthorized", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/statuses/\(statuses.first!.requireID())/reblog",
                method: .POST,
                data: ReblogRequestDto(visibility: .public)
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }

        @Test
        func `Approved follower cannot reblog a followers-only status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityreblogowner")
            let reader = try await application.createUser(userName: "visibilityreblogreader")
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: owner.requireID(), approved: true)

            // Act.
            let response = try await application.getErrorResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                                   to: "/statuses/\(status.requireID())/reblog", method: .POST,
                                                                   data: ReblogRequestDto(visibility: .public))

            // Assert.
            #expect(response.status == .forbidden)
            let reblogs = try await Status.query(on: application.db).filter(\.$reblog.$id == status.requireID()).count()
            #expect(reblogs == 0)
        }

        @Test
        func `Author can reblog their own followers-only status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityselfreblog")
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)

            // Act.
            let response = try await application.getResponse(as: .user(userName: owner.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)

            // Assert.
            #expect(response.reblogged)
            #expect(try await application.getStatus(reblogId: status.requireID())?.visibility == .followers)
        }

        @Test
        func `Author cannot make a followers-only status public through a self-boost`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityselfpublic")
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)

            // Act.
            _ = try await application.getResponse(as: .user(userName: owner.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .public), decodeTo: StatusDto.self)

            // Assert.
            #expect(try await application.getStatus(reblogId: status.requireID())?.visibility == .followers)
        }

        @Test
        func `Quiet public status can be reblogged`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityquietowner")
            let reader = try await application.createUser(userName: "visibilityquietreader")
            let status = try await application.createStatus(user: owner, note: "Quiet public", visibility: .quietPublic)

            // Act.
            let response = try await application.getResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                              to: "/statuses/\(status.requireID())/reblog", method: .POST,
                                                              data: ReblogRequestDto(visibility: .public), decodeTo: StatusDto.self)

            // Assert.
            #expect(response.id == status.stringId())
            #expect(response.reblogged)
        }

        @Test
        func `Followers-only boost explicitly notifies the original author even when they do not follow the booster`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let original = try await application.createStatus(user: author, note: "Public status")

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)

            // Assert.
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            let notification = try #require(try await application.getNotification(type: .reblog,
                                                                                  to: author.requireID(),
                                                                                  by: booster.requireID(),
                                                                                  statusId: original.requireID()))
            #expect(notification.$reblogStatus.id == reblog.id)
            #expect(try await StatusRecipient.query(on: application.db).filter(\.$status.$id == reblog.requireID())
                .filter(\.$user.$id == author.requireID()).count() == 1)
        }

        @Test
        func `Followers-only boost notifies an original author who follows the booster`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            _ = try await application.createFollow(sourceId: author.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: author, note: "Public status")

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)

            // Assert.
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            let notification = try #require(try await application.getNotification(type: .reblog,
                                                                                  to: author.requireID(),
                                                                                  by: booster.requireID(),
                                                                                  statusId: original.requireID()))
            #expect(notification.$reblogStatus.id == reblog.id)
        }

        @Test
        func `Followers-only boost federates to approved remote followers and the remote original author`() async throws {
            // Arrange.
            let booster = try await application.createUser(userName: "federatedprivateboost", generateKeys: true)
            let author = try await application.createDirectMessageUser(isLocal: false)
            let follower = try await application.createDirectMessageUser(isLocal: false)
            let pending = try await application.createDirectMessageUser(isLocal: false)
            author.sharedInbox = "https://boost-author.example/inbox"
            follower.sharedInbox = "https://boost-follower.example/inbox"
            pending.sharedInbox = "https://boost-pending.example/inbox"
            try await author.save(on: application.db)
            try await follower.save(on: application.db)
            try await pending.save(on: application.db)
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: booster.requireID(), approved: true)
            _ = try await application.createFollow(sourceId: pending.requireID(), targetId: booster.requireID(), approved: false)
            let original = try await application.createStatus(user: author, note: "Public original")
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            try await StatusRebloggerJob().dequeue(application.getQueueContext(queueName: .statusReblogger), reblog.requireID())
            let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .announce).first())
            let eventContext = try #require(event.eventContext)
            let payload = try #require(try ActivityPubStatusJobDataDto(from: eventContext))
            try await ActivityPubStatusJob().dequeue(application.getQueueContext(queueName: .apStatus), payload)

            // Assert.
            let requests = DirectMessageDeliveryURLProtocol.requests
            let inboxes = Set(requests.compactMap { $0.url?.absoluteString })
            #expect(inboxes == Set(["https://boost-author.example/inbox", "https://boost-follower.example/inbox"]))
            for request in requests {
                let activity = try JSONDecoder().decode(ActivityDto.self, from: #require(request.httpBody))
                #expect(activity.type == .announce)
                #expect(activity.to?.actorIds() == [booster.activityPubProfile + "/followers"])
                #expect(activity.cc?.actorIds() == [author.activityPubProfile])
                #expect(activity.object.objects().first?.id == original.activityPubId)
            }
        }

        @Test
        func `A private self-boost embeds the original note when federated to approved followers`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "federatedselfboost", generateKeys: true)
            let follower = try await application.createDirectMessageUser(isLocal: false)
            follower.sharedInbox = "https://self-boost-follower.example/inbox"
            try await follower.save(on: application.db)
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: owner.requireID(), approved: true)
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Restricted original",
                attachmentIds: [attachment.stringId()!], visibility: .followers)
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            _ = try await application.getResponse(as: .user(userName: owner.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            try await StatusRebloggerJob().dequeue(application.getQueueContext(queueName: .statusReblogger), reblog.requireID())
            let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .announce).first())
            let eventContext = try #require(event.eventContext)
            let payload = try #require(try ActivityPubStatusJobDataDto(from: eventContext))
            try await ActivityPubStatusJob().dequeue(application.getQueueContext(queueName: .apStatus), payload)

            // Assert.
            let requests = DirectMessageDeliveryURLProtocol.requests
            #expect(requests.compactMap { $0.url?.absoluteString } == ["https://self-boost-follower.example/inbox"])
            let activity = try JSONDecoder().decode(ActivityDto.self, from: #require(requests.first?.httpBody))
            #expect(activity.type == .announce)
            #expect(activity.to?.actorIds() == [owner.activityPubProfile + "/followers"])
            let note = try #require(activity.object.objects().first?.object as? NoteDto)
            #expect(note.id == original.activityPubId)
            #expect(note.to?.actorIds() == [owner.activityPubProfile + "/followers"])
        }

        @Test
        func `Quiet-public boost addresses the Public collection only in cc`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createUser(userName: "federatedquietboost", generateKeys: true)
            let follower = try await application.createDirectMessageUser(isLocal: false)
            follower.sharedInbox = "https://quiet-boost-follower.example/inbox"
            try await follower.save(on: application.db)
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: author, note: "Public original")
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .quietPublic), decodeTo: StatusDto.self)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            try await StatusRebloggerJob().dequeue(application.getQueueContext(queueName: .statusReblogger), reblog.requireID())
            let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .announce).first())
            let eventContext = try #require(event.eventContext)
            let payload = try #require(try ActivityPubStatusJobDataDto(from: eventContext))
            try await ActivityPubStatusJob().dequeue(application.getQueueContext(queueName: .apStatus), payload)

            // Assert.
            let requests = DirectMessageDeliveryURLProtocol.requests
            #expect(requests.count == 1)
            let activity = try JSONDecoder().decode(ActivityDto.self, from: #require(requests.first?.httpBody))
            #expect(activity.type == .announce)
            #expect(activity.to?.actorIds() == [booster.activityPubProfile + "/followers"])
            #expect(activity.cc?.actorIds() == [author.activityPubProfile, "https://www.w3.org/ns/activitystreams#Public"])
        }

        @Test
        func `Queued followers-only boost does not reach a follower who has unfollowed`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let booster = try await application.createUser(userName: "revokedprivateboost", generateKeys: true)
            let follower = try await application.createDirectMessageUser(isLocal: false)
            let follow = try await application.createFollow(sourceId: follower.requireID(), targetId: booster.requireID(), approved: true)
            let original = try await application.createStatus(user: author, note: "Public original")
            _ = try await application.getResponse(as: .user(userName: booster.userName, password: "p@ssword"),
                to: "/statuses/\(original.requireID())/reblog", method: .POST,
                data: ReblogRequestDto(visibility: .followers), decodeTo: StatusDto.self)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            try await StatusRebloggerJob().dequeue(application.getQueueContext(queueName: .statusReblogger), reblog.requireID())
            let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$reblogStatusId == reblog.requireID()).filter(\.$type == .announce).first())
            let eventContext = try #require(event.eventContext)
            let payload = try #require(try ActivityPubStatusJobDataDto(from: eventContext))
            try await follow.delete(on: application.db)
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            try await ActivityPubStatusJob().dequeue(application.getQueueContext(queueName: .apStatus), payload)

            // Assert.
            #expect(DirectMessageDeliveryURLProtocol.requests.isEmpty)
            let item = try #require(try await StatusActivityPubEventItem.query(on: application.db)
                .filter(\.$statusActivityPubEvent.$id == event.requireID()).first())
            #expect(item.isSuccess == false)
            #expect(item.startAt == nil)
        }

    }
}
