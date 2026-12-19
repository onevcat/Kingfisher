//
//  UIButtonExtensionTests.swift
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

#if canImport(UIKit)
import UIKit
import XCTest
@testable import Kingfisher

class UIButtonExtensionTests: XCTestCase, @unchecked Sendable {

    var button: UIButton!
    
    override func setUp() {
        super.setUp()
        button = UIButton()
        KingfisherManager.shared.downloader = ImageDownloader.stubbed(name: "testDownloader")
        KingfisherManager.shared.defaultOptions = [.waitForCache]
        
        cleanDefaultCache()
    }
    
    override func tearDown() {
        clearStubs(afterCancelling: KingfisherManager.shared.downloader)
        button = nil
        cleanDefaultCache()
        KingfisherManager.shared.defaultOptions = .empty
        super.tearDown()
    }

    @MainActor func testDownloadAndSetImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData, length: 123)

        var progressBlockIsCalled = false

        KF.url(url)
            .onProgress { _, _ in
                progressBlockIsCalled = true
            }
            .onSuccess { result in
                XCTAssertTrue(progressBlockIsCalled)

                XCTAssertTrue(result.image.renderEqual(to: testImage))
                XCTAssertTrue(self.button.image(for: .normal)!.renderEqual(to: testImage))

                XCTAssertEqual(result.cacheType, .none)

                exp.fulfill()
            }
            .set(to: button, for: .normal)

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testDownloadAndSetBackgroundImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData, length: 123)
        
        var progressBlockIsCalled = false
        KF.url(url)
            .onProgress { _, _ in
                progressBlockIsCalled = true
            }
            .onSuccess { result in
                XCTAssertTrue(progressBlockIsCalled)

                XCTAssertTrue(result.image.renderEqual(to: testImage))
                XCTAssertTrue(self.button.backgroundImage(for: .normal)!.renderEqual(to: testImage))

                XCTAssertEqual(result.cacheType, .none)

                exp.fulfill()
            }
            .setBackground(to: button, for: .normal)
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testButtonNotRetainedByInFlightImageDownload() {
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakButton: UIButton?
        autoreleasepool {
            let button = UIButton()
            weakButton = button
            button.kf.setImage(with: url, for: .normal, completionHandler: { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            })
        }

        XCTAssertNil(weakButton, "A button should be released while its image download is still in flight.")

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)
    }

    @MainActor func testButtonNotRetainedByInFlightBackgroundImageDownload() {
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakButton: UIButton?
        autoreleasepool {
            let button = UIButton()
            weakButton = button
            button.kf.setBackgroundImage(with: url, for: .normal, completionHandler: { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            })
        }

        XCTAssertNil(weakButton, "A button should be released while its background image download is still in flight.")

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)
    }

    @MainActor func testCancelImageTask() {
        let exp = expectation(description: #function)
        let url = URL(string: "https://example.com/cancel-\(UUID()).png")!
        let stub = heldStub(url, data: testImageData)

        KF.url(url)
            .onFailure { error in
                XCTAssertTrue(error.isTaskCancelled)
                exp.fulfill()
            }
            .set(to: button, for: .highlighted)
        
        self.button.kf.cancelImageDownloadTask()
        stub.release()

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testRetryForAnotherStateDoesNotReplaceCurrentImageTask() {
        // A cancelled request from an earlier test can still reach URLProtocol.
        let normal = URL(string: "https://example.com/normal-\(UUID()).png")!
        let selected = URL(string: "https://example.com/selected-\(UUID()).png")!
        stub(normal, errorCode: 404)
        let pending = LockIsolated<(@Sendable (RetryDecision) -> Void)?>(nil)
        let ready = expectation(description: "Retry decision pending")
        let retry = RecordingRetryStrategy { _, callback in
            pending.setValue(callback)
            ready.fulfill()
        }
        let finished = expectation(description: "Normal image loaded after retry")
        button.kf.setImage(with: normal, for: .normal, options: [.retryStrategy(retry)], completionHandler: { result in
            XCTAssertNotNil(result.value)
            finished.fulfill()
        })
        wait(for: [ready], timeout: 3)
        guard let retryRequest = pending.value else { return }

        let retried = heldStub(normal, data: testImageData)
        let current = heldStub(selected, data: testImageData)
        defer { current.release() }
        let cancelled = expectation(description: "Selected image cancelled")
        button.kf.setImage(with: selected, for: .selected, completionHandler: { result in
            XCTAssertTrue(result.error?.isTaskCancelled == true, "Expected cancellation, got \(result)")
            cancelled.fulfill()
        })
        wait(for: [current.requestExpectation()], timeout: 3)
        retryRequest(.retry(userInfo: nil))
        wait(for: [retried.requestExpectation()], timeout: 3)
        // A task update queued on the main actor can arrive after the request starts.
        let settled = expectation(description: "Retry update delivered")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 3)

        button.kf.cancelImageDownloadTask()
        wait(for: [cancelled, current.stoppedRequestExpectation()], timeout: 3)
        XCTAssertEqual(retried.stoppedRequestCount, 0)
        retried.release()
        wait(for: [finished], timeout: 3)
    }

    @MainActor func testCompletionForAnotherStateDoesNotClearCurrentBackgroundTask() {
        let normal = heldStub(testURLs[0], data: testImageData)
        let selected = heldStub(testURLs[1], data: testImageData)
        defer { selected.release() }
        let finished = expectation(description: "Normal background finished")
        button.kf.setBackgroundImage(with: testURLs[0], for: .normal, completionHandler: { _ in
            finished.fulfill()
        })
        wait(for: [normal.requestExpectation()], timeout: 3)

        let cancelled = expectation(description: "Selected background cancelled")
        button.kf.setBackgroundImage(with: testURLs[1], for: .selected, completionHandler: { result in
            XCTAssertTrue(result.error?.isTaskCancelled == true, "Expected cancellation, got \(result)")
            cancelled.fulfill()
        })
        wait(for: [selected.requestExpectation()], timeout: 3)
        normal.release()
        wait(for: [finished], timeout: 3)

        button.kf.cancelBackgroundImageDownloadTask()
        wait(for: [cancelled, selected.stoppedRequestExpectation()], timeout: 3)
    }

    @MainActor func testCancelBackgroundImageTask() {
        let exp = expectation(description: #function)
        let url = URL(string: "https://example.com/cancel-\(UUID()).png")!
        let stub = heldStub(url, data: testImageData)

        KF.url(url)
            .onFailure { error in
                XCTAssertTrue(error.isTaskCancelled)
                exp.fulfill()
            }
            .setBackground(to: button, for: .highlighted)
        
        self.button.kf.cancelBackgroundImageDownloadTask()
        stub.release()
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingNilURL() {
        let exp = expectation(description: #function)
        
        let url: URL? = nil
        button.kf.setBackgroundImage(with: url, for: .normal, completionHandler:  { result in
            XCTAssertNil(result.value)
            XCTAssertNotNil(result.error)
            guard case .imageSettingError(reason: .emptySource) = result.error! else {
                XCTFail()
                return
            }
            exp.fulfill()
        })
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    @MainActor func testSettingNonWorkingImageWithFailureImage() {
        let expectation = self.expectation(description: "wait for downloading image")
        let url = testURLs[0]
        stub(url, errorCode: 404)
        let state = UIControl.State()

        KF.url(url)
            .onFailureImage(testImage)
            .onFailure { error in
                XCTAssertEqual(testImage, self.button.image(for: state))
                expectation.fulfill()
            }
            .set(to: button, for: state)
        XCTAssertNil(button.image(for: state))
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    @MainActor func testSettingNonWorkingBackgroundImageWithFailureImage() {
        let expectation = self.expectation(description: "wait for downloading image")
        let url = testURLs[0]
        stub(url, errorCode: 404)
        let state = UIControl.State()

        KF.url(url)
            .onFailureImage(testImage)
            .onFailure { error in
                XCTAssertEqual(testImage, self.button.backgroundImage(for: state))
                expectation.fulfill()
            }
            .setBackground(to: button, for: state)

        XCTAssertNil(button.backgroundImage(for: state))
        waitForExpectations(timeout: 5, handler: nil)

    }

    @MainActor func testSettingNilSourceClearsConfigurationImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        button = UIButton(configuration: .plain())

        button.kf.setImage(with: url, for: .normal, completionHandler: { _ in
            self.button.layoutIfNeeded()
            XCTAssertNotNil(self.button.configuration?.image)

            let nilURL: URL? = nil
            self.button.kf.setImage(with: nilURL, for: .normal)
            self.button.layoutIfNeeded()
            XCTAssertNil(self.button.configuration?.image)
            exp.fulfill()
        })

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testLoadingWithoutPlaceholderClearsPreviousConfigurationImage() {
        let exp = expectation(description: #function)
        stub(testURLs[0], data: testImageData)
        let held = heldStub(testURLs[1], data: testImageData)
        button = UIButton(configuration: .plain())

        button.kf.setImage(with: testURLs[0], for: .normal, completionHandler: { _ in
            self.button.layoutIfNeeded()
            XCTAssertNotNil(self.button.configuration?.image)

            self.button.kf.setImage(with: testURLs[1], for: .normal, completionHandler: { result in
                XCTAssertNotNil(result.value)
                self.button.layoutIfNeeded()
                XCTAssertTrue(self.button.configuration?.image?.renderEqual(to: testImage) ?? false)
                exp.fulfill()
            })
            self.button.layoutIfNeeded()
            XCTAssertNil(self.button.configuration?.image)

            held.release()
        })

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testKeepCurrentImageWhileLoadingKeepsConfigurationImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let held = heldStub(url, data: testImageData)
        let icon = UIImage(systemName: "star")!
        var configuration = UIButton.Configuration.plain()
        configuration.image = icon
        button = UIButton(configuration: configuration)

        button.kf.setImage(
            with: url,
            for: .normal,
            options: [.keepCurrentImageWhileLoading],
            completionHandler: { result in
                XCTAssertNotNil(result.value)
                exp.fulfill()
            }
        )
        button.layoutIfNeeded()
        XCTAssertIdentical(button.configuration?.image, icon)

        held.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testLoadingNonNormalStateKeepsConfigurationImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let held = heldStub(url, data: testImageData)
        let icon = UIImage(systemName: "star")!
        var configuration = UIButton.Configuration.plain()
        configuration.image = icon
        button = UIButton(configuration: configuration)

        button.kf.setImage(with: url, for: .selected, completionHandler: { result in
            XCTAssertNotNil(result.value)
            exp.fulfill()
        })
        button.layoutIfNeeded()
        XCTAssertIdentical(button.configuration?.image, icon)

        held.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testSupersededDiskCachedImageDoesNotPromoteToMemory() {
        let exp = expectation(description: #function)
        let url1 = testURLs[0]
        let url2 = testURLs[1]
        let coordinator = CoordinatingCacheSerializer()
        let cache = KingfisherManager.shared.cache
        let group = DispatchGroup()

        group.enter()
        cache.store(testImage, original: testImageData, forKey: url1.cacheKey, toDisk: true) { _ in
            group.leave()
        }
        group.enter()
        cache.store(testImage, original: testImageData, forKey: url2.cacheKey, toDisk: true) { _ in
            group.leave()
        }

        group.notify(queue: .main) {
            cache.clearMemoryCache()

            let completionGroup = DispatchGroup()

            completionGroup.enter()
            self.button.kf.setImage(
                with: url1,
                for: .normal,
                options: [.cacheSerializer(coordinator)],
                completionHandler: { result in
                XCTAssertNotNil(result.error)
                if case .imageSettingError(reason: .notCurrentSourceTask) = result.error! {
                } else {
                    XCTFail("First setImage should receive .notCurrentSourceTask, got: \(result.error!)")
                }
                completionGroup.leave()
            })

            DispatchQueue.global().async {
                coordinator.waitUntilFirstCallEntered()

                DispatchQueue.main.async {
                    completionGroup.enter()
                    self.button.kf.setImage(
                        with: url2,
                        for: .normal,
                        options: [.cacheSerializer(coordinator)],
                        completionHandler: { result in
                        XCTAssertNotNil(result.value?.image)
                        completionGroup.leave()
                    })

                    coordinator.allowFirstCallToProceed()
                }
            }

            completionGroup.notify(queue: .main) {
                XCTAssertNil(
                    cache.retrieveImageInMemoryCache(forKey: url1.cacheKey),
                    "Superseded button image task must not promote to memory cache"
                )
                XCTAssertNotNil(
                    cache.retrieveImageInMemoryCache(forKey: url2.cacheKey),
                    "Current button image task should promote to memory cache"
                )
                exp.fulfill()
            }
        }

        waitForExpectations(timeout: 5, handler: nil)
    }

    @MainActor func testCancelBackgroundImageTaskCancelsDiskCacheRetrieval() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let coordinator = CoordinatingCacheSerializer()
        let cache = KingfisherManager.shared.cache

        let storeExp = expectation(description: "store")
        cache.store(testImage, original: testImageData, forKey: url.cacheKey, toDisk: true) { _ in
            storeExp.fulfill()
        }
        wait(for: [storeExp], timeout: 3)
        cache.clearMemoryCache()

        button.kf.setBackgroundImage(
            with: url,
            for: .normal,
            options: [.cacheSerializer(coordinator)],
            completionHandler: { _ in
            exp.fulfill()
        })

        DispatchQueue.global().async {
            coordinator.waitUntilFirstCallEntered()

            DispatchQueue.main.async {
                self.button.kf.cancelBackgroundImageDownloadTask()
                coordinator.allowFirstCallToProceed()
            }
        }

        waitForExpectations(timeout: 5, handler: nil)
        XCTAssertNil(
            cache.retrieveImageInMemoryCache(forKey: url.cacheKey),
            "cancelBackgroundImageDownloadTask() must prevent disk cache result from being promoted to memory"
        )
    }

    // MARK: - Configuration-based button

    @MainActor func testSetImageToConfigurationButtonUpdatesConfigurationImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        button = UIButton(configuration: .plain())

        button.kf.setImage(with: url, for: .normal, completionHandler: { result in
            XCTAssertNotNil(result.value)
            // UIKit merges the state-based image into `configuration.image` in the next update pass.
            self.button.layoutIfNeeded()
            XCTAssertTrue(self.button.configuration?.image?.renderEqual(to: testImage) ?? false)
            exp.fulfill()
        })

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testDownloadAndSetConfigurationBackgroundImage() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData, length: 123)
        button = UIButton(configuration: .filled())

        var progressBlockIsCalled = false
        KF.url(url)
            .onProgress { _, _ in
                progressBlockIsCalled = true
            }
            .onSuccess { result in
                XCTAssertTrue(progressBlockIsCalled)

                XCTAssertTrue(result.image.renderEqual(to: testImage))
                XCTAssertTrue(self.button.configuration?.background.image?.renderEqual(to: testImage) ?? false)
                XCTAssertNil(self.button.backgroundImage(for: .normal))

                XCTAssertEqual(result.cacheType, .none)

                exp.fulfill()
            }
            .setConfigurationBackground(to: button)

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testConfigurationBackgroundImageShowsPlaceholderWhileLoading() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)
        button = UIButton(configuration: .filled())
        let placeholder = UIImage()

        button.kf.setConfigurationBackgroundImage(with: url, placeholder: placeholder, completionHandler: { result in
            XCTAssertNotNil(result.value)
            XCTAssertTrue(self.button.configuration?.background.image?.renderEqual(to: testImage) ?? false)
            exp.fulfill()
        })
        XCTAssertIdentical(button.configuration?.background.image, placeholder)

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testConfigurationBackgroundImageSurvivesConfigurationUpdates() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        stub(url, data: testImageData)
        button = UIButton(configuration: .filled())

        button.kf.setConfigurationBackgroundImage(with: url, completionHandler: { result in
            XCTAssertNotNil(result.value)

            self.button.isHighlighted = true
            self.button.layoutIfNeeded()
            XCTAssertTrue(self.button.configuration?.background.image?.renderEqual(to: testImage) ?? false)

            self.button.configurationUpdateHandler = { button in
                var configuration = button.configuration
                configuration?.baseBackgroundColor = button.isHighlighted ? .gray : .blue
                button.configuration = configuration
            }
            self.button.isHighlighted = false
            self.button.layoutIfNeeded()
            XCTAssertTrue(self.button.configuration?.background.image?.renderEqual(to: testImage) ?? false)

            exp.fulfill()
        })

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testConfigurationBackgroundImageTaskIsIndependentOfImageTasks() {
        let exp = expectation(description: #function)
        let group = DispatchGroup()
        stub(testURLs[0], data: testImageData)
        stub(testURLs[1], data: testImageData)
        button = UIButton(configuration: .filled())

        group.enter()
        button.kf.setImage(with: testURLs[0], for: .normal, completionHandler: { result in
            XCTAssertNotNil(result.value)
            group.leave()
        })
        group.enter()
        button.kf.setConfigurationBackgroundImage(with: testURLs[1], completionHandler: { result in
            XCTAssertNotNil(result.value)
            group.leave()
        })
        button.kf.cancelBackgroundImageDownloadTask()

        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testButtonNotRetainedByInFlightConfigurationBackgroundImageDownload() {
        let completion = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        weak var weakButton: UIButton?
        autoreleasepool {
            let button = UIButton(configuration: .filled())
            weakButton = button
            button.kf.setConfigurationBackgroundImage(with: url, completionHandler: { result in
                XCTAssertNotNil(result.value)
                XCTAssertTrue(Thread.isMainThread)
                completion.fulfill()
            })
        }

        XCTAssertNil(
            weakButton,
            "A button should be released while its configuration background image download is still in flight."
        )

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertTrue(KingfisherManager.shared.cache.imageCachedType(forKey: url.cacheKey).cached)
    }

    @MainActor func testCancelConfigurationBackgroundImageTask() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)
        button = UIButton(configuration: .filled())

        KF.url(url)
            .onFailure { error in
                XCTAssertTrue(error.isTaskCancelled)
                exp.fulfill()
            }
            .setConfigurationBackground(to: button)

        button.kf.cancelConfigurationBackgroundImageDownloadTask()
        stub.release()

        waitForExpectations(timeout: 3, handler: nil)
    }

    @MainActor func testSettingNilSourceClearsConfigurationBackgroundImage() {
        let exp = expectation(description: #function)
        button = UIButton(configuration: .filled())
        button.configuration?.background.image = testImage

        let url: URL? = nil
        button.kf.setConfigurationBackgroundImage(with: url, completionHandler: { result in
            guard case .imageSettingError(reason: .emptySource) = result.error else {
                XCTFail("Expected an empty source error, got: \(result)")
                return
            }
            XCTAssertNil(self.button.configuration?.background.image)
            exp.fulfill()
        })

        waitForExpectations(timeout: 3, handler: nil)
    }
}
#endif
