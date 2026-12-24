import SwiftUI

struct OrbitGlassBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if !solid {
                RadialGradient(colors: [.cyan.opacity(0.38), .clear], center: .topLeading, startRadius: 0, endRadius: 340)
                RadialGradient(colors: [.indigo.opacity(0.42), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 380)
            }
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}

struct OrbitGlassButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 16).frame(minHeight: 40)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [Color(red: 0.04, green: 0.38, blue: 0.65), .indigo],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: .capsule)
            .overlay { Capsule().strokeBorder(.white.opacity(0.36), lineWidth: 1) }
            .brightness(configuration.isPressed ? -0.15 : 0)
            .scaleEffect(configuration.isPressed && !reduce ? 0.965 : 1)
            .animation(reduce ? nil : .smooth(duration: 0.14), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

struct OrbitSetupCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        ViewThatFits(in: .vertical) {
            card
            ScrollView { card }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { OrbitGlassBackground() }
    }

    private var card: some View {
        VStack(spacing: 19) {
            ZStack {
                ForEach([-26.0, 26.0], id: \.self) { angle in
                    Ellipse().stroke(.primary.opacity(0.16), lineWidth: 1)
                        .frame(width: 142, height: 54).rotationEffect(.degrees(angle))
                }
                Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 74, height: 74)
            }.frame(height: 88).accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(title).font(.system(size: 27, weight: .bold, design: .rounded)).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.body).foregroundStyle(.secondary).lineSpacing(3)
            }.multilineTextAlignment(.center)
            content()
        }
        .padding(24).frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.35)) }
        .padding(22).padding(.top, 14).fixedSize(horizontal: false, vertical: true)
    }
}

struct OrbitAccessView: View {
    @ObservedObject var access: OrbitAccess
    @State private var code = ""
    @State private var restoring = false
    @State private var error = ""
    var body: some View {
        OrbitOffer(state: access.state, restoring: $restoring, code: $code, error: error,
                   start: access.startTrial, buy: {
            error = access.purchase() ? "" : "Couldn’t open Stripe. Try again."
        }, restore: {
            if !access.restore(code) { error = "Check the complete Orbit lifetime code and try again." }
        }, close: { if access.allowed { access.proceed() } else { NSApp.terminate(nil) } })
    }
}

struct OrbitOffer: View {
    let state: OrbitEntitlement
    @Binding var restoring: Bool
    @Binding var code: String
    let error: String
    let start, buy, restore, close: () -> Void

    private var subtitle: String {
        switch state {
        case .lifetime: return "Orbit is unlocked. No renewal or subscription."
        case .preview: return "Purchases are unavailable in this preview. Your seven-day trial hasn’t started."
        case .available: return "No card required. After seven days, unlock Orbit for S$1.99 once. No automatic charges."
        case .expired: return "Your settings are saved. Unlock Orbit once to continue, or restore a previous purchase."
        case .trial: return "Orbit closes when your trial ends. Unlock once to keep using it. No automatic charges."
        }
    }

    var body: some View {
        OrbitSetupCard(title: restoring ? "Restore access" : state.label,
                       subtitle: restoring ? "Paste the lifetime code from your Orbit payment confirmation." : subtitle) {
            if restoring {
                SecureField("Orbit lifetime code", text: $code).textFieldStyle(.roundedBorder)
                Button("Verify code", action: restore).buttonStyle(OrbitGlassButton())
                Button("Back") { restoring = false; code = "" }.buttonStyle(.plain)
            } else if state != .preview && state != .lifetime {
                if state == .available {
                    Button("Start my 7 days", action: start).buttonStyle(OrbitGlassButton())
                }
                Button("Lifetime · S$1.99", action: buy).buttonStyle(OrbitGlassButton())
                Button("Restore purchase") { restoring = true }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
            }
            if !error.isEmpty { Text(error).font(.callout).multilineTextAlignment(.center) }
            Button(state.allowed ? "Done" : "Quit Orbit", action: close).buttonStyle(.plain)
        }
    }
}
