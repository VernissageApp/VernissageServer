//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Vapor
import Testing
import Queues
import ActivityPubKit
import Fluent

@Suite("ActivityPubIncomingService (Create)", .serialized)
struct ActivityPubIncomingServiceCreateTests {
    let externalImageUrl = "https://joinvernissage.org/images/001.png?v=tmnnh3o0"

    var application: Application!

    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }

    @Test
    func `Comment through boost should not be created when original owner blocks author`() async throws {
        // Arrange.
        let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let owner = try await application.createUser(userName: "bo" + suffix)
        let booster = try await application.createUser(userName: "bb" + suffix)
        let original = try await application.createStatus(user: owner, note: "Original photo")
        let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
        let remote = try await application.createUser(userName: "br" + suffix, isLocal: false)
        remote.activityPubProfile = "https://remote.example/actors/" + remote.userName
        remote.activityPubProfileNormalized = remote.activityPubProfile.uppercased()
        try await remote.save(on: application.db)
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        _ = try await application.createUserBlockedUser(userId: owner.requireID(), blockedUserId: remote.requireID(), reason: "Blocked")
        let noteId = remote.activityPubProfile + "/statuses/" + UUID().uuidString
        let note = NoteDto(id: noteId, summary: nil, inReplyTo: boost.activityPubId,
                           published: Date().toISO8601String(), updated: nil, url: noteId,
                           attributedTo: remote.activityPubProfile,
                           to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")), cc: nil,
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                           content: "Federated reply to a boost", attachment: nil, tag: nil)
        let requestActivity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                          type: .create,
                                          id: remote.activityPubProfile + "/activities/" + UUID().uuidString,
                                          actor: .single(ActorDto(id: remote.activityPubProfile)),
                                          object: .single(ObjectDto(id: noteId, type: .note, object: note)),
                                          summary: nil,
                                          signature: nil)
        let request = ActivityPubRequestDto(activity: requestActivity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let comment = try await Status.query(on: application.db).filter(\.$activityPubId == noteId).first()
        #expect(comment == nil)
        #expect(try await application.getStatus(id: original.requireID())?.repliesCount == 0)
        #expect(try await application.getStatus(id: boost.requireID())?.repliesCount == 0)
    }

    @Test
    func `Comment through boost should belong to original status and notify its owner`() async throws {
        // Arrange.
        let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let owner = try await application.createUser(userName: "bo" + suffix)
        let booster = try await application.createUser(userName: "bb" + suffix)
        let original = try await application.createStatus(user: owner, note: "Original photo")
        let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
        let remote = try await application.createUser(userName: "br" + suffix, isLocal: false)
        remote.activityPubProfile = "https://remote.example/actors/" + remote.userName
        remote.activityPubProfileNormalized = remote.activityPubProfile.uppercased()
        try await remote.save(on: application.db)
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let noteId = remote.activityPubProfile + "/statuses/" + UUID().uuidString
        let note = NoteDto(id: noteId, summary: nil, inReplyTo: boost.activityPubId,
                           published: Date().toISO8601String(), updated: nil, url: noteId,
                           attributedTo: remote.activityPubProfile,
                           to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")), cc: nil,
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                           content: "Federated reply to a boost", attachment: nil, tag: nil)
        let requestActivity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                          type: .create,
                                          id: remote.activityPubProfile + "/activities/" + UUID().uuidString,
                                          actor: .single(ActorDto(id: remote.activityPubProfile)),
                                          object: .single(ObjectDto(id: noteId, type: .note, object: note)),
                                          summary: nil,
                                          signature: nil)
        let request = ActivityPubRequestDto(activity: requestActivity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let comment = try #require(try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId).first())
        #expect(comment.$replyToStatus.id == original.id)
        #expect(comment.$mainReplyToStatus.id == original.id)
        #expect(try await application.getStatus(id: original.requireID())?.repliesCount == 1)
        #expect(try await application.getStatus(id: boost.requireID())?.repliesCount == 0)
        #expect(try await application.getNotification(
            type: .newComment, to: owner.requireID(), by: remote.requireID(), statusId: original.requireID()) != nil)
        #expect(try await application.getNotification(
            type: .newComment, to: booster.requireID(), by: remote.requireID(), statusId: boost.requireID()) == nil)
    }

    @Test
    func `Photo status from suppressed user should not be created`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))

        let sourceUser = try await application.createUser(userName: "remotesuppressedcreate",
                                                          isLocal: false,
                                                          isSuppressed: true)
        let recipientUser = try await application.createUser(userName: "suppressedrecipient")
        _ = try await application.createFollow(sourceId: recipientUser.requireID(), targetId: sourceUser.requireID(), approved: true)

        let noteId = "https://remote.example/statuses/suppressed-create-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: nil,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                              cc: .single(ActorDto(id: "\(sourceUser.activityPubProfile)/followers")),
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Photo status from suppressed user.",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/png",
                                                   url: externalImageUrl,
                                                   name: "Suppressed image",
                                                   blurhash: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
                                                   width: 1706,
                                                   height: 882,
                                                   hdrImageUrl: nil,
                                                   exif: nil,
                                                   exifData: nil,
                                                   location: nil)
                              ],
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(noteId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(recipientUser.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        #expect(status == nil, "Photo status from suppressed user should not be created.")
    }

    @Test
    func `Followers create delivered to user inbox should stay followers-only`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))

        let sourceUser = try await application.createUser(userName: "remotefollowerscreate", isLocal: false)

        let recipientUser = try await application.createUser(userName: "followersrecipient")
        _ = try await application.createUser(userName: "followersnonrecipient")

        _ = try await application.createFollow(sourceId: recipientUser.requireID(), targetId: sourceUser.requireID(), approved: true)

        let attachment = try await application.createAttachment(user: recipientUser)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let parentStatus = try await application.createStatus(user: recipientUser,
                                                              note: "Parent for followers-only comment",
                                                              attachmentIds: [attachment.stringId()!])

        let noteId = "https://remote.example/statuses/followers-only-create-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: parentStatus.activityPubId,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: "\(sourceUser.activityPubProfile)/followers")),
                              cc: nil,
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Followers only create.",
                              attachment: nil,
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(noteId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(recipientUser.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        let createdStatus = try #require(status)
        #expect(createdStatus.visibility == .followers, "Status visibility should be followers.")
        #expect(createdStatus.$replyToStatus.id == parentStatus.id, "Comment should be linked to parent status.")
    }

    @Test
    func `Mentioned create delivered to user inbox should be accepted even if actor is not followed`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))

        let sourceUser = try await application.createUser(userName: "remotementionedcreate", isLocal: false)

        let mentionedRecipient = try await application.createUser(userName: "mentionedrecipient")
        let attachment = try await application.createAttachment(user: mentionedRecipient)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let parentStatus = try await application.createStatus(user: mentionedRecipient,
                                                              note: "Parent for mentioned-only comment",
                                                              attachmentIds: [attachment.stringId()!])

        let noteId = sourceUser.activityPubProfile + "/statuses/mentioned-only-create-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: parentStatus.activityPubId,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: mentionedRecipient.activityPubProfile)),
                              cc: nil,
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Direct mentioned create.",
                              attachment: nil,
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(noteId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(mentionedRecipient.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        let createdStatus = try #require(status)
        #expect(createdStatus.visibility == .mentioned, "Status visibility should be mentioned.")
        #expect(createdStatus.$replyToStatus.id == nil, "A private reply must not attach to the public thread.")
        #expect(createdStatus.$directConversation.id != nil)
    }

    @Test
    func `Mentioned create delivered to user inbox should be rejected when recipient is not in addressing`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))

        let sourceUser = try await application.createUser(userName: "remotementionedwrongrecipient", isLocal: false)
        let inboxRecipient = try await application.createUser(userName: "mentionedwrongrecipient")
        let explicitlyAddressedRecipient = try await application.createUser(userName: "mentionedexplicitrecipient")

        let attachment = try await application.createAttachment(user: inboxRecipient)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let parentStatus = try await application.createStatus(user: inboxRecipient,
                                                              note: "Parent for mentioned mismatch comment",
                                                              attachmentIds: [attachment.stringId()!])

        let noteId = "https://remote.example/statuses/mentioned-wrong-recipient-create-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: parentStatus.activityPubId,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: explicitlyAddressedRecipient.activityPubProfile)),
                              cc: nil,
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Mentioned create delivered to wrong inbox recipient.",
                              attachment: nil,
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(noteId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(inboxRecipient.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        #expect(status == nil, "Status should not be created when user inbox recipient is not addressed.")
    }

    @Test
    func `Public create delivered to user inbox should be added to followers timeline and public timeline`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))
        let timelineService = application.services.timelineService
        let previous = application.services.temporaryFileService
        application.services.temporaryFileService = FixtureTemporaryFileService(base: previous)
        defer { application.services.temporaryFileService = previous }

        let sourceUser = try await application.createUser(userName: "remotepubliccreate", isLocal: false)
        let followerRecipient = try await application.createUser(userName: "publicfollowerrecipient")
        let nonFollowerRecipient = try await application.createUser(userName: "publicnonfollowerrecipient")

        _ = try await application.createFollow(sourceId: followerRecipient.requireID(), targetId: sourceUser.requireID(), approved: true)

        let noteId = "https://remote.example/statuses/public-create-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: nil,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                              cc: .single(ActorDto(id: "\(sourceUser.activityPubProfile)/followers")),
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Public create delivered to user inbox.",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/png",
                                                   url: FixtureTemporaryFileService.imageUrl,
                                                   name: "Public image",
                                                   blurhash: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
                                                   width: 1706,
                                                   height: 882,
                                                   hdrImageUrl: nil,
                                                   exif: nil,
                                                   exifData: nil,
                                                   location: nil)
                              ],
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(noteId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(followerRecipient.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        let createdStatus = try #require(status)
        let createdStatusId = try createdStatus.requireID()
        #expect(createdStatus.visibility == .public, "Status visibility should be public.")

        let followerUserStatus = try await UserStatus.query(on: application.db)
            .filter(\.$status.$id == createdStatusId)
            .filter(\.$user.$id == followerRecipient.requireID())
            .first()

        #expect(followerUserStatus != nil, "Public status should be added to follower timeline.")

        let nonFollowerUserStatus = try await UserStatus.query(on: application.db)
            .filter(\.$status.$id == createdStatusId)
            .filter(\.$user.$id == nonFollowerRecipient.requireID())
            .first()

        #expect(nonFollowerUserStatus == nil, "Public status should not be added to non-follower home timeline.")

        let publicStatuses = try await timelineService.public(linkableParams: LinkableParams(maxId: nil, minId: nil, sinceId: nil, limit: 40),
                                                              onlyLocal: false,
                                                              forUserId: nil,
                                                              on: queueContext.executionContext)
        #expect(publicStatuses.contains(where: { $0.id == createdStatus.id }), "Public status should be visible in public timeline.")

        let attachments = try await Attachment.query(on: application.db)
            .filter(\.$status.$id == createdStatusId)
            .with(\.$originalFile)
            .with(\.$smallFile)
            .all()
        application.clearFiles(attachments: attachments)
    }

    @Test
    func `Unsupported object type with image should not be created as status`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubUserInboxJob"))

        let sourceUser = try await application.createUser(userName: "remoteunsupportedcreate", isLocal: false)
        let recipientUser = try await application.createUser(userName: "unsupportedrecipient")
        _ = try await application.createFollow(sourceId: recipientUser.requireID(), targetId: sourceUser.requireID(), approved: true)

        let objectId = "https://remote.example/videos/unsupported-create-1"
        let noteDto = NoteDto(id: objectId,
                              type: "Video",
                              summary: nil,
                              inReplyTo: nil,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: objectId,
                              attributedTo: sourceUser.activityPubProfile,
                              to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                              cc: nil,
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Unsupported video object.",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/png",
                                                   url: externalImageUrl,
                                                   name: "Video preview",
                                                   blurhash: nil,
                                                   width: 1706,
                                                   height: 882,
                                                   hdrImageUrl: nil,
                                                   exif: nil,
                                                   exifData: nil,
                                                   location: nil)
                              ],
                              tag: nil)

        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .create,
                                   id: "\(objectId)/activity",
                                   actor: .single(ActorDto(id: sourceUser.activityPubProfile)),
                                   to: noteDto.to,
                                   cc: noteDto.cc,
                                   object: .single(ObjectDto(id: noteDto.id, type: .note, object: noteDto)),
                                   summary: nil,
                                   signature: nil,
                                   published: noteDto.published)

        let request = ActivityPubRequestDto(activity: activity,
                                            headers: [:],
                                            bodyHash: nil,
                                            bodyValue: "{}",
                                            httpMethod: .post,
                                            httpPath: .userInbox(recipientUser.userName),
                                            receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.create(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == objectId)
            .first()

        #expect(status == nil, "Unsupported ActivityStreams object should not be created even when it has an image attachment.")
    }

    @Test
    func `Followers-only reply grants access to an explicitly addressed local non-follower`() async throws {
        // Arrange.
        let author = try await application.createUser(userName: "remoteexplicitmention", isLocal: false)
        let recipient = try await application.createUser(userName: "explicitmentionlocal")
        let parentOwner = try await application.createUser(userName: "explicitmentionparent")
        let parent = try await application.createStatus(user: parentOwner, note: "Public parent")
        let noteId = author.activityPubProfile + "/statuses/explicit-mention"
        let note = NoteDto(id: noteId, summary: nil, inReplyTo: parent.activityPubId, published: nil, updated: nil,
                           url: noteId, attributedTo: author.activityPubProfile,
                           to: .single(ActorDto(id: author.activityPubProfile + "/followers")),
                           cc: .single(ActorDto(id: recipient.activityPubProfile)), sensitive: false, atomUri: nil,
                           inReplyToAtomUri: nil, conversation: nil, content: "Restricted reply", attachment: nil, tag: nil)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .create,
                                   id: noteId + "/activity", actor: .single(ActorDto(id: author.activityPubProfile)),
                                   to: note.to, cc: note.cc, object: .single(ObjectDto(id: noteId, type: .note, object: note)),
                                   summary: nil, signature: nil, published: nil)
        let request = ActivityPubRequestDto(activity: activity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubIncomingService().create(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let status = try #require(try await Status.query(on: application.db).filter(\.$activityPubId == noteId).first())
        let service = application.services.statusesService
        #expect(try await service.can(view: status, userId: recipient.requireID(), on: context.executionContext))
    }

    @Test
    func `Envelope cannot grant access beyond the followers-only Note audience`() async throws {
        // Arrange.
        let author = try await application.createUser(userName: "remoteenvelopemention", isLocal: false)
        let outsider = try await application.createUser(userName: "envelopementionlocal")
        let parentOwner = try await application.createUser(userName: "envelopementionparent")
        let parent = try await application.createStatus(user: parentOwner, note: "Public parent")
        let noteId = author.activityPubProfile + "/statuses/envelope-mention"
        let note = NoteDto(id: noteId, summary: nil, inReplyTo: parent.activityPubId, published: nil, updated: nil,
                           url: noteId, attributedTo: author.activityPubProfile,
                           to: .single(ActorDto(id: author.activityPubProfile + "/followers")), cc: .multiple([]),
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil,
                           content: "Restricted reply", attachment: nil, tag: nil)
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")), type: .create,
                                   id: noteId + "/activity", actor: .single(ActorDto(id: author.activityPubProfile)),
                                   to: note.to, cc: .single(ActorDto(id: outsider.activityPubProfile)),
                                   object: .single(ObjectDto(id: noteId, type: .note, object: note)), summary: nil, signature: nil, published: nil)
        let request = ActivityPubRequestDto(activity: activity, headers: [:], bodyHash: nil, bodyValue: "{}",
                                            httpMethod: .post, httpPath: .sharedInbox, receivedAt: Date())
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        try await ActivityPubIncomingService().create(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let status = try #require(try await Status.query(on: application.db).filter(\.$activityPubId == noteId).first())
        let service = application.services.statusesService
        #expect(try await service.can(view: status, userId: outsider.requireID(), on: context.executionContext) == false)
    }
}
