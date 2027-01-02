//
//  ImageExtensionTests.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/10/24.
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

import XCTest
import ImageIO
@testable import Kingfisher

class ImageExtensionTests: XCTestCase {

    func testImageFormat() {
        var format: ImageFormat
        format = testImageJEPGData.kf.imageFormat
        XCTAssertEqual(format, .JPEG)
        
        format = testImagePNGData.kf.imageFormat
        XCTAssertEqual(format, .PNG)
        
        format = testImageGIFData.kf.imageFormat
        XCTAssertEqual(format, .GIF)
        
        let raw: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8]
        format = Data(raw).kf.imageFormat
        XCTAssertEqual(format, .unknown)
    }
    
    func testGenerateJPEGImage() {
        let options = ImageCreatingOptions()
        let image = KingfisherWrapper<KFCrossPlatformImage>.image(data: testImageJEPGData, options: options)
        XCTAssertNotNil(image)
        XCTAssertNil(image?.kf.imageFrameCount)
        XCTAssertTrue(image!.renderEqual(to: KFCrossPlatformImage(data: testImageJEPGData)!))
    }
    
    func testGenerateGIFImage() {
        let options = ImageCreatingOptions()
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)
        XCTAssertNotNil(image)
        #if os(iOS) || os(tvOS) || os(visionOS)
        XCTAssertEqual(image!.kf.imageFrameCount!, 8)
        #else
        XCTAssertEqual(image!.kf.images!.count, 8)
        XCTAssertEqual(image!.kf.duration, 0.8, accuracy: 0.001)
        #endif
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    func testScaleForGIFImage() {
        let options = ImageCreatingOptions(scale: 2.0, duration: 0.0, preloadAll: false, onlyFirstFrame: false)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)
        XCTAssertNotNil(image)
        XCTAssertEqual(image!.scale, 2.0)
    }
    #endif

    func testGIFRepresentation() {
        let options = ImageCreatingOptions()
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)!
        let data = image.kf.gifRepresentation()
        
        XCTAssertNotNil(data)
        XCTAssertEqual(data?.kf.imageFormat, ImageFormat.GIF)
        
        let preloadOptions = ImageCreatingOptions(preloadAll: true)
        let allLoadImage = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: data!, options: preloadOptions)!
        let allLoadData = allLoadImage.kf.gifRepresentation()
        XCTAssertNotNil(allLoadData)
        XCTAssertEqual(allLoadData?.kf.imageFormat, ImageFormat.GIF)
    }
    
    func testGenerateSingleFrameGIFImage() {
        let options = ImageCreatingOptions()
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageSingleFrameGIFData, options: options)
        XCTAssertNotNil(image)
        #if os(iOS) || os(tvOS) || os(visionOS)
        XCTAssertEqual(image!.kf.imageFrameCount!, 1)
        #else
        XCTAssertEqual(image!.kf.images!.count, 1)
        XCTAssertEqual(image!.kf.duration, Double.infinity)
        #endif
    }
    
    func testGenerateFromNonImage() {
        let data = "hello".data(using: .utf8)!
        let options = ImageCreatingOptions()
        let image = KingfisherWrapper<KFCrossPlatformImage>.image(data: data, options: options)
        XCTAssertNil(image)
    }
    
    func testPreloadAllAnimationData() {
        let preloadOptions = ImageCreatingOptions(preloadAll: true)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageSingleFrameGIFData, options: preloadOptions)!
        XCTAssertNotNil(image, "The image should be initiated.")
#if os(iOS) || os(tvOS) || os(visionOS)
        XCTAssertNil(image.kf.imageSource, "Image source should be nil")
#endif
        XCTAssertEqual(image.kf.duration, image.kf.duration)
        XCTAssertEqual(image.kf.images!.count, image.kf.images!.count)
    }
    
    func testLoadOnlyFirstFrame() {
        let preloadOptions = ImageCreatingOptions(preloadAll: true, onlyFirstFrame: true)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: preloadOptions)!
        XCTAssertNotNil(image, "The image should be initiated.")
        XCTAssertNil(image.kf.images, "The image should be nil")
    }

    func testPreloadAllKeepsFullFramesWithinByteLimit() throws {
        let options = ImageCreatingOptions(scale: 2.0, preloadAll: true)
        let limited = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: options, preloadedByteLimit: testGIFDecodedByteCount
        ))
        let byDefault = try XCTUnwrap(
            KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)
        )

        for image in [limited, byDefault] {
            let frames = try XCTUnwrap(image.kf.images)
            XCTAssertEqual(frames.count, 8)
            for frame in frames {
                XCTAssertEqual(frame.kf.cgImage?.width, 365)
                XCTAssertEqual(frame.kf.cgImage?.height, 360)
            }
            #if !os(macOS)
            XCTAssertEqual(image.scale, 2.0)
            XCTAssertEqual(image.size, CGSize(width: 182.5, height: 180))
            #endif
        }
    }

    #if os(macOS)
    // The frames in `kf.images` on macOS are not decoded, so there is nothing to limit.
    func testPreloadedByteLimitKeepsFullFramesOnMacOS() throws {
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: ImageCreatingOptions(preloadAll: true), preloadedByteLimit: 1
        ))

        let frames = try XCTUnwrap(image.kf.images)
        XCTAssertEqual(frames.count, 8)
        for frame in frames {
            XCTAssertEqual(frame.kf.size, CGSize(width: 365, height: 360))
        }
    }
    #else
    func testPreloadAllDownsamplesFramesAboveByteLimit() throws {
        let options = ImageCreatingOptions(scale: 2.0, preloadAll: true)
        let fullImage = try XCTUnwrap(
            KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)
        )
        let byteLimit = testGIFDecodedByteCount / 4
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: options, preloadedByteLimit: byteLimit
        ))

        // The animation does not change.
        let frames = try XCTUnwrap(image.kf.images)
        XCTAssertEqual(frames.count, 8)
        XCTAssertEqual(image.kf.imageFrameCount, 8)
        XCTAssertEqual(image.duration, fullImage.duration, accuracy: 0.001)
        XCTAssertEqual(image.kf.gifRepresentation(), testImageGIFData)

        // The frames fit in the limit, and they are not smaller than necessary.
        let pixelSizes = try frames.map { frame -> [Int] in
            let cgImage = try XCTUnwrap(frame.cgImage)
            return [cgImage.width, cgImage.height]
        }
        XCTAssertEqual(Set(pixelSizes).count, 1, "All frames should have the same pixel size")
        let decodedByteCount = pixelSizes.reduce(0) { $0 + $1[0] * $1[1] * 4 }
        XCTAssertLessThanOrEqual(decodedByteCount, byteLimit)
        XCTAssertGreaterThan(decodedByteCount, byteLimit * 9 / 10)

        // The size in points does not change. Only the long edge can be exact, because a frame has whole pixels.
        XCTAssertEqual(fullImage.size, CGSize(width: 182.5, height: 180))
        XCTAssertEqual(image.size.width, fullImage.size.width, accuracy: 0.001)
        XCTAssertEqual(image.size.height, fullImage.size.height, accuracy: 1 / image.scale)
        for frame in frames {
            XCTAssertEqual(frame.size, image.size)
        }
    }

    func testPreloadedByteLimitDoesNotApplyToOnlyFirstFrame() throws {
        let options = ImageCreatingOptions(scale: 2.0, preloadAll: true, onlyFirstFrame: true)
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: options, preloadedByteLimit: 1
        ))

        XCTAssertNil(image.kf.images)
        XCTAssertEqual(image.cgImage?.width, 365)
        XCTAssertEqual(image.cgImage?.height, 360)
        XCTAssertEqual(image.scale, 2.0)
    }

    func testPreloadedByteLimitDoesNotApplyWithoutPreloadAll() throws {
        let options = ImageCreatingOptions(scale: 2.0)
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: options, preloadedByteLimit: 1
        ))

        XCTAssertNil(image.kf.images)
        XCTAssertEqual(image.cgImage?.width, 365)
        XCTAssertEqual(image.cgImage?.height, 360)
        XCTAssertEqual(image.scale, 2.0)
        let frameSource = try XCTUnwrap(image.kf.frameSource)
        XCTAssertEqual(frameSource.frame(at: 1)?.width, 365)
        XCTAssertEqual(frameSource.frame(at: 1)?.height, 360)
    }

    func testPreloadAllKeepsScaleWhenFrameSourceDoesNotDownsample() throws {
        struct FullSizeFrameSource: ImageFrameSource {
            let base: CGImageFrameSource
            var data: Data? { base.data }
            var frameCount: Int { base.frameCount }
            func frame(at index: Int, maxSize: CGSize?) -> CGImage? { base.frame(at: index, maxSize: nil) }
            func duration(at index: Int) -> TimeInterval { base.duration(at: index) }
        }

        let options = ImageCreatingOptions(scale: 2.0, preloadAll: true)
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: FullSizeFrameSource(base: testGIFFrameSource()),
            options: options,
            preloadedByteLimit: testGIFDecodedByteCount / 4
        ))

        XCTAssertEqual(image.kf.images?.count, 8)
        XCTAssertEqual(image.cgImage?.width, 365)
        XCTAssertEqual(image.scale, 2.0)
        XCTAssertEqual(image.size, CGSize(width: 182.5, height: 180))
    }

    // The scale of an image with downsampled frames is not the scale it was created for. A processor must not see
    // this as a request for another scale, which makes a still image.
    func testDefaultProcessorKeepsDownsampledAnimatedImage() throws {
        let options = KingfisherParsedOptionsInfo([.scaleFactor(2.0), .preloadAllAnimationData])
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(),
            options: options.imageCreatingOptions,
            preloadedByteLimit: testGIFDecodedByteCount / 4
        ))
        XCTAssertLessThan(image.scale, 2.0)

        let processed = try XCTUnwrap(DefaultImageProcessor.default.process(item: .image(image), options: options))

        XCTAssertTrue(processed === image)
        XCTAssertEqual(processed.kf.images?.count, 8)
        XCTAssertEqual(processed.kf.gifRepresentation(), testImageGIFData)
        XCTAssertEqual(processed.size.width, 182.5, accuracy: 0.001)
    }

    // `scaled(to:)` uses the real scale of the image, also for an image with downsampled frames.
    func testScalingDownsampledAnimatedImageUsesItsScale() throws {
        let options = ImageCreatingOptions(scale: 2.0, preloadAll: true)
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(), options: options, preloadedByteLimit: testGIFDecodedByteCount / 4
        ))
        XCTAssertLessThan(image.scale, 2.0)

        XCTAssertTrue(image.kf.scaled(to: image.scale) === image)
        for scale in [2.0, 3.0] as [CGFloat] {
            let scaled = image.kf.scaled(to: scale)
            XCTAssertFalse(scaled === image)
            XCTAssertEqual(scaled.scale, scale)
        }
    }

    // For another scale factor, the default processor makes a still image, as for all animated images. The size in
    // points of this image follows the scale factor.
    func testDefaultProcessorKeepsPointSizeOfDownsampledImageForOtherScaleFactor() throws {
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(),
            options: ImageCreatingOptions(scale: 2.0, preloadAll: true),
            preloadedByteLimit: testGIFDecodedByteCount / 4
        ))
        let options = KingfisherParsedOptionsInfo([.scaleFactor(3.0), .preloadAllAnimationData])

        let processed = try XCTUnwrap(DefaultImageProcessor.default.process(item: .image(image), options: options))

        XCTAssertNil(processed.kf.images)
        XCTAssertEqual(processed.size.width, 365.0 / 3.0, accuracy: 0.001)
    }

    // `copyKingfisherState(to:)` copies the creating options. They must not make the target look downsampled.
    func testCopiedStateDoesNotMarkImageAsDownsampled() throws {
        let options = KingfisherParsedOptionsInfo([.scaleFactor(2.0), .preloadAllAnimationData])
        let downsampled = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: testGIFFrameSource(),
            options: options.imageCreatingOptions,
            preloadedByteLimit: testGIFDecodedByteCount / 4
        ))
        let frames = try XCTUnwrap(downsampled.kf.images).map {
            KFCrossPlatformImage(cgImage: try XCTUnwrap($0.cgImage), scale: 1.0, orientation: .up)
        }
        let target = try XCTUnwrap(KFCrossPlatformImage.animatedImage(with: frames, duration: 1.0))
        downsampled.kf.copyKingfisherState(to: target)
        XCTAssertEqual(downsampled.kf.scaleBeforeFrameDownsampling, 2.0)
        XCTAssertNil(target.kf.scaleBeforeFrameDownsampling)
        XCTAssertEqual(target.scale, 1.0)

        let processed = try XCTUnwrap(DefaultImageProcessor.default.process(item: .image(target), options: options))

        XCTAssertFalse(processed === target)
        XCTAssertEqual(processed.scale, 2.0)
    }

    func testPreloadAllFitsThinFramesInByteLimit() throws {
        // The short edge of a frame cannot be less than one pixel, so the long edge must take all the reduction.
        let data = try makeGIFData(width: 100, height: 1, frameCount: 4)
        let byteLimit = 100 * 1 * 4 * 4 / 4
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: frameSource(of: data), options: ImageCreatingOptions(preloadAll: true), preloadedByteLimit: byteLimit
        ))

        let frames = try XCTUnwrap(image.kf.images)
        XCTAssertEqual(frames.count, 4)
        let decodedByteCount = try frames.reduce(0) {
            let cgImage = try XCTUnwrap($1.cgImage)
            return $0 + cgImage.width * cgImage.height * 4
        }
        XCTAssertLessThanOrEqual(decodedByteCount, byteLimit)
        XCTAssertGreaterThan(decodedByteCount, byteLimit * 9 / 10)
        XCTAssertEqual(image.size.width, 100, accuracy: 0.001)
    }

    func testPreloadAllFitsPortraitFramesInByteLimit() throws {
        let data = try makeGIFData(width: 30, height: 100, frameCount: 4)
        let byteLimit = 30 * 100 * 4 * 4 / 4
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: frameSource(of: data), options: ImageCreatingOptions(preloadAll: true), preloadedByteLimit: byteLimit
        ))

        let frames = try XCTUnwrap(image.kf.images)
        XCTAssertEqual(frames.count, 4)
        let decodedByteCount = try frames.reduce(0) {
            let cgImage = try XCTUnwrap($1.cgImage)
            XCTAssertGreaterThan(cgImage.height, cgImage.width)
            return $0 + cgImage.width * cgImage.height * 4
        }
        XCTAssertLessThanOrEqual(decodedByteCount, byteLimit)
        XCTAssertGreaterThan(decodedByteCount, byteLimit * 9 / 10)
        XCTAssertEqual(image.size.height, 100, accuracy: 0.001)
        XCTAssertEqual(image.size.width, 30, accuracy: 1 / image.scale)
    }

    // A still image is not the subject of the limit. The cache also does not create it again for other options.
    func testPreloadedByteLimitDoesNotApplyToSingleFrameGIF() throws {
        let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: frameSource(of: testImageSingleFrameGIFData),
            options: ImageCreatingOptions(scale: 2.0, preloadAll: true),
            preloadedByteLimit: 1
        ))

        XCTAssertEqual(image.kf.images?.count, 1)
        XCTAssertEqual(image.cgImage?.width, 120)
        XCTAssertEqual(image.cgImage?.height, 64)
        XCTAssertEqual(image.scale, 2.0)
    }

    func testPreloadAllRequestsEachFrameOnceWithinByteLimit() throws {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let source = RecordingFrameSource(base: testGIFFrameSource(), maxSizes: maxSizes, onFrame: nil)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: source, options: ImageCreatingOptions(preloadAll: true), preloadedByteLimit: testGIFDecodedByteCount
        )

        XCTAssertEqual(image?.kf.images?.count, 8)
        XCTAssertEqual(maxSizes.value.count, 8)
    }

    func testPreloadAllDoesNotRequestFramesOfEmptySource() {
        struct EmptyFrameSource: ImageFrameSource {
            let requestCount = LockIsolated(0)
            var data: Data? { nil }
            var frameCount: Int { 0 }
            func frame(at index: Int, maxSize: CGSize?) -> CGImage? {
                requestCount.withValue { $0 += 1 }
                return nil
            }
            func duration(at index: Int) -> TimeInterval { 0 }
        }

        let source = EmptyFrameSource()
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            source: source, options: ImageCreatingOptions(preloadAll: true), preloadedByteLimit: 1
        )

        XCTAssertNil(image)
        XCTAssertEqual(source.requestCount.value, 0)
    }
    #endif

    // ImageIO rounds the short edge of a thumbnail to the nearest pixel. For a thin frame, a long edge that is one
    // pixel shorter can give the same short edge.
    func testFrameSourceFitsThinFrameInMaxSize() throws {
        let frameSource = try frameSource(of: makeGIFData(width: 100, height: 10, frameCount: 1))

        for maxSize in [CGSize(width: 56, height: 5.6), CGSize(width: 55.4, height: 5.54), CGSize(width: 99, height: 9.9)] {
            let frame = try XCTUnwrap(frameSource.frame(at: 0, maxSize: maxSize), "\(maxSize)")
            XCTAssertLessThanOrEqual(CGFloat(frame.width), maxSize.width, "\(maxSize)")
            XCTAssertLessThanOrEqual(CGFloat(frame.height), maxSize.height, "\(maxSize)")
            XCTAssertGreaterThanOrEqual(CGFloat(frame.height), maxSize.height.rounded(.down), "\(maxSize)")
        }
    }

    private func frameSource(of data: Data) throws -> CGImageFrameSource {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return CGImageFrameSource(data: data, imageSource: source, options: nil)
    }

    // A GIF with opaque frames of different gray levels.
    private func makeGIFData(width: Int, height: Int, frameCount: Int) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, frameCount, nil)
        )
        let frameProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary
        for index in 0..<frameCount {
            let context = try XCTUnwrap(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(gray: CGFloat(index + 1) / CGFloat(frameCount + 1), alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), frameProperties)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    // The decoded size of all frames of the test GIF: 8 frames of 365 x 360 pixels.
    private var testGIFDecodedByteCount: Int { 365 * 360 * 4 * 8 }

    private func testGIFFrameSource() -> CGImageFrameSource {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        return CGImageFrameSource(data: testImageGIFData, imageSource: source, options: nil)
    }
    
    func testSizeContent() {
        func getRatio(image: KFCrossPlatformImage) -> CGFloat {
            return image.size.height / image.size.width
        }
        
        let image = testImage
        let ratio = getRatio(image: image)
        
        let targetSize = CGSize(width: 100, height: 50)
        
        let fillImage = image.kf.resize(to: targetSize, for: .aspectFill)
        XCTAssertEqual(getRatio(image: fillImage), ratio)
        XCTAssertEqual(max(fillImage.size.width, fillImage.size.height), 100)
        
        let fitImage = image.kf.resize(to: targetSize, for: .aspectFit)
        XCTAssertEqual(getRatio(image: fitImage), ratio)
        XCTAssertEqual(max(fitImage.size.width, fitImage.size.height), 50)
        
        let resizeImage = image.kf.resize(to: targetSize)
        XCTAssertEqual(resizeImage.size.width, 100)
        XCTAssertEqual(resizeImage.size.height, 50)
    }
    
    func testAspectFitDoesNotRoundShortSideToZero() {
        let target = CGSize(width: 300, height: 300)
        let tall = CGSize(width: 1, height: 10_000)
        let wide = CGSize(width: 10_000, height: 1)

        XCTAssertEqual(tall.kf.resize(to: target, for: .aspectFit), CGSize(width: 1, height: 300))
        XCTAssertEqual(wide.kf.resize(to: target, for: .aspectFit), CGSize(width: 300, height: 1))
    }

    func testSizeConstraintByAnchor() {
        let size = CGSize(width: 100, height: 100)
        
        let topLeft = CGPoint(x: 0, y: 0)
        let top = CGPoint(x: 0.5, y: 0)
        let topRight = CGPoint(x: 1, y: 0)
        let center = CGPoint(x: 0.5, y: 0.5)
        let bottomRight = CGPoint(x: 1, y: 1)
        let invalidAnchor = CGPoint(x: -1, y: 2)
        
        let inSize = CGSize(width: 20, height: 20)
        let outX = CGSize(width: 120, height: 20)
        let outY = CGSize(width: 20, height: 120)
        let outSize = CGSize(width: 120, height: 120)

        let kf = size.kf

        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: topLeft),
            CGRect(x: 0, y: 0, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: topLeft),
            CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: topLeft),
            CGRect(x: 0, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: topLeft),
            CGRect(x: 0, y: 0, width: 100, height: 100))
        
        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: top),
            CGRect(x: 40, y: 0, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: top),
            CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: top),
            CGRect(x: 40, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: top),
            CGRect(x: 0, y: 0, width: 100, height: 100))
        
        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: topRight),
            CGRect(x: 80, y: 0, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: topRight),
            CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: topRight),
            CGRect(x: 80, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: topRight),
            CGRect(x: 0, y: 0, width: 100, height: 100))
        
        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: center),
            CGRect(x: 40, y: 40, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: center),
            CGRect(x: 0, y: 40, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: center),
            CGRect(x: 40, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: center),
            CGRect(x: 0, y: 0, width: 100, height: 100))
        
        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: bottomRight),
            CGRect(x: 80, y: 80, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: bottomRight),
            CGRect(x: 0, y: 80, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: bottomRight),
            CGRect(x:80, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: bottomRight),
            CGRect(x: 0, y: 0, width: 100, height: 100))
        
        XCTAssertEqual(
            kf.constrainedRect(for: inSize, anchor: invalidAnchor),
            CGRect(x: 0, y: 80, width: 20, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outX, anchor: invalidAnchor),
            CGRect(x: 0, y: 80, width: 100, height: 20))
        XCTAssertEqual(
            kf.constrainedRect(for: outY, anchor: invalidAnchor),
            CGRect(x:0, y: 0, width: 20, height: 100))
        XCTAssertEqual(
            kf.constrainedRect(for: outSize, anchor: invalidAnchor),
            CGRect(x: 0, y: 0, width: 100, height: 100))
    }
    
    func testDecodeScale() {
        #if os(iOS) || os(tvOS) || os(visionOS)
        let image = testImage
        XCTAssertEqual(image.size, CGSize(width: 64, height: 64))
        XCTAssertEqual(image.scale, 1.0)

        let image_2x = KingfisherWrapper<KFCrossPlatformImage>.image(cgImage: image.cgImage!, scale: 2.0, refImage: image)
        XCTAssertEqual(image_2x.size, CGSize(width: 32, height: 32))
        XCTAssertEqual(image_2x.scale, 2.0)
        
        let decoded = image.kf.decoded
        XCTAssertEqual(decoded.size, CGSize(width: 64, height: 64))
        XCTAssertEqual(decoded.scale, 1.0)
        
        let decodedDifferentScale = image.kf.decoded(scale: 2.0)
        XCTAssertEqual(decodedDifferentScale.size, CGSize(width: 32, height: 32))
        XCTAssertEqual(decodedDifferentScale.scale, 2.0)
        
        let decoded_2x = image_2x.kf.decoded
        XCTAssertEqual(decoded_2x.size, CGSize(width: 32, height: 32))
        XCTAssertEqual(decoded_2x.scale, 2.0)
        #endif
    }
    
    func testNormalized() {
        // Full loaded GIF image should not be normalized since it is a set of images.
        let options = ImageCreatingOptions()
        let gifImage = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)
        
        XCTAssertNotNil(gifImage)
        XCTAssertEqual(gifImage!.kf.normalized, gifImage!)
        
        #if os(iOS) || os(tvOS) || os(visionOS)
        // No need to normalize up orientation image.
        let normalImage = testImage
        XCTAssertEqual(normalImage.imageOrientation, .up)
        XCTAssertEqual(normalImage.kf.normalized, testImage)

        let colorImage = UIImage.from(color: .red, size: CGSize(width: 100, height: 200))
        let rotatedImage = UIImage(cgImage: colorImage.cgImage!, scale: colorImage.scale, orientation: .right)

        XCTAssertEqual(rotatedImage.imageOrientation, .right)

        let rotatedNormalizedImage = rotatedImage.kf.normalized
        XCTAssertEqual(rotatedNormalizedImage.imageOrientation, .up)
        XCTAssertEqual(rotatedNormalizedImage.size, CGSize(width: 200, height: 100))
        #endif
    }
    
    func testDownsampling() {
        let size = CGSize(width: 15, height: 15)
        XCTAssertEqual(testImage.size, CGSize(width: 64, height: 64))
        XCTAssertEqual(testImage.kf.scale, 1.0)
        
        let image = KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(data: testImageData, to: size, scale: 1)
        XCTAssertEqual(image?.size, size)
        XCTAssertEqual(image?.kf.scale, 1.0)
    }
    
    func testDownsamplingWithScale() {
        let size = CGSize(width: 15, height: 15)
        XCTAssertEqual(testImage.size, CGSize(width: 64, height: 64))
        XCTAssertEqual(testImage.kf.scale, 1.0)
        
        let image2x = KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(data: testImageData, to: size, scale: 2)
        #if os(macOS)
        XCTAssertEqual(image2x?.size, CGSize(width: 30, height: 30))
        XCTAssertEqual(image2x?.kf.scale, 1.0)
        #else
        XCTAssertEqual(image2x?.size, size)
        XCTAssertEqual(image2x?.kf.scale, 2.0)
        #endif
        
        let image3x = KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(data: testImageData, to: size, scale: 3)
        #if os(macOS)
        XCTAssertEqual(image3x?.size, CGSize(width: 45, height: 45))
        XCTAssertEqual(image3x?.kf.scale, 1.0)
        #else
        XCTAssertEqual(image3x?.size, size)
        XCTAssertEqual(image3x?.kf.scale, 3.0)
        #endif
    }

    func testDownsamplingWithEdgeCaseSize() {

        // Zero size would fail downsampling before iOS 17.4.
        let result = KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(data: testImageData, to: .zero, scale: 1)
        if #available(iOS 17.4, macOS 14.4, tvOS 17.4, *) {
            XCTAssertEqual(result?.size, CGSize(width: 64, height: 64))
        } else {
            XCTAssertNil(result)
        }

        let largerSize = CGSize(width: 100, height: 100)
        let largerImage = KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(data: testImageData, to: largerSize, scale: 1)
        // You can not "downsample" an image to a larger size.
        XCTAssertEqual(largerImage?.size, CGSize(width: 64, height: 64))
    }

    // MARK: - Image Cost Tests

    func testCostForStaticImage() {
        let image = testImage
        let cost = image.kf.cost

        let expectedPixels = Int(image.kf.size.width * image.kf.size.height * image.kf.scale * image.kf.scale)
        let bytesPerPixel = image.kf.cgImage!.bitsPerPixel / 8
        XCTAssertEqual(cost, expectedPixels * bytesPerPixel)
        XCTAssertGreaterThan(cost, 0)
    }

    func testCostForAnimatedImageWithUniqueFrames() {
        let options = ImageCreatingOptions(preloadAll: true)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)!

        let frameCount = image.kf.images!.count
        XCTAssertGreaterThan(frameCount, 1, "Test requires a multi-frame GIF")

        let expectedPixels = Int(image.kf.size.width * image.kf.size.height * image.kf.scale * image.kf.scale)
        let bytesPerPixel = image.kf.cgImage!.bitsPerPixel / 8
        let expectedCost = expectedPixels * bytesPerPixel * frameCount

        XCTAssertEqual(image.kf.cost, expectedCost)
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    func testCostForAnimatedImageWithDuplicateFrames() {
        let frame1 = UIImage.from(color: .red, size: CGSize(width: 10, height: 10))
        let frame2 = UIImage.from(color: .blue, size: CGSize(width: 10, height: 10))

        // 5 entries but only 2 unique objects
        let animatedImage = UIImage.animatedImage(with: [frame1, frame1, frame2, frame1, frame2], duration: 1.0)!

        let expectedPixels = Int(animatedImage.kf.size.width * animatedImage.kf.size.height * animatedImage.kf.scale * animatedImage.kf.scale)
        let bytesPerPixel = animatedImage.kf.cgImage!.bitsPerPixel / 8
        let expectedCost = expectedPixels * bytesPerPixel * 2 // only 2 unique frames

        XCTAssertEqual(animatedImage.kf.images!.count, 5)
        XCTAssertEqual(animatedImage.kf.cost, expectedCost)
    }

    func testCostForAnimatedImageWithAllIdenticalFrames() {
        let frame = UIImage.from(color: .green, size: CGSize(width: 20, height: 20))

        // 10 entries all referencing the same object
        let frames = Array(repeating: frame, count: 10)
        let animatedImage = UIImage.animatedImage(with: frames, duration: 1.0)!

        let expectedPixels = Int(animatedImage.kf.size.width * animatedImage.kf.size.height * animatedImage.kf.scale * animatedImage.kf.scale)
        let bytesPerPixel = animatedImage.kf.cgImage!.bitsPerPixel / 8
        let singleFrameCost = expectedPixels * bytesPerPixel

        XCTAssertEqual(animatedImage.kf.images!.count, 10)
        XCTAssertEqual(animatedImage.kf.cost, singleFrameCost, "Cost should equal a single frame when all frames are identical")
    }
    #endif

    func testCostMatchesCacheCost() {
        let image = testImage
        XCTAssertEqual(image.cacheCost, image.kf.cost)

        let options = ImageCreatingOptions(preloadAll: true)
        let gifImage = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: options)!
        XCTAssertEqual(gifImage.cacheCost, gifImage.kf.cost)
    }

    func testCostForSingleFrameGIF() {
        let options = ImageCreatingOptions(preloadAll: true)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageSingleFrameGIFData, options: options)!

        let expectedPixels = Int(image.kf.size.width * image.kf.size.height * image.kf.scale * image.kf.scale)
        let bytesPerPixel = image.kf.cgImage!.bitsPerPixel / 8
        let singleFrameCost = expectedPixels * bytesPerPixel

        XCTAssertEqual(image.kf.cost, singleFrameCost)
    }

    #if os(macOS)
    // Issue 2651. https://github.com/onevcat/Kingfisher/issues/2651
    func testCostForCGImageBackedNSImageUsesBackingCGImagePixels() throws {
        let width = 64
        let height = 48
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let cgImage = try XCTUnwrap(context.makeImage())
        let expectedCost = width * height * (cgImage.bitsPerPixel / 8)

        let zeroSizeImage = NSImage(cgImage: cgImage, size: .zero)
        XCTAssertEqual(zeroSizeImage.kf.cost, expectedCost)
        XCTAssertEqual(zeroSizeImage.cacheCost, expectedCost)

        let pixelSizeImage = NSImage(cgImage: cgImage, size: CGSize(width: width, height: height))
        XCTAssertEqual(pixelSizeImage.kf.cost, expectedCost)
        XCTAssertEqual(pixelSizeImage.cacheCost, expectedCost)

        let scaledPointSizeImage = NSImage(cgImage: cgImage, size: CGSize(width: 10, height: 10))
        XCTAssertEqual(scaledPointSizeImage.kf.cost, expectedCost)
        XCTAssertEqual(scaledPointSizeImage.cacheCost, expectedCost)

        let cache = ImageCache(name: "test-cgimage-cost-\(UUID().uuidString)")
        defer { cache.clearMemoryCache() }
        cache.store(zeroSizeImage, forKey: "cgimage-cost", toDisk: false)
        XCTAssertEqual(cache.memoryStorage.totalCacheCost(), expectedCost)
    }

    // `cgImage` gives the representation that fits the image size on the screen. With a 1x, a 2x and a 4x
    // representation, it is never the largest one, on a 1x or a 2x screen.
    func testCostForMultiRepresentationImageUsesLargestBitmap() throws {
        let image = NSImage(size: CGSize(width: 16, height: 16))
        for pixels in [16, 32, 64] {
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixels,
                pixelsHigh: pixels,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: pixels * 4,
                bitsPerPixel: 32
            ))
            rep.size = CGSize(width: 16, height: 16)
            image.addRepresentation(rep)
        }
        let expectedCost = 64 * 64 * 4

        XCTAssertEqual(image.kf.cost, expectedCost)
        XCTAssertEqual(image.cacheCost, expectedCost)
    }

    func testCostForDecodedMultiPageTIFFUsesLargestPage() throws {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.tiff" as CFString, 3, nil))
        for pixels in [16, 32, 256] {
            let context = try XCTUnwrap(CGContext(
                data: nil,
                width: pixels,
                height: pixels,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let image = try XCTUnwrap(KingfisherWrapper.image(data: data as Data, options: ImageCreatingOptions()))
        XCTAssertEqual(image.representations.count, 3)
        let bytesPerPixel = try XCTUnwrap(image.kf.cgImage).bitsPerPixel / 8
        XCTAssertEqual(image.kf.cost, 256 * 256 * bytesPerPixel)
    }

    // `NSImage(cgImage:size:)` reports its pixel size in screen backing pixels, and not in the pixels of `cgImage`.
    func testSizeForCGImageBackedNSImageUsesBackingCGImagePixels() throws {
        let cgImage = try XCTUnwrap(KFCrossPlatformImage.quadrants(blockSize: 16).kf.cgImage)
        let pixelSize = CGSize(width: cgImage.width, height: cgImage.height)

        XCTAssertEqual(NSImage(cgImage: cgImage, size: .zero).kf.size, pixelSize)
        XCTAssertEqual(NSImage(cgImage: cgImage, size: pixelSize).kf.size, pixelSize)
        XCTAssertEqual(NSImage(cgImage: cgImage, size: CGSize(width: 10, height: 10)).kf.size, pixelSize)
    }

    func testImageOperationsForCGImageBackedNSImageMatchBitmapImage() throws {
        let bitmapImage = KFCrossPlatformImage.quadrants(blockSize: 16)
        let cgImage = try XCTUnwrap(bitmapImage.kf.cgImage)
        let cgImageBacked = NSImage(cgImage: cgImage, size: CGSize(width: 10, height: 10))

        let operations: [(String, (KFCrossPlatformImage) -> KFCrossPlatformImage)] = [
            ("crop", { $0.kf.crop(to: CGSize(width: 16, height: 16), anchorOn: CGPoint(x: 0.5, y: 0.5)) }),
            ("blur", { $0.kf.blurred(withRadius: 2) }),
            ("resize", { $0.kf.resize(to: CGSize(width: 16, height: 16)) }),
        ]
        for (name, operation) in operations {
            let expected = try XCTUnwrap(operation(bitmapImage).pixelRows(), name)
            let result = try XCTUnwrap(operation(cgImageBacked).pixelRows(), name)
            XCTAssertEqual(result, expected, name)
        }
    }

    func testSVGImageSize() {
        let svgString = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg width="100px" height="200px" viewBox="0 0 100 200" version="1.1" xmlns="http://www.w3.org/2000/svg">
            <rect width="100" height="200" fill="red"/>
        </svg>
        """
        
        guard let data = svgString.data(using: .utf8),
              let image = NSImage(data: data)
        else {
            XCTFail("Failed to create image from SVG data")
            return
        }
        
        let size = image.kf.size
        XCTAssertEqual(size.width, 100)
        XCTAssertEqual(size.height, 200)
    }
    #endif
}

#if !os(watchOS)

#if canImport(UIKit)
import UIKit
#endif

final class AnimatedImageViewAnimatorTests: XCTestCase {

    func testAnimatorPurgeFramesKeepsCurrentFrameByDefault() {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")

        #if os(macOS)
        let contentMode: KFCrossPlatformContentMode = .scaleAxesIndependently
        #else
        let contentMode: KFCrossPlatformContentMode = .scaleToFill
        #endif

        let animator = AnimatedImageView.Animator(
            imageSource: source,
            contentMode: contentMode,
            size: CGSize(width: 40, height: 40),
            imageSize: CGSize(width: 40, height: 40),
            imageScale: 1,
            framePreloadCount: 2,
            repeatCount: .infinite,
            preloadQueue: queue
        )

        animator.prepareFramesAsynchronously()
        queue.sync { }

        XCTAssertNotNil(animator.frame(at: 0))
        XCTAssertNotNil(animator.frame(at: 1))

        animator.purgeFrames()
        queue.sync { }

        XCTAssertNotNil(animator.frame(at: 0))
        XCTAssertNil(animator.frame(at: 1))
    }

    func testAnimatorPurgeFramesCanPurgeCurrentFrame() {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")

        #if os(macOS)
        let contentMode: KFCrossPlatformContentMode = .scaleAxesIndependently
        #else
        let contentMode: KFCrossPlatformContentMode = .scaleToFill
        #endif

        let animator = AnimatedImageView.Animator(
            imageSource: source,
            contentMode: contentMode,
            size: CGSize(width: 40, height: 40),
            imageSize: CGSize(width: 40, height: 40),
            imageScale: 1,
            framePreloadCount: 2,
            repeatCount: .infinite,
            preloadQueue: queue
        )

        animator.prepareFramesAsynchronously()
        queue.sync { }

        XCTAssertNotNil(animator.frame(at: 0))

        animator.purgeFrames(keepCurrentFrame: false)
        queue.sync { }

        XCTAssertNil(animator.frame(at: 0))
    }

    func testFrameSourceDownsamplesToFitMaxSize() {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        let frameSource = CGImageFrameSource(data: testImageGIFData, imageSource: source, options: nil)

        let original = frameSource.frame(at: 0, maxSize: nil)
        XCTAssertEqual(original?.width, 365)
        XCTAssertEqual(original?.height, 360)

        for maxSize in [CGSize(width: 40, height: 40), CGSize(width: 100, height: 20), CGSize(width: 20, height: 100)] {
            let frame = frameSource.frame(at: 0, maxSize: maxSize)
            XCTAssertNotNil(frame, "\(maxSize)")
            XCTAssertLessThanOrEqual(CGFloat(frame?.width ?? .max), maxSize.width, "\(maxSize)")
            XCTAssertLessThanOrEqual(CGFloat(frame?.height ?? .max), maxSize.height, "\(maxSize)")
            XCTAssertGreaterThanOrEqual(CGFloat(frame?.height ?? 0), min(maxSize.width, maxSize.height) - 1, "\(maxSize)")
        }
    }

    func testDownsampledFramesMatchFullFrameRendering() throws {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(testImageGIFData as CFData, nil))
        let frameSource = CGImageFrameSource(data: testImageGIFData, imageSource: source, options: nil)

        func pixels(of image: CGImage, width: Int, height: Int) throws -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(CGContext(
                    data: buffer.baseAddress, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            return bytes
        }

        for index in 0..<frameSource.frameCount {
            let original = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            let thumbnail = try XCTUnwrap(frameSource.frame(at: index, maxSize: CGSize(width: 40, height: 40)))
            let expected = try pixels(of: original, width: thumbnail.width, height: thumbnail.height)
            let actual = try pixels(of: thumbnail, width: thumbnail.width, height: thumbnail.height)
            XCTAssertTrue(actual == expected, "Frame \(index) should preserve the composited pixels")
        }
    }

    func testFrameSourceKeepsOriginalSizeWhenMaxSizeDoesNotLimit() {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        let frameSource = CGImageFrameSource(data: testImageGIFData, imageSource: source, options: nil)

        for maxSize in [CGSize(width: 1000, height: 1000), CGSize(width: 0, height: 1), CGSize(width: 40, height: 0)] {
            let frame = frameSource.frame(at: 0, maxSize: maxSize)
            XCTAssertEqual(frame?.width, 365, "\(maxSize)")
            XCTAssertEqual(frame?.height, 360, "\(maxSize)")
        }
    }

    func testFrameSourceDownsamplesEveryFrame() {
        let source = CGImageSourceCreateWithData(testImageGIFData as CFData, nil)!
        let frameSource = CGImageFrameSource(data: testImageGIFData, imageSource: source, options: nil)
        XCTAssertGreaterThan(frameSource.frameCount, 1)

        for index in 0..<frameSource.frameCount {
            let frame = frameSource.frame(at: index, maxSize: CGSize(width: 40, height: 40))
            XCTAssertLessThanOrEqual(frame?.width ?? .max, 40, "Frame \(index) should fit in the max size")
            XCTAssertLessThanOrEqual(frame?.height ?? .max, 40, "Frame \(index) should fit in the max size")
        }
    }

    func testFrameSizingFollowsContentMode() {
        typealias Animator = AnimatedImageView.Animator
        let wide = CGSize(width: 800, height: 200)
        let target = CGSize(width: 120, height: 120)
        let square = CGSize(width: 300, height: 300)

        #if os(macOS)
        let fill: KFCrossPlatformContentMode = .scaleAxesIndependently
        let fit: KFCrossPlatformContentMode = .scaleProportionallyDown
        let unscaled: KFCrossPlatformContentMode = .scaleNone
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: .scaleProportionallyUpOrDown, needsPrescaling: true),
            .limited(CGSize(width: 120, height: 30))
        )
        #else
        let fill: KFCrossPlatformContentMode = .scaleAspectFill
        let fit: KFCrossPlatformContentMode = .scaleAspectFit
        let unscaled: KFCrossPlatformContentMode = .center
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: .scaleToFill, needsPrescaling: true),
            .limited(CGSize(width: 480, height: 120))
        )
        #endif

        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: fill, needsPrescaling: true),
            .limited(CGSize(width: 480, height: 120))
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: fit, needsPrescaling: true),
            .limited(CGSize(width: 120, height: 30))
        )
        XCTAssertEqual(
            Animator.frameSizing(
                imageSize: CGSize(width: 1, height: 10_000), targetSize: square, contentMode: fit, needsPrescaling: true
            ),
            .limited(CGSize(width: 1, height: 300))
        )
        XCTAssertEqual(
            Animator.frameSizing(
                imageSize: CGSize(width: 10_000, height: 1), targetSize: square, contentMode: fit, needsPrescaling: true
            ),
            .limited(CGSize(width: 300, height: 1))
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: unscaled, needsPrescaling: true),
            .original
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: square, contentMode: fill, needsPrescaling: true),
            .original
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: CGSize(width: 0, height: 120), contentMode: fill, needsPrescaling: true),
            .pending
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: .zero, contentMode: unscaled, needsPrescaling: true),
            .original
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: target, contentMode: fill, needsPrescaling: false),
            .original
        )
        XCTAssertEqual(
            Animator.frameSizing(imageSize: wide, targetSize: .zero, contentMode: fill, needsPrescaling: false),
            .original
        )
    }

    func testFrameSizingOnlyGrows() {
        typealias FrameSizing = AnimatedImageView.Animator.FrameSizing
        let small = FrameSizing.limited(CGSize(width: 40, height: 40))
        let large = FrameSizing.limited(CGSize(width: 60, height: 60))

        XCTAssertEqual(small.growing(to: large), large)
        XCTAssertNil(large.growing(to: small))
        XCTAssertNil(large.growing(to: large))
        XCTAssertNil(large.growing(to: .pending))
        XCTAssertEqual(FrameSizing.pending.growing(to: small), small)
        XCTAssertEqual(small.growing(to: .original), .original)
        XCTAssertNil(FrameSizing.original.growing(to: large))
        XCTAssertNil(FrameSizing.pending.growing(to: .pending))
        XCTAssertNil(small.growing(to: .limited(CGSize(width: 40.5, height: 40.5))))
    }

    func testAnimatorDownsamplesFramesToTargetSize() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }

        let frame = animator.frame(at: 0)?.kf.cgImage
        XCTAssertEqual(frame?.width, 41)
        XCTAssertEqual(frame?.height, 40, "The short side of the frame should fill the target")
        XCTAssertFalse(maxSizes.value.isEmpty)
        XCTAssertFalse(maxSizes.value.contains(nil), "Frames should not be decoded at the original size")
    }

    func testAnimatorDecodesEnoughPixelsToFillTarget() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(
            data: makeAnimatedImageData(size: CGSize(width: 800, height: 200), frameCount: 2),
            imageSize: CGSize(width: 800, height: 200),
            maxSizes: maxSizes,
            size: CGSize(width: 120, height: 120),
            queue: queue
        )

        animator.prepareFramesAsynchronously()
        queue.sync { }

        let frame = animator.frame(at: 0)?.kf.cgImage
        XCTAssertEqual(frame?.width, 480)
        XCTAssertEqual(frame?.height, 120, "The short side of the frame should fill the target")
    }

    func testAnimatorDecodesLargerFramesWhenTargetGrows() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }
        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.width, 41)

        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(animator.currentFrameIndex, 0)
        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 60)
        XCTAssertEqual(animator.frame(at: 1)?.kf.cgImage?.height, 60)

        let decodeCount = maxSizes.value.count
        animator.updateTargetSize(CGSize(width: 20, height: 20), contentMode: fillContentMode)
        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(maxSizes.value.count, decodeCount, "Frames should not be decoded again when they are large enough")
        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 60)
    }

    func testAnimatorReloadsFramesFromCurrentFrame() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }
        for index in 1...4 {
            animator.currentFrameIndex = index
            queue.sync { }
        }
        XCTAssertNil(animator.frame(at: 0))

        let decodeCount = maxSizes.value.count
        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(animator.currentFrameIndex, 4)
        XCTAssertEqual(animator.frame(at: 4)?.kf.cgImage?.height, 60)
        XCTAssertEqual(animator.frame(at: 5)?.kf.cgImage?.height, 60)
        XCTAssertNil(animator.frame(at: 0), "Frames out of the buffer should not be decoded again")
        XCTAssertNil(animator.frame(at: 3), "Frames out of the buffer should not be decoded again")
        XCTAssertEqual(maxSizes.value.count - decodeCount, 2)
    }

    func testAnimatorReleasesFramesOutOfBufferWhenTargetGrows() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }
        animator.currentFrameIndex = 4
        queue.sync { }
        XCTAssertNotNil(animator.frame(at: 1))

        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertNil(animator.frame(at: 1), "Frames out of the buffer should be released")
        XCTAssertEqual(animator.frame(at: 5)?.kf.cgImage?.height, 60)
    }

    func testAnimatorDoesNotDecodePurgedFramesWhenTargetGrows() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }
        animator.purgeFrames()
        queue.sync { }

        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 60)
        XCTAssertNil(animator.frame(at: 1), "Purged frames should stay purged")
    }

    func testAnimatorDoesNotReloadFramesSetUpForNewTarget() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)

        queue.suspend()
        animator.prepareFramesAsynchronously()
        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.resume()
        queue.sync { }

        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 60)
        XCTAssertEqual(maxSizes.value.count, 2, "Frames should be decoded once")
    }

    @MainActor
    func testAnimatorAsksToDisplayReloadedCurrentFrame() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)
        let delegate = ReloadRecordingAnimatorDelegate()
        animator.delegate = delegate

        animator.prepareFramesAsynchronously()
        queue.sync { }
        delegate.reloaded = expectation(description: "Current frame reloaded")

        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        wait(for: [delegate.reloaded!], timeout: 3)

        XCTAssertEqual(animator.frame(at: animator.currentFrameIndex)?.kf.cgImage?.height, 60)
    }

    func testAnimatorDoesNotDecodeFramesUntilTargetHasArea() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 0, height: 1), queue: queue)

        animator.prepareFramesAsynchronously()
        queue.sync { }

        XCTAssertEqual(animator.frameSizing, .pending)
        XCTAssertEqual(maxSizes.value.count, 0)
        XCTAssertNil(animator.frame(at: 0))
        XCTAssertGreaterThan(animator.loopDuration, 0)

        animator.updateTargetSize(CGSize(width: 40, height: 40), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 40)
        XCTAssertFalse(maxSizes.value.contains(nil), "Frames should not be decoded at the original size")
    }

    func testAnimatorFillsInitialBufferAfterConsecutiveLayoutChanges() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(
            data: makeAnimatedImageData(size: CGSize(width: 100, height: 100), frameCount: 2),
            imageSize: CGSize(width: 100, height: 100),
            maxSizes: maxSizes,
            size: .zero,
            queue: queue
        )
        animator.prepareFramesAsynchronously()
        queue.sync { }

        queue.suspend()
        animator.updateTargetSize(CGSize(width: 40, height: 40), contentMode: fillContentMode)
        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.resume()
        queue.sync { }

        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.height, 60)
        XCTAssertEqual(animator.frame(at: 1)?.kf.cgImage?.height, 60)
        XCTAssertEqual(maxSizes.value.count, 2)
    }

    func testCancelledAnimatorStopsAnActivePreloadBatch() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let cancellingAnimator = LockIsolated<AnimatedImageView.Animator?>(nil)
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(
            maxSizes: maxSizes,
            size: CGSize(width: 40, height: 40),
            queue: queue,
            framePreloadCount: 3,
            onFrame: { cancellingAnimator.value?.cancel() }
        )
        animator.prepareFramesAsynchronously()
        queue.sync { }
        let initialDecodeCount = maxSizes.value.count
        cancellingAnimator.setValue(animator)
        defer { cancellingAnimator.setValue(nil) }

        animator.currentFrameIndex = 4
        queue.sync { }

        XCTAssertEqual(maxSizes.value.count - initialDecodeCount, 1,
                       "Only the frame in flight should finish after cancellation")
    }

    func testAnimatorWithoutPrescalingDecodesOriginalFrames() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(maxSizes: maxSizes, size: CGSize(width: 40, height: 40), queue: queue)
        animator.needsPrescaling = false

        animator.prepareFramesAsynchronously()
        queue.sync { }

        XCTAssertEqual(animator.frameSizing, .original)
        XCTAssertEqual(animator.frame(at: 0)?.kf.cgImage?.width, 365)
        XCTAssertFalse(maxSizes.value.isEmpty)
        XCTAssertEqual(maxSizes.value.compactMap { $0 }, [])

        let decodeCount = maxSizes.value.count
        animator.updateTargetSize(CGSize(width: 20, height: 20), contentMode: fillContentMode)
        animator.updateTargetSize(.zero, contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(maxSizes.value.count, decodeCount)
    }

    func testCancelledAnimatorStopsDecodingFrames() {
        let maxSizes = LockIsolated<[CGSize?]>([])
        let cancellingAnimator = LockIsolated<AnimatedImageView.Animator?>(nil)
        let queue = DispatchQueue(label: "com.onevcat.KingfisherTests.AnimatorPreload")
        let animator = makeAnimator(
            maxSizes: maxSizes,
            size: CGSize(width: 40, height: 40),
            queue: queue,
            onFrame: { cancellingAnimator.value?.cancel() }
        )
        cancellingAnimator.setValue(animator)
        defer { cancellingAnimator.setValue(nil) }

        animator.prepareFramesAsynchronously()
        queue.sync { }

        XCTAssertEqual(maxSizes.value.count, 1, "No frame should be decoded after the animator is cancelled")

        animator.updateTargetSize(CGSize(width: 60, height: 60), contentMode: fillContentMode)
        queue.sync { }

        XCTAssertEqual(maxSizes.value.count, 1, "No frame should be decoded after the animator is cancelled")
    }

    private var fillContentMode: KFCrossPlatformContentMode {
        #if os(macOS)
        return .scaleAxesIndependently
        #else
        return .scaleToFill
        #endif
    }

    private func makeAnimator(
        data: Data = testImageGIFData,
        imageSize: CGSize = CGSize(width: 365, height: 360),
        maxSizes: LockIsolated<[CGSize?]>,
        size: CGSize,
        queue: DispatchQueue,
        framePreloadCount: Int = 1,
        onFrame: (@Sendable () -> Void)? = nil
    ) -> AnimatedImageView.Animator {
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        let frameSource = RecordingFrameSource(
            base: CGImageFrameSource(data: nil, imageSource: source, options: nil),
            maxSizes: maxSizes,
            onFrame: onFrame
        )
        return AnimatedImageView.Animator(
            frameSource: frameSource,
            contentMode: fillContentMode,
            size: size,
            imageSize: imageSize,
            imageScale: 1,
            framePreloadCount: framePreloadCount,
            repeatCount: .infinite,
            preloadQueue: queue
        )
    }

    private func makeAnimatedImageData(size: CGSize, frameCount: Int) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, frameCount, nil)!
        let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        for index in 0..<frameCount {
            context.setFillColor(red: CGFloat(index % 2), green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
            CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        }
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}

final class AnimatedImageViewLayoutTests: XCTestCase {

    #if os(macOS)
    @MainActor
    func testAnimatedImageViewFollowsFrameSizeWithoutRebuildingAnimator() {
        let imageView = AnimatedImageView(frame: .zero)
        imageView.imageScaling = .scaleAxesIndependently
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: .init())
        defer { imageView.image = nil }

        let animator = imageView.animator
        XCTAssertNotNil(animator)
        XCTAssertEqual(animator?.frameSizing, .pending)

        imageView.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        guard case .limited(let small)? = imageView.animator?.frameSizing else {
            return XCTFail("Frames should be limited to the view size")
        }

        imageView.frame = CGRect(x: 0, y: 0, width: 60, height: 60)
        guard case .limited(let large)? = imageView.animator?.frameSizing else {
            return XCTFail("Frames should be limited to the view size")
        }
        XCTAssertGreaterThan(large.width, small.width)

        imageView.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        XCTAssertEqual(imageView.animator?.frameSizing, .limited(large))

        imageView.imageScaling = .scaleNone
        XCTAssertEqual(imageView.animator?.frameSizing, .original)
        XCTAssertTrue(animator === imageView.animator, "Layout should not restart the animation")
    }

    @MainActor
    func testAnimatedImageViewUsesWindowBackingScale() {
        let window = ScaledWindow(
            contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        imageView.imageScaling = .scaleAxesIndependently
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: .init())
        defer { imageView.image = nil }

        window.contentView?.addSubview(imageView)

        XCTAssertEqual(imageView.animator?.frameSizing, .limited(CGSize(width: 122, height: 120)))
    }

    @MainActor
    func testReplacingImageCancelsPreviousAnimator() {
        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: .init())
        let animator = imageView.animator
        XCTAssertEqual(animator?.isCancelled, false)

        imageView.image = nil

        XCTAssertEqual(animator?.isCancelled, true)
    }
    #else
    @MainActor
    func testStillImageAfterAnimatedImageKeepsItsOrientation() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let cgImage = try XCTUnwrap(
            UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20), format: format).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
                UIColor.blue.setFill()
                context.fill(CGRect(x: 20, y: 0, width: 20, height: 20))
            }.cgImage
        )
        let photo = UIImage(cgImage: cgImage, scale: 1, orientation: .right)

        func render(_ imageView: UIImageView) -> UIImage {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            window.isHidden = false
            imageView.frame = CGRect(x: 0, y: 0, width: 20, height: 40)
            window.addSubview(imageView)

            imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
                data: testImageGIFData, options: .init()
            )
            window.layoutIfNeeded()
            if imageView is AnimatedImageView {
                XCTAssertTrue(imageView.isAnimating)
            }

            imageView.image = photo
            XCTAssertFalse(imageView.isAnimating)
            window.layoutIfNeeded()
            imageView.layer.displayIfNeeded()

            return UIGraphicsImageRenderer(bounds: imageView.bounds, format: format).image {
                imageView.layer.render(in: $0.cgContext)
            }
        }

        XCTAssertEqual(render(AnimatedImageView()).pngData(), render(UIImageView()).pngData())
    }

    @MainActor
    func testAnimatedImageViewInheritsAllInitializers() {
        let image = KFCrossPlatformImage(data: testImageData)!
        let frame = CGRect(x: 0, y: 0, width: 40, height: 40)

        XCTAssertEqual(AnimatedImageView().frame, .zero)
        XCTAssertEqual(AnimatedImageView(frame: frame).frame, frame)
        XCTAssertTrue(AnimatedImageView(image: image).image === image)
        XCTAssertTrue(AnimatedImageView(image: image, highlightedImage: nil).image === image)
    }

    @MainActor
    func testAnimatedImageViewFollowsLayoutWithoutRebuildingAnimator() {
        let imageView = AnimatedImageView()
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        defer { imageView.image = nil }

        let animator = imageView.animator
        XCTAssertNotNil(animator)
        XCTAssertEqual(animator?.frameSizing, .pending)

        layout(imageView, size: CGSize(width: 40, height: 40))
        guard case .limited(let small)? = imageView.animator?.frameSizing else {
            return XCTFail("Frames should be limited to the view size")
        }

        layout(imageView, size: CGSize(width: 60, height: 60))
        guard case .limited(let large)? = imageView.animator?.frameSizing else {
            return XCTFail("Frames should be limited to the view size")
        }
        XCTAssertGreaterThan(large.width, small.width)

        layout(imageView, size: CGSize(width: 20, height: 20))
        XCTAssertEqual(imageView.animator?.frameSizing, .limited(large))

        imageView.contentMode = .center
        XCTAssertEqual(imageView.animator?.frameSizing, .original)
        XCTAssertTrue(animator === imageView.animator, "Layout should not restart the animation")
    }

    @MainActor
    func testAnimatedImageViewWithoutPrescalingIgnoresLayout() {
        let imageView = AnimatedImageView()
        imageView.needsPrescaling = false
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        defer { imageView.image = nil }

        let animator = imageView.animator
        XCTAssertEqual(animator?.frameSizing, .original)

        layout(imageView, size: CGSize(width: 40, height: 40))
        layout(imageView, size: CGSize(width: 60, height: 60))

        XCTAssertEqual(imageView.animator?.frameSizing, .original)
        XCTAssertTrue(animator === imageView.animator)
    }

    @MainActor
    func testReplacingImageCancelsPreviousAnimator() {
        let imageView = AnimatedImageView()
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        let animator = imageView.animator
        XCTAssertEqual(animator?.isCancelled, false)

        imageView.image = nil

        XCTAssertEqual(animator?.isCancelled, true)
    }

    #if os(iOS)
    @MainActor
    func testLayoutDoesNotRestartStoppedAnimation() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()

        let imageView = AnimatedImageView()
        host.view.addSubview(imageView)
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        defer { imageView.image = nil }
        XCTAssertTrue(imageView.isAnimating)

        imageView.stopAnimating()
        layout(imageView, size: CGSize(width: 40, height: 40))

        XCTAssertFalse(imageView.isAnimating)
    }

    @MainActor
    func testPlayingViewLeavesPendingSizingWithoutLayoutSubviews() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()

        let imageView = LayoutSkippingAnimatedImageView()
        host.view.addSubview(imageView)
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        defer { imageView.image = nil }
        XCTAssertEqual(imageView.animator?.frameSizing, .pending)

        layout(imageView, size: CGSize(width: 40, height: 40))
        let sized = expectation(description: "The frame sizing is resolved")
        poll(until: { MainActor.runUnsafely { imageView.animator?.frameSizing != .pending } }) { sized.fulfill() }
        wait(for: [sized], timeout: 3)
    }
    #endif

    @MainActor
    private func layout(_ view: UIView, size: CGSize) {
        view.frame = CGRect(origin: .zero, size: size)
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }
    #endif
}

@MainActor
private final class ReloadRecordingAnimatorDelegate: AnimatorDelegate {
    var reloaded: XCTestExpectation?

    func animator(_ animator: AnimatedImageView.Animator, didPlayAnimationLoops count: UInt) {}

    func animatorDidReloadCurrentFrame(_ animator: AnimatedImageView.Animator) {
        reloaded?.fulfill()
    }
}

#if os(macOS)
private final class ScaledWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 3 }
}
#elseif os(iOS)
private final class LayoutSkippingAnimatedImageView: AnimatedImageView {
    override func layoutSubviews() {}
}
#endif

private struct RecordingFrameSource: ImageFrameSource {
    let base: CGImageFrameSource
    let maxSizes: LockIsolated<[CGSize?]>
    let onFrame: (@Sendable () -> Void)?

    var data: Data? { base.data }
    var frameCount: Int { base.frameCount }

    func frame(at index: Int, maxSize: CGSize?) -> CGImage? {
        maxSizes.withValue { $0.append(maxSize) }
        onFrame?()
        return base.frame(at: index, maxSize: maxSize)
    }

    func duration(at index: Int) -> TimeInterval {
        base.duration(at: index)
    }
}

#if os(iOS)

final class AnimatedImageViewBackgroundPurgeTests: XCTestCase {

    @MainActor
    func testPurgeFramesOnBackgroundStopsAnimation() {
        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        imageView.purgeFramesOnBackground = true
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )

        imageView.startAnimating()
        XCTAssertTrue(imageView.isAnimating)

        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertFalse(imageView.isAnimating)
    }

    @MainActor
    func testPurgeFramesOnBackgroundCanResumeOnForegroundWhenViewAttached() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()

        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        imageView.purgeFramesOnBackground = true
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        host.view.addSubview(imageView)

        imageView.startAnimating()
        XCTAssertTrue(imageView.isAnimating)

        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertFalse(imageView.isAnimating)

        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(imageView.isAnimating)

        // Stopped while in background.
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        imageView.stopAnimating()
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertFalse(imageView.isAnimating)
    }

    @MainActor
    func testFramesPurgedWhilePausedAreDecodedAgainWhenResumed() {
        assertAllFramesPlayAfterResume { imageView in
            imageView.stopAnimating()
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        }
    }

    @MainActor
    func testFramesPurgedBeforePausingInBackgroundAreDecodedAgainWhenResumed() {
        assertAllFramesPlayAfterResume { imageView in
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            imageView.stopAnimating()
        }
    }

    @MainActor
    func testStartingInBackgroundWaitsForForeground() {
        assertAllFramesPlayAfterResume(resumesInBackground: true) { imageView in
            imageView.stopAnimating()
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        }
    }

    @MainActor
    private func assertAllFramesPlayAfterResume(
        resumesInBackground: Bool = false,
        afterPausingInBackground pause: (AnimatedImageView) -> Void
    ) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        imageView.purgeFramesOnBackground = true
        imageView.image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        host.view.addSubview(imageView)

        // Collects the played frames that have an image.
        func waitForAllFrames(_ description: String) {
            var played: Set<Int> = []
            let allPlayed = expectation(description: description)
            poll(until: {
                if let animator = imageView.animator, animator.currentFrameImage != nil {
                    played.insert(animator.currentFrameIndex)
                }
                return played.count == 8
            }, then: { allPlayed.fulfill() })
            wait(for: [allPlayed], timeout: 5)
        }
        waitForAllFrames("All frames play before the background")

        pause(imageView)
        if resumesInBackground {
            imageView.startAnimating()
        }
        XCTAssertFalse(imageView.isAnimating)

        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        if !resumesInBackground {
            XCTAssertFalse(imageView.isAnimating)
            imageView.startAnimating()
        }
        XCTAssertTrue(imageView.isAnimating)
        waitForAllFrames("All frames play after resuming")
    }
}

#endif

#endif
