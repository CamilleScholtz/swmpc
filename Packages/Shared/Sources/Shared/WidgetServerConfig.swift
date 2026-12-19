//
//  WidgetServerConfig.swift
//  Shared
//
//  Created by Camille Scholtz on 09/12/2025.
//

import Foundation

/// Only the endpoint and its identity are written to the App Group container.
public nonisolated struct WidgetServerConfig: Codable, Equatable, Sendable {
    private static let appGroupID = "group.com.camille.swmpc"
    private static let passwords = KeychainStore(service: "com.camille.swmpc.mpd",
                                                 accessGroup: appGroupID)

    public let id: UUID
    public let host: String
    public let port: Int

    public init(id: UUID, host: String, port: Int) {
        self.id = id
        self.host = host
        self.port = port
    }

    // A widget holding the old endpoint during an edit must never pick up
    // the replacement endpoint's password.
    private var account: String { "\(id.uuidString):\(port):\(host)" }

    public func password() throws -> String {
        try Self.passwords.string(for: account) ?? ""
    }

    public func setPassword(_ password: String?) throws {
        try Self.passwords.set(password, for: account)
    }

    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("widgetServerConfig")
    }

    public static func save(_ config: WidgetServerConfig?) {
        guard let url else { return }
        guard let config else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try JSONEncoder().encode(config).write(to: url, options: .atomic)
        } catch {
            // Do not leave a previous server (or a legacy plaintext password) behind.
            try? FileManager.default.removeItem(at: url)
        }
    }

    public static func load() -> WidgetServerConfig? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetServerConfig.self, from: data)
    }
}
