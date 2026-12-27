import Foundation

/// Permiso «Grabación de audio del sistema». macOS no tiene API pública para consultarlo y,
/// sin él, una app silenciada para bajarle el volumen se quedaría muda: por eso se comprueba antes.
enum CapturePermission {
    case granted, denied, notDetermined

    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void
    private static let service = "kTCCServiceAudioCapture" as CFString
    nonisolated(unsafe) private static let handle =
        dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    static var current: CapturePermission {
        guard let handle, let symbol = dlsym(handle, "TCCAccessPreflight") else { return .notDetermined }
        switch unsafeBitCast(symbol, to: Preflight.self)(service, nil) {
        case 0: return .granted
        case 1: return .denied
        default: return .notDetermined
        }
    }

    static func request(_ completion: @escaping (Bool) -> Void) {
        guard let handle, let symbol = dlsym(handle, "TCCAccessRequest") else { return completion(false) }
        unsafeBitCast(symbol, to: Request.self)(service, nil, completion)
    }
}
