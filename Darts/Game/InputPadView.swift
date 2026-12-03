import DartsCore
import SwiftUI

/// The dart input pad of all game modes.
///
/// ```
/// [ 1 ][ 2 ][ 3 ][ 4 ][ 5 ][ 6 ][ 7 ]
/// [ 8 ][ 9 ][10 ][11 ][12 ][13 ][14 ]
/// [15 ][16 ][17 ][18 ][19 ][20 ][25 ]
/// [ 0 ][Bounce][ DOUBLE ][ TRIPLE ][ Undo ]
/// ```
/// DOUBLE and TRIPLE are toggles that reset after each dart. DOUBLE + 25 = Bull. TRIPLE disables 25.
/// The game screen owns the modifier, so that the visit strip can show it too.
struct InputPadView: View {
    @Binding var modifier: Modifier
    let canUndo: Bool
    var isEnabled = true
    /// The numbers (1...20, 25) that the mode highlights as targets.
    var highlightedNumbers: Set<Int> = []
    let onDart: (Segment) -> Void
    let onUndo: () -> Void
    /// Undo of the last visit (G6): a long press on the Undo key.
    var onUndoVisit: (() -> Void)?

    enum Modifier {
        case single, double, triple

        /// "Double" or "Triple", or `nil` for single.
        var title: String? {
            switch self {
            case .single: nil
            case .double: "Double"
            case .triple: "Triple"
            }
        }
    }

    private let spacing: CGFloat = 6
    private let keyHeight: CGFloat = 56

    var body: some View {
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<7, id: \.self) { column in
                        let index = row * 7 + column
                        numberKey(index == 20 ? 25 : index + 1)
                    }
                }
            }
            GridRow {
                key(label: Text("0"), accessibility: "Miss", style: .plain) { send(.miss) }
                key(label: Text("Bounce").font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.5),
                    accessibility: "Bounce-out", style: .plain) { send(.bounceOut) }
                toggleKey(.double, title: "DOUBLE", tint: .orange)
                    .gridCellColumns(2)
                toggleKey(.triple, title: "TRIPLE", tint: .purple)
                    .gridCellColumns(2)
                // Undo has a label and a gap, so that a slip from TRIPLE does not hit it.
                key(label: VStack(spacing: 1) {
                        Image(systemName: "arrow.uturn.backward").font(.body.weight(.semibold))
                        Text("Undo").font(.caption2.weight(.semibold))
                    }, accessibility: "Undo", style: .tinted(.red), enabled: canUndo) {
                    modifier = .single
                    onUndo()
                }
                .contextMenu {
                    if let onUndoVisit, canUndo {
                        Button("Undo Last Visit", systemImage: "arrow.uturn.backward.circle") {
                            modifier = .single
                            onUndoVisit()
                        }
                    }
                }
                .accessibilityActions {
                    if let onUndoVisit, canUndo {
                        Button("Undo Last Visit") {
                            modifier = .single
                            onUndoVisit()
                        }
                    }
                }
                .padding(.leading, 6)
            }
        }
        .disabled(!isEnabled)
        // The keys have a fixed, large size. Larger text would not fit, so the pad stops at xxxLarge.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // MARK: - Keys

    private func numberKey(_ number: Int) -> some View {
        let segment = segment(for: number)
        let prefix = switch modifier {
        case .single: ""
        case .double: number == 25 ? "" : "D"
        case .triple: "T"
        }
        let title = number == 25 && modifier == .double ? "Bull" : "\(prefix)\(number)"
        let isTarget = highlightedNumbers.contains(number)
        let style: KeyStyle.Kind = switch modifier {
        case .single: isTarget ? .highlighted : .plain
        case .double: .tinted(.orange)
        case .triple: .tinted(.purple)
        }
        return key(label: Text(title).font(.title3.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.6),
                   accessibility: segment?.spokenName ?? "\(number)", style: style, isTarget: isTarget,
                   enabled: segment != nil) {
            if let segment { send(segment) }
        }
        .accessibilityValue(isTarget ? "Target" : "")
    }

    private func toggleKey(_ value: Modifier, title: String, tint: Color) -> some View {
        let isOn = modifier == value
        return key(label: Text(title).font(.subheadline.weight(.bold)), accessibility: value == .double ? "Double" : "Triple",
                   style: isOn ? .filled(tint) : .tinted(tint)) {
            modifier = isOn ? .single : value
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func key(label: some View, accessibility: String, style: KeyStyle.Kind, isTarget: Bool = false,
                     enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .contentTransition(.identity)
                .frame(maxWidth: .infinity, minHeight: keyHeight)
        }
        .buttonStyle(KeyStyle(kind: style, isTarget: isTarget))
        .disabled(!enabled)
        .accessibilityLabel(accessibility)
    }

    private func segment(for number: Int) -> Segment? {
        switch (modifier, number) {
        case (.single, 25): .outerBull
        case (.double, 25): .bull
        case (.triple, 25): nil
        case (.single, _): .single(number)
        case (.double, _): .double(number)
        case (.triple, _): .triple(number)
        }
    }

    private func send(_ segment: Segment) {
        modifier = .single
        onDart(segment)
    }
}

/// The look of a pad key. It reacts at once on touch.
private struct KeyStyle: ButtonStyle {
    enum Kind {
        case plain
        case highlighted
        case tinted(Color)
        case filled(Color)
    }

    let kind: Kind
    /// A target of the mode. The key keeps a border also while DOUBLE or TRIPLE is on.
    var isTarget = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast

    /// With Increase Contrast, the key fills are stronger and each key has a border.
    private var isHighContrast: Bool { contrast == .increased }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .foregroundStyle(foreground)
            .background(background, in: shape)
            .overlay {
                if isTarget {
                    shape.strokeBorder(Color.accentColor, lineWidth: 2)
                } else if isHighContrast {
                    shape.strokeBorder(Color.primary.opacity(0.5), lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .contentShape(shape)
    }

    private var foreground: AnyShapeStyle {
        switch kind {
        case .plain, .highlighted: AnyShapeStyle(.primary)
        case .tinted(let color): AnyShapeStyle(color)
        case .filled: AnyShapeStyle(.white)
        }
    }

    private var background: AnyShapeStyle {
        switch kind {
        case .plain: AnyShapeStyle(.fill.secondary)
        case .highlighted: AnyShapeStyle(Color.accentColor.opacity(isHighContrast ? 0.3 : 0.15))
        case .tinted(let color): AnyShapeStyle(color.opacity(isHighContrast ? 0.3 : 0.16))
        case .filled(let color): AnyShapeStyle(color)
        }
    }
}

extension EnvironmentValues {
    /// The DOUBLE or TRIPLE modifier of the input pad, for the visit display.
    @Entry var padModifier: InputPadView.Modifier = .single
}

#Preview {
    @Previewable @State var modifier = InputPadView.Modifier.single
    InputPadView(modifier: $modifier, canUndo: true, highlightedNumbers: [15, 16, 17, 18, 19, 20, 25], onDart: { print($0) }, onUndo: {})
        .padding()
}
