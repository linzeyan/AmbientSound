import SwiftUI

/// Editor for a synthesized tone, used for both creation and editing.
///
/// The audition button stops whenever a parameter changes: the render block
/// captures its frequencies when the node is built, so changing them means
/// rebuilding the node — and restarting mid-fade would race the engine's own
/// stop ramp. Stopping is the honest, click-free behaviour.
struct ToneEditView: View {
    /// nil when creating a new tone.
    let tone: CustomTone?
    let onSave: (CustomTone) -> Void

    @EnvironmentObject private var audioStore: AudioStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: ToneMode
    @State private var carrierHz: Double
    @State private var beatHz: Double
    @State private var name: String
    @State private var glyph: String
    /// Once the user types their own name/glyph, the parameters stop
    /// overwriting them.
    @State private var nameEdited: Bool
    @State private var glyphEdited: Bool
    @FocusState private var focusedField: Field?

    fileprivate enum Field: Hashable {
        case carrier, beat, name, glyph
    }

    init(tone: CustomTone?, onSave: @escaping (CustomTone) -> Void) {
        self.tone = tone
        self.onSave = onSave
        let source = tone ?? CustomTone()
        _mode = State(initialValue: source.mode)
        _carrierHz = State(initialValue: source.carrierHz)
        _beatHz = State(initialValue: source.beatHz)
        _name = State(initialValue: source.name)
        _glyph = State(initialValue: source.glyph)
        // An existing tone's name is the user's until proven otherwise; a new
        // one tracks the parameters until they type.
        _nameEdited = State(initialValue: tone != nil && source.name != source.generatedName)
        _glyphEdited = State(initialValue: tone != nil && source.glyph != source.mode.defaultGlyph)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                modePicker
                frequencySection
                if mode.usesBeat {
                    beatSection
                }
                auditionButton
                nameSection
            }
            .padding(20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成".localized) { focusedField = nil }
            }
        }
        .onDisappear { audioStore.stopTonePreview() }
        .onChange(of: mode) { _ in parametersChanged() }
        .onChange(of: carrierHz) { _ in parametersChanged() }
        .onChange(of: beatHz) { _ in parametersChanged() }
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            Text((tone == nil ? "新增純音" : "編輯純音").localized)
                .font(Theme.serif(20).bold())
                .foregroundColor(Theme.text)
            Spacer()
            Button(action: save) {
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

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("模式".localized, selection: $mode) {
                ForEach(ToneMode.allCases) { option in
                    Text(option.label.localized).tag(option)
                }
            }
            .pickerStyle(.segmented)

            Text(modeHint.localized)
                .font(Theme.serif(12))
                .foregroundColor(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var frequencySection: some View {
        FrequencyField(
            title: mode.usesBeat ? "載波頻率" : "頻率",
            value: $carrierHz,
            range: CustomTone.carrierRange,
            field: .carrier,
            focus: $focusedField,
            hint: carrierHz < 150 ? "手機喇叭放不出這麼低的頻率，請使用耳機。" : nil,
            presetsTitle: "常用頻率",
            presets: TonePreset.carriers
        )
    }

    private var beatSection: some View {
        FrequencyField(
            title: "節拍頻率",
            value: $beatHz,
            range: CustomTone.beatRange,
            field: .beat,
            focus: $focusedField,
            hint: nil,
            presetsTitle: "腦波頻段",
            presets: TonePreset.beats
        )
    }

    private var auditionButton: some View {
        Button {
            if audioStore.isPreviewingTone {
                audioStore.stopTonePreview()
            } else {
                audioStore.previewTone(draft)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: audioStore.isPreviewingTone ? "stop.fill" : "play.fill")
                    .font(.system(size: 13))
                Text((audioStore.isPreviewingTone ? "停止試聽" : "試聽").localized)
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

    /// Both fields mark themselves edited from the binding's setter, not from
    /// onChange: parametersChanged() writes to `name` too, and an onChange
    /// would read that as the user typing and freeze the auto-naming.
    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            LabeledField(title: "名稱") {
                TextField("", text: Binding(
                    get: { name },
                    set: { name = $0; nameEdited = true }
                ))
                .focused($focusedField, equals: .name)
            }
            LabeledField(title: "代表字") {
                TextField("", text: Binding(
                    get: { glyph },
                    // The card shows exactly one character.
                    set: { glyph = String($0.prefix(1)); glyphEdited = true }
                ))
                .focused($focusedField, equals: .glyph)
            }
        }
    }

    // MARK: - Logic

    private var modeHint: String {
        switch mode {
        case .pure:
            return "單一頻率的正弦波，兩耳相同。"
        case .binaural:
            return "左右耳各差半個節拍，節拍在腦中形成——必須戴耳機。"
        case .isochronic:
            return "載波依節拍開關，外放也聽得到。"
        }
    }

    /// The tone as currently configured, for both audition and save.
    private var draft: CustomTone {
        CustomTone(
            id: tone?.id ?? UUID().uuidString,
            name: nameEdited ? name : "",
            glyph: glyphEdited ? glyph : mode.defaultGlyph,
            mode: mode,
            carrierHz: carrierHz,
            beatHz: beatHz,
            createdAt: tone?.createdAt ?? Date()
        )
    }

    private func parametersChanged() {
        audioStore.stopTonePreview()
        if !nameEdited { name = draft.generatedName }
        if !glyphEdited { glyph = mode.defaultGlyph }
    }

    private func save() {
        audioStore.stopTonePreview()
        onSave(draft)
        dismiss()
    }
}

/// A frequency row: numeric entry for precision, slider for exploration.
/// The slider is logarithmic — on a linear 20–2000 Hz track the entire
/// useful low end would be squeezed into the first few points.
private struct FrequencyField: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let field: ToneEditView.Field
    var focus: FocusState<ToneEditView.Field?>.Binding
    let hint: String?
    let presetsTitle: String
    let presets: [TonePreset]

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
                Text(verbatim: "Hz")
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

            presetRow
        }
    }

    /// Horizontal chips. The row scrolls rather than wrapping so it stays one
    /// line tall regardless of how many presets a list holds.
    private var presetRow: some View {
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

    private func presetChip(_ preset: TonePreset) -> some View {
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

private struct LabeledField<Content: View>: View {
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
