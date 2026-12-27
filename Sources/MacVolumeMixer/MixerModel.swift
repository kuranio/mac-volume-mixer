import AppKit
import Observation
import ServiceManagement
import SwiftUI

struct AppRow: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: NSImage
    let tint: Color
    let isPlaying: Bool
    let hasFailed: Bool
}

@MainActor @Observable
final class MixerModel {
    private(set) var rows: [AppRow] = []
    private(set) var output = SystemOutput()
    private(set) var devices: [OutputDevice] = []
    private(set) var permission = CapturePermission.current
    private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var loginError: String?
    private var volumes: [String: Double]
    private var muted: Set<String>

    @ObservationIgnored private var engine: MixerEngine!
    @ObservationIgnored private var looks: [String: (icon: NSImage, tint: Color)] = [:]
    @ObservationIgnored private var isDraggingOutput = false
    @ObservationIgnored private var isDemo = false

    init() {
        let defaults = UserDefaults.standard
        volumes = (defaults.dictionary(forKey: "volumes") as? [String: Double] ?? [:]).mapValues { min(max($0, 0), 1) }
        muted = Set(defaults.stringArray(forKey: "mutedApps") ?? [])
        var gains = volumes.mapValues(Self.gain)
        for id in muted { gains[id] = 0 }
        engine = MixerEngine(gains: gains) { snapshot in
            DispatchQueue.main.async { [weak self] in self?.apply(snapshot) }
        }
        engine.start()
    }

    /// Datos de ejemplo para las imágenes del README: nada de las apps ni los dispositivos de quien las genera.
    init(demo: Void) {
        isDemo = true
        volumes = ["com.apple.Safari": 0.35, "com.apple.podcasts": 0.6]
        muted = ["com.apple.FaceTime"]
        engine = MixerEngine(gains: [:]) { _ in }
        permission = .granted
        opensAtLogin = true
        devices = [
            OutputDevice(id: 1, name: String(localized: "Altavoces del MacBook Pro"), symbol: "laptopcomputer"),
            OutputDevice(id: 2, name: "AirPods Pro", symbol: "airpodspro"),
            OutputDevice(id: 3, name: "Studio Display", symbol: "display"),
        ]
        output = SystemOutput(deviceID: 2, name: "AirPods Pro", volume: 0.7, canChangeVolume: true, canMute: true)
        rows = ["com.apple.Music", "com.apple.Safari", "com.apple.podcasts", "com.apple.FaceTime"].compactMap { id in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            return AppRow(id: id, name: name, icon: icon, tint: icon.dominantTint,
                          isPlaying: id == "com.apple.Music" || id == "com.apple.Safari", hasFailed: false)
        }
    }

    func volume(of id: String) -> Double { volumes[id, default: 1] }
    func isMuted(_ id: String) -> Bool { muted.contains(id) }

    func setVolume(_ volume: Double, of id: String) {
        volumes[id] = volume >= 0.995 ? nil : min(max(volume, 0), 1)
        muted.remove(id)
        commit(id)
    }

    func toggleMute(_ id: String) {
        if muted.remove(id) == nil { muted.insert(id) }
        commit(id)
    }

    func setOutputVolume(_ volume: Double) {
        output.volume = Float(volume)
        if volume > 0 { output.isMuted = false }
        engine.setSystemVolume(Float(volume))
    }

    func setOutputDragging(_ dragging: Bool) {
        isDraggingOutput = dragging
        if !dragging { engine.refresh() }
    }

    func selectOutput(_ device: OutputDevice) { engine.selectOutput(device.id) }

    func openSoundSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
    }

    /// Como el icono de macOS: el de los cascos si están puestos; si no, un altavoz con más o menos ondas.
    var menuBarSymbol: String {
        if output.isMuted { return "speaker.slash.fill" }
        if let symbol = devices.first(where: { $0.id == output.deviceID })?.symbol,
           symbol == "headphones" || symbol.hasPrefix("airpods") { return symbol }
        guard output.canChangeVolume else { return "speaker.wave.2.fill" }
        switch output.volume {
        case ..<0.005: return "speaker.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    func toggleOutputMute() {
        output.isMuted.toggle()
        engine.setSystemMuted(output.isMuted)
    }

    func refresh() {
        guard !isDemo else { return }
        permission = .current
        opensAtLogin = SMAppService.mainApp.status == .enabled
        engine.refresh()
    }

    func requestPermission() {
        if permission == .denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        } else {
            CapturePermission.request { _ in DispatchQueue.main.async { self.refresh() } }
        }
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = String(localized: "No se pudo cambiar. Míralo en Ajustes > General > Ítems de inicio.")
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func shutDown() { engine.shutDown() }

    /// El oído no es lineal: al cuadrado, el 50 % suena más o menos a la mitad.
    private static func gain(_ volume: Double) -> Float { Float(volume * volume) }

    private func commit(_ id: String) {
        engine.setGain(muted.contains(id) ? 0 : Self.gain(volume(of: id)), for: id)
        UserDefaults.standard.set(volumes, forKey: "volumes")
        UserDefaults.standard.set(Array(muted), forKey: "mutedApps")
    }

    private func apply(_ snapshot: MixerSnapshot) {
        permission = .current
        if devices != snapshot.devices { devices = snapshot.devices }
        if !isDraggingOutput { output = snapshot.output }
        rows = snapshot.apps
            .filter { $0.isPlaying || $0.isRegular || volume(of: $0.id) < 1 || isMuted($0.id) }
            .map { app in
                let look = look(for: app)
                return AppRow(id: app.id, name: app.name, icon: look.icon, tint: look.tint,
                              isPlaying: app.isPlaying, hasFailed: snapshot.failedAppIDs.contains(app.id))
            }
            .sorted {
                $0.isPlaying != $1.isPlaying ? $0.isPlaying
                    : $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    private func look(for app: AudioApp) -> (icon: NSImage, tint: Color) {
        if let known = looks[app.id] { return known }
        let icon = NSRunningApplication(processIdentifier: app.pid)?.icon ?? NSWorkspace.shared.icon(for: .application)
        let look = (icon, icon.dominantTint)
        looks[app.id] = look
        return look
    }
}

private extension NSImage {
    /// Color más vivo del icono, ajustado para que se lea en claro y en oscuro.
    var dominantTint: Color {
        let side = 24
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return .gray }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()

        var weights = [CGFloat](repeating: 0, count: 12), hues = weights, saturations = weights
        for x in 0..<side {
            for y in 0..<side {
                guard let color = bitmap.colorAt(x: x, y: y), color.alphaComponent > 0.5 else { continue }
                let weight = color.saturationComponent * color.brightnessComponent
                guard weight > 0.2 else { continue }
                let bucket = min(Int(color.hueComponent * 12), 11)
                weights[bucket] += weight
                hues[bucket] += color.hueComponent * weight
                saturations[bucket] += color.saturationComponent * weight
            }
        }
        guard let best = weights.indices.max(by: { weights[$0] < weights[$1] }), weights[best] > 8 else { return .gray }
        return Color(hue: hues[best] / weights[best], saturation: min(max(saturations[best] / weights[best], 0.5), 0.85), brightness: 0.82)
    }
}
