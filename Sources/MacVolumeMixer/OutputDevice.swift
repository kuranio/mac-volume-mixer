import CoreAudio
import Foundation

struct OutputDevice: Identifiable, Equatable {
    let id: AudioObjectID
    let name: String
    let symbol: String

    /// Las salidas que se pueden elegir, en el orden de macOS y sin las internas de Mac Volume Mixer.
    static func all() -> [OutputDevice] {
        AudioObjectID.system.objects(kAudioHardwarePropertyDevices).filter { device in
            device.value(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioObjectPropertyScopeOutput, default: UInt32(0)) == 1
                && !(device.string(kAudioDevicePropertyDeviceUID) ?? "").hasPrefix(AppTap.uidPrefix)
        }
        .map { OutputDevice(id: $0, name: $0.string(kAudioObjectPropertyName) ?? String(localized: "Salida de sonido"), symbol: symbol(for: $0)) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func symbol(for device: AudioObjectID) -> String {
        let name = (device.string(kAudioObjectPropertyName) ?? "").lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        switch device.value(kAudioDevicePropertyTransportType, default: UInt32(0)) ?? 0 {
        case kAudioDeviceTransportTypeBuiltIn:
            let source = device.value(kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput, default: UInt32(0))
            return source == 0x6864_706E /* 'hdpn' */ ? "headphones" : "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
        case kAudioDeviceTransportTypeAirPlay: return "hifispeaker.fill"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
        default: return "speaker.wave.2.fill"
        }
    }
}
