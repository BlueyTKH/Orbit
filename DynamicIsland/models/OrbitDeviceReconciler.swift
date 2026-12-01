import Foundation
import CryptoKit

/// Consolidates phone/tablet readers and unambiguous cross-source peripherals.
/// Generic names, same-source devices and accessory components stay separate.
enum OrbitDeviceReconciler {
    static func phoneKey(name: String, symbol: String? = nil) -> String? {
        let normalized = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !["airpods", "keyboard", "mouse", "trackpad", "pencil", "beats"].contains(where: normalized.contains),
              !["iphone", "ipad", "ipad pro", "ipad air", "ipad mini"].contains(normalized) else { return nil }
        if let symbol, !["ipad", "iphone", "headphones", "wave.3.right"].contains(symbol) { return nil }
        let family = symbol == "ipad" || normalized.contains("ipad") ? "ipad" : symbol == "iphone" || normalized.contains("iphone") ? "iphone" : nil
        return family.map { $0 + ":" + normalized }
    }
    static func reconcile(_ records: [OrbitBatteryDevice], combine: Bool, at date: Date) -> [OrbitBatteryDevice] {
        // A named peripheral can arrive from classic Bluetooth and the Battery
        // Service. Merge only an unambiguous one-to-one pair across those paths.
        let peripherals = Dictionary(grouping: records.filter { peripheralKey($0) != nil }) { peripheralKey($0)! }
        var peripheralIDs: [String: String] = [:]
        for members in peripherals.values {
            let bluetooth = Set(members.filter { $0.id.hasPrefix("bluetooth:") }.map(\.id))
            let nearby = Set(members.filter { $0.id.hasPrefix("nearby:") }.map(\.id))
            if bluetooth.count == 1, nearby.count == 1, let canonical = bluetooth.first {
                for member in members { peripheralIDs[member.id] = canonical }
            }
        }
        let groups = Dictionary(grouping: records) { record in
            if let canonical = peripheralIDs[record.id] { return "id:" + canonical }
            return combine ? phoneKey(name: record.name, symbol: record.symbol).map { "phone:" + $0 } ?? "id:" + record.id : "id:" + record.id
        }
        return groups.map { key, members in
            var best = members.sorted { lhs, rhs in
                let leftLive = lhs.usableLevel(at: date) != nil, rightLive = rhs.usableLevel(at: date) != nil
                if leftLive != rightLive { return leftLive }
                if lhs.connected != rhs.connected { return lhs.connected }
                if abs(lhs.observedAt.timeIntervalSince(rhs.observedAt)) > 60 { return lhs.observedAt > rhs.observedAt }
                let leftRank = rank(lhs.id), rightRank = rank(rhs.id)
                if leftRank != rightRank { return leftRank > rightRank }
                if lhs.observedAt != rhs.observedAt { return lhs.observedAt > rhs.observedAt }
                return lhs.id < rhs.id
            }.first!
            if key.hasPrefix("phone:") {
                best.id = "phone:" + SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
            } else if let canonical = peripheralIDs[best.id] {
                best.id = canonical
                if let identity = members.first(where: { $0.id == canonical }) {
                    best.name = identity.name; best.symbol = identity.symbol
                }
            }
            best.aliases = Array(Set(members.flatMap { [$0.id] + ($0.aliases ?? []) }).subtracting([best.id])).sorted()
            if best.widgetAccent == nil { best.widgetAccent = members.sorted { $0.id < $1.id }.compactMap(\.widgetAccent).first }
            return best
        }.sorted { $0.id < $1.id }
    }
    private static func peripheralKey(_ record: OrbitBatteryDevice) -> String? {
        guard record.id.hasPrefix("bluetooth:") || record.id.hasPrefix("nearby:") else { return nil }
        let name = record.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !["mouse", "bluetooth mouse", "keyboard", "bluetooth keyboard", "trackpad", "bluetooth device"].contains(name) else { return nil }
        let family = name.contains("trackpad") ? "trackpad" : name.contains("keyboard") ? "keyboard" : name.contains("mouse") ? "mouse" : nil
        guard let family, ["wave.3.right", "computermouse.fill", "keyboard", "magictrackpad"].contains(record.symbol) else { return nil }
        return family + ":" + name
    }
    static func retainingIdentity(of record: OrbitBatteryDevice, known: [OrbitBatteryDevice]) -> OrbitBatteryDevice {
        let exact = known.first { $0.id == record.id }
        let matches = known.filter { ($0.aliases ?? []).contains(record.id) }
        guard let previous = exact ?? (matches.count == 1 ? matches.first : nil) else { return record }
        guard exact != nil || previous.id.hasPrefix("bluetooth:") else { return record }
        var result = record
        result.id = previous.id
        result.aliases = Array(Set([record.id] + (record.aliases ?? []) + (previous.aliases ?? []))
            .subtracting([result.id])).sorted().prefix(256).map { $0 }
        if record.id.hasPrefix("nearby:"), previous.id.hasPrefix("bluetooth:") {
            result.name = previous.name; result.symbol = previous.symbol
        }
        return result
    }
    static func discoveryCandidates(_ records: [NearbyBatteryCandidate], lastSeen: [String: Date], tracked: Set<String>, combine: Bool, at date: Date) -> [NearbyBatteryCandidate] {
        let fresh = records.filter { date.timeIntervalSince(lastSeen[$0.id] ?? .distantPast) <= 90 }
        let groups = Dictionary(grouping: fresh) { combine ? phoneKey(name: $0.name) ?? $0.id : $0.id }
        return groups.values.compactMap { group in
            group.sorted { lhs, rhs in
                if tracked.contains(lhs.id) != tracked.contains(rhs.id) { return tracked.contains(lhs.id) }
                if lastSeen[lhs.id] != lastSeen[rhs.id] { return (lastSeen[lhs.id] ?? .distantPast) > (lastSeen[rhs.id] ?? .distantPast) }
                return lhs.id < rhs.id
            }.first
        }.sorted { $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name }
    }
    static func isPhoneInventoryID(_ id: String) -> Bool {
        ["phone:", "mobile:", "nearby:"].contains { id.hasPrefix($0) }
    }
    static func menuRows(_ rows: [BatteryMenuDevice], combine: Bool, at date: Date) -> [BatteryMenuDevice] {
        let records = rows.map { row in
            OrbitBatteryDevice(id: row.id, name: row.name, symbol: row.symbol, level: row.level,
                charging: false, connected: true, observedAt: date, detail: row.detail)
        }
        return reconcile(records, combine: combine, at: date).map {
            BatteryMenuDevice(id: $0.id, name: $0.name, symbol: $0.symbol, detail: $0.detail, level: $0.level)
        }
    }
    private static func rank(_ id: String) -> Int { id.hasPrefix("phone:") ? 4 : (id.hasPrefix("mobile:") || id.hasPrefix("bluetooth:")) ? 3 : id.hasPrefix("nearby:") ? 2 : 1 }
}
