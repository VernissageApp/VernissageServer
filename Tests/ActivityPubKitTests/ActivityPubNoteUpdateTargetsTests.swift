//
//  https://mczachurski.dev
//  Copyright © 2026 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import ActivityPubKit
import Foundation
import Testing

struct ActivityPubNoteUpdateTargetsTests {
    @Test
    func `Followers-only Update preserves the Note audience on its envelope`() throws {
        // Arrange.
        let actor = "https://local.example/actors/alice"
        let statusId = "https://local.example/statuses/123"
        let followers = actor + "/followers"
        let note = NoteDto(id: statusId, summary: nil, inReplyTo: nil, published: nil, updated: nil,
                           url: statusId, attributedTo: actor, to: .multiple([ActorDto(id: followers)]), cc: .multiple([]),
                           sensitive: false, atomUri: nil, inReplyToAtomUri: nil, conversation: nil, content: "Restricted",
                           attachment: nil, tag: nil)
        let target = ActivityPub.Notes.update("1", Date(), note, actor, nil, "private-key", "/shared/inbox", "Vernissage", "remote.example")

        // Act.
        let body = try #require(target.httpBody)
        let activity = try JSONDecoder().decode(ActivityDto.self, from: body)

        // Assert.
        #expect(activity.to?.actorIds() == [followers])
        #expect(activity.cc?.actorIds() == [])
        #expect(String(decoding: body, as: UTF8.self).contains("activitystreams#Public") == false)
    }
}
