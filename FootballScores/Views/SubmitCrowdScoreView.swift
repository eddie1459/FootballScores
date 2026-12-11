import SwiftUI

struct SubmitCrowdScoreView: View {
    let game: FootballGame
    let season: FootballSeason
    var onSubmitted: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var awayScoreText = ""
    @State private var homeScoreText = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var resultMessage: String?

    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case away
        case home
    }

    var body: some View {
        Form {
            Section {
                scoreRow(title: game.away.name, text: $awayScoreText, field: .away) { delta in
                    adjustScore(text: $awayScoreText, by: delta)
                }
                scoreRow(title: game.home.name, text: $homeScoreText, field: .home) { delta in
                    adjustScore(text: $homeScoreText, by: delta)
                }
            } header: {
                Text("Final score")
            } footer: {
                Text(
                    "Tap the score box to type a number, or use +/−. One report is enough to show; matching reports count as verified."
                )
            }

            if let crowd = game.crowd, crowd.submissionCount > 0 {
                Section("Community") {
                    LabeledContent("Reports", value: "\(crowd.submissionCount)")
                    if crowd.state == .conflict {
                        Text("Scores don’t match yet — enter what you see on the field.")
                            .foregroundStyle(.orange)
                    } else if crowd.state == .accepted {
                        Text("Crowd score is live on the board.")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let resultMessage {
                Section {
                    Text(resultMessage)
                        .foregroundStyle(.secondary)
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Report score")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Submit") {
                    Task { await submit() }
                }
                .disabled(isSubmitting)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .onAppear {
            awayScoreText = formattedScore(game.away.score ?? game.crowd?.awayScore)
            homeScoreText = formattedScore(game.home.score ?? game.crowd?.homeScore)
        }
    }

    private func scoreRow(
        title: String,
        text: Binding<String>,
        field: Field,
        onStep: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)

            HStack(spacing: 16) {
                TextField("Score", text: text)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .font(.title2.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .focused($focusedField, equals: field)
                    .frame(minWidth: 88, maxWidth: 120)
                    .accessibilityLabel("\(title) score")

                Stepper("Adjust score", onIncrement: { onStep(1) }, onDecrement: { onStep(-1) })
                    .labelsHidden()
                    .accessibilityLabel("Adjust \(title) score")
            }
        }
        .padding(.vertical, 6)
    }

    private func formattedScore(_ value: Int?) -> String {
        guard let value else { return "" }
        return "\(value)"
    }

    private func adjustScore(text: Binding<String>, by delta: Int) {
        let current = parsedScore(text.wrappedValue) ?? 0
        let next = min(max(current + delta, Self.scoreMin), Self.scoreMax)
        text.wrappedValue = "\(next)"
    }

    private func parsedScore(_ text: String) -> Int? {
        let digits = text.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }
        return Int(digits)
    }

    private static let scoreMin = 0
    private static let scoreMax = 99

    private func submit() async {
        guard let awayScore = parsedScore(awayScoreText), let homeScore = parsedScore(homeScoreText) else {
            errorMessage = "Enter a score for both teams (0–99)."
            return
        }
        let clampedAway = min(max(awayScore, Self.scoreMin), Self.scoreMax)
        let clampedHome = min(max(homeScore, Self.scoreMin), Self.scoreMax)
        awayScoreText = "\(clampedAway)"
        homeScoreText = "\(clampedHome)"

        guard let contestId = game.contestId(strippingSeasonPrefix: season.id) else {
            errorMessage = "This game can’t be updated."
            return
        }
        isSubmitting = true
        errorMessage = nil
        resultMessage = nil
        defer { isSubmitting = false }

        do {
            let response = try await FootballScoresAPIClient.shared.submitCrowdScore(
                contestId: contestId,
                reporterId: ReporterIdentity.id,
                awayScore: clampedAway,
                homeScore: clampedHome
            )
            switch response.crowd.state {
            case .accepted:
                resultMessage = response.isCrowdSourced
                    ? "Score is on the board."
                    : "Thanks — waiting on matching reports."
            case .conflict:
                resultMessage = "Saved. We need another matching report before showing it."
            case .pending:
                resultMessage = "Saved."
            case .none:
                resultMessage = "Saved."
            }
            await onSubmitted()
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Could not save score."
        }
    }
}