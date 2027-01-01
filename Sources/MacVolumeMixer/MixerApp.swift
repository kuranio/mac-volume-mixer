import ServiceManagement
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        if let index = CommandLine.arguments.firstIndex(of: "--self-test"), CommandLine.arguments.count > index + 1 {
            SelfTest.run(reportPath: CommandLine.arguments[index + 1])
        } else if let index = CommandLine.arguments.firstIndex(of: "--engine-test"), CommandLine.arguments.count > index + 2 {
            EngineTest.run(bundleID: CommandLine.arguments[index + 1], reportPath: CommandLine.arguments[index + 2])
        } else if let index = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > index + 1 {
            Snapshot.run(folder: CommandLine.arguments[index + 1])
        } else if CommandLine.arguments.contains("--open-at-login") {
            do { try SMAppService.mainApp.register() } catch { print("ERROR: \(error)") }
            print(SMAppService.mainApp.status == .enabled ? "enabled" : "not enabled (\(SMAppService.mainApp.status.rawValue))")
        } else {
            MixerApp.main()
        }
    }
}

struct MixerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MixerView(model: delegate.model)
        } label: {
            MenuBarIcon(model: delegate.model)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarIcon: View {
    let model: MixerModel
    var body: some View { Image(systemName: model.menuBarSymbol).accessibilityLabel(Text("Sonido y volumen de las aplicaciones")) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = MixerModel()
    func applicationWillTerminate(_ notification: Notification) { model.shutDown() }
}
