# ``VernissageServer``

Vernissage is a photo-sharing platform built for photographers, designed to seamlessly exchange content across
the fediverse - offering powerful features you won’t find anywhere else.

@Metadata {
    @DisplayName("Vernissage")
    @TitleHeading("Documentation")
}

## Introduction

Welcome to the Vernissage documentation!

Vernissage is an application designed for sharing photographs with other users within the system.
By leveraging the implemented ActivityPub protocol, Vernissage facilitates the exchange of information
with various systems across the Fediverse, including Pixelfed, Mastodon, and others.

![Screenshots from Vernissage Web application.](web.png)

You can utilize our API to access Vernissage’s endpoints, which allow you to retrieve information on statuses,
attachments, users, and more within our database.

This API documentation page was created with [DocC](https://www.swift.org/documentation/docc).

## Architecture

The Vernissage platform consists of three main components: API, Web and Proxy.
The API and Web run at the same URL, in order for the web traffic to be directed
to the appropriate application, a proxy is needed (e.g. Nginx), which will redirect
the request to the appropriate application based on the request headers or url.

![Screenshots from Vernissage Web application.](full-architecture.png)

## Database identity columns

All database objects contains own identity columnt `id`. That column is a big int (created by algorithm similar to `Snowflakes`),
however in all JSON requests have to be send as a string.

## API HTTP Headers

All requests the the VernissageServer (API) have to contains below headers.

Name         | Value            |
-------------| -----------------|
Content-Type | application/json |

## Supported languages

Messages returned by the API are always in English. However, during user registration, there is a locale
property that is stored in the user profile. This property enables communication with the user in their
selected language. For instance, emails are sent in the chosen language.

By default, the system includes two languages: en_US and pl_PL. Additional languages and translations
can be added by the system administrator.

### Featured

@Links(visualStyle: detailedGrid) {
    - <doc:HostVernissageServer>
    - <doc:HostVernissageWeb>
}

## Topics

### Essentials

- <doc:InstallViaTool>
- <doc:HostVernissageServer>
- <doc:HostVernissageWeb>
- <doc:DockerContainers>
- <doc:BuildDocumentation>
- <doc:ActivityPub>
- <doc:OAuthClientAutorization>
- <doc:WebFinger>
- <doc:HttpSecurity>
- <doc:ContentFeeds>
- <doc:ColorProfiles>

### Controllers

Below is a list of all controllers available in the system. Each controller exposes endpoints that
can be used by external applications (including other ActivityPub servers as well as client applications).
Every action performed in the system must go through these endpoints. Some are public, some require
a secure HTTP signature, and some are only accessible to registered users of a specific Vernissage instance.

- ``AccountController``
- ``ActivityPubActorController``
- ``ActivityPubActorsController``
- ``ActivityPubSharedController``
- ``ArchivesController``
- ``ArticlesController``
- ``AtomController``
- ``AttachmentsController``
- ``AuthenticationClientsController``
- ``AuthenticationDynamicClientsController``
- ``AvatarsController``
- ``BookmarksController``
- ``BusinessCardsController``
- ``CamerasController``
- ``CategoriesController``
- ``CountriesController``
- ``ErrorItemsController``
- ``ExportsController``
- ``DirectMessagesController``
- ``FavouritesController``
- ``FilmsController``
- ``FollowingImportsController``
- ``FollowRequestsController``
- ``HashtagsController``
- ``HeadersController``
- ``HealthController``
- ``HomeCardsController``
- ``IdentityController``
- ``InstanceBlockedDomainsController``
- ``InstanceController``
- ``InvitationsController``
- ``LicensesController``
- ``LensesController``
- ``LocationsController``
- ``NodeInfoController``
- ``NotificationsController``
- ``OAuthController``
- ``ProfileController``
- ``PushSubscriptionsController``
- ``QuickCaptchaController``
- ``RegisterController``
- ``RelationshipsController``
- ``ReportsController``
- ``RolesController``
- ``RulesController``
- ``RssController``
- ``SearchController``
- ``SettingsController``
- ``SharedBusinessCardsController``
- ``StatusActivityPubEventsController``
- ``StatusesController``
- ``TimelineMarkersController``
- ``TimelinesController``
- ``TrendingController``
- ``UserAliasesController``
- ``UserBlockedDomainsController``
- ``UserBlockedUsersController``
- ``UserMutesController``
- ``UsersController``
- ``UserSettingsController``
- ``WellKnownController``

### Data Transfer Objects

In many cases, exchanging information through the endpoints exposed by the controllers requires passing objects.
The list below contains definitions of the objects used for communication with Vernissage.

- ``DirectConversationDto``
- ``DirectConversationMuteRequestDto``
- ``DirectConversationReadRequestDto``
- ``DirectConversationsUnreadCountDto``
- ``DirectMessageDto``
- ``DirectMessageRequestDto``
- ``AccessTokenDto``
- ``ActivityPubFollowRequestDto``
- ``ActivityPubFollowRespondDto``
- ``ActivityPubMoveRequestDto``
- ``ActivityPubProfileUpdateJobDto``
- ``ActivityPubReblogDto``
- ``ActivityPubRequestDto``
- ``ActivityPubRequestMethod``
- ``ActivityPubRequestPath``
- ``ActivityPubStatusJobDataDto``
- ``ActivityPubUnreblogDto``
- ``AttachmentDescriptionDto``
- ``ArticleDto``
- ``ArticleFileInfoDto``
- ``ArticlesCountDto``
- ``ArticleVisibilityDto``
- ``ArchiveDto``
- ``ArchiveStatusDto``
- ``AttachmentDto``
- ``AuthClientDto``
- ``AttachmentHashtagDto``
- ``BooleanResponseDto``
- ``BusinessCardAvatarDto``
- ``BusinessCardDto``
- ``BusinessCardFieldDto``
- ``CameraDto``
- ``CategoryDto``
- ``CategoryHashtagDto``
- ``ChangeEmailDto``
- ``ChangePasswordRequestDto``
- ``ConfigurationAttachmentsDto``
- ``ConfigurationDto``
- ``ConfigurationStatusesDto``
- ``ConfirmEmailRequestDto``
- ``ContentWarningDto``
- ``CountryDto``
- ``EmailAddressDto``
- ``EmailDto``
- ``EmailJobDto``
- ``EmailSecureMethodDto``
- ``EmailSenderJobDto``
- ``ErrorItemDto``
- ``ErrorItemSourceDto``
- ``ExifDto``
- ``ExternalLoginRequestDto``
- ``FileInfoDto``
- ``FilmDto``
- ``FlexiFieldDto``
- ``FollowingImportDto``
- ``FollowingImportItemDto``
- ``FollowingImportItemStatusDto``
- ``FollowingImportStatusDto``
- ``ForgotPasswordConfirmationRequestDto``
- ``ForgotPasswordRequestDto``
- ``HashtagDto``
- ``HealthDto``
- ``HomeCardDto``
- ``InstanceBlockedDomainDto``
- ``InstanceDto``
- ``InstanceStatisticsDto``
- ``InvitationDto``
- ``LensDto``
- ``LicenseDto``
- ``LinkableParams``
- ``LinkableResultDto``
- ``LocationDto``
- ``LocationFileDto``
- ``LocationsJobDto``
- ``LoginRequestDto``
- ``MetadataDto``
- ``MigrationActivityPubEventItemJobDto``
- ``NotificationDto``
- ``NotificationTypeDto``
- ``NotificationsCountDto``
- ``OAuthAuthenticateCallbackDto``
- ``OAuthAuthenticateParametersDto``
- ``OAuthAuthorizePageDto``
- ``OAuthCodeResponseDto``
- ``OAuthErrorCodeDto``
- ``OAuthErrorDto``
- ``OAuthGrantTypeDto``
- ``OAuthResponseTypeDto``
- ``OAuthTokenEndpointAuthMethodDto``
- ``OAuthTokenParamteresDto``
- ``OAuthTokenResponseDto``
- ``PaginableResultDto``
- ``PublicSettingsDto``
- ``PushSubscriptionDto``
- ``ReblogRequestDto``
- ``RefreshTokenDto``
- ``RegisterOAuthClientErrorCodeDto``
- ``RegisterOAuthClientErrorDto``
- ``RegisterOAuthClientRequestDto``
- ``RegisterOAuthClientResponseDto``
- ``RegisterUserDto``
- ``RelationshipDto``
- ``ReportDto``
- ``ReportRequestDto``
- ``ResendEmailConfirmationDto``
- ``RoleDto``
- ``RuleDto``
- ``SearchResultDto``
- ``SearchTypeDto``
- ``SettingsDto``
- ``SharedBusinessCardDto``
- ``SharedBusinessCardMessageDto``
- ``SharedBusinessCardUpdateRequestDto``
- ``SimpleRuleDto``
- ``StatusActivityPubEventDto``
- ``StatusActivityPubEventItemDto``
- ``StatusActivityPubEventResultDto``
- ``StatusActivityPubEventTypeDto``
- ``StatusContextDto``
- ``StatusDeleteJobDto``
- ``StatusDeleteAudienceDto``
- ``StatusRecipients``
- ``StatusDto``
- ``StatusUnfavouriteJobDto``
- ``StatusRequestDto``
- ``StatusVisibilityDto``
- ``TemporaryAttachmentDto``
- ``TimelineKindDto``
- ``TimelineMarkerDto``
- ``TrendingStatusPeriodDto``
- ``TwoFactorTokenDto``
- ``UnfollowRequestDto``
- ``UserAliasDto``
- ``UserBlockedDomainDto``
- ``UserBlockedUserDto``
- ``UserBlockRequestDto``
- ``UserDto``
- ``UserMoveDto``
- ``UserMuteDto``
- ``UserMuteRequestDto``
- ``UserSettingDto``
- ``UserUnmoveDto``
- ``UserTypeDto``
- ``WebPushDto``

### Authentication

- ``UserAuthenticator``
- ``UserPayload``
- ``XsrfTokenValidatorMiddleware``

### Services

- ``AccountMigrationActivityPubService``
- ``AccountMigrationService``
- ``ActivityPubDirectMessagesService``
- ``ActivityPubDirectMessagesServiceType``
- ``ActivityPubDownloadCollectionService``
- ``ActivityPubDownloadStatusService``
- ``ActivityPubDownloadUserService``
- ``ActivityPubIncomingService``
- ``ActivityPubOutgoingCollectionService``
- ``ActivityPubOutgoingMigrationService``
- ``ActivityPubOutgoingReportService``
- ``ActivityPubOutgoingStatusService``
- ``ActivityPubOutgoingUserService``
- ``ActivityPubSignatureService``
- ``ArchivesService``
- ``ArticlesService``
- ``AtomService``
- ``AuthenticationClientsService``
- ``AuthenticationDynamicClientsService``
- ``BusinessCardsService``
- ``ClearAttachmentsService``
- ``ClearDeletedUsersService``
- ``CollectionsService``
- ``CryptoService``
- ``DirectMessagesService``
- ``DirectMessagesServiceType``
- ``EmailDeliveryService``
- ``EmailsService``
- ``ErrorItemsService``
- ``ExifService``
- ``ExternalUsersService``
- ``FailedLoginsService``
- ``FlexiFieldService``
- ``FollowingImportsService``
- ``FollowsService``
- ``HashtagsService``
- ``InstanceBlockedDomainsService``
- ``InstanceBlockedUsersService``
- ``InvitationsService``
- ``LocalizablesService``
- ``LocationsService``
- ``NotificationsService``
- ``OpenAIService``
- ``PurgeStatusesService``
- ``QuickCaptchaService``
- ``RelationshipsService``
- ``RemoteResourceDownloadService``
- ``RolesService``
- ``RssService``
- ``SearchService``
- ``SettingsService``
- ``SnowflakeService``
- ``StatusesService``
- ``SuspendedServersService``
- ``TemporaryFileService``
- ``TimelineService``
- ``TokensService``
- ``TrendingService``
- ``TrustedDevicesService``
- ``TwoFactorTokensService``
- ``UserAliasesService``
- ``UserBlockedDomainsService``
- ``UserBlockedUsersService``
- ``UserMutesService``
- ``UsersService``
- ``WebPushService``

### Middlewares

- ``CacheControlMiddleware``
- ``CustomErrorMiddleware``
- ``EventHandlerMiddleware``
- ``LoginHandlerMiddleware``
- ``GuardIsAdministratorMiddleware``
- ``GuardIsModeratorMiddleware``
- ``SecurityHeadersMiddleware``

### Errors

- ``AccountError``
- ``AccountMigrationError``
- ``ActionsForbiddenError``
- ``ActivityPubError``
- ``AttachmentError``
- ``ArchiveError``
- ``ArticleError``
- ``AtomError``
- ``AuthClientError``
- ``AvatarError``
- ``BusinessCardError``
- ``CategoryError``
- ``ChangePasswordError``
- ``ConfirmEmailError``
- ``CryptoError``
- ``DirectMessageError``
- ``EntityForbiddenError``
- ``EntityNotFoundError``
- ``ErrorItemError``
- ``ExifServiceError``
- ``ExportsError``
- ``FollowImportError``
- ``FollowRequestError``
- ``ForgotPasswordError``
- ``HashtagError``
- ``HeaderError``
- ``HomeCardError``
- ``InstanceBlockedDomainError``
- ``InvitationError``
- ``LicenseError``
- ``LocationError``
- ``LocalizedTerminateError``
- ``LoginError``
- ``NotificationError``
- ``OpenAIError``
- ``OpenIdConnectError``
- ``PushSubscriptionError``
- ``QuickCaptchaError``
- ``RefreshTokenError``
- ``RegisterError``
- ``RemoteResourceDownloadError``
- ``ReportError``
- ``RoleError``
- ``RssError``
- ``RuleError``
- ``SearchError``
- ``SettingError``
- ``SharedBusinessCardError``
- ``StatusActivityPubEventError``
- ``StatusError``
- ``StorageError``
- ``TemporaryFileError``
- ``TimelineError``
- ``TimelineMarkerError``
- ``TwoFactorTokenError``
- ``UserAliasError``
- ``UserError``
- ``UserBlockedDomainError``
- ``UserSettingError``
- ``XsrfValidationError``
- ``WellKnownError``

### Queue Background Jobs

- ``ActivityPubFollowRequesterJob``
- ``ActivityPubMigrationFollowRequesterJob``
- ``ActivityPubMoveRequesterJob``
- ``ActivityPubFollowResponderJob``
- ``ActivityPubProfileUpdateJob``
- ``ActivityPubSharedInboxJob``
- ``ActivityPubStatusJob``
- ``ActivityPubUserInboxJob``
- ``CollectionUpdaterJob``
- ``EmailJob``
- ``EmailSenderJob``
- ``FlagCreaterJob``
- ``FollowingImporterJob``
- ``RetryableAsyncJob``
- ``StatusCreaterJob``
- ``StatusDeleterJob``
- ``StatusFavouriterJob``
- ``StatusPinnerJob``
- ``StatusUnfavouriterJob``
- ``StatusUnpinnerJob``
- ``StatusRebloggerJob``
- ``StatusUnrebloggerJob``
- ``StatusUpdaterJob``
- ``UrlValidatorJob``
- ``UserDeleterJob``
- ``WebPushSenderJob``

### Scheduled Background Jobs

- ``ClearAttachmentsJob``
- ``ClearDeletedUsersJob``
- ``ClearErrorItemsJob``
- ``ClearFailedLoginsJob``
- ``ClearQuickCaptchasJob``
- ``CreateArchiveJob``
- ``DeleteArchiveJob``
- ``EmailSchedulerJob``
- ``LocationsJob``
- ``LongPeriodTrendingJob``
- ``PurgeStatusesJob``
- ``RecoverMissingStatusActivityPubEventsJob``
- ``RescheduleActivityPubJob``
- ``RescheduleAccountMigrationActivityPubJob``
- ``ShortPeriodTrendingJob``

### OAuth

- ``OAuthCallback``
- ``OAuthRequest``
- ``OAuthResponse``
- ``OAuthUser``

### System & Database Models

- ``AccessTokens``
- ``ApplicationSettings``
- ``Article``
- ``ArticleFileInfo``
- ``ArticleMarker``
- ``ArticleRead``
- ``ArticleVisibility``
- ``ArticleVisibilityType``
- ``Archive``
- ``ArchiveStatus``
- ``Attachment``
- ``AttachmentHistory``
- ``AuthClient``
- ``AuthDynamicClient``
- ``AuthClientType``
- ``BusinessCard``
- ``BusinessCardField``
- ``Camera``
- ``CameraStatus``
- ``Category``
- ``CategoryHashtag``
- ``Country``
- ``DeletedDirectMessage``
- ``DeletedDirectMessageRecipient``
- ``DirectConversation``
- ``DirectMessageLikeReceipt``
- ``DirectMessageStoreResult``
- ``DisposableEmail``
- ``EmailDelivery``
- ``EmailDeliveryAttempt``
- ``EmailDeliveryStatus``
- ``ErrorItem``
- ``ErrorItemSource``
- ``Event``
- ``EventType``
- ``Exif``
- ``ExifHistory``
- ``ExifTimelineMetadata``
- ``ExternalUser``
- ``FailedLogin``
- ``FeaturedUser``
- ``FeaturedStatus``
- ``FileInfo``
- ``Film``
- ``FilmStatus``
- ``FlexiField``
- ``Follow``
- ``FollowingImport``
- ``FollowingImportItem``
- ``FollowingImportItemStatus``
- ``FollowingImportStatus``
- ``HashtagSearchResult``
- ``HomeCard``
- ``InstanceBlockedDomain``
- ``Invitation``
- ``Lens``
- ``LensStatus``
- ``ImageOrientation``
- ``License``
- ``LinkableResult``
- ``Localizable``
- ``Location``
- ``MigrationActivityPubEventItemStatus``
- ``MigrationActivityPubEventResult``
- ``MigrationFollowActivityPubEvent``
- ``MigrationFollowActivityPubEventItem``
- ``MigrationFollowActivityPubEventItemType``
- ``MigrationMoveActivityPubEvent``
- ``MigrationMoveActivityPubEventItem``
- ``Notification``
- ``NotificationMarker``
- ``NotificationType``
- ``OAuthClientRequest``
- ``OriginalImageFile``
- ``MaxAge``
- ``PushSubscription``
- ``QuickCaptcha``
- ``RefreshToken``
- ``Report``
- ``Role``
- ``Rule``
- ``Setting``
- ``SettingKey``
- ``SettingValue``
- ``SharedBusinessCard``
- ``SharedBusinessCardMessage``
- ``Status``
- ``StatusActivityPubEvent``
- ``StatusActivityPubEventItem``
- ``StatusActivityPubEventResult``
- ``StatusActivityPubEventType``
- ``StatusActorRecipient``
- ``StatusBookmark``
- ``StatusEmoji``
- ``StatusEmojiHistory``
- ``StatusFavourite``
- ``StatusHashtag``
- ``StatusHashtagHistory``
- ``StatusHistory``
- ``StatusMention``
- ``StatusMentionHistory``
- ``StatusRecipient``
- ``StatusRecipientType``
- ``StatusVisibility``
- ``SuspendedServer``
- ``TimelineKind``
- ``TimelineMarker``
- ``TrendingHashtag``
- ``TrendingPeriod``
- ``TrendingStatus``
- ``TrendingUser``
- ``TrustedDevice``
- ``TrustedDeviceToken``
- ``TwoFactorToken``
- ``User``
- ``UserAlias``
- ``UserBlockedUser``
- ``UserBlockedDomain``
- ``UserDirectConversation``
- ``UserFollowedHashtag``
- ``UserHashtag``
- ``UserMute``
- ``UserRole``
- ``UserSetting``
- ``UserStatus``
- ``UserStatusType``
- ``UserType``

### Queue Drivers

- ``EchoQueuesDriver``
- ``EchoQueue``

### Other

- ``ExecutionContext``
- ``Constants``
- ``Entrypoint``
- ``Password``
