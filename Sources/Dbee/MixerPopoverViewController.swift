import AppKit
import ServiceManagement

final class MixerPopoverViewController: NSViewController {
    private let stackView = NSStackView()
    private let scrollView = NSScrollView()
    private let launchAtLoginButton = NSButton(checkboxWithTitle: "Launch at Login", target: nil, action: nil)
    private var apps: [RunningAppInfo] = []

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 360))
        self.view = root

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

        // Scrollable App List (full height, feathers under top & bottom bars)
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 8
        stackView.edgeInsets = NSEdgeInsets(top: 40, left: 12, bottom: 42, right: 12)
        stackView.translatesAutoresizingMaskIntoConstraints = false

        let clipView = NSClipView()
        clipView.drawsBackground = false
        clipView.documentView = stackView

        scrollView.contentView = clipView
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        // Feathered blur backdrops for top & bottom bars
        let topBlur = makeFeatheredBlurView(fadeAtBottom: true)
        let bottomBlur = makeFeatheredBlurView(fadeAtBottom: false)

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

        root.addSubview(scrollView)
        root.addSubview(topBlur)
        root.addSubview(headerStack)
        root.addSubview(bottomBlur)
        root.addSubview(footerStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            stackView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            topBlur.topAnchor.constraint(equalTo: root.topAnchor),
            topBlur.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topBlur.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            topBlur.heightAnchor.constraint(equalToConstant: 42),

            headerStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            headerStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            headerStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),

            bottomBlur.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bottomBlur.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            bottomBlur.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            bottomBlur.heightAnchor.constraint(equalToConstant: 44),

            footerStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            footerStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            footerStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10)
        ])
    }

    private func makeFeatheredBlurView(fadeAtBottom: Bool) -> NSVisualEffectView {
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.blendingMode = .withinWindow
        blur.state = .active
        blur.translatesAutoresizingMaskIntoConstraints = false
        blur.wantsLayer = true

        // AppKit CAGradientLayer coordinates: y=0 is bottom, y=1 is top.
        let mask = CAGradientLayer()
        mask.startPoint = CGPoint(x: 0.5, y: 0.0)
        mask.endPoint = CGPoint(x: 0.5, y: 1.0)
        mask.colors = fadeAtBottom
            ? [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor]
            : [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        mask.locations = fadeAtBottom ? [0.0, 0.35, 1.0] : [0.0, 0.65, 1.0]
        mask.frame = CGRect(x: 0, y: 0, width: 320, height: fadeAtBottom ? 42 : 44)
        blur.layer?.mask = mask
        return blur
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refreshApps()
    }

    func refreshApps() {
        apps = AppMonitor.runningApps()
        let activePIDs = Set(apps.map { $0.pid })
        AudioEngine.shared.cleanupTerminatedApps(activePIDs: activePIDs)

        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if apps.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "No open apps")
            emptyLabel.textColor = .secondaryLabelColor
            emptyLabel.font = NSFont.systemFont(ofSize: 12)
            stackView.addArrangedSubview(emptyLabel)
            return
        }

        for app in apps {
            let row = AppVolumeRowView(app: app)
            stackView.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -24).isActive = true
        }

        stackView.layoutSubtreeIfNeeded()
        let topPoint = NSPoint(x: 0, y: max(0, stackView.frame.height - scrollView.contentView.bounds.height))
        scrollView.contentView.scroll(to: topPoint)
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

        slider.value = currentVol * 100.0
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
