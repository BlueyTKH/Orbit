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
import Defaults

/// A shared visual language for Orbit's transient system controls.
struct IslandSystemControl {
    let type: SneakContentType
    let value: CGFloat
    let symbol: String
    let title: String
    let tint: Color

    init?(type: SneakContentType, value: CGFloat, icon: String = "", headphones: Bool = false) {
        self.type = type
        let level = value.isFinite ? min(1, max(0, value)) : 0
        self.value = level
        switch type {
        case .volume:
            title = String(localized: "Volume")
            tint = Color(red: 0.49, green: 0.77, blue: 1)
            let wave = level < 0.34 ? 1 : level < 0.67 ? 2 : 3
            symbol = !icon.isEmpty ? icon : level == 0 ? "speaker.slash.fill"
                : headphones ? "headphones" : "speaker.wave.\(wave).fill"
        case .brightness:
            title = String(localized: "Brightness")
            tint = Color(red: 1, green: 0.78, blue: 0.40)
            symbol = icon.isEmpty ? (level < 0.5 ? "sun.min.fill" : "sun.max.fill") : icon
        case .backlight:
            title = String(localized: "Backlight")
            tint = level == 0 ? Color(red: 0.69, green: 0.73, blue: 0.80)
                : Color(red: 0.75, green: 0.69, blue: 1)
            symbol = level == 0 ? "light.min" : "light.max"
        case .mic:
            title = String(localized: "Mic")
            tint = level == 0 ? Color(red: 0.69, green: 0.73, blue: 0.80) : .mint
            symbol = level == 0 ? "mic.slash.fill" : "mic.fill"
        default:
            return nil
        }
    }

    var isMicrophone: Bool { type == .mic }
    var showsMeter: Bool { !isMicrophone && type != .backlight }
    var colorMode: ProgressColorMode? { type == .volume ? .volume : nil }

    var readout: String {
        if isMicrophone {
            return value == 0 ? String(localized: "Muted") : String(localized: "Unmuted")
        }
        if type == .backlight { return value == 0 ? String(localized: "Off") : String(localized: "On") }
        return "\(Int((value * 100).rounded()))%"
    }
}

struct IslandControlGlyph: View {
    let control: IslandSystemControl
    var compact = false

    var body: some View {
        Image(systemName: control.symbol)
            .font(.system(size: compact ? 10 : 11, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(control.tint)
            .contentTransition(.symbolEffect)
            .frame(width: compact ? 22 : 24, height: compact ? 16 : 18)
            .background(control.tint.opacity(0.15), in: Capsule())
            .accessibilityHidden(true)
    }
}

struct IslandControlValue: View {
    let control: IslandSystemControl
    var compact = false

    var body: some View {
        Text(control.readout)
            .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(control.tint)
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 2)
            .frame(width: control.showsMeter ? 38 : nil)
            .frame(minHeight: 15)
            .background(control.tint.opacity(0.11), in: Capsule())
    }
}

struct SystemEventIndicatorModifier: View {
    @EnvironmentObject var vm: DynamicIslandViewModel
    @Binding var eventType: SneakContentType
    @Binding var value: CGFloat {
        didSet {
            DispatchQueue.main.async {
                self.sendEventBack(value)
                self.vm.objectWillChange.send()
            }
        }
    }
    @Binding var icon: String
    let showSlider: Bool = false
    var sendEventBack: (CGFloat) -> Void
    @Default(.showProgressPercentages) private var showProgressPercentages
    
    var body: some View {
        if let control = IslandSystemControl(type: eventType, value: value, icon: icon) {
            HStack(spacing: 8) {
                IslandControlGlyph(control: control)
                Text(control.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                if !control.showsMeter {
                    Spacer(minLength: 0)
                } else {
                    DraggableProgressBar(value: $value, colorMode: control.colorMode, controlTint: control.tint)
                }
                IslandControlValue(control: control)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            existingIndicator
        }
    }

    private var existingIndicator: some View {
        HStack(spacing: 14) {
            switch (eventType) {
                case .bluetoothAudio:
                    if value == -1, let mode = AirPodsListeningMode.fromHUDSymbol(icon) {
                        AirPodsListeningModeSymbol(mode: mode)
                            .contentTransition(.interpolate)
                            .frame(width: 20, height: 15)
                            .foregroundStyle(.white)
                    } else if !icon.isEmpty {
                        Image(systemName: icon)
                            .contentTransition(.interpolate)
                            .frame(width: 20, height: 15)
                            .foregroundStyle(.white)
                    }
                default:
                    EmptyView()
            }
            switch eventType {
            case .bluetoothAudio:
                if value == -1, let mode = AirPodsListeningMode.fromHUDSymbol(icon) {
                    Text(mode.displayName)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .allowsTightening(true)
                } else if value >= 0 {
                    ProgressSection(value: $value, showPercentages: showProgressPercentages, colorMode: .battery)
                } else {
                    Text("Connected")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
            default:
                ProgressSection(value: $value, showPercentages: showProgressPercentages)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .symbolVariant(.fill)
        .imageScale(.large)
    }
    

}

struct ProgressSection: View {
    @Binding var value: CGFloat
    var showPercentages: Bool
    var colorMode: ProgressColorMode? = nil
    
    var body: some View {
        HStack(spacing: 8) {
            DraggableProgressBar(value: $value, colorMode: colorMode)
            PercentageLabel(value: value, isVisible: showPercentages)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PercentageLabel: View {
    let value: CGFloat
    let isVisible: Bool
    @Default(.progressBarStyle) private var progressBarStyle
    
    var body: some View {
        Group {
            if shouldShow {
                Text(formattedValue)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
                    .contentTransition(.numericText())
                    .frame(width: 28, alignment: .trailing)
            }
        }
    }
    
    private var shouldShow: Bool {
        isVisible
    }

    private var formattedValue: String {
        let raw = max(0, min(100, Int(round(value * 100))))
        return String(format: "%3d", raw)
    }
}

enum ProgressColorMode {
    case volume
    case battery
}

private extension ProgressColorMode {
    var colorCodingMode: ColorCodingMode {
        switch self {
        case .volume:
            return .volume
        case .battery:
            return .battery
        }
    }
}

struct DraggableProgressBar: View {
    @EnvironmentObject var vm: DynamicIslandViewModel
    @Binding var value: CGFloat
    var colorMode: ProgressColorMode? = nil
    var controlTint: Color? = nil
    
    @State private var isDragging = false
    @Default(.progressBarStyle) private var progressBarStyle
    @Default(.useColorCodedVolumeDisplay) private var useColorCodedVolumeDisplay
    @Default(.useColorCodedBatteryDisplay) private var useColorCodedBatteryDisplay
    @Default(.useSmoothColorGradient) private var useSmoothColorGradient
    @Default(.systemEventIndicatorUseAccent) private var useAccentColor
    @Default(.systemEventIndicatorShadow) private var useShadow
    @Default(.inlineHUD) private var inlineHUD
    
    var body: some View {
        VStack {
            GeometryReader { geo in
                Group {
                    if progressBarStyle == .segmented {
                        // Segmented progress bar - completely different layout
                        SegmentedProgressContent(value: normalizedValue, geometry: geo, controlTint: controlTint)
                    } else {
                        // Traditional capsule-based progress bar
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(controlTint.map { AnyShapeStyle($0.opacity(0.22)) } ?? AnyShapeStyle(.tertiary))
                            progressFill(width: geo.size.width)
                                .opacity(normalizedValue.isZero ? 0 : 1)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            withAnimation(.smooth(duration: 0.3)) {
                                isDragging = true
                                updateValue(gesture: gesture, in: geo)
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.smooth(duration: 0.3)) {
                                isDragging = false
                            }
                        }
                )
            }
            .frame(height: controlTint != nil ? (isDragging ? 8 : 6)
                : inlineHUD ? (isDragging ? 8 : 5) : (isDragging ? 9 : 6))
        }
    }
    
    private var normalizedValue: CGFloat { value.isFinite ? min(1, max(0, value)) : 0 }

    private func updateValue(gesture: DragGesture.Value, in geometry: GeometryProxy) {
        guard geometry.size.width > 0 else { return }
        let dragPosition = gesture.location.x
        let newValue = dragPosition / geometry.size.width
        
        value = max(0, min(newValue, 1))
    }

    private func progressFill(width: CGFloat) -> some View {
        let clampedWidth = max(0, min(width * normalizedValue, width))
        let accentColor = useAccentColor ? Defaults[.accentColor] : (controlTint ?? .white)
        let shadowColor: Color = {
            guard useShadow else { return .clear }
            if useAccentColor {
                return accentColor.ensureMinimumBrightness(factor: 0.7)
            }
            return .white
        }()

        return Group {
            if shouldUseColorCoding, let mode = colorMode?.colorCodingMode {
                Capsule()
                    .fill(ColorCodedProgressBar.shapeStyle(for: normalizedValue, mode: mode, smoothGradient: useSmoothColorGradient))
                    .frame(width: clampedWidth)
                    .shadow(color: shadowColor, radius: useShadow ? 8 : 0, x: 3)
            } else {
                switch progressBarStyle {
                case .gradient:
                    Capsule()
                        .fill(LinearGradient(
                            colors: (useAccentColor || controlTint != nil)
                                ? [accentColor, accentColor.ensureMinimumBrightness(factor: 0.2)]
                                : [.white, .white.opacity(0.2)],
                            startPoint: .trailing,
                            endPoint: .leading
                        ))
                        .frame(width: clampedWidth)
                        .shadow(color: shadowColor, radius: useShadow ? 8 : 0, x: 3)
                case .hierarchical:
                    Capsule()
                        .fill(accentColor)
                        .frame(width: clampedWidth)
                        .shadow(color: shadowColor, radius: useShadow ? 8 : 0, x: 3)
                case .segmented:
                    EmptyView()
                }
            }
        }
    }

    private var shouldUseColorCoding: Bool {
        guard let colorMode else { return false }
        guard progressBarStyle != .segmented else { return false }
        switch colorMode {
        case .volume:
            return useColorCodedVolumeDisplay
        case .battery:
            return useColorCodedBatteryDisplay
        }
    }
}

struct SegmentedProgressContent: View {
    let value: CGFloat
    let geometry: GeometryProxy
    var controlTint: Color? = nil
    
    private let segmentCount = 16
    @State private var glowIndex: Int? = nil
    @State private var lastValue: CGFloat = 0
    
    var body: some View {
        let spacing: CGFloat = 1.5
        let barWidth = max(0, (geometry.size.width - CGFloat(segmentCount - 1) * spacing) / CGFloat(segmentCount))
        let activeCount = Int(round(value * CGFloat(segmentCount)))
        
        HStack(spacing: spacing) {
            ForEach(0..<segmentCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(segmentColor(isActive: index < activeCount))
                    .shadow(
                        color: Defaults[.systemEventIndicatorShadow]
                            ? glowShadowColor(for: index < activeCount, index: index)
                            : .clear,
                        radius: Defaults[.systemEventIndicatorShadow]
                            ? (glowIndex == index ? 12 : (index < activeCount ? 4 : 0))
                            : 0,
                        x: 0, y: 0
                    )
                    .frame(width: barWidth)
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: activeCount)
                    .scaleEffect(glowIndex == index ? 1.15 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.6), value: glowIndex == index)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .opacity(value.isZero && controlTint == nil ? 0 : 1)
        .onChange(of: value) { old, newVal in
            handleGlow(oldValue: old, newValue: newVal)
        }
    }
    
    private func segmentColor(isActive: Bool) -> Color {
        if isActive {
            if Defaults[.systemEventIndicatorUseAccent] {
                return Defaults[.accentColor]
            }
            return controlTint ?? .white
        } else {
            return (controlTint ?? .white).opacity(0.18)
        }
    }
    
    private func glowShadowColor(for isActive: Bool, index: Int) -> Color {
        if isActive {
            if let glowIndex = glowIndex, index == glowIndex {
                return Defaults[.systemEventIndicatorUseAccent]
                    ? Defaults[.accentColor].ensureMinimumBrightness(factor: 0.8)
                    : .white
            } else {
                return Defaults[.systemEventIndicatorUseAccent]
                    ? Defaults[.accentColor].ensureMinimumBrightness(factor: 0.7)
                    : .white
            }
        }
        return .clear
    }
    
    private func handleGlow(oldValue: CGFloat, newValue: CGFloat) {
        defer { lastValue = newValue }
        let oldIndex = Int(round(oldValue * CGFloat(segmentCount)))
        let newIndex = Int(round(newValue * CGFloat(segmentCount)))
        guard oldIndex != newIndex else { return }

        if newIndex > oldIndex {
            animateWave(from: oldIndex, to: newIndex, step: 1)
        } else {
            animateWave(from: oldIndex - 1, to: newIndex - 1, step: -1)
        }
    }
    
    private func animateWave(from start: Int, to end: Int, step: Int) {
        let clampedStart = max(0, min(segmentCount - 1, start))
        let clampedEnd = max(-1, min(segmentCount - 1, end))
        let range = stride(from: clampedStart, through: clampedEnd, by: step)
        var delay: Double = 0
        for i in range {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) {
                    glowIndex = i
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.2) {
                if glowIndex == i {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        glowIndex = nil
                    }
                }
            }
            delay += 0.015
        }
    }
}
