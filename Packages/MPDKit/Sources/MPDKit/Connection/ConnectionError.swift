//
//  ConnectionError.swift
//  MPDKit
//
//  Created by Camille Scholtz on 20/06/2025.
//

import Foundation

/// Errors that can occur during MPD connection management.
public enum ConnectionManagerError: LocalizedError, Equatable {
    case invalidHost
    case invalidPort
    case unsupportedServerVersion

    case connectionFailure(String)
    case connectionTimeout
    case connectionUnexpectedClosure

    case commandAlreadyInFlight

    case commandFailed(code: Int, index: Int, command: String, message: String)
    case protocolViolation(String)
    case malformedResponse(String)
    case unsupportedOperation(String)

    /// MPD terminates a rejected command (or command list) with a single ACK.
    init(ack: String) {
        guard let match = ack.wholeMatch(of: /ACK \[([0-9]+)@([0-9]+)\] \{([^}]*)\} ?(.*)/),
              let code = Int(match.1), let index = Int(match.2)
        else {
            self = .protocolViolation(ack)
            return
        }

        self = .commandFailed(code: code, index: index, command: String(match.3),
                              message: String(match.4))
    }

    /// Only consulted for failures establishing or maintaining the session,
    /// not for a rejection of an individual library or playback command.
    public var requiresConfigurationChange: Bool {
        switch self {
        case .invalidHost, .invalidPort, .unsupportedServerVersion:
            true
        case let .commandFailed(code, _, _, _):
            // ACK_ERROR_PASSWORD and ACK_ERROR_PERMISSION.
            code == 3 || code == 4
        default:
            false
        }
    }

    public nonisolated var errorDescription: String? {
        switch self {
        case .invalidHost:
            "Invalid host provided."
        case .invalidPort:
            "Invalid port provided. Port must be between 1 and 65535."
        case .unsupportedServerVersion:
            "Unsupported MPD server version. Minimum required version is 0.21."
        case let .connectionFailure(details):
            "Network connection returned an error: \(details)"
        case .connectionTimeout:
            "Timed out waiting for the server to respond."
        case .connectionUnexpectedClosure:
            "Network connection was closed unexpectedly during operation."
        case .commandAlreadyInFlight:
            "Another command is already awaiting a response on this connection."
        case let .commandFailed(_, _, command, message):
            message.isEmpty ? command : message
        case let .protocolViolation(details):
            "MPD protocol violation: \(details)"
        case let .malformedResponse(details):
            "Received malformed or unexpected response format from server: \(details)"
        case let .unsupportedOperation(details):
            "Unsupported operation attempted: \(details)"
        }
    }
}
