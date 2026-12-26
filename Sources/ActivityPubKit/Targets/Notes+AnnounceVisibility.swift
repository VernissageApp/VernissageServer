//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

extension ActivityPub.Notes {
    /// Audience of an Announce and of an Undo that retracts it.
    public enum AnnounceVisibility: Sendable {
        case `public`
        case quietPublic
        case followers

        public func audience(actorId: String, originalActorId: String) -> (to: ComplexType<ActorDto>, cc: ComplexType<ActorDto>) {
            let publicActor = ActorDto(id: "https://www.w3.org/ns/activitystreams#Public")
            let followers = ActorDto(id: "\(actorId)/followers")
            let original = ActorDto(id: originalActorId)

            switch self {
            case .public:
                return (.single(publicActor), .multiple([original, followers]))
            case .quietPublic:
                return (.single(followers), .multiple([original, publicActor]))
            case .followers:
                return (.single(followers), .multiple([original]))
            }
        }
    }
}
