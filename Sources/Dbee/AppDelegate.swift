import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let popoverVC = MixerPopoverViewController()
    private var globalClickMonitor: Any?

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
    }

    func applicationWillTerminate(_ notification: Notification) {
        AudioEngine.shared.teardownAll()
    }

    private func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            // 4 columns: base heights & pill counts matching equalizer icon
            let colWidth: CGFloat = 3.0
            let colGap: CGFloat = 1.2
            let startX: CGFloat = (18.0 - (4 * colWidth + 3 * colGap)) / 2.0
            let baseHeights: [CGFloat] = [4.0, 5.5, 9.5, 6.8]
            let pillHeight: CGFloat = 1.2
            let pillGap: CGFloat = 1.1
            let bottomY: CGFloat = 1.5

            for (i, baseH) in baseHeights.enumerated() {
                let x = startX + CGFloat(i) * (colWidth + colGap)
                let baseRect = NSRect(x: x, y: bottomY, width: colWidth, height: baseH)
                NSBezierPath(roundedRect: baseRect, xRadius: 0.9, yRadius: 0.9).fill()

                var y = bottomY + baseH + pillGap
                for _ in 0..<3 {
                    let pillRect = NSRect(x: x, y: y, width: colWidth, height: pillHeight)
                    NSBezierPath(roundedRect: pillRect, xRadius: pillHeight / 2.0, yRadius: pillHeight / 2.0).fill()
                    y += pillHeight + pillGap
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover(sender)
        } else {
            popoverVC.refreshApps()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.closePopover(nil)
            }
        }
    }

    private func closePopover(_ sender: AnyObject?) {
        popover.performClose(sender)
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }
}
