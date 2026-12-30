//
//  ImageDrawingTests.swift
//  Kingfisher
//
//  Created by onevcat on 2018/10/26.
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
#if os(macOS)
import AppKit
#endif
@testable import Kingfisher

class ImageDrawingTests: XCTestCase {

    func testImageResizing() {
        let result = testImage.kf.resize(to: CGSize(width: 20, height: 20))
        XCTAssertEqual(result.size, CGSize(width: 20, height: 20))
    }
    
    func testImageBlurringWithZeroRadiusPreservesPixels() throws {
        let image = KFCrossPlatformImage.quadrants(blockSize: 8)
        let originalPixels = try XCTUnwrap(image.pixelRows())

        XCTAssertEqual(image.kf.blurred(withRadius: 0).pixelRows(), originalPixels)
    }

    func testImageBlurringRunsOneBoxBlurPassPerIteration() {
        // A white dot on black. The blur runs one box blur pass for a radius below 0.5, two passes below 1.5
        // and three passes above, all with the same box size.
        let black: [UInt8] = [0, 0, 0, 255]
        let white: [UInt8] = [255, 255, 255, 255]
        let image = KFCrossPlatformImage.fromPixels((0..<32).map { y in
            (0..<32).map { x in x == 16 && y == 16 ? white : black }
        })
        // The red channel of the row through the dot shows how far the blur spreads.
        func dotRow(_ image: KFCrossPlatformImage) -> [UInt8]? {
            image.pixelRows()?[16].map { $0[0] }
        }
        let onePass = image.kf.blurred(withRadius: 0.4)
        let twoPasses = onePass.kf.blurred(withRadius: 0.4)
        let threePasses = twoPasses.kf.blurred(withRadius: 0.4)

        XCTAssertNotEqual(dotRow(image.kf.blurred(withRadius: 1.0)), dotRow(onePass))
        XCTAssertEqual(dotRow(image.kf.blurred(withRadius: 1.0)), dotRow(twoPasses))
        XCTAssertEqual(dotRow(image.kf.blurred(withRadius: 1.6)), dotRow(threePasses))
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    func testImageBlurringRespectsOrientation() throws {
        // A photo taken in portrait is stored as landscape pixels with an orientation. The orientation is applied when
        // the image is shown, so it must not change the blurred pixels.
        let red: [UInt8] = [255, 0, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let cgImage = try XCTUnwrap(KFCrossPlatformImage.fromPixels((0..<4).map { y in
            (0..<8).map { x in x < 4 && y < 2 ? red : blue }
        }).cgImage)
        let expected = KFCrossPlatformImage(cgImage: cgImage).kf.blurred(withRadius: 2).pixelRows()
        let orientations: [UIImage.Orientation] = [
            .up, .down, .left, .right, .upMirrored, .downMirrored, .leftMirrored, .rightMirrored
        ]

        for orientation in orientations {
            for scale in [1, 2, 3] as [CGFloat] {
                let image = KFCrossPlatformImage(cgImage: cgImage, scale: scale, orientation: orientation)
                let blurred = image.kf.blurred(withRadius: 2)
                let message = "orientation: \(orientation.rawValue), scale: \(scale)"
                XCTAssertEqual(blurred.size, image.size, message)
                XCTAssertEqual(blurred.imageOrientation, orientation, message)
                XCTAssertEqual(blurred.pixelRows(), expected, message)
            }
        }
    }
    #endif

    #if os(macOS)
    func testImageBlurringKeepsWholeImageWithMultipleRepresentations() {
        // The same picture in several pixel sizes, like an icon file. `cgImage` is the one that fits the screen, while
        // `kf.size` is the pixel size of the largest one.
        let image = NSImage(size: CGSize(width: 32, height: 32))
        for blockSize in [16, 32, 64] {
            let rep = NSBitmapImageRep(cgImage: KFCrossPlatformImage.quadrants(blockSize: blockSize).kf.cgImage!)
            rep.size = image.size
            image.addRepresentation(rep)
        }

        let blurred = image.kf.blurred(withRadius: 0.4)
        XCTAssertEqual(blurred.size, CGSize(width: 128, height: 128))
        XCTAssertEqual(blurred.rgbaPixel(x: 0, y: 0), [255, 0, 0, 255])
        XCTAssertEqual(blurred.rgbaPixel(x: 127, y: 0), [0, 255, 0, 255])
        XCTAssertEqual(blurred.rgbaPixel(x: 0, y: 127), [0, 0, 255, 255])
        XCTAssertEqual(blurred.rgbaPixel(x: 127, y: 127), [255, 255, 255, 255])
    }
    #endif

    func testImageCropping() {
        let result = testImage.kf.crop(to: CGSize(width: 20, height: 20), anchorOn: .zero)
        XCTAssertEqual(result.size, CGSize(width: 20, height: 20))
    }
    
    func testImageAddingBorderAppliesColorAlphaOnce() throws {
        let white: [UInt8] = [255, 255, 255, 255]
        let image = KFCrossPlatformImage.fromPixels(Array(repeating: Array(repeating: white, count: 16), count: 16))

        let opaque = image.kf.addingBorder(Border(color: KFCrossPlatformColor(red: 0, green: 0, blue: 0, alpha: 1), lineWidth: 4))
        XCTAssertEqual(opaque.rgbaPixel(x: 1, y: 8), [0, 0, 0, 255])
        XCTAssertEqual(opaque.rgbaPixel(x: 8, y: 8), white)

        // Black at half alpha over white is a middle gray.
        let translucent = image.kf.addingBorder(Border(color: KFCrossPlatformColor(red: 0, green: 0, blue: 0, alpha: 0.5), lineWidth: 4))
        let edge = try XCTUnwrap(translucent.rgbaPixel(x: 1, y: 8))
        XCTAssertEqual(Double(edge[0]), 127.5, accuracy: 2)
        XCTAssertEqual(Double(edge[1]), 127.5, accuracy: 2)
        XCTAssertEqual(Double(edge[2]), 127.5, accuracy: 2)
        XCTAssertEqual(edge[3], 255)
        XCTAssertEqual(translucent.rgbaPixel(x: 8, y: 8), white)
    }

    func testImageScaling() {
        XCTAssertEqual(testImage.kf.scale, 1)
        let result = testImage.kf.scaled(to: 2.0)
        #if os(macOS)
        // No scale supported on macOS.
        XCTAssertEqual(result.kf.scale, 1)
        XCTAssertEqual(result.size.height, testImage.size.height)
        #else
        XCTAssertEqual(result.kf.scale, 2)
        XCTAssertEqual(result.size.height, testImage.size.height / 2)
        #endif
    }

    func testImageOverlayingWithZeroFractionIsSolidColor() {
        // A `fraction` of 0.0 means a solid overlay color, and 1.0 leaves opaque pixels as they are.
        // Transparent pixels stay transparent in both cases.
        let red: [UInt8] = [255, 0, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let clear: [UInt8] = [0, 0, 0, 0]
        let image = KFCrossPlatformImage.fromPixels([[red, red], [red, clear]])
        let color = KFCrossPlatformColor(red: 0, green: 0, blue: 1, alpha: 1)

        XCTAssertEqual(image.kf.overlaying(with: color, fraction: 0).pixelRows(), [[blue, blue], [blue, clear]])
        XCTAssertEqual(image.kf.overlaying(with: color, fraction: 1).pixelRows(), [[red, red], [red, clear]])
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    func testImageCroppingRespectsOrientation() throws {
        // Every pixel has its own color, so a crop from a wrong place can't pass.
        let cgImage = try XCTUnwrap(KFCrossPlatformImage.fromPixels((0..<6).map { y in
            (0..<12).map { x in [UInt8(x * 20), UInt8(y * 40), 0, 255] }
        }).cgImage)
        let orientations: [UIImage.Orientation] = [
            .up, .down, .left, .right, .upMirrored, .downMirrored, .leftMirrored, .rightMirrored
        ]

        // The rows as they are displayed, with the orientation applied.
        func displayedRows(_ image: UIImage) -> [[[UInt8]]]? {
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
                .pixelRows()
        }

        for orientation in orientations {
            for scale in [1, 2] as [CGFloat] {
                let image = UIImage(cgImage: cgImage, scale: scale, orientation: orientation)
                let size = CGSize(width: 4 / scale, height: 2 / scale)
                let cropped = image.kf.crop(to: size, anchorOn: CGPoint(x: 1, y: 0))
                let message = "orientation: \(orientation.rawValue), scale: \(scale)"
                XCTAssertEqual(cropped.size, size, message)
                XCTAssertEqual(cropped.imageOrientation, orientation, message)
                let topRight = try XCTUnwrap(displayedRows(image)).prefix(2).map { Array($0.suffix(4)) }
                XCTAssertEqual(displayedRows(cropped), topRight, message)
            }
        }
    }
    #endif

    func testImageFlipping() {
        let image = KFCrossPlatformImage.quadrants()
        let red: [UInt8] = [255, 0, 0, 255]
        let green: [UInt8] = [0, 255, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let white: [UInt8] = [255, 255, 255, 255]

        assertPixels(of: image, equalTo: [red, green, blue, white])
        assertPixels(of: image.kf.flipped(horizontal: true, vertical: false), equalTo: [green, red, white, blue])
        assertPixels(of: image.kf.flipped(horizontal: false, vertical: true), equalTo: [blue, white, red, green])
        assertPixels(of: image.kf.flipped(horizontal: true, vertical: true), equalTo: [white, blue, green, red])
    }

    func testImageFlippingWithoutDirectionReturnsSameImage() {
        let image = KFCrossPlatformImage.quadrants()
        XCTAssertTrue(image.kf.flipped(horizontal: false, vertical: false) === image)
    }

    func testImageFlippingKeepsScale() {
        #if os(macOS)
        let image = KFCrossPlatformImage.quadrants(blockSize: 2)
        #else
        let image = KFCrossPlatformImage.quadrants(blockSize: 2, scale: 2)
        XCTAssertEqual(image.size, CGSize(width: 2, height: 2))
        #endif

        let result = image.kf.flipped(horizontal: true, vertical: false)
        XCTAssertEqual(result.size, image.size)
        XCTAssertEqual(result.kf.scale, image.kf.scale)
        XCTAssertEqual(result.kf.cgImage?.width, 4)
        XCTAssertEqual(result.kf.cgImage?.height, 4)
        XCTAssertEqual(result.rgbaPixel(x: 0, y: 0), [0, 255, 0, 255])
        XCTAssertEqual(result.rgbaPixel(x: 3, y: 3), [0, 0, 255, 255])
    }

    func testImageFlippingNonSquareTransparentImage() {
        let red: [UInt8] = [255, 0, 0, 255]
        let green: [UInt8] = [0, 255, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let clear: [UInt8] = [0, 0, 0, 0]
        let image = KFCrossPlatformImage.fromPixels([[red, green, clear], [blue, clear, clear]])

        XCTAssertEqual(image.pixelRows(), [[red, green, clear], [blue, clear, clear]])
        XCTAssertEqual(image.kf.flipped(horizontal: true, vertical: false).pixelRows(), [[clear, green, red], [clear, clear, blue]])
        XCTAssertEqual(image.kf.flipped(horizontal: false, vertical: true).pixelRows(), [[blue, clear, clear], [red, green, clear]])
        XCTAssertEqual(image.kf.flipped(horizontal: true, vertical: true).pixelRows(), [[clear, clear, blue], [clear, green, red]])
    }

    func testImageFlippingTwiceRestoresTheOriginalImage() {
        let red: [UInt8] = [255, 0, 0, 255]
        let green: [UInt8] = [0, 255, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let clear: [UInt8] = [0, 0, 0, 0]
        let image = KFCrossPlatformImage.fromPixels([[red, green, clear], [blue, clear, clear]])

        XCTAssertEqual(
            image.kf.flipped(horizontal: true, vertical: true).kf.flipped(horizontal: true, vertical: true).pixelRows(),
            image.pixelRows()
        )
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
    func testImageFlippingRespectsOrientationAndScale() {
        let red: [UInt8] = [255, 0, 0, 255]
        let green: [UInt8] = [0, 255, 0, 255]
        let blue: [UInt8] = [0, 0, 255, 255]
        let clear: [UInt8] = [0, 0, 0, 0]
        let cgImage = KFCrossPlatformImage.fromPixels([[red, green, clear], [blue, clear, clear]]).cgImage!
        let orientations: [UIImage.Orientation] = [
            .up, .down, .left, .right, .upMirrored, .downMirrored, .leftMirrored, .rightMirrored
        ]

        for orientation in orientations {
            for scale in [1, 2, 3] as [CGFloat] {
                let image = KFCrossPlatformImage(cgImage: cgImage, scale: scale, orientation: orientation)
                // Render the image upright with UIKit, as the reference for what the flipped result should mirror.
                let format = UIGraphicsImageRendererFormat()
                format.scale = scale
                format.opaque = false
                format.preferredRange = .standard
                let upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
                    image.draw(at: .zero)
                }.pixelRows()!
                let message = "orientation: \(orientation.rawValue), scale: \(scale)"

                let horizontal = image.kf.flipped(horizontal: true, vertical: false)
                XCTAssertEqual(horizontal.size, image.size, message)
                XCTAssertEqual(horizontal.scale, scale, message)
                XCTAssertEqual(horizontal.imageOrientation, .up, message)
                XCTAssertEqual(horizontal.pixelRows(), upright.map { Array($0.reversed()) }, message)
                XCTAssertEqual(image.kf.flipped(horizontal: false, vertical: true).pixelRows(), Array(upright.reversed()), message)
                XCTAssertEqual(
                    image.kf.flipped(horizontal: true, vertical: true).pixelRows(),
                    upright.reversed().map { Array($0.reversed()) },
                    message
                )
            }
        }
    }
    #endif

    // Asserts the pixels of a 2x2 image, in the order of top-left, top-right, bottom-left and bottom-right.
    private func assertPixels(
        of image: KFCrossPlatformImage,
        equalTo expected: [[UInt8]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let pixels = [(0, 0), (1, 0), (0, 1), (1, 1)].map { image.rgbaPixel(x: $0.0, y: $0.1) }
        XCTAssertEqual(pixels, expected, file: file, line: line)
    }
}
