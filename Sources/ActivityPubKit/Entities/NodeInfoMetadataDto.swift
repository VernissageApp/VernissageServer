//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

public struct NodeInfoMetadataDto {
    public let nodeName: String
    public let nodeDescription: String
    public let federation: Federation?
    public let staffAccounts: [String]?

    public struct Federation: Codable, Sendable {
        public let enabled: Bool

        public init(enabled: Bool) {
            self.enabled = enabled
        }
    }

    public init(nodeName: String, nodeDescription: String, federation: Federation? = nil, staffAccounts: [String]? = nil) {
        self.nodeName = nodeName
        self.nodeDescription = nodeDescription
        self.federation = federation
        self.staffAccounts = staffAccounts
    }
}

extension NodeInfoMetadataDto: Codable { }
extension NodeInfoMetadataDto: Sendable { }
