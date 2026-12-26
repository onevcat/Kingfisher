//
//  KFImageRendererTests.swift
//  Kingfisher
//
//  Created by kjy on 7/9/26.
//
//  Copyright (c) 2026 Wei Wang <onevcat@gmail.com>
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


#if canImport(SwiftUI) && canImport(UIKit) && (os(iOS) || os(tvOS))

import SwiftUI
import UIKit
import XCTest
@testable import Kingfisher

class KFImageRendererTests: XCTestCase {
    // MARK: - Layout
    @MainActor
    func testPlaceholderDefinesLayoutWhenLoadedImageIsNil() async {
        let maxHeight: CGFloat = 200

        let view = KFImage.dataProvider(nil)
            .resizable()
            .placeholder {
                Color.gray
                    .frame(maxHeight: maxHeight)
            }
            .aspectRatio(contentMode: .fit)

        let measuredSize = await measureLayout(view)

        XCTAssertEqual(
            measuredSize.height,
            maxHeight,
            accuracy: 0.5,
            "The placeholder should define the KFImage layout while loadedImage is nil. Before the fix, the empty image branch still participated in layout and made KFImage taller than the placeholder."
        )
    }

    @MainActor
    func testFailureViewDefinesLayoutWhenLoadedImageIsNil() async {
        let maxHeight: CGFloat = 200
        let failureExpectation = expectation(description: "Image loading fails")

        let view = KFImage.dataProvider(FailingImageDataProvider())
            .resizable()
            .onFailureView {
                Color.red
                    .frame(maxHeight: maxHeight)
            }
            .onFailure { _ in
                failureExpectation.fulfill()
            }
            .aspectRatio(contentMode: .fit)

        let measuredSize = await measureLayout(view, after: failureExpectation)

        XCTAssertEqual(
            measuredSize.height,
            maxHeight,
            accuracy: 0.5,
            "The failure view should define the KFImage layout while loadedImage is nil. Before the fix, the empty image branch still participated in layout and made KFImage taller than the failure view."
        )
    }

    @MainActor
    func testFailureViewDefinesLayoutWithLoadTransitionWhenLoadedImageIsNil() async {
        let maxHeight: CGFloat = 200
        let failureExpectation = expectation(description: "Image loading fails")

        let view = KFImage.dataProvider(FailingImageDataProvider())
            .resizable()
            .onFailureView {
                Color.red
                    .frame(maxHeight: maxHeight)
            }
            .loadTransition(.opacity)
            .onFailure { _ in
                failureExpectation.fulfill()
            }
            .aspectRatio(contentMode: .fit)

        let measuredSize = await measureLayout(view, after: failureExpectation)

        XCTAssertEqual(
            measuredSize.height,
            maxHeight,
            accuracy: 0.5,
            "The failure view should define the KFImage layout while loadedImage is nil. Before the fix, the empty image branch still participated in layout and made KFImage taller than the failure view."
        )
    }

    @MainActor
    private func measureLayout<V: View>(
        _ view: V,
        after expectation: XCTestExpectation? = nil
    ) async -> CGSize {
        let width: CGFloat = 390
        let height: CGFloat = 800

        var measuredSize = CGSize.zero

        let rootView = VStack(spacing: 0) {
            view
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear {
                                measuredSize = proxy.size
                            }
                            .onChange(of: proxy.size) { _, newSize in
                                measuredSize = newSize
                            }
                    }
                )

            Spacer()
        }
        .frame(width: width, height: height)

        let controller = UIHostingController(rootView: rootView)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        if let expectation {
            await fulfillment(of: [expectation], timeout: 1)
        }

        for _ in 0..<5 {
            await Task.yield()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
        }

        window.isHidden = true
        return measuredSize
    }

    // MARK: - contentConfigure isLoaded
    // The `isLoaded` flag lets the caller gate configurations that only make sense for a real image. It must
    // distinguish an image retrieved from the cache or the network from the fallback set by `onFailureImage`, which
    // is rendered through the very same branch.
    @MainActor
    func testContentConfigureReceivesIsLoadedAfterSuccess() async {
        let successExpectation = expectation(description: "Image loading succeeds")

        let view = KFImage
            .data(testImageData, cacheKey: "com.onevcat.KingfisherTests.contentConfigureIsLoadedOnSuccess")
            .measuringIsLoaded()
            .onSuccess { _ in
                successExpectation.fulfill()
            }

        let measuredSize = await measureLayout(view, after: successExpectation)

        XCTAssertEqual(
            measuredSize.height,
            isLoadedTrueHeight,
            accuracy: 0.5,
            "`isLoaded` should be `true` once the image is retrieved from the cache or the network."
        )
    }

    @MainActor
    @available(*, deprecated) // Silences the deprecation warning for `onFailureImage` under test.
    func testContentConfigureReceivesIsLoadedFalseForFailureImage() async {
        let failureExpectation = expectation(description: "Image loading fails")

        let view = KFImage.dataProvider(FailingImageDataProvider())
            .onFailureImage(testImage)
            .measuringIsLoaded()
            .onFailure { _ in
                failureExpectation.fulfill()
            }

        let measuredSize = await measureLayout(view, after: failureExpectation)

        // A non-zero height proves the image branch is rendered, so the `false` flag comes from the fallback image
        // rather than from an empty image branch.
        XCTAssertEqual(
            measuredSize.height,
            isLoadedFalseHeight,
            accuracy: 0.5,
            "`isLoaded` should be `false` for the fallback set by `onFailureImage`, even while it is rendered."
        )
    }

    // A load transition drops the render pass that evaluates the block before an image exists, but it does not change
    // what a displayed fallback reports: the fallback is still an image the caller did not retrieve.
    @MainActor
    @available(*, deprecated) // Silences the deprecation warning for `onFailureImage` under test.
    func testContentConfigureReceivesIsLoadedFalseForFailureImageWithLoadTransition() async {
        let failureExpectation = expectation(description: "Image loading fails")

        let view = KFImage.dataProvider(FailingImageDataProvider())
            .onFailureImage(testImage)
            .measuringIsLoaded()
            .loadTransition(.opacity)
            .onFailure { _ in
                failureExpectation.fulfill()
            }

        let measuredSize = await measureLayout(view, after: failureExpectation)

        XCTAssertEqual(
            measuredSize.height,
            isLoadedFalseHeight,
            accuracy: 0.5,
            "A displayed `onFailureImage` fallback should report `isLoaded` as `false` with a load transition too."
        )
    }

    // MARK: - Renderer intermediate states
    // Regression test for the fade scaling artifact. The image branch keeps a zero frame while
    // `loadedImage` is nil, and the zero frame must be released as soon as `loadedImage` is set —
    // one render pass *before* `markLoaded` flips `loaded` inside `withAnimation`. If the layout
    // release happened in the animated pass instead, SwiftUI would interpolate the image frame
    // from zero and every fade-in would scale the image up from the center.
    @MainActor
    func testFadeRestoresImageLayoutBeforeAnimationBegins() async {
        let binder = KFImage.ImageBinder()
        // Simulates the state ImageBinder creates before starting a fade animation.
        binder.setLoadedImage(testImage)

        let context = KFImage.Context<Image>(source: nil)
        context.placeholder = { _ in
            AnyView(Color.gray.frame(height: 200))
        }
        context.contentConfiguration = { image, _ in
            AnyView(image.resizable().aspectRatio(contentMode: .fit))
        }

        let measuredSize = await measureLayout(
            KFImageRenderer(context: context, binder: binder)
        )

        let expectedHeight = measuredSize.width * testImage.size.height / testImage.size.width
        XCTAssertEqual(
            measuredSize.height,
            expectedHeight,
            accuracy: 0.5,
            "The prepared image must already define the layout before the fade animation starts."
        )
    }

    @MainActor
    func testLoadTransitionKeepsPlaceholderWhileImageIsPrepared() async {
        let placeholderAppeared = expectation(description: "Placeholder appeared")

        let binder = KFImage.ImageBinder()
        // Simulates the render pass after `loadedImage` changes but before `loaded` does.
        binder.setLoadedImage(testImage)

        let context = KFImage.Context<Image>(source: nil)
        context.swiftUITransition = .opacity
        context.placeholder = { _ in
            AnyView(
                Color.gray
                    .frame(height: 200)
                    .onAppear {
                        placeholderAppeared.fulfill()
                    }
            )
        }

        let view = KFImageRenderer(context: context, binder: binder)

        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        await fulfillment(of: [placeholderAppeared], timeout: 1)
        window.isHidden = true
    }

    // MARK: - Non-cached loading paths
    @MainActor
    func testFadeUsesFadePathForNonCachedImage() async {
        let loaded = expectation(description: "Image loads from provider")

        let view = makeNonCachedImage()
            .resizable()
            .placeholder {
                Color.gray.frame(height: 200)
            }
            .fade(duration: 0.2)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .none)
                loaded.fulfill()
            }

        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        await fulfillment(of: [loaded], timeout: 1)
        window.isHidden = true
    }

    @MainActor
    func testLoadTransitionUsesLoadTransitionPathForNonCachedImage() async {
        let loaded = expectation(description: "Image loads from provider")

        let view = makeNonCachedImage()
            .resizable()
            .placeholder {
                Color.gray.frame(height: 200)
            }
            .loadTransition(.opacity)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .none)
                loaded.fulfill()
            }

        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        await fulfillment(of: [loaded], timeout: 1)
        window.isHidden = true
    }

    @MainActor
    private func makeNonCachedImage() -> KFImage {
        KFImage.data(
            testImagePNGData,
            cacheKey: "com.onevcat.KingfisherTests.\(UUID().uuidString)"
        )
    }

    // MARK: - External transition
    @MainActor
    func testRendererKeepsImageBranchBeforeImageLoads() async {
        let imageBranchAppeared = expectation(description: "Image branch appeared")

        let binder = KFImage.ImageBinder()
        let context = KFImage.Context<Image>(source: nil)
        // Keep the image branch in the hierarchy before a cache hit resolves.
        context.contentConfiguration = { _, _ in
            AnyView(
                Color.clear
                    .onAppear {
                        imageBranchAppeared.fulfill()
                    }
            )
        }

        let view = KFImageRenderer(context: context, binder: binder)

        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        await fulfillment(of: [imageBranchAppeared], timeout: 1)
        window.isHidden = true
    }

    @MainActor
    func testExternalTransitionPreservesCachedImageInsertion() async throws {
        let cache = ImageCache(name: "com.onevcat.KingfisherTests.ExternalTransition.\(UUID().uuidString)")
        addTeardownBlock {
            clearCaches([cache])
        }
        let url = URL(string: "https://example.com/image.png")!
        try await cache.store(testImage, forKey: url.cacheKey, toDisk: false)

        let state = ExternalTransitionState()
        let loaded = expectation(description: "Cached image loads")
        // A branch inserted after the cache hit would not receive the parent's animation transaction.
        let animatedInsertion = expectation(description: "Image branch receives the external animation transaction")
        animatedInsertion.assertForOverFulfill = false

        let view = ExternalTransitionHost(
            state: state,
            url: url,
            cache: cache,
            onSuccess: { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            },
            onImageBranchReceivesAnimationTransaction: {
                animatedInsertion.fulfill()
            }
        )

        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        for _ in 0..<2 {
            await Task.yield()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
        }

        withAnimation(.linear(duration: 0.2)) {
            state.showImage = true
        }

        await fulfillment(of: [loaded, animatedInsertion], timeout: 1)
        window.isHidden = true
    }
}

// MARK: - Synchronous memory cache loading
// https://github.com/onevcat/Kingfisher/issues/2589
// If the placeholder defines the first render pass and the image replaces it in `onAppear`, a recreated row in a lazy
// container changes its height after it is placed, and the scroll view has to correct its content offset. So an image
// in the memory cache must define the first render pass. All other loading paths must stay the same.
extension KFImageRendererTests {

    @MainActor
    func testMemoryCachedImageDefinesFirstRender() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")

        let view = KFImage(url)
            .targetCache(cache)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertFalse(render.placeholderAppeared, "The placeholder should not appear for an image in the memory cache.")
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), memoryCacheImageHeight, accuracy: 0.5)
    }

    @MainActor
    func testProcessedMemoryCachedImageDefinesFirstRender() async throws {
        let processor = RoundCornerImageProcessor(cornerRadius: 5)
        let (cache, url) = try await makeCacheWithImage(toDisk: false, processorIdentifier: processor.identifier)
        let loaded = expectation(description: "Processed image loads from the memory cache")

        let view = KFImage(url)
            .targetCache(cache)
            .setProcessor(processor)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertFalse(render.placeholderAppeared, "The cache key should include the processor identifier.")
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), memoryCacheImageHeight, accuracy: 0.5)
    }

    @MainActor
    func testImageModifierAppliesToMemoryCachedImageInFirstRender() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")

        let view = KFImage(url)
            .targetCache(cache)
            .imageModifier { $0 = $0.withRenderingMode(.alwaysTemplate) }
            .onSuccess { result in
                XCTAssertEqual(result.image.renderingMode, .alwaysTemplate)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertFalse(render.placeholderAppeared, "The placeholder should not appear for an image in the memory cache.")
    }

    @MainActor
    func testMemoryCachedImageShowsPlaceholderFirstWhenNotLoadingMemoryCacheSynchronously() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")

        let view = KFImage(url)
            .targetCache(cache)
            .loadMemoryCacheSynchronously(false)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertTrue(render.placeholderAppeared)
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), firstRenderPlaceholderHeight, accuracy: 0.5)
    }

    // Disk access must not happen while SwiftUI updates the view.
    @MainActor
    func testDiskCachedImageShowsPlaceholderFirst() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: true)
        cache.clearMemoryCache()
        let loaded = expectation(description: "Image loads from the disk cache")

        let view = KFImage(url)
            .targetCache(cache)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .disk)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertTrue(render.placeholderAppeared)
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), firstRenderPlaceholderHeight, accuracy: 0.5)
    }

    // The unprocessed image must not be shown for a request with a processor.
    @MainActor
    func testOriginalMemoryCachedImageShowsPlaceholderFirstForProcessor() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image is processed from the original image")

        let view = KFImage(url)
            .targetCache(cache)
            .setProcessor(RoundCornerImageProcessor(cornerRadius: 5))
            .onSuccess { _ in
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertTrue(render.placeholderAppeared)
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), firstRenderPlaceholderHeight, accuracy: 0.5)
    }

    // A transition forced for cached images needs the normal flow to animate the image in.
    @MainActor
    func testForceTransitionShowsPlaceholderFirstForMemoryCachedImage() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")

        let view = KFImage(url)
            .targetCache(cache)
            .fade(duration: 0.1)
            .forceTransition()
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertTrue(render.placeholderAppeared)
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), firstRenderPlaceholderHeight, accuracy: 0.5)
    }

    @MainActor
    func testForceRefreshShowsPlaceholderFirstForMemoryCachedImage() async throws {
        let cache = ImageCache(name: "com.onevcat.KingfisherTests.MemoryCacheSync.\(UUID().uuidString)")
        addTeardownBlock {
            clearCaches([cache])
        }
        let image = makeMemoryCacheTestImage()
        let cacheKey = "com.onevcat.KingfisherTests.MemoryCacheSync.forceRefresh"
        try await cache.store(image, forKey: cacheKey, toDisk: false)
        let loaded = expectation(description: "Image loads from the provider")

        let view = KFImage.data(try XCTUnwrap(image.pngData()), cacheKey: cacheKey)
            .targetCache(cache)
            .forceRefresh()
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .none)
                loaded.fulfill()
            }

        let render = await renderFirstPass(view, after: loaded)

        XCTAssertTrue(render.placeholderAppeared)
        XCTAssertEqual(try XCTUnwrap(render.firstHeight), firstRenderPlaceholderHeight, accuracy: 0.5)
    }

    @MainActor
    func testMemoryCachedImageDefinesFirstRenderOfAnimatedImage() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")

        let view = KFAnimatedImage(url)
            .targetCache(cache)
            .onSuccess { result in
                XCTAssertEqual(result.cacheType, .memory)
                loaded.fulfill()
            }

        let render = await renderFirstPass(of: view, after: loaded)

        XCTAssertFalse(render.placeholderAppeared, "The placeholder should not appear for an image in the memory cache.")
    }

    @MainActor
    func testAnimatingModifierPausesAndResumesAnimatedImage() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIViewController()
        window.rootViewController = host
        window.makeKeyAndVisible()

        let imageView = AnimatedImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        host.view.addSubview(imageView)

        let view = KFAnimatedImage(testURLs[0])
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData,
            options: .init(scale: 1, duration: 0, preloadAll: false, onlyFirstFrame: false)
        )
        func update(_ view: KFAnimatedImage) {
            KFAnimatedImageViewRepresenter.created(from: image, context: view.context).updateImageView(imageView)
        }

        XCTAssertNil(view.context.isAnimating)
        XCTAssertEqual(view.animating(false).cancelOnDisappear(true).context.isAnimating, false)

        // A new image does not start playing while paused.
        update(view.animating(false))
        XCTAssertNotNil(imageView.animator)
        XCTAssertFalse(imageView.isAnimating)

        update(view.animating(true))
        XCTAssertTrue(imageView.isAnimating)

        // The animator holds the current frame, so keeping it means resuming from the same frame.
        let animator = imageView.animator
        update(view.animating(false))
        XCTAssertFalse(imageView.isAnimating)
        update(view.animating(true))
        XCTAssertTrue(imageView.isAnimating)
        XCTAssertTrue(imageView.animator === animator)
        window.isHidden = true
    }

    @MainActor
    func testAnimatingModifierFollowsStateOfParent() async throws {
        let loaded = expectation(description: "Image loads")
        let state = ParentUpdateState()
        var madeViews: [AnimatedImageView] = []
        // The same key in each update, otherwise it is another image.
        let cacheKey = UUID().uuidString

        let view = ParentUpdateHost(state: state) {
            KFAnimatedImage
                .data(testImageGIFData, cacheKey: cacheKey)
                .configure { madeViews.append($0) }
                .animating(state.tick % 2 == 0)
                .onSuccess { _ in loaded.fulfill() }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        await fulfillment(of: [loaded], timeout: 3)
        func wait(for description: String, until condition: @escaping () -> Bool) async {
            let met = expectation(description: description)
            poll(until: condition) { met.fulfill() }
            await fulfillment(of: [met], timeout: 3)
        }
        await wait(for: "The image plays") { madeViews.last?.isAnimating == true }

        let imageView = try XCTUnwrap(madeViews.last)
        let animator = try XCTUnwrap(imageView.animator)

        for _ in 0..<2 {
            state.tick += 1
            await wait(for: "The image pauses") { !imageView.isAnimating }
            let pausedFrame = animator.currentFrameIndex
            // A fixed window: long enough for the GIF to change its frame if it was still playing.
            try await Task.sleep(nanoseconds: 200_000_000)
            XCTAssertEqual(animator.currentFrameIndex, pausedFrame)

            state.tick += 1
            await wait(for: "The frames advance again") {
                imageView.isAnimating && animator.currentFrameIndex != pausedFrame
            }
        }

        XCTAssertEqual(madeViews.count, 1, "The view should not be created again.")
        XCTAssertTrue(imageView.animator === animator)
    }

    @MainActor
    func testAnimatedImageWithoutAnimatingModifierKeepsPlaybackOfView() {
        let imageView = AnimatedImageView()
        imageView.autoPlayAnimatedImage = false

        let view = KFAnimatedImage(testURLs[0])
        KFAnimatedImageViewRepresenter.created(from: testImage, context: view.context).updateImageView(imageView)

        XCTAssertFalse(imageView.autoPlayAnimatedImage)
    }

    // In a `List`, SwiftUI can create the state of the same view value more than one time while it scrolls. All of
    // them must use the same binder. Otherwise each one shows the placeholder and loads the image again.
    @MainActor
    func testRendererInstalledTwiceLoadsImageOnce() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: true)
        cache.clearMemoryCache()
        let loaded = expectation(description: "Image loads from the disk cache")
        let loadedAgain = expectation(description: "Image loads again")
        loadedAgain.isInverted = true
        let recorder = LoadRecorder()

        let image = KFImage(url)
            .targetCache(cache)
            .onSuccess { _ in
                recorder.loadCount += 1
                (recorder.loadCount == 1 ? loaded : loadedAgain).fulfill()
            }
        let renderer = KFImageRenderer<Image>(context: image.context)

        // Lay out both before the image is in the memory cache.
        let windows = (0..<2).map { _ in
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: memoryCacheRenderWidth, height: 800))
            window.rootViewController = UIHostingController(rootView: renderer)
            window.makeKeyAndVisible()
            window.rootViewController?.view.layoutIfNeeded()
            return window
        }

        await fulfillment(of: [loaded], timeout: 1)
        await fulfillment(of: [loadedAgain], timeout: 0.3)
        windows.forEach { $0.isHidden = true }
    }

    // A parent update creates the view value again, but SwiftUI keeps the binder of the first value. Only that binder
    // can use the memory cache. Otherwise each update applies `imageModifier` again and extends the expiration of the
    // cached image.
    @MainActor
    func testParentUpdatesDoNotUseMemoryCacheAgain() async throws {
        let (cache, url) = try await makeCacheWithImage(toDisk: false)
        let loaded = expectation(description: "Image loads from the memory cache")
        let modifierCount = LockIsolated(0)
        let state = ParentUpdateState()

        let view = ParentUpdateHost(state: state) {
            KFImage(url)
                .targetCache(cache)
                .imageModifier { _ in modifierCount.withValue { $0 += 1 } }
                .onSuccess { _ in loaded.fulfill() }
        }
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: memoryCacheRenderWidth, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        for _ in 0..<10 {
            state.tick += 1
            await Task.yield()
            controller.view.layoutIfNeeded()
        }
        await fulfillment(of: [loaded], timeout: 1)
        window.isHidden = true

        XCTAssertGreaterThan(state.contentCount, 5, "The parent should create the image view again in each update.")
        XCTAssertEqual(modifierCount.value, 1)
    }

    // https://github.com/onevcat/Kingfisher/issues/1988
    // In a `List`, each row must load and report its image one time, for all the loading paths.
    @MainActor
    func testListRowsReportMemoryCachedImageOnce() async throws {
        let (cache, urls) = try await makeCacheWithImages(count: 5, toDisk: false)

        let render = await renderList(urls: urls) { $0.targetCache(cache) }

        XCTAssertEqual(render.results.map(\.cacheType), Array(repeating: .memory, count: urls.count))
        XCTAssertEqual(Set(render.results.compactMap(\.source.url)), Set(urls))
        XCTAssertFalse(render.placeholderAppeared, "The placeholder should not appear for an image in the memory cache.")
    }

    @MainActor
    func testListRowsReportDiskCachedImageOnce() async throws {
        let (cache, urls) = try await makeCacheWithImages(count: 5, toDisk: true)
        cache.clearMemoryCache()

        let render = await renderList(urls: urls) { $0.targetCache(cache) }

        XCTAssertEqual(render.results.map(\.cacheType), Array(repeating: .disk, count: urls.count))
        XCTAssertEqual(Set(render.results.compactMap(\.source.url)), Set(urls))
        XCTAssertTrue(render.placeholderAppeared)
    }

    @MainActor
    func testListRowsReportMemoryCachedImageOnceWhenNotLoadingMemoryCacheSynchronously() async throws {
        let (cache, urls) = try await makeCacheWithImages(count: 5, toDisk: false)

        let render = await renderList(urls: urls) { $0.targetCache(cache).loadMemoryCacheSynchronously(false) }

        XCTAssertEqual(render.results.map(\.cacheType), Array(repeating: .memory, count: urls.count))
        XCTAssertEqual(Set(render.results.compactMap(\.source.url)), Set(urls))
        XCTAssertTrue(render.placeholderAppeared)
    }

    /// Shows a `List` with one row for each URL, all of them on the screen, and reports the results of `onSuccess`.
    @MainActor
    private func renderList(
        urls: [URL],
        configure: @escaping (KFImage) -> KFImage
    ) async -> (results: [RetrieveImageResult], placeholderAppeared: Bool) {
        let recorder = ListLoadRecorder()
        let reported = expectation(description: "Each row reports its image")
        reported.expectedFulfillmentCount = urls.count
        let reportedAgain = expectation(description: "A row reports its image again")
        reportedAgain.isInverted = true

        let view = List {
            ForEach(urls, id: \.self) { url in
                configure(KFImage(url))
                    .onSuccess { result in
                        recorder.results.append(result)
                        (recorder.results.count <= urls.count ? reported : reportedAgain).fulfill()
                    }
                    .placeholder {
                        Color.gray.onAppear { recorder.placeholderAppeared = true }
                    }
                    .frame(width: 48, height: 48)
            }
        }
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: memoryCacheRenderWidth, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        await fulfillment(of: [reported], timeout: 2)
        await fulfillment(of: [reportedAgain], timeout: 0.3)
        window.isHidden = true
        return (recorder.results, recorder.placeholderAppeared)
    }

    @MainActor
    private func makeCacheWithImages(count: Int, toDisk: Bool) async throws -> (ImageCache, [URL]) {
        let cache = ImageCache(name: "com.onevcat.KingfisherTests.MemoryCacheSync.\(UUID().uuidString)")
        addTeardownBlock {
            clearCaches([cache])
        }
        let urls = (0..<count).map { URL(string: "https://example.com/memory-cache-sync-\($0).png")! }
        for url in urls {
            try await cache.store(makeMemoryCacheTestImage(), forKey: url.cacheKey, toDisk: toDisk)
        }
        return (cache, urls)
    }

    @MainActor
    private func makeCacheWithImage(
        toDisk: Bool,
        processorIdentifier: String = DefaultImageProcessor.default.identifier
    ) async throws -> (ImageCache, URL) {
        let cache = ImageCache(name: "com.onevcat.KingfisherTests.MemoryCacheSync.\(UUID().uuidString)")
        addTeardownBlock {
            clearCaches([cache])
        }
        let url = URL(string: "https://example.com/memory-cache-sync.png")!
        try await cache.store(
            makeMemoryCacheTestImage(),
            forKey: url.cacheKey,
            processorIdentifier: processorIdentifier,
            toDisk: toDisk
        )
        return (cache, url)
    }

    /// Renders `image` with a placeholder whose height differs from the image, and reports what the first render
    /// pass showed once `expectation` is fulfilled.
    @MainActor
    private func renderFirstPass(
        _ image: KFImage,
        after expectation: XCTestExpectation
    ) async -> (firstHeight: CGFloat?, placeholderAppeared: Bool) {
        await renderFirstPass(of: image.resizable(), after: expectation)
    }

    @MainActor
    private func renderFirstPass<ImageView: KFImageProtocol>(
        of image: ImageView,
        after expectation: XCTestExpectation
    ) async -> (firstHeight: CGFloat?, placeholderAppeared: Bool) {
        let recorder = FirstRenderRecorder()

        let view = image
            .placeholder {
                Color.gray
                    .frame(height: firstRenderPlaceholderHeight)
                    .onAppear { recorder.placeholderAppeared = true }
            }
            .aspectRatio(contentMode: .fit)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear {
                            if recorder.firstHeight == nil {
                                recorder.firstHeight = proxy.size.height
                            }
                        }
                }
            )

        let rootView = VStack(spacing: 0) {
            view
            Spacer()
        }
        .frame(width: memoryCacheRenderWidth, height: 800)

        let controller = UIHostingController(rootView: rootView)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: memoryCacheRenderWidth, height: 800))
        window.rootViewController = controller
        window.makeKeyAndVisible()

        await fulfillment(of: [expectation], timeout: 1)
        // Give a duplicated `onSuccess` call the chance to over-fulfill the expectation.
        for _ in 0..<5 {
            await Task.yield()
            controller.view.layoutIfNeeded()
        }

        window.isHidden = true
        return (recorder.firstHeight, recorder.placeholderAppeared)
    }
}

private final class FirstRenderRecorder {
    var firstHeight: CGFloat?
    var placeholderAppeared = false
}

private final class LoadRecorder {
    var loadCount = 0
}

private final class ListLoadRecorder {
    var results: [RetrieveImageResult] = []
    var placeholderAppeared = false
}

private final class ParentUpdateState: ObservableObject {
    @Published var tick = 0
    var contentCount = 0
}

private struct ParentUpdateHost<Content: View>: View {
    @ObservedObject var state: ParentUpdateState
    let content: () -> Content

    var body: some View {
        state.contentCount += 1
        return VStack {
            Text("\(state.tick)")
            content()
        }
    }
}

private let memoryCacheRenderWidth: CGFloat = 390
private let firstRenderPlaceholderHeight: CGFloat = 200
private let memoryCacheTestImageSize = CGSize(width: 300, height: 100)
private let memoryCacheImageHeight: CGFloat =
    memoryCacheRenderWidth * memoryCacheTestImageSize.height / memoryCacheTestImageSize.width

private func makeMemoryCacheTestImage() -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: memoryCacheTestImageSize, format: format).image { context in
        UIColor.red.setFill()
        context.fill(CGRect(origin: .zero, size: memoryCacheTestImageSize))
    }
}

private struct AnimatedTransactionProbe: View {
    let onAnimatedTransaction: () -> Void

    var body: some View {
        Color.clear
            .transaction { transaction in
                if transaction.animation != nil {
                    // Avoid fulfilling the expectation while SwiftUI is updating the view hierarchy.
                    DispatchQueue.main.async {
                        onAnimatedTransaction()
                    }
                }
            }
    }
}

@MainActor
private final class ExternalTransitionState: ObservableObject {
    @Published var showImage = false
}

private struct ExternalTransitionHost: View {
    @ObservedObject var state: ExternalTransitionState
    let url: URL
    let cache: ImageCache
    let onSuccess: (RetrieveImageResult) -> Void
    let onImageBranchReceivesAnimationTransaction: () -> Void

    var body: some View {
        ZStack {
            if state.showImage {
                KFImage(url)
                    .targetCache(cache)
                    .onSuccess { result in
                        onSuccess(result)
                    }
                    .contentConfigure { image in
                        image.background(
                            AnimatedTransactionProbe(
                                onAnimatedTransaction: onImageBranchReceivesAnimationTransaction
                            )
                        )
                    }
                    .resizable()
                    .frame(width: 100, height: 100)
                    .transition(.slide)
            }
        }
        .frame(width: 390, height: 200)
    }
}

private let isLoadedTrueHeight: CGFloat = 123
private let isLoadedFalseHeight: CGFloat = 45

private extension KFImageProtocol where HoldingView == Image {
    /// Gives the image a different height per `isLoaded` value, so the measured layout reveals which value the
    /// `contentConfigure` block received. The `if` / `else` body also exercises the overload's `@ViewBuilder`.
    func measuringIsLoaded() -> Self {
        contentConfigure { image, isLoaded in
            if isLoaded {
                image.resizable().frame(height: isLoadedTrueHeight)
            } else {
                image.resizable().frame(height: isLoadedFalseHeight)
            }
        }
    }
}

private struct FailingImageDataProvider: ImageDataProvider {
    let cacheKey = "com.onevcat.KingfisherTests.FailingImageDataProvider"

    func data() async throws -> Data {
        throw Error()
    }

    struct Error: Swift.Error {}
}

#endif
