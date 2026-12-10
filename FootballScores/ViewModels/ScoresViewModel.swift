import Foundation

@MainActor
final class ScoresViewModel: ObservableObject {
    @Published var selectedDate: Date
    @Published private(set) var scoreboard: ScoreboardDay?
    @Published private(set) var isLoading = true
    @Published var errorMessage: String?

    private let service: ScoresService

    private static var easternCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return cal
    }

    private var calendar: Calendar { Self.easternCalendar }

    init(service: ScoresService = .shared, selectedDate: Date? = nil) {
        self.service = service
        if let selectedDate {
            self.selectedDate = Self.easternCalendar.startOfDay(for: selectedDate)
        } else {
            self.selectedDate = Self.easternCalendar.startOfDay(for: Date())
            jumpToLatestSeasonFriday() // default to a recent in-season Friday (not empty off-days)
        }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            scoreboard = try await service.fetchScoreboard(for: selectedDate)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func shiftDay(by offset: Int) {
        guard let next = calendar.date(byAdding: .day, value: offset, to: selectedDate) else { return }
        selectedDate = calendar.startOfDay(for: next)
    }

    /// Picks a recent Friday during the KY season (Aug–Nov) so the simulator shows games quickly.
    func jumpToLatestSeasonFriday() {
        let now = calendar.startOfDay(for: Date())
        let year = calendar.component(.year, from: now)
        guard
            let seasonStart = calendar.date(from: DateComponents(year: year, month: 8, day: 1)),
            let seasonEnd = calendar.date(from: DateComponents(year: year, month: 11, day: 30))
        else { return }

        var cursor = seasonStart
        var candidate: Date?
        while cursor <= min(now, seasonEnd) {
            if calendar.component(.weekday, from: cursor) == 6 {
                candidate = cursor
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        if let candidate {
            selectedDate = candidate
        }
    }

    var formattedDate: String {
        selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }
}