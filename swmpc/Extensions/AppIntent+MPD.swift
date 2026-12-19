//
//  AppIntent+MPD.swift
//  swmpc
//
//  Created by Camille Scholtz on 27/05/2025.
//

import AppIntents
import MPDKit

/// A failure thrown from an intent's `perform()`.
///
/// Conforms to `CustomLocalizedStringResourceConvertible`, so Siri and
/// Shortcuts show the message instead of a generic failure, and Siri can use
/// it to decide what to do next.
enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    /// The MPD server could not be reached.
    case unreachable
    /// The MPD server is reachable but refused the request.
    case server(String)
    /// The requested item has no songs.
    case noSongs(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unreachable:
            "Could not reach the MPD server. Check that it is running and that swmpc is set up to connect to it."
        case let .server(message):
            "The MPD server could not do this: \(message)"
        case let .noSongs(name):
            "No songs found for \(name)."
        }
    }
}

extension AppIntent {
    /// Runs an MPD command, converting failures into an `IntentError` whose
    /// message Siri can speak, instead of surfacing a technical error.
    ///
    /// Connection failures become `.unreachable`; errors the server reports
    /// keep its own explanation.
    func command<T: Sendable>(
        _ operation: @Sendable (ConnectionManager<CommandMode>) async throws
            -> T,
    ) async throws -> T {
        do {
            return try await ConnectionManager.command(operation)
        } catch let error as ConnectionManagerError {
            switch error {
            case .commandFailed, .protocolViolation, .malformedResponse,
                 .unsupportedOperation:
                throw IntentError.server(error.localizedDescription)
            default:
                throw IntentError.unreachable
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw IntentError.unreachable
        }
    }
}
