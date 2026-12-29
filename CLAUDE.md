# Project Conventions

- Before building, running tests, or adding a file or an import across `ColimaKit` targets, read `.kiro/steering/tech.md` and `structure.md`: they hold the architecture, target dependency rules, and the test and build commands.
- After editing Swift files, run `make format`: it applies `.swift-format`, and no hook formats Swift.
- When creating or updating the Xcode project (`ColimaGUI.xcodeproj/project.xcproj`), `ColimaKit/Package.swift`, or any build setting, use the current Xcode's recommended values and template defaults. Deviate only where `.kiro/specs/colima-gui/design.md` or `.kiro/specs/linux-machines/design.md` requires it, and record each deviation here:
  - `ENABLE_APP_SANDBOX = NO`: the app runs `/opt/homebrew/bin/colima` and connects to `~/.colima/default/docker.sock`.
  - `SWIFT_VERSION = 6.0` (ColimaGUI and ColimaGUIAgent): the design relies on Swift 6 strict concurrency checking (the Xcode 27.3 templates set 5.0).
  - ColimaGUIAgent has no man-page copy phase: the Command Line Tool template adds an empty one, and the agent ships no man page.
  - ColimaGUI `INFOPLIST_KEY_LSUIElement = YES`: the app shows a Dock icon only while a regular window is open, and a login-item launch starts in the menu bar only.
  - ColimaGUIAgent `PRODUCT_BUNDLE_IDENTIFIER = cc.tk37.ColimaGUI.agent`, `GENERATE_INFOPLIST_FILE = YES`, `CREATE_INFOPLIST_SECTION_IN_BINARY = YES`: the embedded Info.plist fixes the agent's code-signing identifier, which the app's XPC peer requirement names.
  - ColimaGUIAgent `SKIP_INSTALL = YES`: the tool ships only inside the app bundle.
  - ColimaGUI depends on ColimaGUIAgent and has two copy phases: the agent into `Contents/MacOS` (code sign on copy) and `LaunchAgents/cc.tk37.ColimaGUI.agent.plist` into `Contents/Library/LaunchAgents`, where `SMAppService.agent(plistName:)` looks for it.
  - ColimaGUI `INFOPLIST_KEY_NSAppleEventsUsageDescription`: the app sends Apple Events to Ghostty to open a Linux machine shell; without the key macOS denies the request without asking.
- When Xcode is updated, open the project in Xcode and check the Issue navigator for "Update to Recommended Settings" (`xcodebuild` does not report it). If it is shown, apply it there so the recommended settings and `last-upgrade` / `last-swift-update` change together; if nothing is shown, set those two keys to the new Xcode version by hand. Then grep for the old Xcode, macOS, and Swift version strings and update current-state references (`project.xcproj`, `Package.swift`, README, `.kiro/steering/tech.md`, `.kiro/specs/*/design.md`, `DEVELOPER_DIR` in `.github/workflows/ci.yml`), leaving historical records (`research.md`, `design-review.md`, `tasks.md`) unchanged.

# Localization

- When a package view passes a user-facing string, use `Text("…", bundle: #bundle)` or `LocalizedStringResource("…", bundle: #bundle)`: a bare literal is looked up in the app's main bundle and loses its translation.
- When you add or change a user-facing string, run `ColimaKit/Scripts/sync-string-catalogs.sh`, then add the Japanese translation: neither SwiftPM nor xcodebuild writes new keys into the catalogs, and `LocalizationCatalogTests` fails on a missing translation.
