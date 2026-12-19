//
//  RepeatView.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/07/2025.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

extension RepeatMode {
    var title: LocalizedStringResource {
        switch self {
        case .off: "Off"
        case .queue: "Repeat Queue"
        case .song: "Repeat Song"
        case .stopAfterSong: "Stop After Current Song"
        }
    }

    var symbol: SFSymbol {
        switch self {
        case .off, .queue: .repeat
        case .song: .repeat1
        case .stopAfterSong: .stopFill
        }
    }

    var next: RepeatMode {
        switch self {
        case .off: .queue
        case .queue: .song
        case .song, .stopAfterSong: .off
        }
    }
}

struct RepeatModePicker: View {
    let mode: RepeatMode

    var body: some View {
        Picker("Repeat", selection: Binding(get: { mode }, set: { newMode in
            Task {
                try? await ConnectionManager.command { try await $0.setRepeatMode(newMode) }
            }
        })) {
            ForEach(RepeatMode.allCases, id: \.self) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.inline)
    }
}

struct RepeatView: View {
    @Environment(MPD.self) private var mpd

    @State private var feedback = ActionFeedback()

    var body: some View {
        let mode = mpd.status.repeatMode
        AsyncButton {
            feedback.play(.selection(mode.next == .off ? .off : .on))
            try await ConnectionManager.command { try await $0.setRepeatMode(mode.next) }
        } label: {
            ZStack {
                Image(systemSymbol: mode.symbol)
                    .symbolEffect(.bounce, value: mode)
                    .padding(Layout.Padding.medium)

                Circle()
                    .fill(Color(.accent))
                    .frame(width: Layout.Size.dotIndicator, height: Layout.Size.dotIndicator)
                    .offset(y: 12)
                    .opacity(mode == .off ? 0 : 1)
            }
            .animation(.snappy(duration: 0.25), value: mode)
            .contentShape(Circle())
        }
        .styledButton()
        .contextMenu { RepeatModePicker(mode: mode) }
        .accessibilityLabel(Text("Repeat"))
        .accessibilityValue(Text(mode.title))
        .accessibilityAddTraits(mode == .off ? [] : .isSelected)
        .actionFeedback(feedback)
    }
}
