import Foundation
import SwiftUI
import UIKit

@MainActor
final class ScoresViewModel: ObservableObject {
    @Published private(set) var scoreboard: ScoreboardDay?
    @Published private(set) var selectedDate: Date
    @Published private(set) var isLoading = true
    @Published private(set) var supportsGameDayNavigation = false
    /// Crowd score entry uses the local API + Postgres game list.
    var supportsCrowdScores: Bool { supportsGameDayNavigation }
    @Published private(set) var isResolvingGameDay = false
    @Published var errorMessage: String?

    private let service: ScoresService
    private var inFlightToken: String?

    init(service: ScoresService = .shared, referenceDate: Date = Date()) {
        self.service = service
        let season = FootballSeason.recent(count: 1, referenceDate: referenceDate).first!
        self.selectedDate = season.defaultScoreboardDate(reference: referenceDate)
    }

    func applySeason(_ season: FootballSeason) async {
        supportsGameDayNavigation = await service.seasonHasDatabaseGames(season)
        let anchor = season.defaultScoreboardDate()

        isResolvingGameDay = true
        defer { isResolvingGameDay = false }

        if supportsGameDayNavigation,
           let resolved = await service.findGameDay(for: season, near: anchor, direction: .nearest) {
            selectedDate = season.clampedScoreboardDate(resolved)
        } else {
            selectedDate = anchor
        }
    }

    func shiftDay(by offset: Int, season: FootballSeason) {
        let calendar = FootballSeason.easternCalendar
        guard let next = calendar.date(byAdding: .day, value: offset, to: selectedDate) else { return }
        selectedDate = season.clampedScoreboardDate(next, calendar: calendar)
    }

    func pickDate(_ date: Date, season: FootballSeason) {
        selectedDate = season.clampedScoreboardDate(date)
    }

    func jumpToGameDay(forward: Bool, season: FootballSeason) async {
        guard supportsGameDayNavigation else { return }

        isResolvingGameDay = true
        defer { isResolvingGameDay = false }

        let direction: GameDaySearchDirection = forward ? .next : .previous
        guard let day = await service.findGameDay(for: season, near: selectedDate, direction: direction) else {
            return
        }
        selectedDate = season.clampedScoreboardDate(day)
    }

    func load(season: FootballSeason) async {
        let token = "\(season.id)-\(selectedDate.timeIntervalSinceReferenceDate)"
        inFlightToken = token

        let hadGames = scoreboard?.games.isEmpty == false

        publish {
            isLoading = true
            errorMessage = nil
            if !hadGames {
                scoreboard = nil
            }
        }

        defer {
            if inFlightToken == token {
                publish { isLoading = false }
            }
        }

        do {
            let board = try await service.fetchScoreboard(for: season, on: selectedDate)
            guard !Task.isCancelled, inFlightToken == token else { return }
            publish {
                scoreboard = board
                errorMessage = nil
            }
        } catch {
            guard !Task.isCancelled, inFlightToken == token else { return }
            publish {
                scoreboard = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    private func publish(_ updates: () -> Void) {
        UIView.performWithoutAnimation {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction, updates)
        }
    }
}