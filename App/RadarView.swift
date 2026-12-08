import SwiftUI
import ToolboxCore

struct RadarView: View {
    let heading: Double?
    var waypointBearing: Double? = nil
    var compact = false

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) * 0.39
            let gold = compact ? Color.accentColor : InstrumentStyle.gold
            let rotation = -(heading ?? 0)

            func point(_ degrees: Double, at distance: CGFloat) -> CGPoint {
                let angle = (degrees + rotation) * .pi / 180
                return CGPoint(x: center.x + sin(angle) * distance, y: center.y - cos(angle) * distance)
            }

            func line(_ a: CGPoint, _ b: CGPoint, color: Color, width: CGFloat = 1) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(color), lineWidth: width)
            }

            for fraction in [1.0 / 3, 2.0 / 3, 1.0] {
                let r = radius * fraction
                let ring = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                context.stroke(Path(ellipseIn: ring), with: .color(gold.opacity(0.65)), lineWidth: 1)
            }

            for tick in stride(from: 0, to: 360, by: compact ? 15 : 5) {
                let angle = Double(tick)
                let major = tick % 45 == 0
                let inset: CGFloat = compact ? (major ? 4 : 2) : (major ? 9 : tick % 15 == 0 ? 5 : 2)
                line(point(angle, at: radius - inset), point(angle, at: radius),
                     color: gold.opacity(major ? 1 : 0.45), width: major ? 1.8 : 1)
            }
            for angle in [0.0, 90.0] {
                line(point(angle, at: radius), point(angle + 180, at: radius), color: gold.opacity(0.3))
            }

            for (index, label) in ["北", "东北", "东", "东南", "南", "西南", "西", "西北"].enumerated() {
                if compact && !index.isMultiple(of: 2) { continue }
                let cardinal = index.isMultiple(of: 2)
                let text = Text(label)
                    .font(.system(size: compact ? 7 : cardinal ? 19 : 12, weight: .bold))
                    .foregroundStyle(index == 0 ? InstrumentStyle.red : Color.primary)
                context.draw(text, at: point(Double(index * 45), at: radius + (compact ? 5 : 19)))
            }

            for (label, fraction) in [("60°", 1.0 / 3), ("30°", 2.0 / 3)] {
                if compact { continue }
                let p = CGPoint(x: center.x + 14, y: center.y + radius * fraction + 9)
                context.draw(Text(label).font(.system(size: 10, design: .monospaced)).foregroundStyle(gold), at: p)
            }

            if heading != nil {
                for (axis, color) in [(0.0, InstrumentStyle.red), (180.0, InstrumentStyle.blue)] {
                    let left = point(axis - 90, at: compact ? 3 : 7)
                    let right = point(axis + 90, at: compact ? 3 : 7)
                    var needle = Path()
                    needle.move(to: left)
                    needle.addLine(to: point(axis, at: radius * 0.51))
                    needle.addLine(to: right)
                    needle.closeSubpath()
                    context.fill(needle, with: .color(color))
                    let edge = point(axis, at: radius)
                    let dot: CGFloat = compact ? 2 : 4
                    context.fill(Path(ellipseIn: CGRect(x: edge.x - dot, y: edge.y - dot, width: 2 * dot, height: 2 * dot)),
                                 with: .color(color))
                }
            }
            if let waypointBearing, heading != nil {
                let p = point(waypointBearing, at: radius * 0.82)
                let dot: CGFloat = compact ? 3 : 6
                context.stroke(Path(ellipseIn: CGRect(x: p.x - dot, y: p.y - dot, width: 2 * dot, height: 2 * dot)),
                               with: .color(.green), lineWidth: 3)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
