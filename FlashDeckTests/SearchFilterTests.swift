import XCTest
@testable import FlashDeck

final class FuzzyMatcherTests: XCTestCase {
    func testSubstringMatch() {
        XCTAssertTrue(FuzzyMatcher.matches("dns", in: "What is DNS resolution?"))
    }

    func testCaseAndDiacriticInsensitive() {
        XCTAssertTrue(FuzzyMatcher.matches("CAFE", in: "Le café est bon"))
    }

    func testTypoTolerance() {
        XCTAssertTrue(FuzzyMatcher.matches("recieve", in: "to receive a packet"))
        XCTAssertTrue(FuzzyMatcher.matches("netwrok", in: "computer network"))
    }

    func testShortTermsRequireExactSubstring() {
        XCTAssertFalse(FuzzyMatcher.matches("cat", in: "cut bat"))
        XCTAssertTrue(FuzzyMatcher.matches("cat", in: "concatenate"))
    }

    func testNoFalsePositiveOnDistantWords() {
        XCTAssertFalse(FuzzyMatcher.matches("mitochondria", in: "What is DNS?"))
    }
}

final class SearchFilterTests: XCTestCase {
    func testParseStructuredTokens() {
        let filter = SearchFilter.parse("tag:japanese difficulty:hard due:today status:new folder:languages deck:n5 kanji")
        XCTAssertEqual(filter.tagTerms, ["japanese"])
        XCTAssertEqual(filter.difficultyTerms, ["hard"])
        XCTAssertEqual(filter.dueScopes, [.today])
        XCTAssertEqual(filter.states, [.new])
        XCTAssertEqual(filter.folderTerms, ["languages"])
        XCTAssertEqual(filter.deckTerms, ["n5"])
        XCTAssertEqual(filter.textTerms, ["kanji"])
    }

    func testQuotedPhraseStaysTogether() {
        let tokens = SearchFilter.tokenize("\"domain name\" tag:\"computer science\"")
        XCTAssertEqual(tokens, ["domain name", "tag:computer science"])
    }

    func testStatusDueIsTreatedAsDueScope() {
        let filter = SearchFilter.parse("status:due")
        XCTAssertTrue(filter.states.isEmpty)
        XCTAssertEqual(filter.dueScopes, [.any])
    }

    func testInvalidTokenFallsBackToText() {
        let filter = SearchFilter.parse("due:someday")
        XCTAssertEqual(filter.textTerms, ["due:someday"])
    }

    func testMatchesByTagAndState() {
        let card = Card(front: "犬", back: "dog")
        card.tags = ["japanese", "animals"]
        card.state = .new

        XCTAssertTrue(SearchFilter.parse("tag:japanese").matches(card))
        XCTAssertTrue(SearchFilter.parse("status:new").matches(card))
        XCTAssertFalse(SearchFilter.parse("tag:french").matches(card))
        XCTAssertFalse(SearchFilter.parse("status:review").matches(card))
    }

    func testMatchesFreeTextAcrossFields() {
        let card = Card(front: "What is DNS?", back: "Domain Name System")
        card.notes = "Used for hostname resolution"
        XCTAssertTrue(SearchFilter.parse("hostname").matches(card))
        XCTAssertTrue(SearchFilter.parse("domain").matches(card))
        XCTAssertFalse(SearchFilter.parse("mitochondria").matches(card))
    }

    func testMatchesCustomFields() {
        let card = Card(front: "q", back: "a")
        card.customFields = ["mnemonic": "think of a zebra"]
        XCTAssertTrue(SearchFilter.parse("zebra").matches(card))
    }

    func testDueScopes() {
        let now = Date()
        let card = Card(front: "q", back: "a")
        card.state = .review

        card.dueDate = now.addingTimeInterval(-3600)
        XCTAssertTrue(SearchFilter.parse("due:today").matches(card, now: now))
        XCTAssertTrue(SearchFilter.parse("status:due").matches(card, now: now))

        card.dueDate = now.addingTimeInterval(86400 * 3)
        XCTAssertFalse(SearchFilter.parse("due:today").matches(card, now: now))
        XCTAssertTrue(SearchFilter.parse("due:week").matches(card, now: now))

        card.dueDate = now.addingTimeInterval(-86400 * 2)
        XCTAssertTrue(SearchFilter.parse("due:overdue").matches(card, now: now))
    }

    func testCombinedFiltersAreANDed() {
        let card = Card(front: "犬", back: "dog")
        card.tags = ["japanese"]
        card.difficulty = "hard"
        XCTAssertTrue(SearchFilter.parse("tag:japanese difficulty:hard").matches(card))
        XCTAssertFalse(SearchFilter.parse("tag:japanese difficulty:easy").matches(card))
    }
}
