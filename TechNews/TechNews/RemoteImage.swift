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
    private var inFlight: [URL: Task<CGImage?, Never>] = [:]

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
        guard let picture else { return nil }
        if let image = cachedImage(for: url) { return image }
        let image = NSImage(cgImage: picture, size: NSSize(width: picture.width, height: picture.height))
        cache.setObject(image, forKey: url as NSURL, cost: picture.bytesPerRow * picture.height)
        return image
    }

    /// Downloads and decodes a picture away from the main thread, so scrolling doesn't wait for it.
    @concurrent
    private nonisolated static func download(_ url: URL) async -> CGImage? {
        guard url.isWebAddress, let (data, _) = try? await URLSession.newsKit.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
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
