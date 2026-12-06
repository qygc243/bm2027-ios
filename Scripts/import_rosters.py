#!/usr/bin/env python3
import argparse
import csv
import json
import re
from pathlib import Path

TEAMS = (
    ("BOS", "波士顿"), ("BKN", "布鲁克林"), ("NYK", "纽约"),
    ("PHI", "费城"), ("TOR", "多伦多"), ("CHI", "芝加哥"),
    ("CLE", "克利夫兰"), ("DET", "底特律"), ("IND", "印第安纳"),
    ("MIL", "密尔沃基"), ("ATL", "亚特兰大"), ("CHA", "夏洛特"),
    ("MIA", "迈阿密"), ("ORL", "奥兰多"), ("WAS", "华盛顿"),
    ("DAL", "达拉斯"), ("HOU", "休斯敦"), ("MEM", "孟菲斯"),
    ("NOP", "新奥尔良"), ("SAS", "圣安东尼奥"), ("DEN", "丹佛"),
    ("MIN", "明尼苏达"), ("POR", "波特兰"), ("OKC", "俄克拉荷马城"),
    ("UTA", "犹他"), ("GSW", "金州"), ("LAC", "洛杉矶"),
    ("LAL", "洛杉矶"), ("PHX", "菲尼克斯"), ("SAC", "萨克拉门托"),
)
NAMES = "凯尔特人 篮网 尼克斯 76人 猛龙 公牛 骑士 活塞 步行者 雄鹿 老鹰 黄蜂 热火 魔术 奇才 独行侠 火箭 灰熊 鹈鹕 马刺 掘金 森林狼 开拓者 雷霆 爵士 勇士 快船 湖人 太阳 国王".split()
ROOT = Path(__file__).resolve().parent.parent
HONORS = (
    "allStars", "allStarsMvps", "allTeam1", "allTeam2", "allTeam3",
    "best3ptsers", "bestBlockers", "bestPassers", "bestRebounders", "bestRookie",
    "bestScorers", "bestStealers", "defTeam1", "defTeam2", "defTeam3",
    "dpoy", "fmvps", "mvps", "rings", "sixmans",
)
parser = argparse.ArgumentParser(description="转换 BM2027 完整球员和教练名单")
parser.add_argument("csv", type=Path, nargs="?",
                    default=ROOT.parent / "bm2027-mod/decoded/res/raw/01_rosters/rosters01.csv")
parser.add_argument("--coaches", type=Path,
                    default=ROOT.parent / "bm2027-mod/decoded/res/raw/02_coaches/coaches01.csv")
parser.add_argument("--output", type=Path, default=ROOT / "Sources/BMCore/Resources/rosters.json")
args = parser.parse_args()
teams = [{"id": i, "code": code, "city": city, "name": NAMES[i - 1],
          "conference": "east" if i <= 15 else "west", "division": (i - 1) // 5 + 1}
         for i, (code, city) in enumerate(TEAMS, start=1)]


def validate_team(row):
    team = int(row["teamID"])
    if team == 0:
        expected = "0"
    elif 1 <= team <= len(teams):
        expected = teams[team - 1]["name"]
    else:
        raise ValueError(f"球队 ID 不在范围内：{row['team']} ({team})")
    if row["team"] != expected:
        raise ValueError(f"球队与名单模板不一致：{row['team']} ({team})")
    return team


def nationality_from_info(info):
    if "/" not in info:
        return ""
    nationality = info.rsplit("/", 1)[1].strip()
    return re.sub(r"^[\U0001F1E6-\U0001F1FF]{2}\s*", "", nationality)


players = []
with args.csv.open(encoding="utf-8-sig", newline="") as file:
    for row in csv.DictReader(file, delimiter=";"):
        team = validate_team(row)
        players.append({
            "id": int(row["No"]), "teamID": team,
            "name": row["name"].replace("-", "·"), "englishName": row["nameBirth"],
            "position": int(row["positionFirst"]), "secondaryPosition": int(row["positionSecond"]) or None,
            "rating": int(row["Ranks"]), "age": int(row["age"]),
            "salary": int(row["salary"]), "contractYears": int(row["yearsContract"]),
            "passing": int(row["skillPass"]), "rebounding": int(row["skillRebound"]),
            "perimeter": int(row["skillShotExterior"]), "interior": int(row["skillShotInterior"]),
            "outsideTendency": int(row["tendencyEx"]), "potential": int(row["potential"]),
            # skillShotFree and tendencyFr are mid-range skills; keep the legacy JSON keys.
            "freeThrow": int(row["skillShotFree"]), "physique": int(row["skillPhysique"]),
            "block": int(row["skillBlock"]), "steal": int(row["skillSteal"]),
            "insideTendency": int(row["tendencyIn"]), "freeThrowTendency": int(row["tendencyFr"]),
            "offense": int(row["ATT"]), "defense": int(row["DEF"]),
            "yearsLeague": int(row["yearsLeague"]), "draft": int(row["draft"]),
            "height": int(row["stateHeight"]), "weight": int(row["stateWeight"]),
            "nationality": nationality_from_info(row["info"]),
            "injuryState": int(row["stateInjury"]),
            "honors": {key: int(row[key]) for key in HONORS},
        })
if len({p["id"] for p in players}) != len(players):
    raise ValueError("球员 ID 重复")
player_counts = {team["id"]: 0 for team in teams}
for player in players:
    if player["teamID"] != 0:
        player_counts[player["teamID"]] += 1
for team in teams:
    if player_counts[team["id"]] < 13:
        raise ValueError(f"球队阵容不完整：{team['name']}")

coaches = []
with args.coaches.open(encoding="utf-8-sig", newline="") as file:
    for coach_id, row in enumerate(csv.DictReader(file, delimiter=";"), start=1):
        team = validate_team(row)
        coaches.append({
            "id": coach_id, "name": row["name"].replace("-", "·"),
            "englishName": row["nameBirth"], "teamID": team, "age": int(row["age"]),
            "contractYears": int(row["yearsContract"]), "salary": int(row["salary"]),
            "techLevel": int(row["techLevel"]), "techDev": int(row["techDev"]),
            "shotInsideBase": int(row["baseShotIntPercent"]),
            "shotThreeBase": int(row["baseShotTriplePercent"]),
            "offenseBase": int(row["baseOffensive"]), "defenseBase": int(row["baseDefense"]),
            "loyalty": int(row["loyalty"]), "yearsCoached": int(row["yearsCoached"]),
        })
coach_counts = {team["id"]: 0 for team in teams}
for coach in coaches:
    if coach["teamID"] != 0:
        coach_counts[coach["teamID"]] += 1
for team in teams:
    if coach_counts[team["id"]] != 1:
        raise ValueError(f"球队教练数量不为 1：{team['name']} ({coach_counts[team['id']]})")
args.output.write_text(
    '{"teams":' + json.dumps(teams, ensure_ascii=False, separators=(",", ":"))
    + ',\n"players":[\n' + ',\n'.join(json.dumps(p, ensure_ascii=False, separators=(",", ":")) for p in players)
    + '\n],\n"coaches":[\n'
    + ',\n'.join(json.dumps(c, ensure_ascii=False, separators=(",", ":")) for c in coaches)
    + '\n]}\n', encoding="utf-8"
)
print(f"已转换 {len(teams)} 支球队、{len(players)} 名球员和 {len(coaches)} 名教练")
