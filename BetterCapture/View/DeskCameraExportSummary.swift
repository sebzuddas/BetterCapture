//
//  DeskCameraExportSummary.swift
//  BetterCapture
//

import SwiftUI

/// Says what the last YOLO export holds, and what it left out
struct DeskCameraExportSummary: View {
    let export: DeskCameraYOLOExport.Result

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                if export.count == 0 {
                    Text("Nothing to export yet. Name the objects on your photos first.")
                } else {
                    Text("Exported ^[\(export.count) photo](inflect: true): \(export.trainingCount) for training, \(export.validationCount) for validation.")
                }
                if export.unnamedCount > 0 {
                    Text("^[\(export.unnamedCount) photo](inflect: true) left out, with objects that have no name.")
                }
                if export.emptyCount > 0 {
                    Text("^[\(export.emptyCount) photo](inflect: true) left out, with no objects. Tick “This is the empty mat” to include one.")
                }
                if export.count > 0, export.validationCount == 0 || export.trainingCount == 0 {
                    Text("Training needs both kinds. Take at least two photos of an object.")
                        .foregroundStyle(.orange)
                }
            }
            .font(.callout)
            if export.count > 0 {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([export.folder])
                }
            }
        }
    }
}
