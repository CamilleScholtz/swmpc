//
//  AlbumSongsView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import AppIntents
import MPDKit
import SwiftUI

struct AlbumSongsView: View {
    @Environment(NavigationManager.self) private var navigator

    private let album: Album

    init(for album: Album) {
        self.album = album
    }

    @State private var artwork: Artwork?
    @State private var songs: [Int: [Song]]?

    var body: some View {
        Section {
            MediaHeaderView {
                AlbumHeaderArtwork(album: album, artwork: artwork)
            } details: {
                MediaHeaderTitle(title: album.title)

                Button {
                    navigator.navigate(to: ContentDestination.artist(album.artist))
                } label: {
                    Text(album.artist.name)
                        .font(MediaHeaderMetrics.subtitleFont)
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
        }
        .mediaRowStyle()
        .appEntityIdentifier(EntityIdentifier(for: AlbumEntity.self, identifier: album.id))
        .task {
            artwork = try? await album.artwork(fitting: MediaHeaderMetrics.artworkSize)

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

/// The album's artwork, which plays the album when clicked or tapped, with a
/// badge while one of its songs is playing.
private struct AlbumHeaderArtwork: View {
    @Environment(MPD.self) private var mpd

    let album: Album
    let artwork: Artwork?

    @State private var feedback = ActionFeedback()

    #if os(macOS)
        @State private var isHovering = false
    #endif

    private var isPlaying: Bool {
        mpd.status.song?.isIn(album) ?? false
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: MediaHeaderMetrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        Button {
            guard !isPlaying else {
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
                .clipShape(shape)
                .shadow(color: .black.opacity(0.2), radius: MediaHeaderMetrics.shadowRadius, y: MediaHeaderMetrics.shadowOffset)
                .frame(width: MediaHeaderMetrics.artworkSize)
                .overlay {
                    Color.clear
                        .glassEffect(.clear.interactive(), in: shape)
                        .mask {
                            ZStack {
                                shape

                                shape
                                    .scale(0.9)
                                    .blur(radius: 8)
                                    .blendMode(.destinationOut)
                            }
                        }
                }
                .overlay {
                    ZStack(alignment: .bottomLeading) {
                        Color.clear
                            .glassEffect(.regular, in: shape)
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
                            .clipShape(shape)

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
                        .padding(MediaHeaderMetrics.badgePadding)
                    }
                    .accessibilityHidden(true)
                    .opacity(isPlaying ? 1 : 0)
                    .animation(.interactiveSpring, value: isPlaying)
                }
            #if os(macOS)
                .overlay {
                    if isHovering, !isPlaying {
                        Image(systemSymbol: .playFill)
                            .font(.title2)
                            .foregroundStyle(.foreground)
                            .padding(Layout.Padding.medium)
                            .glassEffect(.regular.tint(.accent.opacity(0.5)))
                            .accessibilityHidden(true)
                    }
                }
            #endif
        }
        .buttonStyle(.plain)
        #if os(macOS)
            .onHover { value in
                isHovering = value
            }
            .animation(.interactiveSpring, value: isHovering)
        #endif
            .accessibilityLabel(Text("Play \(album.title)"))
            .accessibilityAddTraits(isPlaying ? .isSelected : [])
            .actionFeedback(feedback)
            .contextMenu {
                ContextMenuView(for: album)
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
