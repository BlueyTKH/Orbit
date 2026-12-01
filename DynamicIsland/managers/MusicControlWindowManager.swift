/*
 * NotchFlow (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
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

#if os(macOS)
import AppKit
import SwiftUI
import SkyLightWindow
import QuartzCore

struct MusicControlWindowMetrics: FlyoutWindowMetrics {
    let notchHeight: CGFloat
    let notchWidth: CGFloat
    let rightWingWidth: CGFloat
    let cornerRadius: CGFloat
    let spacing: CGFloat
    let contentRevision: AnyHashable
}

@MainActor
final class MusicControlWindowManager {
    static let shared = MusicControlWindowManager()

    private typealias Presenter = FlyoutWindowPresenter<MusicControlOverlay, MusicControlWindowMetrics>
    private var presenters: [ObjectIdentifier: Presenter] = [:]
    private init() {}
    private func key(_ vm: DynamicIslandViewModel) -> ObjectIdentifier { ObjectIdentifier(vm) }
    private func presenter(for vm: DynamicIslandViewModel) -> Presenter {
        let id = key(vm)
        if let existing = presenters[id] { return existing }
        let value = Presenter(initialWindowSize: CGSize(width: 240, height: 68)) { metrics in
            MusicControlOverlay(notchHeight: metrics.notchHeight, cornerRadius: metrics.cornerRadius)
        }
        presenters[id] = value
        return value
    }

    @discardableResult
    func present(using viewModel: DynamicIslandViewModel, metrics: MusicControlWindowMetrics) -> Bool {
        presenter(for: viewModel).present(using: viewModel, metrics: metrics)
    }

    @discardableResult
    func refresh(using viewModel: DynamicIslandViewModel, metrics: MusicControlWindowMetrics) -> Bool {
        presenters[key(viewModel)]?.refresh(using: viewModel, metrics: metrics) ?? false
    }

    func hide(using viewModel: DynamicIslandViewModel? = nil, animated: Bool = true, tearDown: Bool = true) {
        if let viewModel {
            let id = key(viewModel)
            presenters[id]?.hide(animated: animated, tearDown: tearDown)
            // Keep the presenter alive through its existing hide completion.
        } else {
            for presenter in presenters.values { presenter.hide(animated: animated, tearDown: tearDown) }
            // Window resources are cleared by each presenter after the fade.
        }
    }
}

#endif
