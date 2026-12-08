import Foundation

public enum TravelMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case car, highSpeedRail, shinkansen, airplane

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .car: "汽车"
        case .highSpeedRail: "高铁"
        case .shinkansen: "新干线"
        case .airplane: "飞机"
        }
    }

    public var icon: String {
        switch self {
        case .car: "car.fill"
        case .highSpeedRail, .shinkansen: "train.side.front.car"
        case .airplane: "airplane"
        }
    }

    public var initialScale: Double {
        switch self {
        case .car: 240
        case .highSpeedRail: 420
        case .shinkansen: 360
        case .airplane: 1_200
        }
    }
}

public struct Coordinate: Codable, Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init?(latitude: Double, longitude: Double) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    public func navigation(to other: Self) -> (distance: Double, bearing: Double?) {
        let radians = Double.pi / 180
        let a = latitude * radians
        let b = other.latitude * radians
        let delta = (other.longitude - longitude) * radians
        let haversine = pow(sin((b - a) / 2), 2) + cos(a) * cos(b) * pow(sin(delta / 2), 2)
        let distance = 12_742_000 * asin(sqrt(min(1, max(0, haversine))))
        let y = sin(delta) * cos(b)
        let x = cos(a) * sin(b) - sin(a) * cos(b) * cos(delta)
        let bearing = hypot(x, y) > 1e-12 ? normalizedDegrees(atan2(y, x) / radians) : nil
        return (distance, bearing)
    }
}

public func normalizedDegrees(_ angle: Double) -> Double {
    let remainder = angle.truncatingRemainder(dividingBy: 360)
    return remainder < 0 ? remainder + 360 : remainder
}

public struct Fix: Codable, Equatable, Sendable {
    public static let freshness: TimeInterval = 10

    public let timestamp: Date
    public let coordinate: Coordinate
    public let horizontalAccuracy: Double
    public let altitude: Double?
    public let verticalAccuracy: Double?
    public let speed: Double?
    public let speedAccuracy: Double?
    public let course: Double?
    public let courseAccuracy: Double?
    public let simulated: Bool

    public init?(
        timestamp: Date, latitude: Double, longitude: Double, horizontalAccuracy: Double,
        altitude: Double, verticalAccuracy: Double, speed: Double, speedAccuracy: Double,
        course: Double, courseAccuracy: Double, simulated: Bool = false
    ) {
        guard let coordinate = Coordinate(latitude: latitude, longitude: longitude),
              let horizontal = Self.nonnegative(horizontalAccuracy),
              timestamp.timeIntervalSinceReferenceDate.isFinite else { return nil }
        self.timestamp = timestamp
        self.coordinate = coordinate
        self.horizontalAccuracy = horizontal
        self.verticalAccuracy = Self.nonnegative(verticalAccuracy)
        self.altitude = self.verticalAccuracy != nil && altitude.isFinite ? altitude : nil
        self.speedAccuracy = Self.nonnegative(speedAccuracy)
        self.speed = self.speedAccuracy != nil ? Self.nonnegative(speed) : nil
        self.courseAccuracy = Self.nonnegative(courseAccuracy)
        self.course = self.courseAccuracy != nil && (0..<360).contains(course) ? course : nil
        self.simulated = simulated
    }

    public func isFresh(at time: Date) -> Bool {
        (-2...Self.freshness).contains(time.timeIntervalSince(timestamp))
    }

    private static func nonnegative(_ value: Double) -> Double? {
        value.isFinite && value >= 0 ? value : nil
    }
}

public struct SpeedStats: Equatable, Sendable {
    public private(set) var topSpeed: Double?
    private var last: Fix?
    private var integratedDistance = 0.0
    public private(set) var measuredSeconds: TimeInterval = 0

    public init() {}

    public var averageSpeed: Double? {
        measuredSeconds > 0 ? integratedDistance / measuredSeconds : nil
    }

    public mutating func ingest(_ fix: Fix) {
        if let last, fix.timestamp <= last.timestamp { return }
        if let speed = fix.speed {
            topSpeed = max(topSpeed ?? speed, speed)
            if let last, let previousSpeed = last.speed {
                let seconds = fix.timestamp.timeIntervalSince(last.timestamp)
                if seconds <= Fix.freshness {
                    integratedDistance += (previousSpeed + speed) / 2 * seconds
                    measuredSeconds += seconds
                }
            }
        }
        last = fix
    }

    public mutating func interrupt() {
        last = nil
    }
}

public struct SpeedSegment: Identifiable, Sendable {
    public let id: Int
    public let fixes: [Fix]

    public static func from(_ fixes: [Fix]) -> [Self] {
        var segments: [Self] = []
        var pending: [Fix] = []
        for fix in fixes {
            let longGap = pending.last.map { fix.timestamp.timeIntervalSince($0.timestamp) > Fix.freshness } ?? false
            if (longGap || fix.speed == nil) && !pending.isEmpty {
                segments.append(Self(id: segments.count, fixes: pending))
                pending = []
            }
            if fix.speed != nil { pending.append(fix) }
        }
        if !pending.isEmpty { segments.append(Self(id: segments.count, fixes: pending)) }
        return segments
    }

    // Keep both extrema from each bucket so a brief peak is visible in long trips.
    public func chartPoints(bucketSize: Int) -> [Fix] {
        guard bucketSize > 2 else { return fixes }
        var points: [Fix] = []
        for start in stride(from: 0, to: fixes.count, by: bucketSize) {
            let range = start..<min(start + bucketSize, fixes.count)
            var minIndex = start
            var maxIndex = start
            for index in range {
                let speed = fixes[index].speed ?? 0
                if speed < (fixes[minIndex].speed ?? 0) { minIndex = index }
                if speed > (fixes[maxIndex].speed ?? 0) { maxIndex = index }
            }
            for index in Set([start, minIndex, maxIndex, range.upperBound - 1]).sorted() {
                points.append(fixes[index])
            }
        }
        return points
    }
}
