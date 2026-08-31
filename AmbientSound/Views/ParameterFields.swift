import SwiftUI

/// Editor rows shared by the tone and drone editors.
///
/// Generic over the focus-field type so each editor keeps its own `Field`
/// enum; they have different parameters, and a shared enum would list cases
/// that only one of them can ever reach.

/// A numeric parameter: typed entry for precision, slider for exploration,
/// optional one-tap presets.
///
/// The slider is logarithmic — on a linear 20–2000 Hz track the entire useful
/// low end would be squeezed into the first few points.
struct FrequencyField<Field: Hashable>: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit: String = "Hz"
    let field: Field
    var focus: FocusState<Field?>.Binding
    var hint: String?
    var presetsTitle: String?
    var presets: [FrequencyPreset] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title.localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                Spacer()
                TextField("", value: $value, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused(focus, equals: field)
                    .frame(width: 90)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Theme.bgElevated)
                    .cornerRadius(8)
                    .foregroundColor(Theme.text)
                Text(unit.localized)
                    .font(Theme.serif(13))
                    .foregroundColor(Theme.textDim)
            }

            Slider(value: logValue, in: 0...1)
                .tint(Theme.accent)

            if let hint {
                Text(hint.localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let presetsTitle, !presets.isEmpty {
                presetRow(presetsTitle)
            }
        }
    }

    /// Horizontal chips. The row scrolls rather than wrapping so it stays one
    /// line tall regardless of how many presets a list holds.
    private func presetRow(_ presetsTitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(presetsTitle.localized)
                .font(Theme.serif(11))
                .foregroundColor(Theme.textDim)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets) { preset in
                        presetChip(preset)
                    }
                }
                .padding(.horizontal, 1) // keeps the selected outline from clipping
            }
        }
        .padding(.top, 2)
    }

    private func presetChip(_ preset: FrequencyPreset) -> some View {
        // Tolerance rather than equality: the slider quantizes to one decimal,
        // so an exactly-typed 528 and a dragged 528.0 must both read as active.
        let active = abs(value - preset.hertz) < 0.05
        return Button {
            value = preset.hertz
        } label: {
            Text(preset.label)
                .font(Theme.serif(13))
                .foregroundColor(active ? .white : Theme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? Theme.accent : Theme.bgElevated)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(active ? .clear : Theme.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Maps the range onto 0…1 logarithmically, clamping on the way in so a
    /// typed out-of-range number can't drive the slider off its track.
    private var logValue: Binding<Double> {
        let low = log(range.lowerBound)
        let high = log(range.upperBound)
        return Binding(
            get: {
                let clamped = min(max(value, range.lowerBound), range.upperBound)
                return (log(clamped) - low) / (high - low)
            },
            set: { value = (exp(low + $0 * (high - low)) * 10).rounded() / 10 }
        )
    }
}

/// A parameter with no meaningful unit, where the ends of the range say more
/// than the number does — brightness, for instance.
struct BalanceSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let lowLabel: String
    let highLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.localized)
                .font(Theme.serif(12))
                .foregroundColor(Theme.textDim)
            Slider(value: $value, in: range)
                .tint(Theme.accent)
            HStack {
                Text(lowLabel.localized)
                Spacer()
                Text(highLabel.localized)
            }
            .font(Theme.serif(11))
            .foregroundColor(Theme.textDim)
        }
    }
}

struct LabeledField<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.localized)
                .font(Theme.serif(12))
                .foregroundColor(Theme.textDim)
            content
                .padding(12)
                .background(Theme.bgElevated)
                .cornerRadius(8)
                .foregroundColor(Theme.text)
        }
    }
}

/// The audition button both editors use. Preview is a single shared slot in
/// AudioStore, so only one editor can be open and sounding at a time — which
/// is also true of the sheets themselves.
struct AuditionButton: View {
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 13))
                Text((isPlaying ? "停止試聽" : "試聽").localized)
                    .font(Theme.serif(15))
            }
            .foregroundColor(Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.bgElevated)
            .cornerRadius(Theme.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                    .stroke(Theme.accent.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Sheet header: title on the left, save on the right.
struct EditorHeader: View {
    let title: String
    let onSave: () -> Void

    var body: some View {
        HStack {
            Text(title.localized)
                .font(Theme.serif(20).bold())
                .foregroundColor(Theme.text)
            Spacer()
            Button(action: onSave) {
                Text("儲存".localized)
                    .fontWeight(.medium)
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Theme.accent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}
