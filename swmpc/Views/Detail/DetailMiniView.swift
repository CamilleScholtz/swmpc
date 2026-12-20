//
//  DetailMiniView.swift
//  swmpc
//
//  Created by Camille Scholtz on 22/07/2025.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

struct LoadingMiniView: View {
    var body: some View {
        HStack(spacing: Layout.Spacing.small) {
            RoundedRectangle(cornerRadius: Layout.CornerRadius.small / 1.5)
                .frame(width: DetailMiniView.artworkSize, height: DetailMiniView.artworkSize)
            LoadingText()
            Image(systemSymbol: .playFill)
            Image(systemSymbol: .forwardFill)
        }
        .foregroundStyle(Color(.secondarySystemFill))
        .padding(.horizontal, Layout.Padding.large)
        .accessibilityHidden(true)
    }
}

struct DetailMiniView: View {
    @Environment(MPD.self) private var mpd

    @State private var artwork: Artwork?

    fileprivate static let artworkSize: CGFloat = 32

    var body: some View {
        HStack(spacing: Layout.Spacing.small) {
            ArtworkView(image: artwork?.image, aspectRatioMode: .fill)
                .frame(width: Self.artworkSize, height: Self.artworkSize)
                .clipShape(.rect(corners: .concentric(minimum: .fixed(Layout.CornerRadius.small / 1.5))))

            VStack(alignment: .leading, spacing: 2) {
                Text(mpd.status.song?.title ?? String(localized: "No song playing"))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Text(mpd.status.song?.artist ?? "")
                    .font(.caption)
                    .lineLimit(1)
            }

            Spacer()

            PauseView(size: 20, button: false)
                .offset(x: Layout.Spacing.medium)
            NextView(size: 16)
        }
        .asyncButtonStyle(.pulse)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .padding(.horizontal, Layout.Padding.large)
        .task(id: mpd.status.song) {
            guard let song = mpd.status.song else {
                artwork = nil
                return
            }

            artwork = try? await song.artwork(fitting: Self.artworkSize)
        }
    }
}
