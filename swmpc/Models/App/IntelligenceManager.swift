//
//  IntelligenceManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 04/03/2025.
//

import Foundation
import FoundationModels
import FoundationModelsUtilities
import MPDKit
import SFSafeSymbols

/// Errors that can occur during intelligence operations.
///
/// Conforms to `CustomLocalizedStringResourceConvertible` so Siri and
/// Shortcuts show the message instead of a generic failure.
enum IntelligenceManagerError: LocalizedError, CustomLocalizedStringResourceConvertible {
    /// The provider's API token is missing.
    case missingToken
    /// The provider is misconfigured (e.g. an invalid custom base URL).
    case invalidConfiguration
    /// AI features are withheld on this App Store storefront.
    case regionRestricted
    /// The device does not support Apple Intelligence.
    case appleIntelligenceUnavailable
    /// Apple Intelligence is turned off or not ready yet.
    case appleIntelligenceNotReady
    /// The daily Private Cloud Compute quota is used up.
    case quotaReached(resetDate: Date?)
    /// The prompt does not fit the model's context window.
    case contextSizeExceeded(contextSize: Int?, tokenCount: Int?)
    /// The provider is rate limiting requests.
    case rateLimited
    /// The model declined the request.
    case refused
    /// The model does not support the language of the description.
    case unsupportedLanguage
    /// The model could not be reached over the network.
    case network
    /// The model service is temporarily unavailable.
    case serviceUnavailable
    /// The operation timed out.
    case timeout
    /// The provider rejected the API token.
    case invalidToken
    /// The provider reported a problem, in its own words.
    case provider(String)
    /// None of the albums the model returned exist in the library.
    case noMatches

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .missingToken:
            "API token missing: Add a token in Settings"
        case .invalidConfiguration:
            "Invalid provider configuration: Check the base URL in Settings"
        case .regionRestricted:
            "AI playlist generation is not available in your region"
        case .appleIntelligenceUnavailable:
            "Apple Intelligence is not available on this device: Select another provider in Settings"
        case .appleIntelligenceNotReady:
            "Apple Intelligence is not ready: Turn it on in System Settings, or wait until it has finished setting up"
        case let .quotaReached(resetDate?):
            "Apple Intelligence limit reached: Try again after \(resetDate.formatted(date: .omitted, time: .shortened))"
        case .quotaReached:
            "Apple Intelligence limit reached: Try again later"
        case .contextSizeExceeded:
            "Your library is too large for this model: Try another provider in Settings"
        case .rateLimited:
            "Too many requests: Wait a moment and try again"
        case .refused:
            "The model declined this description: Try describing the music differently"
        case .unsupportedLanguage:
            "This language is not supported: Try writing the description in another language"
        case .network:
            "Could not reach the model: Check your network connection"
        case .serviceUnavailable:
            "The model is temporarily unavailable: Try again later"
        case .timeout:
            "Request timed out: Try again or check network connection"
        case .invalidToken:
            "API token rejected: Check the token and model in Settings"
        case let .provider(message):
            "The model provider reported a problem: \(message)"
        case .noMatches:
            "No matching albums found: Try rephrasing the description"
        }
    }

    var errorDescription: String? {
        String(localized: localizedStringResource)
    }

    /// Translates an error thrown while generating into an
    /// `IntelligenceManagerError`, so every provider's failures read the same.
    ///
    /// - Parameter error: The error to translate.
    /// - Returns: The matching error, or `nil` when there is none.
    static func translate(_ error: any Error) -> Self? {
        if let error = PrivateCloudCompute.translate(error) {
            return error
        }

        switch error {
        case let error as Self:
            return error
        case let error as ChatCompletionsLanguageModel.RequestError:
            guard case let .httpError(statusCode, data) = error else {
                return nil
            }

            switch statusCode {
            case 401, 403:
                return .invalidToken
            case 429:
                return .rateLimited
            case 500...:
                return .serviceUnavailable
            default:
                let message = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if message.localizedCaseInsensitiveContains("context") {
                    return .contextSizeExceeded(contextSize: nil, tokenCount: nil)
                }

                return message.isEmpty ? nil : .provider(String(message.prefix(300)))
            }
        case let error as ChatCompletionsLanguageModel.APIError:
            return .provider(error.message)
        case is URLError:
            return .network
        default:
            return nil
        }
    }
}

/// Target destination for intelligence-generated songs.
enum IntelligenceTarget: Identifiable {
    /// Add songs to a specific playlist.
    case playlist(Playlist)
    /// Add songs directly to the playback queue.
    case queue

    var id: String {
        switch self {
        case let .playlist(playlist): "playlist-\(playlist.name)"
        case .queue: "queue"
        }
    }
}

/// Available AI providers for generating playlists.
///
/// Apple Intelligence (the default) runs on Private Cloud Compute and needs no
/// API token. Every other provider is reached through its OpenAI-compatible
/// chat completions endpoint with `ChatCompletionsLanguageModel` from
/// FoundationModelsUtilities, so all providers share one FoundationModels
/// session path.
nonisolated enum IntelligenceProvider: String, Identifiable, CaseIterable {
    case apple
    case openAI = "openai"
    case anthropic
    case gemini
    case openRouter = "openrouter"
    case grok
    case custom

    var id: String {
        rawValue
    }

    /// Providers that reach an external API and need user configuration.
    static let configurable: [IntelligenceProvider] = allCases.filter { $0 != .apple }

    /// Display name for the provider.
    var name: String {
        switch self {
        case .apple: "Apple Intelligence"
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        case .openRouter: "OpenRouter"
        case .grok: "Grok"
        case .custom: "Custom"
        }
    }

    /// Fallback model identifier when the user has not selected one.
    var defaultModel: String {
        switch self {
        case .apple: ""
        case .openAI: "gpt-6-luna"
        case .anthropic: "claude-haiku-5-5"
        case .gemini: "gemini-3.5-flash-lite"
        case .openRouter: "google/gemini-3.5-flash-lite"
        case .grok: "grok-4.3"
        case .custom: ""
        }
    }

    /// Keychain account for storing the API token.
    var tokenKey: String {
        "\(rawValue)_token"
    }

    /// UserDefaults key for storing the user-selected model identifier.
    var modelKey: String {
        "\(rawValue)_model"
    }

    /// The stored API token, or an empty string when none is set.
    ///
    /// Tokens live in the Keychain. A token written to UserDefaults by an
    /// earlier version is migrated to the Keychain on first read.
    var token: String {
        if let stored = Keychain.string(for: tokenKey) {
            return stored
        }

        if let legacy = UserDefaults.standard.string(forKey: tokenKey), !legacy.isEmpty {
            Keychain.set(legacy, for: tokenKey)
            UserDefaults.standard.removeObject(forKey: tokenKey)

            return legacy
        }

        return ""
    }

    /// The user-selected model identifier, or the default if none is set.
    var selectedModel: String {
        let stored = UserDefaults.standard.string(forKey: modelKey) ?? ""
        return stored.isEmpty ? defaultModel : stored
    }

    /// Base URL of the provider's OpenAI-compatible chat completions
    /// endpoint, or `nil` for Apple Intelligence or a bad custom URL.
    ///
    /// `ChatCompletionsLanguageModel` appends `/chat/completions` to a URL
    /// whose path has a version component such as `v1`, and
    /// `/v1/chat/completions` otherwise, which is the path Gemini serves
    /// under `v1beta/openai`.
    private var baseURL: URL? {
        switch self {
        case .apple:
            nil
        case .openAI:
            URL(string: "https://api.openai.com/v1")
        case .anthropic:
            URL(string: "https://api.anthropic.com/v1")
        case .gemini:
            URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")
        case .grok:
            URL(string: "https://api.x.ai/v1")
        case .openRouter:
            URL(string: "https://openrouter.ai/api/v1")
        case .custom:
            Self.customBaseURL
        }
    }

    /// Parses the user-provided custom host into a base URL.
    private static var customBaseURL: URL? {
        let raw = (UserDefaults.standard.string(forKey: Setting.customHost) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return nil
        }

        return URL(string: raw.contains("://") ? raw : "http://\(raw)")
    }

    /// Whether the provider can constrain its output to a schema. Without
    /// it, the model is asked for plain text, one album per line.
    ///
    /// Anthropic's OpenAI-compatible endpoint rejects schemas with array
    /// limits such as `maxItems`, so it gets plain text. Other providers fall
    /// back to plain text when they reject the schema.
    var supportsGuidedGeneration: Bool {
        self != .anthropic
    }

    /// Builds the FoundationModels model for this provider.
    ///
    /// Apple Intelligence uses Private Cloud Compute. Every other provider is
    /// reached through its OpenAI-compatible chat completions endpoint.
    ///
    /// - Parameter guidedGeneration: Whether to constrain the output to a
    ///   schema, or `nil` for the provider's default.
    /// - Returns: A configured `LanguageModel` instance.
    /// - Throws: `IntelligenceManagerError.invalidConfiguration` for a bad
    ///           custom URL.
    func makeModel(guidedGeneration: Bool? = nil) throws -> any LanguageModel {
        guard self != .apple else {
            return PrivateCloudComputeLanguageModel()
        }

        guard let url = baseURL else {
            throw IntelligenceManagerError.invalidConfiguration
        }

        let key = token

        return ChatCompletionsLanguageModel(
            name: selectedModel,
            url: url,
            additionalHeaders: key.isEmpty ? [:] : ["Authorization": "Bearer \(key)"],
            supportsGuidedGeneration: guidedGeneration ?? supportsGuidedGeneration,
        )
    }
}

/// Response structure for AI-generated playlists.
/// Marked as nonisolated so guided generation can run off the main actor.
@Generable
nonisolated struct IntelligenceResponse {
    /// The chosen albums, in "Artist - Album" format.
    @Guide(description: "Chosen albums, copied verbatim, in playback order", .maximumCount(20))
    var albums: [String]
}

/// Generates AI-powered playlists using a configurable model provider.
///
/// The feature is stateless, so it lives as a namespace rather than an
/// instance.
nonisolated enum IntelligenceManager {
    /// An album offered to the model, with the line that describes it.
    private struct Entry {
        let album: Album
        let line: String
    }

    /// Prompt budget, in tokens, for the album list when the provider's
    /// context size is unknown.
    private static let defaultTokenBudget = 12000

    /// Tokens kept free for the instructions, the schema, and the response.
    private static let reservedTokens = 2000

    /// Separator between an album and its genre in the album list.
    private static let genreSeparator = " | "

    /// System instructions given to every provider.
    private static let instructions = """
    You are an expert music curator with comprehensive knowledge of artists, albums, genres, and styles across all eras and popularity levels.

    <task>
    Analyze the user's playlist description and select matching albums from their provided list. Return only albums that appear in the user's list.
    </task>

    <input_format>
    The user will provide:
    1. A playlist description (theme, mood, genre, era, or other criteria)
    2. A list of available albums, one per line, formatted as `[artist] - [title]`, optionally followed by ` | [genre]`
    </input_format>

    <selection_guidelines>
    - Select 5-20 albums depending on request specificity
    - Prioritize strong matches over weak connections; if only a few albums truly fit, return just those rather than padding with loose matches
    - For broad requests (e.g., "best albums"): select diverse, highly-regarded works
    - For specific requests (e.g., "ambient electronic from the 90s"): focus tightly on criteria
    - Use the genre, when given, as a hint, but rely on your own knowledge of the artist and album too
    - Balance variety with coherence unless the description requires otherwise
    - The description may be written in any language; interpret it and match against the list regardless of language
    </selection_guidelines>

    <output_rules>
    - Copy the `[artist] - [title]` part of each selected line verbatim, character for character, including punctuation, dashes, and capitalization; leave out the genre
    - Never invent, translate, or reformat album names, and never include an album that is not in the list
    - List each album at most once
    - Order the albums so they flow well when played back to back (e.g., by energy, mood, or era)
    </output_rules>
    """

    /// Appended to the prompt when the provider cannot constrain its output
    /// to a schema.
    private static let plainTextFormat = """

    <response_format>
    Reply with only the chosen `[artist] - [title]` lines, one per line, at most 20, with no numbering, bullets, or other text.
    </response_format>
    """

    /// The most albums a response may hold.
    private static let maximumAlbums = 20

    /// The currently selected provider, defaulting to Apple Intelligence.
    static var currentProvider: IntelligenceProvider {
        UserDefaults.standard.string(forKey: Setting.intelligenceModel)
            .flatMap { IntelligenceProvider(rawValue: $0) } ?? .apple
    }

    /// Symbol representing the current provider in AI-related controls.
    static var symbol: SFSymbol {
        currentProvider == .apple ? .siri : .sparkles
    }

    /// Why the selected provider cannot be used right now, or `nil` when it
    /// can. Apple Intelligence needs a supported, ready device with quota
    /// left; any other provider needs a token (or a custom endpoint). No
    /// provider can be used on a storefront that restricts AI features.
    static var unavailableReason: IntelligenceManagerError? {
        guard !StorefrontManager.lastKnownRestrictsIntelligence else {
            return .regionRestricted
        }

        return switch currentProvider {
        case .apple:
            switch PrivateCloudCompute.status {
            case .available:
                nil
            case .deviceNotEligible:
                .appleIntelligenceUnavailable
            case .systemNotReady:
                .appleIntelligenceNotReady
            case let .quotaReached(resetDate):
                .quotaReached(resetDate: resetDate)
            }
        case .custom:
            nil
        default:
            currentProvider.token.isEmpty ? .missingToken : nil
        }
    }

    /// Whether AI features may be shown at all. They are hidden entirely on
    /// storefronts that restrict them, instead of being shown disabled.
    @MainActor static var isOffered: Bool {
        !StorefrontManager.shared.restrictsIntelligence
    }

    /// Whether the selected provider is configured and usable. This gates
    /// AI features wherever they are offered.
    static var isEnabled: Bool {
        unavailableReason == nil
    }

    /// Fetches the library the model chooses from: the first track of every
    /// album, which carries the album's genre.
    ///
    /// - Returns: One song per album.
    /// - Throws: Connection or command errors.
    static func fetchLibrary() async throws -> [Song] {
        try await ConnectionManager.command {
            try await $0.getAlbumLeadTracks()
        }
    }

    /// Prepares the selected provider for a request, so the first response
    /// arrives sooner. Call it when the user starts describing a playlist.
    static func prewarm() {
        guard isEnabled, let model = try? currentProvider.makeModel() else {
            return
        }

        LanguageModelSession(model: model, instructions: instructions).prewarm()
    }

    /// Generates a playlist based on a prompt and adds songs to the specified
    /// target.
    ///
    /// Apple Intelligence enforces its own time limit, so `timeout` only
    /// applies to the other providers.
    ///
    /// - Parameters:
    ///   - target: Destination for generated songs (playlist or queue).
    ///   - prompt: Natural language description of desired playlist.
    ///   - library: The library from `fetchLibrary()`, when already fetched.
    ///   - timeout: Maximum time to wait before cancelling.
    ///   - onProgress: Called with a completed fraction and a stage
    ///                 description as the generation advances.
    ///   - onAlbums: Called with the albums chosen so far while the model
    ///               responds.
    /// - Returns: The songs that were added to the target.
    /// - Throws: An `IntelligenceManagerError` describing the failure,
    ///           `CancellationError` when cancelled, or connection and
    ///           command errors.
    @discardableResult
    static func fill(target: IntelligenceTarget, prompt: String,
                     library: [Song]? = nil, timeout: TimeInterval = 60,
                     onProgress: (@Sendable (Double, String) -> Void)? = nil,
                     onAlbums: (@Sendable ([String]) -> Void)? = nil)
        async throws -> [Song]
    {
        guard await !StorefrontManager.checkRestrictsIntelligence() else {
            throw IntelligenceManagerError.regionRestricted
        }

        let provider = currentProvider

        do {
            guard provider != .apple else {
                return try await generate(target: target, prompt: prompt,
                                          library: library,
                                          provider: provider,
                                          onProgress: onProgress,
                                          onAlbums: onAlbums)
            }

            return try await withTimeout(seconds: timeout) {
                try await generate(target: target, prompt: prompt,
                                   library: library, provider: provider,
                                   onProgress: onProgress,
                                   onAlbums: onAlbums)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw IntelligenceManagerError.translate(error) ?? error
        }
    }

    /// The work behind `fill`, without the timeout and error translation.
    private static func generate(target: IntelligenceTarget, prompt: String,
                                 library: [Song]?,
                                 provider: IntelligenceProvider,
                                 onProgress: (@Sendable (Double, String) -> Void)?,
                                 onAlbums: (@Sendable ([String]) -> Void)?)
        async throws -> [Song]
    {
        if let reason = unavailableReason {
            throw reason
        }

        onProgress?(0.1, String(localized: "Fetching library"))

        let library = if let library {
            library
        } else {
            try await fetchLibrary()
        }

        let entries = library.map { song in
            let genre = song.genre?.trimmingCharacters(in: .whitespaces) ?? ""
            let line = genre.isEmpty
                ? song.album.description
                : song.album.description + genreSeparator + genre

            return Entry(album: song.album, line: line)
        }

        var budget = await tokenBudget(for: provider)

        onProgress?(0.3, String(localized: "Choosing albums"))

        var chosen: [String]
        do {
            chosen = try await choose(
                from: select(entries, matching: prompt, budget: budget),
                prompt: prompt, provider: provider, onProgress: onProgress,
                onAlbums: onAlbums,
            )
        } catch {
            guard case let .contextSizeExceeded(contextSize, tokenCount)? =
                IntelligenceManagerError.translate(error)
            else {
                throw error
            }

            // Retry once with an album list scaled to what the model reported
            // would fit, or half the list when it did not say.
            let scale = if let contextSize, let tokenCount, tokenCount > 0 {
                Double(contextSize - reservedTokens) / Double(tokenCount)
            } else {
                0.5
            }
            budget = Int(Double(budget) * min(max(scale, 0.1), 0.9))

            chosen = try await choose(
                from: select(entries, matching: prompt, budget: budget),
                prompt: prompt, provider: provider, onProgress: onProgress,
                onAlbums: onAlbums,
            )
        }

        onProgress?(0.8, String(localized: "Collecting songs"))

        let songs = try await collectSongs(from: chosen, albums: entries.map(\.album))
        guard !songs.isEmpty else {
            throw IntelligenceManagerError.noMatches
        }

        try await addSongs(songs, to: target)

        onProgress?(1.0, String(localized: "Done"))

        return songs
    }

    /// The number of tokens the album list may use for a provider.
    ///
    /// Apple Intelligence reports its context size; other providers use a
    /// conservative default, since custom endpoints may run small local
    /// models.
    private static func tokenBudget(for provider: IntelligenceProvider) async -> Int {
        guard provider == .apple,
              let contextSize = try? await PrivateCloudCompute.contextSize
        else {
            return defaultTokenBudget
        }

        return max(contextSize - reservedTokens, defaultTokenBudget / 4)
    }

    /// A conservative estimate of the tokens a line takes, at roughly three
    /// UTF-8 bytes per token.
    private static func estimatedTokens(_ line: String) -> Int {
        line.utf8.count / 3 + 1
    }

    /// Picks the albums to offer the model within a token budget.
    ///
    /// When the whole library fits, it is offered as is. Otherwise albums
    /// whose artist, title, or genre share words with the description come
    /// first, and the rest of the budget is filled at random, so a large
    /// library still offers the albums the description asks for.
    ///
    /// - Parameters:
    ///   - entries: The whole library.
    ///   - prompt: The user's description.
    ///   - budget: The tokens the album list may use.
    /// - Returns: The albums to offer, in library order.
    private static func select(_ entries: [Entry], matching prompt: String,
                               budget: Int) -> [Entry]
    {
        let total = entries.reduce(0) { $0 + estimatedTokens($1.line) }
        guard total > budget else {
            return entries
        }

        let terms = Set(prompt.folded
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count >= 3 })

        let ranked = entries.shuffled()
            .map { entry in
                let line = entry.line.folded
                return (entry, terms.count(where: { line.contains($0) }))
            }
            .sorted { $0.1 > $1.1 }

        var used = 0
        var picked = Set<String>()
        for (entry, _) in ranked {
            let cost = estimatedTokens(entry.line)
            guard used + cost <= budget else {
                break
            }

            used += cost
            picked.insert(entry.album.id)
        }

        return entries.filter { picked.contains($0.album.id) }
    }

    /// Asks the provider's model to choose albums, in plain text when the
    /// provider rejects the response schema.
    ///
    /// - Parameters:
    ///   - entries: The albums to offer.
    ///   - prompt: The user's description.
    ///   - provider: The provider to ask.
    ///   - onProgress: Called as albums are chosen.
    ///   - onAlbums: Called with the albums chosen so far.
    /// - Returns: The chosen albums, in "Artist - Album" format.
    /// - Throws: Generation errors from the provider.
    private static func choose(from entries: [Entry], prompt: String,
                               provider: IntelligenceProvider,
                               onProgress: (@Sendable (Double, String) -> Void)?,
                               onAlbums: (@Sendable ([String]) -> Void)?)
        async throws -> [String]
    {
        let guided = provider.supportsGuidedGeneration

        do {
            return try await choose(from: entries, prompt: prompt,
                                    model: provider.makeModel(),
                                    guided: guided, onProgress: onProgress,
                                    onAlbums: onAlbums)
        } catch where guided && provider != .apple && rejectsSchema(error) {
            return try await choose(from: entries, prompt: prompt,
                                    model: provider.makeModel(guidedGeneration: false),
                                    guided: false, onProgress: onProgress,
                                    onAlbums: onAlbums)
        }
    }

    /// Asks a model to choose albums, streaming its picks as they arrive.
    ///
    /// - Parameters:
    ///   - entries: The albums to offer.
    ///   - prompt: The user's description.
    ///   - model: The model to ask.
    ///   - guided: Whether the model's output is constrained to
    ///             `IntelligenceResponse`; otherwise it answers one album per
    ///             line.
    ///   - onProgress: Called as albums are chosen.
    ///   - onAlbums: Called with the albums chosen so far.
    /// - Returns: The chosen albums, in "Artist - Album" format.
    /// - Throws: Generation errors from the model.
    private static func choose(from entries: [Entry], prompt: String,
                               model: any LanguageModel, guided: Bool,
                               onProgress: (@Sendable (Double, String) -> Void)?,
                               onAlbums: (@Sendable ([String]) -> Void)?)
        async throws -> [String]
    {
        let userPrompt = """
        <playlist_description>
        \(prompt)
        </playlist_description>

        <available_albums>
        \(entries.map(\.line).joined(separator: "\n"))
        </available_albums>
        """

        let session = LanguageModelSession(model: model, instructions: instructions)

        func report(_ albums: [String]) {
            onAlbums?(albums)
            onProgress?(0.3 + 0.5 * min(Double(albums.count) / Double(maximumAlbums), 1),
                        String(localized: "Choosing albums"))
        }

        guard !guided else {
            var albums: [String] = []
            for try await snapshot in session.streamResponse(
                to: userPrompt, generating: IntelligenceResponse.self,
            ) {
                albums = snapshot.content.albums ?? []
                report(albums)
            }

            return albums
        }

        var text = ""
        for try await snapshot in session.streamResponse(to: userPrompt + plainTextFormat) {
            text = snapshot.content
            // The last line may still be arriving.
            report(albums(in: text, complete: false))
        }

        return albums(in: text, complete: true)
    }

    /// Parses a plain-text response of one album per line, forgiving the
    /// numbering, bullets, and quotes models tend to add anyway.
    ///
    /// - Parameters:
    ///   - text: The response so far.
    ///   - complete: Whether the response has finished; otherwise its last
    ///               line is left out.
    /// - Returns: The albums, at most `maximumAlbums`.
    private static func albums(in text: String, complete: Bool) -> [String] {
        var lines = text.split(whereSeparator: \.isNewline).map(String.init)
        if !complete, !text.hasSuffix("\n"), !lines.isEmpty {
            lines.removeLast()
        }

        return Array(lines
            .map { line in
                line
                    .replacing(/^\s*(?:[-*•]|\d+[.)])\s*/, with: "")
                    .trimmingCharacters(in: CharacterSet(charactersIn: "`\"'").union(.whitespaces))
            }
            .filter { !$0.isEmpty && !$0.hasPrefix("<") }
            .prefix(maximumAlbums))
    }

    /// Whether an error says the provider does not accept a response schema.
    private static func rejectsSchema(_ error: any Error) -> Bool {
        let message: String
        switch error {
        case LanguageModelError.unsupportedCapability:
            return true
        case let ChatCompletionsLanguageModel.RequestError.httpError(statusCode, data)
            where statusCode == 400 || statusCode == 422:
            message = String(data: data, encoding: .utf8) ?? ""
        case let error as ChatCompletionsLanguageModel.APIError:
            message = [error.message, error.param ?? ""].joined(separator: " ")
        default:
            return false
        }

        return ["response_format", "json_schema", "schema", "maxItems"]
            .contains { message.localizedCaseInsensitiveContains($0) }
    }

    /// Normalizes an album description for lookup, forgiving the small
    /// transcription drift models introduce: a copied genre suffix, casing,
    /// diacritics, dash variants, and whitespace runs.
    private static func matchKey(_ description: String) -> String {
        let album = description.components(separatedBy: genreSeparator).first ?? description

        return album
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Collects songs from album names in the AI response, preserving the
    /// order the model chose and skipping duplicates and unknown albums.
    ///
    /// - Parameters:
    ///   - playlist: Array of album names in "Artist - Album" format.
    ///   - albums: Available albums from MPD library.
    /// - Returns: Array of songs from matched albums.
    /// - Throws: Errors from fetching album songs.
    private static func collectSongs(from playlist: [String], albums: [Album]) async
        throws -> [Song]
    {
        let albumsByKey = Dictionary(
            albums.map { (matchKey($0.description), $0) },
            uniquingKeysWith: { first, _ in first },
        )

        var seen = Set<String>()
        var songs: [Song] = []

        for albumName in playlist {
            let key = matchKey(albumName)
            guard seen.insert(key).inserted, let album = albumsByKey[key] else {
                continue
            }

            try await songs.append(contentsOf: album.getSongs())
        }

        return songs
    }

    /// Adds collected songs to the specified target destination.
    ///
    /// Songs are only added; playback is never started. For the playlist
    /// target a `.playlistModifiedNotification` is posted so an open playlist
    /// view reloads its songs (queue changes propagate via idle events).
    ///
    /// - Parameters:
    ///   - songs: Songs to add.
    ///   - target: Destination (playlist or queue).
    /// - Throws: Errors from MPD command operations.
    private static func addSongs(_ songs: [Song], to target: IntelligenceTarget) async throws {
        switch target {
        case let .playlist(playlist):
            try await ConnectionManager.command {
                try await $0.add(songs: songs, to: .playlist(playlist))
            }

            await NotificationCenter.default.post(name: .playlistModifiedNotification, object: nil)
        case .queue:
            try await ConnectionManager.command {
                try await $0.add(songs: songs, to: .queue)
            }
        }
    }

    /// Executes an async operation with a timeout.
    ///
    /// - Parameters:
    ///   - seconds: Maximum time to wait before cancelling.
    ///   - operation: The async operation to execute.
    /// - Returns: Result from the operation if completed within timeout.
    /// - Throws: `IntelligenceManagerError.timeout` if operation exceeds time
    ///           limit, or any error thrown by the operation itself.
    private static func withTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async throws -> T,
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw IntelligenceManagerError.timeout
            }

            guard let result = try await group.next() else {
                throw IntelligenceManagerError.timeout
            }

            group.cancelAll()

            return result
        }
    }
}
