# 斯摩棱斯克 Godot vs Web 结算 TODO

2026-12-20 建立，2026-12-21 按「通规集 / 专规集」重排。对照基准：Web 版 `D:\OCS\smolensk\src\engine\`（完整结算引擎，约 1.5MB）与 Godot `works/smolensk/runtime/`、`works/smolensk/rules/`、`scripts/rules/series/`、`scripts/view/series_ui/`。规则口径以 OCS v4.3 与 Smolensk Living Rules 1.1 原文为准，Web 只作实现对照。

> 工作原则：后续参考 Web 版斯摩棱斯克，主要是复用其**交互设计与 UI 设计**；规则实现可以参考 Web 的代码结构，但凡与 OCS v4.3 / Smolensk Living Rules 1.1 原文不符合的，一律按规则原文改，不把 Web 的简化或偏差当标准。

## 集别划分（2026-12-21）

| 集别 | 位置 | 内容 | 能否跨作品复用 |
| --- | --- | --- | --- |
| **通规集 · 规则层（L1）** | `scripts/rules/series/`、`scripts/rules/series/actions/` | OCS v4.3 判据、印刷表、盘面契约、只读 `context` 返回 `patch` 的动作规划器 | 直接复用；作品差异只经 `context` 回调注入（见 [`通规动作层边界.md`](通规动作层边界.md)） |
| **通规集 · UI 共享层** | `scripts/view/series_ui/`（`series_theme.gd` / `series_icon.gd` / `series_shell.gd` / `series_action_ui.gd`） | v32 冷灰壳骨架、令牌、线图标、抽屉/浮窗/步骤条/堆叠条/右键菜单几何、动作窗零件 | 直接复用；作品只注入 `sides` / `band` / `tileFactory` / `anchor_provider` / `gearItems`（见 [`通规UI复用层.md`](通规UI复用层.md)） |
| **专规集 / 作品层（L2）** | `works/smolensk/rules/`、`works/smolensk/runtime/`、`works/smolensk/view/` | 斯摩棱斯克专规（2.3b/2.3c/2.4/3.3c/3.4/3.5/3.6/5.0/7.19/8.19 等）、结算状态机、剧本窗口内容、算子贴图 `counter_face.gd`、作品侧中文名 | 仅本作；交互形状可借共享层，规则语义、条款号、表值、专规窗口不得写入 `scripts/view/series_ui/` 或 L1 |
| **数据包（D）** | `works/smolensk/scenarios/` | 7 个剧本、初设、增援表、天气表、胜利阈值、盒组数量、战斗序列、地图库 | 仅本作 |

判定口径：
- 「换个作品还用吗？」用 → 通规集（判据进 L1；界面零件进 `scripts/view/series_ui/`）；仅换剧本还用 → L2 作品层；只是取值/排布 → D 数据包。
- 本轮登记为「通规」的 TODO 必须落在 L1 或 `scripts/view/series_ui/` 并配通用夹具/门禁；登记为「专规」的 TODO 不得反向塞进通规层。
- `tools/check-actions.ps1` 守 L1；`tools/check-series-ui.ps1` 守通规 UI 共享层（禁止 `works/`、`scripts/session`、作品名与专规词）。

## 架构收口（2026-12-20，进行中）

- [x] 通规动作规划器层落地：`scripts/rules/series/actions/`（运输点装卸/合并/拆分、延补队转/翻、铁路运输/换轨、空军基地施工、环形工事修建/降低、补给站销毁（§12.11a）、翻面与初设调整、燃料付款与加油、补给网络快照装配、地面移动规划与进格结算、补给阶段断补追溯/吃缓存/损耗分配/收口、空军任务宣布与执行、飞机整备与盒整备、地面炮击预览/执行/结果码落盘、地面战斗宣布/候选/预览与战力、掷骰与战斗补给付款、战果结算/撤退/战后推进），只读 `context.state` 返回 `patch`（纯查询型规划器返回只读计划）；`match.gd`、`supply.gd`、`air_planning.gd` 与 `land_combat.gd` 保留同名薄封装与命令接口。
- [x] 通用夹具：`tests/cases/series_action_planners_cases.gd`（399 checks，不加载 `works/`，含规划前后状态不变断言）；静态门禁 `tools/check-actions.ps1`（18 个规划器）；斯摩棱斯克基线 `525 checks / 0 fail`，UI 冒烟 `SMOKE OK`。
- [x] 边界文档：`docs/通规动作层边界.md`，并同步 `docs/东线架构路线.md`。
- [x] **通规 UI 共享层落地（2026-12-21）**：`works/smolensk/view/v32_theme.gd`、`v32_hud.gd`、`v32_icon.gd` 迁到 `scripts/view/series_ui/series_theme.gd`、`series_shell.gd`、`series_icon.gd` 并删除旧文件；新增 `series_action_ui.gd`（标题/键值行/棋子阵列/标签条/右键菜单/静态几何）。`series_shell.gd::build(map, config)` 以 `sides`（默认 `default_sides()` 轴心/苏军）、`band`、`tileFactory`、`gearItems`、`backLabel` 注入；`Table`（`works/smolensk/view/table.gd`）改为注入双方标签色、`_tray_tile`、`_tile_factory`（`counter_face.gd` 算子图）与 `screen_center` 落点，`_heading/_row/_kv/_rule/_grid/_tile/_add_action/_short_name/_show_context` 与炮击来源条、空军类型条均改走 `ActionUI`；`opening_trial.gd` 与 `counter_face.gd` 改引 `series_theme.gd`；顺带修复原 `reset_drawer("supply")` 只改宽度未贴右侧的既有缺陷（补给抽屉 364 宽）。新增 `docs/通规UI复用层.md`、门禁 `tools/check-series-ui.ps1`、夹具 `tests/cases/series_ui_cases.gd`（152 checks，不加载 `works/`）。`ActionUI.consolidation_choice` 提供 §13.9 整编选项行→按钮文案与通用命令形状（`consolidate` 的 unitId/removeId 或 unitId/deadIndex），其它作品照此实现会话命令即可复用整编窗口。
- [x] 阶段 3 收口：已实现的通规执行链已抽取完毕（含盘面契约与格号距离委托 `contracts/board.gd`）；`arrivals.gd` / `rebuild.gd` / `special_repl.gd` / `variable_reinforcement.gd` 属斯摩棱斯克剧本表与 `game` 对象适配，留在作品层；工程/工事中，空军基地、环形工事与补给站销毁已落 L1 规划器（`airbase_actions.gd` / `hedgehog_actions.gd` / `dump_blow_actions.gd`），施工标记、运输破坏/桥梁施工等仍待按同一形态实现。
- [x] 阶段 4：第二作品试点——`ground_move_actions.gd` 接入 `works/tfb/runtime/match.gd` 与 `works/crimea/runtime/match.gd` 的 `move-ground`，由 `series_runtime_cases.gd` 的 TFB/Crimea 实库链路与 `tools/check-actions.ps1` 门禁验证。
- 说明：`check-scenarios.ps1` 通过；`check-judgements.ps1` 通过（298 条零引用白名单；本轮摘除 17 条已接线判据）；`check-master-discipline.ps1` 仍有 23 条既有违规（位于 `works/smolensk/runtime`、`view/table.gd` 的具体日期/剧本号，非本轮引入）。

## 通规集 TODO（L1 规则 + 通规 UI 共享层，可直接复用）

### 通规 · 规则与规划器（`scripts/rules/series/`、`actions/`）

- [ ] **【通规】P0-2 炮击完整交互（§10；部分完成）** — 规则侧入 L1，窗口零件入 `series_ui`，条款/表/修正由 L1 投影提供
  - 现状：`match.gd` 已拆出 `artillery_barrage_preview()`；开火前完整校验阶段、射程、炮兵未行动、目标有敌战斗单位、苏军同格限制、本阶段该格未轰炸，并返回强度/初始列/移位后列/密度/各项修正/费用/可用补给来源。`unit_stats()` 补回模式射程字段，修复炮兵候选与射程判断此前为空的问题。
  - 已完成：按 §10.0b 自动判定与目标相邻的友方战斗单位观察员并把无观察员 -3 列计入修正；按 §10.0e 限制地面炮兵仅在 Reaction / Combat / Exploitation 阶段开火，并记录每阶段每格一次轰炸额度；支持选择付款来源；复位/掷骰/结算沿用既有落盘。
  - UI：`table.gd` 炮兵窗口改为极简两段（炮兵 → 目标 → 补给）：地图高亮可打目标格，点格后显示目标/强度/列位/费用/观察员/有效修正，来源以 `ActionUI.chips` 紧凑按钮选择后点「开火」，无说明段落。
  - 仍缺：目标方分配损失窗口（通规窗口零件可入 `series_ui`，内容由 L1 投影）；设施/机场/港口/战略目标轰炸；独立 RE 炮兵与多炮兵合打界面；弹药缓存支付；步骤条级会话状态机（当前由预览+确认两步完成）。
  - 验收：新增 7 条炮击交互回归，当前 `347 checks / 0 fail`。
- [ ] **【通规】P0-3 陆战接入战斗补给通规模块（§12.5g / §10.1b；部分完成）**
  - 现状：`land_combat.gd` 预加载 `combat_supply.gd` 却手写共同补给源；攻方按整组共同源付款，守方只取一个共同源；未接 §12.10g 内部库存与逐单位付款。
  - 已完成：战斗补给账本与逐单位付款已随 `roll` 迁入 L1 `scripts/rules/series/actions/combat_actions.gd`（内嵌 `CombatLedger`，只读 context，扣款写进 patch）；`LandCombat.roll()` 支持逐单位 `attack_payments` / `attack_internal` 与 `defense_payments` / `defense_internal`，旧单源参数保持兼容；账本先记本地副本，掷骰与双方供应都成功后才写 patch，失败不漏扣。
  - 仍缺：单位内部库存字段/恢复与在 UI/会话层透出付款计划；`declare()` 的 `defenseOptions` 枚举；`defend_with_supply` 的守方不给补给战力折减验收用例。
  - 验收：新增 5 条回归（缺枚攻方付款被拒且不扣、多源攻方 + 守方付款分别扣源）。
- [ ] **【通规】P0-4 陆战完整流程（§9.3–§9.14、§8.0、§12.8e、附则拆分）**
  - 现状：`land_combat.gd` 只有 declare / roll / settle / retreat / advance。
  - 缺口（对照 `battle.ts`、`combat-interaction.ts`、`special-combat.ts`、`overrun.ts`、`breakout.ts`）：战斗编成复核、守方地形声明、反坦克倍率与战斗力修正、奇袭、战斗选项分配/拆分、对补给站/运输/延补队/空军基地/环形工事的特殊战斗、超限攻击、突围（§12.8e）、9 步交互状态机（窗口零件沉淀到 `series_ui`）。
  - 验收：按 §9.3–§9.14、§8.0、§12.8e、附则拆分逐项补函数与用例。
- [x] **【通规】P0-5 补给网络与补给阶段（§12；2026-12-21 完成）**
  - 已完成（网络与延补队）：`board.supply_network()` 从盘面运输算子识别 `supply_extender`（按当前格、印值 MA 射程、移动类型）并合入 `state.extenders`；`convert_extenders()` 生成/`split_extender()` 翻回；§12.7d 组成须连到追溯补给来源；§9.14d 延补队崩溃（进格触发与 `extender-collapse` 主动命令两路）位移到特殊拖取距离内有追溯补给的合法格并零 MP 翻面，剔除原格，无合法格时原地翻面按 §9.14c 掷夺取表并标 `stopped`；`SpecialCombat.extender_displacement_candidates` / `resolve_extender_collapse` 经 `context.board.distance` 回调取真实格距，`plan_collapse` / `movement_actions` 共用 `ExtenderActions.collapse_outcome`。
  - 已完成（补给阶段）：L1 `supply_actions.gd` 提供 `trace_rows`、`plan_open`、`recovery_duties`、`plan_recovery`、`assess`、`feeding_cost_t`、`eat_sources`、`plan_eat`、`groups`、`plan_choose`、`plan_assign`、`plan_close` 与就地取给 `forage_options`/`plan_forage`；`works/smolensk/runtime/supply.gd` 为薄封装，阶段切换自动 `open`/`close`。§12.6c 吃地图支持逐单位或整堆组合，同一来源组按已供养 RE 增量向上取整付 T，仅对已断补且未处理的战斗单位；§12.10 内部储备恢复（`InternalStocks`：单军力 Low 2T、多军力按当前存活 RE 最低 2T，Exhausted 两倍；仅执行方战斗单位；恢复优先于吃地图；不足全额耗尽现有 T，能升则升 / Exhausted 够 Low 先降 Low，余数记浪费）逐单位/整堆结算并落盘；§12.11a 补给站销毁见既有 `dump_blow_actions.gd`；`Supply.eat/recover/choose/forage/assign/close` 均向调用方返回规划摘要。
  - UI 与会话：通规 `ActionUI.supply_recovery_label` / `supply_status` / `supply_recovery_command` / `supply_eat_command` 提供「恢复就绪｜降到不足」「有补给 / 可吃地图 / 断补（含储备不足/耗尽后缀）」与通用命令形状；斯摩棱斯克 `table.gd` 补给抽屉增加储备恢复步骤条、逐单位吃地图入口与整堆供养，右键菜单 `_show_context` 接通 `panel.picked` 信号（修复此前右键菜单点击无效）；`match_session.gd` 分发 `supply-recover`、`supply-eat`、`extender-collapse` 并校验参数形状。
  - 验收：`series_action_planners_cases.gd` 399 checks / 0 fail（含 §12.7d 连通性、§9.14d 位移与无落点夺取、§12.6c 吃地图、§12.10 恢复整批/降档/浪费等新回归）；`smolensk_runtime_cases.gd` 219 checks（`check_smol_tests.gd` 合计 525 / 0）；`series_ui_cases.gd` 152 / 0；`match_session_cases.gd` 37 / 0；既有 `series_special_combat_cases` 105、`extender_cases` 25、`series_supply_network_cases` 16、`series_combat_supply_cases` 9、`series_supply_transport_cases` 32、`series_supply_requirements_cases` 36 均通过。
- [ ] **【通规】P1-1 空军非轰炸任务（§14–§15）**
  - `execute_air_mission()` 对 `transport`、`base-transfer`、`hip-shoot`、`fighter-sweep`、`air-drop`、`trainbusting` 只记任务并置 inactive；无空战、拦截、防空炮火、返航/转场落位、空运装卸、空投、运输破坏落点效果。
  - 对照 `air-interaction.ts`、`air-mission.ts`、`air.ts`、`air-supply.ts`、`air-cargo*.ts`、`air-unit-movement.ts`；空军三步窗口（编队 → 任务结算 → 返航）零件入 `series_ui`。
- [~] **【通规】P1-2 铁路与运输（§13.3 / §13.4；已补水陆铁路与运输点数基础动作，仍有缺口）**
  - 已完成（2026-12-20）：剧本初设 `convertedAxisRails.runs` 落为 `convertedRailEdges`，并在地图补给网络按标准轨/宽轨判定；`rail_transport()` 沿可用轨距铁路寻路、检查登车/卸货格与敌 ZOC/占格、按 `RailTransport.capacity_cost()` 扣 `railCapRemaining` 并把单位落到终点；运输点数 `transport_load/unload/merge/split`、`convert_extenders/split_extender`（5 点组成、半额 MA、翻回原面额）已接入命令与单位右键菜单；`opening.gd` 运输点带 `definitionId` 且马车 MA=10。
  - 已完成（2026-12-21）：通规 13.3f/13.3g 轨距转换与铁路修理单位全链补齐。`RailActions.plan_entered_conversions` 在 `MovementActions.plan_move_unit` 普通移动路径上逐格自动换轨（不耗 SP/额外 MP、逐格计 min(4, MA) 额度、按单位/格分别记账、敌方 ZOC 不可抵消拒绝、须战斗模式或 DG 朝战斗面、非战斗面不改轨）；`plan_repair_auto_convert` 保留为同核心裁判入口并限制只能补录单位当前进入的格；铁路运输允许战斗模式铁路修理单位、13.3g-C 任意铁路格登车/卸货、13.3e-1 登车前最多半 MA、13.3g-B 卸货后保留剩余 MA（普通单位仍定身），途经本阶段新换轨格则记 `railRepairLeapfrog` 并在后续换轨按 13.3g-A 拒绝接力；`advance()` 换阶段清零换轨额度/已换轨格/接力标记；`RailActions.derive_rail_heads` 由已换轨网络与补给源推导 Railhead 端头，初设端头作交叉口钉点，`Match.start` 与每次 `convertedRailEdges` 落盘后自动重算 `state.railHeads`，地图绘出“端”标记；右键手动「换轨」按钮已移除（普通移动自动触发）。
  - 仍缺：`railCap` 对增援铁路到达的扣减与免费铁路到达（机制入 L1 `rail_actions.gd`，升档日期表留作品层）；运输点被空运/海运与铁路运力细则；轨道容量复线/运输破坏区的 UI 预览；单位右键菜单对运输点组合的显式勾选（当前自动凑 5 点）。
  - 对照 `rail.ts`、`rail-supply.ts`、`special-combat.ts::planTransportSplit`。
- [~] **【通规】P1-4 通规工程与合并（§13.8 / §13.9）** — 合并已落通规层，通用施工判据待补
  - [x] 合并（§13.9，2026-12-21）：L1 规划器 `scripts/rules/series/actions/consolidation_actions.gd`（只读 `context.state`，返回 patch）覆盖四型：13.9-1 同格多军力单位合并、13.9-2 编队单位与死亡堆对等单位互换、13.9-3 独立单位并入多单位编队不可逆、13.9-4 同型同状态两架减损飞机合并为满编；1–3 型仅本方增援阶段、4 型任何阶段；`facts_of` 可注入 `context.consolidationFacts`，否则由 `context.definitions`/`aircraftDefinitions` 生成规范事实；`options`/`legal_options`/`plan` 只读规划，`_criteria_failure` 按 `Consolidation` 判据（`multi_step_plan`/`aircraft_plan`/`formation_exchange_rejection`）产出中文拒绝码 `action:consolidate-*`；`match.gd` 保留 `consolidation_options`/`consolidation_candidates`/`consolidate` 薄封装并注入 `consolidationVeto`（专规 3.3d：轴心国多单位编队不得整编，飞机豁免）；`opening.gd::_record_dead_pile` 写入 `formation`/`definitionId`/`unitId` 供 13.9-2/3 匹配；会话命令 `consolidate`；通规 UI `ActionUI.consolidation_choice` + `table.gd` 右键「<名> · 整编」→ 极简整编抽屉（保留单位、按钮列可执行选项、一行拒绝原因）；夹具 `series_action_planners_cases` +38（399）、`smolensk_runtime_cases` +22（525）、`series_ui_cases` +6（152）、`match_session_cases` +5（37）、`smoke_smol_ui.gd` 实机走右键→抽屉→命令→落盘；白名单摘除 17 条已接线判据（298 条）。
  - 通用施工动作（空军基地/环形工事之外的通规工事与拆除判据）按 `airbase_actions.gd` / `hedgehog_actions.gd` 同一形态进 L1；斯摩棱斯克 3.5 的桥/简易机场建造**标记**属专规，见下节。
- [ ] **【通规·UI 共享层】后续窗口零件沉淀**
  - 共享层已具备：主题/图标/对局壳（顶栏、格信息盒、堆叠条、抽屉三种宽、步骤条、底行、设置与战况菜单）与动作窗零件（标题、键值行、棋子阵列、标签条、按钮条、右键菜单几何）。
  - 后续随 P0-2/P0-4/P1-1 实现：把「损失分配行（血条红格）」「骰值大数」「战斗四段/空军三步步骤条」「选目标提示」等通用零件继续沉淀到 `scripts/view/series_ui/`，作品只传入投影与 `action` 回调；共享层新增文件必须过 `tools/check-series-ui.ps1` 与 `tests/cases/series_ui_cases.gd` 同类夹具。

## 专规集 / 作品层 TODO（仅斯摩棱斯克，不进通规层）

- [ ] **【专规】P1-3 初设与增援**
  - `opening.gd` 条件落点取第一个基地/HQ，找不到退回活动区首尾格；`formationDraw`（剧本增援编队抽移/重新落点）移位自行扫公路。对照 `setup.ts`；属剧本增援表与作品运行时。
  - 方面军预备队 `SovietRules.frontal_reserve()`（专规 2.3c）未接流程；免费铁路到达与 `railCap` 扣减中的日期升档（7.19）走作品层数据，扣减机制由 L1 提供。
- [ ] **【专规】P1-4 专规建造标记（3.5）**
  - `axis_rules.gd::construction_plan()` 只是判定，没有建造/拆除动作；桥/简易机场建造**标记**与点贴片开驻机属斯摩棱斯克 3.5 专规，仅本作使用。
- [ ] **【专规 / 数据】P1-5 天气与胜负**
  - `advance()` 天气只产出空中 `limited/normal`，地面写死 `good`，`board.cost()` 未传天气；对照 `weather.ts` 地面/飞行双轨，天气表与日期节点属本作数据包与作品层。
  - `victory.gd` 只保留核心判定：5.0a/5.0b 的 7/6 与 9/8 阈值、8.19 切档、11 个胜利格、VP 明细/累计与 Web 版差距待逐项核对（专规 + 剧本数据）。
- [ ] **【专规】其余专规分支核对与回归**（不计入通规完成度）
  - 2.3b NKVD 守方选项全损且不得撤退；3.3c 可变撤离（SS Reich / 14 Mtr）；3.4/3.4a/3.4b Guderian/Hoth 分界与补给分配（`exclusive.panzerObligation` 完整装甲义务窗口）；3.5 建造标记；3.6 轴方随机事件与补给列车；7.19 铁路容量升档；8.19 特殊补员停止；盒组数量与增援表。
  - 专规窗口（初设、增援/补员、重建、盒组、整备）继续留在 `works/smolensk/view/table.gd`，只调用共享层零件与 `ActionUI`。

## 已完成记录（2026-12-20 / 21）

- [x] **【通规】P0-1 炮击战果落盘**
  - 现状：原 `match.gd::_apply_barrage_code()` 把 DG 写到无人读取的 `state.dg`；`1/2` 取整骰按奇数判损；减步未更新 `stepsLost`；重复写入 `destroyedByEnemy`。
  - 已修：`barrage_resolution.gd::outcome_code()` 解析 `-` / `DG` / `#` / `1/2` / `[1/2]`（1/2 掷骰 4–6 损 1 步，环形工事 ≥3、飞机轰炸、无观察员、战略轰炸时 `[1/2]` 直接 DG）；`match.gd::_apply_barrage_code()` 用 `Modes.disorganize_hex()` 把 DG 落到目标格全部敌方战斗单位，并同步 `steps` / `stepsLost`。
  - 验收：新增 10 条回归，`340 checks / 0 fail`。
- [x] **【通规】13.3f/13.3g 轨距转换、铁路修理单位与 Railhead**（明细见 P1-2 已完成条目；`rail_actions.gd` + 斯摩棱斯克薄封装）。
- [x] **【通规】12.11a 补给站销毁 `dump_blow_actions.gd`**
- [x] **【通规】16.0b/c 环形工事修建/降低 `hedgehog_actions.gd`**
- [x] **【通规】5.7b 预备释放 `mode_actions.gd::plan_release_reserve`**
- [x] **【通规】13.8 空军基地修建/降低 `airbase_actions.gd`**（工兵 2 格内、定身、4T/免费、同回合每格一次）
- [x] **【通规】炮击 DG / 1/2 / 步损落盘、补给站销毁、预备释放、延补队初设入网、运输点装载/卸载/合并/拆分、转延补队/翻回、铁路运输/换轨**（均见上方明细与矩阵）。

## Web 动作矩阵验收缺口（2026-12-20，对照 `D:\OCS\smolensk\docs\环节-UI-缺口清单.md`）

> 口径：`已完成`＝有运行时函数/命令并有回归或冒烟证据；`部分`＝主路径可用，原文分支或 UI 未齐；`未接`＝只有纯判据/测试或完全没有运行时入口。**本表未全部变为已完成前，不得再说“通规集全部完成”。** 集别列标明该项归通规集还是专规集。

| Web 动作键 | 集别 | 状态 | Godot 现状与剩余缺口 |
|---|---|---|---|
| `air.refit` | 通规 | 已完成 | 基地/空军盒整备窗口与回归；盒组预选全部候选 |
| `air.baseReduce` | 通规 | 已完成 | 右键空军基地降低一级（需 >1 级、同回合每格一次、免费）；升级/修建走 `move.construction` |
| `rein.arrival` | 通规 | 已完成 | 增援到达落位窗、到达移除 |
| `rein.supplyArrival` | 通规（剧本表在 D） | 部分 | 可变增援 SP 落边缘源已接；固定增援 SP 到达流程未单列 |
| `rein.rebuild` | 通规 | 已完成 | 重建窗与运行时 |
| `rein.formationDraw` | 专规/作品层 | 未接 | 剧本增援编队抽移/重新落点未接（增援表与落点规则属本作） |
| `rein.specialRepl` | 通规 | 已完成 | 特殊补员选择/返场 |
| `rein.frontalReserves` | 专规 2.3c | 未接 | 方面军预备队未接流程 |
| `move.breakout` | 通规 12.8e | 未接 | 突围判定未接战斗/移动流程 |
| `move.modeChange` | 通规 | 已完成 | 开拔前翻面、初设格内调整；反应/进击阶段释放本方预备（永久移除预备标记、本阶段置已释放旗标，换段/换方/换回合清除；反应半 MA、进击全 MA） |
| `move.consolidate` | 通规 13.9 | 已完成 | §13.9 四型整编：L1 `consolidation_actions.gd` + 斯摩棱斯克 `consolidation_options`/`consolidate` 薄封装与 `consolidate` 会话命令；1–3 型仅本方增援阶段、4 型任何阶段；13.9-2/3 从死亡堆按 `formation` 换入；专规 3.3d 轴心多单位编队否决（飞机豁免）；右键「· 整编」抽屉按规划器选项列按钮，`ActionUI.consolidation_choice` 可直接复用 |
| `move.order` | 通规 6.x | 已完成 | 6.x 普通地面移动：`move_plan` 预览与 `move_unit` 落位（MP/燃料/ZOC 停顿/进格控制/夺取），三阶段按 `Activity.can_move` 与模式预算许可；对应 Web `beginMoveFor()` |
| `move.overrun` | 通规 §8.0 | 未接 | 超越判定未接运行时与 UI |
| `move.railTransport` | 通规 13.x | 已完成 | 铁路寻路、轨距/敌占/ZOC 检查、运力扣减、终点落位、右键选目标 |
| `move.railConversion` | 通规 13.3f/13.3g | 已完成 | 13.3f/13.3g：普通移动进入铁路格自动换轨（按格计 min(4,MA) 额度、不耗额外 MP/SP）；战斗面或 DG 朝战斗面、敌 ZOC 拒绝、按单位/格记账；铁路修理单位战斗模式可铁路运输、任意铁路格上下车、卸货保留剩余 MA、不能经新换轨格接力；`advance()` 清零阶段账；Railhead 随换轨网络推导并绘出“端”标记 |
| `move.loadUnload` | 通规 13.4 | 部分 | 运输点数装载/卸载已接；空运装卸/容量未接 |
| `move.construction` | 通规 13.8 + 专规 3.5 | 部分 | 空军基地修建（工兵 2 格内、未移动、4T，跑道升级 3T 判据）/降低已接（通规）；运输破坏标记（通规）；施工标记（桥梁/简易机场，专规 3.5）未接 |
| `move.hedgehog` | 通规 16.0 + 专规 1 级封顶 | 已完成 | 环形工事修建/降低：本地 1RE 战斗模式未移动单位或 2 格内工程单位（HQ `engineering_when_combat` 按 13.8a），步行 MP 2 格，修建 2SP/8T、降低免费，同格每回合 ±1 级，专规 1 级封顶与印刷永久工事不可降均由 `hedgehogBuild`/`hedgehogReduce` 否决；动态等级并入 `fortLevel` 供战斗/轰炸/格信息与地图徽记 |
| `move.breakdown` | 通规 20.0 | 未接 | 拆分创建未接（与运输点拆分不是同一动作） |
| `move.dumpBlow` | 通规 12.11a | 已完成 | 12.11a 补给站销毁：本方移动/反应/进击阶段，每阶段每站一次，1d6 查 25/50/75/100% 表按 T 取整，目标默认为全部整 SP（余数 T 与运输点数不受影响）；支持 `requestedTokens` 部分销毁；记账用 `state.dumpBlowAttempts`（按回合/阶段/行动方盖戳），结果由右键菜单“销毁补给站”与最小确认抽屉触发 |
| `move.extenderConvert` | 通规 12.7 / 9.14d | 已完成 | 5 点组成延补队/翻回运输点，右键自动凑行；§9.14d 崩溃：进格遇敌延补队与主动 `extender-collapse` 命令共用 `ExtenderActions.collapse_outcome`，位移到合法落点翻面，无合法落点原地翻面掷 §9.14c 夺取表 |
| `barrage.declare` | 通规 §10 | 部分 | 预览/观察员/付款/开火已接；设施/机场/港口轰炸、独立 RE 炮兵、弹药缓存未接 |
| `combat.declare` | 通规 §9 | 部分 | 基础 declare/roll/settle/retreat/advance 已接；地形声明、奇袭、特殊战斗、9 步状态机未接 |
| `supply.recovery` | 通规 12.10 | 已完成 | `InternalStocks` 恢复成本（单军力 Low 2T / 多军力按存活 RE 最低 2T，Exhausted 两倍）与整批恢复规划；`SupplyActions.recovery_duties/plan_recovery`、`supply-recover` 命令、补给抽屉恢复步骤条；不足全额耗尽 T、Exhausted 够 Low 先降 Low、余数记浪费 |
| `supply.draw` | 通规 §12 | 已完成 | 完整补给阶段：`open` 断补 HQ 标记/缓存清账 → `recovery_duties/recover` 储备恢复（12.10e）→ `assess` 逐单位评估 → §12.6c `eat_sources/eat` 吃地图供养（逐单位/整堆，按来源组已供养 RE 增量计 T）→ `groups/choose/assign` 断补组付款来源与损耗分配 → `close` 收口；`Supply.groups/choose/eat/recover/close` 返回规划摘要，`open/close` 随阶段切换自动调用 |
| `supply.fuel` | 通规 | 已完成 | 单位供油窗与付款来源 |
| `supply.attrition` | 通规 §12 | 已完成 | 断补损耗分配窗与落盘 |
| `reserve.release` | 通规 5.7b | 已完成 | 5.7b：反应阶段非阶段方 / 进击阶段阶段方右键释放本方盘上预备；`mode_actions.gd::plan_release_reserve` + `reserve-release` 命令 + 换段清除已释放旗标 |
| `exclusive.forage` | 通规 12.6c 形状 + 专规 1.7/21.10 | 已完成 | 专规 1.7/21.10 补给缓存就地取给：`supply_actions.gd::forage_options/plan_forage` + 运行时 `forage_options/forage` + `supply-forage` 命令 + 界面吃缓存入口与夹具断言 |
| `exclusive.panzerObligation` | 专规 3.4/3.4a/3.4b | 部分 | 投 DG/补给归组已接；完整装甲义务窗口未齐（仅本作） |
| `air.mission` | 通规 §14–§15 | 部分 | 轰炸与运输破坏落点已接；运输/转场/低空扫射/战斗机扫场/空投/拦截空战/防空/返航落点未接 |

## 对局 UI 对齐（2026-12-20 / 21）

- [x] 通规窗口极简化、算子图片阵列化：单位、补给支付、断补损耗、战斗补给/战果/撤退/推进、整备、盒组、增援/补员/重建/弹药等窗口均改为算子图片或按钮点选，不再使用下拉/勾选表单或说明段落。
- [x] 空军任务窗：任务类型按钮条（`ActionUI.chips`）、激活飞机图片阵列、目标格点击、航程/强度预览、计划拒绝一行提示；`trainbusting` 执行时落地运输破坏标记并新增回归。
- [x] 顶栏补齐 `开始台` 返回；战果窗补 `攻 / 守` 战力读数；盒组整备阶段预选全部可整备飞机并按选择提交。
- [x] 单位右键菜单补齐运输点数装载/卸载/合并/拆分/转延补队/翻回、铁路运输（点目标格）；极简按钮，无说明段落；铁路修理单位普通移动自动换轨，原手动「换轨」按钮已于 2026-12-21 移除。
- [x] 后续补齐（补给阶段）：通规 `ActionUI.supply_recovery_label/supply_status/supply_recovery_command/supply_eat_command` + `table.gd` 补给抽屉储备恢复步骤条、逐单位吃地图与整堆供养；`table.gd::_show_context` 接通右键菜单 `picked` 信号（`_on_context_picked` 调用 `item.action`），修复右键菜单点击无效。
- [x] 后续补齐（补给阶段 · 规则）：`SupplyActions` 的 `plan_open/plan_recovery/recovery_duties/assess/feeding_cost_t/eat_sources/plan_eat/plan_close`、`ExtenderActions.collapse_outcome/plan_collapse`、`movement_actions` 进格 9.14d 共用崩溃判定；`match_session.gd` 分发并校验 `supply-recover`、`supply-eat`、`extender-collapse`；`Supply._apply` 返回规划摘要。
- [x] 本轮补齐：延补队初设入补给网络（原 `state.extenders` 恒空导致初设延补队无效）、运输点 `definitionId` 与马车 MA=10（原硬编码 45 且无图）、剧本1换轨走廊落边与补给网络轨距、铁路运输/换轨/运输点装卸/合并拆分/延补队生成翻回、右键菜单入口；空军基地修建/降低（工兵 2 格内、定身、4T/免费、同回合每格一次）及右键入口。
- [x] 后续补齐：环形工事修建/降低 `hedgehog_actions.gd`（L1 规划器 + 斯摩棱斯克 `hedgehog-work` 命令/右键菜单/动态 `state.hedgehogs` 与 `hedgehogLedger`；印刷永久工事与 1 级封顶走专规否决；HQ 工程能力按 13.8a 战斗面判定；动态等级接入 `fortLevel`、HUD 与地图“环”徽记）。
- [x] 后续补齐：补给站销毁 `dump_blow_actions.gd`（L1 规划器 + 斯摩棱斯克 `dump-blow` 命令、`dump_blow_options`/`dump_blow` 薄封装、`state.dumpBlowAttempts` 阶段盖戳记账、补给站格右键“销毁补给站”与极简确认抽屉；随机骰面经 `state.rng` 推进并写入 patch）。
- [x] 后续补齐：预备释放 `mode_actions.gd::plan_release_reserve`（5.7b；L1 只读规划 + 斯摩棱斯克 `reserve-release` 命令、`reserve_release_options`/`release_reserve` 薄封装、反应/进击阶段己方预备单位右键“释放预备”；`advance()` 换段时清除 `released` 旗标）。
- [x] 后续补齐：整编 §13.9（`consolidation_actions.gd` L1 规划器 + `consolidate` 命令 + 右键「· 整编」抽屉；四型合并、死亡堆编队身份记录与 3.3d 否决；`ActionUI.consolidation_choice` 归通规 UI 共享层）。
- [x] 后续补齐：轨距转换与铁路修理单位 `rail_actions.gd`（2026-12-21 通规 13.3f/13.3g：`plan_entered_conversions` 普通移动走过即换轨并按格/单位记账；`plan_repair_auto_convert` 限当前进入格；铁路运输战斗模式资格、任意铁路格上下车、登车前最多半 MA、13.3g-B 保留剩余 MA、13.3g-A 接力拒绝；`derive_rail_heads` 由已换轨网络与补给源推导 Railhead 端头并在 `Match.start`/换轨后重算 `state.railHeads`；`advance()` 清零阶段账；右键手动「换轨」移除，地图绘“端”标记；夹具 `ACTIONS 277`、运行时 `TOTAL 444`）。
- [x] **通规 UI 共享层（2026-12-21）**：见「架构收口」与 [`通规UI复用层.md`](通规UI复用层.md)。斯摩棱斯克盘面不再持有 v32 壳文件，只注入双方/棋子工厂/落点；`check-series-ui.ps1` 通过（4 个共享文件无作品引用与专规词）；`series_ui_cases.gd` 138 checks / 0 fail；`smoke_smol_ui.gd` 零脚本错误。
- [x] 回归：`TOTAL ok=525 fail=0`（`smolensk_runtime_cases` 219）；通规动作夹具 `ACTIONS ok=399 fail=0`；`MATCH_SESSION ok=37 fail=0`；`SERIES_RUNTIME ok=104 fail=0`；`series_ground_move` 28 / 0；通规 UI 夹具 `series_ui_cases` 152 / 0；`tools/check-actions.ps1`、`tools/check-series-ui.ps1`、`tools/check-scenarios.ps1`、`tools/check-judgements.ps1` 通过；UI 冒烟 `SMOKE OK scenario=01-smolensk-campaign actor=axis`、`smoke_dump_ui.gd` `DUMP UI OK`、`smoke_reserve_ui.gd` `RESERVE UI OK`。
- 仍依赖引擎未实现规则、暂无法提供的 Web 窗口见上一节动作矩阵：完整战斗 9 步、空军拦截/空战/防空/空运装卸/空投返航落位、超堆叠处理、施工标记、方面军预备队、增援编队抽移等。

## 验收与门禁

- 回归入口（斯摩棱斯克运行时）：`Godot_v4.7.2-stable_win64_console.exe --headless --path E:\godot\OCS_EASTERN --script E:\OCS\工作文件\check_smol_tests.gd`
- 通规动作夹具：`E:\OCS\工作文件\check_series_actions.gd`（`ACTIONS ok=399 fail=0`）；通规 UI 夹具：`E:\OCS\工作文件\check_series_ui.gd`（152 checks / 0 fail，不加载 `works/`）；通规地面移动夹具 `tests/cases/series_ground_move_cases.gd`（28 checks / 0 fail，经生产路径 `GroundMoveActions.plan_move` 驱动）；会话适配器 `tests/cases/match_session_cases.gd`（37 checks / 0 fail）。
- 静态门禁：`tools/check-actions.ps1`（18 个 L1 规划器）、`tools/check-series-ui.ps1`（4 个通规 UI 文件）、`tools/check-scenarios.ps1`、`tools/check-judgements.ps1`（298 条零引用白名单，已通过）、`tools/check-master-discipline.ps1`（23 条既有违规，非本轮引入）。
- 当前基线：525 checks / 0 fail（2026-12-21，`smolensk_runtime_cases` 219 checks）；通规动作 399 checks / 0 fail；通规 UI 152 checks / 0 fail；`MATCH_SESSION` 37 checks / 0 fail；UI 冒烟 `SMOKE OK`。
- 每项修复需新增至少一条能区分旧实现的断言；不改无授权范围，不运行 `ai-selfplay`。通规项必带「不加载作品」的夹具；专规项必带真实斯摩棱斯克开局→命令→状态断言。