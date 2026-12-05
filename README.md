# 篮球经理 2027 · iOS

离线、自签自用的原生 SwiftUI 重制版，支持 iPhone / iOS 16 及以上。不包含原 Android 应用代码、图片或球衣标识。

## 先玩这一版

- **赛程**：以凯尔特人开档。30 支球队，每队 82 场常规赛、41 主 41 客。可以逐场模拟、推进 7/15 场或直接模拟到常规赛结束。日历可打开已结束比赛，东部排名随赛果变化。
- **阵容**：点首发或替补行换人、调分钟；全队合计 240 分钟后可保存。也可以自动排阵。
- **比赛**：查看分节比分、最佳球员、双方技术统计和分节回顾。暂不提供动画或逐回合回放。
- **交易**：选对手及双方球员，查看薪资匹配和 AI 接受意向。对方接受后，名单和受影响的轮换会更新。同一天的同一报价不会因为反复点提交而重抽。

名单来自 `bm2027-mod` 的 `rosters01.csv` 和 `coaches01.csv`，包含 1,191 名球员（含自由球员）及 70 名教练。赛程对阵顺序、交易规则和比赛算法是简化重写，不是官方 NBA 赛制、规则或实况。首版只覆盖一个常规赛，**不含季后赛、换季、选秀、自由市场或旧 Android 存档迁移**。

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
swift test

# 如需重生成名单（Python 3，可传入其他位置的相同 CSV）
python3 Scripts/import_rosters.py ../bm2027-mod/decoded/res/raw/01_rosters/rosters01.csv

# macOS / Xcode 15+：生成 Xcode 工程
brew install xcodegen
xcodegen generate
open BM2027.xcodeproj
```

Xcode 中可以选择模拟器运行，或在 **Signing & Capabilities** 中填自己的 Team、用唯一 Bundle ID，然后连接手机运行。命令行无签名打包见 [Actions 配置](.github/workflows/ios.yml)。

SwiftPM 的 `BMCore` 不依赖 SwiftUI 或其他库。比赛和存盘由独立 `GameStore` actor 处理；一次推进只在结束时原子写入一次存档，UI 在主线程只接收状态和结果。存档位于沙盒的 `Application Support/BM2027/league-v2.json`；旧版 `season-v1.json` 不迁移或删除。

本项目不代表 NBA 或原游戏官方。公开仓库及 GitHub Releases 中的 IPA 可被他人访问。
