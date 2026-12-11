import SwiftUI

struct GameRowView: View {
    let game: FootballGame
    var showsCrowdHint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                statusBadge
                if game.isCrowdSourced {
                    crowdBadge
                }
                if showsCrowdHint, game.allowsCrowdEntry {
                    Spacer(minLength: 0)
                    Image(systemName: "square.and.pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

    private var crowdBadge: some View {
        Text("CROWD")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.green.opacity(0.15))
            .foregroundStyle(.green)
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