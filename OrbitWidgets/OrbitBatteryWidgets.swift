import SwiftUI
import WidgetKit
import AppIntents

@main struct OrbitBatteryWidgets: Widget {
    let kind = OrbitBatteryStore.widgetKind
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: OrbitBatteryConfiguration.self, provider: OrbitBatteryProvider()) { entry in
            OrbitBatteryWidgetView(entry: entry)
        }
        .configurationDisplayName("Orbit Batteries")
        .description("Mac, trusted iPhone/iPad and connected accessories. Pick devices or keep the lowest battery in view.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}
