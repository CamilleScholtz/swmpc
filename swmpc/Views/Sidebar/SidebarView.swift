//
//  SidebarView.swift
//  swmpc
//
//  Created by Camille Scholtz on 01/31/2025.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

struct SidebarView: View {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator

    @State private var playlistToDelete: Playlist?

    @State private var isRenamingPlaylist = false
    @State private var playlistToRename: Playlist?

    @State private var isCreatingPlaylist = false
    @State private var playlistName = ""

    @FocusState private var isFocused: Bool

    private var playlists: [Playlist] {
        // Favorites always exists, so it keeps its row (and any selection)
        // while the rest of the list loads.
        let favorites = Playlist(name: "Favorites")
        guard mpd.state.isConnectionReady, !mpd.state.isLoadingPlaylists else { return [favorites] }
        return [favorites] + (mpd.playlists.playlists ?? [])
    }

    var body: some View {
        @Bindable var navigator = navigator

        List(selection: $navigator.category) {
            Text("swmpc")
                .font(.title2)
                .foregroundStyle(.secondary)
                .fontWeight(.semibold)
                .fontDesign(.rounded)
                .padding(.bottom, Layout.Padding.large)

            ForEach(CategoryDestination.categories) { category in
                NavigationLink(value: category) {
                    Label {
                        category.label
                    } icon: {
                        Image(systemSymbol: category.symbol)
                    }
                }
                .keyboardShortcut(category.shortcut ?? .none)
            }

            Section("Playlists") {
                ForEach(playlists) { playlist in
                    if isRenamingPlaylist, playlist == playlistToRename {
                        RenamePlaylistField(
                            playlist: playlist,
                            isRenamingPlaylist: $isRenamingPlaylist,
                            playlistToRename: $playlistToRename,
                            playlistName: $playlistName,
                            isFocused: $isFocused,
                        )
                    } else {
                        NavigationLink(value: CategoryDestination.playlist(playlist)) {
                            Label(playlist.name, systemSymbol: playlist.symbol)
                        }
                        .keyboardShortcut(.none)
                        .help(Text(playlist.name))
                        .contextMenu {
                            if playlist.name != "Favorites" {
                                Button {
                                    isRenamingPlaylist = true
                                    playlistName = playlist.name
                                    playlistToRename = playlist
                                    isFocused = true
                                } label: {
                                    Label("Rename Playlist", systemSymbol: .pencil)
                                }

                                Button(role: .destructive) {
                                    playlistToDelete = playlist
                                } label: {
                                    Label("Delete Playlist", systemSymbol: .trash)
                                }
                            }
                        }
                    }
                }

                if !mpd.state.isConnectionReady || mpd.state.isLoadingPlaylists {
                    ForEach(0 ..< 3) { index in
                        Label {
                            Capsule()
                                .frame(width: index.isMultiple(of: 2) ? 86 : 64, height: 10)
                        } icon: {
                            RoundedRectangle(cornerRadius: 4)
                                .frame(width: 14, height: 14)
                        }
                        .foregroundStyle(Color(.secondarySystemFill))
                        .accessibilityHidden(true)
                    }
                }

                if isCreatingPlaylist {
                    TextField("Untitled Playlist", text: $playlistName)
                        .focused($isFocused)
                        .onChange(of: isFocused) { _, value in
                            guard !value else {
                                return
                            }

                            Task {
                                try? await Task.sleep(for: .milliseconds(200))
                                isCreatingPlaylist = false
                                playlistName = ""
                            }
                        }
                        .onSubmit {
                            Task(priority: .userInitiated) {
                                try? await ConnectionManager.command {
                                    try await $0.createPlaylist(named: playlistName)
                                }

                                isCreatingPlaylist = false
                                playlistName = ""
                            }
                        }
                }

                Button {
                    isCreatingPlaylist = true
                    isFocused = true
                } label: {
                    Label("New Playlist", systemSymbol: .plus)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("n", modifiers: [.command])
            }
        }
        .listStyle(.sidebar)
        .toolbar(removing: .sidebarToggle)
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
    }
}
