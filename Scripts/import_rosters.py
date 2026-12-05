#!/usr/bin/env python3
import argparse
import csv
import json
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
parser = argparse.ArgumentParser(description="转换 BM2027 现役 30 队名单（不包含自由球员池或原 APK 资源）")
parser.add_argument("csv", type=Path, nargs="?",
                    default=ROOT.parent / "bm2027-mod/decoded/res/raw/01_rosters/rosters01.csv")
parser.add_argument("--output", type=Path, default=ROOT / "Sources/BMCore/Resources/rosters.json")
args = parser.parse_args()
teams = [{"id": i, "code": code, "city": city, "name": NAMES[i - 1],
          "conference": "east" if i <= 15 else "west"}
         for i, (code, city) in enumerate(TEAMS, start=1)]
players = []
with args.csv.open(encoding="utf-8-sig", newline="") as file:
    for row in csv.DictReader(file, delimiter=";"):
        team = int(row["teamID"])
        if team == 0:
            continue
        if not 1 <= team <= len(teams) or row["team"] != teams[team - 1]["name"]:
            raise ValueError(f"球队与名单模板不一致：{row['team']} ({team})")
        players.append({
            "id": int(row["No"]), "teamID": team,
            "name": row["name"].replace("-", "·"), "englishName": row["nameBirth"],
            "position": int(row["positionFirst"]), "secondaryPosition": int(row["positionSecond"]) or None,
            "rating": int(row["Ranks"]), "age": int(row["age"]),
            "salary": int(row["salary"]), "contractYears": int(row["yearsContract"]),
            "passing": int(row["skillPass"]), "rebounding": int(row["skillRebound"]),
            "perimeter": int(row["skillShotExterior"]), "interior": int(row["skillShotInterior"]),
            "outsideTendency": int(row["tendencyEx"]),
        })
if len({p["id"] for p in players}) != len(players):
    raise ValueError("球员 ID 重复")
for team in teams:
    if sum(p["teamID"] == team["id"] for p in players) < 5:
        raise ValueError(f"球队阵容不完整：{team['name']}")
args.output.write_text(
    '{"teams":' + json.dumps(teams, ensure_ascii=False, separators=(",", ":"))
    + ',\n"players":[\n' + ',\n'.join(json.dumps(p, ensure_ascii=False, separators=(",", ":")) for p in players)
    + '\n]}\n', encoding="utf-8"
)
print(f"已转换 {len(teams)} 支球队、{len(players)} 名球员")
