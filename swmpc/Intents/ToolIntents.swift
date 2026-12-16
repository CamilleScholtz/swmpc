//
//  ToolIntents.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/12/2026.
//

import AppIntents

// Intents Siri's model may call as tools. They already ship on earlier
// releases, so the conformance is added in gated extensions rather than with
// `@AppIntent(.tool)`, which would hide them from Shortcuts before 27.3.
//
// Schema intents (`PlayAudioIntent`, `UpdateAudioAffinityIntent`) are
// already available to Siri and must not be tools. Searching, plain
// transport controls, and favoriting are left out because Siri finds
// entities itself and the system media controls cover the rest.

@available(iOS 27.3, macOS 27.3, *)
extension GeneratePlaylistIntent: ToolIntent {}

@available(iOS 27.3, macOS 27.3, *)
extension CurrentSongIntent: ToolIntent {}

@available(iOS 27.3, macOS 27.3, *)
extension SetPlaybackModeIntent: ToolIntent {}

@available(iOS 27.3, macOS 27.3, *)
extension ClearQueueIntent: ToolIntent {}

@available(iOS 27.3, macOS 27.3, *)
extension SetVolumeIntent: ToolIntent {}

@available(iOS 27.3, macOS 27.3, *)
extension AdjustVolumeIntent: ToolIntent {}
