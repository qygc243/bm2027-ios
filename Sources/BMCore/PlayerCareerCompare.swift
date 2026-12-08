import Foundation

public struct CareerSeasonBadge: Equatable, Hashable, Sendable {
    public let title: String
    public let gold: Bool

    public init(title: String, gold: Bool = false) {
        self.title = title
        self.gold = gold
    }
}

public struct PlayerCareerSeasonEntry: Identifiable, Equatable, Sendable {
    public let startYear: Int
    public let teamID: Int
    public let isCurrent: Bool
    public let totals: PlayerSeasonTotals
    public let highs: PlayerSingleGameHighs
    public let badges: [CareerSeasonBadge]

    public var id: Int { startYear }

    public var seasonLabel: String {
        let a = startYear % 100
        let b = (startYear + 1) % 100
        return String(format: "%02d-%02d", a, b)
    }

    public init(
        startYear: Int,
        teamID: Int,
        isCurrent: Bool,
        totals: PlayerSeasonTotals,
        highs: PlayerSingleGameHighs,
        badges: [CareerSeasonBadge]
    ) {
        self.startYear = startYear
        self.teamID = teamID
        self.isCurrent = isCurrent
        self.totals = totals
        self.highs = highs
        self.badges = badges
    }
}

public struct PlayerCareerSummary: Sendable {
    public let playerID: Int
    public let seasons: [PlayerCareerSeasonEntry]
    public let totals: PlayerSeasonTotals
    public let highs: PlayerSingleGameHighs

    public var chronological: [PlayerCareerSeasonEntry] {
        seasons.sorted { $0.startYear < $1.startYear }
    }

    public var seasonCount: Int { seasons.count }
}

public struct CompareRadarAxis: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let leftValue: Int
    public let rightValue: Int
}

public struct CompareMetricRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let leftValue: Double
    public let rightValue: Double
    public let leftText: String
    public let rightText: String
    public let lowerIsBetter: Bool

    public var leftWins: Bool {
        if abs(leftValue - rightValue) < 1e-6 { return false }
        return lowerIsBetter ? leftValue < rightValue : leftValue > rightValue
    }

    public var rightWins: Bool {
        if abs(leftValue - rightValue) < 1e-6 { return false }
        return lowerIsBetter ? rightValue < leftValue : rightValue > leftValue
    }
}

public struct PlayerCompareReport: Sendable {
    public let left: Player
    public let right: Player
    public let leftCareer: PlayerCareerSummary
    public let rightCareer: PlayerCareerSummary
    public let leftSeasonTotals: PlayerSeasonTotals
    public let rightSeasonTotals: PlayerSeasonTotals

    public var radarAxes: [CompareRadarAxis] {
        [
            CompareRadarAxis(id: "offense", label: "进攻", leftValue: left.offense, rightValue: right.offense),
            CompareRadarAxis(id: "defense", label: "防守", leftValue: left.defense, rightValue: right.defense),
            CompareRadarAxis(id: "three", label: "三分", leftValue: left.perimeter, rightValue: right.perimeter),
            CompareRadarAxis(id: "passing", label: "组织", leftValue: left.passing, rightValue: right.passing),
            CompareRadarAxis(id: "rebound", label: "篮板", leftValue: left.rebounding, rightValue: right.rebounding),
            CompareRadarAxis(id: "physique", label: "体能", leftValue: left.physique, rightValue: right.physique)
        ]
    }

    public var abilityRows: [CompareMetricRow] {
        [
            abilityRow("interior", "内线得分", left.interior, right.interior),
            abilityRow("mid", "中距离", left.midRange, right.midRange),
            abilityRow("three", "外线三分", left.perimeter, right.perimeter),
            abilityRow("passing", "组织传球", left.passing, right.passing),
            abilityRow("defense", "防守能力", left.defense, right.defense),
            abilityRow("steal", "抢断", left.steal, right.steal),
            abilityRow("block", "盖帽", left.block, right.block),
            abilityRow("rebounding", "篮板能力", left.rebounding, right.rebounding),
            abilityRow("physique", "身体体能", left.physique, right.physique)
        ]
    }

    public func statRows(career: Bool) -> [CompareMetricRow] {
        let l = career ? leftCareer.totals : leftSeasonTotals
        let r = career ? rightCareer.totals : rightSeasonTotals
        return [
            perGameRow("pts", "场均得分", l.points, l.games, r.points, r.games),
            perGameRow("reb", "场均篮板", l.rebounds, l.games, r.rebounds, r.games),
            perGameRow("ast", "场均助攻", l.assists, l.games, r.assists, r.games),
            perGameRow("stl", "场均抢断", l.steals, l.games, r.steals, r.games),
            perGameRow("blk", "场均盖帽", l.blocks, l.games, r.blocks, r.games),
            pctRow("fg", "投篮命中", l.made, l.attempted, r.made, r.attempted),
            pctRow("tp", "三分命中", l.threeMade, l.threeAttempted, r.threeMade, r.threeAttempted),
            tsRow("ts", "真实命中", l.trueShooting, r.trueShooting),
            perGameRow("tov", "失误 ↓", l.turnovers, l.games, r.turnovers, r.games, lowerIsBetter: true)
        ]
    }

    public func verdictLines(career: Bool) -> [String] {
        let rows = statRows(career: career)
        let lTotals = career ? leftCareer.totals : leftSeasonTotals
        let rTotals = career ? rightCareer.totals : rightSeasonTotals

        if lTotals.games == 0 && rTotals.games == 0 {
            let aRows = abilityRows
            let lWins = aRows.filter(\.leftWins).count
            let rWins = aRows.filter(\.rightWins).count
            if lWins >= rWins {
                return [
                    "\(left.name) 在 \(lWins) 项核心属性中占优（综评 \(left.rating) vs \(right.rating)）",
                    "\(right.name) 年龄 \(right.age) 岁、潜力 \(PotentialGrade.label(for: right.potential))，可在赛季开打后对比实战数据"
                ]
            } else {
                return [
                    "\(right.name) 在 \(rWins) 项核心属性中占优（综评 \(right.rating) vs \(left.rating)）",
                    "\(left.name) 年龄 \(left.age) 岁、潜力 \(PotentialGrade.label(for: left.potential))，可在赛季开打后对比实战数据"
                ]
            }
        }

        let lWins = rows.filter(\.leftWins).count
        let rWins = rows.filter(\.rightWins).count
        let lTop = rows.filter(\.leftWins).prefix(2).map { $0.label.replacingOccurrences(of: " ↓", with: "") }
        let rTop = rows.filter(\.rightWins).prefix(2).map { $0.label.replacingOccurrences(of: " ↓", with: "") }
        let scopeText = career ? "生涯" : "本季"

        var out: [String] = []
        if lWins > rWins {
            let extra = lTop.isEmpty ? "" : "，\(lTop.joined(separator: "与"))更突出"
            out.append("\(left.name) \(scopeText) \(lWins) 项核心数据占优\(extra)")
            let rNote = rTop.isEmpty ? "整体数据紧咬" : "在\(rTop.joined(separator: "与"))方面更占优势"
            out.append("\(right.name) \(rNote)")
        } else if rWins > lWins {
            let extra = rTop.isEmpty ? "" : "，\(rTop.joined(separator: "与"))更突出"
            out.append("\(right.name) \(scopeText) \(rWins) 项核心数据占优\(extra)")
            let lNote = lTop.isEmpty ? "整体数据紧咬" : "在\(lTop.joined(separator: "与"))方面更占优势"
            out.append("\(left.name) \(lNote)")
        } else {
            out.append("两人\(scopeText)数据旗鼓相当（各占 \(lWins) 项优势）")
            if left.salary != right.salary {
                let cheaper = left.salary < right.salary ? left.name : right.name
                out.append("\(cheaper) 当前合同薪资更具性价比")
            } else {
                out.append("可结合球队位置需求与潜力评级（\(PotentialGrade.label(for: left.potential)) vs \(PotentialGrade.label(for: right.potential))）取舍")
            }
        }
        return out
    }

    private func abilityRow(_ id: String, _ label: String, _ l: Int, _ r: Int) -> CompareMetricRow {
        CompareMetricRow(
            id: id,
            label: label,
            leftValue: Double(l),
            rightValue: Double(r),
            leftText: "\(l)",
            rightText: "\(r)",
            lowerIsBetter: false
        )
    }

    private func perGameRow(
        _ id: String,
        _ label: String,
        _ lTotal: Int,
        _ lGames: Int,
        _ rTotal: Int,
        _ rGames: Int,
        lowerIsBetter: Bool = false
    ) -> CompareMetricRow {
        let lv = lGames > 0 ? Double(lTotal) / Double(lGames) : 0
        let rv = rGames > 0 ? Double(rTotal) / Double(rGames) : 0
        return CompareMetricRow(
            id: id,
            label: label,
            leftValue: lv,
            rightValue: rv,
            leftText: lGames > 0 ? String(format: "%.1f", lv) : "—",
            rightText: rGames > 0 ? String(format: "%.1f", rv) : "—",
            lowerIsBetter: lowerIsBetter
        )
    }

    private func pctRow(_ id: String, _ label: String, _ lMade: Int, _ lAtt: Int, _ rMade: Int, _ rAtt: Int) -> CompareMetricRow {
        let lv = lAtt > 0 ? Double(lMade) / Double(lAtt) * 100 : 0
        let rv = rAtt > 0 ? Double(rMade) / Double(rAtt) * 100 : 0
        return CompareMetricRow(
            id: id,
            label: label,
            leftValue: lv,
            rightValue: rv,
            leftText: lAtt > 0 ? String(format: "%.1f%%", lv) : "—",
            rightText: rAtt > 0 ? String(format: "%.1f%%", rv) : "—",
            lowerIsBetter: false
        )
    }

    private func tsRow(_ id: String, _ label: String, _ lTS: Double?, _ rTS: Double?) -> CompareMetricRow {
        let lv = (lTS ?? 0) * 100
        let rv = (rTS ?? 0) * 100
        return CompareMetricRow(
            id: id,
            label: label,
            leftValue: lv,
            rightValue: rv,
            leftText: lTS != nil ? String(format: "%.1f%%", lv) : "—",
            rightText: rTS != nil ? String(format: "%.1f%%", rv) : "—",
            lowerIsBetter: false
        )
    }
}

public extension Season {
    func careerSummary(for playerID: Int, archives: [SeasonArchive]) -> PlayerCareerSummary {
        var entries: [PlayerCareerSeasonEntry] = []
        var combinedHighs = PlayerSingleGameHighs()

        for archive in archives {
            guard let line = archive.playerLines.first(where: { $0.playerID == playerID }),
                  line.totals.games > 0 else { continue }
            let h = line.highs ?? PlayerSingleGameHighs()
            combinedHighs = combinedHighs.merged(with: h)
            let badges = Self.badges(for: playerID, teamID: line.teamID, champion: archive.champion, awards: archive.awards)
            entries.append(PlayerCareerSeasonEntry(
                startYear: archive.startYear,
                teamID: line.teamID,
                isCurrent: false,
                totals: line.totals,
                highs: h,
                badges: badges
            ))
        }

        let currentYear = leagueCalendar.startYear
        if let player = players.first(where: { $0.id == playerID }) {
            let currentLines = results.flatMap { result in
                (result.home.players + result.away.players).filter { $0.playerID == playerID && $0.minutes > 0 }
            }
            let currentTotals = PlayerSeasonTotals(lines: currentLines)
            let currentHighs = PlayerSingleGameHighs(lines: currentLines)
            combinedHighs = combinedHighs.merged(with: currentHighs)
            if currentTotals.games > 0 || entries.isEmpty {
                var badges = Self.badges(for: playerID, teamID: player.teamID, champion: postseason?.championID, awards: awards)
                badges.insert(CareerSeasonBadge(title: "当前", gold: false), at: 0)
                entries.append(PlayerCareerSeasonEntry(
                    startYear: currentYear,
                    teamID: player.teamID,
                    isCurrent: true,
                    totals: currentTotals,
                    highs: currentHighs,
                    badges: badges
                ))
            }
        }

        let ordered = entries.sorted { $0.startYear > $1.startYear }
        let sumTotals = PlayerSeasonTotals.sum(ordered.map(\.totals))
        return PlayerCareerSummary(
            playerID: playerID,
            seasons: ordered,
            totals: sumTotals,
            highs: combinedHighs
        )
    }

    func comparePlayers(leftID: Int, rightID: Int, archives: [SeasonArchive]) -> PlayerCompareReport? {
        guard let left = players.first(where: { $0.id == leftID }),
              let right = players.first(where: { $0.id == rightID }) else { return nil }
        let leftCareer = careerSummary(for: leftID, archives: archives)
        let rightCareer = careerSummary(for: rightID, archives: archives)
        let leftSeason = playerProfile(leftID)?.totals ?? PlayerSeasonTotals()
        let rightSeason = playerProfile(rightID)?.totals ?? PlayerSeasonTotals()
        return PlayerCompareReport(
            left: left,
            right: right,
            leftCareer: leftCareer,
            rightCareer: rightCareer,
            leftSeasonTotals: leftSeason,
            rightSeasonTotals: rightSeason
        )
    }

    private static func badges(
        for playerID: Int,
        teamID: Int,
        champion: Int?,
        awards: SeasonAwards?
    ) -> [CareerSeasonBadge] {
        var out: [CareerSeasonBadge] = []
        if let champion, champion == teamID, teamID >= 0 {
            out.append(CareerSeasonBadge(title: "冠", gold: true))
        }
        if let awards {
            if awards.mvp?.playerID == playerID {
                out.append(CareerSeasonBadge(title: "MVP", gold: true))
            }
            if awards.fmvp?.playerID == playerID {
                out.append(CareerSeasonBadge(title: "FMVP", gold: true))
            }
            if awards.defense?.playerID == playerID {
                out.append(CareerSeasonBadge(title: "DPOY", gold: true))
            }
            if awards.rookie?.playerID == playerID {
                out.append(CareerSeasonBadge(title: "ROY", gold: false))
            }
            if awards.sixthMan?.playerID == playerID {
                out.append(CareerSeasonBadge(title: "第六人", gold: false))
            }
            for (idx, group) in awards.allLeagueTeams.enumerated() where group.contains(where: { $0.playerID == playerID }) {
                let label = idx == 0 ? "一阵" : (idx == 1 ? "二阵" : "三阵")
                out.append(CareerSeasonBadge(title: label, gold: idx == 0))
                break
            }
        }
        return Array(out.prefix(2))
    }
}
