//
//  https://mczachurski.dev
//  Copyright © 2025 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
@testable import ActivityPubKit
import Vapor
import Fluent
import Testing
import Queues

@Suite("StatusesService")
struct StatusesServiceTests {

    var application: Application!
    let externalImageUrl = "https://joinvernissage.org/images/001.png?v=tmnnh3o0"
    
    init() async throws {
        self.application = try await ApplicationManager.shared.application()
    }
    
    @Test
    func `Correct category should be returned for list of tags.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let noteTagDtos = [NoteTagDto(type: "hashtag", name: "Street", href: ""), NoteTagDto(type: "hashtag", name: "Street", href: "")]
        
        // Act.
        let category = try await statusesService.getCategory(basedOn: noteTagDtos, and: [], on: queueContext.executionContext)
        
        // Assert.
        #expect(category?.name == "Street", "Street category should be returned.")
    }
    
    @Test
    func `Higher priority category should be returned for list of tags.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await self.application.setCategoryPriority(name: "Animals", priority: 1)
        try await self.application.setCategoryPriority(name: "Nature", priority: 2)
        let noteTagDtos = [NoteTagDto(type: "hashtag", name: "nature", href: ""), NoteTagDto(type: "hashtag", name: "pet", href: "")]
        
        // Act.
        let category = try await statusesService.getCategory(basedOn: noteTagDtos, and: [], on: queueContext.executionContext)
        
        // Assert.
        #expect(category?.name == "Animals", "Animals category should be returned.")
    }
    
    @Test
    func `New status should be added to user's timeline when author is not muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "robinvolop")
        let user2 = try await application.createUser(userName: "annavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user2.requireID(), targetId: user1.requireID(), approved: true)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user1.requireID(), status: statuses.first!, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `New status should be added to user's timeline when author is muted in the past.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "veronvolop")
        let user2 = try await application.createUser(userName: "zofiavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user2.requireID(), targetId: user1.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user2.requireID(), mutedUserId: user1.requireID(), muteStatuses: true, muteReblogs: true, muteNotifications: true, muteEnd: Date.yesterday)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user1.requireID(), status: statuses.first!, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `Rebloged status should be added to user's timeline when author reblogs are not muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "viktorvolop")
        let user2 = try await application.createUser(userName: "brianvolop")
        let user3 = try await application.createUser(userName: "oliviavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user3.requireID(), targetId: user2.requireID(), approved: true)
        let reblogStatus = try await application.reblogStatus(user: user2, status: statuses.first!)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user2.requireID(), status: reblogStatus, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: reblogStatus.requireID())
        #expect(userStatuses.count == 1, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `New status should not be added to user's timeline when author is muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "marcinvolop")
        let user2 = try await application.createUser(userName: "karolinavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user2.requireID(), targetId: user1.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user2.requireID(), mutedUserId: user1.requireID(), muteStatuses: true, muteReblogs: false, muteNotifications: false)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user1.requireID(), status: statuses.first!, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 0, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `New status should be added to user's timeline when author is muted only reblogs.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "karolvolop")
        let user2 = try await application.createUser(userName: "weronikavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user2.requireID(), targetId: user1.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user2.requireID(), mutedUserId: user1.requireID(), muteStatuses: false, muteReblogs: true, muteNotifications: false)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user1.requireID(), status: statuses.first!, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `New status should be added to user's timeline when author is muted only notifications.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "marianvolop")
        let user2 = try await application.createUser(userName: "grazavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user2.requireID(), targetId: user1.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user2.requireID(), mutedUserId: user1.requireID(), muteStatuses: false, muteReblogs: false, muteNotifications: true)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user1.requireID(), status: statuses.first!, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Statuses should be added to user's timelines.")
    }
    
    @Test
    func `Reblog status should not be added to user's timeline when author reblogs are muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "robertvolop")
        let user2 = try await application.createUser(userName: "tobiasztvolop")
        let user3 = try await application.createUser(userName: "urszulavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user3.requireID(), targetId: user2.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user3.requireID(), mutedUserId: user2.requireID(), muteStatuses: false, muteReblogs: true, muteNotifications: false)
        
        let reblogStatus = try await application.reblogStatus(user: user2, status: statuses.first!)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user2.requireID(), status: reblogStatus, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: reblogStatus.requireID())
        #expect(userStatuses.count == 0, "Statuses should not be added to user's timelines.")
    }
    
    @Test
    func `Reblog status should not be added to user's timeline when status author is muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "boboyvolop")
        let user2 = try await application.createUser(userName: "petervolop")
        let user3 = try await application.createUser(userName: "iwonavolop")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.createFollow(sourceId: user3.requireID(), targetId: user2.requireID(), approved: true)
        _ = try await application.createUserMute(userId: user3.requireID(), mutedUserId: user1.requireID(), muteStatuses: true, muteReblogs: false, muteNotifications: false)
        
        let reblogStatus = try await application.reblogStatus(user: user2, status: statuses.first!)
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimeline(followersOf: user2.requireID(), status: reblogStatus, on: queueContext.executionContext)
        
        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: reblogStatus.requireID())
        #expect(userStatuses.count == 0, "Statuses should not be added to user's timelines.")
    }

    @Test
    func `Status should be added to hashtag followers timeline when user follows hashtag.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "hashtagauthor1")
        let user2 = try await application.createUser(userName: "hashtagfollower1")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline #mustang", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "mustang")

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimelineForHashtagsFollowers(status: statuses.first!, on: queueContext.executionContext)

        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Status should be added to hashtag follower timeline.")
        #expect(userStatuses.first?.userStatusType == .hashtag, "Status should be added with hashtag type.")
    }

    @Test
    func `Status should be added once to hashtag followers timeline when user follows many status hashtags.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "hashtagauthor2")
        let user2 = try await application.createUser(userName: "hashtagfollower2")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline #puma #mondeo #duster", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "puma")
        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "mondeo")

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimelineForHashtagsFollowers(status: statuses.first!, on: queueContext.executionContext)

        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 1, "Status should be added only once to hashtag follower timeline.")
    }

    @Test
    func `Status should not be added to hashtag followers timeline when author is muted.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "hashtagauthor3")
        let user2 = try await application.createUser(userName: "hashtagfollower3")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline #mini", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "mini")
        _ = try await application.createUserMute(userId: user2.requireID(),
                                                 mutedUserId: user1.requireID(),
                                                 muteStatuses: true,
                                                 muteReblogs: false,
                                                 muteNotifications: false)

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimelineForHashtagsFollowers(status: statuses.first!, on: queueContext.executionContext)

        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 0, "Status should not be added to hashtag follower timeline.")
    }

    @Test
    func `Status should not be added to hashtag followers timeline when author is blocked.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "hashtagauthor4")
        let user2 = try await application.createUser(userName: "hashtagfollower4")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline #camry", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "camry")
        _ = try await application.createUserBlockedUser(userId: user2.requireID(),
                                                        blockedUserId: user1.requireID(),
                                                        reason: "Blocked in test")

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimelineForHashtagsFollowers(status: statuses.first!, on: queueContext.executionContext)

        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 0, "Status should not be added to hashtag follower timeline.")
    }

    @Test
    func `Status should not be added to hashtag followers timeline when author domain is blocked.`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "hashtagauthor5")
        let user2 = try await application.createUser(userName: "hashtagfollower5")

        let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Local timeline #corolla", amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        _ = try await application.createUserFollowedHashtag(userId: user2.requireID(), hashtag: "corolla")
        _ = try await application.createUserBlockedDomain(userId: user2.requireID(), domain: "blocked.example")

        user1.activityPubProfile = "https://blocked.example/actors/\(user1.userName)"
        try await user1.save(on: application.db)

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        try await statusesService.createOnLocalTimelineForHashtagsFollowers(status: statuses.first!, on: queueContext.executionContext)

        // Assert.
        let userStatuses = try await application.getAllUserStatuses(for: statuses.first!.requireID())
        #expect(userStatuses.count == 0, "Status should not be added to hashtag follower timeline.")
    }

    @Test
    func `New comment from ActivityPub should create notification for status owner`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let statusOwner = try await application.createUser(userName: "activitypubcommentowner")
        let remoteCommentAuthor = try await application.createUser(userName: "activitypubcommentauthor", isLocal: false)
        remoteCommentAuthor.activityPubProfile = "https://remote.example/actors/activitypubcommentauthor"
        try await remoteCommentAuthor.save(on: application.db)

        let (statuses, attachments) = try await application.createStatuses(user: statusOwner,
                                                                           notePrefix: "Status waiting for remote comment",
                                                                           amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }

        let status = try #require(statuses.first)
        let noteDto = NoteDto(id: "https://remote.example/users/activitypubcommentauthor/statuses/1234567890",
                              summary: nil,
                              inReplyTo: status.activityPubId,
                              published: Date().toISO8601String(),
                              updated: nil,
                              url: "https://remote.example/@activitypubcommentauthor/1234567890",
                              attributedTo: remoteCommentAuthor.activityPubProfile,
                              to: .single(ActorDto(id: statusOwner.activityPubProfile)),
                              cc: .single(ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")),
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Remote comment from ActivityPub",
                              attachment: nil,
                              tag: nil)

        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        _ = try await statusesService.create(basedOn: noteDto,
                                             userId: remoteCommentAuthor.requireID(),
                                             visibility: .public,
                                             recipients: ([], []),
                                             on: queueContext.executionContext)

        // Assert.
        let notification = try await application.getNotification(type: .newComment,
                                                                 to: statusOwner.requireID(),
                                                                 by: remoteCommentAuthor.requireID(),
                                                                 statusId: status.requireID())
        #expect(notification != nil, "Notification about ActivityPub comment should be added.")
    }
    
    @Test
    func `Status should be updated based on updated note from ActivityPub request`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user1 = try await application.createUser(userName: "fortnivolop")
        let user2 = try await application.createUser(userName: "vikivolop")
        
        let category = try await application.getCategory(name: "Sport")
        let (statuses, attachments) = try await application.createStatuses(user: user1,
                                                                           notePrefix: "Local timeline #football and @adam@localhost.com",
                                                                           categoryId: category?.stringId(),
                                                                           amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        _ = try await application.reblogStatus(user: user2, status: statuses.first!)
        
        let statusFromDatabase = try await statusesService.get(id: statuses.first!.requireID(), on: application.db)
        let noteDto = NoteDto(id: statusFromDatabase?.activityPubUrl ?? "",
                              summary: "Content warning",
                              inReplyTo: nil,
                              published: nil,
                              updated: Date().toISO8601String(),
                              url: statusFromDatabase?.activityPubUrl ?? "",
                              attributedTo: "",
                              to: .single(ActorDto(id: "")),
                              cc: .single(ActorDto(id: "")),
                              sensitive: true,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "This is #street new content @gigifoter@localhost.com",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/png",
                                                   url: externalImageUrl,
                                                   name: "This is name",
                                                   blurhash: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
                                                   width: 1706,
                                                   height: 882,
                                                   hdrImageUrl: nil,
                                                   exif: MediaExifDto(make: "Sony",
                                                                      model: "A7IV",
                                                                      lens: "Sigma",
                                                                      createDate: "2025-01-10T10:10:01Z",
                                                                      focalLenIn35mmFilm: "85",
                                                                      fNumber: "1.8",
                                                                      exposureTime: "10",
                                                                      photographicSensitivity: "100",
                                                                      film: "Kodak",
                                                                      latitude: "50.01N",
                                                                      longitude: "18.0E",
                                                                      flash: "Yes",
                                                                      focalLength: "120"),
                                                   exifData: nil,
                                                   location: nil)
                              ],
                              tag: .multiple([
                                NoteTagDto(type: "Mention", name: "@gigifoter@localhost.com", href: "http://localhost:8080/actors/gigifoter"),
                                NoteTagDto(type: "Hashtag", name: "street", href: "http://localhost:8080/hashtags/street")
                              ])
        )
        
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let statusAfterUpdate = try await statusesService.update(status: statusFromDatabase!,
                                                                 basedOn: noteDto, recipients: nil,
                                                                 on: queueContext.executionContext)
        let updatedAttachment = try #require(statusAfterUpdate.attachments.first)
        let updatedOriginalFileUrl = URL(fileURLWithPath: "\(application.directory.workingDirectory)/Public/storage/\(updatedAttachment.originalFile.fileName)")
        let updatedSmallFileUrl = URL(fileURLWithPath: "\(application.directory.workingDirectory)/Public/storage/\(updatedAttachment.smallFile.fileName)")
        defer {
            try? FileManager.default.removeItem(at: updatedOriginalFileUrl)
            try? FileManager.default.removeItem(at: updatedSmallFileUrl)
        }
        
        // Assert.
        #expect(statusAfterUpdate.note == "This is #street new content @gigifoter@localhost.com", "Note should be saved in updated status.")
        #expect(statusAfterUpdate.updatedByUserAt?.toISO8601String() == noteDto.updated, "Upadted date should be saved in updated status.")
        #expect(statusAfterUpdate.sensitive == true, "Sensitive should be saved in updated status.")
        #expect(statusAfterUpdate.contentWarning == "Content warning", "Content warning should be saved in updated status.")
        #expect(statusAfterUpdate.category?.name == "Street", "Category should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.count == 1, "New attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.blurhash == "LEHV6nWB2yk8pyo0adR*.7kCMdnj", "Blurhash of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.description == "This is name", "Description of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.originalFile.width == 1200, "Width of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.originalFile.height == 700, "Height of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.make == "Sony", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.model == "A7IV", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.lens == "Sigma", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.createDate == "2025-01-10T10:10:01Z", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.focalLenIn35mmFilm == "85", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.fNumber == "1.8", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.exposureTime == "10", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.photographicSensitivity == "100", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.film == "Kodak", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.latitude == "50.01N", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.longitude == "18.0E", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.flash == "Yes", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.attachments.first?.exif?.focalLength == "120", "Exif make of new attachment should be saved in updated status.")
        #expect(statusAfterUpdate.hashtags.contains(where: { $0.hashtag == "street" }) == true, "Hashtag should be saved in updated status.")
        #expect(statusAfterUpdate.mentions.contains(where: { $0.userName == "gigifoter@localhost.com" }) == true, "Mention should be saved in updated status.")
        
        let statusHistoryFromDatabase = try await application.getStatusHistory(statusId: statusAfterUpdate.requireID())
        #expect(statusHistoryFromDatabase != nil, "Status history should be saved.")
        
        let statusHistory = statusHistoryFromDatabase!
        #expect(statusHistory.note == "Local timeline #football and @adam@localhost.com 1", "Note should be saved in updated status.")
        #expect(statusHistory.sensitive == false, "Sensitive should be saved in history status.")
        #expect(statusHistory.contentWarning == nil, "Content warning should be saved in history status.")
        #expect(statusHistory.category?.name == "Sport", "Category should be saved in history status.")
        #expect(statusHistory.attachments.count == 1, "New attachment should be saved in hisotory status.")
        #expect(statusHistory.attachments.first?.blurhash == "BLURHASH", "Blurhash of new attachment should be saved in history status.")
        #expect(statusHistory.attachments.first?.description == "This is description...", "Description of new attachment should be saved in history status.")
        #expect(statusHistory.attachments.first?.exif?.make == "Sony", "Exif make of new attachment should be saved in history status.")
        #expect(statusHistory.attachments.first?.exif?.model == "A7IV", "Exif make of new attachment should be saved in history status.")
        #expect(statusHistory.attachments.first?.exif?.lens == "Viltrox 85", "Exif make of new attachment should be saved in history status.")
        #expect(statusHistory.attachments.first?.exif?.createDate == "2023-07-13T20:15:35.319+02:00", "Exif make of new attachment should be saved in history status.")
        #expect(statusHistory.hashtags.contains(where: { $0.hashtag == "football" }) == true, "Hashtag should be saved in history status.")
        #expect(statusHistory.mentions.contains(where: { $0.userName == "adam@localhost.com" }) == true, "Mention should be saved in history status.")
        
        let notification = try await application.getNotification(type: .update, to: user2.requireID(), by: user1.requireID(), statusId: statusAfterUpdate.requireID())
        #expect(notification != nil, "Notification about update should be added.")
    }
    
    @Test
    func `Status update should persist and return FEP exifData values`() async throws {
        // Arrange.
        let statusesService = StatusesService()
        let user = try await application.createUser(userName: "fepvolop")
        
        let (statuses, attachments) = try await application.createStatuses(user: user,
                                                                           notePrefix: "Exif status",
                                                                           amount: 1)
        defer {
            application.clearFiles(attachments: attachments)
        }
        
        let statusFromDatabase = try await statusesService.get(id: statuses.first!.requireID(), on: application.db)
        let exifData: [MediaExifDataDto] = [
            MediaExifDataDto(name: "DateTime", value: "2025:03:30 06:30:00"),
            MediaExifDataDto(name: "ExposureTime", value: "1/250"),
            MediaExifDataDto(name: "FNumber", value: "f/5.6"),
            MediaExifDataDto(name: "FocalLength", value: "70 mm"),
            MediaExifDataDto(name: "LensModel", value: "Canon EF 70-200mm"),
            MediaExifDataDto(name: "Make", value: "Canon"),
            MediaExifDataDto(name: "Model", value: "EOS R5"),
            MediaExifDataDto(name: "PhotographicSensitivity", value: "400"),
            MediaExifDataDto(name: "Software", value: "Darktable"),
            MediaExifDataDto(name: "Film", value: "Kodak Gold 200"),
            MediaExifDataDto(name: "Scanner", value: "Epson V850"),
            MediaExifDataDto(name: "Chemistry", value: "C-41")
        ]
        
        let noteDto = NoteDto(id: statusFromDatabase?.activityPubUrl ?? "",
                              summary: nil,
                              inReplyTo: nil,
                              published: nil,
                              updated: Date().toISO8601String(),
                              url: statusFromDatabase?.activityPubUrl ?? "",
                              attributedTo: "",
                              to: .single(ActorDto(id: "")),
                              cc: .single(ActorDto(id: "")),
                              sensitive: false,
                              atomUri: nil,
                              inReplyToAtomUri: nil,
                              conversation: nil,
                              content: "Sunrise photo.",
                              attachment: [
                                MediaAttachmentDto(mediaType: "image/jpeg",
                                                   url: externalImageUrl,
                                                   name: "Attachment with FEP metadata",
                                                   blurhash: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
                                                   width: 1706,
                                                   height: 882,
                                                   hdrImageUrl: nil,
                                                   exif: nil,
                                                   exifData: exifData,
                                                   location: nil)
                              ],
                              tag: nil
        )
        
        // Act.
        let queueContext = application.getQueueContext(queueName: QueueName(string: "ActivityPubSharedInboxJob"))
        let updatedStatus = try await statusesService.update(status: statusFromDatabase!,
            basedOn: noteDto, recipients: nil, on: queueContext.executionContext)
        let statusReloaded = try await statusesService.get(id: updatedStatus.requireID(), on: application.db)
        let updatedAttachment = try #require(statusReloaded?.attachments.first)
        let updatedOriginalFileUrl = URL(fileURLWithPath: "\(application.directory.workingDirectory)/Public/storage/\(updatedAttachment.originalFile.fileName)")
        let updatedSmallFileUrl = URL(fileURLWithPath: "\(application.directory.workingDirectory)/Public/storage/\(updatedAttachment.smallFile.fileName)")
        defer {
            try? FileManager.default.removeItem(at: updatedOriginalFileUrl)
            try? FileManager.default.removeItem(at: updatedSmallFileUrl)
        }
        let serializedNote = try await statusesService.note(basedOn: try #require(statusReloaded), replyToStatus: nil, on: queueContext.executionContext)
        
        // Assert JSON -> DB.
        let savedExif = try #require(statusReloaded?.attachments.first?.exif)
        #expect(savedExif.createDate == "2025-03-30T06:30:00.000Z")
        #expect(savedExif.software == "Darktable")
        #expect(savedExif.film == "Kodak Gold 200")
        #expect(savedExif.scanner == "Epson V850")
        #expect(savedExif.chemistry == "C-41")
        
        // Assert DB -> JSON.
        let returnedExifData = try #require(serializedNote.attachment?.first?.exifData)
        #expect(returnedExifData.createDate == "2025:03:30 06:30:00")
        #expect(returnedExifData.software == "Darktable")
        #expect(returnedExifData.film == "Kodak Gold 200")
        #expect(returnedExifData.scanner == "Epson V850")
        #expect(returnedExifData.chemistry == "C-41")
    }

    @Test
    func `Followers-only note addresses the author's followers without public addressing`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federationvisibilityowner")
        let parentOwner = try await application.createUser(userName: "federationvisibilityparent")
        let parent = try await application.createStatus(user: parentOwner, note: "Parent")
        let restricted = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
        restricted.$replyToStatus.id = parent.id
        try await restricted.save(on: application.db)
        let service = application.services.statusesService
        let loaded = try #require(try await service.get(id: restricted.requireID(), on: application.db))
        let loadedParent = try #require(try await service.get(id: parent.requireID(), on: application.db))
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        let note = try await service.note(basedOn: loaded, replyToStatus: loadedParent, on: context.executionContext)

        // Assert.
        #expect(note.to?.actorIds() == [owner.activityPubProfile + "/followers"])
        #expect(note.cc?.actorIds() == [])
    }

    @Test
    func `Followers-only reply schedules delivery to its own approved remote followers`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federationreplyowner")
        let parentOwner = try await application.createUser(userName: "federationreplyparent")
        let follower = try await application.createDirectMessageUser(isLocal: false)
        let outsider = try await application.createDirectMessageUser(isLocal: false)
        outsider.sharedInbox = "https://visibility-outsider.example/shared/inbox"
        try await outsider.save(on: application.db)
        _ = try await application.createFollow(sourceId: follower.requireID(), targetId: owner.requireID(), approved: true)
        _ = try await application.createFollow(sourceId: outsider.requireID(), targetId: parentOwner.requireID(), approved: true)
        let parent = try await application.createStatus(user: parentOwner, note: "Parent")
        let restricted = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
        restricted.$replyToStatus.id = parent.id
        try await restricted.save(on: application.db)
        let context = application.getQueueContext(queueName: .statusSender)

        // Act.
        try await StatusCreaterJob().dequeue(context, restricted.requireID())

        // Assert.
        let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == restricted.requireID())
            .filter(\.$type == .create)
            .with(\.$statusActivityPubEventItems)
            .first())
        let inbox = try #require(follower.sharedInbox ?? follower.userInbox)
        #expect(event.statusActivityPubEventItems.map(\.url) == [inbox])
    }

    @Test
    func `Removing a restricted reblog without a delivery snapshot does not schedule an unannounce event`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "localundooriginal")
        let booster = try await application.createUser(userName: "localundobooster")
        let follower = try await application.createDirectMessageUser(isLocal: false)
        _ = try await application.createFollow(sourceId: follower.requireID(), targetId: booster.requireID(), approved: true)
        let status = try await application.createStatus(user: owner, note: "Public original")
        let reblog = try await application.createStatus(user: booster, note: nil, visibility: .followers, reblogId: status.requireID())
        let payload = try ActivityPubUnreblogDto(activityPubStatusId: reblog.activityPubId, activityPubProfile: booster.activityPubProfile,
                                                published: Date(), activityPubReblogProfile: owner.activityPubProfile,
                                                activityPubReblogStatusId: status.activityPubId, statusId: reblog.requireID(),
                                                userId: booster.requireID(), orginalStatusId: status.requireID(), visibility: .followers)
        let context = application.getQueueContext(queueName: .statusUnreblogger)

        // Act.
        try await StatusUnrebloggerJob().dequeue(context, payload)

        // Assert.
        let count = try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == status.requireID()).filter(\.$type == .unannounce).count()
        #expect(count == 0)
    }

    @Test
    func `Removing a public reblog schedules an unannounce event`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "publicundooriginal")
        let booster = try await application.createUser(userName: "publicundobooster")
        let follower = try await application.createDirectMessageUser(isLocal: false)
        _ = try await application.createFollow(sourceId: follower.requireID(), targetId: booster.requireID(), approved: true)
        let status = try await application.createStatus(user: owner, note: "Public original")
        let reblog = try await application.createStatus(user: booster, note: nil, reblogId: status.requireID())
        let payload = try ActivityPubUnreblogDto(activityPubStatusId: reblog.activityPubId, activityPubProfile: booster.activityPubProfile,
                                                published: Date(), activityPubReblogProfile: owner.activityPubProfile,
                                                activityPubReblogStatusId: status.activityPubId, statusId: reblog.requireID(),
                                                userId: booster.requireID(), orginalStatusId: status.requireID(), visibility: .public)
        let context = application.getQueueContext(queueName: .statusUnreblogger)

        // Act.
        try await StatusUnrebloggerJob().dequeue(context, payload)

        // Assert.
        let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == status.requireID()).filter(\.$type == .unannounce)
            .with(\.$statusActivityPubEventItems).first())
        let inbox = try #require(follower.sharedInbox ?? follower.userInbox)
        #expect(event.statusActivityPubEventItems.map(\.url) == [inbox])
    }

    @Test
    func `Legacy public undo payload without visibility is still supported`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "legacyundooriginal")
        let booster = try await application.createUser(userName: "legacyundobooster")
        let status = try await application.createStatus(user: owner, note: "Public original")
        let reblog = try await application.createStatus(user: booster, note: nil, reblogId: status.requireID())
        let payload = try ActivityPubUnreblogDto(activityPubStatusId: reblog.activityPubId, activityPubProfile: booster.activityPubProfile,
                                                published: Date(), activityPubReblogProfile: owner.activityPubProfile,
                                                activityPubReblogStatusId: status.activityPubId, statusId: reblog.requireID(),
                                                userId: booster.requireID(), orginalStatusId: status.requireID())
        let decoded = try JSONDecoder().decode(ActivityPubUnreblogDto.self, from: JSONEncoder().encode(payload))
        let context = application.getQueueContext(queueName: .statusUnreblogger)

        // Act.
        try await StatusUnrebloggerJob().dequeue(context, decoded)

        // Assert.
        #expect(decoded.visibility == nil)
        let count = try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == status.requireID()).filter(\.$type == .unannounce).count()
        #expect(count == 1)
    }

    @Test
    func `Followers-only Note includes an explicitly mentioned remote actor in its audience`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federatedmentionowner")
        let recipient = try await application.createDirectMessageUser(isLocal: false)
        let attachment = try await application.createAttachment(user: owner)
        defer { application.clearFiles(attachments: [attachment]) }
        let status = try await application.createStatus(user: owner, note: "Restricted @\(recipient.userName)",
                                                        attachmentIds: [try #require(attachment.stringId())], visibility: .followers)
        let service = application.services.statusesService
        let loaded = try #require(try await service.get(id: status.requireID(), on: application.db))
        let context = application.getQueueContext(queueName: .apStatus)

        // Act.
        let note = try await service.note(basedOn: loaded, replyToStatus: nil, on: context.executionContext)

        // Assert.
        #expect(note.to?.actorIds() == [owner.activityPubProfile + "/followers"])
        #expect(note.cc?.actorIds() == [recipient.activityPubProfile])
    }

    @Test
    func `Followers-only creation schedules delivery to an explicitly mentioned remote non-follower`() async throws {
        // Arrange.
        let owner = try await application.createUser(userName: "federatedmentiondelivery")
        let recipient = try await application.createDirectMessageUser(isLocal: false)
        let attachment = try await application.createAttachment(user: owner)
        defer { application.clearFiles(attachments: [attachment]) }
        let status = try await application.createStatus(user: owner, note: "Restricted @\(recipient.userName)",
                                                        attachmentIds: [try #require(attachment.stringId())], visibility: .followers)
        let context = application.getQueueContext(queueName: .statusSender)

        // Act.
        try await StatusCreaterJob().dequeue(context, status.requireID())

        // Assert.
        let event = try #require(try await StatusActivityPubEvent.query(on: application.db)
            .filter(\.$status.$id == status.requireID()).filter(\.$type == .create)
            .with(\.$statusActivityPubEventItems).first())
        let inbox = try #require(recipient.sharedInbox ?? recipient.userInbox)
        #expect(event.statusActivityPubEventItems.map(\.url) == [inbox])
    }
}
