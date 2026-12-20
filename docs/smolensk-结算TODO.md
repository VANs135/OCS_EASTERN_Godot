# 斯摩棱斯克 Godot vs Web 结算 TODO

2026-12-20 建立。对照基准：Web 版 `D:\OCS\smolensk\src\engine\`（完整结算引擎，约 1.5MB）与 Godot `works/smolensk/runtime/`、`works/smolensk/rules/`、`scripts/rules/series/`。规则口径以 OCS v4.3 与 Smolensk Living Rules 1.1 原文为准，Web 只作实现对照。

> 工作原则：后续参考 Web 版斯摩棱斯克，主要是复用其**交互设计与 UI 设计**；规则实现可以参考 Web 的代码结构，但凡与 OCS v4.3 / Smolensk Living Rules 1.1 原文不符合的，一律按规则原文改，不把 Web 的简化或偏差当标准。

## 架构收口（2026-12-20，进行中）

- [x] 通规动作规划器层落地：`scripts/rules/series/actions/`（运输点装卸/合并/拆分、延补队转/翻、铁路运输/换轨、空军基地施工、环形工事修建/降低、补给站销毁（§12.11a）、翻面与初设调整、燃料付款与加油、补给网络快照装配、地面移动规划与进格结算、补给阶段断补追溯/吃缓存/损耗分配/收口、空军任务宣布与执行、飞机整备与盒整备、地面炮击预览/执行/结果码落盘、地面战斗宣布/候选/预览与战力、掷骰与战斗补给付款、战果结算/撤退/战后推进），只读 `context.state` 返回 `patch`（纯查询型规划器返回只读计划）；`match.gd`、`supply.gd`、`air_planning.gd` 与 `land_combat.gd` 保留同名薄封装与命令接口。
- [x] 通用夹具：`tests/cases/series_action_planners_cases.gd`（277 checks，不加载 `works/`，含规划前后状态不变断言）；静态门禁 `tools/check-actions.ps1`（17 个规划器）；斯摩棱斯克基线 `444 checks / 0 fail`，UI 冒烟 `SMOKE OK`。
- [x] 边界文档：`docs/通规动作层边界.md`，并同步 `docs/东线架构路线.md`。
- [x] 阶段 3 收口：已实现的通规执行链已抽取完毕（含盘面契约与格号距离委托 `contracts/board.gd`）；`arrivals.gd` / `rebuild.gd` / `special_repl.gd` / `variable_reinforcement.gd` 属斯摩棱斯克剧本表与 `game` 对象适配，留在作品层；工程/工事中，空军基地、环形工事与补给站销毁已落 L1 规划器（`airbase_actions.gd` / `hedgehog_actions.gd` / `dump_blow_actions.gd`），施工标记、运输破坏/桥梁施工等仍待按同一形态实现。
- [x] 阶段 4：第二作品试点——`ground_move_actions.gd` 接入 `works/tfb/runtime/match.gd` 与 `works/crimea/runtime/match.gd` 的 `move-ground`，由 `series_runtime_cases.gd` 的 TFB/Crimea 实库链路与 `tools/check-actions.ps1` 门禁验证。
- 说明：`check-scenarios.ps1` 通过；`check-judgements.ps1` 通过（301 条白名单）；`check-master-discipline.ps1` 仍有 23 条既有违规（位于 `works/smolensk/runtime`、`view/table.gd` 的具体日期/剧本号，非本轮引入）。

## P0：结算正确性

- [x] **P0-1 炮击战果落盘**
  - 现状：原 `match.gd::_apply_barrage_code()` 把 DG 写到无人读取的 `state.dg`；`1/2` 取整骰按奇数判损；减步未更新 `stepsLost`；重复写入 `destroyedByEnemy`。
  - 已修：`barrage_resolution.gd::outcome_code()` 解析 `-` / `DG` / `#` / `1/2` / `[1/2]`（1/2 掷骰 4–6 损 1 步，环形工事 ≥3、飞机轰炸、无观察员、战略轰炸时 `[1/2]` 直接 DG）；`match.gd::_apply_barrage_code()` 用 `Modes.disorganize_hex()` 把 DG 落到目标格全部敌方战斗单位，并同步 `steps` / `stepsLost`。
  - 验收：新增 10 条回归，`340 checks / 0 fail`。
- [ ] **P0-2 炮击完整交互（部分完成）**
  - 现状：`match.gd` 已拆出 `artillery_barrage_preview()`；开火前完整校验阶段、射程、炮兵未行动、目标有敌战斗单位、苏军同格限制、本阶段该格未轰炸，并返回强度/初始列/移位后列/密度/各项修正/费用/可用补给来源。`unit_stats()` 补回模式射程字段，修复炮兵候选与射程判断此前为空的问题。
  - 已完成：按 §10.0b 自动判定与目标相邻的友方战斗单位观察员并把无观察员 -3 列计入修正；按 §10.0e 限制地面炮兵仅在 Reaction / Combat / Exploitation 阶段开火，并记录每阶段每格一次轰炸额度；支持选择付款来源；复位/掷骰/结算沿用既有落盘。
  - UI：`table.gd` 炮兵窗口改为极简两段（炮兵 → 目标 → 补给）：地图高亮可打目标格，点格后显示目标/强度/列位/费用/观察员/有效修正，来源以紧凑按钮选择后点「开火」，无说明段落。
  - 仍缺：目标方分配损失窗口；设施/机场/港口/战略目标轰炸；独立 RE 炮兵与多炮兵合打界面；弹药缓存支付；步骤条级会话状态机（当前由预览+确认两步完成）。
  - 验收：新增 7 条炮击交互回归，当前 `347 checks / 0 fail`。
- [ ] **P0-3 陆战接入战斗补给通规模块（部分完成）**
  - 现状：`land_combat.gd` 预加载 `combat_supply.gd` 却手写共同补给源；攻方按整组共同源付款，守方只取一个共同源；未接 §12.10g 内部库存与逐单位付款。
  - 已完成：战斗补给账本与逐单位付款已随 `roll` 迁入 L1 `scripts/rules/series/actions/combat_actions.gd`（内嵌 `CombatLedger`，只读 context，扣款写进 patch）；`LandCombat.roll()` 支持逐单位 `attack_payments` / `attack_internal` 与 `defense_payments` / `defense_internal`，旧单源参数保持兼容；账本先记本地副本，掷骰与双方供应都成功后才写 patch，失败不漏扣。
  - 仍缺：单位内部库存字段/恢复与在 UI/会话层透出付款计划；`declare()` 的 `defenseOptions` 枚举；`defend_with_supply` 的守方不给补给战力折减验收用例。
  - 验收：新增 5 条回归（缺枚攻方付款被拒且不扣、多源攻方 + 守方付款分别扣源）。
- [ ] **P0-4 陆战完整流程**
  - 现状：`land_combat.gd` 只有 declare / roll / settle / retreat / advance。
  - 缺口（对照 `battle.ts`、`combat-interaction.ts`、`special-combat.ts`、`overrun.ts`、`breakout.ts`）：战斗编成复核、守方地形声明、反坦克倍率与战斗力修正、奇袭、战斗选项分配/拆分、对补给站/运输/延补队/空军基地/环形工事的特殊战斗、超限攻击、突围、9 步交互状态机。
  - 验收：按 §9.3–§9.14、§8.0、附则拆分逐项补函数与用例。
- [~] **P0-5 补给网络与补给阶段（延补队网络已接通，完整补给阶段未完成）**
  - 现状：`board.gd::supply_network()` 只传固定补给源、控制格、HQ；不传 `extenders`；`supply.gd` 只有首次断补 HQ 的补给缓存续补与断补堆叠掷损耗。
  - 已完成：`board.supply_network()` 从盘面运输算子识别 `supply_extender`（按当前格、印值 MA 射程、移动类型）并合入 `state.extenders`，剧本初设延补队算子现在确实进入补给网络；`convert_extenders()` 生成/`split_extender()` 翻回可在移动阶段执行。
  - 仍缺：延补队坍塌/连锁（§12.7 未只做组成+翻回）；§12.6c 吃地图（从可达补给站/HQ 耗 1T 喂 ≤2 RE）；§12.10 内部储备恢复；§12.11 补给站破坏；补给阶段完整 `assess/selectSource/pickup/resolveOos` 流程；延补队被战斗/崩溃时的自动移除。
  - 验收：原有 3 条回归仍在；本轮新增延补队初设入网、装载/卸载/合并/拆分、转延补队/翻回、铁路运输/换轨、空军基地修建/降低等回归（`TOTAL ok=381 fail=0`）。

## P1：链路与规模缺口

- [ ] **P1-1 空军非轰炸任务**
  - `execute_air_mission()` 对 `transport`、`base-transfer`、`hip-shoot`、`fighter-sweep`、`air-drop`、`trainbusting` 只记任务并置 inactive；无空战、拦截、防空炮火、返航/转场落位、空运装卸、空投、运输破坏落点效果。
  - 对照 `air-interaction.ts`、`air-mission.ts`、`air.ts`、`air-supply.ts`、`air-cargo*.ts`、`air-unit-movement.ts`。
- [~] **P1-2 铁路与运输（已补水陆铁路与运输点数基础动作，仍有缺口）**
  - 已完成（2026-12-20）：剧本初设 `convertedAxisRails.runs` 落为 `convertedRailEdges`，并在地图补给网络按标准轨/宽轨判定；`rail_transport()` 沿可用轨距铁路寻路、检查登车/卸货格与敌 ZOC/占格、按 `RailTransport.capacity_cost()` 扣 `railCapRemaining` 并把单位落到终点；运输点数 `transport_load/unload/merge/split`、`convert_extenders/split_extender`（5 点组成、半额 MA、翻回原面额）已接入命令与单位右键菜单；`opening.gd` 运输点带 `definitionId` 且马车 MA=10。
  - 已完成（2026-12-21）：通规 13.3f/13.3g 轨距转换与铁路修理单位全链补齐。`RailActions.plan_entered_conversions` 在 `MovementActions.plan_move_unit` 普通移动路径上逐格自动换轨（不耗 SP/额外 MP、逐格计 min(4, MA) 额度、按单位/格分别记账、敌方 ZOC 不可抵消拒绝、须战斗模式或 DG 朝战斗面、非战斗面不改轨）；`plan_repair_auto_convert` 保留为同核心裁判入口并限制只能补录单位当前进入的格；铁路运输允许战斗模式铁路修理单位、13.3g-C 任意铁路格登车/卸货、13.3e-1 登车前最多半 MA、13.3g-B 卸货后保留剩余 MA（普通单位仍定身），途经本阶段新换轨格则记 `railRepairLeapfrog` 并在后续换轨按 13.3g-A 拒绝接力；`advance()` 换阶段清零换轨额度/已换轨格/接力标记；`RailActions.derive_rail_heads` 由已换轨网络与补给源推导 Railhead 端头，初设端头作交叉口钉点，`Match.start` 与每次 `convertedRailEdges` 落盘后自动重算 `state.railHeads`，地图绘出“端”标记；右键手动「换轨」按钮已移除（普通移动自动触发）。
  - 仍缺：`railCap` 对增援铁路到达的扣减与免费铁路到达；运输点被空运/海运与铁路运力细则；轨道容量复线/运输破坏区的 UI 预览；单位右键菜单对运输点组合的显式勾选（当前自动凑 5 点）。
  - 对照 `rail.ts`、`rail-supply.ts`、`special-combat.ts::planTransportSplit`。
- [ ] **P1-3 初设与增援**
  - `opening.gd` 条件落点取第一个基地/HQ，找不到退回活动区首尾格；formationDraw 移位自行扫公路。对照 `setup.ts`。
  - 方面军预备队 `SovietRules.frontal_reserve()` 未接流程；免费铁路到达与 `railCap` 扣减未接。
- [ ] **P1-4 工程与合并**
  - `axis_rules.gd::construction_plan()` 只是判定，没有建造/拆除动作；无空军基地/工事施工、无 `consolidation.ts` 合并流程。
- [ ] **P1-5 天气与胜负**
  - `advance()` 天气只产出空中 `limited/normal`，地面写死 `good`，`board.cost()` 未传天气；对照 `weather.ts` 地面/飞行双轨。
  - `victory.gd` 只保留核心判定，VP 明细/累计与 Web 版差距待逐项核对。

## Web 动作矩阵验收缺口（2026-12-20，对照 `D:\OCS\smolensk\docs\环节-UI-缺口清单.md`）

> 口径：`已完成`＝有运行时函数/命令并有回归或冒烟证据；`部分`＝主路径可用，原文分支或 UI 未齐；`未接`＝只有纯判据/测试或完全没有运行时入口。**本表未全部变为已完成前，不得再说“通规集全部完成”。**

| Web 动作键 | 状态 | Godot 现状与剩余缺口 |
|---|---|---|
| `air.refit` | 已完成 | 基地/空军盒整备窗口与回归；盒组预选全部候选 |
| `air.baseReduce` | 已完成 | 右键空军基地降低一级（需 >1 级、同回合每格一次、免费）；升级/修建走 `move.construction` |
| `rein.arrival` | 已完成 | 增援到达落位窗、到达移除 |
| `rein.supplyArrival` | 部分 | 可变增援 SP 落边缘源已接；固定增援 SP 到达流程未单列 |
| `rein.rebuild` | 已完成 | 重建窗与运行时 |
| `rein.formationDraw` | 未接 | 编队抽移/重新落点未接 |
| `rein.specialRepl` | 已完成 | 特殊补员选择/返场 |
| `rein.frontalReserves` | 未接 | 方面军预备队未接流程 |
| `move.breakout` | 未接 | 突围判定未接战斗/移动流程 |
| `move.modeChange` | 已完成 | 开拔前翻面、初设格内调整；反应/进击阶段释放本方预备（永久移除预备标记、本阶段置已释放旗标，换段/换方/换回合清除；反应半 MA、进击全 MA） |
| `move.order` | 已完成 | 6.x 普通地面移动：`move_plan` 预览与 `move_unit` 落位（MP/燃料/ZOC 停顿/进格控制/夺取），三阶段按 `Activity.can_move` 与模式预算许可；对应 Web `beginMoveFor()` |
| `move.overrun` | 未接 | 超越判定未接运行时与 UI |
| `move.railTransport` | 已完成 | 铁路寻路、轨距/敌占/ZOC 检查、运力扣减、终点落位、右键选目标 |
| `move.railConversion` | 已完成 | 13.3f/13.3g：普通移动进入铁路格自动换轨（按格计 min(4,MA) 额度、不耗额外 MP/SP）；战斗面或 DG 朝战斗面、敌 ZOC 拒绝、按单位/格记账；铁路修理单位战斗模式可铁路运输、任意铁路格上下车、卸货保留剩余 MA、不能经新换轨格接力；`advance()` 清零阶段账；Railhead 随换轨网络推导并绘出“端”标记 |
| `move.loadUnload` | 部分 | 运输点数装载/卸载已接；空运装卸/容量未接 |
| `move.construction` | 部分 | 空军基地修建（工兵 2 格内、未移动、4T，跑道升级 3T 判据）/降低已接；运输破坏标记、施工标记（桥梁/简易机场）未接 |
| `move.hedgehog` | 已完成 | 环形工事修建/降低：本地 1RE 战斗模式未移动单位或 2 格内工程单位（HQ `engineering_when_combat` 按 13.8a），步行 MP 2 格，修建 2SP/8T、降低免费，同格每回合 ±1 级，专规 1 级封顶与印刷永久工事不可降均由 `hedgehogBuild`/`hedgehogReduce` 否决；动态等级并入 `fortLevel` 供战斗/轰炸/格信息与地图徽记 |
| `move.breakdown` | 未接 | 拆分创建未接（与运输点拆分不是同一动作） |
| `move.dumpBlow` | 已完成 | 12.11a 补给站销毁：本方移动/反应/进击阶段，每阶段每站一次，1d6 查 25/50/75/100% 表按 T 取整，目标默认为全部整 SP（余数 T 与运输点数不受影响）；支持 `requestedTokens` 部分销毁；记账用 `state.dumpBlowAttempts`（按回合/阶段/行动方盖戳），结果由右键菜单“销毁补给站”与最小确认抽屉触发 |
| `move.extenderConvert` | 已完成 | 5 点组成延补队/翻回运输点，右键自动凑 5 点 |
| `barrage.declare` | 部分 | 预览/观察员/付款/开火已接；设施/机场/港口轰炸、独立 RE 炮兵、弹药缓存未接 |
| `combat.declare` | 部分 | 基础 declare/roll/settle/retreat/advance 已接；地形声明、奇袭、特殊战斗、9 步状态机未接 |
| `supply.recovery` | 未接 | 补给恢复/内部储备恢复未接 |
| `supply.draw` | 部分 | 补给支付与首次断补 HQ 缓存续补；完整补给阶段抽取未接 |
| `supply.fuel` | 已完成 | 单位供油窗与付款来源 |
| `supply.attrition` | 已完成 | 断补损耗分配窗与落盘 |
| `reserve.release` | 已完成 | 5.7b：反应阶段非阶段方 / 进击阶段阶段方右键释放本方盘上预备；`mode_actions.gd::plan_release_reserve` + `reserve-release` 命令 + 换段清除已释放旗标 |
| `exclusive.forage` | 已完成 | 专规 1.7/21.10 补给缓存就地取给：`supply_actions.gd::forage_options/plan_forage` + 运行时 `forage_options/forage` + `supply-forage` 命令 + 界面吃缓存入口与夹具断言 |
| `exclusive.panzerObligation` | 部分 | 投 DG/补给归组已接；完整装甲义务窗口未齐 |
| `air.mission` | 部分 | 轰炸与运输破坏落点已接；运输/转场/低空扫射/战斗机扫场/空投/拦截空战/防空/返航落点未接 |

## 对局 UI 对齐（2026-12-20）

- [x] 通规窗口极简化、算子图片阵列化：单位、补给支付、断补损耗、战斗补给/战果/撤退/推进、整备、盒组、增援/补员/重建/弹药等窗口均改为算子图片或按钮点选，不再使用下拉/勾选表单或说明段落。
- [x] 空军任务窗：任务类型按钮条、激活飞机图片阵列、目标格点击、航程/强度预览、计划拒绝一行提示；`trainbusting` 执行时落地运输破坏标记并新增回归。
- [x] 顶栏补齐 `开始台` 返回；战果窗补 `攻 / 守` 战力读数；盒组整备阶段预选全部可整备飞机并按选择提交。
- [x] 单位右键菜单补齐运输点数装载/卸载/合并/拆分/转延补队/翻回、铁路运输（点目标格）；极简按钮，无说明段落；铁路修理单位普通移动自动换轨，原手动「换轨」按钮已于 2026-12-21 移除。
- [x] 本轮补齐：延补队初设入补给网络（原 `state.extenders` 恒空导致初设延补队无效）、运输点 `definitionId` 与马车 MA=10（原硬编码 45 且无图）、剧本1换轨走廊落边与补给网络轨距、铁路运输/换轨/运输点装卸/合并拆分/延补队生成翻回、右键菜单入口；空军基地修建/降低（工兵 2 格内、定身、4T/免费、同回合每格一次）及右键入口。
- [x] 后续补齐：环形工事修建/降低 `hedgehog_actions.gd`（L1 规划器 + 斯摩棱斯克 `hedgehog-work` 命令/右键菜单/动态 `state.hedgehogs` 与 `hedgehogLedger`；印刷永久工事与 1 级封顶走专规否决；HQ 工程能力按 13.8a 战斗面判定；动态等级接入 `fortLevel`、HUD 与地图“环”徽记）。
- [x] 后续补齐：补给站销毁 `dump_blow_actions.gd`（L1 规划器 + 斯摩棱斯克 `dump-blow` 命令、`dump_blow_options`/`dump_blow` 薄封装、`state.dumpBlowAttempts` 阶段盖戳记账、补给站格右键“销毁补给站”与极简确认抽屉；随机骰面经 `state.rng` 推进并写入 patch）。
- [x] 后续补齐：预备释放 `mode_actions.gd::plan_release_reserve`（5.7b；L1 只读规划 + 斯摩棱斯克 `reserve-release` 命令、`reserve_release_options`/`release_reserve` 薄封装、反应/进击阶段己方预备单位右键“释放预备”；`advance()` 换段时清除 `released` 旗标）。
- [x] 后续补齐：轨距转换与铁路修理单位 `rail_actions.gd`（2026-12-21 通规 13.3f/13.3g：`plan_entered_conversions` 普通移动走过即换轨并按格/单位记账；`plan_repair_auto_convert` 限当前进入格；铁路运输战斗模式资格、任意铁路格上下车、登车前最多半 MA、13.3g-B 保留剩余 MA、13.3g-A 接力拒绝；`derive_rail_heads` 由已换轨网络与补给源推导 Railhead 端头并在 `Match.start`/换轨后重算 `state.railHeads`；`advance()` 清零阶段账；右键手动「换轨」移除，地图绘“端”标记；夹具 `ACTIONS 277`、运行时 `TOTAL 444`）。
- [x] 回归：`TOTAL ok=444 fail=0`（运行时 138 条，较上轮 +15 条）；通规动作夹具 `ACTIONS ok=277 fail=0`（较上轮 +15 条）；`MATCH_SESSION ok=27 fail=0`；`SERIES_RUNTIME ok=104 fail=0`；`tools/check-actions.ps1` 通过；UI 冒烟 `SMOKE OK scenario=01-smolensk-campaign actor=axis` 通过。
- 仍依赖引擎未实现规则、暂无法提供的 Web 窗口见上一节动作矩阵：完整战斗 9 步、完整补给阶段、空军拦截/空战/防空/空运装卸/空投返航落位、超堆叠处理、施工标记/合并、方面军预备队、增援编队抽移等。

## 验收与门禁

- 回归入口：`Godot_v4.7.2-stable_win64_console.exe --headless --path E:\godot\OCS_EASTERN --script E:\OCS\工作文件\check_smol_tests.gd`
- 当前基线：444 checks / 0 fail（2026-12-21，含新增轨距转换/铁路修理单位/端头推导 15 条运行时回归与 277 checks 通规动作夹具）。
- 每项修复需新增至少一条能区分旧实现的断言；不改无授权范围，不运行 `ai-selfplay`。