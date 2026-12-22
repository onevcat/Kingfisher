//
//  ImageDataProcessor.swift
//  Kingfisher
//
//  Created by Wei Wang on 2018/10/11.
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

private let sharedProcessingQueue: CallbackQueue =
    .dispatch(DispatchQueue(label: "com.onevcat.Kingfisher.ImageDownloader.Process"))

// A queue's underlying dispatch queue does not capture its scheduling behavior. In particular,
// distinct operation queues can share an underlying queue or have none at all.
private enum ProcessingQueueKey: Hashable {
    case mainAsync, mainCurrentOrAsync, untouch
    case dispatch(ObjectIdentifier)
    case operationQueue(ObjectIdentifier)

    init(_ queue: CallbackQueue) {
        switch queue {
        case .mainAsync: self = .mainAsync
        case .mainCurrentOrAsync: self = .mainCurrentOrAsync
        case .untouch: self = .untouch
        case .dispatch(let queue): self = .dispatch(ObjectIdentifier(queue))
        case .operationQueue(let queue): self = .operationQueue(ObjectIdentifier(queue))
        }
    }
}

private struct ProcessedImageKey: Hashable {
    /// The cache identifier also tells whether the image is decoded as HDR.
    let processorIdentifier: String
    /// The bit pattern of the scale, so that every value including `nan` is equal to itself.
    let scale: UInt64
    let preloadAllAnimationData: Bool
    let onlyLoadFirstFrame: Bool

    init(_ options: KingfisherParsedOptionsInfo) {
        self.processorIdentifier = options.cacheProcessorIdentifier
        self.scale = Double(options.scaleFactor).bitPattern
        self.preloadAllAnimationData = options.preloadAllAnimationData
        self.onlyLoadFirstFrame = options.onlyLoadFirstFrame
    }
}

final class ImageDataProcessor: Sendable {
    private let data: Data
    private let callbacks: [SessionDataTask.TaskCallback]

    let onImageProcessed = Delegate<(Result<KFCrossPlatformImage, KingfisherError>, SessionDataTask.TaskCallback), Void>()

    init(data: Data, callbacks: [SessionDataTask.TaskCallback]) {
        self.data = data
        self.callbacks = callbacks
    }

    func process() {
        if callbacks.count == 1 {
            process(on: callbacks[0].options.processingQueue ?? sharedProcessingQueue)
            return
        }

        // Share decoded images only among requests that agree on where processing should run.
        let groups = Dictionary(grouping: callbacks) {
            ProcessingQueueKey($0.options.processingQueue ?? sharedProcessingQueue)
        }
        for group in groups.values {
            let queue = group[0].options.processingQueue ?? sharedProcessingQueue
            queue.execute { self.doProcess(group) }
        }
    }

    // Progressive decoding schedules each scan on the decoder's queue.
    func process(on queue: CallbackQueue) {
        queue.execute { self.doProcess(self.callbacks) }
    }

    private func doProcess(_ callbacks: [SessionDataTask.TaskCallback]) {
        var processedImages = [ProcessedImageKey: KFCrossPlatformImage]()
        for callback in callbacks {
            let processor = callback.options.processor
            let key = ProcessedImageKey(callback.options)
            var image = processedImages[key]
            if image == nil {
                image = processor.process(item: .data(data), options: callback.options)
                processedImages[key] = image
            }

            let result: Result<KFCrossPlatformImage, KingfisherError>
            if let image = image {
                let finalImage = callback.options.backgroundDecode ? image.kf.decoded : image
                result = .success(finalImage)
            } else {
                let error = KingfisherError.processorError(
                    reason: .processingFailed(processor: processor, item: .data(data)))
                result = .failure(error)
            }
            onImageProcessed.call((result, callback))
        }
    }
}
