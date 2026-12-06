import SwiftUI

struct TeamComparisonRowData {
    let title: String
    let leftMain: String
    let leftNote: String?
    let rightMain: String
    let rightNote: String?
    let leftValue: Double?
    let rightValue: Double?
    var lowerIsBetter = false
}

struct TeamComparisonRow: View {
    let row: TeamComparisonRowData
    let leftColor: Color
    let rightColor: Color

    private var leftIsBetter: Bool {
        guard let left = row.leftValue, let right = row.rightValue else { return false }
        return row.lowerIsBetter ? left < right : left > right
    }

    private var rightIsBetter: Bool {
        guard let left = row.leftValue, let right = row.rightValue else { return false }
        return row.lowerIsBetter ? right < left : right > left
    }

    private var leftIsWorse: Bool { rightIsBetter }
    private var rightIsWorse: Bool { leftIsBetter }

    var body: some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(row.leftMain)
                        .font(.system(size: 14, weight: leftIsBetter ? .heavy : (leftIsWorse ? .medium : .semibold)))
                        .monospacedDigit()
                        .foregroundStyle(leftIsBetter ? leftColor : (leftIsWorse ? Theme.muted : Theme.ink))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if let note = row.leftNote {
                        Text(note)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(row.title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 64)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let note = row.rightNote {
                        Text(note)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    Text(row.rightMain)
                        .font(.system(size: 14, weight: rightIsBetter ? .heavy : (rightIsWorse ? .medium : .semibold)))
                        .monospacedDigit()
                        .foregroundStyle(rightIsBetter ? rightColor : (rightIsWorse ? Theme.muted : Theme.ink))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            GeometryReader { proxy in
                let width = max(0, proxy.size.width - 3)
                let left = max(0, row.leftValue ?? 0)
                let right = max(0, row.rightValue ?? 0)
                let total = left + right
                let leftWidth = total == 0 ? width / 2 : width * left / total
                HStack(spacing: 3) {
                    Capsule().fill(leftColor.opacity(leftIsWorse ? 0.28 : 1)).frame(width: leftWidth)
                    Capsule().fill(rightColor.opacity(rightIsWorse ? 0.28 : 1)).frame(width: width - leftWidth)
                }
            }
            .frame(height: 4)
        }
        .padding(.top, 8)
        .padding(.bottom, 11)
    }
}
