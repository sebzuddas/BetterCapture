//
//  DeskCameraCADFile.swift
//  BetterCapture
//

import CoreGraphics

/// Writes an outline for CAD programs, in millimetres
nonisolated enum DeskCameraCADFile {

    /// Plain lines, which every program that opens DXF files understands
    static func dxf(_ outline: DeskCameraOutline) -> String {
        var lines = ["0", "SECTION", "2", "HEADER", "9", "$ACADVER", "1", "AC1009", "9", "$INSUNITS", "70", "4",
                     "0", "ENDSEC", "0", "SECTION", "2", "ENTITIES"]
        for loop in outline.loops {
            for index in loop.indices {
                let (a, b) = (loop[index], loop[(index + 1) % loop.count])
                lines += ["0", "LINE", "8", "0", "10", text(a.x), "20", text(a.y), "30", "0.0",
                          "11", text(b.x), "21", text(b.y), "31", "0.0"]
            }
        }
        return (lines + ["0", "ENDSEC", "0", "EOF"]).joined(separator: "\n") + "\n"
    }

    static func scad(_ outline: DeskCameraOutline, name: String, height: Double?) -> String {
        var first = 0
        let paths = outline.loops.map { loop in
            defer { first += loop.count }
            return "[" + (first..<first + loop.count).map(String.init).joined(separator: ", ") + "]"
        }
        let points = outline.loops.joined().map { "[\(text($0.x)), \(text($0.y))]" }
        return """
            // \(name), in millimetres. Traced from a photo by BetterCapture Desk
            \(height.map { "height = \(text($0));" } ?? "// The height is unknown")

            module outline() {
                polygon(
                    points = [\(points.joined(separator: ", "))],
                    paths = [\(paths.joined(separator: ", "))]
                );
            }

            \(height == nil ? "outline();" : "linear_extrude(height) outline();")

            """
    }

    private static func text(_ value: Double) -> String {
        "\((value * 1000).rounded() / 1000)"
    }
}
