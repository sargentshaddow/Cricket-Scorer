import SwiftUI

// MARK: - Live match

struct LiveMatchView: View {
    @EnvironmentObject var store: Store
    let ref: MatchRef
    @State private var showWicket = false
    @State private var showExtras = false
    @State private var extraPreset: ExtraType = .wide

    var body: some View {
        if let c = store.competition(ref.cid), let m = store.match(ref) {
            ScrollView {
                VStack(spacing: 14) {
                    if m.status == .finished {
                        resultCard(m)
                        ScorecardView(match: m)
                    } else {
                        scoreCard(c, m)
                        if let inn = m.innings.last, !inn.finished {
                            liveSection(inn)
                        } else {
                            inningsBreak(c, m)
                        }
                    }
                }
                .padding()
            }
            .background(store.theme.bg.ignoresSafeArea())
            .navigationTitle(m.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .sheet(isPresented: $showWicket) { WicketSheet(ref: ref) }
            .sheet(isPresented: $showExtras) { ExtrasSheet(ref: ref, preset: extraPreset) }
            .sheet(isPresented: needsBatterBinding) { NextBatterSheet(ref: ref) }
        } else {
            Text("Match not found").foregroundStyle(.secondary)
        }
    }

    // MARK: Cards

    private func scoreCard(_ c: Competition, _ m: Match) -> some View {
        VStack(spacing: 6) {
            Text("\(store.teamName(m.teamAID)) v \(store.teamName(m.teamBID))")
                .font(.subheadline).foregroundStyle(.secondary)
            if let inn = m.innings.last {
                Text(store.teamName(inn.battingID)).font(.headline)
                Text("\(inn.runs)/\(inn.wickets)")
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(store.theme.accent)
                Text("\(inn.overText) ov" + (m.overs.map { " / \($0)" } ?? "") + "  ·  Innings \(m.innings.count)")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                if let chase = chaseText(m, inn) {
                    Text(chase).font(.caption.weight(.semibold)).foregroundStyle(store.theme.accent)
                }
            } else {
                Text("Ready to start").font(.title3.weight(.semibold))
                Text(c.mode.title).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func chaseText(_ m: Match, _ inn: Innings) -> String? {
        guard m.innings.count == 2, let overs = m.overs else { return nil }
        let target = m.innings[0].runs + 1
        let need = max(0, target - inn.runs)
        let ballsLeft = max(0, overs * 6 - inn.legalBalls)
        return "Target \(target) · need \(need) from \(ballsLeft) balls"
    }

    private func resultCard(_ m: Match) -> some View {
        VStack(spacing: 6) {
            Text(m.title).font(.subheadline).foregroundStyle(.secondary)
            Text(m.result.isEmpty ? "Finished" : m.result)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
            Text("\(store.teamName(m.teamAID)) v \(store.teamName(m.teamBID))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    private func liveSection(_ inn: Innings) -> some View {
        VStack(spacing: 14) {
            batsmenCard(inn)
            bowlerCard(inn)
            if inn.striker == nil || inn.nonStriker == nil {
                pickBatterCard(inn)
            } else if inn.bowler == nil {
                pickBowlerCard(inn)
            } else {
                scoringPad()
            }
            HStack {
                Button("Undo last ball") { store.undoLastBall(ref) }
                Spacer()
                Button("End innings", role: .destructive) { store.endInnings(ref) }
            }
            .font(.subheadline)
        }
    }

    private func batsmenCard(_ inn: Innings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Batting").font(.headline)
            batterRow(inn.striker, onStrike: true, inn)
            batterRow(inn.nonStriker, onStrike: false, inn)
        }
        .card()
    }

    private func batterRow(_ id: UUID?, onStrike: Bool, _ inn: Innings) -> some View {
        let mine = inn.deliveries.filter { $0.batterID == id }
        let runs = mine.reduce(0) { $0 + $1.runs }
        let balls = mine.filter { $0.extra != .wide }.count
        let name = id.map { store.playerName($0) + store.roleTag($0) } ?? "—"
        return HStack {
            Text(onStrike ? "\(name) *" : name)
                .fontWeight(onStrike ? .bold : .regular)
            Spacer()
            Text("\(runs) (\(balls))").monospacedDigit()
        }
    }

    private func bowlerCard(_ inn: Innings) -> some View {
        let name = inn.bowler.map { store.playerName($0) } ?? "No bowler"
        let f: (balls: Int, runs: Int, wickets: Int) = inn.bowler.map { inn.figures($0) } ?? (0, 0, 0)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Bowling").font(.caption).foregroundStyle(.secondary)
                Text(name).font(.headline)
            }
            Spacer()
            Text("\(f.balls / 6).\(f.balls % 6)-\(f.runs)-\(f.wickets)")
                .font(.title3.weight(.semibold)).monospacedDigit()
        }
        .card()
    }

    private func pickBatterCard(_ inn: Innings) -> some View {
        let out = Set(inn.deliveries.compactMap { $0.wicket?.batterID })
        let atCrease = [inn.striker, inn.nonStriker].compactMap { $0 }
        let all = store.team(inn.battingID)?.players ?? []
        let options = all.filter { !out.contains($0.id) && !atCrease.contains($0.id) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Next batter in").font(.headline)
            if options.isEmpty {
                Text("No batters left in the roster.").foregroundStyle(.secondary)
            }
            ForEach(options) { p in
                Button { store.setNewBatter(ref, p.id) } label: {
                    HStack {
                        Text(p.name)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func pickBowlerCard(_ inn: Innings) -> some View {
        let all = store.team(inn.bowlingID)?.players ?? []
        let last = inn.deliveries.last?.bowlerID
        let fresh = all.filter { $0.id != last }
        let options = fresh.isEmpty ? all : fresh
        return VStack(alignment: .leading, spacing: 8) {
            Text("Bowler for over \(inn.legalBalls / 6 + 1)").font(.headline)
            if options.isEmpty {
                Text("No bowlers in the roster.").foregroundStyle(.secondary)
            }
            ForEach(options) { p in
                Button { store.setBowler(ref, p.id) } label: {
                    HStack {
                        Text(p.name)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    // MARK: Scoring pad

    private func scoringPad() -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach([0, 1, 2, 3], id: \.self) { n in
                    padButton("\(n)") { store.recordBall(ref, ran: n, extra: nil, dismissal: nil) }
                }
            }
            HStack(spacing: 8) {
                ForEach([4, 6], id: \.self) { n in
                    padButton("\(n)", tint: n == 6 ? .orange : nil) {
                        store.recordBall(ref, ran: n, extra: nil, dismissal: nil)
                    }
                }
                padButton("Wicket", tint: .red) { showWicket = true }
            }
            HStack(spacing: 8) {
                padButton("Wide") { openExtras(.wide) }
                padButton("No ball") { openExtras(.noBall) }
                padButton("Bye") { openExtras(.bye) }
                padButton("Leg bye") { openExtras(.legBye) }
            }
        }
    }

    private func padButton(_ title: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.bordered)
        .tint(tint ?? store.theme.accent)
    }

    private var needsBatter: Bool {
        guard let inn = store.match(ref)?.innings.last, !inn.finished else { return false }
        return inn.striker == nil || inn.nonStriker == nil
    }

    private var needsBatterBinding: Binding<Bool> {
        Binding(get: { needsBatter }, set: { _ in })
    }

    private func openExtras(_ type: ExtraType) {
        extraPreset = type
        showExtras = true
    }

    // MARK: Between innings

    private func inningsBreak(_ c: Competition, _ m: Match) -> some View {
        let maxInnings = c.mode.isTest ? 4 : 2
        let count = m.innings.count
        return VStack(spacing: 14) {
            if let last = m.innings.last {
                VStack(spacing: 4) {
                    Text("Innings \(count) complete").font(.headline)
                    Text("\(store.teamName(last.battingID)) \(last.runs)/\(last.wickets) (\(last.overText) ov)")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                .card()
            }
            if count < maxInnings {
                StartInningsCard(ref: ref)
            }
            if count > 0 {
                Button("Finish match") { store.finishMatch(ref) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }
}

// MARK: - Start innings

struct StartInningsCard: View {
    @EnvironmentObject var store: Store
    let ref: MatchRef
    @State private var pickedBatting: UUID?
    @State private var opener1: UUID?
    @State private var opener2: UUID?
    @State private var bowlerPick: UUID?

    private var match: Match? { store.match(ref) }
    private var count: Int { match?.innings.count ?? 0 }

    private var battingID: UUID? {
        guard let m = match else { return nil }
        if let last = m.innings.last { return last.bowlingID }
        return pickedBatting ?? m.teamAID
    }

    private var bowlingID: UUID? {
        guard let m = match, let bat = battingID else { return nil }
        return bat == m.teamAID ? m.teamBID : m.teamAID
    }

    private func players(_ teamID: UUID?) -> [Player] {
        guard let id = teamID else { return [] }
        return store.team(id)?.players ?? []
    }

    private var canStart: Bool {
        guard opener1 != nil, opener2 != nil, opener1 != opener2, bowlerPick != nil else { return false }
        return battingID != nil && bowlingID != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(count == 0 ? "Start the match" : "Start innings \(count + 1)").font(.headline)
            if count == 0, let m = match {
                Picker("Batting first", selection: $pickedBatting) {
                    Text(store.teamName(m.teamAID)).tag(Optional(m.teamAID))
                    Text(store.teamName(m.teamBID)).tag(Optional(m.teamBID))
                }
                .pickerStyle(.segmented)
            } else if let bat = battingID {
                Text("Batting: \(store.teamName(bat))").foregroundStyle(.secondary)
            }
            playerPicker("Opener 1", $opener1, players(battingID))
            playerPicker("Opener 2", $opener2, players(battingID))
            playerPicker("Opening bowler", $bowlerPick, players(bowlingID))
            Button("Start innings") { start() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(!canStart)
        }
        .card()
        .onAppear {
            if pickedBatting == nil { pickedBatting = match?.teamAID }
        }
    }

    private func playerPicker(_ title: String, _ selection: Binding<UUID?>, _ options: [Player]) -> some View {
        Picker(title, selection: selection) {
            Text("Choose").tag(UUID?.none)
            ForEach(options) { p in
                Text(p.name).tag(Optional(p.id))
            }
        }
        .pickerStyle(.menu)
    }

    private func start() {
        guard let bat = battingID, let bowl = bowlingID,
              let o1 = opener1, let o2 = opener2, let b = bowlerPick else { return }
        store.startInnings(ref, battingID: bat, bowlingID: bowl, striker: o1, nonStriker: o2, bowler: b)
        opener1 = nil
        opener2 = nil
        bowlerPick = nil
    }
}

// MARK: - Extras

struct ExtrasSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let ref: MatchRef
    @State private var type: ExtraType
    @State private var runs = 0

    init(ref: MatchRef, preset: ExtraType) {
        self.ref = ref
        _type = State(initialValue: preset)
    }

    private var runsLabel: String {
        switch type {
        case .wide: return "Extra runs run"
        case .noBall: return "Runs off the bat"
        case .bye, .legBye: return "Runs"
        }
    }

    private var total: Int {
        (type == .wide || type == .noBall) ? runs + 1 : runs
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Type") {
                    Picker("Type", selection: $type) {
                        ForEach(ExtraType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Stepper("\(runs)", value: $runs, in: 0...4)
                } header: {
                    Text(runsLabel)
                } footer: {
                    Text("Total for this ball: \(total)")
                }
            }
            .themed()
            .navigationTitle("Extras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.recordBall(ref, ran: runs, extra: type, dismissal: nil)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Wicket

struct WicketSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let ref: MatchRef
    @State private var kind: DismissalKind = .bowled
    @State private var outIsStriker = true
    @State private var fielderID: UUID?
    @State private var ran = 0

    private var inn: Innings? { store.match(ref)?.innings.last }

    private var batterID: UUID? {
        guard let i = inn else { return nil }
        return outIsStriker ? i.striker : i.nonStriker
    }

    private var fielders: [Player] {
        guard let id = inn?.bowlingID else { return [] }
        return store.team(id)?.players ?? []
    }

    private var keeperID: UUID? {
        guard let id = inn?.bowlingID else { return nil }
        return store.team(id)?.keeperID
    }

    private var canConfirm: Bool {
        guard batterID != nil, inn?.bowler != nil else { return false }
        if kind == .caught || kind == .stumped { return fielderID != nil }
        return true
    }

    private var fielderTitle: String {
        switch kind {
        case .caught: return "Caught by"
        case .stumped: return "Stumped by"
        default: return "Fielder (optional)"
        }
    }

    private var previewText: String {
        guard let b = batterID else { return "" }
        let d = Dismissal(kind: kind, batterID: b, bowlerID: inn?.bowler, fielderID: fielderID)
        return "\(name(b)) \(store.outText(d))"
    }

    private func name(_ id: UUID?) -> String {
        id.map { store.playerName($0) } ?? "—"
    }

    var body: some View {
        NavigationStack {
            Form {
                if let i = inn {
                    Section("Who is out?") {
                        Picker("Batter", selection: $outIsStriker) {
                            Text(name(i.striker)).tag(true)
                            Text(name(i.nonStriker)).tag(false)
                        }
                        .pickerStyle(.segmented)
                    }
                    Section("How out?") {
                        Picker("Dismissal", selection: $kind) {
                            ForEach(DismissalKind.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if kind.takesFielder {
                        Section(fielderTitle) {
                            Picker("Fielder", selection: $fielderID) {
                                Text(kind == .runOut ? "Unknown" : "Choose").tag(UUID?.none)
                                ForEach(fielders) { p in
                                    Text(p.name).tag(Optional(p.id))
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }
                    Section("Bowler") {
                        Text(name(i.bowler))
                    }
                    Section("Runs completed") {
                        Stepper("\(ran)", value: $ran, in: 0...3)
                    }
                    Section("Scorecard entry") {
                        Text(previewText).foregroundStyle(store.theme.accent)
                    }
                }
            }
            .themed()
            .navigationTitle("Wicket")
            .onChange(of: kind) { k in
                if k == .stumped { fielderID = keeperID }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirm") {
                        guard let b = batterID, let i = inn else { return }
                        let d = Dismissal(kind: kind, batterID: b, bowlerID: i.bowler, fielderID: fielderID)
                        store.recordBall(ref, ran: ran, extra: nil, dismissal: d)
                        dismiss()
                    }
                    .disabled(!canConfirm)
                }
            }
        }
    }
}

// MARK: - Scorecard

struct ScorecardView: View {
    @EnvironmentObject var store: Store
    let match: Match

    var body: some View {
        VStack(spacing: 14) {
            ForEach(match.innings) { inn in
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(store.teamName(inn.battingID))  \(inn.runs)/\(inn.wickets)")
                        .font(.headline)
                    Text("\(inn.overText) overs").font(.caption).foregroundStyle(.secondary)
                    Divider()
                    ForEach(inn.batterOrder, id: \.self) { pid in
                        batLine(inn, pid)
                    }
                    Divider()
                    Text("Bowling").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(inn.bowlerOrder, id: \.self) { pid in
                        bowlLine(inn, pid)
                    }
                }
                .card()
            }
        }
    }

    private func batLine(_ inn: Innings, _ pid: UUID) -> some View {
        let mine = inn.deliveries.filter { $0.batterID == pid }
        let runs = mine.reduce(0) { $0 + $1.runs }
        let balls = mine.filter { $0.extra != .wide }.count
        let fours = mine.filter { $0.runs == 4 && ($0.extra == nil || $0.extra == .noBall) }.count
        let sixes = mine.filter { $0.runs == 6 && ($0.extra == nil || $0.extra == .noBall) }.count
        let dismissal = inn.deliveries.first(where: { $0.wicket?.batterID == pid })?.wicket
        let how = dismissal.map { store.outText($0) } ?? "not out"
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(store.playerName(pid) + store.roleTag(pid)).fontWeight(.semibold)
                Spacer()
                Text("\(runs) (\(balls))").monospacedDigit().fontWeight(.semibold)
            }
            HStack {
                Text(how).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("4s \(fours)  6s \(sixes)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func bowlLine(_ inn: Innings, _ pid: UUID) -> some View {
        let f = inn.figures(pid)
        return HStack {
            Text(store.playerName(pid) + store.roleTag(pid))
            Spacer()
            Text("\(f.balls / 6).\(f.balls % 6)-\(f.runs)-\(f.wickets)").monospacedDigit()
        }
        .font(.subheadline)
    }
}

// MARK: - Next batter

struct NextBatterSheet: View {
    @EnvironmentObject var store: Store
    let ref: MatchRef

    private var inn: Innings? { store.match(ref)?.innings.last }

    private var options: [Player] {
        guard let i = inn else { return [] }
        let out = Set(i.deliveries.compactMap { $0.wicket?.batterID })
        let atCrease = [i.striker, i.nonStriker].compactMap { $0 }
        let all = store.team(i.battingID)?.players ?? []
        return all.filter { !out.contains($0.id) && !atCrease.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if options.isEmpty {
                        Text("No batters left in the roster.").foregroundStyle(.secondary)
                    }
                    ForEach(options) { p in
                        Button { store.setNewBatter(ref, p.id) } label: {
                            HStack {
                                Text(p.name + store.roleTag(p.id))
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Who's going in next?")
                }
            }
            .themed()
            .navigationTitle("Next batter")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(true)
    }
}
