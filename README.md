# 篮球经理 2027 · iOS

离线、自签自用的原生 SwiftUI 重制版，支持 iPhone / iOS 16 及以上。不包含原 Android 应用代码、图片或球衣标识。

## 生涯与存档

- **开档**　可选 20 套现代、历史或巅峰剧本。每个剧本有 30 支球队，名单、赛季起始年份及新秀来源会有差异。
- **比赛**　每队 82 场常规赛，支持模拟、逐回合文字直播与回放。阵容可以自动排阵，也可以手动分配 240 分钟。
- **临场执教**　在首页选择“临场执教”，每节和加时前可调整进攻区域、防守、节奏和主攻手。节间自动保存，可返回启动页后续战。“托管完赛”会沿用当前战术直到终场，不改变球队长期设置。文字直播和历史回放不能改比分。
- **关键回合**　第四节或加时开打前可开启“最后两分钟逐回合指挥”。暂停时显示剩余时间和球权，进攻可指定主攻手与出手区域，防守可选择护框或扑外线。每回合自动保存，可随时托管。
- **战术犯规**　最后两分钟防守时，剩余超过 2 秒可对持球人犯规，耗时 2 秒。末节第 5 犯、加时第 4 犯或该节最后两分钟第 2 犯起送两罚，否则对方边线发球。执行前显示判罚；末罚不中照常争抢篮板。仅本回合生效，托管时不会执行。
- **出手时机**　我方进攻时可以抢攻（5 秒）或压时间（最多 24 秒，前场篮板后最多 14 秒），只影响这一回合；时间不足时按剩余秒数结算。首次手动控时后，本节按实际剩余时间安排回合，双方用时不超过 5 秒时出手命中率下降。全程选常规仍与原模拟时间线一致。旧版交替球权的中途存档打完这场后才能使用新选项。
- **重点盯防**　临场执教时可指定一名对手。赛前按进攻能力查看健康球员，开赛后按本场得分查看实际轮换。重点协防会降低目标的命中机会，也会让其他人更容易得分。选“不指定”即可取消。
- **二次进攻**　拼下前场篮板的球队保留球权，包括最后一罚不中的情况。二次进攻占用本节剩余的进攻机会，不额外增加时间。已经开打的旧版比赛沿用原规则至终场。
- **跨赛季**　季后赛结束后可参与续约、选秀和自由市场。点“新赛季”会完成休赛期最后一天的结算。如果出现自由市场报告，关闭报告后继续换季。
- **备份**　进入“更多 → 存档管理与导入导出”。本地最多保留 5 个快照，创建第 6 个会替换最早的一个。卸载应用前请将重要生涯导出到应用之外。导出的生涯文件不包含跨存档自建球员库。

默认名单来自 `bm2027-mod` 的 `rosters01.csv` 和 `coaches01.csv`。赛程、交易和比赛算法采用简化规则。不支持旧 Android 存档迁移。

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
