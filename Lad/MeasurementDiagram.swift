import SwiftUI

enum MeasurementGroup: String, CaseIterable, Identifiable {
    case torso, arms, legs, weight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .torso: "Корпус"
        case .arms: "Руки"
        case .legs: "Ноги"
        case .weight: "Вес"
        }
    }

    var metrics: [BodyMetric] {
        switch self {
        case .torso: [.chest, .waist, .abdomen, .hips]
        case .arms: [.leftArm, .rightArm]
        case .legs: [.leftThigh, .rightThigh, .leftCalf, .rightCalf, .thigh]
        case .weight: [.weight]
        }
    }
}

struct MeasurementDiagram: View {
    let selected: BodyMetric
    let metrics: [BodyMetric]
    var directions: [BodyMetric: BodyChange] = [:]

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 6)
            let figure = silhouette(in: frame)
            context.fill(figure, with: .color(Palette.paleSage))
            context.stroke(figure, with: .color(Palette.sage.opacity(0.40)), lineWidth: 1)

            for metric in metrics where metric != selected {
                drawTape(for: metric, selected: false, in: frame, context: context)
            }
            drawTape(for: selected, selected: true, in: frame, context: context)
        }
        .aspectRatio(102.0 / 218.0, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func point(_ x: CGFloat, _ y: CGFloat, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y)
    }

    private func silhouette(in frame: CGRect) -> Path {
        let half: [(CGFloat, CGFloat)] = [
            (0.43, 0.175), (0.43, 0.205), (0.31, 0.222), (0.22, 0.25),
            (0.16, 0.324), (0.105, 0.415), (0.048, 0.515), (0.035, 0.555),
            (0.061, 0.581), (0.107, 0.566), (0.161, 0.494), (0.220, 0.416),
            (0.278, 0.34), (0.285, 0.405), (0.313, 0.461), (0.28, 0.526),
            (0.260, 0.589), (0.277, 0.657), (0.306, 0.747), (0.312, 0.820),
            (0.336, 0.899), (0.326, 0.942), (0.29, 0.967), (0.302, 0.989),
            (0.407, 0.989), (0.436, 0.961), (0.428, 0.913), (0.448, 0.824),
            (0.438, 0.762), (0.468, 0.685), (0.5, 0.646),
        ]
        let outline = half + half.dropLast().reversed().map { (1 - $0.0, $0.1) }
        let points = outline.map { point($0.0, $0.1, in: frame) }
        func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }

        var path = Path()
        path.addEllipse(in: CGRect(x: frame.minX + frame.width * 0.363, y: frame.minY + frame.height * 0.016,
                                   width: frame.width * 0.274, height: frame.height * 0.148))
        path.move(to: midpoint(points[points.count - 1], points[0]))
        for index in points.indices {
            path.addQuadCurve(to: midpoint(points[index], points[(index + 1) % points.count]), control: points[index])
        }
        path.closeSubpath()
        return path
    }

    private func tapePositions(for metric: BodyMetric) -> [(left: CGFloat, right: CGFloat, y: CGFloat)] {
        switch metric {
        case .chest: [(0.28, 0.72, 0.303)]
        case .waist: [(0.311, 0.689, 0.443)]
        case .abdomen: [(0.298, 0.702, 0.504)]
        case .hips: [(0.262, 0.738, 0.588)]
        // The figure faces the viewer, so anatomical left appears on the right.
        case .leftArm: [(0.779, 0.869, 0.368)]
        case .rightArm: [(0.131, 0.221, 0.368)]
        case .leftThigh: [(0.536, 0.726, 0.678)]
        case .rightThigh: [(0.274, 0.464, 0.678)]
        case .leftCalf: [(0.549, 0.687, 0.834)]
        case .rightCalf: [(0.313, 0.451, 0.834)]
        case .thigh: [(0.536, 0.726, 0.678), (0.274, 0.464, 0.678)]
        case .weight: []
        }
    }

    private func drawTape(for metric: BodyMetric, selected: Bool, in frame: CGRect, context: GraphicsContext) {
        for tape in tapePositions(for: metric) {
            let from = point(tape.left, tape.y, in: frame)
            let to = point(tape.right, tape.y, in: frame)
            var path = Path()
            path.move(to: from)
            path.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: from.y + (selected ? 6 : 4)))
            let direction = directions[metric] ?? .stable
            let hasChange = direction != .stable
            let color = direction == .decreased ? Palette.sage : (selected || hasChange ? Palette.terracotta : Palette.sage.opacity(0.45))
            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: selected ? 3 : hasChange ? 2 : 1.2,
                                              lineCap: .round, dash: selected || hasChange ? [] : [2.6, 3]))
            if selected {
                for end in [from, to] {
                    context.fill(Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)),
                                 with: .color(color))
                }
            }
        }
    }
}
