import SwiftUI

public struct SidebarNavigationCommands: Commands {
  @Binding private var selection: SidebarItem
  private let isAvailable: () -> Bool
  private let showMainWindow: () -> Void

  /// `isAvailable` is read in the menu's body so it tracks observable state such as `AppWindows.mainWindowHasSheet`.
  public init(
    selection: Binding<SidebarItem>, isAvailable: @escaping () -> Bool,
    showMainWindow: @escaping () -> Void
  ) {
    _selection = selection
    self.isAvailable = isAvailable
    self.showMainWindow = showMainWindow
  }

  public var body: some Commands {
    let isDisabled = !isAvailable()
    CommandGroup(after: .sidebar) {
      Divider()
      ForEach(SidebarItem.allCases, id: \.self) { item in
        Button {
          show(item)
        } label: {
          Label(item.title, systemImage: item.systemImage)
        }
        .keyboardShortcut(item.shortcutKey, modifiers: .command)
        .disabled(isDisabled)
      }
    }
    CommandGroup(replacing: .appSettings) {
      Button(LocalizedStringResource("Settings…", bundle: #bundle)) { show(.settings) }
        .keyboardShortcut(",", modifiers: .command)
        .disabled(isDisabled)
    }
  }

  private func show(_ item: SidebarItem) {
    selection = item
    showMainWindow()
  }
}
