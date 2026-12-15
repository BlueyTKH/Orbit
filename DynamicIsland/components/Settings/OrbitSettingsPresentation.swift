import SwiftUI

struct OrbitSettingsPaneHeader: View {
    let title: String
    let summary: String
    let symbol: String
    let accent: Color

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 36, height: 36)
                .background(accent.opacity(0.1), in: .circle)
                .overlay { Circle().strokeBorder(OrbitNotchPalette.rim, lineWidth: 1).allowsHitTesting(false) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26)
        .padding(.vertical, 12)
    }
}

struct OrbitSettingsControlGroup<Content: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(title).font(.system(size: 14, weight: .semibold))
            } icon: {
                Image(systemName: symbol).foregroundStyle(Color.accentColor)
            }
            .accessibilityAddTraits(.isHeader)
            Divider()
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct OrbitSettingsSection<Rows: View, Heading: View, Note: View>: View {
    let rows: Rows
    let heading: Heading
    let note: Note

    init(@ViewBuilder content: () -> Rows, @ViewBuilder header: () -> Heading,
         @ViewBuilder footer: () -> Note) {
        rows = content()
        heading = header()
        note = footer()
    }

    init(header: Heading, footer: Note, @ViewBuilder content: () -> Rows) {
        self.init(content: content, header: { header }, footer: { footer })
    }

    var body: some View {
        Section {
            rows
                .listRowInsets(EdgeInsets(top: 9, leading: 8, bottom: 9, trailing: 8))
                .listRowBackground(Color.clear)
        } header: {
            if Heading.self != EmptyView.self {
                VStack(alignment: .leading, spacing: 6) {
                    heading
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                    Divider().accessibilityHidden(true)
                }
                .padding(.top, 8)
                .padding(.bottom, 3)
            }
        } footer: {
            if Note.self != EmptyView.self {
                note.font(.system(size: 11)).foregroundStyle(.secondary)
                    .padding(.top, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension OrbitSettingsSection where Note == EmptyView {
    init(@ViewBuilder content: () -> Rows, @ViewBuilder header: () -> Heading) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }

    init(header: Heading, @ViewBuilder content: () -> Rows) {
        self.init(content: content, header: { header })
    }
}

extension OrbitSettingsSection where Heading == Text, Note == EmptyView {
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Rows) {
        self.init(content: content, header: { Text(title) })
    }
}

extension OrbitSettingsSection where Heading == EmptyView, Note == EmptyView {
    init(@ViewBuilder content: () -> Rows) {
        self.init(content: content, header: { EmptyView() })
    }
}
