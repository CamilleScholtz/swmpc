//
//  ServerManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 04/12/2025.
//

import Foundation
import MPDKit
import Shared

extension Server {
    /// Creates a server from a discovered Bonjour server.
    init(from discovered: DiscoveredServer) {
        self.init()

        name = discovered.name
        host = discovered.host
        port = discovered.port
    }

    fileprivate var endpoint: WidgetServerConfig {
        WidgetServerConfig(id: id, host: host, port: port)
    }
}

/// The defaults representation deliberately has no password field.
private struct SavedServer: Codable {
    let endpoint: WidgetServerConfig
    let name: String
    let artworkGetter: ArtworkGetter
    let streamingPort: Int?

    init(_ server: Server) {
        endpoint = server.endpoint
        name = server.name
        artworkGetter = server.artworkGetter
        streamingPort = server.streamingPort
    }

    func server() throws -> Server {
        try Server(id: endpoint.id, name: name, host: endpoint.host, port: endpoint.port,
                   password: endpoint.password(), artworkGetter: artworkGetter,
                   streamingPort: streamingPort)
    }
}

/// Manages server profiles in defaults and their passwords in the shared Keychain.
@Observable final class ServerManager {
    private(set) var servers: [Server] = []
    private(set) var selectedServerID: UUID?
    private(set) var storageError: Error?

    var selectedServer: Server? {
        servers.first { $0.id == selectedServerID }
    }

    init() {
        load()
    }

    /// Adds or updates a server. A failed Keychain write must not dismiss the
    /// editor or replace the saved configuration with an unusable one.
    func save(_ server: Server) throws {
        try retryLoadIfNeeded()
        let old = servers.first { $0.id == server.id }
        var updated = servers
        if let index = updated.firstIndex(where: { $0.id == server.id }) {
            updated[index] = server
        } else {
            updated.append(server)
        }

        let data = try JSONEncoder().encode(updated.map(SavedServer.init))
        if old?.password != server.password || old?.endpoint != server.endpoint {
            if !server.password.isEmpty || old?.password.isEmpty == false {
                try server.endpoint.setPassword(server.password)
            }
            if let old, old.endpoint != server.endpoint, !old.password.isEmpty {
                try old.endpoint.setPassword(nil)
            }
        }
        UserDefaults.standard.set(data, forKey: Setting.servers)
        servers = updated
        if old == nil || selectedServerID == server.id {
            select(server)
        }
    }

    func remove(_ server: Server) throws {
        try retryLoadIfNeeded()
        let updated = servers.filter { $0.id != server.id }
        let data = try JSONEncoder().encode(updated.map(SavedServer.init))
        if !server.password.isEmpty {
            try server.endpoint.setPassword(nil)
        }
        UserDefaults.standard.set(data, forKey: Setting.servers)
        servers = updated
        if selectedServerID == server.id {
            select(nil)
        }
    }

    func select(_ server: Server?) {
        selectedServerID = server?.id
        UserDefaults.standard.set(selectedServerID?.uuidString, forKey: Setting.selectedServerID)
        syncSelectedServer()
    }

    /// If the Keychain was unavailable at launch, never overwrite the
    /// original profiles with a partial list or drop an unmigrated secret.
    private func retryLoadIfNeeded() throws {
        if storageError != nil {
            load()
            if let storageError { throw storageError }
        }
    }

    private func load() {
        let defaults = UserDefaults.standard
        selectedServerID = defaults.string(forKey: Setting.selectedServerID)
            .flatMap(UUID.init(uuidString:))
        storageError = nil
        defer { syncSelectedServer() }

        guard let data = defaults.data(forKey: Setting.servers) else { return }
        do {
            let decoder = JSONDecoder()
            if let profiles = try? decoder.decode([SavedServer].self, from: data) {
                servers = try profiles.map { try $0.server() }
            } else {
                // Older versions encoded Server directly. Only replace that
                // copy once every password has reached the Keychain.
                servers = try decoder.decode([Server].self, from: data)
                for server in servers where !server.password.isEmpty {
                    try server.endpoint.setPassword(server.password)
                }
                defaults.set(try JSONEncoder().encode(servers.map(SavedServer.init)),
                             forKey: Setting.servers)
            }
        } catch {
            storageError = error
        }
    }

    private func syncSelectedServer() {
        ConnectionConfiguration.server = selectedServer
        WidgetServerConfig.save(selectedServer?.endpoint)
    }
}
