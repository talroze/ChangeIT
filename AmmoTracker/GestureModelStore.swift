import Foundation

/// Persists the reload ``GestureModel`` and the ``ShotCalibration`` to UserDefaults as JSON.
/// An injectable `UserDefaults` instance is accepted so unit tests can use an isolated suite.
final class GestureModelStore {
    static let userDefaultsKey = "ammotracker.gestureModel"
    static let shotCalibrationKey = "ammotracker.shotCalibration"

    private let defaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults
    }

    func save(_ model: GestureModel) {
        guard let data = try? JSONEncoder().encode(model) else { return }
        defaults.set(data, forKey: Self.userDefaultsKey)
    }

    func load() -> GestureModel? {
        guard let data = defaults.data(forKey: Self.userDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(GestureModel.self, from: data)
    }

    func clear() {
        defaults.removeObject(forKey: Self.userDefaultsKey)
    }

    // MARK: - Shot calibration

    func saveShot(_ calibration: ShotCalibration) {
        guard let data = try? JSONEncoder().encode(calibration) else { return }
        defaults.set(data, forKey: Self.shotCalibrationKey)
    }

    func loadShot() -> ShotCalibration? {
        guard let data = defaults.data(forKey: Self.shotCalibrationKey) else { return nil }
        return try? JSONDecoder().decode(ShotCalibration.self, from: data)
    }

    func clearShot() {
        defaults.removeObject(forKey: Self.shotCalibrationKey)
    }
}
