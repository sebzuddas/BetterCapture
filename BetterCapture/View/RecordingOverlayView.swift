//
//  RecordingOverlayView.swift
//  BetterCapture
//
//  Created by Joshua Sattler on 14.03.26.
//

import SwiftUI

/// The SwiftUI content view hosted inside the recording overlay panel.
/// Shows a live preview and buttons to start recording or dismiss it, for the desk camera
/// as well while a phone is connected.
struct RecordingOverlayView: View {
    let viewModel: RecorderViewModel
    let deskCameraPair: DeskCameraPairViewModel?
    let onSizeChange: (CGSize) -> Void
    let onDismiss: () -> Void

    @State private var currentPreview: NSImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                previewArea
                if let desk = deskCameraPair?.desk, desk.isPhoneAvailable {
                    DeskCameraPicture(viewModel: desk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                }
            }
            buttonRow
        }
        .padding(10)
        .padding(.top, 4)
        .frame(width: deskCameraPair?.desk.isPhoneAvailable == true ? 550 : 280)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self, of: \.size, action: onSizeChange)
        .onChange(of: viewModel.previewService.previewImage) { _, newImage in
            currentPreview = newImage
        }
        .onAppear {
            currentPreview = viewModel.previewService.previewImage
        }
    }

    // MARK: - Preview Area

    private var previewArea: some View {
        ZStack {
            if let image = currentPreview {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.black.opacity(0.15))
                    .overlay {
                        ProgressView()
                            .controlSize(.small)
                    }
            }

            // "LIVE" badge — only shown when preview is streaming
            if viewModel.previewService.isCapturing {
                VStack {
                    HStack {
                        Spacer()
                        Text("LIVE")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.red, in: .capsule)
                    }
                    Spacer()
                }
                .padding(6)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 160)
    }

    // MARK: - Buttons

    private var buttonRow: some View {
        VStack(spacing: 6) {
            let offersDesk = deskCameraPair?.desk.isPhoneAvailable == true

            HStack(spacing: 6) {
                Button(offersDesk ? "Record Screen" : "Start Recording", systemImage: "record.circle") {
                    Task {
                        await viewModel.startRecording()
                    }
                }

                if let deskCameraPair, offersDesk, !deskCameraPair.desk.isRecording {
                    Group {
                        Button(deskCameraPair.desk.recordTitle, systemImage: "web.camera") {
                            deskCameraPair.desk.startRecording()
                            onDismiss()
                        }

                        Button("Record Both", systemImage: "record.circle") {
                            Task {
                                await deskCameraPair.startBoth()
                            }
                        }
                    }
                    .disabled(!deskCameraPair.desk.canStartRecording)
                }
            }
            .buttonStyle(OverlayButtonStyle(labelColor: .green, weight: .semibold))

            Button("Dismiss") {
                onDismiss()
            }
            .buttonStyle(OverlayButtonStyle(labelColor: .secondary, weight: .medium))
        }
        .padding(.top, 10)
    }
}

// MARK: - Button Style

private struct OverlayButtonStyle: ButtonStyle {
    let labelColor: Color
    var weight: Font.Weight = .medium
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: weight))
            .foregroundStyle(configuration.isPressed ? labelColor.opacity(0.6) : labelColor)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(configuration.isPressed ? Color.gray.opacity(0.2) : Color.gray.opacity(0.12))
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}
