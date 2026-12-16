//
//  PlayAudioIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/08/2026.
//

import AppIntents
import MPDKit
import SwiftUI

/// The kinds of audio content Siri can ask swmpc to play or act on.
@UnionValue
enum AudioItem {
    case song(SongEntity)
    case album(AlbumEntity)
    case artist(ArtistEntity)
    case playlist(PlaylistEntity)
}

nonisolated extension AudioItem {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Music"
    }

    static let caseDisplayRepresentations: [Cases: DisplayRepresentation] = [
        .song: "Song",
        .album: "Album",
        .artist: "Artist",
        .playlist: "Playlist",
    ]
}

@AppEnum(schema: .audio.playbackAttributes)
enum PlaybackAttributes: String {
    case shuffle
    case `repeat`

    static let caseDisplayRepresentations: [PlaybackAttributes: DisplayRepresentation] = [
        .shuffle: DisplayRepresentation(title: "Shuffle"),
        .repeat: DisplayRepresentation(title: "Repeat"),
    ]
}

@AppEnum(schema: .audio.queueInsertionLocation)
enum QueueInsertionLocation: String {
    case now
    case next
    case tail

    static let caseDisplayRepresentations: [QueueInsertionLocation: DisplayRepresentation] = [
        .now: DisplayRepresentation(title: "Now"),
        .next: DisplayRepresentation(title: "Next"),
        .tail: DisplayRepresentation(title: "Later"),
    ]
}

@AppEntity(schema: .audio.warmupAudioQueueResult)
struct WarmupAudioQueueResult {
    static let defaultQuery = Query()

    let id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)")
    }

    struct Query: EntityStringQuery {
        func entities(for identifiers: [String]) async throws -> [WarmupAudioQueueResult] {
            identifiers.map { WarmupAudioQueueResult(id: $0) }
        }

        func entities(matching _: String) async throws -> [WarmupAudioQueueResult] {
            []
        }
    }
}

/// Plays audio content via the `.audio.playAudio` schema, so natural Siri
/// phrasing works without a memorized App Shortcut phrase.
@AppIntent(schema: .audio.playAudio)
struct PlayAudioIntent: AudioPlaybackIntent {
    var audioEntity: AudioItem
    var playbackAttributes: Set<PlaybackAttributes>
    var queueLocation: QueueInsertionLocation?
    var warmupAudioQueueResult: WarmupAudioQueueResult?

    func perform() async throws -> some IntentResult {
        if !playbackAttributes.isEmpty {
            try await command { [playbackAttributes] connection in
                if playbackAttributes.contains(.shuffle) {
                    try await connection.random(true)
                }
                if playbackAttributes.contains(.repeat) {
                    try await connection.repeat(true)
                }
            }
        }

        switch queueLocation ?? .now {
        case .now:
            try await playNow()
        case .next:
            let songs = try await songs()
            try await command {
                try await $0.addNext(songs: songs)
            }
        case .tail:
            let songs = try await songs()
            try await command {
                try await $0.add(songs: songs, to: .queue)
            }
        }

        return .result()
    }

    /// Starts playing the requested item right away. A playlist replaces the
    /// queue; anything else is added to it and played from its first song.
    private func playNow() async throws {
        switch audioEntity {
        case let .song(entity):
            try await command {
                try await $0.play(entity.song)
            }
        case let .album(entity):
            try await command {
                try await $0.play(entity.album)
            }
        case let .artist(entity):
            try await command {
                try await $0.play(entity.artist)
            }
        case let .playlist(entity):
            try await command {
                try await $0.loadPlaylist(entity.playlist)
            }
        }
    }

    /// The songs of the requested item, in playback order.
    private func songs() async throws -> [Song] {
        let songs = try await command { [audioEntity] connection in
            switch audioEntity {
            case let .song(entity):
                [entity.song]
            case let .album(entity):
                try await connection.getSongs(for: entity.album)
            case let .artist(entity):
                try await connection.getSongs(for: entity.artist)
            case let .playlist(entity):
                try await connection.getSongs(from: .playlist(entity.playlist))
            }
        }

        guard !songs.isEmpty else {
            throw IntentError.noSongs(audioEntity.name)
        }

        return songs
    }
}

private extension AudioItem {
    /// The name of the item, for messages.
    nonisolated var name: String {
        switch self {
        case let .song(entity): entity.title
        case let .album(entity): entity.title
        case let .artist(entity): entity.name
        case let .playlist(entity): entity.title
        }
    }
}
