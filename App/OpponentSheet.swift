import BMCore
import SwiftUI

struct NextGameCard: View {
    let season: Season
    let team: Team
    let fixture: Fixture
    let opponent: Team

    var body: some View {
        if let postseasonGame = season.postseasonGame(for: fixture.id) {
            postseasonCard(postseasonGame).contentShape(Rectangle())
        } else {
            regularSeasonCard.contentShape(Rectangle())
        }
    }

    private var regularSeasonCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("NEXT GAME / 下一场")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Badge(title: fixture.homeID == team.id ? "主场" : "客场")
            }
            HStack(spacing: 10) {
                TeamTile(team: team, record: season.records[team.id])
                Text("VS")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                TeamTile(team: opponent, record: season.records[opponent.id], warm: true)
            }
            let host = fixture.homeID == team.id ? team : opponent
            Text("\(fixtureDate(fixture.date)) · 19:30　/　\(host.city)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .padding(13)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                CourtBackdrop()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.accentBorder) }
    }

    private func postseasonCard(_ game: PostseasonGame) -> some View {
        let series = game.seriesID.flatMap { id in season.allPostseasonSeries().first { $0.id == id } }
        let host = fixture.homeID == team.id ? team : opponent
        let teamSeed = season.postseason?.playoffSeed(of: team.id)
            ?? season.postseason?.initialSeed(of: team.id)
        let opponentSeed = season.postseason?.playoffSeed(of: opponent.id)
            ?? season.postseason?.initialSeed(of: opponent.id)
        let score = series?.score ?? "附加赛"
        return VStack(spacing: 10) {
            HStack {
                Text("NEXT GAME / \(game.label)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.4)
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                Badge(title: fixture.homeID == team.id ? "主场" : "客场")
            }
            HStack(spacing: 8) {
                postseasonTeamTile(team, seed: teamSeed, wins: series?.wins(for: team.id) ?? 0)
                VStack(spacing: 3) {
                    Text(score)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    Text(series?.status ?? "附加赛")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                postseasonTeamTile(opponent, seed: opponentSeed, wins: series?.wins(for: opponent.id) ?? 0,
                                   warm: true)
            }
            Text("\(fixtureDate(fixture.date)) · 19:30　/　\(host.city) · \(series?.status ?? game.label)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(13)
        .background {
            ZStack {
                LinearGradient(colors: [Theme.green, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                CourtBackdrop()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(Theme.accentBorder) }
    }

    private func postseasonTeamTile(_ rowTeam: Team, seed: Int?, wins: Int, warm: Bool = false) -> some View {
        VStack(spacing: 4) {
            TeamMark(team: rowTeam, warm: warm)
            Text(rowTeam.name)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(seed.map { "\($0) 号种子" } ?? "附加赛") · \(wins) 胜")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

@MainActor
struct OpponentSheet: View {
    let scouting: OpponentScouting
    let season: Season
    @ObservedObject var game: GameController
    let onOpenResult: (GameResult) -> Void
    @Environment(\.dismiss) private var dismiss

    private var leftTeam: Team { scouting.userTeam.team }
    private var rightTeam: Team { scouting.opponent.team }
    private var currentFixture: Fixture? {
        scouting.headToHead.first { $0.isCurrent }?.fixture
    }
    private var gameLocation: String {
        currentFixture?.homeID == leftTeam.id ? "主场" : "客场"
    }
    private var sideColors: (Color, Color) {
        Theme.sideColors(left: leftTeam, right: rightTeam, userTeamID: leftTeam.id)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Capsule()
                        .fill(Theme.grab)
                        .frame(width: 36, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 3)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(seasonDateLabel(currentFixture?.date ?? season.currentDate, includeWeekday: false)) · 第 \(scouting.gameNumber) 场 · \(gameLocation)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(Theme.mint)
                        Text("挑战 \(rightTeam.name)")
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                    }

                    matchupHeader
                    formCard
                    comparisonSection
                    headToHeadSection
                    scorersSection
                    injuriesSection
                    if let fixture = currentFixture, fixture.day >= season.day {
                        HStack(spacing: 8) {
                            DeskButton("直接模拟", icon: "bolt.fill", primary: false) {
                                dismiss()
                                Task { await game.simulate(through: fixture.day) }
                            }
                            DeskButton("文字直播观赛", icon: "play.fill", primary: true) {
                                dismiss()
                                Task { await game.watchLive(through: fixture.day) }
                            }
                        }
                        .padding(.top, 1)
                    }
                    DeskButton("调整阵容", icon: "person.3.fill", primary: currentFixture == nil) {
                        game.desk = .team
                        game.teamSection = .lineup
                        dismiss()
                    }
                    .padding(.top, 1)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private var matchupHeader: some View {
        HStack(spacing: 8) {
            teamHeader(scouting.userTeam)
            Text("VS")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.muted)
                .frame(width: 26)
            teamHeader(scouting.opponent)
        }
        .padding(.vertical, 2)
    }

    private func teamHeader(_ summary: OpponentScouting.TeamSummary) -> some View {
        VStack(spacing: 4) {
            TeamMark(team: summary.team, size: 46, bare: true)
            Text(summary.team.name)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("\(summary.wins) 胜 \(summary.losses) 负 · \(summary.team.conference == .east ? "东部" : "西部")第 \(summary.conferenceRank)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var formCard: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                recentChips(scouting.userTeam)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("近 5 场")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 54)
                recentChips(scouting.opponent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(minHeight: 28)

            HStack {
                restLabel(scouting.userTeam, isLeft: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("赛前")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 54)
                restLabel(scouting.opponent, isLeft: false)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.system(size: 11))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .deskCard()
    }

    private func recentChips(_ summary: OpponentScouting.TeamSummary) -> some View {
        HStack(spacing: 4) {
            ForEach(summary.lastFive, id: \.id) { result in
                let won = result.won
                Text(won ? "胜" : "负")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(won ? Theme.win : Theme.loss)
                    .frame(width: 20, height: 20)
                    .background(won ? Theme.soft : Theme.lossBackground, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func restLabel(_ summary: OpponentScouting.TeamSummary, isLeft: Bool) -> some View {
        Text(summary.isBackToBack ? "背靠背" : "休息 \(summary.restDays.map { String($0) } ?? "—") 天")
            .fontWeight(summary.isBackToBack ? .semibold : .regular)
            .foregroundStyle(summary.isBackToBack ? Theme.gold : (summary.restDays == nil ? Theme.muted : Theme.ink))
            .frame(maxWidth: .infinity, alignment: isLeft ? .leading : .trailing)
    }

    private var comparisonSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionBar(title: "赛季数据对比", detail: "小字为联盟排名")
            VStack(spacing: 0) {
                ForEach(Array(comparisonRows.enumerated()), id: \.offset) { index, row in
                    TeamComparisonRow(row: row, leftColor: sideColors.0, rightColor: sideColors.1)
                    if index < comparisonRows.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
                if scouting.userTeam.stats == nil && scouting.opponent.stats == nil {
                    Text("暂无数据")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 3)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .deskCard()
        }
    }

    private var comparisonRows: [TeamComparisonRowData] {
        let left = scouting.userTeam.stats
        let right = scouting.opponent.stats
        return [
            row("胜率", left.map { winRate($0.winRate) } ?? "—", left.map { "\($0.wins)-\($0.losses)" },
                right.map { winRate($0.winRate) } ?? "—", right.map { "\($0.wins)-\($0.losses)" },
                left?.winRate, right?.winRate),
            row("场均得分", left.map { decimal($0.pointsPerGame) } ?? "—", left.flatMap { rank($0.offenseRank) },
                right.map { decimal($0.pointsPerGame) } ?? "—", right.flatMap { rank($0.offenseRank) },
                left?.pointsPerGame, right?.pointsPerGame),
            row("场均失分", left.map { decimal($0.pointsAgainstPerGame) } ?? "—", left.flatMap { rank($0.defenseRank) },
                right.map { decimal($0.pointsAgainstPerGame) } ?? "—", right.flatMap { rank($0.defenseRank) },
                left?.pointsAgainstPerGame, right?.pointsAgainstPerGame, lowerIsBetter: true),
            row("净胜分", left.map { signed($0.pointDifferentialPerGame) } ?? "—", nil,
                right.map { signed($0.pointDifferentialPerGame) } ?? "—", nil,
                left?.pointDifferentialPerGame, right?.pointDifferentialPerGame),
            row("命中率", left.map { percent($0.fieldGoalPercentage) } ?? "—", nil,
                right.map { percent($0.fieldGoalPercentage) } ?? "—", nil,
                left?.fieldGoalPercentage, right?.fieldGoalPercentage),
            row("三分命中率", left.map { percent($0.threePointPercentage) } ?? "—", nil,
                right.map { percent($0.threePointPercentage) } ?? "—", nil,
                left?.threePointPercentage, right?.threePointPercentage),
            row("篮板", left.map { decimal($0.reboundsPerGame) } ?? "—", nil,
                right.map { decimal($0.reboundsPerGame) } ?? "—", nil,
                left?.reboundsPerGame, right?.reboundsPerGame),
            row("助攻", left.map { decimal($0.assistsPerGame) } ?? "—", nil,
                right.map { decimal($0.assistsPerGame) } ?? "—", nil,
                left?.assistsPerGame, right?.assistsPerGame),
            row("失误", left.map { decimal($0.turnoversPerGame) } ?? "—", nil,
                right.map { decimal($0.turnoversPerGame) } ?? "—", nil,
                left?.turnoversPerGame, right?.turnoversPerGame, lowerIsBetter: true)
        ]
    }

    private func row(
        _ title: String,
        _ leftMain: String,
        _ leftNote: String?,
        _ rightMain: String,
        _ rightNote: String?,
        _ leftValue: Double?,
        _ rightValue: Double?,
        lowerIsBetter: Bool = false
    ) -> TeamComparisonRowData {
        TeamComparisonRowData(
            title: title,
            leftMain: leftMain,
            leftNote: leftNote,
            rightMain: rightMain,
            rightNote: rightNote,
            leftValue: leftValue,
            rightValue: rightValue,
            lowerIsBetter: lowerIsBetter
        )
    }

    private var headToHeadSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionBar(title: "本季交手", detail: "\(scouting.headToHeadWins) 胜 \(scouting.headToHeadLosses) 负 · 还剩 \(scouting.remainingHeadToHeadGames) 场")
            HStack(spacing: 6) {
                ForEach(scouting.headToHead, id: \.fixture.id) { meeting in
                    headToHeadTile(meeting)
                }
            }
            .padding(8)
            .deskCard()
        }
    }

    private func headToHeadTile(_ meeting: OpponentScouting.HeadToHead) -> some View {
        let fixture = meeting.fixture
        let location = fixture.homeID == leftTeam.id ? "主" : "客"
        let date = meeting.isCurrent ? "今天" : seasonDateLabel(fixture.date, includeWeekday: false)
        return Button {
            if let result = meeting.result {
                onOpenResult(result)
            }
        } label: {
            VStack(spacing: 2) {
                Text("\(date) · \(location)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let result = meeting.result {
                    let leftScore = result.home.teamID == leftTeam.id ? result.home.points : result.away.points
                    let rightScore = result.home.teamID == leftTeam.id ? result.away.points : result.home.points
                    let won = result.winnerID == leftTeam.id
                    Text("\(won ? "胜" : "负") \(leftScore):\(rightScore)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(won ? Theme.win : Theme.loss)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                } else {
                    Text("—")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 45)
            .padding(.horizontal, 3)
            .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line) }
        }
        .buttonStyle(.plain)
    }

    private var scorersSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionBar(title: "双方得分前三", detail: "场均")
            HStack(alignment: .top, spacing: 10) {
                scorerColumn(scouting.userTeam, color: sideColors.0)
                scorerColumn(scouting.opponent, color: sideColors.1)
            }
            .padding(10)
            .deskCard()
        }
    }

    private func scorerColumn(_ summary: OpponentScouting.TeamSummary, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.team.name)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 2)
            if summary.topScorers.isEmpty {
                Text("暂无数据")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 6)
            } else {
                ForEach(Array(summary.topScorers.enumerated()), id: \.element.playerID) { index, player in
                    PlayerDetailButton(playerID: player.playerID, season: season, team: leftTeam) {
                        HStack(spacing: 5) {
                            PlayerThumb(playerID: player.playerID, name: player.name, width: 28, height: 32)
                            Text(player.name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                            Spacer(minLength: 0)
                            Text(decimal(player.points))
                                .font(.system(size: 11, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(index == 0 ? color : Theme.ink)
                        }
                        .padding(.vertical, 5)
                    }
                    if index < summary.topScorers.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var injuriesSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionBar(title: "伤病")
            VStack(alignment: .leading, spacing: 8) {
                injuryColumn(scouting.userTeam)
                injuryColumn(scouting.opponent)
            }
            .padding(12)
            .deskCard()
        }
    }

    private func injuryColumn(_ summary: OpponentScouting.TeamSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.team.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
            if summary.injuredPlayers.isEmpty {
                Text("全员健康")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 3)
            } else {
                ForEach(summary.injuredPlayers) { player in
                    PlayerDetailButton(playerID: player.id, season: season, team: leftTeam) {
                        HStack(spacing: 8) {
                            PlayerThumb(playerID: player.id, name: player.name, width: 28, height: 32)
                            Text(player.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Spacer(minLength: 5)
                            Text("伤停 \(player.injuryState) 天")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.gold)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    private func percent(_ value: Double) -> String {
        decimal(value) + "%"
    }

    private func signed(_ value: Double) -> String {
        (value >= 0 ? "+" : "") + decimal(value)
    }

    private func winRate(_ value: Double) -> String {
        let formatted = String(format: "%.3f", value)
        return formatted.hasPrefix("0") ? String(formatted.dropFirst()) : formatted
    }

    private func rank(_ value: Int?) -> String? {
        value.map { "第 \($0)" }
    }
}
