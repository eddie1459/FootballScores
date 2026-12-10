import SwiftUI

struct GameRowView: View {
    let game: FootballGame

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                statusBadge
                Spacer()
                if let url = game.gameURL {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.caption)
                    }
                    .accessibilityLabel("Open game on MaxPreps")
                }
            }

            teamLine(team: game.away)
            teamLine(team: game.home)
        }
        .padding(.vertical, 4)
    }

    private var statusBadge: some View {
        Text(game.detail.uppercased())
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.15))
            .foregroundStyle(statusColor)
            .clipShape(Capsule())
    }

    private var statusColor: Color {
        switch game.status {
        case .inProgress: return .red
        case .pregame: return .blue
        case .boxscore: return .secondary
        default: return .orange
        }
    }

    private func teamLine(team: TeamScore) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(team.displayName)
                .fontWeight(team.isWinner ? .bold : .regular)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let score = team.score {
                Text("\(score)")
                    .font(.title3.monospacedDigit().weight(team.isWinner ? .bold : .regular))
            } else {
                Text("—")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}