import XCTest
@testable import BMCore

final class TeamColorsTests: XCTestCase {
    func testAdjustedPaletteMatchesExpectedColors() {
        let expected: [String: (dark: String, light: String)] = [
            "MINT": ("ADF4C3", "107B31"),
            "ATL": ("F47789", "D7001F"),
            "BOS": ("41B435", "2C7924"),
            "BKN": ("90A0B2", "3C4856"),
            "CHA": ("10ACC7", "007488"),
            "CHI": ("F4797A", "D60507"),
            "CLE": ("E38286", "6C181C"),
            "DAL": ("8799EF", "1D3FDF"),
            "DEN": ("64A1E8", "113E74"),
            "DET": ("F4768F", "D4082F"),
            "GSW": ("709CF3", "0039AC"),
            "HOU": ("F47774", "930C09"),
            "IND": ("8B98F6", "001085"),
            "LAC": ("8F9FB0", "5A6C80"),
            "LAL": ("BE86EA", "601A97"),
            "MEM": ("819ED1", "4169B0"),
            "MIA": ("F4749F", "D40047"),
            "MIL": ("51B160", "295C31"),
            "MIN": ("2EA6EA", "0F6596"),
            "NOP": ("9694F6", "0C0A91"),
            "NYK": ("F07D45", "BE4002"),
            "OKC": ("5CA1E9", "1A6ABE"),
            "ORL": ("9495F6", "4C4EFE"),
            "PHI": ("2AA6EE", "076EAB"),
            "PHX": ("F07E47", "B7450E"),
            "POR": ("F4778B", "850015"),
            "SAC": ("B88BDB", "8E47C6"),
            "SAS": ("42A7DB", "15506F"),
            "TOR": ("F47498", "B80034"),
            "UTA": ("5AAF70", "387347"),
            "WAS": ("939EB7", "5D6A8A")
        ]

        XCTAssertEqual(expected.count, 31)
        for (code, colors) in expected {
            assertColor(TeamColors.adjusted(for: code, mode: .dark), matches: colors.dark, code: code, mode: "dark")
            assertColor(TeamColors.adjusted(for: code, mode: .light), matches: colors.light, code: code, mode: "light")
        }
    }

    func testUnknownTeamFallsBackToMint() {
        XCTAssertEqual(TeamColors.originalHex(for: "???"), "ADF4C3")
        XCTAssertEqual(TeamColors.adjustedHex(for: "???", mode: .dark), "ADF4C3")
        XCTAssertEqual(TeamColors.adjustedHex(for: "???", mode: .light), "107B31")
    }

    func testAdjustedTeamColorsIdentifyClosePairsByMode() {
        XCTAssertTrue(TeamColors.areTooClose("LAL", "SAC", mode: .dark))
        XCTAssertFalse(TeamColors.areTooClose("LAL", "NYK", mode: .dark))
        XCTAssertFalse(TeamColors.areTooClose("LAL", "NYK", mode: .light))
        XCTAssertTrue(TeamColors.areTooClose("ATL", "DET", mode: .dark))
    }

    private func assertColor(_ actual: TeamColorRGB, matches expected: String, code: String,
                             mode: String, file: StaticString = #filePath, line: UInt = #line) {
        let expectedChannels = stride(from: 0, to: 6, by: 2).compactMap {
            Int(expected.dropFirst($0).prefix(2), radix: 16)
        }
        let actualChannels = [actual.red, actual.green, actual.blue].map { Int(($0 * 255).rounded()) }
        for (channel, expectedValue) in zip(actualChannels, expectedChannels) {
            XCTAssertLessThanOrEqual(abs(channel - expectedValue), 1, "\(code) \(mode): \(actual.hex)", file: file, line: line)
        }
    }
}
