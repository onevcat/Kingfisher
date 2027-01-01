//
//  ImageCacheTests.swift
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

class ImageCacheTests: XCTestCase {

    var cache: ImageCache!
    var observer: NSObjectProtocol!
    
    override func setUp() {
        super.setUp()

        let uuid = UUID().uuidString
        let cacheName = "test-\(uuid)"
        cache = ImageCache(name: cacheName)
    }
    
    override func tearDown() {
        clearCaches([cache])
        cache = nil
        if let o = observer {
            NotificationCenter.default.removeObserver(o)
            observer = nil
        }

        super.tearDown()
    }
    
    func testInvalidCustomCachePath() {
        let customPath = "/path/to/image/cache"
        let url = URL(fileURLWithPath: customPath)
        XCTAssertThrowsError(try ImageCache(name: "test", cacheDirectoryURL: url)) { error in
            guard case KingfisherError.cacheError(reason: .cannotCreateDirectory(let path, _)) = error else {
                XCTFail("Should be KingfisherError with cacheError reason.")
                return
            }
            XCTAssertEqual(path, customPath + "/com.onevcat.Kingfisher.ImageCache.test")
        }
    }

    func testCustomCachePath() {
        let cacheURL = try! FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let subFolder = cacheURL.appendingPathComponent("temp")

        let customPath = subFolder.path
        let cache = try! ImageCache(name: "test", cacheDirectoryURL: subFolder)
        XCTAssertEqual(
            cache.diskStorage.directoryURL.path,
            (customPath as NSString).appendingPathComponent("com.onevcat.Kingfisher.ImageCache.test"))
        clearCaches([cache])
    }
    
    func testCustomCachePathByBlock() {
        let cache = try! ImageCache(name: "test", cacheDirectoryURL: nil, diskCachePathClosure: { (url, path) -> URL in
            let modifiedPath = path + "-modified"
            return url.appendingPathComponent(modifiedPath, isDirectory: true)
        })
        let cacheURL = try! FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        XCTAssertEqual(
            cache.diskStorage.directoryURL.path,
            (cacheURL.path as NSString).appendingPathComponent("com.onevcat.Kingfisher.ImageCache.test-modified"))
        clearCaches([cache])
    }
    
    func testMaxCachePeriodInSecond() {
        cache.diskStorage.config.expiration = .seconds(1)
        XCTAssertEqual(cache.diskStorage.config.expiration.timeInterval, 1)
    }
    
    func testMaxMemorySize() {
        cache.memoryStorage.config.totalCostLimit = 1
        XCTAssert(cache.memoryStorage.config.totalCostLimit == 1, "maxMemoryCost should be able to be set.")
    }
    
    func testMaxDiskCacheSize() {
        cache.diskStorage.config.sizeLimit = 1
        XCTAssert(cache.diskStorage.config.sizeLimit == 1, "maxDiskCacheSize should be able to be set.")
    }
    
    func testClearDiskCache() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(testImage, original: testImageData, forKey: key, toDisk: true) { _ in
            self.cache.clearMemoryCache()
            let cacheResult = self.cache.imageCachedType(forKey: key)
            XCTAssertTrue(cacheResult.cached)
            XCTAssertEqual(cacheResult, .disk)
        
            self.cache.clearDiskCache {
                let cacheResult = self.cache.imageCachedType(forKey: key)
                XCTAssertFalse(cacheResult.cached)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler:nil)
    }
    
    func testClearDiskCacheAsync() async throws {
        let key = testKeys[0]
        try await cache.store(testImage, original: testImageData, forKey: key, toDisk: true)
        cache.clearMemoryCache()
        var cacheResult = self.cache.imageCachedType(forKey: key)
        XCTAssertTrue(cacheResult.cached)
        XCTAssertEqual(cacheResult, .disk)
        
        await cache.clearDiskCache()
        cacheResult = cache.imageCachedType(forKey: key)
        XCTAssertFalse(cacheResult.cached)
    }
    
    func testClearMemoryCache() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(testImage, original: testImageData, forKey: key, toDisk: true) { _ in
            self.cache.clearMemoryCache()
            self.cache.retrieveImage(forKey: key) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertEqual(result.value?.cacheType, .disk)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testClearMemoryCacheAsync() async throws {
        let key = testKeys[0]
        try await cache.store(testImage, original: testImageData, forKey: key, toDisk: true)
        cache.clearMemoryCache()
        let result = try await cache.retrieveImage(forKey: key)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.cacheType, .disk)
    }
    
    func testNoImageFound() {
        let exp = expectation(description: #function)
        cache.retrieveImage(forKey: testKeys[0]) { result in
            XCTAssertNotNil(result.value)
            XCTAssertNil(result.value!.image)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testNoImageFoundAsync() async throws {
        let result = try await cache.retrieveImage(forKey: testKeys[0])
        XCTAssertNil(result.image)
    }

    func testCachedFileDoesNotExist() {
        let URLString = testKeys[0]
        let url = URL(string: URLString)!

        let exists = cache.imageCachedType(forKey: url.cacheKey).cached
        XCTAssertFalse(exists)
    }
    
    func testStoreImageInMemory() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(testImage, forKey: key, toDisk: false) { _ in
            self.cache.retrieveImage(forKey: key) { result in
                XCTAssertNotNil(result.value?.image)
                XCTAssertEqual(result.value?.cacheType, .memory)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testStoreImageInMemoryAsync() async throws {
        let key = testKeys[0]
        try await cache.store(testImage, forKey: key, toDisk: false)
        let result = try await cache.retrieveImage(forKey: key)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.cacheType, .memory)
    }

    func testMemoryStorageCacheCost() async throws {
        XCTAssertEqual(cache.memoryStorageCacheCost, 0)

        try await cache.store(testImage, forKey: testKeys[0], toDisk: false)
        XCTAssertEqual(cache.memoryStorageCacheCost, testImage.kf.cost)

        try await cache.store(testImage, forKey: testKeys[1], toDisk: false)
        XCTAssertEqual(cache.memoryStorageCacheCost, testImage.kf.cost * 2)

        cache.clearMemoryCache()
        XCTAssertEqual(cache.memoryStorageCacheCost, 0)
    }

    func testStoreGIFToDiskWithNilOriginalShouldPreserveGIFFormat() {
        struct TestProcessor: ImageProcessor {
            let identifier: String = "com.onevcat.KingfisherTests.TestProcessor"
            func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
                switch item {
                case .image(let image): return image
                case .data(let data): return DefaultImageProcessor.default.process(item: .data(data), options: options)
                }
            }
        }

        let exp = expectation(description: #function)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: .init())!
        XCTAssertEqual(image.kf.gifRepresentation()?.kf.imageFormat, .GIF)

        let options = KingfisherParsedOptionsInfo([.processor(TestProcessor())])
        let key = "test-gif"
        cache.store(image, original: nil, forKey: key, options: options, toDisk: true) { _ in
            do {
                let storedKey = key.computedKey(with: TestProcessor().identifier)
                let storedData = try self.cache.diskStorage.value(forKey: storedKey)
                XCTAssertEqual(storedData?.kf.imageFormat, .GIF)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }

    func testCopyKingfisherStateShouldKeepEmbeddedGIFDataForDiskCache() {
        struct TestProcessor: ImageProcessor {
            let identifier: String = "com.onevcat.KingfisherTests.TestProcessor.CopyState"
            func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
                switch item {
                case .image(let image):
                    #if os(macOS)
                    guard let cgImage = image.kf.cgImage else { return image }
                    let newImage = KFCrossPlatformImage(cgImage: cgImage, size: image.kf.size)
                    image.kf.copyKingfisherState(to: newImage)
                    return newImage
                    #else
                    guard let cgImage = image.cgImage else { return image }
                    let newImage = KFCrossPlatformImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
                    image.kf.copyKingfisherState(to: newImage)
                    return newImage
                    #endif
                case .data(let data):
                    return DefaultImageProcessor.default.process(item: .data(data), options: options)
                }
            }
        }

        let exp = expectation(description: #function)
        let image = KingfisherWrapper<KFCrossPlatformImage>.animatedImage(data: testImageGIFData, options: .init())!
        XCTAssertEqual(image.kf.gifRepresentation()?.kf.imageFormat, .GIF)

        let options = KingfisherParsedOptionsInfo([.processor(TestProcessor())])
        let key = "test-gif-copy-state"
        cache.store(image, original: nil, forKey: key, options: options, toDisk: true) { _ in
            do {
                let storedKey = key.computedKey(with: TestProcessor().identifier)
                let storedData = try self.cache.diskStorage.value(forKey: storedKey)
                XCTAssertEqual(storedData?.kf.imageFormat, .GIF)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
            exp.fulfill()
        }

        waitForExpectations(timeout: 3, handler: nil)
    }
    
    private func storedDiskData(
        _ image: KFCrossPlatformImage, original: Data, options: KingfisherOptionsInfo
    ) async throws -> Data? {
        let key = UUID().uuidString
        let options = KingfisherParsedOptionsInfo(options)
        // Storing to disk throws when the image cannot be serialized.
        try? await cache.store(image, original: original, forKey: key, options: options)
        return try cache.diskStorage.value(forKey: key.computedKey(with: options.cacheProcessorIdentifier))
    }

    func testStoreStillImageProcessedFromGIF() async throws {
        let processors: [any ImageProcessor] = [
            ResizingImageProcessor(referenceSize: CGSize(width: 8, height: 8)),
            DownsamplingImageProcessor(size: CGSize(width: 8, height: 8)),
            RoundCornerImageProcessor(cornerRadius: 4)
        ]
        var preferOriginal = DefaultCacheSerializer()
        preferOriginal.preferCacheOriginalData = true

        for processor in processors {
            let options: KingfisherOptionsInfo = [.processor(processor)]
            let image = try XCTUnwrap(
                processor.process(item: .data(testImageGIFData), options: KingfisherParsedOptionsInfo(options)))

            let data = try await storedDiskData(image, original: testImageGIFData, options: options)
            XCTAssertEqual(data?.kf.imageFormat, .PNG, processor.identifier)
            XCTAssertEqual(data.flatMap { KFCrossPlatformImage(data: $0) }?.kf.size, image.kf.size)

            // The processor runs again on the original data when the image is loaded.
            let original = try await storedDiskData(
                image, original: testImageGIFData, options: options + [.cacheSerializer(preferOriginal)])
            XCTAssertEqual(original, testImageGIFData)
        }
    }

    // PNG would keep only the first frame of these images.
    func testStoreDoesNotReplaceAnimatedGIFWithStillImage() async throws {
        struct FrameSource: ImageFrameSource {
            let source: any ImageFrameSource
            var data: Data? { nil }
            var frameCount: Int { source.frameCount }
            func frame(at index: Int, maxSize: CGSize?) -> CGImage? { source.frame(at: index, maxSize: maxSize) }
            func duration(at index: Int) -> TimeInterval { source.duration(at: index) }
        }
        let processed: KingfisherOptionsInfo = [.processor(SimpleProcessor())]
        let gif = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
            data: testImageGIFData, options: .init()))
        let gifData = try await storedDiskData(gif, original: testImageGIFData, options: processed)
        XCTAssertEqual(gifData, testImageGIFData)

        let source = FrameSource(source: try XCTUnwrap(gif.kf.frameSource))
        for preloadAll in [false, true] {
            let image = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.animatedImage(
                source: source, options: .init(preloadAll: preloadAll)))
            let data = try await storedDiskData(image, original: testImageGIFData, options: processed)
            XCTAssertNil(data)
        }

        // Without a processor, the still image must not be stored under the key of the original GIF.
        let still = try XCTUnwrap(KFCrossPlatformImage(data: testImageGIFData))
        for options in [[], [.preferHighDynamicRange]] as [KingfisherOptionsInfo] {
            let data = try await storedDiskData(still, original: testImageGIFData, options: options)
            XCTAssertNil(data)
        }
    }

    func testStoreMultipleImages() {
        let exp = expectation(description: #function)
        storeMultipleImages {
            let diskCachePath = self.cache.diskStorage.directoryURL.path
            var files: [String] = []
            do {
                files = try FileManager.default.contentsOfDirectory(atPath: diskCachePath)
            } catch _ {
                XCTFail()
            }
            XCTAssertEqual(files.count, testKeys.count)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testStoreMultipleImagesAsync() async throws {
        await storeMultipleImages()
    
        let diskCachePath = cache.diskStorage.directoryURL.path
        let files = try FileManager.default.contentsOfDirectory(atPath: diskCachePath)
        XCTAssertEqual(files.count, testKeys.count)
    }
    
    func testCachedFileExists() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let url = URL(string: key)!
        
        let exists = cache.imageCachedType(forKey: url.cacheKey).cached
        XCTAssertFalse(exists)
        
        cache.retrieveImage(forKey: key) { result in
            switch result {
            case .success(let value):
                XCTAssertNil(value.image)
                XCTAssertEqual(value.cacheType, .none)
            case .failure:
                XCTFail()
                return
            }

            self.cache.store(testImage, forKey: key, toDisk: true) { _ in
                self.cache.retrieveImage(forKey: key) { result in

                    XCTAssertNotNil(result.value?.image)
                    XCTAssertEqual(result.value?.cacheType, .memory)

                    self.cache.clearMemoryCache()
                    self.cache.retrieveImage(forKey: key) { result in
                        XCTAssertNotNil(result.value?.image)
                        XCTAssertEqual(result.value?.cacheType, .disk)

                        exp.fulfill()
                    }
                }
            }
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testCachedFileExistsAsync() async throws {
        let key = testKeys[0]
        let url = URL(string: key)!
        
        let exists = cache.imageCachedType(forKey: url.cacheKey).cached
        XCTAssertFalse(exists)
        
        var result = try await cache.retrieveImage(forKey: key)
        XCTAssertNil(result.image)
        XCTAssertEqual(result.cacheType, .none)
        
        try await cache.store(testImage, forKey: key, toDisk: true)
        
        result = try await cache.retrieveImage(forKey: key)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.cacheType, .memory)
        
        cache.clearMemoryCache()
        
        result = try await cache.retrieveImage(forKey: key)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.cacheType, .disk)
    }

    func testCachedFileWithCustomPathExtensionExists() {
        cache.diskStorage.config.pathExtension = "jpg"
        let exp = expectation(description: #function)
        
        let key = testKeys[0]
        let url = URL(string: key)!

        cache.store(testImage, forKey: key, toDisk: true) { _ in
            let cachePath = self.cache.cachePath(forKey: url.cacheKey)
            XCTAssertTrue(cachePath.hasSuffix(".jpg"))
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testCachedFileWithCustomPathExtensionExistsAsync() async throws {
        cache.diskStorage.config.pathExtension = "jpg"
        let key = testKeys[0]
        let url = URL(string: key)!
        try await cache.store(testImage, forKey: key, toDisk: true)
        let cachePath = self.cache.cachePath(forKey: url.cacheKey)
        XCTAssertTrue(cachePath.hasSuffix(".jpg"))
    }
  
    @MainActor func testCachedImageIsFetchedSynchronouslyFromTheMemoryCache() {
        cache.store(testImage, forKey: testKeys[0], toDisk: false)
        var image: KFCrossPlatformImage? = nil
        cache.retrieveImage(forKey: testKeys[0]) { result in
            MainActor.assumeIsolated {
                image = try? result.get().image
            }
        }
        XCTAssertEqual(testImage, image)
    }
    
    func testCachedImageIsFetchedSynchronouslyFromTheMemoryCacheAsync() async throws {
        try await cache.store(testImage, forKey: testKeys[0], toDisk: false)
        let result = try await cache.retrieveImage(forKey: testKeys[0])
        XCTAssertEqual(testImage, result.image)
    }

    func testIsImageCachedForKey() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        XCTAssertFalse(cache.imageCachedType(forKey: key).cached)
        cache.store(testImage, original: testImageData, forKey: key, toDisk: true) { _ in
            XCTAssertTrue(self.cache.imageCachedType(forKey: key).cached)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testIsImageCachedForKeyAsync() async throws {
        let key = testKeys[0]
        XCTAssertFalse(cache.imageCachedType(forKey: key).cached)
        try await cache.store(testImage, original: testImageData, forKey: key, toDisk: true)
        XCTAssertTrue(cache.imageCachedType(forKey: key).cached)
    }
    
    func testCleanDiskCacheNotification() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let clock = TestClock().install()

        cache.diskStorage.config.expiration = .seconds(1)

        let selfCache = self.cache
        cache.store(testImage, original: testImageData, forKey: key, toDisk: true) { _ in
            self.observer = NotificationCenter.default.addObserver(
                forName: .KingfisherDidCleanDiskCache,
                object: self.cache,
                queue: .main
            ) { noti in
                let receivedCache = noti.object as? ImageCache
                XCTAssertNotNil(receivedCache)
                XCTAssertTrue(receivedCache === selfCache)
            
                guard let hashes = noti.userInfo?[KingfisherDiskCacheCleanedHashKey] as? [String] else {
                    XCTFail("Notification should contains Strings in key 'KingfisherDiskCacheCleanedHashKey'")
                    exp.fulfill()
                    return
                }
            
                XCTAssertEqual(hashes.count, 1)
                XCTAssertEqual(hashes.first!, selfCache!.hash(forKey: key))
                exp.fulfill()
            }

            clock.advance(by: 2)
            self.cache.cleanExpiredDiskCache()
        }
        waitForExpectations(timeout: 5, handler: nil)
    }

    func testCleanExpiredDiskCacheCompletesWhenRemovingFileFails() async throws {
        try XCTSkipIf(geteuid() == 0, "File permissions are not effective for root.")

        let key = testKeys[0]
        try await cache.store(testImage, original: testImageData, forKey: key, toDisk: true)

        // Expire the cached file, then make the cache folder read-only, so the file cannot be removed.
        let directoryPath = cache.diskStorage.directoryURL.path
        try FileManager.default.setAttributes(
            [.modificationDate: Date.distantPast], ofItemAtPath: cache.cachePath(forKey: key))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directoryPath)
        addTeardownBlock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directoryPath)
        }

        // The completion reports that the cleaning is over, also when it could not remove everything.
        let cleaned = expectation(description: #function)
        cache.cleanExpiredDiskCache { cleaned.fulfill() }
        await fulfillment(of: [cleaned], timeout: 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.cachePath(forKey: key)))
    }
    
    func testCannotRetrieveCacheWithProcessorIdentifier() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let p = RoundCornerImageProcessor(cornerRadius: 40)
        cache.store(testImage, original: testImageData, forKey: key, toDisk: true) { _ in
            self.cache.retrieveImage(forKey: key, options: [.processor(p)]) { result in
                XCTAssertNotNil(result.value)
                XCTAssertNil(result.value!.image)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testCannotRetrieveCacheWithProcessorIdentifierAsync() async throws {
        let key = testKeys[0]
        let p = RoundCornerImageProcessor(cornerRadius: 40)
        try await cache.store(testImage, original: testImageData, forKey: key, toDisk: true)
        let result = try await cache.retrieveImage(forKey: key, options: [.processor(p)])
        XCTAssertNotNil(result)
        XCTAssertNil(result.image)
    }

    func testRetrieveCacheWithProcessorIdentifier() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let p = RoundCornerImageProcessor(cornerRadius: 40)
        cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            processorIdentifier: p.identifier,
            toDisk: true)
        {
            _ in
            self.cache.retrieveImage(forKey: key, options: [.processor(p)]) { result in
                XCTAssertNotNil(result.value?.image)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testRetrieveCacheWithProcessorIdentifierAsync() async throws {
        let key = testKeys[0]
        let p = RoundCornerImageProcessor(cornerRadius: 40)
        try await cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            processorIdentifier: p.identifier,
            toDisk: true
        )
        let result = try await cache.retrieveImage(forKey: key, options: [.processor(p)])
        XCTAssertNotNil(result.image)
    }

    func testDefaultCache() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let cache = ImageCache.default
        cache.store(testImage, forKey: key) { _ in
            XCTAssertTrue(cache.memoryStorage.isCached(forKey: key))
            XCTAssertTrue(cache.diskStorage.isCached(forKey: key))
            cleanDefaultCache()
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDefaultCacheAsync() async throws {
        let key = testKeys[0]
        let cache = ImageCache.default
        try await cache.store(testImage, forKey: key)
        XCTAssertTrue(cache.memoryStorage.isCached(forKey: key))
        XCTAssertTrue(cache.diskStorage.isCached(forKey: key))
        cleanDefaultCache()
    }
    
    func testRetrieveDiskCacheSynchronously() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(testImage, forKey: key, toDisk: true) { _ in
            var cacheType = self.cache.imageCachedType(forKey: key)
            XCTAssertEqual(cacheType, .memory)
            
            self.cache.memoryStorage.remove(forKey: key)
            cacheType = self.cache.imageCachedType(forKey: key)
            XCTAssertEqual(cacheType, .disk)
            
            let dispatched = LockIsolated(false)
            self.cache.retrieveImageInDiskCache(forKey: key, options:  [.loadDiskFileSynchronously]) {
                result in
                XCTAssertFalse(dispatched.value)
                exp.fulfill()
            }
            // This should be called after the completion handler above.
            dispatched.setValue(true)
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testRetrieveDiskCacheAsynchronously() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(testImage, forKey: key, toDisk: true) { _ in
            var cacheType = self.cache.imageCachedType(forKey: key)
            XCTAssertEqual(cacheType, .memory)
            
            self.cache.memoryStorage.remove(forKey: key)
            cacheType = self.cache.imageCachedType(forKey: key)
            XCTAssertEqual(cacheType, .disk)
            
            let dispatched = LockIsolated(false)
            self.cache.retrieveImageInDiskCache(forKey: key, options: nil) {
                result in
                XCTAssertTrue(dispatched.value)
                exp.fulfill()
            }
            // This should be called before the completion handler above.
            dispatched.setValue(true)
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

	#if os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)
	    func testModifierShouldOnlyApplyForFinalResultWhenMemoryLoad() {
	        let exp = expectation(description: #function)
	        let key = testKeys[0]
	        
	        let modifierCalled = LockIsolated(false)
	        let modifier = AnyImageModifier { image in
	            modifierCalled.setValue(true)
	            return image.withRenderingMode(.alwaysTemplate)
	        }
	        
	        cache.store(testImage, original: testImageData, forKey: key) { _ in
	            self.cache.retrieveImage(forKey: key, options: [.imageModifier(modifier)]) { result in
	                XCTAssertEqual(result.value?.image?.renderingMode, .automatic)
	                XCTAssertFalse(modifierCalled.value)
	                exp.fulfill()
	            }
	        }
	        waitForExpectations(timeout: 3, handler: nil)
	    }
	    
	    func testModifierShouldOnlyApplyForFinalResultWhenMemoryLoadAsync() async throws {
	        let key = testKeys[0]

	        let modifierCalled = LockIsolated(false)
	        let modifier = AnyImageModifier { image in
	            modifierCalled.setValue(true)
	            return image.withRenderingMode(.alwaysTemplate)
	        }

	        try await cache.store(testImage, original: testImageData, forKey: key)
	        let result = try await cache.retrieveImage(forKey: key, options: [.imageModifier(modifier)])
	        XCTAssertFalse(modifierCalled.value)
	        XCTAssertEqual(result.image?.renderingMode, .automatic)
	    }

	    func testModifierShouldOnlyApplyForFinalResultWhenDiskLoad() {
	        let exp = expectation(description: #function)
	        let key = testKeys[0]

	        let modifierCalled = LockIsolated(false)
	        let modifier = AnyImageModifier { image in
	            modifierCalled.setValue(true)
	            return image.withRenderingMode(.alwaysTemplate)
	        }

	        cache.store(testImage, original: testImageData, forKey: key) { _ in
	            self.cache.clearMemoryCache()
	            self.cache.retrieveImage(forKey: key, options: [.imageModifier(modifier)]) { result in
	                XCTAssertEqual(result.value?.image?.renderingMode, .automatic)
	                XCTAssertFalse(modifierCalled.value)
	                exp.fulfill()
	            }
	        }
	        waitForExpectations(timeout: 3, handler: nil)
	    }
	    
	    func testModifierShouldOnlyApplyForFinalResultWhenDiskLoadAsync() async throws {
	        let key = testKeys[0]
	        let modifierCalled = LockIsolated(false)
	        let modifier = AnyImageModifier { image in
	            modifierCalled.setValue(true)
	            return image.withRenderingMode(.alwaysTemplate)
	        }
	        
	        try await cache.store(testImage, original: testImageData, forKey: key)
	        cache.clearMemoryCache()
	        let result = try await cache.retrieveImage(forKey: key, options: [.imageModifier(modifier)])
	        XCTAssertFalse(modifierCalled.value)
	        // The renderingMode is expected to be the default value `.automatic`. The image modifier should only apply to
	        // the image manager result.
	        XCTAssertEqual(result.image?.renderingMode, .automatic)
	    }
	#endif
    
    func testStoreToMemoryWithExpiration() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let clock = TestClock().install()
        cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            options: KingfisherParsedOptionsInfo([.memoryCacheExpiration(.seconds(1))]),
            toDisk: true)
        {
            _ in
            XCTAssertEqual(self.cache.imageCachedType(forKey: key), .memory)
            clock.advance(by: 2)
            XCTAssertEqual(self.cache.imageCachedType(forKey: key), .disk)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5, handler: nil)
    }
    
    func testStoreToMemoryWithExpirationAsync() async throws {
        let key = testKeys[0]
        let clock = TestClock().install()
        try await cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            options: KingfisherParsedOptionsInfo([.memoryCacheExpiration(.seconds(1))]),
            toDisk: true
        )
        XCTAssertEqual(self.cache.imageCachedType(forKey: key), .memory)
        // After the memory expiration, the cache only remains on disk.
        clock.advance(by: 2)
        XCTAssertEqual(self.cache.imageCachedType(forKey: key), .disk)
    }
    
    func testStoreToDiskWithExpiration() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            options: KingfisherParsedOptionsInfo([.diskCacheExpiration(.expired)]),
            toDisk: true)
        {
            _ in
            XCTAssertEqual(self.cache.imageCachedType(forKey: key), .memory)
            self.cache.clearMemoryCache()
            XCTAssertEqual(self.cache.imageCachedType(forKey: key), .none)
            exp.fulfill()
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testStoreToDiskWithExpirationAsync() async throws {
        let key = testKeys[0]
        try await cache.store(
            testImage,
            original: testImageData,
            forKey: key,
            options: KingfisherParsedOptionsInfo([.diskCacheExpiration(.expired)]),
            toDisk: true
        )
        
        XCTAssertEqual(self.cache.imageCachedType(forKey: key), .memory)
        self.cache.clearMemoryCache()
        XCTAssertEqual(self.cache.imageCachedType(forKey: key), .none)
    }

    func testCalculateDiskStorageSize() {
        let exp = expectation(description: #function)
        cache.calculateDiskStorageSize { result in
            switch result {
            case .success(let size):
                XCTAssertEqual(size, 0)
                self.storeMultipleImages {
                    self.cache.calculateDiskStorageSize { result in
                        switch result {
                        case .success(let size):
                            XCTAssertEqual(size, UInt(testImagePNGData.count * testKeys.count))
                        case .failure:
                            XCTAssert(false)
                        }
                        exp.fulfill()
                    }
                }
            case .failure:
                XCTAssert(false)
                exp.fulfill()
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDiskCacheStillWorkWhenFolderDeletedExternally() {
        let exp = expectation(description: #function)
        let key = testKeys[0]
        let url = URL(string: key)!
        
        let exists = cache.imageCachedType(forKey: url.cacheKey)
        XCTAssertEqual(exists, .none)
        
        cache.store(testImage, forKey: key, toDisk: true) { _ in
            self.cache.retrieveImage(forKey: key) { result in

                XCTAssertNotNil(result.value?.image)
                XCTAssertEqual(result.value?.cacheType, .memory)

                self.cache.clearMemoryCache()
                self.cache.retrieveImage(forKey: key) { result in
                    XCTAssertNotNil(result.value?.image)
                    XCTAssertEqual(result.value?.cacheType, .disk)
                    self.cache.clearMemoryCache()
                    
                    try! FileManager.default.removeItem(at: self.cache.diskStorage.directoryURL)
                    
                    let exists = self.cache.imageCachedType(forKey: url.cacheKey)
                    XCTAssertEqual(exists, .none)
                    
                    self.cache.store(testImage, forKey: key, toDisk: true) { _ in
                        self.cache.clearMemoryCache()
                        let cacheType = self.cache.imageCachedType(forKey: url.cacheKey)
                        XCTAssertEqual(cacheType, .disk)
                        exp.fulfill()
                    }
                }
            }
        }
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDiskCacheCalculateSizeWhenFolderDeletedExternally() {
        let exp = expectation(description: #function)
        
        let key = testKeys[0]
        
        cache.calculateDiskStorageSize { result in
            XCTAssertEqual(result.value, 0)
            
            self.cache.store(testImage, forKey: key, toDisk: true) { _ in
                self.cache.calculateDiskStorageSize { result in
                    XCTAssertEqual(result.value, UInt(testImagePNGData.count))
                    
                    try! FileManager.default.removeItem(at: self.cache.diskStorage.directoryURL)
                    self.cache.calculateDiskStorageSize { result in
                        XCTAssertEqual(result.value, 0)
                        exp.fulfill()
                    }
                    
                }
            }
        }
        waitForExpectations(timeout: 3, handler: nil)
    }

    func testCalculateDiskStorageSizeAsync() async throws {
        let size = try await cache.diskStorageSize
        XCTAssertEqual(size, 0)
        await storeMultipleImages()
        let newSize = try await cache.diskStorageSize
        XCTAssertEqual(newSize, UInt(testImagePNGData.count * testKeys.count))
    }
    
    func testStoreFileWithForcedExtension() async throws {
        let key = testKeys[0]
        try await cache.store(testImage, forKey: key, forcedExtension: "jpg", toDisk: true)
    
        let pathWithoutExtension = cache.cachePath(forKey: key)
        XCTAssertFalse(FileManager.default.fileExists(atPath: pathWithoutExtension))
        
        let pathWithExtension = cache.cachePath(forKey: key, forcedExtension: "jpg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: pathWithExtension))
        
        XCTAssertEqual(cache.imageCachedType(forKey: key), .memory)
        XCTAssertEqual(cache.imageCachedType(forKey: key, forcedExtension: "jpg"), .memory)
        
        cache.clearMemoryCache()
        XCTAssertEqual(cache.imageCachedType(forKey: key), .none)
        XCTAssertEqual(cache.imageCachedType(forKey: key, forcedExtension: "jpg"), .disk)
    }
    
    func testPossibleCacheFileURLIfOnDiskNotCached() {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url)
        
        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .heic
        )
            
        // Not cached
        XCTAssertNil(fileURL)
    }
    
    func testPossibleCacheFileURLIfOnDiskCachedWithWrongFileType() async throws {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url, fileType: .heic)
        
        // Cache without a file type extension
        try await cache.storeToDisk(
            testImageData,
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier
        )
        
        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .heic
        )
            
        // Not cached
        XCTAssertNil(fileURL)
    }
    
    func testPossibleCacheFileURLIfOnDiskCachedWithExplicitFileType() async throws {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url, fileType: .heic)
        
        // Cache without a file type extension
        try await cache.storeToDisk(
            testImageData,
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            forcedExtension: "heic"
        )
        
        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .heic
        )

        let result = try XCTUnwrap(fileURL)
        XCTAssertTrue(result.absoluteString.hasSuffix(".heic"))
    }
    
    func testPossibleCacheFileURLIfOnDiskCachedGuessingFileTypeNotHit() async throws {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url, fileType: .heic)

        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .other("")
        )

        XCTAssertNil(fileURL)
    }
    
    func testPossibleCacheFileURLIfOnDiskCachedGuessingFileType() async throws {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url, fileType: .heic)
        
        // Cache without a file type extension
        try await cache.storeToDisk(
            testImageData,
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            forcedExtension: "heic"
        )
        
        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .other("")
        )

        let result = try XCTUnwrap(fileURL)
        XCTAssertTrue(result.absoluteString.hasSuffix(".heic"))
    }
    
    func testPossibleCacheFileURLIfOnDiskCachedArbitraryFileType() async throws {
        let url = URL(string: "https://example.com/photo")!
        let resource = LivePhotoResource(downloadURL: url, fileType: .heic)
        
        // Cache without a file type extension
        try await cache.storeToDisk(
            testImageData,
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            forcedExtension: "myExt"
        )
        
        let fileURL = cache.possibleCacheFileURLIfOnDisk(
            forKey: resource.cacheKey,
            processorIdentifier: LivePhotoImageProcessor.default.identifier,
            referenceFileType: .other("myExt")
        )

        let result = try XCTUnwrap(fileURL)
        XCTAssertTrue(result.absoluteString.hasSuffix(".myExt"))
    }

    func testStoreToDiskWithWriteOptions() async throws {
        let key = "test-store-write-options-\(UUID().uuidString)"
        let initialData = "initial-data".data(using: .utf8)!
        let updatedData = "updated-data".data(using: .utf8)!

        try await cache.storeToDisk(initialData, forKey: key)
        XCTAssertEqual(try cache.diskStorage.value(forKey: key), initialData)

        do {
            try await cache.storeToDisk(
                updatedData,
                forKey: key,
                writeOptions: .withoutOverwriting
            )
            XCTFail("Expected cannotCreateCacheFile error")
        } catch let error as KingfisherError {
            guard case .cacheError(reason: .cannotCreateCacheFile) = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }

        XCTAssertEqual(try cache.diskStorage.value(forKey: key), initialData)
    }

#if !os(macOS) && !os(watchOS)
    func testKingfisherWrapperUIApplicationSharedReturnsNilInUnitTest() {
        // UIApplication.shared is not available in some Unit Tests contexts.
        // This tests that accessing it via KingfisherWrapper does not cause a crash.
        XCTAssertNil(KingfisherWrapper<UIApplication>.shared)
    }
#endif

    // MARK: - Helper
    private func storeMultipleImages(_ completionHandler: @escaping () -> Void) {
        let group = DispatchGroup()
        testKeys.forEach {
            group.enter()
            cache.store(testImage, original: testImageData, forKey: $0, toDisk: true) { _ in
                group.leave()
            }
        }
        group.notify(queue: .main, execute: completionHandler)
    }
    
    private func storeMultipleImages() async {
        await withCheckedContinuation {
            storeMultipleImages($0.resume)
        }
    }
}

@dynamicMemberLookup
public final class LockIsolated<Value>: @unchecked Sendable {
  private var _value: Value
  private let lock = NSRecursiveLock()

  /// Initializes lock-isolated state around a value.
  ///
  /// - Parameter value: A value to isolate with a lock.
  public init(_ value: @autoclosure @Sendable () throws -> Value) rethrows {
    self._value = try value()
  }

  public subscript<Subject: Sendable>(dynamicMember keyPath: KeyPath<Value, Subject>) -> Subject {
    self.lock.sync {
      self._value[keyPath: keyPath]
    }
  }

  /// Perform an operation with isolated access to the underlying value.
  ///
  /// Useful for modifying a value in a single transaction.
  ///
  /// ```swift
  /// // Isolate an integer for concurrent read/write access:
  /// var count = LockIsolated(0)
  ///
  /// func increment() {
  ///   // Safely increment it:
  ///   self.count.withValue { $0 += 1 }
  /// }
  /// ```
  ///
  /// - Parameter operation: An operation to be performed on the underlying value with a lock.
  /// - Returns: The result of the operation.
  public func withValue<T: Sendable>(
    _ operation: @Sendable (inout Value) throws -> T
  ) rethrows -> T {
    try self.lock.sync {
      var value = self._value
      defer { self._value = value }
      return try operation(&value)
    }
  }

  /// Overwrite the isolated value with a new value.
  ///
  /// ```swift
  /// // Isolate an integer for concurrent read/write access:
  /// var count = LockIsolated(0)
  ///
  /// func reset() {
  ///   // Reset it:
  ///   self.count.setValue(0)
  /// }
  /// ```
  ///
  /// > Tip: Use ``withValue(_:)`` instead of ``setValue(_:)`` if the value being set is derived
  /// > from the current value. That is, do this:
  /// >
  /// > ```swift
  /// > self.count.withValue { $0 += 1 }
  /// > ```
  /// >
  /// > ...and not this:
  /// >
  /// > ```swift
  /// > self.count.setValue(self.count + 1)
  /// > ```
  /// >
  /// > ``withValue(_:)`` isolates the entire transaction and avoids data races between reading and
  /// > writing the value.
  ///
  /// - Parameter newValue: The value to replace the current isolated value with.
  public func setValue(_ newValue: @autoclosure @Sendable () throws -> Value) rethrows {
    try self.lock.sync {
      self._value = try newValue()
    }
  }
}

final class ImageCacheAsyncCachedTypeTests: XCTestCase {

    var cache: ImageCache!

    override func setUp() {
        super.setUp()

        let uuid = UUID().uuidString
        cache = ImageCache(name: "test-\(uuid)")
    }

    override func tearDown() {
        clearCaches([cache])
        cache = nil

        super.tearDown()
    }

    func testImageCachedTypeAsyncMemoryHit() {
        let expectation = expectation(description: "memory hit")
        let key = "memory-hit"
        let computedKey = key.computedKey(with: DefaultImageProcessor.default.identifier)

        cache.memoryStorage.store(value: testImage, forKey: computedKey)

        cache.imageCachedTypeAsync(forKey: key, callbackQueue: .untouch) { type in
            XCTAssertEqual(type, .memory)
            XCTAssertTrue(Thread.isMainThread)
            expectation.fulfill()
        }

        waitForExpectations(timeout: 2)
    }

    func testImageCachedTypeAsyncDiskHitRunsOffMainThreadWhenCallbackUntouch() {
        let expectation = expectation(description: "disk hit")
        let key = "disk-hit"
        let computedKey = key.computedKey(with: DefaultImageProcessor.default.identifier)

        try? cache.diskStorage.store(value: testImageData, forKey: computedKey, expiration: .never)

        cache.imageCachedTypeAsync(forKey: key, callbackQueue: .untouch) { type in
            XCTAssertEqual(type, .disk)
            XCTAssertFalse(Thread.isMainThread)
            expectation.fulfill()
        }

        waitForExpectations(timeout: 2)
    }

    func testImageCachedTypeAsyncNone() {
        let expectation = expectation(description: "none")
        let key = "missing"

        cache.imageCachedTypeAsync(forKey: key, callbackQueue: .untouch) { type in
            XCTAssertEqual(type, .none)
            expectation.fulfill()
        }

        waitForExpectations(timeout: 2)
    }

    func testImageCachedTypeAsyncDeliversOnMainQueueWhenRequested() {
        let expectation = expectation(description: "main callback")
        let key = "main-callback"
        let computedKey = key.computedKey(with: DefaultImageProcessor.default.identifier)

        try? cache.diskStorage.store(value: testImageData, forKey: computedKey, expiration: .never)

        DispatchQueue.global().async {
            self.cache.imageCachedTypeAsync(forKey: key, callbackQueue: .mainAsync) { type in
                XCTAssertEqual(type, .disk)
                XCTAssertTrue(Thread.isMainThread)
                expectation.fulfill()
            }
        }

        waitForExpectations(timeout: 2)
    }

    func testImageCachedTypeAsyncAwaitReturns() async {
        let key = "async-await"
        let computedKey = key.computedKey(with: DefaultImageProcessor.default.identifier)
        try? cache.diskStorage.store(value: testImageData, forKey: computedKey, expiration: .never)

        let type = await cache.imageCachedTypeAsync(forKey: key)
        XCTAssertEqual(type, .disk)
    }
}

extension LockIsolated where Value: Sendable {
  /// The lock-isolated value.
  public var value: Value {
    self.lock.sync {
      self._value
    }
  }
}

extension NSRecursiveLock {
  @inlinable @discardableResult
  @_spi(Internals) public func sync<R>(work: () throws -> R) rethrows -> R {
    self.lock()
    defer { self.unlock() }
    return try work()
  }
}

extension ImageCacheTests {
    private final class MemoryAllowance: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        private let first: Int?
        init(_ first: Int?) { self.first = first }
        var reads: Int {
            lock.lock(); defer { lock.unlock() }
            return count
        }
        func next() -> Int? {
            lock.lock(); defer { lock.unlock() }
            count += 1
            return count == 1 ? first : 0
        }
        var policy: CacheSerializationMemoryPolicy { .init(availableMemory: { self.next() }) }
    }

    private func serializers(_ policy: CacheSerializationMemoryPolicy) -> [any CacheSerializer] {
        var standard = DefaultCacheSerializer()
        standard.memoryPolicy = policy
        return [standard] + [FormatIndicatedCacheSerializer.png, .jpeg, .gif].map {
            var serializer = $0
            serializer.memoryPolicy = policy
            return serializer
        }
    }

    func testSerializationMemoryRefusalDoesNotFallbackToOriginal() {
        let original = testImagePNGData
        for serializer in serializers(.init(availableMemory: { 0 })) {
            XCTAssertNil(serializer.data(with: testImage, original: original))
            XCTAssertNil(serializer.data(with: testImage, original: nil))
        }
    }

    func testSerializationMemoryDecisionIsMadeOnce() throws {
        let original = testImagePNGData
        let image = try XCTUnwrap(ResizingImageProcessor(referenceSize: CGSize(width: 8, height: 8))
            .process(item: .image(testImage), options: KingfisherParsedOptionsInfo(nil)))
        for index in 0..<4 {
            let allowance = MemoryAllowance(Int.max)
            let serializer = serializers(allowance.policy)[index]
            let data = try XCTUnwrap(serializer.data(with: image, original: original))
            let decoded = try XCTUnwrap(KFCrossPlatformImage(data: data))
            XCTAssertEqual(decoded.size, image.size)
            XCTAssertEqual(allowance.reads, 1)
        }
    }

    func testSerializationMemoryPolicyPreservesDataReuse() throws {
        let allowance = MemoryAllowance(0)
        var standard = DefaultCacheSerializer()
        standard.memoryPolicy = allowance.policy
        standard.preferCacheOriginalData = true
        XCTAssertEqual(standard.data(with: testImage, original: testImagePNGData), testImagePNGData)
        let gif = try XCTUnwrap(KingfisherWrapper<KFCrossPlatformImage>.image(
            data: testImageGIFData, options: KingfisherParsedOptionsInfo(nil).imageCreatingOptions))
        standard.preferCacheOriginalData = false
        XCTAssertEqual(standard.data(with: gif, original: nil), testImageGIFData)
        var serializer = FormatIndicatedCacheSerializer.gif
        serializer.memoryPolicy = allowance.policy
        XCTAssertEqual(serializer.data(with: gif, original: nil), testImageGIFData)
        XCTAssertEqual(allowance.reads, 0)
    }

    func testSerializationMemoryPolicyDoesNotAffectPublicEncodingOrDefaults() {
        let policy = CacheSerializationMemoryPolicy(availableMemory: { 0 })
        XCTAssertFalse(policy.allowsSerialization(of: testImage))
        XCTAssertNotNil(testImage.kf.pngRepresentation())
        XCTAssertNotNil(testImage.kf.jpegRepresentation(compressionQuality: 1))
        XCTAssertNotNil(testImage.kf.data(format: .unknown))
        XCTAssertNotNil(DefaultCacheSerializer.default.data(with: testImage, original: nil))
        XCTAssertNotNil(FormatIndicatedCacheSerializer.png.data(with: testImage, original: nil))
        XCTAssertTrue(CacheSerializationMemoryPolicy(availableMemory: { nil }).allowsSerialization(of: testImage))
    }

    func testSerializationMemoryPolicyBoundary() throws {
        let cgImage = try XCTUnwrap(testImage.kf.cgImage)
        let estimate = max(cgImage.bytesPerRow, cgImage.width * 4) * cgImage.height * 2
        XCTAssertTrue(CacheSerializationMemoryPolicy(availableMemory: { estimate }).allowsSerialization(of: testImage))
        XCTAssertFalse(CacheSerializationMemoryPolicy(availableMemory: { estimate - 1 }).allowsSerialization(of: testImage))
        XCTAssertFalse(CacheSerializationMemoryPolicy(availableMemory: { -1 }).allowsSerialization(of: testImage))
    }

    func testSerializationMemoryRefusalKeepsMemoryCacheAndReportsDiskFailure() {
        var serializer = FormatIndicatedCacheSerializer.png
        serializer.memoryPolicy = .init(availableMemory: { 0 })
        let options = KingfisherParsedOptionsInfo([.cacheSerializer(serializer)])
        let stored = expectation(description: "Store completes")
        cache.store(testImage, original: testImagePNGData, forKey: "refused", options: options) { result in
            switch result.diskCacheResult {
            case .failure(.cacheError(reason: .cannotSerializeImage)): break
            default: XCTFail("Expected a serialization failure")
            }
            stored.fulfill()
        }
        wait(for: [stored], timeout: 3)
        XCTAssertNotNil(cache.retrieveImageInMemoryCache(forKey: "refused"))
        XCTAssertFalse(cache.diskStorage.isCached(forKey: "refused"))
    }

    func testSerializationMemoryDropPreservesProcessedDiskEntry() throws {
        let processor = ResizingImageProcessor(referenceSize: CGSize(width: 8, height: 8))
        let image = try XCTUnwrap(processor.process(item: .image(testImage), options: KingfisherParsedOptionsInfo(nil)))
        let allowance = MemoryAllowance(Int.max)
        var serializer = FormatIndicatedCacheSerializer.png
        serializer.memoryPolicy = allowance.policy
        let options = KingfisherParsedOptionsInfo([.processor(processor), .cacheSerializer(serializer)])
        let stored = expectation(description: "Stored")
        cache.store(image, original: testImagePNGData, forKey: "processed", options: options) { result in
            if case .failure(let error) = result.diskCacheResult { XCTFail("\(error)") }
            stored.fulfill()
        }
        wait(for: [stored], timeout: 3)
        cache.clearMemoryCache()
        let retrieved = expectation(description: "Retrieved")
        cache.retrieveImage(forKey: "processed", options: options) { result in
            XCTAssertEqual(result.value?.image?.size, image.size)
            XCTAssertEqual(result.value?.cacheType, .disk)
            retrieved.fulfill()
        }
        wait(for: [retrieved], timeout: 3)
        XCTAssertEqual(allowance.reads, 1)
    }
}
