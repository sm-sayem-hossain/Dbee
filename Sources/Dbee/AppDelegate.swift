import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let popoverVC = MixerPopoverViewController()
    private var globalClickMonitor: Any?
    private var terminateObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = makeMenuBarIcon()
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        popover.contentViewController = popoverVC
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        terminateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            AudioEngine.shared.cleanupTerminatedApp(pid: app.processIdentifier)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeGlobalClickMonitor()
        if let observer = terminateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            terminateObserver = nil
        }
        AudioEngine.shared.teardownAll()
    }

    func popoverDidClose(_ notification: Notification) {
        removeGlobalClickMonitor()
    }

    private func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            // Clean 3-row horizontal level icon (90° clockwise equalizer)
            let rowHeight: CGFloat = 2.8
            let rowGap: CGFloat = 2.6
            let totalHeight = 3 * rowHeight + 2 * rowGap
            let startY = (size.height - totalHeight) / 2.0
            let startX: CGFloat = 2.0
            let segGap: CGFloat = 2.0
            let dotWidth: CGFloat = 2.8

            // Bottom -> Top (AppKit y=0 is bottom)
            let barLengths: [CGFloat] = [5.2, 10.0, 7.6]

            for (i, barW) in barLengths.enumerated() {
                let y = startY + CGFloat(i) * (rowHeight + rowGap)
                let radius = rowHeight / 2.0

                let barRect = NSRect(x: startX, y: y, width: barW, height: rowHeight)
                NSBezierPath(roundedRect: barRect, xRadius: radius, yRadius: radius).fill()

                let dotRect = NSRect(x: startX + barW + segGap, y: y, width: dotWidth, height: rowHeight)
                NSBezierPath(roundedRect: dotRect, xRadius: radius, yRadius: radius).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popoverVC.refreshApps()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            removeGlobalClickMonitor()
            globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.popover.performClose(nil)
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }
}
