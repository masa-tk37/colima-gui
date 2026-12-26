import Testing

@testable import ColimaCore

@Test(arguments: [
  ("Up 11 hours", "Up 11 hours"),
  ("Up 11 hours (healthy)", "Up 11 hours"),
  ("Up 2 minutes (unhealthy)", "Up 2 minutes"),
  ("Up 3 seconds (health: starting)", "Up 3 seconds"),
  ("Up 5 minutes (Paused)", "Up 5 minutes (Paused)"),
])
func healthIsLeftToItsOwnField(engineText: String, expected: String) throws {
  let status = try #require(ContainerStatus(engineText: engineText))
  #expect(status.text == expected)
  #expect(status.exitCode == nil)
}

@Test(arguments: [
  ("Exited (0) 11 hours ago", 0), ("Exited (137) 8 seconds ago", 137),
  ("Restarting (1) 5 seconds ago", 1),
])
func theExitCodeIsReadFromTheStatus(engineText: String, code: Int) throws {
  let status = try #require(ContainerStatus(engineText: engineText))
  #expect(status.text == engineText)
  #expect(status.exitCode == code)
}

@Test(arguments: ["", "Created"])
func aStatusThatAddsNothingToTheStateIsAbsent(engineText: String) {
  #expect(ContainerStatus(engineText: engineText) == nil)
}

@Test func healthIsAbsentWithoutAHealthCheck() {
  #expect(ContainerHealth(dockerHealth: "none") == nil)
  #expect(ContainerHealth(dockerHealth: "") == nil)
  #expect(ContainerHealth(dockerHealth: "starting") == .starting)
  #expect(ContainerHealth(dockerHealth: "healthy") == .healthy)
  #expect(ContainerHealth(dockerHealth: "unhealthy") == .unhealthy)
}
