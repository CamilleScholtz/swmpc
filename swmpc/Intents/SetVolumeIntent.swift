//
//  SetVolumeIntent.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/08/2026.
//

import AppIntents
import MPDKit
import SwiftUI

struct SetVolumeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Volume"
    static let description = IntentDescription(
        "Sets the output volume of the MPD server to an exact level. This is the server's own volume, separate from this device's volume.",
        searchKeywords: ["loudness", "louder", "quieter", "mute"],
    )

    @Parameter(title: "Volume", description: "The MPD output volume, in percent from 0 to 100",
               inclusiveRange: (0, 100))
    var volume: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await command {
            try await $0.setVolume(volume)
        }

        return .result(dialog: IntentDialog("Volume set to \(volume) percent"))
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Set volume to \(\.$volume) percent")
    }
}
