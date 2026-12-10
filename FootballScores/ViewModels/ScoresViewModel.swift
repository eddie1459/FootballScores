import Foundation
import SwiftUI
import UIKit

@MainActor
final class ScoresViewModel: ObservableObject {
    @Published private(set) var scoreboard: ScoreboardDay?
    @Published private(set) var isLoading = true
    @Published var errorMessage: String?

    private let service: ScoresService
    private var inFlightSeasonID: String?

    init(service: ScoresService = .shared) {
        self.service = service
    }

    func load(season: FootballSeason) async {
        inFlightSeasonID = season.id
        let seasonID = season.id

        publish {
            isLoading = true
            errorMessage = nil
            scoreboard = nil
        }

        defer {
            if inFlightSeasonID == seasonID {
                publish { isLoading = false }
            }
        }

        do {
            let board = try await service.fetchStateChampionships(for: season)
            guard !Task.isCancelled, inFlightSeasonID == seasonID else { return }
            publish {
                scoreboard = board
                errorMessage = nil
            }
        } catch {
            guard !Task.isCancelled, inFlightSeasonID == seasonID else { return }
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