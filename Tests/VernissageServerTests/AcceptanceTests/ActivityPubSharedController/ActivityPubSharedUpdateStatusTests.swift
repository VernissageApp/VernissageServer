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
import Foundation
import Synchronization

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension ControllersTests {
    @Suite("ActivityPubShared (POST /shared/inbox [UpdateStatus])", .serialized, .tags(.shared))
    struct ActivityPubSharedUpdateStatusTests {
        let application: Application

        init() async throws {
            application = try await ApplicationManager.shared.application()
        }

        @Test(arguments: [false, true])
        func `Private Update preserves audience read state and inbox order while refreshing the preview`(personalInbox: Bool) async throws {
            // Arrange.
            let remote = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let outsider = try await application.createDirectMessageUser()
            let note = privateActivityPubNote(sender: remote, recipients: [local])
            _ = try await application.receivePrivateActivityPubNote(note, sender: remote)
            let original = try #require(try await application.services.statusesService.get(activityPubId: note.id, on: application.db))
            let statusId = try original.requireID()
            let conversationId = try #require(original.$directConversation.id)
            try await application.services.directMessagesService.markRead(conversationId: conversationId,
                statusIds: [String(statusId)], userId: local.requireID(), on: executionContext)
            let inboxBefore = try #require(try await UserDirectConversation.query(on: application.db)
                .filter(\.$conversation.$id == conversationId)
                .first())
            let recipientBefore = try #require(try await StatusRecipient.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .first())
            let notificationCount = try await VernissageServer.Notification.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .count()
            let update = edited(note, content: "<p>Edited &amp; private</p>", recipients: [outsider.activityPubProfile,
                "https://www.w3.org/ns/activitystreams#Public"], parent: "https://remote.example/another-thread")

            // Act.
            let response = try await application.receivePrivateActivityPubNote(update, sender: remote,
                inbox: personalInbox ? "/actors/\(local.userName)/inbox" : "/shared/inbox", activityType: .update)
            let status = try #require(try await Status.find(statusId, on: application.db))
            let inboxAfter = try #require(try await UserDirectConversation.find(inboxBefore.id, on: application.db))
            let recipientAfter = try #require(try await StatusRecipient.find(recipientBefore.id, on: application.db))

            // Assert.
            #expect(response.status == .ok)
            #expect(status.note == update.content)
            #expect(status.sensitive)
            #expect(status.contentWarning == "Edited warning")
            #expect(status.updatedByUserAt != nil)
            #expect(status.visibility == .mentioned)
            #expect(status.$directConversation.id == conversationId)
            #expect(status.$replyToStatus.id == original.$replyToStatus.id)
            #expect(status.replyToActivityPubId == original.replyToActivityPubId)
            #expect(inboxAfter.summary == "Edited & private")
            #expect(inboxAfter.lastActivityAt == inboxBefore.lastActivityAt)
            #expect(inboxAfter.lastReadAt == inboxBefore.lastReadAt)
            #expect(recipientAfter.readAt == recipientBefore.readAt)
            #expect(try await application.services.directMessagesService.unreadCount(userId: local.requireID(),
                on: executionContext) == 0)
            #expect(try await StatusRecipient.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .count() == 1)
            #expect(try await UserDirectConversation.query(on: application.db)
                .filter(\.$conversation.$id == conversationId)
                .filter(\.$user.$id == outsider.requireID())
                .count() == 0)
            #expect(try await VernissageServer.Notification.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .count() == notificationCount)
            #expect(try await StatusActivityPubEvent.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .count() == 0)
            #expect(try await UserStatus.query(on: application.db)
                .filter(\.$status.$id == statusId)
                .count() == 0)
            #expect(try await application.getStatusHistory(statusId: statusId)?.note == note.content)
        }

        @Test
        func `Editing an earlier message preserves the newer preview and ignores repeated or older versions`() async throws {
            // Arrange.
            let remote = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let root = privateActivityPubNote(sender: remote, recipients: [local])
            _ = try await application.receivePrivateActivityPubNote(root, sender: remote)
            let reply = privateActivityPubNote(sender: remote, recipients: [local], parent: root.id, content: "Latest message")
            _ = try await application.receivePrivateActivityPubNote(reply, sender: remote)
            let original = try #require(try await Status.query(on: application.db)
                .filter(\.$activityPubId == root.id)
                .first())
            let conversationId = try #require(original.$directConversation.id)
            let update = edited(root, content: "Edited root")
            let stale = edited(root, content: "Stale root", updated: "2026-10-10T10:00:00Z")

            // Act.
            _ = try await application.receivePrivateActivityPubNote(update, sender: remote, activityType: .update)
            _ = try await application.receivePrivateActivityPubNote(update, sender: remote, activityType: .update)
            _ = try await application.receivePrivateActivityPubNote(stale, sender: remote, activityType: .update)
            let status = try #require(try await Status.find(original.id, on: application.db))
            let inbox = try #require(try await UserDirectConversation.query(on: application.db)
                .filter(\.$conversation.$id == conversationId)
                .first())

            // Assert.
            #expect(status.note == "Edited root")
            #expect(inbox.summary == "Latest message")
            #expect(try await StatusHistory.query(on: application.db)
                .filter(\.$orginalStatus.$id == original.requireID())
                .count() == 1)
        }

        @Test(arguments: ["actor", "attribution", "signature"])
        func `Private Update rejects forged ownership or signature`(forgery: String) async throws {
            // Arrange.
            let remote = try await application.createRemoteDirectMessageUser()
            let stranger = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let note = privateActivityPubNote(sender: remote, recipients: [local])
            _ = try await application.receivePrivateActivityPubNote(note, sender: remote)
            let update = edited(note, content: "Forged edit", attributedTo: forgery == "attribution" ? stranger.activityPubProfile : nil)

            // Act.
            _ = try await application.receivePrivateActivityPubNote(update, sender: forgery == "actor" ? stranger : remote,
                invalidSignature: forgery == "signature", activityType: .update)
            let status = try #require(try await Status.query(on: application.db)
                .filter(\.$activityPubId == note.id)
                .first())

            // Assert.
            #expect(status.note == note.content)
            #expect(status.updatedByUserAt == nil)
            #expect(try await StatusHistory.query(on: application.db)
                .filter(\.$orginalStatus.$id == status.requireID())
                .count() == 0)
        }

        @Test
        func `Private Update cannot resurrect a deleted message`() async throws {
            // Arrange.
            let remote = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let note = privateActivityPubNote(sender: remote, recipients: [local])
            _ = try await application.receivePrivateActivityPubNote(note, sender: remote)
            let status = try #require(try await Status.query(on: application.db)
                .filter(\.$activityPubId == note.id)
                .first())
            try await application.services.statusesService.delete(id: status.requireID(), on: executionContext)

            // Act.
            _ = try await application.receivePrivateActivityPubNote(edited(note, content: "Resurrected"), sender: remote, activityType: .update)

            // Assert.
            #expect(try await Status.find(status.id, on: application.db) == nil)
            #expect(try await DeletedDirectMessage.query(on: application.db)
                .filter(\.$activityPubId == note.id)
                .count() == 1)
        }

        @Test
        func `Private Update adds and removes photos while retaining previous media in history`() async throws {
            // Arrange.
            let remote = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let originalService = application.services.temporaryFileService
            application.services.temporaryFileService = FixtureTemporaryFileService(base: originalService)

            defer { application.services.temporaryFileService = originalService }
            let note = privateActivityPubNote(sender: remote, recipients: [local])
            _ = try await application.receivePrivateActivityPubNote(note, sender: remote)
            let image = MediaAttachmentDto(mediaType: "image/png", url: FixtureTemporaryFileService.imageUrl,
                name: "Edited photo", blurhash: nil, width: 1706, height: 882, hdrImageUrl: nil, exif: nil, exifData: nil, location: nil)

            // Act.
            _ = try await application.receivePrivateActivityPubNote(edited(note, content: "", attachments: [image]),
                sender: remote, activityType: .update)
            let attachment = try await application.getAttachment(userId: remote.requireID())

            defer { application.clearFiles(attachments: [attachment]) }
            let statusId = try #require(attachment.$status.id)
            let imageInbox = try #require(try await UserDirectConversation.query(on: application.db)
                .filter(\.$lastStatus.$id == statusId)
                .first())
            _ = try await application.receivePrivateActivityPubNote(edited(note, content: "Text again", updated: "2026-10-11T12:00:00Z"),
                sender: remote, activityType: .update)
            let status = try #require(try await application.services.statusesService.get(id: statusId, on: application.db))
            let histories = try await application.services.statusesService.get(history: statusId, on: application.db)

            // Assert.
            #expect(imageInbox.summary == "Image")
            #expect(status.attachments.isEmpty)
            #expect(status.note == "Text again")
            #expect(histories.count == 2)
            #expect(histories.contains { $0.attachments.first?.description == "Edited photo" })
            #expect(try await Attachment.find(attachment.id, on: application.db)?.$status.id == nil)
        }

        private var executionContext: ExecutionContext {
            Request(application: application, on: application.eventLoopGroup.next()).executionContext
        }

        private func edited(_ note: NoteDto, content: String, updated: String = "2026-10-11T11:00:00Z",
                            recipients: [String]? = nil, parent: String? = nil, attributedTo: String? = nil,
                            attachments: [MediaAttachmentDto] = []) -> NoteDto {
            NoteDto(id: note.id, summary: "Edited warning", inReplyTo: parent ?? note.inReplyTo,
                published: note.published, updated: updated, url: note.url, attributedTo: attributedTo ?? note.attributedTo,
                to: recipients.map { .multiple($0.map { ActorDto(id: $0) }) } ?? note.to, cc: note.cc,
                sensitive: true, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                content: content, attachment: attachments, tag: nil)
        }

        @Test
        func `Update addressed to a different followers collection does not replace existing followers-only content`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let anotherActor = try await application.createUser(userName: "remoteeditcollectionowner", isLocal: false)
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: try #require(anotherActor.userFollowers))), cc: .multiple([]),
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Different audience",
                               attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Original restricted text")
            #expect(saved.visibility == .followers)
        }

        @Test
        func `Followers-only Update preserves explicitly addressed remote recipients`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let recipient = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: try #require(owner.followersCollection))),
                               cc: .single(ActorDto(id: recipient.activityPubProfile)),
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: "Edited text", attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited text")
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext))
        }

        @Test
        func `Followers-only Update revokes removed remote recipients`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let recipient = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let grant = StatusRecipient(id: application.services.snowflakeService.generate(), statusId: try status.requireID(),
                                        userId: try recipient.requireID(), recipientType: .cc)
            try await grant.create(on: application.db)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: try #require(owner.followersCollection))), cc: .multiple([]),
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: "Edited text", attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited text")
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext) == false)
        }

        @Test
        func `Followers-only Update stores an unknown actor without requesting its profile`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let host = "recipient-\(UUID().uuidString.lowercased().prefix(12)).example"
            let actorId = "https://\(host)/actors/recipient"
            let fixture = ActorProfileURLProtocol.Fixture(url: try #require(URL(string: actorId)), body: Data("{}".utf8))
            ActorProfileURLProtocol.fixtures.withLock { $0[host] = fixture }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ActorProfileURLProtocol.self]
            let session = URLSession(configuration: configuration)
            let originalDownloadService = application.services.activityPubDownloadUserService
            application.services.activityPubDownloadUserService = ActivityPubDownloadUserService(urlSession: session)
            defer {
                application.services.activityPubDownloadUserService = originalDownloadService
                session.invalidateAndCancel()
                ActorProfileURLProtocol.fixtures.withLock { $0[host] = nil }
            }
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: try #require(owner.followersCollection))), cc: .single(ActorDto(id: actorId)),
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: "Edited text", attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            #expect(fixture.requestURL.withLock { $0 } == nil)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited text")
            let actorIds = try await StatusActorRecipient.query(on: application.db)
                .filter(\.$status.$id == status.requireID())
                .all(\.$activityPubProfile)
            #expect(actorIds == [actorId])
            let recipient = try await application.createRemoteDirectMessageUser(activityPubProfile: actorId)
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext))
        }

        @Test
        func `Followers-only Update revokes a previously unresolved actor identifier`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let actorId = "https://recipient-\(UUID().uuidString.lowercased()).example/actors/recipient"
            let grant = StatusActorRecipient(id: application.services.snowflakeService.generate(),
                                             statusId: try status.requireID(),
                                             activityPubProfile: actorId)
            try await grant.create(on: application.db)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: try #require(owner.followersCollection))), cc: .multiple([]),
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: "Edited text", attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await StatusActorRecipient.find(grant.requireID(), on: application.db) == nil)
            let recipient = try await application.createRemoteDirectMessageUser(activityPubProfile: actorId)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext) == false)
        }

        @Test
        func `Followers-only Update without addressing preserves an unresolved actor identifier`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original restricted text", visibility: .followers, isLocal: false)
            let actorId = "https://recipient-\(UUID().uuidString.lowercased()).example/actors/recipient"
            let grant = StatusActorRecipient(id: application.services.snowflakeService.generate(),
                                             statusId: try status.requireID(),
                                             activityPubProfile: actorId)
            try await grant.create(on: application.db)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile, to: nil, cc: nil,
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil,
                               conversation: nil, content: "Edited text", attachment: nil, tag: nil)
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                id: note.id + "/activity", actor: .single(ActorDto(id: owner.activityPubProfile)), to: nil, cc: nil,
                object: .single(ObjectDto(id: note.id, type: .note, object: note)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await StatusActorRecipient.find(grant.requireID(), on: application.db) != nil)
            let recipient = try await application.createRemoteDirectMessageUser(activityPubProfile: actorId)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited text")
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext))
        }

        @Test
        func `An older Update cannot restore a revoked explicit actor grant`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers, isLocal: false)
            let actorId = "https://recipient-\(UUID().uuidString.lowercased()).example/actors/recipient"
            let grant = StatusActorRecipient(id: application.services.snowflakeService.generate(),
                                             statusId: try status.requireID(),
                                             activityPubProfile: actorId)
            try await grant.create(on: application.db)
            let followers = try #require(owner.followersCollection)
            let older = self.updateActivity(status: status, owner: owner, content: "Old version", updated: "2026-10-10T10:00:00.000Z",
                to: [followers], cc: [actorId])
            let newer = self.updateActivity(status: status, owner: owner, content: "New version", updated: "2026-10-11T10:00:00.000Z",
                to: [followers], cc: [])
            _ = try await application.receiveSignedPrivateActivity(newer, sender: owner)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(older, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let recipient = try await application.createRemoteDirectMessageUser(activityPubProfile: actorId)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "New version")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == "2026-10-11T10:00:00.000Z")
            #expect(try await application.services.statusesService.can(view: saved, userId: recipient.requireID(), on: executionContext) == false)
            #expect(try await StatusActorRecipient.query(on: application.db).filter(\.$status.$id == status.requireID()).count() == 0)
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 1)
        }

        @Test
        func `Repeated Update with the same explicit version is ignored`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let version = "2026-10-11T10:00:00.000Z"
            let activity = self.updateActivity(status: status, owner: owner, content: "Edited", updated: version,
                to: ["https://www.w3.org/ns/activitystreams#Public"])
            let repeated = self.updateActivity(status: status, owner: owner, content: "Repeated version", updated: version,
                to: ["https://www.w3.org/ns/activitystreams#Public"])
            _ = try await application.receiveSignedPrivateActivity(activity, sender: owner)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(repeated, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited")
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 1)
        }

        @Test
        func `A newer Update without fractional seconds is applied`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let first = self.updateActivity(status: status, owner: owner, content: "First", updated: "2026-10-10T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"])
            _ = try await application.receiveSignedPrivateActivity(first, sender: owner)
            let newer = self.updateActivity(status: status, owner: owner, content: "Newer", updated: "2026-10-11T10:00:00Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"])

            // Act.
            let response = try await application.receiveSignedPrivateActivity(newer, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Newer")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == "2026-10-11T10:00:00.000Z")
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 2)
        }

        @Test
        func `Undated Update preserves the last explicit edit version`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let version = "2026-10-10T10:00:00.000Z"
            let dated = self.updateActivity(status: status, owner: owner, content: "Dated", updated: version)
            _ = try await application.receiveSignedPrivateActivity(dated, sender: owner)
            let undated = self.updateActivity(status: status, owner: owner, content: "Undated", updated: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(undated, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Undated")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == version)
        }

        @Test
        func `A valid dated Update is accepted after an undated Update`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let dated = self.updateActivity(status: status, owner: owner, content: "Dated", updated: "2026-10-10T10:00:00.000Z")
            let undated = self.updateActivity(status: status, owner: owner, content: "Undated", updated: nil)
            _ = try await application.receiveSignedPrivateActivity(dated, sender: owner)
            _ = try await application.receiveSignedPrivateActivity(undated, sender: owner)
            let newer = self.updateActivity(status: status, owner: owner, content: "Newer dated", updated: "2026-10-11T10:00:00.000Z")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(newer, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Newer dated")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == "2026-10-11T10:00:00.000Z")
        }

        @Test
        func `An Update older than the version received in Create is ignored`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let local = try await application.createDirectMessageUser()
            let parent = try await application.createStatus(user: local, note: "Public parent")
            let noteId = owner.activityPubProfile + "/statuses/" + UUID().uuidString
            let note = NoteDto(id: noteId, summary: nil, inReplyTo: parent.activityPubId, published: nil, updated: "2026-10-11T10:00:00.000Z",
                               url: noteId, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")), cc: nil,
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                               content: "Already edited", attachment: nil, tag: nil)
            _ = try await application.receivePrivateActivityPubNote(note, sender: owner)
            let status = try #require(try await Status.query(on: application.db).filter(\.$activityPubId == noteId).first())
            let older = self.updateActivity(status: status, owner: owner, content: "Older", updated: "2026-10-10T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"])

            // Act.
            let response = try await application.receiveSignedPrivateActivity(older, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Already edited")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == "2026-10-11T10:00:00.000Z")
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 0)
        }

        @Test
        func `A known stale Update does not download its media`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let newer = self.updateActivity(status: status, owner: owner, content: "Newer", updated: "2026-10-11T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"])
            _ = try await application.receiveSignedPrivateActivity(newer, sender: owner)
            let media = MediaAttachmentDto(mediaType: "image/png", url: FixtureTemporaryFileService.imageUrl, name: nil,
                blurhash: nil, width: 1706, height: 882, hdrImageUrl: nil, exif: nil, exifData: nil, location: nil)
            let older = self.updateActivity(status: status, owner: owner, content: "Older", updated: "2026-10-10T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"], attachments: [media])
            let downloadAttempted = Mutex(false)
            let originalFileService = application.services.temporaryFileService
            application.services.temporaryFileService = FixtureTemporaryFileService(base: originalFileService, beforeImageDownload: {
                downloadAttempted.withLock { $0 = true }
                throw Abort(.badRequest)
            })
            defer { application.services.temporaryFileService = originalFileService }

            // Act.
            let response = try await application.receiveSignedPrivateActivity(older, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            #expect(downloadAttempted.withLock { $0 } == false)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Newer")
        }

        @Test
        func `An older Update downloading media cannot overwrite a concurrently committed newer version`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original", isLocal: false)
            let newer = self.updateActivity(status: status, owner: owner, content: "Newer", updated: "2026-10-11T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"])
            let media = MediaAttachmentDto(mediaType: "image/png", url: FixtureTemporaryFileService.imageUrl, name: nil,
                blurhash: nil, width: 1706, height: 882, hdrImageUrl: nil, exif: nil, exifData: nil, location: nil)
            let older = self.updateActivity(status: status, owner: owner, content: "Older", updated: "2026-10-10T10:00:00.000Z",
                to: ["https://www.w3.org/ns/activitystreams#Public"], attachments: [media])
            let originalFileService = application.services.temporaryFileService
            let application = self.application
            application.services.temporaryFileService = FixtureTemporaryFileService(base: originalFileService, beforeImageDownload: {
                // The newer activity is committed while the first worker is waiting for its media.
                let response = try await application.receiveSignedPrivateActivity(newer, sender: owner)
                #expect(response.status == .ok)
            })
            defer { application.services.temporaryFileService = originalFileService }

            // Act.
            let response = try await application.receiveSignedPrivateActivity(older, sender: owner)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.services.statusesService.get(id: status.requireID(), on: application.db))
            #expect(saved.note == "Newer")
            #expect(saved.activityPubUpdatedAt?.toISO8601String() == "2026-10-11T10:00:00.000Z")
            #expect(saved.attachments.isEmpty)
            #expect(try await StatusHistory.query(on: application.db).filter(\.$orginalStatus.$id == status.requireID()).count() == 1)
            let detachedAttachment = try await application.getAttachment(userId: owner.requireID())
            defer { application.clearFiles(attachments: [detachedAttachment]) }
            #expect(detachedAttachment.$status.id == nil)
        }

        @Test(arguments: ["Public", "as:Public"])
        func `Update recognizes compact public addresses`(address: String) async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let status = try await application.createStatus(user: owner, note: "Original public text", isLocal: false)
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: .single(ActorDto(id: address)), cc: .multiple([]), sensitive: false,
                               atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Edited public text", attachment: nil, tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: owner, activityType: .update)

            // Assert.
            #expect(response.status == .ok)
            let saved = try #require(try await application.getStatus(id: status.requireID()))
            #expect(saved.note == "Edited public text")
            #expect(saved.visibility == .public)
        }
        private func updateActivity(status: Status, owner: User, content: String, updated: String?, to: [String]? = nil,
                                    cc: [String]? = nil, attachments: [MediaAttachmentDto]? = nil) -> ActivityDto {
            let note = NoteDto(id: status.activityPubId, summary: nil, inReplyTo: nil,
                published: status.publishedAt?.toISO8601String(), updated: updated,
                               url: status.activityPubUrl, attributedTo: owner.activityPubProfile,
                               to: to.map { .multiple($0.map { ActorDto(id: $0) }) }, cc: cc.map { .multiple($0.map { ActorDto(id: $0) }) },
                               sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                               content: content, attachment: attachments, tag: nil)
            return ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .update,
                id: note.id + "/updates/" + UUID().uuidString, actor: .single(ActorDto(id: owner.activityPubProfile)), to: note.to, cc: note.cc,
                object: .single(ObjectDto(id: note.id, type: .note, object: note)), summary: nil, signature: nil)
        }
    }
}
