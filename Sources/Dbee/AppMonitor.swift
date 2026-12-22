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
        let (playingPIDs, registeredPIDs) = AudioEngine.shared.audioProcessPIDs()

        let apps = NSWorkspace.shared.runningApplications
            .filter { app in
                app.activationPolicy == .regular &&
                app.processIdentifier != selfPID &&
                !app.isTerminated
            }
            .compactMap { app -> (info: RunningAppInfo, priority: Int)? in
                let name = app.localizedName ?? app.bundleIdentifier ?? "App"
                let bundleID = app.bundleIdentifier ?? "\(app.processIdentifier)"
                let icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                let pid = app.processIdentifier

                let isPlaying = playingPIDs.contains(pid) || playingPIDs.contains(where: { AudioEngine.isDescendant(pid: $0, of: pid) })
                let isRegistered = registeredPIDs.contains(pid) || registeredPIDs.contains(where: { AudioEngine.isDescendant(pid: $0, of: pid) })
                let priority = isPlaying ? 2 : (isRegistered ? 1 : 0)

                let info = RunningAppInfo(pid: pid, name: name, bundleIdentifier: bundleID, icon: icon)
                return (info, priority)
            }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority {
                    return lhs.priority > rhs.priority
                }
                return lhs.info.name.localizedCaseInsensitiveCompare(rhs.info.name) == .orderedAscending
            }
            .map { $0.info }

        return apps
    }
}
