# 篮球经理 2027 · iOS

离线、自签自用的原生 SwiftUI 重制版，支持 iPhone / iOS 16 及以上。不包含原 Android 应用代码、图片或球衣标识。

## 生涯与存档

- **开档**　可选 20 套现代、历史或巅峰剧本。每个剧本有 30 支球队，名单、赛季起始年份及新秀来源会有差异。
- **梦幻选秀**　在“新开档”选择梦幻选秀，随机抽签或指定首轮位置。30 队从当年现役球员和自由球员中蛇形选人，偶数轮倒序，按轮次签约。每队最多选 15 人，人数较少的剧本按完整轮数缩短。正常年度新秀不参加建队选秀。
- **续选与复盘**　建队时可以收藏、查球探报告、自动选完或撤回上一次操作。设备上暂存一场未完成的选秀，在“新开档 → 继续选秀”恢复。选完后才选择存档位；开档后可从“更多 → 梦幻选秀回顾”按球队查每一签。
- **经理成就**　“更多 → 经理成就”统计本档常规赛胜负、冠军和 12 项挑战，历史赛季按归档时执教的球队计算。
- **经典战役**　在经理成就中查看各赛季最大逆转、最后两分钟最晚反超并守到终场的胜利、本队球员单场得分纪录。点击战报可展开分节比分。每季只保存每类一条摘要，旧版没有归档的历史战报不补造，本赛季按已有赛果计算。
- **比赛**　每队 82 场常规赛，支持模拟、逐回合文字直播与回放。阵容可以自动排阵，也可以手动分配 240 分钟。
- **跨赛季**　季后赛结束后可参与续约、选秀和自由市场。点“新赛季”会完成休赛期最后一天的结算。如果出现自由市场报告，关闭报告后继续换季。
- **直播和回放**　「模拟到下一节」会暂停在下节或加时开球时，保留精彩回合筛选。
- **选秀夜交易**　在选秀日首页或选秀大会中点「选秀夜交易」，用我方签位询价，或选择其他球队的未用签位提出交易。送出当前签后自动选到下一个我方签位或本轮结束。可在「已选动态」查看刚才的结果，「关注」与选秀前瞻共用星标。
- **备份**　进入“更多 → 存档管理与导入导出”。每个存档位最多保留 5 个快照，创建第 6 个会替换最早的一个。卸载应用前请将重要生涯导出到应用之外。导出的生涯文件不包含跨存档自建球员库。

默认名单来自 `bm2027-mod` 的 `rosters01.csv` 和 `coaches01.csv`。赛程、交易和比赛算法采用简化规则。不支持旧 Android 存档迁移。

## 夏季联赛

休赛期在首页选择「夏季联赛」，确认后推进至自由市场结束；也可直接开启新赛季跳过夏联。7 月 10、12、14 日各有一场比赛，每场可指定一名健康的本届新秀或不超过 24 岁的球员首发，挑战三分、内线、助攻或篮板目标。达标后对应技能提升 1 点，同一球员同一技能每届只奖励一次。

夏联独立结算，不计入赛季统计、不产生伤病或体能消耗。每场自动保存，换季后在「球队 → 训练」查看战报与逐回合回放。

## 下载 IPA 并在自己的 iPhone 上安装

1. 从 [GitHub 预发行版（latest）](https://github.com/qygc243/bm2027-ios/releases/tag/latest) 的 **Assets** 下载 [BM2027.ipa](https://github.com/qygc243/bm2027-ios/releases/download/latest/BM2027.ipa)。`main` 的新构建成功后会替换同名文件，无需从 Actions 下载或解压。它未签名，不能直接点装。不要将 Apple ID、证书或描述文件上传到仓库或 Actions。
2. 任选一种安装方式：

   | 工具 | 操作 |
   | --- | --- |
   | **Sideloadly**（Mac / Windows） | USB 连接并信任电脑。在 Sideloadly 选择设备，拖入 IPA，以自己的 Apple ID 签名并点击 Start。若系统提示，在 **设置 → 通用 → VPN 与设备管理** 中信任自己的开发者证书；iOS 16+ 按提示开启 **开发者模式**。 |
   | **AltStore Classic + AltServer** | 在电脑运行 AltServer 并为手机安装 AltStore Classic。将 IPA 放进手机的「文件」，在 AltStore 的 **My Apps** 里点 **+** 选择该文件并签名安装。此流程需要 Classic（欧盟 AltStore PAL 不是此用途）。 |
   | **TrollStore** | 仅限 TrollStore 明确支持且已经安装好的系统版本。用「文件」把 IPA 分享给 TrollStore，或从 TrollStore 中选择 IPA 安装。普通未受支持的系统不能用此法。 |

免费 Apple ID 通过 Sideloadly 或 AltStore 签的应用通常需要每 7 天刷新。更新时尽量用同一 Apple ID 与 Bundle ID 覆盖安装，不要先卸载；删除 App 通常会同时删除本地存档。

## 本地开发

```sh
# 纯 Swift 核心：Linux 或 macOS，Swift 5.9 以上
swift build
swift test -c release

# 30 季换季压力测试，关闭 AI 日常交易并为测试经理补员
BM_STRESS=1 swift test -c release --filter CareerRegressionTests.testRolloverAndReload

# 如需重生成名单（Python 3，可传入其他位置的相同 CSV）
python3 Scripts/import_rosters.py ../bm2027-mod/decoded/res/raw/01_rosters/rosters01.csv

# macOS / Xcode 15+：生成 Xcode 工程
brew install xcodegen
xcodegen generate
open BM2027.xcodeproj
```

Xcode 中可以选择模拟器运行，或在 **Signing & Capabilities** 中填自己的 Team、用唯一 Bundle ID，然后连接手机运行。命令行无签名打包见 [Actions 配置](.github/workflows/ios.yml)。

SwiftPM 的 `BMCore` 不依赖 SwiftUI 或其他库。比赛和存盘由独立 `GameStore` actor 处理；一次推进只在结束时原子写入一次存档，UI 在主线程只接收状态和结果。存档位于沙盒的 `Application Support/BM2027/league-v4.json`；当前内部格式为 v5，可读取 v4。旧版 `league-v3.json` 不迁移或删除。

本项目不代表 NBA 或原游戏官方。公开仓库及 GitHub Releases 中的 IPA 可被他人访问。
