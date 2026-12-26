//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import ActivityPubKit

struct ActivityPubUnreblogDto {
    let activityPubStatusId: String
    let activityPubProfile: String
    let published: Date
    let activityPubReblogProfile: String
    let activityPubReblogStatusId: String
    
    let statusId: Int64
    let userId: Int64
    let orginalStatusId: Int64

    /// Visibility of the deleted reblog. Older queued payloads may omit this value.
    let visibility: StatusVisibility?

    /// Previously attempted delivery inboxes captured before deleting a restricted boost.
    let recipientInboxes: [String]?
    
    init(activityPubStatusId: String,
         activityPubProfile: String,
         published: Date,
         activityPubReblogProfile: String,
         activityPubReblogStatusId: String,
         statusId: Int64,
         userId: Int64,
         orginalStatusId: Int64,
         visibility: StatusVisibility? = nil,
         recipientInboxes: [String]? = nil
    ) {
        self.activityPubStatusId = activityPubStatusId
        self.activityPubProfile = activityPubProfile
        self.published = published
        self.activityPubReblogProfile = activityPubReblogProfile
        self.activityPubReblogStatusId = activityPubReblogStatusId
        
        self.statusId = statusId
        self.userId = userId
        self.orginalStatusId = orginalStatusId
        self.visibility = visibility
        self.recipientInboxes = recipientInboxes
    }
}

extension ActivityPubUnreblogDto: Content { }
