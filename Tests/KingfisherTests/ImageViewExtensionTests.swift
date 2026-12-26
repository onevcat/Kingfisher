//
//  UIImageViewExtensionTests.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/4/17.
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

#if canImport(PhotosUI) && !os(watchOS)
import PhotosUI
#endif

@MainActor
private final class TestImageComponent: KingfisherHasImageComponent {
    var image: KFCrossPlatformImage?
}

class ImageViewExtensionTests: XCTestCase, @unchecked Sendable {

    var imageView: KFCrossPlatformImageView!
    
    override func setUp() {
        super.setUp()

        imageView = KFCrossPlatformImageView()
        KingfisherManager.shared.downloader = ImageDownloader.stubbed(name: "testDownloader")
        KingfisherManager.shared.defaultOptions = [.waitForCache]
        
        cleanDefaultCache()
    }
    
    override func tearDown() {
        clearStubs(afterCancelling: KingfisherManager.shared.downloader)
        imageView = nil
        cleanDefaultCache()
        KingfisherManager.shared.defaultOptions = .empty
        super.tearDown()
    }

    @MainActor func testImageDownloadForImageView() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData, length: 123)

        var progressBlockIsCalled = false
        
        imageView.kf.setImage(
            with: url,
            progressBlock: { _, _ in
                progressBlockIsCalled = true
                XCTAssertTrue(Thread.isMainThread)
            })
        {
            result in
            XCTAssertTrue(progressBlockIsCalled)
            XCTAssertNotNil(result.value)

            let value = result.value!
            XCTAssertTrue(value.image.renderEqual(to: testImage))
            XCTAssertTrue(self.imageView.image!.renderEqual(to: testImage))
            
            XCTAssertEqual(value.cacheType, .none)
            XCTAssertTrue(Thread.isMainThread)
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testImageDownloadCompletionHandlerRunningOnMainQueue() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)

        let customQueue = DispatchQueue(label: "com.kingfisher.testQueue")
        imageView.kf.setImage(
            with: url,
            options: [.callbackQueue(.dispatch(customQueue))],
            progressBlock: { _, _ in XCTAssertTrue(Thread.isMainThread) })
        {
            result in
            XCTAssertTrue(Thread.isMainThread)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testImageDownloadWithResourceForImageView() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData, length: 123)

        var progressBlockIsCalled = false

        let resource = KF.ImageResource(downloadURL: url)
        imageView.kf.setImage(
            with: resource,
            progressBlock: { _, _ in progressBlockIsCalled = true })
        {
            result in
            XCTAssertTrue(progressBlockIsCalled)
            XCTAssertNotNil(result.value)

            let value = result.value!
            XCTAssertTrue(value.image.renderEqual(to: testImage))
            XCTAssertTrue(self.imageView.image!.renderEqual(to: testImage))

            XCTAssertEqual(value.cacheType, .none)
            XCTAssertTrue(Thread.isMainThread)

            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testImageDownloadCancelForImageView() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        let task = imageView.kf.setImage(
            with: url,
            progressBlock: { _, _ in XCTFail() })
        {
            result in
            XCTAssertNotNil(result.error)
            exp.fulfill()
        }

        XCTAssertNotNil(task)
        task?.cancel()
        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testImageViewNotRetainedByInFlightDownload() {
        // https://github.com/onevcat/Kingfisher/issues/2313
        // A download that is still in flight must not keep its target image view alive. Once the
        // view's owner is released, the view should be deallocated immediately instead of surviving
        // until the download finishes.
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakImageView: KFCrossPlatformImageView?
        autoreleasepool {
            let imageView = KFCrossPlatformImageView()
            weakImageView = imageView
            imageView.kf.setImage(with: url) { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            }
            // The stubbed response is held, so the download is still in flight at this point.
        }

        // The image view has no other owner, so the pending download must not keep it alive.
        XCTAssertNil(weakImageView, "The image view should be released while its download is still in flight.")

        // The download itself should keep running, call the completion handler, and populate the cache.
        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)

    }

    @MainActor func testImageSettableObjectNotRetainedByInFlightDownload() {
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakTarget: TestImageComponent?
        autoreleasepool {
            let target = TestImageComponent()
            weakTarget = target
            target.kf.setImage(with: url) { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            }
        }

        XCTAssertNil(weakTarget, "An image-settable object should be released while its download is still in flight.")

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)
    }

    @MainActor func testTextAttachmentAndAttributedViewNotRetainedByInFlightDownload() {
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakAttachment: NSTextAttachment?
        weak var weakAttributedView: KFCrossPlatformView?
        autoreleasepool {
            let attributedView = KFCrossPlatformView()
            let attachment = NSTextAttachment()
            weakAttachment = attachment
            weakAttributedView = attributedView
            attachment.kf.setImage(with: url, attributedView: attributedView, completionHandler: { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            })
        }

        XCTAssertNil(weakAttachment, "A text attachment should be released while its download is still in flight.")
        XCTAssertNil(weakAttributedView, "An attributed view should not be retained by an attachment download.")

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)
    }

    // A retry starts a new download task. `cancelDownloadTask()` has to reach it, as it does for image views.
    @MainActor func testTextAttachmentCancelStopsRetriedDownload() {
        let completion = expectation(description: #function)
        let url = URL(string: "https://kingfisher.test/attachment-retry-\(UUID().uuidString)")!
        stub(url, errorCode: 404)
        let retriedStub = LockIsolated<NetworkStub?>(nil)
        let delayRetry = DelayRetryStrategy(maxRetryCount: 3, retryInterval: .seconds(0))
        let retry = RecordingRetryStrategy { context, retryHandler in
            if context.retriedCount == 0 {
                // Hold the retried request so it is still in flight when the download is cancelled.
                retriedStub.setValue(heldStub(url, data: testImageData))
            }
            delayRetry.retry(context: context, retryHandler: retryHandler)
        }

        let attachment = NSTextAttachment()
        let attributedView = KFCrossPlatformView()
        attachment.kf.setImage(
            with: url,
            attributedView: attributedView,
            options: [.retryStrategy(retry)],
            completionHandler: { result in
                XCTAssertTrue(result.error?.isTaskCancelled ?? false, "Expected a cancellation, got: \(result)")
                completion.fulfill()
            }
        )

        let retried = expectation(description: "The retried request is in flight")
        poll(until: { retriedStub.value?.requestCount == 1 }) { retried.fulfill() }
        wait(for: [retried], timeout: 3)
        attachment.kf.cancelDownloadTask()

        wait(for: [completion], timeout: 3)
        if let retriedStub = retriedStub.value {
            wait(for: [retriedStub.stoppedRequestExpectation()], timeout: 3)
        }
    }

    // A loading replaced by a new `setImage` can still start a retry later. Its task must not replace the task of the
    // current loading, or `cancelDownloadTask()` would stop the wrong download.
    @MainActor func testTextAttachmentRetryOfReplacedLoadingDoesNotReplaceCurrentTask() {
        let attachment = NSTextAttachment()
        let attributedView = KFCrossPlatformView()
        assertRetryOfReplacedLoadingDoesNotReplaceCurrentTask(
            setImage: { url, options, completion in
                attachment.kf.setImage(
                    with: url, attributedView: attributedView, options: options, completionHandler: completion)
            },
            cancel: { attachment.kf.cancelDownloadTask() }
        )
    }

    @MainActor func testImageViewRetryOfReplacedLoadingDoesNotReplaceCurrentTask() {
        let imageView = self.imageView!
        assertRetryOfReplacedLoadingDoesNotReplaceCurrentTask(
            setImage: { url, options, completion in
                imageView.kf.setImage(with: url, options: options, completionHandler: completion)
            },
            cancel: { imageView.kf.cancelDownloadTask() }
        )
    }

    // Buttons and other image components share this code path.
    @MainActor func testImageComponentRetryOfReplacedLoadingDoesNotReplaceCurrentTask() {
        let component = TestImageComponent()
        assertRetryOfReplacedLoadingDoesNotReplaceCurrentTask(
            setImage: { url, options, completion in
                component.kf.setImage(with: .network(url), options: options, completionHandler: completion)
            },
            cancel: { component.kf.cancelDownloadTask() }
        )
    }

    // A request modifier that rejects the first URL fails it at once, so the alternative source starts before
    // `setImage` returns. `cancelDownloadTask()` has to reach that download.
    @MainActor func testImageViewCancelStopsAlternativeSourceStartedBeforeSetImageReturns() {
        let imageView = self.imageView!
        assertCancelStopsAlternativeSourceStartedBeforeSetImageReturns(
            setImage: { url, options, completion in
                imageView.kf.setImage(with: url, options: options, completionHandler: completion)
            },
            cancel: { imageView.kf.cancelDownloadTask() }
        )
    }

    @MainActor func testTextAttachmentCancelStopsAlternativeSourceStartedBeforeSetImageReturns() {
        let attachment = NSTextAttachment()
        let attributedView = KFCrossPlatformView()
        assertCancelStopsAlternativeSourceStartedBeforeSetImageReturns(
            setImage: { url, options, completion in
                attachment.kf.setImage(
                    with: url, attributedView: attributedView, options: options, completionHandler: completion)
            },
            cancel: { attachment.kf.cancelDownloadTask() }
        )
    }

    @MainActor func testImageComponentCanCancelAnInlineAlternativeImmediately() {
        let component = TestImageComponent()
        let original = testURLs[0]
        let alternative = testURLs[1]
        let download = heldStub(alternative, data: testImageData)
        let cancelled = expectation(description: #function)
        component.kf.setImage(with: .network(original), options: [
            .requestModifier(AnyModifier { $0.url == original ? nil : $0 }),
            .alternativeSources([.network(alternative)])
        ], completionHandler: { result in
            XCTAssertTrue(result.error?.isTaskCancelled == true, "Expected cancellation, got \(result)")
            cancelled.fulfill()
        })

        // Do not yield the main thread between setImage and cancelDownloadTask.
        component.kf.cancelDownloadTask()
        download.release()
        wait(for: [cancelled], timeout: 3)
        XCTAssertNil(component.image)
    }

    @MainActor func testCancelAlternativeAfterRejectedOriginalCacheFallback() {
        assertCancelAlternativeAfterRejectedFallback(options: [.processingQueue(.untouch)])
    }

    @MainActor func testCancelAlternativeAfterRejectedOriginalCacheFallbackWithAsyncCacheCheck() {
        assertCancelAlternativeAfterRejectedFallback(options: [.processingQueue(.untouch), .asyncCacheTypeCheck])
    }

    @MainActor func testCancelAlternativeAfterBackgroundCacheFallback() {
        let queue = OperationQueue()
        assertCancelAlternativeAfterRejectedFallback(options: [.processingQueue(.operationQueue(queue))]) {
            // Let the failed request and its task update both reach the main queue before it drains.
            queue.waitUntilAllOperationsAreFinished()
        }
    }

    @MainActor private func assertCancelAlternativeAfterRejectedFallback(
        options: KingfisherOptionsInfo, afterStart: () -> Void = {}
    ) {
        let original = testURLs[0]
        let alternative = testURLs[1]
        let stored = expectation(description: "Corrupt original stored")
        KingfisherManager.shared.cache.storeToDisk(Data("invalid".utf8), forKey: original.cacheKey) { _ in
            stored.fulfill()
        }
        wait(for: [stored], timeout: 3)

        let download = heldStub(alternative, data: testImageData)
        defer { download.release() }
        let cancelled = expectation(description: #function)
        imageView.kf.setImage(with: original, options: [
            .processor(SimpleProcessor()), .loadDiskFileSynchronously,
            .requestModifier(AnyModifier { $0.url == original ? nil : $0 }),
            .alternativeSources([.network(alternative)])
        ] + options, completionHandler: { result in
            XCTAssertTrue(result.error?.isTaskCancelled == true, "Expected cancellation, got \(result)")
            cancelled.fulfill()
        })

        afterStart()
        wait(for: [download.requestExpectation()], timeout: 3)
        imageView.kf.cancelDownloadTask()
        wait(for: [cancelled, download.stoppedRequestExpectation()], timeout: 3)
        XCTAssertNil(imageView.image)
    }

    @MainActor private func assertCancelStopsAlternativeSourceStartedBeforeSetImageReturns(
        setImage: (URL, KingfisherOptionsInfo, @escaping @MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void) -> Void,
        cancel: () -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let originalURL = URL(string: "https://kingfisher.test/rejected-\(UUID().uuidString)")!
        let alternativeURL = URL(string: "https://kingfisher.test/alternative-\(UUID().uuidString)")!
        let alternativeStub = heldStub(alternativeURL, data: testImageData)
        let modifier = AnyModifier { $0.url == originalURL ? nil : $0 }
        let cancelled = expectation(description: "The alternative loading reports the cancellation")
        setImage(originalURL, [.requestModifier(modifier), .alternativeSources([.network(alternativeURL)])], { result in
            XCTAssertTrue(result.error?.isTaskCancelled ?? false, "Expected a cancellation, got: \(result)",
                          file: file, line: line)
            cancelled.fulfill()
        })
        wait(for: [alternativeStub.requestExpectation()], timeout: 3)

        cancel()
        wait(for: [cancelled, alternativeStub.stoppedRequestExpectation()], timeout: 3)
    }

    @MainActor private func assertRetryOfReplacedLoadingDoesNotReplaceCurrentTask(
        setImage: (URL, KingfisherOptionsInfo, @escaping @MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void) -> Void,
        cancel: () -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let replacedURL = URL(string: "https://kingfisher.test/replaced-\(UUID().uuidString)")!
        stub(replacedURL, errorCode: 404)
        let pendingRetry = LockIsolated<(@Sendable (RetryDecision) -> Void)?>(nil)
        let replacedRetriedStub = LockIsolated<NetworkStub?>(nil)
        let retry = RecordingRetryStrategy { _, retryHandler in
            // Keep the decision until the loading has been replaced.
            replacedRetriedStub.setValue(heldStub(replacedURL, data: testImageData))
            pendingRetry.setValue(retryHandler)
        }
        setImage(replacedURL, [.retryStrategy(retry)], { _ in })
        let failed = expectation(description: "The replaced loading waits for its retry decision")
        poll(until: { pendingRetry.value != nil }) { failed.fulfill() }
        wait(for: [failed], timeout: 3)

        let currentURL = URL(string: "https://kingfisher.test/current-\(UUID().uuidString)")!
        let currentStub = heldStub(currentURL, data: testImageData)
        let currentCancelled = expectation(description: "The current loading reports the cancellation")
        setImage(currentURL, [], { result in
            XCTAssertTrue(result.error?.isTaskCancelled ?? false, "Expected a cancellation, got: \(result)",
                          file: file, line: line)
            currentCancelled.fulfill()
        })
        wait(for: [currentStub.requestExpectation()], timeout: 3)

        pendingRetry.value?(.retry(userInfo: nil))
        if let replacedRetriedStub = replacedRetriedStub.value {
            wait(for: [replacedRetriedStub.requestExpectation()], timeout: 3)
        }
        // Let the task update of the replaced loading reach the main queue.
        let settled = expectation(description: "Main queue settled")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 3)

        cancel()
        wait(for: [currentCancelled, currentStub.stoppedRequestExpectation()], timeout: 3)
        XCTAssertEqual(replacedRetriedStub.value?.stoppedRequestCount, 0, file: file, line: line)
        replacedRetriedStub.value?.release()
    }

    #if canImport(PhotosUI) && !os(watchOS)
    @MainActor func testLivePhotoViewNotRetainedByInFlightDownload() {
        let completion = expectation(description: #function)
        let stubs = [
            heldStub(LivePhotoURL.heic, data: testImageData),
            heldStub(LivePhotoURL.mov, data: testImageData)
        ]

        weak var weakView: PHLivePhotoView?
        autoreleasepool {
            let view = PHLivePhotoView()
            weakView = view
            view.kf.setImage(with: [LivePhotoURL.heic, LivePhotoURL.mov]) { result in
                // The stubbed data is not a real live photo, so PhotoKit ends the request with an
                // error. What matters is that the terminal result is still forwarded after the
                // view is released, and that the downloaded resources are cached.
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            }
        }

        XCTAssertNil(weakView, "A live photo view should be released while its downloads are still in flight.")

        stubs.forEach { $0.release() }
        waitForExpectations(timeout: 5, handler: nil)

        let cache = KingfisherManager.shared.cache
        XCTAssertTrue(
            cache.isCached(
                forKey: LivePhotoURL.heic.cacheKey,
                processorIdentifier: LivePhotoImageProcessor.default.identifier,
                forcedExtension: LivePhotoURL.heic.pathExtension
            )
        )
        XCTAssertTrue(
            cache.isCached(
                forKey: LivePhotoURL.mov.cacheKey,
                processorIdentifier: LivePhotoImageProcessor.default.identifier,
                forcedExtension: LivePhotoURL.mov.pathExtension
            )
        )
    }
    #endif

    @MainActor func testImageDownloadCancelPartialTaskBeforeRequest() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        let group = DispatchGroup()
        
        group.enter()
        let task1 = KF.url(url)
            .onFailure { _ in group.leave() }
            .set(to: imageView)
        
        group.enter()
        KF.url(url)
            .onSuccess { _ in group.leave() }
            .set(to: imageView)
        
        group.enter()
        let anotherImageView = KFCrossPlatformImageView()
        KF.url(url)
            .onSuccess { _ in group.leave() }
            .set(to: anotherImageView)
        
        task1?.cancel()
        stub.release()
        
        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testImageDownloadCancelAllTasksAfterRequestStarted() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        let group = DispatchGroup()
        
        group.enter()
        let task1 = imageView.kf.setImage(with: url) { result in
            XCTAssertNotNil(result.error)
            group.leave()
        }
        
        group.enter()
        let task2 = imageView.kf.setImage(with: url) { result in
            XCTAssertNotNil(result.error)
            group.leave()
        }
        
        group.enter()
        let task3 = imageView.kf.setImage(with: url) { result in
            XCTAssertNotNil(result.error)
            group.leave()
        }

        task1?.cancel()
        task2?.cancel()
        task3?.cancel()
        stub.release()
        
        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testImageDownloadMultipleCaches() {
        
        let cache1 = ImageCache(name: "cache1")
        let cache2 = ImageCache(name: "cache2")
        
        cache1.clearDiskCache()
        cache2.clearDiskCache()
        cleanDefaultCache()
        
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)

        let key = url.cacheKey

        imageView.kf.setImage(with: url, options: [.targetCache(cache1)]) { result in

            XCTAssertTrue(cache1.imageCachedType(forKey: key).cached)
            XCTAssertFalse(cache2.imageCachedType(forKey: key).cached)
            XCTAssertFalse(KingfisherManager.shared.cache.imageCachedType(forKey: key).cached)
            
            self.imageView.kf.setImage(with: url, options: [.targetCache(cache2), .waitForCache]) { result in
                XCTAssertTrue(cache1.imageCachedType(forKey: key).cached)
                XCTAssertTrue(cache2.imageCachedType(forKey: key).cached)
                XCTAssertFalse(KingfisherManager.shared.cache.imageCachedType(forKey: key).cached)
                exp.fulfill()
            }
        }
        
        waitForExpectations(timeout: 5) { error in
            clearCaches([cache1, cache2])
        }
    }
    
    @MainActor func testIndicatorViewExisting() {
        imageView.kf.indicatorType = .activity
        XCTAssertNotNil(imageView.kf.indicator)
        XCTAssertTrue(imageView.kf.indicator is ActivityIndicator)

        imageView.kf.indicatorType = .none
        XCTAssertNil(imageView.kf.indicator)
    }
    
    @MainActor func testWrapperSettersDoNotRequireMutableWrapper() {
        // The wrapper setters are `nonmutating`, so a `let` copy is enough to configure the view.
        let kf = imageView.kf
        kf.indicatorType = .activity
        XCTAssertNotNil(imageView.kf.indicator)
        XCTAssertTrue(imageView.kf.indicator is ActivityIndicator)

        kf.indicatorType = .none
        XCTAssertNil(imageView.kf.indicator)
    }
    
    #if canImport(PhotosUI) && !os(watchOS)
    @MainActor func testLivePhotoViewWrapperSettersDoNotRequireMutableWrapper() {
        let view = PHLivePhotoView()
        let kf = view.kf
        kf.targetSize = CGSize(width: 10, height: 20)
        kf.contentMode = .aspectFill

        XCTAssertEqual(view.kf.targetSize, CGSize(width: 10, height: 20))
        XCTAssertEqual(view.kf.contentMode, .aspectFill)
    }
    #endif
    
    @MainActor func testCustomizeStructIndicatorExisting() {
        struct StructIndicator: Indicator {
            let view = KFCrossPlatformView()
            func startAnimatingView() {}
            func stopAnimatingView() {}
        }
        
        imageView.kf.indicatorType = .custom(indicator: StructIndicator())
        XCTAssertNotNil(imageView.kf.indicator)
        XCTAssertTrue(imageView.kf.indicator is StructIndicator)
        
        imageView.kf.indicatorType = .none
        XCTAssertNil(imageView.kf.indicator)
    }
    
    @MainActor func testActivityIndicatorViewAnimating() {
        imageView.kf.indicatorType = .activity
        
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        imageView.kf.setImage(with: url, progressBlock: { receivedSize, totalSize in
            let indicator = self.imageView.kf.indicator
            XCTAssertNotNil(indicator)
            XCTAssertFalse(indicator!.view.isHidden)
        })
        {
            result in
            let indicator = self.imageView.kf.indicator
            XCTAssertTrue(indicator!.view.isHidden)
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testCanUseImageIndicatorViewAnimating() {
        
        imageView.kf.indicatorType = .image(imageData: testImageData)
        XCTAssertTrue(imageView.kf.indicator is ImageIndicator)
        let image = (imageView.kf.indicator?.view as? KFCrossPlatformImageView)?.image
        XCTAssertNotNil(image)
        XCTAssertTrue(image!.renderEqual(to: testImage))
        
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        imageView.kf.setImage(with: url, progressBlock: { receivedSize, totalSize in
            let indicator = self.imageView.kf.indicator
            XCTAssertNotNil(indicator)
            XCTAssertFalse(indicator!.view.isHidden)
        })
        {
            result in
            let indicator = self.imageView.kf.indicator
            XCTAssertTrue(indicator!.view.isHidden)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testCancelImageTaskWithAsyncRequestModifier() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        let task = imageView.kf.setImage(with: url, options: [.requestModifier(AsyncAnyModifier { $0 })]) { result in
            XCTAssertTrue(result.error?.isTaskCancelled ?? false, "Expected a cancellation, got: \(result)")
            exp.fulfill()
        }
        XCTAssertNotNil(task)

        wait(for: [stub.requestExpectation()], timeout: 3)
        imageView.kf.cancelDownloadTask()
        wait(for: [exp, stub.stoppedRequestExpectation()], timeout: 3)

        stub.release()
        XCTAssertNil(imageView.image, "A cancelled loading must not set the image.")
    }

    @MainActor func testCancelImageTask() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        imageView.kf.setImage(with: url, progressBlock: { _, _ in XCTFail() }) { result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isTaskCancelled)
            exp.fulfill()
        }

        self.imageView.kf.cancelDownloadTask()
        stub.release()

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testDownloadForMultipleURLs() {
        let exp = expectation(description: #function)

        stub(testURLs[0], data: testImageData)
        stub(testURLs[1], data: testImageData)

        let group = DispatchGroup()
        
        group.enter()
        imageView.kf.setImage(with: testURLs[0]) { result in
            // The download succeeded, but not with the resource we want.
            XCTAssertNotNil(result.error)
            if case .imageSettingError(
                reason: .notCurrentSourceTask(let result, _, let source)) = result.error!
            {
                XCTAssertEqual(source.url, testURLs[0])
                XCTAssertEqual(result?.originalSource.url, testURLs[0])
                XCTAssertNotEqual(result!.image, self.imageView.image)
            } else {
                XCTFail()
            }
            group.leave()
        }
        
        group.enter()
        self.imageView.kf.setImage(with: testURLs[1]) { result in
            XCTAssertNotNil(result.value?.image)
            XCTAssertEqual(result.value?.source.url, testURLs[1])
            XCTAssertEqual(result.value!.image, self.imageView.image)
            group.leave()
        }
        
        group.notify(queue: .main, execute: exp.fulfill)
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingNilURL() {
        let exp = expectation(description: #function)
        let url: URL? = nil
        imageView.kf.setImage(with: url, progressBlock: { _, _ in XCTFail() }) {
            result in
            XCTAssertNotNil(result.error)
            guard case .imageSettingError(reason: .emptySource) = result.error! else {
                XCTFail()
                fatalError()
            }
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingImageWhileKeepingCurrentOne() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        imageView.image = testImage
        imageView.kf.setImage(with: url) { result in }
        XCTAssertNil(imageView.image)
        
        imageView.image = testImage
        imageView.kf.setImage(with: url, options: [.keepCurrentImageWhileLoading]) { result in
            XCTAssertEqual(self.imageView.image, result.value!.image)
            XCTAssertNotEqual(self.imageView.image, testImage)
            exp.fulfill()
        }
        XCTAssertEqual(testImage, imageView.image)

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingImageKeepingRespectingPlaceholder() {
        let exp = expectation(description: #function)
        
        // While current image is nil, set placeholder
        let url = testURLs[0]
        stub(url, data: testImageData)
        imageView.kf.setImage(with: url, placeholder: testImage, options: [.keepCurrentImageWhileLoading]) { result in
            exp.fulfill()
        }
        XCTAssertEqual(testImage, imageView.image)
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testMe() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        // While current image is not nil, keep it
        let anotherImage = KFCrossPlatformImage(data: testImageJEPGData)
        imageView.image = anotherImage
        imageView.kf.setImage(with: url, placeholder: testImage, options: [.keepCurrentImageWhileLoading]) { result in
            XCTAssertNotEqual(self.imageView.image, anotherImage)
            exp.fulfill()
        }
        XCTAssertEqual(anotherImage, imageView.image)

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSetGIFImageOnlyFirstFrameThenFullFrames() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageGIFData, length: 123)

        func loadFullGIFImage() {
            ImageCache.default.clearMemoryCache()
            
            imageView.kf.setImage(with: url, progressBlock: { _, _ in XCTFail() })
            {
                result in
                let image = result.value?.image
                XCTAssertNotNil(image)
                XCTAssertNotNil(image!.kf.images)
                XCTAssertEqual(image!.kf.images?.count, 8)
                
                XCTAssertEqual(result.value!.cacheType, .disk)
                XCTAssertTrue(Thread.isMainThread)
                
                exp.fulfill()
            }
        }

        var progressBlockIsCalled = false
        imageView.kf.setImage(with: url, options: [.onlyLoadFirstFrame, .waitForCache], progressBlock: { _, _ in
            progressBlockIsCalled = true
            XCTAssertTrue(Thread.isMainThread)
        })
        {
            result in

            XCTAssertTrue(progressBlockIsCalled)
            let image = result.value?.image
            XCTAssertNotNil(image)
            XCTAssertNil(image!.kf.images)

            XCTAssert(result.value!.cacheType == .none)

            let memory = KingfisherManager.shared.cache.memoryStorage.value(forKey: url.cacheKey)
            XCTAssertNotNil(memory)

            let disk = try! KingfisherManager.shared.cache.diskStorage.value(forKey: url.cacheKey)
            XCTAssertNotNil(disk)

            XCTAssertTrue(Thread.isMainThread)
            loadFullGIFImage()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    // https://github.com/onevcat/Kingfisher/issues/1923
    @MainActor func testLoadGIFImageWithDifferentOptions() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageGIFData)
        
        imageView.kf.setImage(with: url) { result in
            let fullImage = result.value?.image
            XCTAssertNotNil(fullImage)
            XCTAssertEqual(fullImage!.kf.images?.count, 8)
            
            self.imageView.kf.setImage(with: url, options: [.onlyLoadFirstFrame]) { result in
                let firstFrameImage = result.value?.image
                XCTAssertNotNil(firstFrameImage)
                XCTAssertNil(firstFrameImage!.kf.images)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3)
    }
    
    // https://github.com/onevcat/Kingfisher/issues/665
    // The completion handler should be called even when the image view loading url gets changed.
    @MainActor func testIssue665() {
        let exp = expectation(description: #function)

        stub(testURLs[0], data: testImageData)
        stub(testURLs[1], data: testImageData)

        let group = DispatchGroup()
        
        group.enter()
        imageView.kf.setImage(with: testURLs[0]) { _ in
            group.leave()
        }
        
        group.enter()
        imageView.kf.setImage(with: testURLs[1]) { _ in
            group.leave()
        }
        
        group.notify(queue: .main, execute: exp.fulfill)
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testImageSettingWithPlaceholder() {
        let exp = expectation(description: #function)
        let url = testURLs[0]

        stub(url, data: testImageData, length: 123)

        let emptyImage = KFCrossPlatformImage()
        var processBlockCalled = false

        imageView.kf.setImage(
            with: url,
            placeholder: emptyImage,
            progressBlock: { _, _ in
                processBlockCalled = true
                XCTAssertEqual(self.imageView.image, emptyImage)
            })
        {
            result in
            XCTAssertTrue(processBlockCalled)
            XCTAssertTrue(self.imageView.image!.renderEqual(to: testImage))
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testImageSettingWithCustomizePlaceholder() {
        let exp = expectation(description: #function)
        let url = testURLs[0]

        stub(url, data: testImageData, length: 123)

        let view = KFCrossPlatformView()
        var processBlockCalled = false

        imageView.kf.setImage(
            with: url,
            placeholder: view,
            progressBlock: { _, _ in
                processBlockCalled = true
                XCTAssertNil(self.imageView.image)
                XCTAssertTrue(self.imageView.subviews.contains(view))
            })
        {
            result in
            XCTAssertTrue(processBlockCalled)
            XCTAssertTrue(self.imageView.image!.renderEqual(to: testImage))
            XCTAssertFalse(self.imageView.subviews.contains(view))
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testCustomizePlaceholderReceivesProgress() {
        let exp = expectation(description: #function)
        let url = testURLs[0]

        stub(url, data: testImageData, length: 123)

        let placeholder = ProgressPlaceholder()
        var reported: [Int64] = []

        imageView.kf.setImage(
            with: url,
            placeholder: placeholder,
            progressBlock: { receivedSize, _ in reported.append(receivedSize) })
        {
            result in
            XCTAssertFalse(placeholder.progress.isEmpty)
            XCTAssertEqual(placeholder.progress.map { $0.receivedSize }, reported)
            XCTAssertTrue(placeholder.progress.allSatisfy { $0.totalSize == 123 })
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }

    // A `nil` source does not cancel the previous loading.
    @MainActor func testCustomizePlaceholderOfNilSourceDoesNotReceivePreviousProgress() {
        let exp = expectation(description: #function)
        let stub = heldStub(testURLs[0], data: testImageData, length: 123)

        let first = ProgressPlaceholder()
        let second = ProgressPlaceholder()
        var reported = 0

        imageView.kf.setImage(
            with: testURLs[0],
            placeholder: first,
            progressBlock: { _, _ in reported += 1 })
        {
            _ in
            XCTAssertGreaterThan(reported, 0)
            XCTAssertTrue(first.progress.isEmpty)
            XCTAssertTrue(second.progress.isEmpty)
            exp.fulfill()
        }
        imageView.kf.setImage(with: nil as URL?, placeholder: second)
        stub.release()

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testSettingNonWorkingImageWithCustomizePlaceholderAndFailureImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]

        stub(url, errorCode: 404)

        let view = KFCrossPlatformView()

        imageView.kf.setImage(
            with: url,
            placeholder: view,
            options: [.onFailureImage(testImage)])
        {
            result in
            XCTAssertEqual(self.imageView.image, testImage)
            XCTAssertFalse(self.imageView.subviews.contains(view))
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingNonWorkingImageWithFailureImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, errorCode: 404)

        imageView.kf.setImage(with: url, options: [.onFailureImage(testImage)]) {
            result in
            XCTAssertNil(result.value)

            if case KingfisherError.responseError(let reason) = result.error!,
               case .URLSessionError(error: let nsError) = reason
            {
                XCTAssertEqual((nsError as NSError).code, 404)
            } else {
                XCTFail()
            }
            XCTAssertEqual(self.imageView.image, testImage)
            exp.fulfill()
        }
        XCTAssertNil(imageView.image)
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    @MainActor func testSettingNonWorkingImageWithEmptyFailureImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, errorCode: 404)
        
        imageView.kf.setImage(with: url, placeholder: testImage, options: [.onFailureImage(nil)]) {
            result in
            XCTAssertNil(result.value)
            XCTAssertNil(self.imageView.image)
            exp.fulfill()
        }
        XCTAssertEqual(testImage, imageView.image)
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    @MainActor func testSettingNonWorkingImageWithoutFailureImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, errorCode: 404)
        
        imageView.kf.setImage(with: url, placeholder: testImage) {
            result in
            XCTAssertNil(result.value)
            XCTAssertEqual(testImage, self.imageView.image)
            exp.fulfill()
        }
        XCTAssertEqual(testImage, imageView.image)
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    // https://github.com/onevcat/Kingfisher/issues/1053
    @MainActor func testSetSameURLWithDifferentProcessors() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let size1 = CGSize(width: 10, height: 10)
        let p1 = ResizingImageProcessor(referenceSize: size1)
        let size2 = CGSize(width: 20, height: 20)
        let p2 = ResizingImageProcessor(referenceSize: size2)
        let coordinator = CoordinatingCacheSerializer()
        let cache = KingfisherManager.shared.cache

        cache.store(testImage, original: testImageData, forKey: url.cacheKey, toDisk: true) { _ in
            Task { @MainActor in
                cache.clearMemoryCache()

                let completionGroup = DispatchGroup()

                completionGroup.enter()
                self.imageView.kf.setImage(
                    with: url,
                    options: [.processor(p1), .cacheSerializer(coordinator)]
                ) { result in
                    XCTAssertNotNil(result.error)
                    XCTAssertTrue(result.error!.isNotCurrentTask)
                    completionGroup.leave()
                }

                DispatchQueue.global().async {
                    coordinator.waitUntilFirstCallEntered()

                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            completionGroup.enter()
                            self.imageView.kf.setImage(
                                with: url,
                                options: [.processor(p2), .cacheSerializer(coordinator)]
                            ) { result in
                                XCTAssertNotNil(result.value)
                                XCTAssertEqual(result.value!.image.size, size2)
                                completionGroup.leave()
                            }

                            coordinator.allowFirstCallToProceed()
                        }
                    }
                }

                completionGroup.notify(queue: .main) {
                    exp.fulfill()
                }
            }
        }

        waitForExpectations(timeout: 5, handler: nil)
    }
    
    @MainActor func testMemoryImageCacheExtendingExpirationTask() {
        let exp = expectation(description: #function)
        let clock = TestClock().install()
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let options: KingfisherOptionsInfo = [.cacheMemoryOnly, .memoryCacheExpiration(.seconds(1)), .memoryCacheAccessExtendingExpiration(.expirationTime(.seconds(100)))]
       
        imageView.kf.setImage(with: url, options: options) { result in
            XCTAssertNotNil(result.value?.image)
            XCTAssertTrue(result.value!.cacheType == .none)
            
            let cacheKey = result.value!.source.cacheKey as NSString
            let expirationTime1 = ImageCache.default.memoryStorage.storage.object(forKey: cacheKey)?.estimatedExpiration
            XCTAssertNotNil(expirationTime1)
            
            clock.advance(by: 0.5)
            self.imageView.kf.setImage(with: url, options: options) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertTrue(result.value!.cacheType == .memory)
                
                let expirationTime2 = ImageCache.default.memoryStorage.storage.object(forKey: cacheKey)?.estimatedExpiration
                
                XCTAssertNotNil(expirationTime2)
                XCTAssertNotEqual(expirationTime1, expirationTime2)
                XCTAssert(expirationTime1!.isPast(referenceDate: expirationTime2!))
                XCTAssertGreaterThan(expirationTime2!.timeIntervalSince(expirationTime1!), 10)
                
                exp.fulfill()
            }
        }

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testMemoryImageCacheNotExtendingExpirationTask() {
        let exp = expectation(description: #function)
        let clock = TestClock().install()
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let options: KingfisherOptionsInfo = [.cacheMemoryOnly, .memoryCacheExpiration(.seconds(1)), .memoryCacheAccessExtendingExpiration(.none)]
  
        imageView.kf.setImage(with: url, options: options) { result in
            XCTAssertNotNil(result.value?.image)
            XCTAssertTrue(result.value!.cacheType == .none)
            
            let cacheKey = result.value!.source.cacheKey as NSString
            let expirationTime1 = ImageCache.default.memoryStorage.storage.object(forKey: cacheKey)?.estimatedExpiration
            XCTAssertNotNil(expirationTime1)
            
            clock.advance(by: 0.5)
            self.imageView.kf.setImage(with: url, options: options) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertTrue(result.value!.cacheType == .memory)
                
                let expirationTime2 = ImageCache.default.memoryStorage.storage.object(forKey: cacheKey)?.estimatedExpiration
                
                XCTAssertNotNil(expirationTime2)
                XCTAssertEqual(expirationTime1, expirationTime2)
                
                exp.fulfill()
            }
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testDiskImageCacheExtendingExpirationTask() {
        let exp = expectation(description: #function)
        let clock = TestClock().install()
        let url = testURLs[0]
        stub(url, data: testImageData)

        let options: KingfisherOptionsInfo = [.memoryCacheExpiration(.expired),
                                              .diskCacheExpiration(.seconds(2)),
                                              .diskCacheAccessExtendingExpiration(.expirationTime(.seconds(100)))]

        imageView.kf.setImage(with: url, options: options) { result in
            XCTAssertNotNil(result.value?.image)
            XCTAssertTrue(result.value!.cacheType == .none)

            clock.advance(by: 1)
            self.imageView.kf.setImage(with: url, options: options) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertTrue(result.value!.cacheType == .disk)
                clock.advance(by: 2)
                self.imageView.kf.setImage(with: url, options: options) { result in
                    XCTAssertNotNil(result.value?.image)
                    XCTAssertTrue(result.value!.cacheType == .disk)

                    exp.fulfill()
                }
            }
        }

        waitForExpectations(timeout: 5, handler: nil)
    }

    @MainActor func testDiskImageCacheNotExtendingExpirationTask() {
        let exp = expectation(description: #function)
        let clock = TestClock().install()
        let url = testURLs[0]
        stub(url, data: testImageData)

        let options: KingfisherOptionsInfo = [.memoryCacheExpiration(.expired),
                                              .diskCacheExpiration(.seconds(2)),
                                              .diskCacheAccessExtendingExpiration(.none)]

        imageView.kf.setImage(with: url, options: options) { result in
            XCTAssertNotNil(result.value?.image)
            XCTAssertTrue(result.value!.cacheType == .none)

            clock.advance(by: 1)
            self.imageView.kf.setImage(with: url, options: options) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertTrue(result.value!.cacheType == .disk)
                clock.advance(by: 2)
                self.imageView.kf.setImage(with: url, options: options) { result in
                    XCTAssertNotNil(result.value?.image)
                    XCTAssertTrue(result.value!.cacheType == .none)

                    exp.fulfill()
                }
            }
        }

        waitForExpectations(timeout: 5, handler: nil)
    }

    @MainActor func testImageSettingWithAlternativeSource() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)

        let brokenURL = URL(string: "https://kingfisher.test/image-view-alternative-source")!
        stub(brokenURL, data: Data())

        imageView.kf.setImage(
            with: .network(brokenURL),
            options: [.alternativeSources([.network(url)])]
        ) { result in
            XCTAssertNotNil(result.value)
            XCTAssertEqual(result.value!.source.url, url)
            XCTAssertEqual(result.value!.originalSource.url, brokenURL)
            exp.fulfill()
        }
        waitForExpectations(timeout: 10, handler: nil)
    }

    @MainActor func testImageSettingCanCancelAlternativeSource() {
        let completed = expectation(description: "Alternative source cancelled")
        let started = expectation(description: "Alternative download started")
        // A cancelled URLProtocol can start late. Do not let it match the next test's held stub.
        let url = URL(string: "https://kingfisher.test/alternative-cancel/\(UUID().uuidString)")!
        let dataStub = heldStub(url, data: testImageData)
        defer { dataStub.release() }

        let brokenURL = URL(string: "https://kingfisher.test/original-cancel/\(UUID().uuidString)")!
        stub(brokenURL, data: Data())
        let modifier = DownloadStartObserver(onDownloadTaskStarted: { task in
            if task?.sessionTask?.task.originalRequest?.url == url {
                started.fulfill()
            }
        })

        imageView.kf.setImage(
            with: .network(brokenURL),
            options: [.alternativeSources([.network(url)]), .requestModifier(modifier)]
        ) { result in
            defer { completed.fulfill() }
            guard case .requestError(reason: .taskCancelled(let task, _)) = result.error else {
                XCTFail("The error should be a task cancelled.")
                return
            }
            XCTAssertEqual(task.task.originalRequest?.url, url, "Should be the alternative url cancelled.")
        }

        // A fixed delay can cancel the original request before the fallback starts on a busy runner.
        wait(for: [started], timeout: 3)
        imageView.kf.cancelDownloadTask()
        wait(for: [completed], timeout: 3)
    }

    @MainActor func testLowDataModeSource() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData)

        // Stub a failure of `.constrained`. It is what happens when an image downloading fails when low data mode on.
        let brokenURL = testURLs[1]
        let error = URLError(
            .notConnectedToInternet,
            userInfo: [NSURLErrorNetworkUnavailableReasonKey: URLError.NetworkUnavailableReason.constrained.rawValue]
        )
        stub(brokenURL, error: error)

        imageView.kf.setImage(with: .network(brokenURL), options: [.lowDataMode(.network(url))]) { result in
            XCTAssertNotNil(result.value)
            XCTAssertEqual(result.value?.source.url, url)
            XCTAssertEqual(result.value?.originalSource.url, brokenURL)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

}

extension KFCrossPlatformView: @retroactive Placeholder {}

@MainActor
private final class ProgressPlaceholder: Placeholder {
    var progress: [(receivedSize: Int64, totalSize: Int64)] = []

    func add(to imageView: KFCrossPlatformImageView) {}
    func remove(from imageView: KFCrossPlatformImageView) {}
    func updateProgress(receivedSize: Int64, totalSize: Int64) {
        progress.append((receivedSize, totalSize))
    }
}
