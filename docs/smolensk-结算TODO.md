# 斯摩棱斯克 Godot vs Web 结算 TODO

2026-12-20 建立。对照基准：Web 版 `D:\OCS\smolensk\src\engine\`（完整结算引擎，约 1.5MB）与 Godot `works/smolensk/runtime/`、`works/smolensk/rules/`、`scripts/rules/series/`。规则口径以 OCS v4.3 与 Smolensk Living Rules 1.1 原文为准，Web 只作实现对照。

> 工作原则：后续参考 Web 版斯摩棱斯克，主要是复用其**交互设计与 UI 设计**；规则实现可以参考 Web 的代码结构，但凡与 OCS v4.3 / Smolensk Living Rules 1.1 原文不符合的，一律按规则原文改，不把 Web 的简化或偏差当标准。

## P0：结算正确性

- [x] **P0-1 炮击战果落盘**
  - 现状：原 `match.gd::_apply_barrage_code()` 把 DG 写到无人读取的 `state.dg`；`1/2` 取整骰按奇数判损；减步未更新 `stepsLost`；重复写入 `destroyedByEnemy`。
  - 已修：`barrage_resolution.gd::outcome_code()` 解析 `-` / `DG` / `#` / `1/2` / `[1/2]`（1/2 掷骰 4–6 损 1 步，环形工事 ≥3、飞机轰炸、无观察员、战略轰炸时 `[1/2]` 直接 DG）；`match.gd::_apply_barrage_code()` 用 `Modes.disorganize_hex()` 把 DG 落到目标格全部敌方战斗单位，并同步 `steps` / `stepsLost`。
  - 验收：新增 10 条回归，`340 checks / 0 fail`。
- [ ] **P0-2 炮击完整交互**
  - 现状：`match.gd::artillery_barrage()` 单函数结算，观察员写死 `spotter: true`，自动取第一个补给源，缺 `barrage-interaction.ts` 的 declare / supply / shifts / dice / outcome 状态机；损失由程序按堆叠顺序分配。
  - 缺口：正确观察员判定与无观察员左移；炮兵/弹药缓存/普通补给支付选择；目标玩家分配受损单位；设施/机场/港口/战略目标轰炸；多炮兵合打与独立 RE 炮兵。
  - 验收：按 §10.0b、§10.0c、§10.0e 建会话命令与回归。
- [ ] **P0-3 陆战接入战斗补给通规模块（部分完成）**
  - 现状：`land_combat.gd` 预加载 `combat_supply.gd` 却手写共同补给源；攻方按整组共同源付款，守方只取一个共同源；未接 §12.10g 内部库存与逐单位付款。
  - 已完成：新增 `works/smolensk/runtime/combat_ledger.gd`，把盘上补给站/运输车货载按可达性提供给 `CombatSupply.attack_with_supply()` 与 `defend_with_supply()`；`LandCombat.roll()` 支持逐单位 `attack_payments` / `attack_internal` 与 `defense_payments` / `defense_internal`，旧单源参数保持兼容；账本先记本地副本，掷骰与双方供应都成功后才 `commit()`，失败不漏扣。
  - 仍缺：单位内部库存字段/恢复与在 UI/会话层透出付款计划；`declare()` 的 `defenseOptions` 枚举；`defend_with_supply` 的守方不给补给战力折减验收用例。
  - 验收：新增 5 条回归（缺枚攻方付款被拒且不扣、多源攻方 + 守方付款分别扣源）。
- [ ] **P0-4 陆战完整流程**
  - 现状：`land_combat.gd` 只有 declare / roll / settle / retreat / advance。
  - 缺口（对照 `battle.ts`、`combat-interaction.ts`、`special-combat.ts`、`overrun.ts`、`breakout.ts`）：战斗编成复核、守方地形声明、反坦克倍率与战斗力修正、奇袭、战斗选项分配/拆分、对补给站/运输/延补队/空军基地/环形工事的特殊战斗、超限攻击、突围、9 步交互状态机。
  - 验收：按 §9.3–§9.14、§8.0、附则拆分逐项补函数与用例。
- [ ] **P0-5 补给网络与补给阶段（部分完成）**
  - 现状：`board.gd::supply_network()` 只传固定补给源、控制格、HQ；不传 `extenders`；`supply.gd` 只有首次断补 HQ 的补给缓存续补与断补堆叠掷损耗。
  - 已完成：开局状态初始化 `extenders: []`；`board.supply_network()` 把 `state.extenders` 传入 `SupplyNetwork`，延补队可成为追溯补给源与铁路入口。
  - 仍缺：延补队创建/坍塌/连锁（§12.7）；§12.6c 吃地图（从可达补给站/HQ 耗 1T 喂 ≤2 RE）；§12.10 内部储备恢复；§12.11 补给站破坏；补给阶段完整 `assess/selectSource/pickup/resolveOos` 流程。
  - 验收：新增 3 条回归（远端格无延补队不通、延补队判定可连接、延补队格成为来源）。

## P1：链路与规模缺口

- [ ] **P1-1 空军非轰炸任务**
  - `execute_air_mission()` 对 `transport`、`base-transfer`、`hip-shoot`、`fighter-sweep`、`air-drop`、`trainbusting` 只记任务并置 inactive；无空战、拦截、防空炮火、返航/转场落位、空运装卸、空投、运输破坏落点效果。
  - 对照 `air-interaction.ts`、`air-mission.ts`、`air.ts`、`air-supply.ts`、`air-cargo*.ts`、`air-unit-movement.ts`。
- [ ] **P1-2 铁路与运输**
  - `state.railCapRemaining`、`state.railHeads` 初始化后未消费；没有铁路移动、铁路容量扣减、轨距转换、railhead 推导、车辆装卸与运输点合并拆分。
  - 对照 `rail.ts`、`rail-supply.ts`、`special-combat.ts::planTransportSplit`。
- [ ] **P1-3 初设与增援**
  - `opening.gd` 条件落点取第一个基地/HQ，找不到退回活动区首尾格；formationDraw 移位自行扫公路。对照 `setup.ts`。
  - 方面军预备队 `SovietRules.frontal_reserve()` 未接流程；免费铁路到达与 `railCap` 扣减未接。
- [ ] **P1-4 工程与合并**
  - `axis_rules.gd::construction_plan()` 只是判定，没有建造/拆除动作；无空军基地/工事施工、无 `consolidation.ts` 合并流程。
- [ ] **P1-5 天气与胜负**
  - `advance()` 天气只产出空中 `limited/normal`，地面写死 `good`，`board.cost()` 未传天气；对照 `weather.ts` 地面/飞行双轨。
  - `victory.gd` 只保留核心判定，VP 明细/累计与 Web 版差距待逐项核对。

## 验收与门禁

- 回归入口：`Godot_v4.7.2-stable_win64_console.exe --headless --path E:\godot\OCS_EASTERN --script E:\OCS\工作文件\check_smol_tests.gd`
- 当前基线：340 checks / 0 fail（2026-12-20，含本轮炮击/战斗补给/延补队回归 19 条）。
- 每项修复需新增至少一条能区分旧实现的断言；不改无授权范围，不运行 `ai-selfplay`。