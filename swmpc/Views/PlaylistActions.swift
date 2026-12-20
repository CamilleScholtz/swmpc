//
//  PlaylistActions.swift
//  swmpc
//
//  Created by Camille Scholtz on 20/12/2026.
//

import ButtonKit
import MPDKit
import SFSafeSymbols
import SwiftUI

/// The Rename and Delete actions in a playlist's context menu. Favorites
/// offers neither.
struct PlaylistContextMenu: View {
    let playlist: Playlist
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        if !playlist.isFavorites {
            Button("Rename Playlist", systemSymbol: .pencil, action: onRename)

            Button("Delete Playlist", systemSymbol: .trash, role: .destructive, action: onDelete)
        }
    }
}

extension View {
    /// Asks the user to confirm deleting the playlist in `playlist` while it
    /// is set, and deletes it from the server once confirmed.
    func deletePlaylistConfirmation(_ playlist: Binding<Playlist?>) -> some View {
        confirmationDialog("Delete Playlist", item: playlist, titleVisibility: .visible) { playlist in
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
