// Renders SVG files with macOS's own SVG engine (CoreSVG, through NSImage).
//   render <in.svg> <out.png> <width> <height>      one PNG
//   render --bbox <width> <height> <files…>          prints "file x0 y0 x1 y1" of each file's painted pixels, or "file -"
import AppKit

func bitmap(_ path: String, _ w: Int, _ h: Int) -> NSBitmapImageRep? {
    guard let img = NSImage(contentsOfFile: path),
          let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)
    else { return nil }
    rep.size = NSSize(width: w, height: h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let a = CommandLine.arguments
if a[1] == "--bbox" {
    let w = Int(a[2])!, h = Int(a[3])!
    for path in a[4...] {
        guard let rep = bitmap(path, w, h), let data = rep.bitmapData else { print(path, "-"); continue }
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w where data[(y * w + x) * 4 + 3] > 8 {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        } }
        print(path, x1 < 0 ? "-" : "\(x0) \(y0) \(x1 + 1) \(y1 + 1)")
    }
} else {
    let rep = bitmap(a[1], Int(a[3])!, Int(a[4])!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
}
