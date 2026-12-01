import Foundation
import AppKit
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
var checked = 0
for rawURL in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys:nil) where rawURL.lastPathComponent.hasPrefix("island-") && rawURL.lastPathComponent.hasSuffix("-raw.png") {
 let clippedURL = folder.appendingPathComponent(rawURL.lastPathComponent.replacingOccurrences(of:"-raw.png",with:"-clipped.png"))
 let a = NSBitmapImageRep(data:try Data(contentsOf:rawURL))!
 let b = NSBitmapImageRep(data:try Data(contentsOf:clippedURL))!
 var lost = 0
 for y in 0..<a.pixelsHigh { for x in 0..<a.pixelsWide {
  let ca = a.colorAt(x:x,y:y)!.usingColorSpace(.deviceRGB)!
  let cb = b.colorAt(x:x,y:y)!.usingColorSpace(.deviceRGB)!
  let foreground = ca.alphaComponent > 0.9 && max(ca.redComponent,ca.greenComponent,ca.blueComponent) > 0.3
  if foreground && cb.alphaComponent < 0.9 { lost += 1 }
 }}
 assert(lost == 0, "Clipped foreground in \(rawURL.lastPathComponent): \(lost)")
 assert(a.pixelsHigh == (rawURL.lastPathComponent.contains("wide-") ? 68 : 50))
 checked += 1
}
assert(checked == 13)
print("Thirteen raw/clipped compact island comparisons passed; zero foreground pixels lost")
