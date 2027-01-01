import CoreAudio
import Foundation
import Synchronization

/// Estado que comparten el hilo de audio y el resto. Sin bloqueos ni memoria nueva en el hilo de audio.
private final class RenderState: Sendable {
    let targetGain: Atomic<UInt32>
    let inputPeak = Atomic<UInt32>(0)
    let renderCount = Atomic<UInt64>(0)
    let leftChannel: Int
    let rightChannel: Int
    nonisolated(unsafe) var gain: Float // solo la toca el hilo de audio

    init(gain: Float, leftChannel: Int, rightChannel: Int) {
        targetGain = Atomic(gain.bitPattern)
        self.gain = gain
        self.leftChannel = leftChannel
        self.rightChannel = rightChannel
    }

    func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>) {
        renderCount.wrappingAdd(1, ordering: .relaxed)
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }

        // El tap es siempre el último flujo de entrada; antes van los del propio dispositivo.
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let source = inputs.last, let samples = source.mData?.assumingMemoryBound(to: Float.self) else { return }
        let sourceChannels = Int(source.mNumberChannels)
        guard sourceChannels > 0 else { return }
        let sourceFrames = Int(source.mDataByteSize) / (MemoryLayout<Float>.size * sourceChannels)

        var peak: Float = 0
        for index in 0..<(sourceFrames * sourceChannels) { peak = max(peak, abs(samples[index])) }
        inputPeak.store(peak.bitPattern, ordering: .relaxed)

        // Rampa hasta el volumen nuevo para que no se oigan chasquidos.
        let start = gain
        let end = Float(bitPattern: targetGain.load(ordering: .relaxed))
        var firstChannel = 0
        for buffer in outputs {
            let channels = Int(buffer.mNumberChannels)
            defer { firstChannel += channels }
            guard channels > 0, let destination = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let frames = min(sourceFrames, Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels))
            guard frames > 0 else { continue }
            let step = (end - start) / Float(frames)
            for channel in 0..<channels {
                let isLeft = firstChannel + channel == leftChannel
                let isRight = firstChannel + channel == rightChannel
                guard isLeft || isRight else { continue }
                let right = min(1, sourceChannels - 1)
                for frame in 0..<frames {
                    let l = samples[frame * sourceChannels], r = samples[frame * sourceChannels + right]
                    let sample = isLeft && isRight ? (l + r) / 2 : (isLeft ? l : r)
                    destination[frame * channels + channel] = sample * (start + step * Float(frame + 1))
                }
            }
        }
        gain = end
    }
}

/// Silencia la salida directa de una app y la reproduce con otro volumen en el mismo dispositivo.
/// Solo la silencia mientras la reproduce: si la reproducción no está en marcha, la app suena directa, nunca muda.
/// El tap es privado: si Mac Volume Mixer se cierra o falla, macOS lo destruye y la app vuelve a sonar normal.
final class AppTap {
    static let uidPrefix = "com.raulgarciadiaz.mixer."
    private(set) var processes: [AudioObjectID]
    let outputUID: String
    private(set) var isRunning = false
    var isAlwaysMuted: Bool { description.muteBehavior == .muted }
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var state: RenderState!
    private let description: CATapDescription

    var gain: Float {
        get { Float(bitPattern: state.targetGain.load(ordering: .relaxed)) }
        set { state.targetGain.store(newValue.bitPattern, ordering: .relaxed) }
    }
    /// Crece mientras el dispositivo pide sonido; si se para, la reproducción se ha quedado colgada.
    var renderCount: UInt64 { state.renderCount.load(ordering: .relaxed) }
    var inputPeak: Float { Float(bitPattern: state.inputPeak.load(ordering: .relaxed)) }

    init(processes: [AudioObjectID], output: AudioObjectID, outputUID: String, gain: Float,
         mute: CATapMuteBehavior = .mutedWhenTapped) throws {
        self.processes = processes
        description = CATapDescription(stereoMixdownOfProcesses: processes)
        self.outputUID = outputUID
        do {
            // Primero sin silenciar; se silencia cuando ya está todo listo para reproducir.
            description.name = "Mac Volume Mixer"
            description.isPrivate = true
            description.muteBehavior = .unmuted
            try check(AudioHardwareCreateProcessTap(description, &tapID), "Crear el tap")

            let composition: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Mac Volume Mixer",
                kAudioAggregateDeviceUIDKey: Self.uidPrefix + UUID().uuidString,
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: false,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
                kAudioAggregateDeviceTapListKey: [[
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true,
                ]],
            ]
            try check(AudioHardwareCreateAggregateDevice(composition as CFDictionary, &deviceID), "Crear el dispositivo")

            let stereo = output.value(kAudioDevicePropertyPreferredChannelsForStereo,
                                      scope: kAudioObjectPropertyScopeOutput, default: (UInt32(1), UInt32(2))) ?? (1, 2)
            let channelCount = Self.outputChannels(of: output)
            let left = min(max(Int(stereo.0) - 1, 0), max(channelCount - 1, 0))
            let right = min(max(Int(stereo.1) - 1, 0), max(channelCount - 1, 0))
            let state = RenderState(gain: gain, leftChannel: left, rightChannel: right)
            self.state = state
            try check(AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, nil) { _, input, _, output, _ in
                state.render(input: input, output: output)
            }, "Crear la reproducción")
            disableDeviceInputs()

            if mute != .unmuted {
                description.muteBehavior = mute
                try applyDescription()
            }
        } catch {
            destroy()
            throw error
        }
    }

    deinit { destroy() }

    func start() throws {
        guard !isRunning else { return }
        try check(AudioDeviceStart(deviceID, procID), "Iniciar la reproducción")
        isRunning = true
    }

    /// Cambia los procesos sin cortar el sonido (un navegador abre y cierra procesos a menudo).
    func update(processes: [AudioObjectID]) throws {
        description.processes = processes
        try applyDescription()
        self.processes = processes
    }

    func setMute(_ behavior: CATapMuteBehavior) throws {
        guard description.muteBehavior != behavior else { return }
        description.muteBehavior = behavior
        try applyDescription()
    }

    private func applyDescription() throws {
        var address = AudioObjectID.address(kAudioTapPropertyDescription)
        var reference = Unmanaged.passUnretained(description)
        try check(AudioObjectSetPropertyData(tapID, &address, 0, nil,
                                             UInt32(MemoryLayout<Unmanaged<CATapDescription>>.size), &reference),
                  "Actualizar el tap")
    }

    func stop() {
        guard isRunning else { return }
        AudioDeviceStop(deviceID, procID)
        isRunning = false
    }

    private func destroy() {
        stop()
        if let procID { AudioDeviceDestroyIOProcID(deviceID, procID) }
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        deviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// Unos cascos USB traen también micrófono: se apaga su entrada para no abrirlo nunca.
    private func disableDeviceInputs() {
        let count = deviceID.objects(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput).count
        guard count > 1, let procID else { return }
        let offset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn)!
        let size = offset + count * MemoryLayout<UInt32>.size
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { raw.deallocate() }
        raw.storeBytes(of: unsafeBitCast(procID, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        raw.storeBytes(of: UInt32(count), toByteOffset: 8, as: UInt32.self)
        for index in 0..<count {
            raw.storeBytes(of: index == count - 1 ? 1 : 0, toByteOffset: offset + index * 4, as: UInt32.self)
        }
        var address = AudioObjectID.address(kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput)
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(size), raw)
    }

    private static func outputChannels(of device: AudioObjectID) -> Int {
        device.objects(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput).reduce(0) { total, stream in
            total + Int(stream.value(kAudioStreamPropertyVirtualFormat, default: AudioStreamBasicDescription())?.mChannelsPerFrame ?? 0)
        }
    }
}
