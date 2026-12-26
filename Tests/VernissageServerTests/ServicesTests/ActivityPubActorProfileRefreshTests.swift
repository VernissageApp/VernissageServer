//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Fluent
import Foundation
import Synchronization
import Testing
import Vapor

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("ActivityPub actor profile refresh")
struct ActivityPubActorProfileRefreshTests {
    @Test
    func `Refresh rejects a document declaring another stored actor ID`() async throws {
        // Arrange
        let fixture = try await Fixture()
        defer { fixture.tearDown() }
        let requestedProfile = fixture.origin + "/actors/bob"
        let response = try fixture.stubResponse(requestedURL: requestedProfile, declaring: fixture.actorID)

        // Act
        let result = try await fixture.service.refreshRemoteUser(activityPubProfile: requestedProfile, on: fixture.context)

        // Assert
        #expect(response.requestURL.withLock { $0 } == requestedProfile)
        #expect(result == nil)
        let requestedActor = try await fixture.context.services.usersService.get(activityPubProfile: requestedProfile, on: fixture.context.db)
        #expect(requestedActor == nil)
        try await fixture.assertOriginalProfile()
    }

    @Test
    func `Refresh updates the key and inboxes when the actor ID matches`() async throws {
        // Arrange
        let fixture = try await Fixture()
        defer { fixture.tearDown() }
        let response = try fixture.stubResponse(requestedURL: fixture.actorID, declaring: fixture.actorID)

        // Act
        let result = try await fixture.service.refreshRemoteUser(activityPubProfile: fixture.actorID, on: fixture.context)

        // Assert
        #expect(response.requestURL.withLock { $0 } == fixture.actorID)
        #expect(result?.id == fixture.user.id)
        let storedUser = try await fixture.loadStoredUser()
        #expect(storedUser.publicKey == fixture.publicKey)
        #expect(storedUser.userInbox == fixture.inbox)
        #expect(storedUser.sharedInbox == fixture.sharedInbox)
        #expect(storedUser.userFollowers == fixture.followers)
    }

    @Test
    func `Fresh legacy actor profile without a stored collection is refreshed once`() async throws {
        // Arrange.
        let fixture = try await Fixture()
        defer { fixture.tearDown() }
        let response = try fixture.stubResponse(requestedURL: fixture.actorID, declaring: fixture.actorID)

        // Act.
        let first = try await fixture.service.downloadIfNeeded(activityPubProfile: fixture.actorID, on: fixture.context)
        response.requestURL.withLock { $0 = nil }
        let second = try await fixture.service.downloadIfNeeded(activityPubProfile: fixture.actorID, on: fixture.context)

        // Assert.
        #expect(first?.followersCollection == fixture.followers)
        #expect(second?.followersCollection == fixture.followers)
        #expect(response.requestURL.withLock { $0 } == nil)
    }

    @Test
    func `Actor without an advertised followers collection is cached without guessing its URL`() async throws {
        // Arrange.
        let fixture = try await Fixture()
        defer { fixture.tearDown() }
        let response = try fixture.stubResponse(requestedURL: fixture.actorID, declaring: fixture.actorID, includeFollowers: false)

        // Act.
        let first = try await fixture.service.downloadIfNeeded(activityPubProfile: fixture.actorID, on: fixture.context)
        response.requestURL.withLock { $0 = nil }
        let second = try await fixture.service.downloadIfNeeded(activityPubProfile: fixture.actorID, on: fixture.context)

        // Assert.
        #expect(first?.userFollowers == "")
        #expect(first?.followersCollection == nil)
        #expect(second?.followersCollection == nil)
        #expect(response.requestURL.withLock { $0 } == nil)
    }

    private struct Fixture {
        let host: String
        let origin: String
        let actorID: String
        let user: User
        let publicKey: String
        let context: ExecutionContext
        let service: ActivityPubDownloadUserService
        private let session: URLSession

        var inbox: String { origin + "/inbox" }
        var sharedInbox: String { origin + "/shared-inbox" }
        var followers: String { origin + "/collections/subscribers.json" }

        init() async throws {
            let application = try await ApplicationManager.shared.application()
            let host = "profile-\(UUID().uuidString.lowercased().prefix(12)).example"
            let origin = "https://\(host)"
            let actorID = origin + "/actors/alice"
            let user = User(id: application.services.snowflakeService.generate(),
                            type: .person,
                            url: origin + "/@alice",
                            isLocal: false,
                            userName: "alice@\(host)",
                            account: "alice@\(host)",
                            activityPubProfile: actorID,
                            locale: "en_US",
                            publicKey: "original key",
                            isApproved: true,
                            sharedInbox: origin + "/original-shared-inbox",
                            userInbox: origin + "/original-inbox")
            try await user.save(on: application.db)
            let (_, publicKey) = try application.services.cryptoService.generateKeys()

            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ActorProfileURLProtocol.self]
            let session = URLSession(configuration: configuration)

            self.host = host
            self.origin = origin
            self.actorID = actorID
            self.user = user
            self.publicKey = publicKey
            self.context = Request(application: application, on: application.eventLoopGroup.next()).executionContext
            self.service = ActivityPubDownloadUserService(urlSession: session)
            self.session = session
        }

        func stubResponse(requestedURL: String, declaring declaredProfile: String,
        includeFollowers: Bool = true) throws -> ActorProfileURLProtocol.Fixture {
            var actor: [String: Any] = [
                "@context": "https://www.w3.org/ns/activitystreams",
                "type": "Person",
                "id": declaredProfile,
                "preferredUsername": "alice",
                "url": declaredProfile,
                "inbox": inbox,
                "outbox": origin + "/outbox",
                "endpoints": ["sharedInbox": sharedInbox],
                "publicKey": ["id": declaredProfile + "#main-key", "owner": declaredProfile, "publicKeyPem": publicKey]
            ]
            if includeFollowers {
                actor["followers"] = followers
            }
            let body = try JSONSerialization.data(withJSONObject: actor)
            let response = ActorProfileURLProtocol.Fixture(url: try #require(URL(string: requestedURL)), body: body)
            ActorProfileURLProtocol.fixtures.withLock { $0[host] = response }
            return response
        }

        func loadStoredUser() async throws -> User {
            try #require(try await User.find(user.requireID(), on: context.db))
        }

        func assertOriginalProfile() async throws {
            let storedUser = try await loadStoredUser()
            #expect(storedUser.activityPubProfile == actorID)
            #expect(storedUser.publicKey == user.publicKey)
            #expect(storedUser.userInbox == user.userInbox)
            #expect(storedUser.sharedInbox == user.sharedInbox)
        }

        func tearDown() {
            session.invalidateAndCancel()
            ActorProfileURLProtocol.fixtures.withLock { $0[host] = nil }
        }
    }
}
