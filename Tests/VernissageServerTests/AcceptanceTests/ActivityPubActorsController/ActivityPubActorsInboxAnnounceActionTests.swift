//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ActivityPubKit
import Fluent
import Testing
import Vapor

extension ControllersTests {
    @Suite("ActivityPubActors (POST /actors/:name/inbox [Announce])", .serialized, .tags(.shared))
    struct ActivityPubActorsInboxAnnounceActionTests {
        let application: Application

        init() async throws {
            application = try await ApplicationManager.shared.application()
        }

        @Test
        func `A personal inbox does not make an unaddressed Announce public`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let recipient = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: original, address: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity,
                sender: announcer, inbox: "/actors/\(recipient.userName)/inbox")

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: original.requireID()) == nil)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 0)
        }

        @Test
        func `A personal inbox accepts an explicitly public Announce`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let recipient = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: original, address: "https://www.w3.org/ns/activitystreams#Public")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity,
                sender: announcer, inbox: "/actors/\(recipient.userName)/inbox")

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .public)
        }

        @Test
        func `An explicitly addressed owner can see a followers-only Announce in a personal inbox`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .single(ActorDto(id: try #require(announcer.followersCollection))),
                cc: .single(ActorDto(id: owner.activityPubProfile)),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer, inbox: "/actors/\(owner.userName)/inbox")

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            let notification = try #require(try await application.getNotification(type: .reblog, to: owner.requireID(),
                by: announcer.requireID(), statusId: original.requireID()))
            #expect(notification.$reblogStatus.id == reblog.id)
        }

        private func announceActivity(actor: User, status: Status, address: String?) -> ActivityDto {
            return ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                               id: actor.activityPubProfile + "/activities/" + UUID().uuidString,
                               actor: .single(ActorDto(id: actor.activityPubProfile)), to: address.map { .single(ActorDto(id: $0)) },
                               object: .single(ObjectDto(id: status.activityPubId)), summary: nil, signature: nil)
        }
    }
}
