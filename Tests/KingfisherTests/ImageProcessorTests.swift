//
//  ImageProcessorTests.swift
//  Kingfisher
//
//  Created by onevcat on 2019/03/02.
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
@testable import Kingfisher

class ImageProcessorTests: XCTestCase {

    private var imageProcessors: [any ImageProcessor] {
        var processors: [any ImageProcessor] = [
            RoundCornerImageProcessor(cornerRadius: 5),
            BorderImageProcessor(border: Border(color: .red, lineWidth: 2)),
            ResizingImageProcessor(referenceSize: CGSize(width: 20, height: 30), mode: .aspectFit),
            BlurImageProcessor(blurRadius: 2),
            OverlayImageProcessor(overlay: .blue),
            TintImageProcessor(tint: .red),
            ColorControlsProcessor(brightness: 0.1, contrast: 1.2, saturation: 0.5, inputEV: 0.2),
            CroppingImageProcessor(size: CGSize(width: 20, height: 30))
        ]
        #if os(macOS)
        processors.append(CompositingImageProcessor(compositingOperation: .sourceOver))
        #else
        processors.append(BlendImageProcessor(blendMode: .normal))
        #endif
        return processors
    }

    func testImageProcessorsDecodeDataWithOptions() throws {
        let optionSets: [KingfisherOptionsInfo] = [
            [], [.scaleFactor(2)], [.scaleFactor(2), .onlyLoadFirstFrame], [.preloadAllAnimationData]
        ]
        for data in [testImageData, testImageGIFData] {
            for optionSet in optionSets {
                let options = KingfisherParsedOptionsInfo(optionSet)
                let decoded = try XCTUnwrap(DefaultImageProcessor.default.process(item: .data(data), options: options))
                for processor in imageProcessors {
                    let expected = try XCTUnwrap(processor.process(item: .image(decoded), options: options))
                    let actual = try XCTUnwrap(processor.process(item: .data(data), options: options))
                    XCTAssertEqual(actual.kf.scale, expected.kf.scale, processor.identifier)
                    XCTAssertTrue(actual.renderEqual(to: expected), "\(processor.identifier), \(data.kf.imageFormat), \(optionSet)")
                }
            }
        }
    }

    func testImageProcessorsRejectInvalidData() {
        let options = KingfisherParsedOptionsInfo(nil)
        for processor in imageProcessors {
            XCTAssertNil(processor.process(item: .data(Data()), options: options), processor.identifier)
        }
    }

    func testBorderProcessorPreservesInputImageScale() throws {
        let options = KingfisherParsedOptionsInfo([.scaleFactor(2)])
        let processor = BorderImageProcessor(border: Border())
        let result = try XCTUnwrap(processor.process(item: .image(testImage), options: options))

        XCTAssertEqual(result.size, testImage.size)
        XCTAssertEqual(result.kf.scale, testImage.kf.scale)
    }

    func testBorderImageProcessorIdentifier() {
        let border = Border(color: .red, lineWidth: 2, radius: .point(5), roundingCorners: .all)
        let processor = BorderImageProcessor(border: border)
        XCTAssertEqual(
            processor.identifier,
            "com.onevcat.Kingfisher.BorderImageProcessor((1.0,0.0,0.0,1.0)_2.0_5.0_)"
        )

        // Distinct inputs give distinct identifiers
        let pColor = BorderImageProcessor(border: Border(color: .blue, lineWidth: 2, radius: .point(5)))
        let pWidth = BorderImageProcessor(border: Border(color: .red, lineWidth: 4, radius: .point(5)))
        let pRadius = BorderImageProcessor(border: Border(color: .red, lineWidth: 2, radius: .widthFraction(0.5)))
        let pCorners = BorderImageProcessor(border: Border(color: .red, lineWidth: 2, radius: .point(5), roundingCorners: [.topLeft]))

        let allProcessors = [processor, pColor, pWidth, pRadius, pCorners]
        XCTAssertEqual(Set(allProcessors.map(\.identifier)).count, allProcessors.count)

        // Equal border configurations produce equal identifiers
        let pDuplicate = BorderImageProcessor(border: Border(color: .red, lineWidth: 2, radius: .point(5), roundingCorners: .all))
        XCTAssertEqual(processor.identifier, pDuplicate.identifier)

        // Differing alpha produces distinct identifiers
        let opaqueColor = KFCrossPlatformColor(red: 0, green: 0, blue: 0, alpha: 1.0)
        let translucentColor = KFCrossPlatformColor(red: 0, green: 0, blue: 0, alpha: 0.5)
        let pOpaque = BorderImageProcessor(border: Border(color: opaqueColor, lineWidth: 2, radius: .point(5)))
        let pTranslucent = BorderImageProcessor(border: Border(color: translucentColor, lineWidth: 2, radius: .point(5)))
        XCTAssertNotEqual(pOpaque.identifier, pTranslucent.identifier)

        // Colors differing by less than 0.01 produce distinct identifiers without key collisions
        let colorCloseA = KFCrossPlatformColor(red: 0.101, green: 0.5, blue: 0.5, alpha: 1.0)
        let colorCloseB = KFCrossPlatformColor(red: 0.104, green: 0.5, blue: 0.5, alpha: 1.0)
        let pCloseA = BorderImageProcessor(border: Border(color: colorCloseA, lineWidth: 2, radius: .point(5)))
        let pCloseB = BorderImageProcessor(border: Border(color: colorCloseB, lineWidth: 2, radius: .point(5)))
        XCTAssertNotEqual(pCloseA.identifier, pCloseB.identifier)

        // Colors without RGB components (such as pattern colors) do not crash. Their description contains only
        // memory addresses, so two pattern colors must never share an identifier.
        let red: [UInt8] = [255, 0, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let redPattern = KFCrossPlatformColor(patternImage: KFCrossPlatformImage.fromPixels([[red, red], [red, red]]))
        let bluePattern = KFCrossPlatformColor(patternImage: KFCrossPlatformImage.fromPixels([[blue, blue], [blue, blue]]))
        let pRedPattern = BorderImageProcessor(border: Border(color: redPattern, lineWidth: 2, radius: .point(5)))
        let pBluePattern = BorderImageProcessor(border: Border(color: bluePattern, lineWidth: 2, radius: .point(5)))
        let pRedPatternAgain = BorderImageProcessor(border: Border(color: redPattern, lineWidth: 2, radius: .point(5)))
        XCTAssertNotEqual(pRedPattern.identifier, pBluePattern.identifier)
        XCTAssertNotEqual(pRedPattern.identifier, pRedPatternAgain.identifier)
        // One processor keeps one identifier, so its cache lookup and store use the same key.
        XCTAssertEqual(pRedPattern.identifier, pRedPattern.identifier)

        #if os(iOS) || os(tvOS) || os(visionOS)
        // Separately constructed equivalent dynamic colors produce identical identifiers
        let c1 = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        let c2 = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        let dynamicBorder1 = Border(color: c1, lineWidth: 2, radius: .point(5))
        let dynamicBorder2 = Border(color: c2, lineWidth: 2, radius: .point(5))
        let dynamicProcessor1 = BorderImageProcessor(border: dynamicBorder1)
        let dynamicProcessor2 = BorderImageProcessor(border: dynamicBorder2)
        XCTAssertEqual(dynamicProcessor1.identifier, dynamicProcessor2.identifier)

        // Trait independence: identifier is computed at init time and does not fluctuate across trait changes
        let initialIdentifier = dynamicProcessor1.identifier
        UITraitCollection(userInterfaceStyle: .dark).performAsCurrent {
            XCTAssertEqual(dynamicProcessor1.identifier, initialIdentifier)
        }
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            XCTAssertEqual(dynamicProcessor1.identifier, initialIdentifier)
        }
        #endif
    }

    func testRoundCornerProcessorIdentifierUsesColorComponents() {
        func identifier(_ color: KFCrossPlatformColor?) -> String {
            RoundCornerImageProcessor(cornerRadius: 5, backgroundColor: color).identifier
        }
        let prefix = "com.onevcat.Kingfisher.RoundCornerImageProcessor(5.0)"
        let red = KFCrossPlatformColor(red: 1, green: 0, blue: 0, alpha: 1)
        let blue = KFCrossPlatformColor(red: 0, green: 0, blue: 1, alpha: 1)
        XCTAssertEqual(identifier(nil), prefix)
        XCTAssertEqual(identifier(red), prefix + "_(1.0,0.0,0.0,1.0)")

        #if !os(watchOS)
        // The description of a dynamic color has a memory address or a UUID, and no components. Equal dynamic colors
        // must share an identifier, and it must differ between light and dark mode.
        #if os(macOS)
        let colors = (0..<2).map { _ in NSColor(name: nil) { $0.name == .darkAqua ? blue : red } }
        func perform(inDarkMode: Bool, _ actions: () -> Void) {
            NSAppearance(named: inDarkMode ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance(actions)
        }
        #else
        let colors = (0..<2).map { _ in UIColor { $0.userInterfaceStyle == .dark ? blue : red } }
        func perform(inDarkMode: Bool, _ actions: () -> Void) {
            UITraitCollection(userInterfaceStyle: inDarkMode ? .dark : .light).performAsCurrent(actions)
        }
        #endif
        for color in colors {
            perform(inDarkMode: false) { XCTAssertEqual(identifier(color), prefix + "_(1.0,0.0,0.0,1.0)") }
            perform(inDarkMode: true) { XCTAssertEqual(identifier(color), prefix + "_(0.0,0.0,1.0,1.0)") }
        }
        #endif
    }

    func testRoundCornerProcessorUsesInputSizeBeforeScaling() throws {
        let options = KingfisherParsedOptionsInfo([.scaleFactor(2)])
        let processor = RoundCornerImageProcessor(cornerRadius: 5)
        let result = try XCTUnwrap(processor.process(item: .image(testImage), options: options))

        XCTAssertEqual(result.size, testImage.size)
        #if !os(macOS)
        XCTAssertEqual(result.kf.scale, 2)
        #endif
    }

    func testAspectFitProducesCroppableImageForExtremeAspectRatio() throws {
        let red: [UInt8] = [255, 0, 0, 255]
        let image = KFCrossPlatformImage.fromPixels(Array(repeating: [red], count: 10_000))
        let options = KingfisherParsedOptionsInfo(nil)
        let resize = ResizingImageProcessor(referenceSize: CGSize(width: 300, height: 300), mode: .aspectFit)

        let resized = try XCTUnwrap(resize.process(item: .image(image), options: options))
        _ = try XCTUnwrap(resized.kf.cgImage)
        XCTAssertEqual(resized.size, CGSize(width: 1, height: 300))

        let crop = CroppingImageProcessor(size: CGSize(width: 1, height: 100))
        let cropped = try XCTUnwrap(crop.process(item: .image(resized), options: options))
        XCTAssertEqual(cropped.size, CGSize(width: 1, height: 100))
        XCTAssertEqual(cropped.rgbaPixel(x: 0, y: 50), red)
    }

    // Issue 2097. https://github.com/onevcat/Kingfisher/issues/2097
    func testCroppingAfterResizingUsesResizedSize() throws {
        // A 64x64 image with a red 48x48 center and a blue border. After resizing to 32x32 the red area is
        // 4..<28, so a centered 16x16 crop (8..<24) is all red. A crop from the wrong origin picks up blue.
        let red: [UInt8] = [255, 0, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let image = KFCrossPlatformImage.fromPixels((0..<64).map { y in
            (0..<64).map { x in (8..<56).contains(x) && (8..<56).contains(y) ? red : blue }
        })
        let options = KingfisherParsedOptionsInfo(nil)

        let resized = try XCTUnwrap(
            ResizingImageProcessor(referenceSize: CGSize(width: 32, height: 32)).process(item: .image(image), options: options)
        )
        let resizedCGImage = try XCTUnwrap(resized.kf.cgImage)
        XCTAssertEqual(resized.size, CGSize(width: 32, height: 32))
        XCTAssertEqual(CGFloat(resizedCGImage.width), resized.size.width * resized.kf.scale)
        XCTAssertEqual(CGFloat(resizedCGImage.height), resized.size.height * resized.kf.scale)
        #if os(macOS)
        let rep = try XCTUnwrap(resized.representations.first)
        XCTAssertEqual(rep.pixelsWide, resizedCGImage.width)
        XCTAssertEqual(rep.pixelsHigh, resizedCGImage.height)
        #endif

        let result = try XCTUnwrap(
            CroppingImageProcessor(size: CGSize(width: 16, height: 16)).process(item: .image(resized), options: options)
        )
        XCTAssertEqual(result.size, CGSize(width: 16, height: 16))
        let cgImage = try XCTUnwrap(result.kf.cgImage)
        XCTAssertEqual(cgImage.width, 16 * Int(result.kf.scale))
        XCTAssertEqual(cgImage.height, 16 * Int(result.kf.scale))
        let pixels = try XCTUnwrap(result.pixelRows()).flatMap { $0 }
        XCTAssertTrue(pixels.allSatisfy { $0 == red }, "The crop should come from the red center of the resized image")
    }

    // Issue 2097. https://github.com/onevcat/Kingfisher/issues/2097
    func testCroppingNonSquareImageAfterResizingWithEdgeAnchor() throws {
        // A 64x32 image, red where x < 24 and 4 <= y < 28, blue elsewhere. After resizing to 32x16 the red
        // area is x < 12, 2 <= y < 14, so an 8x8 crop anchored on the left edge (4..<12 vertically) is all red.
        // A crop from the wrong origin picks up blue.
        let red: [UInt8] = [255, 0, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let image = KFCrossPlatformImage.fromPixels((0..<32).map { y in
            (0..<64).map { x in x < 24 && (4..<28).contains(y) ? red : blue }
        })
        let options = KingfisherParsedOptionsInfo(nil)

        let resized = try XCTUnwrap(
            ResizingImageProcessor(referenceSize: CGSize(width: 32, height: 16)).process(item: .image(image), options: options)
        )
        XCTAssertEqual(resized.size, CGSize(width: 32, height: 16))

        let result = try XCTUnwrap(
            CroppingImageProcessor(size: CGSize(width: 8, height: 8), anchor: CGPoint(x: 0, y: 0.5))
                .process(item: .image(resized), options: options)
        )
        XCTAssertEqual(result.size, CGSize(width: 8, height: 8))
        let cgImage = try XCTUnwrap(result.kf.cgImage)
        XCTAssertEqual(cgImage.width, 8 * Int(result.kf.scale))
        XCTAssertEqual(cgImage.height, 8 * Int(result.kf.scale))
        let pixels = try XCTUnwrap(result.pixelRows()).flatMap { $0 }
        XCTAssertTrue(pixels.allSatisfy { $0 == red }, "The crop should come from the red left edge of the resized image")
    }

    // Issue 1125. https://github.com/onevcat/Kingfisher/issues/1125
    func testDownsamplingSizes() {
        XCTAssertEqual(testImage.size, CGSize(width: 64, height: 64))

        let emptyOption = KingfisherParsedOptionsInfo(nil)

        let targetSize = CGSize(width: 20, height: 40)
        let downsamplingProcessor = DownsamplingImageProcessor(size: targetSize)

        let resultFromData = downsamplingProcessor.process(item: .data(testImageData), options: emptyOption)
        XCTAssertEqual(resultFromData!.size, CGSize(width: 40, height: 40))

        let resultFromImage = downsamplingProcessor.process(item: .image(testImage), options: emptyOption)
        XCTAssertEqual(resultFromImage!.size, CGSize(width: 40, height: 40))
    }

    func testProcessorConcating() {
        let p1 = BlurImageProcessor(blurRadius: 10)
        let p2 = RoundCornerImageProcessor(cornerRadius: 10)
        let p3 = TintImageProcessor(tint: .blue)

        let two = p1 |> p2
        let three = p1 |> p2 |> p3

        XCTAssertNotNil(two)
        XCTAssertNotNil(three)
    }
    
    func testParsingColorRGBA() throws {
        let sRGB = KFCrossPlatformColor(red: 0.5, green: 0.6, blue: 0.7, alpha: 0.8)
        let rgba = try XCTUnwrap(sRGB.rgbaComponents)
        XCTAssertEqual(rgba.r, 0.5, accuracy: 0.01)
        XCTAssertEqual(rgba.g, 0.6, accuracy: 0.01)
        XCTAssertEqual(rgba.b, 0.7, accuracy: 0.01)
        XCTAssertEqual(rgba.a, 0.8, accuracy: 0.01)
        
        let extended = KFCrossPlatformColor(displayP3Red: 0, green: 1, blue: 0, alpha: 0.8)
        let rgbaExt = try XCTUnwrap(extended.rgbaComponents)
        // extended sRGB
        XCTAssertTrue(rgbaExt.r < 0)
        XCTAssertTrue(rgbaExt.g > 1)
        XCTAssertTrue(rgbaExt.b < 0)
        XCTAssertEqual(rgbaExt.a, 0.8)
        
        let blackWhite = KFCrossPlatformColor(white: 0.3, alpha: 1.0)
        let rgbaBlackWhite = try XCTUnwrap(blackWhite.rgbaComponents)
        XCTAssertEqual(rgbaBlackWhite.r, 0.3, accuracy: 0.01)
        XCTAssertEqual(rgbaBlackWhite.g, 0.3, accuracy: 0.01)
        XCTAssertEqual(rgbaBlackWhite.b, 0.3, accuracy: 0.01)
        XCTAssertEqual(rgbaBlackWhite.a, 1.0, accuracy: 0.01)

        let pattern = KFCrossPlatformColor(patternImage: testImage)
        XCTAssertNil(pattern.rgbaComponents)
    }

    func testFlippingProcessorIdentifier() {
        let identifiers = [
            FlippingImageProcessor().identifier,
            FlippingImageProcessor(horizontal: true).identifier,
            FlippingImageProcessor(vertical: true).identifier,
            FlippingImageProcessor(horizontal: true, vertical: true).identifier
        ]
        XCTAssertEqual(Set(identifiers).count, identifiers.count)
        XCTAssertEqual(
            FlippingImageProcessor(horizontal: true).identifier,
            FlippingImageProcessor(horizontal: true, vertical: false).identifier
        )
    }

    func testFlippingProcessor() {
        let options = KingfisherParsedOptionsInfo(nil)
        let image = KFCrossPlatformImage.quadrants()

        let flipped = FlippingImageProcessor(horizontal: true).process(item: .image(image), options: options)
        XCTAssertEqual(flipped?.rgbaPixel(x: 0, y: 0), [0, 255, 0, 255])
        XCTAssertEqual(flipped?.rgbaPixel(x: 1, y: 1), [0, 0, 255, 255])

        let data = image.kf.pngRepresentation()!
        let flippedFromData = FlippingImageProcessor(vertical: true).process(item: .data(data), options: options)
        XCTAssertEqual(flippedFromData?.rgbaPixel(x: 0, y: 0), [0, 0, 255, 255])
        XCTAssertEqual(flippedFromData?.rgbaPixel(x: 1, y: 1), [0, 255, 0, 255])

        let unchanged = FlippingImageProcessor().process(item: .image(image), options: options)
        XCTAssertTrue(unchanged === image)
    }
}
