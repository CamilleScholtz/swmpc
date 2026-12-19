//
//  SharedCommands.swift
//  MPDKit
//
//  Created by Camille Scholtz on 20/06/2025.
//

import Foundation
import OrderedCollections

/// Shared commands available to all connection modes.
public extension ConnectionManager {
    /// Retrieves the current status of the media player from the server.
    ///
    /// This asynchronous function sends a command list containing "status" and
    /// "currentsong" to the server. It parses the combined response to extract
    /// various status parameters and the full details of the currently playing
    /// song, avoiding the need for a second network call.
    ///
    /// - Returns: A tuple containing:
    ///   - `state`: The current player state (`play`, `pause`, or `stop`).
    ///   - `isConsume`: A Boolean indicating if consume playback is enabled.
    ///   - `isRandom`: A Boolean indicating if random playback is enabled.
    ///   - `isRepeat`: A Boolean indicating if repeat playback is enabled.
    ///   - `repeatMode`: The combined repeat and single playback options.
    ///   - `elapsed`: The elapsed playback time in seconds.
    ///   - `song`: The currently playing song, if any.
    ///   - `volume`: The current volume level (0-100).
    ///   - `bitrate`: The current decoded stream bitrate in kilobits per second.
    ///   - `audioFormat`: The format of the audio being decoded.
    ///   - `queueRevision`: The queue version and length, if both were sent.
    /// - Throws: An error if the response is malformed or if the underlying
    ///           command execution fails.
    func getStatusData() async throws -> (state: PlayerState?, isConsume: Bool?,
                                          isRandom: Bool?, isRepeat: Bool?,
                                          repeatMode: RepeatMode, elapsed: Double?, song: Song?, volume:
                                          Int?, bitrate: Int?, audioFormat:
                                          AudioFormat?, queueRevision:
                                          QueueRevision?)
    {
        let lines = try await run(["status", "currentsong"])

        var fields: [String: String] = [:]
        for line in lines where line != "OK" {
            let (key, value) = try parseLine(line)
            fields[key] = value
        }

        let state: PlayerState?
        if let stateValue = fields["state"] {
            switch stateValue {
            case "play": state = .play
            case "pause": state = .pause
            case "stop": state = .stop
            default:
                throw ConnectionManagerError.malformedResponse(
                    "Invalid player state: \(stateValue)",
                )
            }
        } else {
            state = nil
        }

        let isConsume = fields["consume"].map { $0 == "1" }
        let isRandom = fields["random"].map { $0 == "1" }
        let isRepeat = fields["repeat"].map { $0 == "1" }
        let repeatMode = RepeatMode(repeating: isRepeat == true,
                                    single: fields["single"] == "1" || fields["single"] == "oneshot")
        let elapsed = fields["elapsed"].flatMap(Double.init)
        let volume = fields["volume"].flatMap(Int.init)
        let bitrate = fields["bitrate"].flatMap(Int.init)
        let audioFormat = fields["audio"].flatMap(AudioFormat.init)

        let song: Song? = if fields["file"] != nil {
            try Song.parse(fields: fields, index: nil)
        } else {
            nil
        }

        return (state, isConsume, isRandom, isRepeat, repeatMode, elapsed, song, volume,
                bitrate, audioFormat, QueueRevision(fields: fields))
    }

    /// Retrieves statistics from the MPD server.
    ///
    /// This method fetches database and playback statistics from the MPD server,
    /// including counts of artists, albums, and songs, as well as uptime and
    /// playtime information.
    ///
    /// - Returns: A tuple containing:
    ///   - `artists`: The number of artists in the database.
    ///   - `albums`: The number of albums in the database.
    ///   - `songs`: The number of songs in the database.
    ///   - `uptime`: The daemon uptime in seconds.
    ///   - `playtime`: The sum of all song times in the database in seconds.
    ///   - `update`: The last database update in UNIX time.
    /// - Throws: An error if the response is malformed or if the underlying
    ///           command execution fails.
    func getStatsData() async throws -> (artists: Int?, albums: Int?,
                                         songs: Int?, uptime: Int?,
                                         playtime: Int?, update: Int?)
    {
        let lines = try await run(["stats"])

        var fields: [String: String] = [:]
        for line in lines where line != "OK" {
            let (key, value) = try parseLine(line)
            fields[key] = value
        }

        let artists = fields["artists"].flatMap(Int.init)
        let albums = fields["albums"].flatMap(Int.init)
        let songs = fields["songs"].flatMap(Int.init)
        let uptime = fields["uptime"].flatMap(Int.init)
        let playtime = fields["db_playtime"].flatMap(Int.init)
        let update = fields["db_update"].flatMap(Int.init)

        return (artists, albums, songs, uptime, playtime, update)
    }

    /// Retrieves all unique albums from the database, sorted as specified.
    ///
    /// This method fetches a list of songs (specifically, the first track of
    /// each album) and then extracts the unique albums from that list.
    ///
    /// - Note: We currently use the `find` command to retrieve albums. I'd
    ///         rather use `list`, but that has no sort option.
    ///
    /// - Parameter sort: The sorting descriptor containing the option and
    ///                   direction for sorting albums.
    /// - Returns: An array of unique `Album` objects.
    /// - Throws: An error if the command fails or the response is malformed.
    func getAlbums(sort: SortDescriptor = SortDescriptor.default) async throws
        -> [Album]
    {
        let albums = try await query(
            "find \(filter(key: "track", value: "1"))\(sortSuffix(sort))",
            as: Album.self,
        )

        return Array(OrderedSet(albums))
    }

    /// Retrieves the first track of every album, one per album.
    ///
    /// Unlike `getAlbums(sort:)`, the result keeps song-level tags such as
    /// genre, which describe the album as a whole when read from its first
    /// track.
    ///
    /// - Returns: The first track of each album, in database order.
    /// - Throws: An error if the command fails or the response is malformed.
    func getAlbumLeadTracks() async throws -> [Song] {
        let songs = try await query(
            "find \(filter(key: "track", value: "1"))",
            as: Song.self,
        )

        return Array(OrderedDictionary(
            songs.map { ($0.album.id, $0) },
            uniquingKeysWith: { first, _ in first },
        ).values)
    }

    /// Retrieves all albums by a specific artist from the given source.
    ///
    /// Database results are sorted by release date. Queue results are sorted
    /// by release date on servers that support it (`playlistfind` only
    /// supports `sort` since MPD 0.24) and keep their queue order otherwise.
    ///
    /// - Parameters:
    ///   - artist: The `Artist` to find albums for.
    ///   - source: The source to search within (either `.database` or
    ///             `.queue`).
    /// - Returns: An array of `Album` objects by the specified artist.
    /// - Throws: `ConnectionManagerError.unsupportedOperation` if the source is
    ///           not the database or queue.
    func getAlbums(by artist: Artist, from source: Source) async throws ->
        [Album]
    {
        let command: String

        switch source {
        case .database:
            command = "find \(filter(key: "albumartist", value: artist.name)) sort date"
        case .queue:
            let sort = isVersionAtLeast("0.24") ? " sort date" : ""
            command = "playlistfind \(filter(key: "albumartist", value: artist.name))\(sort)"
        default:
            throw ConnectionManagerError.unsupportedOperation(
                "Only database and queue sources are supported for retrieving albums by artist",
            )
        }

        let albums = try await query(command, as: Album.self)

        return Array(OrderedSet(albums))
    }

    /// Retrieves all unique artists from the database.
    ///
    /// This method first retrieves all unique albums and then extracts the
    /// unique artists from that list.
    ///
    /// - Parameter sort: The sorting descriptor used to retrieve albums, which
    ///                   indirectly affects the artist order.
    /// - Returns: An array of unique `Artist` objects.
    /// - Throws: An error if the underlying album lookup fails.
    func getArtists(sort: SortDescriptor = SortDescriptor.default) async throws
        -> [Artist]
    {
        try await getArtistsWithAlbumCounts(sort: sort).artists
    }

    /// Retrieves all unique artists from the database along with how many
    /// albums each of them has.
    ///
    /// The counts are derived from the same album listing the artists
    /// themselves come from, so they cost no additional round trip. They
    /// therefore describe the albums the app can show for an artist, which
    /// is what `getAlbums(sort:)` finds.
    ///
    /// - Parameter sort: The sorting descriptor used to retrieve albums, which
    ///                   indirectly affects the artist order.
    /// - Returns: The unique artists, and their album counts keyed by artist
    ///            identifier.
    /// - Throws: An error if the underlying album lookup fails.
    func getArtistsWithAlbumCounts(sort: SortDescriptor = SortDescriptor
        .default) async throws
        -> (artists: [Artist], albumCounts: [String: Int])
    {
        let albums = try await getAlbums(sort: sort)

        var albumCounts: [String: Int] = [:]
        for album in albums {
            albumCounts[album.artist.id, default: 0] += 1
        }

        return (Array(OrderedSet(albums.map(\.artist))), albumCounts)
    }

    /// Retrieves all songs from a specified source.
    ///
    /// - Parameters:
    ///   - source: The source (`.database`, `.queue`, or a specific
    ///             `.playlist`) from which to retrieve the songs.
    ///   - sort: The sorting descriptor for database queries. Ignored for queue
    ///           and playlist sources.
    /// - Returns: An array of `Song` objects from the specified source.
    /// - Throws: An error if the command execution fails or if the response is
    ///           malformed.
    func getSongs(from source: Source, sort: SortDescriptor = SortDescriptor
        .default) async throws -> [Song]
    {
        let command: String
        switch source {
        case .database:
            command = "find \"(title != '')\"\(sortSuffix(sort))"
        case .queue:
            command = "playlistinfo"
        case .playlist, .favorites:
            guard let playlist = source.playlist else {
                throw ConnectionManagerError.unsupportedOperation(
                    "Playlist source has no associated playlist",
                )
            }

            command = "listplaylistinfo \(escape(playlist.name))"
        }

        return try await query(command, as: Song.self, indexed: true)
    }

    /// Retrieves songs from the database or queue that match a specific album.
    ///
    /// Database results are sorted by disc and then track number; MPD's `sort`
    /// only supports a single tag, so this ordering is applied client-side.
    /// Queue results keep their queue order.
    ///
    /// - Parameters:
    ///   - album: The `Album` object for which the songs should be retrieved.
    ///   - source: The source from which to retrieve the songs.
    /// - Returns: An array of `Song` objects corresponding to the specified
    ///            album.
    /// - Throws: An error if the command execution fails or if the response is
    ///           malformed.
    func getSongs(in album: Album, from source: Source) async throws -> [Song] {
        let filters = "\"(\(filter(key: "album", value: album.title, quote: false)) AND \(filter(key: "albumartist", value: album.artist.name, quote: false)))\""

        switch source {
        case .database:
            return try await query("find \(filters)", as: Song.self)
                .sorted { ($0.disc, $0.track) < ($1.disc, $1.track) }
        case .queue:
            return try await query("playlistfind \(filters)", as: Song.self)
        default:
            throw ConnectionManagerError.unsupportedOperation(
                "Only database and queue sources are supported for retrieving songs in an album",
            )
        }
    }

    /// Retrieves songs from the database that are performed by a specific
    /// artist.
    ///
    /// Songs are returned album by album in release-date order (matching
    /// `getAlbums(by:from:)`), with each album's songs sorted by disc and
    /// then track number. MPD's `sort` only supports a single tag, so the
    /// disc/track ordering is applied client-side.
    ///
    /// - Parameter artist: The `Artist` object for which the songs should be
    ///                     retrieved.
    /// - Returns: An array of `Song` objects performed by the specified
    ///            artist.
    /// - Throws: An error if the command execution fails or if the response is
    ///           malformed.
    func getSongs(by artist: Artist) async throws -> [Song] {
        let songs = try await query(
            "find \(filter(key: "artist", value: artist.name)) sort date",
            as: Song.self,
        )

        return OrderedDictionary(grouping: songs, by: \.album.id)
            .values
            .flatMap { albumSongs in
                albumSongs.sorted { ($0.disc, $0.track) < ($1.disc, $1.track) }
            }
    }

    /// Resolves a media item to the songs it contains, in playback order.
    ///
    /// - Parameter media: The `Song`, `Album`, or `Artist` to resolve.
    /// - Returns: The song itself, the songs of the album, or all songs by
    ///            the artist.
    /// - Throws: `ConnectionManagerError.unsupportedOperation` for other media
    ///           types, or an error if the command execution fails.
    func getSongs(for media: any Mediable) async throws -> [Song] {
        switch media {
        case let album as Album:
            try await getSongs(in: album, from: .database)
        case let artist as Artist:
            try await getSongs(by: artist)
        case let song as Song:
            [song]
        default:
            throw ConnectionManagerError.unsupportedOperation(
                "Only Album, Artist, and Song types are supported",
            )
        }
    }

    /// Retrieves all playlists.
    ///
    /// - Returns: An array of `Playlist` objects representing the available
    ///            playlists.
    /// - Throws: An error if the command execution fails or if the response is
    ///           malformed.
    func getPlaylists() async throws -> [Playlist] {
        let lines = try await run(["listplaylists"])
        var playlists = [Playlist]()

        for line in lines {
            guard line != "OK" else {
                break
            }

            let (key, value) = try parseLine(line)

            if key == "playlist" {
                playlists.append(Playlist(name: value))
            }
        }

        return playlists
    }

    /// Gets the list of available audio outputs.
    ///
    /// An output can carry any number of `attribute: NAME=VALUE` lines, which
    /// are collected apart from the rest so that more than one of them
    /// survives.
    ///
    /// - Returns: An array of `Output` objects representing available outputs.
    /// - Throws: An error if the underlying command execution fails.
    func getOutputs() async throws -> [Output] {
        let lines = try await run(["outputs"])
        let chunks = chunkLines(lines, startingWith: "outputid")

        return try chunks.compactMap { chunk in
            var fields: [String: String] = [:]
            var attributes: [String: String] = [:]

            for line in chunk where line != "OK" {
                let (key, value) = try parseLine(line)

                guard key == "attribute" else {
                    fields[key] = value

                    continue
                }

                guard let separator = value.firstIndex(of: "=") else {
                    continue
                }

                attributes[String(value[..<separator])] =
                    String(value[value.index(after: separator)...])
            }

            return Output(fields, attributes: attributes)
        }
    }
}
