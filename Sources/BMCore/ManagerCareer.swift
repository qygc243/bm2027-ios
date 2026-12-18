import Foundation

public struct ManagerAchievement: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let target: Int
    public let progress: Int
    public let unlockedYear: Int?
}

public struct ManagerCareer: Sendable {
    public struct Highlights: Identifiable, Sendable {
        public let id: Int
        public let games: [ClassicGame]
    }

    public let highlights: [Highlights]
    public let wins: Int
    public let losses: Int
    public let titles: Int
    public let achievements: [ManagerAchievement]
    public var unlocked: Int { achievements.filter { $0.unlockedYear != nil }.count }

    private struct Entry {
        let year: Int
        let teamID: Int
        let wins: Int
        let losses: Int
        let title: Bool
        let awards: SeasonAwards?
        var total = 0
        var streak = 0
        var improvement = 0
    }

    public init(season: Season, archives: [SeasonArchive]) {
        let year = season.leagueCalendar.startYear
        let past = archives.filter { $0.startYear < year }.sorted { $0.startYear < $1.startYear }
        let current = Highlights(id: year, games: season.classicGames)
        highlights = ([current] + past.reversed().compactMap { archive in
            archive.classicGames.map { Highlights(id: archive.startYear, games: $0) }
        }).filter { !$0.games.isEmpty }
        var entries = past.map { archive in
            let id = archive.userTeamID
            let record = archive.records.first { $0.teamID == id }
            return Entry(year: archive.startYear, teamID: id, wins: record?.wins ?? 0,
                         losses: record?.losses ?? 0, title: archive.champion == id, awards: archive.awards)
        }
        let user = season.userTeamID
        let record = season.records[user]
        entries.append(Entry(year: year, teamID: user, wins: record?.wins ?? 0, losses: record?.losses ?? 0,
                             title: season.postseason?.championID == user, awards: season.awards))
        var total = 0
        for i in entries.indices {
            total += entries[i].wins
            entries[i].total = total
            entries[i].streak = entries[i].title ? 1 : 0
            guard i > 0 else { continue }
            let last = entries[i - 1]
            guard last.year + 1 == entries[i].year, last.teamID == entries[i].teamID else { continue }
            if entries[i].title { entries[i].streak += last.streak }
            entries[i].improvement = max(0, entries[i].wins - last.wins)
        }
        wins = total
        losses = entries.reduce(0) { $0 + $1.losses }
        titles = entries.filter(\.title).count

        func goal(_ id: String, _ title: String, _ detail: String, _ target: Int,
                  _ progress: (Entry) -> Int) -> ManagerAchievement {
            let first = entries.first { progress($0) >= target }
            return ManagerAchievement(id: id, title: title, detail: detail, target: target,
                                      progress: min(target, entries.map(progress).max() ?? 0),
                                      unlockedYear: first?.year)
        }
        achievements = [
            goal("first", "开门红", "赢下首场常规赛胜利", 1, \.total),
            goal("winning", "胜多负少", "单季常规赛至少 42 胜", 42, \.wins),
            goal("elite", "争冠之师", "单季常规赛至少 60 胜", 60, \.wins),
            goal("legend", "改写历史", "单季常规赛超越 73 胜", 74, \.wins),
            goal("turnaround", "逆风翻盘", "同队比上赛季多赢 15 场", 15, \.improvement),
            goal("rookie", "慧眼识珠", "队内球员当选最佳新秀", 1) { $0.awards?.rookie?.teamID == $0.teamID ? 1 : 0 },
            goal("defense", "禁飞区", "队内球员当选最佳防守球员", 1) { $0.awards?.defense?.teamID == $0.teamID ? 1 : 0 },
            goal("mvp", "联盟门面", "队内球员当选常规赛 MVP", 1) { $0.awards?.mvp?.teamID == $0.teamID ? 1 : 0 },
            goal("title", "登顶", "赢得总冠军", 1, \.streak),
            goal("repeat", "卫冕成功", "同一球队连续两季夺冠", 2, \.streak),
            goal("dynasty", "建立王朝", "同一球队连续三季夺冠", 3, \.streak),
            goal("career", "千胜经理", "本档累计赢下 1,000 场常规赛", 1000, \.total)
        ]
    }
}
