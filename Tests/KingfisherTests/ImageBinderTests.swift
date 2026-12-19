//
//  ImageBinderTests.swift
//  Kingfisher
//
//  Created by kjy on 7/16/26.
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

private enum DelayedImageDataProviderError: Error, Sendable {
    case expected
}

private final class DelayedImageDataProvider: ImageDataProvider, @unchecked Sendable {
    let cacheKey = "com.onevcat.KingfisherTests.ImageBinder.\(UUID().uuidString)"
    private let result: Result<Data, DelayedImageDataProviderError>
    private let onResultProvided: @Sendable () -> Void

    init(
        result: Result<Data, DelayedImageDataProviderError>,
        onResultProvided: @escaping @Sendable () -> Void
    ) {
        self.result = result
        self.onResultProvided = onResultProvided
    }

    func data(handler: @escaping @Sendable (Result<Data, any Error>) -> Void) {
        let result = result
        let onResultProvided = onResultProvided
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            onResultProvided()
            switch result {
            case .success(let data):
                handler(.success(data))
            case .failure(let error):
                handler(.failure(error))
            }
        }
    }
}

private struct FailingImageDataProvider: ImageDataProvider {
    let cacheKey = "com.onevcat.KingfisherTests.ImageBinder.failing.\(UUID().uuidString)"

    func data(handler: @escaping @Sendable (Result<Data, any Error>) -> Void) {
        handler(.failure(DelayedImageDataProviderError.expected))
    }
}

class ImageBinderTests: XCTestCase {
    private func makeSharedDownloadTasks(priorities: [Float]) -> [DownloadTask] {
        let url = URL(string: "https://example.com/shared-priority.png")!
        let sessionTask = SessionDataTask(task: URLSession.shared.dataTask(with: url))
        return priorities.map { priority in
            let options = KingfisherParsedOptionsInfo([.downloadPriority(priority)])
            let callback = SessionDataTask.TaskCallback(onCompleted: nil, options: options)
            let token = sessionTask.addCallback(callback)!
            let actualTask = DownloadTask(sessionTask: sessionTask, cancelToken: token)
            let linkedTask = DownloadTask()
            linkedTask.linkToTask(actualTask)
            return linkedTask
        }
    }

    @MainActor
    func testFadeCallsSuccessAfterMarkingLoadedOnCustomCallbackQueue() async {
        let callbackQueue = DispatchQueue(
            label: "com.onevcat.KingfisherTests.ImageBinder.callback"
        )
        let provider = RawImageDataProvider(
            data: testImagePNGData,
            cacheKey: "com.onevcat.KingfisherTests.ImageBinder.\(UUID().uuidString)"
        )
        let context = KFImage.Context<Image>(source: .provider(provider))
        var options = context.options
        options.callbackQueue = .dispatch(callbackQueue)
        options.transition = .fade(0.2)
        context.options = options

        let binder = KFImage.ImageBinder()
        let success = expectation(description: "Success is called after loading")

        context.onSuccessDelegate.delegate(on: self) { _, _ in
            XCTAssertTrue(binder.loaded)
            XCTAssertNotNil(binder.loadedImage)
            success.fulfill()
        }

        binder.start(context: context)

        await fulfillment(of: [success], timeout: 1)
    }

    @MainActor
    func testLoadTransitionCallsSuccessAfterMarkingLoadedOnCustomCallbackQueue() async {
        let callbackQueue = DispatchQueue(
            label: "com.onevcat.KingfisherTests.ImageBinder.callback"
        )
        let provider = RawImageDataProvider(
            data: testImagePNGData,
            cacheKey: "com.onevcat.KingfisherTests.ImageBinder.\(UUID().uuidString)"
        )
        let context = KFImage.Context<Image>(source: .provider(provider))
        var options = context.options
        options.callbackQueue = .dispatch(callbackQueue)
        context.options = options
        context.swiftUITransition = .opacity

        let binder = KFImage.ImageBinder()
        let success = expectation(description: "Success is called after loading")

        context.onSuccessDelegate.delegate(on: self) { _, _ in
            XCTAssertTrue(binder.loaded)
            XCTAssertNotNil(binder.loadedImage)
            success.fulfill()
        }

        binder.start(context: context)

        await fulfillment(of: [success], timeout: 1)
    }

    @MainActor
    func testBinderNotRetainedByInFlightDataProvider() async {
        let dataProvided = expectation(description: "Data provider finishes")
        let provider = DelayedImageDataProvider(
            result: .success(testImagePNGData),
            onResultProvided: { dataProvided.fulfill() }
        )
        let context = KFImage.Context<Image>(source: .provider(provider))

        weak var weakBinder: KFImage.ImageBinder?
        autoreleasepool {
            let binder = KFImage.ImageBinder()
            weakBinder = binder
            binder.start(context: context)
        }

        XCTAssertNil(weakBinder, "A binder should be released while its image retrieval is still in flight.")

        await fulfillment(of: [dataProvided], timeout: 1)
    }

    @MainActor
    func testReleasedBinderForwardsSuccess() async {
        let resultReceived = expectation(description: "Success is forwarded")
        let provider = DelayedImageDataProvider(
            result: .success(testImagePNGData),
            onResultProvided: {}
        )
        let context = KFImage.Context<Image>(source: .provider(provider))
        context.onSuccessDelegate.delegate(on: self) { _, result in
            XCTAssertNotNil(result.image)
            resultReceived.fulfill()
        }

        weak var weakBinder: KFImage.ImageBinder?
        autoreleasepool {
            let binder = KFImage.ImageBinder()
            weakBinder = binder
            binder.start(context: context)
        }

        XCTAssertNil(weakBinder, "A binder should be released while its image retrieval is still in flight.")

        await fulfillment(of: [resultReceived], timeout: 1)
    }

    @MainActor
    func testReleasedBinderForwardsFailure() async {
        let resultReceived = expectation(description: "Failure is forwarded")
        let provider = DelayedImageDataProvider(
            result: .failure(.expected),
            onResultProvided: {}
        )
        let context = KFImage.Context<Image>(source: .provider(provider))
        context.onFailureDelegate.delegate(on: self) { _, _ in
            resultReceived.fulfill()
        }

        weak var weakBinder: KFImage.ImageBinder?
        autoreleasepool {
            let binder = KFImage.ImageBinder()
            weakBinder = binder
            binder.start(context: context)
        }

        XCTAssertNil(weakBinder, "A binder should be released while its image retrieval is still in flight.")

        await fulfillment(of: [resultReceived], timeout: 1)
    }

    // A retry starts a new download task. `cancel()` has to reach that task, not the first one that already failed.
    @MainActor
    func testCancelStopsRetriedDownload() async {
        defer { NetworkStubRegistry.reset() }
        let url = URL(string: "https://example.com/binder-retry-\(UUID().uuidString).png")!
        stub(url, errorCode: 404)
        let retriedStub = LockIsolated<NetworkStub?>(nil)
        let delayRetry = DelayRetryStrategy(maxRetryCount: 3, retryInterval: .seconds(0))
        let retry = RecordingRetryStrategy { context, retryHandler in
            if context.retriedCount == 0 {
                // Hold the retried request so it is still in flight when the binder is cancelled.
                retriedStub.setValue(heldStub(url, data: testImagePNGData))
            }
            delayRetry.retry(context: context, retryHandler: retryHandler)
        }

        let context = KFImage.Context<Image>(source: .network(url))
        context.options.retryStrategy = retry
        let failure = expectation(description: "The retried loading reports the cancellation")
        context.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected a cancellation, got: \(error)")
            failure.fulfill()
        }

        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        let retried = expectation(description: "The retried request is in flight")
        poll(until: { retriedStub.value?.requestCount == 1 }) { retried.fulfill() }
        await fulfillment(of: [retried], timeout: 3)
        binder.cancel()

        await fulfillment(of: [failure], timeout: 3)
        await retriedStub.value?.waitForStoppedRequest()
        XCTAssertEqual(retriedStub.value?.requestCount, 1)
    }

    // An alternative source also starts a new download task, which `cancel()` has to reach.
    @MainActor
    func testCancelStopsAlternativeSourceDownload() async {
        defer { NetworkStubRegistry.reset() }
        let url = URL(string: "https://example.com/binder-original-\(UUID().uuidString).png")!
        stub(url, data: Data())
        let alternativeURL = URL(string: "https://example.com/binder-alternative-\(UUID().uuidString).png")!
        let alternativeStub = heldStub(alternativeURL, data: testImagePNGData)

        let context = KFImage.Context<Image>(source: .network(url))
        context.options.alternativeSources = [.network(alternativeURL)]
        let failure = expectation(description: "The alternative loading reports the cancellation")
        context.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected a cancellation, got: \(error)")
            failure.fulfill()
        }

        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        await alternativeStub.waitForRequest()
        binder.cancel()

        await fulfillment(of: [failure], timeout: 3)
        await alternativeStub.waitForStoppedRequest()
    }

    // A data provider returns no download task. When it fails, the alternative source downloads, and `cancel()` has to
    // reach that download.
    @MainActor
    func testCancelStopsAlternativeSourceAfterProviderFailure() async {
        defer { NetworkStubRegistry.reset() }
        let alternativeURL = URL(string: "https://example.com/binder-sync-alternative-\(UUID().uuidString).png")!
        let alternativeStub = heldStub(alternativeURL, data: testImagePNGData)

        let context = KFImage.Context<Image>(source: .provider(FailingImageDataProvider()))
        context.options.alternativeSources = [.network(alternativeURL)]
        let failure = expectation(description: "The alternative loading reports the cancellation")
        context.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected a cancellation, got: \(error)")
            failure.fulfill()
        }

        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        await alternativeStub.waitForRequest()
        binder.cancel()

        await fulfillment(of: [failure], timeout: 3)
        await alternativeStub.waitForStoppedRequest()
    }

    // Two binders share the retried download. Cancelling one of them must leave the other one loading.
    @MainActor
    func testCancelOneBinderKeepsSharedRetriedDownloadForOther() async {
        defer { NetworkStubRegistry.reset() }
        let url = URL(string: "https://example.com/binder-shared-retry-\(UUID().uuidString).png")!
        stub(url, errorCode: 404)
        let retriedStub = LockIsolated<NetworkStub?>(nil)
        let delayRetry = DelayRetryStrategy(maxRetryCount: 3, retryInterval: .seconds(0))
        let retry = RecordingRetryStrategy { context, retryHandler in
            if retriedStub.value == nil {
                retriedStub.setValue(heldStub(url, data: testImagePNGData))
            }
            delayRetry.retry(context: context, retryHandler: retryHandler)
        }

        let cancelledContext = KFImage.Context<Image>(source: .network(url))
        cancelledContext.options.retryStrategy = retry
        let cancelled = expectation(description: "The cancelled binder reports the cancellation")
        cancelledContext.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected a cancellation, got: \(error)")
            cancelled.fulfill()
        }
        let keptContext = KFImage.Context<Image>(source: .network(url))
        keptContext.options.retryStrategy = retry
        let kept = expectation(description: "The other binder still loads the image")
        keptContext.onSuccessDelegate.delegate(on: self) { _, _ in kept.fulfill() }

        let cancelledBinder = KFImage.ImageBinder()
        let keptBinder = KFImage.ImageBinder()
        cancelledBinder.start(context: cancelledContext)
        keptBinder.start(context: keptContext)
        let retried = expectation(description: "Both binders wait for the retried request")
        poll(until: { retry.errors.count == 2 && retriedStub.value?.requestCount == 1 }) { retried.fulfill() }
        await fulfillment(of: [retried], timeout: 3)

        cancelledBinder.cancel()
        await fulfillment(of: [cancelled], timeout: 3)
        XCTAssertEqual(retriedStub.value?.stoppedRequestCount, 0)

        retriedStub.value?.release()
        await fulfillment(of: [kept], timeout: 3)
        XCTAssertNotNil(keptBinder.loadedImage)
    }

    // The priority changes on appear and disappear have to reach the retried download as well.
    @MainActor
    func testPriorityChangesReachRetriedDownload() async {
        defer { NetworkStubRegistry.reset() }
        let url = URL(string: "https://example.com/binder-retry-priority-\(UUID().uuidString).png")!
        stub(url, errorCode: 404)
        let retriedStub = LockIsolated<NetworkStub?>(nil)
        let delayRetry = DelayRetryStrategy(maxRetryCount: 3, retryInterval: .seconds(0))
        let retry = RecordingRetryStrategy { context, retryHandler in
            if context.retriedCount == 0 {
                retriedStub.setValue(heldStub(url, data: testImagePNGData))
            }
            delayRetry.retry(context: context, retryHandler: retryHandler)
        }

        let context = KFImage.Context<Image>(source: .network(url))
        context.options.retryStrategy = retry
        context.options.downloadPriority = URLSessionTask.highPriority
        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        let retried = expectation(description: "The retried request is in flight")
        poll(until: { retriedStub.value?.requestCount == 1 }) { retried.fulfill() }
        await fulfillment(of: [retried], timeout: 3)

        let sessionTask = binder.downloadTask?.sessionTask?.task
        XCTAssertEqual(sessionTask?.state, .running, "The binder should hold the task of the retried request.")
        binder.reducePriorityOnDisappear()
        XCTAssertEqual(sessionTask?.priority, URLSessionTask.lowPriority)
        binder.restorePriorityOnAppear()
        XCTAssertEqual(sessionTask?.priority, URLSessionTask.highPriority)
        binder.cancel()
    }

    @MainActor
    func testAlternativeInheritsReducedPriorityUntilAppear() async {
        defer { NetworkStubRegistry.reset() }
        let original = URL(string: "https://kingfisher.test/\(UUID())")!
        let alternative = URL(string: "https://kingfisher.test/\(UUID())")!
        let first = heldStub(original, data: Data(), statusCode: 404)
        let second = heldStub(alternative, data: testImagePNGData)
        defer { second.release() }

        let context = KFImage.Context<Image>(source: .network(original))
        context.options.alternativeSources = [.network(alternative)]
        context.options.downloadPriority = URLSessionTask.highPriority
        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        await first.waitForRequest()
        binder.reducePriorityOnDisappear()
        XCTAssertEqual(binder.downloadTask?.sessionTask?.task.priority, URLSessionTask.lowPriority)

        first.release()
        await second.waitForRequest()
        let task = binder.downloadTask?.sessionTask?.task
        XCTAssertEqual(task?.currentRequest?.url, alternative)
        XCTAssertEqual(task?.priority, URLSessionTask.lowPriority)
        binder.restorePriorityOnAppear()
        XCTAssertEqual(task?.priority, URLSessionTask.highPriority)
        binder.cancel()
    }

    // A loading replaced by a restart can still start a retry later. Its task must not replace the task of the current
    // loading, or `cancel()` would stop the wrong download.
    @MainActor
    func testRetryOfReplacedLoadingDoesNotReplaceCurrentTask() async {
        defer { NetworkStubRegistry.reset() }
        let replacedURL = URL(string: "https://example.com/binder-replaced-\(UUID().uuidString).png")!
        stub(replacedURL, errorCode: 404)
        let pendingRetry = LockIsolated<(@Sendable (RetryDecision) -> Void)?>(nil)
        let replacedRetriedStub = LockIsolated<NetworkStub?>(nil)
        let retry = RecordingRetryStrategy { _, retryHandler in
            // Keep the decision until the binder has been restarted.
            replacedRetriedStub.setValue(heldStub(replacedURL, data: testImagePNGData))
            pendingRetry.setValue(retryHandler)
        }
        let replacedContext = KFImage.Context<Image>(source: .network(replacedURL))
        replacedContext.options.retryStrategy = retry

        let currentURL = URL(string: "https://example.com/binder-current-\(UUID().uuidString).png")!
        let currentStub = heldStub(currentURL, data: testImagePNGData)
        let currentContext = KFImage.Context<Image>(source: .network(currentURL))

        let binder = KFImage.ImageBinder()
        binder.start(context: replacedContext)
        let failed = expectation(description: "The replaced loading waits for its retry decision")
        poll(until: { pendingRetry.value != nil }) { failed.fulfill() }
        await fulfillment(of: [failed], timeout: 3)

        binder.start(context: currentContext)
        await currentStub.waitForRequest()
        pendingRetry.value?(.retry(userInfo: nil))
        await replacedRetriedStub.value?.waitForRequest()

        binder.cancel()
        await currentStub.waitForStoppedRequest()
        XCTAssertEqual(replacedRetriedStub.value?.stoppedRequestCount, 0)
        replacedRetriedStub.value?.release()
    }

    // A request modifier that rejects the first URL fails it at once, so the alternative source starts before
    // `retrieveImage` returns. The returned value must not replace the task of the alternative source.
    @MainActor
    func testCancelStopsAlternativeSourceStartedBeforeRetrieveReturns() async {
        defer { NetworkStubRegistry.reset() }
        let originalURL = URL(string: "https://example.com/binder-rejected-\(UUID().uuidString).png")!
        let alternativeURL = URL(string: "https://example.com/binder-alternative-\(UUID().uuidString).png")!
        let alternativeStub = heldStub(alternativeURL, data: testImagePNGData)
        let context = KFImage.Context<Image>(source: .network(originalURL))
        context.options.requestModifier = AnyModifier { $0.url == originalURL ? nil : $0 }
        context.options.alternativeSources = [.network(alternativeURL)]
        let failure = expectation(description: "The alternative loading reports the cancellation")
        context.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected a cancellation, got: \(error)")
            failure.fulfill()
        }

        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        await alternativeStub.waitForRequest()
        binder.cancel()

        await fulfillment(of: [failure], timeout: 3)
        await alternativeStub.waitForStoppedRequest()
    }

    @MainActor
    func testReducingPriorityDoesNotAffectHigherPriorityConsumer() {
        let tasks = makeSharedDownloadTasks(
            priorities: [URLSessionTask.highPriority, URLSessionTask.defaultPriority]
        )
        let visibleTask = tasks[0]
        let disappearingTask = tasks[1]
        let binder = KFImage.ImageBinder()
        binder.downloadTask = disappearingTask
        binder.markLoading()

        binder.reducePriorityOnDisappear()

        XCTAssertTrue(visibleTask.sessionTask === disappearingTask.sessionTask)
        XCTAssertEqual(visibleTask.sessionTask?.task.priority, URLSessionTask.highPriority)
    }

    @MainActor
    func testRestoringPriorityUsesOriginalRequestPriority() {
        let task = makeSharedDownloadTasks(priorities: [URLSessionTask.highPriority])[0]
        let binder = KFImage.ImageBinder()
        binder.downloadTask = task
        binder.markLoading()

        binder.reducePriorityOnDisappear()
        XCTAssertEqual(task.sessionTask?.task.priority, URLSessionTask.lowPriority)

        binder.restorePriorityOnAppear()
        XCTAssertEqual(task.sessionTask?.task.priority, URLSessionTask.highPriority)
    }
  
    // A cancelled request keeps `loadedImage` empty, so the binder can be restarted before that request has delivered
    // its failure. When the failure lands afterwards it installs the fallback image and records it, and the restarted
    // load must still be able to report its own image as retrieved.
    @MainActor
    @available(*, deprecated) // Silences the deprecation warning for `onFailureImage` under test.
    func testRetrievedImageClearsProvenanceLeftByAStaleFailureCallback() async {
        let binder = KFImage.ImageBinder()
        let success = expectation(description: "The restarted loading succeeds")

        // The restarted request. A fresh cache key keeps it out of the cache, so it stays in flight below.
        let provider = RawImageDataProvider(
            data: testImagePNGData,
            cacheKey: "com.onevcat.KingfisherTests.ImageBinder.\(UUID().uuidString)"
        )
        let restartedContext = KFImage.Context<Image>(source: .provider(provider))
        restartedContext.onSuccessDelegate.delegate(on: self) { _, _ in
            success.fulfill()
        }
        binder.start(context: restartedContext)

        // Stands in for the cancelled request delivering its failure while the restarted one is still loading.
        let staleFailureContext = KFImage.Context<Image>(source: nil)
        staleFailureContext.options.onFailureImage = .some(testImage)
        binder.start(context: staleFailureContext)
        XCTAssertTrue(binder.usesFailureImage, "The stale failure callback should install the fallback image.")

        await fulfillment(of: [success], timeout: 1)

        XCTAssertNotNil(binder.loadedImage)
        XCTAssertFalse(
            binder.usesFailureImage,
            "A retrieved image must carry its own provenance instead of inheriting the stale one."
        )
    }

    // With `asyncCacheTypeCheck`, a request cancelled while its async request modifier is pending reports the
    // cancellation only when the modifier finishes. If the binder was restarted and the new loading already succeeded,
    // that late failure must not replace the retrieved image or touch the binder's loading state.
    @MainActor
    @available(*, deprecated) // Silences the deprecation warning for `onFailureImage` under test.
    func testCancelledLoadingDoesNotOverrideRestartedLoadingThatSucceeded() async {
        defer { NetworkStubRegistry.reset() }
        let url = URL(string: "https://example.com/binder-stale-cancellation-\(UUID().uuidString).png")!
        stub(url, data: testImagePNGData)
        let cache = ImageCache(name: "com.onevcat.KingfisherTests.ImageBinder.\(UUID().uuidString)")
        defer { clearCaches([cache]) }

        let firstRequestHeld = expectation(description: "The first request waits in the request modifier")
        let modifier = GatedRequestModifier(onFirstRequestHeld: { firstRequestHeld.fulfill() })
        let context = KFImage.Context<Image>(source: .network(url))
        context.options.requestModifier = modifier
        context.options.asyncCacheTypeCheck = true
        context.options.targetCache = cache
        context.options.onFailureImage = .some(testImage)

        let success = expectation(description: "The restarted loading succeeds")
        let failure = expectation(description: "The cancelled loading reports its failure")
        context.onSuccessDelegate.delegate(on: self) { _, _ in success.fulfill() }
        context.onFailureDelegate.delegate(on: self) { _, error in
            XCTAssertTrue(error.isTaskCancelled, "Expected the cancellation of the first loading, got: \(error)")
            failure.fulfill()
        }

        let binder = KFImage.ImageBinder()
        binder.start(context: context)
        await fulfillment(of: [firstRequestHeld], timeout: 3)
        binder.cancel()

        binder.start(context: context)
        await fulfillment(of: [success], timeout: 3)
        XCTAssertNotNil(binder.loadedImage)
        XCTAssertFalse(binder.usesFailureImage)

        modifier.release()
        await fulfillment(of: [failure], timeout: 3)

        XCTAssertNotNil(binder.loadedImage)
        XCTAssertFalse(binder.usesFailureImage, "The late cancellation must not install the fallback image.")
        XCTAssertTrue(binder.loadingOrSucceeded)
    }
}

#endif
