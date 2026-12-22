import AppKit

/// Native AppKit port of WakeSlider: segmented pill-bar slider with spring-driven wave crest.
/// Animates via Timer only while active/settling, using zero CPU when idle.
final class WakeSliderView: NSView {
    var value: Double {
        didSet {
            let clamped = min(maxValue, max(minValue, value))
            if clamped != value { value = clamped; return }
            targetPct = maxValue > minValue ? ((clamped - minValue) / (maxValue - minValue)) * 100.0 : 0.0
            if !suppressAnimation {
                startAnimationLoop()
            }
        }
    }
    private var suppressAnimation = false

    func setValue(_ newValue: Double, animated: Bool) {
        let clamped = min(maxValue, max(minValue, newValue))
        suppressAnimation = !animated
        value = clamped
        suppressAnimation = false
        if !animated {
            let pct = maxValue > minValue ? ((clamped - minValue) / (maxValue - minValue)) * 100.0 : 0.0
            targetPct = pct
            headPct = pct
            headVel = 0
            speedVal = 0
            speedVel = 0
            animTimer?.invalidate()
            animTimer = nil
            needsDisplay = true
        }
    }
    var minValue: Double = 0
    var maxValue: Double = 100
    var step: Double = 1
    var bars: Int = 40
    var maxBarHeight: CGFloat = 32
    var restHeight: CGFloat = 14
    var gap: CGFloat = 5.3
    var sensitivity: Double = 1.0
    var reach: Double = 6.0
    var skew: Double = 0.6
    var glide: Double = 0.3
    var smoothing: Double = 100.0
    var isMuted: Bool = false {
        didSet { needsDisplay = true }
    }
    var onChange: ((Double) -> Void)?

    private var targetPct: Double = 100.0
    private var headPct: Double = 100.0
    private var headVel: Double = 0.0
    private var speedVal: Double = 0.0
    private var speedVel: Double = 0.0
    private var animTimer: Timer?
    private var lastTick: CFTimeInterval = 0

    private let settleConst = 9.23
    private let fullSpeed = 320.0
    private let minReach = 1.5
    private let flatThreshold = 0.002

    init(value: Double = 100, minValue: Double = 0, maxValue: Double = 100) {
        self.value = value
        self.minValue = minValue
        self.maxValue = maxValue
        let pct = maxValue > minValue ? ((value - minValue) / (maxValue - minValue)) * 100.0 : 0.0
        self.targetPct = pct
        self.headPct = pct
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        animTimer?.invalidate()
    }

    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: maxBarHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bars > 0, bounds.width > 0 else { return }

        let totalGap = gap * CGFloat(bars - 1)
        let barWidth = max(2.0, (bounds.width - totalGap) / CGFloat(bars))
        let h = (headPct / 100.0) * Double(bars) - 0.5
        let amp = smoothstep(clamp((abs(speedVal) * sensitivity) / fullSpeed, 0.0, 1.0))
        let dir: Double = speedVal >= 0 ? 1.0 : -1.0
        let r = minReach + (reach - minReach) * amp
        let behind = r * (1.0 + skew)
        let ahead = r * (1.0 - 0.5 * skew)
        let lit = Int(round(h + 0.5)) - 1

        let fillColor: NSColor = isMuted ? .systemRed.withAlphaComponent(0.6) : .labelColor
        let trackColor: NSColor = .quaternaryLabelColor

        let midY = bounds.midY
        for i in 0..<bars {
            let d = Double(i) - h
            let R = (d * dir < 0) ? behind : ahead
            let lift: Double
            if abs(d) < R && R > 0 {
                let c = cos((.pi * d) / (2.0 * R))
                lift = amp * c * c
            } else {
                lift = 0.0
            }

            let barH = restHeight + CGFloat(lift) * (maxBarHeight - restHeight)
            let x = CGFloat(i) * (barWidth + gap)
            let y = midY - barH / 2.0
            let rect = NSRect(x: x, y: y, width: barWidth, height: barH)
            let path = NSBezierPath(roundedRect: rect, xRadius: barWidth / 2.0, yRadius: barWidth / 2.0)

            (i <= lit ? fillColor : trackColor).setFill()
            path.fill()
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        commitFromEvent(event)
    }

    override func mouseDragged(with event: NSEvent) {
        commitFromEvent(event)
    }

    override func keyDown(with event: NSEvent) {
        let delta: Double
        switch event.keyCode {
        case 124, 126: delta = step       // Right / Up
        case 123, 125: delta = -step      // Left / Down
        default:
            super.keyDown(with: event)
            return
        }
        let next = snap(value + delta)
        value = next
        headPct = targetPct
        headVel = 0
        speedVal = 0
        speedVel = 0
        onChange?(next)
        needsDisplay = true
    }

    private func commitFromEvent(_ event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard bounds.width > 0 else { return }
        let ratio = clamp(Double(pt.x / bounds.width), 0.0, 1.0)
        let next = snap(minValue + ratio * (maxValue - minValue))
        if next != value {
            value = next
            onChange?(next)
        } else {
            startAnimationLoop()
        }
    }

    private func startAnimationLoop() {
        guard animTimer == nil else { return }
        lastTick = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.stepPhysics()
        }
        RunLoop.main.add(timer, forMode: .common)
        animTimer = timer
    }

    private func stepPhysics() {
        let now = CACurrentMediaTime()
        let frameDt = min(0.05, max(0.001, now - lastTick))
        lastTick = now

        // Fixed sub-stepping (240 Hz) keeps stiff velocity spring numerically stable
        // even during frame drops or high smoothing values.
        let maxSubDt = 1.0 / 240.0
        let steps = max(1, Int(ceil(frameDt / maxSubDt)))
        let dt = frameDt / Double(steps)

        let w0 = settleConst / max(glide, 0.01)
        let stiffH = w0 * w0
        let dampH = 2.0 * w0

        let wv = 2000.0 / max(1.0, smoothing)
        let stiffS = wv * wv
        let dampS = 2.5 * wv

        for _ in 0..<steps {
            let accH = stiffH * (targetPct - headPct) - dampH * headVel
            headVel += accH * dt
            headPct += headVel * dt

            let accS = stiffS * (headVel - speedVal) - dampS * speedVel
            speedVel += accS * dt
            speedVal += speedVel * dt
        }

        if !headPct.isFinite || !speedVal.isFinite {
            headPct = targetPct
            headVel = 0
            speedVal = 0
            speedVel = 0
        }

        needsDisplay = true

        let settled = abs(targetPct - headPct) < 0.05 &&
                      abs(headVel) < 0.1 &&
                      abs(speedVal) < 0.5 &&
                      abs(speedVel) < 1.0
        if settled {
            headPct = targetPct
            headVel = 0
            speedVal = 0
            speedVel = 0
            animTimer?.invalidate()
            animTimer = nil
            needsDisplay = true
        }
    }

    private func snap(_ v: Double) -> Double {
        guard maxValue > minValue else { return minValue }
        guard step > 0 else { return clamp(v, minValue, maxValue) }
        return clamp((round((v - minValue) / step) * step) + minValue, minValue, maxValue)
    }

    private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }

    private func smoothstep(_ s: Double) -> Double {
        s * s * (3.0 - 2.0 * s)
    }
}
