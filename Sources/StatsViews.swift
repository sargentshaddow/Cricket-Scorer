import SwiftUI

struct StatsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                if store.teams.isEmpty {
                    Text("Add teams and players in the Teams tab to see stats.")
                        .foregroundStyle(.secondary)
                }
                Section("Team records") {
                    ForEach(store.teams) { t in
                        teamRecordRow(t)
                    }
                }
                ForEach(store.teams) { t in
                    Section(t.name) {
                        ForEach(t.players) { p in
                            NavigationLink(value: p.id) {
                                Text(p.name)
                            }
                        }
                    }
                }
            }
            .themed()
            .navigationTitle("Stats")
            .navigationDestination(for: UUID.self) { PlayerStatsView(pid: $0) }
        }
    }

    private func teamRecordRow(_ t: Team) -> some View {
        let r = store.teamRecord(t.id)
        return HStack(spacing: 12) {
            TeamLogo(data: t.logo, name: t.name, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).font(.headline)
                Text("P \(r.played)  W \(r.won)  L \(r.lost)  D \(r.drawn)  HS \(r.highest)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

struct PlayerStatsView: View {
    @EnvironmentObject var store: Store
    let pid: UUID

    var body: some View {
        let b = store.battingStats(pid)
        let w = store.bowlingStats(pid)
        return Form {
            Section("Batting") {
                LabeledContent("Innings", value: "\(b.innings)")
                LabeledContent("Runs", value: "\(b.runs)")
                LabeledContent("Average", value: b.average)
                LabeledContent("Strike rate", value: b.strikeRate)
                LabeledContent("Highest score", value: "\(b.highest)")
                LabeledContent("Fifties", value: "\(b.fifties)")
                LabeledContent("Fours / Sixes", value: "\(b.fours) / \(b.sixes)")
                LabeledContent("Not outs", value: "\(b.innings - b.outs)")
            }
            Section("Bowling") {
                LabeledContent("Innings", value: "\(w.innings)")
                LabeledContent("Overs", value: w.overs)
                LabeledContent("Wickets", value: "\(w.wickets)")
                LabeledContent("Runs conceded", value: "\(w.runs)")
                LabeledContent("Economy", value: w.economy)
                LabeledContent("Average", value: w.average)
                LabeledContent("Best", value: w.best)
                LabeledContent("Maidens", value: "\(w.maidens)")
            }
        }
        .themed()
        .navigationTitle(store.playerName(pid))
    }
}
