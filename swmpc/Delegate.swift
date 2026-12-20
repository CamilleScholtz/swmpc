//
//  Delegate.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/11/2024.
//

import AppIntents
import ButtonKit
import MPDKit
import SwiftUI
#if os(macOS)
    import SFSafeSymbols
#endif

@main
struct Delegate: App {
    #if os(macOS)
        @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
        @Environment(\.openWindow) private var openWindow
    #endif

    #if os(iOS)
        static let serverManager = ServerManager()
        static let mpd = MPD()
    #endif

    /// Navigation state for the app's only window. swmpc keeps a single
    /// main window, so this state can live at the app level.
    let navigator = NavigationManager()

    init() {
        AppShortcuts.updateAppShortcutParameters()

        // Start resolving the storefront before any view asks for it.
        _ = StorefrontManager.shared
    }

    var body: some Scene {
        WindowGroup {
            AppView()
                .environment(navigator)
            #if os(iOS)
                .environment(Delegate.serverManager)
                .environment(Delegate.mpd)
            #elseif os(macOS)
                .environment(appDelegate.serverManager)
                .environment(appDelegate.mpd)
            #endif
                .onOpenURL { url in
                    handleURL(url)
                }
                // Route opened URLs to the existing window instead of
                // opening another one.
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        #if os(macOS)
        .commands {
            // swmpc has one main window; remove File > New Window.
            CommandGroup(replacing: .newItem) {}

            CommandGroup(replacing: .appInfo) {
                Button("About swmpc") {
                    openWindow(id: "about")
                }
            }
            PlaybackCommands(mpd: appDelegate.mpd, navigator: navigator)

            if let playlists = appDelegate.mpd.playlists.playlists {
                CommandMenu("Playlists") {
                    Menu("Load Playlist", systemImage: SFSymbol.musicNoteList.rawValue) {
                        ForEach(playlists) { playlist in
                            AsyncButton(playlist.name) {
                                try await ConnectionManager.command {
                                    try await $0.loadPlaylist(playlist)
                                }
                            }
                        }
                    }
                }
            }
        }
        #endif

        #if os(macOS)
            Settings {
                SettingsView()
                    .environment(appDelegate.serverManager)
                    .environment(appDelegate.mpd)
            }

            Window("About swmpc", id: "about") {
                AboutView()
                    .environment(appDelegate.mpd)
                    .toolbar(removing: .title)
                    .toolbarBackground(.hidden, for: .windowToolbar)
                    .windowMinimizeBehavior(.disabled)
            }
            .windowBackgroundDragBehavior(.enabled)
            .windowResizability(.contentSize)
            .restorationBehavior(.disabled)
        #endif
    }

    private func handleURL(_ url: URL) {
        guard url.scheme == "swmpc" else { return }

        switch url.host {
        #if os(iOS)
            case "nowplaying":
                navigator.showNowPlaying = true
        #endif
        case "toggle":
            #if os(iOS)
                let mpd = Delegate.mpd
            #elseif os(macOS)
                let mpd = appDelegate.mpd
            #endif
            Task {
                try? await ConnectionManager.command {
                    try await $0.pause(mpd.status.isPlaying)
                }
            }
        default:
            break
        }
    }
}

#if os(macOS)
    final class AppDelegate: NSObject, NSApplicationDelegate {
        private(set) static var shared: AppDelegate?

        let serverManager = ServerManager()
        let mpd = MPD()

        private lazy var popoverAnchor = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        private lazy var statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let popover = NSPopover()

        private var changeImageTask: Task<Void, Never>?

        @AppStorage(Setting.showStatusBar) var showStatusBar = true
        @AppStorage(Setting.showStatusbarSong) var showStatusbarSong = true

        enum MenuAction: Int {
            case play = 100
            case pause = 101
            case nextSong = 102
            case previousSong = 103
            case addToFavorites = 104
        }

        func applicationDidFinishLaunching(_: Notification) {
            AppDelegate.shared = self

            // swmpc has one main window, so don't offer window tabs (which
            // would let a second window be opened with New Tab).
            NSWindow.allowsAutomaticWindowTabbing = false

            if showStatusBar {
                configureStatusItem()
                configurePopover()
            }

            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleStatusBarSettingChanged),
                name: .statusBarSettingChangedNotification,
                object: nil,
            )
        }

        func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
            guard showStatusBar else {
                return .terminateNow
            }

            popover.performClose(nil)

            // On macOS 27, MenuBarAgent resurrects apps whose status items
            // are still registered when the process exits. Remove them and
            // delay termination so the cross-process removal lands first.
            NSStatusBar.system.removeStatusItem(popoverAnchor)
            NSStatusBar.system.removeStatusItem(statusItem)

            Task {
                try? await Task.sleep(for: .milliseconds(150))
                NSApplication.shared.reply(toApplicationShouldTerminate: true)
            }

            return .terminateLater
        }

        func applicationDockMenu(_: NSApplication) -> NSMenu? {
            let menu = NSMenu()

            let playPauseItem = NSMenuItem(
                title: mpd.status.isPlaying
                    ? String(localized: "Pause")
                    : String(localized: "Play"),
                action: #selector(AppDelegate.handleMenuItemAction(_:)),
                keyEquivalent: "",
            )
            playPauseItem.tag = mpd.status.isPlaying ? MenuAction.pause.rawValue : MenuAction.play.rawValue
            playPauseItem.image = NSImage(systemSymbol: mpd.status.isPlaying ? .pauseFill : .playFill)
            menu.addItem(playPauseItem)

            let nextItem = NSMenuItem(
                title: String(localized: "Next Song"),
                action: #selector(AppDelegate.handleMenuItemAction(_:)),
                keyEquivalent: "",
            )
            nextItem.tag = MenuAction.nextSong.rawValue
            nextItem.image = NSImage(systemSymbol: .forwardFill)
            menu.addItem(nextItem)

            let previousItem = NSMenuItem(
                title: String(localized: "Previous Song"),
                action: #selector(AppDelegate.handleMenuItemAction(_:)),
                keyEquivalent: "",
            )
            previousItem.tag = MenuAction.previousSong.rawValue
            previousItem.image = NSImage(systemSymbol: .backwardFill)
            menu.addItem(previousItem)

            menu.addItem(NSMenuItem.separator())

            let favoritesItem = NSMenuItem(
                title: String(localized: "Add Current Song to Favorites"),
                action: #selector(AppDelegate.handleMenuItemAction(_:)),
                keyEquivalent: "",
            )
            favoritesItem.tag = MenuAction.addToFavorites.rawValue
            favoritesItem.image = NSImage(systemSymbol: .heartFill)
            menu.addItem(favoritesItem)

            return menu
        }

        private func configureStatusItem() {
            guard let anchorButton = popoverAnchor.button else {
                return
            }

            anchorButton.sendAction(on: [.leftMouseDown, .rightMouseDown])
            anchorButton.action = #selector(handleButtonAction)

            if showStatusBar {
                guard let statusButton = statusItem.button else {
                    return
                }

                statusButton.sendAction(on: [.leftMouseDown, .rightMouseDown])
                statusButton.action = #selector(handleButtonAction)
            }

            setPopoverAnchorImage()
        }

        private func configurePopover() {
            popover.behavior = .transient

            let viewController = NSViewController()
            viewController.view = NSHostingView(
                rootView: PopoverView()
                    .environment(mpd),
            )
            popover.contentViewController = viewController
        }

        func setPopoverAnchorImage(changed: String? = nil) {
            guard showStatusBar, !popover.isShown, let button = popoverAnchor.button else {
                return
            }

            switch changed {
            case "play":
                button.image = NSImage(systemSymbol: .playFill, accessibilityDescription: "play")
            case "pause":
                button.image = NSImage(systemSymbol: .pauseFill, accessibilityDescription: "pause")
            case "stop":
                button.image = NSImage(systemSymbol: .stopFill, accessibilityDescription: "stop")
            case "consume":
                button.image = NSImage(systemSymbol: .flame, accessibilityDescription: "consume")
            case "preserve":
                button.image = NSImage(systemSymbol: .flame, accessibilityDescription: "preserve")
            case "random":
                button.image = NSImage(systemSymbol: .shuffle, accessibilityDescription: "random")
            case "sequential":
                button.image = NSImage(systemSymbol: .arrowUpArrowDown, accessibilityDescription: "sequential")
            case "repeatMode":
                let mode = mpd.status.repeatMode
                button.image = NSImage(systemSymbol: mode.symbol, accessibilityDescription: String(localized: mode.title))
            default:
                button.image = NSImage(systemSymbol: .musicNote, accessibilityDescription: "swmpc")
                return
            }

            changeImageTask?.cancel()
            changeImageTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled, let self, let button = popoverAnchor.button else {
                    return
                }

                button.image = NSImage(systemSymbol: .musicNote, accessibilityDescription: "swmpc")
            }
        }

        func setStatusItemTitle() {
            guard showStatusBar, let button = statusItem.button else {
                return
            }

            guard showStatusbarSong else {
                button.title = ""
                return
            }

            guard var description = mpd.status.song?.description else {
                button.title = ""
                return
            }

            if description.count > 80 {
                description = String(description.prefix(80)) + "…"
            }

            button.title = description
        }

        private func togglePopover(_ sender: NSStatusBarButton?) {
            guard let sender else {
                return
            }

            if popover.isShown {
                popover.performClose(sender)
            } else {
                showPopover()

                // https://stackoverflow.com/a/73322639/14351818
                popover.contentViewController?.view.window?.makeKey()
            }
        }

        private func showPopover() {
            guard let button = popoverAnchor.button else {
                return
            }

            popover.show(
                relativeTo: button.bounds,
                of: button,
                preferredEdge: .maxY,
            )
        }

        @objc private func handleButtonAction(_ sender: NSStatusBarButton?) {
            guard let event = NSApp.currentEvent else {
                return
            }

            switch event.type {
            case .rightMouseDown:
                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.pause(mpd.status.isPlaying)
                    }
                }
            default:
                togglePopover(sender)
            }
        }

        @objc private func handleMenuItemAction(_ sender: NSMenuItem) {
            guard let action = MenuAction(rawValue: sender.tag) else {
                return
            }

            switch action {
            case .play:
                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.pause(false)
                    }
                }
            case .pause:
                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.pause(true)
                    }
                }
            case .nextSong:
                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.next()
                    }
                }
            case .previousSong:
                Task(priority: .userInitiated) {
                    try? await ConnectionManager.command {
                        try await $0.previous()
                    }
                }
            case .addToFavorites:
                Task(priority: .userInitiated) {
                    guard let song = mpd.status.song else {
                        return
                    }

                    let isFavorited = mpd.playlists.favorites.contains { $0.file == song.file }

                    if isFavorited {
                        try? await ConnectionManager.command {
                            try await $0.remove(songs: [song], from: .favorites)
                        }
                    } else {
                        try? await ConnectionManager.command {
                            try await $0.add(songs: [song], to: .favorites)
                        }
                    }
                }
            }
        }

        @objc private func handleStatusBarSettingChanged(_: Notification) {
            if showStatusBar {
                configureStatusItem()
                configurePopover()
                setStatusItemTitle()
            } else {
                NSStatusBar.system.removeStatusItem(popoverAnchor)
                NSStatusBar.system.removeStatusItem(statusItem)

                popoverAnchor = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            }
        }
    }
#endif

#if os(macOS)
    extension FocusedValues {
        @Entry var queueMedia: (any Mediable)?
    }

    private struct PlaybackCommands: Commands {
        let mpd: MPD
        let navigator: NavigationManager
        @FocusedValue(\.queueMedia) private var focusedMedia

        private var canSeek: Bool {
            (mpd.status.song?.duration ?? 0) > 0 && mpd.status.state != .stop
        }

        var body: some Commands {
            CommandMenu("Controls") {
                AsyncButton(mpd.status.isPlaying ? "Pause" : "Play", systemSymbol: mpd.status.isPlaying == true ? .pauseFill : .playFill) {
                    try await ConnectionManager.command {
                        try await $0.pause(mpd.status.isPlaying)
                    }
                }
                .keyboardShortcut(.space, modifiers: [])

                AsyncButton("Stop", systemSymbol: .stopFill) {
                    try await ConnectionManager.command { try await $0.stop() }
                }
                .keyboardShortcut(".")

                AsyncButton("Next Song", systemSymbol: .forwardFill) {
                    try await ConnectionManager.command {
                        try await $0.next()
                    }
                }
                .keyboardShortcut(.rightArrow, modifiers: [])

                AsyncButton("Previous Song", systemSymbol: .backwardFill) {
                    try await ConnectionManager.command {
                        try await $0.previous()
                    }
                }
                .keyboardShortcut(.leftArrow, modifiers: [])

                AsyncButton("Skip Forward 10 Seconds", systemSymbol: ._10ArrowTriangleheadClockwise) {
                    try await ConnectionManager.command { try await $0.seekRelative(seconds: 10) }
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(!canSeek)

                AsyncButton("Skip Back 10 Seconds", systemSymbol: ._10ArrowTriangleheadClockwise) {
                    try await ConnectionManager.command { try await $0.seekRelative(seconds: -10) }
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(!canSeek)

                Divider()

                VolumeCommands(status: mpd.status)

                Divider()

                AsyncButton("Add Current Song to Favorites", systemSymbol: .heartFill) {
                    guard let song = mpd.status.song else {
                        return
                    }

                    let isFavorited = mpd.playlists.favorites.contains { $0.file == song.file }

                    if isFavorited {
                        try await ConnectionManager.command {
                            try await $0.remove(songs: [song], from: .favorites)
                        }
                    } else {
                        try await ConnectionManager.command {
                            try await $0.add(songs: [song], to: .favorites)
                        }
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .option])

                Button("Search Library", systemSymbol: .magnifyingglass) {
                    NotificationCenter.default.post(name: .startSearchingNotication, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command])

                Divider()

                AsyncButton("Toggle Repeat", systemSymbol: .repeat) {
                    try await ConnectionManager.command {
                        try await $0.setRepeatMode(mpd.status.repeatMode.next)
                    }
                }
                .keyboardShortcut("r", modifiers: [.command])

                Menu("Repeat") {
                    RepeatModePicker(mode: mpd.status.repeatMode)
                }

                AsyncButton("Toggle Shuffle", systemSymbol: .shuffle) {
                    try await ConnectionManager.command {
                        try await $0.random(!(mpd.status.isRandom ?? false))
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Divider()

                AsyncButton("Toggle Consume", systemSymbol: .flame) {
                    try await ConnectionManager.command {
                        try await $0.consume(!(mpd.status.isConsume ?? false))
                    }
                }

                Divider()

                QueueInsertionButtons(media: focusedMedia, shortcuts: true)

                Button(navigator.showQueuePanel ? "Hide Queue" : "Show Queue", systemSymbol: .musicNoteList) {
                    withAnimation(.spring) { navigator.showQueuePanel.toggle() }
                }
                .keyboardShortcut("u", modifiers: [.command, .option])

                Button("Show Current Song", systemSymbol: .dotViewfinder) {
                    withAnimation(.spring) { navigator.showQueuePanel = true }
                    navigator.jumpToCurrentSong += 1
                }
                .keyboardShortcut("l")
                .disabled(mpd.status.song == nil)

                AsyncButton("Clear Queue", systemSymbol: .trash) {
                    if NSEvent.modifierFlags.contains(.shift) {
                        try await ConnectionManager.command {
                            try await $0.clearQueue()
                        }
                    } else {
                        navigator.showClearQueueAlert = true
                    }
                }
                .keyboardShortcut(.delete, modifiers: [.command, .option])
                .disabled(mpd.queue.songs.isEmpty)

                Divider()

                AsyncButton("Reload Library", systemSymbol: .arrowClockwise) {
                    try await ConnectionManager.command {
                        try await $0.update()
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
            }
        }
    }

    private struct VolumeCommands: View {
        let status: StatusManager

        var body: some View {
            let volume = status.volume ?? -1
            AsyncButton("Increase Volume", systemSymbol: .speakerPlusFill) {
                try await ConnectionManager.command { try await $0.setVolume(min(100, volume + 5)) }
            }
            .keyboardShortcut(.upArrow)
            .disabled(!(0..<100).contains(volume))

            AsyncButton("Decrease Volume", systemSymbol: .speakerMinusFill) {
                try await ConnectionManager.command { try await $0.setVolume(max(0, volume - 5)) }
            }
            .keyboardShortcut(.downArrow)
            .disabled(!(1...100).contains(volume))

            AsyncButton(volume == 0 ? "Unmute" : "Mute", systemSymbol: .speakerSlashFill) {
                try await status.toggleMute()
            }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            .disabled(volume < 0 || (volume == 0 && status.volumeBeforeMute == nil))
        }
    }
#endif
