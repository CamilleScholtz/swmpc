//
//  MediaHeaderView.swift
//  swmpc
//
//  Created by Camille Scholtz on 20/12/2026.
//

import SwiftUI

/// Sizes and styles for ``MediaHeaderView`` and its content. On iOS the
/// header is stacked and centered, so it is larger.
enum MediaHeaderMetrics {
    #if os(iOS)
        static let artworkSize: CGFloat = 180
        static let initialsFontSize: CGFloat = 80
        static let cornerRadius = Layout.CornerRadius.large
        static let shadowRadius = Layout.Padding.medium
        static let shadowOffset: CGFloat = 6
        static let badgePadding: CGFloat = 14
        static let subtitleFont: Font = .subheadline
        static let footerFont: Font = .subheadline
        static let footerLineLimit = 4
    #elseif os(macOS)
        static let artworkSize: CGFloat = 100
        static let initialsFontSize: CGFloat = 44
        static let cornerRadius = Layout.CornerRadius.medium
        static let shadowRadius = Layout.Padding.small
        static let shadowOffset: CGFloat = 4
        static let badgePadding: CGFloat = 10
        static let subtitleFont: Font = .callout
        static let footerFont: Font = .caption
        static let footerLineLimit = 3
    #endif
}

/// The header above an album's or artist's contents: artwork, then details
/// such as the title, then an optional footer.
///
/// On iOS the parts are stacked, with the artwork and details centered and the
/// footer spanning the full width. On macOS the details and footer sit in a
/// column beside the artwork.
struct MediaHeaderView<Artwork: View, Details: View, Footer: View>: View {
    @ViewBuilder let artwork: Artwork
    @ViewBuilder let details: Details
    @ViewBuilder let footer: Footer

    var body: some View {
        Group {
            #if os(iOS)
                VStack(spacing: Layout.Spacing.large) {
                    artwork

                    VStack(alignment: .center) {
                        details
                    }
                    .multilineTextAlignment(.center)

                    footer
                }
                .frame(maxWidth: .infinity)
            #elseif os(macOS)
                HStack(spacing: Layout.Spacing.large) {
                    artwork

                    VStack(alignment: .leading, spacing: 3) {
                        details

                        footer
                            .padding(.top, 3)
                    }

                    Spacer()
                }
            #endif
        }
        .padding(.bottom, Layout.Spacing.medium)
    }
}

extension MediaHeaderView where Footer == EmptyView {
    init(@ViewBuilder artwork: () -> Artwork, @ViewBuilder details: () -> Details) {
        self.init(artwork: artwork, details: details) {
            EmptyView()
        }
    }
}

/// The title of a ``MediaHeaderView``: an album's title or an artist's name.
struct MediaHeaderTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.title2)
            .fontWeight(.semibold)
            .fontDesign(.rounded)
            .lineLimit(3)
    }
}
