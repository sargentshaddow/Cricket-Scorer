import SwiftUI

// MARK: - Colours and themes

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}

struct Theme: Identifiable {
    let id: String
    let bg: Color
    let card: Color
    let accent: Color
    let dark: Bool

    init(_ id: String, bg: String, card: String, accent: String, dark: Bool = false) {
        self.id = id
        self.bg = Color(hex: bg)
        self.card = Color(hex: card)
        self.accent = Color(hex: accent)
        self.dark = dark
    }

    static let all: [Theme] = [
        Theme("Sage",     bg: "EEF3EA", card: "FFFFFF", accent: "7FA68C"),
        Theme("Blush",    bg: "FBEFEF", card: "FFFFFF", accent: "D78C9C"),
        Theme("Sky",      bg: "EDF3FA", card: "FFFFFF", accent: "6FA0D0"),
        Theme("Lavender", bg: "F3F0FA", card: "FFFFFF", accent: "9A8AC8"),
        Theme("Sand",     bg: "F8F2E8", card: "FFFFFF", accent: "C49A6C"),
        Theme("Dusk",     bg: "1F2430", card: "2C3344", accent: "8FB4E3", dark: true)
    ]

    static func named(_ name: String) -> Theme {
        all.first { $0.id == name } ?? all[0]
    }
}

// MARK: - Game modes

enum GameMode: String, Codable, CaseIterable, Identifiable {
    case test, testSeries, odi, odiSeries, t20, bbl
    var id: String { rawValue }

    var title: String {
        switch self {
        case .test: return "Test"
        case .testSeries: return "Test Series"
        case .odi: return "ODI"
        case .odiSeries: return "ODI Series"
        case .t20: return "T20"
        case .bbl: return "BBL"
        }
    }

    var icon: String {
        switch self {
        case .test, .testSeries: return "sun.max.fill"
        case .odi, .odiSeries: return "circle.grid.2x2.fill"
        case .t20: return "bolt.fill"
        case .bbl: return "trophy.fill"
        }
    }

    /// nil means no over limit (Test cricket).
    var defaultOvers: Int? {
        switch self {
        case .test, .testSeries: return nil
        case .odi, .odiSeries: return 50
        case .t20, .bbl: return 20
        }
    }

    var isTest: Bool { self == .test || self == .testSeries }

    var kind: CompKind {
        switch self {
        case .test, .odi, .t20: return .oneOff
        case .testSeries, .odiSeries: return .series
        case .bbl: return .league
        }
    }
}

enum CompKind: String, Codable { case oneOff, series, league }
enum MatchStatus: String, Codable { case scheduled, live, finished }

enum ExtraType: String, Codable, CaseIterable, Identifiable {
    case wide, noBall, bye, legBye
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wide: return "Wide"
        case .noBall: return "No ball"
        case .bye: return "Bye"
        case .legBye: return "Leg bye"
        }
    }

    /// Wides and no-balls don't count as a legal delivery.
    var isLegal: Bool { self == .bye || self == .legBye }
}

enum DismissalKind: String, Codable, CaseIterable, Identifiable {
    case bowled, caught, lbw, stumped, runOut, hitWicket, caughtAndBowled
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bowled: return "Bowled"
        case .caught: return "Caught"
        case .lbw: return "LBW"
        case .stumped: return "Stumped"
        case .runOut: return "Run out"
        case .hitWicket: return "Hit wicket"
        case .caughtAndBowled: return "Caught & bowled"
        }
    }

    var takesFielder: Bool { self == .caught || self == .stumped || self == .runOut }
    var creditsBowler: Bool { self != .runOut }
}

// MARK: - Data models

struct Player: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
}

struct Team: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var players: [Player] = []
    var logo: Data? = nil
    var captainID: UUID? = nil
    var keeperID: UUID? = nil
}

struct Dismissal: Codable, Hashable {
    var kind: DismissalKind
    var batterID: UUID
    var bowlerID: UUID?
    var fielderID: UUID?
}

struct Delivery: Identifiable, Codable, Hashable {
    var id = UUID()
    var overNumber: Int
    var bowlerID: UUID
    var batterID: UUID
    var runs: Int          // runs off the bat
    var extras: Int        // runs added to the team as extras
    var extra: ExtraType?
    var wicket: Dismissal?

    var isLegal: Bool { extra?.isLegal ?? true }
    /// Runs charged to the bowler.
    var conceded: Int { runs + ((extra == .wide || extra == .noBall) ? extras : 0) }
}

struct Innings: Identifiable, Codable, Hashable {
    var id = UUID()
    var battingID: UUID
    var bowlingID: UUID
    var deliveries: [Delivery] = []
    var batterOrder: [UUID] = []
    var striker: UUID?
    var nonStriker: UUID?
    var bowler: UUID?
    var finished = false

    var runs: Int { deliveries.reduce(0) { $0 + $1.runs + $1.extras } }
    var wickets: Int { deliveries.filter { $0.wicket != nil }.count }
    var legalBalls: Int { deliveries.filter { $0.isLegal }.count }
    var overText: String { "\(legalBalls / 6).\(legalBalls % 6)" }

    var bowlerOrder: [UUID] {
        var out: [UUID] = []
        for d in deliveries where !out.contains(d.bowlerID) { out.append(d.bowlerID) }
        return out
    }

    func figures(_ pid: UUID) -> (balls: Int, runs: Int, wickets: Int) {
        let mine = deliveries.filter { $0.bowlerID == pid }
        let balls = mine.filter { $0.isLegal }.count
        let runs = mine.reduce(0) { $0 + $1.conceded }
        let wkts = mine.filter { $0.wicket?.bowlerID == pid && ($0.wicket?.kind.creditsBowler ?? false) }.count
        return (balls: balls, runs: runs, wickets: wkts)
    }
}

struct Match: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var round: Int
    var teamAID: UUID
    var teamBID: UUID
    var overs: Int?
    var status: MatchStatus = .scheduled
    var innings: [Innings] = []
    var result: String = ""
    var winnerID: UUID? = nil
    var noResult = false
}

struct Competition: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var mode: GameMode
    var teamIDs: [UUID]
    var overs: Int?
    var matches: [Match] = []
}

struct MatchRef: Hashable {
    let cid: UUID
    let mid: UUID
}

struct LadderRow: Identifiable {
    let id: UUID
    let name: String
    var played = 0, won = 0, lost = 0, tied = 0, points = 0
    var runsFor = 0, ballsFaced = 0, runsAgainst = 0, ballsBowled = 0

    var nrr: Double {
        let f = ballsFaced > 0 ? Double(runsFor) / Double(ballsFaced) * 6 : 0
        let a = ballsBowled > 0 ? Double(runsAgainst) / Double(ballsBowled) * 6 : 0
        return f - a
    }
}

struct BatStats {
    var innings = 0, runs = 0, balls = 0, outs = 0, fours = 0, sixes = 0, highest = 0, fifties = 0

    var average: String {
        if outs == 0 { return innings == 0 ? "-" : "\(runs)*" }
        return String(format: "%.2f", Double(runs) / Double(outs))
    }
    var strikeRate: String {
        balls == 0 ? "-" : String(format: "%.1f", Double(runs) / Double(balls) * 100)
    }
}

struct BowlStats {
    var innings = 0, balls = 0, runs = 0, wickets = 0, maidens = 0, bestWkts = 0, bestRuns = 0

    var overs: String { "\(balls / 6).\(balls % 6)" }
    var economy: String {
        balls == 0 ? "-" : String(format: "%.2f", Double(runs) / Double(balls) * 6)
    }
    var average: String {
        wickets == 0 ? "-" : String(format: "%.2f", Double(runs) / Double(wickets))
    }
    var best: String { innings == 0 ? "-" : "\(bestWkts)/\(bestRuns)" }
}

struct TeamRecord {
    var played = 0, won = 0, lost = 0, drawn = 0, highest = 0
}

// MARK: - Store

final class Store: ObservableObject {
    @Published var teams: [Team] = [] { didSet { save() } }
    @Published var competitions: [Competition] = [] { didSet { save() } }
    @Published var themeName: String = UserDefaults.standard.string(forKey: "theme") ?? "Sage" {
        didSet { UserDefaults.standard.set(themeName, forKey: "theme") }
    }

    /// In-memory only: lets Undo step back one ball at a time.
    private var undoStack: [(ref: MatchRef, index: Int, state: Innings)] = []

    var theme: Theme { Theme.named(themeName) }

    private struct Snapshot: Codable {
        var teams: [Team]
        var competitions: [Competition]
    }

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("cricket-data.json")
    }

    init() {
        if let data = try? Data(contentsOf: fileURL),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: data) {
            teams = snap.teams
            competitions = snap.competitions
        }
    }

    private func save() {
        let snap = Snapshot(teams: teams, competitions: competitions)
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Lookups

    func team(_ id: UUID) -> Team? { teams.first { $0.id == id } }
    func teamName(_ id: UUID) -> String { team(id)?.name ?? "Unknown" }

    func playerName(_ id: UUID) -> String {
        for t in teams {
            if let p = t.players.first(where: { $0.id == id }) { return p.name }
        }
        return "Unknown"
    }

    func roleTag(_ pid: UUID) -> String {
        for t in teams where t.players.contains(where: { $0.id == pid }) {
            var tags: [String] = []
            if t.captainID == pid { tags.append("c") }
            if t.keeperID == pid { tags.append("wk") }
            return tags.isEmpty ? "" : " (\(tags.joined(separator: ", ")))"
        }
        return ""
    }

    func competition(_ id: UUID) -> Competition? { competitions.first { $0.id == id } }

    func match(_ ref: MatchRef) -> Match? {
        competition(ref.cid)?.matches.first { $0.id == ref.mid }
    }

    /// 10 wickets, or one fewer than the roster if the team is short.
    func maxWickets(for teamID: UUID) -> Int {
        let n = team(teamID)?.players.count ?? 0
        return n == 0 ? 10 : min(10, max(1, n - 1))
    }

    func outText(_ d: Dismissal) -> String {
        let b = d.bowlerID.map { playerName($0) } ?? ""
        let f = d.fielderID.map { playerName($0) } ?? "?"
        switch d.kind {
        case .bowled: return "b \(b)"
        case .caught: return "c \(f) b \(b)"
        case .caughtAndBowled: return "c & b \(b)"
        case .lbw: return "lbw b \(b)"
        case .stumped: return "st \(f) b \(b)"
        case .runOut: return "run out (\(f))"
        case .hitWicket: return "hit wicket b \(b)"
        }
    }

    // MARK: Competitions

    @discardableResult
    func createCompetition(name: String, mode: GameMode, teamIDs: [UUID], overs: Int?, seriesLength: Int) -> UUID {
        var c = Competition(name: name, mode: mode, teamIDs: teamIDs, overs: overs)
        guard teamIDs.count >= 2 else { return c.id }
        switch mode.kind {
        case .oneOff:
            c.matches = [Match(title: mode.title, round: 1, teamAID: teamIDs[0], teamBID: teamIDs[1], overs: overs)]
        case .series:
            let prefix = mode.isTest ? "Test" : "ODI"
            c.matches = (0..<seriesLength).map { i in
                Match(title: "\(prefix) \(i + 1)", round: i + 1, teamAID: teamIDs[0], teamBID: teamIDs[1], overs: overs)
            }
        case .league:
            c.matches = Store.roundRobin(teamIDs, overs: overs)
        }
        competitions.append(c)
        return c.id
    }

    static func roundRobin(_ ids: [UUID], overs: Int?) -> [Match] {
        guard ids.count >= 2 else { return [] }
        var list: [UUID?] = ids
        if list.count % 2 == 1 { list.append(nil) }
        let n = list.count
        var out: [Match] = []
        for r in 0..<(n - 1) {
            for i in 0..<(n / 2) {
                if let a = list[i], let b = list[n - 1 - i] {
                    out.append(Match(title: "Round \(r + 1)", round: r + 1, teamAID: a, teamBID: b, overs: overs))
                }
            }
            let last = list.removeLast()
            list.insert(last, at: 1)
        }
        return out
    }

    private func mutateMatch(_ ref: MatchRef, _ change: (inout Match) -> Void) {
        guard let ci = competitions.firstIndex(where: { $0.id == ref.cid }),
              let mi = competitions[ci].matches.firstIndex(where: { $0.id == ref.mid }) else { return }
        change(&competitions[ci].matches[mi])
    }

    private func mutateInnings(_ ref: MatchRef, _ change: (inout Innings) -> Void) {
        mutateMatch(ref) { m in
            guard !m.innings.isEmpty else { return }
            change(&m.innings[m.innings.count - 1])
        }
    }

    // MARK: Scoring

    func startInnings(_ ref: MatchRef, battingID: UUID, bowlingID: UUID, striker: UUID, nonStriker: UUID, bowler: UUID) {
        mutateMatch(ref) { m in
            m.status = .live
            m.innings.append(Innings(battingID: battingID, bowlingID: bowlingID,
                                     batterOrder: [striker, nonStriker],
                                     striker: striker, nonStriker: nonStriker, bowler: bowler))
        }
    }

    func setBowler(_ ref: MatchRef, _ id: UUID) {
        mutateInnings(ref) { $0.bowler = id }
    }

    func setNewBatter(_ ref: MatchRef, _ id: UUID) {
        mutateInnings(ref) { inn in
            if inn.striker == nil {
                inn.striker = id
            } else if inn.nonStriker == nil {
                inn.nonStriker = id
            }
            if !inn.batterOrder.contains(id) { inn.batterOrder.append(id) }
        }
    }

    func endInnings(_ ref: MatchRef) {
        mutateInnings(ref) { $0.finished = true }
    }

    /// Records one delivery. `ran` is runs taken: off the bat normally, extra runs for wides and byes.
    func recordBall(_ ref: MatchRef, ran: Int, extra: ExtraType?, dismissal: Dismissal?) {
        guard let m0 = match(ref), let last = m0.innings.last, !last.finished,
              let striker = last.striker, let bowler = last.bowler else { return }
        undoStack.append((ref: ref, index: m0.innings.count - 1, state: last))

        mutateMatch(ref) { m in
            guard var inn = m.innings.last else { return }
            let legalBefore = inn.legalBalls
            let legal = extra?.isLegal ?? true

            var runs = 0
            var extras = 0
            if extra == nil {
                runs = ran
            } else if extra == .wide {
                extras = 1 + ran
            } else if extra == .noBall {
                runs = ran
                extras = 1
            } else {
                extras = ran
            }

            inn.deliveries.append(Delivery(overNumber: legalBefore / 6, bowlerID: bowler, batterID: striker,
                                           runs: runs, extras: extras, extra: extra, wicket: dismissal))

            var s: UUID? = striker
            var ns: UUID? = inn.nonStriker
            if ran % 2 == 1 { swap(&s, &ns) }
            if let d = dismissal {
                if s == d.batterID {
                    s = nil
                } else if ns == d.batterID {
                    ns = nil
                }
            }
            if legal && (legalBefore + 1) % 6 == 0 {
                swap(&s, &ns)
                inn.bowler = nil
            }
            inn.striker = s
            inn.nonStriker = ns

            let maxW = self.maxWickets(for: inn.battingID)
            let overLimitHit = m.overs.map { inn.legalBalls >= $0 * 6 } ?? false
            var chaseWon = false
            if m.innings.count == 2 && m.overs != nil {
                chaseWon = inn.runs > m.innings[0].runs
            }
            if inn.wickets >= maxW || overLimitHit || chaseWon { inn.finished = true }
            m.innings[m.innings.count - 1] = inn
        }
    }

    func undoLastBall(_ ref: MatchRef) {
        guard let idx = undoStack.lastIndex(where: { $0.ref == ref }) else { return }
        let entry = undoStack.remove(at: idx)
        mutateMatch(ref) { m in
            guard entry.index == m.innings.count - 1 else { return }
            m.innings[entry.index] = entry.state
        }
    }

    private func totalRuns(_ m: Match, _ team: UUID) -> Int {
        m.innings.filter { $0.battingID == team }.reduce(0) { $0 + $1.runs }
    }

    func finishMatch(_ ref: MatchRef) {
        mutateMatch(ref) { m in
            m.status = .finished
            if m.innings.isEmpty || (m.overs != nil && m.innings.count < 2) {
                m.noResult = true
                m.result = "No result"
                return
            }
            if m.overs != nil {
                let first = m.innings[0]
                let second = m.innings[1]
                if second.runs > first.runs {
                    let left = self.maxWickets(for: second.battingID) - second.wickets
                    m.winnerID = second.battingID
                    m.result = "\(self.teamName(second.battingID)) won by \(left) wicket\(left == 1 ? "" : "s")"
                } else if second.runs < first.runs {
                    let diff = first.runs - second.runs
                    m.winnerID = first.battingID
                    m.result = "\(self.teamName(first.battingID)) won by \(diff) run\(diff == 1 ? "" : "s")"
                } else {
                    m.result = "Match tied"
                }
            } else {
                // Simplified Test result: decided on total runs.
                let a = self.totalRuns(m, m.teamAID)
                let b = self.totalRuns(m, m.teamBID)
                if a == b {
                    m.result = "Match drawn"
                } else {
                    let w = a > b ? m.teamAID : m.teamBID
                    m.winnerID = w
                    m.result = "\(self.teamName(w)) won on total runs by \(abs(a - b))"
                }
            }
        }
    }

    // MARK: Ladder

    func ladder(_ cid: UUID) -> [LadderRow] {
        guard let c = competition(cid) else { return [] }
        var rows: [UUID: LadderRow] = [:]
        for id in c.teamIDs { rows[id] = LadderRow(id: id, name: teamName(id)) }

        for m in c.matches where m.status == .finished {
            for inn in m.innings {
                if var bat = rows[inn.battingID] {
                    bat.runsFor += inn.runs
                    bat.ballsFaced += inn.legalBalls
                    rows[inn.battingID] = bat
                }
                if var bowl = rows[inn.bowlingID] {
                    bowl.runsAgainst += inn.runs
                    bowl.ballsBowled += inn.legalBalls
                    rows[inn.bowlingID] = bowl
                }
            }
            for id in [m.teamAID, m.teamBID] {
                guard var r = rows[id] else { continue }
                r.played += 1
                if m.noResult {
                    r.points += 1
                } else if let w = m.winnerID {
                    if w == id {
                        r.won += 1
                        r.points += 2
                    } else {
                        r.lost += 1
                    }
                } else {
                    r.tied += 1
                    r.points += 1
                }
                rows[id] = r
            }
        }
        return rows.values.sorted { ($0.points, $0.nrr) > ($1.points, $1.nrr) }
    }

    // MARK: Stats

    var allInnings: [Innings] {
        competitions.flatMap { c in c.matches.flatMap { m in m.innings } }
    }

    func battingStats(_ pid: UUID) -> BatStats {
        var s = BatStats()
        for inn in allInnings where inn.batterOrder.contains(pid) {
            let mine = inn.deliveries.filter { $0.batterID == pid }
            let runs = mine.reduce(0) { $0 + $1.runs }
            s.innings += 1
            s.runs += runs
            s.balls += mine.filter { $0.extra != .wide }.count
            s.fours += mine.filter { $0.runs == 4 && ($0.extra == nil || $0.extra == .noBall) }.count
            s.sixes += mine.filter { $0.runs == 6 && ($0.extra == nil || $0.extra == .noBall) }.count
            s.highest = max(s.highest, runs)
            if runs >= 50 && runs < 100 { s.fifties += 1 }
            if inn.deliveries.contains(where: { $0.wicket?.batterID == pid }) { s.outs += 1 }
        }
        return s
    }

    func bowlingStats(_ pid: UUID) -> BowlStats {
        var s = BowlStats()
        for inn in allInnings where inn.bowlerOrder.contains(pid) {
            let f = inn.figures(pid)
            s.innings += 1
            s.balls += f.balls
            s.runs += f.runs
            s.wickets += f.wickets
            if s.innings == 1 || f.wickets > s.bestWkts || (f.wickets == s.bestWkts && f.runs < s.bestRuns) {
                s.bestWkts = f.wickets
                s.bestRuns = f.runs
            }
            var legal: [Int: Int] = [:]
            var runsIn: [Int: Int] = [:]
            for d in inn.deliveries where d.bowlerID == pid {
                if d.isLegal { legal[d.overNumber, default: 0] += 1 }
                runsIn[d.overNumber, default: 0] += d.conceded
            }
            for (over, count) in legal where count == 6 && runsIn[over, default: 0] == 0 {
                s.maidens += 1
            }
        }
        return s
    }

    func teamRecord(_ id: UUID) -> TeamRecord {
        var r = TeamRecord()
        for c in competitions {
            for m in c.matches where m.status == .finished && (m.teamAID == id || m.teamBID == id) {
                r.played += 1
                if m.noResult { continue }
                if let w = m.winnerID {
                    if w == id { r.won += 1 } else { r.lost += 1 }
                } else {
                    r.drawn += 1
                }
                for inn in m.innings where inn.battingID == id {
                    r.highest = max(r.highest, inn.runs)
                }
            }
        }
        return r
    }
}
