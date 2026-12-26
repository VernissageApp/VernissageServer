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

@Suite("ActivityPubIncomingService (Announce)", .serialized)
struct ActivityPubIncomingServiceAnnounceTests {

    var application: Application!

    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }

    @Test
    func `Announce through boost should reference original status`() async throws {
        // Arrange.
        let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let owner = try await application.createUser(userName: "bo" + suffix)
        let booster = try await application.createUser(userName: "bb" + suffix)
        let original = try await application.createStatus(user: owner, note: "Original photo")
        let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
        let attachment = try await application.createAttachment(user: owner)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        attachment.$status.id = original.id
        try await attachment.save(on: application.db)
        let remote = try await application.createUser(userName: "br" + suffix, isLocal: false)
        remote.activityPubProfile = "https://remote.example/actors/" + remote.userName
        remote.activityPubProfileNormalized = remote.activityPubProfile.uppercased()
        try await remote.save(on: application.db)
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let request = self.createAnnounceRequest(activityId: remote.activityPubProfile + "/activities/" + UUID().uuidString,
                                                 actorActivityPubId: remote.activityPubProfile,
                                                 object: ObjectDto(id: boost.activityPubId))

        // Act.
        try await activityPubIncomingService.announce(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let saved = try #require(try await Status.query(on: application.db)
            .filter(\.$user.$id == remote.requireID()).filter(\.$reblog.$id != nil).first())
        #expect(saved.$reblog.id == original.id)
        #expect(try await application.getStatus(id: original.requireID())?.reblogsCount == 2)
        #expect(try await application.getStatus(id: boost.requireID())?.reblogsCount == 0)
    }

    @Test
    func `Announce from suppressed user should not create reblog`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))

        let statusOwner = try await application.createUser(userName: "announceownersuppressedactor")
        let announcer = try await application.createUser(userName: "announcersuppressed", isLocal: false, isSuppressed: true)

        let attachment = try await application.createAttachment(user: statusOwner)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let status = try await application.createStatus(user: statusOwner,
                                                        note: "Status announced by suppressed actor",
                                                        attachmentIds: [attachment.stringId()!])

        let request = self.createAnnounceRequest(activityId: "https://remote.example/activities/announce-suppressed-actor-1",
                                                 actorActivityPubId: announcer.activityPubProfile,
                                                 object: ObjectDto(id: status.activityPubId))

        // Act.
        try await activityPubIncomingService.announce(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let reblog = try await Status.query(on: application.db)
            .filter(\.$user.$id == announcer.requireID())
            .filter(\.$reblog.$id == status.requireID())
            .first()

        #expect(reblog == nil, "Reblog from suppressed user should not be created.")

        let refreshedStatus = try await Status.query(on: application.db)
            .filter(\.$id == status.requireID())
            .first()

        #expect(refreshedStatus?.reblogsCount == 0, "Reblogs counter should not be incremented.")
    }

    @Test
    func `Announce of status owned by suppressed user should not download status`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))

        let statusOwner = try await application.createUser(userName: "suppressedannounceowner", isLocal: false, isSuppressed: true)
        let announcer = try await application.createUser(userName: "announcerofsuppressedstatus", isLocal: false)
        let localFollower = try await application.createUser(userName: "followerofannouncer")
        _ = try await application.createFollow(sourceId: localFollower.requireID(), targetId: announcer.requireID(), approved: true)

        let noteId = "https://remote.example/statuses/announce-suppressed-owner-1"
        let noteDto = NoteDto(id: noteId,
                              summary: nil,
                              inReplyTo: nil,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: noteId,
                              attributedTo: statusOwner.activityPubProfile,
                              to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                              cc: .single(ActorDto(id: "\(statusOwner.activityPubProfile)/followers")),
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Status owned by suppressed user",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/png",
                                                   url: "https://remote.example/images/suppressed-owner.png",
                                                   name: "Suppressed image",
                                                   blurhash: nil,
                                                   width: 1024,
                                                   height: 768,
                                                   hdrImageUrl: nil,
                                                   exif: nil,
                                                   exifData: nil,
                                                   location: nil)
                              ],
                              tag: nil)

        let request = self.createAnnounceRequest(activityId: "https://remote.example/activities/announce-suppressed-owner-1",
                                                 actorActivityPubId: announcer.activityPubProfile,
                                                 object: ObjectDto(id: noteDto.id, type: .note, object: noteDto))

        // Act.
        try await activityPubIncomingService.announce(activityPubRequest: request, on: queueContext.executionContext)

        // Assert.
        let status = try await Status.query(on: application.db)
            .filter(\.$activityPubId == noteId)
            .first()

        #expect(status == nil, "Status owned by suppressed user should not be downloaded.")
    }

    @Test
    func `Duplicate announce delivered to inboxes should create single reblog`() async throws {
        // Arrange.
        let activityPubIncomingService = ActivityPubIncomingService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))

        let statusOwner = try await application.createUser(userName: "announceownerlocal")
        let announcer = try await application.createUser(userName: "announcerremote", isLocal: false)

        let attachment = try await application.createAttachment(user: statusOwner)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let status = try await application.createStatus(user: statusOwner,
                                                        note: "Status to be announced once",
                                                        attachmentIds: [attachment.stringId()!])

        let activityId = "https://remote.example/activities/announce-duplicate-1"
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .announce,
                                   id: activityId,
                                   actor: .single(ActorDto(id: announcer.activityPubProfile)),
                                   to: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                                   cc: nil,
                                   object: .single(ObjectDto(id: status.activityPubId)),
                                   summary: nil,
                                   signature: nil,
                                   published: Date().toISO8601String())

        let sharedInboxRequest = ActivityPubRequestDto(activity: activity,
                                                       headers: [:],
                                                       bodyHash: nil,
                                                       bodyValue: "{}",
                                                       httpMethod: .post,
                                                       httpPath: .sharedInbox,
                                                       receivedAt: Date.now)

        let userInboxRequest = ActivityPubRequestDto(activity: activity,
                                                     headers: [:],
                                                     bodyHash: nil,
                                                     bodyValue: "{}",
                                                     httpMethod: .post,
                                                     httpPath: .userInbox(statusOwner.userName),
                                                     receivedAt: Date.now)

        // Act.
        try await activityPubIncomingService.announce(activityPubRequest: sharedInboxRequest, on: queueContext.executionContext)
        try await activityPubIncomingService.announce(activityPubRequest: userInboxRequest, on: queueContext.executionContext)

        // Assert.
        let reblogs = try await Status.query(on: application.db)
            .filter(\.$user.$id == announcer.requireID())
            .filter(\.$reblog.$id == status.requireID())
            .all()

        #expect(reblogs.count == 1, "Only one reblog should be created for duplicated announce delivery.")

        let refreshedStatus = try await Status.query(on: application.db)
            .filter(\.$id == status.requireID())
            .first()

        #expect(refreshedStatus?.reblogsCount == 1, "Reblogs counter should be incremented only once.")
    }

    @Test
    func `Announce of another actor’s followers-only status should not create reblog`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "announcevisibilityowner")
        let announcer = try await application.createUser(userName: "announcevisibilityactor", isLocal: false)
        let attachment = try await application.createAttachment(user: owner)
        defer {
            application.clearFiles(attachments: [attachment])
        }
        let status = try await application.createStatus(user: owner, note: "Restricted photo",
                                                        attachmentIds: [attachment.stringId()!], visibility: .followers)
        _ = try await application.createFollow(sourceId: announcer.requireID(), targetId: owner.requireID(), approved: true)
        let context = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let request = self.createAnnounceRequest(activityId: announcer.activityPubProfile + "/activities/visibility",
                                                 actorActivityPubId: announcer.activityPubProfile,
                                                 object: ObjectDto(id: status.activityPubId))

        // Act.
        try await ActivityPubIncomingService().announce(activityPubRequest: request, on: context.executionContext)

        // Assert.
        #expect(try await application.getStatus(reblogId: status.requireID()) == nil)
        let original = try #require(try await application.getStatus(id: status.requireID()))
        #expect(original.reblogsCount == 0)
    }

    @Test
    func `Followers-only announce of public status retains its restricted audience`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "announcepublicvisibilityowner")
        let announcer = try await application.createUser(userName: "announcepublicvisibilityactor", isLocal: false)
        announcer.userFollowers = "https://remote.example/collections/approved.json"
        try await announcer.save(on: application.db)
        let attachment = try await application.createAttachment(user: owner)
        defer { application.clearFiles(attachments: [attachment]) }
        let status = try await application.createStatus(user: owner, note: "Public photo", attachmentIds: [attachment.stringId()!])
        let context = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let request = self.createAnnounceRequest(activityId: announcer.activityPubProfile + "/activities/private-boost",
                                                 actorActivityPubId: announcer.activityPubProfile,
                                                 object: ObjectDto(id: status.activityPubId),
                                                 to: .multiple([ActorDto(id: try #require(announcer.userFollowers))]))

        // Act.
        try await ActivityPubIncomingService().announce(activityPubRequest: request, on: context.executionContext)

        // Assert.
        let saved = try #require(try await application.getStatus(reblogId: status.requireID()))
        #expect(saved.visibility == .followers)
    }

    private func createAnnounceRequest(activityId: String,
                                       actorActivityPubId: String,
                                       object: ObjectDto,
                                       to: ComplexType<ActorDto> = .single(
                                           ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")
                                       )) -> ActivityPubRequestDto {
        let activity = ActivityDto(context: .single(ContextDto(value: "https://www.w3.org/ns/activitystreams")),
                                   type: .announce,
                                   id: activityId,
                                   actor: .single(ActorDto(id: actorActivityPubId)),
                                   to: to,
                                   cc: nil,
                                   object: .single(object),
                                   summary: nil,
                                   signature: nil,
                                   published: Date().toISO8601String())

        return ActivityPubRequestDto(activity: activity,
                                     headers: [:],
                                     bodyHash: nil,
                                     bodyValue: "{}",
                                     httpMethod: .post,
                                     httpPath: .sharedInbox,
                                     receivedAt: Date.now)
    }
}
