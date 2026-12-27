import SwiftUI

struct MixerView: View {
    @Bindable var model: MixerModel
    private static let rowHeight: CGFloat = 58
    private static let visibleRows = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            outputSection.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
            Divider()
            deviceList
            Divider()
            if model.permission != .granted { permissionNotice; Divider() }
            SectionTitle("Aplicaciones").padding(.top, 10)
            appList
            Divider()
            Button("Ajustes de sonido…", action: model.openSoundSettings)
                .buttonStyle(MenuRowStyle()).padding(6)
            Divider()
            footer.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(width: 330)
        .onAppear { model.refresh() }
    }

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sonido").font(.headline)
                Spacer()
                Percent(value: Double(model.output.volume), isMuted: model.output.isMuted, size: 20)
            }
            HStack(spacing: 8) {
                Fader(label: String(localized: "Volumen general"), value: Double(model.output.volume), tint: .accentColor,
                      isDimmed: model.output.isMuted, onDragging: model.setOutputDragging, onChange: model.setOutputVolume)
                    .disabled(!model.output.canChangeVolume)
                MuteButton(name: String(localized: "el volumen general"), isMuted: model.output.isMuted, action: model.toggleOutputMute)
                    .disabled(!model.output.canMute)
            }
            if !model.output.canChangeVolume {
                Text("Esta salida se regula desde el propio altavoz o monitor.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var deviceList: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Salida").padding(.bottom, 4)
            ForEach(model.devices) { device in
                let isSelected = device.id == model.output.deviceID
                Button { model.selectOutput(device) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: device.symbol)
                            .font(.system(size: 12))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.1)))
                        Text(device.name).lineLimit(1)
                    }
                }
                .buttonStyle(MenuRowStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            .padding(.horizontal, 6)
        }
        .padding(.top, 10).padding(.bottom, 6)
    }

    @ViewBuilder private var appList: some View {
        if model.rows.isEmpty {
            Text("Cuando una aplicación use el sonido, aparecerá aquí.")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.rows) { row in
                        AppRowView(row: row, model: model).frame(height: Self.rowHeight)
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: CGFloat(min(model.rows.count, Self.visibleRows)) * Self.rowHeight + 12)
            .disabled(model.permission != .granted)
        }
    }

    private var permissionNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Falta un permiso").font(.headline)
            Text(model.permission == .denied
                 ? "Activa Mac Volume Mixer en «Solo grabación de audio del sistema», dentro de Ajustes. Después, cierra y vuelve a abrir la app."
                 : "Para cambiar el volumen de cada aplicación, macOS pide permiso para usar su sonido. No se graba nada.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(model.permission == .denied ? "Abrir Ajustes" : "Dar permiso", action: model.requestPermission)
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Toggle("Abrir al iniciar sesión", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Salir") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            if let error = model.loginError { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .font(.callout)
    }
}

private struct SectionTitle: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
    }
}

/// Fila que se ilumina al pasar por encima, como en los menús de macOS.
private struct MenuRowStyle: ButtonStyle {
    @State private var isHovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 7).fill(.primary.opacity(configuration.isPressed ? 0.16 : isHovered ? 0.08 : 0)))
            .onHover { isHovered = $0 }
    }
}

private struct AppRowView: View {
    let row: AppRow
    let model: MixerModel

    var body: some View {
        let volume = model.volume(of: row.id), isMuted = model.isMuted(row.id)
        HStack(spacing: 10) {
            Image(nsImage: row.icon).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
            VStack(spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.name).font(.callout.weight(.medium)).lineLimit(1)
                    if row.hasFailed {
                        Text("no se deja ajustar").font(.caption).foregroundStyle(.red)
                    } else if row.isPlaying {
                        Text("sonando").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Percent(value: volume, isMuted: isMuted, size: 12)
                }
                Fader(label: String(localized: "Volumen de \(row.name)"), value: volume, tint: row.tint, isDimmed: isMuted) {
                    model.setVolume($0, of: row.id)
                }
            }
            MuteButton(name: row.name, isMuted: isMuted) { model.toggleMute(row.id) }
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 5)
        }
        .padding(.horizontal, 16)
    }
}

private struct Percent: View {
    let value: Double
    let isMuted: Bool
    let size: CGFloat

    var body: some View {
        Text(isMuted ? String(localized: "Silencio") : value.formatted(.percent.precision(.fractionLength(0))))
            .font(.system(size: size, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(isMuted ? .secondary : .primary)
            .accessibilityHidden(true)
    }
}

private struct MuteButton: View {
    let name: String
    let isMuted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13))
                .foregroundStyle(isMuted ? Color.red : Color.secondary)
                .frame(width: 26, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isMuted ? "Volver a oír \(name)" : "Silenciar \(name)")
        .accessibilityLabel(isMuted ? "Volver a oír \(name)" : "Silenciar \(name)")
    }
}
