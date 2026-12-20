//
//  ArtistAlbumsView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import AppIntents
import MPDKit
import SwiftUI

struct ArtistAlbumsView: View {
    @Environment(MPD.self) private var mpd

    private var artist: Artist

    init(for artist: Artist) {
        self.artist = artist
    }

    @State private var albums: [Album] = []
    @State private var info: ArtistInfo?

    var body: some View {
        Section {
            ArtistHeaderView(artist: artist, albumCount: albums.count, info: info)
        }
        .mediaRowStyle()
        .appEntityIdentifier(EntityIdentifier(for: ArtistEntity.self, identifier: artist.id))
        .task {
            albums = await (try? artist.getAlbums()) ?? []
            info = await ArtistArtworkManager.shared.info(for: artist)
        }

        Section {
            ForEach(albums) { album in
                AlbumView(for: album)
                    .equatable()
                    .mediaRowStyle()
            }
        }
    }
}

private struct ArtistHeaderView: View {
    let artist: Artist
    let albumCount: Int
    let info: ArtistInfo?

    var body: some View {
        MediaHeaderView {
            ArtistImageView(for: artist, size: MediaHeaderMetrics.artworkSize, initialsFontSize: MediaHeaderMetrics.initialsFontSize)
                .shadow(color: .black.opacity(0.2), radius: MediaHeaderMetrics.shadowRadius, y: MediaHeaderMetrics.shadowOffset)
                .accessibilityLabel(Text(verbatim: artist.name))
                .contextMenu {
                    ContextMenuView(for: artist)
                }
        } details: {
            MediaHeaderTitle(title: artist.name)

            ArtistSummaryView(albumCount: albumCount, genres: info?.genres ?? [])
        } footer: {
            if let bio = info?.bio {
                Text(bio)
                    .font(MediaHeaderMetrics.footerFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(MediaHeaderMetrics.footerLineLimit)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct ArtistSummaryView: View {
    let albumCount: Int
    let genres: [String]

    var body: some View {
        let count = albumCount == 1
            ? String(localized: "1 album")
            : String(localized: "\(albumCount) albums")
        let details = genres.isEmpty
            ? count
            : count + " • " + genres.prefix(2).joined(separator: " • ")

        Text(details)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}
