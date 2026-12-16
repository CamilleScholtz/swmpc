//
//  IntelligenceView.swift
//  swmpc
//
//  Created by Camille Scholtz on 16/03/2025.
//

import MPDKit
import SFSafeSymbols
import SwiftUI

private extension Layout.Size {
    static let intelligenceViewWidth: CGFloat = 350
}

struct IntelligenceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let target: IntelligenceTarget

    @State private var prompt = ""
    @State private var isLoading = false
    @State private var error: Error?

    /// The running generation, kept so Cancel can stop it.
    @State private var generation: Task<Void, Never>?
    /// The library, fetched while the user is still typing.
    @State private var library: Task<[Song], any Error>?
    /// The albums the model has chosen so far.
    @State private var chosenAlbums: [String] = []

    @State private var loadingSentence: LocalizedStringResource = "…"
    @State private var colorOffset: CGFloat = 0

    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 28
    @ScaledMetric(relativeTo: .largeTitle) private var loadingSymbolSize: CGFloat = 42

    @FocusState private var isFocused: Bool

    private let loadingSentences: [LocalizedStringResource] = [
        "Analyzing music preferences…",
        "Matching tracks to vibe…",
        "Curating playlist…",
        "Curating queue…",
        "Cross-referencing mood with melodies…",
        "Syncing sounds with taste…",
        "Selecting ideal tracks…",
        "Calculating song sequence…",
        "Mixing music…",
        "Identifying harmonious tracks…",
        "Checking for duplicates…",
        "Cloud-sourcing songs…",
        "Shuffling songs…",
        "Scanning for similar tracks…",
        "Filtering out noise…",
        "Sorting songs by genre…",
        "Recommending tracks…",
        "Analyzing beats per minute…",
        "Rating songs…",
        "Consulting /mu/…",
        "Analyzing song lyrics…",
        "Checking for explicit content…",
        "Scanning for hidden gems…",
        "Waiting for inspiration…",
        "Calculating song popularity…",
        "Analyzing waveform…",
        "Tuning into your frequency…",
        "Measuring vibe consistency…",
        "Harmonizing track flow…",
        "Blending genres…",
        "Ranking tracks by mood match…",
        "Rebalancing sonic palette…",
        "Extracting emotional tone…",
        "Testing replay value…",
        "Simulating crowd reaction…",
        "Syncing tempo with heartbeat…",
        "Balancing energy curves…",
        "Measuring danceability index…",
        "Estimating sing-along potential…",
        "Locking in auditory aesthetic…",
        "Rolling dice for track order…",
        "Consulting the hipster council…",
        "Scraping forgotten MySpace pages…",
        "Peeking at DJ forums circa 2007…",
        "Training a tiny AI just for this playlist…",
        "Peeking at your guilty pleasures…",
        "Overthinking song transitions…",
        "Polling imaginary audience…",
        "Summoning obscure SoundCloud producers…",
        "Fact-checking vibes on Wikipedia…",
        "Crowdsourcing from ghosts of Limewire…",
        "Consulting your future self’s nostalgia…",
        "Googling 'songs like Despacito'…",
    ]

    private let colors: [Color] = [
        .blue, .purple, .red, .orange, .yellow, .cyan, .blue, .purple,
    ]

    private var actionButtonTitle: LocalizedStringResource {
        switch target {
        case .playlist:
            "Fill Playlist"
        case .queue:
            "Fill Queue"
        }
    }

    var body: some View {
        VStack(spacing: Layout.Spacing.large) {
            if isLoading {
                Spacer()
            }

            Image(systemSymbol: IntelligenceManager.symbol)
                .accessibilityHidden(true)
                .font(.system(size: isLoading ? loadingSymbolSize : symbolSize))
                .symbolEffect(.breathe, isActive: isLoading)
                .foregroundStyle(
                    LinearGradient(
                        colors: colors.map { $0.opacity(0.8) },
                        startPoint: UnitPoint(x: colorOffset, y: 0),
                        endPoint: UnitPoint(
                            x: CGFloat(colors.count) + colorOffset,
                            y: 0,
                        ),
                    ),
                )
                .shadow(radius: isLoading ? 9 : 8, y: 1)

            if isLoading {
                Spacer()

                Group {
                    if let album = chosenAlbums.last {
                        Text("Picked \(album)")
                            .lineLimit(2)
                            .id(chosenAlbums.count)
                            .transition(.blurReplace)
                    } else {
                        Text(loadingSentence)
                            .contentTransition(.numericText())
                            .task {
                                while !Task.isCancelled {
                                    try? await Task.sleep(for: .seconds(1.5))
                                    loadingSentence = loadingSentences.randomElement() ?? "…"
                                }
                            }
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
                .animation(.smooth, value: chosenAlbums.count)

                Spacer()

                Button("Cancel", role: .cancel) {
                    generation?.cancel()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            } else {
                VStack(spacing: Layout.Spacing.small) {
                    Text("I want to listen to…")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                }

                TextField("", text: $prompt)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .padding(12)
                    .glassEffect(.regular.interactive())
                    .multilineTextAlignment(.center)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .task {
                        isFocused = true
                    }

                HStack(spacing: Layout.Spacing.medium) {
                    Button("Cancel", role: .cancel) {
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)

                    Button(role: .confirm) {
                        generate()
                    } label: {
                        Text(actionButtonTitle)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, Layout.Padding.medium)
            }
        }
        .padding(Layout.Padding.large)
        #if os(iOS)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .presentationDetents([.height(Layout.Size.intelligenceViewWidth / 1.68)])
        #elseif os(macOS)
            .frame(width: Layout.Size.intelligenceViewWidth, height: Layout.Size.intelligenceViewWidth / 1.68)
        #endif
            .background {
                LinearGradient(
                    colors: colors.map { $0.opacity(colorScheme == .dark ? 0.6 : 0.8) },
                    startPoint: UnitPoint(x: colorOffset, y: 0),
                    endPoint: UnitPoint(
                        x: CGFloat(colors.count) + colorOffset,
                        y: 0,
                    ),
                )
                .mask {
                    RadialGradient(
                        colors: [.black, .clear],
                        center: .init(x: 0.5, y: 0.1),
                        startRadius: 0,
                        endRadius: Layout.Size.intelligenceViewWidth / 2 + 30,
                    )
                    .blur(radius: 50)
                }
                .ignoresSafeArea()
            }
            .task {
                library = Task { try await IntelligenceManager.fetchLibrary() }
                IntelligenceManager.prewarm()

                loadingSentence = loadingSentences.randomElement() ?? "…"

                try? await Task.sleep(for: .milliseconds(100))

                withAnimation(
                    .linear(duration: 15)
                        .repeatForever(autoreverses: false),
                ) {
                    colorOffset = -CGFloat(colors.count - 1)
                }
            }
            .animation(.spring, value: isLoading)
            .onDisappear {
                generation?.cancel()
            }
            .alert("Something went wrong", item: $error) { error in
                if case .quotaReached? = error as? IntelligenceManagerError,
                   PrivateCloudCompute.canSuggestLimitIncrease
                {
                    Button("Increase Limit") {
                        PrivateCloudCompute.suggestLimitIncrease()
                    }
                }

                Button("OK", role: .cancel) {}
            } message: { error in
                Text(error.localizedDescription)
            }
    }

    /// Starts generating, streaming the model's picks into the sheet.
    private func generate() {
        isLoading = true
        error = nil
        chosenAlbums = []

        generation = Task {
            do {
                let library = try? await library?.value

                try await IntelligenceManager.fill(
                    target: target, prompt: prompt, library: library,
                    onAlbums: { albums in
                        Task { @MainActor in
                            chosenAlbums = albums.map {
                                $0.components(separatedBy: " | ").first ?? $0
                            }
                        }
                    },
                )
                dismiss()
            } catch is CancellationError {
                // Cancelled by the user; return to the description.
            } catch {
                self.error = error
            }

            isLoading = false
            generation = nil
        }
    }
}
