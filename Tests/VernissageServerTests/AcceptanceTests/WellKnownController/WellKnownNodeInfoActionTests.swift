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
    
    @Suite("WellKnown (GET /.well-known/nodeinfo)", .serialized, .tags(.wellKnown))
    struct WellKnownNodeInfoActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Node info should be returned in correct format`() async throws {
            
            // Act.
            let nodeInfoLinksDto = try await application.getResponse(
                to: "/.well-known/nodeinfo",
                version: .none,
                decodeTo: NodeInfoLinksDto.self
            )
            
            // Assert.
            for version in ["2.0", "2.1"] {
                let link = try #require(nodeInfoLinksDto.links.first { $0.rel == "http://nodeinfo.diaspora.software/ns/schema/\(version)" })
                #expect(link.href == "http://localhost:8080/api/v1/nodeinfo/\(version)")
            }
        }

        private let applicationRelation = "https://www.w3.org/ns/activitystreams#Application"

        @Test
        func `NodeInfo links to a publicly accessible application actor when the system account exists`() async throws {
            // Arrange.
            let user = try await application.createUser(userName: "nodeinfoactor", generateKeys: true)
            let userId = try user.requireID()

            let originalValue = try await application.getSetting(key: .systemDefaultUserId).value
            try await application.updateSetting(key: .systemDefaultUserId, value: .string(String(userId)))

            defer {
                do {
                    try await application.updateSetting(key: .systemDefaultUserId, value: .string(originalValue))
                } catch {
                    Issue.record(error)
                }
            }

            // Act.
            let document = try await application.getResponse(to: "/.well-known/nodeinfo", version: .none, decodeTo: NodeInfoLinksDto.self)
            let actor = try await application.getResponse(to: "/actor", version: .none, decodeTo: PersonDto.self)

            // Assert.
            #expect(document.links.count == 3)
            let link = try #require(document.links.first { $0.rel == applicationRelation })
            #expect(link.href == "http://localhost:8080/actor")
            #expect(actor.id == link.href)
            #expect(actor.type == "Application")
            #expect(actor.publicKey.publicKeyPem == user.publicKey)
        }

        @Test
        func `NodeInfo omits the application actor when no system account is configured`() async throws {
            // Arrange.
            let originalValue = try await application.getSetting(key: .systemDefaultUserId).value
            try await application.updateSetting(key: .systemDefaultUserId, value: .string(""))

            defer {
                do {
                    try await application.updateSetting(key: .systemDefaultUserId, value: .string(originalValue))
                } catch {
                    Issue.record(error)
                }
            }

            // Act.
            let document = try await application.getResponse(to: "/.well-known/nodeinfo", version: .none, decodeTo: NodeInfoLinksDto.self)

            // Assert.
            #expect(document.links.count == 2)
            #expect(!document.links.contains { $0.rel == applicationRelation })
        }

        @Test
        func `NodeInfo omits the application actor when the configured system account does not exist`() async throws {
            // Arrange.
            let originalValue = try await application.getSetting(key: .systemDefaultUserId).value
            try await application.updateSetting(key: .systemDefaultUserId, value: .string(String(Int64.max)))

            defer {
                do {
                    try await application.updateSetting(key: .systemDefaultUserId, value: .string(originalValue))
                } catch {
                    Issue.record(error)
                }
            }

            // Act.
            let document = try await application.getResponse(to: "/.well-known/nodeinfo", version: .none, decodeTo: NodeInfoLinksDto.self)

            // Assert.
            #expect(document.links.count == 2)
            #expect(!document.links.contains { $0.rel == applicationRelation })
        }
    }
}
