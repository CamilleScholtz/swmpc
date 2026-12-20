//
//  StorefrontManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 20/12/2026.
//

import Foundation
import Observation
import StoreKit

/// Tracks the App Store storefront the app was obtained from, to keep
/// generative AI features out of regions that regulate them.
///
/// The storefront is the region of the user's App Store account, which is
/// what App Store compliance declarations are about. Locale, language and
/// network location say nothing about it.
@Observable final class StorefrontManager {
    static let shared = StorefrontManager()

    /// Storefronts where AI features are withheld, as ISO 3166-1 alpha-3
    /// codes. China mainland requires a model filing for them.
    private nonisolated static let restrictedStorefronts: Set<String> = ["CHN"]

    /// Whether AI features must stay hidden. Starts from the storefront seen
    /// on the previous launch, so nothing flashes on screen before StoreKit
    /// answers.
    private(set) var restrictsIntelligence: Bool

    private init() {
        restrictsIntelligence = Self.lastKnownRestrictsIntelligence

        Task {
            await apply(Self.currentCountryCode())

            for await storefront in Storefront.updates {
                apply(Self.override ?? storefront.countryCode)
            }
        }
    }

    /// The answer for the last storefront StoreKit reported, readable from
    /// any isolation. Views should observe `restrictsIntelligence` instead.
    nonisolated static var lastKnownRestrictsIntelligence: Bool {
        isRestricted(override ?? UserDefaults.standard.string(forKey: Setting.storefront))
    }

    /// Asks StoreKit rather than trusting the cached value, for code paths
    /// such as Siri and Shortcuts that can run before the cache is filled.
    ///
    /// - Returns: `true` when AI features must not run.
    static func checkRestrictsIntelligence() async -> Bool {
        let code = await currentCountryCode()
        shared.apply(code)

        return shared.restrictsIntelligence
    }

    /// The current storefront's country code. `nil` when no App Store account
    /// is signed in, which is not treated as a restricted region.
    private static func currentCountryCode() async -> String? {
        if let override {
            return override
        }

        return await Storefront.current?.countryCode
    }

    /// Lets a debug build pretend to be on another storefront, by launching
    /// with `-storefront_override CHN`.
    private nonisolated static var override: String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "storefront_override")
        #else
            nil
        #endif
    }

    private nonisolated static func isRestricted(_ code: String?) -> Bool {
        code.map(restrictedStorefronts.contains) ?? false
    }

    /// Stores a known storefront. An unknown one keeps the last known value,
    /// so signing out of the App Store doesn't lift a restriction.
    private func apply(_ code: String?) {
        guard let code else {
            return
        }

        UserDefaults.standard.set(code, forKey: Setting.storefront)

        let restricted = Self.isRestricted(code)
        if restricted != restrictsIntelligence {
            restrictsIntelligence = restricted
        }
    }
}
