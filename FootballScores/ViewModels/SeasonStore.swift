import Foundation

@MainActor
final class SeasonStore: ObservableObject {
    @Published var selected: FootballSeason

    let seasons: [FootballSeason]

    init(seasons: [FootballSeason] = FootballSeason.recent(count: 10)) {
        self.seasons = seasons
        self.selected = seasons[0]
    }
}