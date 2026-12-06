import BMCore
import SwiftUI

private enum LeagueSection: String, CaseIterable {
    case rankings = "排名"
    case leaders = "数据榜"
    case players = "球员"
    case coaches = "教练"
    case history = "历史"
}

private enum RankingScope: String, CaseIterable {
    case all = "全联盟"
    case east = "东部"
    case west = "西部"
    case matchups = "对阵图"
    case awards = "奖项榜"
}

@MainActor
struct LeagueDesk: View {
    @EnvironmentObject private var assets: AssetLibrary
    let season: Season
    let team: Team
    @State private var section: LeagueSection = .rankings
    @State private var scope: RankingScope

    init(season: Season, team: Team) {
        self.season = season
        self.team = team
        _scope = State(initialValue: team.conference == .east ? .east : .west)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            DeskHeader(overline: "NBA / 联盟", title: "联盟", subtitle: "2026–27 常规赛")
            sectionPicker
            if section == .rankings {
                rankingContent
            } else {
                placeholder("将在 M5 做")
            }
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 5) {
            ForEach(LeagueSection.allCases, id: \.self) { item in
                sectionChip(item.rawValue, selected: section == item) {
                    section = item
                }
            }
        }
    }

    private var rankingContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                ForEach(RankingScope.allCases, id: \.self) { item in
                    sectionChip(item.rawValue, selected: scope == item, compact: true) {
                        scope = item
                    }
                }
            }
            if scope == .matchups || scope == .awards {
                placeholder("将在 M3 做")
            } else {
                rankingsTable
                Text("1–6 直通季后赛 · 7–10 附加赛")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 1)
            }
        }
    }

    private var rankingsTable: some View {
        let ranked = rankedRecords
        let leader = ranked.first
        return VStack(spacing: 0) {
            standingRow(rank: "#", team: nil, record: "胜–负", gamesBehind: "胜差", streak: "近况",
                        header: true)
            ForEach(Array(ranked.enumerated()), id: \.element.teamID) { index, record in
                if let rowTeam = season.team(record.teamID) {
                    let gamesBehind = record.teamID == leader?.teamID ? "—" : gamesBehindString(record, leader: leader)
                    let streak = season.streak(of: rowTeam.id)
                    standingRow(
                        rank: String(index + 1),
                        team: rowTeam,
                        record: "\(record.wins)–\(record.losses)",
                        gamesBehind: gamesBehind,
                        streak: streak.map { "\($0.win ? "胜" : "负") \($0.count)" } ?? "—",
                        highlighted: rowTeam.id == team.id
                    )
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .deskCard()
    }

    private var rankedRecords: [TeamRecord] {
        switch scope {
        case .east:
            return season.standings(.east)
        case .west:
            return season.standings(.west)
        case .all:
            return season.records.values.sorted {
                if $0.winRate != $1.winRate { return $0.winRate > $1.winRate }
                if $0.differential != $1.differential { return $0.differential > $1.differential }
                return $0.teamID < $1.teamID
            }
        case .matchups, .awards:
            return []
        }
    }

    private func sectionChip(_ title: String, selected: Bool, compact: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? Theme.onAccent : Theme.muted)
                .frame(maxWidth: .infinity, minHeight: compact ? 31 : 34)
                .padding(.horizontal, compact ? 2 : 5)
                .background(selected ? Theme.mint : Theme.panel, in: Capsule())
                .overlay { Capsule().strokeBorder(selected ? Theme.accentBorder : Theme.line) }
        }
        .buttonStyle(.plain)
    }

    private func standingRow(rank: String, team rowTeam: Team?, record: String,
                             gamesBehind: String, streak: String, header: Bool = false,
                             highlighted: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(rank)
                .frame(width: 22, alignment: .leading)
            if let rowTeam {
                HStack(spacing: 5) {
                    if assets.teamLogo(rowTeam.id) != nil {
                        TeamMark(team: rowTeam, size: 24, bare: true)
                    } else {
                        Text(rowTeam.code)
                            .font(.system(size: 8, weight: .heavy, design: .monospaced))
                            .foregroundStyle(highlighted ? Theme.mint : Theme.muted)
                            .frame(width: 25, height: 22)
                            .background(highlighted ? Theme.green : Theme.tab, in: RoundedRectangle(cornerRadius: 6))
                    }
                    Text(rowTeam.name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("球队")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(record).frame(width: 49, alignment: .leading)
            Text(gamesBehind).frame(width: 39, alignment: .trailing)
            Text(streak).frame(width: 43, alignment: .trailing)
        }
        .font(.system(size: header ? 9 : 10, weight: header ? .regular : .medium))
        .monospacedDigit()
        .foregroundStyle(highlighted ? Theme.mint : header ? Theme.muted : Theme.ink)
        .padding(.horizontal, 5)
        .frame(minHeight: header ? 25 : 32)
        .background(highlighted ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 7))
    }

    private func gamesBehindString(_ record: TeamRecord, leader: TeamRecord?) -> String {
        guard let leader else { return "—" }
        let gamesBehind = Double((leader.wins - record.wins) + (record.losses - leader.losses)) / 2
        return gamesBehind.formatted(.number.precision(.fractionLength(1)))
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 110)
            .deskCard()
    }
}
