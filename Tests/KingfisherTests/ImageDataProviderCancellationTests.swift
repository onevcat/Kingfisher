//
//  ImageDataProviderCancellationTests.swift
//  Kingfisher
//
//  Created by onevcat on 2026/04/18.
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

import XCTest
@testable import Kingfisher

/// A callback provider that completes only when the test supplies a result, even after cancellation.
final class HeldImageDataProvider: ImageDataProvider {
    private typealias Handler = @Sendable (Result<Data, any Error>) -> Void

    let cacheKey = UUID().uuidString
    let started = XCTestExpectation(description: "Provider received the request")
    private let handler = LockIsolated<Handler?>(nil)

    func data(handler: @escaping @Sendable (Result<Data, any Error>) -> Void) {
        self.handler.setValue(handler)
        started.fulfill()
    }

    func finish(_ result: Result<Data, any Error>) {
        let callback = handler.withValue { value in
            defer { value = nil }
            return value
        }
        guard let callback else { return XCTFail("No pending request") }
        callback(result)
    }
}

/// The sleep is a cancellation point. The test cancels it as soon as the provider starts.
struct CancellableImageDataProvider: ImageDataProvider {
    let cacheKey = UUID().uuidString
    let started = XCTestExpectation(description: "Provider started")
    let cancelled = XCTestExpectation(description: "Provider observed cancellation")

    func data() async throws -> Data {
        started.fulfill()
        do {
            try await Task.sleep(nanoseconds: 10 * NSEC_PER_SEC)
            return testImageData
        } catch is CancellationError {
            cancelled.fulfill()
            throw CancellationError()
        }
    }
}

final class ImageDataProviderCancellationTests: XCTestCase {

    private func makeManager() -> KingfisherManager {
        KingfisherManager(
            downloader: .default,
            cache: ImageCache(name: "provider-cancel-\(UUID().uuidString.prefix(8))")
        )
    }

    // Baseline: without cancellation the completion fires with `.success` and the
    // underlying provider handler runs to completion.
    func testProviderDeliversWhenNotCancelled() {
        let manager = makeManager()
        let provider = HeldImageDataProvider()
        let done = expectation(description: "manager completion")

        _ = manager.retrieveImage(with: .provider(provider), options: nil) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            done.fulfill()
        }
        wait(for: [provider.started], timeout: 2)
        provider.finish(.success(testImageData))
        wait(for: [done], timeout: 2)
    }

    // The `DownloadTask` returned for a provider source must now be non-nil and its
    // `cancel()` must deliver `.dataProviderCancelled` instead of letting the delayed
    // `.success` leak through to the caller.
    func testCancellingProviderTaskDeliversCancelledError() {
        let manager = makeManager()
        let provider = HeldImageDataProvider()
        let done = expectation(description: "manager completion")

        let task = manager.retrieveImage(with: .provider(provider), options: nil) { result in
            switch result {
            case .success:
                XCTFail("provider load should have been cancelled, but got .success")
            case .failure(let error):
                guard case .requestError(reason: .dataProviderCancelled) = error else {
                    XCTFail("expected .dataProviderCancelled, got: \(error)")
                    done.fulfill()
                    return
                }
            }
            done.fulfill()
        }

        XCTAssertNotNil(task, "retrieveImage should return a cancellable task for provider sources (#2511)")
        task?.cancel()
        wait(for: [provider.started], timeout: 2)
        provider.finish(.success(testImageData))
        wait(for: [done], timeout: 2)
    }

    // End-to-end through the UIImageView/NSImageView extension path.
    @MainActor
    func testImageViewCancelDownloadTaskCancelsProvider() {
        let imageView = KFCrossPlatformImageView()
        let provider = HeldImageDataProvider()
        let done = expectation(description: "setImage completion")

        imageView.kf.setImage(with: .provider(provider)) { result in
            switch result {
            case .success:
                XCTFail("setImage should have been cancelled, but got .success")
            case .failure(let error):
                guard case .requestError(reason: .dataProviderCancelled) = error else {
                    XCTFail("expected .dataProviderCancelled, got: \(error)")
                    done.fulfill()
                    return
                }
            }
            done.fulfill()
        }

        wait(for: [provider.started], timeout: 2)
        imageView.kf.cancelDownloadTask()
        provider.finish(.success(testImageData))
        wait(for: [done], timeout: 2)
    }

    func testCancelPropagatesIntoCooperativeAsyncProvider() {
        let manager = makeManager()
        let provider = CancellableImageDataProvider()
        let done = expectation(description: "manager completion")

        let task = manager.retrieveImage(with: .provider(provider), options: nil) { result in
            switch result {
            case .success:
                XCTFail("cooperative provider should have been cancelled")
            case .failure(let error):
                guard case .requestError(reason: .dataProviderCancelled) = error else {
                    XCTFail("expected .dataProviderCancelled, got: \(error)")
                    done.fulfill()
                    return
                }
            }
            done.fulfill()
        }

        XCTAssertNotNil(task, "provider source must vend a cancellable DownloadTask")

        wait(for: [provider.started], timeout: 2)
        task?.cancel()
        wait(for: [provider.cancelled, done], timeout: 2)
    }

    // Non-cooperative callback providers: the background work still runs, but the
    // caller sees `.dataProviderCancelled` — matches the suppression semantics we
    // document, so callers don't get a late `.success` after `cancel()`.
    func testCancelSuppressesLateSuccessFromNonCooperativeProvider() {
        let manager = makeManager()
        let provider = HeldImageDataProvider()
        let done = expectation(description: "manager completion")

        let task = manager.retrieveImage(with: .provider(provider), options: nil) { result in
            switch result {
            case .success:
                XCTFail("non-cooperative provider cancel should deliver .dataProviderCancelled")
            case .failure(let error):
                guard case .requestError(reason: .dataProviderCancelled) = error else {
                    XCTFail("expected .dataProviderCancelled, got: \(error)")
                    done.fulfill()
                    return
                }
            }
            done.fulfill()
        }
        wait(for: [provider.started], timeout: 2)
        task?.cancel()
        provider.finish(.success(testImageData))
        wait(for: [done], timeout: 2)
    }
}
