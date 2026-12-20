//
//  ErrorView.swift
//  swmpc
//
//  Created by Camille Scholtz on 27/03/2025.
//

import SFSafeSymbols
import SwiftUI

struct ErrorView: View {
    @Environment(MPD.self) private var mpd
    @Environment(ServerManager.self) private var serverManager
    #if os(iOS)
        @Environment(NavigationManager.self) private var navigator
    #elseif os(macOS)
        @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: Layout.Spacing.large) {
                Image(systemSymbol: .waveform)
                    .symbolVariant(.slash)
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                VStack(spacing: Layout.Spacing.small) {
                    if let server = serverManager.selectedServer {
                        Text("Can’t connect to MPD")
                            .font(.title2.bold())
                            .fontDesign(.rounded)

                        Text(verbatim: "\(server.host):\(server.port)")
                            .font(.headline)

                        Text("Check that MPD is running and the server address is correct.")
                            .foregroundStyle(.secondary)

                        if let description = mpd.state.failureDescription {
                            Text(verbatim: description)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    } else {
                        Text("Add a server in Settings to get started.")
                            .font(.headline)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Layout.Spacing.medium) { actions }
                    VStack(spacing: Layout.Spacing.medium) { actions }
                }
                .controlSize(.large)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 360)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private var actions: some View {
        if serverManager.selectedServer != nil {
            Button("Try Again") {
                mpd.reinitialize()
            }
            .buttonStyle(.borderedProminent)
        }

        Button("Settings") {
            #if os(iOS)
                navigator.showSettingsSheet = true
            #elseif os(macOS)
                openSettings()
            #endif
        }
        .buttonStyle(.bordered)
    }
}

struct ConnectingLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Label {
            Text("Connecting to MPD…")
        } icon: {
            Image(systemSymbol: .waveform)
                .foregroundStyle(.tint)
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
        }
        .foregroundStyle(.secondary)
    }
}
