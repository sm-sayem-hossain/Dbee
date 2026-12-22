import AppKit

struct RunningAppInfo: Identifiable, Equatable {
    let pid: pid_t
    let name: String
    let bundleIdentifier: String
    let icon: NSImage

    var id: pid_t { pid }

    static func == (lhs: RunningAppInfo, rhs: RunningAppInfo) -> Bool {
        lhs.pid == rhs.pid && lhs.name == rhs.name
    }
}

final class AppMonitor {
    static func runningApps() -> [RunningAppInfo] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        return NSWorkspace.shared.runningApplications
            .filter { app in
                app.activationPolicy == .regular &&
                app.processIdentifier != selfPID &&
                !app.isTerminated
            }
            .compactMap { app in
                let name = app.localizedName ?? app.bundleIdentifier ?? "App"
                let bundleID = app.bundleIdentifier ?? "\(app.processIdentifier)"
                let icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                return RunningAppInfo(
                    pid: app.processIdentifier,
                    name: name,
                    bundleIdentifier: bundleID,
                    icon: icon
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
