//
//  QueueManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 07/11/2024.
//

import MPDKit
import Observation

/// Manages the MPD queue, handling song operations.
@Observable final class QueueManager {
    /// The songs in the queue.
    private(set) var songs: [Song] = []

    @ObservationIgnored private var version: UInt32?
    @ObservationIgnored var pendingRevision: QueueRevision?

    /// Versions are meaningful only within one uninterrupted idle session.
    func invalidate() {
        version = nil
        pendingRevision = nil
    }

    func set(on connection: ConnectionManager<some ConnectionMode>) async throws {
        let revision = pendingRevision
        let updated = try await connection.getQueue(updating: songs, from: version,
                                                    to: revision)
        try Task.checkCancellation()
        guard revision == pendingRevision else { return }

        songs = updated
        // The queue may have changed again between status and playlistinfo.
        version = revision?.length == updated.count ? revision?.version : nil
    }
}
