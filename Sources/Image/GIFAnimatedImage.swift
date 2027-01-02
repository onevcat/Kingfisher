//
//  AnimatedImage.swift
//  Kingfisher
//
//  Created by onevcat on 2018/09/26.
//
//  Copyright (c) 2019 Wei Wang <onevcat@gmail.com>
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
//  THE SOFTWARE.

import Foundation
import ImageIO

/// Represents a set of image creation options used in Kingfisher.
public struct ImageCreatingOptions: Equatable {

    /// The target scale of the image that needs to be created.
    public var scale: CGFloat

    /// The expected animation duration if an animated image is being created.
    public var duration: TimeInterval

    /// For an animated image, indicates whether or not all frames should be loaded before displaying.
    ///
    /// On platforms other than macOS, the frames are downsampled when their estimated decoded size at full size is
    /// more than 128 MiB. The scale of the image decreases by the same ratio, so that its size in points stays
    /// approximately the same. See ``KingfisherOptionsInfoItem/preloadAllAnimationData`` for details.
    public var preloadAll: Bool

    /// For an animated image, indicates whether only the first image should be
    /// loaded as a static image. It is useful for previewing an animated image.
    public var onlyFirstFrame: Bool

    /// Whether an image that has an HDR version, such as an image with a gain map, is decoded as HDR.
    ///
    /// Default is `false`. See ``KingfisherOptionsInfoItem/preferHighDynamicRange`` for details.
    public var prefersHighDynamicRange: Bool = false
    
    /// Creates an `ImageCreatingOptions` object.
    ///
    /// - Parameters:
    ///     - scale: The target scale of the image that needs to be created. Default is `1.0`.
    ///     - duration: The expected animation duration if an animated image is being created.
    ///                 A value less than or equal to `0.0` means the animated image duration will
    ///                 be determined by the frame data. Default is `0.0`.
    ///     - preloadAll: For an animated image, whether or not all frames should be loaded before displaying.
    ///                   Default is `false`.
    ///     - onlyFirstFrame: For an animated image, whether only the first image should be
    ///                       loaded as a static image. It is useful for previewing an animated image.
    ///                       Default is `false`.
    public init(
        scale: CGFloat = 1.0,
        duration: TimeInterval = 0.0,
        preloadAll: Bool = false,
        onlyFirstFrame: Bool = false
    )
    {
        self.scale = scale
        self.duration = duration
        self.preloadAll = preloadAll
        self.onlyFirstFrame = onlyFirstFrame
    }
}

/// Represents the decoding for a GIF image. This class extracts frames from an ``ImageFrameSource``, and then
/// holds the images for later use.
public class GIFAnimatedImage {
    /// The default limit, in bytes, for the estimated decoded size of all frames of an image that is created with
    /// ``ImageCreatingOptions/preloadAll``.
    ///
    /// An image view decodes all these frames and keeps them in memory while it shows the image. The limit keeps the
    /// frames of common GIF files at their full size, for example 60 frames of 500 x 500 pixels (about 57 MiB). It
    /// is also small enough to show some images at the limit at the same time on a device with 2 GB of memory.
    static let defaultPreloadedByteLimit = 128 * 1024 * 1024

    let images: [KFCrossPlatformImage]
    let duration: TimeInterval
    /// Whether the frames in `images` are smaller than the frames at full size, to fit in the byte limit.
    let isDownsampled: Bool
    
    /// Creates the frame images from a frame source.
    ///
    /// - Parameters:
    ///   - frameSource: The frame source from which the frames are extracted.
    ///   - options: The options to use when creating the frame images.
    ///   - byteLimit: The limit, in bytes, for the estimated decoded size of all frames. If the frames at full size do
    ///                not fit, all of them are downsampled to the same size. The scale of the frame images decreases
    ///                by the same ratio, so that their size in points stays approximately the same. `nil` means no
    ///                limit.
    ///
    /// The estimate uses the size of the first frame for all frames, as all frames of a GIF have the size of its
    /// canvas. The limit does not apply to an image with one frame, which is a still image. For a custom frame source
    /// that ignores the `maxSize` of ``ImageFrameSource/frame(at:maxSize:)``, the frames keep their size, and the
    /// limit has no effect.
    init?(from frameSource: any ImageFrameSource, options: ImageCreatingOptions, byteLimit: Int? = nil) {
        let frameCount = frameSource.frameCount
        var images = [KFCrossPlatformImage]()
        var gifDuration = 0.0
        var downsampling: (frameSize: CGSize, fullLongEdge: CGFloat)?
        var isDownsampled = false
        
        for i in 0 ..< frameCount {
            guard var imageRef = frameSource.frame(at: i, maxSize: downsampling?.frameSize) else {
                return nil
            }
            if i == 0, frameCount > 1, !options.onlyFirstFrame, let byteLimit,
               let fitting = Self.downsampling(of: imageRef, frameCount: frameCount, fitting: byteLimit)
            {
                // The first frame at full size gave the frame size. ImageIO does not decode a frame to create its
                // `CGImage`, so this frame did not use the memory that the limit is for.
                guard let frame = frameSource.frame(at: 0, maxSize: fitting.frameSize) else {
                    return nil
                }
                imageRef = frame
                downsampling = fitting
            }
            
            if frameCount == 1 {
                gifDuration = .infinity
            } else {
                // Get current animated GIF frame duration
                gifDuration += frameSource.duration(at: i)
            }

            var scale = options.scale
            if let fullLongEdge = downsampling?.fullLongEdge {
                // The frame source can ignore the max size, so use the size of the frame that it returns.
                let ratio = CGFloat(max(imageRef.width, imageRef.height)) / fullLongEdge
                scale *= ratio
                if ratio < 1 { isDownsampled = true }
            }
            images.append(KingfisherWrapper.image(cgImage: imageRef, scale: scale, refImage: nil))
            if options.onlyFirstFrame { break }
        }
        self.images = images
        self.duration = gifDuration
        self.isDownsampled = isDownsampled
    }

    // The frame size that makes `frameCount` decoded frames of the size of `firstFrame` fit in `byteLimit`, with the
    // long edge of the frames at full size. `nil` if the frames at full size fit.
    private static func downsampling(
        of firstFrame: CGImage,
        frameCount: Int,
        fitting byteLimit: Int
    ) -> (frameSize: CGSize, fullLongEdge: CGFloat)? {
        let longEdge = CGFloat(max(firstFrame.width, firstFrame.height))
        let shortEdge = CGFloat(min(firstFrame.width, firstFrame.height))

        // A frame is decoded to four bytes for each pixel.
        let pixelLimit = CGFloat(max(byteLimit, 0)) / 4 / CGFloat(frameCount)
        guard longEdge * shortEdge > pixelLimit else { return nil }

        // Both edges are rounded down, so their product is not more than `pixelLimit`. An edge cannot be less than
        // one pixel. When the short edge is at that minimum, the long edge takes the remaining reduction. Only a
        // limit of less than one pixel for each frame cannot be kept.
        let ratio = (pixelLimit / (longEdge * shortEdge)).squareRoot()
        let fittingShortEdge = max(1, (shortEdge * ratio).rounded(.down))
        let fittingLongEdge = max(1, min((longEdge * ratio).rounded(.down), (pixelLimit / fittingShortEdge).rounded(.down)))
        let frameSize = firstFrame.width >= firstFrame.height
            ? CGSize(width: fittingLongEdge, height: fittingShortEdge)
            : CGSize(width: fittingShortEdge, height: fittingLongEdge)
        return (frameSize, longEdge)
    }
    
    convenience init?(from imageSource: CGImageSource, for info: [String: Any], options: ImageCreatingOptions) {
        let frameSource = CGImageFrameSource(data: nil, imageSource: imageSource, options: info)
        self.init(from: frameSource, options: options)
    }
    
    /// Calculates the frame duration for a GIF frame out of the `kCGImagePropertyGIFDictionary` dictionary.
    public static func getFrameDuration(from gifInfo: [String: Any]?) -> TimeInterval {
        let defaultFrameDuration = 0.1
        guard let gifInfo = gifInfo else { return defaultFrameDuration }
        
        let unclampedDelayTime = gifInfo[kCGImagePropertyGIFUnclampedDelayTime as String] as? NSNumber
        let delayTime = gifInfo[kCGImagePropertyGIFDelayTime as String] as? NSNumber
        let duration = unclampedDelayTime ?? delayTime
        
        guard let frameDuration = duration else { return defaultFrameDuration }
        return frameDuration.doubleValue > 0.011 ? frameDuration.doubleValue : defaultFrameDuration
    }

    /// Calculates the frame duration at a specific index for a GIF from an `CGImageSource`.
    /// 
    /// - Parameters:
    ///   - imageSource: The image source where the animated image information should be extracted from.
    ///   - index: The index of the target frame in the image.
    /// - Returns: The time duration of the frame at given index in the image.
    public static func getFrameDuration(from imageSource: CGImageSource, at index: Int) -> TimeInterval {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil)
            as? [String: Any] else { return 0.0 }

        let gifInfo = properties[kCGImagePropertyGIFDictionary as String] as? [String: Any]
        return getFrameDuration(from: gifInfo)
    }
}

/// Represents a frame source for an animated image.
public protocol ImageFrameSource {
    
    /// Source data associated with this frame source.
    var data: Data? { get }
    
    /// Count of the total frames in this frame source.
    var frameCount: Int { get }
    
    /// Retrieves the frame at a specific index. 
    ///
    /// The resulting image is expected to be no larger than `maxSize`. If the index is invalid,
    /// implementors should return `nil`.
    func frame(at index: Int, maxSize: CGSize?) -> CGImage?
    
    /// Retrieves the duration at a specific index. If the index is invalid, implementors should return `0.0`.
    func duration(at index: Int) -> TimeInterval
    
    /// Creates a copy of the current `ImageFrameSource` instance.
    ///
    /// - Returns: A new instance of the same type as `self` with identical properties.
    ///            If not overridden by conforming types, this default implementation
    ///            simply returns `self`, which may not create an actual copy if the type is a reference type.
    func copy() -> Self
}

public extension ImageFrameSource {
    
    /// Retrieves the frame at a specific index. If the index is invalid, implementors should return `nil`.
    func frame(at index: Int) -> CGImage? {
        return frame(at: index, maxSize: nil)
    }
    
    func copy() -> Self {
        return self
    }
}

struct CGImageFrameSource: ImageFrameSource {
    let data: Data?
    let imageSource: CGImageSource
    let options: [String: Any]?
    
    var frameCount: Int {
        return CGImageSourceGetCount(imageSource)
    }

    func frame(at index: Int, maxSize: CGSize?) -> CGImage? {
        let options = self.options as? [CFString: Any]
        guard let maxSize, let maxPixelSize = thumbnailMaxPixelSize(at: index, fitting: maxSize) else {
            return CGImageSourceCreateImageAtIndex(imageSource, index, options as CFDictionary?)
        }

        // `CGImageSourceCreateImageAtIndex` ignores the thumbnail keys. No transform is applied, same as that function.
        let thumbnailOptions = (options ?? [:]).merging([
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ], uniquingKeysWith: { $1 })

        return CGImageSourceCreateThumbnailAtIndex(imageSource, index, thumbnailOptions as CFDictionary)
    }

    // The long edge, in pixels, of the frame scaled down to fit in `maxSize`. `nil` if the frame already fits, or
    // if `maxSize` has no area to fit in.
    private func thumbnailMaxPixelSize(at index: Int, fitting maxSize: CGSize) -> Int? {
        guard maxSize.width >= 1, maxSize.height >= 1, maxSize.width.isFinite, maxSize.height.isFinite else {
            return nil
        }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as? [CFString: Any],
              let pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber).map(CGFloat.init(truncating:)),
              let pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber).map(CGFloat.init(truncating:)),
              pixelWidth > 0, pixelHeight > 0
        else {
            // Without the pixel size, the short edge of `maxSize` is the only limit that fits for sure.
            return Int(min(maxSize.width, maxSize.height))
        }
        let scale = min(maxSize.width / pixelWidth, maxSize.height / pixelHeight)
        guard scale < 1 else { return nil }

        // ImageIO rounds the short edge to the nearest pixel. Do the same for the long edge while both still fit.
        let isWide = pixelWidth >= pixelHeight
        let longEdge = isWide ? pixelWidth : pixelHeight
        let shortEdge = isWide ? pixelHeight : pixelWidth
        let longLimit = (isWide ? maxSize.width : maxSize.height).rounded(.down)
        let shortLimit = (isWide ? maxSize.height : maxSize.width).rounded(.down)
        // The short edge rounds to a value that fits while it is less than `shortLimit + 0.5`. This is the longest
        // long edge that keeps it there. For a thin frame, it can be many pixels less than the rounded long edge.
        let longEdgeForShortLimit = ((shortLimit + 0.5) * longEdge / shortEdge).rounded(.up) - 1
        let maxPixelSize = min((longEdge * scale).rounded(), longLimit, longEdgeForShortLimit)
        return max(1, Int(maxPixelSize))
    }

    func duration(at index: Int) -> TimeInterval {
        return GIFAnimatedImage.getFrameDuration(from: imageSource, at: index)
    }
    
    func copy() -> Self {
        guard let data = data, let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary?) else {
            return self
        }
        return CGImageFrameSource(data: data, imageSource: source, options: options)
    }
}

