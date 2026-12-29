# Colima GUI

A macOS app for operating a [Colima](https://github.com/abiosoft/colima) VM and the Docker engine inside it without the command line.
Also manages general-purpose Linux machines run directly on [Lima](https://github.com/lima-vm/lima).

## Features

- VM lifecycle: start, stop, restart, create, and recreate the `default` profile
- Edit VM CPU / memory / disk, chart CPU and memory usage, and show Docker disk usage
- Containers and Compose projects: list, search, start, stop, restart, delete, inspect, logs (search, timestamps, save), and stats; open a shell in the terminal app
- Images, volumes, and networks: list, search, remove, and prune; prune the build cache
- Window and menu bar UI, with running containers and Linux machines in the menu; the app stays resident after the window closes
- VM commands run in a background launch agent, so an in-flight operation survives app quit
- Linux machines: create from a distribution template, start, stop, delete, edit resources and file shares, and open a shell in Terminal.app, Ghostty, or another terminal app

## Requirements

- Apple Silicon Mac, macOS 27.3 or later
- [Colima](https://github.com/abiosoft/colima) 0.10.3 with the `default` profile (Docker runtime)
- [Lima](https://github.com/lima-vm/lima) 2.3.0

Install both with Homebrew. The app runs them from `/opt/homebrew/bin` and does not install or update them.

## Development

### Prerequisites

- Xcode 27.3

### Build

```bash
make build    # Debug build
make release  # Release build: build/DerivedData/Build/Products/Release/ColimaGUI.app
```

### Test & Format

```bash
make test     # swift test in ColimaKit
make format   # swift format with .swift-format
```

Live tests against a real Colima and Docker socket run only with `COLIMA_GUI_LIVE_TESTS=1`.

### Dependency Updates

Dependabot checks the direct Swift dependencies and GitHub Actions weekly. Transitive Swift dependencies get pull requests only for security fixes.
CI builds the app and runs the tests on every pull request, then merges Dependabot's minor and patch updates. Merge major updates by hand.

## Tech Stack

- **UI**: SwiftUI + Swift Charts + `MenuBarExtra` (Swift 6, strict concurrency)
- **Packages**: `ColimaKit` split into `ColimaCore` (ports, screen models) / `ColimaProcess` / `ColimaAdapters` / `ColimaUI`
- **VM commands**: `ColimaGUIAgent` launch agent (`SMAppService`) over XPC
- **Docker**: Docker Engine API over the Unix socket via AsyncHTTPClient
- **Linux machines**: `limactl` with an isolated `LIMA_HOME`
- **Formatter**: swift-format
