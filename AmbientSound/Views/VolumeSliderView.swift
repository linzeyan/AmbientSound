import SwiftUI

struct VolumeSliderView: View {
    let value: Float
    var label: String? = nil
    let onChange: (Float) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label {
                Text(label)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
            }
            Slider(
                value: Binding(get: { Double(value) }, set: { onChange(Float($0)) }),
                in: 0...1
            )
            .tint(Theme.accent)
            .accessibilityLabel(label ?? "主音量".localized)
            .accessibilityValue("\(Int(value * 100))%")
        }
    }
}
