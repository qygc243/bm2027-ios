import BMCore
import SwiftUI

private enum TransitionScope: String, CaseIterable {
    case league = "联盟"
    case team = "我的球队"
}

private struct TransitionSeason: Identifiable {
    let year: Int
    let report: SeasonTransitionReport

    var id: Int { year }
}

@MainActor
struct SeasonTransitionDesk: View {
    let season: Season
    let archives: [SeasonArchive]
    let team: Team
    @State private var selectedYear: Int?
    @State private var scope: TransitionScope = .league
    @State private var expandedRetirees = false

    init(season: Season, archives: [SeasonArchive], team: Team, initialYear: Int? = nil) {
        self.season = season
        self.archives = archives
        self.team = team
        _selectedYear = State(initialValue: initialYear)
    }

    private var reports: [TransitionSeason] {
        var values = archives.compactMap { archive in
            archive.transitionReport.map { TransitionSeason(year: archive.startYear, report: $0) }
        }
        if let report = season.seasonTransitionReport {
            values.append(TransitionSeason(year: season.leagueCalendar.startYear, report: report))
        }
        var seen = Set<Int>()
        return values.sorted { $0.year > $1.year }.filter { seen.insert($0.year).inserted }
    }

    private var selectedReport: TransitionSeason? {
        guard let year = selectedYear ?? reports.first?.year else { return nil }
        return reports.first { $0.year == year }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("更多 / 赛季")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(Theme.mint)
                        Text("退役与成长")
                            .font(.system(size: 30, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Text(selectedReport.map { "\(yearLabel($0.year)) 赛季结束" } ?? "赛季结束后的联盟交接记录")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.muted)
                    }
                    reportPicker
                    if let selectedReport {
                        scopePicker
                        if scope == .league {
                            leagueReport(selectedReport.report)
                        } else {
                            teamReport(selectedReport.report)
                        }
                    } else {
                        Text("总决赛结束后，这里会保存退役、名人堂与球队成长记录。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                            .padding(.horizontal, 13)
                            .deskCard()
                    }
                }
                .padding(16)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var reportPicker: some View {
        Menu {
            ForEach(reports) { value in
                Button(yearLabel(value.year)) { selectedYear = value.year }
            }
        } label: {
            HStack(spacing: 5) {
                Text(selectedReport.map { yearLabel($0.year) } ?? "暂无赛季")
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Theme.mint, in: Capsule())
        }
        .disabled(reports.isEmpty)
    }

    private var scopePicker: some View {
        HStack(spacing: 0) {
            ForEach(TransitionScope.allCases, id: \.self) { value in
                Button { scope = value } label: {
                    Text(value.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(scope == value ? Theme.ink : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(scope == value ? Theme.active : Theme.panel)
                }
                .buttonStyle(.plain)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }

    private func leagueReport(_ report: SeasonTransitionReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Text("\(report.retirees.count) 名球员告别联盟")
                    .font(.system(size: 21, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    countChip("\(report.hallOfFame.count) 名人堂", accent: Theme.gold)
                    countChip("\(report.newCoachesFromPlayers.count) 转任教练", accent: Theme.mint)
                    countChip("\(report.retiredCoaches.count) 教练退休", accent: Theme.muted)
                }
                if report.generatedCoaches > 0 {
                    Text("联盟补充 \(report.generatedCoaches) 名新教练")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(
                colors: [Theme.warm, Theme.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ), in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Theme.gold.opacity(0.55)) }

            if !report.hallOfFame.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("名人堂新成员", symbol: "crown.fill", accent: Theme.gold)
                    ForEach(report.retirees.filter { $0.hallOfFame }.sorted {
                        if $0.rating != $1.rating { return $0.rating > $1.rating }
                        return $0.playerID < $1.playerID
                    }) { entry in
                        retireeRow(entry, highlighted: true)
                    }
                }
                .padding(10)
                .deskCard()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionTitle("退役名单", symbol: "figure.walk", accent: Theme.mint)
                    Spacer()
                    Text("按综评排序")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                let ordered = report.retirees.sorted {
                    if $0.rating != $1.rating { return $0.rating > $1.rating }
                    if $0.age != $1.age { return $0.age > $1.age }
                    return $0.playerID < $1.playerID
                }
                if ordered.isEmpty {
                    Text("本赛季没有球员退役。")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                } else {
                    ForEach(Array(ordered.prefix(expandedRetirees ? ordered.count : 5))) { entry in
                        retireeRow(entry, highlighted: false)
                        if entry.id != ordered.prefix(expandedRetirees ? ordered.count : 5).last?.id {
                            Divider().overlay(Theme.line)
                        }
                    }
                    if ordered.count > 5 {
                        Button(expandedRetirees ? "收起" : "还有 \(ordered.count - 5) 人 ›") {
                            expandedRetirees.toggle()
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity, minHeight: 30, alignment: .center)
                    }
                }
            }
            .padding(10)
            .deskCard()
        }
    }

    private func retireeRow(_ entry: RetireeEntry, highlighted: Bool) -> some View {
        PlayerDetailButton(playerID: entry.playerID, season: season, team: team) {
            HStack(spacing: 8) {
                PlayerThumb(playerID: entry.playerID, name: entry.name, width: 36, height: 42)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(entry.name)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        if entry.hallOfFame {
                            Text("名人堂")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Theme.gold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.warm, in: Capsule())
                        }
                        if entry.becameCoach {
                            Text("转任教练")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Theme.mint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.active, in: Capsule())
                        }
                    }
                    Text("\(entry.position.code) · \(entry.age) 岁 · 综评 \(entry.rating) · 球龄 \(entry.yearsLeague) 季")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        if let lastTeamID = entry.lastTeamID, let lastTeam = season.team(lastTeamID) {
                            TeamMark(team: lastTeam, size: 14, bare: true)
                            Text(lastTeam.name)
                        } else {
                            Text("自由球员")
                        }
                    }
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(String(entry.rating))
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(highlighted ? Theme.gold : Theme.ink)
                    .monospacedDigit()
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func teamReport(_ report: SeasonTransitionReport) -> some View {
        let changes = report.userTeamRatingChanges
        let gains = changes.filter { $0.delta > 0 }.count
        let losses = changes.filter { $0.delta < 0 }.count
        let same = changes.count - gains - losses
        let average = changes.isEmpty
            ? 0
            : Double(changes.reduce(0) { $0 + $1.delta }) / Double(changes.count)
        let topGains = changes.filter { $0.delta > 0 }.sorted {
            if $0.delta != $1.delta { return $0.delta > $1.delta }
            return playerName($0.playerID) < playerName($1.playerID)
        }.prefix(3)
        let topLosses = changes.filter { $0.delta < 0 }.sorted {
            if $0.delta != $1.delta { return $0.delta < $1.delta }
            return playerName($0.playerID) < playerName($1.playerID)
        }.prefix(3)

        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(team.name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%+.1f", average))
                        .font(.system(size: 27, weight: .heavy, design: .rounded))
                        .foregroundStyle(average >= 0 ? Theme.win : Theme.loss)
                        .monospacedDigit()
                    Text("平均综评变化")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
                HStack(spacing: 5) {
                    countChip("\(gains) 上升", accent: Theme.win)
                    countChip("\(same) 持平", accent: Theme.muted)
                    countChip("\(losses) 下降", accent: Theme.loss)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.green, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accentBorder) }

            ratingChangesCard("成长最多", changes: Array(topGains), accent: Theme.win)
            ratingChangesCard("下滑最多", changes: Array(topLosses), accent: Theme.loss)
            coachReviewCard(report)

            Text("已签合同的薪金不变")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 3)
        }
    }

    private func ratingChangesCard(
        _ title: String,
        changes: [UserTeamRatingChange],
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(title, symbol: title == "成长最多" ? "arrow.up.right" : "arrow.down.right", accent: accent)
            if changes.isEmpty {
                Text("没有球员出现\(title == "成长最多" ? "综评上升" : "综评下降")。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            } else {
                ForEach(changes) { change in
                    ratingChangeRow(change, accent: accent)
                    if change.id != changes.last?.id { Divider().overlay(Theme.line) }
                }
            }
        }
        .padding(10)
        .deskCard()
    }

    private func ratingChangeRow(_ change: UserTeamRatingChange, accent: Color) -> some View {
        let player = season.players.first { $0.id == change.playerID }
        return PlayerDetailButton(playerID: change.playerID, season: season, team: team) {
            HStack(spacing: 7) {
                PlayerThumb(
                    playerID: change.playerID,
                    name: player?.name ?? "球员",
                    width: 30,
                    height: 35
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(player?.name ?? "球员")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text("\(change.from) → \(change.to)")
                        Text(String(format: "%+d", change.delta))
                            .foregroundStyle(accent)
                            .fontWeight(.bold)
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    ratingBar(from: change.from, to: change.to, accent: accent)
                        .frame(height: 4)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
        }
        .buttonStyle(.plain)
    }

    private func ratingBar(from: Int, to: Int, accent: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.chip)
                Capsule()
                    .fill(Theme.bar)
                    .frame(width: geometry.size.width * CGFloat(min(99, max(25, from))) / 99)
                Capsule()
                    .fill(accent)
                    .frame(width: geometry.size.width * CGFloat(min(99, max(25, to))) / 99)
            }
        }
    }

    private func coachReviewCard(_ report: SeasonTransitionReport) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle("主教练赛季评价", symbol: "person.crop.rectangle.stack", accent: Theme.mint)
            if let review = report.userCoachReview {
                HStack(spacing: 5) {
                    reviewValue("执教等级", delta: review.techLevelDelta)
                    reviewValue("培养能力", delta: review.techDevDelta)
                }
                Text("\(review.name) · 常规赛 \(review.wins) 胜，薪资排名预期 \(String(format: "%.1f", review.expectedWins)) 胜。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(review.playoffWins >= 4
                     ? "季后赛取得 \(review.playoffWins) 场胜利，计入教练评价。"
                     : "评价结合常规赛战绩与薪资排名预期。")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.muted)
                if report.userCoachRetired {
                    Text("主教练已退休，请在自由市场手动聘任。")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.gold)
                }
            } else {
                Text(report.userCoachRetired ? "主教练已退休，请在自由市场手动聘任。" : "本赛季没有本队主教练评价记录。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(report.userCoachRetired ? Theme.gold : Theme.muted)
            }
        }
        .padding(10)
        .deskCard()
    }

    private func reviewValue(_ title: String, delta: Int) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            Text(String(format: "%+d", delta))
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(delta > 0 ? Theme.win : (delta < 0 ? Theme.loss : Theme.ink))
        }
        .padding(8)
        .background(Theme.sub, in: RoundedRectangle(cornerRadius: 9))
    }

    private func countChip(_ title: String, accent: Color) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Theme.sub, in: Capsule())
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private func sectionTitle(_ title: String, symbol: String, accent: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(accent)
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
    }

    private func playerName(_ playerID: Int) -> String {
        season.players.first(where: { $0.id == playerID })?.name ?? "球员"
    }

    private func yearLabel(_ year: Int) -> String {
        "\(year)–\(String(format: "%02d", (year + 1) % 100))"
    }
}
