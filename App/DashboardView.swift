import SwiftUI
import ToolboxCore

struct DashboardView: View {
    let model: InstrumentModel
    @AppStorage("useMagneticNorth") private var useMagneticNorth = false
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var appearance

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
            let fix = model.currentFix(at: clock.date)
            ViewThatFits(in: .vertical) {
                dashboard(fix: fix, at: clock.date)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    dashboard(fix: fix, at: clock.date)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(InstrumentStyle.page)
    }

    private func dashboard(fix: Fix?, at date: Date) -> some View {
        Group {
            if width == .regular && !typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 10) {
                        speedCard(fix: fix, at: date, large: true)
                        quickReadings(fix: fix)
                    }
                    .frame(maxWidth: .infinity)
                    details(fix: fix)
                        .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 8) {
                    speedCard(fix: fix, at: date)
                    quickReadings(fix: fix)
                    details(fix: fix)
                }
            }
        }
        .frame(maxWidth: 1_080)
        .padding(.horizontal, width == .regular ? 24 : 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }

    private func speedCard(fix: Fix?, at date: Date, large: Bool = false) -> some View {
        let speed = speedReading(fix?.speed, decimals: 0)
        let hasSpeed = fix?.speed != nil
        return VStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    locationStatus(fix: fix, at: date)
                    Spacer(minLength: 4)
                    locationAction
                }
                VStack(alignment: .leading, spacing: 6) {
                    locationStatus(fix: fix, at: date)
                    locationAction
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 0) {
                Text(speed)
                    .font(.system(size: large ? 154 : 100, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .tracking(large ? -7 : -4)
                    .foregroundStyle(hasSpeed ? Color.primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.34)
                    .contentTransition(.numericText())
                Text("km/h")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(maxWidth: .infinity, minHeight: large ? 250 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("实时速度")
            .accessibilityValue(hasSpeed ? "\(speed) 公里每小时" : "暂无车速")
            .accessibilityIdentifier("dashboard-live-speed")
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background { speedSurface }
    }

    private var speedSurface: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        return shape
            .fill(InstrumentStyle.panel)
            .overlay {
                shape.fill(.linearGradient(
                    colors: [Color.accentColor.opacity(appearance == .dark ? 0.22 : 0.11), .clear],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                ))
            }
            .overlay {
                GeometryReader { geometry in
                    let diameter = geometry.size.width * 0.52
                    ZStack {
                        Circle().strokeBorder(Color.accentColor.opacity(0.13))
                        Circle().strokeBorder(Color.accentColor.opacity(0.09)).padding(22)
                        Circle().strokeBorder(Color.accentColor.opacity(0.06)).padding(44)
                    }
                    .frame(width: diameter, height: diameter)
                    .position(x: geometry.size.width * 0.94, y: geometry.size.height * 0.35)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.06)) }
    }

    private func locationStatus(fix: Fix?, at date: Date) -> some View {
        Label(model.locationStatus(at: date),
              systemImage: fix == nil ? "location.circle" : "location.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(fix == nil ? Color.secondary : Color.accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background((fix == nil ? Color.secondary : Color.accentColor).opacity(0.1), in: Capsule())
    }

    @ViewBuilder
    private var locationAction: some View {
        if !model.canLocate {
            Button(model.authorization == .notDetermined ? "允许定位" : "系统设置") {
                if model.authorization == .notDetermined { model.requestLocation() }
                else { model.openSettings() }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.glass)
            .controlSize(.small)
        } else if model.recording != nil {
            Label("记录中", systemImage: "record.circle")
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
        } else {
            Text("实时速度")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private func quickReadings(fix: Fix?) -> some View {
        let stats = model.stats
        return LazyVGrid(columns: gridColumns(normal: 4), spacing: 7) {
            featuredReading("最高", speedReading(stats.topSpeed), "km/h", separated: true)
            featuredReading("平均", speedReading(stats.averageSpeed), "km/h", separated: true)
            featuredReading("海拔 MSL", reading(fix?.altitude), "m", separated: true)
            featuredReading("定位精度", reading(fix?.horizontalAccuracy), "m", separated: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(InstrumentStyle.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private func featuredReading(_ title: String, _ value: String, _ unit: String, separated: Bool) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value)
                .font(.system(.callout, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .trailing) {
            if separated && !typeSize.isAccessibilitySize {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 1)
                    .padding(.vertical, 4)
                    .offset(x: 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func details(fix: Fix?) -> some View {
        VStack(spacing: 0) {
            locationDetails(fix: fix)
            Divider().padding(.horizontal, 14)
            sensorDetails
        }
        .background(InstrumentStyle.panel, in: RoundedRectangle(cornerRadius: 22))
    }

    private func locationDetails(fix: Fix?) -> some View {
        let usesTrueNorth = !useMagneticNorth && model.trueHeading != nil
        let heading = usesTrueNorth ? model.trueHeading : model.magneticHeading
        let waypoint = usesTrueNorth ? model.lastWaypoint.flatMap { fix?.coordinate.navigation(to: $0).bearing } : nil
        return group("定位与方向", icon: "location", identifier: "dashboard-location") {
            VStack(spacing: 6) {
                LazyVGrid(columns: gridColumns(), alignment: .leading, spacing: 6) {
                    field("纬度", coordinateReading(fix?.coordinate.latitude, latitude: true))
                    field("经度", coordinateReading(fix?.coordinate.longitude, latitude: false))
                }
                Divider()
                HStack(alignment: .center, spacing: 8) {
                    LazyVGrid(columns: gridColumns(), alignment: .leading, spacing: 5) {
                        field(usesTrueNorth ? "方位 · 真北" : "方位 · 磁北",
                              reading(heading.map { normalizedDegrees($0.rounded()) }, suffix: "°"))
                        field("指向", directionName(heading))
                        field("行进方向", reading(fix.flatMap(\.course).map { normalizedDegrees($0.rounded()) }, suffix: "°"))
                        field("速度误差", fix?.speedAccuracy.map { "± \(speedReading($0)) km/h" } ?? "—")
                        field("垂直误差", reading(fix?.verticalAccuracy, suffix: " m"))
                        field("首次定位", reading(model.firstFixSeconds, decimals: 1, suffix: " 秒"))
                        field("上次定位", model.latest?.timestamp.formatted(.dateTime.hour().minute().second()) ?? "—")
                    }
                    if !typeSize.isAccessibilitySize {
                        RadarView(heading: heading, waypointBearing: waypoint, compact: true)
                            .frame(width: 66, height: 66)
                    }
                }
            }
        }
    }

    private var sensorDetails: some View {
        group("设备传感器", icon: "gyroscope", identifier: "dashboard-sensors") {
            LazyVGrid(columns: gridColumns(), alignment: .leading, spacing: 5) {
                field("俯仰 / 横滚", model.pitch.flatMap { pitch in
                    model.roll.map { "\(reading(pitch, suffix: "°")) / \(reading($0, suffix: "°"))" }
                } ?? "—")
                field("磁场", reading(model.fieldStrength, decimals: 1, suffix: " μT"))
                field("加速度", reading(model.acceleration, decimals: 2, suffix: " g"))
                field("电量", reading(model.battery, suffix: "%"))
            }
        }
    }

    private func gridColumns(normal: Int = 2) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : normal)
    }

    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func group<Content: View>(_ title: String, icon: String, identifier: String,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon).foregroundStyle(Color.accentColor)
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}
