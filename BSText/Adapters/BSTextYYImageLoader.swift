//
//  BSTextYYImageLoader.swift
//  BSText
//
//  Optional YYImage adapter. Included via CocoaPods subspec `BSText/YYImage` or manually
//  when integrating YYImage alongside BSText.
//

#if canImport(YYImage)
import UIKit
import YYImage

public final class BSTextYYImageLoader: BSTextImageLoader {
    public static let shared = BSTextYYImageLoader()
    private let fallback = BSTextDefaultImageLoader.shared

    public init() {}

    public func decodeImage(data: Data, scale: CGFloat) -> BSTextLoadedImage? {
        guard let yyImage = YYImage(data: data, scale: max(scale, 1)) else {
            return fallback.decodeImage(data: data, scale: scale)
        }
        let isAnimated = yyImage.animatedImageFrameCount() > 1
        return BSTextLoadedImage(image: yyImage, isAnimated: isAnimated, rawData: data)
    }

    public func isAnimatedImage(_ image: UIImage) -> Bool {
        if let yy = image as? YYImage {
            return yy.animatedImageFrameCount() > 1
        }
        if let anim = image as? YYAnimatedImage {
            return anim.animatedImageFrameCount() > 1
        }
        return (image.images?.count ?? 0) > 1
    }

    public func makeImageView(for image: UIImage) -> UIImageView {
        if isAnimatedImage(image) {
            let view = YYAnimatedImageView()
            view.image = image
            return view
        }
        return UIImageView(image: image)
    }

    @discardableResult
    public func loadImage(
        from url: URL,
        scale: CGFloat,
        completion: @escaping (Result<BSTextLoadedImage, Error>) -> Void
    ) -> BSTextImageLoadCancellable? {
        return fallback.loadImage(from: url, scale: scale) { [weak self] result in
            guard let self = self else {
                completion(result)
                return
            }
            switch result {
            case .success(let loaded):
                if let data = loaded.rawData, let yy = self.decodeImage(data: data, scale: scale) {
                    completion(.success(yy))
                } else {
                    completion(.success(loaded))
                }
            case .failure:
                completion(result)
            }
        }
    }
}
#endif
