import BMCore
import SwiftUI

private let calendarWeekdays = ["日", "一", "二", "三", "四", "五", "六"]

private func utcCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

private func monthStart(_ date: Date) -> Date {
    let calendar = utcCalendar()
    let components = calendar.dateComponents([.year, .month], from: date)
    return calendar.date(from: DateComponents(year: components.year, month: components.month, day: 1, hour: 12))!
}

func seasonDateLabel(_ date: Date, includeWeekday: Bool = true) -> String {
    let calendar = utcCalendar()
    let components = calendar.dateComponents([.month, .day], from: date)
    let month = components.month ?? 1
    let day = components.day ?? 1
    guard includeWeekday else { return "\(month) 月 \(day) 日" }
    let weekday = calendar.component(.weekday, from: date)
    return "\(month) 月 \(day) 日 周\(calendarWeekdays[weekday - 1])"
}

func seasonYearLabel(_ season: Season) -> String {
    let endYear = String(format: "%02d", (season.leagueCalendar.startYear + 1) % 100)
    return "\(season.leagueCalendar.startYear)–\(endYear)"
}

func seasonDateLabel(day: Int, in season: Season, includeWeekday: Bool = true) -> String {
    seasonDateLabel(season.leagueCalendar.date(of: day), includeWeekday: includeWeekday)
}

func seasonShortDateLabel(day: Int, in season: Season) -> String {
    let components = utcCalendar().dateComponents([.month, .day], from: season.leagueCalendar.date(of: day))
    return "\(components.month ?? 1)/\(components.day ?? 1)"
}

private func monthStart(day: Int, in season: Season) -> Date {
    monthStart(season.leagueCalendar.date(of: day))
}

struct MonthGrid: View {
    enum Mode: Equatable {
        case picker
        case viewOnly
    }

    let season: Season
    let teamID: Int
    let mode: Mode
    @Binding var displayedMonth: Date
    @Binding var selectedDay: Int
    var targetDay: Int?

    private var lastSelectableDay: Int {
        if mode != .picker { return season.lastDay }
        return season.phase == .freeAgency ? season.yearLastDay : season.leagueCalendar.freeAgencyDay
    }

    private var months: [Date] {
        let calendar = utcCalendar()
        let firstMonth = monthStart(day: 0, in: season)
        let lastMonth = monthStart(day: lastSelectableDay, in: season)
        var month = firstMonth
        var result: [Date] = []
        while month <= lastMonth {
            result.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return result
    }

    private var monthIndex: Int {
        months.firstIndex(of: monthStart(displayedMonth)) ?? 0
    }

    private var days: [Int?] {
        let calendar = utcCalendar()
        let start = monthStart(displayedMonth)
        let weekday = calendar.component(.weekday, from: start)
        let offset = (weekday + 5) % 7
        let dayCount = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        var result = Array<Int?>(repeating: nil, count: offset)
        for dayOfMonth in 1...dayCount {
            guard let date = calendar.date(byAdding: .day, value: dayOfMonth - 1, to: start) else { continue }
            result.append(season.leagueCalendar.day(of: date))
        }
        while result.count.isMultiple(of: 7) == false {
            result.append(nil)
        }
        return result
    }

    var body: some View {
        VStack(spacing: 5) {
            monthHeader
            weekdayHeader
            dayCells
            legend
        }
    }

    private var monthHeader: some View {
        let calendar = utcCalendar()
        let components = calendar.dateComponents([.year, .month], from: displayedMonth)
        return HStack {
            Button {
                displayedMonth = months[max(0, monthIndex - 1)]
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 32, height: 34)
            }
            .disabled(monthIndex == 0)
            Spacer()
            Text("\(String(components.year ?? 2026)) 年 \(String(components.month ?? 10)) 月")
                .font(.system(size: 17, weight: .bold))
            Spacer()
            Button {
                displayedMonth = months[min(months.count - 1, monthIndex + 1)]
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 32, height: 34)
            }
            .disabled(monthIndex >= months.count - 1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.mint)
        .padding(.horizontal, 10)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 4) {
            ForEach(Array(["一", "二", "三", "四", "五", "六", "日"].enumerated()), id: \.offset) { _, weekday in
                Text(weekday)
                    .frame(maxWidth: .infinity)
            }
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 16)
        .padding(.bottom, 1)
    }

    private var dayCells: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(days.indices, id: \.self) { index in
                if let day = days[index] {
                    if (0...lastSelectableDay).contains(day) {
                        dayCell(day)
                    } else {
                        disabledDateCell(day)
                    }
                } else {
                    Color.clear.frame(height: 62)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(color: Theme.active, title: "主场")
            legendItem(color: Theme.warm, title: "客场")
            if mode == .picker {
                legendOutline(color: Theme.ink, title: "今天")
                legendItem(color: Theme.mint, title: "模拟到")
            } else {
                Text("绿色比分 胜").foregroundStyle(Theme.win)
                Text("红色比分 负").foregroundStyle(Theme.loss)
            }
        }
        .font(.system(size: 10))
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 16)
        .padding(.top, 3)
    }

    private func disabledDateCell(_ day: Int) -> some View {
        let dateNumber = utcCalendar().component(.day, from: season.leagueCalendar.date(of: day))
        return VStack {
            HStack {
                Text(String(dateNumber))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted.opacity(0.28))
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .accessibilityHidden(true)
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 9, height: 9)
            Text(title)
        }
    }

    private func legendOutline(color: Color, title: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(color, lineWidth: 1.5).frame(width: 9, height: 9)
            Text(title)
        }
    }

    private func dayCell(_ day: Int) -> some View {
        let isInSeason = (0...lastSelectableDay).contains(day)
        let isToday = day == min(season.day, lastSelectableDay)
        let isSelected = day == selectedDay
        let selectionEnd = targetDay ?? selectedDay
        let isInTargetRange = mode == .picker && (season.day...selectionEnd).contains(day)
        let isTarget = mode == .picker && isSelected
        let fixture = userFixture(on: day)
        let result = fixture.flatMap { fixture in
            season.results.first { $0.id == fixture.id }
                ?? season.postseasonResults.first { $0.id == fixture.id }
        }
        let event = eventLabel(for: day)
        let isDeadline = day == season.leagueCalendar.tradeDeadlineDay
        let isBreak = season.leagueCalendar.allStarBreak.contains(day)
        let isHome = fixture?.homeID == teamID
        let isDisabled = !isInSeason || (mode == .picker && day < season.day)
        let fill = cellFill(isTarget: isTarget, isInTargetRange: isInTargetRange, isBreak: isBreak)
        let dateNumber = utcCalendar().component(.day, from: season.leagueCalendar.date(of: day))
        let title = fixture.flatMap { season.team($0.opponent(of: teamID))?.name } ?? event ?? "—"
        let score = result.map { gameScore($0, userTeamID: teamID) }
        let isWin = result?.winnerID == teamID

        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 1) {
                cellHeader(dateNumber: dateNumber, fixture: fixture, isHome: isHome, isTarget: isTarget)
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: event == nil ? 12 : 10, weight: event == nil ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(cellTitleColor(isTarget: isTarget, isBreak: isBreak,
                                                    hasFixture: fixture != nil, event: event))
                    .frame(maxWidth: .infinity)
                cellFooter(score: score, isWin: isWin, isTarget: isTarget, event: event,
                           isDeadline: isDeadline, hasFixture: fixture != nil)
            }
            .padding(.horizontal, 3)
            .padding(.top, 3)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(fill, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(cellBorder(isToday: isToday, isSelected: isSelected,
                                             isDeadline: isDeadline, isInTargetRange: isInTargetRange),
                                  lineWidth: isToday || isSelected ? 1.5 : 1)
            }
            .overlay {
                if isDeadline && isSelected {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1)
                        .padding(3)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isInSeason ? (day < season.day && mode == .picker ? 0.4 : 1) : 0.28)
        .accessibilityLabel(accessibilityLabel(day: day, title: title, score: score))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func cellHeader(dateNumber: Int, fixture: Fixture?, isHome: Bool, isTarget: Bool) -> some View {
        HStack(spacing: 2) {
            Text("\(dateNumber)")
                .font(.system(size: 10, weight: isTarget ? .bold : .regular))
                .foregroundStyle(isTarget ? Theme.onAccent : Theme.muted)
            Spacer(minLength: 0)
            if fixture != nil {
                Text(isHome ? "主" : "客")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isHome ? Theme.mint : Theme.gold)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .background(isHome ? Theme.active : Theme.warm, in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    @ViewBuilder
    private func cellFooter(score: String?, isWin: Bool, isTarget: Bool, event: String?,
                            isDeadline: Bool, hasFixture: Bool) -> some View {
        if isTarget {
            Text("目标")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity)
        } else if let score {
            Text(score)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isWin ? Theme.win : Theme.loss)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        } else if let event, hasFixture, event == "交易截止" || event == "常规赛末" {
            Text(isDeadline ? "交易截止" : event)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(isDeadline ? Theme.gold : Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        } else {
            Color.clear.frame(height: 10)
        }
    }

    private func cellFill(isTarget: Bool, isInTargetRange: Bool, isBreak: Bool) -> Color {
        if isTarget { return Theme.mint }
        if isInTargetRange {
            return Theme.green
        }
        if isBreak {
            return Theme.warm
        }
        return Theme.panel
    }

    private func cellBorder(isToday: Bool, isSelected: Bool, isDeadline: Bool, isInTargetRange: Bool) -> Color {
        if isToday { return Theme.ink }
        if isSelected { return Theme.accentBorder }
        if isDeadline { return Theme.gold.opacity(0.75) }
        if isInTargetRange { return Theme.accentBorder }
        return Theme.line
    }

    private func cellTitleColor(isTarget: Bool, isBreak: Bool, hasFixture: Bool, event: String?) -> Color {
        if isTarget { return Theme.onAccent }
        if !hasFixture && (isBreak || event == "交易截止") { return Theme.gold }
        return hasFixture ? Theme.ink : Theme.muted.opacity(0.75)
    }

    private func userFixture(on day: Int) -> Fixture? {
        guard (0...lastSelectableDay).contains(day) else { return nil }
        if day <= season.lastDay, day < season.calendar.count {
            return season.calendar[day].first { $0.includes(teamID) }
        }
        return season.postseasonSchedule(on: day).first { $0.fixture.includes(teamID) }?.fixture
    }

    private func eventLabel(for day: Int) -> String? {
        let league = season.leagueCalendar
        if day > season.lastDay, let keyDate = season.keyDates.first(where: { $0.day == day }) {
            return keyDate.title
        }
        if day == league.risingStarsDay { return "新秀赛" }
        if day == league.allStarGameDay { return "全明星赛" }
        if league.allStarBreak.contains(day) {
            return day == league.allStarGameDay - 1 ? "全明星" : "休赛"
        }
        if day == league.thanksgivingDay { return "感恩节" }
        if day == league.christmasEveDay { return "平安夜" }
        if day == league.tradeDeadlineDay { return "交易截止" }
        if day == league.regularSeasonLastDay { return "常规赛末" }
        return nil
    }

    private func gameScore(_ result: GameResult, userTeamID: Int) -> String {
        let userScore = result.home.teamID == userTeamID ? result.home.points : result.away.points
        let opponentScore = result.home.teamID == userTeamID ? result.away.points : result.home.points
        return "\(userScore)-\(opponentScore)"
    }

    private func accessibilityLabel(day: Int, title: String, score: String?) -> String {
        let date = seasonDateLabel(day: day, in: season)
        if let score { return "\(date)，\(title)，\(score)" }
        return "\(date)，\(title)"
    }
}

struct AdvancePickerSheet: View {
    let season: Season
    let teamID: Int
    let onStart: (Int, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("stopOnUserInjury") private var stopOnUserInjury = true
    @AppStorage("stopOnTradeOffer") private var stopOnTradeOffer = true
    @AppStorage("forceTrade") private var forceTrade = false
    @State private var selectedDay: Int
    @State private var displayedMonth: Date

    init(season: Season, teamID: Int, onStart: @escaping (Int, String) -> Void) {
        self.season = season
        self.teamID = teamID
        self.onStart = onStart
        let maximumSelectableDay = season.phase == .freeAgency ? season.yearLastDay : season.leagueCalendar.freeAgencyDay
        let initialDay = season.nextMilestone?.day
            ?? season.keyDates.first(where: {
                $0.day >= season.day && $0.day <= maximumSelectableDay
            })?.day
            ?? min(season.day, maximumSelectableDay)
        _selectedDay = State(initialValue: initialDay)
        _displayedMonth = State(initialValue: monthStart(day: initialDay, in: season))
    }

    private var maximumSelectableDay: Int {
        season.phase == .freeAgency ? season.yearLastDay : season.leagueCalendar.freeAgencyDay
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 8) {
                        milestoneChips
                        if season.day > season.lastDay || season.day >= season.leagueCalendar.renewalsDay {
                            postseasonDateChips
                        }
                        MonthGrid(season: season, teamID: teamID, mode: .picker,
                                  displayedMonth: $displayedMonth, selectedDay: $selectedDay,
                                  targetDay: selectedDay)
                            .padding(.top, 2)
                    }
                    .padding(.top, 8)
                }
                bottomPanel
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text("模拟到哪一天").font(.system(size: 17, weight: .bold))
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var milestoneChips: some View {
        HStack(spacing: 6) {
            ForEach(season.milestones) { milestone in
                let isSelected = milestone.day == selectedDay
                let isPast = milestone.day < season.day
                Button {
                    selectedDay = milestone.day
                    displayedMonth = monthStart(day: milestone.day, in: season)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(milestone.title)
                            .font(.system(size: 12, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("\(seasonShortDateLabel(day: milestone.day, in: season)) 周\(weekdayName(for: season.leagueCalendar.date(of: milestone.day)))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(.horizontal, 7)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 11))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11)
                            .strokeBorder(isSelected ? Theme.gold.opacity(0.65) : Theme.line)
                    }
                    .foregroundStyle(isSelected ? Theme.gold : Theme.ink)
                }
                .buttonStyle(.plain)
                .disabled(isPast)
                .opacity(isPast ? 0.42 : 1)
            }
        }
        .padding(.horizontal, 16)
    }

    private var postseasonDateChips: some View {
        let dates = season.keyDates.filter {
            $0.day >= season.day && $0.day <= maximumSelectableDay
        }
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(dates) { keyDate in
                    let isSelected = keyDate.day == selectedDay
                    Button {
                        selectedDay = keyDate.day
                        displayedMonth = monthStart(day: keyDate.day, in: season)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(keyDate.title)
                                .font(.system(size: 11, weight: .bold))
                                .lineLimit(1)
                            Text(seasonShortDateLabel(day: keyDate.day, in: season))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(minWidth: 82, minHeight: 46, alignment: .leading)
                        .padding(.horizontal, 7)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isSelected ? Theme.accentBorder : Theme.line)
                        }
                        .foregroundStyle(isSelected ? Theme.mint : Theme.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("模拟到 \(seasonDateLabel(day: selectedDay, in: season))")
                .font(.system(size: 18, weight: .bold))
            Text(selectionDetails)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Divider().overlay(Theme.line)
            Toggle(isOn: $stopOnUserInjury) {
                toggleLabel(title: "我方球员受伤时停下", detail: "停在受伤当天")
            }
            .tint(Theme.mint)
            Toggle(isOn: $stopOnTradeOffer) {
                toggleLabel(title: "收到交易报价时停下", detail: "电脑球队主动报价 M4 起生效")
            }
            .tint(Theme.mint)
            Toggle(isOn: $forceTrade) {
                toggleLabel(title: "强制交易", detail: "无视对方意愿直接成交，仍需满足薪金和人数规则")
            }
            .tint(Theme.mint)
            Button {
                dismiss()
                onStart(selectedDay, "自选日期")
            } label: {
                Text("开始模拟")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .disabled(selectedDay > maximumSelectableDay || season.phase == .complete)
            .opacity(selectedDay > maximumSelectableDay || season.phase == .complete ? 0.45 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 11)
        .padding(.bottom, 10)
        .background(Theme.sub)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private var selectionDetails: String {
        guard selectedDay >= season.day else { return "共 0 天 · 我方 0 场" }
        let days = selectedDay - season.day + 1
        let endDay = min(selectedDay, maximumSelectableDay)
        let fixtures = (season.day...endDay).flatMap { day in
            day <= season.lastDay
                ? season.calendar[day]
                : season.postseasonSchedule(on: day).map(\.fixture)
        }.filter { $0.includes(teamID) }
        let home = fixtures.filter { $0.homeID == teamID }.count
        let away = fixtures.count - home
        let milestones = season.keyDates.filter { $0.day >= season.day && $0.day < selectedDay }
        let route = milestones.isEmpty ? "" : " · 途经" + milestones.map(\.title).joined(separator: "、")
        return "共 \(days) 天 · 我方 \(fixtures.count) 场（\(home) 主 \(away) 客）\(route)"
    }

    private func toggleLabel(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
            Text(detail).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 3)
    }
}

struct SeasonCalendarSheet: View {
    let season: Season
    let teamID: Int
    @Environment(\.dismiss) private var dismiss
    @State private var selectedDay: Int
    @State private var displayedMonth: Date
    @State private var shownResult: GameResult?

    init(season: Season, teamID: Int) {
        self.season = season
        self.teamID = teamID
        let today = min(season.day, season.lastDay)
        _selectedDay = State(initialValue: today)
        _displayedMonth = State(initialValue: monthStart(day: today, in: season))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    MonthGrid(season: season, teamID: teamID, mode: .viewOnly,
                              displayedMonth: $displayedMonth, selectedDay: $selectedDay)
                    selectedDayDetails
                    Text("点比分看技术统计 · 要模拟请用首页「模拟到…」")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 4)
                }
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text("赛季日历").font(.system(size: 17, weight: .bold))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("回到今天") {
                        selectedDay = min(season.day, season.lastDay)
                        displayedMonth = monthStart(day: selectedDay, in: season)
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(item: $shownResult) { result in
            if let team = season.team(teamID) {
                ResultSheet(result: result, season: season, team: team)
            }
        }
    }

    private var selectedDayDetails: some View {
        let fixtures = selectedDay <= season.lastDay
            ? season.calendar[selectedDay]
            : season.postseasonSchedule(on: selectedDay).map(\.fixture)
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(seasonDateLabel(day: selectedDay, in: season))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(fixtures.isEmpty ? "当天没有比赛" : "全联盟 \(fixtures.count) 场")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            if fixtures.isEmpty {
                Text("当天没有比赛")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .deskCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(fixtures) { fixture in
                        let result = season.results.first { $0.id == fixture.id }
                        let isUserGame = fixture.includes(teamID)
                        if let result {
                            Button {
                                shownResult = result
                            } label: {
                                gameRow(fixture, result: result, isUserGame: isUserGame)
                            }
                            .buttonStyle(.plain)
                        } else {
                            gameRow(fixture, result: nil, isUserGame: isUserGame)
                        }
                        if fixture.id != fixtures.last?.id {
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .padding(.horizontal, 11)
                .deskCard()
            }
        }
        .padding(.horizontal, 16)
    }

    private func gameRow(_ fixture: Fixture, result: GameResult?, isUserGame: Bool) -> some View {
        let home = season.team(fixture.homeID)?.name ?? ""
        let away = season.team(fixture.awayID)?.name ?? ""
        let score = result.map { "\($0.home.points) : \($0.away.points)" } ?? "未开始"
        return HStack(spacing: 4) {
            Text(home).frame(maxWidth: .infinity, alignment: .trailing)
            Text(score)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(result.map { $0.winnerID == season.userTeamID ? Theme.win : Theme.loss }
                    ?? (isUserGame ? Theme.mint : Theme.ink))
                .frame(width: 82)
            Text(away).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(isUserGame ? Theme.mint : Theme.ink)
        .padding(.horizontal, 7)
        .frame(minHeight: 37)
        .background(isUserGame ? Theme.active : .clear, in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
    }
}

struct AdvanceSummarySheet: View {
    let summary: AdvanceSummary
    let season: Season
    let team: Team
    @ObservedObject var game: GameController
    @Environment(\.dismiss) private var dismiss
    @State private var shownResult: GameResult?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.recent.isEmpty ? "推进暂停" : "模拟完成")
                        .font(.system(size: 20, weight: .bold))
                    Text("\(seasonDateLabel(summary.startDate, includeWeekday: false)) → \(seasonDateLabel(summary.endDate, includeWeekday: false)) · \(summary.days) 天")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                if let injury = summary.stopInjury {
                    stopNote("⚠ \(playerName(injury.playerID))受伤，在 \(seasonDateLabel(injury.date, includeWeekday: false)) 停下")
                } else if summary.cancelled {
                    stopNote("已取消，在 \(seasonDateLabel(summary.endDate, includeWeekday: false)) 停下")
                }
                if let offer = summary.stopTradeOffer {
                    let partnerName = season.team(offer.teamID)?.name ?? "对方球队"
                    VStack(alignment: .leading, spacing: 7) {
                        stopNote("\(partnerName) 向你报价")
                        Button {
                            game.desk = .trade
                            game.summary = nil
                            dismiss()
                        } label: {
                            summaryButton("查看报价", primary: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !summary.recent.isEmpty { summaryStats }
                if !summary.injuries.isEmpty {
                    injurySection
                }
                if !summary.recent.isEmpty {
                    recentSection
                }
                HStack(spacing: 10) {
                    Button {
                        game.desk = .team
                        game.teamSection = .lineup
                        game.summary = nil
                        dismiss()
                    } label: {
                        summaryButton("去调整阵容", primary: false)
                    }
                    Button {
                        game.summary = nil
                        dismiss()
                    } label: {
                        summaryButton("完成", primary: true)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Theme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(item: $shownResult) { result in
            ResultSheet(result: result, season: season, team: team)
        }
    }

    private var summaryStats: some View {
        HStack(spacing: 8) {
            statTile(title: "本段战绩", value: "\(summary.wins) 胜 \(summary.losses) 负")
            VStack(alignment: .leading, spacing: 3) {
                Text(team.conference == .east ? "东部排名" : "西部排名")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("第 \(summary.rankAfter)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    if summary.rankBefore != summary.rankAfter {
                        let improved = summary.rankAfter < summary.rankBefore
                        Text("\(improved ? "↑" : "↓")\(abs(summary.rankBefore - summary.rankAfter))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(improved ? Theme.win : Theme.loss)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .padding(.horizontal, 12)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
        }
    }

    private var injurySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("我方伤病")
            VStack(spacing: 0) {
                ForEach(summary.injuries.indices, id: \.self) { index in
                    let injury = summary.injuries[index]
                    let player = season.players.first { $0.id == injury.playerID }
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(player?.name ?? "未知球员")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text("\(seasonDateLabel(injury.date, includeWeekday: false))受伤")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        if let days = player?.injuryState, days > 0 {
                            Text("伤停 \(days) 天")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.gold)
                        } else {
                            Badge(title: "已复出", tone: .win)
                        }
                    }
                    .frame(minHeight: 52)
                    if index < summary.injuries.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .padding(.horizontal, 13)
            .deskCard()
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("最近比赛")
            VStack(spacing: 0) {
                ForEach(Array(summary.recent.enumerated()), id: \.element.id) { index, result in
                    Button {
                        shownResult = result
                    } label: {
                        recentRow(result)
                    }
                    .buttonStyle(.plain)
                    if index < summary.recent.count - 1 {
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .padding(.horizontal, 13)
            .deskCard()
        }
    }

    private func recentRow(_ result: GameResult) -> some View {
        let isHome = result.fixture.homeID == team.id
        let opponent = season.team(result.fixture.opponent(of: team.id))?.name ?? ""
        let userScore = isHome ? result.home.points : result.away.points
        let opponentScore = isHome ? result.away.points : result.home.points
        let isWin = result.winnerID == team.id
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(seasonDateLabel(result.fixture.date, includeWeekday: false)) \(isHome ? "vs" : "@") \(opponent)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(isHome ? "主场" : "客场")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text("\(userScore) : \(opponentScore) \(isWin ? "胜" : "负") ›")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isWin ? Theme.win : Theme.loss)
        }
        .frame(minHeight: 52)
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.win)
        }
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .padding(.horizontal, 12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line) }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
    }

    private func stopNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Theme.warm, in: RoundedRectangle(cornerRadius: 12))
    }

    private func summaryButton(_ title: String, primary: Bool) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(primary ? Theme.onAccent : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(primary ? Theme.mint : Theme.panel, in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                if !primary {
                    RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line)
                }
            }
    }

    private func playerName(_ id: Int) -> String {
        season.players.first { $0.id == id }?.name ?? "我方球员"
    }
}

private func weekdayName(for date: Date) -> String {
    let weekday = utcCalendar().component(.weekday, from: date)
    return calendarWeekdays[weekday - 1]
}
