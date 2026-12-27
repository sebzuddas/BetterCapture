//
//  DeskCameraSection.swift
//  BetterCapture
//

import SwiftUI

/// The menu's controls for filming the desk with the phone
struct DeskCameraSection: View {
    let viewModel: DeskCameraViewModel

    private var settings: SettingsStore { viewModel.settings }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionHeader(title: "Desk Camera")

                Group {
                    Toggle(
                        "Light",
                        systemImage: viewModel.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                        isOn: torch
                    )
                        .labelStyle(.iconOnly)
                        .help("Turn on the phone's light")
                    Toggle("2x", isOn: zoom)
                        .help("Zoom in to 2x. Drag the picture to move the zoom")
                    Toggle("Mat", isOn: mat)
                        .help("Follow the cutting mat with a 9:16 frame. Main camera only")
                        .disabled(!viewModel.canUseMat)
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .disabled(viewModel.isRecording)

                Button("Rotate", systemImage: "rotate.right", action: viewModel.rotate)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Turn the picture by 90 degrees")
                    .disabled(viewModel.isRecording)
                    .padding(.trailing, 12)
            }
            .padding(.top, 8)

            Picker("Camera", selection: lens) {
                ForEach(DeskCameraLens.allCases, id: \.self) { lens in
                    Text(lens.label).tag(lens)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(viewModel.isRecording)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

            DeskCameraPicture(viewModel: viewModel, isZoomMovable: true)

            if settings.isDeskCameraMatOn {
                DeskCameraMatBufferStepper(settings: settings)
                DeskCameraPhotoButton(viewModel: viewModel)
            }

            DeskCameraModePicker(settings: settings)
                .disabled(viewModel.isRecording)

            DeskCameraRecordButton(viewModel: viewModel)

            if settings.isDeskCameraMatOn {
                Text("Turn off Mat to record. Recording with it comes later.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }

            if viewModel.isRecording, settings.deskCameraMode == .timelapse {
                Text("Timelapse so far: \(viewModel.formattedTimelapseDuration)")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }

            if viewModel.isRecording, viewModel.isMissingSound {
                Label("Microphone lost. Recording without sound.", systemImage: "mic.slash.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 12)
            }
        }
        .onAppear { viewModel.beginViewing() }
        .onDisappear { viewModel.endViewing() }
    }

    private var lens: Binding<DeskCameraLens> {
        Binding { settings.deskCameraLens } set: { viewModel.select($0) }
    }

    private var torch: Binding<Bool> {
        Binding { viewModel.isTorchOn } set: { viewModel.setTorchOn($0) }
    }

    private var mat: Binding<Bool> {
        Binding { settings.isDeskCameraMatOn } set: { viewModel.setMatOn($0) }
    }

    private var zoom: Binding<Bool> {
        Binding { settings.isDeskCameraZoomed } set: { viewModel.setZoomed($0) }
    }
}

/// Starts or stops a desk recording, showing its elapsed time
struct DeskCameraRecordButton: View {
    let viewModel: DeskCameraViewModel

    var body: some View {
        if viewModel.isRecording {
            MenuBarActionButton(title: "Stop Desk Recording", systemImage: "stop.circle", accentColor: .red) {
                Task { await viewModel.stopRecording() }
            }
            .overlay(alignment: .trailing) {
                Text(viewModel.formattedRecordingDuration)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 24)
                    .allowsHitTesting(false)
            }
        } else {
            MenuBarActionButton(
                title: viewModel.recordTitle,
                systemImage: "record.circle",
                accentColor: .green,
                isDisabled: !viewModel.canStartRecording,
                action: viewModel.startRecording
            )
        }
    }
}

/// The live picture across the menu's full width, with the camera's status on top while it isn't live
struct DeskCameraPicture: View {
    let viewModel: DeskCameraViewModel
    /// Whether dragging the picture moves the zoom
    var isZoomMovable = false

    /// How far a drag has shifted the picture, as a share of its size.
    /// Stays until the camera shows the new area.
    @State private var shift = CGSize.zero

    private var aspectRatio: CGFloat {
        viewModel.settings.deskCameraQuarterTurns.isMultiple(of: 2) && viewModel.mat == nil ? 16 / 9 : 9 / 16
    }

    var body: some View {
        DeskCameraLiveView(
            preview: viewModel.preview,
            quarterTurns: viewModel.settings.deskCameraQuarterTurns,
            frame: viewModel.mat?.frame.rect
        )
        .visualEffect { [shift] content, geometry in
            content.offset(x: shift.width * geometry.size.width, y: shift.height * geometry.size.height)
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .background(.black)
        .clipped()
        .overlay {
            if let mat = viewModel.mat, viewModel.status == .live {
                DeskCameraMatOverlay(mat: mat, quarterTurns: viewModel.settings.deskCameraQuarterTurns)
            }
        }
        .overlay {
            if isZoomMovable, viewModel.canMoveZoom {
                DeskCameraZoomDragArea(viewModel: viewModel, shift: $shift)
            }
        }
        .onChange(of: viewModel.status) {
            if viewModel.status != .connecting {
                shift = .zero
            }
        }
        .overlay {
            switch viewModel.status {
            case .off, .live:
                EmptyView()
            case .connecting:
                ProgressView()
                    .controlSize(.small)
            case .failed(let error):
                Text(error.localizedDescription)
                    .font(.callout)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)
            }
        }
        .padding(.vertical, 8)
    }
}
