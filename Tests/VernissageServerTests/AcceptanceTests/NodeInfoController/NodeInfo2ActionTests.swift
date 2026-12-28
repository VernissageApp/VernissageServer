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
    
    @Suite("NodeInfo (GET /nodeinfo/2.x)", .serialized, .tags(.nodeinfo))
    struct NodeInfo2ActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `NodeInfo 2.0 returns the original software and metadata fields`() async throws {
            // Arrange.
            let path = "/nodeinfo/2.0"

            // Act.
            let response = try await application.sendRequest(to: path, method: .GET)

            // Assert.
            #expect(response.status == .ok)
            let document = try response.content.decode(NodeInfoDto.self)
            #expect(document.version == "2.0")
            #expect(document.openRegistrations)
            #expect(document.software.name == "vernissage")
            #expect(document.software.version == Constants.version)
            #expect(document.software.repository == nil)
            #expect(document.software.homepage == nil)
            #expect(document.metadata.federation == nil)
            #expect(document.metadata.staffAccounts == nil)
        }

        @Test
        func `NodeInfo 2.1 returns project details and administrator accounts`() async throws {
            // Arrange.
            try await application.cache.delete("NodeInfoDto:metadata:2.1").get()
            let administrator = try await application.createUser(userName: "nodeinfoadmin")
            try await application.attach(user: administrator, role: Role.administrator)
            let moderator = try await application.createUser(userName: "nodeinfomod")
            try await application.attach(user: moderator, role: Role.moderator)

            // Act.
            let response = try await application.sendRequest(to: "/nodeinfo/2.1", method: .GET)

            // Assert.
            #expect(response.status == .ok)
            #expect(response.headers.first(name: .contentType) == #"application/json; profile="http://nodeinfo.diaspora.software/ns/schema/2.1#""#)
            let document = try response.content.decode(NodeInfoDto.self)
            #expect(document.version == "2.1")
            #expect(document.openRegistrations)
            #expect(document.software.name == "vernissage")
            #expect(document.software.version == Constants.version)
            #expect(document.software.repository == "https://github.com/VernissageApp/VernissageServer")
            #expect(document.software.homepage == "https://joinvernissage.org")
            #expect(document.metadata.federation?.enabled == true)
            let staffAccounts = try #require(document.metadata.staffAccounts)
            #expect(staffAccounts.contains(administrator.activityPubProfile))
            #expect(!staffAccounts.contains(moderator.activityPubProfile))
        }

        @Test
        func `NodeInfo responses keep their schema version across cached requests`() async throws {
            // Arrange.
            let versions = ["2.0", "2.1", "2.0", "2.1"]

            // Act.
            var returnedVersions: [String] = []
            for version in versions {
                let document = try await application.getResponse(to: "/nodeinfo/\(version)", decodeTo: NodeInfoDto.self)
                returnedVersions.append(document.version)
            }

            // Assert.
            #expect(returnedVersions == versions)
        }
    }
}
