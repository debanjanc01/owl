import CoreAudio
import Foundation

/// Per-process audio state from CoreAudio (macOS 14.2+): which PIDs are
/// capturing from a mic and which are playing sound.
enum AudioMonitor {
    struct Snapshot {
        var recording = Set<pid_t>()
        var playing = Set<pid_t>()
    }

    static func snapshot() -> Snapshot {
        var snap = Snapshot()
        for obj in processObjects() {
            guard let pid: pid_t = value(obj, kAudioProcessPropertyPID) else { continue }
            if (value(obj, kAudioProcessPropertyIsRunningInput) as UInt32? ?? 0) != 0 { snap.recording.insert(pid) }
            if (value(obj, kAudioProcessPropertyIsRunningOutput) as UInt32? ?? 0) != 0 { snap.playing.insert(pid) }
        }
        return snap
    }

    private static func processObjects() -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func value<T>(_ obj: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        let buf = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { buf.deallocate() }
        guard AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, buf) == noErr else { return nil }
        return buf.pointee
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}
