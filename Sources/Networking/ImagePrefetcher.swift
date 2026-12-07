//
//  ImagePrefetcher.swift
//  Kingfisher
//
//  Created by Claire Knight <claire.knight@moggytech.co.uk> on 24/02/2016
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


#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Progress update block of prefetcher when initialized with a list of resources.
///
/// - Parameters:
///   - skippedResources: An array of resources that are already cached before the prefetching begins.
///   - failedResources: An array of resources that fail to be downloaded. This could be because of being cancelled while downloading, encountering an error during downloading, or the download not being started at all.
///   - completedResources: An array of resources that are downloaded and cached successfully.
public typealias PrefetcherProgressBlock =
    @Sendable (_ skippedResources: [any Resource], _ failedResources: [any Resource], _ completedResources: [any Resource]) -> Void

/// Progress update block of prefetcher when initialized with a list of resources.
///
/// - Parameters:
///   - skippedSources: An array of sources that are already cached before the prefetching begins.
///   - failedSources: An array of sources that fail to be fetched.
///   - completedResources: An array of sources that are fetched and cached successfully.
public typealias PrefetcherSourceProgressBlock =
    @Sendable (_ skippedSources: [Source], _ failedSources: [Source], _ completedSources: [Source]) -> Void

/// Completion block of prefetcher when initialized with a list of sources.
///
/// - Parameters:
///   - skippedResources: An array of resources that are already cached before the prefetching begins.
///   - failedResources: An array of resources that fail to be downloaded. This could be because of being cancelled while downloading, encountering an error during downloading, or the download not being started at all.
///   - completedResources: An array of resources that are downloaded and cached successfully.
public typealias PrefetcherCompletionHandler =
    @Sendable (_ skippedResources: [any Resource], _ failedResources: [any Resource], _ completedResources: [any Resource]) -> Void

/// Completion block of prefetcher when initialized with a list of sources.
///
/// - Parameters:
///   - skippedSources: An array of sources that are already cached before the prefetching begins.
///   - failedSources: An array of sources that fail to be fetched.
///   - completedSources: An array of sources that are fetched and cached successfully.
public typealias PrefetcherSourceCompletionHandler =
    @Sendable (_ skippedSources: [Source], _ failedSources: [Source], _ completedSources: [Source]) -> Void

/// ``ImagePrefetcher`` represents a downloading manager for requesting many images via URLs and then caching them.
///
/// Use this class when you know a list of image resources and want to download them before showing. It also works with
/// some Cocoa prefetching mechanisms like table view or collection view `prefetchDataSource` to start image downloading
/// and caching before they are displayed on screen.
public class ImagePrefetcher: CustomStringConvertible, @unchecked Sendable {

    public var description: String {
        return "\(Unmanaged.passUnretained(self).toOpaque())"
    }
    
    /// The maximum concurrent downloads to use when prefetching images.
    ///
    ///  The default is 5.
    public var maxConcurrentDownloads = 5

    private let prefetchSources: [Source]
    private let optionsInfo: KingfisherParsedOptionsInfo

    private var progressBlock: PrefetcherProgressBlock?
    private var completionHandler: PrefetcherCompletionHandler?

    private var progressSourceBlock: PrefetcherSourceProgressBlock?
    private var completionSourceHandler: PrefetcherSourceCompletionHandler?
    
    private var tasks = [UUID: CancellationDownloadTask]()
    
    private var pendingSources: ArraySlice<Source>
    private var skippedSources = [Source]()
    private var completedSources = [Source]()
    private var failedSources = [Source]()
    
    private var stopped = false
    
    // A manager used for prefetching. We will use the helper methods in manager.
    private let manager: KingfisherManager

    private let prefetchQueue = DispatchQueue(label: "com.onevcat.Kingfisher.ImagePrefetcher.prefetchQueue")
    private static let requestingQueue = DispatchQueue(label: "com.onevcat.Kingfisher.ImagePrefetcher.requestingQueue")

    private var finished: Bool {
        let totalFinished: Int = failedSources.count + skippedSources.count + completedSources.count
        return totalFinished == prefetchSources.count && tasks.isEmpty
    }

    /// Creates an image prefetcher with an array of URLs.
    ///
    /// The prefetcher should be initiated with a list of prefetching targets. The URLs list is immutable.
    /// After you get a valid ``ImagePrefetcher`` object, you can call ``ImagePrefetcher/start()`` on it to begin the
    /// prefetching process. The images that are already cached will be skipped without being downloaded again.
    ///
    /// - Parameters:
    ///   - urls: The URLs to be prefetched.
    ///   - options: Options that can control some behaviors. See ``KingfisherOptionsInfo`` for more information.
    ///   - progressBlock: Called every time a resource is downloaded, skipped, or canceled.
    ///   - completionHandler: Called when the whole prefetching process is finished.
    ///
    /// By default, the ``ImageDownloader/default`` and ``ImageCache/default`` will be used as the downloader and cache
    /// targets, respectively. You can specify other downloaders or caches by using a customized
    /// ``KingfisherOptionsInfo``. Both the progress and completion blocks will be invoked on the main thread. The
    /// ``KingfisherOptionsInfoItem/callbackQueue(_:)`` value in `optionsInfo` will be ignored in this method.
    public convenience init(
        urls: [URL],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherProgressBlock? = nil,
        completionHandler: PrefetcherCompletionHandler? = nil)
    {
        let resources: [any Resource] = urls.map { $0 }
        self.init(
            resources: resources,
            options: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler)
    }

    /// Creates an image prefetcher with an array of ``Resource``s.
    ///
    /// The prefetcher should be initiated with a list of prefetching targets. The resource list is immutable.
    /// After you get a valid ``ImagePrefetcher`` object, you can call ``ImagePrefetcher/start()`` on it to begin the
    /// prefetching process. The images that are already cached will be skipped without being downloaded again.
    ///
    /// - Parameters:
    ///   - resources: An array of resource to be prefetched. See ``ImageResource``.
    ///   - options: Options that can control some behaviors. See ``KingfisherOptionsInfo`` for more information.
    ///   - progressBlock: Called every time a resource is downloaded, skipped, or canceled.
    ///   - completionHandler: Called when the whole prefetching process is finished.
    ///
    /// By default, the ``ImageDownloader/default`` and ``ImageCache/default`` will be used as the downloader and cache
    /// targets, respectively. You can specify other downloaders or caches by using a customized
    /// ``KingfisherOptionsInfo``. Both the progress and completion blocks will be invoked on the main thread. The
    /// ``KingfisherOptionsInfoItem/callbackQueue(_:)`` value in `optionsInfo` will be ignored in this method.
    public convenience init(
        resources: [any Resource],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherProgressBlock? = nil,
        completionHandler: PrefetcherCompletionHandler? = nil)
    {
        self.init(sources: resources.map { $0.convertToSource() }, options: options)
        self.progressBlock = progressBlock
        self.completionHandler = completionHandler
    }

    /// Creates an image prefetcher with an array of ``Source``s.
    ///
    /// The prefetcher should be initiated with a list of prefetching targets. The source list is immutable.
    /// After you get a valid ``ImagePrefetcher`` object, you can call ``ImagePrefetcher/start()`` on it to begin the
    /// prefetching process. The images that are already cached will be skipped without being downloaded again.
    ///
    /// - Parameters:
    ///   - sources: An array of resource to be prefetched. See ``Source``.
    ///   - options: Options that can control some behaviors. See ``KingfisherOptionsInfo`` for more information.
    ///   - progressBlock: Called every time a resource is downloaded, skipped, or canceled.
    ///   - completionHandler: Called when the whole prefetching process is finished.
    ///
    /// By default, the ``ImageDownloader/default`` and ``ImageCache/default`` will be used as the downloader and cache
    /// targets, respectively. You can specify other downloaders or caches by using a customized
    /// ``KingfisherOptionsInfo``. Both the progress and completion blocks will be invoked on the main thread. The
    /// ``KingfisherOptionsInfoItem/callbackQueue(_:)`` value in `optionsInfo` will be ignored in this method.
    public convenience init(sources: [Source],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherSourceProgressBlock? = nil,
        completionHandler: PrefetcherSourceCompletionHandler? = nil)
    {
        self.init(sources: sources, options: options)
        self.progressSourceBlock = progressBlock
        self.completionSourceHandler = completionHandler
    }

    init(sources: [Source], options: KingfisherOptionsInfo?) {
        var options = KingfisherParsedOptionsInfo(options)
        prefetchSources = sources
        pendingSources = ArraySlice(sources)

        // We want all callbacks from our prefetch queue, so we should ignore the callback queue in options.
        // Add our own callback dispatch queue to make sure all internal callbacks are
        // coming back in our expected queue.
        options.callbackQueue = .dispatch(prefetchQueue)
        optionsInfo = options

        let cache = optionsInfo.targetCache ?? .default
        let downloader = optionsInfo.downloader ?? .default
        manager = KingfisherManager(downloader: downloader, cache: cache)
    }

    /// Starts downloading the resources and caching them.
    ///
    /// This can be useful for the background downloading of assets that are required for later use in an app. This
    /// code will not try to update any UI with the results of the process.
    public func start() {
        prefetchQueue.async {
            guard !self.stopped else {
                assertionFailure("You can not restart the same prefetcher. Try to create a new prefetcher.")
                self.handleComplete()
                return
            }

            guard self.maxConcurrentDownloads > 0 else {
                assertionFailure("There should be concurrent downloads value should be at least 1.")
                self.handleComplete()
                return
            }

            // Empty case.
            guard self.prefetchSources.count > 0 else {
                self.handleComplete()
                return
            }

            let initialConcurrentDownloads = min(self.prefetchSources.count, self.maxConcurrentDownloads)
            for _ in 0 ..< initialConcurrentDownloads {
                if let resource = self.pendingSources.popFirst() {
                    self.startPrefetching(resource)
                }
            }
        }
    }

    /// Stops the current downloading progress and cancels any future prefetching activity that might be occurring.
    public func stop() {
        prefetchQueue.async {
            if self.finished { return }
            self.stopped = true
            self.tasks.values.forEach { $0.cancel() }
        }
    }
    
    private func downloadAndCache(_ source: Source, retryContext: RetryContext? = nil) {
        guard !stopped else {
            self.append(failed: source)
            return
        }

        // Cache keys identify stored images, not individual in-flight consumers.
        let taskIdentifier = UUID()
        let cancellation = CancellationDownloadTask()
        tasks[taskIdentifier] = cancellation

        let retryStrategy = optionsInfo.retryStrategy
        let downloadTaskCompletionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void) = {
            result in

            self.tasks.removeValue(forKey: taskIdentifier)
            switch result {
            case .success:
                self.append(done: source)
            case .failure(let error):
                guard let retryStrategy else {
                    self.append(failed: source)
                    return
                }

                let context = retryContext?.increaseRetryCount(with: error) ?? RetryContext(source: source, error: error)
                retryStrategy.retry(context: context) { decision in
                    switch decision {
                    case .retry(let userInfo):
                        context.userInfo = userInfo
                        self.prefetchQueue.async {
                            guard !self.stopped else {
                                self.append(failed: source)
                                return
                            }
                            self.downloadAndCache(source, retryContext: context)
                        }
                    case .stop:
                        self.prefetchQueue.async {
                            self.append(failed: source)
                        }
                    }
                }
            }
        }

        let options = optionsInfo.appendingDownloadTaskStartedHandler { task in
            cancellation.setTask(task)
        }
        ImagePrefetcher.requestingQueue.sync {
            let context = RetrievingContext(options: options, originalSource: source)
            let downloadTask = manager.loadAndCacheImage(
                source: source,
                context: context,
                completionHandler: downloadTaskCompletionHandler)
            cancellation.setTask(downloadTask?.value)
        }
    }
    
    private func append(done source: Source) {
        completedSources.append(source)
        reportProgress()
        reportCompletionOrStartNext()
    }

    private func append(cached source: Source) {
        skippedSources.append(source)
        reportProgress()
        reportCompletionOrStartNext()
    }

    private func append(failed source: Source) {
        failedSources.append(source)
        reportProgress()
        reportCompletionOrStartNext()
    }
    
    private func startPrefetching(_ source: Source)
    {
        if optionsInfo.forceRefresh {
            downloadAndCache(source)
            return
        }
        
        let cacheType = manager.cache.imageCachedType(
            forKey: source.cacheKey,
            processorIdentifier: optionsInfo.cacheProcessorIdentifier,
            forcedExtension: optionsInfo.forcedExtension
        )
        switch cacheType {
        case .memory:
            append(cached: source)
        case .disk:
            if optionsInfo.alsoPrefetchToMemory {
                let context = RetrievingContext(options: optionsInfo, originalSource: source)
                let retrieved = manager.retrieveImageFromCache(
                    source: source,
                    context: context,
                    downloadTaskUpdated: nil)
                {
                    result in
                    switch result {
                    case .success:
                        self.append(cached: source)
                    case .failure:
                        self.loadOrFailForCacheMiss(source)
                    }
                }
                // Expiration or eviction can invalidate the first cache probe.
                if !retrieved { loadOrFailForCacheMiss(source) }
            } else {
                append(cached: source)
            }
        case .none:
            loadOrFailForCacheMiss(source)
        }
    }

    private func loadOrFailForCacheMiss(_ source: Source) {
        if optionsInfo.onlyFromCache {
            append(failed: source)
        } else {
            downloadAndCache(source)
        }
    }
    
    private func reportProgress() {

        if progressBlock == nil && progressSourceBlock == nil {
            return
        }

        let skipped = self.skippedSources
        let failed = self.failedSources
        let completed = self.completedSources
        let progressSourceBlock = self.progressSourceBlock
        let progressBlock = self.progressBlock
        CallbackQueue.mainCurrentOrAsync.execute {
            progressSourceBlock?(skipped, failed, completed)
            progressBlock?(
                skipped.compactMap { $0.asResource },
                failed.compactMap { $0.asResource },
                completed.compactMap { $0.asResource }
            )
        }
    }
    
    private func reportCompletionOrStartNext() {
        if stopped {
            failedSources.append(contentsOf: pendingSources)
            pendingSources.removeAll()
            // Cache reads and retry decisions can outlive the active download tasks.
            if allFinished { handleComplete() }
            return
        }

        if let resource = self.pendingSources.popFirst() {
            // Loose call stack for huge amount of sources.
            prefetchQueue.async { self.startPrefetching(resource) }
        } else {
            guard allFinished else { return }
            self.handleComplete()
        }
    }

    var allFinished: Bool {
        return skippedSources.count + failedSources.count + completedSources.count == prefetchSources.count
    }
    
    private func handleComplete() {

        if completionHandler == nil && completionSourceHandler == nil {
            return
        }

        // Snapshot arrays/handlers before switching threads to avoid concurrent mutation crashes.
        let skipped = self.skippedSources
        let failed = self.failedSources
        let completed = self.completedSources
        let completionSourceHandler = self.completionSourceHandler
        let completionHandler = self.completionHandler
        self.completionHandler = nil
        self.completionSourceHandler = nil
        self.progressBlock = nil
        self.progressSourceBlock = nil

        // The completion handler should be called on the main thread
        CallbackQueue.mainCurrentOrAsync.execute {
            completionSourceHandler?(skipped, failed, completed)
            completionHandler?(
                skipped.compactMap { $0.asResource },
                failed.compactMap { $0.asResource },
                completed.compactMap { $0.asResource }
            )
        }
    }
}

/// Represents the result of an asynchronous prefetch operation.
public struct ImagePrefetchResult<Element: Sendable>: Sendable {
    /// The elements that were already cached and skipped from downloading.
    public let skipped: [Element]

    /// The elements that failed to download or cache.
    public let failed: [Element]

    /// The elements that were successfully downloaded and cached.
    public let completed: [Element]

    public init(skipped: [Element] = [], failed: [Element] = [], completed: [Element] = []) {
        self.skipped = skipped
        self.failed = failed
        self.completed = completed
    }
}

// MARK: - Swift Concurrency
extension ImagePrefetcher {

    /// Prefetches an array of URLs and caches them asynchronously using Swift concurrency.
    ///
    /// - Parameters:
    ///   - urls: The URLs to prefetch.
    ///   - options: Options controlling prefetching behavior. Default is `nil`. Note that `options.callbackQueue`
    ///     is ignored; progress callbacks and completion are always delivered on the main thread, and concurrent
    ///     downloads are limited to ``maxConcurrentDownloads`` (default 5).
    ///   - progressBlock: Optional progress callback. Default is `nil`.
    /// - Returns: An ``ImagePrefetchResult`` containing arrays of `skipped`, `failed`, and `completed` resources.
    /// - Throws: `CancellationError` if the task is cancelled before or during prefetching.
    @discardableResult
    public static func prefetch(
        urls: [URL],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherProgressBlock? = nil
    ) async throws -> ImagePrefetchResult<any Resource> {
        let resources: [any Resource] = urls
        return try await prefetch(resources: resources, options: options, progressBlock: progressBlock)
    }

    /// Prefetches an array of resources and caches them asynchronously using Swift concurrency.
    ///
    /// - Parameters:
    ///   - resources: The resources to prefetch.
    ///   - options: Options controlling prefetching behavior. Default is `nil`. Note that `options.callbackQueue`
    ///     is ignored; progress callbacks and completion are always delivered on the main thread, and concurrent
    ///     downloads are limited to ``maxConcurrentDownloads`` (default 5).
    ///   - progressBlock: Optional progress callback. Default is `nil`.
    /// - Returns: An ``ImagePrefetchResult`` containing arrays of `skipped`, `failed`, and `completed` resources.
    /// - Throws: `CancellationError` if the task is cancelled before or during prefetching.
    @discardableResult
    public static func prefetch(
        resources: [any Resource],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherProgressBlock? = nil
    ) async throws -> ImagePrefetchResult<any Resource> {
        let prefetcher = ImagePrefetcher(resources: resources, options: options, progressBlock: progressBlock)
        return try await runPrefetch(prefetcher: prefetcher) { handler in
            prefetcher.completionHandler = { skipped, failed, completed in
                handler(ImagePrefetchResult(skipped: skipped, failed: failed, completed: completed))
            }
        }
    }

    /// Prefetches an array of sources and caches them asynchronously using Swift concurrency.
    ///
    /// - Parameters:
    ///   - sources: The sources to prefetch.
    ///   - options: Options controlling prefetching behavior. Default is `nil`. Note that `options.callbackQueue`
    ///     is ignored; progress callbacks and completion are always delivered on the main thread, and concurrent
    ///     downloads are limited to ``maxConcurrentDownloads`` (default 5).
    ///   - progressBlock: Optional progress callback. Default is `nil`.
    /// - Returns: An ``ImagePrefetchResult`` containing arrays of `skipped`, `failed`, and `completed` sources.
    /// - Throws: `CancellationError` if the task is cancelled before or during prefetching.
    @discardableResult
    public static func prefetch(
        sources: [Source],
        options: KingfisherOptionsInfo? = nil,
        progressBlock: PrefetcherSourceProgressBlock? = nil
    ) async throws -> ImagePrefetchResult<Source> {
        let prefetcher = ImagePrefetcher(sources: sources, options: options, progressBlock: progressBlock)
        return try await runPrefetch(prefetcher: prefetcher) { handler in
            prefetcher.completionSourceHandler = { skipped, failed, completed in
                handler(ImagePrefetchResult(skipped: skipped, failed: failed, completed: completed))
            }
        }
    }

    private static func runPrefetch<T: Sendable>(
        prefetcher: ImagePrefetcher,
        setCompletion: @escaping (@escaping @Sendable (T) -> Void) -> Void
    ) async throws -> T {
        guard !Task.isCancelled else {
            throw CancellationError()
        }

        let token = CancellationToken()
        let lock = NSLock()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                guard !Task.isCancelled && !token.isCancelled else {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }

                setCompletion { result in
                    if token.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        continuation.resume(returning: result)
                    }
                }
                prefetcher.start()
                lock.unlock()
            }
        } onCancel: {
            lock.lock()
            token.cancel()
            prefetcher.stop()
            lock.unlock()
        }
    }
}
