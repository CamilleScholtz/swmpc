//
//  DetailArtworkView.swift
//  swmpc
//
//  Created by Camille Scholtz on 22/09/2025.
//

import MPDKit
import SwiftUI

struct DetailArtworkView: View, Equatable {
    @Environment(MPD.self) private var mpd
    @Environment(NavigationManager.self) private var navigator
    @Environment(\.colorScheme) private var colorScheme

    let artwork: Artwork?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.artwork == rhs.artwork
    }

    #if os(macOS)
        @State private var isHovering = false
    #endif

    var body: some View {
        ZStack {
            ShadowGradientView(artwork: artwork)
                .opacity(colorScheme == .dark ? 0.4 : 0.8)
                .accessibilityHidden(true)

            Button {
                guard let song = mpd.status.song else {
                    return
                }

                #if os(iOS)
                    if navigator.category != .albums {
                        navigator.category = .albums
                    }
                #endif

                navigator.navigate(to: ContentDestination.album(song.album))
            } label: {
                ArtworkView(image: artwork?.image)
                    .animation(.easeInOut(duration: 0.3), value: artwork)
                    .frame(width: Layout.Size.artworkWidth)
                    .clipShape(RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous))
                    .overlay {
                        Color.clear
                            .glassEffect(.clear, in: .rect(cornerRadius: Layout.CornerRadius.large))
                            .mask {
                                ZStack {
                                    RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous)

                                    RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous)
                                        .scale(0.9)
                                        .blur(radius: 8)
                                        .blendMode(.destinationOut)
                                }
                            }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Album Artwork"))
            .accessibilityHint(Text("Opens the album"))
            #if os(macOS)
                .scaleEffect(isHovering ? 1.02 : 1)
                .animation(.spring, value: isHovering)
                .onHover { value in
                    isHovering = value
                }
            #endif
                .swipeActions(
                    leftLabel: "Next Song",
                    rightLabel: "Previous Song",
                    onSwipeLeft: {
                        guard mpd.status.song != nil else {
                            return
                        }

                        Task(priority: .userInitiated) {
                            try? await ConnectionManager.command {
                                try await $0.next()
                            }
                        }
                    },
                    onSwipeRight: {
                        guard mpd.status.song != nil else {
                            return
                        }

                        Task(priority: .userInitiated) {
                            try? await ConnectionManager.command {
                                try await $0.previous()
                            }
                        }
                    },
                )
        }
    }
}

extension NamedCoordinateSpace {
    /// The area the artwork glow fades out within.
    static let artworkGlowBounds = NamedCoordinateSpace.named("artworkGlowBounds")
}

extension View {
    /// Fades the artwork glow out toward this view's edges.
    ///
    /// Use this on a container whose edges sit inside the display, such as a
    /// pane beside other content, so the glow fades softly instead of being
    /// cut off. Without it, the glow runs to the edges of the display.
    ///
    /// - Returns: A view that bounds the artwork glow of its descendants.
    func artworkGlowBounds() -> some View {
        coordinateSpace(.artworkGlowBounds)
            .environment(\.boundsArtworkGlow, true)
    }
}

private extension EnvironmentValues {
    @Entry var boundsArtworkGlow = false
}

/// Fades the glow out toward the edges of the `artworkGlowBounds` coordinate
/// space, when an ancestor sets one with `artworkGlowBounds()`.
private struct GlowBoundsFadeModifier: ViewModifier {
    @Environment(\.boundsArtworkGlow) private var boundsArtworkGlow

    private static let feather: CGFloat = 48

    func body(content: Content) -> some View {
        if boundsArtworkGlow {
            content.mask {
                GeometryReader { proxy in
                    if let bounds = proxy.bounds(of: .artworkGlowBounds) {
                        Rectangle()
                            .frame(width: max(bounds.width - Self.feather * 2, 0),
                                   height: max(bounds.height - Self.feather * 2, 0))
                            .position(x: bounds.midX, y: bounds.midY)
                            .blur(radius: Self.feather)
                    }
                }
            }
        } else {
            content
        }
    }
}

private struct ShadowGradientView: View {
    let artwork: Artwork?

    @State private var colors: [Color]?

    private static let cornerOffset = Layout.Size.artworkWidth / 4
    private static let cornerOffsets: [(x: CGFloat, y: CGFloat)] = [
        (-cornerOffset, -cornerOffset),
        (cornerOffset, -cornerOffset),
        (-cornerOffset, cornerOffset),
        (cornerOffset, cornerOffset),
    ]

    private var artworkHeight: CGFloat {
        artwork?.image.map {
            Double($0.size.height) / Double($0.size.width) * Layout.Size.artworkWidth
        } ?? Layout.Size.artworkWidth
    }

    var body: some View {
        ZStack {
            if let colors {
                gradientLayer(colors: colors)
                    .mask {
                        RoundedRectangle(cornerRadius: Layout.CornerRadius.large, style: .continuous)
                        #if os(iOS)
                            .frame(width: Layout.Size.artworkWidth * 2, height: artworkHeight * 2)
                        #elseif os(macOS)
                            .frame(width: Layout.Size.artworkWidth + Layout.Padding.large, height: artworkHeight + Layout.Padding.large)
                        #endif
                            .blur(radius: 40)
                    }
                #if os(iOS)
                    .blur(radius: 10)
                #endif
                    .opacity(0.6)

                gradientLayer(colors: colors)
                    .mask {
                        RadialGradient(
                            colors: [.black, .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: Layout.Size.artworkWidth * 1.4,
                        )
                        .frame(width: Layout.Size.artworkWidth * 2, height: Layout.Size.artworkWidth * 2)
                    }
                    .rotation3DEffect(.degrees(75), axis: (x: 1, y: 0, z: 0))
                    .opacity(0.5)
                    .offset(y: artworkHeight / 2)
            }
        }
        #if os(iOS)
        .offset(y: -Layout.Padding.large)
        #endif
        .modifier(GlowBoundsFadeModifier())
        .animation(.easeInOut(duration: 0.6), value: colors)
        .task(id: artwork) {
            guard let image = artwork?.image else {
                colors = Array(repeating: .gray, count: 4)
                return
            }

            colors = await Color.extractDominantColors(from: image, count: 4)
        }
    }

    private func gradientLayer(colors: [Color]) -> some View {
        ZStack {
            ForEach(colors.indices, id: \.self) { index in
                let offset = Self.cornerOffsets[index % 4]

                RadialGradient(
                    colors: [colors[index], .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 200,
                )
                .offset(x: offset.x, y: offset.y)
            }
        }
    }
}
