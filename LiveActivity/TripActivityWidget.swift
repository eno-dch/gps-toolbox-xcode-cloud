import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TripActivityWidget: Widget {
    private let gold = Color(red: 0.92, green: 0.74, blue: 0.38)
    private let destination = URL(string: "gps-toolbox://speedometer")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Label(context.attributes.title, systemImage: context.attributes.icon)
                        .font(.headline)
                        .foregroundStyle(gold)
                    Text(context.isStale ? "等待新定位" : "行程记录中")
                        .foregroundStyle(.white.opacity(0.75))
                        .font(.caption)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    speed(context)
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                    Text("最高 \(context.state.peakKPH.map { String($0) } ?? "—") km/h")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .activityBackgroundTint(.black.opacity(0.88))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(destination)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.title, systemImage: context.attributes.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    speed(context)
                        .font(.headline)
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale {
                        Text("等待新定位").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(context.attributes.startedAt, style: .timer)
                            .monospacedDigit()
                            .font(.caption)
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.icon)
                    .foregroundStyle(gold)
                    .accessibilityLabel(context.attributes.title)
            } compactTrailing: {
                Text(displayValue(context))
                    .monospacedDigit()
                    .foregroundStyle(gold)
                    .accessibilityLabel("\(displayValue(context)) 公里每小时")
            } minimal: {
                Text(displayValue(context))
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(gold)
                    .accessibilityLabel("\(displayValue(context)) 公里每小时")
            }
            .keylineTint(gold)
            .widgetURL(destination)
        }
    }

    private func displayValue(_ context: ActivityViewContext<TripActivityAttributes>) -> String {
        guard !context.isStale, let speed = context.state.speedKPH else { return "—" }
        return String(speed)
    }

    private func speed(_ context: ActivityViewContext<TripActivityAttributes>) -> Text {
        Text("\(displayValue(context)) km/h")
    }
}
