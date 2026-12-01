#!/usr/bin/env python3
"""Render the actual production island and check rounded-edge foreground loss.
Run on macOS: python3 scripts/qa/check_compact_island.py [output-directory]
Does not launch Orbit or touch preferences, timers or user data.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[2]
qa = root / "scripts/qa"
output = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else root / ".build/diagnostics/compact-island"
output.mkdir(parents=True, exist_ok=True)
source = (root / "DynamicIsland/ContentView.swift").read_text()
view = "struct CompactIslandView: View" + source.split("struct CompactIslandView: View", 1)[1]
with tempfile.TemporaryDirectory(prefix="orbit-island-qa-") as temporary:
    temp = Path(temporary)
    swift = temp / "render.swift"
    swift.write_text("import SwiftUI\nimport AppKit\n" + view + "\n" + (qa / "compact-island-fixtures.swift").read_text())
    subprocess.run(["swiftc", "-parse-as-library", str(swift), "-o", str(temp / "render")], check=True)
    subprocess.run([str(temp / "render"), str(output)], check=True)
    subprocess.run(["swift", str(qa / "check-island-clipping.swift"), str(output)], check=True)
