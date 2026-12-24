import AppKit
import ImageIO
import NewsKit
import SwiftUI

/// Loads article pictures for the main window. Pictures are kept in memory only: the session is
/// `URLSession.newsKit` (ephemeral, no URLCache), so the app never writes images to disk.
@MainActor
final class ImageLoader {
    static let shared = ImageLoader()

    /// Pictures are decoded at most this many pixels on the longer side, the width asked of image hosts for the
    /// lead story, so a full-size original from a host that can't resize takes no more memory than that.
    nonisolated static let maxPixelSize = 1600

    private let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 300
        // Decoded pictures, about 70 cards' worth; the oldest go first.
        cache.totalCostLimit = 100 * 1024 * 1024
        return cache
    }()
    private var inFlight: [URL: Task<Picture?, Never>] = [:]
    private var tones: [URL: PhotoTone] = [:]

    func cachedImage(for url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    /// The picture at `url`, downloading it once even when several views ask at the same time.
    func image(for url: URL) async -> NSImage? {
        if let image = cachedImage(for: url) { return image }
        let task = inFlight[url] ?? Task { await Self.download(url) }
        inFlight[url] = task
        let picture = await task.value
        inFlight[url] = nil
        if let image = cachedImage(for: url) { return image }
        let image: NSImage?
        switch picture {
        case let .original(data, _): image = NSImage(data: data)
        case let .shrunk(shrunk): image = NSImage(cgImage: shrunk, size: NSSize(width: shrunk.width, height: shrunk.height))
        case nil: image = nil
        }
        if let image, let picture {
            cache.setObject(image, forKey: url as NSURL, cost: picture.decodedBytes)
        }
        return image
    }

    func cachedTone(for url: URL) -> PhotoTone? {
        tones[url]
    }

    /// The color of the picture at `url`, downloading it if need be.
    func tone(for url: URL) async -> PhotoTone? {
        if let tone = tones[url] { return tone }
        guard let bitmap = await image(for: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let tone = PhotoTone(of: bitmap)
        tones[url] = tone
        return tone
    }

    /// A downloaded picture: the file as it came, which decodes when drawn, or a copy shrunk to `maxPixelSize`.
    private enum Picture: Sendable {
        case original(Data, pixels: Int)
        case shrunk(CGImage)

        /// Memory the picture takes once drawn.
        var decodedBytes: Int {
            switch self {
            case let .original(_, pixels): pixels * 4
            case let .shrunk(image): image.bytesPerRow * image.height
            }
        }
    }

    /// Downloads a picture away from the main thread and shrinks one larger than `maxPixelSize` there.
    @concurrent
    private nonisolated static func download(_ url: URL) async -> Picture? {
        guard url.isWebAddress, let (data, _) = try? await URLSession.newsKit.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        if max(width, height) <= maxPixelSize {
            return .original(data, pixels: width * height)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(Picture.shrunk)
    }
}

/// A remote picture, cropped to fill its frame. The placeholder shows until the picture arrives,
/// then the picture fades in over it; pictures already in memory appear without a flash.
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: NSImage?

    init(url: URL?, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.placeholder = placeholder
        _image = State(initialValue: url.flatMap { ImageLoader.shared.cachedImage(for: $0) })
    }

    var body: some View {
        Color.clear
            .overlay { placeholder() }
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        // Cuts off the thin white border some outlets' pictures come with.
                        .scaleEffect(1.04)
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: url) {
                guard image == nil, let url else { return }
                let loaded = await ImageLoader.shared.image(for: url)
                withAnimation(.easeOut(duration: 0.4)) {
                    image = loaded
                }
            }
    }
}
