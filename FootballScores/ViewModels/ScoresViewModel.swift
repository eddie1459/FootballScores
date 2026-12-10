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
        }
    }

    func applySeason(_ season: FootballSeason) {
        selectedDate = season.defaultScoresDate(calendar: calendar)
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

    func jumpToSeasonDefault(_ season: FootballSeason) {
        applySeason(season)
    }

    var formattedDate: String {
        selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }
}