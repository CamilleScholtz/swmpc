//
//  GeneratePlaylistIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/08/2026.
//

import AppIntents
import MPDKit
import SwiftUI

struct GeneratePlaylistIntent: AppIntent, LongRunningIntent, CancellableIntent {
    static let title: LocalizedStringResource = "Generate Playlist"
    static let description = IntentDescription(
        "Uses AI to choose albums from the MPD music library that match a description, and adds their songs to the playback queue or to a playlist. Playback is not started.",
        searchKeywords: ["mix", "recommend", "suggest", "music for", "vibe"],
    )

    static let supportedModes: IntentModes = .background

    @Parameter(title: "Description",
               description: "The kind of music wanted, such as a mood, genre, era, or activity, in any language",
               requestValueDialog: "What kind of music do you want?")
    var prompt: String

    @Parameter(title: "Playlist",
               description: "The MPD playlist to add the songs to; leave empty to add them to the playback queue")
    var playlist: PlaylistEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<[AlbumEntity]> & ProvidesDialog {
        let target: IntelligenceTarget = if let playlist {
            .playlist(playlist.playlist)
        } else {
            .queue
        }

        progress.totalUnitCount = 100

        let songs = try await performBackgroundTask {
            try await IntelligenceManager.fill(
                target: target,
                prompt: prompt,
                timeout: 120,
            ) { fraction, message in
                progress.completedUnitCount = Int64(fraction * 100)
                progress.localizedDescription = message
            }
        } onCancel: { _ in }

        var seen = Set<String>()
        let albums = songs.map(\.album)
            .filter { seen.insert($0.id).inserted }
            .map(AlbumEntity.init)
        let dialog: IntentDialog = if let playlist {
            "Added \(songs.count) songs from \(albums.count) albums to \(playlist.title)"
        } else {
            "Added \(songs.count) songs from \(albums.count) albums to the queue"
        }

        return .result(value: albums, dialog: dialog)
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Generate \(\.$prompt) into \(\.$playlist)")
    }
}
