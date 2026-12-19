//
//  UIButton+Kingfisher.swift
//  Kingfisher
//
//  Created by Wei Wang on 15/4/13.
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

#if !os(watchOS)

#if canImport(UIKit)
import UIKit

@MainActor
extension KingfisherWrapper where Base: UIButton {

    // MARK: Setting Image
    /// Sets an image to the button for a specified state with a source.
    ///
    /// - Parameters:
    ///   - source: The `Source` object contains information about the image.
    ///   - state: The button state to which the image should be set.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `resource`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested source, from either cache
    /// or network. Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    /// For a button that uses `UIButton.Configuration`, UIKit applies this image to `configuration.image` in the
    /// next configuration update. It is possible that `configuration.image` is not updated yet when
    /// `completionHandler` is called.
    ///
    @discardableResult
    public func setImage(
        with source: Source?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        let options = KingfisherParsedOptionsInfo(KingfisherManager.shared.defaultOptions + (options ?? .empty))
        return setImage(
            with: source,
            for: state,
            placeholder: placeholder,
            parsedOptions: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }
    
    /// Sets an image to the button for a specified state with a requested resource.
    ///
    /// - Parameters:
    ///   - resource: The `Resource` object contains information about the resource.
    ///   - state: The button state to which the image should be set.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `resource`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested resource, from either cache
    /// or network. Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    /// For a button that uses `UIButton.Configuration`, UIKit applies this image to `configuration.image` in the
    /// next configuration update. It is possible that `configuration.image` is not updated yet when
    /// `completionHandler` is called.
    ///
    @discardableResult
    public func setImage(
        with resource: (any Resource)?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        return setImage(
            with: resource?.convertToSource(),
            for: state,
            placeholder: placeholder,
            options: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler)
    }

    @discardableResult
    public func setImage(
        with source: Source?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        parsedOptions: KingfisherParsedOptionsInfo,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        return setImage(
            with: source,
            imageAccessor: ImagePropertyAccessor(
                setImage: { button, image, _ in
                    button.setImage(image, for: state)
                    // For a configuration-based button, UIKit copies the state image to `configuration.image`,
                    // but does not clear that copy when the normal image is removed.
                    if image == nil, state == .normal, button.configuration?.image != nil {
                        button.configuration?.image = nil
                    }
                },
                getImage: { button in
                    button.image(for: state) ?? button.configuration?.image
                }
            ),
            taskAccessor: TaskPropertyAccessor(
                setTaskIdentifier: { wrapper, identifier in
                    wrapper.setTaskIdentifier(identifier, for: state)
                },
                getTaskIdentifier: { wrapper in
                    wrapper.taskIdentifier(for: state)
                },
                setTask: { wrapper, task in
                    wrapper.imageTask = task
                },
                getTask: { $0.imageTask },
                getCancellationToken: { wrapper in
                    wrapper.imageCancellationToken
                },
                setCancellationToken: { wrapper, token in
                    wrapper.imageCancellationToken = token
                }
            ),
            placeholder: placeholder,
            parsedOptions: parsedOptions,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }

    // MARK: Cancelling Downloading Task
    
    /// Cancels the image download task of the button if it is running.
    /// Nothing will happen if the downloading has already finished.
    public func cancelImageDownloadTask() {
        imageTask?.cancel()
        imageCancellationToken?.cancel()
    }

    // MARK: Setting Background Image

    /// Sets a background image to the button for a specified state with a source.
    ///
    /// - Parameters:
    ///   - source: The `Source` object contains information about the image.
    ///   - state: The button state to which the image should be set.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `resource`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested source
    /// Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    /// - Important:
    /// UIKit ignores this image if the button uses `UIButton.Configuration`. For such a button, use
    /// `setConfigurationBackgroundImage(with:placeholder:options:progressBlock:completionHandler:)` instead.
    ///
    @discardableResult
    public func setBackgroundImage(
        with source: Source?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        let options = KingfisherParsedOptionsInfo(KingfisherManager.shared.defaultOptions + (options ?? .empty))
        return setBackgroundImage(
            with: source,
            for: state,
            placeholder: placeholder,
            parsedOptions: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }

    /// Sets a background image to the button for a specified state with a requested resource.
    ///
    /// - Parameters:
    ///   - resource: The `Resource` object contains information about the resource.
    ///   - state: The button state to which the image should be set.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `resource`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested resource, from either cache
    /// or network. Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    /// - Important:
    /// UIKit ignores this image if the button uses `UIButton.Configuration`. For such a button, use
    /// `setConfigurationBackgroundImage(with:placeholder:options:progressBlock:completionHandler:)` instead.
    ///
    @discardableResult
    public func setBackgroundImage(
        with resource: (any Resource)?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        return setBackgroundImage(
            with: resource?.convertToSource(),
            for: state,
            placeholder: placeholder,
            options: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler)
    }

    func setBackgroundImage(
        with source: Source?,
        for state: UIControl.State,
        placeholder: UIImage? = nil,
        parsedOptions: KingfisherParsedOptionsInfo,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        return setImage(
            with: source,
            imageAccessor: ImagePropertyAccessor(
                setImage: { button, image, _ in
                    button.setBackgroundImage(image, for: state)
                },
                getImage: { button in
                    button.backgroundImage(for: state)
                }
            ),
            taskAccessor: TaskPropertyAccessor(
                setTaskIdentifier: { wrapper, identifier in
                    wrapper.setBackgroundTaskIdentifier(identifier, for: state)
                },
                getTaskIdentifier: { wrapper in
                    wrapper.backgroundTaskIdentifier(for: state)
                },
                setTask: { wrapper, task in
                    wrapper.backgroundImageTask = task
                },
                getTask: { $0.backgroundImageTask },
                getCancellationToken: { wrapper in
                    wrapper.backgroundImageCancellationToken
                },
                setCancellationToken: { wrapper, token in
                    wrapper.backgroundImageCancellationToken = token
                }
            ),
            placeholder: placeholder,
            parsedOptions: parsedOptions,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }

    // MARK: Cancelling Background Downloading Task
    
    /// Cancels the background image download task of the button if it is running.
    /// Nothing will happen if the downloading has already finished.
    public func cancelBackgroundImageDownloadTask() {
        backgroundImageTask?.cancel()
        backgroundImageCancellationToken?.cancel()
    }
}

@MainActor
extension KingfisherWrapper where Base: UIButton {

    // MARK: Setting Configuration Background Image

    /// Sets the background image of the button's configuration with a source.
    ///
    /// - Parameters:
    ///   - source: The `Source` object contains information about the image.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `source`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// Use this method for a button that uses `UIButton.Configuration`. It sets the placeholder and the retrieved
    /// image to `configuration.background.image` of the button. UIKit ignores the background images that you set with
    /// `setBackgroundImage(with:for:)` on such a button.
    ///
    /// To set the foreground image of such a button, use `setImage(with:for:)`. UIKit applies that image to
    /// `configuration.image` in each configuration update, so you do not need a configuration-specific method for it.
    ///
    /// - Important:
    /// The button must have a non-`nil` `configuration` before you call this method. Otherwise, an assertion fails
    /// in debug builds, and the image is not shown.
    ///
    /// This method changes the current value of `configuration` once. It does not apply the image again in later
    /// configuration updates. If you replace `configuration` with a new value, for example in a
    /// `configurationUpdateHandler`, the image is removed. To keep the image, change the current configuration
    /// instead of creating a new one:
    ///
    /// ```swift
    /// button.configurationUpdateHandler = { button in
    ///     var configuration = button.configuration
    ///     configuration?.baseBackgroundColor = button.isHighlighted ? .systemGray : .systemBlue
    ///     button.configuration = configuration
    /// }
    /// ```
    ///
    /// A configuration has only one background image. To show different background images for different states,
    /// retrieve the images with `KingfisherManager` and set them in your `configurationUpdateHandler`.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested source, from either cache
    /// or network. Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    @discardableResult
    public func setConfigurationBackgroundImage(
        with source: Source?,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        let options = KingfisherParsedOptionsInfo(KingfisherManager.shared.defaultOptions + (options ?? .empty))
        return setConfigurationBackgroundImage(
            with: source,
            placeholder: placeholder,
            parsedOptions: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }

    /// Sets the background image of the button's configuration with a requested resource.
    ///
    /// - Parameters:
    ///   - resource: The `Resource` object contains information about the resource.
    ///   - placeholder: A placeholder to show while retrieving the image from the given `resource`.
    ///   - options: An options set to define image setting behaviors. See `KingfisherOptionsInfo` for more.
    ///   - progressBlock: Called when the image downloading progress gets updated. If the response does not contain an
    ///                    `expectedContentLength`, this block will not be called.
    ///   - completionHandler: Called when the image retrieved and set finished.
    /// - Returns: A task represents the image downloading.
    ///
    /// See `setConfigurationBackgroundImage(with:placeholder:options:progressBlock:completionHandler:)` that takes
    /// a `Source` for the requirements and the limitations of this method.
    ///
    /// - Note:
    /// Internally, this method will use `KingfisherManager` to get the requested resource, from either cache
    /// or network. Since this method will perform UI changes, you must call it from the main thread.
    /// Both `progressBlock` and `completionHandler` will be also executed in the main thread.
    ///
    @discardableResult
    public func setConfigurationBackgroundImage(
        with resource: (any Resource)?,
        placeholder: UIImage? = nil,
        options: KingfisherOptionsInfo? = nil,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        return setConfigurationBackgroundImage(
            with: resource?.convertToSource(),
            placeholder: placeholder,
            options: options,
            progressBlock: progressBlock,
            completionHandler: completionHandler)
    }

    func setConfigurationBackgroundImage(
        with source: Source?,
        placeholder: UIImage? = nil,
        parsedOptions: KingfisherParsedOptionsInfo,
        progressBlock: DownloadProgressBlock? = nil,
        completionHandler: (@MainActor @Sendable (Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) -> DownloadTask?
    {
        assert(
            base.configuration != nil,
            "[Kingfisher] `setConfigurationBackgroundImage` requires a button with a non-nil `configuration`."
        )
        return setImage(
            with: source,
            imageAccessor: ImagePropertyAccessor(
                setImage: { button, image, _ in
                    button.configuration?.background.image = image
                },
                getImage: { button in
                    button.configuration?.background.image
                }
            ),
            taskAccessor: TaskPropertyAccessor(
                setTaskIdentifier: { wrapper, identifier in
                    wrapper.configurationBackgroundTaskIdentifier = identifier
                },
                getTaskIdentifier: { wrapper in
                    wrapper.configurationBackgroundTaskIdentifier
                },
                setTask: { wrapper, task in
                    wrapper.configurationBackgroundImageTask = task
                },
                getTask: { $0.configurationBackgroundImageTask },
                getCancellationToken: { wrapper in
                    wrapper.configurationBackgroundImageCancellationToken
                },
                setCancellationToken: { wrapper, token in
                    wrapper.configurationBackgroundImageCancellationToken = token
                }
            ),
            placeholder: placeholder,
            parsedOptions: parsedOptions,
            progressBlock: progressBlock,
            completionHandler: completionHandler
        )
    }

    // MARK: Cancelling Configuration Background Downloading Task

    /// Cancels the configuration background image download task of the button if it is running.
    /// Nothing will happen if the downloading has already finished.
    public func cancelConfigurationBackgroundImageDownloadTask() {
        configurationBackgroundImageTask?.cancel()
        configurationBackgroundImageCancellationToken?.cancel()
    }
}

// MARK: - Associated Object
@MainActor private var taskIdentifierKey: Void?
@MainActor private var imageTaskKey: Void?
@MainActor private var imageCancellationTokenKey: Void?

// MARK: Properties
@MainActor
extension KingfisherWrapper where Base: UIButton {

    private typealias TaskIdentifier = Box<[UInt: Source.Identifier.Value]>
    
    public func taskIdentifier(for state: UIControl.State) -> Source.Identifier.Value? {
        return taskIdentifierInfo.value[state.rawValue]
    }

    private func setTaskIdentifier(_ identifier: Source.Identifier.Value?, for state: UIControl.State) {
        taskIdentifierInfo.value[state.rawValue] = identifier
    }
    
    private var taskIdentifierInfo: TaskIdentifier {
        return  getAssociatedObject(base, &taskIdentifierKey) ?? {
            setRetainedAssociatedObject(base, &taskIdentifierKey, $0)
            return $0
        } (TaskIdentifier([:]))
    }
    
    private var imageTask: DownloadTask? {
        get { return getAssociatedObject(base, &imageTaskKey) }
        nonmutating set { setRetainedAssociatedObject(base, &imageTaskKey, newValue)}
    }

    private var imageCancellationToken: CancellationToken? {
        get { getAssociatedObject(base, &imageCancellationTokenKey) }
        nonmutating set { setRetainedAssociatedObject(base, &imageCancellationTokenKey, newValue) }
    }
}


@MainActor private var backgroundTaskIdentifierKey: Void?
@MainActor private var backgroundImageTaskKey: Void?
@MainActor private var backgroundImageCancellationTokenKey: Void?

// MARK: Background Properties
@MainActor
extension KingfisherWrapper where Base: UIButton {
    
    public func backgroundTaskIdentifier(for state: UIControl.State) -> Source.Identifier.Value? {
        return backgroundTaskIdentifierInfo.value[state.rawValue]
    }
    
    private func setBackgroundTaskIdentifier(_ identifier: Source.Identifier.Value?, for state: UIControl.State) {
        backgroundTaskIdentifierInfo.value[state.rawValue] = identifier
    }
    
    private var backgroundTaskIdentifierInfo: TaskIdentifier {
        return  getAssociatedObject(base, &backgroundTaskIdentifierKey) ?? {
            setRetainedAssociatedObject(base, &backgroundTaskIdentifierKey, $0)
            return $0
        } (TaskIdentifier([:]))
    }
    
    private var backgroundImageTask: DownloadTask? {
        get { return getAssociatedObject(base, &backgroundImageTaskKey) }
        nonmutating set { setRetainedAssociatedObject(base, &backgroundImageTaskKey, newValue) }
    }

    private var backgroundImageCancellationToken: CancellationToken? {
        get { getAssociatedObject(base, &backgroundImageCancellationTokenKey) }
        nonmutating set { setRetainedAssociatedObject(base, &backgroundImageCancellationTokenKey, newValue) }
    }
}

@MainActor private var configurationBackgroundTaskIdentifierKey: Void?
@MainActor private var configurationBackgroundImageTaskKey: Void?
@MainActor private var configurationBackgroundImageCancellationTokenKey: Void?

// MARK: Configuration Background Properties
@MainActor
extension KingfisherWrapper where Base: UIButton {

    private var configurationBackgroundTaskIdentifier: Source.Identifier.Value? {
        get {
            let box: Box<Source.Identifier.Value>? = getAssociatedObject(base, &configurationBackgroundTaskIdentifierKey)
            return box?.value
        }
        nonmutating set {
            let box = newValue.map { Box($0) }
            setRetainedAssociatedObject(base, &configurationBackgroundTaskIdentifierKey, box)
        }
    }

    private var configurationBackgroundImageTask: DownloadTask? {
        get { return getAssociatedObject(base, &configurationBackgroundImageTaskKey) }
        nonmutating set { setRetainedAssociatedObject(base, &configurationBackgroundImageTaskKey, newValue) }
    }

    private var configurationBackgroundImageCancellationToken: CancellationToken? {
        get { getAssociatedObject(base, &configurationBackgroundImageCancellationTokenKey) }
        nonmutating set { setRetainedAssociatedObject(base, &configurationBackgroundImageCancellationTokenKey, newValue) }
    }
}
#endif

#endif
