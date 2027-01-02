//
//  KingfisherOptionsInfo.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/4/23.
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
    

/// `KingfisherOptionsInfo` is a typealias for `[KingfisherOptionsInfoItem]`.
/// You can utilize the enum of option items with values to control certain behaviors of Kingfisher.
public typealias KingfisherOptionsInfo = [KingfisherOptionsInfoItem]

extension Array where Element == KingfisherOptionsInfoItem {
    static let empty: KingfisherOptionsInfo = []
}

/// Represents the available option items that can be used in ``KingfisherOptionsInfo``.
public enum KingfisherOptionsInfoItem: Sendable {
    
    /// Kingfisher will utilize the associated ``ImageCache`` object when performing related operations, such as
    /// attempting to retrieve cached images and storing downloaded images in it.
    case targetCache(ImageCache)
    
    /// The ``ImageCache`` used for storing and retrieving original images.
    ///
    /// If ``originalCache(_:)`` is specified in the options, it will be given preference for storing and retrieving
    /// original images. If there is no ``originalCache(_:)`` option, ``targetCache(_:)`` will be used to
    /// store original images as well.
    ///
    /// When using ``KingfisherManager`` to download and store an image, if ``cacheOriginalImage`` is applied in the
    /// options, the original image will be stored in the associated ``ImageCache`` of this option. 
    ///
    /// Simultaneously, if a requested final image (with a processor applied) cannot be found in the ``targetCache(_:)``,
    /// Kingfisher will attempt to search for the original image to see if it already exists. If found, it will be
    /// utilized and processed with the given processor. This optimization prevents downloading the same image multiple
    /// times.
    case originalCache(ImageCache)
    
    /// Kingfisher will utilize the associated ``ImageDownloader`` object to download the requested images.
    case downloader(ImageDownloader)

    /// This enum defines the transition effect to be applied when setting an image to an image view.
    ///
    /// Kingfisher uses the ``ImageTransition`` specified by this enum to animate the image in if it's downloaded from
    /// the web. 
    ///
    /// By default, the transition does not occur when the image is retrieved from either memory or disk cache. To
    /// force the transition even when the image is retrieved from the cache, also set
    /// ``KingfisherOptionsInfoItem/forceTransition``.
    ///
    /// - Important: This option is designed for UIKit/AppKit transitions. For SwiftUI applications, use the
    /// ``KFImageProtocol/loadTransition(_:animation:)`` method instead, which provides native SwiftUI transition support.
    case transition(ImageTransition)
    
    /// The associated `Float` value to be set as the priority of the image download task.
    ///
    /// This value should fall within the range of 0.0 to 1.0. If this option is not set, the default value
    ///  (`URLSessionTask.defaultPriority`) will be used.
    case downloadPriority(Float)
    
    /// When set, Kingfisher will disregard the cache and attempt to initiate a download task for the image source.
    case forceRefresh

    /// Sets whether Kingfisher should try to load from memory cache first, and then perform a refresh from network.
    ///
    /// When set, Kingfisher will attempt to retrieve the image from memory cache first. If the image is not found in 
    /// the memory cache, it will skip the disk cache and download the image again from the network. This is useful
    /// when you want to display a changeable image with the same URL within the same app session, while avoiding
    /// multiple downloads.
    case fromMemoryCacheOrRefresh
    
    /// When set, applying a transition to set the image in an image view will occur even when the image is retrieved 
    /// from the cache. Refer to the ``transition(_:)`` option for more details.
    case forceTransition
    
    /// When set, Kingfisher will cache the value only in memory and not on disk.
    case cacheMemoryOnly
    
    /// When set, Kingfisher will wait for the caching operation to be completed before invoking the completion block.
    case waitForCache
    
    /// When set, Kingfisher will attempt to retrieve the image solely from the cache and not from the network.
    ///
    /// If the image is not found in the cache, the image retrieval will fail with a
    /// ``KingfisherError/CacheErrorReason/imageNotExisting(key:)`` error.
    case onlyFromCache
    
    /// Decode the image on a background thread before usage.
    ///
    /// This process involves decoding the downloaded image data and performing off-screen rendering to extract pixel
    ///  information in the background. While this can accelerate display performance, it may require additional time
    ///  to prepare the image for use.
    case backgroundDecode

    /// The associated value will be used as the target queue of dispatch callbacks when retrieving images from
    /// cache. If not set, Kingfisher will use `.mainCurrentOrAsync` for callbacks.
    ///
    /// - Note: This option does not affect the callbacks for UI related extension methods. You will always get the
    /// callbacks called from main queue.
    
    /// The associated value will serve as the target queue for dispatch callbacks when retrieving images from the cache.
    ///
    /// If not set, Kingfisher will use ``CallbackQueue/mainCurrentOrAsync`` for callbacks.
    ///
    /// - Note: This option does not impact the callbacks for UI-related extension methods. Those callbacks will always 
    /// occur on the main queue.
    case callbackQueue(CallbackQueue)
    
    /// The associated value will be used as the scale factor when converting retrieved image data to an image object.
    ///
    /// Specify the image scale rather than your screen scale. You should set the correct scale when dealing with 2x or 
    /// 3x retina images. Otherwise, Kingfisher will convert the data to an image object with a scale of 1.0.
    case scaleFactor(CGFloat)

    /// Determines whether all the animated image data should be preloaded.
    ///
    /// The default value is `false`, which means only the following frames will be loaded on demand. If set to `true`, 
    /// all the animated image data will be loaded and decoded into memory.
    ///
    /// This option is primarily used for internal backward compatibility. It should not be set directly. Instead, you 
    /// should choose the appropriate image view class to control the GIF data loading. Kingfisher offers two classes
    /// for displaying GIF images: ``AnimatedImageView``, which does not preload all data, consumes less memory, but uses
    /// more CPU during display; and a regular image view (`UIImageView` or `NSImageView`), which loads all data at
    /// once, consumes more memory, but decodes image frames only once.
    ///
    /// A `UIImageView` keeps all the decoded frames in memory while it shows the image. To limit this memory,
    /// Kingfisher downsamples the frames when their estimated decoded size at full size is more than 128 MiB. The
    /// image keeps all its frames, its duration and approximately the same size in points, but it has fewer pixels.
    /// To show a large GIF image, or to show many GIF images at the same time, use ``AnimatedImageView`` or
    /// ``KFAnimatedImage``. They keep only some decoded frames in memory, and by default they decode the frames at
    /// the size of the view.
    case preloadAllAnimationData
    
    /// The contained ``ImageDownloadRequestModifier`` will be used to alter the request before it is sent.
    ///
    /// This is the final opportunity to modify the image download request. You can customize the request for various 
    /// purposes, such as adding an authentication token to the header, performing basic HTTP authentication, or URL
    /// mapping.
    ///
    /// By default, the original request is sent without any modifications.
    case requestModifier(any AsyncImageDownloadRequestModifier)

    /// The contained ``ImageDownloadRedirectHandler`` will be used to alter the request during redirection.
    ///
    /// This provides an opportunity to customize the image download request during redirection. You can modify the 
    /// request for various purposes, such as adding an authentication token to the header, performing basic HTTP
    /// authentication, or URL mapping.
    ///
    /// By default, the original redirection request is sent without any modifications.
    case redirectHandler(any ImageDownloadRedirectHandler)

    /// The processor used in the image retrieval task.
    ///
    /// After downloading is complete, a processor will convert the downloaded data into an image and/or apply various 
    /// filters or transformations to it.
    ///
    /// If a cache is linked to the downloader (which occurs when you use ``KingfisherManager`` or any of the view
    /// extension methods), the converted image will also be stored in the cache. If not set, the
    /// ``DefaultImageProcessor/default`` will be used.
    case processor(any ImageProcessor)

    /// Offers a ``CacheSerializer`` to convert data into an image object for retrieval from disk cache, or vice versa
    /// for storage in the disk cache.
    ///
    /// If not set, the ``DefaultCacheSerializer/default`` will be used.
    case cacheSerializer(any CacheSerializer)

    /// An ``ImageModifier`` for making adjustments to an image right before it is used.
    ///
    /// If the image was directly fetched from the downloader, the modifier will be applied immediately after the 
    /// ``ImageProcessor``. If the image is retrieved from a cache, the modifier will be applied after the
    /// ``CacheSerializer``.
    ///
    /// Use the ``ImageModifier`` when you need to set properties that do not persist when caching the image with a 
    /// specific image type. Examples include setting the `renderingMode` or `alignmentInsets` of a `UIImage`.
    case imageModifier(any ImageModifier)

    /// Keep the existing image of image view while setting another image to it.
    /// By setting this option, the placeholder image parameter of image view extension method
    /// will be ignored and the current image will be kept while loading or downloading the new image.
    case keepCurrentImageWhileLoading
    
    /// When set, Kingfisher will load only the first frame from an animated image file as a single image.
    ///
    /// Loading animated images can consume a significant amount of memory. This option is useful when you want to 
    /// display a static preview of the first frame from an animated image. It will be ignored if the target image is
    /// not animated image data.
    case onlyLoadFirstFrame
    
    /// When set and an non-default ``ImageProcessor`` is used, Kingfisher will attempt to cache both the final result
    /// and the original image.
    ///
    /// Kingfisher will have the opportunity to use the original image when another processor is applied to the same 
    /// resource, instead of downloading it anew. You can use ``KingfisherOptionsInfoItem/originalCache(_:)`` to
    /// specify a cache for the original images if necessary.
    ///
    /// The original image will only be cached to disk storage.
    case cacheOriginalImage
    
    /// When set and an image retrieval error occurs, Kingfisher will replace the requested image with the provided 
    /// image (or an empty image).
    ///
    /// This is useful when you prefer not to display a placeholder during loading but want to use a default image when
    /// requests fail.
    case onFailureImage(KFCrossPlatformImage?)
    
    /// When set and used in methods of ``ImagePrefetcher``, the prefetching operation will aggressively load the images 
    /// into memory storage.
    ///
    /// By default, this option is not included in the options. This means that if the requested image is already in 
    /// the disk cache, Kingfisher will not attempt to load it into memory.
    case alsoPrefetchToMemory
    
    /// When set, disk storage loading will occur in the same calling queue.
    ///
    /// By default, disk storage file loading operates on its own queue with asynchronous dispatch behavior. While this
    /// provides improved non-blocking disk loading performance, it can lead to flickering when you reload an image from
    /// disk if the image view already has an image set.
    ///
    /// Setting this option will eliminate that flickering by keeping all loading in the same queue (typically the UI
    /// queue if you are using Kingfisher's extension methods to set an image). However, this comes with a tradeoff in
    /// loading performance.
    case loadDiskFileSynchronously

    /// When set, the cache existence probe that decides whether an image is already cached is dispatched onto the cache's
    /// I/O queue instead of running synchronously on the caller thread.
    ///
    /// By default, ``KingfisherManager`` calls ``ImageCache/imageCachedType(forKey:processorIdentifier:forcedExtension:)``
    /// before deciding between a cache read and a network download. That call performs file-system `stat` syscalls on
    /// whatever thread invoked `setImage`. When `setImage` is called from UIKit layout callbacks such as
    /// `tableView(_:cellForRowAt:)` or `collectionView(_:cellForItemAt:)` on a device under disk pressure, those syscalls
    /// can hang the main thread.
    ///
    /// Opt in to this flag to move the probe onto the cache's I/O queue via
    /// ``ImageCache/imageCachedTypeAsync(forKey:processorIdentifier:forcedExtension:callbackQueue:completionHandler:)``.
    /// The ``DownloadTask`` returned from `setImage` is still delivered synchronously; if the probe discovers a cache
    /// miss, the resulting network task is linked to the returned shell via ``DownloadTask/linkToTask(_:)``.
    ///
    /// - Note: If ``KingfisherOptionsInfoItem/loadDiskFileSynchronously`` is set, that option continues to govern the
    ///   actual disk read. This flag only affects the existence probe that precedes the read.
    case asyncCacheTypeCheck

    /// Options for controlling the data writing process to disk storage.
    ///
    /// When set, these options will be passed to the store operation for new files.
    case diskStoreWriteOptions(Data.WritingOptions)

    /// When set, use the associated ``StorageExpiration`` value for the memory cache to determine the expiration date.
    ///
    /// By default, the underlying ``MemoryStorage/Backend`` uses the expiration defined in its ``MemoryStorage/Config``
    /// for all items. If this option is set, the ``MemoryStorage/Backend`` will utilize the associated value to 
    /// override the configuration setting for this caching item.
    case memoryCacheExpiration(StorageExpiration)
    
    /// When set, use the associated ``ExpirationExtending`` value for the memory cache to determine the extending policy
    /// when setting the next expiration date.
    ///
    /// The item's expiration date will be extended after access to keep the "most recently accessed" items alive for a 
    /// longer duration in the cache.
    ///
    /// By default, the underlying ``MemoryStorage/Backend`` uses the initial cache expiration as the extending value,
    /// which is ``ExpirationExtending/cacheTime``.
    ///
    /// - Note: To disable expiration extending entirely, use ``ExpirationExtending/none``.
    case memoryCacheAccessExtendingExpiration(ExpirationExtending)
    
    /// When set, use the associated ``StorageExpiration`` value for the disk cache to determine the expiration date.
    ///
    /// By default, the underlying ``DiskStorage/Backend`` uses the expiration defined in its ``DiskStorage/Config``
    /// for all items. If this option is set, the ``DiskStorage/Backend`` will utilize the associated value to override
    /// the configuration setting for this caching item.
    case diskCacheExpiration(StorageExpiration)

    /// When set, use the associated ``ExpirationExtending`` value for the disk cache to determine the extending policy
    /// when setting the next expiration date.
    ///
    /// The item's expiration date will be extended after access to keep the "most recently accessed" items alive for a
    /// longer duration in the cache.
    ///
    /// By default, the underlying ``DiskStorage/Backend`` uses the initial cache expiration as the extending value,
    /// which is ``ExpirationExtending/cacheTime``.
    ///
    /// - Note: To disable expiration extending entirely, use ``ExpirationExtending/none``.
    case diskCacheAccessExtendingExpiration(ExpirationExtending)
    
    /// Determines the queue on which image processing should occur.
    ///
    /// By default, Kingfisher uses an internal pre-defined serial queue to process images. Use this option to modify
    /// this behavior.
    ///
    /// When requests share a download, each request keeps its processing queue for the downloaded image.
    /// Kingfisher can reuse a processed result for requests using the same processor and queue.
    ///
    /// For instance, you can specify ``CallbackQueue/mainCurrentOrAsync`` to process the image on the main queue,
    /// preventing potential flickering (but with the risk of blocking the UI, especially if the processor is
    /// time-consuming).
    ///
    /// If you need more control over scheduling (such as limiting concurrency, changing priority, or using a LIFO
    /// strategy), you can provide an operation queue by using ``CallbackQueue/operationQueue(_:)``.
    ///
    /// ```swift
    /// let queue = OperationQueue()
    /// // Configure `queue` as needed.
    /// options = [.processingQueue(.operationQueue(queue))]
    /// ```
    ///
    /// - Note: The execution order depends on the provided queue.
    case processingQueue(CallbackQueue)
    
    /// Enables progressive image loading.
    ///
    /// Kingfisher will use the associated ``ImageProgressive`` value to process progressive JPEG data and display 
    /// it progressively, if the image supports it.
    case progressiveJPEG(ImageProgressive)

    /// Sets a set of alternative sources when the original input `Source` fails to load.
    ///
    ///  The `Source`s in the associated
    /// array will be used to start a new image loading task if the previous task fails due to an error. The image
    /// source loading process will stop as soon as a source is loaded successfully. If all `[Source]`s are used but
    /// the loading is still failing, an `imageSettingError` with `alternativeSourcesExhausted` as its reason will be
    /// thrown out.
    ///
    /// This option is useful if you want to implement a fallback solution for setting image.
    ///
    /// User cancellation will not trigger the alternative source loading.
    ///
    
    /// Specifies a set of alternative sources to use when the original input ``Source`` fails to load.
    ///
    /// The ``Source``s in the associated array will be used to start a new image loading task if the previous task
    /// fails due to an error. The image source loading process will halt as soon as a source is loaded successfully.
    /// If all ``Source``s are used, but loading still fails, a
    /// ``KingfisherError/ImageSettingErrorReason/alternativeSourcesExhausted(_:)``will be used as the error in the
    /// result.
    ///
    /// This option is useful for implementing a fallback solution for image setting.
    ///
    /// - Note: User cancellation will not trigger the loading of alternative sources.
    case alternativeSources([Source])

    /// Provides a retry strategy to use when something goes wrong during the image retrieval process from
    /// ``KingfisherManager``.
    ///
    /// You can define a strategy by creating a type that conforms to the ``RetryStrategy`` protocol. When Kingfisher
    /// encounters a loading failure, it follows the defined retry strategy and retries until a ``RetryDecision/stop``
    /// is received.
    ///
    /// - Note: All extension methods of Kingfisher (the `kf` extensions on `UIImageView` or `UIButton`, for example)
    /// retrieve images through ``KingfisherManager``, so the retry strategy also applies when using them. However,
    /// this option does not apply when passed to an ``ImageDownloader`` or an ``ImageCache`` directly.
    case retryStrategy(any RetryStrategy)

    /// Specifies the `Source` to load when the user enables Low Data Mode and the original source fails due to the data
    /// constraint.
    ///
    /// When the user enables Low Data Mode in the system settings, and the original source fails with an
    /// `NSURLErrorNetworkUnavailableReason.constrained` error, Kingfisher uses this source instead to load an image
    ///  for Low Data Mode.
    ///
    /// When this option is set, the `allowsConstrainedNetworkAccess` property of the request for the original source 
    /// will be set to `false`, and the ``Source`` in the associated value will be used to retrieve the image for Low
    /// Data Mode. Typically, you can provide a low-resolution version of your image or a local image provider to
    /// display a placeholder to save data usage.
    ///
    /// If not set or if the associated optional ``Source`` value is `nil`, the device's Low Data Mode will be ignored,
    /// and the original source will be loaded following the system default behavior.
    case lowDataMode(Source?)

    /// Forces the disk cache to use a specific file extension when persisting the image.
    ///
    /// By default, Kingfisher determines the file extension based on the disk storage configuration. When this option
    /// is set, the associated `String` value is used verbatim as the extension for the cached file instead.
    ///
    /// If the associated value is `nil`, the behavior is the same as not setting this option: the file extension is
    /// determined by the disk storage configuration.
    case forcedCacheFileExtension(String?)

    /// When set, Kingfisher honors the `Cache-Control` header of the HTTP response when storing the downloaded image.
    ///
    /// The supported directives are:
    ///
    /// - `no-store`: The image is not stored anywhere, in neither the memory nor the disk cache, and any entry
    ///   cached under the same key from an earlier response is removed. Requesting the image again downloads it
    ///   again, which is what the server asked for.
    /// - `max-age=N`: `N` (minus any `Age` header value) caps the expiration of both the memory and the disk
    ///   cache for this image: the effective expiration is the smaller of `N` and the configured one. A budget
    ///   of zero, including when `Age` is at least `N`, behaves like `no-store`. The memory entry is stored with
    ///   a fixed deadline at that expiration, so it does not slide on access; the disk entry still slides under
    ///   the configured ``ExpirationExtending`` policy. Use ``diskCacheAccessExtendingExpiration(_:)`` with
    ///   `.none` to opt out. The cap applies to the entries stored for this response only: an image that
    ///   Kingfisher later processes from a cached original (see ``cacheOriginalImage``), or loads back into the
    ///   memory cache from the disk cache, is stored with the regular expiration.
    ///
    /// Other directives (including `no-cache`) are ignored. If the response does not contain a `Cache-Control`
    /// header, the regular cache settings apply. This option is off by default, so existing behavior is not
    /// affected.
    ///
    /// - Note: This option only affects how a downloaded image is stored. It does not apply to images loaded from
    ///   an ``ImageDataProvider``, which have no HTTP response.
    case respectCacheControl

    /// A closure called each time a chunk of image data is received from the network.
    ///
    /// Use this option to observe the raw data as it arrives, for example to log the transfer or measure throughput.
    /// It does not change the download.
    ///
    /// - Note:
    ///   - The closure is called on the `URLSession` delegate queue, not on the main queue. If you need to update UI,
    ///     dispatch to the main queue.
    ///   - Handlers add up. Unlike most options, a later `.onDataReceived` item does not replace an earlier one. All
    ///     of them are called, including the ones in ``KingfisherManager/defaultOptions``. A handler in the default
    ///     options cannot be removed for a single request.
    ///   - Requests for the same URL share a single download. A request that joins a running download receives only
    ///     the chunks that arrive after it joins. So this option cannot be used for work that needs all the bytes of
    ///     the file, such as a checksum of the full image.
    ///   - When a request becomes outdated (for example, a reused image view starts to load another URL), its handler
    ///     is no longer called.
    ///   - The handler is called only for data that ``ImageDownloader`` downloads. It is not called for an image from
    ///     the cache, for a ``Source/provider(_:)`` source, or when a subclass of ``ImageDownloader`` overrides
    ///     `downloadImage(with:options:completionHandler:)` and does not call `super`.
    case onDataReceived(@Sendable (_ task: SessionDataTask, _ data: Data) -> Void)

    /// When set, an image that has an HDR version is decoded as HDR.
    ///
    /// An image with a gain map, such as a photo from a recent iPhone or an Ultra HDR JPEG, has an SDR base image and
    /// the information to restore its HDR version. By default, Kingfisher creates an image with `UIImage(data:)`,
    /// which reads only the SDR base image. With this option, the gain map is applied, and the image is HDR.
    ///
    /// The option also keeps the HDR content in the other steps of loading an image:
    ///
    /// - ``DownsamplingImageProcessor`` creates an HDR thumbnail.
    /// - The built-in processors that draw or filter the image, such as ``ResizingImageProcessor``,
    ///   ``RoundCornerImageProcessor`` and ``BlurImageProcessor``, keep the HDR content.
    /// - ``backgroundDecode`` keeps the image HDR.
    /// - When the image comes from a JPEG or HEIC file with a gain map, ``DefaultCacheSerializer`` stores it with a
    ///   gain map too (on iOS 18, tvOS 18 and visionOS 2 or later), so it is HDR again when it is loaded from the disk
    ///   cache.
    ///
    /// The cache keys of an image loaded with this option are different from the ones of the same image loaded
    /// without it, so an HDR image is never used for a request that does not ask for HDR, and the reverse.
    ///
    /// An HDR image needs more memory: usually 8 bytes per pixel instead of 4. An image without an HDR version, and
    /// an HDR image without a gain map (in the PQ or HLG format), are decoded as before. An HDR image that cannot be
    /// stored with a gain map is stored as a 16-bit PNG file, instead of an 8-bit JPEG file.
    ///
    /// To show the HDR content, the view must allow it too. A `UIImageView` or an `NSImageView` shows HDR content
    /// within a limited range by default. Set its `preferredImageDynamicRange` to `.high` for the full range. For
    /// ``KFImage``, use the `allowedDynamicRange(_:)` modifier of SwiftUI.
    ///
    /// The option is part of the cache keys. To check or remove the cache entry of an image loaded with it, use
    /// ``KingfisherParsedOptionsInfo/cacheProcessorIdentifier`` as the processor identifier.
    ///
    /// - Note: Decoding an image with a gain map as HDR needs iOS 17, tvOS 17 or visionOS 1. A system that cannot
    ///   apply gain maps, such as the simulators, decodes the image as usual. On macOS, `NSImage` decodes such an
    ///   image as HDR already, and the option changes the thumbnails of ``DownsamplingImageProcessor``, background
    ///   decoding and the cache keys. On watchOS, the option has no effect.
    case preferHighDynamicRange
}

// MARK: - KingfisherParsedOptionsInfo

// Improve performance by parsing the input `KingfisherOptionsInfo` (self) first.
// So we can prevent the iterating over the options array again and again.

/// Represents the parsed options info used throughout Kingfisher methods.
///
/// Each property in this type corresponds to a case member in ``KingfisherOptionsInfoItem``. When a
///  ``KingfisherOptionsInfo`` is sent to Kingfisher-related methods, it will be parsed and converted to a
///  ``KingfisherParsedOptionsInfo`` first before passing through the internal methods.
public struct KingfisherParsedOptionsInfo: Sendable {

    public var targetCache: ImageCache? = nil
    public var originalCache: ImageCache? = nil
    public var downloader: ImageDownloader? = nil
    public var transition: ImageTransition = .none
    public var downloadPriority: Float = URLSessionTask.defaultPriority
    public var forceRefresh = false
    public var fromMemoryCacheOrRefresh = false
    public var forceTransition = false
    public var cacheMemoryOnly = false
    public var waitForCache = false
    public var onlyFromCache = false
    public var backgroundDecode = false
    public var preloadAllAnimationData = false
    public var callbackQueue: CallbackQueue = .mainCurrentOrAsync
    public var scaleFactor: CGFloat = 1.0
    public var requestModifier: (any AsyncImageDownloadRequestModifier)? = nil
    public var redirectHandler: (any ImageDownloadRedirectHandler)? = nil
    public var processor: any ImageProcessor = DefaultImageProcessor.default
    public var imageModifier: (any ImageModifier)? = nil
    public var cacheSerializer: any CacheSerializer = DefaultCacheSerializer.default
    public var keepCurrentImageWhileLoading = false
    public var onlyLoadFirstFrame = false
    public var cacheOriginalImage = false
    public var onFailureImage: Optional<KFCrossPlatformImage?> = .none
    public var alsoPrefetchToMemory = false
    public var loadDiskFileSynchronously = false
    public var asyncCacheTypeCheck = false
    public var diskStoreWriteOptions: Data.WritingOptions = []
    public var memoryCacheExpiration: StorageExpiration? = nil
    public var memoryCacheAccessExtendingExpiration: ExpirationExtending = .cacheTime
    public var diskCacheExpiration: StorageExpiration? = nil
    public var diskCacheAccessExtendingExpiration: ExpirationExtending = .cacheTime
    public var processingQueue: CallbackQueue? = nil
    public var progressiveJPEG: ImageProgressive? = nil
    public var alternativeSources: [Source]? = nil
    public var retryStrategy: (any RetryStrategy)? = nil
    public var lowDataModeSource: Source? = nil
    public var forcedExtension: String? = nil
    public var respectCacheControl = false
    public var preferHighDynamicRange = false

    var onDataReceived: [any DataReceivingSideEffect]? = nil
    var onDataReceivedHandlers: [@Sendable (SessionDataTask, Data) -> Void] = []
    var sourceTaskIdentifierChecker: (@Sendable () -> Bool)? = nil
    var isSourceTaskStale: Bool { sourceTaskIdentifierChecker.map { !$0() } ?? false }

    public init(_ info: KingfisherOptionsInfo?) {
        guard let info = info else { return }
        for option in info {
            switch option {
            case .targetCache(let value): targetCache = value
            case .originalCache(let value): originalCache = value
            case .downloader(let value): downloader = value
            case .transition(let value): transition = value
            case .downloadPriority(let value): downloadPriority = value
            case .forceRefresh: forceRefresh = true
            case .fromMemoryCacheOrRefresh: fromMemoryCacheOrRefresh = true
            case .forceTransition: forceTransition = true
            case .cacheMemoryOnly: cacheMemoryOnly = true
            case .waitForCache: waitForCache = true
            case .onlyFromCache: onlyFromCache = true
            case .backgroundDecode: backgroundDecode = true
            case .preloadAllAnimationData: preloadAllAnimationData = true
            case .callbackQueue(let value): callbackQueue = value
            case .scaleFactor(let value): scaleFactor = value
            case .requestModifier(let value): requestModifier = value
            case .redirectHandler(let value): redirectHandler = value
            case .processor(let value): processor = value
            case .imageModifier(let value): imageModifier = value
            case .cacheSerializer(let value): cacheSerializer = value
            case .keepCurrentImageWhileLoading: keepCurrentImageWhileLoading = true
            case .onlyLoadFirstFrame: onlyLoadFirstFrame = true
            case .cacheOriginalImage: cacheOriginalImage = true
            case .onFailureImage(let value): onFailureImage = .some(value)
            case .alsoPrefetchToMemory: alsoPrefetchToMemory = true
            case .loadDiskFileSynchronously: loadDiskFileSynchronously = true
            case .asyncCacheTypeCheck: asyncCacheTypeCheck = true
            case .diskStoreWriteOptions(let options): diskStoreWriteOptions = options
            case .memoryCacheExpiration(let expiration): memoryCacheExpiration = expiration
            case .memoryCacheAccessExtendingExpiration(let expirationExtending): memoryCacheAccessExtendingExpiration = expirationExtending
            case .diskCacheExpiration(let expiration): diskCacheExpiration = expiration
            case .diskCacheAccessExtendingExpiration(let expirationExtending): diskCacheAccessExtendingExpiration = expirationExtending
            case .processingQueue(let queue): processingQueue = queue
            case .progressiveJPEG(let value): progressiveJPEG = value
            case .alternativeSources(let sources): alternativeSources = sources
            case .retryStrategy(let strategy): retryStrategy = strategy
            case .lowDataMode(let source): lowDataModeSource = source
            case .forcedCacheFileExtension(let ext): forcedExtension = ext
            case .respectCacheControl: respectCacheControl = true
            case .preferHighDynamicRange: preferHighDynamicRange = true
            case .onDataReceived(let value):
                onDataReceivedHandlers.append(value)
            }
        }

        if originalCache == nil {
            originalCache = targetCache
        }
    }
}

extension KingfisherParsedOptionsInfo {
    var imageCreatingOptions: ImageCreatingOptions {
        var options = ImageCreatingOptions(
            scale: scaleFactor,
            duration: 0.0,
            preloadAll: preloadAllAnimationData,
            onlyFirstFrame: onlyLoadFirstFrame)
        options.prefersHighDynamicRange = preferHighDynamicRange
        return options
    }

    /// The processor identifier that Kingfisher uses in cache keys for these options.
    ///
    /// It is the identifier of ``processor``, marked when ``preferHighDynamicRange`` is set: an image decoded as HDR
    /// is cached separately from the same image decoded without the option. Pass this value as the
    /// `processorIdentifier` of the ``ImageCache`` methods to check or remove such an entry:
    ///
    /// ```swift
    /// let options = KingfisherParsedOptionsInfo([.preferHighDynamicRange])
    /// cache.removeImage(forKey: url.cacheKey, processorIdentifier: options.cacheProcessorIdentifier)
    /// ```
    ///
    /// Without ``preferHighDynamicRange``, this is the same as `processor.identifier`.
    public var cacheProcessorIdentifier: String {
        cacheProcessorIdentifier(for: processor.identifier)
    }

    /// The identifier of a processor with the given identifier, as it is used in cache keys for these options.
    func cacheProcessorIdentifier(for identifier: String) -> String {
        guard preferHighDynamicRange else { return identifier }
        let mark = "com.onevcat.Kingfisher.HighDynamicRange"
        return identifier.isEmpty ? mark : "\(identifier)|\(mark)"
    }
}

protocol DataReceivingSideEffect: AnyObject, Sendable {
    var onShouldApply: () -> Bool { get set }
    func onDataReceived(_ session: URLSession, task: SessionDataTask, data: Data)
}

final class CallbackDataReceivingSideEffect: DataReceivingSideEffect, @unchecked Sendable {

    private let propertyQueue = DispatchQueue(label: "com.onevcat.Kingfisher.CallbackDataReceivingSideEffectPropertyQueue")

    private var _onShouldApply: () -> Bool

    var onShouldApply: () -> Bool {
        get { propertyQueue.sync { _onShouldApply } }
        set { propertyQueue.sync { _onShouldApply = newValue } }
    }

    let block: @Sendable (SessionDataTask, Data) -> Void

    init(
        onShouldApply: @escaping @Sendable () -> Bool = { true },
        block: @escaping @Sendable (SessionDataTask, Data) -> Void
    ) {
        self._onShouldApply = onShouldApply
        self.block = block
    }

    func onDataReceived(_ session: URLSession, task: SessionDataTask, data: Data) {
        guard onShouldApply() else { return }
        block(task, data)
    }
}

class ImageLoadingProgressSideEffect: DataReceivingSideEffect, @unchecked Sendable {

    private let propertyQueue = DispatchQueue(label: "com.onevcat.Kingfisher.ImageLoadingProgressSideEffectPropertyQueue")
    
    private var _onShouldApply: () -> Bool = { return true }
    
    var onShouldApply: () -> Bool {
        get { propertyQueue.sync { _onShouldApply } }
        set { propertyQueue.sync { _onShouldApply = newValue } }
    }
    
    let block: DownloadProgressBlock

    init(_ block: @escaping DownloadProgressBlock) {
        self.block = block
    }

    func onDataReceived(_ session: URLSession, task: SessionDataTask, data: Data) {
        report(received: { Int64(task.mutableDataCount) },
               total: { task.task.response?.expectedContentLength ?? -1 })
    }

    /// Both sizes are read on the main queue, as `onDataReceived` always did.
    func report(received: @escaping @Sendable () -> Int64, total: @escaping @Sendable () -> Int64) {
        DispatchQueue.main.async {
            guard self.onShouldApply() else { return }
            let expectedContentLength = total()
            guard expectedContentLength != -1 else { return }
            self.block(received(), expectedContentLength)
        }
    }
}

extension KingfisherParsedOptionsInfo {
    /// Reports download progress to the progress blocks of this request.
    ///
    /// An ``ImageDownloader`` subclass that overrides `downloadImage(with:options:completionHandler:)` to replace
    /// the URLSession transport never goes through the URLSession delegate that normally reports progress. Call
    /// this as data arrives so that a `progressBlock` passed to ``KingfisherManager``, the image view extensions
    /// or ``KFImage``'s `onProgress` still receives updates.
    ///
    /// It can be called from any thread. The blocks run on the main queue, and are skipped in the same cases as
    /// for a URLSession download, such as once an image view extension has started loading another image into
    /// the same view. A `totalSize` of `-1` (unknown length) is not reported. Only progress blocks are fed: ``KingfisherOptionsInfoItem/progressiveJPEG(_:)`` needs the
    /// received data itself and gets no updates from this method.
    ///
    /// - Parameters:
    ///   - receivedSize: The number of bytes received so far.
    ///   - totalSize: The expected number of bytes, or `-1` if it is unknown.
    public func reportDownloadProgress(receivedSize: Int64, totalSize: Int64) {
        onDataReceived?.forEach {
            ($0 as? ImageLoadingProgressSideEffect)?
                .report(received: { receivedSize }, total: { totalSize })
        }
    }
}
