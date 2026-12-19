//
//  StatusManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/11/2024.
//

import AsyncAlgorithms
import MPDKit
import SwiftUI
import WidgetKit

/// Manages the MPD player status, including playback state, options, and
/// elapsed time tracking.
///
/// This class maintains the current player state and provides real-time elapsed
/// time tracking when playback is active. It automatically synchronizes with
/// the MPD server and updates platform-specific UI elements like the macOS
/// status bar.
@Observable final class StatusManager {
    /// The current player state (play, pause, stop).
    var state: PlayerState?

    /// Convenience property to check if the player is currently playing.
    var isPlaying: Bool {
        state == .play
    }

    /// Whether consume mode is enabled.
    private(set) var isConsume: Bool?

    /// Whether random/shuffle mode is enabled.
    private(set) var isRandom: Bool?

    /// Whether repeat mode is enabled.
    private(set) var isRepeat: Bool?

    /// The elapsed time of the current song in seconds.
    private(set) var elapsed: Double?

    /// The currently playing song.
    private(set) var song: Song?

    /// The current volume level (0-100).
    private(set) var volume: Int?

    /// The current decoded stream bitrate in kilobits per second.
    private(set) var bitrate: Int?

    /// The format of the audio the server is currently decoding.
    private(set) var audioFormat: AudioFormat?

    /// The uppercased file extension, not the codec inside the container.
    var fileType: String? {
        guard let file = song?.file else {
            return nil
        }

        let path = URL(string: file)?.path ?? ""
        let fileExtension = URL(fileURLWithPath: path.isEmpty ? file : path)
            .pathExtension
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return fileExtension.isEmpty ? nil : fileExtension.uppercased()
    }

    /// Whether elapsed time tracking is currently active.
    @ObservationIgnored private(set) var trackElapsed = false {
        didSet {
            if trackElapsed {
                state == .play
                    ? startTrackingElapsedTask()
                    : stopTrackingElapsedTask()
            } else {
                stopTrackingElapsedTask()
            }
        }
    }

    /// The number of active tracking requests.
    @ObservationIgnored private var activeTrackingCount = 0 {
        didSet {
            if activeTrackingCount > 0, !trackElapsed {
                trackElapsed = true
            } else if activeTrackingCount == 0, trackElapsed {
                trackElapsed = false
            }
        }
    }

    /// The background task that updates elapsed time during playback.
    @ObservationIgnored private var trackingTask: Task<Void, Never>?

    @ObservationIgnored var nowPlayingArtworkTask: Task<Void, Never>?
    @ObservationIgnored private var needsNowPlayingRefresh = false

    func cancelNowPlayingArtwork() {
        nowPlayingArtworkTask?.cancel()
        nowPlayingArtworkTask = nil
        needsNowPlayingRefresh = true
    }

    /// The start time used for calculating elapsed time.
    @ObservationIgnored private var startTime: Date?

    /// Updates the status from the MPD server.
    ///
    /// This method fetches the current status from MPD and updates all relevant
    /// properties including playback state, options, elapsed time, and current
    /// song.  It also updates platform-specific UI elements like the macOS
    /// status bar.
    ///
    /// - Parameter connection: The connection to load over.
    /// - Returns: The queue revision from the same status response.
    /// - Throws: An error if fetching the status fails.
    func set(on connection: ConnectionManager<some ConnectionMode>)
        async throws -> QueueRevision?
    {
        let data = try await connection.getStatusData()
        try Task.checkCancellation()

        if state.update(to: data.state) {
            #if os(macOS)
                let image = switch data.state {
                case .play:
                    "play"
                case .pause:
                    "pause"
                default:
                    "stop"
                }

                AppDelegate.shared?.setPopoverAnchorImage(changed: image)
            #endif

            if trackElapsed {
                state == .play
                    ? startTrackingElapsedTask()
                    : stopTrackingElapsedTask()
            }

            updateNowPlayingPlaybackState()
        }

        if isConsume.update(to: data.isConsume ?? false) {
            #if os(macOS)
                AppDelegate.shared?.setPopoverAnchorImage(changed:
                    data.isConsume ?? false ? "consume" : "preserve")
            #endif
        }

        let randomChanged = isRandom.update(to: data.isRandom ?? false)
        if randomChanged {
            #if os(macOS)
                AppDelegate.shared?.setPopoverAnchorImage(changed:
                    data.isRandom ?? false ? "random" : "sequential")
            #endif
        }

        let repeatChanged = isRepeat.update(to: data.isRepeat ?? false)
        if repeatChanged {
            #if os(macOS)
                AppDelegate.shared?.setPopoverAnchorImage(changed:
                    data.isRepeat ?? false ? "repeat" : "single")
            #endif
        }

        if randomChanged || repeatChanged {
            updateRemoteCommandModes()
        }

        _ = elapsed.update(to: data.elapsed ?? 0)
        if trackElapsed {
            if data.state == .play {
                stopTrackingElapsedTask()
                startTrackingElapsedTask()
            }
        }

        if song != data.song || song?.identifier != data.song?.identifier || needsNowPlayingRefresh {
            song = data.song
            needsNowPlayingRefresh = false
            #if os(macOS)
                AppDelegate.shared?.setStatusItemTitle()
            #endif

            WidgetCenter.shared.reloadAllTimelines()

            updateNowPlayingSong()
        }

        _ = volume.update(to: data.volume)
        _ = bitrate.update(to: data.bitrate)
        _ = audioFormat.update(to: data.audioFormat)

        return data.queueRevision
    }

    /// Starts tracking elapsed time for the current song.
    ///
    /// This method initiates real-time elapsed time tracking. Multiple
    /// components can request tracking, and tracking will continue until all
    /// requesters have called `stopTrackingElapsed()`.
    ///
    /// - Throws: An error if fetching the current status fails. The tracking
    ///           request remains active so later status updates can recover.
    func startTrackingElapsed() async throws {
        let wasTracking = trackElapsed

        // Register before fetching: the server may be unavailable when the view appears.
        activeTrackingCount += 1

        if !wasTracking {
            let data = try await ConnectionManager.command {
                try await $0.getStatusData()
            }

            guard trackElapsed else {
                return
            }

            _ = elapsed.update(to: data.elapsed ?? 0)
            if state == .play {
                startTrackingElapsedTask()
            }
        }
    }

    /// Stops tracking elapsed time for the current song.
    ///
    /// This decrements the tracking count. When the count reaches zero, elapsed
    /// time tracking is completely stopped.
    func stopTrackingElapsed() {
        activeTrackingCount = max(0, activeTrackingCount - 1)
    }

    /// Starts the background task that updates elapsed time.
    ///
    /// This method creates a timer that updates the elapsed time every second
    /// while the player is in the play state.
    private func startTrackingElapsedTask() {
        stopTrackingElapsedTask()

        startTime = Date() - (elapsed ?? 0)

        trackingTask = Task { [weak self] in
            guard let self else {
                return
            }

            let timer = AsyncTimerSequence(interval: .seconds(1), tolerance:
                .seconds(0.1), clock: .suspending)
            for await _ in timer {
                guard !Task.isCancelled else {
                    return
                }

                if let startTime {
                    elapsed = Date().timeIntervalSince(startTime)
                }
            }
        }
    }

    /// Stops the background task that updates elapsed time.
    ///
    /// This method cancels the timer task and clears the tracking state.
    private func stopTrackingElapsedTask() {
        trackingTask?.cancel()

        trackingTask = nil
        startTime = nil
    }
}
