//
//  ConnectionConfiguration.swift
//  MPDKit
//
//  Created by Camille Scholtz on 20/06/2025.
//

import Synchronization

/// Holds the server configuration used by new connection managers.
public enum ConnectionConfiguration {
    /// Connections created during the same selection share a tag cache. A
    /// late response from an old connection can only fill its own cache.
    final class Selection: Sendable {
        let server: Server
        let availableTags = Mutex<Set<String>?>(nil)

        init(server: Server) {
            self.server = server
        }
    }

    private static let storage = Mutex<Selection?>(nil)

    static var selection: Selection? {
        storage.withLock { $0 }
    }

    public static var server: Server? {
        get { selection?.server }
        set { storage.withLock { $0 = newValue.map(Selection.init) } }
    }
}
