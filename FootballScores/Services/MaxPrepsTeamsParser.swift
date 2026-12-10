import Foundation

enum MaxPrepsTeamsParser {
    static func parse(html: String) -> [SchoolTeam] {
        guard let regex = try? NSRegularExpression(pattern: #"href="(/ky/[^"]+/football/)""#, options: []) else {
            return []
        }
        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var seen = Set<String>()
        var teams: [SchoolTeam] = []
        teams.reserveCapacity(matches.count)

        for match in matches {
            guard match.numberOfRanges >= 2 else { continue }
            let path = ns.substring(with: match.range(at: 1))
            guard seen.insert(path).inserted else { continue }

            let search = #"href="\#(path)""#
            let range = html.range(of: search)
            let name: String
            if let range, let alt = html[range.upperBound...].prefix(600).firstMatch(of: #"alt="([^"]+)""#) {
                name = formatSchoolName(alt)
            } else {
                name = formatSchoolName(slugName(from: path))
            }

            let city = formatCity(from: path)
            let id = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            teams.append(SchoolTeam(id: id, name: name, city: city, maxPrepsPath: path))
        }

        return teams.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func slugName(from path: String) -> String {
        let parts = path.split(separator: "/")
        guard parts.count >= 3 else { return path }
        return String(parts[2])
            .replacingOccurrences(of: "-", with: " ")
    }

    private static func formatCity(from path: String) -> String {
        let parts = path.split(separator: "/")
        guard parts.count >= 2 else { return "" }
        return titleCased(String(parts[1]).replacingOccurrences(of: "-", with: " "))
    }

    private static func formatSchoolName(_ raw: String) -> String {
        titleCased(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func titleCased(_ value: String) -> String {
        value.lowercased().split(separator: " ").map { part in
            part.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: "-")
        }.joined(separator: " ")
    }
}

private extension Substring {
    func firstMatch(of pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let string = String(self)
        let ns = string as NSString
        guard let match = regex.firstMatch(in: string, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }
}