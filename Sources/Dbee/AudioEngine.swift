import CoreAudio
import AudioToolbox
import Foundation

/// Manages per-app volume using macOS 14.2+ Core Audio Process Taps.
/// Apps at 100% unmuted volume have no active tap (zero overhead).
final class AudioEngine {
    static let shared = AudioEngine()

    private struct AppTap {
        var tapID: AudioObjectID
        var aggregateDeviceID: AudioObjectID
        var ioProcID: AudioDeviceIOProcID?
        var targetGain: Float
        var currentGain: Float
        var isMuted: Bool
        var pendingTeardown: Bool
        var silentSamples: Int
        var retryCount: Int
    }

    private var taps: [pid_t: AppTap] = [:]
    private var volumes: [pid_t: Float] = [:]
    private var mutedPIDs: Set<pid_t> = []
    private let lock = NSLock()
    private var defaultOutputListenerInstalled = false
    private var outputDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    private init() {
        installDefaultOutputListener()
    }

    func volume(for pid: pid_t) -> Float {
        lock.lock()
        defer { lock.unlock() }
        return volumes[pid] ?? 1.0
    }

    func isMuted(for pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return mutedPIDs.contains(pid)
    }

    func setVolume(_ volume: Float, for pid: pid_t) {
        let clamped = max(0.0, min(1.0, volume))
        lock.lock()
        volumes[pid] = clamped
        let muted = mutedPIDs.contains(pid)
        lock.unlock()
        applyState(for: pid, volume: clamped, isMuted: muted)
    }

    func setMuted(_ muted: Bool, for pid: pid_t) {
        lock.lock()
        if muted {
            mutedPIDs.insert(pid)
        } else {
            mutedPIDs.remove(pid)
        }
        let vol = volumes[pid] ?? 1.0
        lock.unlock()
        applyState(for: pid, volume: vol, isMuted: muted)
    }

    func audioProcessPIDs() -> (playing: Set<pid_t>, registered: Set<pid_t>) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return ([], [])
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var processObjects = [AudioObjectID](repeating: kAudioObjectUnknown, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &processObjects) == noErr else {
            return ([], [])
        }

        var runningAddress = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var playing = Set<pid_t>()
        var registered = Set<pid_t>()
        for objID in processObjects {
            var objPID: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            guard AudioObjectGetPropertyData(objID, &pidAddress, 0, nil, &pidSize, &objPID) == noErr else {
                continue
            }
            registered.insert(objPID)

            var isRunning: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(objID, &runningAddress, 0, nil, &runSize, &isRunning) == noErr,
               isRunning != 0 {
                playing.insert(objPID)
            }
        }
        return (playing, registered)
    }

    func cleanupTerminatedApp(pid: pid_t) {
        teardownTap(for: pid)
        lock.lock()
        volumes.removeValue(forKey: pid)
        mutedPIDs.remove(pid)
        lock.unlock()
    }

    func cleanupTerminatedApps(activePIDs: Set<pid_t>) {
        lock.lock()
        let stalePIDs = Set(taps.keys).union(volumes.keys).union(mutedPIDs).subtracting(activePIDs)
        lock.unlock()
        for pid in stalePIDs {
            cleanupTerminatedApp(pid: pid)
        }
    }

    func teardownAll() {
        lock.lock()
        let allPIDs = Array(taps.keys)
        lock.unlock()
        for pid in allPIDs {
            teardownTap(for: pid)
        }
    }

    private func installDefaultOutputListener() {
        guard !defaultOutputListenerInstalled else { return }
        defaultOutputListenerInstalled = true

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.rebuildActiveTaps()
        }
        outputDeviceListenerBlock = block
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            block
        )
    }

    private func rebuildActiveTaps() {
        lock.lock()
        let snapshot: [(pid: pid_t, volume: Float, isMuted: Bool)] = taps.compactMap { pid, tap in
            if tap.pendingTeardown { return nil }
            let vol = volumes[pid] ?? tap.targetGain
            let muted = mutedPIDs.contains(pid)
            return (pid, vol, muted)
        }
        let pidsToTeardown = Array(taps.keys)
        lock.unlock()

        for pid in pidsToTeardown {
            teardownTap(for: pid)
        }
        for item in snapshot {
            if item.isMuted || item.volume < 0.999 {
                createTap(for: item.pid, targetGain: item.volume, isMuted: item.isMuted)
            }
        }
    }

    private func applyState(for pid: pid_t, volume: Float, isMuted: Bool) {
        let shouldTeardown = !isMuted && volume >= 0.999

        lock.lock()
        if var existing = taps[pid] {
            existing.targetGain = volume
            existing.isMuted = isMuted
            existing.pendingTeardown = shouldTeardown
            taps[pid] = existing
            lock.unlock()

            // Fallback teardown for silent/paused apps whose IOProc isn't running.
            if shouldTeardown {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    self?.teardownIfPending(for: pid, forceIfPending: true)
                }
            }
            return
        }
        lock.unlock()

        if shouldTeardown {
            return
        }

        createTap(for: pid, targetGain: volume, isMuted: isMuted, retryCount: 0)
    }

    private func createTap(for pid: pid_t, targetGain: Float, isMuted: Bool, retryCount: Int = 0) {
        guard #available(macOS 14.2, *) else { return }
        let processObjectIDs = findProcessObjectIDs(for: pid)
        guard !processObjectIDs.isEmpty,
              let outputDeviceUID = defaultOutputDeviceUID() else {
            return
        }

        let tapDescription = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        tapDescription.uuid = UUID()
        tapDescription.muteBehavior = .mutedWhenTapped

        var tapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDescription, &tapID)
        guard tapStatus == noErr, tapID != kAudioObjectUnknown else {
            return
        }

        let tapUID = tapDescription.uuid.uuidString
        let aggDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "DbeeTap-\(pid)",
            kAudioAggregateDeviceUIDKey: "com.dbee.tap.\(pid).\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outputDeviceUID]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: tapUID
                ]
            ]
        ]

        var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDesc as CFDictionary, &aggregateDeviceID)
        guard aggStatus == noErr, aggregateDeviceID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(tapID)
            return
        }

        var ioProcID: AudioDeviceIOProcID?
        // Exponential smoothing (~35 ms time constant at 48 kHz -> silky ~105 ms fade in/out)
        let smoothingCoeff: Float = 0.0006
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateDeviceID, nil) { [weak self] _, inInputData, _, outOutputData, _ in
            guard let self = self else { return }
            self.lock.lock()
            guard let currentTap = self.taps[pid] else {
                self.lock.unlock()
                return
            }
            let targetGain: Float = currentTap.isMuted ? 0.0 : currentTap.targetGain
            let startGain = currentTap.currentGain
            let pendingTeardown = currentTap.pendingTeardown
            let isMuted = currentTap.isMuted
            let priorSilentSamples = currentTap.silentSamples
            let retryCount = currentTap.retryCount
            self.lock.unlock()

            let inBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            let outBuffers = UnsafeMutableAudioBufferListPointer(outOutputData)

            let count = min(inBuffers.count, outBuffers.count)
            var endGain = startGain
            var maxAbsInput: Float = 0.0
            var processedSamples = 0

            for i in 0..<count {
                guard let src = inBuffers[i].mData?.assumingMemoryBound(to: Float.self),
                      let dst = outBuffers[i].mData?.assumingMemoryBound(to: Float.self) else {
                    continue
                }
                let inSamples = Int(inBuffers[i].mDataByteSize) / MemoryLayout<Float>.size
                let outSamples = Int(outBuffers[i].mDataByteSize) / MemoryLayout<Float>.size
                let sampleCount = min(inSamples, outSamples)
                processedSamples = max(processedSamples, sampleCount)
                var g = startGain
                if abs(targetGain - g) < 0.0001 {
                    g = targetGain
                    for s in 0..<sampleCount {
                        let sample = src[s]
                        let a = abs(sample)
                        if a > maxAbsInput { maxAbsInput = a }
                        dst[s] = sample * g
                    }
                } else {
                    for s in 0..<sampleCount {
                        let sample = src[s]
                        let a = abs(sample)
                        if a > maxAbsInput { maxAbsInput = a }
                        g += (targetGain - g) * smoothingCoeff
                        dst[s] = sample * g
                    }
                    if abs(targetGain - g) < 0.001 {
                        g = targetGain
                    }
                }
                if outSamples > sampleCount {
                    for s in sampleCount..<outSamples {
                        dst[s] = 0.0
                    }
                }
                endGain = g
            }

            // Detect post-TCC-Allow silent tap (all-zero input while app is actively playing).
            let updatedSilentSamples: Int
            var triggerRetry = false
            if !isMuted && targetGain > 0.05 && maxAbsInput < 0.000001 && processedSamples > 0 {
                updatedSilentSamples = priorSilentSamples + processedSamples
                if updatedSilentSamples >= 96_000 && retryCount < 2 {
                    triggerRetry = true
                }
            } else {
                updatedSilentSamples = 0
            }

            var triggerTeardown = false
            self.lock.lock()
            if var updated = self.taps[pid] {
                updated.currentGain = endGain
                updated.silentSamples = triggerRetry ? 0 : updatedSilentSamples
                if pendingTeardown && updated.pendingTeardown && endGain >= 0.999 {
                    triggerTeardown = true
                }
                self.taps[pid] = updated
            }
            self.lock.unlock()

            if triggerTeardown {
                DispatchQueue.main.async { [weak self] in
                    self?.teardownIfPending(for: pid)
                }
            } else if triggerRetry {
                DispatchQueue.main.async { [weak self] in
                    self?.retryTapIfStillSilent(for: pid)
                }
            }
        }

        guard ioStatus == noErr, let procID = ioProcID else {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            AudioHardwareDestroyProcessTap(tapID)
            return
        }

        lock.lock()
        taps[pid] = AppTap(
            tapID: tapID,
            aggregateDeviceID: aggregateDeviceID,
            ioProcID: procID,
            targetGain: targetGain,
            currentGain: retryCount > 0 ? targetGain : 1.0,
            isMuted: isMuted,
            pendingTeardown: false,
            silentSamples: 0,
            retryCount: retryCount
        )
        lock.unlock()

        AudioDeviceStart(aggregateDeviceID, procID)
    }

    private func retryTapIfStillSilent(for pid: pid_t) {
        let (playingPIDs, _) = audioProcessPIDs()
        let isStillPlaying = playingPIDs.contains(pid) || playingPIDs.contains(where: { AudioEngine.isDescendant(pid: $0, of: pid) })
        guard isStillPlaying else { return }

        lock.lock()
        guard let tap = taps[pid], !tap.pendingTeardown, !tap.isMuted, tap.targetGain > 0.05, tap.retryCount < 2 else {
            lock.unlock()
            return
        }
        let nextRetry = tap.retryCount + 1
        let vol = volumes[pid] ?? tap.targetGain
        lock.unlock()

        teardownTap(for: pid)
        createTap(for: pid, targetGain: vol, isMuted: false, retryCount: nextRetry)
    }

    private func teardownIfPending(for pid: pid_t, forceIfPending: Bool = false) {
        lock.lock()
        guard let tap = taps[pid], tap.pendingTeardown else {
            lock.unlock()
            return
        }
        let shouldTeardown = forceIfPending || tap.currentGain >= 0.999
        lock.unlock()
        if shouldTeardown {
            teardownTap(for: pid)
        }
    }

    private func teardownTap(for pid: pid_t) {
        lock.lock()
        guard let tap = taps.removeValue(forKey: pid) else {
            lock.unlock()
            return
        }
        lock.unlock()

        if let procID = tap.ioProcID {
            AudioDeviceStop(tap.aggregateDeviceID, procID)
            AudioDeviceDestroyIOProcID(tap.aggregateDeviceID, procID)
        }
        AudioHardwareDestroyAggregateDevice(tap.aggregateDeviceID)
        if #available(macOS 14.2, *) {
            AudioHardwareDestroyProcessTap(tap.tapID)
        }
    }

    private func findProcessObjectIDs(for rootPID: pid_t) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var processObjects = [AudioObjectID](repeating: kAudioObjectUnknown, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &processObjects) == noErr else {
            return []
        }

        var pidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var matched: [AudioObjectID] = []
        for objID in processObjects {
            var objPID: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            if AudioObjectGetPropertyData(objID, &pidAddress, 0, nil, &pidSize, &objPID) == noErr {
                if objPID == rootPID || AudioEngine.isDescendant(pid: objPID, of: rootPID) {
                    matched.append(objID)
                }
            }
        }
        return matched
    }

    static func isDescendant(pid: pid_t, of ancestorPID: pid_t) -> Bool {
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

    private func defaultOutputDeviceUID() -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioObjectID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else {
            return nil
        }

        var uidAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var uid: Unmanaged<CFString>?
        var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &uid) { ptr in
            AudioObjectGetPropertyData(deviceID, &uidAddress, 0, nil, &uidSize, ptr)
        }
        guard status == noErr, let retained = uid?.takeRetainedValue() else { return nil }
        return retained as String
    }
}
