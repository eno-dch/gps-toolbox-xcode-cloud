import Foundation
import SwiftUI
import ToolboxCore

enum InstrumentStyle {
    static let gold = Color(red: 0.92, green: 0.74, blue: 0.38)
    static let mutedGold = Color(red: 0.77, green: 0.64, blue: 0.39)
    static let panel = Color(white: 0.065)
    static let indigo = Color(red: 0.67, green: 0.66, blue: 1)
    static let red = Color(red: 1, green: 0.32, blue: 0.32)
    static let blue = Color(red: 0.28, green: 0.65, blue: 1)
}

func reading(_ value: Double?, decimals: Int = 0, suffix: String = "") -> String {
    guard let value, value.isFinite else { return "—" }
    return value.formatted(.number.precision(.fractionLength(decimals))) + suffix
}

func speedReading(_ speed: Double?, decimals: Int = 1) -> String {
    reading(speed.map { $0 * 3.6 }, decimals: decimals)
}

func directionName(_ degrees: Double?) -> String {
    guard let degrees, degrees.isFinite else { return "—" }
    let names = ["北", "东北偏北", "东北", "东北偏东", "东", "东南偏东", "东南", "东南偏南",
                 "南", "西南偏南", "西南", "西南偏西", "西", "西北偏西", "西北", "西北偏北"]
    return names[Int((normalizedDegrees(degrees) / 22.5).rounded()) % names.count]
}

func coordinateReading(_ value: Double?, latitude: Bool) -> String {
    guard let value, value.isFinite,
          (latitude ? -90.0...90.0 : -180.0...180.0).contains(value) else { return "—" }
    let units = Int((abs(value) * 60 * 10_000).rounded())
    let degrees = units / 600_000
    let minutes = Double(units % 600_000) / 10_000
    let hemisphere = latitude ? (value < 0 ? "南" : "北") : (value < 0 ? "西" : "东")
    return "\(degrees)°\(minutes.formatted(.number.precision(.fractionLength(4))))′\(hemisphere)"
}

struct InstrumentReadout: View {
    let title: String
    let value: String
    var alignment: HorizontalAlignment = .center
    var size: CGFloat = 30

    var body: some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(InstrumentStyle.mutedGold)
                .multilineTextAlignment(alignment == .leading ? .leading : alignment == .trailing ? .trailing : .center)
            Text(value)
                .font(.system(size: size, weight: .semibold, design: .default))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.37)
                .foregroundStyle(value == "不可用" || value == "—" ? Color.secondary : .white)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value == "—" ? "暂无读数" : value)
    }
}

extension View {
    func instrumentPanel() -> some View {
        self.padding(16)
            .background(InstrumentStyle.panel, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(InstrumentStyle.gold.opacity(0.20), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
