//
//  KingfisherManager.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/4/6.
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


import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Represents the type for a downloading progress block.
///
/// This block type is used to monitor the progress of data being downloaded. It takes two parameters:
///
/// 1. `receivedSize`: The size of the data received in the current response.
/// 2. `expectedSize`: The total expected data length from the response's "Content-Length" header. If the expected 
/// length is not available, this block will not be called.
///
/// You can use this progress block to track the download progress and update user interfaces or perform additional 
/// actions based on the progress.
///
/// - Parameters:
///   - receivedSize: The size of the data received.
///   - expectedSize: The expected total data length from the "Content-Length" header.
public typealias DownloadProgressBlock = ((_ receivedSize: Int64, _ totalSize: Int64) -> Void)

/// Represents the result of a Kingfisher image retrieval task.
///
/// This type encapsulates the outcome of an image retrieval operation performed by Kingfisher.
/// It holds a successful result with the retrieved image.
public struct RetrieveImageResult: Sendable {
    /// Retrieves the image object from this result.
    public let image: KFCrossPlatformImage

    /// Retrieves the cache source of the image, indicating from which cache layer it was retrieved.
    ///
    /// If the image was freshly downloaded from the network and not retrieved from any cache, `.none` will be returned.
    /// Otherwise, either ``CacheType/memory`` or ``CacheType/disk`` will be returned, allowing you to determine whether
    /// the image was retrieved from memory or disk cache.
    ///
    /// When the requested processed image is not cached but its original (unprocessed) image is, the original is
    /// retrieved from the cache and processed again on the fly. In that case the cache layer of the original image
    /// is reported, since no network fetch was involved.
    public let cacheType: CacheType

    /// The ``Source`` to which this result is related. This indicates where the `image` referenced by `self` is located.
    public let source: Source

    /// The original ``Source`` from which the retrieval task begins. It may differ from the ``source`` property.
    /// When an alternative source loading occurs, the ``source`` will represent the replacement loading target, while the
    /// ``originalSource`` will retain the initial ``source`` that initiated the image loading process.
    public let originalSource: Source
    
    /// Retrieves the data associated with this result.
    ///
    /// When this result is obtained from a network download (when `cacheType == .none`), calling this method returns 
    /// the downloaded data. If the result is from the cache, it serializes the image using the specified cache
    /// serializer from the loading options and returns the result.
    ///
    /// - Note: Retrieving this data can be a time-consuming operation, so it is advisable to store it if you need to 
    /// use it multiple times and avoid frequent calls to this method.
    public let data: @Sendable () -> Data?
    
    /// The network metrics collected during the download process.
    ///
    /// This property contains network performance metrics when the image was downloaded from the network
    /// (`cacheType == .none`). For cached images (`cacheType == .memory` or `.disk`), this will be `nil`.
    public let metrics: NetworkMetrics?
    
    /// Creates a RetrieveImageResult.
    ///
    /// - Parameters:
    ///   - image: The retrieved image.
    ///   - cacheType: The cache source type.
    ///   - source: The source of the image.
    ///   - originalSource: The original source that initiated the retrieval.
    ///   - data: A closure that provides the image data.
    ///   - metrics: The network metrics collected during download. Defaults to nil for cached images.
    public init(
        image: KFCrossPlatformImage,
        cacheType: CacheType,
        source: Source,
        originalSource: Source,
        data: @escaping @Sendable () -> Data?,
        metrics: NetworkMetrics? = nil
    ) {
        self.image = image
        self.cacheType = cacheType
        self.source = source
        self.originalSource = originalSource
        self.data = data
        self.metrics = metrics
    }
}

/// A structure that stores related information about a ``KingfisherError``. It provides contextual information
/// to facilitate the identification of the error.
public struct PropagationError: Sendable {

    /// The ``Source`` to which current `error` is bound.
    public let source: Source

    /// The actual error happens in framework.
    public let error: KingfisherError
}

/// The block type used for handling updates during the downloading task. 
///
/// The `newTask` parameter represents the updated task for the image loading process. It is `nil` if the image loading
/// doesn't involve a downloading process. When an image download is initiated, this value will contain the actual
/// ``DownloadTask`` instance, allowing you to retain it or cancel it later if necessary.
public typealias DownloadTaskUpdatedBlock = (@Sendable (_ newTask: DownloadTask?) -> Void)

/// The main manager class of Kingfisher. It connects the Kingfisher downloader and cache to offer a set of convenient 
/// methods for working with Kingfisher tasks.
///
/// You can utilize this class to retrieve an image via a specified URL from the web or cache.
public class KingfisherManager: @unchecked Sendable {

    private let propertyQueue = DispatchQueue(label: "com.onevcat.Kingfisher.KingfisherManagerPropertyQueue")
    
    /// Represents a shared manager used across Kingfisher.
    /// Use this instance for getting or storing images with Kingfisher.
    public static let shared = KingfisherManager()

    // Mark: Public Properties
    
    private var _cache: ImageCache
    
    /// The ``ImageCache`` utilized by this manager, which defaults to ``ImageCache/default``.
    ///
    /// If a cache is specified in ``KingfisherManager/defaultOptions`` or ``KingfisherOptionsInfoItem/targetCache(_:)``,
    /// those specified values will take precedence when Kingfisher attempts to retrieve or store images in the cache.
    public var cache: ImageCache {
        get { propertyQueue.sync { _cache } }
        set { propertyQueue.sync { _cache = newValue } }
    }
    
    private var _downloader: ImageDownloader
    
    /// The ``ImageDownloader`` utilized by this manager, which defaults to ``ImageDownloader/default``.
    ///
    /// If a downloader is specified in ``KingfisherManager/defaultOptions`` or ``KingfisherOptionsInfoItem/downloader(_:)``,
    /// those specified values will take precedence when Kingfisher attempts to download the image data from a remote
    /// server.
    public var downloader: ImageDownloader {
        get { propertyQueue.sync { _downloader } }
        set { propertyQueue.sync { _downloader = newValue } }
    }
    
    /// The default options used by the ``KingfisherManager`` instance.
    ///
    /// These options are utilized in Kingfisher manager-related methods, as well as all view extension methods.
    /// You can also pass additional options for each image task by providing an `options` parameter to Kingfisher's APIs.
    ///
    /// Per-image options will override the default ones if there is a conflict.
    public var defaultOptions = KingfisherOptionsInfo.empty
    
    // Use `defaultOptions` to overwrite the `downloader` and `cache`.
    var currentDefaultOptions: KingfisherOptionsInfo {
        return [.downloader(downloader), .targetCache(cache)] + defaultOptions
    }

    private let processingQueue: CallbackQueue

    private let originalProcessingCoalescer = OriginalImageProcessingCoalescer()
    
    private convenience init() {
        self.init(downloader: .default, cache: .default)
    }

    /// Creates an image setting manager with the specified downloader and cache.
    ///
    /// - Parameters:
    ///   - downloader: The image downloader used for image downloads.
    ///   - cache: The image cache that stores images in memory and on disk.
    ///
    public init(downloader: ImageDownloader, cache: ImageCache) {
        _downloader = downloader
        _cache = cache

        let processQueueName = "com.onevcat.Kingfisher.KingfisherManager.processQueue.\(UUID().uuidString)"
        processingQueue = .dispatch(DispatchQueue(label: processQueueName))
    }

    // MARK: - Getting Images

    /// Retrieves an image from a specified resource.
    ///
    /// - Parameters:
    ///   - resource: The ``Resource`` object defining data information, such as a key or URL.
    ///   - options: Options to use when creating the image.
    ///   - progressBlock: Called when the image download progress is updated. This block is invoked only if the response 
    ///   contains an `expectedContentLength` and always runs on the main queue.
    ///   - downloadTaskUpdated: Called when a new image download task is created for the current image retrieval. This
    ///   typically occurs when an alternative source is used to replace the original (failed) task. You can update your
    ///   reference to the ``DownloadTask`` if you want to manually invoke ``DownloadTask/cancel()`` on the new task.
    ///   - completionHandler: Called when the image retrieval and setting are completed. This completion handler is 
    ///   invoked from the `options.callbackQueue`. If not specified, the main queue is used.
    ///
    /// - Returns: A ``DownloadTask`` for a download, a provider load, an asynchronous cache check, or
    ///   reprocessing a cached original. A direct cache hit with a synchronous cache check returns `nil`.
    ///
    /// If you cancel the task while the processor runs on a cached original, the processor finishes, but
    /// Kingfisher discards the result and reports `KingfisherError.requestError(reason: .asyncTaskContextCancelled)`.
    ///
    @discardableResult
    public func retrieveImage(
        with resource: any Resource,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        downloadTaskUpdated: DownloadTaskUpdatedBlock? = nil,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        return retrieveImage(
            with: resource.convertToSource(),
            options: options,
            progressBlock: progressBlock,
            downloadTaskUpdated: downloadTaskUpdated,
            completionHandler: completionHandler
        )
    }

    /// Retrieves an image from a specified source.
    ///
    /// - Parameters:
    ///   - source: The ``Source`` object defining data information, such as a key or URL.
    ///   - options: Options to use when creating the image.
    ///   - progressBlock: Called when the image download progress is updated. This block is invoked only if the response
    ///   contains an `expectedContentLength` and always runs on the main queue.
    ///   - downloadTaskUpdated: Called when a new image download task is created for the current image retrieval. This
    ///   typically occurs when an alternative source is used to replace the original (failed) task. You can update your
    ///   reference to the ``DownloadTask`` if you want to manually invoke ``DownloadTask/cancel()`` on the new task.
    ///   - completionHandler: Called when the image retrieval and setting are completed. This completion handler is
    ///   invoked from the `options.callbackQueue`. If not specified, the main queue is used.
    ///
    /// - Returns: A ``DownloadTask`` for a download, a provider load, an asynchronous cache check, or
    ///   reprocessing a cached original. A direct cache hit with a synchronous cache check returns `nil`.
    ///
    /// If you cancel the task while the processor runs on a cached original, the processor finishes, but
    /// Kingfisher discards the result and reports `KingfisherError.requestError(reason: .asyncTaskContextCancelled)`.
    ///
    @discardableResult
    public func retrieveImage(
        with source: Source,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        downloadTaskUpdated: DownloadTaskUpdatedBlock? = nil,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        let options = currentDefaultOptions + (options ?? .empty)
        let info = KingfisherParsedOptionsInfo(options)
        return retrieveImage(
            with: source,
            options: info,
            progressBlock: progressBlock,
            downloadTaskUpdated: downloadTaskUpdated,
            completionHandler: completionHandler)
    }

    func retrieveImage(
        with source: Source,
        options: KingfisherParsedOptionsInfo,
        progressBlock: DownloadProgressBlock?,
        downloadTaskUpdated: DownloadTaskUpdatedBlock? = nil,
        progressiveImageSetter: ((KFCrossPlatformImage?) -> Void)? = nil,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        var info = options
        if let block = progressBlock {
            info.onDataReceived = (info.onDataReceived ?? []) + [ImageLoadingProgressSideEffect(block)]
        }
        return retrieveImage(
            with: source,
            options: info,
            downloadTaskUpdated: downloadTaskUpdated,
            progressiveImageSetter: progressiveImageSetter,
            completionHandler: completionHandler)
    }

    func retrieveImage(
        with source: Source,
        options: KingfisherParsedOptionsInfo,
        downloadTaskUpdated: DownloadTaskUpdatedBlock? = nil,
        progressiveImageSetter: ((KFCrossPlatformImage?) -> Void)? = nil,
        referenceTaskIdentifierChecker: (@Sendable () -> Bool)? = nil,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        var options = options
        let retryStrategy = options.retryStrategy

        // A progressive update decoded from earlier data can still be in flight when the retrieving finishes. The gate
        // closes before the completion handler is called, so such an update is dropped instead of replacing the final
        // image. This keeps the final image as long as it is set on the queue that runs the progressive setter (the
        // main queue). An update that has already passed the check can still finish after the gate closes.
        let progressiveGate = ProgressiveImageSetterGate()
        let completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?
            = options.progressiveJPEG == nil ? completionHandler : { @Sendable result in
                progressiveGate.close()
                completionHandler?(result)
            }

        let progressiveJPEG = options.progressiveJPEG
        if let provider = ImageProgressiveProvider(options: options, refresh: { image in
            guard progressiveGate.isOpen, let setter = progressiveImageSetter else {
                return
            }
            guard let strategy = progressiveJPEG?.onImageUpdated(image) else {
                setter(image)
                return
            }
            switch strategy {
            case .default: setter(image)
            case .keepCurrent: break
            case .replace(let newImage): setter(newImage)
            }
        }) {
            options.onDataReceived = (options.onDataReceived ?? []) + [provider]
        }
        if let checker = referenceTaskIdentifierChecker {
            options.onDataReceived?.forEach {
                $0.onShouldApply = checker
            }
            options.sourceTaskIdentifierChecker = checker
        }
        
        let retrievingContext = RetrievingContext(options: options, originalSource: source)

        @Sendable func startNewRetrieveTask(
            with source: Source,
            retryContext: RetryContext?,
            downloadTaskUpdated: DownloadTaskUpdatedBlock?
        ) {
            let reporter = DownloadTaskUpdatedReporter(downloadTaskUpdated)
            let updateGate = DownloadTaskUpdatedCallbackGate()
            let newTask = self.retrieveImage(
                with: source,
                context: retrievingContext,
                downloadTaskUpdated: { task in
                    reporter.report(task)
                },
                notifyStartedDownloadTask: true,
                completionHandler: updateGate.wrap { result in
                    handler(currentSource: source, retryContext: retryContext, result: result)
                }
            )
            reporter.report(newTask)
            updateGate.open(on: retrievingContext.options.callbackQueue)
        }

        @Sendable func failCurrentSource(_ source: Source, retryContext: RetryContext?, with error: KingfisherError) {
            // Skip alternative sources if the user cancelled it.
            guard !error.isTaskCancelled else {
                completionHandler?(.failure(error))
                return
            }
            // When low data mode constrained error, retry with the low data mode source instead of use alternative on fly.
            guard !error.isLowDataModeConstrained else {
                if let source = retrievingContext.takeLowDataModeSource() {
                    startNewRetrieveTask(with: source, retryContext: retryContext, downloadTaskUpdated: downloadTaskUpdated)
                } else {
                    // This should not happen.
                    completionHandler?(.failure(error))
                }
                return
            }
            if let nextSource = retrievingContext.popAlternativeSource() {
                retrievingContext.appendError(error, to: source)
                startNewRetrieveTask(with: nextSource, retryContext: retryContext, downloadTaskUpdated: downloadTaskUpdated)
            } else {
                // No other alternative source. Finish with error.
                if retrievingContext.propagationErrors.isEmpty {
                    completionHandler?(.failure(error))
                } else {
                    retrievingContext.appendError(error, to: source)
                    let finalError = KingfisherError.imageSettingError(
                        reason: .alternativeSourcesExhausted(retrievingContext.propagationErrors)
                    )
                    completionHandler?(.failure(finalError))
                }
            }
        }

        @Sendable func handler(
            currentSource: Source,
            retryContext: RetryContext?,
            result: (Result<RetrieveImageResult, KingfisherError>)
        ) -> Void {
            switch result {
            case .success:
                completionHandler?(result)
            case .failure(let error):
                // `ImageCache` reports stale disk retrieval as `.none` at its public
                // boundary. For manager-mediated loading paths, this checker preserves
                // the stale semantics and prevents retry / alternative-source / fallback
                // work for superseded requests.
                if retrievingContext.options.isSourceTaskStale {
                    completionHandler?(result)
                    return
                }
                if let retryStrategy = retryStrategy {
                    let context = retryContext?.increaseRetryCount(with: error) ?? RetryContext(source: source, error: error)
                    retryStrategy.retry(context: context) { decision in
                        switch decision {
                        case .retry(let userInfo):
                            context.userInfo = userInfo
                            startNewRetrieveTask(with: currentSource, retryContext: context, downloadTaskUpdated: downloadTaskUpdated)
                        case .stop:
                            failCurrentSource(currentSource, retryContext: context, with: error)
                        }
                    }
                } else {
                    failCurrentSource(currentSource, retryContext: retryContext, with: error)
                }
            }
        }

        return retrieveImage(
            with: source,
            context: retrievingContext,
            downloadTaskUpdated: downloadTaskUpdated)
        {
            result in
            handler(currentSource: source, retryContext: nil, result: result)
        }

    }
    
    private func retrieveImage(
        with source: Source,
        context: RetrievingContext<Source>,
        downloadTaskUpdated: DownloadTaskUpdatedBlock?,
        notifyStartedDownloadTask: Bool = false,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        let options = context.options
        if options.forceRefresh {
            return loadAndCacheImage(
                source: source,
                context: context,
                completionHandler: completionHandler,
                downloadTaskCreated: notifyStartedDownloadTask ? downloadTaskUpdated : nil)?.value

        }

        if options.asyncCacheTypeCheck {
            return retrieveImageAsyncCacheTypeCheck(
                source: source,
                context: context,
                downloadTaskUpdated: downloadTaskUpdated,
                completionHandler: completionHandler)
        }

        switch lookUpImageInCache(
            source: source,
            context: context,
            downloadTaskUpdated: downloadTaskUpdated,
            completionHandler: completionHandler)
        {
        case .found:
            return nil
        case .foundOriginal(let reprocessingTask):
            return reprocessingTask
        case .notFound:
            break
        }

        if options.onlyFromCache {
            let error = KingfisherError.cacheError(reason: .imageNotExisting(key: source.cacheKey))
            options.callbackQueue.execute {
                completionHandler?(.failure(error))
            }
            return nil
        }

        return loadAndCacheImage(
            source: source,
            context: context,
            completionHandler: completionHandler,
            downloadTaskCreated: notifyStartedDownloadTask ? downloadTaskUpdated : nil)?.value
    }

    /// Opt-in async cache-type probe path.
    ///
    /// Allocates a `DownloadTask` shell and returns it synchronously. The cache existence probe runs through
    /// ``ImageCache/imageCachedTypeAsync(forKey:processorIdentifier:forcedExtension:callbackQueue:completionHandler:)``
    /// so the caller thread never performs a `stat` syscall. On cache miss, the resulting network task is linked onto
    /// the shell via ``DownloadTask/linkToTask(_:)``.
    private func retrieveImageAsyncCacheTypeCheck(
        source: Source,
        context: RetrievingContext<Source>,
        downloadTaskUpdated: DownloadTaskUpdatedBlock?,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> DownloadTask?
    {
        let options = context.options
        let shell = DownloadTask()

        @Sendable func proceedToDownload() {
            if options.onlyFromCache {
                let error = KingfisherError.cacheError(reason: .imageNotExisting(key: source.cacheKey))
                options.callbackQueue.execute { completionHandler?(.failure(error)) }
                return
            }
            if options.isSourceTaskStale {
                let error = KingfisherError.cacheError(reason: .imageNotExisting(key: source.cacheKey))
                options.callbackQueue.execute { completionHandler?(.failure(error)) }
                return
            }
            _ = self.loadAndCacheImage(
                source: source,
                context: context,
                completionHandler: completionHandler,
                downloadTaskCreated: { task in shell.linkToTask(task) })
        }

        retrieveImageFromCacheAsync(
            source: source,
            context: context,
            isCancelled: { shell.isCancelled },
            fallbackDownloadTaskCreated: { task in
                shell.linkToTask(task)
                // For non-shell fallback downloads started from original-cache fallback paths,
                // surface the real task to the caller. The shell is still the primary handle.
                downloadTaskUpdated?(task)
            },
            completionHandler: completionHandler,
            onCacheMiss: proceedToDownload)

        return shell
    }

    /// Drives an ``ImageDataProvider`` load inside a `Task` so that cancelling the
    /// returned task cooperatively cancels both the provider's `data()` call and the
    /// subsequent processing step.
    ///
    /// - Returns: The `Task` driving the load, or `nil` when no completion handler is
    ///   supplied (in which case no work is started).
    @discardableResult
    func provideImage(
        provider: any ImageDataProvider,
        options: KingfisherParsedOptionsInfo,
        completionHandler: (@Sendable (Result<ImageLoadingResult, KingfisherError>) -> Void)?
    ) -> Task<Void, Never>? {
        guard let completionHandler else { return nil }
        let defaultProcessingQueue = processingQueue
        return Task {
            @Sendable func deliverCancelled() {
                options.callbackQueue.execute {
                    completionHandler(.failure(
                        KingfisherError.requestError(reason: .dataProviderCancelled(provider: provider))
                    ))
                }
            }

            let data: Data
            do {
                data = try await provider.data()
            } catch is CancellationError {
                deliverCancelled()
                return
            } catch {
                if Task.isCancelled {
                    deliverCancelled()
                } else {
                    options.callbackQueue.execute {
                        completionHandler(.failure(
                            KingfisherError.imageSettingError(
                                reason: .dataProviderError(provider: provider, error: error))
                        ))
                    }
                }
                return
            }

            if Task.isCancelled {
                deliverCancelled()
                return
            }

            let processor = options.processor
            let processingItem = ImageProcessItem.data(data)
            let processingQueue = options.processingQueue ?? defaultProcessingQueue
            let image: KFCrossPlatformImage? = await withCheckedContinuation { continuation in
                processingQueue.execute {
                    continuation.resume(returning: processor.process(item: processingItem, options: options))
                }
            }

            if Task.isCancelled {
                deliverCancelled()
                return
            }

            guard let image else {
                options.callbackQueue.execute {
                    completionHandler(.failure(
                        KingfisherError.processorError(
                            reason: .processingFailed(processor: processor, item: processingItem))
                    ))
                }
                return
            }

            options.callbackQueue.execute {
                completionHandler(.success(ImageLoadingResult(image: image, url: nil, originalData: data)))
            }
        }
    }

    private func cacheImage(
        source: Source,
        options: KingfisherParsedOptionsInfo,
        context: RetrievingContext<Source>,
        result: Result<ImageLoadingResult, KingfisherError>,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?
    )
    {
        switch result {
        case .success(let value):
            let needToCacheOriginalImage = options.cacheOriginalImage &&
                                           options.processor != DefaultImageProcessor.default

            // Honor the response's `Cache-Control` header when asked to. `no-store` skips the cache
            // entirely; `max-age` caps the expiration of both cache layers for this image only. This
            // has to be resolved before the coordinator is created: it is initialized with the
            // effective set of cache operations, so a response that stores nothing must already have
            // disabled the original-image store.
            let targetCache = options.targetCache ?? self.cache
            let originalCache = options.originalCache ?? targetCache
            var storeOptions = options
            var originalDiskExpiration = options.diskCacheExpiration
            // `no-store`, or a `max-age` budget that is already used up: nothing is stored, and the
            // entries this request would have written are removed instead, so a copy cached under an
            // earlier response is not served anymore.
            var storesNothing = false
            if options.respectCacheControl, let response = value.response {
                switch response.cacheControlPolicy {
                case .noStore:
                    // Matching the directive's RFC 9111 semantics.
                    storesNothing = true
                case .maxAge(let seconds):
                    // Count the time the response already spent in downstream caches against the
                    // budget, then treat it as an upper bound: a server should not make the app cache
                    // longer than the app wants.
                    let budget = max(0, seconds - response.responseAge)
                    if budget == 0 {
                        storesNothing = true
                    } else {
                        // A fixed deadline for the memory entry, at the smaller of the two lifetimes: a
                        // sliding expiration would be extended on every access and could outlive the
                        // budget.
                        let memoryExpiration = options.memoryCacheExpiration
                            ?? targetCache.memoryStorage.config.expiration
                        if !memoryExpiration.isExpired {
                            let lifetime = min(budget, memoryExpiration.timeInterval)
                            storeOptions.memoryCacheExpiration = .date(ExpirationClock.now.addingTimeInterval(lifetime))
                        }
                        // The disk expiration still slides on access; opt out with
                        // `.diskCacheAccessExtendingExpiration(.none)`. The target and the original cache
                        // can be configured differently, so each one is capped against its own
                        // configuration.
                        func cappedDiskExpiration(for cache: ImageCache) -> StorageExpiration? {
                            let expiration = options.diskCacheExpiration ?? cache.diskStorage.config.expiration
                            return budget < expiration.timeInterval ? .seconds(budget) : options.diskCacheExpiration
                        }
                        storeOptions.diskCacheExpiration = cappedDiskExpiration(for: targetCache)
                        originalDiskExpiration = cappedDiskExpiration(for: originalCache)
                    }
                case nil:
                    break
                }
            }
            let coordinator = CacheCallbackCoordinator(
                shouldWaitForCache: options.waitForCache,
                shouldCacheOriginal: needToCacheOriginalImage && !storesNothing)
            let result = RetrieveImageResult(
                image: options.imageModifier?.modify(value.image) ?? value.image,
                cacheType: .none,
                source: source,
                originalSource: context.originalSource,
                data: { value.originalData },
                metrics: value.metrics
            )

            if storesNothing {
                // The removal reports through the coordinator like a store does, so `waitForCache` also
                // waits for it.
                targetCache.removeImage(
                    forKey: source.cacheKey,
                    processorIdentifier: options.cacheProcessorIdentifier,
                    forcedExtension: options.forcedExtension,
                    callbackQueue: options.callbackQueue)
                {
                    guard needToCacheOriginalImage else {
                        coordinator.apply(.cachingImage) {
                            completionHandler?(.success(result))
                        }
                        return
                    }
                    originalCache.removeImage(
                        forKey: source.cacheKey,
                        processorIdentifier: options.cacheProcessorIdentifier(for: DefaultImageProcessor.default.identifier),
                        forcedExtension: options.forcedExtension,
                        callbackQueue: options.callbackQueue)
                    {
                        coordinator.apply(.cachingImage) {
                            completionHandler?(.success(result))
                        }
                    }
                }
            } else {
                // Add image to cache.
                targetCache.store(
                    value.image,
                    original: value.originalData,
                    forKey: source.cacheKey,
                    options: storeOptions,
                    toDisk: !options.cacheMemoryOnly)
                {
                    _ in
                    coordinator.apply(.cachingImage) {
                        completionHandler?(.success(result))
                    }
                }

                // Add original image to cache if necessary.
                if needToCacheOriginalImage {
                    originalCache.storeToDisk(
                        value.originalData,
                        forKey: source.cacheKey,
                        processorIdentifier: options.cacheProcessorIdentifier(for: DefaultImageProcessor.default.identifier),
                        forcedExtension: options.forcedExtension,
                        expiration: originalDiskExpiration,
                        writeOptions: options.diskStoreWriteOptions,
                        callbackQueue: options.callbackQueue)
                    {
                        _ in
                        coordinator.apply(.cachingOriginalImage) {
                            completionHandler?(.success(result))
                        }
                    }
                }
            }

            coordinator.apply(.cacheInitiated) {
                completionHandler?(.success(result))
            }

        case .failure(let error):
            completionHandler?(.failure(error))
        }
    }

    @discardableResult
    func loadAndCacheImage(
        source: Source,
        context: RetrievingContext<Source>,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?,
        downloadTaskCreated: (@Sendable (DownloadTask) -> Void)? = nil
    ) -> DownloadTask.WrappedTask?
    {
        let options = context.options
        @Sendable func _cacheImage(_ result: Result<ImageLoadingResult, KingfisherError>) {
            cacheImage(
                source: source,
                options: options,
                context: context,
                result: result,
                completionHandler: completionHandler
            )
        }

        switch source {
        case .network(let resource):
            let downloader = options.downloader ?? self.downloader
            let taskCreatedReporter = DownloadTaskCreatedReporter(downloadTaskCreated)
            let downloadOptions = options.appendingDownloadTaskStartedHandler { task in
                taskCreatedReporter.report(task)
            }
            let task = downloader.downloadImage(
                with: resource.downloadURL, options: downloadOptions, completionHandler: _cacheImage
            )
            taskCreatedReporter.report(task)

            // An async request modifier prepares the request later, so the download task is linked to its session
            // task only after this method returns. Return the task anyway, so that the caller can cancel the load.
            // In other cases, a task that is not initialized now never starts (for example, the modifier returned
            // `nil`).
            let isPreparingRequest = options.requestModifier.map { !($0 is any ImageDownloadRequestModifier) } ?? false
            if task.isInitialized || isPreparingRequest {
                return .download(task)
            } else {
                return nil
            }

        case .provider(let provider):
            guard let task = provideImage(provider: provider, options: options, completionHandler: _cacheImage) else {
                return .dataProviding(nil)
            }
            let downloadTask = DownloadTask(providerTask: task)
            downloadTaskCreated?(downloadTask)
            return .dataProviding(downloadTask)
        }
    }
    
    /// Retrieves an image from either memory or disk cache.
    ///
    /// - Parameters:
    ///   - source: The target source from which to retrieve the image.
    ///   - context: The retrieving context of the current task. Its `options` decide how the cache is searched, and
    ///   its `originalSource` is used when reporting the result.
    ///   - downloadTaskUpdated: Called with the optional task returned by fallback loading when an expected
    ///   original cache hit cannot serve the image. Fallback loading may download the image or load it from
    ///   a data provider. It is not called when the cache serves the image.
    ///   - completionHandler: Called when the image retrieval is complete, either with a successful
    ///   ``RetrieveImageResult`` or an error.
    ///
    /// - Returns: `true` if the requested image or the original image before processing exists in the cache. Otherwise, this method returns `false`.
    ///
    /// - Note: Image retrieval can occur in either the memory cache or the disk cache. The
    /// ``KingfisherOptionsInfoItem/processor(_:)`` option in the context's `options` is considered when searching the
    /// cache. If no processed image is found, Kingfisher attempts to determine whether an original version of the
    /// image exists. If an original exists, Kingfisher retrieves it from the cache and processes it. Subsequently, the
    /// processed image is stored back in the cache for future use.
    ///
    func retrieveImageFromCache(
        source: Source,
        context: RetrievingContext<Source>,
        downloadTaskUpdated: DownloadTaskUpdatedBlock?,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> Bool
    {
        switch lookUpImageInCache(
            source: source,
            context: context,
            downloadTaskUpdated: downloadTaskUpdated,
            completionHandler: completionHandler)
        {
        case .found, .foundOriginal:
            return true
        case .notFound:
            return false
        }
    }

    /// The result of looking up an image in the cache in
    /// ``lookUpImageInCache(source:context:downloadTaskUpdated:completionHandler:)``.
    private enum CacheLookupResult {
        /// Neither the processed image nor its original is cached.
        case notFound
        /// The processed image is cached and is being delivered.
        case found
        /// Only the original image is cached. It is being processed again, and the task can cancel that.
        case foundOriginal(DownloadTask)
    }

    private func lookUpImageInCache(
        source: Source,
        context: RetrievingContext<Source>,
        downloadTaskUpdated: DownloadTaskUpdatedBlock?,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?) -> CacheLookupResult
    {
        let options = context.options
        // 1. Check whether the image was already in target cache. If so, just get it.
        let targetCache = options.targetCache ?? cache
        let key = source.cacheKey
        let targetImageCached = targetCache.imageCachedType(
            forKey: key,
            processorIdentifier: options.cacheProcessorIdentifier,
            forcedExtension: options.forcedExtension
        )

        let validCache = targetImageCached.cached &&
            (options.fromMemoryCacheOrRefresh == false || targetImageCached == .memory)
        if validCache {
            deliverTargetCacheHit(
                targetCache: targetCache,
                key: key,
                source: source,
                context: context,
                options: options,
                completionHandler: completionHandler)
            return .found
        }

        // 2. Check whether the original image exists. If so, get it, process it, save to storage and return.
        let originalCache = options.originalCache ?? targetCache
        // No need to store the same file in the same cache again.
        if originalCache === targetCache && options.processor == DefaultImageProcessor.default {
            return .notFound
        }

        // Check whether the unprocessed image existing or not.
        let originalImageCacheType = originalCache.imageCachedType(
            forKey: key,
            processorIdentifier: options.cacheProcessorIdentifier(for: DefaultImageProcessor.default.identifier),
            forcedExtension: options.forcedExtension
        )
        let canAcceptDiskCache = !options.fromMemoryCacheOrRefresh

        let canUseOriginalImageCache =
            (canAcceptDiskCache && originalImageCacheType.cached) ||
            (!canAcceptDiskCache && originalImageCacheType == .memory)

        if canUseOriginalImageCache {
            // Processing the original image has no task of its own, so this one lets the caller cancel it.
            let reprocessingTask = DownloadTask()
            deliverOriginalCacheHit(
                originalCache: originalCache,
                targetCache: targetCache,
                key: key,
                source: source,
                context: context,
                options: options,
                isCancelled: { reprocessingTask.isCancelled },
                fallbackToDownload: { [weak self] in
                    guard let self else { return }
                    // Report the fallback task before an inline failure can start an alternative source.
                    let updateGate = DownloadTaskUpdatedCallbackGate()
                    let completionHandler = updateGate.wrap(completionHandler)
                    let task = self.loadAndCacheImage(
                        source: source,
                        context: context,
                        completionHandler: completionHandler)
                    if let downloadTask = task?.value {
                        reprocessingTask.linkToTask(downloadTask)
                    }
                    downloadTaskUpdated?(task?.value)
                    updateGate.open(on: options.callbackQueue)
                },
                completionHandler: completionHandler)
            return .foundOriginal(reprocessingTask)
        }

        return .notFound
    }

    /// Async counterpart of ``retrieveImageFromCache(source:context:downloadTaskUpdated:completionHandler:)`` used
    /// exclusively by the opt-in ``KingfisherOptionsInfoItem/asyncCacheTypeCheck`` path.
    ///
    /// Performs cache existence probes on the cache's I/O queue and invokes:
    /// - ``completionHandler`` when the cache ultimately serves the image (memory hit or disk retrieval),
    /// - ``onCacheMiss`` when neither the target nor the original cache can serve the request,
    /// - ``onOriginalCacheFallbackDownload`` when a suspected original-cache hit turned out to be missing and a
    ///   download was issued as a fallback; the caller uses this to link the real task onto its shell.
    private func retrieveImageFromCacheAsync(
        source: Source,
        context: RetrievingContext<Source>,
        isCancelled: @escaping @Sendable () -> Bool,
        fallbackDownloadTaskCreated: @escaping @Sendable (DownloadTask) -> Void,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?,
        onCacheMiss: @escaping @Sendable () -> Void)
    {
        let options = context.options
        let targetCache = options.targetCache ?? cache
        let key = source.cacheKey

        targetCache.imageCachedTypeAsync(
            forKey: key,
            processorIdentifier: options.cacheProcessorIdentifier,
            forcedExtension: options.forcedExtension,
            callbackQueue: .untouch
        ) { [weak self] targetImageCached in
            guard let self else { return }

            let validCache = targetImageCached.cached &&
                (options.fromMemoryCacheOrRefresh == false || targetImageCached == .memory)
            if validCache {
                self.deliverTargetCacheHit(
                    targetCache: targetCache,
                    key: key,
                    source: source,
                    context: context,
                    options: options,
                    completionHandler: completionHandler)
                return
            }

            let originalCache = options.originalCache ?? targetCache
            if originalCache === targetCache && options.processor == DefaultImageProcessor.default {
                onCacheMiss()
                return
            }

            originalCache.imageCachedTypeAsync(
                forKey: key,
                processorIdentifier: options.cacheProcessorIdentifier(for: DefaultImageProcessor.default.identifier),
                forcedExtension: options.forcedExtension,
                callbackQueue: .untouch
            ) { [self] originalImageCacheType in
                let canAcceptDiskCache = !options.fromMemoryCacheOrRefresh
                let canUseOriginalImageCache =
                    (canAcceptDiskCache && originalImageCacheType.cached) ||
                    (!canAcceptDiskCache && originalImageCacheType == .memory)

                if canUseOriginalImageCache {
                    self.deliverOriginalCacheHit(
                        originalCache: originalCache,
                        targetCache: targetCache,
                        key: key,
                        source: source,
                        context: context,
                        options: options,
                        isCancelled: isCancelled,
                        fallbackToDownload: { [weak self] in
                            guard let self else { return }
                            let updateGate = DownloadTaskUpdatedCallbackGate()
                            _ = self.loadAndCacheImage(
                                source: source,
                                context: context,
                                completionHandler: updateGate.wrap(completionHandler),
                                downloadTaskCreated: fallbackDownloadTaskCreated)
                            updateGate.open(on: options.callbackQueue)
                        },
                        completionHandler: completionHandler)
                } else {
                    onCacheMiss()
                }
            }
        }
    }

    /// Returns the result for an image in the target memory cache, when it can be delivered at once.
    ///
    /// It follows the rules of the target cache hit in `deliverTargetCacheHit`, but never processes an image. It
    /// returns `nil` when the normal retrieving flow is necessary: on a cache miss, when `forceRefresh` is set, when
    /// the cached image must be processed again before it is delivered, or when the target cache is a subclass.
    func retrieveImageInMemoryCacheSynchronously(
        with source: Source,
        options: KingfisherParsedOptionsInfo
    ) -> RetrieveImageResult?
    {
        guard !options.forceRefresh, !options.cacheSerializer.originalDataUsed else {
            return nil
        }
        let targetCache = options.targetCache ?? cache
        // Preserve custom cache retrieval overrides. The normal flow calls them.
        guard type(of: targetCache) == ImageCache.self,
              var image = targetCache.retrieveImageInMemoryCache(forKey: source.cacheKey, options: options)
        else {
            return nil
        }
        // An animated image created with other options must be created again.
        // https://github.com/onevcat/Kingfisher/issues/1923
        if image.kf.imageFrameCount != nil && image.kf.imageFrameCount != 1,
           options.imageCreatingOptions != image.kf.imageCreatingOptions
        {
            return nil
        }
        if let modifier = options.imageModifier {
            image = modifier.modify(image)
        }
        return RetrieveImageResult(
            image: image,
            cacheType: .memory,
            source: source,
            originalSource: source,
            data: { [image] in options.cacheSerializer.data(with: image, original: nil) }
        )
    }

    private func deliverTargetCacheHit(
        targetCache: ImageCache,
        key: String,
        source: Source,
        context: RetrievingContext<Source>,
        options: KingfisherParsedOptionsInfo,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?)
    {
        targetCache.retrieveImage(forKey: key, options: options) { result in
            guard let completionHandler = completionHandler else { return }

            // An animated image created with other options must be created again.
            // https://github.com/onevcat/Kingfisher/issues/1923
            @Sendable func animatedDataToRecreate(_ image: KFCrossPlatformImage) -> Data? {
                guard image.kf.imageFrameCount != nil, image.kf.imageFrameCount != 1,
                      options.imageCreatingOptions != image.kf.imageCreatingOptions
                else {
                    return nil
                }
                return image.kf.animatedImageData
            }

            // TODO: Optimize it when we can use async across all the project.
            @Sendable func modifyImageAndCallback(_ inputImage: KFCrossPlatformImage) {
                var image = inputImage
                if let modifier = options.imageModifier {
                    image = modifier.modify(image)
                }
                let value = result.map {
                    RetrieveImageResult(
                        image: image,
                        cacheType: $0.cacheType,
                        source: source,
                        originalSource: context.originalSource,
                        data: { [image] in options.cacheSerializer.data(with: image, original: nil) }
                    )
                }
                completionHandler(value)
            }

            result.match { cacheResult in
                options.callbackQueue.execute {
                    guard let image = cacheResult.image else {
                        completionHandler(.failure(KingfisherError.cacheError(reason: .imageNotExisting(key: key))))
                        return
                    }

                    let processesAgain = options.cacheSerializer.originalDataUsed
                    guard processesAgain || animatedDataToRecreate(image) != nil else {
                        modifyImageAndCallback(image)
                        return
                    }

                    // Processing an image, or creating an animated image again, can decode many frames. Do not do
                    // that on the callback queue.
                    let processor = options.processor
                    (options.processingQueue ?? self.processingQueue).execute {
                        var image = image
                        if processesAgain {
                            let item = ImageProcessItem.image(image)
                            guard let processedImage = processor.process(item: item, options: options) else {
                                let error = KingfisherError.processorError(
                                    reason: .processingFailed(processor: processor, item: item))
                                options.callbackQueue.execute { completionHandler(.failure(error)) }
                                return
                            }
                            image = processedImage
                        }
                        if let data = animatedDataToRecreate(image) {
                            image = processor.process(item: .data(data), options: options) ?? .init()
                        }
                        options.callbackQueue.execute { [image] in
                            modifyImageAndCallback(image)
                        }
                    }
                }
            } onFailure: { error in
                options.callbackQueue.execute {
                    completionHandler(.failure(error))
                }
            }
        }
    }

    private func deliverOriginalCacheHit(
        originalCache: ImageCache,
        targetCache: ImageCache,
        key: String,
        source: Source,
        context: RetrievingContext<Source>,
        options: KingfisherParsedOptionsInfo,
        isCancelled: @escaping @Sendable () -> Bool,
        fallbackToDownload: @escaping @Sendable () -> Void,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)?)
    {
        let processingQueue = options.processingQueue ?? self.processingQueue

        let complete: @Sendable (Result<(image: KFCrossPlatformImage?, cacheType: CacheType), KingfisherError>) -> Void = { result in
            // The processing itself cannot be interrupted, so a cancellation is reported once it ends. This is
            // checked before the result is looked at, so a processor that fails after `cancel()` is still reported
            // as a cancellation and does not move on to an alternative source or a retry.
            if isCancelled() {
                let error = KingfisherError.requestError(reason: .asyncTaskContextCancelled)
                options.callbackQueue.execute { completionHandler?(.failure(error)) }
                return
            }

            result.match(
                onSuccess: { payload in
                    let (processedImage, cacheType) = payload
                    if processedImage != nil, options.isSourceTaskStale {
                        let error = KingfisherError.cacheError(reason: .imageNotExisting(key: key))
                        options.callbackQueue.execute { completionHandler?(.failure(error)) }
                        return
                    }

                    guard let processedImage = processedImage else {
                        // If the task is stale, report error instead of downloading.
                        if options.isSourceTaskStale {
                            let error = KingfisherError.cacheError(reason: .imageNotExisting(key: key))
                            options.callbackQueue.execute { completionHandler?(.failure(error)) }
                            return
                        }

                        // The original cache type check is not a strong guarantee. When it happens, treat it as a cache miss.
                        // In this case, fall back to download or provider loading.
                        if options.onlyFromCache {
                            let error = KingfisherError.cacheError(reason: .imageNotExisting(key: key))
                            options.callbackQueue.execute { completionHandler?(.failure(error)) }
                        } else {
                            fallbackToDownload()
                        }
                        return
                    }

                    var cacheOptions = options
                    cacheOptions.callbackQueue = .untouch

                    let coordinator = CacheCallbackCoordinator(
                        shouldWaitForCache: options.waitForCache, shouldCacheOriginal: false)

                    let image = options.imageModifier?.modify(processedImage) ?? processedImage
                    let result = RetrieveImageResult(
                        image: image,
                        cacheType: cacheType,
                        source: source,
                        originalSource: context.originalSource,
                        data: { options.cacheSerializer.data(with: processedImage, original: nil) }
                    )

                    targetCache.store(
                        processedImage,
                        forKey: key,
                        options: cacheOptions,
                        toDisk: !options.cacheMemoryOnly)
                    {
                        _ in
                        coordinator.apply(.cachingImage) {
                            options.callbackQueue.execute { completionHandler?(.success(result)) }
                        }
                    }

                    coordinator.apply(.cacheInitiated) {
                        options.callbackQueue.execute { completionHandler?(.success(result)) }
                    }
                },
                onFailure: { error in
                    options.callbackQueue.execute { completionHandler?(.failure(error)) }
                }
            )
        }

        // Only the disk read and the processor run over its bytes are shared. Background decoding, the
        // deserializing fallback, the image modifier and the cache store all use this request's own options.
        let deliver: @Sendable (Result<SharedOriginalImage, KingfisherError>) -> Void = { shared in
            switch shared {
            case .failure(let error):
                complete(.failure(error))

            case .success(.none):
                complete(.success((nil, CacheType.none)))

            case .success(.processed(let image, let cacheType)):
                guard options.backgroundDecode else {
                    complete(.success((image, cacheType)))
                    return
                }
                processingQueue.execute { complete(.success((image.kf.decoded, cacheType))) }

            case .success(.unprocessedData(let data, let cacheType)):
                processingQueue.execute {
                    guard let image = options.cacheSerializer.image(with: data, options: options) else {
                        complete(.success((nil, CacheType.none)))
                        return
                    }
                    let processed = Self.process(.image(image), with: options.processor, options: options)
                    guard options.backgroundDecode else {
                        complete(processed.map { ($0, cacheType) })
                        return
                    }
                    complete(processed.map { ($0?.kf.decoded, cacheType) })
                }
            }
        }

        // Preserve custom cache retrieval overrides and serializers that must deserialize their own bytes.
        guard type(of: originalCache) == ImageCache.self,
              options.cacheSerializer.producesDecodableImageData,
              !options.fromMemoryCacheOrRefresh
        else {
            loadOriginalImage(from: originalCache, key: key, options: options, completionHandler: deliver)
            return
        }

        // Sharing must not make a synchronous request or a custom queue wait for another request's scheduler.
        if options.loadDiskFileSynchronously || options.processingQueue != nil {
            processOriginal(in: originalCache, key: key, options: options, identity: nil, completionHandler: deliver)
            return
        }

        let identity = OriginalProcessingIdentity(cache: originalCache, key: key, options: options)

        // An identical read and process is already running. It reports to every joiner when it lands.
        guard originalProcessingCoalescer.join(
            identity,
            isCurrent: options.sourceTaskIdentifierChecker,
            completion: deliver
        ) else { return }

        processOriginal(in: originalCache, key: key, options: options, identity: identity) {
            [coalescer = originalProcessingCoalescer] result in
            coalescer.finish(identity, result: result)
        }
    }

    // The route for a serializer that only it can read: the original is deserialized before the processor sees it.
    private func loadOriginalImage(
        from originalCache: ImageCache,
        key: String,
        options: KingfisherParsedOptionsInfo,
        completionHandler: @escaping @Sendable (Result<SharedOriginalImage, KingfisherError>) -> Void)
    {
        var optionsWithoutProcessor = options
        optionsWithoutProcessor.processor = DefaultImageProcessor.default
        // The original is discarded once the processor has run. Decoding is applied to the delivered image.
        optionsWithoutProcessor.backgroundDecode = false

        let processor = options.processor
        let processingQueue = options.processingQueue ?? self.processingQueue

        originalCache.retrieveImage(forKey: key, options: optionsWithoutProcessor) { result in
            result.match(
                onSuccess: { cacheResult in
                    guard let image = cacheResult.image else {
                        completionHandler(.success(.none))
                        return
                    }
                    processingQueue.execute {
                        completionHandler(
                            Self.process(.image(image), with: processor, options: options)
                                .map { $0.map { SharedOriginalImage.processed($0, cacheResult.cacheType) } ?? .none }
                        )
                    }
                },
                onFailure: { completionHandler(.failure($0)) }
            )
        }
    }

    // The original is passed to the processor as data whenever it is still on disk. Deserializing it first costs
    // a full size decode, which a data based processor such as `DownsamplingImageProcessor` then re-encodes to
    // get back to the data it wanted. Reading the data also keeps a large original out of the memory cache.
    private func processOriginal(
        in originalCache: ImageCache,
        key: String,
        options: KingfisherParsedOptionsInfo,
        identity: OriginalProcessingIdentity?,
        completionHandler: @escaping @Sendable (Result<SharedOriginalImage, KingfisherError>) -> Void)
    {
        // The original is stored without a processor. A shared read stays current while any participant
        // needs it; an independent read keeps its own staleness check.
        let optionsWithoutProcessor: KingfisherParsedOptionsInfo = {
            var copy = options
            copy.processor = DefaultImageProcessor.default
            if let identity {
                copy.sourceTaskIdentifierChecker = { [coalescer = originalProcessingCoalescer] in
                    coalescer.anyCurrent(identity)
                }
            }
            return copy
        }()

        let processor = options.processor
        let processingQueue = options.processingQueue ?? self.processingQueue
        let coalescer = originalProcessingCoalescer
        let waitingAtStart = identity.map { coalescer.participantCount($0) } ?? 0

        // A memory hit is already decoded, so there is nothing for the data route to save.
        if let image = originalCache.retrieveImageInMemoryCache(forKey: key, options: optionsWithoutProcessor) {
            processingQueue.execute {
                completionHandler(
                    Self.process(.image(image), with: processor, options: options)
                        .map { $0.map { SharedOriginalImage.processed($0, .memory) } ?? .none }
                )
            }
            return
        }

        originalCache.retrieveDataInDiskCache(
            forKey: key,
            options: optionsWithoutProcessor,
            callbackQueue: .mainCurrentOrAsync)
        {
            [weak self] result in
            switch result {
            case .success(.data(let data)):
                processingQueue.execute {
                    // A processor is free to accept an image but not data. Reporting the bytes lets each
                    // request deserialize them with its own serializer instead of sharing one result.
                    guard let image = processor.process(item: .data(data), options: options) else {
                        completionHandler(.success(.unprocessedData(data, .disk)))
                        return
                    }
                    completionHandler(.success(.processed(image, .disk)))
                }

            case .success(.stale):
                // The read was abandoned for the requests waiting on it at the staleness check, and that verdict
                // reaches here after a queue hop. Anyone who joined since performed no read, so the read happens
                // again for them. A retry needs a newly joined request, and a request joins once.
                guard let self, let identity,
                      coalescer.participantCount(identity) > waitingAtStart,
                      coalescer.anyCurrent(identity)
                else {
                    completionHandler(.success(.none))
                    return
                }
                self.processOriginal(
                    in: originalCache,
                    key: key,
                    options: options,
                    identity: identity,
                    completionHandler: completionHandler
                )

            case .success(.notFound):
                completionHandler(.success(.none))
            case .failure(let error):
                completionHandler(.failure(error))
            }
        }
    }

    private static func process(
        _ item: ImageProcessItem,
        with processor: any ImageProcessor,
        options: KingfisherParsedOptionsInfo) -> Result<KFCrossPlatformImage?, KingfisherError>
    {
        guard let processedImage = processor.process(item: item, options: options) else {
            return .failure(
                KingfisherError.processorError(reason: .processingFailed(processor: processor, item: item))
            )
        }
        return .success(processedImage)
    }
}

// Concurrency
extension KingfisherManager {
    
    /// Retrieves an image from a specified resource.
    ///
    /// - Parameters:
    ///   - resource: The ``Resource`` object defining data information, such as a key or URL.
    ///   - options: Options to use when creating the image.
    ///   - progressBlock: Called when the image download progress is updated. This block is invoked only if the response
    ///   contains an `expectedContentLength` and always runs on the main queue.
    ///
    /// - Returns: The ``RetrieveImageResult`` containing the retrieved image object and cache type.
    /// - Throws: A ``KingfisherError`` if any issue occurred during the image retrieving progress.
    ///
    /// - Note: If you cancel the Swift `Task` while the processor runs on a cached original, the processor
    ///   finishes, but Kingfisher discards the result and throws
    ///   `KingfisherError.requestError(reason: .asyncTaskContextCancelled)`.
    ///
    public func retrieveImage(
        with resource: any Resource,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil
    ) async throws -> RetrieveImageResult
    {
        try await retrieveImage(
            with: resource.convertToSource(),
            options: options,
            progressBlock: progressBlock
        )
    }
    
    /// Retrieves an image from a specified source.
    ///
    /// - Parameters:
    ///   - source: The ``Source`` object defining data information, such as a key or URL.
    ///   - options: Options to use when creating the image.
    ///   - progressBlock: Called when the image download progress is updated. This block is invoked only if the response
    ///   contains an `expectedContentLength` and always runs on the main queue.
    ///
    /// - Returns: The ``RetrieveImageResult`` containing the retrieved image object and cache type.
    /// - Throws: A ``KingfisherError`` if any issue occurred during the image retrieving progress.
    ///
    /// - Note: If you cancel the Swift `Task` while the processor runs on a cached original, the processor
    ///   finishes, but Kingfisher discards the result and throws
    ///   `KingfisherError.requestError(reason: .asyncTaskContextCancelled)`.
    ///
    public func retrieveImage(
        with source: Source,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil
    ) async throws -> RetrieveImageResult
    {
        let options = currentDefaultOptions + (options ?? .empty)
        let info = KingfisherParsedOptionsInfo(options)
        return try await retrieveImage(
            with: source,
            options: info,
            progressBlock: progressBlock
        )
    }
    
    func retrieveImage(
        with source: Source,
        options: KingfisherParsedOptionsInfo,
        progressBlock: DownloadProgressBlock? = nil
    ) async throws -> RetrieveImageResult
    {
        var info = options
        if let block = progressBlock {
            info.onDataReceived = (info.onDataReceived ?? []) + [ImageLoadingProgressSideEffect(block)]
        }
        return try await retrieveImage(
            with: source,
            options: info,
            progressiveImageSetter: nil
        )
    }
    
    func retrieveImage(
        with source: Source,
        options: KingfisherParsedOptionsInfo,
        progressiveImageSetter: ((KFCrossPlatformImage?) -> Void)? = nil,
        referenceTaskIdentifierChecker: (@Sendable () -> Bool)? = nil
    ) async throws -> RetrieveImageResult
    {
        // Early cancellation check
        if Task.isCancelled {
            throw CancellationError()
        }
        
        let task = CancellationDownloadTask()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // Use an actor to ensure continuation is only resumed once in a Swift 6 compatible way
                actor ContinuationState {
                    var isResumed = false
                    
                    func tryResume() -> Bool {
                        if !isResumed {
                            isResumed = true
                            return true
                        }
                        return false
                    }
                }
                
                let state = ContinuationState()
                
                @Sendable func safeResume(with result: Result<RetrieveImageResult, KingfisherError>) {
                    Task {
                        if await state.tryResume() {
                            continuation.resume(with: result)
                        }
                    }
                }
                
                let downloadTask = retrieveImage(
                    with: source,
                    options: options,
                    downloadTaskUpdated: { newTask in
                        task.setTask(newTask)
                    },
                    progressiveImageSetter: progressiveImageSetter,
                    referenceTaskIdentifierChecker: referenceTaskIdentifierChecker,
                    completionHandler: { result in
                        safeResume(with: result)
                    }
                )
                
                // Check for cancellation that may have occurred during setup
                if Task.isCancelled {
                    downloadTask?.cancel()
                    task.cancel()
                    let error: KingfisherError
                    if let sessionTask = downloadTask?.sessionTask, let cancelToken = downloadTask?.cancelToken {
                        error = .requestError(reason: .taskCancelled(task: sessionTask, token: cancelToken))
                    } else {
                        error = .requestError(reason: .asyncTaskContextCancelled)
                    }
                    safeResume(with: .failure(error))
                } else {
                    // An inline failure can start a retry or an alternative before retrieveImage returns.
                    // Keep the newer task reported by downloadTaskUpdated.
                    task.setTask(downloadTask, onlyIfUnset: true)
                }
            }
        } onCancel: {
            task.cancel()
        }
    }
}

class RetrievingContext<SourceType>: @unchecked Sendable {

    private let propertyQueue = DispatchQueue(label: "com.onevcat.Kingfisher.RetrievingContextPropertyQueue")
    
    private var _options: KingfisherParsedOptionsInfo
    var options: KingfisherParsedOptionsInfo {
        get { propertyQueue.sync { _options } }
        set { propertyQueue.sync { _options = newValue } }
    }

    let originalSource: SourceType

    private var _propagationErrors: [PropagationError] = []
    var propagationErrors: [PropagationError] {
        propertyQueue.sync { _propagationErrors }
    }

    init(options: KingfisherParsedOptionsInfo, originalSource: SourceType) {
        self.originalSource = originalSource
        _options = options
    }

    func popAlternativeSource() -> Source? {
        // Perform the read-modify-write atomically. Accessing `_options` directly (instead of the
        // `options` accessor) keeps it within a single `propertyQueue.sync`, which both avoids a
        // re-entrant deadlock and prevents two concurrent failovers from popping the same source.
        propertyQueue.sync {
            guard var alternativeSources = _options.alternativeSources, !alternativeSources.isEmpty else {
                return nil
            }
            let nextSource = alternativeSources.removeFirst()
            _options.alternativeSources = alternativeSources
            return nextSource
        }
    }

    func takeLowDataModeSource() -> Source? {
        // Read and clear `lowDataModeSource` in a single critical section. Clearing it through the
        // `options` accessor would be a get-modify-set of the whole options value, which can write
        // back a stale snapshot and restore an alternative source that a concurrent
        // `popAlternativeSource()` already consumed.
        propertyQueue.sync {
            guard let source = _options.lowDataModeSource else { return nil }
            _options.lowDataModeSource = nil
            return source
        }
    }

    @discardableResult
    func appendError(_ error: KingfisherError, to source: Source) -> [PropagationError] {
        // `appendError` is called from `@Sendable` download completion handlers, which may run on
        // different threads across alternative-source failovers. Mutate the backing store under
        // `propertyQueue`, matching how `_options` is protected on this `@unchecked Sendable` type.
        let item = PropagationError(source: source, error: error)
        return propertyQueue.sync {
            _propagationErrors.append(item)
            return _propagationErrors
        }
    }
}

/// What an original cache hit can share between the requests waiting on it.
enum SharedOriginalImage: Sendable {

    /// The processor produced this image from the stored image or data. The associated ``CacheType``
    /// is the cache layer the original was retrieved from.
    case processed(KFCrossPlatformImage, CacheType)

    /// The processor did not accept the stored data. Each request deserializes it with its own
    /// serializer. The associated ``CacheType`` is the cache layer the original data was read from.
    case unprocessedData(Data, CacheType)

    /// No usable original.
    case none
}

/// Identifies a shared original read and process.
///
/// Requests share the work only when the processor, and the inputs it is given, would produce the same image.
struct OriginalProcessingIdentity: Hashable {

    private let cache: ObjectIdentifier
    private let key: String
    private let processorIdentifier: String
    /// The bit pattern of the scale, so that every value including `nan` is equal to itself.
    private let scale: UInt64
    private let forcedExtension: String?
    private let preloadAllAnimationData: Bool
    private let onlyLoadFirstFrame: Bool
    private let diskCacheAccessExtendingExpiration: ExpirationExtending
    private let memoryCacheAccessExtendingExpiration: ExpirationExtending

    init(cache: ImageCache, key: String, options: KingfisherParsedOptionsInfo) {
        self.cache = ObjectIdentifier(cache)
        self.key = key
        self.processorIdentifier = options.cacheProcessorIdentifier
        self.scale = Double(options.scaleFactor).bitPattern
        self.forcedExtension = options.forcedExtension
        self.preloadAllAnimationData = options.preloadAllAnimationData
        self.onlyLoadFirstFrame = options.onlyLoadFirstFrame
        self.diskCacheAccessExtendingExpiration = options.diskCacheAccessExtendingExpiration
        self.memoryCacheAccessExtendingExpiration = options.memoryCacheAccessExtendingExpiration
    }
}

/// Shares one original image read and process between the requests that would each perform it.
///
/// The download path already does this: a single `SessionDataTask` collects every callback and
/// `ImageDataProcessor` runs each distinct processor once over the downloaded data.
class OriginalImageProcessingCoalescer: @unchecked Sendable {

    typealias Completion = @Sendable (Result<SharedOriginalImage, KingfisherError>) -> Void

    private struct Participant {
        let completion: Completion
        let isCurrent: (@Sendable () -> Bool)?
    }

    private let stateQueue: DispatchQueue
    private var pending: [OriginalProcessingIdentity: [Participant]] = [:]

    init() {
        let stateQueueName = "com.onevcat.Kingfisher.OriginalImageProcessingCoalescer.stateQueue.\(UUID().uuidString)"
        self.stateQueue = DispatchQueue(label: stateQueueName)
    }

    /// Adds `completion` to `identity`, and returns whether the caller should perform the work.
    ///
    /// `isCurrent` is the joining request's own liveness check, `nil` when it has none and is therefore always
    /// current. It is kept so the shared work can be abandoned once every request waiting on it has gone away.
    func join(
        _ identity: OriginalProcessingIdentity,
        isCurrent: (@Sendable () -> Bool)?,
        completion: @escaping Completion) -> Bool
    {
        let participant = Participant(completion: completion, isCurrent: isCurrent)
        return stateQueue.sync { () -> Bool in
            if pending[identity] == nil {
                pending[identity] = [participant]
                return true
            }
            pending[identity]?.append(participant)
            return false
        }
    }

    /// How many requests are waiting on `identity`.
    ///
    /// Only `join` adds and only `finish` removes the whole entry, so for the life of one entry this only ever
    /// grows — which makes it usable as a join count.
    func participantCount(_ identity: OriginalProcessingIdentity) -> Int {
        stateQueue.sync { pending[identity]?.count ?? 0 }
    }

    /// Whether any request waiting on `identity` is still current.
    ///
    /// `true` when nothing is waiting, so a race can never abandon work on an empty group. The checks belong to
    /// callers, so they are copied out and run with the lock released: calling one while `stateQueue` is held
    /// would deadlock the serial queue if it re-entered.
    func anyCurrent(_ identity: OriginalProcessingIdentity) -> Bool {
        let participants = stateQueue.sync { pending[identity] }
        guard let participants = participants, !participants.isEmpty else { return true }
        for participant in participants {
            guard let isCurrent = participant.isCurrent else { return true }
            if isCurrent() { return true }
        }
        return false
    }

    /// Reports `result` to everything waiting on `identity`. Calling it again is a no-op.
    func finish(_ identity: OriginalProcessingIdentity, result: Result<SharedOriginalImage, KingfisherError>) {
        // Taken out of `pending` under the lock, then called outside it. A completion may start a
        // download or re-enter the manager, and `stateQueue` is serial.
        let participants = stateQueue.sync { pending.removeValue(forKey: identity) ?? [] }
        participants.forEach { $0.completion(result) }
    }
}

class CacheCallbackCoordinator: @unchecked Sendable {

    enum State {
        case idle
        case imageCached
        case originalImageCached
        case done
    }

    enum Action {
        case cacheInitiated
        case cachingImage
        case cachingOriginalImage
    }

    private let shouldWaitForCache: Bool
    private let shouldCacheOriginal: Bool
    private let stateQueue: DispatchQueue
    private var threadSafeState: State = .idle

    var state: State {
        stateQueue.sync { threadSafeState }
    }

    init(shouldWaitForCache: Bool, shouldCacheOriginal: Bool) {
        self.shouldWaitForCache = shouldWaitForCache
        self.shouldCacheOriginal = shouldCacheOriginal
        let stateQueueName = "com.onevcat.Kingfisher.CacheCallbackCoordinator.stateQueue.\(UUID().uuidString)"
        self.stateQueue = DispatchQueue(label: stateQueueName)
    }

    func apply(_ action: Action, trigger: () -> Void) {
        // The transition is decided and committed in one critical section. The two store callbacks can
        // arrive on different queues; reading the state and writing it back separately lets both of them
        // observe `.idle`, and the completion is never delivered. `trigger` runs outside of the section,
        // since a completion can re-enter the manager.
        let shouldTrigger: Bool = stateQueue.sync {
            switch (threadSafeState, action) {
            case (.done, _):
                return false

            // A store with a synchronous callback queue reports back before the initiation is applied.
            case (_, .cacheInitiated):
                guard !shouldWaitForCache else { return false }
                threadSafeState = .done
                return true

            case (.idle, .cachingImage):
                guard shouldCacheOriginal else {
                    threadSafeState = .done
                    return true
                }
                threadSafeState = .imageCached
                return false
            case (.idle, .cachingOriginalImage):
                threadSafeState = .originalImageCached
                return false

            case (.imageCached, .cachingOriginalImage), (.originalImageCached, .cachingImage):
                threadSafeState = .done
                return true

            case (.imageCached, .cachingImage), (.originalImageCached, .cachingOriginalImage):
                assertionFailure(
                    "This case should not happen in CacheCallbackCoordinator: \(threadSafeState) - \(action)"
                )
                return false
            }
        }
        if shouldTrigger { trigger() }
    }
}

private final class DownloadTaskUpdatedReporter: @unchecked Sendable {
    private let lock = NSLock()
    private let block: DownloadTaskUpdatedBlock?
    private var reportedTaskIdentifiers = Set<ObjectIdentifier>()
    private var reportedNil = false

    init(_ block: DownloadTaskUpdatedBlock?) {
        self.block = block
    }

    func report(_ task: DownloadTask?) {
        guard let block else { return }

        lock.lock()
        let shouldReport: Bool
        if let task {
            shouldReport = reportedTaskIdentifiers.insert(ObjectIdentifier(task)).inserted
        } else {
            shouldReport = !reportedNil
            reportedNil = true
        }
        lock.unlock()

        if shouldReport {
            block(task)
        }
    }
}

private final class DownloadTaskCreatedReporter: @unchecked Sendable {
    private let lock = NSLock()
    private let block: (@Sendable (DownloadTask) -> Void)?
    private var reportedTaskIdentifiers = Set<ObjectIdentifier>()

    init(_ block: (@Sendable (DownloadTask) -> Void)?) {
        self.block = block
    }

    func report(_ task: DownloadTask) {
        guard let block else { return }

        lock.lock()
        let shouldReport = reportedTaskIdentifiers.insert(ObjectIdentifier(task)).inserted
        lock.unlock()

        if shouldReport {
            block(task)
        }
    }
}

private final class ProgressiveImageSetterGate: @unchecked Sendable {
    private let lock = NSLock()
    private var _isOpen = true

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isOpen
    }

    func close() {
        lock.lock()
        _isOpen = false
        lock.unlock()
    }
}

private final class DownloadTaskUpdatedCallbackGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var pendingBlocks: [@Sendable () -> Void] = []

    typealias Completion = @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void

    func wrap(_ completion: Completion?) -> Completion {
        { result in self.execute { completion?(result) } }
    }

    private func execute(_ block: @escaping @Sendable () -> Void) {
        lock.lock()
        if isOpen {
            lock.unlock()
            block()
        } else {
            pendingBlocks.append(block)
            lock.unlock()
        }
    }

    // A background request can queue its failure before the view receives the task update.
    // Open on the callback queue so that the failure cannot start a new request ahead of that update.
    func open(on queue: CallbackQueue) {
        queue.execute { self.open() }
    }

    private func open() {
        lock.lock()
        guard !isOpen else {
            lock.unlock()
            return
        }

        isOpen = true
        let blocks = pendingBlocks
        pendingBlocks.removeAll()
        lock.unlock()

        blocks.forEach { $0() }
    }
}

extension KingfisherParsedOptionsInfo {
    func appendingDownloadTaskStartedHandler(
        _ handler: (@Sendable (DownloadTask) -> Void)?
    ) -> KingfisherParsedOptionsInfo {
        guard let handler else { return self }

        var options = self
        if let modifier = requestModifier {
            if let syncModifier = modifier as? any ImageDownloadRequestModifier {
                options.requestModifier = DownloadTaskReportingModifier(base: syncModifier, handler: handler)
            } else {
                options.requestModifier = AsyncDownloadTaskReportingModifier(base: modifier, handler: handler)
            }
        } else {
            options.requestModifier = DownloadTaskReportingModifier(base: nil, handler: handler)
        }
        return options
    }
}

private struct DownloadTaskReportingModifier: ImageDownloadRequestModifier {
    let base: (any ImageDownloadRequestModifier)?
    let onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)?

    init(base: (any ImageDownloadRequestModifier)?, handler: @escaping @Sendable (DownloadTask) -> Void) {
        self.base = base
        self.onDownloadTaskStarted = { task in
            if let task {
                handler(task)
            }
            base?.onDownloadTaskStarted?(task)
        }
    }

    func modified(for request: URLRequest) -> URLRequest? {
        // A `nil` from the base modifier interrupts the download. Only a missing base keeps the request as it is.
        guard let base else { return request }
        return base.modified(for: request)
    }
}

private struct AsyncDownloadTaskReportingModifier: AsyncImageDownloadRequestModifier {
    let base: any AsyncImageDownloadRequestModifier
    let onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)?

    init(base: any AsyncImageDownloadRequestModifier, handler: @escaping @Sendable (DownloadTask) -> Void) {
        self.base = base
        self.onDownloadTaskStarted = { task in
            if let task {
                handler(task)
            }
            base.onDownloadTaskStarted?(task)
        }
    }

    func modified(for request: URLRequest) async -> URLRequest? {
        await base.modified(for: request)
    }
}
