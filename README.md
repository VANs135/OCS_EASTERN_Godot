# OCS_EASTERN · 通规级 Godot 工程

OCS v4.3 通规的 GDScript 实现工程，并装了**东线三作**（第三冬 / 被遗忘的战役 / 克里米亚）。
2026-12-01 从 `D:\OCS\OCS_EASTERN\games\third-winter\godot` 剥离成独立仓，不再依赖 Node / TypeScript。

- **位置**：`E:\godot\OCS_EASTERN`，用 Godot 4.7.2 打开 `project.godot`
- **方案与口径**：全部在 `docs/东线方案.md`（本文只留运行与目录）
- **规模（2026-12-31）**：966 个跟踪文件；684 个 GDScript / 205,367 行；243 个用例文件 / 10,474 条断言；
  6 个作品、34 个剧本（playable 31 / trial 1 / locked 2）；十一项门禁全绿

## 目录

| 路径 | 层 | 职责 |
| --- | --- | --- |
| `scripts/core` | 通规 | `rng`、`command_log`、`result`（返回契约） |
| `scripts/rules/series` | 通规（L1） | OCS v4.3 通规判据与流程片段（无状态）；`actions/` 23 个规划器、`contracts/` 5 份契约、`naval/`、`data/tables/` 印刷表 |
| `works/third-winter` | 作品（L2/L3） | 128 个专规模块、01–07 战役状态机、九个剧本、开局包与 08 夹具 |
| `works/tfb` | 作品（L2/L3） | 被遗忘的战役：15 个专规模块、7 个剧本（06 锁定） |
| `works/crimea` | 作品（L2/L3） | 克里米亚：22 个专规模块、7 个剧本（06 锁定） |
| `works/smolensk` | 作品（L2/L3） | 斯摩棱斯克：独作壳 `view/table.tscn`，8 个剧本（含 1 个试跑） |
| `works/linked-campaigns` | 作品（L2） | 三作接缝的合并层：22 个规则模块 + 11 个运行时模块 |
| `works/link-tfb-ttw`、`works/link-ttw-crimea` | 剧本（L3，纯数据） | 3 个正式联动合并初设 |
| `scripts/view/series_ui`、`pregame`、`series_l2_ui` | X | 通规共享 UI 零件（12 个文件）、开局前剧本页、东线家族专规零件 |
| `scripts/view` | X | 各作视图壳（`dnieper_view` / `kirovograd_view` / `scorpion_view` / `linked_match` 等） |
| `scripts/session` | X | 本地会话、原生桥、存档 |
| `tests/cases` | — | 240 个用例文件，由 `tests/runner.gd` 扫描 |

## 运行

```powershell
# 编辑器
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --editor --path 'E:\godot\OCS_EASTERN'

# 直接开局
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'E:\godot\OCS_EASTERN'

# 无头自检（只验证启动）
.\run.ps1 -Headless
```

## 回归

六参数无头回归，第 6 个参数必须是 `08-arrivals.json`（传 `08-air.json` 会得到偏低的假绿）：

```powershell
.\run-tests.ps1
```

整跑约 14–15 分钟，进程结束才刷盘。最近一次全量：**21441/21441、EXIT=0、无 `SCRIPT ERROR`**
（2026-12-27，日志 `E:\OCS\工作文件\full_tests_20261227_fix1.log`）。直接无参跑 `tests/runner.gd`
时 `opening_data_cases` 会因缺 08 数据包参数变红，属调用方式问题。

单文件定向复测（改一处就跑这一条）：

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'E:\godot\OCS_EASTERN' `
  --script 'E:\OCS\工作文件\run_one_case.gd' -- linked_campaign_cases.gd
```

语法检查（必须带 `--path`，exit=0 且 stderr 空才算过）：

```powershell
& '..._console.exe' --headless --path 'E:\godot\OCS_EASTERN' --check-only --script res://<路径>.gd
```

## 层界与通规台账

这些脚本只看源码、不跑引擎，改完层级、改完 `ruleset.gd` 或改完注释后各跑一次：

```powershell
.\check-layers.ps1        # 层界门禁：L1 不得 preload L2/L3/X，L2 不得 preload L3/X，L3 不得 preload X
.\build-series-ledger.ps1 # 重生成 docs/series-ledger.md
.\tools\duplicate-scan.ps1    # 重复实现扫描：L2 里与 L1 同名且仍是真实现的函数（委托壳不计）
.\tools\clause-coverage.ps1   # 条款覆盖：规则书 451 条 ↔ 通规集注释的 § 引用（-Write 重生成 docs/clause-catalog.md）
```

台账按各 `.gd` 头部注释里的条款号推定条款落在 L1 还是 L2，只作对账基线，不作判定结论；要判断
「哪份实现是对的」必须逐条读代码。十一项门禁的清单与职责见 `docs/东线方案.md` §5.4。

## 通规上收

`RULES` 的准入口径是「实现落在 `scripts/rules/series`」，作品可用 `scenario.json.requiredSeriesRules`
声明并按 `SeriesRules.resolve` 校验。

两层之间只有四份契约：盘面看 `contracts/board.gd`（`state` 的键名与元素形状），命令与回执看
`contracts/command.gd`（`{id, expectedRevision, action.type}` 与 `{side, id, action, revision}`，
错误码词表同在那里）。会话层 `command_log.gd` 只做顺序与落库，形状一律取自契约；L1 规则模块不读命令信封。
结算复核看 `derivation.gd`：一次结算摊成「骰点 → 修正（值＋来源＋规则号）→ 合计 → 查表 → 结果」，
每步带 `§` 规则号。

把 L2 模块的真判定搬进 L1 用 `tools/migrate-to-series.ps1`，作品层留同名转发壳：

```powershell
.\tools\migrate-to-series.ps1 -Module <模块名> [-DryRun]
```

它只接静态模块（生成转发函数）；被实例化的模块（`X.new()`）要手写成 `extends` 派生壳。移动前会自检
「该模块是否还依赖别的 L2 模块」，有依赖就先上收依赖，否则层界门禁会挡住 L1→L2。

存档写在 Godot 用户目录（`user://*-0X.json`、`user://saves/linked-campaigns/`），不落进仓库。

## 已实现

- **单作对局**：TFB 6 个、CRM 6 个正式剧本走共享对局壳 `scripts/view/series_match.tscn`；斯摩棱斯克 7 个走
  独作壳 `works/smolensk/view/table.tscn`；第三冬 01–07、09 以 `entry:"scene"` 走本品
  `works/third-winter/view/table.tscn`（复用共享 `series_shell` 作品宿主），08 为显式 `bridge-default`。
- **联动合并初设**：3 个正式初设（`tfb-ttw` 9/26、`tfb-ttw` 1/26、`ttw-crimea` 9/26）从菜单可选、
  可进盘面、可推阶段、可走子、可加油、增援可按候选格落位、可存读档；合并层含取费、阶段、补给、
  港口、海运、三组胜负。盘面是矢量六角格地图（`merged_board_model.gd` → `series_match_board.gd`，
  17,112 格按印面中心像素投影，可拖拽/滚轮缩放，重投影保留镜头）。
- **通规能力**：战斗九步与战损序列、炮击与设施轰炸、补给网与补给阶段、铁路运力与轨距转换、
  工程与整编、空军任务、工事、港口与海运、拆分离场——细化到章见 `docs/东线方案.md` §6.1。
- **第三冬**：九个剧本已用 `tools/turn-chain-walker.gd` 从初设跑到 `status=ended`，
  移动/战斗/存读档全通，日志零 `SCRIPT ERROR`。08 是独立匹配器，不走 `campaign.gd`。
- **地图与算子**：真实地图、盒区、格边逐格印面值（`road_mp` / `river_mp`）、TEC 表值注入、
  堆叠与算子图绘制。
- **交互**：左键选格/算子、右键动作菜单、中键拖动、滚轮缩放；侧栏给当前阶段、修订号、动作、菜单、
  堆叠与前 24 枚名册；侧栏按钮提交 `apply`，引擎返回新视图。

## 当前限制

- 联动合并层的盘面**已接移动、供油、增援落位、战斗四条动作链**：战斗在 #240 接成接口层、
  #241 接出「列出可打目标格 + 点格预判」、#242 接出「一键解算」、#243 把掷骰与结算拆开让玩家
  逐项选 §9.9 选项损失；#245 把战斗三处交互窗接齐——§9.5 预判下方列攻方战斗补给源（面板列出
  `attack_sources` 清单，点源后掷骰带 `attackSource`，缺省内部库存）、§9.11 撤退路线（`finish`
  恒带 `chooseRetreat: true`，面板按 `pending_task` 摊开每条合法路线，点一条落一件，多件逐件点）、
  §9.13a 战后推进（待办下列可推进件勾选，确认带已勾件落格，或「不推进」空名单收尾）。仍走缺省的是
  守方地形（取格内地形）与主位（取首件）。**炮击也接出操作面板**（#246）：`merged_barrage.gd`
  新增只读入口 `batteries`（本方在盘、轰炸值>0 的炮兵清单与不可炮击原因码 `link:barrage-spent` /
  `link:barrage-battery` / `link:barrage-range`）与 `targets`（按射程预筛敌战斗单位格/敌空军基地/
  敌港并逐格试算，`sources` 为空即过滤）；面板新按钮「列出本方炮兵（炮击）」→ 选炮 → 列目标格 →
  预判（轰炸值/列→列/偏移/费用/来源数/观察员）→ 开火（可选「步损交目标方选 §10.0a」留待办或当场
  扣步）→ 目标方选损窗（提交行 + 逐件分摊加减）；炮击步损挂起时面板守卫先弹回选损窗。**海运、
  港口作业、超堆叠解算、编队油、HQ 油仍只有接口层入口**，盘面上点不出来。这是当前第一优先缺口
  （`docs/东线方案.md` §8.1）。
- 联动存档已并入菜单「读取存档」页（#247）：原生档与联动档并列，联动档按外层 `mapId/openingId`
  反查剧本入口续档；对局内自带的存/读档按钮保留为快捷入口。联动档卡片显示中文段名与存档时间
  （`savedAt` 取文件修改时间），行标题带作品名前缀；响应慢的整档 `str_to_var` 按文件 mtime+字节缓存。
  菜单未提供联动档删除入口。
- §12.7 延补队 / §13.3c 火车卸货格已出合并层台账（#248，`works/linked-campaigns/rules/merged_logistics.gd`）：
  方面军 HQ 只认印面（TTW `hqKind=front` / TFB `type=Front` / CRM `HQ … Front`），可卸车节点=在盘城市格
  ∪ 本方在盘方面军 HQ 格；`merged_fuel.gd::environment` 的 `detrainable` 已接节点判定（不再把每个压铁路格
  都当卸货格）、`extenders` 已接在盘带 `extender` 事实的件。运输点翻面成延补队的动作（12.7d）与
  TTW 3.6 特殊卡车池尚未接，台账先如实汇总；合并快照补回了印刷运输点数 `transportPoints`。
- CRM 06 判档与 §12.10 内部储备收口（#249）：合并战斗 `UNIT_WRITE_KEYS` 补 `internalStocks`，
  L1 内部库存扣减（`low` → `exhausted`）写回合并盘面并随存档持久化、耗尽后以内部库存支付被拒；
  CRM 06 按合并终局第 27 回合（1944-04-26）判三档（原版无独立终点，不采用 CRM 05 单作 36 回合），
  `record_hq_loss` 按 5.0a「可多次计分」不去重（同 reference 每次记一笔）。
- 联动 L2 专规模块面板已挂（#250）：`merged_projection.modules` 填 `weather_victory`（双组天气 +
  5.0a 比分/三档/终局分栏）、`reserve_box`（TTW RVGK 1/2 + TFB RVGK-3）、`offmap_air`（双方机池）、
  `logistics`（双方盘面补给堆）四项只读模块，其余七项关闭；`linked_match.gd` 挂共享
  `series_l2_panel.gd` 右上角浮窗，顶栏「专规」页签开关（无动作选项）。
- 增援到达里未接线的印刷 channel（`variable` / 可选规则 4.1 / Deploy / AGN 标记类）只显示拒绝原文，
  不冒充已接线。
- **TFB / CRM 单作共享盘面已接扫描底图与算子贴图**：两作 `works/<work>/view/match_ui.gd::board_model`
  给出 `base`（仓内半尺寸底图 `works/<work>/assets/maps/*.jpg`，按剧本格集裁 `crop` 贴合图幅）、
  `imageDirectories`（`local_assets/<work>/images`）与 `units[].asset`（查共享 `scripts/data/counter_faces.gd`
  + `data/counter-faces.json`）。盘面底图/矢量格/印面算子同坐标系叠加；TFB 少量无印面图文件或合成条目
  的算子退回色条+代号。实现与实测见 `docs/东线方案.md` §6.3。
- 联动盘面已铺源库的扫描拼接底图（`works/linked-campaigns/assets/maps/`，两套各 5–7 MB），
  矢量格与算子叠在同一套 `center_px` 上；`tfb-ttw` 底图在 TTW 的 C/D 面板边有一条面板白边（源库未消）。
- 联动盘面的算子画的是**印面扫描图**（`data/counter-faces.json` 索引 3,064 条 + `local_assets/<work>/images`
  图集，由 `tools/sync-counter-art.ps1` 从源库 VASSAL 图集同步，约 60 MB、不入库）：
  `tfb-ttw` 上场 1,495 件与其 1,494 张图全通、`ttw-crimea` 929/929。
  未装图集的机器上自动退回色条+代号；印面面别只按 `mode` 分战斗/移动面，掉阶仍显示战斗面。
- 联机 PVP / 联机多人 PVP / 单机 PVE / 联机 PVE 只保留入口与状态，没有网络房间或 AI 对手。
- `AppState` 不持久化；重启客户端回到默认「单机 SOLO」。
- 同格多页算子只画第一页；分页按钮未接。

## 下一步

优先顺序见 `docs/东线方案.md` §9（#230 起）。当前批次主题：**合并盘面战斗/炮击动作链接入视图**。

## 批次历史

逐批过程不再堆在本文。压缩表见 `docs/东线方案.md` 附录 A（#196–#226）；更早的批次看
`git log --oneline`，每条的细节都在对应 commit message 里。

TS 时代的数据生成器、对照夹具与迁移流程不在本仓：开局包与表已固化为 `works/third-winter/data/packs/`、
`data/tables/` 的静态文件，重导出必须回 `D:\OCS\OCS_EASTERN`。
