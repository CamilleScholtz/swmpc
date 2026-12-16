//
//  SetPlaybackModeIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 11/12/2025.
//

import AppIntents
import MPDKit
import SwiftUI

enum PlaybackMode: String, AppEnum {
    case shuffle
    case `repeat`
    case consume

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Playback Mode")

    static let caseDisplayRepresentations: [PlaybackMode: DisplayRepresentation] = [
        .shuffle: DisplayRepresentation(title: "Shuffle", subtitle: "Play songs in random order"),
        .repeat: DisplayRepresentation(title: "Repeat", subtitle: "Repeat the queue when finished"),
        .consume: DisplayRepresentation(title: "Consume", subtitle: "Remove songs after playing"),
    ]
}

struct SetPlaybackModeIntent: AppIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Toggle Playback Mode"
    static let description = IntentDescription(
        "Turns shuffle, repeat, or consume on or off for the MPD playback queue. Without a state, the mode is toggled.",
        searchKeywords: ["random", "loop", "shuffle", "repeat", "consume"],
    )

    @Parameter(title: "Mode", description: "The playback mode to change")
    var mode: PlaybackMode

    @Parameter(title: "Turn On",
               description: "Whether to turn the mode on or off; leave empty to toggle it")
    var enabled: Bool?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let newState = try await command { [mode, enabled] connection in
            let data = try await connection.getStatusData()

            switch mode {
            case .shuffle:
                let value = enabled ?? !(data.isRandom ?? false)
                try await connection.random(value)
                return value
            case .repeat:
                let value = enabled ?? !(data.isRepeat ?? false)
                try await connection.repeat(value)
                return value
            case .consume:
                let value = enabled ?? !(data.isConsume ?? false)
                try await connection.consume(value)
                return value
            }
        }

        let dialog: IntentDialog = switch (mode, newState) {
        case (.shuffle, true): "Shuffle enabled"
        case (.shuffle, false): "Shuffle disabled"
        case (.repeat, true): "Repeat enabled"
        case (.repeat, false): "Repeat disabled"
        case (.consume, true): "Consume enabled"
        case (.consume, false): "Consume disabled"
        }

        return .result(dialog: dialog)
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Toggle \(\.$mode)") {
            \.$enabled
        }
    }
}
