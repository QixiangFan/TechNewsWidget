import CoreGraphics
import Foundation

/// The main hue of a photo and how strong it is, from which the Color look mixes the background the photo fades into.
public struct PhotoTone: Hashable, Sendable {
    /// 0–1 around the color wheel, red at either end.
    public let hue: Double
    /// 0 for a gray photo.
    public let saturation: Double

    /// 0 for a black photo, 1 for a white one. Text on a bright photo needs more shade behind it.
    public let brightness: Double

    /// A quiet slate, for black-and-white photos and stories without one.
    public static let neutral = PhotoTone(hue: 0.6, saturation: 0.2)

    public init(hue: Double, saturation: Double, brightness: Double = 0) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    /// Sorts the pixels of a tiny copy of `image` into twelve hues, the vivid and bright ones counting for more, and
    /// averages the strongest one.
    public init(of image: CGImage) {
        let side = 32, hueCount = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else {
            self = .neutral
            return
        }
        /// Hues are averaged as points on a circle, since red lies at both ends of the scale.
        var bins = [(weight: Double, x: Double, y: Double, saturation: Double)](repeating: (0, 0, 0, 0), count: hueCount)
        var total = 0.0
        for start in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[start]) / 255, green = Double(pixels[start + 1]) / 255, blue = Double(pixels[start + 2]) / 255
            let brightness = max(red, green, blue), range = brightness - min(red, green, blue)
            total += 0.21 * red + 0.72 * green + 0.07 * blue
            guard range > 0 else { continue }
            let sixth = switch brightness {
            case red: (green - blue) / range
            case green: (blue - red) / range + 2
            default: (red - green) / range + 4
            }
            let hue = (sixth / 6 + 1).truncatingRemainder(dividingBy: 1)
            let saturation = range / brightness
            let weight = saturation * brightness
            let bin = min(hueCount - 1, Int(hue * Double(hueCount)))
            bins[bin].weight += weight
            bins[bin].x += weight * cos(hue * 2 * .pi)
            bins[bin].y += weight * sin(hue * 2 * .pi)
            bins[bin].saturation += weight * saturation
        }
        brightness = total / Double(side * side)
        // Less than this is the tint of a gray photo rather than a color in it.
        guard let strongest = bins.max(by: { $0.weight < $1.weight }), strongest.weight > 8 else {
            hue = Self.neutral.hue
            saturation = Self.neutral.saturation
            return
        }
        hue = (atan2(strongest.y, strongest.x) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        saturation = strongest.saturation / strongest.weight
    }
}
