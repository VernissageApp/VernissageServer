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
    
    @Suite("Statuses (GET /statuses/:id/favourited)", .serialized, .tags(.statuses))
    struct StatusesFavouritedActionTests {
        var application: Application!
        
        init() async throws {
            self.application = try await ApplicationManager.shared.application()
        }
        
        @Test
        func `Favourited users of boosted status should be users favouriting original`() async throws {
            // Arrange.
            let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let owner = try await application.createUser(userName: "bo" + suffix)
            let booster = try await application.createUser(userName: "bb" + suffix)
            let actor = try await application.createUser(userName: "ba" + suffix)
            let original = try await application.createStatus(user: owner, note: "Original photo")
            let boost = try await application.createStatus(user: booster, note: nil, reblogId: original.requireID())
            try await application.favouriteStatus(user: actor, status: original)

            // Act.
            let response = try await application.getResponse(
                as: .user(userName: actor.userName, password: "p@ssword"),
                to: "/statuses/\(boost.requireID())/favourited",
                method: .GET,
                decodeTo: LinkableResultDto<UserDto>.self
            )

            // Assert.
            #expect(response.data.map(\.id) == [actor.stringId()])
        }

        @Test
        func `List of favourited users should be returned for authorized user`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "carinrovik")
            let user2 = try await application.createUser(userName: "adamrovik")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Favourited List", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            _ = try await application.favouriteStatus(user: user2, status: statuses.first!)
            
            // Act.
            let reblogged = try await application.getResponse(
                as: .user(userName: "carinrovik", password: "p@ssword"),
                to: "/statuses/\(statuses.first!.requireID())/favourited",
                method: .GET,
                decodeTo: LinkableResultDto<UserDto>.self
            )
            
            // Assert.
            #expect(reblogged.data.count == 1, "All followers should be returned.")
        }
        
        @Test
        func `List of favourited users should be returned for not authorized user and public status`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "peterrovik")
            let user2 = try await application.createUser(userName: "michaelrovik")
            let (statuses, attachments) = try await application.createStatuses(user: user1, notePrefix: "Note Favourited List", amount: 1)
            defer {
                application.clearFiles(attachments: attachments)
            }
            
            _ = try await application.favouriteStatus(user: user2, status: statuses.first!)
            
            // Act.
            let reblogged = try await application.getResponse(
                to: "/statuses/\(statuses.first!.requireID())/favourited",
                method: .GET,
                decodeTo: LinkableResultDto<UserDto>.self
            )
            
            // Assert.
            #expect(reblogged.data.count == 1, "All followers should be returned.")
        }
        
        @Test
        func `Unauthorized should be returned for not authorized user and not public status`() async throws {
            
            // Arrange.
            let user1 = try await application.createUser(userName: "moniquerovik")
            let user2 = try await application.createUser(userName: "vorixrovik")
            
            let attachment = try await application.createAttachment(user: user1)
            defer {
                application.clearFiles(attachments: [attachment])
            }
            
            let status = try await application.createStatus(user: user1, note: "Note 1", attachmentIds: [attachment.stringId()!])
            _ = try await application.favouriteStatus(user: user2, status: status)
            try await application.changeStatusVisibility(statusId: status.requireID(), visibility: .mentioned)
            
            // Act.
            let errorResponse = try await application.getErrorResponse(
                to: "/statuses/\(status.requireID())/favourited",
                method: .GET
            )
            
            // Assert.
            #expect(errorResponse.status == HTTPResponseStatus.unauthorized, "Response http status code should be unauthorized (401).")
        }

        @Test
        func `Unrelated user cannot list favourites of restricted status`() async throws {
            // Arrange.
            let owner = try await application.createUser(userName: "visibilityfavouriteowner")
            let reader = try await application.createUser(userName: "visibilityfavouritereader")
            let status = try await application.createStatus(user: owner, note: "Restricted", visibility: .followers)
            _ = try await application.createStatusFavourite(statusId: status.requireID(), userId: owner.requireID())

            // Act.
            let response = try await application.getErrorResponse(as: .user(userName: reader.userName, password: "p@ssword"),
                                                                   to: "/statuses/\(status.requireID())/favourited", method: .GET)

            // Assert.
            #expect(response.status == .forbidden)
        }
    }
}
