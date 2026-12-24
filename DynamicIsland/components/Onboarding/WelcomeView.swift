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

struct WelcomeView: View {
    var onGetStarted: (() -> Void)? = nil
    var body: some View {
        OrbitSetupCard(title: "Welcome to Orbit", subtitle: "Your music, schedule and timers, together at the top of your screen.") {
            VStack(alignment: .leading, spacing: 14) {
                Label("Pair music with a running clock", systemImage: "waveform")
                Label("See what’s next on your calendar", systemImage: "calendar")
                Label("Choose permissions as you go", systemImage: "hand.raised")
            }
            .font(.system(size: 14, weight: .medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Set up Orbit") { onGetStarted?() }
                .buttonStyle(OrbitGlassButton()).keyboardShortcut(.defaultAction)
            Link("Privacy policy", destination: URL(string: "https://github.com/BlueyTKH/Orbit/blob/main/PRIVACY.md")!)
                .font(.callout)
        }
    }
}
