//
//  PlayPlaylistIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/08/2026.
//

import AppIntents
import MPDKit
import SwiftUI

struct PlayPlaylistIntent: AppIntent, AudioPlaybackIntent, UndoableIntent {
    static let title: LocalizedStringResource = "Play Playlist"
    static let description = IntentDescription("Clear the queue, load a playlist, and start playing it")

    @Parameter(title: "Playlist", description: "The playlist to play")
    var playlist: PlaylistEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let previous = try await command { [playlist] in
            let songs = try await $0.getSongs(from: Source.queue)
            try await $0.loadPlaylist(playlist.playlist)

            return songs
        }

        QueueSnapshot(songs: previous).registerUndo(with: undoManager)

        return .result(dialog: IntentDialog("Playing playlist \(playlist.id)"))
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$playlist)")
    }
}
