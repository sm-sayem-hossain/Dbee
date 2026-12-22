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
        let audioPIDs = AudioEngine.shared.activeAudioPIDs()

        let apps = NSWorkspace.shared.runningApplications
            .filter { app in
                app.activationPolicy == .regular &&
                app.processIdentifier != selfPID &&
                !app.isTerminated
            }
            .compactMap { app -> (info: RunningAppInfo, isPlaying: Bool)? in
                let name = app.localizedName ?? app.bundleIdentifier ?? "App"
                let bundleID = app.bundleIdentifier ?? "\(app.processIdentifier)"
                let icon = app.icon ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
                let pid = app.processIdentifier
                let isPlaying = audioPIDs.contains(pid) || audioPIDs.contains(where: { isDescendant(pid: $0, of: pid) })
                let info = RunningAppInfo(pid: pid, name: name, bundleIdentifier: bundleID, icon: icon)
                return (info, isPlaying)
            }
            .sorted { lhs, rhs in
                if lhs.isPlaying != rhs.isPlaying {
                    return lhs.isPlaying && !rhs.isPlaying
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
