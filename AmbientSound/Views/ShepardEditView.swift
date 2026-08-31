import SwiftUI

/// Editor for a descending tone. Mirrors DroneEditView, including the rule
/// that auditioning stops on any parameter change — the generator's window is
/// fixed when its node is built.
struct ShepardEditView: View {
    /// nil when creating a new one.
    let shepard: CustomShepard?
    let onSave: (CustomShepard) -> Void

    @EnvironmentObject private var audioStore: AudioStore
    @Environment(\.dismiss) private var dismiss

    @State private var paceSeconds: Double
    @State private var lowestHz: Double
    @State private var name: String
    @State private var glyph: String
    @State private var nameEdited: Bool
    @State private var glyphEdited: Bool
    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case pace, lowest, name, glyph
    }

    init(shepard: CustomShepard?, onSave: @escaping (CustomShepard) -> Void) {
        self.shepard = shepard
        self.onSave = onSave
        let source = shepard ?? CustomShepard()
        _paceSeconds = State(initialValue: source.paceSeconds)
        _lowestHz = State(initialValue: source.lowestHz)
        _name = State(initialValue: source.name)
        _glyph = State(initialValue: source.glyph)
        _nameEdited = State(initialValue: shepard != nil && source.name != source.generatedName)
        _glyphEdited = State(initialValue: shepard != nil && source.glyph != "降")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                EditorHeader(title: shepard == nil ? "新增下降音" : "編輯下降音", onSave: save)

                Text("音高持續下降卻永遠到不了底，因為泛音在無聲處繞回高處。".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)

                FrequencyField(
                    title: "下降速度",
                    value: $paceSeconds,
                    range: CustomShepard.paceRange,
                    unit: "秒",
                    field: Field.pace,
                    focus: $focusedField,
                    hint: "降一個八度所需的秒數，越大越不易察覺。"
                )

                FrequencyField(
                    title: "最低音",
                    value: $lowestHz,
                    range: CustomShepard.lowestRange,
                    field: Field.lowest,
                    focus: $focusedField,
                    hint: "音域的底端，往上七個八度。"
                )

                AuditionButton(isPlaying: audioStore.isPreviewingTone) {
                    if audioStore.isPreviewingTone {
                        audioStore.stopTonePreview()
                    } else {
                        audioStore.previewShepard(draft)
                    }
                }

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
        .onChange(of: paceSeconds) { _ in parametersChanged() }
        .onChange(of: lowestHz) { _ in parametersChanged() }
    }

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
                    set: { glyph = String($0.prefix(1)); glyphEdited = true }
                ))
                .focused($focusedField, equals: .glyph)
            }
        }
    }

    private var draft: CustomShepard {
        CustomShepard(
            id: shepard?.id ?? UUID().uuidString,
            name: nameEdited ? name : "",
            glyph: glyphEdited ? glyph : "降",
            paceSeconds: paceSeconds,
            lowestHz: lowestHz,
            createdAt: shepard?.createdAt ?? Date()
        )
    }

    private func parametersChanged() {
        audioStore.stopTonePreview()
        if !nameEdited { name = draft.generatedName }
    }

    private func save() {
        audioStore.stopTonePreview()
        onSave(draft)
        dismiss()
    }
}
