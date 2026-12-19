//
//  PlayerState.swift
//  MPDKit
//
//  Created by Camille Scholtz on 20/06/2025.
//

/// Represents the current playback state of the MPD player.
public enum PlayerState: Sendable {
    /// The player is currently playing music.
    case play
    /// The player is paused.
    case pause
    /// The player is stopped.
    case stop
}

/// MPD combines two independent options to determine what happens at track end.
public enum RepeatMode: CaseIterable, Sendable {
    case off, queue, song, stopAfterSong

    init(repeating: Bool, single: Bool) {
        self = single ? (repeating ? .song : .stopAfterSong) : (repeating ? .queue : .off)
    }

    public var isRepeating: Bool { self == .queue || self == .song }
    var isSingle: Bool { self == .song || self == .stopAfterSong }
}
