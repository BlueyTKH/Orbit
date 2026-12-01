"""Layout source guards and boundary coverage for Orbit's polish release."""
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
class OrbitPolishChecks(unittest.TestCase):
    def test_real_accessory_canvas_is_reserved_in_both_layout_owners(self):
        model = (ROOT / 'DynamicIsland/models/BatteryStatusViewModel.swift').read_text()
        preflight = model.split('if accessoryEvent != nil || airPodsReading != nil {', 1)[1]
        self.assertLess(preflight.index('notchflowPrepareBatteryPreview'), preflight.index('activeAccessoryConnection = accessoryEvent'))
        view = (ROOT / 'DynamicIsland/ContentView.swift').read_text()
        app = (ROOT / 'DynamicIsland/DynamicIslandApp.swift').read_text()
        self.assertIn('batteryModel.previewCanvasActive || batteryModel.accessoryCanvasActive', view)
        self.assertEqual(app.count('previewCanvasActive || BatteryStatusViewModel.shared.accessoryCanvasActive'), 2)
        self.assertIn('$accessoryCanvasActive.removeDuplicates()', app)
        view_inline = view.split('let inlineSneakPeekActive =', 1)[1].split('if inlineSneakPeekActive', 1)[0]
        app_inline = app.split('let isInlineSneakPeekActive =', 1)[1].split('if isInlineSneakPeekActive', 1)[0]
        self.assertIn('!(isBatteryHUDVisibleOnCurrentScreen && batteryModel.hasAccessoryHUD)', view_inline)
        self.assertIn('&& BatteryStatusViewModel.shared.hasAccessoryHUD)', app_inline)

    def test_physical_music_priority_does_not_read_island_toast_state(self):
        source = (ROOT / 'DynamicIsland/ContentView.swift').read_text()
        resolver = source.split('private func resolveMusicSecondaryLiveActivity(', 1)[1].split('\n    private func ', 1)[0]
        self.assertNotIn('islandFocusToastVisible', resolver)
        self.assertIn('doNotDisturbManager.isDoNotDisturbActive', resolver)

    def test_closing_one_panel_preserves_other_panels_tab(self):
        source = (ROOT / 'DynamicIsland/models/DynamicIslandViewModel.swift').read_text()
        close = source.split('    func close() {', 1)[1].split('    func closeForLockScreen()', 1)[0]
        self.assertLess(close.index('hasOpenNotchPanel'), close.index('coordinator.currentView ='))

    def test_clipboard_pages_preserve_odd_counts(self):
        for count in range(101):
            items = list(range(count))
            pages = [items[start:start + 4] for start in range(0, count, 4)]
            self.assertEqual([item for page in pages for item in page], items)
            self.assertTrue(all(len(page) == 4 for page in pages[:-1]))
        source = (ROOT / 'DynamicIsland/components/Notch/NotchClipboardView.swift').read_text()
        self.assertIn('ForEach(visibleItems)', source)
        self.assertIn('dropFirst(currentPage * pageSize).prefix(pageSize)', source)
    def test_widget_colour_modes_preserve_unavailable_and_monochrome(self):
        source = (ROOT / 'OrbitShared/OrbitBatterySnapshot.swift').read_text()
        self.assertIn('renderingMode == .fullColor', source)
        self.assertIn('device.usableLevel(at: entry.date)', source)
        self.assertIn('if level < 20 { return .red }', source)
        self.assertIn('device12Colour', source)
if __name__ == '__main__': unittest.main()
