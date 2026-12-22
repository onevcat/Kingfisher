//
//  ImageDownloaderTests.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/4/10.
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

class ImageDownloaderTests: XCTestCase {

    var downloader: ImageDownloader!

    override func setUp() {
        super.setUp()
        downloader = ImageDownloader.stubbed(name: "test")
    }
    
    override func tearDown() {
        clearStubs(afterCancelling: downloader)
        downloader = nil
        super.tearDown()
    }
    
    func testDownloadAnImage() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData)

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadAnImageAsync() async throws {
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let result = try await downloader.downloadImage(with: url, options: .empty)
        XCTAssertEqual(result.originalData, testImageData)
    }
    
    func testDownloadMultipleImages() {
        let exp = expectation(description: #function)
        let group = DispatchGroup()
        
        for url in testURLs {
            group.enter()
            stub(url, data: testImageData)
            downloader.downloadImage(with: url) { result in
                XCTAssertNotNil(result.value)
                group.leave()
            }
        }
        
        group.notify(queue: .main, execute: exp.fulfill)
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadMultipleImagesAsync() async throws {
        try await withThrowingTaskGroup(of: ImageLoadingResult.self) { group in
            for url in testURLs {
                stub(url, data: testImageData)
                group.addTask {
                    try await self.downloader.downloadImage(with: url)
                }
            }
            
            for try await result in group {
                XCTAssertEqual(result.originalData, testImageData)
            }
        }
    }
    
    func testDownloadAnImageWithMultipleCallback() {
        let exp = expectation(description: #function)
        
        let group = DispatchGroup()
        let url = testURLs[0]
        stub(url, data: testImageData)

        for _ in 0...5 {
            group.enter()
            downloader.downloadImage(with: url) { result in
                XCTAssertNotNil(result.value)
                group.leave()
            }
        }

        group.notify(queue: .main, execute: exp.fulfill)
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    // `imageDownloader(_:didFinishDownloadingImageForURL:with:error:)` must be called exactly once
    // per download. Historically two paths invoked it for the same completion (`onDownloadingFinished`
    // in `setupSessionHandler()` and `reportDidDownloadImageData` in `startDownloadTask`'s `onTaskDone`
    // handler), so success and network-error downloads notified the delegate twice, while a
    // data-modifying failure first reported a success (nil error) and then a failure.
    func testDidFinishDownloadingDelegateCalledOncePerSuccessfulDownload() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData)

        let delegate = DownloadFinishCountingDelegate()
        downloader.delegate = delegate

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value)
            XCTAssertEqual(delegate.finishedEvents.count, 1)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
        _ = delegate // keep the weak delegate alive for the duration of the test
    }

    func testDidFinishDownloadingDelegateCalledOncePerFailedDownload() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData, statusCode: 404)

        let delegate = DownloadFinishCountingDelegate()
        downloader.delegate = delegate

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            XCTAssertEqual(delegate.finishedEvents.count, 1)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
        _ = delegate
    }

    func testDidFinishDownloadingDelegateCalledOncePerErroredDownload() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, errorCode: NSURLErrorNotConnectedToInternet)

        let delegate = DownloadFinishCountingDelegate()
        downloader.delegate = delegate

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            XCTAssertEqual(delegate.finishedEvents.count, 1)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
        _ = delegate
    }

    func testDidFinishDownloadingDelegateConsistentWhenDataModifyingFails() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData)

        let delegate = NilModifierCountingDelegate()
        downloader.delegate = delegate

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            XCTAssertEqual(delegate.finishedEvents.count, 1)
            // The single event should report the failure, not a success.
            XCTAssertNotNil(delegate.finishedEvents.first?.error)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
        _ = delegate
    }

    func testDownloadWithModifyingRequest() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let modifier = URLModifier(url: url)
        
        let someURL = URL(string: "some_strange_url")!
        let task = downloader.downloadImage(with: someURL, options: [.requestModifier(modifier)]) { result in
            XCTAssertNotNil(result.value)
            XCTAssertEqual(result.value?.url, url)
            exp.fulfill()
        }
        XCTAssertTrue(task.isInitialized)
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloadWithAsyncModifyingRequest() {
        let exp = expectation(description: #function)
        let downloadTaskStarted = LockIsolated(false)

        let url = testURLs[0]
        stub(url, data: testImageData)

        let held = expectation(description: "Waiting for the request modifier")
        let gate = GatedRequestModifier(onFirstRequestHeld: { held.fulfill() })
        let asyncModifier = AsyncAnyModifier(onDownloadTaskStarted: { task in
            XCTAssertNotNil(task)
            downloadTaskStarted.setValue(true)
        }, modify: { request in
            _ = await gate.modified(for: request)
            return URLRequest(url: url)
        })

        let someURL = URL(string: "some_strange_url")!
        let task = downloader.downloadImage(with: someURL, options: [.requestModifier(asyncModifier)]) { result in
            XCTAssertNotNil(result.value)
            XCTAssertEqual(result.value?.url, url)
            XCTAssertTrue(downloadTaskStarted.value)
            exp.fulfill()
        }
        wait(for: [held], timeout: 3)
        XCTAssertFalse(task.isInitialized)
        gate.release()
        wait(for: [exp], timeout: 3)
    }

    func testDownloadWithAsyncModifyingRequestCancelsImmediately() {
        let exp = expectation(description: #function)
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).png")!
        stub(url, data: testImageData)

        let requestHeld = expectation(description: "The request waits in the request modifier")
        let modifier = GatedRequestModifier(onFirstRequestHeld: { requestHeld.fulfill() })
        let task = downloader.downloadImage(with: url, options: [.requestModifier(modifier)]) { result in
            guard let error = result.error else {
                XCTFail("cancelling the task immediately should cancel the download, but got success")
                exp.fulfill()
                return
            }
            XCTAssertTrue(error.isTaskCancelled)
            exp.fulfill()
        }
        wait(for: [requestHeld], timeout: 3)
        XCTAssertFalse(task.isInitialized)
        XCTAssertFalse(task.isCancelled)
        task.cancel()
        XCTAssertTrue(task.isCancelled)
        modifier.release()

        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloadTaskShellReplaysCancellationWhenLinked() {
        let shell = DownloadTask()
        XCTAssertFalse(shell.isCancelled)
        XCTAssertFalse(shell.isInitialized)

        shell.cancel()
        XCTAssertTrue(shell.isCancelled)

        let exp = expectation(description: "work cancelled")
        let work = Task<Void, Never> {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            exp.fulfill()
        }

        let innerTask = DownloadTask(cancelling: work)
        XCTAssertFalse(innerTask.isCancelled)

        shell.linkToTask(innerTask)
        XCTAssertTrue(innerTask.isCancelled)

        wait(for: [exp], timeout: 2)
    }

    func testDownloadTaskShellReplaysPriorityWhenLinked() {
        let requestHeld = expectation(description: "\(#function) request held")
        let downloadStarted = expectation(description: "\(#function) download started")
        let completed = expectation(description: "\(#function) completed")
        let url = testURLs[0]
        let heldResponse = heldStub(url, data: testImageData)

        let modifier = GatedRequestModifier(
            onFirstRequestHeld: { requestHeld.fulfill() },
            onDownloadTaskStarted: { _ in downloadStarted.fulfill() }
        )
        let task = downloader.downloadImage(with: url, options: [.requestModifier(modifier)]) { _ in
            completed.fulfill()
        }
        wait(for: [requestHeld], timeout: 3)
        XCTAssertFalse(task.isInitialized)
        task.setPriority(URLSessionTask.lowPriority)
        modifier.release()

        wait(for: [downloadStarted], timeout: 3)
        XCTAssertEqual(task.sessionTask?.task.priority, URLSessionTask.lowPriority)

        task.resetPriority()
        XCTAssertEqual(task.sessionTask?.task.priority, URLSessionTask.defaultPriority)

        heldResponse.release()
        wait(for: [completed], timeout: 3)
    }

    func testDownloadTaskShellCancelsLinkedTask() {
        let shell = DownloadTask()
        let exp = expectation(description: "work cancelled")
        let work = Task<Void, Never> {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            exp.fulfill()
        }

        let innerTask = DownloadTask(cancelling: work)
        shell.linkToTask(innerTask)
        XCTAssertFalse(shell.isCancelled)
        XCTAssertFalse(innerTask.isCancelled)

        shell.cancel()
        XCTAssertTrue(shell.isCancelled)
        XCTAssertTrue(innerTask.isCancelled)

        wait(for: [exp], timeout: 2)
    }

    func testDownloadWithModifyingRequestToNil() {
        let nilModifier = AnyModifier { _ in
            return nil
        }

        let exp = expectation(description: #function)
        let someURL = URL(string: "some_strange_url")!
        downloader.downloadImage(with: someURL, options: [.requestModifier(nilModifier)]) { result in
            XCTAssertNotNil(result.error)
            guard case .requestError(reason: .emptyRequest) = result.error! else {
                XCTFail()
                fatalError()
            }
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloadWithAsyncAnyModifier() async throws {
        let modifier = AsyncAnyModifier { request in
            var r = request
            r.addValue("Bearer test-token", forHTTPHeaderField: "Authorization")
            return r
        }

        let url = testURLs[0]
        stub(url, data: testImageData, requiredHeaders: ["Authorization": "Bearer test-token"])

        let result = try await downloader.downloadImage(with: url, options: [.requestModifier(modifier)])
        XCTAssertNotNil(result.image)
    }

    func testDownloadWithAsyncAnyModifierReturningNilInterruptsDownload() async {
        let nilModifier = AsyncAnyModifier { _ in nil }
        let someURL = URL(string: "https://example.com/async_nil_url")!
        do {
            _ = try await downloader.downloadImage(with: someURL, options: [.requestModifier(nilModifier)])
            XCTFail("Should fail with emptyRequest error")
        } catch let error as KingfisherError {
            guard case .requestError(reason: .emptyRequest) = error else {
                XCTFail("Unexpected error reason: \(error)")
                return
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testServerInvalidStatusCode() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData, statusCode: 404)
        
        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isInvalidResponseStatusCode(404))
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadResultErrorAndRetry() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]

        stub(url, errorCode: -1)
        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            
            NetworkStubRegistry.reset()

            stub(url, data: testImageData)
            // Retry the download
            self.downloader.downloadImage(with: url) { result in
                XCTAssertNil(result.error)
                exp.fulfill()
            }
        }
        
        waitForExpectations(timeout: 10, handler: nil)
    }
    
    func testDownloadEmptyURL() {
        let exp = expectation(description: #function)
        
        let modifier = URLModifier(url: nil)
        
        let url = URL(string: "http://onevcat.com")!
        downloader.downloadImage(
            with: url,
            options: [.requestModifier(modifier)],
            progressBlock: { received, totalSize in XCTFail("The progress block should not be called.") })
        {
            result in
            XCTAssertNotNil(result.error)
            if case .requestError(reason: .invalidURL(let request)) = result.error! {
                XCTAssertNil(request.url)
            } else {
                XCTFail()
            }
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadTaskProperty() {
        let task = downloader.downloadImage(with: URL(string: "1234")!)
        XCTAssertNotNil(task, "The task should exist.")
    }
    
    func testCancelDownloadTask() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)
        
        let task = downloader.downloadImage(
            with: url,
            progressBlock: { _, _ in XCTFail() })
        {
            result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isTaskCancelled)
            exp.fulfill()
        }
        
        XCTAssertTrue(task.isInitialized)
        wait(for: [stub.requestExpectation()], timeout: 3)
        task.cancel()
        wait(for: [exp, stub.stoppedRequestExpectation()], timeout: 3)
    }
    
    func testCancelDownloadTaskAsync() async throws {
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)
        
        await checkCancellation(of: stub) {
            _ = try await self.downloader.downloadImage(with: url)
        }
    }

    func testCancelOneDownloadTask() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        let group = DispatchGroup()

        group.enter()
        let task1 = downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.error)
            group.leave()
        }

        group.enter()
        _ = downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value?.image)
            group.leave()
        }

        task1.cancel()
        stub.release()
        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertEqual(stub.stoppedRequestCount, 0, "The shared request must go on for the remaining task.")
    }
    
    func testCancelAllDownloadTasks() {
        let exp = expectation(description: #function)

        let url1 = testURLs[0]
        let stub1 = heldStub(url1, data: testImageData)

        let url2 = testURLs[1]
        let stub2 = heldStub(url2, data: testImageData)

        let group = DispatchGroup()

        let urls = [url1, url1, url2]
        urls.forEach {
            group.enter()
            downloader.downloadImage(with: $0) { result in
                XCTAssertNotNil(result.error)
                XCTAssertTrue(result.error!.isTaskCancelled)
                group.leave()
            }
        }

        wait(for: [stub1.requestExpectation(), stub2.requestExpectation()], timeout: 3)
        downloader.cancelAll()
        group.notify(queue: .main) { exp.fulfill() }
        wait(for: [exp, stub1.stoppedRequestExpectation(), stub2.stoppedRequestExpectation()], timeout: 3)
    }
    
    func testCancelDownloadTaskForURL() {
        let exp = expectation(description: #function)
        
        let url1 = testURLs[0]
        let stub1 = heldStub(url1, data: testImageData)
        
        let url2 = testURLs[1]
        let stub2 = heldStub(url2, data: testImageData)
        
        let group = DispatchGroup()
        
        group.enter()
        downloader.downloadImage(with: url1) { result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isTaskCancelled)
            group.leave()
        }
        
        group.enter()
        downloader.downloadImage(with: url1) { result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isTaskCancelled)
            group.leave()
        }
        
        group.enter()
        downloader.downloadImage(with: url2) { result in
            XCTAssertNotNil(result.value)
            group.leave()
        }
        
        wait(for: [stub1.requestExpectation(), stub2.requestExpectation()], timeout: 3)
        downloader.cancel(url: url1)
        wait(for: [stub1.stoppedRequestExpectation()], timeout: 3)
        stub2.release()

        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
        XCTAssertEqual(stub2.stoppedRequestCount, 0)
    }
    
    // Regression test for a data race in `SessionDataTask.forceCancel()`.
    //
    // `forceCancel()` — reachable from the public `ImageDownloader.cancelAll()` / `cancel(url:)`
    // on arbitrary caller threads — used to iterate `callbacksStore.keys` without holding `lock`,
    // while the session delegate queue mutates the store through `addCallback`. That is a
    // read/write data race on a Swift `Dictionary` (reported by Thread Sanitizer and able to
    // crash on rehash). This test hammers both paths concurrently; with the snapshot-under-lock
    // fix it completes without crashing and stays clean under TSan.
    func testForceCancelConcurrentWithAddCallbackIsThreadSafe() {
        let url = URL(string: "https://example.com/forceCancelRace.png")!
        let options = KingfisherParsedOptionsInfo(nil)
        let urlTask = URLSession.shared.dataTask(with: url)
        let queue = DispatchQueue(label: "test.forceCancel.race", attributes: .concurrent)

        for _ in 0..<500 {
            let sessionTask = SessionDataTask(task: urlTask)
            // Pre-load callbacks so `forceCancel` always has tokens to iterate.
            for _ in 0..<8 {
                _ = sessionTask.addCallback(.init(onCompleted: nil, options: options))
            }

            let group = DispatchGroup()
            // Writer: keep inserting into `callbacksStore`.
            group.enter()
            queue.async {
                for _ in 0..<16 {
                    _ = sessionTask.addCallback(.init(onCompleted: nil, options: options))
                }
                group.leave()
            }
            // Reader under test: iterate + cancel concurrently with the writer.
            group.enter()
            queue.async {
                sessionTask.forceCancel()
                group.leave()
            }
            group.wait()
        }
    }

    // Hammers all mutating and reading surfaces of `SessionDataTask` concurrently, including the
    // `started` flag which `resume()` updates while other callers read it
    // from other threads. Meaningful mainly under Thread Sanitizer.
    func testSessionDataTaskConcurrentAccessIsThreadSafe() {
        let url = URL(string: "https://example.com/concurrent-access")!
        // `resume()` resumes the underlying URLSessionDataTask; stub the URL so no real request leaves.
        stub(url, data: Data())
        let session = URLSession(configuration: .stubbed)
        defer { session.invalidateAndCancel() }
        let options = KingfisherParsedOptionsInfo(nil)

        for _ in 0..<50 {
            let task = SessionDataTask(task: session.dataTask(with: url))
            let group = DispatchGroup()

            func hammer(_ body: @escaping () -> Void) {
                group.enter()
                DispatchQueue.global().async {
                    body()
                    group.leave()
                }
            }

            hammer { for _ in 0..<20 { _ = task.addCallback(.init(onCompleted: nil, options: options)) } }
            hammer { for _ in 0..<5 { task.forceCancel() } }
            hammer {
                for token in 0..<20 {
                    task.setPriority(URLSessionTask.highPriority, for: token)
                    task.resetPriority(for: token)
                }
            }
            hammer { for _ in 0..<20 { task.resume() } }
            hammer { for _ in 0..<20 { _ = task.started; _ = task.containsCallbacks } }
            hammer { for _ in 0..<20 { task.didReceiveData(Data([0x01])); _ = task.mutableDataCount } }
            hammer { _ = task.completeAndRemoveAllCallbacks() }

            group.wait()
        }
    }

    // Issue 532 https://github.com/onevcat/Kingfisher/issues/532#issuecomment-305644311
    func testCancelThenRestartSameDownload() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData, length: 123)

        let group = DispatchGroup()
        
        group.enter()
        let downloadTask = downloader.downloadImage(
            with: url,
            progressBlock: { _, _ in XCTFail()})
        {
            result in
            XCTAssertNotNil(result.error)
            XCTAssertTrue(result.error!.isTaskCancelled)
            group.leave()
        }
        
        XCTAssertTrue(downloadTask.isInitialized)
        downloadTask.cancel()
        stub.release()
        
        group.enter()
        downloader.downloadImage(with: url) {
            result in
            XCTAssertNotNil(result.value)
            if let error = result.error {
                print(error)
            }
            group.leave()
        }
        
        group.notify(queue: .main) { exp.fulfill() }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    // https://github.com/onevcat/Kingfisher/issues/2662
    func testAppendToTaskRemovedByCancellingFails() throws {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).png")!
        _ = heldStub(url, data: testImageData)

        let downloadTask = downloader.downloadImage(with: url) { _ in }
        let sessionTask = try XCTUnwrap(downloader.sessionDelegate.task(for: url))
        downloadTask.cancel()

        let callback = SessionDataTask.TaskCallback(onCompleted: nil, options: KingfisherParsedOptionsInfo(nil))
        XCTAssertNil(downloader.sessionDelegate.append(sessionTask, callback: callback))
    }

    // https://github.com/onevcat/Kingfisher/issues/2662
    func testDownloadJoiningWhileLastCallbackIsCancelledCompletes() {
        let urls = (0..<1000).map { URL(string: "https://example.com/join-while-cancelling-\($0).png")! }
        let stubs = urls.map { heldStub($0, data: testImageData) }
        let exp = expectation(description: #function)
        exp.expectedFulfillmentCount = urls.count

        DispatchQueue.concurrentPerform(iterations: urls.count) { index in
            let first = downloader.downloadImage(with: urls[index]) { _ in }
            DispatchQueue.global().async { first.cancel() }
            downloader.downloadImage(with: urls[index]) { _ in exp.fulfill() }
        }
        stubs.forEach { $0.release() }
        wait(for: [exp], timeout: 15)
    }

    func testDownloadTaskNilWithNilURL() {
        let modifier = URLModifier(url: nil)
        let downloadTask = downloader.downloadImage(with: URL(string: "url")!, options: [.requestModifier(modifier)])
        XCTAssertFalse(downloadTask.isInitialized)
    }
    
    func testDownloadWithProcessor() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData)

        let p = RoundCornerImageProcessor(cornerRadius: 40)
        let roundCornered = testImage.kf.image(withRoundRadius: 40, fit: testImage.kf.size)
        
        downloader.downloadImage(with: url, options: [.processor(p)]) { result in
            XCTAssertNotNil(result.value)
            let image = result.value!.image
            XCTAssertFalse(image.renderEqual(to: testImage))
            XCTAssertTrue(image.renderEqual(to: roundCornered))
            XCTAssertEqual(result.value!.originalData, testImageData)
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadWithDifferentProcessors() {
        let exp = expectation(description: #function)
        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)

        let p1 = RoundCornerImageProcessor(cornerRadius: 40)
        let roundCornered = testImage.kf.image(withRoundRadius: 40, fit: testImage.kf.size)

        let p2 = BlurImageProcessor(blurRadius: 3.0)
        let blurred = testImage.kf.blurred(withRadius: 3.0)
        
        let group = DispatchGroup()

        group.enter()
        let task1 = downloader.downloadImage(with: url, options: [.processor(p1)]) { result in
            XCTAssertTrue(result.value!.image.renderEqual(to: roundCornered))
            group.leave()
        }

        group.enter()
        let task2 = downloader.downloadImage(with: url, options: [.processor(p2)]) { result in
            XCTAssertTrue(result.value!.image.renderEqual(to: blurred))
            group.leave()
        }

        XCTAssertNotNil(task1)
        XCTAssertEqual(task1.sessionTask?.task, task2.sessionTask?.task)

        stub.release()
        
        group.notify(queue: .main, execute: exp.fulfill)
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testJoiningBeforeResumeStartsSharedDownloadOnlyOnce() {
        let url = URL(string: "https://example.com/join-before-resume.png")!
        let response = heldStub(url, data: testImageData)
        final class StartCounter: ImageDownloaderDelegate {
            let count = LockIsolated(0)

            func imageDownloader(_ downloader: ImageDownloader, willDownloadImageForURL url: URL, with request: URLRequest?) {
                count.withValue { $0 += 1 }
            }
        }

        let delegate = StartCounter()
        let downloader = self.downloader!
        downloader.delegate = delegate
        let completed = expectation(description: "Both subscribers receive the image")
        completed.expectedFulfillmentCount = 2

        // Join from the first subscriber's start hook, before the downloader resumes the session task.
        let modifier = DownloadStartObserver { first in
            let second = downloader.downloadImage(with: url) { result in
                XCTAssertNotNil(result.value)
                completed.fulfill()
            }
            XCTAssertTrue(first?.sessionTask === second.sessionTask)
            XCTAssertEqual(first?.sessionTask?.started, false)
        }
        downloader.downloadImage(with: url, options: [.requestModifier(modifier)]) { result in
            XCTAssertNotNil(result.value)
            completed.fulfill()
        }

        wait(for: [response.requestExpectation()], timeout: 3)
        response.release()
        wait(for: [completed], timeout: 3)
        XCTAssertEqual(response.requestCount, 1)
        XCTAssertEqual(delegate.count.value, 1)
    }

    func testSharedDownloadRespectsMainProcessingQueue() {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).png")!
        let stub = heldStub(url, data: testImageData)
        let completed = expectation(description: #function)
        completed.expectedFulfillmentCount = 2

        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value)
            completed.fulfill()
        }

        let processor = QueueCheckingProcessor {
            XCTAssertTrue(Thread.isMainThread)
        }
        let options: KingfisherOptionsInfo = [.processor(processor), .processingQueue(.mainCurrentOrAsync)]
        downloader.downloadImage(with: url, options: options) { result in
            XCTAssertNotNil(result.value)
            completed.fulfill()
        }

        stub.release()
        waitForExpectations(timeout: 3)
        XCTAssertEqual(stub.requestCount, 1)
    }

    func testSharedDownloadReusesProcessingOnlyOnTheSameQueue() {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).png")!
        let stub = heldStub(url, data: testImageData)
        let completed = expectation(description: #function)
        completed.expectedFulfillmentCount = 3

        let first = OperationQueue()
        let second = OperationQueue()
        let processedOn = LockIsolated<[OperationQueue?]>([])
        let processor = QueueCheckingProcessor {
            processedOn.withValue { $0.append(OperationQueue.current) }
        }
        for queue in [first, second, first] {
            let options: KingfisherOptionsInfo = [.processor(processor), .processingQueue(.operationQueue(queue))]
            downloader.downloadImage(with: url, options: options) { result in
                XCTAssertNotNil(result.value)
                completed.fulfill()
            }
        }

        stub.release()
        waitForExpectations(timeout: 3)
        XCTAssertEqual(stub.requestCount, 1)
        XCTAssertEqual(processedOn.value.count, 2)
        XCTAssertTrue(processedOn.value.contains(first))
        XCTAssertTrue(processedOn.value.contains(second))
    }

    func testSharedDownloadRespectsScaleFactor() {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).png")!
        let stub = heldStub(url, data: testImageData)
        let completed = expectation(description: #function)
        completed.expectedFulfillmentCount = 2

        let widths = LockIsolated<[String: Int]>([:])
        let scales = LockIsolated<[String: CGFloat]>([:])
        let processor = DownsamplingImageProcessor(size: CGSize(width: 20, height: 20))

        for (name, scale) in [("1x", CGFloat(1.0)), ("2x", CGFloat(2.0))] {
            let options: KingfisherOptionsInfo = [.processor(processor), .scaleFactor(scale)]
            downloader.downloadImage(with: url, options: options) { result in
                let image = result.value?.image
                XCTAssertNotNil(image)
                widths.withValue { $0[name] = image?.kf.cgImage?.width ?? -1 }
                scales.withValue { $0[name] = image?.kf.scale ?? -1 }
                completed.fulfill()
            }
        }

        stub.release()
        waitForExpectations(timeout: 3)
        XCTAssertEqual(stub.requestCount, 1)
        XCTAssertEqual(widths.value["1x"], 20)
        XCTAssertEqual(widths.value["2x"], 40)
        #if os(iOS) || os(tvOS) || os(visionOS)
        XCTAssertEqual(scales.value["1x"], 1.0)
        XCTAssertEqual(scales.value["2x"], 2.0)
        #endif
    }

    func testSharedDownloadRespectsOnlyLoadFirstFrame() {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).gif")!
        let stub = heldStub(url, data: testImageGIFData)
        let completed = expectation(description: #function)
        completed.expectedFulfillmentCount = 2

        let onlyFirstFrame = LockIsolated<[String: Bool]>([:])
        let hasFrameSource = LockIsolated<[String: Bool]>([:])
        let frameCounts = LockIsolated<[String: Int]>([:])
        let imageCounts = LockIsolated<[String: Int]>([:])

        let requests: [(String, KingfisherOptionsInfo)] = [
            ("first", [.onlyLoadFirstFrame]),
            ("all", .empty)
        ]
        for (name, options) in requests {
            downloader.downloadImage(with: url, options: options) { result in
                let image = result.value?.image
                XCTAssertNotNil(image)
                if let value = image?.kf.imageCreatingOptions?.onlyFirstFrame {
                    onlyFirstFrame.withValue { $0[name] = value }
                }
                hasFrameSource.withValue { $0[name] = image?.kf.frameSource != nil }
                frameCounts.withValue { $0[name] = image?.kf.imageFrameCount ?? -1 }
                imageCounts.withValue { $0[name] = image?.kf.images?.count ?? -1 }
                completed.fulfill()
            }
        }

        stub.release()
        waitForExpectations(timeout: 3)
        XCTAssertEqual(stub.requestCount, 1)
        XCTAssertEqual(onlyFirstFrame.value["first"], true)
        XCTAssertEqual(onlyFirstFrame.value["all"], false)
        #if os(macOS)
        XCTAssertEqual(imageCounts.value["first"], -1)
        XCTAssertEqual(imageCounts.value["all"], 8)
        #else
        XCTAssertEqual(hasFrameSource.value["first"], false)
        XCTAssertEqual(hasFrameSource.value["all"], true)
        XCTAssertEqual(frameCounts.value["first"], 8)
        XCTAssertEqual(frameCounts.value["all"], 8)
        #endif
    }

    func testSharedDownloadRespectsPreloadAllAnimationData() {
        let url = URL(string: "https://example.com/\(#function)-\(UUID()).gif")!
        let stub = heldStub(url, data: testImageGIFData)
        let completed = expectation(description: #function)
        completed.expectedFulfillmentCount = 2

        let preloadAll = LockIsolated<[String: Bool]>([:])
        let hasImageSource = LockIsolated<[String: Bool]>([:])
        let imageCounts = LockIsolated<[String: Int]>([:])

        let requests: [(String, KingfisherOptionsInfo)] = [
            ("default", .empty),
            ("preload", [.preloadAllAnimationData])
        ]
        for (name, options) in requests {
            downloader.downloadImage(with: url, options: options) { result in
                let image = result.value?.image
                XCTAssertNotNil(image)
                if let value = image?.kf.imageCreatingOptions?.preloadAll {
                    preloadAll.withValue { $0[name] = value }
                }
                #if os(iOS) || os(tvOS) || os(visionOS)
                hasImageSource.withValue { $0[name] = image?.kf.imageSource != nil }
                #endif
                imageCounts.withValue { $0[name] = image?.kf.images?.count ?? -1 }
                completed.fulfill()
            }
        }

        stub.release()
        waitForExpectations(timeout: 3)
        XCTAssertEqual(stub.requestCount, 1)
        XCTAssertEqual(preloadAll.value["default"], false)
        XCTAssertEqual(preloadAll.value["preload"], true)
        #if os(iOS) || os(tvOS) || os(visionOS)
        XCTAssertEqual(hasImageSource.value["default"], true)
        XCTAssertEqual(hasImageSource.value["preload"], false)
        XCTAssertEqual(imageCounts.value["preload"], 8)
        #endif
    }

    func testDownloadedDataCouldBeModified() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let modifier = URLNilDataModifier()

        downloader.delegate = modifier
        downloader.downloadImage(with: url) { result in
            XCTAssertNil(result.value)
            XCTAssertNotNil(result.error)
            if case .responseError(reason: .dataModifyingFailed) = result.error! {
            } else {
                XCTFail()
            }
            self.downloader.delegate = nil
            // hold delegate
            _ = modifier
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloadedDataCouldBeModifiedWithTask() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData)
        
        let modifier = TaskNilDataModifier()

        downloader.delegate = modifier
        downloader.downloadImage(with: url) { result in
            XCTAssertNil(result.value)
            XCTAssertNotNil(result.error)
            if case .responseError(reason: .dataModifyingFailed) = result.error! {
            } else {
                XCTFail()
            }
            self.downloader.delegate = nil
            // hold delegate
            _ = modifier
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
	#if os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)
	    func testModifierShouldOnlyApplyForFinalResultWhenDownload() {
	        let exp = expectation(description: #function)

	        let url = testURLs[0]
	        stub(url, data: testImageData)

	        let modifierCalled = LockIsolated(false)
	        let modifier = AnyImageModifier { image in
	            modifierCalled.setValue(true)
	            return image.withRenderingMode(.alwaysTemplate)
	        }

	        downloader.downloadImage(with: url, options: [.imageModifier(modifier)]) { result in
	            XCTAssertEqual(result.value?.image.renderingMode, .automatic)
	            XCTAssertFalse(modifierCalled.value)
	            exp.fulfill()
	        }

	        waitForExpectations(timeout: 3, handler: nil)
	    }
	#endif
    
    func testDownloadTaskTakePriorityOption() {
        let exp = expectation(description: #function)
        
        let url = testURLs[0]
        stub(url, data: testImageData)
        let task = downloader.downloadImage(with: url, options: [.downloadPriority(URLSessionTask.highPriority)])
        {
            _ in
            exp.fulfill()
        }
        XCTAssertEqual(task.sessionTask?.task.priority, URLSessionTask.highPriority)
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testJoiningDownloadTaskRaisesSharedPriority() {
        let exp = expectation(description: #function)
        exp.expectedFulfillmentCount = 2

        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)
        let lowPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.lowPriority)]
        ) { _ in
            exp.fulfill()
        }
        XCTAssertEqual(lowPriorityTask.sessionTask?.task.priority, URLSessionTask.lowPriority)

        let highPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.highPriority)]
        ) { _ in
            exp.fulfill()
        }

        XCTAssertTrue(lowPriorityTask.sessionTask === highPriorityTask.sessionTask)
        XCTAssertEqual(lowPriorityTask.sessionTask?.task.priority, URLSessionTask.highPriority)

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testJoiningDownloadTaskDoesNotLowerSharedPriority() {
        let exp = expectation(description: #function)
        exp.expectedFulfillmentCount = 2

        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)
        let highPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.highPriority)]
        ) { _ in
            exp.fulfill()
        }
        let lowPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.lowPriority)]
        ) { _ in
            exp.fulfill()
        }

        XCTAssertTrue(highPriorityTask.sessionTask === lowPriorityTask.sessionTask)
        XCTAssertEqual(highPriorityTask.sessionTask?.task.priority, URLSessionTask.highPriority)

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testSharedPriorityFallsBackAfterHighPriorityTaskCancellation() {
        let exp = expectation(description: #function)
        exp.expectedFulfillmentCount = 2

        let url = testURLs[0]
        let stub = heldStub(url, data: testImageData)
        let lowPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.lowPriority)]
        ) { _ in
            exp.fulfill()
        }
        let highPriorityTask = downloader.downloadImage(
            with: url,
            options: [.downloadPriority(URLSessionTask.highPriority)]
        ) { _ in
            exp.fulfill()
        }
        XCTAssertEqual(lowPriorityTask.sessionTask?.task.priority, URLSessionTask.highPriority)

        highPriorityTask.cancel()

        XCTAssertEqual(lowPriorityTask.sessionTask?.task.priority, URLSessionTask.lowPriority)

        highPriorityTask.setPriority(URLSessionTask.highPriority)
        XCTAssertEqual(lowPriorityTask.sessionTask?.task.priority, URLSessionTask.lowPriority)

        stub.release()
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    
    func testSessionDelegate() {
        class ExtensionDelegate: SessionDelegate, @unchecked Sendable {
            //'exp' only for test
            public let exp: XCTestExpectation
            init(_ expectation:XCTestExpectation) {
                exp = expectation
            }
            override func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
                exp.fulfill()
            }
        }
        let metricsExpectation = expectation(description: "\(#function)-metrics")
        let completionExpectation = expectation(description: "\(#function)-completion")
        downloader.sessionDelegate = ExtensionDelegate(metricsExpectation)
        
        let url = testURLs[0]
        stub(url, data: testImageData)
        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value)
            completionExpectation.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloaderReceiveResponsePass() {

        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData, headers: ["someKey": "someValue"])

        let handler = TaskResponseCompletion()
        let obj = NSObject()
        handler.onReceiveResponse.delegate(on: obj) { (obj, response) in
            guard let httpResponse = response as? HTTPURLResponse else {
                XCTFail("Should be an HTTP response.")
                return .cancel
            }
            XCTAssertEqual(httpResponse.statusCode, 200)
            XCTAssertEqual(httpResponse.url, url)
            XCTAssertEqual(httpResponse.allHeaderFields["someKey"] as? String, "someValue")

            return .allow
        }

        downloader.delegate = handler
        downloader.downloadImage(with: url) { result in
            XCTAssertNotNil(result.value)
            XCTAssertNil(result.error)

            self.downloader.delegate = nil
            // hold delegate
            _ = handler
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testDownloaderReceiveResponseFailure() {
        let exp = expectation(description: #function)

        let url = testURLs[0]
        stub(url, data: testImageData, headers: ["someKey": "someValue"])

        let handler = TaskResponseCompletion()
        let obj = NSObject()
        handler.onReceiveResponse.delegate(on: obj) { (obj, response) in
            guard let httpResponse = response as? HTTPURLResponse else {
                XCTFail("Should be an HTTP response.")
                return .cancel
            }
            XCTAssertEqual(httpResponse.statusCode, 200)
            XCTAssertEqual(httpResponse.url, url)
            XCTAssertEqual(httpResponse.allHeaderFields["someKey"] as? String, "someValue")

            return .cancel
        }

        downloader.delegate = handler
        downloader.downloadImage(with: url) { result in
            XCTAssertNil(result.value)
            XCTAssertNotNil(result.error)

            if case .responseError(reason: .cancelledByDelegate) = result.error! {
            } else {
                XCTFail()
            }

            self.downloader.delegate = nil
            // hold delegate
            _ = handler
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDownloadingLivePhotoResources() async throws {
        let url = testURLs[0]
        stub(url, data: testImageData)
        let result = try await downloader.downloadLivePhotoResource(with: url, options: .init(.empty))
        XCTAssertEqual(result.originalData, testImageData)
        XCTAssertEqual(result.url, url)
    }

    func testConcurrentDownloadSameURL() {
        let exp = expectation(description: #function)

        // Given
        let url = testURLs[0]
        stub(url, data: testImageData)

        final class CallbackCounter: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0

            func increment() {
                lock.lock()
                value += 1
                lock.unlock()
            }

            func read() -> Int {
                lock.lock()
                let current = value
                lock.unlock()
                return current
            }
        }

        let callbackCounter = CallbackCounter()
        let expectedCount = 10
        exp.expectedFulfillmentCount = expectedCount

        // When
        DispatchQueue.concurrentPerform(iterations: expectedCount) { index in
            downloader.downloadImage(with: url) { result in
                switch result {
                case .success(let imageResult):
                    XCTAssertNotNil(imageResult.image)
                    XCTAssertEqual(imageResult.url, url)
                    XCTAssertEqual(imageResult.originalData, testImageData)

                    callbackCounter.increment()

                    exp.fulfill()

                case .failure(let error):
                    XCTFail("Download should succeed: \(error)")
                    exp.fulfill()
                }
            }
        }

        // Then
        waitForExpectations(timeout: 3) { _ in
            let finalCount = callbackCounter.read()
            XCTAssertEqual(finalCount, expectedCount, "All \(expectedCount) concurrent requests should receive callbacks")
        }
    }
}

class URLNilDataModifier: ImageDownloaderDelegate {
    func imageDownloader(_ downloader: ImageDownloader, didDownload data: Data, for url: URL) -> Data? {
        return nil
    }
}

class TaskNilDataModifier: ImageDownloaderDelegate {
    func imageDownloader(_ downloader: ImageDownloader, didDownload data: Data, with dataTask: SessionDataTask) -> Data? {
        return nil
    }
}

class TaskResponseCompletion: ImageDownloaderDelegate {

    let onReceiveResponse = Delegate<URLResponse, URLSession.ResponseDisposition>()
    func imageDownloader(_ downloader: ImageDownloader, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        return onReceiveResponse.call(response)!
    }
}

class DownloadFinishCountingDelegate: ImageDownloaderDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _finishedEvents: [(url: URL, response: URLResponse?, error: (any Error)?)] = []

    var finishedEvents: [(url: URL, response: URLResponse?, error: (any Error)?)] {
        lock.lock()
        defer { lock.unlock() }
        return _finishedEvents
    }

    func imageDownloader(
        _ downloader: ImageDownloader,
        didFinishDownloadingImageForURL url: URL,
        with response: URLResponse?,
        error: (any Error)?)
    {
        lock.lock()
        defer { lock.unlock() }
        _finishedEvents.append((url, response, error))
    }
}

// Implements the data-modifying method directly instead of subclassing
// `DownloadFinishCountingDelegate`: a protocol requirement satisfied by a protocol extension in the
// parent is not re-dispatched to a subclass override through the existential.
class NilModifierCountingDelegate: ImageDownloaderDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var _finishedEvents: [(url: URL, response: URLResponse?, error: (any Error)?)] = []

    var finishedEvents: [(url: URL, response: URLResponse?, error: (any Error)?)] {
        lock.lock()
        defer { lock.unlock() }
        return _finishedEvents
    }

    func imageDownloader(
        _ downloader: ImageDownloader,
        didFinishDownloadingImageForURL url: URL,
        with response: URLResponse?,
        error: (any Error)?)
    {
        lock.lock()
        defer { lock.unlock() }
        _finishedEvents.append((url, response, error))
    }

    func imageDownloader(_ downloader: ImageDownloader, didDownload data: Data, with task: SessionDataTask) -> Data? {
        return nil
    }
}

// Keeps only a weak reference to the session task of the download it sees start, so a test can check that the
// session task is released without holding it.
final class SessionTaskTrackingDelegate: ImageDownloaderDelegate, @unchecked Sendable {
    private let started: XCTestExpectation
    private let lock = NSLock()
    private weak var _sessionTask: SessionDataTask?

    init(started: XCTestExpectation) { self.started = started }

    var sessionTask: SessionDataTask? {
        lock.lock()
        defer { lock.unlock() }
        return _sessionTask
    }

    func imageDownloader(_ downloader: ImageDownloader, willDownloadImageForURL url: URL, with request: URLRequest?) {
        lock.lock()
        _sessionTask = downloader.sessionDelegate.task(for: url)
        lock.unlock()
        started.fulfill()
    }

    // The last references go away on the session, processing and cache queues, so poll until the session task is
    // released instead of asserting right after the completion handler.
    func waitUntilSessionTaskReleased(timeout: TimeInterval = 3) -> Bool {
        waitUntil(timeout: timeout) { $0 == nil }
    }

    private func waitUntil(timeout: TimeInterval, _ condition: (SessionDataTask?) -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if condition(sessionTask) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        return condition(sessionTask)
    }
}

final class URLModifier: ImageDownloadRequestModifier {
    let url: URL?
    init(url: URL?) {
        self.url = url
    }
    func modified(for request: URLRequest) -> URLRequest? {
        var r = request
        r.url = url
        return r
    }
}

/// Holds the first request in `modified(for:)` until `release()` is called. Later requests pass through.
///
/// Use it to keep a download task unlinked for as long as a test needs, instead of relying on a short delay.
final class GatedRequestModifier: AsyncImageDownloadRequestModifier, @unchecked Sendable {
    let onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)?
    private let lock = NSLock()
    private var isFirstRequest = true
    private var isReleased = false
    private var continuation: CheckedContinuation<Void, Never>?
    private let onFirstRequestHeld: @Sendable () -> Void

    init(
        onFirstRequestHeld: @escaping @Sendable () -> Void,
        onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)? = nil
    ) {
        self.onFirstRequestHeld = onFirstRequestHeld
        self.onDownloadTaskStarted = onDownloadTaskStarted
    }

    func modified(for request: URLRequest) async -> URLRequest? {
        let shouldHold = lock.withLock {
            defer { isFirstRequest = false }
            return isFirstRequest
        }

        if shouldHold {
            await withCheckedContinuation { continuation in
                let isReleased = lock.withLock {
                    if !self.isReleased { self.continuation = continuation }
                    return self.isReleased
                }
                if isReleased {
                    continuation.resume()
                } else {
                    onFirstRequestHeld()
                }
            }
        }
        return request
    }

    func release() {
        let continuation = lock.withLock {
            isReleased = true
            defer { self.continuation = nil }
            return self.continuation
        }
        continuation?.resume()
    }
}

final class AsyncURLModifier: AsyncImageDownloadRequestModifier {
    let url: URL?
    let onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)?
    
    init(url: URL?, onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)?) {
        self.url = url
        self.onDownloadTaskStarted = onDownloadTaskStarted
    }

    func modified(for request: URLRequest) async -> URLRequest? {
        var r = request
        r.url = url
        return r
    }
}

private struct QueueCheckingProcessor: ImageProcessor {
    let identifier = "queue-check"
    let onProcess: @Sendable () -> Void

    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        onProcess()
        return DefaultImageProcessor.default.process(item: item, options: options)
    }
}
