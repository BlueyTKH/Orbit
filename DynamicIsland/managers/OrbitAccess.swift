import AppKit
import CryptoKit
import SwiftUI

enum OrbitEntitlement: Equatable {
    case preview, lifetime, available, trial(Date), expired

    static let duration: TimeInterval = 7 * 86400
    static func resolve(configured: Bool, unlocked: Bool, start: Date?, now: Date) -> Self {
        if unlocked { return .lifetime }
        guard configured else { return .preview }
        guard let start else { return .available }
        let end = start.addingTimeInterval(duration)
        return now >= start && now < end ? .trial(end) : .expired
    }

    static func valid(_ code: String, key: Data) -> Bool {
        let fields = code.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0] == "orbit1", fields[1].count == 64,
              fields[1].allSatisfy({ $0.isHexDigit }),
              let signature = Data(base64Encoded: String(fields[2])),
              let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: key) else { return false }
        return verifier.isValidSignature(signature, for: Data("orbit1.\(fields[1])".utf8))
    }

    var allowed: Bool { self != .expired && self != .available }
    var label: String {
        switch self {
        case .preview: return "Free preview"
        case .lifetime: return "Lifetime"
        case .available: return "7 days free"
        case .trial(let date): return "Trial until " + date.formatted(date: .abbreviated, time: .shortened)
        case .expired: return "Trial ended"
        }
    }
}

@MainActor
final class OrbitAccess: ObservableObject {
    static let shared = OrbitAccess()
    @Published private(set) var state: OrbitEntitlement = .preview
    private var window: NSWindow?
    private var resume: (() -> Void)?
    private var expiration: Timer?
    private let defaults = UserDefaults.standard
    private let started = "orbit.access.start.v1"
    private let receipt = "orbit.access.receipt.v1"
    private let owner = Bundle.main.object(forInfoDictionaryKey: "OrbitPrivateLifetime") as? Bool == true
    private let key = Data(base64Encoded: Bundle.main.object(forInfoDictionaryKey: "OrbitLicenseKey") as? String ?? "") ?? Data()
    private var checkout: URL? {
        guard key.count == 32, let raw = Bundle.main.object(forInfoDictionaryKey: "OrbitCheckout") as? String,
              let url = URL(string: raw), url.scheme == "https", url.host == "buy.stripe.com",
              url.user == nil, url.password == nil, url.path.count > 2, !url.path.hasPrefix("/test_") else { return nil }
        return url
    }
    var allowed: Bool { state.allowed }
    var label: String { state.label }

    func begin(_ launch: @escaping () -> Void) {
        resume = launch
        refresh()
        if allowed { proceed() } else { present() }
    }

    private func refresh() {
        let valid = OrbitEntitlement.valid(defaults.string(forKey: receipt) ?? "", key: key)
        state = .resolve(configured: checkout != nil, unlocked: owner || valid,
                         start: defaults.object(forKey: started) as? Date, now: Date())
        expiration?.invalidate()
        if case .trial(let end) = state {
            let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    self?.refresh()
                    // Use normal shutdown to release OS integrations and preserve saved data.
                    if self?.state == .expired { NSApp.terminate(nil) }
                }
            }
            expiration = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func startTrial() {
        guard state == .available, checkout != nil, defaults.object(forKey: started) == nil else { return }
        defaults.set(Date(), forKey: started)
        refresh()
        proceed()
    }

    func restore(_ input: String) -> Bool {
        let code = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OrbitEntitlement.valid(code, key: key) else { return false }
        defaults.set(code, forKey: receipt)
        refresh()
        proceed()
        return true
    }

    func purchase() -> Bool {
        guard let checkout, state != .lifetime else { return false }
        return NSWorkspace.shared.open(checkout)
    }

    func proceed() {
        guard allowed else { return }
        window?.orderOut(nil)
        window = nil
        let launch = resume
        resume = nil
        if let launch {
            NSApp.setActivationPolicy(.accessory)
            launch()
        }
    }

    func present() {
        refresh()
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 416, height: 590),
                                 styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            panel.title = "Orbit access"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.isReleasedWhenClosed = false
            panel.isRestorable = false
            panel.contentView = NSHostingView(rootView: OrbitAccessView(access: self))
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
