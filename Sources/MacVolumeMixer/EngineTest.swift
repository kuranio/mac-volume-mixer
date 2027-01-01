import CoreAudio
import Foundation

/// `--engine-test <bundle id> <report>`: follows an app that starts and stops playing, with the real engine at a
/// quarter of its level, and checks that every time it plays the mixer plays it too.
enum EngineTest {
    static func run(bundleID: String, reportPath: String, seconds: TimeInterval = 45) {
        var lines: [String] = []
        do { lines = try measure(bundleID, seconds) } catch { lines = ["ERROR: \(error)"] }
        try? lines.joined(separator: "\n").write(toFile: reportPath, atomically: true, encoding: .utf8)
    }

    private static func measure(_ bundleID: String, _ seconds: TimeInterval) throws -> [String] {
        guard CapturePermission.current == .granted else { return ["ERROR: permission missing"] }
        let output = AudioObjectID.system.value(kAudioHardwarePropertyDefaultOutputDevice, default: AudioObjectID(0)) ?? 0
        guard let uid = output.string(kAudioDevicePropertyDeviceUID) else { return ["ERROR: no output device"] }
        let engine = MixerEngine(gains: [bundleID: 0.25]) { _ in }
        engine.start()
        defer { engine.shutDown() }

        func processes() -> [AudioObjectID] { AudioObjectID.system.objects(kAudioHardwarePropertyProcessObjectList) }
        var own: AudioObjectID?
        for _ in 0..<40 where own == nil {
            usleep(50_000)
            own = processes().first { $0.value(kAudioProcessPropertyPID, default: pid_t(-1)) == getpid() }
        }
        guard let own else { return ["ERROR: not listed as a sound source"] }
        let meter = try AppTap(processes: [own], output: output, outputUID: uid, gain: 0, mute: .unmuted)
        try meter.start()

        var lines: [String] = [], failures = 0
        var playStart: Date?, firstSound: Date?, lastSound = Date(), longestGap = 0.0, level: Float = 0
        let begin = Date()
        var lastRefresh = begin
        func finish(_ now: Date) {
            guard let start = playStart, now.timeIntervalSince(start) > 0.6 else { playStart = nil; return }
            if firstSound != nil { longestGap = max(longestGap, now.timeIntervalSince(lastSound)) }
            let delay = firstSound.map { $0.timeIntervalSince(start) }
            let ok = (delay ?? 9) < 0.5 && longestGap < 0.3 && abs(level - 0.00075) < 0.0002
            if !ok { failures += 1 }
            lines.append(String(format: "%5.1f s  delay %@  longest gap %.2f  level %.5f  %@", start.timeIntervalSince(begin),
                                delay.map { String(format: "%.2f", $0) } ?? "SILENT", longestGap, level, ok ? "ok" : "FAIL"))
            playStart = nil
        }
        while Date().timeIntervalSince(begin) < seconds {
            let now = Date()
            let playing = processes().contains {
                $0.string(kAudioProcessPropertyBundleID) == bundleID && AudioAppScanner.isPlaying($0)
            }
            if playing, playStart == nil { playStart = now; firstSound = nil; longestGap = 0; level = 0 }
            if !playing {
                finish(now)
                // Como abrir el panel con la app en silencio.
                if now.timeIntervalSince(lastRefresh) > 0.5 { lastRefresh = now; engine.refresh() }
            }
            let peak = meter.inputPeak
            if playing, peak > 0.0001 {
                if firstSound == nil { firstSound = now } else { longestGap = max(longestGap, now.timeIntervalSince(lastSound)) }
                lastSound = now
                level = peak
            }
            usleep(10_000)
        }
        finish(Date())
        lines.append(failures == 0 && !lines.isEmpty ? "RESULT: OK" : "RESULT: FAIL (\(failures) of \(lines.count))")
        return lines
    }
}
