import Foundation

enum ReporterIdentity {
    private static let userDefaultsKey = "FootballScoresReporterID"

    static var id: String {
        if let existing = UserDefaults.standard.string(forKey: userDefaultsKey), !existing.isEmpty {
            return existing
        }
        let fresh = UUID().uuidString.lowercased()
        UserDefaults.standard.set(fresh, forKey: userDefaultsKey)
        return fresh
    }
}