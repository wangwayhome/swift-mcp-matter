import AppKit
import CoreGraphics

// Render the five-node mark at each scale without fonts or downloaded assets.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
}

func draw(size: Int) -> Data {
    let gc = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                       space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 1024
    gc.scaleBy(x: scale, y: scale)
    let bounds = CGRect(x: 96, y: 96, width: 832, height: 832)
    let card = CGPath(roundedRect: bounds, cornerWidth: 188, cornerHeight: 188, transform: nil)
    gc.saveGState()
    gc.setShadow(offset: .init(width: 0, height: -12 * scale), blur: 28 * scale, color: color(4, 24, 50, 0.27))
    gc.setFillColor(color(23, 60, 120))
    gc.addPath(card)
    gc.fillPath()
    gc.restoreGState()
    gc.addPath(card)
    gc.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [color(19, 191, 178), color(12, 108, 157),
            color(42, 49, 125)] as CFArray, locations: [0, 0.54, 1])!
    gc.drawLinearGradient(gradient, start: .init(x: 230, y: 955), end: .init(x: 738, y: 58),
                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    gc.addPath(card)
    gc.setStrokeColor(color(255, 255, 255, 0.25))
    gc.setLineWidth(10)
    gc.strokePath()
    let small = size <= 32
    let radius: CGFloat = small ? 70 : 60
    let nodes = [CGPoint(x: 266, y: 310), .init(x: 266, y: 690), .init(x: 512, y: 454),
                 .init(x: 758, y: 690), .init(x: 758, y: 310)]
    gc.setLineCap(.round)
    gc.setLineJoin(.round)
    gc.setShadow(offset: .init(width: 0, height: -8 * scale), blur: 15 * scale, color: color(0, 20, 56, 0.2))
    gc.setStrokeColor(color(236, 253, 255))
    gc.setLineWidth(small ? 76 : 58)
    gc.addLines(between: nodes)
    gc.strokePath()
    for (index, point) in nodes.enumerated() {
        let r = index == 2 ? radius + 19 : radius
        let circle = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
        gc.setFillColor(index == 2 ? color(108, 247, 202) : color(242, 255, 255))
        gc.fillEllipse(in: circle)
        if !small && (index == 1 || index == 3) {
            gc.setFillColor(color(13, 116, 158))
            gc.fillEllipse(in: circle.insetBy(dx: 34, dy: 34))
        }
    }
    return NSBitmapImageRep(cgImage: gc.makeImage()!).representation(using: .png, properties: [:])!
}

for side in [16, 32, 128, 256, 512] {
    for multiplier in 1...2 {
        let suffix = multiplier == 1 ? "" : "@2x"
        let file = output.appendingPathComponent("icon_\(side)x\(side)\(suffix).png")
        try draw(size: side * multiplier).write(to: file)
    }
}
