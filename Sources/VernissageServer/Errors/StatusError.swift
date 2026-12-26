//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor

/// Errors returned during status operations.
enum StatusError: Error {
    case incorrectStatusId
    case directMessagesRequireDedicatedEndpoint
    case attachmentsAreRequired
    case incorrectAttachmentId
    case emailNotVerified
    case accountHasBeenMoved
    case cannotReblogMentionedStatus
    case cannotReblogNonPublicStatus
    case cannotReblogComments
    case cannotAddCommentWithoutCommentedStatus
    case cannotDeleteStatus
    case cannotUpdateReblog
    case cannotUpdateOtherUserStatus
    case cannotPinNonPublicStatus
    case cannotPinComment
    case cannotPinReblog
    case sortColumnNotSupported
    case incorrectStatusEventId
    case maxLimitOfAttachmentsExceeded
    case statusCreationTooFrequent(Double)
}

extension StatusError: LocalizedTerminateError {
    var status: HTTPResponseStatus {
        switch self {
        case .accountHasBeenMoved, .emailNotVerified, .cannotReblogMentionedStatus, .cannotReblogNonPublicStatus,
            .cannotReblogComments, .cannotUpdateOtherUserStatus, .cannotUpdateReblog, .maxLimitOfAttachmentsExceeded,
            .cannotPinNonPublicStatus, .cannotPinComment, .cannotPinReblog:
            return .forbidden
        case .statusCreationTooFrequent:
            return .tooManyRequests
        case .cannotDeleteStatus:
            return .internalServerError
        default:
            return .badRequest
        }
    }

    var reason: String {
        switch self {
        case .directMessagesRequireDedicatedEndpoint: return "Mentioned statuses and replies to direct messages must be sent through /api/v1/direct-messages."
        case .incorrectStatusId: return "Status id is incorrect."
        case .attachmentsAreRequired: return "Attachments are misssing."
        case .incorrectAttachmentId: return "Incorrect attachment id."
        case .emailNotVerified: return "User email has not been verified."
        case .accountHasBeenMoved: return "Account has been moved and cannot create new statuses."
        case .cannotReblogMentionedStatus: return "Cannot reblog status with mentioned visibility."
        case .cannotReblogNonPublicStatus: return "Cannot reblog non-public status."
        case .cannotReblogComments: return "Cannot reblog comments."
        case .cannotAddCommentWithoutCommentedStatus: return "Cannot add comment without commented status."
        case .cannotDeleteStatus: return "Error occurred while deleting status."
        case .cannotUpdateOtherUserStatus: return "Cannot update other user status."
        case .cannotUpdateReblog: return "Cannot update reblogs."
        case .cannotPinNonPublicStatus: return "Cannot pin non-public status."
        case .cannotPinComment: return "Cannot pin comments."
        case .cannotPinReblog: return "Cannot pin reblogs."
        case .sortColumnNotSupported: return "Sort column is not supported."
        case .incorrectStatusEventId: return "Incorrect status event id."
        case .maxLimitOfAttachmentsExceeded: return "Maximum limit of attachments exceeded"
        case .statusCreationTooFrequent(let waitSeconds):
            let formattedWaitTime = Self.formatWaitSeconds(waitSeconds)
            return "New status cannot be created yet. Please wait \(formattedWaitTime) seconds before adding another one."
        }
    }

    var parameters: [String : String]? {
        switch self {
        case .statusCreationTooFrequent(let waitSeconds):
            let formattedWaitTime = Self.formatWaitSeconds(waitSeconds)
            return ["waitSeconds": formattedWaitTime]
        default: return nil
        }
    }
    
    var identifier: String {
        return "status"
    }

    var code: String {
        switch self {
        case .directMessagesRequireDedicatedEndpoint: return "directMessagesRequireDedicatedEndpoint"
        case .incorrectStatusId: return "incorrectStatusId"
        case .attachmentsAreRequired: return "attachmentsAreRequired"
        case .incorrectAttachmentId: return "incorrectAttachmentId"
        case .emailNotVerified: return "emailNotVerified"
        case .accountHasBeenMoved: return "accountHasBeenMoved"
        case .cannotReblogMentionedStatus: return "cannotReblogMentionedStatus"
        case .cannotReblogNonPublicStatus: return "cannotReblogNonPublicStatus"
        case .cannotReblogComments: return "cannotReblogComments"
        case .cannotAddCommentWithoutCommentedStatus: return "cannotAddCommentWithoutCommentedStatus"
        case .cannotDeleteStatus: return "cannotDeleteStatus"
        case .cannotUpdateOtherUserStatus: return "cannotUpdateOtherUserStatus"
        case .cannotUpdateReblog: return "cannotUpdateReblog"
        case .cannotPinNonPublicStatus: return "cannotPinNonPublicStatus"
        case .cannotPinComment: return "cannotPinComment"
        case .cannotPinReblog: return "cannotPinReblog"
        case .sortColumnNotSupported: return "sortColumnNotSupported"
        case .incorrectStatusEventId: return "incorrectStatusEventId"
        case .maxLimitOfAttachmentsExceeded: return "maxLimitOfAttachmentsExceeded"
        case .statusCreationTooFrequent: return "statusCreationTooFrequent"
        }
    }

    private static func formatWaitSeconds(_ waitSeconds: Double) -> String {
        let nonNegativeWaitSeconds = max(waitSeconds, 0)

        if nonNegativeWaitSeconds > 10 {
            return String(Int(nonNegativeWaitSeconds.rounded(.up)))
        }

        let roundedToTenths = (nonNegativeWaitSeconds * 10).rounded(.up) / 10
        return String(format: "%.1f", roundedToTenths)
    }
}
