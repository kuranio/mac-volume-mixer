import CoreAudio
import Foundation

/// `open -n "Mac Volume Mixer.app" --args --self-test report.txt`: pone un tono casi inaudible, le cambia
/// el volumen y mide lo que de verdad sale hacia los altavoces.
enum SelfTest {
    static func run(reportPath: String) {
        var lines: [String] = []
        do { lines = try measure() } catch { lines = ["ERROR: \(error)"] }
        try? lines.joined(separator: "\n").write(toFile: reportPath, atomically: true, encoding: .utf8)
    }

    private static func measure() throws -> [String] {
        if CapturePermission.current == .notDetermined {
            let answered = DispatchSemaphore(value: 0)
            CapturePermission.request { _ in answered.signal() }
            _ = answered.wait(timeout: .now() + 50)
        }
        guard CapturePermission.current == .granted else { return ["ERROR: permission missing (\(CapturePermission.current))"] }
        let tone = FileManager.default.temporaryDirectory.appendingPathComponent("mixer-tone-\(getpid()).wav")
        try toneFile().write(to: tone)
        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [tone.path]
        try player.run()
        defer { player.terminate(); try? FileManager.default.removeItem(at: tone) }

        func process(_ pid: pid_t) -> AudioObjectID? {
            AudioObjectID.system.objects(kAudioHardwarePropertyProcessObjectList)
                .first { $0.value(kAudioProcessPropertyPID, default: pid_t(-1)) == pid }
        }
        var source: AudioObjectID?
        for _ in 0..<40 where source == nil { usleep(50_000); source = process(player.processIdentifier) }
        guard let source else { return ["ERROR: the tone never played"] }
        let output = AudioObjectID.system.value(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0)) ?? 0
        guard let uid = output.string(kAudioDevicePropertyDeviceUID) else { return ["ERROR: no output device"] }

        let tap = try AppTap(processes: [source], output: output, outputUID: uid, gain: 1)
        try tap.start()
        usleep(500_000)
        guard let own = process(getpid()) else { return ["ERROR: Mac Volume Mixer is not listed as a sound source"] }
        // Mide la salida de este mismo proceso, sin silenciarla ni sumarle nada (ganancia 0).
        let meter = try AppTap(processes: [own], output: output, outputUID: uid, gain: 0, mute: .unmuted)
        try meter.start()

        var lines = ["Output: \(output.string(kAudioObjectPropertyName) ?? uid)"]
        var passed = true
        for gain: Float in [1, 0.5, 0.25, 0, 1] {
            tap.gain = gain
            usleep(700_000)
            let input = tap.inputPeak, out = meter.inputPeak
            let ratio = input > 0 ? out / input : -1
            let ok = input > 0.001 && abs(ratio - gain) < 0.05
            passed = passed && ok
            lines.append(String(format: "gain %.2f  in %.5f  out %.5f  ratio %.3f  %@", gain, input, out, ratio, ok ? "ok" : "FAIL"))
        }
        lines.append(passed ? "RESULT: OK" : "RESULT: FAIL")
        return lines
    }

    /// WAV mono de 16 bits, 440 Hz a -48 dB, 15 segundos.
    private static func toneFile() -> Data {
        let rate = 48_000, count = rate * 15
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8); append(UInt32(36 + count * 2)); data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(rate)); append(UInt32(rate * 2))
        append(UInt16(2)); append(UInt16(16)); data.append(contentsOf: "data".utf8); append(UInt32(count * 2))
        for index in 0..<count { append(Int16(130 * sin(2 * Double.pi * 440 * Double(index) / Double(rate)))) }
        return data
    }
}
