import Testing

@testable import ColimaCore

@Test func anEmptyOrBlankQueryMatchesEverything() {
  #expect(SearchQuery("").isEmpty)
  #expect(SearchQuery("  \t").isEmpty)
  #expect(SearchQuery(" ").matches([]))
}

@Test func matchingIgnoresCaseAndLooksInEveryField() {
  let query = SearchQuery("POSTGRES")
  #expect(query.matches(["db-1", "postgres:17"]))
  #expect(!query.matches(["db-1", "redis:7"]))
}

@Test func everyTermMustMatchButNotInTheSameField() {
  #expect(SearchQuery("db 5432").matches(["shop-db-1", "5432"]))
  #expect(!SearchQuery("db 5433").matches(["shop-db-1", "5432"]))
}
