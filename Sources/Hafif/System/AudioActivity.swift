import Foundation
import CoreAudio

/// Which processes are currently playing sound or recording from a microphone.
/// Uses Core Audio's per-process objects (public API, macOS 14+). No permission prompt needed.
enum AudioActivity {
    struct Result { var output = Set<pid_t>(); var input = Set<pid_t>() }

    static func current() -> Result {
        var result = Result()
        let system = AudioObjectID(kAudioObjectSystemObject)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)

        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return result }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return result }

        for id in ids {
            guard let pid: pid_t = property(id, kAudioProcessPropertyPID) else { continue }
            if let out: UInt32 = property(id, kAudioProcessPropertyIsRunningOutput), out != 0 { result.output.insert(pid) }
            if let inp: UInt32 = property(id, kAudioProcessPropertyIsRunningInput), inp != 0 { result.input.insert(pid) }
        }
        return result
    }

    private static func property<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        let ptr = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { ptr.deallocate() }
        guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, ptr) == noErr else { return nil }
        return ptr.pointee
    }
}
