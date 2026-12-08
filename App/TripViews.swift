import Charts
import SwiftUI
import ToolboxCore

struct TripListView: View {
    let model: InstrumentModel
    @State private var pendingRemoval: Trip?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Section("当前行程") {
                    if let trip = model.recording {
                        LabeledContent(trip.mode.title) {
                            Text(trip.startedAt, style: .timer)
                                .monospacedDigit()
                        }
                        if model.isLiveActivityActive {
                            Label("实时活动运行中", systemImage: "livephoto")
                                .foregroundStyle(InstrumentStyle.gold)
                        }
                        Button("结束并保存", systemImage: "stop.circle") { model.stopRecording() }
                    } else {
                        Picker("交通工具", selection: $model.mode) {
                            ForEach(TravelMode.allCases) { mode in
                                Label(mode.title, systemImage: mode.icon).tag(mode)
                            }
                        }
                        Button("开始记录", systemImage: "record.circle") { model.startRecording() }
                    }
                }
                Section("历史行程") {
                    if model.trips.isEmpty {
                        Text("暂无行程").foregroundStyle(.secondary)
                    }
                    ForEach(model.trips) { trip in
                        NavigationLink {
                            TripDetailView(trip: trip, model: model)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(trip.mode.title, systemImage: trip.mode.icon)
                                Text(trip.startedAt.formatted(.dateTime.year().month().day().hour().minute()))
                                    .foregroundStyle(.secondary)
                                    .font(.caption)
                            }
                        }
                        .swipeActions {
                            Button("删除", role: .destructive) { pendingRemoval = trip }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(InstrumentStyle.page)
            .navigationTitle("行程")
            .confirmationDialog("删除这段行程？", isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ), titleVisibility: .visible) {
                Button("删除行程", role: .destructive) {
                    if let trip = pendingRemoval { model.remove(trip) }
                    pendingRemoval = nil
                }
                Button("取消", role: .cancel) { pendingRemoval = nil }
            }
        }
    }
}

private struct TripDetailView: View {
    let trip: Trip
    let model: InstrumentModel
    @State private var summary: TripSummary?
    @State private var shareURL: URL?
    @State private var problem: String?
    @State private var exporting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(trip.startedAt.formatted(.dateTime.year().month().day().hour().minute()))
                    .foregroundStyle(.secondary)
                if trip.ending == .interrupted {
                    Label("记录中断，已保存写入的定位点", systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(InstrumentStyle.gold)
                }
                if let summary {
                    HStack {
                        InstrumentReadout(title: "最高 km/h", value: speedReading(summary.stats.topSpeed))
                        InstrumentReadout(title: "平均 km/h", value: speedReading(summary.stats.averageSpeed))
                        InstrumentReadout(title: "定位点", value: summary.count.formatted())
                    }
                    .instrumentPanel()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("速度曲线 · km/h").font(.headline)
                        if summary.series.isEmpty {
                            Text("这段行程没有有效的测速样本。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Chart(summary.series) { point in
                                if point.single {
                                    PointMark(x: .value("时间", point.date), y: .value("速度", point.speed))
                                        .foregroundStyle(InstrumentStyle.gold)
                                } else {
                                    LineMark(x: .value("时间", point.date), y: .value("速度", point.speed),
                                             series: .value("连续片段", point.segment))
                                        .foregroundStyle(InstrumentStyle.gold)
                                }
                            }
                            .chartXScale(domain: trip.startedAt...max(trip.startedAt.addingTimeInterval(1),
                                                                      max(trip.endedAt ?? trip.startedAt, summary.lastDate ?? trip.startedAt)))
                            .chartLegend(.hidden)
                            .frame(height: 220)
                        }
                        Text("平均速度按有效采样时间加权。相隔超过 10 秒或缺少速度的区间会断开。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .instrumentPanel()

                    if let shareURL {
                        ShareLink(item: shareURL) { Label("分享或存储 CSV", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.glassProminent)
                    } else {
                        Button(exporting ? "正在生成 CSV…" : "生成 CSV", systemImage: "tablecells") {
                            exporting = true
                            Task {
                                defer { exporting = false }
                                do { shareURL = try await model.export(trip) }
                                catch { problem = error.localizedDescription }
                            }
                        }
                        .buttonStyle(.glass)
                        .disabled(exporting)
                    }
                } else if problem == nil {
                    ProgressView("正在读取行程")
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(InstrumentStyle.red)
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(InstrumentStyle.page)
        .navigationTitle(trip.mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard summary == nil else { return }
            do {
                let fixes = try await model.read(trip)
                summary = await Task.detached(priority: .userInitiated) { TripSummary(fixes: fixes) }.value
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

private struct TripSummary: Sendable {
    struct Point: Identifiable, Sendable {
        var id: Date { date }
        let date: Date
        let speed: Double
        let segment: Int
        let single: Bool
    }

    let stats: SpeedStats
    let count: Int
    let lastDate: Date?
    let series: [Point]

    init(fixes: [Fix]) {
        var stats = SpeedStats()
        for fix in fixes { stats.ingest(fix) }
        self.stats = stats
        count = fixes.count
        lastDate = fixes.last?.timestamp
        let bucketSize = max(1, fixes.count / 350)
        series = SpeedSegment.from(fixes).flatMap { segment in
            let points = segment.chartPoints(bucketSize: bucketSize)
            return points.compactMap { fix in
                fix.speed.map { Point(date: fix.timestamp, speed: $0 * 3.6, segment: segment.id, single: points.count == 1) }
            }
        }
    }
}
