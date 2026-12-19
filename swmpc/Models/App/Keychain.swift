//
//  Keychain.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/07/2026.
//

import Foundation
import Shared

/// Provider API tokens stay in the app's private Keychain group.
nonisolated enum Keychain {
    private static let store = KeychainStore(
        service: "\(Bundle.main.bundleIdentifier ?? "swmpc").intelligence",
    )

    static func string(for account: String) -> String? {
        try? store.string(for: account)
    }

    static func set(_ value: String?, for account: String) {
        try? store.set(value, for: account)
    }
}
