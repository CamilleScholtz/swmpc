//
//  MPD.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/11/2024.
//

#if os(macOS)
    import AppKit
#endif
import Foundation
import MPDKit
import Network
import Observation
import OSLog

/// The main MPD client class that manages the connection and state
/// synchronization.
///
/// This class orchestrates the connection to the MPD server and maintains the
/// current state through its child objects: Status, Database, and Queue. It
/// uses the idle command to listen for changes and automatically updates the
/// relevant state when changes occur.
@Observable final class MPD {
    /// The state manager handling loading and connection states.
    let state = StateManager()

    /// The MPD status manager, tracking playback state and current song.
    let status = StatusManager()

    /// The MPD database manager, handling music library queries.
    let database: DatabaseManager

    /// The MPD queue manager, handling queue operations.
    let queue: QueueManager

    /// The playlist manager, handling playlist operations.
    let playlists: PlaylistManager

    /// The output manager, handling audio outputs.
    let outputs = OutputManager()

    /// The streaming manager, handling audio streaming from httpd output.
    let streaming = StreamingManager()

    private static let logger = Logger(subsystem: "com.camille.swmpc", category: "MPD")

    /// The subsystems the update loop listens for changes on.
    private static let subsystems: [IdleEvent] = [
        .database,
        .playlists,
        .queue,
        .player,
        .options,
        .mixer,
        .output,
    ]

    /// The connection the update loop is currently listening on, if one is
    /// established.
    ///
    /// A connection manager is single-use: every attempt gets a fresh one, so
    /// a loop that is abandoned while parked on a dead read can never write
    /// into the buffer of its replacement.
    @ObservationIgnored private var connection: ConnectionManager<IdleMode>?

    /// The background task that maintains the connection and listens for
    /// changes.
    @ObservationIgnored private var updateLoopTask: Task<Void, Never>?

    /// The pending resync scheduled by a network change or wake, if any.
    @ObservationIgnored private var resyncTask: Task<Void, Never>?

    @ObservationIgnored private var networkUnavailable = false

    init() {
        database = DatabaseManager(state: state)
        queue = QueueManager()
        playlists = PlaylistManager(state: state)

        status.setupRemoteCommands()

        start()
        observeEnvironment()
    }

    /// Discards the current connection and starts a fresh update loop.
    ///
    /// Nothing is awaited, so the swap is atomic on the main actor and two
    /// callers cannot interleave into two live loops. The outgoing loop is
    /// cancelled but not waited on: it may be parked on a read that never
    /// returns, and since it no longer owns `connection` it can do no harm on
    /// its way out.
    func reinitialize() {
        updateLoopTask?.cancel()
        resyncTask?.cancel()
        queue.invalidate()

        if let connection {
            self.connection = nil
            Task { await connection.disconnect() }
        }

        state.error = nil
        state.connectionState = nil
        state.protocolVersion = nil

        start()
    }

    /// Brings all manager state up to date and verifies the idle connection
    /// is still alive.
    ///
    /// Intended for when the app returns to the foreground: while the app was
    /// suspended, the idle connection may have died without the socket ever
    /// reporting it, leaving the update loop parked on a read that never
    /// completes. The managers are refreshed over a single command connection
    /// first, so the UI is current immediately, then the idle connection is
    /// probed — and replaced outright if it fails to answer.
    ///
    /// Without a connection the update loop is still trying to establish
    /// one, possibly deep into a timeout or backoff against a network that
    /// has only just come up, so it is restarted to try again right away.
    func resync() async {
        guard let connection else {
            guard !networkUnavailable,
                  (state.error as? ConnectionManagerError)?.requiresConfigurationChange != true
            else { return }
            reinitialize()
            return
        }

        try? await ConnectionManager.command { [self] command in
            guard await self.connection === connection else { return }
            try await performUpdates(for: [.player, .queue, .playlists, .output],
                                     on: command)
        }

        guard !Task.isCancelled, self.connection === connection else { return }
        let isAlive = await connection.probe()

        guard !Task.isCancelled, !isAlive, self.connection === connection else {
            return
        }

        reinitialize()
    }

    /// Resyncs whenever the network comes back or changes, and on macOS
    /// whenever the system wakes.
    ///
    /// Both are moments at which the idle connection has most likely died
    /// silently, or the loop is retrying against a server it could not reach
    /// a moment ago. The initial path update is skipped: it only reports the
    /// network the update loop is already connecting over.
    private func observeEnvironment() {
        Task { [weak self] in
            var previous: NWPath?

            for await path in NWPathMonitor() {
                defer { previous = path }
                self?.networkUnavailable = path.status == .unsatisfied

                guard let previous, path.status == .satisfied,
                      previous.status != .satisfied
                      || path.availableInterfaces != previous.availableInterfaces
                else {
                    continue
                }

                self?.scheduleResync()
            }
        }

        #if os(macOS)
            Task { [weak self] in
                let notifications = NSWorkspace.shared.notificationCenter
                    .notifications(named: NSWorkspace.didWakeNotification)

                for await _ in notifications {
                    self?.scheduleResync()
                }
            }
        #endif
    }

    /// Schedules a resync shortly from now, replacing any already pending.
    ///
    /// Network changes arrive in bursts — an interface dropping, another
    /// coming up, addresses being assigned — so they are coalesced into a
    /// single resync once things settle.
    private func scheduleResync() {
        resyncTask?.cancel()
        resyncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))

            guard !Task.isCancelled else {
                return
            }

            await self?.resync()
        }
    }

    /// Starts the task that owns the connection and listens for changes.
    private func start() {
        guard ConnectionConfiguration.server != nil else { return }
        updateLoopTask = Task { [weak self] in
            await self?.updateLoop()
        }
    }

    /// The main update loop that maintains the MPD connection and state.
    ///
    /// Each pass connects, brings every manager up to date — changes that
    /// happened while disconnected are never reported by idle events — and
    /// then listens until the connection breaks, at which point it backs off
    /// and starts over.
    private func updateLoop() async {
        var delay = 2
        while !Task.isCancelled, ConnectionConfiguration.server != nil {
            let connection = ConnectionManager<IdleMode>()

            do {
                let states = try await connection.connect()

                let version = await connection.version
                try Task.checkCancellation()

                self.connection = connection
                state.protocolVersion = version
                observeStates(states, of: connection)
                try await performUpdates(for: Self.subsystems, on: connection)

                while !Task.isCancelled {
                    let events = try await connection.idleForEvents(mask: Self.subsystems)
                    try Task.checkCancellation()
                    delay = 2
                    try await performUpdates(for: events, on: connection)
                }
            } catch {
                // A cancelled attempt must not overwrite its successor's state.
                guard !Task.isCancelled else {
                    await connection.disconnect()
                    return
                }
                self.connection = nil
                queue.invalidate()
                state.connectionState = .failed(reason: error.localizedDescription)
                state.protocolVersion = nil
                state.error = error
                await connection.disconnect()

                // Selection changes restart the loop explicitly; NWPathMonitor
                // schedules an immediate retry when connectivity returns.
                guard (error as? ConnectionManagerError)?.requiresConfigurationChange != true,
                      !networkUnavailable else { return }
                try? await Task.sleep(for: .seconds(delay))
                delay = min(delay * 2, 30)
            }
        }
    }

    /// Forwards connection-state events from `connection`'s stream into
    /// `StateManager`, for as long as it remains the current connection.
    ///
    /// The task needs no handle: `disconnect()` finishes the stream, so the
    /// loop always ends on its own. Ownership is rechecked on every event
    /// regardless, so that a replaced connection reporting its own teardown
    /// cannot overwrite the state of the one that succeeded it.
    private func observeStates(_ states: AsyncStream<ConnectionState>,
                               of connection: ConnectionManager<IdleMode>)
    {
        Task { [weak self] in
            for await connectionState in states {
                guard let self, self.connection === connection else {
                    return
                }

                state.connectionState = connectionState

                if connectionState == .ready {
                    state.error = nil
                }
            }
        }
    }

    /// A rejected command or malformed result only affects its own manager.
    /// Transport errors instead end the session; do not replay commands.
    private func refresh(_ operation: () async throws -> Void) async throws {
        try Task.checkCancellation()
        do {
            try await operation()
        } catch let error as ConnectionManagerError {
            switch error {
            case .commandFailed, .malformedResponse, .unsupportedOperation:
                Self.logger.error("MPD refresh failed: \(error.localizedDescription)")
            default:
                throw error
            }
        }
    }

    /// Performs updates based on MPD idle events.
    ///
    /// A single idle response can report multiple changed subsystems; each
    /// one is mapped to the manager that mirrors it. The status is refreshed
    /// at most once, even when several subsystems that affect it changed.
    ///
    /// - Parameters:
    ///   - events: The changed subsystems reported by the idle command.
    ///   - connection: The connection to load over.
    /// - Throws: An error if any update operation fails.
    private func performUpdates(for events: [IdleEvent],
                                on connection: ConnectionManager<some ConnectionMode>)
        async throws
    {
        var revision: QueueRevision?
        if !Set(events).isDisjoint(with: [.queue, .player, .options, .mixer]) {
            try await refresh { revision = try await status.set(on: connection) }
        }
        if events.contains(.queue) {
            try Task.checkCancellation()
            queue.pendingRevision = revision
            try await refresh { try await queue.set(on: connection) }
        }
        if events.contains(.playlists) {
            try await refresh { try await playlists.set(on: connection) }
        }
        if events.contains(.output) {
            try await refresh { try await outputs.set(on: connection) }
        }
        if events.contains(.database) {
            try await refresh { try await database.set(on: connection) }
        }
    }
}
