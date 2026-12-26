//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import ActivityPubKit
import Vapor
import Fluent
import Testing
import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension ControllersTests {
    
    @Suite("ActivityPubShared (POST /shared/inbox [Annouce])", .serialized, .tags(.shared))
    struct ActivityPubSharedAnnouceTests {
        let application: Application

        init() async throws {
            application = try await ApplicationManager.shared.application()
        }

        @Test
        func `Announce cannot expose a received private photo to followers`() async throws {
            // Arrange.
            let local = try await application.createDirectMessageUser()
            let follower = try await application.createDirectMessageUser()
            let sender = try await application.createRemoteDirectMessageUser()
            let relay = try await application.createRemoteDirectMessageUser()
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: relay.requireID(), approved: true)
            let original = application.services.temporaryFileService
            application.services.temporaryFileService = FixtureTemporaryFileService(base: original)

            defer { application.services.temporaryFileService = original }
            let id = sender.activityPubProfile + "/statuses/" + UUID().uuidString
            let note = NoteDto(id: id, summary: nil, inReplyTo: nil, published: Date().toISO8601String(), updated: nil,
                url: id, attributedTo: sender.activityPubProfile, to: .single(ActorDto(id: local.activityPubProfile)), cc: nil,
                sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Private photo",
                attachment: [MediaAttachmentDto(mediaType: "image/png", url: FixtureTemporaryFileService.imageUrl, name: nil,
                    blurhash: nil, width: 1706, height: 882, hdrImageUrl: nil, exif: nil, exifData: nil, location: nil)], tag: nil)
            _ = try await application.receivePrivateActivityPubNote(note, sender: sender)
            let status = try #require(try await Status.query(on: application.db)
                .filter(\.$activityPubId == id)
                .first())
            let attachment = try await application.getAttachment(userId: sender.requireID())

            defer { application.clearFiles(attachments: [attachment]) }

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: relay,
                envelopeTo: ["https://www.w3.org/ns/activitystreams#Public"], activityType: .announce)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await Status.query(on: application.db)
                .filter(\.$reblog.$id == status.requireID())
                .count() == 0)
            #expect(try await UserStatus.query(on: application.db)
                .filter(\.$user.$id == follower.requireID())
                .count() == 0)
            #expect(try await Status.find(status.requireID(), on: application.db)?.reblogsCount == 0)
        }

        @Test
        func `Followers-only Announce can import its author's embedded followers-only photo`() async throws {
            // Arrange.
            let follower = try await application.createDirectMessageUser()
            let outsider = try await application.createDirectMessageUser()
            let sender = try await application.createRemoteDirectMessageUser()
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: sender.requireID(), approved: true)
            let previous = application.services.temporaryFileService
            application.services.temporaryFileService = FixtureTemporaryFileService(base: previous)
            defer { application.services.temporaryFileService = previous }
            let id = sender.activityPubProfile + "/statuses/" + UUID().uuidString
            let audience = sender.activityPubProfile + "/followers"
            let note = NoteDto(id: id, summary: nil, inReplyTo: nil, published: Date().toISO8601String(), updated: nil,
                url: id, attributedTo: sender.activityPubProfile, to: .single(ActorDto(id: audience)), cc: nil,
                sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Own private photo",
                attachment: [MediaAttachmentDto(mediaType: "image/png", url: FixtureTemporaryFileService.imageUrl, name: nil,
                    blurhash: nil, width: 1706, height: 882, hdrImageUrl: nil, exif: nil, exifData: nil, location: nil)], tag: nil)

            // Act.
            let response = try await application.receivePrivateActivityPubNote(note, sender: sender,
                envelopeTo: [audience], activityType: .announce)

            // Assert.
            #expect(response.status == .ok)
            let original = try #require(try await Status.query(on: application.db).filter(\.$activityPubId == id).first())
            let attachment = try await application.getAttachment(userId: sender.requireID())
            defer { application.clearFiles(attachments: [attachment]) }
            let boost = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(original.visibility == .followers)
            #expect(boost.visibility == .followers)
            let context = application.getQueueContext(queueName: .apSharedInbox).executionContext
            #expect(try await application.services.statusesService.can(view: boost, userId: follower.requireID(), on: context))
            #expect(try await application.services.statusesService.can(view: boost, userId: outsider.requireID(), on: context) == false)
        }

        @Test
        func `Followers-only Announce cannot redistribute another author's followers-only photo`() async throws {
            // Arrange.
            let author = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let follower = try await application.createDirectMessageUser()
            _ = try await application.createFollow(sourceId: announcer.requireID(), targetId: author.requireID(), approved: true)
            _ = try await application.createFollow(sourceId: follower.requireID(), targetId: announcer.requireID(), approved: true)
            let attachment = try await application.createAttachment(user: author)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: author, note: "Restricted photo",
                attachmentIds: [attachment.stringId()!], visibility: .followers)
            let activity = self.announceActivity(actor: announcer, status: original, address: announcer.followersCollection)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: original.requireID()) == nil)
        }

        @Test
        func `Announce addressed to another actor's followers is not imported as a boost`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "announceothercollectionowner")
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: status, address: owner.activityPubProfile + "/followers")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: status.requireID()) == nil)
        }

        @Test(arguments: ["Public", "as:Public"])
        func `Announce recognizes compact public addresses`(address: String) async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: status, address: address)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let boost = try #require(try await application.getStatus(reblogId: status.requireID()))
            #expect(boost.visibility == .public)
        }

        @Test
        func `Followers-only Announce does not notify an original author outside its audience`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: status, address: try #require(announcer.followersCollection))

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: status.requireID())?.visibility == .followers)
            #expect(try await application.getNotification(type: .reblog,
                                                          to: owner.requireID(),
                                                          by: announcer.requireID(),
                                                          statusId: status.requireID()) == nil)
        }

        @Test
        func `Followers-only Announce notifies an original author who follows the announcer`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            _ = try await application.createFollow(sourceId: owner.requireID(), targetId: announcer.requireID(), approved: true)
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let status = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: status, address: try #require(announcer.followersCollection))

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: status.requireID()))
            let notification = try #require(try await application.getNotification(type: .reblog,
                                                                                  to: owner.requireID(),
                                                                                  by: announcer.requireID(),
                                                                                  statusId: status.requireID()))
            #expect(notification.$reblogStatus.id == reblog.id)
        }

        @Test
        func `Followers-only Announce notifies an explicitly addressed original author`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let outsider = try await application.createDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .single(ActorDto(id: try #require(announcer.followersCollection))),
                cc: .single(ActorDto(id: owner.activityPubProfile)),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            let recipient = try #require(try await StatusRecipient.query(on: application.db)
                .filter(\.$status.$id == reblog.requireID()).first())
            #expect(recipient.$user.id == owner.id)
            let notification = try #require(try await application.getNotification(type: .reblog, to: owner.requireID(),
                by: announcer.requireID(), statusId: original.requireID()))
            #expect(notification.$reblogStatus.id == reblog.id)
            let context = Request(application: application, on: application.eventLoopGroup.next()).executionContext
            #expect(try await application.services.statusesService.can(view: reblog, userId: owner.requireID(), on: context))
            #expect(try await application.services.statusesService.can(view: reblog, userId: outsider.requireID(), on: context) == false)
        }

        @Test
        func `Followers-only Announce grants access to an explicitly addressed remote actor`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let recipient = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)),
                to: .multiple([ActorDto(id: try #require(announcer.followersCollection)), ActorDto(id: recipient.activityPubProfile)]),
                cc: .single(ActorDto(id: recipient.activityPubProfile)),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            let recipients = try await StatusRecipient.query(on: application.db).filter(\.$status.$id == reblog.requireID()).all()
            #expect(recipients.map { $0.$user.id } == [try recipient.requireID()])
            let context = Request(application: application, on: application.eventLoopGroup.next()).executionContext
            #expect(try await application.services.statusesService.can(view: reblog, userId: recipient.requireID(), on: context))
            #expect(try await application.services.statusesService.can(view: reblog, userId: owner.requireID(), on: context) == false)
        }

        @Test
        func `Followers-only Announce does not request an unknown recipient URL on loopback`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let target = "http://127.0.0.1:19099/test-only-" + UUID().uuidString
            let fixture = ActorProfileURLProtocol.Fixture(url: try #require(URL(string: target)), body: Data("{}".utf8))
            ActorProfileURLProtocol.fixtures.withLock { $0["127.0.0.1"] = fixture }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ActorProfileURLProtocol.self]
            let session = URLSession(configuration: configuration)
            let originalDownloadService = application.services.activityPubDownloadUserService
            application.services.activityPubDownloadUserService = ActivityPubDownloadUserService(urlSession: session)
            defer {
                application.services.activityPubDownloadUserService = originalDownloadService
                session.invalidateAndCancel()
                ActorProfileURLProtocol.fixtures.withLock { $0["127.0.0.1"] = nil }
            }
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .single(ActorDto(id: try #require(announcer.followersCollection))),
                cc: .single(ActorDto(id: target)), object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(fixture.requestURL.withLock { $0 } == nil)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            #expect(try await StatusActorRecipient.query(on: application.db)
                .filter(\.$status.$id == reblog.requireID())
                .all(\.$activityPubProfile) == [target])
        }

        @Test
        func `An explicitly addressed remote actor can resolve a reblog after its profile becomes available`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let recipientActorId = "https://recipient-\(UUID().uuidString.lowercased()).example/actors/recipient"
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .single(ActorDto(id: try #require(announcer.followersCollection))),
                cc: .single(ActorDto(id: recipientActorId)), object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)
            _ = try await application.receiveSignedPrivateActivity(activity, sender: announcer)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            let recipient = try await application.createRemoteDirectMessageUser(activityPubProfile: recipientActorId)
            let newAnnounce = self.announceActivity(actor: recipient, status: reblog, address: "https://www.w3.org/ns/activitystreams#Public")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(newAnnounce, sender: recipient)

            // Assert.
            #expect(response.status == .ok)
            let newReblog = try #require(try await Status.query(on: application.db)
                .filter(\.$user.$id == recipient.requireID()).filter(\.$reblog.$id == original.requireID()).first())
            #expect(newReblog.visibility == .public)
        }

        @Test
        func `Followers-only Announce of a remote photo reaches an explicit local recipient without a follow`() async throws {
            // Arrange.
            let owner = try await application.createRemoteDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let recipient = try await application.createDirectMessageUser()
            let attachment = try await application.createAttachment(user: recipient)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public remote photo", isLocal: false)
            original.activityPubId = "https://remote.example/statuses/" + UUID().uuidString
            original.activityPubUrl = original.activityPubId
            try await original.save(on: application.db)
            attachment.$status.id = original.id
            try await attachment.save(on: application.db)
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .single(ActorDto(id: try #require(announcer.followersCollection))),
                cc: .single(ActorDto(id: recipient.activityPubProfile)),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .followers)
            let context = Request(application: application, on: application.eventLoopGroup.next()).executionContext
            #expect(try await application.services.statusesService.can(view: reblog, userId: recipient.requireID(), on: context))
            #expect(try await application.services.statusesService.can(view: reblog, userId: nil, on: context) == false)
        }

        @Test
        func `Announce without addresses does not create a public reblog`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = self.announceActivity(actor: announcer, status: original, address: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)
            let reblogged = try await application.getResponse(to: "/statuses/\(original.requireID())/reblogged", method: .GET,
                                                               decodeTo: LinkableResultDto<UserDto>.self)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: original.requireID()) == nil)
            #expect(reblogged.data.isEmpty)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 0)
            #expect(try await application.getNotification(type: .reblog,
                                                          to: owner.requireID(),
                                                          by: announcer.requireID(),
                                                          statusId: original.requireID()) == nil)
        }

        @Test
        func `Announce with explicitly empty addresses is ignored`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)), to: .multiple([]), cc: .multiple([]),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await application.getStatus(reblogId: original.requireID()) == nil)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 0)
        }

        @Test
        func `Announce cannot resolve an inaccessible foreign followers-only reblog`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let hidden = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            try await application.services.statusesService.updateReblogsCount(for: original.requireID(), on: application.db)
            let activity = self.announceActivity(actor: announcer, status: hidden, address: "https://www.w3.org/ns/activitystreams#Public")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            #expect(try await Status.query(on: application.db)
                .filter(\.$user.$id == announcer.requireID())
                .filter(\.$reblog.$id == original.requireID()).count() == 0)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 1)
            #expect(try await application.getNotification(type: .reblog,
                                                          to: owner.requireID(),
                                                          by: announcer.requireID(),
                                                          statusId: original.requireID()) == nil)
        }

        @Test
        func `Announce can resolve a followers-only reblog for an approved follower`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let booster = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            _ = try await application.createFollow(sourceId: announcer.requireID(), targetId: booster.requireID(), approved: true)
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let accessible = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: original.requireID())
            let activity = self.announceActivity(actor: announcer, status: accessible, address: "https://www.w3.org/ns/activitystreams#Public")

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await Status.query(on: application.db)
                .filter(\.$user.$id == announcer.requireID())
                .filter(\.$reblog.$id == original.requireID()).first())
            #expect(reblog.visibility == .public)
            #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 2)
        }

        @Test
        func `Announce with Public in cc retains quiet-public visibility`() async throws {
            // Arrange.
            let owner = try await application.createDirectMessageUser()
            let announcer = try await application.createRemoteDirectMessageUser()
            let attachment = try await application.createAttachment(user: owner)
            defer { application.clearFiles(attachments: [attachment]) }
            let original = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
            let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                id: announcer.activityPubProfile + "/activities/" + UUID().uuidString,
                actor: .single(ActorDto(id: announcer.activityPubProfile)),
                to: .single(ActorDto(id: try #require(announcer.followersCollection))), cc: .single(ActorDto(id: "as:Public")),
                object: .single(ObjectDto(id: original.activityPubId)), summary: nil, signature: nil)

            // Act.
            let response = try await application.receiveSignedPrivateActivity(activity, sender: announcer)

            // Assert.
            #expect(response.status == .ok)
            let reblog = try #require(try await application.getStatus(reblogId: original.requireID()))
            #expect(reblog.visibility == .quietPublic)
        }

        private func announceActivity(actor: User, status: Status, address: String?) -> ActivityDto {
            return ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .announce,
                               id: actor.activityPubProfile + "/activities/" + UUID().uuidString,
                               actor: .single(ActorDto(id: actor.activityPubProfile)), to: address.map { .single(ActorDto(id: $0)) },
                               object: .single(ObjectDto(id: status.activityPubId)), summary: nil, signature: nil)
        }
    }
}
