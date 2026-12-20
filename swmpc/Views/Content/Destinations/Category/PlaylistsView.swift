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

    var body: some View {
        List {
            ForEach(mpd.playlists.all) { playlist in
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
                        if !playlist.isFavorites {
                            Button("Delete", systemSymbol: .trash, role: .destructive) {
                                playlistToDelete = playlist
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if !playlist.isFavorites {
                            Button("Rename", systemSymbol: .pencil) {
                                startRenaming(playlist)
                            }
                            .tint(.accentColor)
                        }
                    }
                    .contextMenu {
                        PlaylistContextMenu(playlist: playlist) {
                            startRenaming(playlist)
                        } onDelete: {
                            playlistToDelete = playlist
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
        .deletePlaylistConfirmation($playlistToDelete)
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

    private func startRenaming(_ playlist: Playlist) {
        isRenamingPlaylist = true
        playlistName = playlist.name
        playlistToRename = playlist
        isFocused = true
    }

    private func loadPlaylistCounts() async {
        playlistSongCounts[Playlist.favorites.name] = mpd.playlists.favorites.count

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
