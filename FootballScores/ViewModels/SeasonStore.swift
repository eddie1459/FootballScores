import Foundation

@MainActor
final class SeasonStore: ObservableObject {
    @Published var selected: FootballSeason

    let seasons: [FootballSeason]

    init(seasons: [FootballSeason]? = nil) {
        var list = seasons ?? FootballSeason.recent(count: 10)
        if !list.contains(where: { $0.slug == FootballSeason.mayfieldDemo2728.slug }) {
            list.insert(FootballSeason.mayfieldDemo2728, at: 0)
        }
        self.seasons = list
        self.selected = list[0]
    }
}