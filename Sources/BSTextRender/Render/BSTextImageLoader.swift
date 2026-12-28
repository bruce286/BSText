//
//  BSTextImageLoader.swift
//  BSText
//
//  Decoupled image decoding & async loading protocol with zero third-party dependencies.
//

import BSTextCore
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

/// Protocol for plugging in external image loaders/decoders (e.g. Kingfisher, SDWebImage, or custom animated decoders).
public protocol BSTextImageLoader: AnyObject, Sendable {
    /// Decodes image data into a displayable `UIImage` (static or animated).
    func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage?

    /// Returns whether an existing `UIImage` represents multi-frame animated content.
    func isAnimatedImage(_ image: UIImage) -> Bool

    /// Creates an image view suitable for displaying the image (animated or static).
    @MainActor
    func makeImageView(for image: UIImage) -> UIImageView

    /// Returns original encoded animated image data and pasteboard UTI type when supported.
    func animatedImagePasteboardData(for image: UIImage) -> (data: Data, pasteboardType: String)?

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

    func animatedImagePasteboardData(for image: UIImage) -> (data: Data, pasteboardType: String)? {
        return nil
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

private final class AnimatedPasteboardEntry {
    let data: Data
    let pasteboardType: String
    init(data: Data, pasteboardType: String) {
        self.data = data
        self.pasteboardType = pasteboardType
    }
}

private final class CoalescedImageLoadHandle: BSTextImageLoadCancellable, @unchecked Sendable {
    private let onCancel: @Sendable () -> Void
    private let lock = NSLock()
    private var cancelled = false

    init(onCancel: @escaping @Sendable () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        lock.lock()
        guard !cancelled else {
            lock.unlock()
            return
        }
        cancelled = true
        lock.unlock()
        onCancel()
    }
}

/// Default zero-dependency image loader backed by ImageIO, URLSession, and a bounded NSCache.
public final class BSTextDefaultImageLoader: BSTextImageLoader, @unchecked Sendable {
    public static let shared = BSTextDefaultImageLoader()

    private let configLock = NSLock()
    private var _maxAnimatedFrames: Int = 60
    private var _maxAnimatedPixelSize: Int = 1024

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

    /// Upper bound on the largest pixel dimension when decoding animated image frames.
    public var maxAnimatedPixelSize: Int {
        get {
            configLock.lock()
            let value = _maxAnimatedPixelSize
            configLock.unlock()
            return value
        }
        set {
            configLock.lock()
            _maxAnimatedPixelSize = max(1, newValue)
            configLock.unlock()
        }
    }

    private let cache = NSCache<NSString, UIImage>()
    private let pasteboardLock = NSLock()
    private let animatedPasteboardTable = NSMapTable<UIImage, AnimatedPasteboardEntry>.weakToStrongObjects()
    private let inFlightLock = NSLock()
    private var inFlightTasks: [String: (task: URLSessionDataTask, callbacks: [UUID: @Sendable (Result<BSTextLoadedImage, Error>) -> Void])] = [:]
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

    public func animatedImagePasteboardData(for image: UIImage) -> (data: Data, pasteboardType: String)? {
        pasteboardLock.lock()
        let entry = animatedPasteboardTable.object(forKey: image)
        pasteboardLock.unlock()
        guard let entry = entry else { return nil }
        return (data: entry.data, pasteboardType: entry.pasteboardType)
    }

    private static func cacheKey(for url: URL, scale: CGFloat) -> String {
        let safeScale = scale > 0 ? scale : 1
        let quantized = Int((safeScale * 100).rounded())
        return "\(url.absoluteString)|\(quantized)"
    }

    private static func pasteboardType(for source: CGImageSource) -> String {
        if let uti = CGImageSourceGetType(source) as String?, !uti.isEmpty {
            return uti
        }
        return "com.compuserve.gif"
    }

    private static func uiImageOrientation(from source: CGImageSource, at index: Int) -> UIImage.Orientation {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let raw = props[kCGImagePropertyOrientation] as? UInt32 else {
            return .up
        }
        switch raw {
        case 2: return .upMirrored
        case 3: return .down
        case 4: return .downMirrored
        case 5: return .leftMirrored
        case 6: return .right
        case 7: return .rightMirrored
        case 8: return .left
        default: return .up
        }
    }

    public func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? {
        let safeScale = scale > 0 ? scale : 1
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { return nil }

        if frameCount == 1 {
            let orientation = Self.uiImageOrientation(from: source, at: 0)
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return UIImage(data: data, scale: safeScale).map { BSTextLoadedImage(image: $0, isAnimated: false, rawData: data) }
            }
            let image = UIImage(cgImage: cgImage, scale: safeScale, orientation: orientation)
            return BSTextLoadedImage(image: image, isAnimated: false, rawData: data)
        }

        let maxFrames = max(1, maxAnimatedFrames)
        let maxPixelSize = max(1, maxAnimatedPixelSize)
        let decodeCount = min(frameCount, maxFrames)
        var frames = [UIImage]()
        frames.reserveCapacity(decodeCount)
        var totalDuration: TimeInterval = 0

        let frameIndices: [Int]
        if decodeCount == 1 {
            frameIndices = [0]
        } else if decodeCount == frameCount {
            frameIndices = Array(0..<frameCount)
        } else {
            frameIndices = (0..<decodeCount).map { stepIdx in
                min(frameCount - 1, Int((Double(stepIdx) * Double(frameCount - 1) / Double(decodeCount - 1)).rounded()))
            }
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: false
        ]

        for pos in 0..<frameIndices.count {
            let index = frameIndices[pos]
            let nextBoundary = (pos + 1 < frameIndices.count) ? max(index + 1, frameIndices[pos + 1]) : frameCount
            var intervalDuration: TimeInterval = 0
            for dIdx in index..<min(nextBoundary, frameCount) {
                intervalDuration += Self.frameDuration(for: source, at: dIdx)
            }
            totalDuration += max(intervalDuration, 0.011)

            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let pixelW = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0
            let pixelH = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
            let needsDownsample = max(pixelW, pixelH) > maxPixelSize

            let cgImage: CGImage?
            let orientation: UIImage.Orientation
            if needsDownsample, let thumb = CGImageSourceCreateThumbnailAtIndex(source, index, thumbOptions as CFDictionary) {
                cgImage = thumb
                orientation = .up
            } else {
                cgImage = CGImageSourceCreateImageAtIndex(source, index, nil)
                orientation = Self.uiImageOrientation(from: source, at: index)
            }
            if let cgImage = cgImage {
                frames.append(UIImage(cgImage: cgImage, scale: safeScale, orientation: orientation))
            }
        }

        guard let first = frames.first else { return nil }
        if frames.count == 1 {
            return BSTextLoadedImage(image: first, isAnimated: false, rawData: data)
        }
        let animated = UIImage.animatedImage(with: frames, duration: max(totalDuration, 0.1)) ?? first
        let uti = Self.pasteboardType(for: source)
        pasteboardLock.lock()
        animatedPasteboardTable.setObject(AnimatedPasteboardEntry(data: data, pasteboardType: uti), forKey: animated)
        pasteboardLock.unlock()
        return BSTextLoadedImage(image: animated, isAnimated: true, rawData: data)
    }

    @discardableResult
    public func loadImage(
        from url: URL,
        scale: CGFloat,
        completion: @escaping @Sendable (Result<BSTextLoadedImage, Error>) -> Void
    ) -> BSTextImageLoadCancellable? {
        let key = Self.cacheKey(for: url, scale: scale)
        if let cached = cache.object(forKey: key as NSString) {
            let isAnim = isAnimatedImage(cached)
            completion(.success(BSTextLoadedImage(image: cached, isAnimated: isAnim, rawData: nil)))
            return nil
        }

        let subscriberID = UUID()
        inFlightLock.lock()
        if var existing = inFlightTasks[key] {
            existing.callbacks[subscriberID] = completion
            inFlightTasks[key] = existing
            inFlightLock.unlock()
            return CoalescedImageLoadHandle { [weak self] in
                self?.cancelSubscriber(id: subscriberID, forKey: key)
            }
        }

        let task = session.dataTask(with: url) { [weak self] data, _, error in
            guard let self = self else { return }
            let result: Result<BSTextLoadedImage, Error>
            if let error = error {
                result = .failure(error)
            } else if let data = data, let loaded = self.decodeImage(data: data, scale: scale) {
                let cost = Self.estimatedByteCost(of: loaded.image)
                self.cache.setObject(loaded.image, forKey: key as NSString, cost: cost)
                result = .success(loaded)
            } else {
                let decodeError = NSError(
                    domain: "com.BlueSky.BSText.ImageLoader",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to decode image data from \(url.absoluteString)"]
                )
                result = .failure(decodeError)
            }
            self.inFlightLock.lock()
            let callbacks = self.inFlightTasks.removeValue(forKey: key)?.callbacks ?? [:]
            self.inFlightLock.unlock()
            for callback in callbacks.values {
                callback(result)
            }
        }
        inFlightTasks[key] = (task: task, callbacks: [subscriberID: completion])
        inFlightLock.unlock()
        task.resume()
        return CoalescedImageLoadHandle { [weak self] in
            self?.cancelSubscriber(id: subscriberID, forKey: key)
        }
    }

    private func cancelSubscriber(id: UUID, forKey key: String) {
        inFlightLock.lock()
        guard var entry = inFlightTasks[key] else {
            inFlightLock.unlock()
            return
        }
        entry.callbacks.removeValue(forKey: id)
        if entry.callbacks.isEmpty {
            inFlightTasks.removeValue(forKey: key)
            let task = entry.task
            inFlightLock.unlock()
            task.cancel()
        } else {
            inFlightTasks[key] = entry
            inFlightLock.unlock()
        }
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

    /// Replaces the default ImageIO-based loader with a custom adapter (e.g. Kingfisher, SDWebImage, or a custom animated decoder).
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
