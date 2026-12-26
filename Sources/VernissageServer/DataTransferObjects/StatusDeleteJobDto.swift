//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor

struct StatusDeleteJobDto {
    var userId: Int64
    var statusId: Int64
    var activityPubStatusId: String
    var isDirectMessage: Bool
    var directMessage: StatusDeleteAudienceDto?

    /// Effective visibility captured before deletion. Optional for jobs created by older versions.
    var visibility: StatusVisibility? = nil

    /// Confirmed remote delivery destinations for a restricted status or boost.
    var restrictedAudience: StatusDeleteAudienceDto? = nil

    /// A restricted boost is removed with Undo Announce, using its captured delivery destinations.
    var unreblog: ActivityPubUnreblogDto? = nil
}

extension StatusDeleteJobDto: Content { }
