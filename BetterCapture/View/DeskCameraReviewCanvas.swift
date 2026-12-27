//
//  DeskCameraReviewCanvas.swift
//  BetterCapture
//

import SwiftUI

/// The flattened photo with its outlines, which can be corrected with the mouse
struct DeskCameraReviewCanvas: View {
    let viewModel: DeskCameraReviewViewModel
    let image: CGImage
    let record: DeskCameraPhotoRecord

    private enum Drag {
        case box(from: CGPoint, to: CGPoint)
        case point(DeskCameraReviewViewModel.Handle, original: DeskCameraOutline)
    }

    /// How near the pointer has to be to a point, and how far a click may slip
    private static let reach = 8.0

    @State private var size = CGSize.zero
    @State private var drag: Drag?

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .overlay {
                Canvas { context, _ in draw(in: context) }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged(changed).onEnded(ended))
    }

    // MARK: - Places

    /// Points on screen per millimetre
    private var scale: Double {
        size.width / (Double(image.width) / record.flatPixelsPerMillimetre)
    }

    private func onScreen(_ mat: CGPoint) -> CGPoint {
        CGPoint(x: (mat.x - record.flatOrigin[0]) * scale, y: (mat.y - record.flatOrigin[1]) * scale)
    }

    private func onMat(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x / scale + record.flatOrigin[0], y: point.y / scale + record.flatOrigin[1])
    }

    // MARK: - Drawing

    private func draw(in context: GraphicsContext) {
        for object in viewModel.objects {
            let isSelected = object.id == viewModel.selectedID
            var path = Path()
            for loop in object.outline.loops {
                path.addLines(loop.map(onScreen))
                path.closeSubpath()
            }
            let color = isSelected ? Color.yellow : .cyan
            context.fill(path, with: .color(color.opacity(isSelected ? 0.2 : 0.1)), style: FillStyle(eoFill: true))
            context.stroke(path, with: .color(color), lineWidth: isSelected ? 2 : 1.5)
            if isSelected, viewModel.drawing == nil {
                for point in object.outline.loops.joined().map(onScreen) {
                    context.fill(Path(ellipseIn: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5)),
                                 with: .color(.white))
                }
            }
        }
        if let drawing = viewModel.drawing {
            let points = drawing.map(onScreen)
            context.stroke(Path { $0.addLines(points) }, with: .color(.orange), lineWidth: 2)
            for point in points {
                context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)),
                             with: .color(.orange))
            }
        }
        if case .box(let from, let to) = drag, viewModel.drawing == nil {
            context.stroke(Path(CGRect(around: [from, to])), with: .color(.white),
                           style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
    }

    // MARK: - Mouse

    private func changed(_ value: DragGesture.Value) {
        switch drag {
        case .point(let handle, let original):
            guard hypot(value.translation.width, value.translation.height) > 1 else { return }
            viewModel.move(
                handle, to: onMat(value.location), from: original, alone: NSEvent.modifierFlags.contains(.option))
        case .box(let from, _):
            drag = .box(from: from, to: value.location)
        case nil:
            if viewModel.drawing == nil, let outline = viewModel.selected?.outline,
               let handle = handle(at: value.startLocation, in: outline) {
                drag = .point(handle, original: outline)
            } else {
                drag = .box(from: value.startLocation, to: value.location)
            }
        }
    }

    private func ended(_ value: DragGesture.Value) {
        defer { drag = nil }
        if case .point = drag {
            viewModel.save()
            return
        }
        let point = onMat(value.location)
        if let drawing = viewModel.drawing {
            if drawing.count >= 3, let first = drawing.first.map(onScreen),
               hypot(first.x - value.location.x, first.y - value.location.y) < Self.reach {
                viewModel.finishDrawing()
            } else {
                viewModel.draw(point)
            }
        } else if hypot(value.translation.width, value.translation.height) < Self.reach {
            // The smallest one, in case one lies within another
            viewModel.select(viewModel.objects.last { $0.outline.contains(point) }?.id)
        } else {
            let area = CGRect(around: [onMat(value.startLocation), point])
            Task { await viewModel.findObjects(in: area) }
        }
    }

    private func handle(at location: CGPoint, in outline: DeskCameraOutline) -> DeskCameraReviewViewModel.Handle? {
        var nearest: (handle: DeskCameraReviewViewModel.Handle, distance: Double)?
        for (loopIndex, loop) in outline.loops.enumerated() {
            for (index, point) in loop.map(onScreen).enumerated() {
                let distance = Double(hypot(point.x - location.x, point.y - location.y))
                if distance < nearest?.distance ?? Self.reach {
                    nearest = (.init(loop: loopIndex, index: index), distance)
                }
            }
        }
        return nearest?.handle
    }
}
