//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import Fluent
import ActivityPubKit
import FluentSQL
import RegexBuilder
import Queues

extension Application.Services {
    struct UsersServiceKey: StorageKey {
        typealias Value = UsersServiceType
    }

    var usersService: UsersServiceType {
        get {
            self.application.storage[UsersServiceKey.self] ?? UsersService(trustedDevicesService: self.trustedDevicesService,
                                                                            tokensService: self.tokensService)
        }
        nonmutating set {
            self.application.storage[UsersServiceKey.self] = newValue
        }
    }
}

@_documentation(visibility: private)
protocol UsersServiceType: Sendable {
    /// Returns the count of local users optionally filtered by last login date.
    /// - Parameters:
    ///   - sinceLastLoginDate: Optional date to filter users last logged in since.
    ///   - database: Database to perform the query on.
    /// - Returns: Number of users matching criteria.
    /// - Throws: Database errors.
    func count(sinceLastLoginDate: Date?, on database: Database) async throws -> Int

    /// Retrieves a user by their Id.
    /// - Parameters:
    ///   - id: User Id.
    ///   - database: Database to perform the query on.
    /// - Returns: ``User`` object or nil if not found.
    /// - Throws: Database errors.
    func get(id: Int64, on database: Database) async throws -> User?

    /// Retrieves a user by their user name.
    /// - Parameters:
    ///   - userName: User name to search.
    ///   - database: Database to perform the query on.
    /// - Returns: ``User`` object or nil if not found.
    /// - Throws: Database errors.
    func get(userName: String, on database: Database) async throws -> User?

    /// Retrieves a user by their account string (user name and full domain).
    /// - Parameters:
    ///   - account: Account string to search.
    ///   - database: Database to perform the query on.
    /// - Returns: ``User`` object or nil if not found.
    /// - Throws: Database errors.
    func get(account: String, on database: Database) async throws -> User?

    /// Retrieves a user by their ActivityPub profile URL.
    /// - Parameters:
    ///   - activityPubProfile: ActivityPub profile string.
    ///   - database: Database to perform the query on.
    /// - Returns: ``User`` object or nil if not found.
    /// - Throws: Database errors.
    func get(activityPubProfile: String, on database: Database) async throws -> User?

    /// Retrieves a local user by either their public profile URL or ActivityPub profile URL.
    /// - Parameters:
    ///   - webfingerUrl: Profile URL supplied as a WebFinger resource.
    ///   - database: Database to perform the query on.
    /// - Returns: ``User`` object or nil if not found.
    /// - Throws: Database errors.
    func get(webfingerUrl: String, on database: Database) async throws -> User?

    /// Returns all users with moderator or administrator roles.
    /// - Parameter database: Database to perform the query on.
    /// - Returns: Array of users with moderator privileges.
    /// - Throws: Database errors.
    func administratorActorIds(on database: Database) async throws -> [String]

    func getModerators(on database: Database) async throws -> [User]

    /// Returns the default system user if set.
    /// - Parameter database: Database to perform the query on.
    /// - Returns: Default system user or nil if not configured.
    /// - Throws: Database errors.
    func getDefaultSystemUser(on database: Database) async throws -> User?

    /// Constructs a `PersonDto` for a given user.
    /// - Parameters:
    ///   - user: User entity.
    ///   - context: Execution context with database and application.
    /// - Returns: `PersonDto` representation of the user.
    /// - Throws: Database or network errors.
    func getPersonDto(for user: User, on context: ExecutionContext) async throws -> PersonDto

    /// Converts a ``User`` entity to a ``UserDto``.
    /// - Parameters:
    ///   - user: The user entity.
    ///   - flexiFields: Optional flexi-fields related to the user.
    ///   - roles: Optional roles related to the user.
    ///   - attachSensitive: Whether to include sensitive fields.
    ///   - attachFeatured: Whether to include featured status.
    ///   - context: Execution context.
    /// - Returns: ``UserDto`` representation.
    func convertToDto(user: User, flexiFields: [FlexiField]?, roles: [Role]?, attachSensitive: Bool, attachFeatured: Bool, on context: ExecutionContext) async -> UserDto

    /// Converts multiple ``User`` entities to UserDtos.
    /// - Parameters:
    ///   - users: Array of user entities.
    ///   - attachSensitive: Whether to include sensitive fields.
    ///   - context: Execution context.
    /// - Returns: Array of ``UserDto``.
    func convertToDtos(users: [User], attachSensitive: Bool, on context: ExecutionContext) async -> [UserDto]

    /// Authenticates a user by username/email and password.
    /// - Parameters:
    ///   - userNameOrEmail: Username or email.
    ///   - password: Password string.
    ///   - rememberDevice: Whether to remember the device after verifying a TOTP code.
    ///   - request: Incoming request context.
    /// - Returns: The authenticated user and any newly issued trusted device token.
    /// - Throws: Authentication or database errors.
    func login(userNameOrEmail: String, password: String, rememberDevice: Bool, on request: Request) async throws -> (User, TrustedDeviceToken?)

    /// Verifies whether provided password matches stored password for user.
    /// - Parameters:
    ///   - userName: User name.
    ///   - password: Password string.
    ///   - database: Database to perform the query on.
    /// - Returns: `true` when password is valid for the user; otherwise `false`.
    /// - Throws: Database errors or password corruption error.
    func verifyPassword(userName: String, password: String, on database: Database) async throws -> Bool

    /// Authenticates a user using an authentication token.
    /// - Parameters:
    ///   - authenticateToken: Authentication token.
    ///   - request: Incoming request context.
    /// - Returns: Authenticated ``User``.
    /// - Throws: Authentication or database errors.
    func login(authenticateToken: String, on request: Request) async throws -> User

    /// Initiates forgot password procedure.
    /// - Parameters:
    ///   - email: User's email.
    ///   - request: Incoming request context.
    /// - Returns: ``User`` entity.
    /// - Throws: Database or validation errors.
    func forgotPassword(email: String, on request: Request) async throws -> User

    /// Confirms forgot password with a token and sets new password.
    /// - Parameters:
    ///   - forgotPasswordGuid: Reset token.
    ///   - password: New password.
    ///   - request: Incoming request context.
    /// - Throws: Validation or database errors.
    func confirmForgotPassword(forgotPasswordGuid: String, password: String, on request: Request) async throws

    /// Changes user's password after validating current password.
    /// - Parameters:
    ///   - userId: User identifier.
    ///   - currentPassword: Current password.
    ///   - newPassword: New password.
    ///   - request: Incoming request context.
    /// - Throws: Validation or database errors.
    func changePassword(userId: Int64, currentPassword: String, newPassword: String, on request: Request) async throws

    /// Changes user's email and resets email confirmation.
    /// - Parameters:
    ///   - userId: User identifier.
    ///   - email: New email address.
    ///   - request: Incoming request context.
    /// - Throws: Database errors.
    func changeEmail(userId: Int64, email: String, on request: Request) async throws

    /// Confirms user's email with a confirmation token.
    /// - Parameters:
    ///   - userId: User identifier.
    ///   - confirmationGuid: Email confirmation token.
    ///   - request: Incoming request context.
    /// - Throws: Validation or database errors.
    func confirmEmail(userId: Int64, confirmationGuid: String, on request: Request) async throws

    /// Checks if a username is already taken.
    /// - Parameters:
    ///   - userName: Username to check.
    ///   - request: Incoming request context.
    /// - Returns: True if username is taken.
    /// - Throws: Database errors.
    func isUserNameTaken(userName: String, on request: Request) async throws -> Bool

    /// Checks if an email is connected to a user.
    /// - Parameters:
    ///   - email: Email to check.
    ///   - request: Incoming request context.
    /// - Returns: True if email is connected.
    /// - Throws: Database errors.
    func isEmailConnected(email: String, on request: Request) async throws -> Bool

    /// Determines if the signed-in user matches the given username.
    /// - Parameters:
    ///   - userName: Username to compare.
    ///   - request: Incoming request context.
    /// - Returns: True if signed-in user matches.
    func isSignedInUser(userName: String, on request: Request) -> Bool

    /// Validates username availability.
    /// - Parameters:
    ///   - userName: Username to validate.
    ///   - request: Incoming request context.
    /// - Throws: Validation errors if username is taken.
    func validateUserName(userName: String, on request: Request) async throws

    /// Validates email availability and domain.
    /// - Parameters:
    ///   - email: Email to validate.
    ///   - request: Incoming request context.
    /// - Throws: Validation errors if email is connected or domain disallowed.
    func validateEmail(email: String?, on request: Request) async throws

    /// Updates user entity from ``UserDto``.
    /// - Parameters:
    ///   - userDto: Data transfer object with user info.
    ///   - userNameNormalized: Normalized username.
    ///   - context: Execution context.
    /// - Returns: Updated ``User`` entity.
    /// - Throws: Database errors.
    func updateUser(userDto: UserDto, userNameNormalized: String, on context: ExecutionContext) async throws -> User

    /// Updates user entity based on a `PersonDto`.
    /// - Parameters:
    ///   - user: ``User`` entity to update.
    ///   - person: Person data transfer object.
    ///   - avatarFileName: Optional avatar file name.
    ///   - headerFileName: Optional header file name.
    ///   - context: Execution context.
    /// - Returns: Updated ``User`` entity.
    /// - Throws: Validation or database errors.
    func update(user: User, basedOn person: PersonDto, withAvatarFileName avatarFileName: String?, withHeaderFileName headerFileName: String?, on context: ExecutionContext) async throws -> User

    /// Downloads profile avatar image from a `PersonDto` and stores it in local storage.
    /// - Parameters:
    ///   - personProfile: Remote profile data.
    ///   - context: Execution context.
    /// - Returns: Stored avatar file name or `nil` when not available.
    func downloadProfileImage(personProfile: PersonDto, on context: ExecutionContext) async -> String?

    /// Downloads profile header image from a `PersonDto` and stores it in local storage.
    /// - Parameters:
    ///   - personProfile: Remote profile data.
    ///   - context: Execution context.
    /// - Returns: Stored header file name or `nil` when not available.
    func downloadHeaderImage(personProfile: PersonDto, on context: ExecutionContext) async -> String?

    /// Creates a new user based on a `PersonDto`.
    /// - Parameters:
    ///   - person: Person data transfer object.
    ///   - avatarFileName: Optional avatar file name.
    ///   - headerFileName: Optional header file name.
    ///   - context: Execution context.
    /// - Returns: Created ``User`` entity.
    /// - Throws: Validation or database errors.
    func create(basedOn person: PersonDto, withAvatarFileName avatarFileName: String?, withHeaderFileName headerFileName: String?, on context: ExecutionContext) async throws -> User

    /// Deletes a user, optionally force deleting.
    /// - Parameters:
    ///   - user: ``User`` entity to delete.
    ///   - force: Force deletion flag.
    ///   - database: Database context.
    /// - Throws: Database errors.
    func delete(user: User, force: Bool, on database: Database) async throws

    /// Deletes a local user and associated data asynchronously.
    /// - Parameters:
    ///   - localUser: User entity representing local user.
    ///   - context: Queue context for async operations.
    /// - Throws: Database errors.
    func delete(localUser: User, on context: QueueContext) async throws

    /// Deletes a remote user and associated data.
    /// - Parameters:
    ///   - remoteUser: User entity representing remote user.
    ///   - context: Execution context.
    /// - Throws: Database errors.
    func delete(remoteUser: User, on context: ExecutionContext) async throws

    /// Creates a Gravatar hash from an email.
    /// - Parameter email: Email address.
    /// - Returns: MD5 hash string.
    func createGravatarHash(from email: String) -> String

    /// Updates the user's follower count (`followersCount`) and following count (`followingCount`) in the database.
    /// - Parameters:
    ///   - userId: The identifier of the user whose counters should be updated.
    ///   - database: Database context.
    /// - Throws: Errors that occur while executing the SQL query.
    func updateFollowCount(for userId: Int64, on database: Database) async throws

    /// Returns statuses owned by a user with paging and filtering.
    /// - Parameters:
    ///   - userId: User identifier.
    ///   - linkableParams: Paging and filtering parameters.
    ///   - onlyPinned: When `true`, only statuses with `pinnedAt` set are returned.
    ///   - context: Execution context.
    /// - Returns: ``LinkableResult`` with ``Status`` objects.
    /// - Throws: Database errors.
    func ownStatuses(for userId: Int64, linkableParams: LinkableParams, onlyPinned: Bool, on context: ExecutionContext) async throws -> LinkableResult<Status>

    /// Returns public statuses of a user with paging and filtering.
    /// - Parameters:
    ///   - userId: User identifier.
    ///   - linkableParams: Paging and filtering parameters.
    ///   - onlyPinned: When `true`, only statuses with `pinnedAt` set are returned.
    ///   - context: Execution context.
    /// - Returns: ``LinkableResult`` with ``Status`` objects.
    /// - Throws: Database errors.
    func publicStatuses(for userId: Int64, linkableParams: LinkableParams, onlyPinned: Bool, on context: ExecutionContext) async throws -> LinkableResult<Status>
}

/// A service for managing users.
final class UsersService: UsersServiceType {
    private let trustedDevicesService: TrustedDevicesServiceType
    private let tokensService: TokensServiceType

    init(trustedDevicesService: TrustedDevicesServiceType, tokensService: TokensServiceType) {
        self.trustedDevicesService = trustedDevicesService
        self.tokensService = tokensService
    }

    func count(sinceLastLoginDate: Date?, on database: Database) async throws -> Int {
        var query = User.query(on: database)
            .filter(\.$isLocal == true)

        if let sinceLastLoginDate {
            query = query.filter(\.$lastLoginDate >= sinceLastLoginDate)
        }

        return try await query.count()
    }

    func get(id: Int64, on database: Database) async throws -> User? {
        return try await User.query(on: database)
            .filter(\.$id == id)
            .with(\.$flexiFields)
            .with(\.$roles)
            .first()
    }

    func get(userName: String, on database: Database) async throws -> User? {
        let userNameNormalized = userName.uppercased()
        return try await User.query(on: database)
            .group(.or) { queryGroup in
                queryGroup.filter(\.$userNameNormalized == userNameNormalized)
                queryGroup.filter(\.$accountNormalized == userNameNormalized)
            }
            .with(\.$flexiFields)
            .with(\.$roles)
            .first()
    }

    func get(account: String, on database: Database) async throws -> User? {
        let accountNormalized = account.uppercased()
        return try await User.query(on: database)
            .filter(\.$accountNormalized == accountNormalized)
            .with(\.$flexiFields)
            .with(\.$roles)
            .first()
    }

    func get(activityPubProfile: String, on database: Database) async throws -> User? {
        let activityPubProfileNormalized = activityPubProfile.uppercased()
        return try await User.query(on: database)
            .filter(\.$activityPubProfileNormalized == activityPubProfileNormalized)
            .with(\.$flexiFields)
            .with(\.$roles)
            .first()
    }

    func get(webfingerUrl: String, on database: Database) async throws -> User? {
        if let user = try await self.get(activityPubProfile: webfingerUrl, on: database), user.isLocal {
            return user
        }

        return try await User.query(on: database)
            .filter(\.$url == webfingerUrl)
            .filter(\.$isLocal == true)
            .with(\.$flexiFields)
            .with(\.$roles)
            .first()
    }

    func administratorActorIds(on database: Database) async throws -> [String] {
        try await User.query(on: database)
            .join(UserRole.self, on: \User.$id == \UserRole.$user.$id)
            .join(Role.self, on: \UserRole.$role.$id == \Role.$id)
            .filter(Role.self, \.$code == Role.administrator)
            .filter(\.$isLocal == true)
            .filter(\.$isBlocked == false)
            .unique()
            .sort(\.$activityPubProfile)
            .all(\.$activityPubProfile)
    }

    func getModerators(on database: Database) async throws -> [User] {
        let moderators = try await User.query(on: database)
            .join(UserRole.self, on: \User.$id == \UserRole.$user.$id)
            .join(Role.self, on: \UserRole.$role.$id == \Role.$id)
            .group(.or) { queryGroup in
                queryGroup.filter(Role.self, \.$code == Role.administrator)
                queryGroup.filter(Role.self, \.$code == Role.moderator)
            }
            .unique()
            .all()

        return moderators.uniqued { user in user.id }
    }

    func getPersonDto(for user: User, on context: ExecutionContext) async throws -> PersonDto {
        let applicationSettings = context.application.settings.cached
        let baseAddress = applicationSettings?.baseAddress ?? ""
        let flexiFields = try await user.$flexiFields.get(on: context.db)
        let hashtags = try await user.$hashtags.get(on: context.db)
        let aliases = try await user.$aliases.get(on: context.db)
        let published: String? = user.isLocal ? user.createdAt?.toISO8601String() : user.publishedAt?.toISO8601String()

        let movedToActivityPubProfile = try await user.$movedTo.get(on: context.db)?.activityPubProfile

        let personDto = PersonDto(id: user.activityPubProfile,
                                  following: "\(user.activityPubProfile)/following",
                                  followers: "\(user.activityPubProfile)/followers",
                                  inbox: "\(user.activityPubProfile)/inbox",
                                  outbox: "\(user.activityPubProfile)/outbox",
                                  preferredUsername: user.userName,
                                  name: user.name ?? user.userName,
                                  summary: user.bio ?? "",
                                  url: user.url ?? "\(baseAddress)/@\(user.userName)",
                                  alsoKnownAs: aliases.count > 0 ? aliases.map({ $0.activityPubProfile }) : nil,
                                  movedTo: movedToActivityPubProfile,
                                  manuallyApprovesFollowers: user.manuallyApprovesFollowers,
                                  published: published,
                                  publicKey: PersonPublicKeyDto(id: "\(user.activityPubProfile)#main-key",
                                                                owner: user.activityPubProfile,
                                                                publicKeyPem: user.publicKey ?? ""),
                                  icon: self.getPersonImage(for: user.avatarFileName, on: context),
                                  image: self.getPersonImage(for: user.headerFileName, on: context),
                                  endpoints: PersonEndpointsDto(sharedInbox: "\(baseAddress)/shared/inbox"),
                                  attachment: flexiFields.map({ PersonAttachmentDto(name: $0.key ?? "",
                                                                                    value: $0.htmlValue(baseAddress: baseAddress)) }),
                                  tag: hashtags.map({ PersonHashtagDto(type: .hashtag, name: $0.hashtag, href: "\(baseAddress)/tags/\($0.hashtag)") }),
                                  featured: "\(user.activityPubProfile)/featured"
        )

        return personDto
    }

    func convertToDto(user: User,
                      flexiFields: [FlexiField]?,
                      roles: [Role]?,
                      attachSensitive: Bool,
                      attachFeatured: Bool,
                      on context: ExecutionContext) async -> UserDto {
        let isFeatured = attachFeatured ? (try? await self.userIsFeatured(userId: user.requireID(), on: context)) : nil

        let userProfile = await self.getUserProfile(user: user,
                                                    flexiFields: flexiFields,
                                                    roles: roles,
                                                    attachSensitive: attachSensitive,
                                                    isFeatured: isFeatured,
                                                    on: context)
        return userProfile
    }

    func convertToDtos(users: [User], attachSensitive: Bool, on context: ExecutionContext) async -> [UserDto] {
        let userIds = users.compactMap { $0.id }
        let featuredUsers = try? await self.usersAreFeatured(userIds: userIds, on: context)

        let userDtos = await users.asyncMap { user in
            let userProfile = await self.getUserProfile(user: user,
                                                        flexiFields: user.flexiFields,
                                                        roles: user.roles,
                                                        attachSensitive: attachSensitive,
                                                        isFeatured: featuredUsers?.contains(where: { $0 == user.id }) ?? false,
                                                        on: context)
            return userProfile
        }

        return userDtos
    }

    func login(userNameOrEmail: String, password: String, rememberDevice: Bool, on request: Request) async throws -> (User, TrustedDeviceToken?) {

        let failedLoginsService = request.application.services.failedLoginsService
        let loginAttempsExceeded = try await failedLoginsService.loginAttemptsExceeded(userName: userNameOrEmail, on: request)

        guard loginAttempsExceeded == false else {
            throw LoginError.loginAttemptsExceeded
        }

        let userNameOrEmailNormalized = userNameOrEmail.uppercased()
        let userFromDb = try await User.query(on: request.db).group(.or) { userNameGroup in
            userNameGroup.filter(\.$userNameNormalized == userNameOrEmailNormalized)
            userNameGroup.filter(\.$emailNormalized == userNameOrEmailNormalized)
        }.first()

        guard let user = userFromDb else {
            try await failedLoginsService.saveFailedLoginAttempt(userName: userNameOrEmail, on: request)
            throw LoginError.invalidLoginCredentials
        }

        guard let salt = user.salt else {
            throw LoginError.saltCorrupted
        }

        let passwordHash = try Password.hash(password, withSalt: salt)

        if user.password != passwordHash {
            try await failedLoginsService.saveFailedLoginAttempt(userName: userNameOrEmail, on: request)
            throw LoginError.invalidLoginCredentials
        }

        let userId = try user.requireID()

        return try await request.db.transaction { database in
            // Serialize device issuance with account changes that revoke device tokens.
            user.lastLoginDate = Date()
            try await user.update(on: database)

            // Recheck the account after acquiring the write lock.
            guard let currentUser = try await User.find(userId, on: database), currentUser.password == passwordHash else {
                throw LoginError.invalidLoginCredentials
            }

            if currentUser.isBlocked {
                throw LoginError.userAccountIsBlocked
            }

            if !currentUser.isApproved {
                throw LoginError.userAccountIsNotApproved
            }

            guard currentUser.twoFactorEnabled else {
                return (currentUser, nil)
            }

            // A valid remembered device permits login without a fresh TOTP code.
            let deviceToken = request.cookies[Constants.isMachineTrustedName]?.string
            let twoFactorCode = request.headers.first(name: Constants.twoFactorTokenHeader)
            let renewingDeviceTrust = rememberDevice && twoFactorCode?.isEmpty == false

            let isTrustedDevice = if let deviceToken {
                try await self.trustedDevicesService.isTrusted(deviceToken, for: userId, on: database)
            } else {
                false
            }

            if isTrustedDevice && !renewingDeviceTrust {
                return (currentUser, nil)
            }

            guard let twoFactorCode, !twoFactorCode.isEmpty else {
                throw LoginError.twoFactorTokenNotFound
            }

            let twoFactorTokensService = request.application.services.twoFactorTokensService
            guard let twoFactorToken = try await twoFactorTokensService.find(for: userId, on: database) else {
                throw EntityNotFoundError.twoFactorTokenNotFound
            }

            // Backup codes and existing trusted devices authorize login, but only a current TOTP code renews trust.
            let isTotpCode = try twoFactorTokensService.validate(twoFactorCode, twoFactorToken: twoFactorToken, allowBackupCode: false)

            guard isTotpCode || isTrustedDevice || twoFactorToken.backupTokens.contains(twoFactorCode) else {
                throw TwoFactorTokenError.tokenNotValid
            }

            guard rememberDevice && isTotpCode else {
                return (currentUser, nil)
            }

            let id = request.application.services.snowflakeService.generate()
            let issuedToken = try await self.trustedDevicesService.issue(id: id, userId: userId, replacing: deviceToken, on: database)

            return (currentUser, issuedToken)
        }
    }

    func verifyPassword(userName: String, password: String, on database: Database) async throws -> Bool {
        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        guard let user = try await User.query(on: database)
            .filter(\.$userNameNormalized == userNameNormalized)
            .first() else {
            return false
        }

        guard let salt = user.salt else {
            throw LoginError.saltCorrupted
        }

        let passwordHash = try Password.hash(password, withSalt: salt)
        return user.password == passwordHash
    }

    func login(authenticateToken: String, on request: Request) async throws -> User {
        let externalUser = try await ExternalUser
            .query(on: request.db)
            .with(\.$user)
            .filter(\.$authenticationToken == authenticateToken)
            .first()

        guard let externalUser = externalUser else {
            throw OpenIdConnectError.invalidAuthenticateToken
        }

        guard let tokenCreatedAt = externalUser.tokenCreatedAt else {
            throw OpenIdConnectError.authenticateTokenExpirationDateNotFound
        }

        if tokenCreatedAt.addingTimeInterval(60) < Date() {
            throw OpenIdConnectError.autheticateTokenExpired
        }

        if externalUser.user.isBlocked {
            throw OpenIdConnectError.userAccountIsBlocked
        }

        let user = externalUser.user

        user.lastLoginDate = Date()
        try await user.save(on: request.db)

        return user
    }

    func forgotPassword(email: String, on request: Request) async throws -> User {
        let emailNormalized = email.uppercased()

        let userFromDb = try await User.query(on: request.db).filter(\.$emailNormalized == emailNormalized).first()

        guard let user = userFromDb else {
            throw EntityNotFoundError.userNotFound
        }

        if user.isBlocked {
            throw ForgotPasswordError.userAccountIsBlocked
        }

        user.forgotPasswordGuid = UUID.init().uuidString
        user.forgotPasswordDate = Date()

        try await user.save(on: request.db)
        return user
    }

    func confirmForgotPassword(forgotPasswordGuid: String, password: String, on request: Request) async throws {
        let userFromDb = try await User.query(on: request.db).filter(\.$forgotPasswordGuid == forgotPasswordGuid).first()

        guard let user = userFromDb else {
            throw EntityNotFoundError.userNotFound
        }

        if user.isBlocked {
            throw ForgotPasswordError.userAccountIsBlocked
        }

        guard let forgotPasswordDate = user.forgotPasswordDate else {
            throw ForgotPasswordError.tokenNotGenerated
        }

        let hoursDifference = Calendar.current.dateComponents([.hour], from: forgotPasswordDate, to: Date()).hour ?? 0
        if hoursDifference > 6 {
            throw ForgotPasswordError.tokenExpired
        }

        do {
            user.forgotPasswordGuid = nil
            user.forgotPasswordDate = nil
            user.emailWasConfirmed = true

            let salt = Password.generateSalt()

            user.salt = salt
            user.password = try Password.hash(password, withSalt: salt)

            try await request.db.transaction { database in
                try await user.save(on: database)
                try await self.trustedDevicesService.revoke(for: user.requireID(), on: database)
                try await self.tokensService.revokeRefreshTokens(forUserId: user.requireID(), on: database)
            }
        } catch {
            throw ForgotPasswordError.passwordNotHashed
        }
    }

    func changePassword(userId: Int64, currentPassword: String, newPassword: String, on request: Request) async throws {
        let userFromDb = try await User.query(on: request.db).filter(\.$id == userId).first()

        guard let user = userFromDb else {
            throw ChangePasswordError.userNotFound
        }

        guard let salt = user.salt else {
            throw ChangePasswordError.saltCorrupted
        }

        let currentPasswordHash = try Password.hash(currentPassword, withSalt: salt)
        if user.password != currentPasswordHash {
            throw ChangePasswordError.invalidOldPassword
        }

        if user.emailWasConfirmed == false {
            throw ChangePasswordError.emailNotConfirmed
        }

        if user.isBlocked {
            throw ChangePasswordError.userAccountIsBlocked
        }

        let newSalt = Password.generateSalt()
        let newPasswordHash = try Password.hash(newPassword, withSalt: newSalt)

        user.password = newPasswordHash
        user.salt = newSalt

        try await request.db.transaction { database in
            try await user.update(on: database)
            try await self.trustedDevicesService.revoke(for: userId, on: database)
            try await self.tokensService.revokeRefreshTokens(forUserId: userId, on: database)
        }
    }

    func changeEmail(userId: Int64, email: String, on request: Request) async throws {
        let userFromDb = try await User.find(userId, on: request.db)

        guard let user = userFromDb else {
            throw EntityNotFoundError.userNotFound
        }

        user.email = email
        user.emailNormalized = email.uppercased()
        user.emailWasConfirmed = false
        user.emailConfirmationGuid = UUID.init().uuidString

        try await user.update(on: request.db)
    }

    func confirmEmail(userId: Int64, confirmationGuid: String, on request: Request) async throws {
        let userFromDb = try await User.find(userId, on: request.db)

        guard let user = userFromDb else {
            throw ConfirmEmailError.invalidIdOrToken
        }

        guard user.emailConfirmationGuid == confirmationGuid else {
            throw ConfirmEmailError.invalidIdOrToken
        }

        user.emailWasConfirmed = true
        try await user.save(on: request.db)
    }

    func isUserNameTaken(userName: String, on request: Request) async throws -> Bool {

        let userNameNormalized = userName.uppercased()

        let userFromDb = try await User.query(on: request.db).filter(\.$userNameNormalized == userNameNormalized).first()
        if userFromDb != nil {
            return true
        }

        return false
    }

    func isEmailConnected(email: String, on request: Request) async throws -> Bool {

        let emailNormalized = email.uppercased()

        let userFromDb = try await User.query(on: request.db).withDeleted().filter(\.$emailNormalized == emailNormalized).first()
        if userFromDb != nil {
            return true
        }

        return false
    }

    func isSignedInUser(userName: String, on request: Request) -> Bool {
        let userNameNormalized = userName.deletingPrefix("@").uppercased()
        let userNameFromToken = request.userName

        let isProfileOwner = userNameFromToken.uppercased() == userNameNormalized
        guard isProfileOwner else {
            return false
        }

        return true
    }

    func validateUserName(userName: String, on request: Request) async throws {
        let userNameNormalized = userName.uppercased()
        let user = try await User.query(on: request.db).filter(\.$userNameNormalized == userNameNormalized).first()
        if user != nil {
            throw RegisterError.userNameIsAlreadyTaken
        }
    }

    func validateEmail(email: String?, on request: Request) async throws {
        let emailNormalized = (email ?? "").uppercased()
        let user = try await User.query(on: request.db).withDeleted().filter(\.$emailNormalized == emailNormalized).first()
        if user != nil {
            throw RegisterError.emailIsAlreadyConnected
        }

        guard let emailDomain = emailNormalized.split(separator: "@").last else {
            return
        }

        let emailDomainString = String(emailDomain)
        let disposableEmail = try await DisposableEmail.query(on: request.db).filter(\.$domainNormalized == emailDomainString).first()
        if disposableEmail != nil {
            throw RegisterError.disposableEmailCannotBeUsed
        }
    }

    func updateUser(userDto: UserDto, userNameNormalized: String, on context: ExecutionContext) async throws -> User {
        let userFromDb = try await self.get(userName: userNameNormalized, on: context.db)

        guard let user = userFromDb else {
            throw EntityNotFoundError.userNotFound
        }

        // Update filds in user entity.
        user.name = userDto.name
        user.bio = userDto.bio
        user.manuallyApprovesFollowers = userDto.manuallyApprovesFollowers ?? false
        user.includePublicPostsInSearchEngines = userDto.includePublicPostsInSearchEngines ?? false
        user.includeProfilePageInSearchEngines = userDto.includeProfilePageInSearchEngines ?? false

        if let locale = userDto.locale {
            user.locale = locale
        }

        // Save user data.
        try await user.update(on: context.db)

        // Update flexi-fields.
        try await self.update(flexiFields: userDto.fields ?? [], for: user, on: context)

        // Update hashtags.
        try await self.update(hashtags: userDto.bio, for: user, on: context)

        return user
    }

    func update(user: User,
                basedOn person: PersonDto,
                withAvatarFileName avatarFileName: String?,
                withHeaderFileName headerFileName: String?,
                on context: ExecutionContext) async throws -> User {
        let url = try person.getUrl()
        let remoteUserName = try person.getRemoteUserName()

        user.url = url
        user.userName = remoteUserName
        user.account = remoteUserName
        user.name = person.clearName()
        user.publicKey = person.publicKey.publicKeyPem
        user.manuallyApprovesFollowers = person.manuallyApprovesFollowers
        user.bio = person.summary
        user.avatarFileName = avatarFileName
        user.headerFileName = headerFileName
        user.sharedInbox = person.endpoints?.sharedInbox
        user.userInbox = person.inbox
        user.userOutbox = person.outbox
        user.userFollowers = person.followers ?? ""
        user.featured = person.featured?.nilIfEmpty
        user.$movedTo.id = try await self.resolveMovedToUserId(from: person, on: context)
        user.publishedAt = person.published?.fromISO8601String()
        user.type = person.getUserType()

        user.userNameNormalized = user.userName.uppercased()
        user.accountNormalized = user.account.uppercased()

        // Save user data.
        try await user.update(on: context.db)

        // Update flexi-fields (only include PropertyValue attachments).
        if let flexiFieldsDto = person.flexiFields()?.map({ FlexiFieldDto(key: $0.name, value: $0.value, baseAddress: "") }) {
            try await self.update(flexiFields: flexiFieldsDto, for: user, on: context)
        }

        let followsService = context.services.followsService
        let followersCount = try await followsService.count(targetId: user.requireID(), on: context.db)

        if followersCount > 0 {
            do {
                try await context
                    .queues(.collectionUpdater)
                    .dispatch(CollectionUpdaterJob.self, user.requireID(), maxRetryCount: 3)
            } catch {
                context.logger.warning("Cannot dispatch featured collection synchronization for user '\(user.activityPubProfile)'. Error: \(error).")
            }
        }

        return user
    }

    func downloadProfileImage(personProfile: PersonDto, on context: ExecutionContext) async -> String? {
        guard let icon = personProfile.icon?.images().first else {
            return nil
        }

        if icon.url.isEmpty == false {
            let storageService = context.services.storageService
            let fileName = try? await storageService.download(url: icon.url, on: context)
            context.logger.info("Profile icon has been downloaded and saved: '\(fileName ?? "<unknown>")'.")

            return fileName
        }

        return nil
    }

    func downloadHeaderImage(personProfile: PersonDto, on context: ExecutionContext) async -> String? {
        guard let image = personProfile.image?.images().first else {
            return nil
        }

        if image.url.isEmpty == false {
            let storageService = context.services.storageService
            let fileName = try? await storageService.download(url: image.url, on: context)
            context.logger.info("Header image has been downloaded and saved: '\(fileName ?? "<unknown>")'.")

            return fileName
        }

        return nil
    }

    func create(basedOn person: PersonDto, withAvatarFileName avatarFileName: String?, withHeaderFileName headerFileName: String?, on context: ExecutionContext) async throws -> User {
        let url = try person.getUrl()
        let remoteUserName = try person.getRemoteUserName()
        let newUserId = context.services.snowflakeService.generate()

        let user = User(id: newUserId,
                        type: person.getUserType(),
                        url: url,
                        isLocal: false,
                        userName: remoteUserName,
                        account: remoteUserName,
                        activityPubProfile: person.id,
                        name: person.clearName(),
                        locale: "en_US",
                        publicKey: person.publicKey.publicKeyPem,
                        manuallyApprovesFollowers: person.manuallyApprovesFollowers,
                        bio: person.summary,
                        avatarFileName: avatarFileName,
                        isApproved: true,
                        headerFileName: headerFileName,
                        sharedInbox: person.endpoints?.sharedInbox,
                        userInbox: person.inbox,
                        userOutbox: person.outbox,
                        userFollowers: person.followers ?? "",
                        featured: person.featured?.nilIfEmpty,
                        publishedAt: person.published?.fromISO8601String()
        )
        user.$movedTo.id = try await self.resolveMovedToUserId(from: person, on: context)

        // Save user to database.
        try await user.save(on: context.db)

        // Create flexi-fields (only include PropertyValue attachments).
        if let flexiFieldsDto = person.flexiFields()?.map({ FlexiFieldDto(key: $0.name, value: $0.value, baseAddress: "") }) {
            try await self.update(flexiFields: flexiFieldsDto, for: user, on: context)
        }

        return user
    }

    func delete(user: User, force: Bool, on database: Database) async throws {
        // Remote accounts and forced deletions use Fluent's standard deletion.
        guard user.isLocal && !force else {
            try await user.delete(force: force, on: database)
            return
        }

        // Soft-delete local accounts and permanently clear their contact and profile details in the same transaction.
        let userId = try user.requireID()
        try await database.transaction { transaction in
            try await User.query(on: transaction)
                .withDeleted()
                .filter(\.$id == userId)
                .set([
                    "email": .null,
                    "emailNormalized": .null,
                    "name": .null,
                    "bio": .null,
                    "reason": .null,
                    "queryNormalized": .bind("")
                ])
                .update()
            try await user.delete(force: false, on: transaction)
            try await self.trustedDevicesService.revoke(for: userId, on: transaction)
            try await self.tokensService.revokeRefreshTokens(forUserId: userId, on: transaction)
        }
    }

    func delete(localUser: User, on context: QueueContext) async throws {
        // We are deleting all local user's references (user is marked as deleted).
        try await self.deleteUserData(for: localUser, forceDeleteUser: false, on: context.executionContext)
    }

    func delete(remoteUser: User, on context: ExecutionContext) async throws {
        // We need to mark the deletion attempt.
        remoteUser.lastDeletionAttemptAt = Date.now
        remoteUser.deletionAttemptsCount = (remoteUser.deletionAttemptsCount ?? 0) + 1
        try await remoteUser.save(on: context.db)

        // Try to delete from database.
        try await self.deleteUserData(for: remoteUser, forceDeleteUser: true, on: context)
    }

    private func deleteUserData(for user: User, forceDeleteUser: Bool, on context: ExecutionContext) async throws {
        let statusesService = context.services.statusesService
        let directMessagesService = context.services.directMessagesService
        
        // We have to try to delete all user's statuses from local database.
        try await statusesService.delete(owner: user.requireID(), on: context)

        // Account deletion removes direct-message history without leaving message placeholders.
        // Complete this cleanup before physically deleting a remote author and cascading its references.
        try await directMessagesService.removeAccount(userId: user.requireID(), on: context)

        // Mark remote user as deleted first (only when user doesn't have any statuses).
        // This protects us from partial cleanup failures leaving an active account in the database.
        let statusesCount = try await context.services.statusesService.count(for: user.requireID(), on: context.db)
        if statusesCount == 0 {
            try await self.delete(user: user, force: false, on: context.db)
        }

        // Delete all user's references (and also remote user) from database.
        let userIdsToRecalculate = try await self.deleteUserReferences(for: user.requireID(), forceDeleteUser: forceDeleteUser, on: context.db)

        // Recalculate user's follows count.
        try await userIdsToRecalculate.asyncForEach { sourceId in
            try await self.updateFollowCount(for: sourceId, on: context.db)
        }
    }

    private func deleteUserReferences(for userId: Int64, forceDeleteUser: Bool, on database: Database) async throws -> Set<Int64> {
        // Load follow edges first so related users can have their counters recalculated after cleanup.
        let follows = (try? await Follow.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$target.$id == userId)
                    .filter(\.$source.$id == userId)
            }
            .all()) ?? []

        // Users connected with deleting account need to recalculate follow counters.
        var userIdsToRecalculate = Set<Int64>()
        for follow in follows {
            userIdsToRecalculate.insert(follow.$source.id)
            userIdsToRecalculate.insert(follow.$target.id)
        }

        // The deleted account will not be shown, so only surviving accounts need counter updates.
        userIdsToRecalculate.remove(userId)
        
        // Remove follow edges where the deleted account is either follower or followed.
        try? await follows.delete(on: database)

        // Remove pins created by this user; the pinned statuses themselves are handled separately.
        try? await FeaturedStatus.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove profile-feature relations where this user either created the feature or was featured.
        try? await FeaturedUser.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$featuredUser.$id == userId)
            }
            .delete()

        // Load notifications owned by the user or generated by the user so markers can be removed first.
        let notifications = (try? await Notification.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$byUser.$id == userId)
            }
            .all()) ?? []

        // Keep notification ids to clear marker rows before deleting notifications.
        let notificationIds = notifications.compactMap { $0.id }
        
        // Remove marker state owned by the deleted user.
        try? await NotificationMarker.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()
        
        // Remove marker state that points at notifications being deleted.
        try? await NotificationMarker.query(on: database)
            .filter(\.$notification.$id ~~ notificationIds)
            .delete()
        
        // Delete notifications after their marker rows are gone.
        try? await notifications.delete(on: database)

        // Remove reports filed by, filed against, or moderated by this user.
        try? await Report.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$reportedUser.$id == userId)
                    .filter(\.$considerationUser.$id == userId)
            }
            .delete()

        // Remove this account from cached trending-user results.
        try? await TrendingUser.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove mute relations where this user either muted someone or was muted.
        try? await UserMute.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$mutedUser.$id == userId)
            }
            .delete()

        // Remove entries from this user's home timeline.
        try? await UserStatus.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove ActivityPub aliases owned by this user.
        try? await UserAlias.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove bookmark interactions made by this user.
        try? await StatusBookmark.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove favourite interactions made by this user.
        try? await StatusFavourite.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove timeline marker state owned by this user.
        try? await TimelineMarker.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove domain blocks configured by this user.
        try? await UserBlockedDomain.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove block relations where this user either blocked someone or was blocked.
        try? await UserBlockedUser.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$blockedUser.$id == userId)
            }
            .delete()

        // Load ActivityPub delivery events owned by this user so event items can be deleted first.
        let statusActivityPubEvents = (try? await StatusActivityPubEvent.query(on: database)
            .filter(\.$user.$id == userId)
            .all()) ?? []

        let statusActivityPubEventIds = statusActivityPubEvents.compactMap { $0.id }

        // Remove per-recipient delivery results before deleting their parent events.
        try? await StatusActivityPubEventItem.query(on: database)
            .filter(\.$statusActivityPubEvent.$id ~~ statusActivityPubEventIds)
            .delete()

        // Remove ActivityPub delivery event headers owned by the user.
        try? await statusActivityPubEvents.delete(on: database)

        // Remove account-migration deliveries before deleting events or actors referenced by them.
        try await self.deleteAccountMigrationActivityPubEvents(for: userId, on: database)
        
        // Revoke refresh tokens that can authenticate as this user.
        try? await RefreshToken.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove role assignments for this user.
        try? await UserRole.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove external login provider links for this user.
        try? await ExternalUser.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove custom profile fields owned by this user.
        try? await FlexiField.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove hashtags extracted from this user's profile bio.
        try? await UserHashtag.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove hashtag follows created by this user.
        try? await UserFollowedHashtag.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove two-factor authentication secret/token data for this user.
        try? await TwoFactorToken.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove Web Push subscriptions registered by this user.
        try? await PushSubscription.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove per-user settings rows.
        try? await UserSetting.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Remove export archive metadata owned by this user.
        try? await Archive.query(on: database)
            .filter(\.$user.$id == userId)
            .delete()

        // Load business cards first because fields, shares, and messages depend on their ids.
        let businessCards = (try? await BusinessCard.query(on: database)
            .filter(\.$user.$id == userId)
            .all()) ?? []

        let businessCardIds = businessCards.compactMap { $0.id }

        // Remove custom fields attached to this user's business cards.
        try? await BusinessCardField.query(on: database)
            .filter(\.$businessCard.$id ~~ businessCardIds)
            .delete()
        
        // Load generated shares so messages connected to those shares can be removed first.
        let sharedBusinessCards: [SharedBusinessCard]
        if businessCardIds.isEmpty {
            sharedBusinessCards = []
        } else {
            sharedBusinessCards = (try? await SharedBusinessCard.query(on: database)
                .filter(\.$businessCard.$id ~~ businessCardIds)
                .all()) ?? []
        }

        let sharedBusinessCardIds = sharedBusinessCards.compactMap { $0.id }

        // Remove messages authored by this user or attached to this user's shared business cards.
        try? await SharedBusinessCardMessage.query(on: database)
            .group(.or) { group in
                group.filter(\.$user.$id == userId)

                if sharedBusinessCardIds.isEmpty == false {
                    group.filter(\.$sharedBusinessCard.$id ~~ sharedBusinessCardIds)
                }
            }
            .delete()

        // Delete shared business cards before deleting their parent business cards.
        try? await sharedBusinessCards.delete(on: database)
        try? await businessCards.delete(on: database)
        
        // Remove invitations created by this user and invitations targeting this user.
        try? await Invitation.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$invited.$id == userId)
            }
            .delete()
        
        // Load articles first because reads, visibility rules, and file metadata depend on their ids.
        let articles = (try? await Article.query(on: database)
            .filter(\.$user.$id == userId)
            .all()) ?? []

        let articleIds = articles.compactMap { $0.id }

        // Remove article markers owned by this user or pointing at this user's articles.
        try? await ArticleMarker.query(on: database)
            .group(.or) { group in
                group.filter(\.$user.$id == userId)

                if articleIds.isEmpty == false {
                    group.filter(\.$article.$id ~~ articleIds)
                }
            }
            .delete()

        // Remove article-read state created by this user or pointing at this user's articles.
        try? await ArticleRead.query(on: database)
            .group(.or) { group in
                group.filter(\.$user.$id == userId)

                if articleIds.isEmpty == false {
                    group.filter(\.$article.$id ~~ articleIds)
                }
            }
            .delete()
        
        // Clear the main-file self reference before deleting article file metadata.
        for article in articles {
            article.$mainArticleFileInfo.id = nil
            try? await article.save(on: database)
        }
        
        if articleIds.isEmpty == false {
            // Remove visibility rules that belong to this user's articles.
            try? await ArticleVisibility.query(on: database)
                .filter(\.$article.$id ~~ articleIds)
                .delete()
        
            // Remove file metadata after article rows no longer point at their main file.
            try? await ArticleFileInfo.query(on: database)
                .filter(\.$article.$id ~~ articleIds)
                .delete()
        }
        
        // Delete articles after their dependent rows have been removed.
        try? await articles.delete(on: database)

        // Load following imports so imported account rows can be deleted first.
        let followingImports = (try? await FollowingImport.query(on: database)
            .filter(\.$user.$id == userId)
            .all()) ?? []

        let followingImportIds = followingImports.compactMap { $0.id }

        // Remove imported account rows before deleting their import batch.
        try? await FollowingImportItem.query(on: database)
            .filter(\.$followingImport.$id ~~ followingImportIds)
            .delete()

        // Delete following-import batches owned by this user.
        try? await followingImports.delete(on: database)
        
        // Load dynamic OAuth clients so authorization requests can be removed before client rows.
        let authDynamicClients = (try? await AuthDynamicClient.query(on: database)
            .filter(\.$user.$id == userId)
            .all()) ?? []

        let authDynamicClientIds = authDynamicClients.compactMap { $0.id }

        // Remove OAuth authorization requests created by this user or by this user's clients.
        try? await OAuthClientRequest.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$user.$id == userId)
                    .filter(\.$authDynamicClient.$id ~~ authDynamicClientIds)
            }
            .delete()
        
        // Delete dynamic OAuth client registrations owned by this user.
        try? await authDynamicClients.delete(on: database)

        // Remove audit/event log rows directly linked to this user.
        try? await Event.query(on: database)
            .filter(\.$userId == userId)
            .delete()

        // Load account-migration references pointing to this user so they can be nulled before force delete.
        let usersWithMovedToReference = (try? await User.query(on: database)
            .filter(\.$movedTo.$id == userId)
            .all()) ?? []
        
        // Clear movedTo back references to avoid a self-referencing user foreign-key violation.
        for user in usersWithMovedToReference {
            user.$movedTo.id = nil
            try? await user.save(on: database)
        }

        // For remote users, remove the user row entirely after best-effort dependency cleanup.
        if forceDeleteUser {
            if let userToDelete = try? await User.query(on: database)
                .withDeleted()
                .filter(\.$id == userId)
                .first() {
                try? await userToDelete.delete(force: true, on: database)
            }
        }

        return userIdsToRecalculate
    }

    private func deleteAccountMigrationActivityPubEvents(for userId: Int64, on database: Database) async throws {
        let followEvents = try await MigrationFollowActivityPubEvent.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$sourceUser.$id == userId)
                    .filter(\.$targetUser.$id == userId)
            }
            .all()

        let followEventIds = try followEvents.map { try $0.requireID() }

        // An item can reference the deleted user independently of its migration event.
        try await MigrationFollowActivityPubEventItem.query(on: database)
            .filter(\.$actor.$id == userId)
            .delete()

        if followEventIds.isEmpty == false {
            try await MigrationFollowActivityPubEventItem.query(on: database)
                .filter(\.$migrationFollowActivityPubEvent.$id ~~ followEventIds)
                .delete()

            try await followEvents.delete(on: database)
        }

        let moveEvents = try await MigrationMoveActivityPubEvent.query(on: database)
            .group(.or) { group in
                group
                    .filter(\.$sourceUser.$id == userId)
                    .filter(\.$targetUser.$id == userId)
            }
            .all()

        let moveEventIds = try moveEvents.map { try $0.requireID() }
        if moveEventIds.isEmpty == false {
            try await MigrationMoveActivityPubEventItem.query(on: database)
                .filter(\.$migrationMoveActivityPubEvent.$id ~~ moveEventIds)
                .delete()

            try await moveEvents.delete(on: database)
        }
    }

    func createGravatarHash(from email: String) -> String {
        let gravatarEmail = email.lowercased().trimmingCharacters(in: [" "])

        if let gravatarEmailData = gravatarEmail.data(using: .utf8) {
            return Insecure.MD5.hash(data: gravatarEmailData).hexEncodedString()
        }

        return ""
    }

    func ownStatuses(for userId: Int64, linkableParams: LinkableParams, onlyPinned: Bool, on context: ExecutionContext) async throws -> LinkableResult<Status> {
        var query = Status.query(on: context.db)
            .filter(\.$user.$id == userId)
            .filter(\.$visibility != .mentioned)
            .filter(\.$reblog.$id == nil)
            .filter(\.$replyToStatus.$id == nil)
            .sort(\.$createdAt, .descending)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$user)
            .with(\.$category)

        if onlyPinned {
            query = query
                .filter(\.$pinnedAt != nil)
        }

        if let minId = linkableParams.minId?.toId() {
            query = query
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        } else if let maxId = linkableParams.maxId?.toId() {
            query = query
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        } else if let sinceId = linkableParams.sinceId?.toId() {
            query = query
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            query = query
                .sort(\.$createdAt, .descending)
        }

        let statuses = try await query
            .limit(linkableParams.limit)
            .all()

        return LinkableResult(
            maxId: statuses.last?.stringId(),
            minId: statuses.first?.stringId(),
            data: statuses
        )
    }

    func publicStatuses(for userId: Int64, linkableParams: LinkableParams, onlyPinned: Bool, on context: ExecutionContext) async throws -> LinkableResult<Status> {
        var query = Status.query(on: context.db)
            .filter(\.$replyToStatus.$id == nil)
            .group(.and) { group in
                group
                    .filter(\.$visibility ~~ [.public, .quietPublic])
                    .filter(\.$user.$id == userId)
                    .filter(\.$reblog.$id == nil)
            }
            .sort(\.$createdAt, .descending)
            .with(\.$attachments) { attachment in
                attachment.with(\.$originalFile)
                attachment.with(\.$smallFile)
                attachment.with(\.$originalHdrFile)
                attachment.with(\.$exif)
                attachment.with(\.$license)
                attachment.with(\.$location) { location in
                    location.with(\.$country)
                }
            }
            .with(\.$hashtags)
            .with(\.$mentions)
            .with(\.$user)
            .with(\.$category)

        if onlyPinned {
            query = query
                .filter(\.$pinnedAt != nil)
        }

        if let minId = linkableParams.minId?.toId() {
            query = query
                .filter(\.$id > minId)
                .sort(\.$createdAt, .ascending)
        } else if let maxId = linkableParams.maxId?.toId() {
            query = query
                .filter(\.$id < maxId)
                .sort(\.$createdAt, .descending)
        } else if let sinceId = linkableParams.sinceId?.toId() {
            query = query
                .filter(\.$id > sinceId)
                .sort(\.$createdAt, .descending)
        } else {
            query = query
                .sort(\.$createdAt, .descending)
        }

        let statuses = try await query
            .limit(linkableParams.limit)
            .all()

        return LinkableResult(
            maxId: statuses.last?.stringId(),
            minId: statuses.first?.stringId(),
            data: statuses
        )
    }

    private func update(flexiFields: [FlexiFieldDto], for user: User, on context: ExecutionContext) async throws {
        let flexiFieldsFromDb = try await user.$flexiFields.get(on: context.db)

        var fieldsToDelete: [FlexiField] = []
        for flexiFieldFromDb in flexiFieldsFromDb {
            if let flexiFieldDto = flexiFields.first(where: { $0.id == flexiFieldFromDb.stringId() }) {
                if (flexiFieldDto.key ?? "") == "" && (flexiFieldDto.value ?? "") == "" {
                    // User cleared key and value thus we can delete the whole row.
                    fieldsToDelete.append(flexiFieldFromDb)
                } else {
                    // Update existing one.
                    flexiFieldFromDb.key = flexiFieldDto.key
                    flexiFieldFromDb.value = flexiFieldDto.value
                    flexiFieldFromDb.isVerified = false

                    try await flexiFieldFromDb.update(on: context.db)
                }
            } else {
                // Remember what to delete.
                fieldsToDelete.append(flexiFieldFromDb)
            }
        }

        // Delete from database.
        try await fieldsToDelete.delete(on: context.db)

        // Add new flexi fields.
        for flexiFieldDto in flexiFields {
            if (flexiFieldDto.key ?? "") == "" && (flexiFieldDto.value ?? "") == "" {
                continue
            }

            if flexiFieldsFromDb.contains(where: { $0.stringId() == flexiFieldDto.id }) == false {
                let id = context.services.snowflakeService.generate()
                let flexiField = try FlexiField(id: id,
                                                key: flexiFieldDto.key,
                                                value: flexiFieldDto.value,
                                                isVerified: false,
                                                userId: user.requireID())
                try await flexiField.save(on: context.db)
            }
        }
    }

    private func update(hashtags bio: String?, for user: User, on context: ExecutionContext) async throws {
        guard let bio else {
            try await user.$hashtags.get(on: context.db).delete(on: context.db)
            return
        }

        let tags = bio.getHashtags()
        let tagsFromDatabase = try await user.$hashtags.get(on: context.db)
        var tagsToDelete: [UserHashtag] = []

        for tagFromDatabase in tagsFromDatabase {
            if tags.first(where: { $0.uppercased() == tagFromDatabase.hashtagNormalized }) == nil {
                tagsToDelete.append(tagFromDatabase)
            }
        }

        // Delete from database.
        try await tagsToDelete.delete(on: context.db)

        // Add new hashtags.
        for tag in tags {
            if tag.isEmpty {
                continue
            }

            if tagsFromDatabase.contains(where: { $0.hashtagNormalized == tag.uppercased() }) == false {
                let userHashtagId = context.services.snowflakeService.generate()
                let userHashtag = try UserHashtag(id: userHashtagId, userId: user.requireID(), hashtag: tag)
                try await userHashtag.save(on: context.db)
            }
        }
    }

    func updateFollowCount(for userId: Int64, on database: Database) async throws {
        guard let sql = database as? SQLDatabase else {
            return
        }

        try await sql.raw("""
            UPDATE \(ident: User.schema)
            SET \(ident: "followersCount") = (SELECT count(1) FROM \(ident: Follow.schema) WHERE \(ident: "targetId") = \(bind: userId)),
                \(ident: "followingCount") = (SELECT count(1) FROM \(ident: Follow.schema) WHERE \(ident: "sourceId") = \(bind: userId))
            WHERE \(ident: "id") = \(bind: userId)
        """).run()
    }

    func getDefaultSystemUser(on database: Database) async throws -> User? {
        guard let systemDefaultUserIdSetting = try await Setting.query(on: database)
            .filter(\.$key == SettingKey.systemDefaultUserId.rawValue)
            .first() else {
            return nil
        }

        if systemDefaultUserIdSetting.value == "" {
            return nil
        }

        guard let systemUserId = systemDefaultUserIdSetting.value.toId() else {
            return nil
        }

        return try await User.query(on: database).filter(\.$id == systemUserId).first()
    }

    private func getUserProfile(user: User,
                                flexiFields: [FlexiField]?,
                                roles: [Role]?,
                                attachSensitive: Bool,
                                isFeatured: Bool?,
                                on context: ExecutionContext) async -> UserDto {
        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""
        let movedToUserDto = await self.getMovedToUserDto(for: user, on: context)

        let userDto = UserDto(from: user,
                              flexiFields: flexiFields,
                              roles: roles,
                              movedTo: movedToUserDto,
                              baseImagesPath: baseImagesPath,
                              baseAddress: baseAddress,
                              featured: isFeatured)

        if attachSensitive {
            userDto.email = user.email
            userDto.emailWasConfirmed = user.emailWasConfirmed
            userDto.locale = user.locale
            userDto.isBlocked = user.isBlocked
            userDto.isSuppressed = user.isSuppressed
            userDto.isApproved = user.isApproved
            userDto.twoFactorEnabled = user.twoFactorEnabled
            userDto.manuallyApprovesFollowers = user.manuallyApprovesFollowers
            userDto.lastLoginDate = user.lastLoginDate
            userDto.isSupporter = user.isSupporter
            userDto.reason = user.reason
        }
        
        if user.isLocal == false {
            userDto.isBlocked = user.isBlocked
            userDto.isSuppressed = user.isSuppressed
        }

        return userDto
    }

    private func resolveMovedToUserId(from person: PersonDto, on context: ExecutionContext) async throws -> Int64? {
        guard let movedTo = person.movedTo, movedTo.isEmpty == false else {
            return nil
        }

        guard person.id.compare(movedTo, options: .caseInsensitive) != .orderedSame else {
            return nil
        }

        if let movedToUser = try await self.get(activityPubProfile: movedTo, on: context.db) {
            return movedToUser.id
        }

        let activityPubDownloadUserService = context.services.activityPubDownloadUserService
        if let downloadedMovedToUser = try await activityPubDownloadUserService.downloadIfNeeded(activityPubProfile: movedTo, on: context) {
            return downloadedMovedToUser.id
        }

        return nil
    }

    private func getMovedToUserDto(for user: User, on context: ExecutionContext) async -> UserDto? {
        guard user.$movedTo.id != nil else {
            return nil
        }

        guard let movedToUser = try? await user.$movedTo.get(on: context.db) else {
            return nil
        }

        let baseImagesPath = context.services.storageService.getBaseImagesPath(on: context)
        let baseAddress = context.settings.cached?.baseAddress ?? ""
        let movedToFlexiFields = try? await movedToUser.$flexiFields.get(on: context.db)
        let movedToRoles = try? await movedToUser.$roles.get(on: context.db)

        return UserDto(from: movedToUser,
                       flexiFields: movedToFlexiFields,
                       roles: movedToRoles,
                       movedTo: nil,
                       baseImagesPath: baseImagesPath,
                       baseAddress: baseAddress)
    }

    private func userIsFeatured(userId: Int64, on context: ExecutionContext) async throws -> Bool {
        let amount = try await FeaturedUser.query(on: context.db)
            .filter(\.$featuredUser.$id == userId)
            .count()

        return amount > 0
    }

    private func usersAreFeatured(userIds: [Int64], on context: ExecutionContext) async throws -> [Int64] {
        guard let authorizationPayloadId = context.userId else {
            return []
        }

        let featuredUsers = try await FeaturedUser.query(on: context.db)
            .filter(\.$user.$id == authorizationPayloadId)
            .filter(\.$featuredUser.$id ~~ userIds)
            .field(\.$featuredUser.$id)
            .all()

        return featuredUsers.map({ $0.$featuredUser.id })
    }

    private func getPersonImage(for fileName: String?, on context: ExecutionContext) -> PersonImageDto? {
        guard let fileName else {
            return nil
        }

        let baseImagesPath = context.application.services.storageService.getBaseImagesPath(on: context)
        return PersonImageDto(mediaType: "image/jpeg",
                              url: "\(baseImagesPath)/\(fileName)")
    }
}
