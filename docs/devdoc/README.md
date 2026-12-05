# 篮球经理 2027 · iOS 重制开发文档

> 参考对象：`bm2027-mod` 的 Android 二改版，Git `bdaa1a8`；从源码构建并用本地调试证书签名。测试环境是 Linux 上的 Pixel 4 配置 Android 11 模拟器（x86_64、KVM、4 核、4 GB 内存，截图 720 × 1560），不是实体手机。画面均为参考游戏运行截图，不是 iOS 效果图。头像和队标暂不移植。

本文把 **实跑看到的行为**、**代码里找到但没走通的分支** 和 **iOS 实现建议** 分开。文中的“第 N 轮”是 Android 内部比赛日，不等于球队已经打了 N 场。

## 1. 游玩主线

1. **启动 → 创建新游戏 → 选择名单、模式、难度等 → 选择球队 → 核对队员和教练 → 接受。** 本次使用默认的「NBA」2026–2027、正常模式、普通难度、正常伤病、中文，执教凯尔特人。
2. **新闻页是新档的第一屏。** 菜单按模拟比赛、球队管理、经理操作、球员教练等分组。可以去球队概览看下一场、去阵容设定轮换，或直接从菜单模拟。
3. **第一次点“模拟一天”遇到“阵容出错 请检查”。** 选择“电脑排阵”后推进成功，新闻里出现自己的赛果；自己管理阵容时也可回阵容页手工调整。
4. **赛果 → 比赛详情 → 直播回放。** 回放页面返回后会到日历。比赛日、月历、新闻应能互相跳转，不该要求用户记住入口。
5. **推进到第 92 天 → 第 167 天 → 季后赛。** 到 167 天后新闻出现常规赛数据榜，排行切换为季后赛、对阵图、常规赛、奖项榜。选「模拟到…」可指定休赛期里程碑，实际分段生成并推进季后赛；本档打到热火 4–3 雷霆夺冠，弹窗先让玩家查看赛季总结。
6. **总决赛后从第 226 轮进入休赛期。** 将目标设为自由市场仍在第 228 轮停下。点继续后原版再次提醒：未续约球员会进入自由市场；可先去续约谈判、取消或继续。赛季总结可分联盟与我的球队，并按赛季选择；这是结束当时的快照，不是新赛季动态榜。
7. **选秀分两轮。** 首轮开始前新闻公布顺位；本档首、次轮均为第 21 顺位。第 229 轮点新秀会弹出选人确认；模拟一天则有放弃确认。第 230 轮跳转也会停，继续后提示处理次轮签。续约新闻注明每人三次报价机会；本次未实测拒绝后反报价或正式续约。
8. **自由市场打开后仍要过名单关。** 本档在自由市场开窗时有 12 人、超帽 634 万。推进触发「你的球队至少需要15球员」，不是崩溃；点市场中的库里又触发工资帽空间不足。赛季切换所需的 15 人与交易校验的 13–18 人应按不同阶段建模。

## 2. 功能界面与对应实现

### 开档、选队与主菜单

| 界面与入口 | 实跑观察 | Android 对照 |
| --- | --- | --- |
| 启动页 | 点击已有档开档，长按有删除入口；底部本地导出/导入。没有实际删除存档。 | `MainActivity` / `onClickExportGame` / `onClickImportGame` |
| 创建新游戏 | 文件名、名单、模式、无尽/总裁/重生、难度、伤病、语言。说明写明总裁模式可换主队，重生模式让入名人堂的现实球员有机会回到选秀。 | `MainActivity`、`AsyncTaskCreateBasic`、`ManagerCreate`；`decoded/res/raw/01_rosters/` |
| 选队与确认 | 按分区列球队、薪金、平均年龄和各位置评级；确认窗列教练特征及球员评级。 | `SelectTeamActivity`、`FragmentSelectTeam`、`Team`、`Coach` |
| 首页和侧栏 | 新档首页是新闻，有赛季目标、薪资规则、版本信息；首季通知显示薪金帽 1 亿 4058 万，续约可超帽 30%。侧栏可快速模拟一天/一周/一月、跳到截止日或季后赛。 | `HomeActivity.loadDrawer/loadFragments`、`FragmentNews`、`ManagerNews`、`SimTo` |

![01 启动页](screenshots/01-launch.png) ![02 创建设置](screenshots/02-create.png)

![03 分区选队](screenshots/03-team-selection.png) ![04 选队确认](screenshots/04-team-confirm.png)

![05 新档新闻](screenshots/05-home.png) ![06 菜单](screenshots/06-drawer.png)

### 赛程、比赛与回放

| 界面与入口 | 实跑观察 | Android 对照 |
| --- | --- | --- |
| 模拟一天 → 电脑排阵 | 阵容不合规则提示，提供回阵容、取消、电脑排阵。推进后新闻列胜负、比分和个人数据。首次结果是凯尔特人 109–119 负 76 人（仅此存档结果）。 | `HomeActivity.validatePlay`、`AsyncTaskPlay`、`ManagerSimulate.playMatchday`、`ManagerLineup` |
| 比赛新闻 → 赛果详情 | 比赛日、四节分数、统计表、底部「直播回放」。 | `FragmentNews`、`FragmentCalendar`、`Match`、`Statistics` |
| 赛果详情 → 直播回放 | 比分和节次时钟、在场阵容、事件流；可暂停、换速、跳到下一节/结束。技术统计展示比分走势和双方数据；社交媒体有球队/媒体/球迷筛选。**代码证据**：回放按最终技术统计重建，不是原始逐回合日志。 | `com.original.livemod.LiveEntry`、`LiveBridge`、`decoded/assets/livemod/app.js::reconstruct` |
| 侧栏 → 比赛日历 | 周条、上一周/下一周、回到今天、展开/月历、按日列对阵与赛果，赛果行可点。 | `FragmentCalendar`、`src/com/blank/bm17/calendar/CalGrid.java`、`MatchdayMatches` |

![07 首次模拟的阵容校验](screenshots/07-sim-day-dialog.png) ![08 赛后新闻](screenshots/08-after-first-sim.png)

![09 比赛详情](screenshots/09-match-detail.png) ![10 直播回放](screenshots/10-live-replay.png)

![11 回放技术统计](screenshots/11-replay-stats.png) ![12 回放社交媒体](screenshots/12-replay-social.png)

![13 比赛日历](screenshots/13-calendar.png) ![14 展开月历](screenshots/14-calendar-expanded.png)

### 球队管理、阵容与排名

| 界面与入口 | 实跑观察 | Android 对照 |
| --- | --- | --- |
| 我的球队 → 概览 | 战绩、场均得失分、已赛场数、下一场对手、近十场、进攻/防守排名、队内领袖、伤病与体能入口。 | `overview/OverviewFragment` |
| 我的球队 → 阵容 | 首发、替补、轮休三组，显示位置、伤病/体能、潜力和攻防；点自己的球员打开位置分配，长按看球员详情。底部自动排阵、清除、比赛时间和选秀权。 | `FragmentTeamLineup`、`ManagerLineup`、`lineup/LineupGuard`；手动排阵规则见代码 |
| 我的球队 → 教练 / 数据统计 / 球队薪金 / 球队信息 | 教练面板、球队累计数据、合同账单与球队资料在同一层横向标签中；不必退出球队再换功能。 | `FragmentTeamCoach`、`CoachInfoPopup`、`FragmentTeamStatistics`、`FragmentFinances`、`FragmentTeamInfo` |
| 我的球队 → 训练 | 队员列表显示是否分配训练、能力总评与变化；说明支持单人设置 1–2 项重点，重点成长更快、其余项稍慢，总成长量不变。 | `train/TrainFragment`、`Training`、`ManagerDevelopment` |
| 排行情况 | 常规赛、东部、西部、对阵图、奖项榜为并列标签。未到季后赛时也可打开对阵图空态；奖项榜有赛季候选名单。 | `FragmentLeague`、`FragmentPlayoffs`、`playoffs/BracketFragment`、`awards/AwardsFragment` |

![15 球队概览](screenshots/15-my-team.png) ![16 阵容](screenshots/16-lineup.png)

![17 教练](screenshots/17-coach.png) ![18 球队数据](screenshots/18-team-stats.png)

![19 球队薪金](screenshots/19-finances.png) ![20 球队信息](screenshots/20-team-info.png)

![21 训练](screenshots/21-training.png) ![22 比赛时间](screenshots/22-lineup-minutes.png)

![23 选秀权](screenshots/23-draft-assets.png) ![24 指定球员位置](screenshots/24-lineup-placement.png)

![25 常规赛排行](screenshots/25-rankings.png) ![26 东部排名](screenshots/26-eastern.png)

![27 西部排名](screenshots/27-western.png) ![28 对阵图空态](screenshots/28-bracket-preseason.png)

![29 奖项榜](screenshots/29-awards.png)

### 交易台

入口：**侧栏 → 寻求交易**。交易台、收到报价、交易记录三页；可选择对手球队，按有薪金空间、重建、争冠、缺人筛选，并对双方分别添加球员或选秀权。收到报价和交易记录截图是新档状态，不代表没有 AI 报价功能。

原版校验/报价在 `ManagerMarket`；二改交易在 `src/com/blank/bm17/tradecenter/{DeskFragment,OffersFragment,HistoryFragment,TCLogic,TCStance,TCStore}.java`。**代码证据**：双方分别做薪资检查，交易后超帽一侧最多接回送出薪金的 110%；球员与选秀权用不同估值，交易后名单限制为 13–18 人；这和开档新闻里续约允许超帽 30% 不是同一条规则。

![30 交易台](screenshots/30-trade-desk.png) ![31 收到报价](screenshots/31-trade-offers.png)

![32 交易记录](screenshots/32-trade-history.png) ![33 选择资产](screenshots/33-trade-assets.png)

![34 选择对手](screenshots/34-trade-team-picker.png)

![35 薪资校验拒绝](screenshots/35-trade-salary-rejection.png)

本次选择勇士作对手，送出 2010 万、收回 6260 万。界面即时提示凯尔特人交易后超帽，不能接收超过送出的 110%；两边名单未改动。这次没有成交。

### 人员、新闻与休赛期入口

| 界面与入口 | 实跑观察 | Android 对照 |
| --- | --- | --- |
| 成长履历、联盟头条、比赛复盘 | 三者独立入口；开档早期近乎空白，不能据空态判断实际数据内容。 | `FragmentTeamEvolution`、`FragmentNews`；`HomeActivity.loadFragments` 按菜单配置 |
| 选秀大会 | 常规赛可先浏览新秀，筛选、按总评等指标排序、点人查看；同组另有选秀编辑、选秀前瞻。 | `FragmentDraftPlayers`、`FragmentDraftLoad`、`league/DraftEditFragment`、`DraftPreviewFragment` |
| 自由市场 | 球员、教练市场分栏；球员可筛选、排序，页头显示当前薪资、空间与人数。常规赛浏览与正式开放窗口不是一回事。 | `FragmentFreeAgents`、`FragmentFreeCoach`、`ManagerMarket` |
| 市场动态、我的关注 | 市场动态按动态/选秀退役切换；关注分球员和教练，可筛选或更换排序。 | `FragmentNews`、`FragmentTopPlayers`、`FragmentTopCoaches` |
| 所有球员 → 球员搜索、所有球员 | 可输入姓名，以位置、联盟/自由球员、球队、总评、年龄、潜力、薪金、合同、伤病过滤；所有/我的球员另有列表。 | `search/SearchFragment`、`FragmentTopPlayers`、`Player` |
| 球员列表 → 点任一球员 | 个人基本信息、合同、能力、表现、荣誉；支持生涯（逐季）、球员对比、编辑。示例为东契奇；本次未保存字段或头像修改。 | `PlayerPopupDescription`、`career/CareerPage`、`PlayerEditor.attach` |
| 按系统返回 → 退出确认 | 有取消和接受，不等于清档。 | `HomeActivity` 的返回处理 |

![36 成长履历](screenshots/36-growth.png) ![37 联盟头条](screenshots/37-league-news.png)

![38 比赛复盘](screenshots/38-review.png) ![39 选秀大会](screenshots/39-draft.png)

![40 自由球员市场](screenshots/40-free-agency.png) ![41 市场动态](screenshots/41-market.png)

![42 我的关注](screenshots/42-watchlist.png) ![43 多条件搜索](screenshots/43-players.png)

![44 球员列表](screenshots/44-player-list.png) ![45 球员详情](screenshots/45-player-profile.png)

![46 球员生涯](screenshots/46-player-career.png) ![47 球员编辑](screenshots/47-player-editor.png)

![48 对比选择](screenshots/48-player-compare.png) ![49 退出确认](screenshots/49-exit-confirm.png)

### 批量模拟、休赛期与存档截图

![50 一天后](screenshots/50-sim-day.png) ![51 一周后](screenshots/51-sim-week.png)

![52 一月后](screenshots/52-sim-month.png) ![55 批量确认](screenshots/55-batch-confirm.png)

![53 到交易截止日](screenshots/53-sim-deadline.png) ![56 模拟到指定轮次](screenshots/56-sim-to-dialog.png)

![54 等待保存：74/75](screenshots/54-sim-playoffs.png) ![57 167 天后联盟榜单](screenshots/57-after-167.png)

![58 季后赛排行标签](screenshots/58-playoffs-bracket.png) ![59 总决赛结束提示](screenshots/59-summary-prompt.png)

![60 赛季总结 · 联盟](screenshots/60-season-summary.png) ![61 赛季总结 · 我的球队](screenshots/61-team-summary.png)

![62 模拟在续约日停下](screenshots/62-renewal-pause.png) ![63 原版续约提示](screenshots/63-renewal-gate.png)

![64 续约谈判](screenshots/64-renewals.png)

![65 首轮选秀顺位](screenshots/65-draft-order.png) ![66 首轮可选新秀](screenshots/66-draft-first.png)

![67 放弃首轮签提示](screenshots/67-first-pick-gate.png) ![68 第二轮选秀暂停](screenshots/68-second-round.png)

![69 放弃次轮签提示](screenshots/69-second-pick-gate.png)

整档导出在 Android 11 测试中先请求文件访问权限，再让玩家选档。点正常难度存档后，logcat 记录 `NullPointerException`：`FragmentMain$6.onItemClick → FragmentMain.copyDatabase → BlankUtils.getDefaultDatabaseFolder → getDefaultAppFolder`，最后对空 `Context` 调用 `getApplicationInfo()`。这是本次导出失败的直接原因，不是模拟崩溃或单纯没授权。未实测整档导入。

![97 退出后选档进度](screenshots/97-saved-progress.png) ![98 导出文件权限](screenshots/98-storage-permission.png)

![99 导出选择存档](screenshots/99-save-picker.png) ![100 导出崩溃后的画面](screenshots/100-save-export.png)

![70 休赛期自由球员市场](screenshots/70-fa-window.png) ![71 开窗与选秀汇总新闻](screenshots/71-fa-news.png)

![72 换季名单人数门槛](screenshots/72-minimum-roster.png) ![73 自由球员签约薪资拒绝](screenshots/73-fa-cap-rejection.png)

![74 自由教练市场](screenshots/74-fa-coaches.png) ![75 伤病中心](screenshots/75-injury.png)

伤病中心对应 `injury/InjuryCenter`：集中查看球队及联盟伤病，和阵容健康状态、换人联动。

节点与源码：`Constants` 定义季后赛节点 167/182/197/212、续约 228、选秀 229/230、自由市场 231、赛季结束 232；`train/SimTo` 使用 226 为季后赛结束的跳转界标，不等于 `MATCHDAY_PLAYOFFS_FINISH` 常量 230。总结见 `summary/SeasonSummary.after`，续约见 `FragmentRenewals`，选秀见 `FragmentDraftPlayers`、`ManagerDraft`、`DraftRound`。

### 联盟编辑与数据管理

| 界面与入口 | 显示与操作 | Android 对照 |
| --- | --- | --- |
| 联盟编辑 → 选球队 | 按分区列球队，进入后可改名称、队标、球队定位，并编辑、转队、放走名单中的球员。队标编辑仅记录，不在 iOS 近期范围。 | `league/LeagueFragment`、`LE`、`PlayerEditor` |
| 联盟编辑 → 薪资总览 | 看全联盟、球队总薪金、帽空间及未来两年到期金额；支持排序并点队看逐人薪金。 | `league/SalaryFragment` |
| 联盟编辑 → 球员库 | 搜索、创建、编辑我的球员；自带包与自建数据分开显示，有批量导入入口。 | `league/LibraryFragment`、`LibIO` |
| 联盟编辑 → 导出/导入 | 联盟名单、球员库、模板等文件操作。名单 CSV 和启动页整档备份是两个不同的入口。 | `league/IOFragment`、`LibIO`；启动页整档备份为 `FragmentMain.copyDatabase` |

![76 联盟编辑](screenshots/76-league-edit.png) ![77 球队编辑](screenshots/77-team-editor.png)

![78 薪资总览](screenshots/78-league-salary.png) ![79 球员库](screenshots/79-player-library.png)

![80 名单导入导出](screenshots/80-roster-io.png)

### 教练、历史与荣誉

| 入口 | 界面说明 | Android 对照 |
| --- | --- | --- |
| 名人堂 | 生涯型记录；可与球员详情和个人生涯结合查看。 | `league/HofFragment`、`FragmentTopPlayers` |
| 数据排行榜 | 联盟统计入口，支持更换榜单，不同于当季的奖项候选。 | `FragmentTopStatistics` |
| 历史成绩 / 各项颁奖 | 按历史赛季回看冠军及获奖信息；需要赛季归档数据。 | `FragmentWinners`、`FragmentTopStatistics`、`Winner` |
| 所有教练 | 联盟教练名单；另有自由教练市场。 | `FragmentTopCoaches`、`CoachInfoPopup`、`Coach` |

![81 名人堂](screenshots/81-hof.png) ![82 数据排行榜](screenshots/82-stat-ranks.png)

![83 历史成绩](screenshots/83-history.png) ![84 各项颁奖](screenshots/84-historical-awards.png)

![85 所有教练](screenshots/85-coaches.png)

### 补满名单后换季

为继续检查流程，本档用二改入口「联盟编辑 → 凯尔特人 → 签自由球员」把 12 人补到 15 人，然后再模拟一天。该入口通过 `LeagueFragment.signFree → LE.move` 直接调整名单，不等同于正常自由市场的 `contract/CN` 合同谈判。接受「是否开始新的赛季？」后，新闻正文显示「欢迎来到2027-2028赛季」，日期为 2028/0。顶栏仍显示开档的「NBA」2026–2027，不能用它判定是否换季。

![86 球队编辑中的自由球员名单](screenshots/86-editor-free-agent-picker.png) ![87 开始新赛季确认](screenshots/87-new-season-confirm.png)

![88 新赛季新闻](screenshots/88-new-season.png)

![89 新赛季球队概览](screenshots/89-page-team.png)

点击球队概览的下一场卡片打开战前情报：对手战绩、场均得失分、排名、交锋记录、主要得分手和伤病；赛季初统计为空是正常状态。对应 `OverviewFragment.showOpponentSheet`。

![90 战前对手情报](screenshots/90-opponent.png)

选秀编辑可赛前调整新秀、从球员库补充；229/230 两天只读锁定。选秀前瞻显示顺位与预估，不代表已作出选择。分别对应 `DraftEditFragment` 和 `DraftPreviewFragment`。

![92 选秀编辑](screenshots/92-draft-preview.png) ![91 选秀前瞻](screenshots/91-draft-edit.png)

统计中心还有「全部比赛」「总决赛」两种历史统计范围（`FragmentTopStatistics`），以及「冠军成就」（`FragmentAchievements`）。以下截图取自新赛季，空态不代表旧季数据不存在。球员区「联盟新秀」与选秀大会不同：后者处理尚未入队的候选者。

![93 全部比赛](screenshots/93-all-games.png) ![94 总决赛统计](screenshots/94-finals.png)

![95 冠军成就](screenshots/95-achievements.png) ![96 联盟新秀](screenshots/96-rookies.png)

**覆盖边界。** 本次走完一个赛季并进入下一赛季，验证了两轮选秀和自由市场节点。未验证首轮选中的球员最终入队（确认后仍提示有首轮签待处理）、消费次轮签、正常自由市场成交、续约成交、交易成交或反报价、整档导入。未确认独立设置页；已记录开档设置。截图包含部分空态与提示窗，不是所有模式、筛选组合、二级弹窗和异常分支的穷尽覆盖。外部更新和社区链接未打开。

## 3. 卡顿实测

同一存档、一轮顺序采样。以 ADB 发出点击为起点、首次采到最终画面为终点；排除系统状态栏和导航栏，要求随后至少 1.25 秒画面不变，并用比赛新闻或赛季状态核实推进结果。数据包含 ADB 和模拟器开销，不等同于纯引擎耗时或掉帧率。

| 操作 | 单次实测 | 结果 |
| --- | ---: | --- |
| 模拟一天 | 5.55 秒 | 新闻出现第 2 天动态 |
| 模拟一周 → 电脑排阵 | 5.72 秒 | 模拟到第 9 天 |
| 模拟一月 → 电脑排阵 | 6.17 秒 | 模拟到第 39 天 |
| 至截止日 → 电脑排阵 | 9.09 秒 | 执行至第 92 天；下一轮为 93 |
| 模拟到第 167 天 → 电脑排阵 | 约 7.78 秒采到「正在保存」，不是总耗时 | 采样因画面暂时不变提前停止；之后确认第 167 天新闻和季后赛标签 |
| 新赛季新闻 → 侧栏 → 我的球队 | 3.37 秒 | 从点击已展开菜单的入口计时 |
| 启动页 → 导出整档 → 选档 | 0.89 秒采到崩溃后的黑屏 | 没有生成可用导出；自动存盘未单独计时，重启后能读回 2027–2028 赛季 |

**关于原因：** 本次证实模拟时确实出现需等待的进度界面，但没有线程采样，不能分配上面的秒数。代码可追溯到 `HomeActivity.play → AsyncTaskPlay.doInBackground → ManagerSimulate.playMatchday`；结束回到 UI 线程时，`onPostExecute` 在关闭进度窗前执行 `fastSave`、教练刷盘、排行刷盘，关闭后调用 `loadActivityFragments`。这些操作是下一步采样的候选。回放 WebView 有独立的渲染路径，不应用这组模拟时间解释回放掉帧。

## 4. iOS 重制设计与验收

按已发布首版做增量：目前 `BMCore` 已有赛程、轮换、简化模拟、交易、存档，`App/{ScheduleDesk,RotationDesk,ResultDesk,TradeDesk}.swift` 已有四个基本入口。下一步不复制 Android 界面结构，可用「赛程 / 球队 / 比赛 / 交易」四个主标签加二级入口；同一球员、球队、比赛详情从任何位置使用同一页面。暂不移植头像和队标，继续用队名缩写与统一图形。

| 优先级 | 建议范围 | 验收 |
| --- | --- | --- |
| P0：可靠的比赛日 | 名单、球队选择、新档/续档、日历、阵容校验、体能/伤病、日/周/月/跳转、战绩与技术统计。把现有按场推进改成明确的联盟比赛日；交易截止等规则以赛季状态为准。 | 首日自动排阵成功；比赛日推进不能重打已完成赛程；双方/全队分钟与分节比分对账；中断后重启不重打、不损坏存档。 |
| P0：完整管理循环 | 加季后赛轮次和对阵图、续约、两轮选秀、自由市场、转新年、赛季总结。关键日必须暂停等玩家操作，不因批量模拟而跳过；掉队的队伍也可继续管理。 | 测同一初始档分别单日/批量推进，里程碑、赛事状态和存档一致；完成两季仍保留上一季历史。 |
| P1：两队资产管理 | 交易台、薪资匹配、选秀权、AI 拒绝/反报价、报价箱与记录；球员筛选、关注、数据榜、训练和球队薪金；无球队结果时显示明确空态。 | 交易拒绝不改档；成交时名单/薪资/选秀权/轮换原子更新；交易合规及阵容人数用测试覆盖临界值，接收薪资限制与续约规则分开。 |
| P2：长期和展示功能 | 生涯历史、名人堂、联盟与新秀编辑、教练、自定义名单库、观战/社交、存档导入导出。 | 若补观战，由 Swift 原生播放事件流；如果仍从 box score 重构，明确说明不是原始逐回合战报。自定义名单导入必须校验版本/字段，不能覆盖原档。 |

**数据约定。** 球员、教练、预设新秀分别参考 `decoded/res/raw/{01_rosters,02_coaches,03_rookies}`；以 ID 关联，按名单版本迁移字段。为赛季、日期、球队、球员、赛事、选秀权建立稳定 ID；技能、能力、真实球员年份与工资单位按导入版本解释。原版存档含 SQLite、二改 JSON 和偏好设置；iOS 用版本化模型，不承诺读 Android 原档。

**性能设计。** 保留 Swift `GameStore` actor；模拟、统计汇总和写入不走主线程。大批次按规则节点拆段，同一批次增量提交，页面只更新变动的赛程/排名/人员 ID；避免刷新全部页面。原子替换存档并保留上一个健康快照；进度允许取消则定义在已提交日边界取消。用 signpost 分采模拟、存盘、发布状态、列表首帧，在实际目标 iPhone 上测 P50/P95，同时用 Instruments 验证交互掉帧；模拟器数字不作为验收线。
