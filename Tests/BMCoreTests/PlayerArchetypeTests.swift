import XCTest
@testable import BMCore

final class PlayerArchetypeTests: XCTestCase {
    func testBundledPlayerArchetypes() throws {
        let expected = [
            "杰伦·布朗": "进攻型终结专家",
            "杰森·塔图姆": "运动型终结精英",
            "德里克·怀特": "全能型投射好手",
            "尼古拉·武切维奇": "技术型终结好手",
            "佩顿·普里查德": "进攻型终结好手",
            "乔丹·沃尔什": "防守型体系球员",
            "内米亚斯·克塔": "防守型护框好手",
            "萨姆·豪瑟": "常规型投射好手",
            "贝勒·沙伊尔曼": "常规型底角球员",
            "卢卡·加尔扎": "常规型体系球员",
            "米切尔·罗宾逊": "防守型护框精英",
            "保罗·乔治": "技术型投射好手"
        ]
        let players = try Roster.bundled().players
        for (name, archetype) in expected {
            let player = try XCTUnwrap(players.first { $0.name == name }, name)
            XCTAssertEqual(player.archetype, archetype, name)
        }
    }

    func testEveryTypeCanBeSelected() {
        XCTAssertEqual(Position.allCases.map(\.rawValue), [1, 2, 3, 4, 5])
        XCTAssertTrue(label(skills: skills(passing: 95, rebounding: 95, perimeter: 95, interior: 95,
                                           midRange: 95, physique: 95, block: 95, steal: 95,
                                           insideTendency: 95, outsideTendency: 95, midRangeTendency: 95))
            .hasPrefix("全能型"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 55, perimeter: 95, interior: 95,
                                           midRange: 95, physique: 55, block: 55, steal: 55,
                                           insideTendency: 99, outsideTendency: 99, midRangeTendency: 99))
            .hasPrefix("进攻型"))
        XCTAssertTrue(label(skills: skills(passing: 50, rebounding: 95, perimeter: 50, interior: 50,
                                           midRange: 50, physique: 95, block: 95, steal: 95,
                                           insideTendency: 50, outsideTendency: 50, midRangeTendency: 50))
            .hasPrefix("防守型"))
        XCTAssertTrue(label(skills: skills(passing: 95, rebounding: 60, perimeter: 60, interior: 60,
                                           midRange: 60, physique: 60, block: 60, steal: 60,
                                           insideTendency: 40, outsideTendency: 40, midRangeTendency: 40))
            .hasPrefix("组织型"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 60, perimeter: 60, interior: 60,
                                           midRange: 60, physique: 90, block: 60, steal: 60,
                                           insideTendency: 60, outsideTendency: 60, midRangeTendency: 60))
            .hasPrefix("运动型"))
        XCTAssertTrue(label(skills: skills(passing: 85, rebounding: 75, perimeter: 60, interior: 60,
                                           midRange: 60, physique: 70, block: 75, steal: 75,
                                           insideTendency: 85, outsideTendency: 85, midRangeTendency: 85))
            .hasPrefix("技术型"))
        XCTAssertTrue(label(skills: skills()).hasPrefix("常规型"))
    }

    func testEveryFunctionAndRimProtectionEligibility() {
        XCTAssertTrue(label(skills: skills(passing: 80, rebounding: 90, perimeter: 80, interior: 80,
                                           midRange: 80, physique: 90, block: 90, steal: 90,
                                           insideTendency: 80, outsideTendency: 80, midRangeTendency: 80))
            .contains("多面"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 60, perimeter: 85, interior: 85,
                                           midRange: 85, physique: 60, block: 60, steal: 60,
                                           insideTendency: 95, outsideTendency: 95, midRangeTendency: 95))
            .contains("终结"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 60, perimeter: 90, interior: 70,
                                           midRange: 90, physique: 60, block: 60, steal: 60,
                                           insideTendency: 60, outsideTendency: 60, midRangeTendency: 60))
            .contains("投射"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 60, perimeter: 60, interior: 85,
                                           midRange: 60, physique: 85, block: 60, steal: 60,
                                           insideTendency: 90, outsideTendency: 90, midRangeTendency: 90))
            .contains("冲筐"))
        let rimProtection = skills(passing: 60, rebounding: 95, perimeter: 60, interior: 60,
                                   midRange: 60, physique: 95, block: 95, steal: 60,
                                   insideTendency: 60, outsideTendency: 60, midRangeTendency: 60)
        XCTAssertTrue(label(skills: rimProtection, position: .pointGuard, secondary: .center).contains("护框"))
        XCTAssertFalse(label(skills: rimProtection, position: .pointGuard).contains("护框"))
        XCTAssertTrue(label(skills: skills(passing: 60, rebounding: 60, perimeter: 60, interior: 60,
                                           midRange: 60, physique: 95, block: 90, steal: 90,
                                           insideTendency: 60, outsideTendency: 60, midRangeTendency: 60),
                            position: .pointGuard).contains("领防"))
        XCTAssertTrue(label(skills: skills(perimeter: 82)).contains("底角"))
    }

    func testAllFunctionLevelsAndBottomCornerBoundary() {
        for (value, expected) in [(81, "底角球员"), (82, "底角好手"), (87, "底角精英"),
                                  (92, "底角专家"), (97, "底角大师")] {
            XCTAssertTrue(label(skills: skills(perimeter: value)).contains(expected), "\(value)")
        }
    }

    private func label(
        skills: PlayerSkills,
        position: Position = .smallForward,
        secondary: Position? = nil
    ) -> String {
        PlayerArchetype.label(position: position, secondaryPosition: secondary, skills: skills)
    }

    private func skills(
        passing: Int = 60,
        rebounding: Int = 60,
        perimeter: Int = 60,
        interior: Int = 60,
        midRange: Int = 60,
        physique: Int = 60,
        block: Int = 60,
        steal: Int = 60,
        insideTendency: Int = 60,
        outsideTendency: Int = 60,
        midRangeTendency: Int = 60
    ) -> PlayerSkills {
        PlayerSkills(passing: passing, rebounding: rebounding, perimeter: perimeter, interior: interior,
                     midRange: midRange, physique: physique, block: block, steal: steal,
                     insideTendency: insideTendency, outsideTendency: outsideTendency,
                     midRangeTendency: midRangeTendency)
    }
}
