import SwiftUI
import ToolboxCore

struct DashboardView: View {
    let model: InstrumentModel
    @AppStorage("useMagneticNorth") private var useMagneticNorth = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            let fix = model.currentFix(at: clock.date)
            ScrollView {
                VStack(spacing: 20) {
                    status(at: clock.date)
                    if sizeClass == .regular && !typeSize.isAccessibilitySize {
                        HStack(alignment: .top, spacing: 28) {
                            compass(fix: fix)
                            VStack(spacing: 20) {
                                metrics(fix: fix)
                                satelliteTable
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        compass(fix: fix)
                        metrics(fix: fix)
                        satelliteTable
                    }
                }
                .frame(maxWidth: 1_140)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .background(.black)
        }
    }

    private func status(at date: Date) -> some View {
        HStack(spacing: 10) {
            let fixed = model.currentFix(at: date) != nil
            Circle()
                .fill(fixed ? Color.green : InstrumentStyle.gold)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(model.locationStatus(at: date))
            if model.recording != nil {
                Label("记录中", systemImage: "record.circle")
                    .foregroundStyle(InstrumentStyle.red)
            }
            Spacer(minLength: 4)
            if !model.canLocate {
                Button(model.authorization == .notDetermined ? "允许定位" : "系统设置") {
                    if model.authorization == .notDetermined { model.requestLocation() }
                    else { model.openSettings() }
                }
                .buttonStyle(.glass)
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 2)
    }

    private func compass(fix: Fix?) -> some View {
        let trueNorth = !useMagneticNorth && model.trueHeading != nil
        let heading = trueNorth ? model.trueHeading : model.magneticHeading
        let waypoint = trueNorth ? model.lastWaypoint.flatMap { fix?.coordinate.navigation(to: $0).bearing } : nil
        return VStack(spacing: 0) {
            HStack(alignment: .top) {
                InstrumentReadout(title: trueNorth ? "方位角 · 真北" : "方位角 · 磁北",
                                  value: reading(heading.map { normalizedDegrees($0.rounded()) }, suffix: "°"),
                                  alignment: .leading)
                InstrumentReadout(title: "指向", value: directionName(heading), alignment: .trailing)
            }
            RadarView(heading: heading, waypointBearing: waypoint)
                .frame(maxWidth: 440)
                .padding(.horizontal, 8)
                .padding(.vertical, -16)
            HStack(alignment: .bottom) {
                InstrumentReadout(title: "误差（米）", value: reading(fix?.horizontalAccuracy), alignment: .leading)
                InstrumentReadout(title: "卫星定位／总数", value: "不可用", alignment: .trailing, size: 19)
            }
            Rectangle()
                .fill(InstrumentStyle.gold.opacity(0.32))
                .frame(height: 1)
                .padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
    }

    private func metrics(fix: Fix?) -> some View {
        let stats = model.stats
        return VStack(spacing: 15) {
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "俯仰／横滚（°）",
                                  value: model.pitch.flatMap { pitch in model.roll.map { "\(reading(pitch)) / \(reading($0))" } } ?? "—",
                                  size: 25)
                InstrumentReadout(title: "磁场（μT）", value: reading(model.fieldStrength, decimals: 1))
                InstrumentReadout(title: "加速度（g）", value: reading(model.acceleration, decimals: 2))
            }
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "速度（km/h）", value: speedReading(fix?.speed))
                InstrumentReadout(title: "海拔（米 MSL）", value: reading(fix?.altitude))
                InstrumentReadout(title: "上次定位", value: model.latest?.timestamp.formatted(.dateTime.hour().minute().second()) ?? "—", size: 24)
            }
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "纬度", value: coordinateReading(fix?.coordinate.latitude, latitude: true), size: 25)
                InstrumentReadout(title: "经度", value: coordinateReading(fix?.coordinate.longitude, latitude: false), size: 25)
            }
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "电量", value: reading(model.battery, suffix: "%"))
                InstrumentReadout(title: "电池温度／电压", value: "不可用", size: 19)
                InstrumentReadout(title: "环境亮度（lux）", value: "不可用", size: 19)
            }
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "最高（km/h）", value: speedReading(stats.topSpeed), size: 25)
                InstrumentReadout(title: "平均（km/h）", value: speedReading(stats.averageSpeed), size: 25)
                InstrumentReadout(title: "首次定位耗时（秒）", value: reading(model.firstFixSeconds, decimals: 1), size: 25)
            }
            HStack(alignment: .top, spacing: 8) {
                InstrumentReadout(title: "行进方向（°）", value: reading(fix.flatMap(\.course).map { normalizedDegrees($0.rounded()) }), size: 23)
                InstrumentReadout(title: "速度误差（km/h）", value: speedReading(fix?.speedAccuracy), size: 23)
                InstrumentReadout(title: "垂直误差（米）", value: reading(fix?.verticalAccuracy), size: 23)
            }
        }
    }

    private var satelliteTable: some View {
        VStack(alignment: .leading, spacing: 10) {
            let columns = ["卫星", "频段", "仰角", "方位角", "状态", "C/N₀"]
            HStack(spacing: 3) {
                ForEach(columns, id: \.self) { column in
                    Text(column)
                        .frame(maxWidth: .infinity, alignment: column == columns.first ? .leading : .center)
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(InstrumentStyle.mutedGold)
            Divider()
            Label("卫星分布、频段和信号强度不可用。", systemImage: "antenna.radiowaves.left.and.right.slash")
                .font(.subheadline)
                .foregroundStyle(InstrumentStyle.indigo)
            Text("iOS 和 iPadOS 的公开定位接口不提供单颗卫星数据。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 10)
    }
}
