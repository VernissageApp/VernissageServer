//
//  https://mczachurski.dev
//  Copyright © 2024 Marcin Czachurski and the repository contributors.
//  Licensed under the Apache License 2.0.
//

@testable import VernissageServer
import Testing

@Suite("String hashtags tests")
struct StringHashtagsTests {
    
    @Test
    func `Array of hashtags should be empty when string not contain any hashtags`() async throws {
        
        // Arrange.
        let content = "This is content without hashtags"
        
        // Act.
        let hashtags = content.getHashtags()
        
        // Assert.
        #expect(hashtags.isEmpty, "Array should be empty")
    }
    
    @Test
    func `Array of hashtags should contain hastags when string contains hashtags`() async throws {
        
        // Arrange.
        let content = "This is content without hashtags #black #white"
        
        // Act.
        let hashtags = content.getHashtags()
        
        // Assert.
        #expect(hashtags.count == 2, "Array should contain two hashtags")
        #expect(hashtags.contains("black"), "Array should contain black hashtag")
        #expect(hashtags.contains("white"), "Array should contain white hashtag")
    }
    
    @Test
    func `Array of hashtags should contain unique hastags when string contains duplicated hashtags`() async throws {
        
        // Arrange.
        let content = "This is content without hashtags #black #white #Black #BLACK"
        
        // Act.
        let hashtags = content.getHashtags()
        
        // Assert.
        #expect(hashtags.count == 2, "Array should contain two hashtags")
        #expect(hashtags.contains("black"), "Array should contain black hashtag")
        #expect(hashtags.contains("white"), "Array should contain white hashtag")
    }
    
    @Test
    func `Hashtag with special characters should be recognized`() async throws {
        
        // Arrange.
        let content = "This is content without hashtags #palazzodellaciviltàltaliana #zażółć #gëślå #jaźń #year2024_test"
        
        // Act.
        let hashtags = content.getHashtags()
        
        // Assert.
        #expect(hashtags.count == 5, "Array should contain two hashtags")
        #expect(hashtags.contains("palazzodellaciviltàltaliana"), "Array should contain black hashtag")
        #expect(hashtags.contains("zażółć"), "Array should contain black hashtag")
        #expect(hashtags.contains("gëślå"), "Array should contain white hashtag")
        #expect(hashtags.contains("jaźń"), "Array should contain white hashtag")
        #expect(hashtags.contains("year2024_test"), "Array should contain white hashtag")
    }

    // FEP-eb48 examples. Repeated hashtags are returned only once.

    @Test
    func `FEP-eb48 hashtag alone`() {
        // Arrange.
        let content = "#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag in quotes`() {
        // Arrange.
        let content = "\"#hashtag\""

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after a space in quotes`() {
        // Arrange.
        let content = "\" #hashtag\""

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtags separated by a slash in parentheses`() {
        // Arrange.
        let content = "(#hashtag/#hashtag)"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 space after the opening parenthesis`() {
        // Arrange.
        let content = "( #hashtag/#hashtag)"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 space before the slash`() {
        // Arrange.
        let content = "( #hashtag /#hashtag)"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 spaces around the slash`() {
        // Arrange.
        let content = "( #hashtag / #hashtag)"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after hyphen`() {
        // Arrange.
        let content = "-#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after underscore`() {
        // Arrange.
        let content = "_#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after exclamation mark`() {
        // Arrange.
        let content = "!#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after question mark`() {
        // Arrange.
        let content = "?#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after at sign`() {
        // Arrange.
        let content = "@#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after semicolon`() {
        // Arrange.
        let content = ";#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after comma`() {
        // Arrange.
        let content = ",#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after period and apostrophe`() {
        // Arrange.
        let content = ".'#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after opening square bracket`() {
        // Arrange.
        let content = "[#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after ampersand`() {
        // Arrange.
        let content = "&#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }

    @Test
    func `FEP-eb48 hashtag after caret`() {
        // Arrange.
        let content = "^#hashtag"

        // Act.
        let hashtags = content.getHashtags()

        // Assert.
        #expect(hashtags == ["hashtag"])
    }
}
