# 斯摩棱斯克 Godot vs Web 结算 TODO

2026-12-20 建立，2026-12-21 按「通规集 / 专规集」重排。对照基准：Web 版 `D:\OCS\smolensk\src\engine\`（完整结算引擎，约 1.5MB）与 Godot `works/smolensk/runtime/`、`works/smolensk/rules/`、`scripts/rules/series/`、`scripts/view/series_ui/`。规则口径以 OCS v4.3 与 Smolensk Living Rules 1.1 原文为准，Web 只作实现对照。

> 工作原则：后续参考 Web 版斯摩棱斯克，主要是复用其**交互设计与 UI 设计**；规则实现可以参考 Web 的代码结构，但凡与 OCS v4.3 / Smolensk Living Rules 1.1 原文不符合的，一律按规则原文改，不把 Web 的简化或偏差当标准。

## 集别划分（2026-12-21）

| 集别 | 位置 | 内容 | 能否跨作品复用 |
| --- | --- | --- | --- |
| **通规集 · 规则层（L1）** | `scripts/rules/series/`、`scripts/rules/series/actions/` | OCS v4.3 判据、印刷表、盘面契约、只读 `context` 返回 `patch` 的动作规划器 | 直接复用；作品差异只经 `context` 回调注入（见 [`通规动作层边界.md`](通规动作层边界.md)） |
| **通规集 · UI 共享层** | `scripts/view/series_ui/`（`series_theme.gd` / `series_icon.gd` / `series_shell.gd` / `series_action_ui.gd` / `series_barrage_ui.gd`） | v32 冷灰壳骨架、令牌、线图标、抽屉/浮窗/步骤条/堆叠条/右键菜单几何、动作窗零件、炮击窗口组件 | 直接复用；作品只注入 `sides` / `band` / `tileFactory` / `anchor_provider` / `gearItems`（见 [`通规UI复用层.md`](通规UI复用层.md)） |
| **专规集 / 作品层（L2）** | `works/smolensk/rules/`、`works/smolensk/runtime/`、`works/smolensk/view/` | 斯摩棱斯克专规（2.3b/2.3c/2.4/3.3c/3.4/3.5/3.6/5.0/7.19/8.19 等）、结算状态机、剧本窗口内容、算子贴图 `counter_face.gd`、作品侧中文名 | 仅本作；交互形状可借共享层，规则语义、条款号、表值、专规窗口不得写入 `scripts/view/series_ui/` 或 L1 |
| **数据包（D）** | `works/smolensk/scenarios/` | 7 个剧本、初设、增援表、天气表、胜利阈值、盒组数量、战斗序列、地图库 | 仅本作 |

判定口径：
- 「换个作品还用吗？」用 → 通规集（判据进 L1；界面零件进 `scripts/view/series_ui/`）；仅换剧本还用 → L2 作品层；只是取值/排布 → D 数据包。
- 本轮登记为「通规」的 TODO 必须落在 L1 或 `scripts/view/series_ui/` 并配通用夹具/门禁；登记为「专规」的 TODO 不得反向塞进通规层。
- `tools/check-actions.ps1` 守 L1；`tools/check-series-ui.ps1` 守通规 UI 共享层（禁止 `works/`、`scripts/session`、作品名与专规词）。

## 架构收口（2026-12-20，进行中）

- [x] 通规动作规划器层落地：`scripts/rules/series/actions/`（运输点装卸/合并/拆分、延补队转/翻、铁路运输/换轨、空军基地施工、环形工事修建/降低、补给站销毁（§12.11a）、翻面与初设调整、燃料付款与加油、补给网络快照装配、地面移动规划与进格结算、补给阶段断补追溯/吃缓存/损耗分配/收口、空军任务宣布与执行、飞机整备与盒整备、地面炮击预览/执行/结果码落盘、地面战斗宣布/候选/预览与战力、掷骰与战斗补给付款、战果结算/撤退/战后推进），只读 `context.state` 返回 `patch`（纯查询型规划器返回只读计划）；`match.gd`、`supply.gd`、`air_planning.gd` 与 `land_combat.gd` 保留同名薄封装与命令接口。
- [x] 通用夹具：`tests/cases/series_action_planners_cases.gd`（588 checks，不加载 `works/`，含规划前后状态不变断言）；静态门禁 `tools/check-actions.ps1`（22 个规划器）；斯摩棱斯克基线 `669 checks / 0 fail`（runtime 363），会话 `54 checks / 0 fail`，通规 UI `218 checks / 0 fail`，UI 冒烟 `SMOKE OK`。
- [x] 边界文档：`docs/通规动作层边界.md`，并同步 `docs/东线架构路线.md`。
- [x] **通规 UI 共享层落地（2026-12-21）**：`works/smolensk/view/v32_theme.gd`、`v32_hud.gd`、`v32_icon.gd` 迁到 `scripts/view/series_ui/series_theme.gd`、`series_shell.gd`、`series_icon.gd` 并删除旧文件；新增 `series_action_ui.gd`（标题/键值行/棋子阵列/标签条/右键菜单/静态几何）。`series_shell.gd::build(map, config)` 以 `sides`（默认 `default_sides()` 轴心/苏军）、`band`、`tileFactory`、`gearItems`、`backLabel` 注入；`Table`（`works/smolensk/view/table.gd`）改为注入双方标签色、`_tray_tile`、`_tile_factory`（`counter_face.gd` 算子图）与 `screen_center` 落点，`_heading/_row/_kv/_rule/_grid/_tile/_add_action/_short_name/_show_context` 与炮击来源条、空军类型条均改走 `ActionUI`；`opening_trial.gd` 与 `counter_face.gd` 改引 `series_theme.gd`；顺带修复原 `reset_drawer("supply")` 只改宽度未贴右侧的既有缺陷（补给抽屉 364 宽）。新增 `docs/通规UI复用层.md`、门禁 `tools/check-series-ui.ps1`、夹具 `tests/cases/series_ui_cases.gd`（218 checks，不加载 `works/`）。`ActionUI.consolidation_choice` 提供 §13.9 整编选项行→按钮文案与通用命令形状（`consolidate` 的 unitId/removeId 或 unitId/deadIndex），其它作品照此实现会话命令即可复用整编窗口。
- [x] 阶段 3 收口：已实现的通规执行链已抽取完毕（含盘面契约与格号距离委托 `contracts/board.gd`）；`arrivals.gd` / `rebuild.gd` / `special_repl.gd` / `variable_reinforcement.gd` 属斯摩棱斯克剧本表与 `game` 对象适配，留在作品层；工程/工事中，空军基地、环形工事与补给站销毁已落 L1 规划器（`airbase_actions.gd` / `hedgehog_actions.gd` / `dump_blow_actions.gd`），通用施工判据在 `engineering.gd`，运输破坏标记已接 L1 `air_mission_actions.gd` / `barrage_actions.gd`；斯摩棱斯克 3.5 桥/简易机场建造标记属专规，留在 `works/smolensk`，不进通规层。
- [x] 阶段 4：第二作品试点——`ground_move_actions.gd` 接入 `works/tfb/runtime/match.gd` 与 `works/crimea/runtime/match.gd` 的 `move-ground`，由 `series_runtime_cases.gd` 的 TFB/Crimea 实库链路与 `tools/check-actions.ps1` 门禁验证。
- 说明：`check-scenarios.ps1` 通过；`check-judgements.ps1` 通过（296 条零引用白名单；本轮摘除已接线的 `aircraft.transfer_keeps_active`、`combat_terrain.anti_tank_factor`，并让 `air_mission.air_transport_threshold`、`breakout_actions.collect_returns`、`combat_options_actions.plan_splits/choose_split`、`combat_steps.nine_labels/nine_next/nine_stage/flow_advance` 具备生产消费者）；`check-layers.ps1`、`check-master-discipline.ps1` 于 2026-12-21 约束收口后全部通过（见下节；原 23 条作品层日期/剧本号字面已移入数据）。

## 2026-12-21 约束收口（门禁全绿 + 通规/专规边界复核）

- [x] **【通规 L1 注释纪律】**：`scripts/rules/series/actions/` 8 个模块补齐 `§`/`条款：无` 头注（动作支持、空军基地、延补队、燃料、模式、铁路、补给网络、运输点），`check-layers.ps1` 从 8 条缺注转为通过；不改变任何规则逻辑。
- [x] **【专规/作品层数据化】母版纪律 23 条清零**：`works/smolensk/runtime/arrivals.gd` 的入口关闭日期改读 `rulesConstants.smolensk.supplyShutdown`（L→`entryL`、E→`southSources`）；`special_repl.gd`、`variable_reinforcement.gd`、`match.gd` 去掉日期兜底字面并加空值守卫；`table.gd` 去掉 `SCENARIO_TITLES` 硬编码剧本号，改读 `scenario.json` 的 `title`；8 个剧本清单补中文 `title`。`check-master-discipline.ps1` 23→0。
- [x] **【边界与文档】**：`docs/通规动作层边界.md` 同步阶段 3 结论（通用施工判据、运输破坏、拦截/空运判据的 L1 归属；3.5 建造标记保留专规）；通规 UI 共享层 `scripts/view/series_ui/` 继续由 `check-series-ui.ps1` 守门，不含作品名、专规词与 `works/` 引用。
- [x] **回归**：`smolensk_data 77 / rules 176 / runtime 363 / revised 53`（669/0）通过；其余全套 runner 与静态门禁见本轮交付说明。

## 2026-12-21 Review 收口（10 条 finding：3 P1 + 7 P2）

> 集别边界：判据、动作规划器与共享 UI 零件全部留在 L1（`scripts/rules/series/`、`scripts/view/series_ui/`），不出现作品名、条款号或专规文案；斯摩棱斯克状态窗口、回调实现与界面胶水只在 `works/smolensk/`。本轮未运行 `ai-selfplay`。

- [x] **【通规 UI 共享层】P1 防空骰值摘要与设施类别裁剪**：新增 `series_action_ui.gd::flak_report_suffix(flak)`，逐面格式化 `dice` 数组（如 `骰3+4 DRM+0 未中`）且空字典返回空串；`series_barrage_ui.gd::kind_entries(allowed)` 支持按作品允许列表裁剪目标类别，`_draw_select` 消费 `model.kinds`；两处均无 `works/` 引用。
- [x] **【专规/作品层 UI 胶水】P1 右键菜单缩进与空军 cargo 字典契约**：修复 `works/smolensk/view/table.gd` 右键菜单整体退格；`_air_cargo_choices()` 计算运输容量/已载重/剩余容量，按后端 `{unitId}` / `{tokens}` 字典契约生成并支持选择/替换/取消，`_confirm_air` 以 `duplicate(true)` 传 `options.cargo`；共享层只消费通用 UI 模型，不写本作规则。
- [x] **【通规动作层】P2 突袭资格补齐**：`overrun_actions.gd::options` 检查解冻天气、机械单位加油、阶段起始记录存在且同出发格阶段起始同堆；`combat_actions.gd::declare(overrun=true)` 同步校验天气、燃料、阶段起始堆（含起始格与当前出发格一致），拒绝码 `series:combat-overrun-stack`。斯摩棱斯克 `match.gd` 仅在 L2 初始化/初设完成/换段后快照 `state["phaseStartOrigins"]` 并通过 `context` 注入。
- [x] **【通规动作层】P2 设施炮击目标与运输破坏落盘**：`barrage_actions.gd::_facility_target_error` 对 `port` 要求 `context.facilityTargetError` 回调（缺失即拒绝），`trainbusting` 校验目标格存在相邻铁路边；只有设施表结果码带 `*` 才置 `report.trainbusting` 并放运输破坏标记，`aircraftLossAt` 仅机场目标保留；斯摩棱斯克 `match.gd::_facility_target_error` 读取地图 `port` 格归属，本作无港口时拒绝。
- [x] **【通规动作层】P2 低空扫射与机型阶段能力**：`air_mission_actions.gd::plan` 先于通用窗口检查 `hip-shoot` 仅在 MOVEMENT（`series:air-phase`），并通过目标相邻格同阵营战斗单位（排除登陆艇）观察员检查（`series:air-spotter`）；新增 `_phase_ability_ok` 校验机型 `missionInReactionPhase` / `noReactionPhaseMission` / `missionInExploitationPhase` / `noExploitationPhaseMission`，不满足返回 `series:air-capability`。
- [x] **【通规动作层】P2 9.14f 被夺基地飞机逃逸与步损**：`movement_actions.gd` 经 `context.offMapBox(aircraft_id, hex)` 回调决定图外盒落点（缺失返回空），步损存活写 `reduced=true`，死堆条目同时保留 `unitId`/`definitionId`/`name` 并去重；斯摩棱斯克 `match.gd::_aircraft_offmap_box_escape` 按地图边界与 `2 × rangeHexes` 计算到 `"air"` 盒距离（L2 回调），L1 不写本作盒名/规则。
- [x] **【通规动作层】P2 拦截去重键与合法性**：`air_interception.gd` 去重键含回合、阶段、目标、任务方、任务种类与排序后的任务机列表；`plan_interception` 拒绝空任务方或同阵营拦截，并通过 `AirMissionActions.plan`（任务方作为 `actor`）验证真实可宣布任务后再检查去重与拦截机候选。
- [x] **【通规动作层】P2 20.0 拆分时机与跨方吸收**：`breakdown_actions.gd` 提供 `CREATE_TIMINGS`（`startMove`/`advanceAfterCombat`/`retreatAfterCombat`）与 `ABSORB_TIMINGS`（`segmentEnd`），`plan_create` 使用 `context.breakdownActor`（缺省 `actor`）判方，`absorb_due(context, "")` 可跨双方查待吸收；新增拆分单位补 `stepsLost=0` 保持单位字段契约。
- [x] **【专规/作品层】P2 拆分窗口状态机与回调接线**：`works/smolensk/runtime/match.gd` 维护 `state["breakdownWindow"]`（初始化/初设/换段/MOVEMENT 开窗、移动后关窗、`pending.advance` 开 `advanceAfterCombat`、`pending.kind=="retreat"` 开 `retreatAfterCombat`），`advance()` 阶段末有待吸收拆分时打开 `segmentEnd` 窗口并以 `smolensk:breakdown-absorb` 阻塞；`land_combat.gd` 在 `roll`/`settle`/`choose_retreat_path`/`advance_after_combat`/`overrun_roll` 落 patch 后调用 `_sync_breakdown_window()`。仅作品层实现状态机，复用通用判据。
- [x] **回归与门禁（2026-12-21 Review 收口）**：`smol 688/0`（data 77 / rules 176 / runtime 382 / revised 53）、`ACTIONS 590/0`、`SERIES_RUNTIME 104/0`、`MATCH_SESSION 54/0`、`series_ui_cases 218/0`、`series_ground_move_cases 28/0`、UI 冒烟 `SMOKE OK scenario=01-smolensk-campaign actor=axis`；`check-layers.ps1`、`check-actions.ps1`（22 规划器）、`check-series-ui.ps1`（5 共享文件）、`check-scenarios.ps1`、`check-master-discipline.ps1`、`check-judgements.ps1`（296 条零引用全部在白名单内）、`clause-coverage.ps1`、`duplicate-scan.ps1` 全部通过。

## 2026-12-21 二轮 review 修复（6 条 finding + 术语统一）

- [x] **【专规/UI 胶水】P1 战斗骰 Array 崩溃**：`works/smolensk/view/table.gd` 新增 `_combat_dice_total`，`_combat_dice_drawer` 与 `_combat_result` 不再对 `Array` 调 `int()`；回归覆盖 `[3,4]→7`、`9→9`、`[]→0`。
- [x] **【通规动作层】P1 12.8e 突围资格**：`match.gd::_action_context` 注入 `breakoutFacts`（追溯补给、断补首回合、MA、可达友军格与轮式 EZOC-free 路径），`breakout_actions.gd::eligibility` 增加行动方/单位方校验（`series:breakout-side`）；斯摩棱斯克 `_breakout_attempt_work` 实盘验证。
- [x] **【专规】P2 2.3c 方面军预备队**：`claim_frontal_reserve` 先全量校验再落盘；IL.2 必须落在有追溯补给的友方空军基地（`smolensk:frontal-reserve-airbase`，多基地由 `rebuildHex` 指定）；HQ/炮兵二选一去除 `harbor` 并以 `smolensk:frontal-reserve-choice` 要求显式选择；`rebuildChoice`/`rebuildHex` 经会话命令透传。
- [x] **【专规/UI 胶水】P2 方面军预备队选择 UI**：`table.gd` 右键候选格按 `frontal_reserve_options()` 生成「重建 HQ / 重建炮兵（2.3c）」按钮，多空军基地时进入选格状态提交 `rebuildHex`；无合格基地给出一行提示。
- [x] **【通规动作层/会话】P2 突袭地形透传**：`match_session.gd` 的 `overrun-roll` 透传 `defenderTerrain`/`attackerTerrains`，经 `land_combat.gd::overrun_roll` 到 `overrun_actions.gd::roll` 与 `CombatActions.roll`；L1 夹具断言守方地形 `Woods` 使 `defense==1.5`。
- [x] **【通规动作层】P2 L1 铁路层去专规污染**：`rail_actions.gd::plan_turn_reset` 不再硬编码 side；`plan_free_rail_arrivals` 移除 `supply_train_sp`/`supply_train_hex`/`free-rail-train*` 与 §3.6 注释，仅保留通规 13.3c 免费铁路；斯摩棱斯克 §3.6 补给列车落点留在 `match.gd::place_variable_supply` 作品层。
- [x] **【术语】Overrun 中文统一为「突袭」**：仓库内 `超越` 清零；`突袭（Overrun）` 避免重复标注；Hip Shoot 统一为「低空扫射」（§14.7d），不再与 Overrun 混用。

## 2026-12-21 三轮 review 修复（8 条 finding：1 P1 + 7 P2）

> 集别边界：通规判据与动作规划器只落在 `scripts/rules/series/`（L1），所有作品/阵营差异经 `context` 回调注入；共享 UI 零件留在 `scripts/view/series_ui/`；斯摩棱斯克状态机、回调实现与界面胶水只在 `works/smolensk/`。本轮未运行 `ai-selfplay`。

- [x] **【通规动作层】P2 炮击步损按目标格可用总步数截断（§10.0a）**：`barrage_actions.gd` 新增 `available_target_steps(state,target,enemy)`；`fire()` 把 `required` 截断为 `min(表结果步损, 可用总步数)`，报告保留 `outcomeStepLosses`（原表值）与 `lossRequired`（截断后）；`allocate_losses()` 同口径截断 `pending.required`；斯摩棱斯克 `table.gd` 炮击损失抽屉同步按目标格总步数截断上限/显示，避免窗口死锁。回归：`series_action_planners_cases` 回归 #107（表 5 步对 1 步目标 → required=1 且可确认）。
- [x] **【通规动作层/UI 胶水】P1 空袭/空投先 Flak 后任务并补 14.4g 货损**：`match.gd::execute_air_mission()` 先 `plan` 校验，再结算 `resolve_flak()` 并落盘防空 patch，重建 context 后仅以仍存活飞机执行任务；全灭返回 `{code:"flak", outcome:{abortedByFlak:true}}`；防空命中时 options 置 `afterFlak=true`。`air_mission_actions.gd` 用 `transportCapacityBack`（缩编面）重算容量并判 null；`_inspect_cargo()` 在 `afterFlak` 时按 `ceil(capacity)` 有利取整，支持 `options.cargoLosses` 或自动销毁最小必要量，货损进 `deadPile` 并记 `outcome.cargoLosses`；`_deploy_cargo` 改为接收 context 读取 `context.airdropSideDrm(side)`，不再硬编码苏军。回归：L1 #109（½ 容量 1T 存活 / 2T 只销毁 1T）与斯摩棱斯克 #109（唯一飞机防空击毁 → 任务中止且不落运输破坏标记）。
- [x] **【通规动作层】P2 9.4b 战斗地形逐攻方堆二选一且不累计**：`combat_actions.gd` 新增 `_attacker_origins(setup)`；`choose_terrain()` 要求每个攻方来向都有 `attackerTerrains` 选择（防御格内地形或所跨格边河流，`_river_key` 校验），否则 `series:combat-terrain`；`roll()` 在非空 map 时同样校验全来向；`_strength()` 去除「格内地形倍率再乘格边河流倍率」的累计。斯摩棱斯克 `table.gd` 九步地形步为每支攻方来向生成 chips 并透传 `attackerTerrains`。回归：L1 #110（缺来向拒绝、树林只计 ½、河流只计 ¼）。
- [x] **【通规动作层】P2 到达链区分移动/推进/撤退并补 9.14f +2 DRM**：`movement_actions.plan_arrive(context, unit_id, hex, arrival_kind := "move")`，进格特殊战斗输入带 `arrivalKind` 与 `capturedByAdvanceAfterCombat: arrival_kind == "advance"`；`combat_actions` 战后推进传 `"advance"`、撤退传 `"retreat"`；`RESOLUTION_STATE_KEYS` 增补 `hedgehogs`。口径：撤退进格仍按 §9.12f 走 9.14 进格效果，但不享战后推进 +2 DRM。回归：L1 #108（2d6=5：推进无步损，撤退损 1 步）。
- [x] **【通规动作层/会话/UI 胶水】P2 空投计划绑定单位与回合并补取消/延迟（§14.10b/c）**：`air_mission_actions.gd` 新增 `plan_airdrop(state,side,unit_id,target,turn,turns_advance=2)`（仅 `aircraft-refit` 阶段、本方地面战斗单位、同一 unitId 不得重复、`readyTurn=turn+max(2,turns_advance)`）、`cancel_airdrop`、`delay_airdrop`（整备阶段；`unit_id=""` 操作全部；推迟至 `max(old,turn)+1`）；`airdrop_ready()` 精确匹配 unitId+target+readyTurn；任务执行后 `_consume_drop_plans()` 删除参与/货损单位计划；战斗货物空投只在 MOVEMENT 执行且逐单位校验就绪。`match_session.gd` 新增 `airdrop-cancel`/`airdrop-delay` 命令，`airdrop-plan` 读取 `unitId`；`match.gd` 包装对应方法；`table.gd` 整备阶段右键「空投计划」进入 `_airdrop_refit_drawer()` 选择单位/登记/推迟/取消，非整备阶段不再登记计划。回归：L1 #112 与 `match_session` 空投计划命令用例。
- [x] **【专规 3.5 / 作品层】P2 撤退/铁路入格按 3.5 摧毁建造标记**：`works/smolensk/runtime/land_combat.gd::settle()` 应用 patch 前后比较单位格，异格调用 `destroy_construction_on_entry`；`choose_retreat_path()` 按 `path.slice(1)` 逐格销毁；`advance_after_combat()` 原有逻辑保留；`match.gd::rail_transport()` 成功后按结果 `path.slice(1)` 逐格销毁并清缓存。回归：斯摩棱斯克 #111（撤退/苏军铁路运输入格均销毁 3.5 桥梁标记）。
- [x] **【专规 3.5 / 作品层】P2 `advance()` 校验失败不提前清 `axisUnitMoved`**：删除 `match.gd::advance()` 入口处提前清旗标，改为 `TurnMachine.advance` 成功返回后才清；`breakdown_due`/`replSupplyPending`/`variableRepl` 等失败路径保留原值，遵守专规 3.5「移动后不得再放建造标记」。回归：斯摩棱斯克 #113（增援 SP 待放阻断离开阶段后仍为 true，成功离开才清）。
- [x] **【通规动作层】P2 L1 规则动作层去作品阵营硬编码**：`special_combat.gd::enemy_of(side, input={})` 不再写死 axis/soviet，改由 `input.enemySide` 或 `input.opponentOf` 注入；`movement_actions.gd` 进格调用 `SpecialCombat.enemy_of(entering_side, context)` 得 `enemySide`；`air_mission.gd::air_transport_success()` 参数改为数值 `airdrop_side_drm`；`air_mission_actions._deploy_cargo()` 读 `context.airdropSideDrm(side)`；`match.gd::_action_context()` 注入 `opponentOf` 与 `airdropSideDrm` 回调（阵营修正留在作品层）。回归：L1 #114（无硬编码默认空、`enemySide`/`opponentOf` 注入生效、空投回调收到当前方 id）。注：L1 其余旧模块（`airfield_work/fog_of_war/fuel/hex_control/initiative/phase_order/simulcast`）仍有既有 axis/soviet 字面，不在本轮动作层 finding 范围，留待后续通用化。
- [x] **回归与门禁（2026-12-21 三轮 review 收口）**：`smol 705/0`（data 77 / rules 176 / runtime 399 / revised 53）、`ACTIONS 625/0`、`MATCH_SESSION 54/0`、`series_ui_cases 218/0`、`SERIES_RUNTIME 104/0`、`series_ground_move_cases 28/0`；`tools/check-actions.ps1`（22 规划器）、`tools/check-series-ui.ps1`（5 共享文件）通过。

## 2026-12-22 四轮 review 修复（2 条 P2）

> 集别边界：防空原子回滚留在作品层 `works/smolensk/runtime/match.gd`（不改 L1 公开签名）；自动撤退逐格进格信息由 L1 `CombatActions.settle/choose_retreat_path` 以通用 `entryEvents` 暴露，专规 3.5 的建造标记销毁判定仍只在 `works/smolensk/runtime/land_combat.gd` 消费，不反向写入 L1。本轮未运行 `ai-selfplay`。

- [x] **【14.2f / 作品层】P2 空袭/空投任务失败不得保留防空补丁改动**：`match.gd::execute_air_mission()` 在应用防空 patch 前保存 `before_flak` 状态副本；若随后 `AirMissionActions.execute()` 校验/执行失败（如空投未登记计划 `smolensk:airdrop-plan`、轰炸补给不足等），恢复 `state = before_flak` 并 `clear_caches()` 后再返回失败，使飞机步损/缩编、`rng`、`airFlak`/日志等全部回到调用前；合法任务仍按 §14.2f 先 Flak 后任务并保留命中效果。原复现探针失败后 `after_steps=2 reduced=false rng_changed=false`。回归：斯摩棱斯克 `_review_atomic_and_retreat_work`（空投失败状态 JSON 完全一致 + 2 步轰炸机命中后仍可执行运输破坏并保留步损/缩编/标记）。
- [x] **【通规动作层 / 专规 3.5】P2 自动多格撤退须逐格检查中途进入格**：`combat_actions.gd::_apply_retreat_work()` 按实际 `_arrive_work` 成功的每一步记录 `entryEvents`（`{unitId, hex, side, combat}`），`settle()` 与 `choose_retreat_path()` 在 `Result.value` 一并返回；`land_combat.gd` 新增 `_destroy_construction_entries()` 消费 `entryEvents` 逐格调用 `destroy_construction_on_entry`，`settle()`（含自动多格撤退）与 `choose_retreat_path()` 同口径，保留原终点对比兜底。回归：斯摩棱斯克 `_review_atomic_and_retreat_work` 构造合法 2 格自动撤退链并在起点邻格全放建造标记，结算后中途格标记被摧毁、终点无残留。
- [x] **回归与门禁（2026-12-22 四轮 review 收口）**：`smol 725/0`（data 77 / rules 176 / runtime 419 / revised 53）、`ACTIONS 625/0`、`MATCH_SESSION 54/0`、`series_ui_cases 218/0`、`SERIES_RUNTIME 104/0`、`series_ground_move_cases 28/0`；`check-layers.ps1`、`tools/check-actions.ps1`（22 规划器）、`tools/check-series-ui.ps1`（5 共享文件）、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`、`tools/duplicate-scan.ps1` 通过。

## 2026-12-22 五轮 review 修复（1 条 P2）

> 集别边界：修复只在 L1 通规动作层 `scripts/rules/series/actions/air_mission_actions.gd`，不写作品名/专规判据；斯摩棱斯克仅补集成回归。本轮未运行 `ai-selfplay`。

- [x] **【通规动作层】P2 防空后货载整件全毁不得丢 `deadPile` / `cargoLosses`**：`AirMissionActions.execute()` 的运输分支不再把 `cargoLosses` 与 `deadPile` 状态键包在 `not cargo.is_empty()` 内；运输任务在防空后 `cargo` 已空但 `cargo_losses` 非空时仍把 `cargoLosses` 写进结果（保留 `movedTo`/`distance`），并在 `cargo` 或 `cargo_losses` 非空时都把 `deadPile` 纳入 patch；空投分支同样在发生防空货损时把 `deadPile` 纳入 patch，`dumps` 仍只在有剩余货物部署时记录。回归：L1 `series_action_planners_cases` 新增“容量 ½→取整 1T、2RE 单位整件全毁”的运输与空投断言（`unitRemoves` + `stateSets.deadPile` + `outcome.cargoLosses`）；斯摩棱斯克 `_review_atomic_and_retreat_work` 新增拦截缩编 + 防空命中导致 2RE 货载全毁的真实 `execute_air_mission()` 集成断言。原探针 `_probe_review_e.gd` 修复后输出 `stateSetsKeys=["airMissions", "deadPile"]`、`deadPile_in_patch=true`、`outcome.cargoLosses` 含被毁单位。
- [x] **回归与门禁（2026-12-22 五轮 review 收口）**：`smol 729/0`（data 77 / rules 176 / runtime 423 / revised 53）、`ACTIONS 633/0`、`MATCH_SESSION 54/0`、`series_ui_cases 218/0`、`SERIES_RUNTIME 104/0`、`series_ground_move_cases 28/0`；`check-layers.ps1`、`tools/check-actions.ps1`（22 规划器）、`tools/check-series-ui.ps1`（5 共享文件）、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`、`tools/duplicate-scan.ps1` 通过。

## 通规集 TODO（L1 规则 + 通规 UI 共享层，可直接复用）

### 通规 · 规则与规划器（`scripts/rules/series/`、`actions/`）

- [x] **【通规】P0-2 炮击完整交互（§10）** — 规则侧入 L1，窗口零件入 `series_ui`，条款/表/修正由 L1 投影提供
  - 已完成：炮击规则与共享窗口收口。`scripts/view/series_ui/series_barrage_ui.gd` 承接炮击窗口（炮兵/目标/来源损失分配行、开火与损失分配命令投影），斯摩棱斯克 `table.gd` 只注入模型与 hooks；`targetKind` 支持战斗单位、空军基地、港口、运输破坏（`barrage-vs-facility` 表），`batteries` 逐炮实射 RE 支持独立 RE 炮兵分档、`shells` 支持专规 1.7/21.10 补给缓存支付；战略目标经 `strategicTarget` 修正进入结果码与 1/2 判定；`series_ui_cases` 增补组件测试，`check-series-ui.ps1` 通过。
  - 口径：战略目标不是独立目标类别，按目标格内战略单位标志进入战斗表/结果码；本作无海军港口单位，港口目标按地图 `port` 格处理。
- [x] **【通规】P0-3 陆战接入战斗补给通规模块（§12.5g / §10.1b；主路径完成）**
  - 已完成：战斗补给账本与逐单位付款随 `roll` 迁入 L1 `combat_actions.gd`；`declare()` 产出的 `defenseOptions` / `attackSources` / `defenseSources` 已在 `table.gd` 战斗窗口以守方补给选项 chips、攻方内部库存 chips 与双方付款列表透出；逐单位 `attack_payments/attack_internal/defense_payments/defense_internal` 兼容旧单源参数；失败不漏扣；`series_action_planners_cases.gd` 已有守方不给补给战力折减断言（`defense=1.5` vs 供给 `3.0`）。
- [x] **【通规】P0-4 陆战完整流程（§9.3–§9.14、§8.0、§12.8e、附则拆分；已闭环）**
  - 已具备：`combat_actions.gd::declare/roll/settle/retreat/advance` 主链；`roll` 接收 `defenderTerrain`/`attackerTerrains` 并参与战斗列；守方地形 chips；突袭与突围运行时/命令/UI；战果窗 `CombatOptionsActions.plan_splits` 生成吃损退格按钮，`choose_split` 仅提供默认推荐（2026-12-21 修正 `_combat_loss` 恒含键导致推荐值未采用的问题）；NKVD 选项由 `CombatActions.roll` 消费 `combatOptionOverride`。
  - 九步状态机（2026-12-21 收口）：`table.gd` 战斗窗改为真实 0–8 九步状态流转（宣布 → 战斗补给 → 行动值点名 → 地形 → 奇袭 → 骰子 → 战果/损失 → 撤退 → 推进），前进统一走通规 `CombatSteps.flow_advance` 且由 `nine_next`/`nine_stage` 取下一阶段与阶段名，步骤条与 `CombatSteps.NINE_LABELS` 对齐；`check-judgements.ps1` 通过（`combat_steps.flow_advance/nine_next/nine_stage` 均已有生产消费者）。
  - 特殊战斗（2026-12-21 收口）：`movement_actions.gd::_arrive_in_work` 在翻敌空军基地归属前调用 `SpecialCombat.resolve_special_combat`（§9.14e/f），进格触发工事降级/移除、空军基地翻转与飞机摧毁/转移；同步 `hedgehogs`/`deadPile` patch 与 `dirty` 透传。运行时回归 `_special_entry_work` 断言目标格控制权、工事移除、基地翻轴与敌机进死堆。
  - 突围返场（2026-12-21 收口）：`BreakoutActions.collect_returns` 写入 `state.breakoutDue` 后由 `Match.advance` 在返场增援窗口阻塞推进并给出候选格，`Match.breakout_return_candidates/place_breakout_return` 落盘回盘面并清除 DG/reserve、保留 `stepsLost`；会话命令 `breakout-return`、增援抽屉突围入口与点格落位已接；运行时回归 `_breakout_return_work` 与会话回归 `_series_command_chain` 均覆盖。
- [x] **【通规】P0-5 补给网络与补给阶段（§12；2026-12-21 完成）**
  - 已完成（网络与延补队）：`board.supply_network()` 从盘面运输算子识别 `supply_extender`（按当前格、印值 MA 射程、移动类型）并合入 `state.extenders`；`convert_extenders()` 生成/`split_extender()` 翻回；§12.7d 组成须连到追溯补给来源；§9.14d 延补队崩溃（进格触发与 `extender-collapse` 主动命令两路）位移到特殊拖取距离内有追溯补给的合法格并零 MP 翻面，剔除原格，无合法格时原地翻面按 §9.14c 掷夺取表并标 `stopped`；`SpecialCombat.extender_displacement_candidates` / `resolve_extender_collapse` 经 `context.board.distance` 回调取真实格距，`plan_collapse` / `movement_actions` 共用 `ExtenderActions.collapse_outcome`。
  - 已完成（补给阶段）：L1 `supply_actions.gd` 提供 `trace_rows`、`plan_open`、`recovery_duties`、`plan_recovery`、`assess`、`feeding_cost_t`、`eat_sources`、`plan_eat`、`groups`、`plan_choose`、`plan_assign`、`plan_close` 与就地取给 `forage_options`/`plan_forage`；`works/smolensk/runtime/supply.gd` 为薄封装，阶段切换自动 `open`/`close`。§12.6c 吃地图支持逐单位或整堆组合，同一来源组按已供养 RE 增量向上取整付 T，仅对已断补且未处理的战斗单位；§12.10 内部储备恢复（`InternalStocks`：单军力 Low 2T、多军力按当前存活 RE 最低 2T，Exhausted 两倍；仅执行方战斗单位；恢复优先于吃地图；不足全额耗尽现有 T，能升则升 / Exhausted 够 Low 先降 Low，余数记浪费）逐单位/整堆结算并落盘；§12.11a 补给站销毁见既有 `dump_blow_actions.gd`；`Supply.eat/recover/choose/forage/assign/close` 均向调用方返回规划摘要。
  - UI 与会话：通规 `ActionUI.supply_recovery_label` / `supply_status` / `supply_recovery_command` / `supply_eat_command` 提供「恢复就绪｜降到不足」「有补给 / 可吃地图 / 断补（含储备不足/耗尽后缀）」与通用命令形状；斯摩棱斯克 `table.gd` 补给抽屉增加储备恢复步骤条、逐单位吃地图入口与整堆供养，右键菜单 `_show_context` 接通 `panel.picked` 信号（修复此前右键菜单点击无效）；`match_session.gd` 分发 `supply-recover`、`supply-eat`、`extender-collapse` 并校验参数形状。
  - 验收：当前 `series_action_planners_cases.gd` 588 checks / 0 fail（含 §12.7d 连通性、§9.14d 位移与无落点夺取、§12.6c 吃地图、§12.10 恢复整批/降档/浪费等回归）；`check_smol_tests.gd` 合计 669 / 0（runtime 363）；`series_ui_cases.gd` 218 / 0；`match_session_cases.gd` 54 / 0；既有 `series_special_combat_cases`、`extender_cases`、`series_supply_network_cases`、`series_combat_supply_cases`、`series_supply_transport_cases`、`series_supply_requirements_cases` 均通过。
- [x] **【通规】P1-1 空军非轰炸任务（§14–§15；已闭环）**
  - 已完成：`air_mission_actions.gd::execute` 的 `hip-shoot`、`base-transfer`（§14.11）、`transport`、`air-drop`（§14.10b `plan_airdrop`/`airdrop_ready`，战斗单位须提前两回合、SP 空投免计划）、`fighter-sweep`；空运/空投货物由 `_deploy_cargo` 逐件掷 14.10d 门槛（2026-12-21 收口重复判定：仅取 `checked.success` 作为成功门槛并去除重复阈值比较）并部署；拦截/巡逻区走 `air_interception.gd` + `air-interception` 命令；`ActionUI.air_steps()` 已接，`_air_drawer` 每次渲染不再清空拦截机，步骤条按是否已选拦截机切 0/1 段；防空方其余飞机以应战 chips 提供 `_air_defender` 选择并传入 `air-interception`，不再固定取 `defenders[0]`。
  - 修复与回归：`air_interception.gd::patrol_zone_hexes` 兼容 `board.area` 为 Dictionary（斯摩棱斯克 `_action_context()` 实际形状），修复巡逻区恒空导致 `air-interception` 恒报不在巡逻区/不受防空的通规 L1 缺陷；会话回归 `_series_command_chain` 实测 `airdrop-plan` 落盘（`state.airDropPlans.axis`、`airdrop_ready==false`）与 `air-interception`（`kind:"barrage"`）落盘 `state.airInterceptions`。
- [x] **【通规】P1-2 铁路与运输（§13.3 / §13.4；已闭环）**
  - 已完成（2026-12-20）：剧本初设 `convertedAxisRails.runs` 落为 `convertedRailEdges`，并在地图补给网络按标准轨/宽轨判定；`rail_transport()` 沿可用轨距铁路寻路、检查登车/卸货格与敌 ZOC/占格、按 `RailTransport.capacity_cost()` 扣 `railCapRemaining` 并把单位落到终点；运输点数 `transport_load/unload/merge/split`、`convert_extenders/split_extender`（5 点组成、半额 MA、翻回原面额）已接入命令与单位右键菜单；`opening.gd` 运输点带 `definitionId` 且马车 MA=10。
  - 已完成（2026-12-21）：通规 13.3f/13.3g 轨距转换与铁路修理单位全链补齐。`RailActions.plan_entered_conversions` 在 `MovementActions.plan_move_unit` 普通移动路径上逐格自动换轨（不耗 SP/额外 MP、逐格计 min(4, MA) 额度、按单位/格分别记账、敌方 ZOC 不可抵消拒绝、须战斗模式或 DG 朝战斗面、非战斗面不改轨）；`plan_repair_auto_convert` 保留为同核心裁判入口并限制只能补录单位当前进入的格；铁路运输允许战斗模式铁路修理单位、13.3g-C 任意铁路格登车/卸货、13.3e-1 登车前最多半 MA、13.3g-B 卸货后保留剩余 MA（普通单位仍定身），途经本阶段新换轨格则记 `railRepairLeapfrog` 并在后续换轨按 13.3g-A 拒绝接力；`advance()` 换阶段清零换轨额度/已换轨格/接力标记；`RailActions.derive_rail_heads` 由已换轨网络与补给源推导 Railhead 端头，初设端头作交叉口钉点，`Match.start` 与每次 `convertedRailEdges` 落盘后自动重算 `state.railHeads`，地图绘出“端”标记；右键手动「换轨」按钮已移除（普通移动自动触发）。
  - 已完成（2026-12-21 收口）：`RailActions.plan_free_rail_arrivals` 统一免费铁路到达（可选 `detrainable`，返回有序 `placements`）；通规 13.3c 的免费铁路与图边余量走系列规划器，§3.6 补给列车落点留在作品层 `Match.place_variable_supply`（待落点由 `Roll.variable_reinforcement` 写入）。可变增援 SP 落边缘源与免费铁路已覆盖。运输点装载/卸载/合并/拆分与铁路运力扣减完成；本作无海运，运输点组合按自动凑 5 点（符合极简交互），轨道容量复线/运输破坏区按盘面标记与命令反馈呈现。
  - 边界收口（2026-12-21）：`variable_supply_candidates()` 按普通余量与补给列车待落点分池：存在 `supplyTrainPending` 时只暴露可卸货列车格，普通余量时才暴露图边/免费铁路源；`place_variable_supply(hex)` 对不可卸货图边格拒绝，列车卸货成功返回 `reason=="supplyTrain"` 并扣减对应 pending、落 4 枚 SP 补给堆；运行时回归 `_supply_train_boundary_work` 覆盖候选池切换、非法图边拒绝与 pending 递减。
  - 对照 `rail.ts`、`rail-supply.ts`、`special-combat.ts::planTransportSplit`。
- [x] **【通规】P1-4 通规工程与合并（§13.8 / §13.9）**
  - [x] 合并（§13.9，2026-12-21）：L1 规划器 `scripts/rules/series/actions/consolidation_actions.gd`（只读 `context.state`，返回 patch）覆盖四型：13.9-1 同格多军力单位合并、13.9-2 编队单位与死亡堆对等单位互换、13.9-3 独立单位并入多单位编队不可逆、13.9-4 同型同状态两架减损飞机合并为满编；1–3 型仅本方增援阶段、4 型任何阶段；`facts_of` 可注入 `context.consolidationFacts`，否则由 `context.definitions`/`aircraftDefinitions` 生成规范事实；`options`/`legal_options`/`plan` 只读规划，`_criteria_failure` 按 `Consolidation` 判据（`multi_step_plan`/`aircraft_plan`/`formation_exchange_rejection`）产出中文拒绝码 `action:consolidate-*`；`match.gd` 保留 `consolidation_options`/`consolidation_candidates`/`consolidate` 薄封装并注入 `consolidationVeto`（专规 3.3d：轴心国多单位编队不得整编，飞机豁免）；`opening.gd::_record_dead_pile` 写入 `formation`/`definitionId`/`unitId` 供 13.9-2/3 匹配；会话命令 `consolidate`；通规 UI `ActionUI.consolidation_choice` + `table.gd` 右键「<名> · 整编」→ 极简整编抽屉（保留单位、按钮列可执行选项、一行拒绝原因）；夹具 `series_action_planners_cases` 588、`smolensk_runtime_cases` 363、`series_ui_cases` 218、`match_session_cases` 54、`smoke_smol_ui.gd` 实机走右键→抽屉→命令→落盘；白名单摘除已接线判据（296 条）。
  - [x] 通用施工判据（§13.8）：`engineering.gd` 覆盖 §13.8a-d（架桥能力、工程能力、火车卸货格、建造半径与阶段），`airbase_actions.gd` / `hedgehog_actions.gd` / `dump_blow_actions.gd` 分别承接空军基地、环形工事、补给站销毁的施工/拆除规划器，全部只读 `context` 返回 `patch` 并由 `check-actions.ps1`（22 个规划器）守门；斯摩棱斯克 3.5 的桥/简易机场建造**标记**属专规，见下节。
- [x] **【通规·UI 共享层】后续窗口零件沉淀**
  - 共享层已具备：主题/图标/对局壳（顶栏、格信息盒、堆叠条、抽屉三种宽、步骤条、底行、设置与战况菜单）与动作窗零件（标题、键值行、棋子阵列、标签条、按钮条、右键菜单几何、`dice_badge` 骰值大数、`loss_strip` 损失分配行、`target_hint` 选目标提示、`pay_steps` 付款步骤、`air_steps` 空军三步、`combat_steps` 战斗九步、`consolidation_choice` 整编选项）。
  - 复用边界：共享层文件不引用 `works/`、`scripts/session`、作品名与专规词，作品只注入 `sides`/`band`/`tileFactory`/`anchor_provider`/`gearItems`/`action` 回调；`tools/check-series-ui.ps1` 对 5 个共享文件守门，`tests/cases/series_ui_cases.gd` 218 checks 不加载 `works/`。

## 专规集 / 作品层 TODO（仅斯摩棱斯克，不进通规层）

- [x] **【专规】P1-3 初设与增援（`formationDraw` 与补给列车边界已补测）**
  - 已完成：方面军预备队（2.3c）接入 `match.gd`（批次/候选格/领取/旧单位换算/2 SP/免费重建从死亡堆取 IL.2 或 HQ/炮兵；IL.2 落在有追溯补给的友方空军基地，HQ/炮兵在 UI 中二选一显式提交）→ `match_session.gd` 命令 `frontal-reserve` → `table.gd` 候选格右键菜单与空军基地选格状态，并有 `smolensk_runtime_cases::_special_rules_work` 回归。`formationDraw` 增援编队抽移（`match.gd`）并在增援到达抽屉顶部显示“编队抽移（ch10）”及剩余编队；免费铁路与 7.19 铁路容量升档（`_raise_rail_cap_for_date`）走 L1，可变补给点与 §3.6 补给列车待落点（`state.supplyTrainPending`、`detrainable_supply_candidates`）留在作品层运行时。
  - 回归（2026-12-21）：运行时 `_formation_draw_work` 断言 03 剧本 `_apply_setup_effects` 的两组抽移（`moveMode` 组 5 编队产生 moveMode 战斗单位）、05 剧本 `deadPileKrd`/`deadPileAufk` 两组 5/7 编队，并直接验证 `_formation_subunit_to_dead_pile` 移除盘面单位、写入带 `unitId` 死堆且不重复。
  - 固定增援 SP：`works/smolensk/data/source/arrivals-*.json` 无独立固定 SP 条目（固定 SP 以运输点 `loaded with SP` 随增援到达），不单列无数据入口；可变增援 SP 走 `variable-supply`。
- [x] **【专规】P1-4 专规建造标记（3.5）**
  - `board.construction_bridges` 与 `cost()` 标记桥判定；`match.gd::construction_options/place_construction_marker/_apply_construction_effects/destroy_construction_on_entry`（轴方移动阶段、库存扣减、简易机场生成 level 1 基地、苏方战斗单位进格摧毁、`axisUnitMoved` 限制）；会话命令 `construction-marker`；`table.gd` 右键菜单；`map_canvas.gd` 绘出“桥/场”建造标记；专规运行时回归覆盖。
- [x] **【专规 / 数据】P1-5 天气与胜负（规则层与运行时 5.0b 早决胜均已测）**
  - 已核实：Smolensk 1.5 规定地面恒为 good、仅飞行天气可 Limited，代码写死地面 good 符合原文；`victory.gd` 的 `control_of/assess`、8.19 切档与 `rules.json.victory`（decisiveFrom/final/decisive/shortFinal/listedHexes/shortListedHexes/cities）已齐；`Match.advance()` 在 5.0b 回合开始调用 `Victory.assess(..., "turn-start", board.date, false, state.control)` 提前决胜；`smolensk_rules_cases` 覆盖 standard/short/intro/decisive/turn-start；运行时 `_early_victory_work` 在 01 剧本把回合设到 1941-08-19 前、全图轴控后 `advance()` 断言 `state.outcome=="axis"` 且 `state.victoryDetail.clause=="5.0b"`。
- [x] **【专规】其余专规分支与回归**
  - 已有实现并接线：2.3b NKVD 规则（`SovietRules.nkvd_ar_refusal/nkvd_option_override`，`CombatActions.roll` 消费 `combatOptionOverride` 且 ACTIONS 夹具断言）；3.3c 可变撤离（`match.gd::variableExit`）；3.6 随机事件与免费/可变补给点（含 `supply_train`）；7.19 铁路容量升档；8.19 特殊补员停止（`special_repl.gd::specialReplEndDate`）。
  - 装甲义务（3.4/3.4a/3.4b）：右键单位“投 DG（3.4a）”、补给站“补给归 Guderian/Hoth（3.4b）”，`table.gd::_panzer_drawer` 与右键“装甲义务（3.4）”经 `Match.panzer_dg_obligations()` 列 Guderian/Hoth 义务原因与单位按钮并发送 `panzer-dg` 命令。运行时 `_panzer_dg_work` 在 01 剧本手工放相邻古德里安/霍特单位断言义务去重、DG 落盘与 8-19 到期失效；会话 `_series_command_chain` 断言 `panzer-dg` 落盘并修订递增。3.4a 默认生效、4.1a 可整条忽略；3.4b 由共识选项单独开关（`_panzer_rules_active`），符合专规“可只用其一或全用”。
  - 数据包：盒组数量、增援表、`arrivals-*.json` 经 `check-scenarios.ps1` 字段/registry 对齐检查；9 个剧本包无交叉引用。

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

## Web 动作矩阵验收（2026-12-20 建表，2026-12-21 全项已完成，对照 `D:\OCS\smolensk\docs\环节-UI-缺口清单.md`）

> 口径：`已完成`＝有运行时函数/命令并有回归或冒烟证据；`部分`＝主路径可用，原文分支或 UI 未齐；`未接`＝只有纯判据/测试或完全没有运行时入口。**本表未全部变为已完成前，不得再说“通规集全部完成”。** 集别列标明该项归通规集还是专规集。

| Web 动作键 | 集别 | 状态 | Godot 现状与验收证据 |
|---|---|---|---|
| `air.refit` | 通规 | 已完成 | 基地/空军盒整备窗口与回归；盒组预选全部候选 |
| `air.baseReduce` | 通规 | 已完成 | 右键空军基地降低一级（需 >1 级、同回合每格一次、免费）；升级/修建走 `move.construction` |
| `rein.arrival` | 通规 | 已完成 | 增援到达落位窗、到达移除 |
| `rein.supplyArrival` | 通规（剧本表在 D） | 已完成 | 可变增援 SP 落边缘源与免费铁路到达走 L1 `RailActions.plan_free_rail_arrivals`；§3.6 补给列车待落点由作品层 `Match.place_variable_supply` 解析；候选池按 `supplyTrainPending` 与普通余量分池，列车落点不可卸货图边拒绝、成功扣 pending 并落 4 SP 堆（`_supply_train_boundary_work`）；固定 SP 随运输点到达、数据无独立条目 |
| `rein.rebuild` | 通规 | 已完成 | 重建窗与运行时 |
| `rein.formationDraw` | 专规/作品层 | 已完成 | `match.gd` 有 `formationDraw` 抽移/重新落点实现；增援到达抽屉顶部显示“编队抽移（ch10）”与状态；运行时 `_formation_draw_work` 覆盖 03 两组抽移与 05 死亡堆编队 5/7，并验证死堆 helper 去重 |
| `rein.specialRepl` | 通规 | 已完成 | 特殊补员选择/返场 |
| `rein.frontalReserves` | 专规 2.3c | 已完成 | 方面军预备队批次/候选格/领取/换算/2 SP/免费重建接线到运行时、`frontal-reserve` 命令与右键菜单；IL.2 落在有追溯补给的友方空军基地（多基地由 `rebuildHex` 指定），HQ/炮兵在右键菜单显式二选一，并有专规运行时回归 |
| `move.breakout` | 通规 12.8e | 已完成 | L1 `breakout_actions.gd` eligibility/plan/collect_returns；`match.gd` 注入 `breakoutFacts`（断补首回合、MA、可达友军格、轮式 EZOC-free 路径），`eligibility` 校验行动方；`match_session` 命令 `breakout`/`breakout-return`、`table.gd` 右键「突围（12.8e）」与增援抽屉突围返场入口；`state.breakoutDue` 到期阻塞推进并给出候选格，`place_breakout_return` 落盘回盘面/清 DG/reserve/保留 `stepsLost`；运行时 `_breakout_attempt_work`/`_breakout_return_work` 与会话 `_series_command_chain` 回归覆盖 |
| `move.modeChange` | 通规 | 已完成 | 开拔前翻面、初设格内调整；反应/进击阶段释放本方预备（永久移除预备标记、本阶段置已释放旗标，换段/换方/换回合清除；反应半 MA、进击全 MA） |
| `move.consolidate` | 通规 13.9 | 已完成 | §13.9 四型整编：L1 `consolidation_actions.gd` + 斯摩棱斯克 `consolidation_options`/`consolidate` 薄封装与 `consolidate` 会话命令；1–3 型仅本方增援阶段、4 型任何阶段；13.9-2/3 从死亡堆按 `formation` 换入；专规 3.3d 轴心多单位编队否决（飞机豁免）；右键「· 整编」抽屉按规划器选项列按钮，`ActionUI.consolidation_choice` 可直接复用 |
| `move.order` | 通规 6.x | 已完成 | 6.x 普通地面移动：`move_plan` 预览与 `move_unit` 落位（MP/燃料/ZOC 停顿/进格控制/夺取），三阶段按 `Activity.can_move` 与模式预算许可；对应 Web `beginMoveFor()` |
| `move.overrun` | 通规 §8.0 | 已完成 | L1 `overrun_actions.gd` 候选与宣布/掷骰（移动阶段 3 MP、反应阶段已释放预备校验），`roll` 接收 `defenderTerrain`/`attackerTerrains` 并经 `match_session` 的 `overrun-roll` 透传到战斗列；`table.gd` 点击与右键敌人格「突袭（3 MP）」、`overrun_declare`/`overrun-roll` 状态机与回归（守方 Woods 使 `defense==1.5`） |
| `move.railTransport` | 通规 13.x | 已完成 | 铁路寻路、轨距/敌占/ZOC 检查、运力扣减、终点落位、右键选目标 |
| `move.railConversion` | 通规 13.3f/13.3g | 已完成 | 13.3f/13.3g：普通移动进入铁路格自动换轨（按格计 min(4,MA) 额度、不耗额外 MP/SP）；战斗面或 DG 朝战斗面、敌 ZOC 拒绝、按单位/格记账；铁路修理单位战斗模式可铁路运输、任意铁路格上下车、卸货保留剩余 MA、不能经新换轨格接力；`advance()` 清零阶段账；Railhead 随换轨网络推导并绘出“端”标记 |
| `move.loadUnload` | 通规 13.4 | 已完成 | 运输点数装载/卸载/合并/拆分接线；空运/空投货物由 `AirMissionActions._deploy_cargo` 逐件掷骰并部署单位/运输点，空投计划按 §14.10b 前置校验 |
| `move.construction` | 通规 13.8 + 专规 3.5 | 已完成 | 空军基地修建（工兵 2 格内、未移动、4T，跑道升级 3T 判据）/降低已接（通规）；运输破坏标记（通规）；施工标记（桥梁/简易机场，专规 3.5）已接运行时/命令/右键/回归，`map_canvas.gd` 绘出“桥/场”盘面标记 |
| `move.hedgehog` | 通规 16.0 + 专规 1 级封顶 | 已完成 | 环形工事修建/降低：本地 1RE 战斗模式未移动单位或 2 格内工程单位（HQ `engineering_when_combat` 按 13.8a），步行 MP 2 格，修建 2SP/8T、降低免费，同格每回合 ±1 级，专规 1 级封顶与印刷永久工事不可降均由 `hedgehogBuild`/`hedgehogReduce` 否决；动态等级并入 `fortLevel` 供战斗/轰炸/格信息与地图徽记 |
| `move.breakdown` | 通规 20.0 | 已完成 | L1 `breakdown_actions.gd` 创建/吸收拆分团；`match.gd` 薄封装与会话命令 `breakdown-create`/`breakdown-absorb`；`table.gd` 右键菜单；`smolensk_runtime_cases::_breakdown_work` 回归 |
| `move.dumpBlow` | 通规 12.11a | 已完成 | 12.11a 补给站销毁：本方移动/反应/进击阶段，每阶段每站一次，1d6 查 25/50/75/100% 表按 T 取整，目标默认为全部整 SP（余数 T 与运输点数不受影响）；支持 `requestedTokens` 部分销毁；记账用 `state.dumpBlowAttempts`（按回合/阶段/行动方盖戳），结果由右键菜单“销毁补给站”与最小确认抽屉触发 |
| `move.extenderConvert` | 通规 12.7 / 9.14d | 已完成 | 5 点组成延补队/翻回运输点，右键自动凑行；§9.14d 崩溃：进格遇敌延补队与主动 `extender-collapse` 命令共用 `ExtenderActions.collapse_outcome`，位移到合法落点翻面，无合法落点原地翻面掷 §9.14c 夺取表 |
| `barrage.declare` | 通规 §10 | 已完成 | 预览/观察员/付款/开火已接；`targetKind` 支持战斗单位/空军基地/港口/运输破坏，独立 RE 炮兵分档、补给缓存支付、战略目标修正全接 |
| `combat.declare` | 通规 §9 | 已完成 | 基础 declare/roll/settle/retreat/advance 已接；守方地形声明 chips 落 `roll`；奇袭在 `roll_combat` 内；结果窗用 `CombatOptionsActions.plan_splits` 生成按钮、`choose_split` 给默认推荐；战斗窗为真实 0–8 九步状态机（宣布/补给/行动值/地形/奇袭/骰子/战果/撤退/推进），前进走 `CombatSteps.flow_advance` 并由 `nine_next`/`nine_stage` 取阶段与阶段名；特殊战斗进格 §9.14e/f 已接 `resolve_special_combat` 并有 `_special_entry_work` 回归 |
| `supply.recovery` | 通规 12.10 | 已完成 | `InternalStocks` 恢复成本（单军力 Low 2T / 多军力按存活 RE 最低 2T，Exhausted 两倍）与整批恢复规划；`SupplyActions.recovery_duties/plan_recovery`、`supply-recover` 命令、补给抽屉恢复步骤条；不足全额耗尽 T、Exhausted 够 Low 先降 Low、余数记浪费 |
| `supply.draw` | 通规 §12 | 已完成 | 完整补给阶段：`open` 断补 HQ 标记/缓存清账 → `recovery_duties/recover` 储备恢复（12.10e）→ `assess` 逐单位评估 → §12.6c `eat_sources/eat` 吃地图供养（逐单位/整堆，按来源组已供养 RE 增量计 T）→ `groups/choose/assign` 断补组付款来源与损耗分配 → `close` 收口；`Supply.groups/choose/eat/recover/close` 返回规划摘要，`open/close` 随阶段切换自动调用 |
| `supply.fuel` | 通规 | 已完成 | 单位供油窗与付款来源 |
| `supply.attrition` | 通规 §12 | 已完成 | 断补损耗分配窗与落盘 |
| `reserve.release` | 通规 5.7b | 已完成 | 5.7b：反应阶段非阶段方 / 进击阶段阶段方右键释放本方盘上预备；`mode_actions.gd::plan_release_reserve` + `reserve-release` 命令 + 换段清除已释放旗标 |
| `exclusive.forage` | 通规 12.6c 形状 + 专规 1.7/21.10 | 已完成 | 专规 1.7/21.10 补给缓存就地取给：`supply_actions.gd::forage_options/plan_forage` + 运行时 `forage_options/forage` + `supply-forage` 命令 + 界面吃缓存入口与夹具断言 |
| `exclusive.panzerObligation` | 专规 3.4/3.4a/3.4b | 已完成 | 投 DG（3.4a）/补给归组（3.4b）/右键“装甲义务（3.4）”抽屉（`_panzer_drawer` 列 Guderian/Hoth 义务原因与单位按钮，发 `panzer-dg` 命令）已接；运行时 `_panzer_dg_work` 覆盖义务去重/DG 落盘/8-19 到期，会话 `_series_command_chain` 覆盖命令落盘与修订；3.4a 默认生效、3.4b 按共识选项开关 |
| `air.mission` | 通规 §14–§15 | 已完成 | 轰炸/低空扫射/运输破坏落点/转场/空运/空投/扫场/拦截/巡逻区/Flak 已接；`_air_drawer` 拦截机选择不再每渲染清空，防空方飞机以应战 chips 选择并传入 `air-interception`；`_deploy_cargo` 门槛收口为单一 `checked.success`；`patrol_zone_hexes` 兼容 Dictionary 盘面格区（修巡逻区恒空）；会话 `_series_command_chain` 覆盖 `airdrop-plan` 与 `air-interception` 落盘 |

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
- [x] **通规 UI 共享层（2026-12-21）**：见「架构收口」与 [`通规UI复用层.md`](通规UI复用层.md)。斯摩棱斯克盘面不再持有 v32 壳文件，只注入双方/棋子工厂/落点；`check-series-ui.ps1` 通过（5 个共享文件无作品引用与专规词）；`series_ui_cases.gd` 199 checks / 0 fail；`smoke_smol_ui.gd` 零脚本错误。
- [x] **本轮补齐（2026-12-21）**：炮击窗口共享化（`series_barrage_ui.gd`）；P0-3 战斗补给 `defenseOptions`/内部库存/付款列表透出；P0-4 突袭（点击/右键、反应阶段已释放预备校验、3 MP）与突围右键接线、结果窗吃损按钮走 `CombatOptionsActions.plan_splits`/`choose_split` 并带“退M”预览；空军执行链补齐低空扫射、转场（Fighter 正常航程保持 Active）、空运落位/逐件部署、空投运力与 §14.10b 计划、战斗机扫场空战、拦截/巡逻区/防空 Flak；专规 3.5 建造标记（含盘面“桥/场”可视化）与 2.3c 方面军预备队接入运行时/会话/右键菜单与回归；3.4 装甲义务抽屉（`_panzer_drawer`）；免费铁路走 L1 规划器，§3.6 补给列车落点留作品层。
- [x] 回归（2026-12-21 Review 收口）：`TOTAL ok=688 fail=0`（data 77 / rules 176 / runtime 382 / revised 53）；通规动作夹具 `ACTIONS ok=590 fail=0`；`SERIES_RUNTIME ok=104 fail=0`；`MATCH_SESSION ok=54 fail=0`；通规 UI 夹具 `series_ui_cases` 218 / 0；`check-layers.ps1`、`tools/check-actions.ps1`（22 规划器）、`tools/check-series-ui.ps1`（5 共享文件）、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`（296 条零引用白名单）、`tools/clause-coverage.ps1`、`tools/duplicate-scan.ps1` 全部通过；UI 冒烟 `SMOKE OK scenario=01-smolensk-campaign actor=axis`。
- 口径说明：对局 UI 按极简设计不设独立特殊战斗折叠窗口与规则查询入口，格内特殊目标按进格自动结算并以抽屉/提示摘要呈现；`check-master-discipline.ps1` 已清零并通过。

## 开局前剧本选择与交互对齐（2026-12-22，对照 Web ScenarioSetupView.vue）

- [x] **【通规 UI】开局前剧本选择组件（`scripts/view/pregame/`）**
  - 新增 `pregame_setup_model.gd` 纯视图模型与 `pregame_scenario_view.gd` 896×414 画板：左列「选择剧本」单组列出全部剧本（顶部计数按唯一剧本 id），右列决策列（事实行、备注、模式 chips、开局共识折叠/12 条复选行、底部唯一主按钮）；信号 `scenario_picked(id, teaching)/option_toggled/options_toggled/mode_picked/primary_pressed/list_scrolled`。先手方文案由作品数据 `firstPlayerLabel` 提供，预游戏共享层不写死阵营标签（门禁 `check-series-ui.ps1` 对 `pregame` 目录拦截阵营词）。教学模式引导与专用初设尚未接入运行时，因此不摆独立教学入口（避免选中后与常规局无差别），Intro 仍在常规组可开且卡片只标「单回合」、不显示教学承诺。
  - 新增 `scripts/session/pregame_data.gd` 读取 `works.json.pregameData` 归一数据；`tools/check-series-ui.ps1` 扫描目录扩到 `series_ui` + `pregame`（9 个共享文件无作品引用/作品名/专规词）。
- [x] **【数据】两作预游戏数据包**
  - `works/smolensk/data/pregame.json`（8 剧本：先手/初设/回合/天气/单回合/禁用选项/玩家备注/任务简报；12 条共识稳定 id+中文标签）；`works/third-winter/data/pregame.json`（6 条可选规则）；`data/catalog/works.json` 两作增加 `pregameData`。第三冬直接复用同一组件，无共享代码改动。
- [x] **【专规】斯摩棱斯克选项接线与简报**
  - `works/smolensk/rules/options.gd`：`TOKEN_KEYS` 稳定 id→布尔键、`resolve()` 兼容新旧存档、`compile_options()` 只输出 9 个规则键；`Match.start` 以 `optionalRulesForbidden` 决定是否忽略选项（Intro 强制不采用），`state.options` 保存归一结果；4.1a-3.4 与 3.4b 的 `panzerDividingLine/panzerSupply` 互斥关系在 `_panzer_rules_active` 收口。
  - `scripts/menu.gd` 删除硬编码 `OPTIONAL_RULES`，剧本页接共享组件、共识选项内联展开、主按钮先弹 `briefing` 模态（目标/胜利条件/特殊限制）再进对局；请求带 `optionalRules`、`skipBriefing`、`optionalRuleLabels`。`works/smolensk/view/table.gd` 简报抽屉改为只读显示已选共识（不再局内勾选），`_ready` 读取开局请求选项。
  - 口径：`4.1a-2.3e`、`4.1a-3.4`、`4.1c-rail-repair`、`3.4b-sp-panzer` 已进入规则/匹配层；其余 8 条（地图外盒隐藏、秘密掷骰、同步回合、4.1b、4.2a、4.2b、4.2c、4.3）当前只持久化/展示，未宣称生效。
- [x] **【通规交互】对局热键与地图双击**
  - 新增 `scripts/view/series_ui/series_hotkeys.gd`（Enter 推进 / U 撤销 / Esc 取消 / +- 缩放 / 0 适配）；`works/smolensk/view/table.gd` 用热键分发并保留 Esc 分层关闭；`map_canvas.gd` 增加 `hex_double_clicked`，`table.gd` 双击己方单位选中/切回/收起。
- [x] **回归与门禁（2026-12-22）**
  - 新增 `tests/cases/smolensk_pregame_cases.gd`（Options/PregameData/Model/Match/Hotkeys 专项 57 断言通过）；菜单/桌面试装通过；截图验收见 `E:\OCS\工作文件\pregame_shots\smolensk_pregame_options.png` 与 `smolensk_briefing.png`（左列计数 8 与顶栏一致、标题不再被主菜单按钮遮挡）。
  - 门禁：`tools/check-series-ui.ps1`（9 文件）、`check-layers.ps1`、`tools/check-actions.ps1`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`（296 条白名单）。

## 验收与门禁

- 回归入口（斯摩棱斯克运行时）：`Godot_v4.7.2-stable_win64_console.exe --headless --path E:\godot\OCS_EASTERN --script E:\OCS\工作文件\check_smol_tests.gd`
- 通规动作夹具：`E:\OCS\工作文件\check_series_actions.gd`（`ACTIONS ok=633 fail=0`）；通规 UI 夹具：`E:\OCS\工作文件\check_series_ui.gd`（`218 checks / 0 fail`，不加载 `works/`）；`check_series_runtime.gd`（`SERIES_RUNTIME ok=104 fail=0`）；通规地面移动夹具 `tests/cases/series_ground_move_cases.gd`（28 checks / 0 fail）；会话适配器 `tests/cases/match_session_cases.gd`（`MATCH_SESSION ok=54 fail=0`）。
- 静态门禁（须用 PowerShell 7 `pwsh -File` 运行，Windows PowerShell 5.1 会因 UTF-8 中文无 BOM 误报解析错）：`check-layers.ps1`、`tools/check-actions.ps1`（22 个 L1 规划器）、`tools/check-series-ui.ps1`（5 个通规 UI 文件）、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`（296 条零引用白名单）、`tools/clause-coverage.ps1`（451 条：442 引用 + 9 结构性豁免 + 0 未引用）、`tools/duplicate-scan.ps1` 全部通过。
- 当前基线：`TOTAL ok=729 fail=0`（`smolensk_runtime_cases` 423 checks，另 data 77 / rules 176 / revised 53）；通规动作 633 checks / 0 fail；通规 UI 218 checks / 0 fail；`SERIES_RUNTIME` 104 checks / 0 fail；`MATCH_SESSION` 54 checks / 0 fail；通规地面移动 28 checks / 0 fail；UI 冒烟 `SMOKE OK scenario=01-smolensk-campaign actor=axis`。
- 每项修复需新增至少一条能区分旧实现的断言；不改无授权范围，不运行 `ai-selfplay`。通规项必带「不加载作品」的夹具；专规项必带真实斯摩棱斯克开局→命令→状态断言。