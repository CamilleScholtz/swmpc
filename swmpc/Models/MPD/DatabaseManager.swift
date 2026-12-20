//
//  DatabaseManager.swift
//  swmpc
//
//  Created by Camille Scholtz on 08/11/2024.
//

import Dispatch
import MPDKit
import Observation

/// The result of a library-wide search, grouped per media type.
struct SearchResults: Sendable {
    /// The artists matching the query.
    let artists: [Artist]

    /// The albums matching the query.
    let albums: [Album]

    /// The songs matching the query.
    let songs: [Song]

    /// How many albums each matching artist has, keyed by artist identifier.
    let artistAlbumCounts: [String: Int]

    /// An empty result, used before a query has been run.
    static let empty = SearchResults(artists: [], albums: [], songs: [],
                                     artistAlbumCounts: [:])

    /// Indicates whether nothing in the library matched.
    var isEmpty: Bool {
        artists.isEmpty && albums.isEmpty && songs.isEmpty
    }
}

/// Manages the MPD database, handling artists, albums, and song queries.
@Observable final class DatabaseManager {
    /// Drops the lists that are cheapest to fetch again when memory runs low.
    @ObservationIgnored private let memoryPressure = DispatchSource.makeMemoryPressureSource(
        eventMask: [.warning, .critical], queue: .main,
    )

    /// Creates a new database manager.
    init() {
        memoryPressure.setEventHandler { [weak self] in
            self?.evictSongs()
        }
        memoryPressure.activate()
    }

    deinit {
        memoryPressure.cancel()
    }

    private struct Selection: Equatable {
        let type: MediaType
        let sort: MPDKit.SortDescriptor
    }

    private struct Category {
        let media: MediaCollection
        let sort: MPDKit.SortDescriptor
        let artistAlbumCounts: [String: Int]
    }

    // Keep only the most recent ordering of each category. The visible list
    // stays mounted while a different category or sort is being fetched.
    @ObservationIgnored private var cached: [MediaType: Category] = [:]
    private var current: Category?

    /// What the user is looking at, which may still be loading. Refreshes
    /// reload this rather than whatever `current` happens to hold, and
    /// nothing is reloaded while it is `nil`.
    @ObservationIgnored private var selection: Selection?

    /// The selection a `select` call is fetching, so the initial database
    /// refresh doesn't fetch the same list a second time.
    @ObservationIgnored private var pending: Selection?

    /// Whether the next refresh is the one every new connection starts with.
    @ObservationIgnored private var awaitingInitialRefresh = true

    var media: MediaCollection? { current?.media }
    var artistAlbumCounts: [String: Int] { current?.artistAlbumCounts ?? [:] }
    /// `nil` until a list is loaded, so nothing matches a selection by default.
    var type: MediaType? { media?.type }
    var sort: MPDKit.SortDescriptor? { current?.sort }

    /// Check the cache before opening a command connection, not after its handshake.
    func select(type: MediaType, sort: MPDKit.SortDescriptor) async throws {
        try Task.checkCancellation()
        let requested = Selection(type: type, sort: sort)
        selection = requested

        if self.type == type, self.sort == sort {
            return
        }
        if let category = cached[type], category.sort == sort {
            current = category
            return
        }

        pending = requested
        defer {
            if pending == requested { pending = nil }
        }

        try await ConnectionManager.command { connection in
            try await self.load(on: connection, requested)
        }
    }

    /// Search and playlists have their own lists. Don't pin the previous
    /// category through `current` when only the cache should own it.
    func deselect() {
        selection = nil
        current = nil
    }

    func invalidate() {
        deselect()
        clearCache()
        awaitingInitialRefresh = true
    }

    /// Search can retain the same song array. Leave `current` alone so an
    /// open Songs list stays usable until the user switches categories.
    private func evictSongs() {
        cached[.song] = nil
        clearSearchCache()
    }

    private func clearCache() {
        cached.removeAll()
        clearSearchCache()
    }

    private func clearSearchCache() {
        library = nil
        preparation?.cancel()
        preparation = nil
    }

    /// A database event invalidates every ordering, but only the selected one
    /// needs refetching now. Keep it on screen until its replacement arrives.
    func refresh(on connection: ConnectionManager<some ConnectionMode>) async throws {
        clearCache()
        let initial = awaitingInitialRefresh
        awaitingInitialRefresh = false
        guard let selection else { return }
        // On connect, a list the view already requested is fetched over a
        // connection opened after the cache was invalidated.
        guard !initial || pending != selection else { return }
        try await load(on: connection, selection)
    }

    private func load(on connection: ConnectionManager<some ConnectionMode>,
                      _ requested: Selection) async throws
    {
        let media: MediaCollection
        var counts: [String: Int] = [:]
        switch requested.type {
        case .album:
            media = try await .albums(connection.getAlbums(sort: requested.sort))
        case .artist:
            let result = try await connection.getArtistsWithAlbumCounts(sort: requested.sort)
            media = .artists(result.artists)
            counts = result.albumCounts
        case .song:
            media = try await .songs(connection.getSongs(from: Source.database, sort: requested.sort))
        case .playlist:
            return
        }

        try Task.checkCancellation()
        let category = Category(media: media, sort: requested.sort, artistAlbumCounts: counts)
        cached[requested.type] = category
        // A load that finishes late must not undo a selection made while it ran.
        guard selection == requested else { return }
        current = category
    }

    /// Checks if a song matches the search query against specified fields.
    ///
    /// - Parameters:
    ///   - song: The song to check.
    ///   - query: The folded search query string.
    ///   - fields: Set of field names to search ("title", "artist", "album").
    /// - Returns: `true` if the song matches the query in any of the specified
    ///            fields.
    private nonisolated func matches(_ song: Song, query: String,
                                     fields: Set<String>) -> Bool
    {
        (fields.contains("title") && (contains(song.title, query) || contains(song.titleSort, query))) ||
            (fields.contains("artist") && (contains(song.artist, query) || contains(song.artistSort, query))) ||
            (fields.contains("album") && (contains(song.album.title, query) || contains(song.album.titleSort, query))) ||
            (fields.contains("genre") && contains(song.genre, query)) ||
            (fields.contains("composer") && contains(song.composer, query)) ||
            (fields.contains("performer") && contains(song.performer, query)) ||
            (fields.contains("conductor") && contains(song.conductor, query)) ||
            (fields.contains("ensemble") && contains(song.ensemble, query)) ||
            (fields.contains("mood") && contains(song.mood, query)) ||
            (fields.contains("comment") && contains(song.comment, query))
    }

    /// Checks if an album matches the search query against specified fields.
    ///
    /// - Parameters:
    ///   - album: The album to check.
    ///   - query: The folded search query string.
    ///   - fields: Set of field names to search ("title", "artist").
    /// - Returns: `true` if the album matches the query in any of the
    ///            specified fields.
    private nonisolated func matches(_ album: Album, query: String,
                                     fields: Set<String>) -> Bool
    {
        (fields.contains("title") && (contains(album.title, query) || contains(album.titleSort, query))) ||
            (fields.contains("artist") && (contains(album.artist.name, query) || contains(album.artist.nameSort, query)))
    }

    /// Checks if an artist matches the search query against specified fields.
    ///
    /// - Parameters:
    ///   - artist: The artist to check.
    ///   - query: The folded search query string.
    ///   - fields: Set of field names to search ("artist").
    /// - Returns: `true` if the artist matches the query.
    private nonisolated func matches(_ artist: Artist, query: String,
                                     fields: Set<String>) -> Bool
    {
        fields.contains("artist") && (contains(artist.name, query) || contains(artist.nameSort, query))
    }

    /// Performs a localized case-insensitive comparison to check if text
    /// contains query.
    ///
    /// - Parameters:
    ///   - text: The optional text to search within.
    ///   - query: The folded query string.
    /// - Returns: `true` if the text contains the query (diacritic and case-insensitive).
    private nonisolated func contains(_ text: String?, _ query: String) -> Bool {
        guard let text else {
            return false
        }

        return text.folded.contains(query)
    }

    /// The library collections a search matches against.
    private struct Library: Sendable {
        let artists: [Artist]
        let albums: [Album]
        let songs: [Song]
        let artistAlbumCounts: [String: Int]
    }

    /// The collections backing library-wide search, cached until the database
    /// changes since every keystroke matches against all of them.
    @ObservationIgnored private var library: Library?

    /// The preparation currently in flight, so that a caller overlapping
    /// with it awaits the same fetch instead of starting a second one.
    @ObservationIgnored private var preparation: Task<Void, any Error>?

    /// Loads the collections that `searchLibrary(_:artistFields:albumFields:songFields:)`
    /// matches against, unless they are already cached.
    ///
    /// The albums and songs are fetched over a single command connection,
    /// reusing any collections already loaded while browsing.
    /// Artists and their album counts are derived from the albums, the same
    /// way the artist list itself is, so they cost no further round trip.
    ///
    /// - Throws: An error if the MPD connection fails or the fetch is
    ///           cancelled.
    func prepareSearch() async throws {
        guard library == nil else {
            return
        }

        if let preparation {
            return try await preparation.value
        }

        let loadedAlbums: [Album]?
        let loadedSongs: [Song]?

        if case let .albums(albums) = cached[.album]?.media {
            loadedAlbums = albums
        } else {
            loadedAlbums = nil
        }
        if case let .songs(songs) = cached[.song]?.media {
            loadedSongs = songs
        } else {
            loadedSongs = nil
        }

        let preparation = Task<Void, any Error> {
            let loaded = try await ConnectionManager.command { connection in
                let albums = try await DatabaseManager.reuse(loadedAlbums) {
                    try await connection.getAlbums()
                }
                let songs = try await DatabaseManager.reuse(loadedSongs) {
                    try await connection.getSongs(from: Source.database)
                }

                var artistAlbumCounts: [String: Int] = [:]
                var seen: Set<String> = []
                var artists: [Artist] = []

                for album in albums {
                    artistAlbumCounts[album.artist.id, default: 0] += 1

                    if seen.insert(album.artist.id).inserted {
                        artists.append(album.artist)
                    }
                }

                return Library(artists: artists, albums: albums, songs: songs,
                               artistAlbumCounts: artistAlbumCounts)
            }

            try Task.checkCancellation()
            library = loaded
        }

        self.preparation = preparation

        defer {
            if self.preparation == preparation { self.preparation = nil }
        }

        try await preparation.value
    }

    /// Searches the entire library on a background thread, matching artists,
    /// albums, and songs in one pass.
    ///
    /// Each media type is matched against its own search fields, so the song
    /// specific fields (genre, composer, and so on) don't affect albums or
    /// artists. Call `prepareSearch()` first; until it completes the results
    /// are empty.
    ///
    /// - Parameters:
    ///   - query: The search query string.
    ///   - artistFields: The fields to match artists against.
    ///   - albumFields: The fields to match albums against.
    ///   - songFields: The fields to match songs against.
    /// - Returns: The matching media, closest matches first within each type.
    func searchLibrary(_ query: String, artistFields: SearchFields,
                       albumFields: SearchFields, songFields: SearchFields)
        async -> SearchResults
    {
        guard !query.isEmpty, let library else {
            return .empty
        }

        let artistFields = artistFields.fields
        let albumFields = albumFields.fields
        let songFields = songFields.fields
        let folded = query.folded

        return await Task { @concurrent in
            SearchResults(
                artists: rank(library.artists.filter {
                    matches($0, query: folded, fields: artistFields)
                }, for: folded),
                albums: rank(library.albums.filter {
                    matches($0, query: folded, fields: albumFields)
                }, for: folded),
                songs: rank(library.songs.filter {
                    matches($0, query: folded, fields: songFields)
                }, for: folded),
                artistAlbumCounts: library.artistAlbumCounts,
            )
        }.value
    }

    /// Returns the already-loaded collection when it is the one wanted, and
    /// fetches it from the server otherwise.
    ///
    /// - Parameters:
    ///   - loaded: The collection already in memory, if it is of the wanted
    ///             type.
    ///   - fetch: Fetches the collection from the server.
    /// - Returns: The collection to search through.
    private nonisolated static func reuse<T>(_ loaded: [T]?,
                                             _ fetch: () async throws -> [T])
        async rethrows -> [T]
    {
        guard let loaded else {
            return try await fetch()
        }

        return loaded
    }

    /// Orders matches by how closely they match the query: an exact name
    /// first, then names starting with the query, then the rest, with each
    /// group keeping the library's own order.
    ///
    /// - Parameters:
    ///   - items: The media items that matched the query.
    ///   - query: The folded search query string.
    /// - Returns: The items ordered by how closely they match.
    private nonisolated func rank<T: Nameable>(_ items: [T], for query: String)
        -> [T]
    {
        let scored: [(offset: Int, item: T, score: Int)] = items.enumerated()
            .map { (offset: $0.offset, item: $0.element, score: score($0.element, for: query)) }

        return scored
            .sorted { $0.score == $1.score ? $0.offset < $1.offset : $0.score < $1.score }
            .map(\.item)
    }

    /// Scores how closely a media item's name matches a folded query, lower
    /// being closer.
    ///
    /// - Parameters:
    ///   - item: The media item to score.
    ///   - query: The folded search query string.
    /// - Returns: `0` for an exact name, `1` for a name starting with the
    ///            query, `2` otherwise.
    private nonisolated func score(_ item: some Nameable, for query: String)
        -> Int
    {
        let name = item.displayName.folded

        if name == query {
            return 0
        }

        return name.hasPrefix(query) ? 1 : 2
    }
}
