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
    
    @Suite("Statuses (GET /statuses/:id)", .serialized, .tags(.statuses))
    struct StatusesReadActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Public status should be returned for unauthorized`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "robinhoower")
            let attachment1 = try await application.createAttachment(user: user)
            defer {
                application.clearFiles(attachments: [attachment1])
            }
            
            let status = try await application.createStatus(user: user, note: "Note 1", attachmentIds: [attachment1.stringId()!])
            
            // Act.
            let statusDto = try await application.getResponse(
                to: "/statuses/\(status.requireID())",
                method: .GET,
                decodeTo: StatusDto.self
            )
            
            // Assert.
            #expect(status.note == statusDto.note, "Status note should be returned.")
            #expect(statusDto.user.userName == "robinhoower", "User should be returned.")
        }

        @Test
        func `Quiet public status should be returned for unauthorized`() async throws {
            // Arrange.
            let user = try await application.createUser(userName: "quietreadstatus")
            let attachment = try await application.createAttachment(user: user)
            defer {
                application.clearFiles(attachments: [attachment])
            }

            let status = try await application.createStatus(user: user,
                                                            note: "QUIET READ STATUS",
                                                            attachmentIds: [attachment.stringId()!],
                                                            visibility: .quietPublic)

            // Act.
            let statusDto = try await application.getResponse(
                to: "/statuses/\(status.requireID())",
                method: .GET,
                decodeTo: StatusDto.self
            )

            // Assert.
            #expect(statusDto.note == "QUIET READ STATUS", "Quiet public status should be returned.")
        }

        @Test
        func `Followers and mentioned statuses should not be returned for unauthorized`() async throws {
            
            // Arrange.
            let user = try await application.createUser(userName: "privateunauthorizedread")
            let attachment1 = try await application.createAttachment(user: user)
            let attachment2 = try await application.createAttachment(user: user)
            defer {
                application.clearFiles(attachments: [attachment1, attachment2])
            }

            let followersStatus = try await application.createStatus(user: user,
                                                                     note: "FOLLOWERS READ HIDDEN",
                                                                     attachmentIds: [attachment1.stringId()!],
                                                                     visibility: .public)
            try await application.changeStatusVisibility(statusId: followersStatus.requireID(), visibility: .followers)
            let mentionedStatus = try await application.createStatus(user: user,
                                                                     note: "MENTIONED READ HIDDEN",
                                                                     attachmentIds: [attachment2.stringId()!],
                                                                     visibility: .public)
            try await application.changeStatusVisibility(statusId: mentionedStatus.requireID(), visibility: .mentioned)

            // Act.
            let followersResponse = try await application.getErrorResponse(
                to: "/statuses/\(followersStatus.requireID())",
                method: .GET
            )
            let mentionedResponse = try await application.getErrorResponse(
                to: "/statuses/\(mentionedStatus.requireID())",
                method: .GET
            )

            // Assert.
            #expect(followersResponse.status == HTTPResponseStatus.notFound, "Followers status should not be returned for unauthorized user.")
            #expect(mentionedResponse.status == HTTPResponseStatus.notFound, "Mentioned status should not be returned for unauthorized user.")
        }
        
        @Test
        func `Followers and mentioned statuses should not be returned for authorized user`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "privateauthorizedowner")
            let reader = try await application.createUser(userName: "privateauthorizedreader")

            let attachment1 = try await application.createAttachment(user: owner)
            let attachment2 = try await application.createAttachment(user: owner)
            defer {
                application.clearFiles(attachments: [attachment1, attachment2])
            }

            let followersStatus = try await application.createStatus(user: owner,
                                                                     note: "FOLLOWERS AUTH HIDDEN",
                                                                     attachmentIds: [attachment1.stringId()!],
                                                                     visibility: .public)
            try await application.changeStatusVisibility(statusId: followersStatus.requireID(), visibility: .followers)
            let mentionedStatus = try await application.createStatus(user: owner,
                                                                     note: "MENTIONED AUTH HIDDEN",
                                                                     attachmentIds: [attachment2.stringId()!],
                                                                     visibility: .public)
            try await application.changeStatusVisibility(statusId: mentionedStatus.requireID(), visibility: .mentioned)

            // Act.
            let followersResponse = try await application.getErrorResponse(
                as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(followersStatus.requireID())",
                method: .GET
            )
            let mentionedResponse = try await application.getErrorResponse(
                as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(mentionedStatus.requireID())",
                method: .GET
            )

            // Assert.
            #expect(followersResponse.status == HTTPResponseStatus.forbidden, "Followers status should not be returned for authorized user.")
            #expect(mentionedResponse.status == HTTPResponseStatus.forbidden, "Mentioned status should not be returned for authorized user.")
        }

        @Test
        func `Followers status should be returned for follower`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "followersstatusowner")
            let reader = try await application.createUser(userName: "followersstatusreader")
            let attachment = try await application.createAttachment(user: owner)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            let attachmentId = try #require(attachment.stringId())

            let status = try await application.createStatus(user: owner,
                                                            note: "FOLLOWERS STATUS VISIBLE",
                                                            attachmentIds: [attachmentId],
                                                            visibility: .public)
            try await application.changeStatusVisibility(statusId: status.requireID(), visibility: .followers)
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: owner.requireID(), approved: true)

            // Act.
            let statusDto = try await application.getResponse(
                as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())",
                method: .GET,
                decodeTo: StatusDto.self
            )

            // Assert.
            #expect(statusDto.id == status.stringId(), "Followers status should be returned to an approved follower.")
        }

        @Test
        func `Followers status should be returned for mentioned user`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "followersmentionowner")
            let reader = try await application.createUser(userName: "followersmentionreader")
            let attachment = try await application.createAttachment(user: owner)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            let attachmentId = try #require(attachment.stringId())

            let status = try await application.createStatus(user: owner,
                                                            note: "FOLLOWERS STATUS MENTIONING READER",
                                                            attachmentIds: [attachmentId],
                                                            visibility: .public)
            try await application.changeStatusVisibility(statusId: status.requireID(), visibility: .followers)
            _ = try await application.createUserStatus(type: .mention, user: reader, status: status)

            // Act.
            let statusDto = try await application.getResponse(
                as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())",
                method: .GET,
                decodeTo: StatusDto.self
            )

            // Assert.
            #expect(statusDto.id == status.stringId(), "Followers status should be returned to a mentioned user who does not follow its author.")
        }

        @Test
        func `Mentioned status should be returned for mentioned user`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "mentionedstatusowner")
            let reader = try await application.createUser(userName: "mentionedstatusreader")
            let attachment = try await application.createAttachment(user: owner)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            let attachmentId = try #require(attachment.stringId())

            let status = try await application.createLegacyMentionedStatus(user: owner,
                                                            note: "MENTIONED STATUS VISIBLE",
                                                            attachmentIds: [attachmentId])
            _ = try await application.createUserStatus(type: .mention, user: reader, status: status)

            // Act.
            let statusDto = try await application.getResponse(
                as: .user(userName: reader.userName, password: "p@ssword"),
                to: "/statuses/\(status.requireID())",
                method: .GET,
                decodeTo: StatusDto.self
            )

            // Assert.
            #expect(statusDto.id == status.stringId(), "Mentioned status should be returned to the mentioned user.")
        }

        @Test
        func `Anonymous viewer cannot read an existing public reblog of restricted status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityanonowner")
            let booster = try await application.createUser(userName: "visibilityanonbooster")
            let original = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            let reblog = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())

            // Act.
            let response = try await application.getErrorResponse(to: "/statuses/\(reblog.requireID())", method: .GET)

            // Assert.
            #expect(response.status == .notFound)
        }

        @Test
        func `Unrelated user cannot read an existing public reblog of restricted status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityprivateowner")
            let booster = try await application.createUser(userName: "visibilityprivatebooster")
            let reader = try await application.createUser(userName: "visibilityprivatereader")
            let original = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            let reblog = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())

            // Act.
            let response = try await application.getErrorResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                                   to: "/statuses/\(reblog.requireID())", method: .GET)

            // Assert.
            #expect(response.status == .forbidden)
        }

        @Test
        func `Approved follower can read existing reblog when both audiences permit access`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityoldowner")
            let booster = try await application.createUser(userName: "visibilityoldbooster")
            let reader = try await application.createUser(userName: "visibilityoldreader")
            let original = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            let reblog = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: owner.requireID(), approved: true)

            // Act.
            let response = try await application.getResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                              to: "/statuses/\(reblog.requireID())", method: .GET, decodeTo: StatusDto.self)

            // Assert.
            #expect(response.id == reblog.stringId())
            #expect(response.reblog?.id == original.stringId())
        }

        @Test
        func `Pending follower cannot read followers-only status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilitypendingowner")
            let reader = try await application.createUser(userName: "visibilitypendingreader")
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: owner.requireID(), approved: false)

            // Act.
            let response = try await application.getErrorResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                                   to: "/statuses/\(status.requireID())", method: .GET)

            // Assert.
            #expect(response.status == .forbidden)
        }

        @Test
        func `An unresolved remote actor grant does not authorize a newly created local account`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers, isLocal: false)
            let userName = "actorgrant" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let grant = StatusActorRecipient(id: application.services.snowflakeService.generate(), statusId: try status.requireID(),
                activityPubProfile: "http://localhost:8080/actors/\(userName)")
            try await grant.create(on: application.db)
            let reader = try await application.createUser(userName: userName)

            // Act.
            let response = try await application.getErrorResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                                   to: "/statuses/\(status.requireID())", method: .GET)

            // Assert.
            #expect(response.status == .forbidden)
        }

        @Test
        func `Mentioned non-follower can read a locally created followers-only status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "localmentionowner")
            let reader = try await application.createUser(userName: "localmentionreader")
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Restricted @\(reader.userName)",
                                                            attachmentIds: [try #require(attachment.stringId())], visibility: .followers)

            // Act.
            let response = try await application.getResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                              to: "/statuses/\(status.requireID())", method: .GET,
                                                              decodeTo: StatusDto.self)

            // Assert.
            #expect(response.id == status.stringId())
        }

        @Test
        func `Mentioned recipient retains access to a followers-only status after unfollowing`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "unfollowmentionowner")
            let reader = try await application.createUser(userName: "unfollowmentionreader")
            _ = try await application.createFollow(sourceId: reader.requireID(), targetId: owner.requireID(), approved: true)
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Restricted @\(reader.userName)",
                                                            attachmentIds: [try #require(attachment.stringId())], visibility: .followers)
            _ = try await application.sendRequest(as: .user(userName: reader.userName, password: "p@ssword"),
                                                   to: "/users/\(owner.userName)/unfollow", method: .POST)

            // Act.
            let response = try await application.getResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                              to: "/statuses/\(status.requireID())", method: .GET,
                                                              decodeTo: StatusDto.self)

            // Assert.
            #expect(try await application.getFollow(sourceId: reader.requireID(), targetId: owner.requireID()) == nil)
            #expect(response.id == status.stringId())
        }
    }
}
