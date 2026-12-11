import Foundation

enum APIConfiguration {
    /// Override in User Defaults (`FootballScoresAPIBaseURL`) for a physical device on your LAN.
    static var baseURL: URL {
        if let override = UserDefaults.standard.string(forKey: "FootballScoresAPIBaseURL"),
           let url = URL(string: override) {
            return url
        }
        return URL(string: "http://127.0.0.1:8787")!
    }

    static var isEnabled: Bool {
        if UserDefaults.standard.object(forKey: "FootballScoresAPIEnabled") as? Bool == false {
            return false
        }
        return true
    }
}