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

import CoreGraphics
import Foundation

enum RecordingTimeDisplay {
    static func text(elapsed: TimeInterval) -> String {
        let seconds = elapsed.isFinite ? Int(min(Double(Int32.max), max(0, elapsed))) : 0
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func compactWingWidth(characterCount: Int) -> CGFloat {
        48 + CGFloat(max(0, min(characterCount, 12) - 5)) * 4
    }
}

enum RecordingHUDPresentation: String, CaseIterable {
    case compact
    case inline
    case expanded

    var extraWidth: CGFloat {
        switch self {
        case .compact:
            return 96
        case .inline:
            return 176
        case .expanded:
            return 140
        }
    }

    var extraHeight: CGFloat {
        self == .expanded ? 70 : 0
    }

    /// A closed recording HUD straddles the physical notch. Equal wings keep
    /// its center exclusion exactly over the camera housing.
    var wingWidth: CGFloat {
        extraWidth / 2
    }
}

struct RecordingHUDLayout {
    let isVisible: Bool
    let stopControlsEnabled: Bool
    let hoverStyle: RecordingHoverStyle
    let expanded: Bool
    let suppressHoverExpansion: Bool
    var durationCharacters: Int = 4

    var presentation: RecordingHUDPresentation {
        guard isVisible else { return .compact }
        guard !suppressHoverExpansion else { return .compact }
        guard stopControlsEnabled && expanded else { return .compact }

        switch hoverStyle {
        case .default:
            return .expanded
        case .inline:
            return .inline
        }
    }

    var showsDefaultExpansion: Bool {
        isVisible && presentation == .expanded
    }

    var showsInlineExpansion: Bool {
        isVisible && presentation == .inline
    }

    var extraWidth: CGFloat {
        guard isVisible else { return 0 }
        if presentation == .compact {
            return RecordingTimeDisplay.compactWingWidth(characterCount: durationCharacters) * 2
        }
        return presentation.extraWidth
    }

    var extraHeight: CGFloat {
        isVisible ? presentation.extraHeight : 0
    }

    func size(closedNotchSize: CGSize, effectiveClosedNotchHeight: CGFloat) -> CGSize? {
        guard isVisible else { return nil }

        return CGSize(
            width: closedNotchSize.width + extraWidth,
            height: effectiveClosedNotchHeight + extraHeight
        )
    }

    /// A foreground control or battery toast owns the closed-notch window.
    /// The recording HUD remains active underneath, but must not size it.
    func sizeWhenFrontmost(
        closedNotchSize: CGSize,
        effectiveClosedNotchHeight: CGFloat,
        sneakPeekVisible: Bool,
        competingExpansionVisible: Bool
    ) -> CGSize? {
        guard !sneakPeekVisible, !competingExpansionVisible else { return nil }
        return size(
            closedNotchSize: closedNotchSize,
            effectiveClosedNotchHeight: effectiveClosedNotchHeight
        )
    }
}

func makeRecordingHUDLayout(
    notchState: NotchState,
    screenRecordingDetectionEnabled: Bool,
    showRecordingIndicator: Bool,
    hideOnClosed: Bool,
    isRecording: Bool,
    closedMusicPairingEligible: Bool,
    recordingControlMode: RecordingControlMode,
    canStopFromHUD: Bool,
    recordingHoverStyle: RecordingHoverStyle,
    suppressHoverExpansion: Bool = false,
    expanded: Bool,
    foregroundTimerActive: Bool = false,
    foregroundReminderActive: Bool = false,
    durationCharacters: Int = 4
) -> RecordingHUDLayout {
    let isVisible = notchState == .closed
        && screenRecordingDetectionEnabled
        && showRecordingIndicator
        && !hideOnClosed
        && isRecording
        && !closedMusicPairingEligible
        && !foregroundTimerActive
        && !foregroundReminderActive

    let stopControlsEnabled = recordingControlMode == .withStopButton
        && canStopFromHUD

    return RecordingHUDLayout(
        isVisible: isVisible,
        stopControlsEnabled: stopControlsEnabled,
        hoverStyle: recordingHoverStyle,
        expanded: expanded,
        suppressHoverExpansion: suppressHoverExpansion,
        durationCharacters: durationCharacters
    )
}

/// Recording's local controls must not expand before the ordinary hover-open.
/// Click-to-open users retain their chosen recording control presentation.
func suppressRecordingHoverExpansion(screenSharingAppActive: Bool, opensNotchOnHover: Bool) -> Bool {
    screenSharingAppActive || opensNotchOnHover
}

/// Transparent layout space only; the visible closed HUD keeps its own size.
func recordingTransitionCanvas(surface: CGSize, opened: CGSize) -> CGSize {
    CGSize(width: max(surface.width, opened.width), height: max(surface.height, opened.height))
}
