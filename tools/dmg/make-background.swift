// Draws the background of the disk image's window: a title, an arrow from where Finder shows TechNews to where it
// shows Applications, and a card on what to do after installing, in Chinese and English.
// Writes background.png and background@2x.png into the given folder (scripts/package.sh combines them):
//
//     swift tools/dmg/make-background.swift <folder>
//
// The positions must match the Finder layout in scripts/package.sh.
import AppKit

let size = NSSize(width: 640, height: 440)
let appCenter = NSPoint(x: 160, y: 196)
let applicationsCenter = NSPoint(x: 480, y: 196)

let ink = NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1)
let secondary = NSColor(srgbRed: 0.431, green: 0.431, blue: 0.451, alpha: 1)
let accent = NSColor(srgbRed: 0.294, green: 0.357, blue: 0.941, alpha: 1)

/// Draws `text` with its top at `y`, centered on `centerX` or starting at `x`.
func draw(_ text: String, font: NSFont, color: NSColor, x: CGFloat? = nil, centerX: CGFloat? = nil, y: CGFloat) {
    let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    let width = string.size().width
    string.draw(at: NSPoint(x: x ?? (centerX! - width / 2), y: y))
}

let background = NSImage(size: size, flipped: true) { bounds in
    NSGradient(starting: NSColor(srgbRed: 0.988, green: 0.988, blue: 0.996, alpha: 1),
               ending: NSColor(srgbRed: 0.929, green: 0.937, blue: 0.961, alpha: 1))!
        .draw(in: bounds, angle: 90)

    draw("把 TechNews 拖到「应用程序」", font: .systemFont(ofSize: 18, weight: .semibold), color: ink,
         centerX: size.width / 2, y: 30)
    draw("Drag TechNews into the Applications folder", font: .systemFont(ofSize: 13), color: secondary,
         centerX: size.width / 2, y: 58)

    // The arrow between the two icons.
    let arrow = NSBezierPath()
    let startX = appCenter.x + 96, endX = applicationsCenter.x - 96, y = appCenter.y
    arrow.move(to: NSPoint(x: startX, y: y))
    arrow.line(to: NSPoint(x: endX, y: y))
    arrow.move(to: NSPoint(x: endX - 16, y: y - 16))
    arrow.line(to: NSPoint(x: endX, y: y))
    arrow.line(to: NSPoint(x: endX - 16, y: y + 16))
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(srgbRed: 0.722, green: 0.741, blue: 0.796, alpha: 1).setStroke()
    arrow.stroke()

    // What to do next.
    let card = NSRect(x: 40, y: 312, width: 560, height: 104)
    let cardPath = NSBezierPath(roundedRect: card, xRadius: 14, yRadius: 14)
    NSColor.white.withAlphaComponent(0.9).setFill()
    cardPath.fill()
    NSColor.black.withAlphaComponent(0.07).setStroke()
    cardPath.lineWidth = 1
    cardPath.stroke()
    let steps = [
        ("第一次打开时如果被拦下：系统设置 › 隐私与安全性 › 仍要打开",
         "If macOS stops it the first time: System Settings › Privacy & Security › Open Anyway"),
        ("添加小组件：右键点按桌面 › 编辑小组件… › 搜索 TechNews",
         "Add the widget: right-click the desktop › Edit Widgets… › search for TechNews"),
    ]
    for (index, step) in steps.enumerated() {
        let top = card.minY + 16 + CGFloat(index) * 44
        let badge = NSRect(x: card.minX + 18, y: top + 1, width: 20, height: 20)
        accent.setFill()
        NSBezierPath(ovalIn: badge).fill()
        draw("\(index + 1)", font: .systemFont(ofSize: 12, weight: .bold), color: .white, centerX: badge.midX, y: top + 3)
        draw(step.0, font: .systemFont(ofSize: 12.5, weight: .medium), color: ink, x: badge.maxX + 12, y: top)
        draw(step.1, font: .systemFont(ofSize: 11), color: secondary, x: badge.maxX + 12, y: top + 18)
    }
    return true
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
                               pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                               bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    background.draw(in: NSRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try! rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
