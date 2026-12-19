//
//  StatusManager+MediaPlayer.swift
//  swmpc
//
//  Created by Camille Scholtz on 20/12/2025.
//

import AppIntents
@preconcurrency import MediaPlayer
import MPDKit

extension StatusManager {
    /// Configures handlers for media key commands.
    func setupRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.addTarget { _ in
            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.pause(false)
                }
            }

            return .success
        }

        commandCenter.pauseCommand.addTarget { _ in
            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.pause(true)
                }
            }

            return .success
        }

        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else {
                return .commandFailed
            }

            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.pause(isPlaying)
                }
            }

            return .success
        }

        commandCenter.nextTrackCommand.addTarget { _ in
            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.next()
                }
            }

            return .success
        }

        commandCenter.previousTrackCommand.addTarget { _ in
            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.previous()
                }
            }

            return .success
        }

        commandCenter.changePlaybackPositionCommand.addTarget { event in
            guard let positionEvent = event as?
                MPChangePlaybackPositionCommandEvent
            else {
                return .commandFailed
            }

            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.seek(positionEvent.positionTime)
                }
            }

            return .success
        }

        commandCenter.stopCommand.addTarget { _ in
            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.stop()
                }
            }

            return .success
        }

        commandCenter.changeRepeatModeCommand.addTarget { event in
            guard let repeatEvent = event as? MPChangeRepeatModeCommandEvent
            else {
                return .commandFailed
            }

            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    let mode: RepeatMode = switch repeatEvent.repeatType {
                    case .one: .song
                    case .all: .queue
                    default: .off
                    }
                    try await $0.setRepeatMode(mode)
                }
            }

            return .success
        }

        commandCenter.changeShuffleModeCommand.addTarget { event in
            guard let shuffleEvent = event as? MPChangeShuffleModeCommandEvent
            else {
                return .commandFailed
            }

            Task(priority: .userInitiated) {
                try? await ConnectionManager.command {
                    try await $0.random(shuffleEvent.shuffleType != .off)
                }
            }

            return .success
        }

        commandCenter.seekForwardCommand.isEnabled = false
        commandCenter.seekBackwardCommand.isEnabled = false
        commandCenter.skipForwardCommand.isEnabled = false
        commandCenter.skipBackwardCommand.isEnabled = false
        commandCenter.ratingCommand.isEnabled = false
        commandCenter.likeCommand.isEnabled = false
        commandCenter.dislikeCommand.isEnabled = false
        commandCenter.bookmarkCommand.isEnabled = false
        commandCenter.changePlaybackRateCommand.isEnabled = false
    }

    /// Updates song metadata and artwork in the Now Playing info center.
    ///
    /// Call this when the song changes. For state-only changes (play/pause),
    /// use `updateNowPlayingPlaybackState()` instead.
    func updateNowPlayingSong() {
        nowPlayingArtworkTask?.cancel()
        updateRelevantEntities()

        guard let song else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album.title,
            MPMediaItemPropertyAlbumArtist: song.album.artist.name,
            MPMediaItemPropertyPlaybackDuration: song.duration,
            MPMediaItemPropertyAlbumTrackNumber: song.track,
            MPMediaItemPropertyDiscNumber: song.disc,

            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed ?? 0,
            MPNowPlayingInfoPropertyPlaybackRate: state == .play ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio
                .rawValue,
            MPNowPlayingInfoPropertyExternalContentIdentifier: song.file,
        ]

        if let genre = song.genre {
            nowPlayingInfo[MPMediaItemPropertyGenre] = genre
        }
        if let composer = song.composer {
            nowPlayingInfo[MPMediaItemPropertyComposer] = composer
        }

        let center = MPNowPlayingInfoCenter.default()
        center.playbackState = state == .play ? .playing : .paused
        center.nowPlayingInfo = nowPlayingInfo

        // Publish the track immediately. Merge the cover into the latest
        // metadata so a slow download cannot undo a pause or seek.
        nowPlayingArtworkTask = Task {
            guard let artwork = await fetchNowPlayingArtwork(for: song),
                  !Task.isCancelled, var current = center.nowPlayingInfo
            else { return }
            current[MPMediaItemPropertyArtwork] = artwork
            center.nowPlayingInfo = current
        }
    }

    /// Tells the system which song, album, and artist are playing, so Siri
    /// and the system's Now Playing suggestions can offer related music from
    /// swmpc. Each update replaces the previous one; with nothing playing the
    /// donation is withdrawn.
    private func updateRelevantEntities() {
        let entities: [any AppEntity] = song.map { song in
            [
                SongEntity(song: song),
                AlbumEntity(album: song.album),
                ArtistEntity(artist: song.album.artist),
            ]
        } ?? []

        Task {
            if entities.isEmpty {
                try? await RelevantEntities.shared.removeAllEntities(for: .audio(.nowPlaying))
            } else {
                try? await RelevantEntities.shared.updateEntities(entities, for: .audio(.nowPlaying))
            }
        }
    }

    /// Updates only the playback state in the Now Playing info center.
    ///
    /// This is a lightweight update for play/pause state changes that doesn't
    /// re-fetch artwork. Call `updateNowPlayingSong()` when the song changes.
    func updateNowPlayingPlaybackState() {
        guard song != nil else {
            return
        }

        MPNowPlayingInfoCenter.default().playbackState = state == .play ?
            .playing : .paused

        if var nowPlayingInfo = MPNowPlayingInfoCenter.default()
            .nowPlayingInfo
        {
            nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] =
                elapsed ?? 0
            nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] =
                state == .play ? 1.0 : 0.0

            MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
        }
    }

    /// Updates the command center's repeat and shuffle mode states.
    ///
    /// Call this after status updates to keep Control Center in sync with MPD.
    func updateRemoteCommandModes() {
        MPRemoteCommandCenter.shared().changeRepeatModeCommand
            .currentRepeatType = repeatMode == .song ? .one : (repeatMode == .queue ? .all : .off)
        MPRemoteCommandCenter.shared().changeShuffleModeCommand
            .currentShuffleType = isRandom == true ? .items : .off
    }

    /// Fetches artwork for the Now Playing info center.
    ///
    /// Uses `ArtworkManager` for caching the underlying artwork data.
    private func fetchNowPlayingArtwork(for song: Song) async ->
        MPMediaItemArtwork?
    {
        guard let artworkData = try? await song.artwork(fitting:
            Layout.Size.artworkWidth),
            let image = artworkData.image
        else {
            return nil
        }

        return MPMediaItemArtwork(
            boundsSize: CGSize(width: 600, height: 600),
        ) { @Sendable _ in
            image
        }
    }
}
