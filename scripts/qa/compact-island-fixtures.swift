@main struct Render {
 @MainActor static func main() throws {
  let out = URL(fileURLWithPath: CommandLine.arguments[1])
  let cases: [(String, CompactIslandView)] = [
   ("music-details", .init(symbol: "music.note", title: "A long song title · Artist", visualizer: AnyView(Image(systemName: "waveform").frame(width:48,height:12)), width: 280)),
   ("timer-ring", .init(symbol: "timer", title: "", trailing: "24:54", tint: .green, ringProgress: 0.4, width: 134)),
   ("paired-timer", .init(symbol: "timer", title: "", trailing: "24:54", tint: .green, progress: 0.4, visualizer: AnyView(Image(systemName: "waveform").frame(width:32,height:12)), width:174)),
   ("wide-volume", .init(symbol: "speaker.wave.2.fill", title: "Volume", trailing: "55%", progress: 0.55, wideProgress: true, width: 220, height: 34)),
   ("wide-brightness", .init(symbol: "sun.max.fill", title: "Brightness", trailing: "100%", progress: 1, wideProgress: true, width: 220, height: 34)),
   ("idle", .init(symbol: "", title: "", width: 96)),
   ("music", .init(symbol: "", title: "", artwork: NSImage(systemSymbolName: "music.note", accessibilityDescription: nil), visualizer: AnyView(HStack(spacing: 2) { ForEach(0..<5) { i in Capsule().frame(width: 2, height: CGFloat(4 + i * 2)) } }.foregroundStyle(.blue).frame(width: 24, height: 12)), width: 148)),
   ("timer", .init(symbol: "timer", title: "", trailing: "24:54", tint: .green, progress: 0.4, width: 134)),
   ("long-timer", .init(symbol: "timer", title: "", trailing: "100:00:00", tint: .green, progress: 0.4, width: 174)),
   ("caps", .init(symbol: "capslock.fill", title: "Caps Lock", tint: .green, width: 120)),
   ("recording", .init(symbol: "record.circle", title: "", trailing: "123:45:00", tint: .red, width: 174)),
   ("download", .init(symbol: "arrow.down.circle", title: "Downloading", tint: .blue, width: 168)),
   ("long-label", .init(symbol: "calendar", title: "A very long reminder that must truncate", width: 180))
  ]
  for (name,view) in cases {
   for clipped in [false,true] {
    let content = view.background(.black)
    let image = ImageRenderer(content: content.clipShape(RoundedRectangle(cornerRadius: clipped ? view.height / 2 : 0)))
    image.scale = 2
    guard let ns = image.nsImage, let tiff = ns.tiffRepresentation, let rep = NSBitmapImageRep(data:tiff), let png = rep.representation(using:.png,properties:[:]) else { fatalError("Render failed") }
    try png.write(to:out.appendingPathComponent("island-\(name)-\(clipped ? "clipped" : "raw").png"))
   }
  }
  print("Rendered thirteen compact island states in raw and clipped forms")
 }
}
