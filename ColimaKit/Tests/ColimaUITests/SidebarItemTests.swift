import SwiftUI
import Testing

@testable import ColimaUI

@Suite(.timeLimit(.minutes(1)))
struct SidebarItemTests {
  @Test func existingItemsKeepTheirShortcutsAndMachinesIsSeventh() {
    let keys = SidebarItem.allCases.map { String($0.shortcutKey.character) }
    #expect(keys == ["1", "2", "3", "4", "5", "6", "7"])
    #expect(
      SidebarItem.allCases == [
        .overview, .settings, .containers, .images, .volumes, .networks, .machines,
      ])
    #expect(SidebarItem.overview.shortcutKey == KeyEquivalent("1"))
    #expect(SidebarItem.networks.shortcutKey == KeyEquivalent("6"))
    #expect(SidebarItem.machines.shortcutKey == KeyEquivalent("7"))
  }

  @Test func colimaGroupComesFirstAndMachinesComeLast() {
    #expect(SidebarItem.Group.allCases == [.colima, .docker, .linuxMachines])
    #expect(SidebarItem.Group.colima.items == [.overview, .settings])
    #expect(SidebarItem.Group.docker.items == [.containers, .images, .volumes, .networks])
    #expect(SidebarItem.Group.linuxMachines.items == [.machines])
  }

  @Test func everyItemBelongsToExactlyOneGroup() {
    let grouped = SidebarItem.Group.allCases.flatMap(\.items)
    #expect(grouped.count == SidebarItem.allCases.count)
    #expect(Set(grouped) == Set(SidebarItem.allCases))
  }
}
