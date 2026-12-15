import Foundation
import AppKit

struct OrbitBatteryDevice: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var symbol: String
    var level: Int?
    var charging: Bool
    var connected: Bool
    var observedAt: Date
    var detail: String
    var aliases: [String]? = nil
    var widgetAccent: String? = nil
    // Battery snapshots already identify split AirPods readings in detail.
    // Keep the same device IDs and use the side even when the name truncates.
    var widgetEarbudSide: String? {
        guard symbol.hasPrefix("airpods"), symbol != "airpodsmax" else { return nil }
        switch detail {
        case "Left earbud": return "left"
        case "Right earbud": return "right"
        default: return nil
        }
    }

    var widgetSymbol: String {
        guard let side = widgetEarbudSide else {
            if symbol == "airpods.pro.gen3", !Self.hasSystemSymbol(symbol) { return "airpodspro" }
            return symbol
        }
        switch symbol {
        case "airpods.pro.gen3":
            let modelSymbol = "airpods.pro.gen3." + side
            return Self.hasSystemSymbol(modelSymbol) ? modelSymbol : "airpodpro." + side
        case "airpods.pro", "airpodspro":
            return "airpodpro." + side
        case "airpods.gen4":
            let modelSymbol = "airpods.gen4." + side
            return Self.hasSystemSymbol(modelSymbol) ? modelSymbol : "airpod.gen3." + side
        case "airpods.gen3":
            return "airpod.gen3." + side
        default: return "airpod." + side
        }
    }

    private static func hasSystemSymbol(_ name: String) -> Bool {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    func usableLevel(at date: Date) -> Int? {
        guard connected, date.timeIntervalSince(observedAt) <= 180, date >= observedAt.addingTimeInterval(-5),
              let level, (0...100).contains(level) else { return nil }
        return level
    }
}
struct OrbitBatterySnapshot: Codable, Equatable, Sendable {
    var schema = 1
    var writtenAt: Date
    var devices: [OrbitBatteryDevice]
    func selected(ids: [String], at date: Date) -> [OrbitBatteryDevice] {
        if !ids.isEmpty {
            var seen = Set<String>()
            return ids.compactMap { id in devices.first { $0.id == id || ($0.aliases ?? []).contains(id) } }
                .filter { seen.insert($0.id).inserted }
        }
        return devices.filter { $0.usableLevel(at: date) != nil }.sorted {
            let left = $0.usableLevel(at: date) ?? 101, right = $1.usableLevel(at: date) ?? 101
            return left == right ? $0.id < $1.id : left < right
        }
    }
}
enum OrbitBatteryStore {
    #if DEBUG
    static let group = "7BTPSB6L83.com.kayhsen.Orbit.Development"
    #else
    static let group = "7BTPSB6L83.com.kayhsen.Orbit"
    #endif
    static let widgetKind = "OrbitBatteries"
    static func url() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("Batteries/snapshot.json")
    }
    static func read() -> OrbitBatterySnapshot? {
        guard let url = url(), let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(OrbitBatterySnapshot.self, from: data), value.schema == 1 else { return nil }
        return value
    }
    static func write(_ snapshot: OrbitBatterySnapshot) throws {
        guard let url = url() else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }
}

// Shared native widget presentation, also used by the in-app preview.
import SwiftUI
import WidgetKit
import AppIntents

struct OrbitDeviceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Battery device"
    static let defaultQuery = OrbitDeviceQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct OrbitDeviceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [OrbitDeviceEntity] {
        let devices = OrbitBatteryStore.read()?.devices ?? []
        return identifiers.compactMap { id in devices.first { $0.id == id || ($0.aliases ?? []).contains(id) }.map { OrbitDeviceEntity(id: id, name: $0.name) } }
    }
    func suggestedEntities() async throws -> [OrbitDeviceEntity] {
        (OrbitBatteryStore.read()?.devices ?? []).map { OrbitDeviceEntity(id: $0.id, name: $0.name) }
    }
}
enum OrbitWidgetStyle: String, AppEnum {
    case rings, list, bars
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [.rings: "Rings", .list: "List", .bars: "Bars"]
}
enum OrbitWidgetColourMode: String, AppEnum {
    case status, devices, accent, custom, savedDevices, muted
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Colour style"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [.status: "Battery status", .devices: "Device colours", .accent: "Single accent", .custom: "Custom by position", .savedDevices: "Saved device colours", .muted: "Muted device colours"]
}
enum OrbitWidgetAccent: String, AppEnum {
    case blue, lavender, mint, peach, pink, teal, green, graphite
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Accent"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [.blue: "Blue", .lavender: "Lavender", .mint: "Mint", .peach: "Peach", .pink: "Pink", .teal: "Teal", .green: "Green", .graphite: "Graphite"]
    var colour: Color {
        switch self {
        case .blue: return Color(red: 0.25, green: 0.56, blue: 0.96)
        case .lavender: return Color(red: 0.64, green: 0.48, blue: 0.90)
        case .mint: return Color(red: 0.20, green: 0.70, blue: 0.54)
        case .peach: return Color(red: 0.91, green: 0.55, blue: 0.32)
        case .pink: return .pink
        case .teal: return .teal
        case .green: return .green
        case .graphite: return .primary
        }
    }
}
struct OrbitBatteryConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Orbit Batteries"
    static let description = IntentDescription("Choose devices in your preferred order, or leave empty for Automatic: lowest battery first.")
    @Parameter(title: "Style", default: .rings) var style: OrbitWidgetStyle
    @Parameter(title: "Devices (empty = Automatic)") var devices: [OrbitDeviceEntity]?
    @Parameter(title: "Colour style", default: .devices) var colourMode: OrbitWidgetColourMode
    @Parameter(title: "Accent", default: .blue) var accent: OrbitWidgetAccent
    @Parameter(title: "Device 1 colour", default: .blue) var device1Colour: OrbitWidgetAccent
    @Parameter(title: "Device 2 colour", default: .lavender) var device2Colour: OrbitWidgetAccent
    @Parameter(title: "Device 3 colour", default: .mint) var device3Colour: OrbitWidgetAccent
    @Parameter(title: "Device 4 colour", default: .peach) var device4Colour: OrbitWidgetAccent
    @Parameter(title: "Device 5 colour", default: .teal) var device5Colour: OrbitWidgetAccent
    @Parameter(title: "Device 6 colour", default: .pink) var device6Colour: OrbitWidgetAccent
    @Parameter(title: "Device 7 colour", default: .green) var device7Colour: OrbitWidgetAccent
    @Parameter(title: "Device 8 colour", default: .graphite) var device8Colour: OrbitWidgetAccent
    @Parameter(title: "Device 9 colour", default: .blue) var device9Colour: OrbitWidgetAccent
    @Parameter(title: "Device 10 colour", default: .lavender) var device10Colour: OrbitWidgetAccent
    @Parameter(title: "Device 11 colour", default: .mint) var device11Colour: OrbitWidgetAccent
    @Parameter(title: "Device 12 colour", default: .peach) var device12Colour: OrbitWidgetAccent
    @Parameter(title: "Monochrome", default: false) var monochrome: Bool
    @Parameter(title: "List progress bars", default: true) var progressBars: Bool
}
struct OrbitBatteryEntry: TimelineEntry {
    let date: Date
    let configuration: OrbitBatteryConfiguration
    let snapshot: OrbitBatterySnapshot?
}
struct OrbitBatteryProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> OrbitBatteryEntry {
        .init(date: Date(), configuration: .init(), snapshot: nil)
    }
    func snapshot(for configuration: OrbitBatteryConfiguration, in context: Context) async -> OrbitBatteryEntry {
        .init(date: Date(), configuration: configuration, snapshot: OrbitBatteryStore.read())
    }
    func timeline(for configuration: OrbitBatteryConfiguration, in context: Context) async -> Timeline<OrbitBatteryEntry> {
        let now = Date()
        return Timeline(entries: [.init(date: now, configuration: configuration, snapshot: OrbitBatteryStore.read())], policy: .after(now.addingTimeInterval(60)))
    }
}
struct OrbitBatteryWidgetView: View {
    let entry: OrbitBatteryEntry
    var familyOverride: WidgetFamily? = nil
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { familyOverride ?? systemFamily }
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var limit: Int { family == .systemSmall ? 1 : family == .systemMedium ? 4 : family == .systemLarge ? 6 : 12 }
    private var devices: [OrbitBatteryDevice] {
        Array((entry.snapshot?.selected(ids: entry.configuration.devices?.map(\.id) ?? [], at: entry.date) ?? []).prefix(limit))
    }
    private func colour(_ device: OrbitBatteryDevice) -> Color {
        guard !entry.configuration.monochrome, renderingMode == .fullColor,
              let level = device.usableLevel(at: entry.date) else { return .primary }
        if level < 20 { return .red }
        if level <= 30 { return .orange }
        let config = entry.configuration
        if config.colourMode == .status { return .green }
        if config.colourMode == .accent { return config.accent.colour }
        if config.colourMode == .custom, let index = devices.firstIndex(where: { $0.id == device.id }) {
            let accents = [config.device1Colour, config.device2Colour, config.device3Colour, config.device4Colour, config.device5Colour, config.device6Colour, config.device7Colour, config.device8Colour, config.device9Colour, config.device10Colour, config.device11Colour, config.device12Colour]
            return accents[min(index, accents.count - 1)].colour
        }
        if config.colourMode == .savedDevices,
           let raw = device.widgetAccent, let accent = OrbitWidgetAccent(rawValue: raw) {
            return accent.colour
        }
        let base = deviceColour(device)
        return config.colourMode == .muted ? base.opacity(0.55) : base
    }
    private func deviceColour(_ device: OrbitBatteryDevice) -> Color {
        let symbol = device.symbol.lowercased()
        if symbol.contains("mac") || symbol.contains("laptop") { return OrbitWidgetAccent.blue.colour }
        if symbol.contains("iphone") { return OrbitWidgetAccent.lavender.colour }
        if symbol.contains("ipad") { return OrbitWidgetAccent.peach.colour }
        if symbol.contains("airpod") || symbol.contains("head") || symbol.contains("ear") { return OrbitWidgetAccent.mint.colour }
        return OrbitWidgetAccent.teal.colour
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "circle.hexagongrid.fill").foregroundStyle(.secondary)
                Text("Orbit").fontWeight(.semibold)
                Spacer(minLength: 2)
            }.font(.caption2)
            if devices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "battery.100percent").font(.title2)
                    Text("Open Orbit").font(.headline)
                    Text("Connected batteries appear here.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if entry.configuration.style == .rings {
                let columns = family == .systemSmall ? 1 : family == .systemMedium ? 4 : family == .systemLarge ? 3 : 4
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 14) {
                    ForEach(devices) { device in ring(device) }
                }.frame(maxHeight: .infinity, alignment: .center)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: family == .systemExtraLarge ? 2 : 1), spacing: family == .systemSmall ? 8 : 10) {
                    ForEach(devices) { device in row(device) }
                }.frame(maxHeight: .infinity, alignment: .top)
            }
            if let snapshot = entry.snapshot {
                HStack(spacing: 3) {
                    Text(entry.date.timeIntervalSince(snapshot.writtenAt) > 180 ? "Last update" : "Updated")
                    Text(snapshot.writtenAt, style: .relative)
                }.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "orbit://batteries"))
    }
    private func deviceIcon(_ device: OrbitBatteryDevice, size: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 2) {
            Image(systemName: device.widgetSymbol)
                .font(.system(size: size))
                .accessibilityHidden(true)
            if let side = device.widgetEarbudSide {
                Text(side == "left" ? "L" : "R")
                    .font(.system(size: max(8, size / 2), weight: .bold, design: .rounded))
                    .fixedSize()
            }
        }
        .foregroundStyle(colour(device))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widgetIconLabel(for: device))
    }

    private func widgetIconLabel(for device: OrbitBatteryDevice) -> String {
        switch device.widgetEarbudSide {
        case "left": return String(localized: "Left earbud")
        case "right": return String(localized: "Right earbud")
        default: return ""
        }
    }

    private func ring(_ device: OrbitBatteryDevice) -> some View {
        let level = device.usableLevel(at: entry.date)
        return VStack(spacing: 5) {
            ZStack {
                Circle().stroke(.primary.opacity(0.1), lineWidth: 5)
                Circle().trim(from: 0, to: Double(level ?? 0) / 100).stroke(colour(device), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                deviceIcon(device, size: family == .systemSmall ? 23 : 17)
            }.frame(width: family == .systemSmall ? 58 : 42, height: family == .systemSmall ? 58 : 42)
            Text(level.map { "\($0)%" + (device.charging ? " ⚡︎" : "") } ?? (device.connected ? "Stale" : "Offline")).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(device.name).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(family == .systemSmall ? 1 : 2).multilineTextAlignment(.center).frame(height: family == .systemSmall ? 12 : 24)
        }.frame(maxWidth: .infinity)
    }
    private func row(_ device: OrbitBatteryDevice) -> some View {
        let level = device.usableLevel(at: entry.date)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                deviceIcon(device, size: 12).frame(width: device.widgetEarbudSide == nil ? 20 : 25)
                Text(device.name).lineLimit(1)
                Spacer(minLength: 2)
                if device.charging { Image(systemName: "bolt.fill").foregroundStyle(colour(device)) }
                Text(level.map { "\($0)%" + ($0 < 20 ? " !" : "") } ?? "—").monospacedDigit()
            }.font(.system(size: 11, weight: .medium))
            if entry.configuration.style == .bars || entry.configuration.progressBars {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.09))
                        Capsule().fill(colour(device)).frame(width: geo.size.width * Double(level ?? 0) / 100)
                    }
                }.frame(height: entry.configuration.style == .bars ? 7 : 3)
            }
            if level == nil { Text(device.connected ? "Reading out of date" : "Offline").font(.system(size: 10)).foregroundStyle(.secondary) }
        }
    }
}
