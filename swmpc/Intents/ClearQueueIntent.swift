//
//  ClearQueueIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 11/12/2025.
//

import AppIntents
import MPDKit
import SwiftUI

struct ClearQueueIntent: AppIntent, AudioPlaybackIntent, UndoableIntent {
    static let title: LocalizedStringResource = "Clear Queue"
    static let description = IntentDescription(
        "Removes every song from the MPD playback queue, which stops playback. Saved playlists are not changed.",
        searchKeywords: ["empty", "reset", "remove all"],
    )

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let previous = try await command {
            let songs = try await $0.getSongs(from: Source.queue)
            try await $0.clearQueue()

            return songs
        }

        QueueSnapshot(songs: previous).registerUndo(with: undoManager)

        return .result(dialog: IntentDialog("Queue cleared"))
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Clear the playback queue")
    }
}

/// The queue as it was before an intent replaced or cleared it, so the
/// intent can offer Undo.
final class QueueSnapshot {
    let songs: [Song]

    init(songs: [Song]) {
        self.songs = songs
    }

    /// Registers an undo action that puts the queue back as it was.
    ///
    /// - Parameter undoManager: The intent's undo manager, if any.
    func registerUndo(with undoManager: UndoManager?) {
        guard !songs.isEmpty else {
            return
        }

        undoManager?.registerUndo(withTarget: self) { snapshot in
            let songs = snapshot.songs

            Task {
                try? await ConnectionManager.command {
                    try await $0.clearQueue()
                    try await $0.add(songs: songs, to: .queue)
                }
            }
        }
    }
}
