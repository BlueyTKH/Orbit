import SwiftUI

struct OrbitShelfSurface: View {
    let targeted: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(OrbitNotchPalette.surface)
            .opacity(targeted ? 1 : 0.65)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(targeted ? OrbitNotchPalette.signal : OrbitNotchPalette.rule)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct OrbitShelfHeader<Accessory: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(OrbitNotchPalette.signal)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(OrbitNotchPalette.ink)
                .accessibilityAddTraits(.isHeader)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Spacer(minLength: 4)
            accessory()
        }
        .font(OrbitNotchPalette.label)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(alignment: .bottom) {
            Rectangle().fill(OrbitNotchPalette.rule)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}
