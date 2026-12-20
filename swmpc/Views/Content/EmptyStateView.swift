//
//  EmptyStateView.swift
//  swmpc
//
//  Created by Camille Scholtz on 21/08/2026.
//

import MPDKit
import SFSafeSymbols
import SwiftUI

/// The placeholder shown where a list would be when there is nothing to put
/// in it.
///
/// Every empty state in the app goes through this, so an empty library, an
/// empty playlist and a search that matched nothing all read the same: a
/// muted symbol above a muted title and explanation.
///
/// The content sits in a scroll view even though it never scrolls, so that
/// the toolbar above it treats it the same as the lists it stands in for and
/// draws the same edge.
struct EmptyStateView<Actions: View>: View {
    /// The symbol describing what is missing.
    let symbol: SFSymbol

    /// What is missing.
    let title: LocalizedStringResource

    /// What the user can do about it.
    let description: LocalizedStringResource

    /// Controls shown below the explanation, such as a retry button.
    @ViewBuilder let actions: Actions

    @State private var hasAppeared = false

    var body: some View {
        ScrollView {
            VStack(spacing: Layout.Spacing.medium) {
                Image(systemSymbol: symbol)
                    .font(.largeTitle)
                    .symbolEffect(.drawOff, isActive: !hasAppeared)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                VStack(spacing: Layout.Spacing.small / 2) {
                    Text(title)
                        .font(.headline)

                    Text(description)
                        .font(.subheadline)
                }
                .foregroundStyle(.secondary)

                actions
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Layout.Padding.large)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task {
            hasAppeared = true
        }
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(symbol: SFSymbol, title: LocalizedStringResource, description: LocalizedStringResource) {
        self.init(symbol: symbol, title: title, description: description) {
            EmptyView()
        }
    }
}
