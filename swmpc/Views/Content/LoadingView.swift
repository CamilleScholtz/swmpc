//
//  LoadingView.swift
//  swmpc
//
//  Created by Camille Scholtz on 14/06/2025.
//

import MPDKit
import SwiftUI

/// A noninteractive stand-in for the list, using the same insets and row heights.
struct LoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let type: MediaType
    var animated = true

    private var rowHeight: CGFloat {
        switch type {
        case .album: Layout.RowHeight.album
        case .artist: Layout.RowHeight.artist
        case .song, .playlist: Layout.RowHeight.song
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let count = max(1, Int(ceil(geometry.size.height / Layout.RowHeight.effective(for: rowHeight))))

            List(0 ..< count, id: \.self) { index in
                HStack(spacing: Layout.Spacing.large) {
                    switch type {
                    case .album:
                        RoundedRectangle(cornerRadius: Layout.CornerRadius.small)
                            .frame(width: rowHeight, height: rowHeight)
                    case .artist:
                        Circle()
                            .frame(width: rowHeight, height: rowHeight)
                    case .song, .playlist:
                        RoundedRectangle(cornerRadius: 4)
                            .frame(width: 14, height: 14)
                            .frame(width: SongView.trackSize)
                    }

                    LoadingText(index: index)
                }
                .foregroundStyle(Color(.tertiarySystemFill))
                .mediaRowStyle()
            }
            .mediaListStyle(rowHeight: rowHeight)
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .phaseAnimator(animated && !reduceMotion ? [false, true] : [false]) { content, dimmed in
                content.opacity(dimmed ? 0.55 : 1)
            } animation: { _ in
                .easeInOut(duration: 1.2)
            }
        }
        .background(Layout.Colors.systemBackground)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading…"))
        .accessibilityHidden(!animated)
    }
}

struct LoadingText: View {
    private static let widths: [CGFloat] = [0.72, 0.56, 0.8, 0.62, 0.48]

    var index = 0

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            VStack(alignment: .leading, spacing: Layout.Spacing.small) {
                Capsule()
                    .fill(Color(.secondarySystemFill))
                    .frame(width: width * Self.widths[index % Self.widths.count], height: 11)
                Capsule()
                    .fill(Color(.tertiarySystemFill))
                    .frame(width: width * Self.widths[(index + 2) % Self.widths.count] * 0.6, height: 9)
            }
        }
        .frame(height: 20 + Layout.Spacing.small)
        .accessibilityHidden(true)
    }
}
