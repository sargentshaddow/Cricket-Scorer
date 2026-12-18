import SwiftUI

// MARK: - Matches list

struct CompetitionsView: View {
    @EnvironmentObject var store: Store
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            List {
                if store.competitions.isEmpty {
                    Text("No matches yet. Add teams, then tap + to start a one-off game, a series or a tournament.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.competitions) { c in
                    NavigationLink(value: c.id) {
                        CompetitionRow(comp: c)
                    }
                }
                .onDelete { store.competitions.remove(atOffsets: $0) }
            }
            .themed()
            .navigationTitle("Matches")
            .navigationDestination(for: UUID.self) { CompetitionDetailView(cid: $0) }
            .navigationDestination(for: MatchRef.self) { LiveMatchView(ref: $0) }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNew) { NewCompetitionView() }
        }
    }
}

struct CompetitionRow: View {
    @EnvironmentObject var store: Store
    let comp: Competition

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: comp.mode.icon)
                .font(.title2)
                .foregroundStyle(store.theme.accent)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(comp.name).font(.headline)
                Text("\(comp.mode.title) · \(oversText) · \(comp.matches.count) match\(comp.matches.count == 1 ? "" : "es")")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var oversText: String {
        if let o = comp.overs { return "\(o) overs" }
        return "Multi-day"
    }
}

struct CompetitionDetailView: View {
    @EnvironmentObject var store: Store
    let cid: UUID
    @State private var tab = 0

    var body: some View {
        if let c = store.competition(cid) {
            VStack(spacing: 0) {
                if c.mode.kind == .league {
                    Picker("View", selection: $tab) {
                        Text("Fixtures").tag(0)
                        Text("Ladder").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding()
                }
                if tab == 1 && c.mode.kind == .league {
                    LadderView(cid: cid)
                } else {
                    FixtureList(cid: cid)
                }
            }
            .background(store.theme.bg.ignoresSafeArea())
            .navigationTitle(c.name)
        }
    }
}

struct FixtureList: View {
    @EnvironmentObject var store: Store
    let cid: UUID

    var body: some View {
        if let c = store.competition(cid) {
            List {
                ForEach(c.matches) { m in
                    NavigationLink(value: MatchRef(cid: cid, mid: m.id)) {
                        MatchRow(match: m)
                    }
                }
            }
            .themed()
        }
    }
}

struct MatchRow: View {
    @EnvironmentObject var store: Store
    let match: Match

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(match.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(statusColor.opacity(0.25), in: Capsule())
            }
            teamLine(match.teamAID)
            teamLine(match.teamBID)
            if match.status == .finished && !match.result.isEmpty {
                Text(match.result).font(.caption).foregroundStyle(store.theme.accent)
            }
        }
        .padding(.vertical, 4)
    }

    private func teamLine(_ id: UUID) -> some View {
        HStack(spacing: 10) {
            TeamLogo(data: store.team(id)?.logo, name: store.teamName(id), size: 26)
            Text(store.teamName(id)).font(.body.weight(.medium))
            Spacer()
            Text(scoreText(id)).font(.body).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func scoreText(_ id: UUID) -> String {
        let inns = match.innings.filter { $0.battingID == id }
        if inns.isEmpty { return "" }
        return inns.map { "\($0.runs)/\($0.wickets)" }.joined(separator: " & ")
    }

    private var statusText: String {
        switch match.status {
        case .scheduled: return "Scheduled"
        case .live: return "Live"
        case .finished: return "Final"
        }
    }

    private var statusColor: Color {
        switch match.status {
        case .scheduled: return .gray
        case .live: return .orange
        case .finished: return store.theme.accent
        }
    }
}

// MARK: - Ladder

struct LadderView: View {
    @EnvironmentObject var store: Store
    let cid: UUID

    var body: some View {
        let rows = store.ladder(cid)
        List {
            Section {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, r in
                    HStack(spacing: 10) {
                        Text("\(index + 1)")
                            .font(.headline).monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 24)
                        TeamLogo(data: store.team(r.id)?.logo, name: r.name, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.headline).lineLimit(2)
                            Text("P \(r.played)  W \(r.won)  L \(r.lost)  T \(r.tied)  NRR \(String(format: "%+.2f", r.nrr))")
                                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        Text("\(r.points) pts")
                            .font(.headline).monospacedDigit()
                            .foregroundStyle(store.theme.accent)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Ladder")
            } footer: {
                Text("2 points for a win, 1 for a tie or no result. Ties are ordered by net run rate.")
            }
        }
        .themed()
    }
}

// MARK: - New match

struct NewCompetitionView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var mode: GameMode = .t20
    @State private var name = ""
    @State private var overs = 20
    @State private var seriesLength = 3
    @State private var selected: [UUID] = []

    private var canCreate: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch mode.kind {
        case .oneOff, .series: return selected.count == 2
        case .league: return selected.count >= 2
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Format") {
                    modeChips
                }
                Section("Name") {
                    TextField("e.g. Ashes or Summer Cup", text: $name)
                }
                Section {
                    if mode.isTest {
                        Text("No over limit. Each side bats twice, and an innings ends when all out or ended by hand.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Stepper("\(overs) overs per innings", value: $overs, in: 1...50)
                    }
                } header: {
                    Text("Overs")
                }
                if mode.kind == .series {
                    Section("Matches in series") {
                        Stepper("\(seriesLength) matches", value: $seriesLength, in: 1...7)
                    }
                }
                Section {
                    if store.teams.isEmpty {
                        Text("Add teams in the Teams tab first.").foregroundStyle(.secondary)
                    }
                    ForEach(store.teams) { t in
                        Button { toggle(t.id) } label: {
                            HStack(spacing: 12) {
                                TeamLogo(data: t.logo, name: t.name, size: 28)
                                Text(t.name).foregroundStyle(.primary)
                                Spacer()
                                if selected.contains(t.id) {
                                    Image(systemName: "checkmark").foregroundStyle(store.theme.accent)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Teams")
                } footer: {
                    Text(teamsFooter)
                }
            }
            .themed()
            .navigationTitle("New Match")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.createCompetition(name: name.trimmingCharacters(in: .whitespaces),
                                                mode: mode,
                                                teamIDs: selected,
                                                overs: mode.isTest ? nil : overs,
                                                seriesLength: seriesLength)
                        dismiss()
                    }
                    .disabled(!canCreate)
                }
            }
        }
    }

    private var teamsFooter: String {
        switch mode.kind {
        case .oneOff: return "Pick the two teams for this game."
        case .series: return "The first two teams you pick play the series."
        case .league: return "Every team plays every other team once."
        }
    }

    private var modeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(GameMode.allCases) { m in
                    Button {
                        mode = m
                        overs = m.defaultOvers ?? overs
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: m.icon).font(.title2)
                            Text(m.title).font(.subheadline.weight(.semibold))
                        }
                        .frame(width: 100, height: 76)
                        .background(mode == m ? store.theme.accent.opacity(0.3) : store.theme.card,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func toggle(_ id: UUID) {
        if let i = selected.firstIndex(of: id) {
            selected.remove(at: i)
        } else {
            selected.append(id)
        }
    }
}
