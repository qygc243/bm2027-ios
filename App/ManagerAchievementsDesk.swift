import BMCore
import SwiftUI

struct ManagerAchievementsDesk: View {
    let career: ManagerCareer
    @State private var incompleteOnly = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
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
                Picker("显示范围", selection: $incompleteOnly) {
                    Text("全部成就").tag(false)
                    Text("未达成").tag(true)
                }.pickerStyle(.segmented)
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
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("经理成就")
    }

    private func stat(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(value)").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink)
            Text(label).font(.caption).foregroundStyle(Theme.muted)
        }.frame(maxWidth: .infinity)
    }
}
