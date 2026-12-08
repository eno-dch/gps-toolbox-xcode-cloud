import Foundation
import XCTest
@testable import ToolboxCore

final class ToolboxCoreTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func fix(_ offset: Double, speed: Double, speedAccuracy: Double = 1, simulated: Bool = false) throws -> Fix {
        try XCTUnwrap(Fix(timestamp: start.addingTimeInterval(offset), latitude: 41.7, longitude: 123.4,
                          horizontalAccuracy: 6, altitude: -10, verticalAccuracy: 4, speed: speed,
                          speedAccuracy: speedAccuracy, course: 285, courseAccuracy: 2, simulated: simulated))
    }

    private func archive() -> TripArchive {
        TripArchive(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    func testMissingAccuracySuppressesInvalidMeasurements() throws {
        let value = try XCTUnwrap(Fix(timestamp: start, latitude: 0, longitude: 0, horizontalAccuracy: 10,
                                      altitude: 345, verticalAccuracy: -1, speed: 80, speedAccuracy: -1,
                                      course: 87, courseAccuracy: -1))
        XCTAssertNil(value.altitude)
        XCTAssertNil(value.speed)
        XCTAssertNil(value.course)
        XCTAssertEqual(try fix(0, speed: 0).altitude, -10)
        XCTAssertEqual(try fix(0, speed: 0).speed, 0)
    }

    func testRejectsInvalidCoordinatesAndHorizontalAccuracy() {
        XCTAssertNil(Fix(timestamp: start, latitude: .nan, longitude: 0, horizontalAccuracy: 1, altitude: 0,
                         verticalAccuracy: 1, speed: 0, speedAccuracy: 1, course: 0, courseAccuracy: 1))
        XCTAssertNil(Fix(timestamp: start, latitude: 0, longitude: 0, horizontalAccuracy: -1, altitude: 0,
                         verticalAccuracy: 1, speed: 0, speedAccuracy: 1, course: 0, courseAccuracy: 1))
    }

    func testFreshnessExpiresAndRejectsFutureData() throws {
        let sample = try fix(0, speed: 3)
        XCTAssertTrue(sample.isFresh(at: start.addingTimeInterval(10)))
        XCTAssertFalse(sample.isFresh(at: start.addingTimeInterval(10.001)))
        XCTAssertFalse(sample.isFresh(at: start.addingTimeInterval(-3)))
    }

    func testAverageUsesElapsedValidIntervalsIncludingStops() throws {
        var stats = SpeedStats()
        stats.ingest(try fix(0, speed: 0))
        XCTAssertNil(stats.averageSpeed)
        stats.ingest(try fix(2, speed: 10))
        stats.ingest(try fix(8, speed: 20))
        XCTAssertEqual(stats.topSpeed, 20)
        XCTAssertEqual(stats.averageSpeed, 12.5)
        XCTAssertEqual(stats.measuredSeconds, 8)
    }

    func testStatsRejectOutOfOrderSamplesAndDoNotBridgeGaps() throws {
        var stats = SpeedStats()
        for (second, speed) in [(0.0, 3.0), (2, 3), (1, 100), (3, -1), (4, 5), (20, 10), (21, 10)] {
            stats.ingest(try fix(second, speed: speed))
        }
        XCTAssertEqual(stats.measuredSeconds, 3)
        XCTAssertEqual(stats.topSpeed, 10)
        XCTAssertEqual(try XCTUnwrap(stats.averageSpeed), 16.0 / 3, accuracy: 1e-10)
        stats.interrupt()
        stats.ingest(try fix(22, speed: 40))
        XCTAssertEqual(stats.topSpeed, 40)
        XCTAssertEqual(stats.measuredSeconds, 3)
    }

    func testCurveSplitsAtGapsAndKeepsExtrema() throws {
        let speeds: [Double] = [4, 2, 12, 4, -1, 8]
        let samples = try speeds.enumerated().map { try fix(Double($0.offset), speed: $0.element) }
        let segments = SpeedSegment.from(samples + [try fix(30, speed: 2)])
        XCTAssertEqual(segments.map { $0.fixes.count }, [4, 1, 1])
        XCTAssertEqual(segments[0].chartPoints(bucketSize: 4).compactMap(\.speed), [4, 2, 12, 4])
    }

    func testNavigationAcrossDateLineAndSameLocation() throws {
        let a = try XCTUnwrap(Coordinate(latitude: 0, longitude: 179.9))
        let b = try XCTUnwrap(Coordinate(latitude: 0, longitude: -179.9))
        let vector = a.navigation(to: b)
        XCTAssertEqual(vector.distance, 22_239, accuracy: 2)
        XCTAssertEqual(try XCTUnwrap(vector.bearing), 90, accuracy: 0.0001)
        XCTAssertNil(a.navigation(to: a).bearing)
        XCTAssertEqual(normalizedDegrees(-1), 359)
    }

    func testArchiveRoundTripExportAndRemove() throws {
        let archive = archive()
        defer { try? FileManager.default.removeItem(at: archive.root) }
        let trip = Trip(mode: .airplane, startedAt: start)
        let first = try fix(1, speed: 225, simulated: true)
        let second = try fix(2, speed: -1)
        try archive.start(trip)
        try archive.append([first], to: trip)
        try archive.append([second], to: trip)
        let stored = try archive.finish(trip, at: start.addingTimeInterval(5), as: .completed)
        XCTAssertEqual(try archive.list(), [stored])
        XCTAssertEqual(try archive.fixes(for: stored), [first, second])
        XCTAssertThrowsError(try archive.append([second], to: stored))

        let output = try archive.export(stored, to: archive.root.appendingPathComponent("Exports"))
        let rows = try String(contentsOf: output, encoding: .utf8).components(separatedBy: "\r\n")
        XCTAssertEqual(rows[0].split(separator: ",").count, 11)
        XCTAssertTrue(rows[1].hasPrefix("2023-11-14T22:13:21.000Z,"))
        XCTAssertTrue(rows[1].hasSuffix(",true"))
        XCTAssertEqual(rows[2].components(separatedBy: ",")[6], "")
        XCTAssertEqual(rows[2].components(separatedBy: ",")[10], "false")

        try archive.remove(stored)
        XCTAssertTrue(try archive.list().isEmpty)
    }

    func testRecoveryDiscardsIncompleteTrailingRecordOnly() throws {
        let archive = archive()
        defer { try? FileManager.default.removeItem(at: archive.root) }
        let trip = Trip(mode: .shinkansen, startedAt: start)
        let sample = try fix(1, speed: 88)
        try archive.start(trip)
        try archive.append([sample], to: trip)
        let log = archive.root.appendingPathComponent(trip.id.uuidString).appendingPathComponent("fixes.ndjson")
        let handle = try FileHandle(forWritingTo: log)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"truncated\":".utf8))
        try handle.close()

        let recovered = try XCTUnwrap(archive.recover().first)
        XCTAssertEqual(recovered.ending, .interrupted)
        XCTAssertEqual(recovered.endedAt, sample.timestamp)
        XCTAssertEqual(try archive.fixes(for: recovered), [sample])
        XCTAssertEqual(try archive.recover(), [recovered])
    }

    func testStartingSameTripTwicePreservesRecordedPoints() throws {
        let archive = archive()
        defer { try? FileManager.default.removeItem(at: archive.root) }
        let trip = Trip(mode: .highSpeedRail, startedAt: start)
        let first = try fix(1, speed: 55)
        try archive.start(trip)
        try archive.append([first], to: trip)
        XCTAssertThrowsError(try archive.start(trip))
        XCTAssertEqual(try archive.fixes(for: trip), [first])
    }

    func testRecoveryOnTripWithoutLocation() throws {
        let archive = archive()
        defer { try? FileManager.default.removeItem(at: archive.root) }
        let trip = Trip(mode: .car, startedAt: start)
        try archive.start(trip)
        XCTAssertThrowsError(try archive.remove(trip))
        let recovered = try XCTUnwrap(archive.recover().first)
        XCTAssertEqual(recovered.endedAt, trip.startedAt)
        XCTAssertEqual(recovered.ending, .interrupted)
        XCTAssertTrue(try archive.fixes(for: recovered).isEmpty)
    }
}
