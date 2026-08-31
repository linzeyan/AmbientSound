import SwiftUI

/// Editor for an ambient pad. Mirrors ToneEditView, including the rule that
/// auditioning stops on any parameter change — the generator's partials are
/// fixed when its node is built.
struct DroneEditView: View {
    /// nil when creating a new drone.
    let drone: CustomDrone?
    let onSave: (CustomDrone) -> Void

    @EnvironmentObject private var audioStore: AudioStore
    @Environment(\.dismiss) private var dismiss

    @State private var rootHz: Double
    @State private var driftSeconds: Double
    @State private var brightness: Double
    @State private var name: String
    @State private var glyph: String
    @State private var nameEdited: Bool
    @State private var glyphEdited: Bool
    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case root, drift, name, glyph
    }

    init(drone: CustomDrone?, onSave: @escaping (CustomDrone) -> Void) {
        self.drone = drone
        self.onSave = onSave
        let source = drone ?? CustomDrone()
        _rootHz = State(initialValue: source.rootHz)
        _driftSeconds = State(initialValue: source.driftSeconds)
        _brightness = State(initialValue: source.brightness)
        _name = State(initialValue: source.name)
        _glyph = State(initialValue: source.glyph)
        _nameEdited = State(initialValue: drone != nil && source.name != source.generatedName)
        _glyphEdited = State(initialValue: drone != nil && source.glyph != "空")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                EditorHeader(title: drone == nil ? "新增空音" : "編輯空音", onSave: save)

                Text("由數個微微失諧的泛音疊成，緩慢起伏。".localized)
                    .font(Theme.serif(12))
                    .foregroundColor(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)

                FrequencyField(
                    title: "基頻",
                    value: $rootHz,
                    range: CustomDrone.rootRange,
                    field: Field.root,
                    focus: $focusedField,
                    hint: rootHz < 60 ? "手機喇叭放不出這麼低的基頻，但泛音仍聽得到。" : nil,
                    presetsTitle: "音高",
                    presets: FrequencyPreset.droneRoots
                )

                FrequencyField(
                    title: "起伏週期",
                    value: $driftSeconds,
                    range: CustomDrone.driftRange,
                    unit: "秒",
                    field: Field.drift,
                    focus: $focusedField,
                    hint: "泛音兩兩失諧產生的緩慢起伏，數字是最低泛音起伏一次的秒數。"
                )

                BalanceSlider(
                    title: "音色",
                    value: $brightness,
                    range: CustomDrone.brightnessRange,
                    lowLabel: "低沉",
                    highLabel: "明亮"
                )

                AuditionButton(isPlaying: audioStore.isPreviewingTone) {
                    if audioStore.isPreviewingTone {
                        audioStore.stopTonePreview()
                    } else {
                        audioStore.previewDrone(draft)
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
        .onChange(of: rootHz) { _ in parametersChanged() }
        .onChange(of: driftSeconds) { _ in parametersChanged() }
        .onChange(of: brightness) { _ in parametersChanged() }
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

    private var draft: CustomDrone {
        CustomDrone(
            id: drone?.id ?? UUID().uuidString,
            name: nameEdited ? name : "",
            glyph: glyphEdited ? glyph : "空",
            rootHz: rootHz,
            driftSeconds: driftSeconds,
            brightness: brightness,
            createdAt: drone?.createdAt ?? Date()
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
