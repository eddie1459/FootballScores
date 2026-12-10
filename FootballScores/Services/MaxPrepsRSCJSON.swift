import Foundation

enum MaxPrepsRSCJSON {
    /// Extracts and parses the `contests` array embedded in MaxPreps RSC page HTML.
    static func contests(from html: String) -> [Any]? {
        guard let fragment = extractBracketedFragment(in: html, marker: "contests\\\":") else {
            return nil
        }
        let wrapped = unescapeRSC("{\"contests\":\(fragment)}")
        guard let data = wrapped.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["contests"] as? [Any] else {
            return nil
        }
        return rows
    }

    private static func extractBracketedFragment(in html: String, marker: String) -> String? {
        guard let markerRange = html.range(of: marker) else { return nil }
        var fragment = String(html[markerRange.upperBound...])
        guard fragment.first == "[", let end = matchingBracketEnd(in: fragment, open: "[") else {
            return nil
        }
        return String(fragment[..<end])
    }

    private static func matchingBracketEnd(in text: String, open: Character) -> String.Index? {
        guard text.first == open else { return nil }
        let close: Character = open == "[" ? "]" : "}"
        var depth = 0
        var inString = false
        var isEscaped = false
        var index = text.startIndex

        while index < text.endIndex {
            let char = text[index]
            if isEscaped {
                isEscaped = false
            } else if char == "\\" {
                isEscaped = true
            } else if char == "\"" {
                inString.toggle()
            } else if !inString {
                if char == open { depth += 1 }
                if char == close {
                    depth -= 1
                    if depth == 0 {
                        return text.index(after: index)
                    }
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func unescapeRSC(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        var index = text.startIndex

        while index < text.endIndex {
            let char = text[index]
            if char == "\\" {
                let next = text.index(after: index)
                guard next < text.endIndex else {
                    result.append(char)
                    break
                }
                let nextChar = text[next]
                if nextChar == "\"" {
                    result.append("\"")
                } else if nextChar == "\\" {
                    result.append("\\")
                } else {
                    result.append("\\")
                    result.append(nextChar)
                }
                index = text.index(after: next)
            } else {
                result.append(char)
                index = text.index(after: index)
            }
        }
        return result
    }
}