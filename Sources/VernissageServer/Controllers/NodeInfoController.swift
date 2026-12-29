//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Vapor
import ActivityPubKit

extension NodeInfoController: RouteCollection {
    
    @_documentation(visibility: private)
    static let uri: PathComponent = .constant("nodeinfo")
    
    func boot(routes: RoutesBuilder) throws {
        let nodeInfoGroup = routes
            .grouped("api")
            .grouped("v1")
            .grouped(NodeInfoController.uri)
        
            .grouped(EventHandlerMiddleware(.webfinger))
            .grouped(CacheControlMiddleware(.public()))

        nodeInfoGroup.get("2.0", use: nodeinfo20)
        nodeInfoGroup.get("2.1", use: nodeinfo21)
    }
}

/// Publishes server software, registration settings and local usage statistics through NodeInfo.
///
/// Clients can discover the supported versions at `/.well-known/nodeinfo`.
///
/// > Important: Base controller URL: `/api/v1/nodeinfo`.
struct NodeInfoController {

    /// Returns the server's NodeInfo 2.0 document.
    ///
    /// Clients can read the software name and version, supported protocols and services, registration status,
    /// local usage statistics, server name and description.
    ///
    /// > Important: Endpoint URL: `/api/v1/nodeinfo/2.0`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl -H "Accept: application/json" "https://example.com/api/v1/nodeinfo/2.0"
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "openRegistrations": true,
    ///     "services": {
    ///         "inbound": [],
    ///         "outbound": []
    ///     },
    ///     "protocols": [
    ///         "activitypub"
    ///     ],
    ///     "software": {
    ///         "name": "vernissage",
    ///         "version": "1.0"
    ///     },
    ///     "usage": {
    ///         "users": {
    ///             "total": 2,
    ///             "activeMonth": 2,
    ///             "activeHalfyear": 2
    ///         },
    ///         "localComments": 0,
    ///         "localPosts": 0
    ///     },
    ///     "metadata": {
    ///         "nodeName": "Example Photos",
    ///         "nodeDescription": "A community for photographers."
    ///     },
    ///     "version": "2.0"
    /// }
    /// ```
    ///
    /// - Parameter request: The incoming HTTP request.
    /// - Returns: The [NodeInfo 2.0 document](https://nodeinfo.diaspora.software/ns/schema/2.0) in JSON format.
    @Sendable
    func nodeinfo20(request: Request) async throws -> NodeInfoDto {
        let software = NodeInfoSoftwareDto(name: Constants.name.lowercased(), version: Constants.version)
        return try await self.nodeInfo(request: request, version: "2.0", software: software)
    }

    /// Returns the server's NodeInfo 2.1 document.
    ///
    /// The document includes software details, supported protocols and services, registration status,
    /// local usage statistics, server name and description. It also exposes the project repository and homepage,
    /// federation status and ActivityPub actor IDs of local administrators. The Content-Type header identifies the 2.1 schema.
    ///
    /// > Important: Endpoint URL: `/api/v1/nodeinfo/2.1`.
    ///
    /// **CURL request:**
    ///
    /// ```bash
    /// curl -H "Accept: application/json" "https://example.com/api/v1/nodeinfo/2.1"
    /// ```
    ///
    /// **Example response body:**
    ///
    /// ```json
    /// {
    ///     "openRegistrations": true,
    ///     "services": {
    ///         "inbound": [],
    ///         "outbound": []
    ///     },
    ///     "protocols": [
    ///         "activitypub"
    ///     ],
    ///     "software": {
    ///         "name": "vernissage",
    ///         "version": "1.0",
    ///         "repository": "https://github.com/VernissageApp/VernissageServer",
    ///         "homepage": "https://joinvernissage.org"
    ///     },
    ///     "usage": {
    ///         "users": {
    ///             "total": 2,
    ///             "activeMonth": 2,
    ///             "activeHalfyear": 2
    ///         },
    ///         "localComments": 0,
    ///         "localPosts": 0
    ///     },
    ///     "metadata": {
    ///         "nodeName": "Example Photos",
    ///         "nodeDescription": "A community for photographers.",
    ///         "federation": {
    ///             "enabled": true
    ///         },
    ///         "staffAccounts": [
    ///             "https://example.com/actors/alice"
    ///         ]
    ///     },
    ///     "version": "2.1"
    /// }
    /// ```
    ///
    /// - Parameter request: The incoming HTTP request.
    /// - Returns: The [NodeInfo 2.1 document](https://nodeinfo.diaspora.software/ns/schema/2.1) in JSON format.
    @Sendable
    func nodeinfo21(request: Request) async throws -> Response {
        let software = NodeInfoSoftwareDto(name: Constants.name.lowercased(),
                                           version: Constants.version,
                                           repository: "https://github.com/VernissageApp/VernissageServer",
                                           homepage: "https://joinvernissage.org")
        let document = try await self.nodeInfo(request: request, version: "2.1", software: software)
        let response = try await document.encodeResponse(for: request)
        response.headers.replaceOrAdd(name: .contentType, value: #"application/json; profile="http://nodeinfo.diaspora.software/ns/schema/2.1#""#)
        return response
    }

    private func nodeInfo(request: Request, version: String, software: NodeInfoSoftwareDto) async throws -> NodeInfoDto {
        let nodeInfoCacheKey = "NodeInfoDto:metadata:\(version)"

        if let nodeInfoFromCache: NodeInfoDto = try? await request.cache.get(nodeInfoCacheKey) {
            return nodeInfoFromCache
        }
        
        let applicationSettings = request.application.settings.cached
        let isRegistrationOpened = applicationSettings?.isRegistrationOpened ?? false
        let nodeName = applicationSettings?.webTitle ?? "unknown"
        let nodeDescription = applicationSettings?.webDescription ?? "unknown"
        
        let usersService = request.application.services.usersService
        let totalUsers =  try await usersService.count(sinceLastLoginDate: nil, on: request.db)
        let activeMonth =  try await usersService.count(sinceLastLoginDate: Date.monthAgo, on: request.db)
        let activeHalfyear = try await usersService.count(sinceLastLoginDate: Date.halfYearAgo, on: request.db)
        
        let statusesService = request.application.services.statusesService
        let localPosts = try await statusesService.count(onlyComments: false, on: request.db)
        let localComments = try await statusesService.count(onlyComments: true, on: request.db)
        
        let metadata: NodeInfoMetadataDto
        if version == "2.1" {
            let staffAccounts = try await usersService.administratorActorIds(on: request.db)
            metadata = NodeInfoMetadataDto(nodeName: nodeName,
                                           nodeDescription: nodeDescription,
                                           federation: .init(enabled: true),
                                           staffAccounts: staffAccounts)
        } else {
            metadata = NodeInfoMetadataDto(nodeName: nodeName, nodeDescription: nodeDescription)
        }

        let nodeInfoDto = NodeInfoDto(version: version,
                                      openRegistrations: isRegistrationOpened,
                                      software: software,
                                      protocols: ["activitypub"],
                                      services: NodeInfoServicesDto(outbound: [], inbound: []),
                                      usage: NodeInfoUsageDto(users: NodeInfoUsageUsersDto(total: totalUsers,
                                                                                           activeMonth: activeMonth,
                                                                                           activeHalfyear: activeHalfyear),
                                                              localPosts: localPosts,
                                                              localComments: localComments),
                                      metadata: metadata)

        try? await request.cache.set(nodeInfoCacheKey, to: nodeInfoDto, expiresIn: .minutes(10))
        return nodeInfoDto
    }
}
