//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Foundation
import RegexBuilder
import Ink

extension String {
    public func html(baseAddress: String, wrapInParagraph: Bool = false, userNameMaps: [String: String]? = nil) -> String {
        var lines = self
            .normalizingNewLines()
            .escapingHtmlAngleBrackets()
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map({ String($0) })
        
        for (index, line) in lines.enumerated() {
            lines[index] = line
                .convertUrlsIntoHtml()
                .convertUsernamesIntoHtml(baseAddress: baseAddress, userNameMaps: userNameMaps)
                .convertTagsIntoHtml(baseAddress: baseAddress)
        }
        
        let converted = lines.joined(separator: "<br />")

        if wrapInParagraph {
            return "<p>\(converted)</p>"
        }

        return converted
    }
    
    public func markdownHtml(baseAddress: String) -> String {
        var lines = self
            .normalizingNewLines()
            .split(separator: "\n")
            .map({ String($0) })
        
        for (index, line) in lines.enumerated() {
            lines[index] = line
                .convertUrlsIntoHtml()
                .convertTagsIntoMarkdown(baseAddress: baseAddress)
                .convertUsernamesIntoMarkdown(baseAddress: baseAddress)
        }
        
        let converted = lines.joined(separator: "<br />")
        return converted.convertMarkdownToHtml()
    }
    
    public func convertMarkdownToHtml() -> String {
        let parser = MarkdownParser()
        return parser.html(from: self)
    }

    private func normalizingNewLines() -> String {
        self
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    func escapingHtmlAngleBrackets() -> String {
        self
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
    
    private func convertTagsIntoMarkdown(baseAddress: String) -> String {
        return self.replacingHashtags { prefix, tag in
            // Ink interprets an exclamation mark followed by a link as an image.
            let escapedPrefix = prefix == "!" ? "\\!" : String(prefix)
            return "\(escapedPrefix)[#\(tag)](\(baseAddress)/tags/\(tag))"
        }
    }
    
    private func convertUsernamesIntoMarkdown(baseAddress: String) -> String {
        let usernamePattern = #/(?<prefix>^|[ +\-=!<>,\.:;*"'{}]{1})(?<username>@[a-zA-Z0-9(_)]{1,})(?<domain>[@a-zA-Z0-9_\-\.]{0,})/#
        return self.replacing(usernamePattern) { match in
            let domain = match.domain.isEmpty ? baseAddress : "https://\(String(match.domain).deletingPrefix("@"))"
            return "\(match.prefix)[\(match.username)\(match.domain)](\(domain)/\(match.username))"
        }
    }

    private func convertTagsIntoHtml(baseAddress: String) -> String {
        return self.replacingHashtags { prefix, tag in
            "\(prefix)<a href=\"\(baseAddress)/tags/\(tag)\" rel=\"tag\" class=\"mention hashtag\">#\(tag)</a>"
        }
    }
    
    private func convertUsernamesIntoHtml(baseAddress: String, userNameMaps: [String: String]?) -> String {
        let usernamePattern = #/(?<prefix>^|[ +\-=!<>,\.:;*"'{}]{1})(?<username>@[\w](?:[\w\.+-]*[\w])?)(?<domain>@[\w](?:[\w\.+-]*[\w])?){0,}/#
        return self.replacing(usernamePattern) { match in
            let matchedDomain =  match.domain ?? ""
            let domain = matchedDomain.isEmpty ? baseAddress : "https://\(String(matchedDomain).deletingPrefix("@"))"
            
            let accountNormalized = "\(match.username)\(matchedDomain)".trimmingPrefix("@").uppercased()
            let href = userNameMaps?[accountNormalized] ?? "\(domain)/\(match.username)"

            return "\(match.prefix)<a href=\"\(href)\" class=\"username\" target=\"_blank\">\(match.username)\(matchedDomain)</a>"
        }
    }
    
    private func convertUrlsIntoHtml() -> String {
        return self.replacing(inlineLinkPattern) { match in
            guard let address = match.address else {
                return String(match.0)
            }

            let withoutSchema = address.replacingOccurrences(of: "https://", with: "")
            return "\(match.urlPrefix ?? "")<a href=\"\(address)\" rel=\"me nofollow noopener noreferrer\" class=\"url\" target=\"_blank\"><span class=\"invisible\">https://</span>\(withoutSchema)</a>"
        }
    }
        
    private func isCorrectUrl(domain: String) -> Bool {
        if let url = URL(string: domain), url.host != nil {
            return true
        }
        
        return false
    }
}
