import Foundation

public struct Trip: Codable, Identifiable, Equatable, Sendable {
    public enum Ending: String, Codable, Sendable {
        case completed, interrupted
    }

    public let id: UUID
    public let mode: TravelMode
    public let startedAt: Date
    public fileprivate(set) var endedAt: Date?
    public fileprivate(set) var ending: Ending?

    public init(mode: TravelMode, startedAt: Date) {
        id = UUID()
        self.mode = mode
        self.startedAt = startedAt
    }
}

public enum TripArchiveError: LocalizedError {
    case invalidTrip, damagedArchive

    public var errorDescription: String? {
        switch self {
        case .invalidTrip: "行程状态无效。"
        case .damagedArchive: "行程档案不完整或已损坏。"
        }
    }
}

/// App-owned local archive. The caller serializes writes; each trip has its own append-only point log.
public struct TripArchive: Sendable {
    private static let header = "timestamp_utc,latitude_deg,longitude_deg,horizontal_accuracy_m,altitude_msl_m,vertical_accuracy_m,speed_m_s,speed_accuracy_m_s,course_deg,course_accuracy_deg,simulated"
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func start(_ trip: Trip) throws {
        let folder = directory(for: trip)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            try Data().write(to: samplesURL(trip), options: .atomic)
            try write(trip)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    public func append(_ fixes: [Fix], to trip: Trip) throws {
        guard trip.endedAt == nil else { throw TripArchiveError.invalidTrip }
        guard !fixes.isEmpty else { return }
        let encoder = JSONEncoder()
        var data = Data()
        for fix in fixes {
            data.append(try encoder.encode(fix))
            data.append(0x0a)
        }
        let file = try FileHandle(forWritingTo: samplesURL(trip))
        defer { try? file.close() }
        let start = try file.seekToEnd()
        do {
            try file.write(contentsOf: data)
        } catch {
            try? file.truncate(atOffset: start)
            throw error
        }
    }

    public func finish(_ trip: Trip, at date: Date, as ending: Trip.Ending) throws -> Trip {
        var finished = trip
        finished.endedAt = max(trip.startedAt, date)
        finished.ending = ending
        try write(finished)
        return finished
    }

    public func list() throws -> [Trip] {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let directories = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return try directories.filter { UUID(uuidString: $0.lastPathComponent) != nil }.compactMap { folder in
            let metadata = folder.appendingPathComponent("trip.json")
            // Creation can be interrupted before metadata is committed.
            guard FileManager.default.fileExists(atPath: metadata.path) else { return nil }
            let trip = try JSONDecoder().decode(Trip.self, from: Data(contentsOf: metadata))
            guard trip.id.uuidString == folder.lastPathComponent else { throw TripArchiveError.damagedArchive }
            return trip
        }.sorted { $0.startedAt > $1.startedAt }
    }

    public func recover() throws -> [Trip] {
        try list().map { trip in
            guard trip.endedAt == nil else { return trip }
            let last = try fixes(for: trip).last?.timestamp ?? trip.startedAt
            return try finish(trip, at: last, as: .interrupted)
        }
    }

    public func fixes(for trip: Trip) throws -> [Fix] {
        let data = try Data(contentsOf: samplesURL(trip), options: .mappedIfSafe)
        guard let lastNewline = data.lastIndex(of: 0x0a) else { return [] }
        let decoder = JSONDecoder()
        return try data[..<lastNewline].split(separator: 0x0a).map { try decoder.decode(Fix.self, from: Data($0)) }
    }

    public func remove(_ trip: Trip) throws {
        guard trip.endedAt != nil else { throw TripArchiveError.invalidTrip }
        try FileManager.default.removeItem(at: directory(for: trip))
    }

    public func export(_ trip: Trip, to directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("GPS-\(trip.id.uuidString).csv")
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var csv = Self.header + "\r\n"
        for fix in try fixes(for: trip) {
            func field(_ value: Double?) -> String { value.map { String($0) } ?? "" }
            let columns = [
                formatter.string(from: fix.timestamp), field(fix.coordinate.latitude),
                field(fix.coordinate.longitude), field(fix.horizontalAccuracy), field(fix.altitude),
                field(fix.verticalAccuracy), field(fix.speed), field(fix.speedAccuracy),
                field(fix.course), field(fix.courseAccuracy), fix.simulated ? "true" : "false"
            ]
            csv.append(columns.joined(separator: ",") + "\r\n")
        }
        try csv.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private func write(_ trip: Trip) throws {
        let url = directory(for: trip).appendingPathComponent("trip.json")
        try JSONEncoder().encode(trip).write(to: url, options: .atomic)
    }

    private func directory(for trip: Trip) -> URL {
        root.appendingPathComponent(trip.id.uuidString, isDirectory: true)
    }

    private func samplesURL(_ trip: Trip) -> URL {
        directory(for: trip).appendingPathComponent("fixes.ndjson")
    }
}
