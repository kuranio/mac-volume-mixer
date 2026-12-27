import SwiftUI

/// `--snapshot carpeta`: guarda el panel con datos de ejemplo, en claro y en oscuro (imágenes del README).
@MainActor
enum Snapshot {
    static func run(folder: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = MixerModel(demo: ())
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let view = NSHostingView(rootView: MixerView(model: model).background(Color(nsColor: .windowBackgroundColor)))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = view
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
        }
    }
}
