import BMCore
import SwiftUI

struct ManagerAchievementsDesk: View {
    let career: ManagerCareer
    private enum Scope { case all, incomplete, highlights }
    @State private var scope = Scope.all

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                Picker("显示范围", selection: $scope) {
                    Text("全部成就").tag(Scope.all)
                    Text("未达成").tag(Scope.incomplete)
                    Text("经典战役").tag(Scope.highlights)
                }.pickerStyle(.segmented)
                if scope == .highlights {
                    highlights
                } else {
                    achievements
                }
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("经理成就")
    }

    @ViewBuilder private var highlights: some View {
        if career.highlights.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "basketball.fill").font(.largeTitle).foregroundStyle(Theme.mint)
                Text("还没有经典战役").font(.headline)
                Text("打完比赛后，这里会记录本队的单场得分王、最大逆转和最后两分钟的反超胜利。")
                    .font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            }.padding(24).frame(maxWidth: .infinity).deskCard()
        }
        ForEach(career.highlights) { year in
            Text("\(String(year.id))–\(String(format: "%02d", (year.id + 1) % 100)) 赛季")
                .font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
            ForEach(year.games) { ClassicGameCard(game: $0) }
        }
        Text("统计本档常规赛、附加赛和季后赛。最晚反超只计末节或最后一次加时的最后两分钟内，从落后反超且领先到终场的比赛。旧版未保存的往季战报无法补录。")
            .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var achievements: some View {
        let incompleteOnly = scope == .incomplete
        return VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("生涯荣誉", systemImage: "trophy.fill").foregroundStyle(Theme.gold)
                    Spacer()
                    Text("已达成 \(career.unlocked) / \(career.achievements.count)").foregroundStyle(Theme.mint)
                }.font(.headline)
                ProgressView(value: Double(career.unlocked), total: Double(career.achievements.count)).tint(Theme.mint)
                HStack {
                    stat("常规赛胜场", career.wins)
                    stat("常规赛负场", career.losses)
                    stat("总冠军", career.titles)
                }
                Text("仅统计本档，往季按赛季归档时执教的球队计算。")
                    .font(.caption).foregroundStyle(Theme.muted)
            }.padding(16).deskCard()
            if incompleteOnly && career.unlocked == career.achievements.count {
                Text("全部挑战已完成").foregroundStyle(Theme.gold).padding()
            }
            ForEach(career.achievements.filter { !incompleteOnly || $0.unlockedYear == nil }) { goal in
                HStack(spacing: 12) {
                    let won = goal.unlockedYear != nil
                    Image(systemName: won ? "medal.fill" : "scope")
                        .foregroundStyle(won ? Theme.gold : Theme.mint)
                        .frame(width: 42, height: 42)
                        .background(won ? Theme.warm : Theme.active, in: Circle())
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(goal.title).font(.headline).foregroundStyle(Theme.ink)
                            Spacer()
                            if let year = goal.unlockedYear {
                                Text("\(String(year))–\(String(format: "%02d", (year + 1) % 100)) 达成")
                                    .font(.caption.bold()).foregroundStyle(Theme.gold)
                            } else {
                                Text("\(goal.progress) / \(goal.target)").font(.caption.bold()).foregroundStyle(Theme.mint)
                            }
                        }
                        Text(goal.detail).font(.caption).foregroundStyle(Theme.muted)
                        if !won && goal.target > 1 {
                            ProgressView(value: Double(goal.progress), total: Double(goal.target)).tint(Theme.mint)
                        }
                    }
                }.padding(14).deskCard()
            }
        }
    }

    private func stat(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(value)").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink)
            Text(label).font(.caption).foregroundStyle(Theme.muted)
        }.frame(maxWidth: .infinity)
    }
}

private struct ClassicGameCard: View {
    let game: ClassicGame
    @State private var expanded = false

    private var badge: (title: String, value: String) {
        switch game.category {
        case .comeback: return ("最大逆转", "逆转 \(game.value) 分")
        case .lateLead: return ("最晚反超", game.value == 0 ? "压哨" : "剩 \(game.value) 秒")
        case .scoring: return ("单场得分", "\(game.value) 分")
        }
    }

    var body: some View {
        let accent = game.category == .lateLead ? Theme.gold : Theme.mint
        Button { expanded.toggle() } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(badge.title).foregroundStyle(accent)
                    Spacer()
                    Text(badge.value)
                }.font(.subheadline.bold())
                HStack(spacing: 10) {
                    Text(game.team).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(game.points) : \(game.allowed)").font(.system(size: 21, weight: .heavy, design: .rounded))
                        .monospacedDigit().layoutPriority(1)
                    Text(game.opponent).frame(maxWidth: .infinity, alignment: .trailing)
                }.font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                Text(game.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("\(fixtureDate(game.date)) · \(game.stage)")
                    Spacer()
                    Label("分节比分", systemImage: expanded ? "chevron.up" : "chevron.down")
                }.font(.caption).foregroundStyle(Theme.muted)
                if expanded {
                    Divider()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: 8) {
                        ForEach(0..<min(game.ownPeriods.count, game.opponentPeriods.count), id: \.self) { i in
                            VStack(spacing: 4) {
                                Text(i < 4 ? "Q\(i + 1)" : "OT\(i - 3)").foregroundStyle(Theme.muted)
                                Text("\(game.ownPeriods[i])–\(game.opponentPeriods[i])")
                                    .foregroundStyle(game.ownPeriods[i] > game.opponentPeriods[i] ? accent : Theme.ink)
                            }.font(.caption.bold()).monospacedDigit()
                        }
                    }
                }
            }.foregroundStyle(Theme.ink).padding(14).deskCard().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("classic-\(game.category.rawValue)")
        .accessibilityValue(expanded ? "已展开" : "已收起")
    }
}
