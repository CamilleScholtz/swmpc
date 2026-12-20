//
//  PlaylistsView.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/04/2025.
//

import ButtonKit
import MPDKit
import SwiftUI

struct PlaylistsView: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator

    @State private var playlistToDelete: Playlist?

    @State private var isRenamingPlaylist = false
    @State private var playlistToRename: Playlist?

    @State private var isCreatingPlaylist = false
    @State private var playlistName = ""
    @State private var playlistSongCounts: [String: Int] = [:]

    @FocusState private var isFocused: Bool

    private var playlists: [Playlist] {
        [Playlist(name: "Favorites")] + (mpd.playlists.playlists ?? [])
    }

    var body: some View {
        List {
            ForEach(playlists) { playlist in
                if isRenamingPlaylist, playlist == playlistToRename {
                    RenamePlaylistField(
                        playlist: playlist,
                        isRenamingPlaylist: $isRenamingPlaylist,
                        playlistToRename: $playlistToRename,
                        playlistName: $playlistName,
                        isFocused: $isFocused,
                    )
                    .mediaRowStyle()
                } else {
                    Button {
                        navigator.path.append(ContentDestination.playlist(playlist))
                    } label: {
                        HStack(spacing: Layout.Spacing.large) {
                            Image(systemSymbol: playlist.symbol)
                                .font(.headline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                                .frame(width: 30)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading) {
                                Text(playlist.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)

                                if let count = playlistSongCounts[playlist.name] {
                                    Text(count == 1
                                        ? String(localized: "1 song")
                                        : String(localized: "\(count) songs"))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        if playlist.name != "Favorites" {
                            Button("Delete", systemSymbol: .trash, role: .destructive) {
                                playlistToDelete = playlist
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if playlist.name != "Favorites" {
                            Button("Rename", systemSymbol: .pencil) {
                                isRenamingPlaylist = true
                                playlistName = playlist.name
                                playlistToRename = playlist
                                isFocused = true
                            }
                            .tint(.accentColor)
                        }
                    }
                    .contextMenu {
                        if playlist.name != "Favorites" {
                            Button("Rename Playlist", systemSymbol: .pencil) {
                                isRenamingPlaylist = true
                                playlistName = playlist.name
                                playlistToRename = playlist
                                isFocused = true
                            }

                            Button("Delete Playlist", systemSymbol: .trash, role: .destructive) {
                                playlistToDelete = playlist
                            }
                        }
                    }
                    .mediaRowStyle()
                }
            }
        }
        .mediaListStyle()
        .overlay {
            if mpd.state.isLoadingPlaylists {
                LoadingView(type: .playlist)
            }
        }
        .task(id: mpd.state.isLoadingPlaylists) {
            guard !mpd.state.isLoadingPlaylists else { return }
            await loadPlaylistCounts()
        }
        .confirmationDialog("Delete Playlist", item: $playlistToDelete, titleVisibility: .visible) { playlist in
            AsyncButton("Delete", role: .destructive) {
                try await ConnectionManager.command {
                    try await $0.removePlaylist(playlist)
                }
            }

            Button("Cancel", role: .cancel) {}
        } message: { playlist in
            Text("Are you sure you want to delete playlist ‘\(playlist.name)’?")
        }
        .toolbar {
            ToolbarItem {
                Button("New Playlist", systemSymbol: .plus) {
                    playlistName = ""
                    isCreatingPlaylist = true
                }
            }
            .visibilityPriority(.high)
        }
        .alert("New Playlist", isPresented: $isCreatingPlaylist) {
            TextField("Playlist Name", text: $playlistName)

            Button("Cancel", role: .cancel) {
                playlistName = ""
            }

            AsyncButton("Create", role: .confirm) {
                guard !playlistName.isEmpty else {
                    return
                }

                try await ConnectionManager.command {
                    try await $0.createPlaylist(named: playlistName)
                }

                playlistName = ""
            }
        }
    }

    private func loadPlaylistCounts() async {
        playlistSongCounts["Favorites"] = mpd.playlists.favorites.count

        guard let allPlaylists = mpd.playlists.playlists else {
            return
        }

        for playlist in allPlaylists {
            if let songs = try? await mpd.playlists.getSongs(for: playlist) {
                playlistSongCounts[playlist.name] = songs.count
            }
        }
    }
}
