//
//  BSTextImageLoader.swift
//  BSText
//
//  Decoupled image decoding & async loading protocol with zero third-party dependencies.
//

import UIKit
import ImageIO
import os.lock

/// Handle returned by `BSTextImageLoader` so in-flight loads can be cancelled on cell reuse.
public protocol BSTextImageLoadCancellable: AnyObject, Sendable {
    func cancel()
}

private final class URLSessionLoadTask: BSTextImageLoadCancellable, @unchecked Sendable {
    private let task: URLSessionDataTask
    init(_ task: URLSessionDataTask) {
        self.task = task
    }
    func cancel() {
        task.cancel()
    }
}

/// Result delivered by a `BSTextImageLoader` implementation.
public struct BSTextLoadedImage: @unchecked Sendable {
    public let image: UIImage
    public let isAnimated: Bool
    public let rawData: Data?

    public init(image: UIImage, isAnimated: Bool = false, rawData: Data? = nil) {
        self.image = image
        self.isAnimated = isAnimated
        self.rawData = rawData
    }
}

/// Protocol for plugging in external image loaders/decoders (e.g. Kingfisher, SDWebImage, YYImage).
public protocol BSTextImageLoader: AnyObject, Sendable {
    /// Decodes image data into a displayable `UIImage` (static or animated).
    func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage?

    /// Returns whether an existing `UIImage` represents multi-frame animated content.
    func isAnimatedImage(_ image: UIImage) -> Bool

    /// Creates an image view suitable for displaying the image (animated or static).
    @MainActor
    func makeImageView(for image: UIImage) -> UIImageView

    /// Asynchronously fetches a remote image. Completion may be called on any thread;
    /// BSText will hop to the main thread before updating UI.
    @discardableResult
    func loadImage(
        from url: URL,
        scale: CGFloat,
        completion: @escaping @Sendable (Result<BSTextLoadedImage, Error>) -> Void
    ) -> BSTextImageLoadCancellable?
}

public extension BSTextImageLoader {
    func isAnimatedImage(_ image: UIImage) -> Bool {
        return (image.images?.count ?? 0) > 1
    }

    @MainActor
    func makeImageView(for image: UIImage) -> UIImageView {
        let view = UIImageView(image: image)
        if isAnimatedImage(image) {
            view.startAnimating()
        }
        return view
    }
}

/// Default zero-dependency image loader backed by ImageIO, URLSession, and a bounded NSCache.
public final class BSTextDefaultImageLoader: BSTextImageLoader, @unchecked Sendable {
    public static let shared = BSTextDefaultImageLoader()

    private let configLock = NSLock()
    private var _maxAnimatedFrames: Int = 60

    /// Upper bound on decoded animation frames per image to avoid excessive memory growth.
    public var maxAnimatedFrames: Int {
        get {
            configLock.lock()
            let value = _maxAnimatedFrames
            configLock.unlock()
            return value
        }
        set {
            configLock.lock()
            _maxAnimatedFrames = newValue
            configLock.unlock()
        }
    }

    private let cache = NSCache<NSURL, UIImage>()
    private let session: URLSession

    public init(
        session: URLSession = .shared,
        memoryCostLimit: Int = 32 * 1024 * 1024,
        countLimit: Int = 200
    ) {
        self.session = session
        self.cache.totalCostLimit = memoryCostLimit
        self.cache.countLimit = countLimit
    }

    public func clearMemoryCache() {
        cache.removeAllObjects()
    }

    public func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? {
        let safeScale = scale > 0 ? scale : 1
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { return nil }

        if frameCount == 1 {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return UIImage(data: data, scale: safeScale).map { BSTextLoadedImage(image: $0, isAnimated: false, rawData: data) }
            }
            let image = UIImage(cgImage: cgImage, scale: safeScale, orientation: .up)
            return BSTextLoadedImage(image: image, isAnimated: false, rawData: data)
        }

        let decodeCount = min(frameCount, max(1, maxAnimatedFrames))
        let strideStep = max(1, frameCount / decodeCount)
        var frames = [UIImage]()
        frames.reserveCapacity(decodeCount)
        var totalDuration: TimeInterval = 0

        var index = 0
        while index < frameCount && frames.count < decodeCount {
            if let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) {
                frames.append(UIImage(cgImage: cgImage, scale: safeScale, orientation: .up))
                totalDuration += Self.frameDuration(for: source, at: index) * Double(strideStep)
            }
            index += strideStep
        }

        guard let first = frames.first else { return nil }
        if frames.count == 1 {
            return BSTextLoadedImage(image: first, isAnimated: false, rawData: data)
        }
        let animated = UIImage.animatedImage(with: frames, duration: max(totalDuration, 0.1)) ?? first
        return BSTextLoadedImage(image: animated, isAnimated: true, rawData: data)
    }

    @discardableResult
    public func loadImage(
        from url: URL,
        scale: CGFloat,
        completion: @escaping @Sendable (Result<BSTextLoadedImage, Error>) -> Void
    ) -> BSTextImageLoadCancellable? {
        if let cached = cache.object(forKey: url as NSURL) {
            let isAnim = isAnimatedImage(cached)
            completion(.success(BSTextLoadedImage(image: cached, isAnimated: isAnim, rawData: nil)))
            return nil
        }

        let task = session.dataTask(with: url) { [weak self] data, _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let self = self, let data = data, let loaded = self.decodeImage(data: data, scale: scale) else {
                let decodeError = NSError(
                    domain: "com.BlueSky.BSText.ImageLoader",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to decode image data from \(url.absoluteString)"]
                )
                completion(.failure(decodeError))
                return
            }
            let cost = Self.estimatedByteCost(of: loaded.image)
            self.cache.setObject(loaded.image, forKey: url as NSURL, cost: cost)
            completion(.success(loaded))
        }
        task.resume()
        return URLSessionLoadTask(task)
    }

    private static func frameDuration(for source: CGImageSource, at index: Int) -> TimeInterval {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return 0.1
        }
        let gifDict = props[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let pngDict = props[kCGImagePropertyPNGDictionary] as? [CFString: Any]

        var webpDelay: Double? = nil
        if #available(iOS 14.0, *),
           let webpDict = props[kCGImagePropertyWebPDictionary] as? [CFString: Any] {
            webpDelay =
                (webpDict[kCGImagePropertyWebPUnclampedDelayTime] as? Double) ??
                (webpDict[kCGImagePropertyWebPDelayTime] as? Double)
        }

        let raw =
            (gifDict?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ??
            (gifDict?[kCGImagePropertyGIFDelayTime] as? Double) ??
            (pngDict?[kCGImagePropertyAPNGUnclampedDelayTime] as? Double) ??
            (pngDict?[kCGImagePropertyAPNGDelayTime] as? Double) ??
            webpDelay ??
            0.1
        return raw < 0.011 ? 0.1 : raw
    }

    private static func estimatedByteCost(of image: UIImage) -> Int {
        let frames = image.images ?? [image]
        return frames.reduce(0) { sum, frame in
            let w = Int(frame.size.width * frame.scale)
            let h = Int(frame.size.height * frame.scale)
            return sum + max(1, w * h * 4)
        }
    }
}

/// Global image pipeline used by BSText attachments, copy/paste, and emoji helpers.
public final class BSTextImagePipeline: @unchecked Sendable {
    public static let shared = BSTextImagePipeline()

    private let lock = NSLock()
    private var _loader: BSTextImageLoader = BSTextDefaultImageLoader.shared

    /// Replaces the default ImageIO-based loader with a custom adapter (e.g. YYImage, Kingfisher, SDWebImage).
    public var loader: BSTextImageLoader {
        get {
            lock.lock()
            let current = _loader
            lock.unlock()
            return current
        }
        set {
            lock.lock()
            _loader = newValue
            lock.unlock()
        }
    }

    public func resetToDefault() {
        loader = BSTextDefaultImageLoader.shared
    }
}
