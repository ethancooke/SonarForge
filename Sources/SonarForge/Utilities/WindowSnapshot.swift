import AppKit

/// Offline window capture for marketing assets / docs (no Screen Recording TCC).
///
/// Usage: launch with
///   `--export-window-snapshot <path.png>`
/// Optionally pair with `--autostart-engine` and a profile so the UI is populated.
///
/// Uses `NSView.cacheDisplay` on the window's theme frame. Modern liquid-glass
/// toolbar buttons rasterize as solid white pills via that path, so for export
/// we hide the real toolbar and install classic (non-glass) titlebar stand-ins
/// matching the centered engine pill and trailing Profiles / Bands controls.
enum WindowSnapshot {
    static var exportPath: String? {
        guard let i = CommandLine.arguments.firstIndex(of: "--export-window-snapshot"),
              CommandLine.arguments.indices.contains(i + 1) else { return nil }
        return CommandLine.arguments[i + 1]
    }

    static var isExportRequested: Bool { exportPath != nil }

    /// Captures the main window after layout and writes PNG to `path`.
    @MainActor
    static func captureMainWindow(to path: String) -> Bool {
        // Prefer the largest ordinary window (main UI), not About / menu-bar popover.
        let candidates = NSApp.windows.filter { window in
            window.isVisible
                && window.frame.width > 400
                && window.frame.height > 300
                && window.styleMask.contains(.titled)
        }
        guard let window = candidates.max(by: {
            $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
        }) else {
            fputs("WindowSnapshot: no suitable window\n", stderr)
            return false
        }

        // --- Normalize appearance before rasterizing ---
        let previousAppAppearance = NSApp.appearance
        let previousWindowAppearance = window.appearance
        let dark = NSAppearance(named: .darkAqua)
        NSApp.appearance = dark
        window.appearance = dark

        // Drop focus rings (keyboard focus draws bright outlines on TextFields).
        window.makeFirstResponder(nil)

        // Glass toolbar → white blobs under cacheDisplay. Replace with classic
        // titlebar icon buttons that rasterize cleanly and still read as the
        // Bands / Profiles controls.
        let previousToolbarVisible = window.toolbar?.isVisible ?? true
        window.toolbar?.isVisible = false
        let accessory = installToolbarStandIns(on: window)

        // Theme frame includes title bar / traffic lights for a README-ready shot.
        guard let view = window.contentView?.superview ?? window.contentView else {
            fputs("WindowSnapshot: no content view\n", stderr)
            restore(window: window,
                    appAppearance: previousAppAppearance,
                    windowAppearance: previousWindowAppearance,
                    toolbarVisible: previousToolbarVisible,
                    accessory: accessory)
            return false
        }

        window.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()

        let bounds = view.bounds
        guard bounds.width > 1, bounds.height > 1 else {
            fputs("WindowSnapshot: empty bounds\n", stderr)
            restore(window: window,
                    appAppearance: previousAppAppearance,
                    windowAppearance: previousWindowAppearance,
                    toolbarVisible: previousToolbarVisible,
                    accessory: accessory)
            return false
        }

        // Explicit Retina bitmap (cacheDisplay into a 1× rep looks soft / wrong).
        let scale = max(window.backingScaleFactor, 2.0)
        let pxWidth = Int(ceil(bounds.width * scale))
        let pxHeight = Int(ceil(bounds.height * scale))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxWidth,
            pixelsHigh: pxHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("WindowSnapshot: could not create bitmap rep\n", stderr)
            restore(window: window,
                    appAppearance: previousAppAppearance,
                    windowAppearance: previousWindowAppearance,
                    toolbarVisible: previousToolbarVisible,
                    accessory: accessory)
            return false
        }
        rep.size = bounds.size

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            view.cacheDisplay(in: bounds, to: rep)
        }
        NSGraphicsContext.restoreGraphicsState()

        restore(window: window,
                appAppearance: previousAppAppearance,
                windowAppearance: previousWindowAppearance,
                toolbarVisible: previousToolbarVisible,
                accessory: accessory)

        guard let data = rep.representation(using: .png, properties: [:]) else {
            fputs("WindowSnapshot: PNG encode failed\n", stderr)
            return false
        }

        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            fputs(
                "WindowSnapshot: wrote \(path) "
                    + "(\(Int(bounds.width))×\(Int(bounds.height)) pt @\(scale)x)\n",
                stderr
            )
            return true
        } catch {
            fputs("WindowSnapshot: write failed: \(error)\n", stderr)
            return false
        }
    }

    /// Classic (non-glass) titlebar controls matching the live toolbar:
    /// centered engine status/routing pill + trailing Profiles / Bands capsule.
    private static func installToolbarStandIns(on window: NSWindow) -> NSTitlebarAccessoryViewController {
        let height: CGFloat = 32
        // Span from just right of the traffic lights + "SonarForge" title to
        // the trailing edge so the engine pill centers cleanly in the titlebar.
        let containerWidth = max(420, window.frame.width - 175)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: height))

        let enginePill = makeEnginePillStandIn()
        let trailingPill = makeTrailingIconsStandIn()
        enginePill.translatesAutoresizingMaskIntoConstraints = false
        trailingPill.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(enginePill)
        container.addSubview(trailingPill)

        // Approximate true window center inside this trailing accessory.
        let centerOffset = -(window.frame.width * 0.5 - (window.frame.width - containerWidth))
        let centerX = enginePill.centerXAnchor.constraint(
            equalTo: container.trailingAnchor,
            constant: centerOffset
        )
        centerX.priority = .defaultHigh
        NSLayoutConstraint.activate([
            trailingPill.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            trailingPill.centerYAnchor.constraint(equalTo: container.centerYAnchor),

            enginePill.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            centerX,
            enginePill.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 8),
            enginePill.trailingAnchor.constraint(lessThanOrEqualTo: trailingPill.leadingAnchor, constant: -12),
        ])

        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = container
        accessory.layoutAttribute = .trailing
        window.addTitlebarAccessoryViewController(accessory)
        return accessory
    }

    private static func makeEnginePillStandIn() -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 10
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 12, bottom: 4, right: 10)

        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor.systemGreen.cgColor
        dot.layer?.cornerRadius = 4
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 8),
            dot.heightAnchor.constraint(equalToConstant: 8),
        ])
        let status = makeToolbarLabel("Running", weight: .regular)
        let statusGroup = NSStackView(views: [dot, status])
        statusGroup.spacing = 6
        statusGroup.alignment = .centerY

        let speaker = makeToolbarSymbol("speaker.wave.2", pointSize: 11, color: .secondaryLabelColor)
        let device = makeToolbarLabel("System Default", weight: .regular)
        let chevron = makeToolbarSymbol("chevron.down", pointSize: 9, color: .secondaryLabelColor)
        let deviceGroup = NSStackView(views: [speaker, device, chevron])
        deviceGroup.spacing = 5
        deviceGroup.alignment = .centerY

        let stopIcon = makeToolbarSymbol("stop.fill", pointSize: 10, color: .labelColor)
        let stopLabel = makeToolbarLabel("Stop", weight: .medium)
        let stopGroup = NSStackView(views: [stopIcon, stopLabel])
        stopGroup.spacing = 5
        stopGroup.alignment = .centerY

        let resetIcon = makeToolbarSymbol("arrow.triangle.2.circlepath", pointSize: 12, color: .labelColor)
        let actionsGroup = NSStackView(views: [stopGroup, resetIcon])
        actionsGroup.spacing = 8
        actionsGroup.alignment = .centerY

        for item in [statusGroup, makeToolbarDivider(), deviceGroup, makeToolbarDivider(), actionsGroup] {
            stack.addArrangedSubview(item)
        }
        return wrapInCapsule(stack)
    }

    private static func makeTrailingIconsStandIn() -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 3, left: 6, bottom: 3, right: 6)
        // Match the live toolbar: Profiles (list.bullet) + Bands (sidebar.trailing).
        for symbol in ["list.bullet", "sidebar.trailing"] {
            stack.addArrangedSubview(toolbarIconButton(systemName: symbol))
        }
        return wrapInCapsule(stack)
    }

    private static func wrapInCapsule(_ content: NSView) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        pill.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        pill.layer?.borderWidth = 1
        pill.layer?.cornerRadius = 13
        content.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: pill.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: pill.trailingAnchor),
            content.topAnchor.constraint(equalTo: pill.topAnchor),
            content.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
            pill.heightAnchor.constraint(equalToConstant: 26),
        ])
        return pill
    }

    private static func makeToolbarLabel(_ text: String, weight: NSFont.Weight) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 12, weight: weight)
        label.textColor = .labelColor
        return label
    }

    private static func makeToolbarSymbol(_ name: String, pointSize: CGFloat, color: NSColor) -> NSImageView {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        let view = NSImageView(image: image ?? NSImage())
        view.contentTintColor = color
        return view
    }

    private static func makeToolbarDivider() -> NSView {
        let div = NSView()
        div.wantsLayer = true
        div.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 14),
        ])
        return div
    }

    private static func toolbarIconButton(systemName: String) -> NSButton {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: systemName, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        let button = NSButton(image: image ?? NSImage(), target: nil, action: nil)
        button.isBordered = false
        button.isEnabled = false // decorative for the PNG only
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.contentTintColor = NSColor.secondaryLabelColor
        button.setButtonType(.momentaryChange)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 28),
            button.heightAnchor.constraint(equalToConstant: 22),
        ])
        return button
    }

    private static func restore(
        window: NSWindow,
        appAppearance: NSAppearance?,
        windowAppearance: NSAppearance?,
        toolbarVisible: Bool,
        accessory: NSTitlebarAccessoryViewController?
    ) {
        if let accessory,
           let index = window.titlebarAccessoryViewControllers.firstIndex(of: accessory) {
            window.removeTitlebarAccessoryViewController(at: index)
        }
        window.toolbar?.isVisible = toolbarVisible
        window.appearance = windowAppearance
        NSApp.appearance = appAppearance
    }

    /// Schedules capture after the UI has a moment to settle, then quits.
    @MainActor
    static func scheduleExportIfRequested(delay: TimeInterval = 2.5) {
        guard let path = exportPath else { return }
        // Suppress first-run sheets so they don't cover the hero UI.
        UserDefaults.standard.set(true, forKey: "hasSeenWelcome")

        // Apply dark appearance as early as possible so SwiftUI settles into it.
        NSApp.appearance = NSAppearance(named: .darkAqua)

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            // Second runloop tick after appearance/toolbar changes so materials redraw.
            DispatchQueue.main.async {
                _ = captureMainWindow(to: path)
                NSApp.terminate(nil)
            }
        }
    }
}
