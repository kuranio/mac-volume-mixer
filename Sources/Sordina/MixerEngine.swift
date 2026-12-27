import AudioToolbox
import CoreAudio
import Foundation
import os

struct SystemOutput: Equatable {
    var deviceID = AudioObjectID(kAudioObjectUnknown)
    var name = String(localized: "Sin salida de sonido")
    var volume: Float = 0
    var isMuted = false
    var canChangeVolume = false
    var canMute = false
}

struct MixerSnapshot {
    var apps: [AudioApp]
    var output: SystemOutput
    var devices: [OutputDevice]
    var failedAppIDs: Set<String>
}

/// Todo el trabajo con Core Audio, en su propia cola para no frenar la interfaz.
final class MixerEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.raulgarciadiaz.mixer.engine", qos: .userInitiated)
    private let log = Logger(subsystem: "com.raulgarciadiaz.mixer", category: "engine")
    private let onChange: (MixerSnapshot) -> Void
    private var gains: [String: Float]
    private var taps: [String: AppTap] = [:]
    private var stoppingSince: [String: Date] = [:]
    private var failed: [String: (processes: [AudioObjectID], outputUID: String)] = [:]
    private var output = AudioObjectID(kAudioObjectUnknown)
    private var systemListeners: [PropertyListener] = []
    private var outputListeners: [PropertyListener] = []
    private var processListeners: [AudioObjectID: PropertyListener] = [:]
    private var isSyncScheduled = false

    private static let volumeSelector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private static let outputScope = kAudioObjectPropertyScopeOutput
    private static let tail: TimeInterval = 1

    init(gains: [String: Float], onChange: @escaping (MixerSnapshot) -> Void) {
        self.gains = gains
        self.onChange = onChange
    }

    func start() {
        queue.async { [self] in
            systemListeners = [kAudioHardwarePropertyProcessObjectList, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices].map {
                PropertyListener(.system, $0, queue: queue) { [weak self] in self?.scheduleSync() }
            }
            sync()
        }
    }

    func refresh() { queue.async { self.sync() } }

    func setGain(_ gain: Float, for id: String) {
        queue.async { [self] in
            gains[id] = gain
            failed[id] = nil
            if let tap = taps[id] {
                tap.gain = gain
                // Al volver al 100 % se quita el tap: la app sale directa, sin pasar por aquí.
                if gain == 1 { scheduleSync(after: Self.tail) }
            } else if gain != 1 {
                sync()
            }
        }
    }

    func setSystemVolume(_ volume: Float) {
        queue.async { [self] in
            output.set(Self.volumeSelector, scope: Self.outputScope, volume)
            if volume > 0 { output.set(kAudioDevicePropertyMute, scope: Self.outputScope, UInt32(0)) }
        }
    }

    func setSystemMuted(_ muted: Bool) {
        queue.async { [self] in _ = output.set(kAudioDevicePropertyMute, scope: Self.outputScope, UInt32(muted ? 1 : 0)) }
    }

    func selectOutput(_ device: AudioObjectID) {
        queue.async { [self] in
            // Los sonidos de alerta siguen a la salida solo si ya iban juntos.
            let system = AudioObjectID.system
            let alerts = system.value(kAudioHardwarePropertyDefaultSystemOutputDevice, default: AudioObjectID(0))
            let followsOutput = alerts == system.value(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0))
            system.set(kAudioHardwarePropertyDefaultOutputDevice, device)
            if followsOutput { system.set(kAudioHardwarePropertyDefaultSystemOutputDevice, device) }
            sync()
        }
    }

    func shutDown() { queue.sync { taps.removeAll() } }

    // MARK: - Solo en la cola

    /// Agrupa avisos seguidos de Core Audio en una sola pasada.
    private func scheduleSync(after delay: TimeInterval = 0.05) {
        if delay < Self.tail {
            guard !isSyncScheduled else { return }
            isSyncScheduled = true
        }
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            if delay < Self.tail { self?.isSyncScheduled = false }
            self?.sync()
        }
    }

    private func sync() {
        updateOutput()
        let apps = AudioAppScanner.scan()
        updateProcessListeners(apps.flatMap(\.processes))

        let outputUID = output.string(kAudioDevicePropertyDeviceUID)
        let allowed = CapturePermission.current == .granted
        let byID = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        for id in Array(taps.keys) {
            guard allowed, let app = byID[id], gains[id, default: 1] != 1,
                  taps[id]!.processes == app.processes, taps[id]!.outputUID == outputUID else {
                taps[id] = nil
                continue
            }
        }

        for app in apps {
            let gain = gains[app.id, default: 1]
            guard allowed, let outputUID, gain != 1 else { continue }
            if let failure = failed[app.id], failure.processes == app.processes, failure.outputUID == outputUID { continue }
            do {
                let tap = try taps[app.id] ?? AppTap(processes: app.processes, output: output, outputUID: outputUID, gain: gain)
                taps[app.id] = tap
                failed[app.id] = nil
                try setRunning(tap, app: app)
            } catch {
                log.error("No se pudo ajustar \(app.id, privacy: .public): \(String(describing: error), privacy: .public)")
                taps[app.id] = nil // sin tap la app vuelve a sonar normal
                failed[app.id] = (app.processes, outputUID)
            }
        }
        failed = failed.filter { byID[$0.key] != nil }
        onChange(MixerSnapshot(apps: apps, output: readOutput(), devices: OutputDevice.all(), failedAppIDs: Set(failed.keys)))
    }

    /// Solo reproduce mientras la app suena; así el Mac puede dormir y no gasta batería.
    private func setRunning(_ tap: AppTap, app: AudioApp) throws {
        if app.isPlaying {
            try tap.start()
        } else if tap.isRunning {
            // Se espera un poco para que salga la cola del sonido.
            if let stopping = stoppingSince[app.id] {
                if Date().timeIntervalSince(stopping) >= Self.tail * 0.9 { tap.stop(); stoppingSince[app.id] = nil }
            } else {
                stoppingSince[app.id] = Date()
                scheduleSync(after: Self.tail)
            }
            return
        }
        stoppingSince[app.id] = nil
    }

    private func updateProcessListeners(_ processes: [AudioObjectID]) {
        let current = Set(processes)
        for old in processListeners.keys where !current.contains(old) { processListeners[old] = nil }
        for process in current where processListeners[process] == nil {
            processListeners[process] = PropertyListener(process, kAudioProcessPropertyIsRunningOutput, queue: queue) { [weak self] in
                self?.scheduleSync()
            }
        }
    }

    private func updateOutput() {
        let device = AudioObjectID.system.value(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0)) ?? 0
        guard device != output else { return }
        output = device
        outputListeners = [Self.volumeSelector, kAudioDevicePropertyMute].map {
            PropertyListener(device, $0, scope: Self.outputScope, queue: queue) { [weak self] in self?.scheduleSync() }
        }
    }

    private func readOutput() -> SystemOutput {
        guard output != kAudioObjectUnknown else { return SystemOutput() }
        return SystemOutput(
            deviceID: output,
            name: output.string(kAudioObjectPropertyName) ?? String(localized: "Salida de sonido"),
            volume: output.value(Self.volumeSelector, scope: Self.outputScope, default: Float(0)) ?? 1,
            isMuted: output.value(kAudioDevicePropertyMute, scope: Self.outputScope, default: UInt32(0)) == 1,
            canChangeVolume: output.isSettable(Self.volumeSelector, scope: Self.outputScope),
            canMute: output.isSettable(kAudioDevicePropertyMute, scope: Self.outputScope))
    }
}
