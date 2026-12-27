import SwiftUI

/// Mando horizontal: se arrastra desde cualquier punto y con doble clic vuelve al 100 %.
struct Fader: View {
    let label: String
    let value: Double
    var tint: Color
    var isDimmed = false
    var onDragging: (Bool) -> Void = { _ in }
    let onChange: (Double) -> Void

    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool
    @State private var isDragging = false
    private let knob: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            let travel = geometry.size.width - knob - 6
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 7).fill(.primary.opacity(0.09))
                RoundedRectangle(cornerRadius: 7)
                    .fill(tint.opacity(isDimmed ? 0.28 : 0.9))
                    .frame(width: knob + 6 + travel * value)
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(.white)
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                    .frame(width: knob, height: isDragging ? 18 : 14)
                    .offset(x: 3 + travel * value)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if !isDragging { isDragging = true; onDragging(true) }
                    onChange(min(max((drag.location.x - 3 - knob / 2) / travel, 0), 1))
                }
                .onEnded { _ in isDragging = false; onDragging(false) })
            .simultaneousGesture(TapGesture(count: 2).onEnded { onChange(1) })
        }
        .frame(height: 24)
        .opacity(isEnabled ? 1 : 0.45)
        .animation(.easeOut(duration: 0.12), value: isDragging)
        .focusable(isEnabled, interactions: .activate)
        .focused($isFocused)
        .focusEffectDisabled()
        .overlay { if isFocused { RoundedRectangle(cornerRadius: 9).stroke(Color.accentColor, lineWidth: 2).padding(-2) } }
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: step(-0.05)
            case .right, .up: step(0.05)
            default: break
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { step($0 == .increment ? 0.05 : -0.05) }
    }

    private func step(_ amount: Double) { onChange(min(max(value + amount, 0), 1)) }
}
