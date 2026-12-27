//
//  DeskCameraObjectForm.swift
//  BetterCapture
//

import SwiftUI

/// The selected object's name, height and other details
struct DeskCameraObjectForm: View {
    @Bindable var viewModel: DeskCameraReviewViewModel
    let object: DeskCameraObject

    @FocusState private var isNaming: Bool

    var body: some View {
        Section("Selected Object") {
            HStack {
                TextField("Name", text: $viewModel.nameDraft, prompt: Text("Such as scissors"))
                    .focused($isNaming)
                    .onSubmit(viewModel.commitName)
                    .onChange(of: isNaming) {
                        if !isNaming { viewModel.commitName() }
                    }
                if !viewModel.names.isEmpty {
                    Menu("Names", systemImage: "list.bullet") {
                        ForEach(viewModel.names, id: \.self) { name in
                            Button(name) { viewModel.setName(name) }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Choose a name you've used before")
                }
            }
            TextField("Height in mm", value: height, format: .number, prompt: Text("Optional"))
                .help("How far it reaches above the mat. Without it, sizes come out slightly too large")
            Toggle("Round, like a pen", isOn: isRound)
                .help("Round things are widest at half their height")
            TextField("Tags", text: tags, prompt: Text("Such as open, steel"))
            TextField("Notes", text: notes)
            LabeledContent("Size") {
                if let length = object.length, let width = object.width {
                    VStack(alignment: .trailing) {
                        Text("\(length, format: .number.precision(.fractionLength(1))) x \(width, format: .number.precision(.fractionLength(1))) mm")
                            .monospacedDigit()
                        if !object.isCorrectedForHeight {
                            Text("At mat level. Add the height for its real size")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Button("Delete Object", systemImage: "trash", role: .destructive, action: viewModel.deleteSelected)
        }
    }

    private var height: Binding<Double?> {
        Binding { object.height } set: { height in
            viewModel.update { $0.height = height.flatMap { (0.1...300).contains($0) ? $0 : nil } }
        }
    }

    private var isRound: Binding<Bool> {
        Binding { object.isRound } set: { isRound in viewModel.update { $0.isRound = isRound } }
    }

    private var notes: Binding<String> {
        Binding { object.notes } set: { notes in viewModel.update { $0.notes = notes } }
    }

    private var tags: Binding<String> {
        Binding { object.tags.joined(separator: ", ") } set: { text in
            viewModel.update {
                $0.tags = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
        }
    }
}
