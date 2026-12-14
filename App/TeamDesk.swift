import BMCore
import SwiftUI

enum TeamSection: String, CaseIterable {
    case overview = "概览"
    case lineup = "阵容"
    case coach = "教练"
    case stats = "数据"
    case finances = "薪金"
    case info = "信息"
    case training = "训练"
}

@MainActor
struct TeamDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    let season: Season
    let team: Team
    @ObservedObject var game: GameController

    var body: some View {
        VStack(alignment: .leading, spacing: game.teamSection == .lineup || game.teamSection == .training ? 7 : 12) {
            let record = season.records[team.id]
            if game.teamSection == .lineup || game.teamSection == .training {
                HStack(spacing: 7) {
                    TeamMark(team: team, size: game.teamSection == .training ? 34 : 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(team.code + " / 我的球队")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.8).foregroundStyle(Theme.mint)
                        Text(team.name)
                            .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                        if game.teamSection == .lineup {
                            Text("\(team.conference == .east ? "东部" : "西部")第 \(season.conferenceRank(of: team.id)) · \(record?.wins ?? 0) 胜 \(record?.losses ?? 0) 负")
                                .font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 3)
            } else {
                HStack(spacing: 9) {
                    if assets.teamLogo(team.id) != nil {
                        TeamMark(team: team, size: 58)
                    }
                    DeskHeader(
                        overline: team.code + " / 我的球队",
                        title: team.name,
                        subtitle: "\(team.conference == .east ? "东部" : "西部")第 \(season.conferenceRank(of: team.id)) · \(record?.wins ?? 0) 胜 \(record?.losses ?? 0) 负"
                    )
                }
            }
            sectionPicker
            switch game.teamSection {
            case .overview:
                TeamOverview(season: season, team: team, game: game)
            case .lineup:
                LineupDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            case .training:
                TrainingDesk(initialSeason: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            case .coach:
                TeamCoachDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            case .stats:
                TeamStatsDesk(season: season, team: team)
                    .frame(maxHeight: .infinity)
            case .finances:
                TeamFinancesDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            case .info:
                TeamInfoDesk(season: season, team: team, game: game)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(TeamSection.allCases, id: \.self) { section in
                    let selected = game.teamSection == section
                    Button {
                        game.teamSection = section
                    } label: {
                        Text(section.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selected ? Theme.onAccent : Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                            .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func placeholder(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(message)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
        .deskCard()
    }
}

@MainActor
private struct TeamOverview: View {
    @EnvironmentObject private var assets: AssetLibrary
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @State private var scoutingFixture: Fixture?
    @State private var pendingScoutingResult: GameResult?

    private var record: TeamRecord? { season.records[team.id] }
    private var games: Int { (record?.wins ?? 0) + (record?.losses ?? 0) }
    private var recent: [GameResult] { season.recentResults(for: team.id, limit: 10) }
    private var averages: [PlayerAverages] { season.playerAverages(teamID: team.id) }
    private var roster: [Player] { season.roster(team.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let next = season.nextFixture, let opponent = season.team(next.opponent(of: team.id)) {
                Button {
                    scoutingFixture = next
                } label: {
                    NextGameCard(season: season, team: team, fixture: next, opponent: opponent)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                statTile(title: "得分 / 场", value: perGame(record?.pointsFor ?? 0))
                statTile(title: "失分 / 场", value: perGame(record?.pointsAgainst ?? 0))
                statTile(title: "已赛", value: games == 0 ? "—" : String(games))
            }
            recentCard
            efficiencyCard
            if !averages.isEmpty {
                leadersCard
            }
            conditionCard
        }
        .sheet(item: $scoutingFixture, onDismiss: {
            if let result = pendingScoutingResult {
                pendingScoutingResult = nil
                game.selectedResult = result
            }
        }) { fixture in
            if let scouting = OpponentScouting.make(season: season, userTeamID: team.id, fixture: fixture) {
                OpponentSheet(scouting: scouting, season: season, game: game) { result in
                    pendingScoutingResult = result
                    scoutingFixture = nil
                }
            }
        }
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近 10 场")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if !recent.isEmpty {
                    let wins = recent.filter { $0.winnerID == team.id }.count
                    Badge(title: "\(wins) 胜 \(recent.count - wins) 负", tone: .win)
                }
            }
            if recent.isEmpty {
                Text("还没有比赛")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(recent) { result in
                        recentTile(result)
                    }
                }
                Text("左上最早 · 右下最近 · 点一场看比赛详情")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 1)
            }
        }
        .padding(12)
        .deskCard()
    }

    private func recentTile(_ result: GameResult) -> some View {
        let won = result.winnerID == team.id
        let userBox = result.home.teamID == team.id ? result.home : result.away
        let opponentBox = result.home.teamID == team.id ? result.away : result.home
        let opponent = season.team(result.fixture.opponent(of: team.id))
        let resultLabel = won ? "胜" : "负"
        let resultColor = won ? Theme.win : Theme.loss

        return Button {
            game.selectedResult = result
        } label: {
            VStack(spacing: 3) {
                Text(resultLabel)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(resultColor)
                if let opponent, assets.teamLogo(opponent.id) != nil {
                    TeamMark(team: opponent, size: 26, bare: true)
                } else {
                    Text(opponent?.code ?? "—")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(height: 26)
                }
                Text("\(userBox.points):\(opponentBox.points)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(resultColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(Theme.tab, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Theme.line, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(opponent?.name ?? "球队")，\(resultLabel)，\(userBox.points)比\(opponentBox.points)")
    }

    private var efficiencyCard: some View {
        let offenseRank = season.offenseRank(of: team.id)
        let defenseRank = season.defenseRank(of: team.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text("联盟效率排名")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 3)
                if let offenseRank, let defenseRank {
                    Badge(title: "进攻第 \(offenseRank)")
                    Badge(title: "防守第 \(defenseRank)", warm: true)
                }
            }
            Text(offenseRank == nil || defenseRank == nil ? "开赛后显示" : "按场均得分 / 失分排序")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(12)
        .deskCard()
    }

    private var leadersCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("球队领袖 · 场均")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
            HStack(alignment: .top, spacing: 6) {
                if let scorer = leader(\.points) {
                    leaderColumn("得分", player: scorer, value: scorer.points)
                }
                if let rebounder = leader(\.rebounds) {
                    leaderColumn("篮板", player: rebounder, value: rebounder.rebounds)
                }
                if let playmaker = leader(\.assists) {
                    leaderColumn("助攻", player: playmaker, value: playmaker.assists)
                }
            }
        }
        .padding(12)
        .deskCard()
    }

    private var conditionCard: some View {
        let injured = roster.filter { $0.injuryState > 0 }
        let starterIDs = Set(season.rotation(team.id).filter(\.starter).map(\.playerID))
        let starters = roster.filter { starterIDs.contains($0.id) }
        let averageEnergy = starters.isEmpty ? nil : starters.reduce(0) { $0 + $1.energy } / starters.count

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("伤病 / 体能")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                    Badge(title: injured.isEmpty ? "全员健康" : "\(injured.count) 人伤停",
                          warm: !injured.isEmpty, tone: injured.isEmpty ? .win : nil)
            }
            ForEach(Array(injured.prefix(3))) { player in
                PlayerDetailButton(playerID: player.id, season: season, team: team) {
                    HStack(spacing: 6) {
                        PlayerThumb(playerID: player.id, name: player.name, width: 28, height: 32)
                        Text("\(player.name) 伤停 \(player.injuryState) 天")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
            if season.staminaEnabled, let averageEnergy {
                Text("首发平均体能 \(averageEnergy)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .deskCard()
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 61, alignment: .leading)
        .padding(.horizontal, 11)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private func perGame(_ points: Int) -> String {
        guard games > 0 else { return "—" }
        return (Double(points) / Double(games)).formatted(.number.precision(.fractionLength(1)))
    }

    private func leader(_ keyPath: KeyPath<PlayerAverages, Double>) -> PlayerAverages? {
        averages.sorted {
            let left = $0[keyPath: keyPath]
            let right = $1[keyPath: keyPath]
            if left != right { return left > right }
            return $0.playerID < $1.playerID
        }.first
    }

    private func leaderColumn(_ title: String, player: PlayerAverages, value: Double) -> some View {
        PlayerDetailButton(playerID: player.playerID, season: season, team: team) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                PlayerCard(playerID: player.playerID, name: player.name, width: 86)
                Text(player.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                Text(value.formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 18, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private enum TeamProfileSection: String, CaseIterable {
    case roster = "阵容"
    case stats = "数据"
    case finances = "薪金"
    case info = "信息"
}

/// Read-only page for any other team, opened from the league standings.
@MainActor
struct TeamProfileDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    let season: Season
    let team: Team
    let userTeam: Team
    @ObservedObject var game: GameController
    @State private var section: TeamProfileSection = .roster

    private var conferenceName: String { team.conference == .east ? "东部" : "西部" }
    private var record: TeamRecord? { season.records[team.id] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    if assets.teamLogo(team.id) != nil {
                        TeamMark(team: team, size: 58)
                    }
                    DeskHeader(
                        overline: "\(team.code) / \(conferenceName)",
                        title: team.name,
                        subtitle: "\(conferenceName)第 \(season.conferenceRank(of: team.id)) · \(record?.wins ?? 0) 胜 \(record?.losses ?? 0) 负"
                    )
                }
                picker
                switch section {
                case .roster:
                    rosterCard
                case .stats:
                    TeamStatsDesk(season: season, team: team)
                case .finances:
                    TeamFinancesDesk(season: season, team: team, game: game)
                case .info:
                    TeamInfoDesk(season: season, team: team, game: game)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(team.name)
        .deskNavigationBar()
    }

    private var picker: some View {
        HStack(spacing: 6) {
            ForEach(TeamProfileSection.allCases, id: \.self) { item in
                let selected = section == item
                Button {
                    section = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                        .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("team-profile-\(item.rawValue)")
            }
        }
    }

    private var rosterPlayers: [Player] {
        let rotation = season.rotation(team.id)
        let order = Dictionary(uniqueKeysWithValues: rotation.enumerated().map { ($0.element.playerID, $0.offset) })
        let starters = Set(rotation.filter(\.starter).map(\.playerID))
        return season.roster(team.id).sorted { lhs, rhs in
            let ls = starters.contains(lhs.id), rs = starters.contains(rhs.id)
            if ls != rs { return ls }
            if ls, let lo = order[lhs.id], let ro = order[rhs.id], lo != ro { return lo < ro }
            if lhs.rating != rhs.rating { return lhs.rating > rhs.rating }
            return lhs.id < rhs.id
        }
    }

    private var rosterCard: some View {
        let players = rosterPlayers
        let starters = Set(season.rotation(team.id).filter(\.starter).map(\.playerID))
        return VStack(spacing: 0) {
            HStack {
                Text("球员 \(players.count) 人")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("点球员查看详情")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
                Divider().overlay(Theme.line).padding(.horizontal, 12)
                rosterRow(player, starter: starters.contains(player.id))
                    .accessibilityIdentifier("team-profile-player-\(index)")
            }
        }
        .deskCard()
    }

    private func rosterRow(_ player: Player, starter: Bool) -> some View {
        let positions = [player.position, player.secondaryPosition].compactMap { $0?.code }.joined(separator: "/")
        return PlayerDetailButton(playerID: player.id, season: season, team: userTeam) {
            HStack(spacing: 10) {
                PlayerThumb(playerID: player.id, name: player.name, imageID: player.imageID, width: 34, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(player.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(player.injuryState > 0 ? Theme.gold : Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        if starter {
                            Text("首发")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Theme.mint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.active, in: Capsule())
                        }
                    }
                    Text("\(positions) · \(player.age)岁 · \(salaryMoney(player.salary))/\(player.contractYears)年")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(player.rating)")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.win)
                    Text("潜 \(PotentialGrade.label(for: player.potential))")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .frame(minWidth: 40, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
    }
}
