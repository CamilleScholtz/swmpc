//
//  QueueCommands.swift
//  MPDKit
//

/// The two fields from `status` needed to interpret `plchanges`. MPD does
/// not send a changed song for a deletion at the end of the queue.
public struct QueueRevision: Sendable, Equatable {
    public let version: UInt32
    public let length: Int

    init?(fields: [String: String]) {
        guard let version = fields["playlist"].flatMap(UInt32.init),
              let length = fields["playlistlength"].flatMap(Int.init), length >= 0
        else {
            return nil
        }
        self.version = version
        self.length = length
    }

    func applying(_ changes: [Song], to songs: [Song]) -> [Song]? {
        var result = songs
        if result.count > length {
            result.removeLast(result.count - length)
        }

        var previous = -1
        for song in changes {
            guard let position = song.position else { return nil }
            let index = Int(position)
            guard index > previous, index < length, index <= result.count else {
                return nil
            }
            if index == result.count {
                result.append(song)
            } else {
                result[index] = song
            }
            previous = index
        }
        return result.count == length ? result : nil
    }
}

public extension ConnectionManager {
    /// Pass a version only for songs loaded during the same MPD session.
    /// A restart can reuse both queue versions and song IDs.
    func getQueue(updating songs: [Song], from version: UInt32?,
                  to revision: QueueRevision?) async throws -> [Song]
    {
        if let version, let revision {
            if version == revision.version, songs.count == revision.length {
                return songs
            }
            if version < revision.version {
                do {
                    let changes = try await query("plchanges \(version)", as: Song.self)
                    if let updated = revision.applying(changes, to: songs) {
                        return updated
                    }
                } catch ConnectionManagerError.commandFailed {
                    // Some compatible servers support only playlistinfo.
                } catch ConnectionManagerError.malformedResponse {
                    // Discard the whole diff rather than apply part of it.
                }
            }
        }
        return try await getSongs(from: .queue)
    }
}
