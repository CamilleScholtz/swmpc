//
//  AlbumView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import MPDKit
import SFSafeSymbols
import SwiftUI

struct AlbumView: View, Equatable {
    @Environment(NavigationManager.self) private var navigator

    private let album: Album

    @State private var artwork: PlatformImage?

    init(for album: Album) {
        self.album = album

        _artwork = State(initialValue: album.cachedArtwork(fitting: Layout.RowHeight.album))
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.album == rhs.album
    }

    @State private var feedback = ActionFeedback()

    #if os(iOS)
        @State private var isShowingContextMenu = false
    #elseif os(macOS)
        @State private var isHovering = false
        @State private var isHoveringArtwork = false
        @State private var hoverHandler = HoverTaskHandler()
    #endif

    #if os(iOS)
        private let glassMaskInset = Layout.Padding.large
    #elseif os(macOS)
        private let glassMaskInset = Layout.Padding.small
    #endif

    var body: some View {
        Button {
            navigator.navigate(to: ContentDestination.album(album))
        } label: {
            HStack(spacing: Layout.Spacing.large) {
                Button {
                    feedback.play(.impact(weight: .light))

                    Task(priority: .userInitiated) {
                        try? await ConnectionManager.command {
                            try await $0.play(album)
                        }
                    }
                } label: {
                    ZStack {
                        ArtworkView(image: artwork, aspectRatioMode: .fill)
                            .frame(width: Layout.RowHeight.album, height: Layout.RowHeight.album)
                            .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.small, style: .continuous))
                            .animation(.easeInOut(duration: 0.15), value: artwork != nil)
                            .overlay {
                                Color.clear
                                    .glassEffect(.clear, in: RoundedRectangle(cornerRadius: Layout.CornerRadius.small, style: .continuous))
                                    .mask {
                                        RadialGradient(
                                            stops: [
                                                .init(color: .clear, location: 0.4),
                                                .init(color: .black, location: 1.0),
                                            ],
                                            center: .center,
                                            startRadius: 0,
                                            endRadius: Layout.RowHeight.album - glassMaskInset,
                                        )
                                    }
                            }
                            .shadow(color: .black.opacity(0.2), radius: Layout.Padding.small)

                        #if os(macOS)
                            Image(systemSymbol: .playFill)
                                .font(.title2)
                                .foregroundStyle(.foreground)
                                .padding(Layout.Padding.medium)
                                .glassEffect(.regular.tint(isHoveringArtwork ? .accent.opacity(0.5) : .clear).interactive())
                                .opacity(isHovering ? 1 : 0)
                                .animation(.interactiveSpring, value: isHovering)
                                .animation(.interactiveSpring, value: isHoveringArtwork)
                        #endif
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Play \(album.title)"))
                #if os(macOS)
                    .onHover { value in
                        isHoveringArtwork = value
                    }
                    .animation(.interactiveSpring, value: isHoveringArtwork)
                #endif

                VStack(alignment: .leading) {
                    AlbumTitleText(album: album)

                    Text(album.artist.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the album"))
        .actionFeedback(feedback)
        #if os(macOS)
            .focusable()
            .focusEffectDisabled()
            .focusedValue(\.queueMedia, album)
            .onHoverWithDebounce(handler: hoverHandler) { hovering in
                isHovering = hovering
            }
            .animation(.interactiveSpring, value: isHovering)
        #endif
            .contextMenu {
                ContextMenuView(for: album)
            }
            .task(id: album, priority: .medium) {
                guard artwork == nil, !Task.isCancelled else {
                    return
                }

                artwork = await (try? album.artwork(fitting: Layout.RowHeight.album))?.image
            }
    }
}

private struct AlbumTitleText: View {
    @Environment(MPD.self) private var mpd
    let album: Album

    var body: some View {
        Text(album.title)
            .font(.headline)
            .foregroundStyle(mpd.status.song?.isIn(album) ?? false ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .lineLimit(2)
    }
}
