/*
 * NotchFlow (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * Originally from boring.notch project
 * Modified and adapted for Atoll (DynamicIsland)
 * See NOTICE for details.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import SwiftUI
import AppKit

private struct ShelfBackgroundClickCatcher: NSViewRepresentable {
    let onClick: () -> Void

    func makeNSView(context: Context) -> BackgroundClickView {
        let view = BackgroundClickView()
        view.onClick = onClick
        return view
    }

    func updateNSView(_ nsView: BackgroundClickView, context: Context) {
        nsView.onClick = onClick
    }

    final class BackgroundClickView: NSView {
        var onClick: (() -> Void)?

        override func mouseUp(with event: NSEvent) {
            onClick?()
        }
    }
}

private struct ShelfViewportSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

struct ShelfView: View {
    @EnvironmentObject var vm: DynamicIslandViewModel
    @StateObject var tvm = ShelfStateViewModel.shared
    @StateObject var selection = ShelfSelectionModel.shared
    @StateObject private var quickLookService = QuickLookService()
    @State private var autoCloseToken = UUID()
    @State private var viewportSize: CGSize = .zero
    private let spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: 12) {
            FileShareView()
                .aspectRatio(1, contentMode: .fit)
                .environmentObject(vm)
            panel
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
        }
        // Bind Quick Look to shelf selection. Skipped mid-marquee so a sweep
        // doesn't spawn a resolve Task per intermediate selection.
        .onChange(of: selection.selectedIDs) {
            guard !selection.isMarqueeSelecting else { return }
            updateQuickLookSelection()
        }
        .onChange(of: selection.isMarqueeSelecting) { _, active in
            if !active { updateQuickLookSelection() }
        }
        .onDisappear {
            vm.setAutoCloseSuppression(false, token: autoCloseToken)
        }
        .quickLookPresenter(using: quickLookService)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !selection.isDragging, !selection.isMarqueeSelecting else { return false }
        vm.dropEvent = true
        ShelfStateViewModel.shared.load(providers)
        return true
    }
    
    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !selection.selectedIDs.isEmpty else { return }

        let selectedItems = selection.selectedItems(in: tvm.items)
        let capturedIDs = selection.selectedIDs

        Task {
            var urls: [URL] = []
            for item in selectedItems {
                if let fileURL = await ShelfStateViewModel.shared.resolveFileURLAsync(for: item) {
                    urls.append(fileURL)
                } else if case .link(let url) = item.kind {
                    urls.append(url)
                }
            }

            if !urls.isEmpty {
                await MainActor.run {
                    // Only update if selection hasn't changed since we started resolving
                    if selection.selectedIDs == capturedIDs {
                        quickLookService.updateSelection(urls: urls)
                    }
                }
            }
        }
    }

    var panel: some View {
        OrbitShelfSurface(targeted: vm.dragDetectorTargeting)
            .overlay {
                ZStack {
                    // Covers the ring between the padded content and the panel
                    // edge, plus the whole panel when the shelf is empty. The
                    // marquee overlay only spans the ScrollView's content.
                    ShelfBackgroundClickCatcher {
                        guard !selection.isDragging, !selection.isMarqueeSelecting else { return }
                        selection.clear()
                    }

                    VStack(spacing: 0) {
                        OrbitShelfHeader(title: "Shelf", symbol: "tray") {
                            if tvm.isLoading {
                                Text("Adding items…")
                                    .foregroundStyle(OrbitNotchPalette.signal)
                            } else if vm.dragDetectorTargeting, !tvm.isEmpty {
                                Text("Release to add")
                                    .foregroundStyle(OrbitNotchPalette.signal)
                            } else if !selection.selectedIDs.isEmpty {
                                Text("\(selection.selectedIDs.count) selected")
                                    .foregroundStyle(OrbitNotchPalette.signal)
                            } else if !tvm.isEmpty {
                                Text("Items: \(tvm.items.count)")
                                    .foregroundStyle(OrbitNotchPalette.quietInk)
                            }
                        }
                        .allowsHitTesting(false)
                        content
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .transaction { transaction in
                transaction.animation = vm.animation
            }
            .contentShape(Rectangle())
    }

    var content: some View {
        Group {
            if tvm.isEmpty {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: vm.dragDetectorTargeting ? "arrow.down.to.line.compact" : "tray.and.arrow.down")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(OrbitNotchPalette.signal)
                        .frame(width: 36, height: 36)
                        .background(OrbitNotchPalette.signal.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(vm.dragDetectorTargeting ? "Release to keep on Shelf" : "Drop files or links")
                            .opacity(tvm.isLoading ? 0 : 1)
                            .accessibilityHidden(tvm.isLoading)
                            .overlay(alignment: .leading) {
                                if tvm.isLoading {
                                    ProgressView().controlSize(.small)
                                        .accessibilityLabel("Adding items")
                                }
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(OrbitNotchPalette.ink)
                        Text("Keep items here for your next drag.")
                            .font(OrbitNotchPalette.caption)
                            .foregroundStyle(OrbitNotchPalette.quietInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .allowsHitTesting(false)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: spacing) {
                        ForEach(tvm.items) { item in
                            ShelfItemView(item: item)
                                .environmentObject(quickLookService)
                        }
                    }
                    .padding(.horizontal, spacing)
                    // Stretch the content to at least the viewport so the
                    // marquee overlay also covers the gap right of the last item
                    // — that gap is where a rubber-band selection usually starts.
                    .frame(
                        minWidth: viewportSize.width,
                        minHeight: viewportSize.height,
                        alignment: .leading
                    )
                    .overlay {
                        ShelfMarqueeSelectionView(
                            onBackgroundClick: {
                                guard !selection.isDragging else { return }
                                selection.clear()
                            },
                            onActiveChange: { active in
                                vm.setAutoCloseSuppression(active, token: autoCloseToken)
                            }
                        )
                    }
                }
                .scrollIndicators(.never)
                // Measures the ScrollView itself (the viewport), not its
                // content, so this only fires when the panel resizes.
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: ShelfViewportSizeKey.self, value: proxy.size)
                    }
                )
                .onPreferenceChange(ShelfViewportSizeKey.self) { viewportSize = $0 }
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                    handleDrop(providers: providers)
                }
            }
        }
        .onAppear {
            ShelfStateViewModel.shared.cleanupInvalidItems()
        }
    }
}
