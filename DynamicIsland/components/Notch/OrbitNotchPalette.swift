import SwiftUI

/// The camera surround remains black. The content uses the same cool ink and
/// restrained signal colors on physical notches and on floating displays.
enum OrbitNotchPalette {
    static let ink = Color(red: 0.93, green: 0.95, blue: 0.99)
    static let quietInk = Color(red: 0.69, green: 0.75, blue: 0.83)
    static let signal = Color(red: 0.48, green: 0.82, blue: 0.94)
    static let violet = Color(red: 0.76, green: 0.69, blue: 0.98)
    static let amber = Color(red: 1, green: 0.77, blue: 0.46)
    static let rule = Color.white.opacity(0.16)
    static let well = Color(red: 0.075, green: 0.105, blue: 0.15)

    // Opaque base with light from the upper leading edge. No live blur or
    // animated shader work on the frequently refreshed clock and stats views.
    static let surface = LinearGradient(
        colors: [Color(red: 0.105, green: 0.17, blue: 0.22), well,
                 Color(red: 0.052, green: 0.063, blue: 0.11)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let rim = LinearGradient(
        colors: [signal.opacity(0.42), Color.white.opacity(0.07), violet.opacity(0.19)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let label: Font = .system(size: 11, weight: .semibold)
    static let caption: Font = .system(size: 10, weight: .medium)
    static let reading: Font = .system(size: 13, weight: .semibold).monospacedDigit()
}

extension View {
    func orbitPanel(radius: CGFloat = 14) -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            shape.fill(OrbitNotchPalette.surface)
                .overlay { shape.strokeBorder(OrbitNotchPalette.rim, lineWidth: 0.75) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
