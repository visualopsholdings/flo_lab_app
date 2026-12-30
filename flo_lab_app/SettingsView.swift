import SwiftUI

struct SettingsView: View {
    @AppStorage("hoverHintDelay") private var hoverHintDelay: Double = 0.35

    var body: some View {
        Form {
            Section("Hover Hints") {
                HStack {
                    Text("Delay")
                    Spacer()
                    Text(String(format: "%.2f s", hoverHintDelay))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $hoverHintDelay, in: 0...2.0, step: 0.05)
                Text("Time before button hints appear on hover.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Preview Hint") {}
                        .hoverHint("This is a hover hint")
                    Spacer()
                }
                .padding(.top, 8)
            }
        }
        .frame(width: 360)
        .padding()
    }
}
