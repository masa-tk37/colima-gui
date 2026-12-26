import Testing

@testable import ColimaCore

@Test func anEnvironmentEntrySplitsAtTheFirstEqualsSign() {
  let entry = EnvironmentVariable(entry: "URL=postgres://a?b=c")
  #expect(entry.name == "URL")
  #expect(entry.value == "postgres://a?b=c")
}

@Test func anEnvironmentEntryWithoutAValueIsEmpty() {
  #expect(EnvironmentVariable(entry: "FLAG") == EnvironmentVariable(name: "FLAG", value: ""))
}

@Test func printingAVariableNeverShowsItsValue() {
  let secret = EnvironmentVariable(name: "TOKEN", value: "hunter2")
  #expect(!"\(secret)".contains("hunter2"))
  #expect(!String(reflecting: secret).contains("hunter2"))
}

@Test func anArgumentThatNeedsQuotingIsQuotedInTheCommandLine() {
  let configuration = ContainerConfiguration(command: ["sh", "-c", "echo 'hi'; exit 1", ""])
  #expect(configuration.commandLine == #"sh -c 'echo '\''hi'\''; exit 1' ''"#)
}
