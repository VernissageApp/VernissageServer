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

@Suite("ActivityPubIncomingService (Update)", .serialized)
struct ActivityPubIncomingServiceUpdateTests {
    var application: Application!

    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }

    @Test
    func `Restricted update does not replace a previously public status with private content`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federationupdateowner", isLocal: false)
        let status = try await application.createStatus(user: owner, note: "Public text", isLocal: false)
        let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                           url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                           to: .multiple([ActorDto(id: owner.activityPubProfile + "/followers")]), cc: .multiple([]),
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Restricted update",
                           attachment: nil, tag: nil)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                                   id: status.activityPubId + "/update", actor: .single(ActorDto(id: owner.activityPubProfile)),
                                   to: note.to, cc: note.cc, object: .single(ObjectDto(id: note.id, type: .note, object: note)),
                                   summary: nil, signature: nil, published: nil)
        let request = ActivityPubRequestDto(activity: activity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubIncomingService().update(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let saved = try #require(try await application.getStatus(id: status.requireID()))
        #expect(saved.note == "Public text")
        #expect(saved.visibility == .public)
    }

    @Test
    func `Followers-only remote update revokes access for a removed recipient`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "remoteeditmentionowner", isLocal: false)
        owner.userFollowers = "https://remote.example/collections/approved.json"
        try await owner.save(on: application.db)
        let reader = try await application.createUser(userName: "remoteeditmentionreader")
        let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers, isLocal: false)
        let recipient = StatusRecipient(id: await ApplicationManager.shared.generateId(), statusId: try status.requireID(),
                                        userId: try reader.requireID(), recipientType: .cc)
        try await recipient.create(on: application.db)
        let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                           url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                           to: .single(ActorDto(id: try #require(owner.userFollowers))), cc: .multiple([]),
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                           content: "Edited restricted", attachment: nil, tag: nil)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                                   id: status.activityPubId + "/update", actor: .single(ActorDto(id: owner.activityPubProfile)),
                                   to: note.to, cc: note.cc, object: .single(ObjectDto(id: note.id, type: .note, object: note)),
                                   summary: nil, signature: nil, published: nil)
        let request = ActivityPubRequestDto(activity: activity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubIncomingService().update(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let service = application.services.statusesService
        #expect(try await service.can(view: status, userId: reader.requireID(), on: context.executionContext) == false)
    }

    @Test
    func `Remote update without addressing preserves the existing explicit recipient`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "remoteeditkeepowner", isLocal: false)
        let reader = try await application.createUser(userName: "remoteeditkeepreader")
        let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers, isLocal: false)
        let recipient = StatusRecipient(id: await ApplicationManager.shared.generateId(), statusId: try status.requireID(),
                                        userId: try reader.requireID(), recipientType: .cc)
        try await recipient.create(on: application.db)
        let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                           url: status.activityPubUrl, attributedTo: owner.activityPubProfile, to: nil, cc: nil, sensitive: false,
                           atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Edited restricted", attachment: nil, tag: nil)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                                   id: status.activityPubId + "/update", actor: .single(ActorDto(id: owner.activityPubProfile)),
                                   to: nil, cc: nil, object: .single(ObjectDto(id: note.id, type: .note, object: note)),
                                   summary: nil, signature: nil, published: nil)
        let request = ActivityPubRequestDto(activity: activity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubIncomingService().update(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let service = application.services.statusesService
        #expect(try await service.can(view: status, userId: reader.requireID(), on: context.executionContext))
    }
}
