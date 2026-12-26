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
    @Suite("ActivityPubActors (POST /actors/:name/inbox [Update])", .serialized, .tags(.shared))
    struct ActivityPubActorsInboxUpdateStatusActionTests {
        let application: Application

        init() async throws {
            application = try await ApplicationManager.shared.application()
        }

        @Test
        func `A personal inbox ignores an older Update that would restore a revoked recipient`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let recipient = try await application.createDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers, isLocal: false)
            let grant = StatusRecipient(id: application.services.snowflakeService.generate(), statusId: try status.requireID(),
                                        userId: try recipient.requireID(), recipientType: .cc)
            try await grant.create(on: application.db)
            let followers = try #require(owner.followersCollection)
            let inbox = "/actors/\(recipient.userName)/inbox"
            let newer = self.updateActivity(status: status, owner: owner, content: "Newer", updated: "2026-10-11T10:00:00.000Z",
                followers: followers, recipients: [])
            let older = self.updateActivity(status: status, owner: owner, content: "Older", updated: "2026-10-10T10:00:00.000Z",
                followers: followers, recipients: [recipient.activityPubProfile])
            _ = try await application.receiveSignedPrivateActivity(newer, sender: owner, inbox: inbox)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(older, sender: owner, inbox: inbox)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Newer")
            let context = Request(application: application, on: application.eventLoopGroup.next()).executionContext
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: context) == false)
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 1)
        }

        private func updateActivity(status: Status, owner: User, content: String, updated: String, followers: String,
                                    recipients: [String]) -> ActivityDto {
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: updated,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile, to: .single(ActorDto(id: followers)),
                               cc: .multiple(recipients.map { ActorDto(id: $0) }), sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: content, attachment: nil, tag: nil)
            return ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                id: note.id + "/updates/" + UUID().uuidString, actor: .single(ActorDto(id: owner.activityPubProfile)), to: note.to, cc: note.cc,
                object: .single(ObjectDto(id: note.id, type: .note, object: note)), summary: nil, signature: nil)
        }
    }
}
