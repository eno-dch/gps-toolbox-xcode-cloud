import Combine
import SwiftUI
import UIKit

@main
@MainActor
struct GPSToolboxApp: App {
    @State private var model = InstrumentModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ToolboxView(model: model)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase != .inactive { model.setForeground(phase == .active) }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                    model.refreshBattery()
                }
        }
    }
}

struct ToolboxView: View {
    let model: InstrumentModel
    @Environment(\.horizontalSizeClass) private var width
    @State private var selectedTab: ToolboxTab = .instruments
    @State private var speedometer = false

    private enum ToolboxTab: Hashable { case instruments, trips, tools }

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad && width == .compact {
                compactPadTabs
            } else {
                TabView(selection: $selectedTab) {
                    Tab("仪表", systemImage: "gauge.with.dots.needle.50percent", value: .instruments) {
                        instruments
                    }
                    Tab("行程", systemImage: "point.topleft.down.to.point.bottomright.curvepath", value: .trips) {
                        TripListView(model: model)
                    }
                    Tab("工具", systemImage: "level", value: .tools) {
                        ToolsView(model: model)
                    }
                }
                .tabViewStyle(.tabBarOnly)
            }
        }
        .onOpenURL { url in
            if url.scheme == "gps-toolbox" && url.host == "speedometer" {
                selectedTab = .instruments
                speedometer = true
            }
        }
        .fullScreenCover(isPresented: $speedometer) {
            SpeedometerView(model: model)
                .instrumentError(model: model)
        }
        .instrumentError(model: model, enabled: !speedometer)
    }

    private var instruments: some View {
        NavigationStack {
            DashboardView(model: model)
                .navigationTitle("GPS Toolbox")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("全屏测速", systemImage: "arrow.up.left.and.arrow.down.right") {
                            speedometer = true
                        }
                        .accessibilityIdentifier("open-speedometer")
                    }
                }
        }
    }

    private var compactPadTabs: some View {
        Group {
            switch selectedTab {
            case .instruments: instruments
            case .trips: TripListView(model: model)
            case .tools: ToolsView(model: model)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("页面", selection: $selectedTab) {
                Text("仪表").tag(ToolboxTab.instruments)
                Text("行程").tag(ToolboxTab.trips)
                Text("工具").tag(ToolboxTab.tools)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("ipad-top-tabs")
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }
}

private extension View {
    func instrumentError(model: InstrumentModel, enabled: Bool = true) -> some View {
        self.alert("GPS Toolbox", isPresented: Binding(
            get: { enabled && model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
