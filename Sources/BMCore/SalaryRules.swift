import Foundation

public enum SalaryRules {
    public static let baseCap = 140_588_000
    public static let minSalary = 1_500_000
    public static let minContractExceptionLimit = 2_548_576
    public static let hardCapRatio = 1.6
    public static let midLevelExceptionRatio = 0.10
    public static let rosterMin = 13
    public static let rosterMax = 18
    public static let tradeOverCapRatio = 1.10

    public static func renewalCeiling(cap: Int) -> Int {
        cap + cap / 3
    }

    public static func hardCap(for cap: Int) -> Int {
        Int((Double(cap) * hardCapRatio / 1_000).rounded()) * 1_000
    }

    public static func midLevelException(for cap: Int) -> Int {
        Int((Double(cap) * midLevelExceptionRatio / 1_000).rounded()) * 1_000
    }

    public static func scaled(_ amount: Int, index: Double) -> Int {
        Int((Double(amount) * index / 1_000).rounded()) * 1_000
    }
}
