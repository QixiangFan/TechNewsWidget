import CoreGraphics
import Testing
@testable import NewsKit

/// An image whose left `share` has one color and the rest another.
private func image(_ left: CGColor, _ right: CGColor, share: Double = 1) -> CGImage {
    let context = CGContext(data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(right)
    context.fill(CGRect(x: 0, y: 0, width: 100, height: 60))
    context.setFillColor(left)
    context.fill(CGRect(x: 0, y: 0, width: 100 * share, height: 60))
    return context.makeImage()!
}

private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> CGColor {
    CGColor(red: red, green: green, blue: blue, alpha: 1)
}

@Suite struct PhotoToneTests {
    @Test func findsTheHueOfAPlainColor() {
        let tone = PhotoTone(of: image(rgb(0.2, 0.4, 0.8), rgb(0, 0, 0)))
        #expect(abs(tone.hue - 0.611) < 0.02)
        #expect(abs(tone.saturation - 0.75) < 0.1)
    }

    /// Averaging 0.98 and 0.02 as numbers would give cyan.
    @Test func redsOnBothSidesOfTheScaleStayRed() {
        for color in [rgb(0.9, 0.1, 0.15), rgb(0.9, 0.15, 0.1)] {
            let hue = PhotoTone(of: image(color, color)).hue
            #expect(min(hue, 1 - hue) < 0.03)
        }
    }

    @Test func aGrayPhotoIsNeutral() {
        let tone = PhotoTone(of: image(rgb(0.8, 0.8, 0.8), rgb(0.1, 0.1, 0.1), share: 0.5))
        #expect(tone.hue == PhotoTone.neutral.hue)
        #expect(tone.saturation == PhotoTone.neutral.saturation)
    }

    @Test func measuresHowBrightThePhotoIs() {
        #expect(PhotoTone(of: image(rgb(1, 1, 1), rgb(1, 1, 1))).brightness > 0.98)
        #expect(PhotoTone(of: image(rgb(0, 0, 0), rgb(0, 0, 0))).brightness < 0.02)
        #expect(abs(PhotoTone(of: image(rgb(1, 1, 1), rgb(0, 0, 0), share: 0.5)).brightness - 0.5) < 0.05)
    }

    @Test func theLargestColorWins() {
        let tone = PhotoTone(of: image(rgb(0.1, 0.6, 0.2), rgb(0.7, 0.1, 0.1), share: 0.75))
        #expect(abs(tone.hue - 0.367) < 0.04)
    }
}
