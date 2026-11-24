# swmpc

Native MPD (Music Player Daemon) client for macOS and iOS (macOS 27.1+, iOS 27.1+).

## Project Structure

- `swmpc/`: Main macOS and iOS SwiftUI application.
  - `Views/`: SwiftUI views (Content, Controls, Detail, Popover, Settings).
  - `Models/`: State management, MPD connection manager (`MPD.swift`), streaming, navigation.
  - `Intents/`: App Intents and App Shortcuts.
  - `Localizable.xcstrings`: Localization string catalog.
- `widget/`: WidgetKit extension (widgets for macOS desktop and iOS Home/Lock screens).
- `Packages/MPDKit/`: Core Swift package implementing the MPD client protocol (0.21+ floor).
- `Packages/Shared/`: Shared models and configurations across targets.

## Commands

### Xcode
Always use the Xcode MCP server (`mcp__xcode__*` tools) for building, running, previews, tests and diagnostics. If it is unavailable or fails, stop and ask the user to reconnect it rather than falling back to other tools.

Only build when you think a change might not work (e.g. new or unfamiliar APIs, non-trivial type-checking, cross-platform `#if` changes). Don't build routinely after every edit.

### MPDKit tests
```bash
swift test --package-path Packages/MPDKit
```

## Conventions

- **State & Concurrency**: Use Swift Observation (`@Observable`) and modern async/await. Keep views declarative and delegate operations to models.
- **Platform Separation**: Isolate platform-specific frameworks and UI using `#if os(macOS)` and `#if os(iOS)` (e.g. `AppKit` is macOS-only).
- **SF Symbols**: Use type-safe symbols via `SFSafeSymbols` (`Image(systemSymbol: ...)`), avoid stringly-typed system names.
- **Localization**: Localize user-facing copy using `LocalizedStringResource` and update `swmpc/Localizable.xcstrings`.
- **MPD Protocol**: Protocol floor is 0.21. Gate commands and tag narrowing behind protocol version checks when requiring newer MPD releases (e.g., 0.22, 0.24).
- **Testing**: Run MPDKit tests when changing MPDKit. Build through the Xcode MCP server only when a change might not work.
