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
import Queues

extension ControllersTests {
    
    @Suite("Statuses (POST /statuses/:id/unlist)", .serialized, .tags(.statuses))
    struct StatusesUnlistActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Status should be unlisted for authorized user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "brostofiq")
            let user2 = try await application.createUser(userName: "ingatofiq")
            let user3 = try await application.createUser(userName: "romatofiq")
            try await application.attach(user: user3, role: Role.moderator)
            
            let attachment = try await application.createAttachment(user: user1)
            let status = try await application.createLegacyMentionedStatus(user: user1, note: "Note 1", attachmentIds: [attachment.stringId()!])
            _ = try await application.createUserStatus(type: .mention, user: user2, status: status)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "romatofiq", password: "p@ssword"),
                to: "/statuses/\(status.requireID())/unlist",
                method: .POST
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.ok, "Response http status code should be ok (200).")
            let userStatuses = try await application.getAllUserStatuses(for: status.requireID())
            #expect(userStatuses.count == 0, "Statuses should be deleted from user's timelines.")
        }
        
        @Test
        func `An older unlist job reconstructs the followers-only Delete audience from deliveries`() async throws {
            // Arrange.
            let author = try await application.createUser(userName: "restrictedunlistowner", generateKeys: true)
            let moderator = try await application.createUser(userName: "restrictedunlistmoderator")
            try await application.attach(user: moderator, role: Role.moderator)
            let status = try await application.createStatus(user: author, note: "Restricted", visibility: .followers)
            let inbox = "https://previouslydelivered.example/inbox"
            let event = StatusActivityPubEvent(id: await ApplicationManager.shared.generateId(), statusId: try status.requireID(),
                                               userId: try author.requireID(), type: .create, eventContext: nil)
            try await event.create(on: application.db)
            let item = StatusActivityPubEventItem(id: await ApplicationManager.shared.generateId(),
                                                  statusActivityPubEventId: try event.requireID(),
                                                  url: inbox)
            item.isSuccess = true
            try await item.create(on: application.db)
            let payload = StatusDeleteJobDto(userId: try author.requireID(), statusId: try status.requireID(),
                                             activityPubStatusId: status.activityPubId, isDirectMessage: false, directMessage: nil)
            let context = application.getQueueContext(queueName: .statusDeleter)
            let session = DirectMessageDeliveryURLProtocol.session()
            defer { session.invalidateAndCancel() }
            let previous = application.services.activityPubOutgoingStatusService
            application.services.activityPubOutgoingStatusService = ActivityPubOutgoingStatusService(urlSession: session)
            defer { application.services.activityPubOutgoingStatusService = previous }

            // Act.
            let response = try await application.sendRequest(as: .user(userName: moderator.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())/unlist", method: .POST)
            try await StatusDeleterJob().dequeue(context, payload)

            // Assert.
            #expect(response.status == .ok)
            let requests = DirectMessageDeliveryURLProtocol.requests
            #expect(requests.count == 1)
            let request = try #require(requests.first)
            #expect(request.url?.absoluteString == inbox)
            let activity = try JSONDecoder().decode(ActivityDto.self, from: #require(request.httpBody))
            #expect(activity.type == .delete)
            #expect(activity.to?.actorIds() == [author.activityPubProfile + "/followers"])
        }

        @Test
        func `Forbidden should be returned for regular user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "carinetofiq")
            _ = try await application.createUser(userName: "adametofiq")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unlist", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            // Act.
            let response = try await application.sendRequest(
                as: .user(userName: "adametofiq", password: "p@ssword"),
                to: "/statuses/\(statuses.first!.requireID())/unlist",
                method: .POST
            )
            
            // Assert.
            #expect(response.status == HTTPResponseStatus.forbidden, "Response http status code should be forbidden (403).")
        }
        
        @Test
        func `Not found should be returned if status not exists`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "maxetofiq")
            try await application.attach(user: user1, role: Role.moderator)
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                as: .user(userName: "maxetofiq", password: "p@ssword"),
                to: "/statuses/123456789/unlist",
                method: .POST
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.notFound, "Response http status code should be not found (404).")
        }
        
        @Test
        func `Unauthorized should be returned for not authorized user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "moiqueetofiq")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Unlist Unauthorized", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/statuses/\(statuses.first!.requireID())/unlist",
                method: .POST
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }
    }
}
