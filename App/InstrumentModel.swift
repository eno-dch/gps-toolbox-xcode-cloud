import CoreLocation
import CoreMotion
import Foundation
import Observation
import ToolboxCore
import UIKit

@MainActor
@Observable
final class InstrumentModel: NSObject, CLLocationManagerDelegate {
    private let location = CLLocationManager()
    private let motion = CMMotionManager()
    private let archive: TripArchive
    private let liveActivity = TripLiveActivity()

    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    private(set) var reducedAccuracy = false
    private(set) var latest: Fix?
    private(set) var trueHeading: Double?
    private(set) var magneticHeading: Double?
    private(set) var pitch: Double?
    private(set) var roll: Double?
    private(set) var fieldStrength: Double?
    private(set) var acceleration: Double?
    private(set) var battery: Double?
    private(set) var lastWaypoint: Coordinate?
    private(set) var trips: [Trip] = []
    private(set) var recording: Trip?
    private(set) var sessionStats = SpeedStats()
    private(set) var tripStats = SpeedStats()
    private(set) var firstFixSeconds: TimeInterval?
    private(set) var locationError: String?
    var errorMessage: String?
    var mode: TravelMode = .car

    private var foreground = false
    private var locating = false
    private var locationStarted: Date?
    private var lastTripFix: Date?

    override init() {
        var folder = URL.applicationSupportDirectory.appending(path: "Trips", directoryHint: .isDirectory)
        archive = TripArchive(root: folder)
        super.init()

        location.delegate = self
        location.headingOrientation = .portrait
        location.headingFilter = 1
        location.distanceFilter = kCLDistanceFilterNone
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.pausesLocationUpdatesAutomatically = false
        if let data = UserDefaults.standard.data(forKey: "waypoint") {
            lastWaypoint = try? JSONDecoder().decode(Coordinate.self, from: data)
        }
        do {
            trips = try archive.recover()
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var canLocate: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    var stats: SpeedStats { recording == nil ? sessionStats : tripStats }

    var isLiveActivityActive: Bool { liveActivity.isActive }

    func setForeground(_ active: Bool) {
        guard active != foreground else { return }
        foreground = active
        updateLocationService()
        if active {
            UIDevice.current.isBatteryMonitoringEnabled = true
            refreshBattery()
            startMotion()
            if CLLocationManager.headingAvailable() { location.startUpdatingHeading() }
        } else {
            location.stopUpdatingHeading()
            motion.stopDeviceMotionUpdates()
            motion.stopMagnetometerUpdates()
            battery = nil
            trueHeading = nil
            magneticHeading = nil
            pitch = nil
            roll = nil
            acceleration = nil
            fieldStrength = nil
            UIDevice.current.isBatteryMonitoringEnabled = false
        }
    }

    func requestLocation() {
        location.requestWhenInUseAuthorization()
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func refreshBattery() {
        let level = UIDevice.current.batteryLevel
        battery = level >= 0 ? Double(level) * 100 : nil
    }

    func currentFix(at date: Date) -> Fix? {
        guard canLocate, let latest, latest.isFresh(at: date) else { return nil }
        return latest
    }

    func locationStatus(at date: Date) -> String {
        switch authorization {
        case .denied, .restricted: return "定位不可用"
        case .notDetermined: return "等待定位授权"
        case .authorizedWhenInUse, .authorizedAlways:
            if let fix = currentFix(at: date) {
                if fix.simulated { return "系统模拟定位" }
                return reducedAccuracy ? "大致位置" : "已定位"
            }
            return locationError ?? (latest == nil ? "正在定位" : "定位信号中断")
        @unknown default: return "定位不可用"
        }
    }

    func saveWaypoint(at date: Date) {
        guard let fix = currentFix(at: date) else { return }
        do {
            let data = try JSONEncoder().encode(fix.coordinate)
            UserDefaults.standard.set(data, forKey: "waypoint")
            lastWaypoint = fix.coordinate
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearWaypoint() {
        UserDefaults.standard.removeObject(forKey: "waypoint")
        lastWaypoint = nil
    }

    func startRecording() {
        guard recording == nil else { return }
        guard canLocate else {
            if authorization == .notDetermined { requestLocation() }
            else { openSettings() }
            return
        }

        let trip = Trip(mode: mode, startedAt: .now)
        do {
            try archive.start(trip)
            tripStats = SpeedStats()
            lastTripFix = nil
            recording = trip
            updateLocationService()
            liveActivity.start(trip)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stopRecording() {
        guard let recording else { return }
        finish(recording, at: .now, as: .completed)
    }

    private func finish(_ trip: Trip, at date: Date, as ending: Trip.Ending) {
        do {
            let finished = try archive.finish(trip, at: date, as: ending)
            trips.insert(finished, at: 0)
        } catch {
            if ending == .completed || errorMessage == nil {
                errorMessage = "无法结束行程：\(error.localizedDescription)"
            }
            if ending == .completed { return }
        }
        recording = nil
        lastTripFix = nil
        liveActivity.finish()
        updateLocationService()
    }

    func remove(_ trip: Trip) {
        do {
            try archive.remove(trip)
            trips.removeAll { $0.id == trip.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func read(_ trip: Trip) async throws -> [Fix] {
        let archive = self.archive
        return try await Task.detached(priority: .userInitiated) { try archive.fixes(for: trip) }.value
    }

    func export(_ trip: Trip) async throws -> URL {
        let archive = self.archive
        return try await Task.detached(priority: .userInitiated) {
            try archive.export(trip, to: URL.temporaryDirectory.appending(path: "TripExports"))
        }.value
    }

    private func updateLocationService() {
        let shouldLocate = canLocate && (foreground || recording != nil)
        let background = canLocate && recording != nil
        location.allowsBackgroundLocationUpdates = background
        location.showsBackgroundLocationIndicator = background
        location.activityType = (recording?.mode ?? mode) == .car ? .automotiveNavigation : .otherNavigation
        guard shouldLocate != locating else { return }

        locating = shouldLocate
        if shouldLocate {
            locationStarted = .now
            firstFixSeconds = nil
            locationError = nil
            location.startUpdatingLocation()
        } else {
            location.stopUpdatingLocation()
            sessionStats.interrupt()
            tripStats.interrupt()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        reducedAccuracy = manager.accuracyAuthorization == .reducedAccuracy
        if !canLocate {
            latest = nil
            if let recording { finish(recording, at: lastTripFix ?? recording.startedAt, as: .interrupted) }
        }
        updateLocationService()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard locating else { return }
        let now = Date.now
        var fixes: [Fix] = []
        for location in locations.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let fix = Fix(
                timestamp: location.timestamp, latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude, horizontalAccuracy: location.horizontalAccuracy,
                altitude: location.altitude, verticalAccuracy: location.verticalAccuracy,
                speed: location.speed, speedAccuracy: location.speedAccuracy,
                course: location.course, courseAccuracy: location.courseAccuracy,
                simulated: location.sourceInformation?.isSimulatedBySoftware ?? false
            ) else { continue }

            if let trip = recording, fix.timestamp >= trip.startedAt, fix.timestamp <= now.addingTimeInterval(2) {
                fixes.append(fix)
            }
            guard fix.isFresh(at: now), latest.map({ fix.timestamp > $0.timestamp }) ?? true else { continue }
            latest = fix
            locationError = nil
            sessionStats.ingest(fix)
            if firstFixSeconds == nil, let started = locationStarted, fix.timestamp >= started {
                firstFixSeconds = fix.timestamp.timeIntervalSince(started)
            }
        }
        guard let trip = recording, !fixes.isEmpty else { return }
        var ordered: [Fix] = []
        for fix in fixes where fix.timestamp > (ordered.last?.timestamp ?? lastTripFix ?? .distantPast) {
            ordered.append(fix)
        }
        guard let last = ordered.last else { return }
        do {
            try archive.append(ordered, to: trip)
            lastTripFix = last.timestamp
            for fix in ordered { tripStats.ingest(fix) }
            if last.isFresh(at: now) { liveActivity.update(fix: last, stats: tripStats, now: now) }
        } catch {
            errorMessage = "记录已中断：\(error.localizedDescription)"
            finish(trip, at: lastTripFix ?? trip.startedAt, as: .interrupted)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code != .locationUnknown {
            locationError = "定位暂不可用"
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        guard foreground else { return }
        let valid = heading.headingAccuracy >= 0
        trueHeading = valid && (0..<360).contains(heading.trueHeading) ? heading.trueHeading : nil
        magneticHeading = valid && (0..<360).contains(heading.magneticHeading) ? heading.magneticHeading : nil
    }

    private func startMotion() {
        motion.deviceMotionUpdateInterval = 0.1
        if motion.isDeviceMotionAvailable {
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                MainActor.assumeIsolated {
                    guard let self, self.foreground else { return }
                    self.pitch = data.map { $0.attitude.pitch * 180 / .pi }
                    self.roll = data.map { $0.attitude.roll * 180 / .pi }
                    self.acceleration = data.map {
                        hypot(hypot($0.userAcceleration.x, $0.userAcceleration.y), $0.userAcceleration.z)
                    }
                }
            }
        }

        if motion.isMagnetometerAvailable {
            motion.magnetometerUpdateInterval = 0.25
            motion.startMagnetometerUpdates(to: .main) { [weak self] data, _ in
                MainActor.assumeIsolated {
                    guard let self, self.foreground else { return }
                    self.fieldStrength = data.map { hypot(hypot($0.magneticField.x, $0.magneticField.y), $0.magneticField.z) }
                }
            }
        }
    }
}
