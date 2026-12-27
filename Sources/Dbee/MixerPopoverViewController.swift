import AppKit
import ServiceManagement

final class MixerPopoverViewController: NSViewController {
    private let stackView = NSStackView()
    private let scrollView = NSScrollView()
    private let featheredContainer = FeatheredMaskView()
    private let launchAtLoginButton = NSButton(checkboxWithTitle: "Launch at Login", target: nil, action: nil)
    private var apps: [RunningAppInfo] = []

    private let popoverWidth: CGFloat = 320
    private let minPopoverHeight: CGFloat = 122
    private let maxPopoverHeight: CGFloat = 360
    private let topInset: CGFloat = 42
    private let bottomInset: CGFloat = 44
    private let rowHeight: CGFloat = 60
    private let rowSpacing: CGFloat = 8

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: popoverWidth, height: 146))
        self.view = root
        self.preferredContentSize = NSSize(width: popoverWidth, height: 146)

        // Header
        let titleLabel = NSTextField(labelWithString: "Dbee")
        titleLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)

        let subtitleLabel = NSTextField(labelWithString: "App Volume")
        subtitleLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor

        let headerStack = NSStackView(views: [titleLabel, NSView(), subtitleLabel])
        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        // Scrollable App List wrapped in a feathered mask container so rows fade seamlessly
        // into the native popover glass (including the top arrow caret with zero seam).
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = rowSpacing
        stackView.edgeInsets = NSEdgeInsets(top: topInset, left: 12, bottom: bottomInset, right: 12)
        stackView.translatesAutoresizingMaskIntoConstraints = false

        let clipView = FlippedClipView()
        clipView.drawsBackground = false
        clipView.documentView = stackView

        scrollView.contentView = clipView
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        featheredContainer.translatesAutoresizingMaskIntoConstraints = false
        featheredContainer.addSubview(scrollView)

        // Footer
        launchAtLoginButton.target = self
        launchAtLoginButton.action = #selector(toggleLaunchAtLogin)
        launchAtLoginButton.controlSize = .small
        launchAtLoginButton.font = NSFont.systemFont(ofSize: 11)
        if #available(macOS 13.0, *) {
            launchAtLoginButton.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        }

        let quitButton = NSButton(title: "Quit", target: self, action: #selector(quitApp))
        quitButton.bezelStyle = .rounded
        quitButton.controlSize = .small

        let footerStack = NSStackView(views: [launchAtLoginButton, NSView(), quitButton])
        footerStack.orientation = .horizontal
        footerStack.alignment = .centerY
        footerStack.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(featheredContainer)
        root.addSubview(headerStack)
        root.addSubview(footerStack)

        NSLayoutConstraint.activate([
            featheredContainer.topAnchor.constraint(equalTo: root.topAnchor),
            featheredContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            featheredContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            featheredContainer.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: featheredContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: featheredContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: featheredContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: featheredContainer.bottomAnchor),

            stackView.topAnchor.constraint(equalTo: clipView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor),

            headerStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            headerStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            headerStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),

            footerStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            footerStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            footerStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10)
        ])
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    func refreshApps() {
        _ = self.view
        apps = AppMonitor.runningApps()
        let activePIDs = Set(apps.map { $0.pid })
        AudioEngine.shared.cleanupTerminatedApps(activePIDs: activePIDs)

        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let contentHeight: CGFloat
        if apps.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "No open apps")
            emptyLabel.textColor = .secondaryLabelColor
            emptyLabel.font = NSFont.systemFont(ofSize: 12)
            stackView.addArrangedSubview(emptyLabel)
            contentHeight = topInset + 24 + bottomInset
        } else {
            for app in apps {
                let row = AppVolumeRowView(app: app)
                stackView.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -24).isActive = true
            }
            let n = CGFloat(apps.count)
            contentHeight = topInset + (n * rowHeight) + (max(0, n - 1) * rowSpacing) + bottomInset
        }

        let targetHeight = min(maxPopoverHeight, max(minPopoverHeight, ceil(contentHeight)))
        let isScrollable = contentHeight > maxPopoverHeight + 1

        featheredContainer.isFeatherEnabled = isScrollable
        preferredContentSize = NSSize(width: popoverWidth, height: targetHeight)

        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    @objc private func toggleLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            do {
                if launchAtLoginButton.state == .on {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                launchAtLoginButton.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
            }
        }
    }

    @objc private func quitApp() {
        AudioEngine.shared.teardownAll()
        NSApplication.shared.terminate(nil)
    }
}

private final class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}

private final class FeatheredMaskView: NSView {
    private let maskLayer = CAGradientLayer()

    var isFeatherEnabled: Bool = false {
        didSet { updateMask() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        // AppKit CAGradientLayer: y=0 is bottom, y=1 is top.
        maskLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        maskLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        maskLayer.colors = [
            NSColor.clear.cgColor,
            NSColor.clear.cgColor,
            NSColor.black.cgColor,
            NSColor.black.cgColor,
            NSColor.clear.cgColor,
            NSColor.clear.cgColor
        ]
        updateMask()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        updateMask()
    }

    private func updateMask() {
        guard isFeatherEnabled else {
            layer?.mask = nil
            return
        }
        let h = max(bounds.height, 1.0)
        let bottomClear = 34.0 / h
        let bottomFadeEnd = 56.0 / h
        let topFadeStart = (h - 56.0) / h
        let topClear = (h - 32.0) / h
        maskLayer.locations = [
            0.0,
            NSNumber(value: bottomClear),
            NSNumber(value: bottomFadeEnd),
            NSNumber(value: topFadeStart),
            NSNumber(value: topClear),
            1.0
        ]
        maskLayer.frame = bounds
        layer?.mask = maskLayer
    }
}

private final class AppVolumeRowView: NSView {
    private let pid: pid_t
    private let slider = WakeSliderView(value: 100, minValue: 0, maxValue: 100)
    private let percentLabel = NSTextField(labelWithString: "100%")
    private let muteButton = NSButton()

    init(app: RunningAppInfo) {
        self.pid = app.pid
        super.init(frame: .zero)
        setupUI(app: app)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI(app: RunningAppInfo) {
        translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView(image: app.icon)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyUpOrDown

        let nameLabel = NSTextField(labelWithString: app.name)
        nameLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let currentVol = Double(AudioEngine.shared.volume(for: pid))
        let isMuted = AudioEngine.shared.isMuted(for: pid)

        slider.setValue(currentVol * 100.0, animated: false)
        slider.isMuted = isMuted
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.onChange = { [weak self] newValue in
            self?.handleVolumeChange(newValue)
        }

        percentLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        percentLabel.textColor = .secondaryLabelColor
        percentLabel.alignment = .right
        percentLabel.stringValue = isMuted ? "Muted" : "\(Int(round(currentVol * 100)))%"

        muteButton.bezelStyle = .inline
        muteButton.isBordered = false
        muteButton.target = self
        muteButton.action = #selector(toggleMute)
        muteButton.translatesAutoresizingMaskIntoConstraints = false
        updateMuteIcon(isMuted: isMuted)

        let topRow = NSStackView(views: [iconView, nameLabel, NSView(), percentLabel, muteButton])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let mainStack = NSStackView(views: [topRow, slider])
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 4
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(mainStack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),
            muteButton.widthAnchor.constraint(equalToConstant: 20),
            muteButton.heightAnchor.constraint(equalToConstant: 20),
            percentLabel.widthAnchor.constraint(equalToConstant: 42),

            mainStack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            topRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            slider.widthAnchor.constraint(equalTo: mainStack.widthAnchor)
        ])
    }

    private func handleVolumeChange(_ newValue: Double) {
        let vol = Float(newValue / 100.0)
        AudioEngine.shared.setVolume(vol, for: pid)
        if AudioEngine.shared.isMuted(for: pid) && vol > 0 {
            AudioEngine.shared.setMuted(false, for: pid)
            slider.isMuted = false
            updateMuteIcon(isMuted: false)
        }
        percentLabel.stringValue = "\(Int(round(newValue)))%"
    }

    @objc private func toggleMute() {
        let nextMuted = !AudioEngine.shared.isMuted(for: pid)
        AudioEngine.shared.setMuted(nextMuted, for: pid)
        slider.isMuted = nextMuted
        updateMuteIcon(isMuted: nextMuted)
        if nextMuted {
            percentLabel.stringValue = "Muted"
        } else {
            let vol = AudioEngine.shared.volume(for: pid)
            percentLabel.stringValue = "\(Int(round(vol * 100)))%"
        }
    }

    private func updateMuteIcon(isMuted: Bool) {
        let symbolName = isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
        muteButton.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Mute")
        muteButton.contentTintColor = isMuted ? .systemRed : .secondaryLabelColor
    }
}
