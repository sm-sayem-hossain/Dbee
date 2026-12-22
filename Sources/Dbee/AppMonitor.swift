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

                let isPlaying = playingPIDs.contains(pid) || playingPIDs.contains(where: { isDescendant(pid: $0, of: pid) })
                let isRegistered = registeredPIDs.contains(pid) || registeredPIDs.contains(where: { isDescendant(pid: $0, of: pid) })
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

    private static func isDescendant(pid: pid_t, of ancestorPID: pid_t) -> Bool {
        var current = pid
        for _ in 0..<8 {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            let res = proc_pidinfo(current, PROC_PIDTBSDINFO, 0, &info, size)
            if res <= 0 { return false }
            let ppid = pid_t(info.pbi_ppid)
            if ppid == ancestorPID { return true }
            if ppid <= 1 || ppid == current { return false }
            current = ppid
        }
        return false
    }
}
