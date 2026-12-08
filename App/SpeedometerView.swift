import SwiftUI
import ToolboxCore
import UIKit

struct SpeedometerView: View {
    let model: InstrumentModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var keepAwake = true

    var body: some View {
        @Bindable var model = model
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            let fix = model.currentFix(at: clock.date)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 20) {
                        HStack {
                            Button("关闭", systemImage: "xmark") { dismiss() }
                                .labelStyle(.iconOnly)
                                .accessibilityLabel("退出全屏测速")
                                .accessibilityIdentifier("close-speedometer")
                                .buttonStyle(.glass)
                            Spacer()
                            Button(keepAwake ? "允许自动锁屏" : "保持屏幕常亮",
                                   systemImage: keepAwake ? "sun.max.fill" : "sun.max") {
                                keepAwake.toggle()
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                        }
                        Picker("交通工具", selection: $model.mode) {
                            ForEach(TravelMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .disabled(model.recording != nil)

                        if geometry.size.width > 550 && geometry.size.width > geometry.size.height {
                            HStack(spacing: 32) {
                                dial(fix: fix)
                                VStack(spacing: 18) {
                                    summary(fix: fix, date: clock.date)
                                    recordingButton
                                }
                            }
                        } else {
                            dial(fix: fix)
                            summary(fix: fix, date: clock.date)
                            recordingButton
                        }
                    }
                    .frame(maxWidth: 880)
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
            }
        }
        .background(InstrumentStyle.page)
        .onChange(of: keepAwake, initial: true) { _, _ in updateIdleTimer() }
        .onChange(of: scenePhase) { _, _ in updateIdleTimer() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = scenePhase == .active && keepAwake
    }

    private func dial(fix: Fix?) -> some View {
        let mode = model.recording?.mode ?? model.mode
        let kph = fix.flatMap(\.speed).map { $0 * 3.6 }
        let maximum = max(mode.initialScale, ((kph ?? 0) / 100).rounded(.up) * 100)
        let fraction = kph.map { min($0 / maximum, 1) } ?? 0
        return ZStack {
            SpeedScale(fraction: fraction)
                .accessibilityHidden(true)
            VStack(spacing: 1) {
                Label(mode.title, systemImage: mode.icon)
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
                Text(speedReading(fix?.speed, decimals: mode == .car ? 1 : 0))
                    .font(.system(size: 100, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.31)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 24)
                Text("km/h")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        .aspectRatio(1.15, contentMode: .fit)
        .frame(maxWidth: 440)
        .overlay(alignment: .bottom) {
            HStack {
                Text("0")
                Spacer()
                Text(reading(maximum))
            }
            .foregroundStyle(InstrumentStyle.mutedGold)
            .font(.system(.caption, design: .monospaced))
            .padding(.horizontal, 28)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private func summary(fix: Fix?, date: Date) -> some View {
        VStack(spacing: 12) {
            HStack {
                InstrumentReadout(title: "最高 km/h", value: speedReading(model.stats.topSpeed))
                InstrumentReadout(title: "平均 km/h", value: speedReading(model.stats.averageSpeed))
                InstrumentReadout(title: "海拔 m", value: reading(fix?.altitude))
            }
            HStack {
                Text(model.locationStatus(at: date))
                Spacer()
                if let fix {
                    Text("定位 ±\(reading(fix.horizontalAccuracy, suffix: " m"))")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .instrumentPanel()
    }

    private var recordingButton: some View {
        Button(model.recording == nil ? "开始行程" : "结束行程",
               systemImage: model.recording == nil ? "record.circle" : "stop.circle") {
            if model.recording == nil { model.startRecording() }
            else { model.stopRecording() }
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
    }
}

private struct SpeedScale: View {
    let fraction: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.52)
            let radius = min(size.width * 0.44, size.height * 0.48)

            func point(_ fraction: Double, at distance: CGFloat) -> CGPoint {
                let angle = (fraction * 270 + 135) * .pi / 180
                return CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
            }

            for tick in 0...60 {
                let major = tick.isMultiple(of: 10)
                let tickFraction = Double(tick) / 60
                var mark = Path()
                mark.move(to: point(tickFraction, at: radius - (major ? 14 : 6)))
                mark.addLine(to: point(tickFraction, at: radius))
                let active = fraction > 0 && tickFraction <= fraction
                context.stroke(mark, with: .color(Color.accentColor.opacity(active ? 1 : 0.22)),
                               lineWidth: major ? 2.5 : 1)
            }
            // The dial begins at the lower left and increases clockwise.
        }
    }
}
