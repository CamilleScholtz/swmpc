//
//  AlbumSongsView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import AppIntents
import ButtonKit
import MPDKit
import SwiftUI

struct AlbumSongsView: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator
    @Environment(\.colorScheme) private var colorScheme

    private let album: Album

    init(for album: Album) {
        self.album = album
    }

    @State private var artwork: Artwork?
    @State private var songs: [Int: [Song]]?
    @State private var feedback = ActionFeedback()

    #if os(iOS)
        private static let artworkSize: CGFloat = 180
    #elseif os(macOS)
        private static let artworkSize: CGFloat = 100
    #endif

    #if os(macOS)
        @State private var isHovering = false
    #endif

    var body: some View {
        Section {
            Group {
                #if os(iOS)
                    VStack(spacing: Layout.Spacing.large) {
                        Button {
                            guard !(mpd.status.song?.isIn(album) ?? false) else {
                                return
                            }

                            feedback.play(.impact(weight: .light))

                            Task(priority: .userInitiated) {
                                try? await ConnectionManager.command {
                                    try await $0.play(album)
                                }
                            }
                        } label: {
                            ArtworkView(image: artwork?.image)
                                .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous))
                                .shadow(color: .black.opacity(0.2), radius: Layout.Padding.medium, y: 6)
                                .frame(width: Self.artworkSize)
                                .overlay {
                                    Color.clear
                                        .glassEffect(.clear.interactive(), in: .rect(cornerRadius: Layout.CornerRadius.large))
                                        .mask {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous)

                                                RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous)
                                                    .scale(0.9)
                                                    .blur(radius: 8)
                                                    .blendMode(.destinationOut)
                                            }
                                        }
                                }
                                .overlay {
                                    ZStack(alignment: .bottomLeading) {
                                        Color.clear
                                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous))
                                            .mask {
                                                LinearGradient(
                                                    gradient: Gradient(stops: [
                                                        .init(color: .black, location: 0.3),
                                                        .init(color: .black.opacity(0), location: 1.0),
                                                    ]),
                                                    startPoint: .bottom,
                                                    endPoint: .top,
                                                )
                                            }
                                            .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous))

                                        HStack(spacing: 5) {
                                            Image(systemSymbol: .playFill)
                                            Text("Playing")
                                        }
                                        .font(.caption2)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(.white)
                                        .clipShape(Capsule())
                                        .padding(14)
                                    }
                                    .accessibilityHidden(true)
                                    .opacity(mpd.status.song?.isIn(album) ?? false ? 1 : 0)
                                    .animation(.interactiveSpring, value: mpd.status.song?.isIn(album) ?? false)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Play \(album.title)"))
                        .accessibilityAddTraits(mpd.status.song?.isIn(album) ?? false ? .isSelected : [])
                        .actionFeedback(feedback)
                        .contextMenu {
                            ContextMenuView(for: album)
                        }

                        VStack(alignment: .center) {
                            Text(album.title)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .fontDesign(.rounded)
                                .lineLimit(3)
                                .multilineTextAlignment(.center)

                            Button {
                                navigator.navigate(to: ContentDestination.artist(album.artist))
                            } label: {
                                Text(album.artist.name)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("Opens the artist"))
                            .contextMenu {
                                Button("Copy Artist Name", systemSymbol: .documentOnDocument) {
                                    album.artist.name.copyToClipboard()
                                }
                            }

                            if let songs {
                                AlbumSummaryView(songs: songs)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, Layout.Spacing.medium)
                #elseif os(macOS)
                    HStack(spacing: Layout.Spacing.large) {
                        ZStack {
                            ZStack(alignment: .bottom) {
                                ArtworkView(image: artwork?.image)
                                    .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.medium, style: .continuous))
                                    .shadow(color: .black.opacity(0.2), radius: Layout.Padding.small, y: 4)
                                    .frame(width: Self.artworkSize)
                                    .overlay {
                                        Color.clear
                                            .glassEffect(.clear, in: .rect(cornerRadius: Layout.CornerRadius.medium))
                                            .mask {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: Layout.CornerRadius.medium, style: .continuous)

                                                    RoundedRectangle(cornerRadius: Layout.CornerRadius.medium, style: .continuous)
                                                        .scale(0.9)
                                                        .blur(radius: 8)
                                                        .blendMode(.destinationOut)
                                                }
                                            }
                                    }
                                    .overlay {
                                        ZStack(alignment: .bottomLeading) {
                                            Color.clear
                                                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Layout.CornerRadius.medium, style: .continuous))
                                                .mask {
                                                    LinearGradient(
                                                        gradient: Gradient(stops: [
                                                            .init(color: .black, location: 0.3),
                                                            .init(color: .black.opacity(0), location: 1.0),
                                                        ]),
                                                        startPoint: .bottom,
                                                        endPoint: .top,
                                                    )
                                                }
                                                .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.medium, style: .continuous))

                                            HStack(spacing: 5) {
                                                Image(systemSymbol: .playFill)
                                                Text("Playing")
                                            }
                                            .font(.caption2)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(.white)
                                            .clipShape(Capsule())
                                            .padding(10)
                                        }
                                        .accessibilityHidden(true)
                                        .opacity(mpd.status.song?.isIn(album) ?? false ? 1 : 0)
                                        .animation(.interactiveSpring, value: mpd.status.song?.isIn(album) ?? false)
                                    }
                            }

                            if isHovering, !(mpd.status.song?.isIn(album) ?? false) {
                                AsyncButton {
                                    try await ConnectionManager.command {
                                        try await $0.play(album)
                                    }
                                } label: {
                                    Image(systemSymbol: .playFill)
                                        .font(.title2)
                                        .foregroundStyle(.foreground)
                                        .padding(Layout.Padding.medium)
                                        .glassEffect(.regular.tint(.accent.opacity(0.5)))
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .asyncButtonStyle(.pulse)
                                .accessibilityLabel(Text("Play \(album.title)"))
                            }
                        }
                        .onHover { value in
                            isHovering = value
                        }
                        .animation(.interactiveSpring, value: isHovering)
                        // The play button only appears on hover, so offer
                        // the same action to keyboard, VoiceOver, and touch.
                        .accessibilityAction(named: Text("Play \(album.title)")) {
                            Task {
                                try? await ConnectionManager.command {
                                    try await $0.play(album)
                                }
                            }
                        }
                        .contextMenu {
                            AsyncButton("Play", systemSymbol: .playFill) {
                                try await ConnectionManager.command {
                                    try await $0.play(album)
                                }
                            }

                            Divider()

                            ContextMenuView(for: album)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(album.title)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .fontDesign(.rounded)
                                .lineLimit(3)

                            Button {
                                navigator.navigate(to: ContentDestination.artist(album.artist))
                            } label: {
                                Text(album.artist.name)
                                    .font(.callout)
                                    .fontWeight(.semibold)
                                    .lineLimit(2)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("Opens the artist"))
                            .contextMenu {
                                Button("Copy Artist Name", systemSymbol: .documentOnDocument) {
                                    album.artist.name.copyToClipboard()
                                }
                            }

                            if let songs {
                                AlbumSummaryView(songs: songs)
                            }
                        }

                        Spacer()
                    }
                    .padding(.bottom, Layout.Spacing.medium)
                #endif
            }
        }
        .mediaRowStyle()
        // Lets Siri resolve "this album" while it is on screen.
        .appEntityIdentifier(EntityIdentifier(for: AlbumEntity.self, identifier: album.id))
        .task {
            artwork = try? await album.artwork(fitting: Self.artworkSize)

            let fetchedSongs = await (try? album.getSongs()) ?? []
            songs = Dictionary(grouping: fetchedSongs, by: { $0.disc })
        }

        if let songs {
            let sortedDiscs = songs.keys.sorted()

            Section {
                ForEach(sortedDiscs, id: \.self) { disc in
                    if sortedDiscs.count > 1 {
                        Text("Disc \(String(disc))")
                            .font(.headline)
                            .padding(.top, disc == sortedDiscs.first ? 0 : 10)
                            .mediaRowStyle()
                    }

                    ForEach(songs[disc] ?? []) { song in
                        SongView(for: song, source: .database)
                            .equatable()
                            .mediaRowStyle()
                    }
                }
            }
        }
    }
}

private struct AlbumSummaryView: View {
    let songs: [Int: [Song]]

    var body: some View {
        let flat = songs.values.flatMap(\.self)
        let count = flat.count == 1
            ? String(localized: "1 song")
            : String(localized: "\(flat.count) songs")

        Text(
            count
                + " • "
                + (flat.reduce(0) { $0 + $1.duration }.humanTimeString),
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}
