//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import ActivityPubKit
import Queues

extension UsersController: RouteCollection {

    @_documentation(visibility: private)
    static let uri: PathComponent = .constant("users")

    func boot(routes: RoutesBuilder) throws {
        let usersGroup = routes
            .grouped("api")
            .grouped("v1")
            .grouped(UsersController.uri)
            .grouped(UserAuthenticator())

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(EventHandlerMiddleware(.usersList))
            .grouped(CacheControlMiddleware(.noStore))
            .get(use: list)

        usersGroup
            .grouped(EventHandlerMiddleware(.usersRead))
            .grouped(CacheControlMiddleware(.noStore))
            .get(":name", use: read)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUpdate))
            .grouped(CacheControlMiddleware(.noStore))
            .put(":name", use: update)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUpdate, storeRequest: false))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "move", use: move)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUpdate, storeRequest: false))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unmove", use: unmove)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersDelete))
            .grouped(CacheControlMiddleware(.noStore))
            .delete(":name", use: delete)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersFollow))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "follow", use: follow)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUnfollow))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unfollow", use: unfollow)

        usersGroup
            .grouped(EventHandlerMiddleware(.usersFollowers))
            .grouped(CacheControlMiddleware(.noStore))
            .get(":name", "followers", use: followers)

        usersGroup
            .grouped(EventHandlerMiddleware(.usersFollowing))
            .grouped(CacheControlMiddleware(.noStore))
            .get(":name", "following", use: following)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersMute))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "mute", use: mute)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUnmute))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unmute", use: unmute)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersEnable))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "enable", use: enable)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersDisable))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "disable", use: disable)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersSuppress))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "suppress", use: suppress)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUnsuppress))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unsuppress", use: unsuppress)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersBlock))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "block", use: block)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersUnblock))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unblock", use: unblock)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersSupporter))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "supporter", use: supporter)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersNotSupporter))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "not-supporter", use: notSupporter)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsAdministratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userRolesConnect))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "connect", ":role", use: connect)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsAdministratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userRolesDisconnect))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "disconnect", ":role", use: disconnect)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userApprove))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "approve", use: approve)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userApprove))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "reject", use: reject)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userFeature))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "feature", use: feature)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userUnfeature))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "unfeature", use: unfeature)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.userApprove))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "refresh", use: refresh)

        usersGroup
            .grouped(UserPayload.guardMiddleware())
            .grouped(UserPayload.guardIsModeratorMiddleware())
            .grouped(XsrfTokenValidatorMiddleware())
            .grouped(EventHandlerMiddleware(.usersRemoveOneTimePassword))
            .grouped(CacheControlMiddleware(.noStore))
            .post(":name", "disable-2fa", use: disableTwoFactorAuthentication)

        usersGroup
            .grouped(EventHandlerMiddleware(.usersStatuses))
            .grouped(CacheControlMiddleware(.noStore))
            .get(":name", "statuses", use: statuses)
    }
}

/// Operations on users.
///
/// The controller supports multiple operations to manage users.
/// It allows updating/deleting users, following, muting, etc.
///
/// > Important: Base controller URL: `/api/v1/users`.
struct UsersController {

    /// List of users.
    ///
    /// The endpoint returns a list of all users added to the system.
    /// Only administrators and moderators have access to the list.
    ///
    /// Optional query params:
    /// - `page` - number of page to return
    /// - `size` - limit amount of returned entities on one page (default: 10)
    /// - `query` - search query used to filter
    /// - `onlyLocal` - show only local users
    /// - `onlyBlocked` - show only blocked users
    /// - `onlySuppressed` - show only suppressed users
    /// - `sortDirection` - direction of sorting (possible values: `ascending` or `descending`)
    /// - `sortColumn` - column used for sorting (possible values: `userName`, `lastLoginDate`, `statusesCount` or `createdAt`)
    ///
    /// > Important: Endpoint URL: `/api/v1/users`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users" \
    /// -X GET \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "data": [
    ///         {
    ///             "account": "johndoe@example.com",
    ///             "activityPubProfile": "https://example.com/users/johndoe",
    ///             "avatarUrl": "https://example.com/09267580898c4d3abfc5871bbdb4483e.jpeg",
    ///             "bio": "<p>Landscape, nature and fine-art photographer</p>",
    ///             "bioHtml": "<p>Landscape, nature and fine-art photographer</p>",
    ///             "createdAt": "2023-08-16T15:13:08.607Z",
    ///             "fields": [],
    ///             "followersCount": 0,
    ///             "followingCount": 0,
    ///             "headerUrl": "https://example.com/700049efc6c04068a3634317e1f95e32.jpg",
    ///             "id": "7267938074834522113",
    ///             "isLocal": false,
    ///             "name": "John Doe",
    ///             "statusesCount": 0,
    ///             "updatedAt": "2024-02-09T05:12:23.479Z",
    ///             "userName": "johndoe@example.com"
    ///         },
    ///         {
    ///             "account": "lindadoe@example.com",
    ///             "activityPubProfile": "https://example.com/users/lindadoe",
    ///             "avatarUrl": "https://example.com/44debf8889d74b5a9be651f575a3651c.jpg",
    ///             "bio": "<p>Landscape, nature and street photographer</p>",
    ///             "bioHtml": "<p>Landscape, nature and street photographer</p>",
    ///             "createdAt": "2024-02-07T10:25:36.538Z",
    ///             "fields": [],
    ///             "followersCount": 0,
    ///             "followingCount": 0,
    ///             "id": "7332804261530576897",
    ///             "isLocal": false,
    ///             "name": "Linda Doe",
    ///             "statusesCount": 0,
    ///             "updatedAt": "2024-02-07T10:25:36.538Z",
    ///             "userName": "lindadoe@example.com"
    ///         }
    ///     ],
    ///     "page": 1,
    ///     "size": 10,
    ///     "total": 176
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: List of paginable users.
    @Sendable
    func list(request: Request) async throws -> PaginableResultDto<UserDto> {
        let page: Int = request.query["page"] ?? 0
        let size: Int = request.query["size"] ?? 10
        let query: String? = request.query["query"] ?? nil
        let onlyLocal: Bool = request.query["onlyLocal"] ?? false
        let onlyBlocked: Bool = request.query["onlyBlocked"] ?? false
        let onlySuppressed: Bool = request.query["onlySuppressed"] ?? false

        let usersFromDatabaseQueryBuilder = User.query(on: request.db)
            .with(\.$flexiFields)
            .with(\.$roles)

        if let query, query.isEmpty == false {
            let queryNormalized = query.uppercased()

            usersFromDatabaseQueryBuilder
                .group(.or) { group in
                    group
                        .filter(\.$name ~~ query)
                        .filter(\.$userNameNormalized ~~ queryNormalized)
                        .filter(\.$accountNormalized ~~ queryNormalized)
                        .filter(\.$emailNormalized ~~ queryNormalized)
                }
        }

        if onlyLocal {
            usersFromDatabaseQueryBuilder
                .filter(\.$isLocal == true)
        }

        if onlyBlocked {
            usersFromDatabaseQueryBuilder
                .filter(\.$isBlocked == true)
        }

        if onlySuppressed {
            usersFromDatabaseQueryBuilder
                .filter(\.$isSuppressed == true)
        }

        // Read sort direction from request query string.
        let sortDirection: DatabaseQuery.Sort.Direction = if let sortDirectionString: String = request.query["sortDirection"] {
            sortDirectionString == "ascending" ? .ascending : .descending
        } else {
            .descending
        }

        // Read sort column from request query string.
        if let sortColumnName: String = request.query["sortColumn"] {
            switch sortColumnName {
            case "userName":
                usersFromDatabaseQueryBuilder.sort(\.$userName, sortDirection)
            case "lastLoginDate":
                usersFromDatabaseQueryBuilder.sort(\.$lastLoginDate, sortDirection)
            case "statusesCount":
                usersFromDatabaseQueryBuilder.sort(\.$statusesCount, sortDirection)
            case "createdAt":
                usersFromDatabaseQueryBuilder.sort(\.$createdAt, sortDirection)
            default:
                throw UserError.sortColumnNotSupported
            }
        } else {
            usersFromDatabaseQueryBuilder.sort(\.$createdAt, sortDirection)
        }

        let usersFromDatabase = try await usersFromDatabaseQueryBuilder
            .paginate(PageRequest(page: page, per: size))

        let usersService = request.application.services.usersService
        let userDtos = await usersService.convertToDtos(users: usersFromDatabase.items, attachSensitive: true, on: request.executionContext)

        return PaginableResultDto(
            data: userDtos,
            page: usersFromDatabase.metadata.page,
            size: usersFromDatabase.metadata.per,
            total: usersFromDatabase.metadata.total
        )
    }

    /// User profile.
    ///
    /// The endpoint returns data about the user. This is a public endpoint
    /// that can also be accessed by non-logged-in users. You can pass here
    /// user name or user id.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName` or `/:userName` .
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe" \
    /// -X GET \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "account": "johndoe@example.com",
    ///     "activityPubProfile": "https://example.com/users/johndoe",
    ///     "avatarUrl": "https://example.com/09267580898c4d3abfc5871bbdb4483e.jpeg",
    ///     "bio": "<p>Landscape, nature and fine-art photographer</p>",
    ///     "bioHtml": "<p>Landscape, nature and fine-art photographer</p>",
    ///     "createdAt": "2023-08-16T15:13:08.607Z",
    ///     "fields": [],
    ///     "followersCount": 0,
    ///     "followingCount": 0,
    ///     "headerUrl": "https://example.com/700049efc6c04068a3634317e1f95e32.jpg",
    ///     "id": "7267938074834522113",
    ///     "isLocal": false,
    ///     "name": "John Doe",
    ///     "statusesCount": 0,
    ///     "updatedAt": "2024-02-09T05:12:23.479Z",
    ///     "userName": "johndoe@example.com"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Public user's profile.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func read(request: Request) async throws -> UserDto {

        guard let userNameOrId = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let usersService = request.application.services.usersService
        var isProfileOwner = false
        var userFromDb: User? = nil

        if userNameOrId.starts(with: "@") || !userNameOrId.isNumber {
            let userNameNormalized = userNameOrId.deletingPrefix("@").uppercased()
            userFromDb = try await usersService.get(userName: userNameNormalized, on: request.db)

            let userNameFromToken = request.auth.get(UserPayload.self)?.userName
            isProfileOwner = userNameFromToken?.uppercased() == userFromDb?.userNameNormalized
        } else if let userId = Int64(userNameOrId) {
            userFromDb = try await usersService.get(id: userId, on: request.db)

            let userIdFromToken = request.auth.get(UserPayload.self)?.id
            isProfileOwner = userIdFromToken == userFromDb?.stringId()
        }

        guard let user = userFromDb else {
            throw EntityNotFoundError.userNotFound
        }

        let userProfile = await usersService.convertToDto(user: user,
                                                          flexiFields: user.flexiFields,
                                                          roles: userFromDb?.roles,
                                                          attachSensitive: isProfileOwner,
                                                          attachFeatured: true,
                                                          on: request.executionContext)
        return userProfile
    }

    /// Update user data.
    ///
    /// The endpoint allows to update your user data. Only the user who owns the profile
    /// can change its data. In addition to the basic information, it is also possible to change
    /// additional fields. After editing a field, its status is changed to unverified. If the value
    /// of the field is a URL, then the server downloads the content of the page and looks for
    /// a link to the user's profile (the link must contain the `rel="me"` element), if it finds then
    /// the field is considered verified.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe" \
    /// -X PUT \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example request body:**
    ///
    /// ```json
    /// {
    ///     "account": "johndoe@example.com",
    ///     "activityPubProfile": "https://example.com/actors/johndoe",
    ///     "avatarUrl": "https://example.com/039ebf33d1664d5d849574d0e7191354.jpg",
    ///     "bio": "#iOS/#dotNET developer",
    ///     "bioHtml": "<p><a href=\"https://example.com/tags/iOS\">#iOS</a>/<a href=\"https://example.com/tags/dotNET\">#dotNET</a> developer</p>",
    ///     "createdAt": "2023-07-20T17:25:13.255Z",
    ///     "email": "johndoe@example.com",
    ///     "emailWasConfirmed": true,
    ///     "fields": [
    ///         {
    ///             "id": "7258237663562680321",
    ///             "isVerified": true,
    ///             "key": "MASTODON",
    ///             "value": "https://mastodon.social/@johndoe",
    ///             "valueHtml": "<a href=\"https://mastodon.social/@johndoe\" rel=\"me nofollow noopener noreferrer\" class=\"url\" target=\"_blank\">https://mastodon.social/@johndoe</a>"
    ///         },
    ///         {
    ///             "id": "7258237663562694657",
    ///             "isVerified": true,
    ///             "key": "GITHUB",
    ///             "value": "https://github.com/johndoe",
    ///             "valueHtml": "<a href=\"https://github.com/johndoe\" rel=\"me nofollow noopener noreferrer\" class=\"url\" target=\"_blank\">https://github.com/johndoe</a>"
    ///         }
    ///     ],
    ///     "followersCount": 7,
    ///     "followingCount": 9,
    ///     "headerUrl": "https://example.com/2ef4a0f69d0e410ba002df2212e2b63c.jpg",
    ///     "id": "7257953010311411713",
    ///     "isLocal": true,
    ///     "locale": "en_US",
    ///     "name": "John Doe",
    ///     "statusesCount": 12,
    ///     "updatedAt": "2024-02-10T09:32:24.860Z",
    ///     "userName": "johndoe"
    /// }
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "account": "johndoe@example.com",
    ///     "activityPubProfile": "https://example.com/actors/johndoe",
    ///     "avatarUrl": "https://example.com/039ebf33d1664d5d849574d0e7191354.jpg",
    ///     "bio": "#iOS/#dotNET developer",
    ///     "bioHtml": "<p><a href=\"https://example.com/tags/iOS\">#iOS</a>/<a href=\"https://example.com/tags/dotNET\">#dotNET</a> developer</p>",
    ///     "createdAt": "2023-07-20T17:25:13.255Z",
    ///     "email": "johndoe@example.com",
    ///     "emailWasConfirmed": true,
    ///     "fields": [
    ///         {
    ///             "id": "7258237663562680321",
    ///             "isVerified": false,
    ///             "key": "MASTODON",
    ///             "value": "https://mastodon.social/@johndoe",
    ///             "valueHtml": "<a href=\"https://mastodon.social/@johndoe\" rel=\"me nofollow noopener noreferrer\" class=\"url\" target=\"_blank\">https://mastodon.social/@johndoe</a>"
    ///         },
    ///         {
    ///             "id": "7258237663562694657",
    ///             "isVerified": false,
    ///             "key": "GITHUB",
    ///             "value": "https://github.com/johndoe",
    ///             "valueHtml": "<a href=\"https://github.com/johndoe\" rel=\"me nofollow noopener noreferrer\" class=\"url\" target=\"_blank\">https://github.com/johndoe</a>"
    ///         }
    ///     ],
    ///     "followersCount": 7,
    ///     "followingCount": 9,
    ///     "headerUrl": "https://example.com/2ef4a0f69d0e410ba002df2212e2b63c.jpg",
    ///     "id": "7257953010311411713",
    ///     "isLocal": true,
    ///     "locale": "en_US",
    ///     "name": "John Doe",
    ///     "statusesCount": 12,
    ///     "updatedAt": "2024-02-10T09:32:36.967Z",
    ///     "userName": "johndoe"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Public user's profile.
    ///
    /// - Throws: `EntityForbiddenError.userForbidden` if access to specified user is forbidden.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func update(request: Request) async throws -> UserDto {

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let usersService = request.application.services.usersService
        let flexiFieldService = request.application.services.flexiFieldService

        guard usersService.isSignedInUser(userName: userName, on: request) else {
            throw EntityForbiddenError.userForbidden
        }

        let userDto = try request.content.decode(UserDto.self)
        try UserDto.validate(content: request)

        let user = try await usersService.updateUser(userDto: userDto, userNameNormalized: request.userNameNormalized, on: request.executionContext)
        let flexiFields = try await flexiFieldService.getFlexiFields(for: user.requireID(), on: request.db)

        // Enqueue job for flexi field URL validator.
        try await flexiFieldService.dispatchUrlValidator(flexiFields: flexiFields, on: request.executionContext)

        // Enqueue job for sending ActivityPub profile update to mutual remote follows.
        try await request
            .queues(.apProfileUpdate)
            .dispatch(ActivityPubProfileUpdateJob.self, ActivityPubProfileUpdateJobDto(userId: user.requireID()))

        let userDtoAfterUpdate = await usersService.convertToDto(user: user,
                                                                 flexiFields: flexiFields,
                                                                 roles: nil,
                                                                 attachSensitive: true,
                                                                 attachFeatured: true,
                                                                 on: request.executionContext)
        return userDtoAfterUpdate
    }

    @Sendable
    func move(request: Request) async throws -> UserDto {
        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let usersService = request.application.services.usersService
        guard usersService.isSignedInUser(userName: userName, on: request) else {
            throw EntityForbiddenError.userForbidden
        }

        let userMoveDto = try request.content.decode(UserMoveDto.self)
        try UserMoveDto.validate(content: request)

        let isPasswordValid = try await usersService.verifyPassword(userName: request.userNameNormalized,
                                                                    password: userMoveDto.password,
                                                                    on: request.db)
        guard isPasswordValid else {
            throw LoginError.invalidLoginCredentials
        }

        guard let sourceUser = try await usersService.get(userName: request.userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        try await request.application.services.accountMigrationService.move(sourceUser: sourceUser,
                                                                            to: userMoveDto.account,
                                                                            on: request.executionContext)

        guard let refreshedUser = try await usersService.get(id: sourceUser.requireID(), on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        return await usersService.convertToDto(user: refreshedUser,
                                               flexiFields: refreshedUser.flexiFields,
                                               roles: refreshedUser.roles,
                                               attachSensitive: true,
                                               attachFeatured: true,
                                               on: request.executionContext)
    }

    @Sendable
    func unmove(request: Request) async throws -> UserDto {
        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let usersService = request.application.services.usersService
        guard usersService.isSignedInUser(userName: userName, on: request) else {
            throw EntityForbiddenError.userForbidden
        }

        let userUnmoveDto = try request.content.decode(UserUnmoveDto.self)
        try UserUnmoveDto.validate(content: request)

        let isPasswordValid = try await usersService.verifyPassword(userName: request.userNameNormalized,
                                                                    password: userUnmoveDto.password,
                                                                    on: request.db)
        guard isPasswordValid else {
            throw LoginError.invalidLoginCredentials
        }

        guard let sourceUser = try await usersService.get(userName: request.userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        try await request.application.services.accountMigrationService.unmove(sourceUser: sourceUser,
                                                                              on: request.executionContext)

        // Enqueue job for sending ActivityPub profile update after unmove.
        try await request
            .queues(.apProfileUpdate)
            .dispatch(ActivityPubProfileUpdateJob.self, ActivityPubProfileUpdateJobDto(userId: sourceUser.requireID()))

        guard let refreshedUser = try await usersService.get(id: sourceUser.requireID(), on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        return await usersService.convertToDto(user: refreshedUser,
                                               flexiFields: refreshedUser.flexiFields,
                                               roles: refreshedUser.roles,
                                               attachSensitive: true,
                                               attachFeatured: true,
                                               on: request.executionContext)
    }

    /// Delete user.
    ///
    /// Checkpoint allows you to delete a user profile. Deletion is possible only
    /// by the profile owner and the moderator and administrator.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe" \
    /// -X DELETE \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityForbiddenError.userForbidden` if access to specified user is forbidden.
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func delete(request: Request) async throws -> HTTPStatus {
        let authorizationPayloadId = try request.requireUserId()

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        let usersService = request.application.services.usersService

        guard let userFromDb = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard userFromDb.id == authorizationPayloadId || request.isModerator || request.isAdministrator else {
            throw EntityForbiddenError.userForbidden
        }

        // Here we have soft delete function (user is marked as deleted only).
        try await usersService.delete(user: userFromDb, force: false, on: request.db)

        // When echo queue driver is used (e.g. during unit tests) we have to execute request immediatelly.
        if let _ = request.application.queues.driver as? EchoQueuesDriver {
            let queue = UserDeleterJob()
            let queueContext = QueueContext(queueName: .userDeleter,
                                            configuration: .init(),
                                            application: request.application,
                                            logger: request.logger,
                                            on: request.eventLoop)

            try await queue.dequeue(queueContext, userFromDb.requireID())
        } else {
            try await request
                .queues(.userDeleter)
                .dispatch(UserDeleterJob.self, userFromDb.requireID(), maxRetryCount: 3)
        }

        return HTTPStatus.ok
    }

    /// Follow user.
    ///
    /// Checkpoint allows you to follow other user from the system.
    /// User can follow local user or user from remote instance.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/follow`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/follow" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "followedBy": true,
    ///     "following": true,
    ///     "mutedNotifications": false,
    ///     "mutedReblogs": false,
    ///     "mutedStatuses": false,
    ///     "requested": false,
    ///     "requestedBy": false,
    ///     "userId": "7260098629943709697"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Information about relationship.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    /// - Throws: `FollowRequestError.accountHasBeenMoved` if target account is migrated.
    @Sendable
    func follow(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService
        let followsService = request.application.services.followsService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let authorizationPayloadId = try request.requireUserId()
        let userNameNormalized = userName.deletingPrefix("@").uppercased()

        guard let followedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard followedUser.$movedTo.id == nil else {
            throw FollowRequestError.accountHasBeenMoved
        }

        guard let sourceUser = try await User.find(authorizationPayloadId, on: request.db) else {
            throw Abort(.notFound)
        }

        // We have to validate thigs for remote user (before we change something in database).
        if followedUser.isLocal == false {
            guard let _ = sourceUser.privateKey else {
                throw ActivityPubError.privateKeyNotExists(sourceUser.activityPubProfile)
            }

            guard let userInbox = followedUser.userInbox, let _ = URL(string: userInbox) else {
                throw ActivityPubError.missingUserInboxUrl(sourceUser.activityPubProfile)
            }
        }

        // Relationship is automatically approved only when user disabled manual aproving and is local.
        let approved = followedUser.isLocal && followedUser.manuallyApprovesFollowers == false

        // Save follow in local database.
        let followId = try await followsService.follow(sourceId: sourceUser.requireID(),
                                                       targetId: followedUser.requireID(),
                                                       approved: approved,
                                                       activityId: nil,
                                                       on: request.executionContext)

        try await usersService.updateFollowCount(for: sourceUser.requireID(), on: request.db)
        try await usersService.updateFollowCount(for: followedUser.requireID(), on: request.db)

        // Send notification to user about follow.
        let notificationsService = request.application.services.notificationsService
        try await notificationsService.create(type: approved ? .follow : .followRequest,
                                              to: followedUser,
                                              by: sourceUser.requireID(),
                                              statusId: nil,
                                              mainStatusId: nil,
                                              on: request.executionContext)

        // If target user is from remote server, notify remote server about follow.
        if followedUser.isLocal == false {
            guard let privateKey = sourceUser.privateKey else {
                throw ActivityPubError.privateKeyNotExists(sourceUser.activityPubProfile)
            }

            try await informRemote(on: request,
                                   type: .follow,
                                   source: sourceUser.activityPubProfile,
                                   target: followedUser.activityPubProfile,
                                   sharedInbox: followedUser.userInbox,
                                   withId: followId,
                                   privateKey: privateKey)
        }

        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: followedUser, on: request)
    }

    /// Unfollow user.
    ///
    /// Checkpoint allows you to unfollow other user from the system.
    /// User can unfollow local user or user from remote instance.
    ///
    /// Also it's possible to send optional JSON, where we can specify if the
    /// statuses should be also removed from the user's timeline.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/unfollow`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/unfollow" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example request body (optional):**
    ///
    /// ```json
    /// {
    ///     "removeStatusesFromTimeline": true,
    ///     "removeReblogsFromTimeline": false
    /// }
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "followedBy": true,
    ///     "following": false,
    ///     "mutedNotifications": false,
    ///     "mutedReblogs": false,
    ///     "mutedStatuses": false,
    ///     "requested": false,
    ///     "requestedBy": false,
    ///     "userId": "7260098629943709697"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Information about relationship.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func unfollow(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService
        let followsService = request.application.services.followsService
        let timelineService = request.application.services.timelineService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let authorizationPayloadId = try request.requireUserId()
        let userNameNormalized = userName.deletingPrefix("@").uppercased()

        guard let followedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard let sourceUser = try await User.find(authorizationPayloadId, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        // We have to validate thigs for remote user (before we change something in database).
        if followedUser.isLocal == false {
            guard let _ = sourceUser.privateKey else {
                throw ActivityPubError.privateKeyNotExists(sourceUser.activityPubProfile)
            }

            guard let userInbox = followedUser.userInbox, let _ = URL(string: userInbox) else {
                throw ActivityPubError.missingUserInboxUrl(followedUser.activityPubProfile)
            }
        }

        // Delete follow from local database.
        let followId = try await followsService.unfollow(sourceId: sourceUser.requireID(), targetId: followedUser.requireID(), on: request.executionContext)

        // User doesn't follow other user.
        guard let followId else {
            return try await self.relationship(sourceId: authorizationPayloadId, targetUser: followedUser, on: request)
        }

        try await usersService.updateFollowCount(for: sourceUser.requireID(), on: request.db)
        try await usersService.updateFollowCount(for: followedUser.requireID(), on: request.db)

        // If target user is from remote server, notify remote server about unfollow (in background job).
        if followedUser.isLocal == false {
            guard let privateKey = sourceUser.privateKey else {
                throw ActivityPubError.privateKeyNotExists(sourceUser.activityPubProfile)
            }

            try await informRemote(on: request,
                                   type: .unfollow,
                                   source: sourceUser.activityPubProfile,
                                   target: followedUser.activityPubProfile,
                                   sharedInbox: followedUser.userInbox,
                                   withId: followId,
                                   privateKey: privateKey)
        }

        // We can get optional unfollow request data in the request body.
        if request.body.string?.isEmpty == false {
            do {
                // We have to try decode optional request body.
                let userMuteRequestDto = try request.content.decode(UnfollowRequestDto.self)

                // We have to delete all muted user statuses from the user timeline when the appropriate option has been selected.
                if userMuteRequestDto.removeStatusesFromTimeline == true {
                    try await timelineService.removeStatusesFromHomeTimeline(forUserId: authorizationPayloadId,
                                                                             byUserId: followedUser.requireID(),
                                                                             on: request.executionContext)
                }

                // We have to delete all muted user reblogs from the user timeline when the appropriate option has been selected.
                if userMuteRequestDto.removeReblogsFromTimeline == true {
                    try await timelineService.removeReblogsFromTimeline(forUserId: authorizationPayloadId,
                                                                        byUserId: followedUser.requireID(),
                                                                        on: request.executionContext)
                }
            } catch {
                request.logger.warning("Removing statuses from user's timeline failed. User id: \(authorizationPayloadId), follower id: \(followedUser.stringId() ?? "unknown"). Error: \(error).")
            }
        }

        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: followedUser, on: request)
    }

    /// List of followers.
    ///
    /// This endpoint returns information about followers.
    ///
    /// Optional query params:
    /// - `minId` - return only newest entities
    /// - `maxId` - return only oldest entities
    /// - `sinceId` - return latest entites since entity
    /// - `limit` - limit amount of returned entities (default: 40)
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/followers`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@lindadoe/followers" \
    /// -X GET \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "data": [
    ///         {
    ///             "account": "johndoe@example.com",
    ///             "activityPubProfile": "https://example.com/users/johndoe",
    ///             "avatarUrl": "https://example.com/cd743f07793747daa7d9aa7662b78f7a.jpeg",
    ///             "bio": "<p>This is a bio.</p>",
    ///             "bioHtml": "<p><This is a bio.</p>",
    ///             "createdAt": "2023-07-27T15:39:47.627Z",
    ///             "fields": [],
    ///             "followersCount": 1,
    ///             "followingCount": 1,
    ///             "headerUrl": "https://example.com/ab01b3185a82430788016f4072d5d81b.jpg",
    ///             "id": "7260522736489424897",
    ///             "isLocal": false,
    ///             "name": "John Doe",
    ///             "statusesCount": 0,
    ///             "updatedAt": "2024-02-09T05:12:22.711Z",
    ///             "userName": "johndoe@example.com"
    ///         }
    ///     ],
    ///     "maxId": "7317208934634969089",
    ///     "minId": "7317208934634969089"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: List of linkable users.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func followers(request: Request) async throws -> LinkableResultDto<UserDto> {
        let usersService = request.application.services.usersService
        let followsService = request.application.services.followsService

        let linkableParams = request.linkableParams()
        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let executionContext = request.executionContext
        let linkableUsers = try await followsService.follows(targetId: user.requireID(),
                                                             onlyApproved: false,
                                                             linkableParams: linkableParams,
                                                             on: executionContext)

        let userProfiles = await usersService.convertToDtos(users: linkableUsers.data, attachSensitive: false, on: executionContext)

        return LinkableResultDto(
            maxId: linkableUsers.maxId,
            minId: linkableUsers.minId,
            data: userProfiles
        )
    }

    /// List of following.
    ///
    /// This endpoint returns information about following users.
    ///
    /// Optional query params:
    /// - `minId` - return only newest entities
    /// - `maxId` - return only oldest entities
    /// - `sinceId` - return latest entites since entity
    /// - `limit` - limit amount of returned entities (default: 40)
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/following`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@lindadoe/following" \
    /// -X GET \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "data": [
    ///         {
    ///             "account": "johndoe@example.com",
    ///             "activityPubProfile": "https://example.com/users/johndoe",
    ///             "avatarUrl": "https://example.com/cd743f07793747daa7d9aa7662b78f7a.jpeg",
    ///             "bio": "<p>This is a bio.</p>",
    ///             "bioHtml": "<p><This is a bio.</p>",
    ///             "createdAt": "2023-07-27T15:39:47.627Z",
    ///             "fields": [],
    ///             "followersCount": 1,
    ///             "followingCount": 1,
    ///             "headerUrl": "https://example.com/ab01b3185a82430788016f4072d5d81b.jpg",
    ///             "id": "7260522736489424897",
    ///             "isLocal": false,
    ///             "name": "John Doe",
    ///             "statusesCount": 0,
    ///             "updatedAt": "2024-02-09T05:12:22.711Z",
    ///             "userName": "johndoe@example.com"
    ///         }
    ///     ],
    ///     "maxId": "7317208934634969089",
    ///     "minId": "7317208934634969089"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: List of linkable users.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func following(request: Request) async throws -> LinkableResultDto<UserDto> {
        let usersService = request.application.services.usersService
        let followsService = request.application.services.followsService

        let linkableParams = request.linkableParams()
        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let executionContext = request.executionContext
        let linkableUsers = try await followsService.following(sourceId: user.requireID(),
                                                               onlyApproved: false,
                                                               linkableParams: linkableParams,
                                                               on: executionContext)

        let userProfiles = await usersService.convertToDtos(users: linkableUsers.data, attachSensitive: false, on: executionContext)

        return LinkableResultDto(
            maxId: linkableUsers.maxId,
            minId: linkableUsers.minId,
            data: userProfiles
        )
    }

    /// Mute specific user.
    ///
    /// The endpoint allows you to wipe out another user.
    /// It is possible to leak statuses, reblogs and notifications.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/mute`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/mute" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example request body:**
    ///
    /// ```json
    /// {
    ///     "muteStatuses": true,
    ///     "muteReblogs": true,
    ///     "muteNotifications": true,
    ///     "muteEnd": "2024-02-28T23:00:00.000Z"
    /// }
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "followedBy": true,
    ///     "following": true,
    ///     "mutedNotifications": true,
    ///     "mutedReblogs": true,
    ///     "mutedStatuses": true,
    ///     "requested": false,
    ///     "requestedBy": false,
    ///     "userId": "7260098629943709697"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint ``UserMuteRequestDto``.
    ///
    /// - Returns: Information about relationship.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func mute(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService
        let userMutesService = request.application.services.userMutesService
        let timelineService = request.application.services.timelineService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let authorizationPayloadId = try request.requireUserId()
        let userMuteRequestDto = try request.content.decode(UserMuteRequestDto.self)
        let userNameNormalized = userName.deletingPrefix("@").uppercased()

        guard let mutedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        // We can create in the database information about new mute.
        _ = try await userMutesService.mute(
            userId: authorizationPayloadId,
            mutedUserId: mutedUser.requireID(),
            muteStatuses: userMuteRequestDto.muteStatuses,
            muteReblogs: userMuteRequestDto.muteReblogs,
            muteNotifications: userMuteRequestDto.muteNotifications,
            muteEnd: userMuteRequestDto.muteEnd,
            on: request
        )

        // We have to delete all muted user statuses from the user timeline when the appropriate option has been selected.
        if userMuteRequestDto.removeStatusesFromTimeline == true {
            try await timelineService.removeStatusesFromHomeTimeline(forUserId: authorizationPayloadId,
                                                                     byUserId: mutedUser.requireID(),
                                                                     on: request.executionContext)
        }

        // We have to delete all muted user reblogs from the user timeline when the appropriate option has been selected.
        if userMuteRequestDto.removeReblogsFromTimeline == true {
            try await timelineService.removeReblogsFromTimeline(forUserId: authorizationPayloadId,
                                                                byUserId: mutedUser.requireID(),
                                                                on: request.executionContext)
        }

        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: mutedUser, on: request)
    }

    /// Unmute specific user.
    ///
    /// The endpoint allows you to disable user muting.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/unmute`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/unmute" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "followedBy": true,
    ///     "following": false,
    ///     "mutedNotifications": false,
    ///     "mutedReblogs": false,
    ///     "mutedStatuses": false,
    ///     "requested": false,
    ///     "requestedBy": false,
    ///     "userId": "7260098629943709697"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Information about relationship.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func unmute(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService
        let userMutesService = request.application.services.userMutesService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let authorizationPayloadId = try request.requireUserId()
        let userNameNormalized = userName.deletingPrefix("@").uppercased()

        guard let unmutedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        try await userMutesService.unmute(userId: authorizationPayloadId, mutedUserId: unmutedUser.requireID(), on: request)
        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: unmutedUser, on: request)
    }

    /// Enable specific user.
    ///
    /// An endpoint to unlock a user's account.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/enable`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/enable" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func enable(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isBlocked = false
        try await user.save(on: request.db)

        return HTTPStatus.ok
    }

    /// Disable specific user.
    ///
    /// An endpoint to lock a user's account.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/disable`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/disable" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func disable(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isBlocked = true
        let trustedDevicesService = request.application.services.trustedDevicesService
        let tokensService = request.application.services.tokensService
        try await request.db.transaction { database in
            try await user.save(on: database)
            try await trustedDevicesService.revoke(for: user.requireID(), on: database)
            try await tokensService.revokeRefreshTokens(forUserId: user.requireID(), on: database)
        }

        return HTTPStatus.ok
    }

    /// Suppress specific user.
    ///
    /// An endpoint to mark a user as suppressed.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/suppress`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/suppress" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func suppress(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isSuppressed = true
        try await user.save(on: request.db)

        return HTTPStatus.ok
    }

    /// Unsuppress specific user.
    ///
    /// An endpoint to remove the suppressed marker from a user.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/unsuppress`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/unsuppress" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func unsuppress(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isSuppressed = false
        try await user.save(on: request.db)

        return HTTPStatus.ok
    }

    /// Block specific user.
    ///
    /// An endpoint to block a user's account.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/block`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/block" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example request body:**
    ///
    /// ```json
    /// {
    ///     "reason": "This is a porn account."
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func block(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService
        let followsService = request.application.services.followsService
        let timelineService = request.application.services.timelineService
        let userBlockRequestDto = try request.content.decode(UserBlockRequestDto.self)

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let blockedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let authorizationPayloadId = try request.requireUserId()
        guard let authorizationPayloadUser = try await usersService.get(id: authorizationPayloadId, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let userBlockedUser = try await UserBlockedUser.query(on: request.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$blockedUser.$id == blockedUser.requireID())
            .first()

        if userBlockedUser == nil {
            // Create a new block user if not exists.
            let newUserBlockedId = request.application.services.snowflakeService.generate()
            let newUserBlockedUser = try UserBlockedUser(id: newUserBlockedId,
                                                         userId: authorizationPayloadId,
                                                         blockedUserId: blockedUser.requireID(),
                                                         reason: userBlockRequestDto.reason)

            try await newUserBlockedUser.save(on: request.db)
        }

        // Delete follow from local database.
        let followId = try await followsService.unfollow(sourceId: authorizationPayloadId,
                                                         targetId: blockedUser.requireID(),
                                                         on: request.executionContext)

        // If user follows blocked user.
        if let followId {
            try await usersService.updateFollowCount(for: authorizationPayloadId, on: request.db)
            try await usersService.updateFollowCount(for: blockedUser.requireID(), on: request.db)

            // If target user is from remote server, notify remote server about unfollow (in background job).
            if blockedUser.isLocal == false {
                guard let privateKey = authorizationPayloadUser.privateKey else {
                    throw ActivityPubError.privateKeyNotExists(authorizationPayloadUser.activityPubProfile)
                }

                try await informRemote(on: request,
                                       type: .unfollow,
                                       source: authorizationPayloadUser.activityPubProfile,
                                       target: blockedUser.activityPubProfile,
                                       sharedInbox: blockedUser.userInbox,
                                       withId: followId,
                                       privateKey: privateKey)
            }
        }

        // We have to delete all user statuses from the user timeline.
        try await timelineService.removeStatusesFromHomeTimeline(forUserId: authorizationPayloadId,
                                                                 byUserId: blockedUser.requireID(),
                                                                 on: request.executionContext)

        // We have to delete all muted user reblogs from the user timeline.
        try await timelineService.removeReblogsFromTimeline(forUserId: authorizationPayloadId,
                                                            byUserId: blockedUser.requireID(),
                                                            on: request.executionContext)

        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: blockedUser, on: request)
    }

    /// Unblock specific user.
    ///
    /// An endpoint to unblock a user's account.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/unblock`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/unblock" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func unblock(request: Request) async throws -> RelationshipDto {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let blockedUser = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let authorizationPayloadId = try request.requireUserId()
        let userBlockedUser = try await UserBlockedUser.query(on: request.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$blockedUser.$id == blockedUser.requireID())
            .first()

        if let userBlockedUser {
            try await userBlockedUser.delete(on: request.db)
        }

        return try await self.relationship(sourceId: authorizationPayloadId, targetUser: blockedUser, on: request)
    }

    /// Mark specific user as supporter.
    ///
    /// An endpoint to mark user's account as supporter.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/supporter`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/supporter" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func supporter(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isSupporter = true
        try await user.save(on: request.db)

        return HTTPStatus.ok
    }

    /// Mark specific user as not supporter.
    ///
    /// An endpoint to mark user's account as not supporter.
    /// Moderators have access to the endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/not-supporter`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/not-supporter" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func notSupporter(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        user.isSupporter = false
        user.isSupporterFlagEnabled = false
        try await user.save(on: request.db)

        return HTTPStatus.ok
    }

    /// Connect role to the user.
    ///
    /// The endpoint allows administrator to connect user to specific role.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/connect/:roleName`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/connect/moderator" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `EntityNotFoundError.roleNotFound` if role not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    /// - Throws: `UserError.roleIsRequired` if user role not specified.
    @Sendable
    func connect(request: Request) async throws -> HTTPResponseStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        guard let roleCode = request.parameters.get("role") else {
            throw UserError.roleIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let role = try await Role.query(on: request.db)
            .filter(\.$code == roleCode)
            .first()

        guard let role = role else {
            throw EntityNotFoundError.roleNotFound
        }

        let userRoleId = request.application.services.snowflakeService.generate()
        let userRole = try UserRole(id: userRoleId, userId: user.requireID(), roleId: role.requireID())
        let tokensService = request.application.services.tokensService
        try await request.db.transaction { database in
            try await tokensService.lockUser(userId: user.requireID(), on: database)
            guard try await user.$roles.isAttached(to: role, on: database) == false else {
                return
            }

            try await tokensService.revokeRefreshTokens(forUserId: user.requireID(), on: database)
            try await userRole.save(on: database)
        }

        return HTTPStatus.ok
    }

    /// Disconnects role and user.
    ///
    /// The endpoint allows administrator to disconnects user to specific role.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/disconnect/:roleName`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/disconnect/moderator" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `EntityNotFoundError.roleNotFound` if role not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    /// - Throws: `UserError.roleIsRequired` if user role not specified.
    @Sendable
    func disconnect(request: Request) async throws -> HTTPResponseStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        guard let roleCode = request.parameters.get("role") else {
            throw UserError.roleIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let role = try await Role.query(on: request.db)
            .filter(\.$code == roleCode)
            .first()

        guard let role = role else {
            throw EntityNotFoundError.roleNotFound
        }

        let tokensService = request.application.services.tokensService
        try await request.db.transaction { database in
            try await tokensService.lockUser(userId: user.requireID(), on: database)
            guard try await user.$roles.isAttached(to: role, on: database) else {
                return
            }

            try await tokensService.revokeRefreshTokens(forUserId: user.requireID(), on: database)
            try await user.$roles.detach(role, on: database)
        }

        return HTTPStatus.ok
    }

    /// Approve user.
    ///
    /// If registration that requires acceptance is enabled this endpoint
    /// allows you to accept such a request.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/approve`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/approve" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func approve(request: Request) async throws -> HTTPResponseStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        if user.isApproved == false {
            user.isApproved = true
            try await user.save(on: request.db)
        }

        // Send email about account approve.
        let emailsService = request.application.services.emailsService
        try await emailsService.dispatchApproveAccountEmail(user: user, on: request)

        return HTTPStatus.ok
    }

    /// Reject user.
    ///
    /// If registration that requires acceptance is enabled this endpoint
    /// allows you to reject such a request.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/reject`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/reject" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userAlreadyApproved` if user account is already apporoved.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func reject(request: Request) async throws -> HTTPResponseStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard user.isApproved == false else {
            throw UserError.userAlreadyApproved
        }

        // Here we can delete user completly from database (since he didn't add anything to database).
        try await usersService.delete(user: user, force: true, on: request.db)

        // Send email about account reject.
        let emailsService = request.application.services.emailsService
        try await emailsService.dispatchRejectAccountEmail(user: user, on: request)

        return HTTPStatus.ok
    }

    /// Refresh user data.
    ///
    /// Thanks to this endpoint we can force to refresh user data from
    /// remote server. Only remote users can be refreshed.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/refresh`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/refresh" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status code.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func refresh(request: Request) async throws -> HTTPResponseStatus {
        let usersService = request.application.services.usersService
        let activityPubDownloadUserService = request.application.services.activityPubDownloadUserService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard !user.isLocal else {
            return HTTPStatus.ok
        }

        _ = try? await activityPubDownloadUserService.downloadIfNeeded(activityPubProfile: user.activityPubProfile, on: request.executionContext)
        return HTTPStatus.ok
    }

    /// Exposing list of statuses.
    ///
    /// An endpoint that returns a list of statuses added to the system by a given user.
    ///
    /// Optional query params:
    /// - `minId` - return only newest entities
    /// - `maxId` - return only oldest entities
    /// - `sinceId` - return latest entites since entity
    /// - `limit` - limit amount of returned entities (default: 40)
    /// - `onlyPinned` - return only statuses pinned on user profile
    ///
    /// > Important: Endpoint URL: `/api/v1/users/@johndoe/statuses`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/statuses" \
    /// -X GET \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "data": [
    ///         {
    ///             "application": "Vernissage 1.0.0-alpha1",
    ///             "attachments": [
    ///                 {
    ///                     "blurhash": "U5C?r]~q00xu9F-;WBIU009F~q%M-;ayj[xu",
    ///                     "description": "Image",
    ///                     "id": "7333853122610388993",
    ///                     "license": {
    ///                         "code": "CC BY-SA",
    ///                         "id": "7310942225159069697",
    ///                         "name": "Attribution-ShareAlike",
    ///                         "url": "https://creativecommons.org/licenses/by-sa/4.0/"
    ///                     },
    ///                     "location": {
    ///                         "country": {
    ///                             "code": "PL",
    ///                             "id": "7257110629787191297",
    ///                             "name": "Poland"
    ///                         },
    ///                         "id": "7257110934739898369",
    ///                         "latitude": "51,1",
    ///                         "longitude": "17,03333",
    ///                         "name": "Wrocław"
    ///                     },
    ///                     "metadata": {
    ///                         "exif": {
    ///                             "createDate": "2022-10-20T14:24:51.037+02:00",
    ///                             "exposureTime": "1/500",
    ///                             "fNumber": "f/8",
    ///                             "focalLenIn35mmFilm": "85",
    ///                             "lens": "Zeiss Batis 1.8/85",
    ///                             "make": "SONY",
    ///                             "model": "ILCE-7M4",
    ///                             "photographicSensitivity": "100"
    ///                         }
    ///                     },
    ///                     "originalFile": {
    ///                         "aspect": 1.4998169168802635,
    ///                         "height": 2731,
    ///                         "url": "https://example.com/088207bf34c749b0ab0eb95c98cc1dbf.jpg",
    ///                         "width": 4096
    ///                     },
    ///                     "smallFile": {
    ///                         "aspect": 1.5009380863039399,
    ///                         "height": 533,
    ///                         "url": "https://example.com/4aff6ec34865483ab2e6b3b145826e46.jpg",
    ///                         "width": 800
    ///                     }
    ///                 }
    ///             ],
    ///             "bookmarked": false,
    ///             "commentsDisabled": false,
    ///             "contentWarning": "This photo contains nudity.",
    ///             "createdAt": "2024-02-10T06:16:39.852Z",
    ///             "favourited": false,
    ///             "favouritesCount": 0,
    ///             "featured": false,
    ///             "id": "7333853122610761729",
    ///             "isLocal": true,
    ///             "note": "Status text",
    ///             "noteHtml": "<p>Status text</p>",
    ///             "reblogged": false,
    ///             "reblogsCount": 0,
    ///             "repliesCount": 0,
    ///             "sensitive": true,
    ///             "tags": [],
    ///             "updatedAt": "2024-02-10T06:16:39.852Z",
    ///             "user": { ... },
    ///             "visibility": "public"
    ///         }
    ///     ],
    ///     "maxId": "7333853122610761729",
    ///     "minId": "7333853122610761729"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: List of linkable statuses.
    ///
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    @Sendable
    func statuses(request: Request) async throws -> LinkableResultDto<StatusDto> {
        let statusesService = request.application.services.statusesService
        let usersService = request.application.services.usersService

        let linkableParams = request.linkableParams()
        let authorizationPayloadId = request.userId
        let onlyPinned: Bool = request.query["onlyPinned"] ?? false

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard let userId = try? user.requireID() else {
            throw EntityNotFoundError.userNotFound
        }

        if authorizationPayloadId == userId {
            // Own profiles include public, quiet public and followers-only statuses.
            let linkableStatuses = try await usersService.ownStatuses(for: userId,
                                                                      linkableParams: linkableParams,
                                                                      onlyPinned: onlyPinned,
                                                                      on: request.executionContext)
            let statusDtos = await statusesService.convertToDtos(statuses: linkableStatuses.data, on: request.executionContext)

            return LinkableResultDto(
                maxId: linkableStatuses.maxId,
                minId: linkableStatuses.minId,
                data: statusDtos
            )
        } else {
            // For profiles other users we have to show only public statuses.
            let linkableStatuses = try await usersService.publicStatuses(for: userId,
                                                                         linkableParams: linkableParams,
                                                                         onlyPinned: onlyPinned,
                                                                         on: request.executionContext)
            let statusDtos = await statusesService.convertToDtos(statuses: linkableStatuses.data, on: request.executionContext)

            return LinkableResultDto(
                maxId: linkableStatuses.maxId,
                minId: linkableStatuses.minId,
                data: statusDtos
            )
        }
    }

    /// Feature specific user.
    ///
    /// This endpoint is used to add the user to a special list of featured users.
    /// Only moderators and administrators have access to this endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/feature`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/feature" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "account": "johndoe@example.com",
    ///     "activityPubProfile": "https://example.com/users/johndoe",
    ///     "avatarUrl": "https://example.com/cd743f07793747daa7d9aa7662b78f7a.jpeg",
    ///     "bio": "<p>This is a bio.</p>",
    ///     "bioHtml": "<p><This is a bio.</p>",
    ///     "createdAt": "2023-07-27T15:39:47.627Z",
    ///     "fields": [],
    ///     "followersCount": 1,
    ///     "followingCount": 1,
    ///     "headerUrl": "https://example.com/ab01b3185a82430788016f4072d5d81b.jpg",
    ///     "id": "7260522736489424897",
    ///     "isLocal": false,
    ///     "name": "John Doe",
    ///     "statusesCount": 0,
    ///     "updatedAt": "2024-02-09T05:12:22.711Z",
    ///     "userName": "johndoe@example.com"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Information about featured user.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func feature(request: Request) async throws -> UserDto {
        let usersService = request.application.services.usersService
        let authorizationPayloadId = try request.requireUserId()

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard let userId = try? user.requireID() else {
            throw EntityNotFoundError.userNotFound
        }

        guard let _ = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        if try await FeaturedUser.query(on: request.db)
            .filter(\.$featuredUser.$id == userId)
            .first() == nil {
            let id = request.application.services.snowflakeService.generate()
            let featuredUser = FeaturedUser(id: id, featuredUserId: userId, userId: authorizationPayloadId)
            try await featuredUser.save(on: request.db)
        }

        // Prepare and return user.
        let userFromDatabaseAfterFeature = try await usersService.get(id: userId, on: request.db)
        guard let userFromDatabaseAfterFeature else {
            throw EntityNotFoundError.statusNotFound
        }

        let userProfile = await usersService.convertToDto(user: userFromDatabaseAfterFeature,
                                                          flexiFields: userFromDatabaseAfterFeature.flexiFields,
                                                          roles: nil,
                                                          attachSensitive: false,
                                                          attachFeatured: true,
                                                          on: request.executionContext)
        return userProfile
    }

    /// Unfeature specific user.
    ///
    /// This endpoint is used to delete  the user from a special list of featured users.
    /// Only moderators and administrators have access to this endpoint.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/unfeature`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/@johndoe/unfeature" \
    /// -X POST \
    /// -H "Content-Type: application/json" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]" \
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "account": "johndoe@example.com",
    ///     "activityPubProfile": "https://example.com/users/johndoe",
    ///     "avatarUrl": "https://example.com/cd743f07793747daa7d9aa7662b78f7a.jpeg",
    ///     "bio": "<p>This is a bio.</p>",
    ///     "bioHtml": "<p><This is a bio.</p>",
    ///     "createdAt": "2023-07-27T15:39:47.627Z",
    ///     "fields": [],
    ///     "followersCount": 1,
    ///     "followingCount": 1,
    ///     "headerUrl": "https://example.com/ab01b3185a82430788016f4072d5d81b.jpg",
    ///     "id": "7260522736489424897",
    ///     "isLocal": false,
    ///     "name": "John Doe",
    ///     "statusesCount": 0,
    ///     "updatedAt": "2024-02-09T05:12:22.711Z",
    ///     "userName": "johndoe@example.com"
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: Information about status.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    @Sendable
    func unfeature(request: Request) async throws -> UserDto {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard let userId = try? user.requireID() else {
            throw EntityNotFoundError.userNotFound
        }

        guard let _ = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        if let featureUser = try await FeaturedUser.query(on: request.db)
            .filter(\.$featuredUser.$id == userId)
            .first() {
            try await featureUser.delete(on: request.db)
        }

        // Prepare and return user.
        let userFromDatabaseAfterFeature = try await usersService.get(id: userId, on: request.db)
        guard let userFromDatabaseAfterFeature else {
            throw EntityNotFoundError.statusNotFound
        }

        let userProfile = await usersService.convertToDto(user: userFromDatabaseAfterFeature,
                                                          flexiFields: userFromDatabaseAfterFeature.flexiFields,
                                                          roles: nil,
                                                          attachSensitive: false,
                                                          attachFeatured: true,
                                                          on: request.executionContext)
        return userProfile
    }

    /// Disable two factor token authorization (TOTP).
    ///
    /// Administrators and moderators can disable OTP when user doesn't have their codes.
    ///
    /// > Important: Endpoint URL: `/api/v1/users/:userName/disable-2fa
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl "https://example.com/api/v1/users/:userName/disable-2fa" \
    /// -H "Authorization: Bearer [ACCESS_TOKEN]"
    /// -X POST
    /// ```
    ///
    /// - Parameters:
    ///   - request: The Vapor request to the endpoint.
    ///
    /// - Returns: HTTP status.
    ///
    /// - Throws: `EntityNotFoundError.userNotFound` if user not exists.
    /// - Throws: `UserError.userNameIsRequired` if user name not specified.
    /// - Throws: `EntityNotFoundError.twoFactorTokenNotFound` if two factor token not found.
    @Sendable
    func disableTwoFactorAuthentication(request: Request) async throws -> HTTPStatus {
        let usersService = request.application.services.usersService

        guard let userName = request.parameters.get("name") else {
            throw UserError.userNameIsRequired
        }

        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        guard let userId = try? user.requireID() else {
            throw EntityNotFoundError.userNotFound
        }

        guard let _ = try await usersService.get(userName: userNameNormalized, on: request.db) else {
            throw EntityNotFoundError.userNotFound
        }

        let twoFactorTokensService = request.application.services.twoFactorTokensService
        guard let twoFactorToken = try await twoFactorTokensService.find(for: userId, on: request.db) else {
            throw EntityNotFoundError.twoFactorTokenNotFound
        }

        let trustedDevicesService = request.application.services.trustedDevicesService
        let tokensService = request.application.services.tokensService
        try await request.db.transaction { database in
            user.twoFactorEnabled = false

            try await user.save(on: database)
            try await twoFactorToken.delete(on: database)
            try await trustedDevicesService.revoke(for: userId, on: database)
            try await tokensService.revokeRefreshTokens(forUserId: userId, on: database)
        }

        return HTTPStatus.ok
    }

    private func relationship(sourceId: Int64, targetUser: User, on request: Request) async throws -> RelationshipDto {
        let targetUserId = try targetUser.requireID()
        let relationshipsService = request.application.services.relationshipsService
        let relationships = try await relationshipsService.relationships(userId: sourceId, relatedUserIds: [targetUserId], on: request.db)

        return relationships.first ?? RelationshipDto(
            userId: "\(targetUserId)",
            following: false,
            followedBy: false,
            requested: false,
            requestedBy: false,
            blocked: false,
            mutedStatuses: false,
            mutedReblogs: false,
            mutedNotifications: false
        )
    }

    private func informRemote(on request: Request,
                              type: ActivityPubFollowRequestDto.FollowRequestType,
                              source: String,
                              target: String,
                              sharedInbox: String?,
                              withId id: Int64,
                              privateKey: String) async throws {
        guard let sharedInbox, let sharedInboxUrl = URL(string: sharedInbox) else {
            return
        }

        let activityPubFollowRequestDto = ActivityPubFollowRequestDto(type: type,
                                                                      source: source,
                                                                      target: target,
                                                                      sharedInbox: sharedInboxUrl,
                                                                      id: id,
                                                                      privateKey: privateKey)

        try await request
            .queues(.apFollowRequester)
            .dispatch(ActivityPubFollowRequesterJob.self, activityPubFollowRequestDto)
    }
}
