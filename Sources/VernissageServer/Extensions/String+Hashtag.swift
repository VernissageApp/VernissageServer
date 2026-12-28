//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

import Foundation

extension String {
    // Match whole URLs and rendered links first so fragments are never parsed as tags.
    // Protect Markdown fragment destinations and decimal entities before matching hashtags.
    // A trailing colon or semicolon is punctuation. Preserve ports and internal semicolons.
    var inlineLinkPattern: Regex<(Substring, urlPrefix: Substring?, address: Substring?, prefix: Substring?, tag: Substring?)> {
        #/
        <a\ [^>]*>.*?<\/a>
        | (?<urlPrefix>^|[\s+\-=!<>,\.:;*"'{}()\[\]])(?<address>https?:\/\/(?:(?![:;](?=\s|$))[^\s<>(){}\[\]"'*]|\([^\s()<>]*\))+)
        | \]\(\#[^\s)]*\)
        | &\#[0-9]+;
        | (?<prefix>^|[^\p{L}\p{N}\#])\#(?<tag>(?=_*[a-zA-Z\u00C0-\u024F\u1E00-\u1EFF0-9])[a-zA-Z\u00C0-\u024F\u1E00-\u1EFF0-9_]+)
        /#
    }

    public func getHashtags() -> [String] {
        var seen = Set<String>()
        // The input is plain text. Only anchors produced by the formatter should be skipped.
        return self.escapingHtmlAngleBrackets().matches(of: inlineLinkPattern).compactMap { match in
            guard let tag = match.tag, seen.insert(tag.uppercased()).inserted else {
                return nil
            }

            return String(tag)
        }
    }

    func replacingHashtags(with replacement: (Substring, Substring) -> String) -> String {
        self.replacing(inlineLinkPattern) { match in
            guard let tag = match.tag else {
                return String(match.0)
            }

            return replacement(match.prefix ?? "", tag)
        }
    }
}
