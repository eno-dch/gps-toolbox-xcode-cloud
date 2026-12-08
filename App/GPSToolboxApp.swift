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
                .preferredColorScheme(.dark)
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
    @State private var selectedTab: ToolboxTab = .instruments
    @State private var speedometer = false

    private enum ToolboxTab: Hashable { case instruments, trips, tools }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("仪表", systemImage: "location.north.circle", value: .instruments) {
                NavigationStack {
                    DashboardView(model: model)
                        .navigationTitle("GPS Toolbox")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("全屏测速", systemImage: "gauge.with.dots.needle.50percent") {
                                    speedometer = true
                                }
                                .accessibilityIdentifier("open-speedometer")
                            }
                        }
                }
            }
            Tab("行程", systemImage: "point.topleft.down.to.point.bottomright.curvepath", value: .trips) {
                TripListView(model: model)
            }
            Tab("工具", systemImage: "level", value: .tools) {
                ToolsView(model: model)
            }
        }
        .tint(InstrumentStyle.gold)
        .onOpenURL { url in
            if url.scheme == "gps-toolbox" && url.host == "speedometer" {
                selectedTab = .instruments
                speedometer = true
            }
        }
        .fullScreenCover(isPresented: $speedometer) {
            SpeedometerView(model: model)
                .tint(InstrumentStyle.gold)
                .instrumentError(model: model)
        }
        .instrumentError(model: model, enabled: !speedometer)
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
