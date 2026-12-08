import SwiftUI
import ToolboxCore

struct ToolsView: View {
    let model: InstrumentModel
    @AppStorage("useMagneticNorth") private var useMagneticNorth = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { clock in
                let fix = model.currentFix(at: clock.date)
                Form {
                    Section {
                        Toggle("使用磁北", isOn: $useMagneticNorth)
                        LabeledContent("真北", value: reading(model.trueHeading, suffix: "°"))
                        LabeledContent("磁北", value: reading(model.magneticHeading, suffix: "°"))
                    } header: {
                        Text("指南针")
                    } footer: {
                        Text("仪表以设备竖向顶部为参考。真北不可用时会显示磁北。")
                    }
                    Section("水平仪") {
                        LevelView(pitch: model.pitch, roll: model.roll)
                            .frame(height: 150)
                        LabeledContent("俯仰", value: reading(model.pitch, decimals: 1, suffix: "°"))
                        LabeledContent("横滚", value: reading(model.roll, decimals: 1, suffix: "°"))
                    }
                    Section {
                        if let waypoint = model.lastWaypoint {
                            let navigation = fix?.coordinate.navigation(to: waypoint)
                            LabeledContent("距离", value: reading(navigation?.distance, suffix: " m"))
                            LabeledContent("航点方向（真北）", value: reading(navigation?.bearing, suffix: "°"))
                            ShareLink(item: "\(waypoint.latitude), \(waypoint.longitude)") {
                                Label("分享航点坐标", systemImage: "square.and.arrow.up")
                            }
                            Button("清除航点", role: .destructive) { model.clearWaypoint() }
                        }
                        Button(model.lastWaypoint == nil ? "标记当前位置" : "用当前位置替换航点",
                               systemImage: "mappin.and.ellipse") { model.saveWaypoint(at: .now) }
                            .disabled(fix == nil)
                    } header: {
                        Text("航点")
                    } footer: {
                        Text("使用真北时，仪表上的绿色圆点标示已保存航点的方向。")
                    }
                    Section("设备数据") {
                        LabeledContent("电池温度／电压", value: "不可用")
                        LabeledContent("环境亮度（lux）", value: "不可用")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(InstrumentStyle.page)
            }
            .navigationTitle("工具")
        }
    }
}

private struct LevelView: View {
    let pitch: Double?
    let roll: Double?

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(64, min(size.width, size.height) * 0.45)
            for ring in [radius, radius / 2, 11] {
                let rect = CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)
                context.stroke(Path(ellipseIn: rect), with: .color(InstrumentStyle.gold.opacity(0.65)))
            }
            if let pitch, let roll {
                let length = max(20, hypot(pitch, roll))
                let x = center.x + roll / length * (radius - 9)
                let y = center.y + pitch / length * (radius - 9)
                let color = hypot(pitch, roll) < 1 ? Color.green : InstrumentStyle.gold
                context.fill(Path(ellipseIn: CGRect(x: x - 7, y: y - 7, width: 14, height: 14)), with: .color(color))
            } else {
                context.draw(Text("暂无读数").font(.caption).foregroundStyle(.secondary), at: center)
            }
        }
        .accessibilityHidden(true)
    }
}
