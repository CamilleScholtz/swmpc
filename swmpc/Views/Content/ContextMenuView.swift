//
//  ContextMenuView.swift
//  swmpc
//
//  Created by Camille Scholtz on 30/06/2025.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

struct ContextMenuView<Media: Mediable>: View {
    @Environment(MPD.self) private var mpd

    let media: Media
    let source: Source

    init(for media: Media, source: Source? = nil) {
        self.media = media
        self.source = source ?? .database
    }

    private var copyTitle: String {
        switch media {
        case is Song:
            String(localized: "Copy Song Title")
        case is Album:
            String(localized: "Copy Album Title")
        case is Artist:
            String(localized: "Copy Artist Name")
        default:
            String(localized: "Copy Title")
        }
    }

    private var textToCopy: String {
        switch media {
        case let song as Song:
            song.title
        case let album as Album:
            album.title
        case let artist as Artist:
            artist.name
        default:
            ""
        }
    }

    private var playlistMenuTitle: String {
        switch media {
        case is Song: String(localized: "Add or Remove Song from Playlist")
        case is Album: String(localized: "Add or Remove Album from Playlist")
        case is Artist: String(localized: "Add or Remove Artist from Playlist")
        default: ""
        }
    }

    var body: some View {
        AsyncButton("Play", systemSymbol: .playFill) {
            try await ConnectionManager.command { try await $0.play(media) }
        }

        if source != .queue {
            QueueInsertionButtons(media: media)
        }

        if source.isReorderable, let song = media as? Song {
            RemoveSongButton(song: song, source: source)
        }

        Divider()

        if source != .favorites {
            SourceToggleButton(media: media, source: .favorites)
        }

        if let playlists = mpd.playlists.playlists {
            Menu(playlistMenuTitle, systemImage: SFSymbol.musicNoteList.rawValue) {
                ForEach(playlists) { playlist in
                    let shouldSkip = if case let .playlist(currentPlaylist) = source {
                        currentPlaylist == playlist
                    } else {
                        false
                    }

                    if !shouldSkip {
                        SourceToggleButton(media: media, source: .playlist(playlist), title: playlist.name)
                    }
                }
            }
        }

        Divider()

        Button(copyTitle, systemSymbol: .documentOnDocument) {
            textToCopy.copyToClipboard()
        }
    }
}

struct QueueInsertionButtons: View {
    let media: (any Mediable)?
    var shortcuts = false

    var body: some View {
        AsyncButton("Play Next", systemSymbol: .textLineFirstAndArrowtriangleForward) {
            guard let media else { return }
            try await ConnectionManager.command { connection in
                let songs = try await connection.getSongs(for: media)
                try await connection.addNext(songs: songs)
            }
        }
        .keyboardShortcut(shortcuts ? KeyboardShortcut(.return, modifiers: .command) : nil)
        .disabled(media == nil)

        AsyncButton("Add to Queue", systemSymbol: .textAppend) {
            guard let media else { return }
            try await ConnectionManager.command { connection in
                let songs = try await connection.getSongs(for: media)
                try await connection.add(songs: songs, to: .queue)
            }
        }
        .keyboardShortcut(shortcuts ? KeyboardShortcut(.return, modifiers: [.command, .shift]) : nil)
        .disabled(media == nil)
    }
}

private struct SourceToggleButton<Media: Mediable>: View {
    @Environment(MPD.self) private var mpd

    let media: Media
    let source: Source
    var title: String?

    private var symbol: SFSymbol {
        switch source {
        case .favorites:
            .heart
        case let .playlist(playlist):
            playlist.symbol
        default:
            .plusCircle
        }
    }

    private var computedTitle: String {
        guard title == nil else {
            return title!
        }

        return switch (media, source) {
        case (is Song, .favorites): String(localized: "Add or Remove Song from Favorites")
        case (is Song, .playlist): String(localized: "Add or Remove Song from Playlist")
        case (is Album, .favorites): String(localized: "Add or Remove Album from Favorites")
        case (is Album, .playlist): String(localized: "Add or Remove Album from Playlist")
        case (is Artist, .favorites): String(localized: "Add or Remove Artist from Favorites")
        case (is Artist, .playlist): String(localized: "Add or Remove Artist from Playlist")
        default: ""
        }
    }

    var body: some View {
        AsyncButton(computedTitle, systemSymbol: symbol) {
            let songs = try await ConnectionManager.command { try await $0.getSongs(for: media) }
            let existingSongs: [Song] = switch source {
            case .favorites:
                mpd.playlists.favorites
            case .playlist:
                try await ConnectionManager.command {
                    try await $0.getSongs(from: source)
                }
            default:
                throw ViewError.missingData
            }

            let existingFiles = Set(existingSongs.map(\.file))

            let shouldRemove = songs.contains(where: { existingFiles.contains($0.file) })

            if shouldRemove {
                try await ConnectionManager.command {
                    try await $0.remove(songs: songs, from: source)
                }
            } else {
                try await ConnectionManager.command {
                    try await $0.add(songs: songs, to: source)
                }
            }

            switch source {
            case .playlist, .favorites:
                NotificationCenter.default.post(name: .playlistModifiedNotification, object: nil)
            default:
                break
            }
        }
    }
}
