//
//  PlaylistEntity.swift
//  swmpc
//
//  Created by Camille Scholtz on 02/08/2026.
//

import AppIntents
import CoreSpotlight
import MPDKit

/// The owner of a playlist, as required by the `.audio.playlist` schema.
@UnionValue
enum PlaylistOwner {
    case person(IntentPerson)
    case string(String)
}

nonisolated extension PlaylistOwner {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Playlist Owner"
    }

    static let caseDisplayRepresentations: [Cases: DisplayRepresentation] = [
        .person: "Person",
        .string: "Name",
    ]
}

/// An App Intents entity representing an MPD playlist.
///
/// MPD identifies playlists by name, so the name doubles as the entity
/// identifier. The `Favorites` playlist is included, unlike in the sidebar.
@AppEntity(schema: .audio.playlist)
struct PlaylistEntity {
    static let defaultQuery = PlaylistEntityQuery()

    let id: String

    @Property(title: "Title", description: "The playlist's name on the MPD server, such as Road Trip")
    var title: String

    @Property(title: "Owner", description: "Who owns the playlist. Always empty, because MPD doesn't record playlist owners")
    var owner: PlaylistOwner?

    @Property(title: "Curated for Me", description: "Whether a service generated the playlist for the person. Always false, because MPD playlists are made by people")
    var curatedForMe: Bool?

    @Property(title: "Created by Me", description: "Whether the person made the playlist. Always true, because MPD playlists belong to whoever uses the server")
    var createdByMe: Bool?

    init(id: String) {
        self.id = id
        title = id
        curatedForMe = false
        createdByMe = true
    }

    var playlist: Playlist {
        Playlist(name: id)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(id)",
            image: .init(systemName: playlist.symbol.rawValue),
        )
    }
}

extension PlaylistEntity: IndexedEntity {}

struct PlaylistEntityQuery: IndexedEntityQuery {
    /// Replaces every indexed playlist with the given ones, so playlists
    /// deleted on the server stop showing up in Spotlight and Siri.
    ///
    /// - Parameter playlists: All playlists currently on the server.
    static func reindex(_ playlists: [Playlist]) async throws {
        let index = CSSearchableIndex.default()

        try await index.deleteAppEntities(ofType: PlaylistEntity.self)
        try await index.indexAppEntities(playlists.map { PlaylistEntity(id: $0.name) })
    }

    func reindexEntities(for identifiers: [String],
                         indexDescription _: CSSearchableIndexDescription) async throws
    {
        try await CSSearchableIndex.default().indexAppEntities(entities(for: identifiers))
    }

    func reindexAllEntities(indexDescription _: CSSearchableIndexDescription) async throws {
        try await Self.reindex(ConnectionManager.command {
            try await $0.getPlaylists()
        })
    }

    private func allEntities() async throws -> [PlaylistEntity] {
        try await ConnectionManager.command {
            try await $0.getPlaylists()
        }.map { PlaylistEntity(id: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [PlaylistEntity] {
        let existing = try await Set(allEntities().map(\.id))

        return identifiers.filter { existing.contains($0) }.map {
            PlaylistEntity(id: $0)
        }
    }

    func suggestedEntities() async throws -> [PlaylistEntity] {
        try await allEntities()
    }
}

extension PlaylistEntityQuery: EntityStringQuery {
    func entities(matching string: String) async throws -> [PlaylistEntity] {
        try await allEntities().filter {
            $0.id.localizedCaseInsensitiveContains(string)
        }
    }
}
