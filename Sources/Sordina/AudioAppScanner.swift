import AppKit
import CoreAudio

/// Una aplicación con todos sus procesos de audio (Chrome, por ejemplo, suena desde procesos auxiliares).
struct AudioApp: Equatable {
    let id: String
    let name: String
    let pid: pid_t
    let isRegular: Bool
    var processes: [AudioObjectID]
    var isPlaying: Bool
}

enum AudioAppScanner {
    /// Nombres internos de Apple que no dicen nada a quien los lee.
    private static let displayNames = ["com.apple.CoreSimulator.SimulatorTrampoline": String(localized: "Simulador")]

    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t
    private static let responsiblePID: ResponsiblePID? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
            .map { unsafeBitCast($0, to: ResponsiblePID.self) }

    static func scan() -> [AudioApp] {
        var apps: [String: AudioApp] = [:]
        for process in AudioObjectID.system.objects(kAudioHardwarePropertyProcessObjectList).sorted() {
            guard let pid = process.value(kAudioProcessPropertyPID, default: pid_t(-1)), pid > 0, pid != getpid(),
                  let owner = owner(of: pid), owner.processIdentifier != getpid(),
                  let id = owner.bundleIdentifier ?? owner.executableURL?.path else { continue }
            let playing = isPlaying(process)
            if apps[id] != nil {
                apps[id]!.processes.append(process)
                apps[id]!.isPlaying = apps[id]!.isPlaying || playing
            } else {
                apps[id] = AudioApp(id: id, name: displayNames[id] ?? owner.localizedName ?? id, pid: owner.processIdentifier,
                                    isRegular: owner.activationPolicy == .regular,
                                    processes: [process], isPlaying: playing)
            }
        }
        return Array(apps.values)
    }

    static func isPlaying(_ process: AudioObjectID) -> Bool {
        process.value(kAudioProcessPropertyIsRunningOutput, default: UInt32(0)) == 1
    }

    /// La app que ve el usuario, no el proceso auxiliar que emite el sonido.
    private static func owner(of pid: pid_t) -> NSRunningApplication? {
        if let responsible = responsiblePID?(pid), responsible > 0,
           let app = NSRunningApplication(processIdentifier: responsible) { return app }
        return NSRunningApplication(processIdentifier: pid)
    }
}
