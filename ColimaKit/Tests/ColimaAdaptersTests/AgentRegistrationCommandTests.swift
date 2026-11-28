import Testing

@testable import ColimaAdapters

@Suite("Agent replacement deferral")
struct AgentReplacementDeferralTests {
  @Test func anUnrelatedForegroundColimaDoesNotBlockReplacement() async {
    let waits = await AgentUpdater.replacementMustWait(
      appPID: 100,
      processIDs: { name in
        switch name {
        case "ColimaGUI": [100]
        case "ColimaGUIAgent": [200]
        case "colima": [300]
        default: nil
        }
      },
      hasChildren: { pid in pid == 200 ? false : nil })

    #expect(!waits)
  }

  @Test(arguments: [true as Bool?, nil])
  func aChildOrAnUnreadableChildListBlocksReplacement(hasChildren: Bool?) async {
    let waits = await AgentUpdater.replacementMustWait(
      appPID: 100, processIDs: { $0 == "ColimaGUI" ? [100] : [200] },
      hasChildren: { _ in hasChildren })

    #expect(waits)
  }

  @Test(arguments: [[100, 101] as [Int32]?, nil])
  func anotherGUIOrAnUnreadableProcessListBlocksReplacement(apps: [Int32]?) async {
    let waits = await AgentUpdater.replacementMustWait(
      appPID: 100, processIDs: { $0 == "ColimaGUI" ? apps : [200] },
      hasChildren: { _ in false })

    #expect(waits)
  }
}
