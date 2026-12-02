import DartsCore
import SwiftData
import SwiftUI

/// The X01 setup: start score, rules and match format, then the common player section.
struct X01SetupView: View {
    let onStart: (X01Config, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: X01State.modeID, title: "X01", defaultConfig: X01Config(), summary: \.summary,
                      onStart: onStart) { config in
            X01Options(config: config)
        }
    }
}

private struct X01Options: View {
    @Binding var config: X01Config
    @State private var customChosen = false

    private var isCustom: Bool { customChosen || !X01Config.standardStartScores.contains(config.startScore) }

    var body: some View {
        Section("Start Score") {
            Picker("Start score", selection: scoreChoice) {
                ForEach(X01Config.standardStartScores, id: \.self) { Text("\($0)").tag($0) }
                Text("Custom").tag(0)
            }
            .pickerStyle(.menu)
            if isCustom {
                LabeledContent("Custom score") {
                    TextField("Score", value: $config.startScore, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                if !X01Config.startScoreRange.contains(config.startScore) {
                    Text("Use a score from \(X01Config.startScoreRange.lowerBound) to \(X01Config.startScoreRange.upperBound).")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
        }

        Section("Rules") {
            Picker("In", selection: $config.inRule) {
                ForEach(InRule.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Out", selection: $config.outRule) {
                ForEach(OutRule.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }

        Section("Format") {
            MatchTargetEditor(title: "Legs", unit: "leg", target: $config.format.legs)
            Toggle("Play sets", isOn: useSets.animation())
            if config.format.sets != nil {
                MatchTargetEditor(title: "Sets", unit: "set", target: setsBinding)
            }
        }
    }

    private var scoreChoice: Binding<Int> {
        Binding {
            isCustom ? 0 : config.startScore
        } set: { value in
            if value == 0 {
                customChosen = true
            } else {
                customChosen = false
                config.startScore = value
            }
        }
    }

    private var useSets: Binding<Bool> {
        Binding { config.format.sets != nil } set: { config.format.sets = $0 ? .firstTo(3) : nil }
    }

    private var setsBinding: Binding<MatchTarget> {
        Binding { config.format.sets ?? .firstTo(3) } set: { config.format.sets = $0 }
    }
}

/// Two form rows: the kind (First to / Best of), then the count with a stepper.
private struct MatchTargetEditor: View {
    let title: String
    let unit: String
    @Binding var target: MatchTarget

    var body: some View {
        Picker(title, selection: $target.kind) {
            Text("First to").tag(MatchTarget.Kind.firstTo)
            Text("Best of").tag(MatchTarget.Kind.bestOf)
        }
        .pickerStyle(.segmented)
        .onChange(of: target.kind) { _, kind in
            // Best of needs an odd count.
            if kind == .bestOf, target.count % 2 == 0 { target.count += 1 }
        }
        Stepper {
            Text(target.summary(unit: unit))
        } onIncrement: {
            target.count += target.kind == .bestOf ? 2 : 1
        } onDecrement: {
            target.count = max(1, target.count - (target.kind == .bestOf ? 2 : 1))
        }
    }
}

#Preview {
    NavigationStack {
        X01SetupView { _, _ in }
    }
    .modelContainer(PreviewData.container)
}
