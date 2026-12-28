//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

public struct NodeInfoSoftwareDto {
    public let name: String
    public let version: String
    public let repository: String?
    public let homepage: String?

    public init(name: String, version: String, repository: String? = nil, homepage: String? = nil) {
        self.name = name
        self.version = version
        self.repository = repository
        self.homepage = homepage
    }
}

extension NodeInfoSoftwareDto: Codable { }
extension NodeInfoSoftwareDto: Sendable { }
