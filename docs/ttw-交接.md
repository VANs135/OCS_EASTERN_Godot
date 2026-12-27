# 《第三个冬天》电子化工程交接（2026-12-15）

- 仓库：`E:\godot\OCS_EASTERN`
- 分支：`master`，跟踪 `origin/main`
- 当前基线：`da5e28e`（可选规则改为开局前选择，4.1 记分改到部队上场）
- 远端：`https://github.com/VANs135/OCS_EASTERN_Godot.git`
- 回归：最近完整绿 `15822/15822`；本轮可选规则模块 1768 + 556 checks 通过
- 本文接替 `docs/2026-12-02-第三冬工程交接.md`；旧文里的脚本数、用例数、回归数和“未 push”状态都已过期，只保留历史过程价值。

## 0. 一页结论

- 工程是 **Godot 4.7.2 + GDScript**，没有 TypeScript 运行时；`menu.tscn` 是入口，08 有独立匹配器，01–07 走战役状态机，09 走基洛沃格勒开局/回合链。
- 分层是 **L1 通规集 + L2 专规集 + D 数据包 + 剧本薄接线**，不是三层架构。L1 只吃中立事实，不认识剧本；L2 是唯一对局状态写入者。
- 当前规模：L1 `90` 个 `.gd` / `9,908` 行；L2 `122` 个 `.gd` / `32,191` 行；九个剧本目录 `16` 个 `.gd` / `1,410` 行；`26` 个数据包 JSON；`214` 个测试文件 / `35,013` 行；`502` 个提交。
- 九个剧本的阶段审计都已到 `ended`，但**实盘移动、战斗、增援、随机事件、中途存读档的逐剧本验收仍未完成**；这是当前最大的交付缺口，不要把“审计到结局”当成“可交付”。
- 2026-12-15 的可选规则改动（`da5e28e`）已把 21.2 / HR-7 / 4.1–4.4 统一到「选剧本前勾选、进入对局锁定」；4.1 改为部队真正上场时给苏军 +2 VP。复审范围 `411833d..da5e28e`，未发现当前可触发的本次变更缺陷；旧档迁移因当前没有旧存档，不作为阻塞项。
- 2026-12-10 的 L2 门禁修复已把剧本专属的方面军编成逻辑、集团军 HQ 类别迁到数据驱动；`check-layers`、`check-scenarios`、`check-master-discipline` 均已通过。

## 1. 环境、运行与验证

### 1.1 必需路径

```
Godot  = E:\godot\Godot_v4.7.2-stable_win64_console.exe
仓库    = E:\godot\OCS_EASTERN
临时产物 = E:\OCS\工作文件
规则原文 = D:\war game\OCS各作数据库\OCS第三个冬天\TTBDATA NEW\_source_text\_ocs_v43_clean.txt
通规知识库 = D:\OCS\skills\ocs-rules-v43
```

PowerShell 7；Python 3 只用于数据核对/夹具生成，不是运行时依赖。不要把临时文件写到 C 盘仓库或仓库根。

### 1.2 启动

```powershell
# 编辑器
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --editor --path 'E:\godot\OCS_EASTERN'

# 直接启动
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'E:\godot\OCS_EASTERN'

# 无头自检（只验证启动）
.\run.ps1 -Headless
```

单文件语法检查：

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'E:\godot\OCS_EASTERN' `
  --check-only --script res://works/third-winter/rules/ground_move.gd
```

### 1.3 全量回归

```powershell
Set-Location E:\godot\OCS_EASTERN
.\run-tests.ps1 *> 'E:\OCS\工作文件\ttw_full.log'
Select-String -Path 'E:\OCS\工作文件\ttw_full.log' -Pattern '通过|失败 ·|SCRIPT ERROR'
```

注意：

- `run-tests.ps1` 固定传六个 08 夹具，**第 6 个必须是 `08-arrivals.json`**；传 `08-air.json` 会得到偏低的假绿。
- 本机完整回归约 **10–13 分钟**，建议后台跑。命令 5 分钟回收限制会截断前台等待，不要据此判断失败。
- 通过行是 `Godot 迁移基础检查 15822/15822 通过`（2026-12-13 完整绿基线）；新增用例后总数应只增不减，以当次日志为准。
- 日志里的 `Parse JSON failed` 来自 `save_resume_cases` 的坏档拒绝用例，`[Native] 失败：局面已更新，请重新选择` 是陈旧修订拒绝用例，都是预期噪声；真正失败看 `失败 ·` 行。
- `run-tests.ps1` 检测到 `SCRIPT ERROR` 会强制退出 1，即使引擎本身退出码为 0。
- 测试下限在 `tests/runner.gd` 的 `MIN_CHECKS=11700`；新增用例应保持总数只增不减。

### 1.4 静态门禁现状（2026-12-10 复跑）

```powershell
.\check-layers.ps1 -Quiet
.\tools\check-scenarios.ps1
.\tools\check-judgements.ps1
.\tools\check-master-discipline.ps1
.\tools\clause-coverage.ps1
```

本次结果：

| 门禁 | 结果 |
| --- | --- |
| `check-layers.ps1 -Quiet` | 通过：L1 不引用 L2/L3，L2 不引用 L3，L3 不引用跨层；表归属与条款注释通过。 |
| `check-scenarios.ps1` | 通过：字段齐、registry 对齐、专规层无剧本标识、作品间无交叉引用。 |
| `check-judgements.ps1` | 通过：307 条零引用均在白名单（2026-12-14 复跑）。 |
| `check-master-discipline.ps1` | 通过：两层规则代码里没有剧本专属字面。 |
| `clause-coverage.ps1` | 451 条：已引用 442、结构性豁免 9、未引用 0（2026-12-14 修口径，只算目录内条码）。 |

2026-12-10 的修复把 `campaign_formation_bounds.gd` 从“L2 动态加载剧本目录”改成“L2 通用实现 + 数据包 `view.scenario.formationBounds` 开关”；07 的 `front_bounds.gd` 只保留转发。`campaign_front_barrage.gd` 的 07 HQ 类别集合也迁到数据包 `view.scenario.armyHqKinds`。这两条不再计入门禁债。

`duplicate-scan.ps1`、`delegation-audit.ps1`、`scenario-reachability.ps1` 本轮未复跑；上次记录分别是 10 处已判定的并行实现、审计文档可重写、96 个模块中 61 跨剧本/33 单剧本/2 未达。接手后按需重跑。

## 2. 架构与职责

### 2.1 分层

| 层 | 路径 | 职责 |
| --- | --- | --- |
| 核心 | `scripts/core` | RNG、命令修订/回执、`Result` 返回契约。 |
| L1 通规集 | `scripts/rules/series` | OCS v4.3 的无状态判定：ZOC、模式、地形取费、补给网、战斗、炮击、航空、编制、阶段等。 |
| L1 契约 | `scripts/rules/series/contracts` | `board.gd`、`command.gd`、`unit_model.gd` 等公共形状。 |
| L2 专规集 | `works/third-winter/rules` | 第三冬专规、战役状态机、补给阶段、战斗结算、事件、方面军、KG、罗马尼亚、铁路等；唯一写对局状态。 |
| D 数据包 | `works/third-winter/data/packs` | 九个开局包 + 08 功能夹具，共 26 个 JSON。 |
| 地图/规则数据 | `works/third-winter/data/map` | `board-rules.json`、地图标定、POI/轨距/日期源等。 |
| 剧本接线 | `works/third-winter/scenarios` | 九个剧本目录；多数只有 `scenario.json`，02/04/05/06/07/08/09 有薄规则/匹配器。 |
| 会话/视图 | `scripts/session`、`scripts/view` | `LocalSession`、原生桥、存档、菜单投影。 |
| 测试 | `tests/cases` | 每个文件 `static func run(ctx)`，由 `tests/runner.gd` 扫描。 |

层间约束：L1 不得 `preload` L2/L3，L2 不得 `preload` L3；L2 的剧本差异应走数据/registry，不在共用层写 `if scenario == ...`。

### 2.2 入口链

```
menu.tscn
  -> scripts/menu.gd
  -> main-native.tscn
  -> scripts/session/native_bridge.gd
  -> scripts/session/local_session.gd
  -> 作品会话（campaign / scorpion / kirovograd）
```

- 01–07：`LocalSession` 按数据包/场景目录选择战役控制，进入 `works/third-winter/rules/campaign.gd` 战役状态机；01/03 只有 `scenario.json`，02/04/05/06/07 只有薄专规模块。
- 08：`scenarios/08-korsun-pocket/scorpion_match.gd` 是独立匹配器；`complete-reaction/combat/exploitation/cleanup` 走 `PhaseFlow.apply`，`complete-reinforcement` 直接走 `Reinforcement.apply`。
- 09：`kirovograd_match.gd` / `kirovograd_turn.gd` 管开局与首回合，后续阶段接共用战役阶段。
- 视图：`dnieper_view`（战役）、`scorpion_view`（08）、`kirovograd_view`（09）。

### 2.3 规则与数据的关系

- L1 每个模块头注释标 `§` 条款；`docs/clause-catalog.md` 是条款索引，`docs/check-judgements` 统计判据是否有生产消费者。
- 新增判据必须带生产调用；没有消费者的进 `docs/unwired-judgements.md` 白名单，白名单只能减不能增。
- 开局包、轨距、补给源、计分、增援表、事件表都在数据层；规则代码不硬编码剧本格号/日期。

### 2.4 同仓其他作品

`works/` 下除 `third-winter` 外还有 `smolensk`、`tfb`、`crimea` 和 `linked-campaigns`。本文主要交接第三冬；修改 L1 `scripts/rules/series` 会同时影响这些作品的共用规则，必须跑全量回归。它们的 `runtime`、`data`、`scenarios` 各自独立，不要按第三冬的目录形状去改。

## 3. 当前状态

### 3.1 规模

| 项 | 值 |
| --- | --- |
| L1 | 90 个 `.gd`，9,908 行 |
| L2 | 122 个 `.gd`，32,191 行 |
| 剧本 `.gd` | 16 个，1,410 行（不含 `scenario.json`；含转发文件） |
| 数据包 | 26 个 JSON |
| 测试 | 214 个文件，35,013 行 |
| 提交 | 502 |
| 完整回归 | 最近完整绿 15,822/15,822；当前模块回归见 §1.3 |
| 剧本目录 | 9 个 |

九个场景 id：

`01-dnepr-battles`、`02-gotterdammerung`、`03-red-thunder`、`04-mansteins-fire-brigade`、`05-ii-ss-pz-corps-strike`、`06-rumanian-finish`、`07-hubes-pocket`、`08-korsun-pocket`、`09-kirovograd-armor-defense`。

### 3.2 九个剧本的当前验收状态

| 剧本 | 当前最强验证 | 仍需补 |
| --- | --- | --- |
| 01 | 快速回放分段到 T39（1944-02-01），补给阶段触发突然死亡 VP −2、轴心胜、`ended`；T25–T39 快照在 `E:\OCS\工作文件\ttw01_samples` | 63 回合全本按用户口径不跑；实盘移动/战斗/事件/存读档逐段验收未完成 |
| 02–06 | 阶段审计已到 `ended`；02 到第 3 回合预回合，04–06 到第 9/6/6 回合终局 | 实盘操作与随机事件、存读档覆盖 |
| 07 | 快速回放补玩家划界后从 T8 续跑 42 步到 `ended`（T8，soviet，vp=3） | 边界必须玩家在苏军增援阶段划；审计脚本不能代替实盘拉线/编成校验 |
| 08 | `scorpion-flow-audit` 348 步到 `ended`（T8，1944-02-19，minor axis）；首回合原生重放 47/47 | 实盘全流程、UI 面板、存读档 |
| 09 | 开局/首回合与后续战役阶段用例 | 全流程实盘验收 |

结论：**9/9 是“阶段审计到结局”，不是“9/9 实盘可交付”**。下一步验收必须逐剧本补真实移动、战斗、增援、事件和中途存读档。

### 3.3 最近完成的主线（截至 2026-12-15）

- **2026-12-14～15 可选规则与收尾**：21.2 / HR-7 / 4.1–4.4 全部改为开局前勾选，`4.1` 只在部队落图时 +2 VP；9.14b–f 战役层进格夺取、9.14d 原格口径、9.14f 场外空军盒、08 子层地图与 Ju.87G 数据修正均已落地。复审 `411833d..da5e28e` 未发现当前可触发缺陷。
- **规则修正 `540e28d`**：Internal Stocks 改为每单位 2T（2 RE Low=2T、3 RE Low=3T）；守方内部储备与盘上补给可混合；`armor/mech/other` 词表；有效预备标记；轰炸密度按实际 RE、只有多步单位/编队封顶 3；燃料只收使用轮式/履带 MP 的战斗单位。
- **2026-12-10 门禁修复**：07 方面军编成边界逻辑迁入 L2，按 `view.scenario.formationBounds` 启用；07 的 `front_bounds.gd` 降为转发。`armyHqKinds` 也进 07 数据包，`campaign_front_barrage.gd` 不再写剧本号。完整回归仍为 `14406/14406`。
- **`4bdaf9d`**：规则边界用例与回归覆盖；**`5a368ad`**：Army HQ 编属/时序进入战役审计；**`844a63b`**：增援候选查找加速；**`6eb1982`/`2ec15de`**：3.3b-C 最低编成可行性放宽与 07 收口。
- **12-08 主线**：07 方面军边界改为玩家划定并跨回合继承；3.3b-E 路径级边界补给；01 快速回放检查点；反坦克三档与 08 Flak 数据落库；12-07 的专规接入、随机事件、2.4c、2.5b、铁路/航空盒等继续收口。
- **更早的 12-03 主线**：1.2a 图外铁路、1.2b POI 卸车、1.3 罗马尼亚航空盒、1.4d 赫尔松渡轮、1.5b 舟桥、1.6b 铁路炮兵、1.9 事件表、2.5b 罗马尼亚崩溃、3.3 方面军、5.0a VP 日程等。

## 4. 已裁决口径（不要翻案）

以下口径是用户逐条确认或代码/用例已经锁死的，接手时不要凭旧注释或印象改回：

1. **Internal Stocks 恢复费**：Low 每单位 2T；多军力单位按当前 RE 数计，2 RE Low=2T、3 RE Low=3T；Exhausted 为两倍（2 RE=4T、3 RE=6T）。旧文档里的“2 RE 每档 4T”已废弃。
2. **守方战斗补给**：12.4 整堆 2T（≤1 RE 为 1T）；12.10a 只有无法取得盘上补给才用部队储备；12.10g 储备与 SP 可混合，单个算子不能同时用两种；混合时外部付款只按外部单位子堆计价。全外部仍按整堆 2T/1T。
3. **单位类别**：规范词表是 `armor` / `mech` / `other`；`armored` / `mechanized` 只作读入别名，不写回盘面。
4. **预备突袭**：只有仍有效的预备标记禁止突袭；`reserve:false`、空字符串、`released:true` 放行。
5. **轰炸密度**：按实际 RE 累计，保留小数；只有单个多步单位或多单位编队最多按 3 RE，其他单位按实际 RE。`campaign_combat` 的战役炮击同一口径。
6. **燃料**：只有使用轮式/履带 MP 的战斗单位需要燃料；步行、非战斗运输卡车、舰船、飞机、补给单位不需要。`mobility` 规范值只有 `leg/wheel/track`，旧词 `truck` 归一为 `wheel`、`halftrack` 归一为 `track`。
7. **08 增援阶段不查超堆**：4.8a/13.6a；08 的 `complete-reinforcement` 走 `Reinforcement.apply`，不经过 `PhaseFlow.apply` 的 `Stacking.assert_phase_stacking`。此前 review 的“08 增援超堆”是误报，已撤销。
8. **RVGK 按编队算**：以 `unit.formation` 为编成键；同一编队必须同盒；死堆不阻塞；无 `formation` 的单枚单位各自算一个编成。
9. **3.3d-B 按单位算**：合格单位逐个免费防御；混合堆中不合格单位仍按 12.4 付款；AR +1 只看领队；特殊弹幕按堆内存在合格单位触发。
10. **3.3b-C 最低编成**：保留现有可行性放宽，不按 RAW 改回；Army HQ 总数不足 4 时降标，某类编成全灭时豁免，只要有一个方面军达到盘面能支撑的最低编成即可。
11. **3.5d-A Kessel 例外**：按原文 “Ignore units being supplied by a Kessel HQ.”，Kessel 供给的轴心战斗单位不触发自动释放。
12. **1.3 罗马尼亚空军盒**：“四架”是盒内飞机总数，不是现役数；任务后回盒并按 14.7b 转 Inactive。
13. **1.5b 舟桥修复**：符合修理要求即自动累计，不要求玩家每回合下修复令。
14. **2.3d 军 HQ**：德军军 HQ 有 1 骰免费重建；非德军不掷免费骰；所有 HQ 只能走特殊补员重建，免费回收是 2.3b/c/d 的独立例外。
15. **3.2b in-supply**：正常补给（抽象 trace 或补给堆喂食），排除断补与仅通过 Kessel HQ 获得补给的轴心战斗单位。
16. **堡垒/fortification**：属专规集内容，公共层不按通规追踪；`CampaignSupply.facts()` 的 `combat == true` 口径不改。
17. **地图改图**：只在三作全景编辑器上做，单作编辑器仅作同步产物；格边几何统一走 `hexgrid.py`，不手写顶点角。

## 5. 关键代码落点

| 主题 | 路径 |
| --- | --- |
| Internal Stocks | `scripts/rules/series/internal_stocks.gd`；TTW 报价 `works/third-winter/rules/campaign_supply_stage.gd`、`stock_recovery.gd` |
| 守方混合补给 | `scripts/rules/series/combat_supply.gd`；回归 `tests/cases/series_combat_supply_cases.gd` |
| 轰炸密度 | `scripts/rules/series/barrage_resolution.gd`；TTW 包装 `works/third-winter/rules/barrage.gd`；战役炮击 `works/third-winter/rules/campaign_combat.gd` |
| 预备判定 | `scripts/rules/series/overrun.gd`、`modes.gd::has_reserve_marker` |
| 单位类别 | `scripts/rules/series/contracts/unit_model.gd`；地形类别 `combat_terrain.class_index()` |
| 燃料判据 | `scripts/rules/series/supply_requirements.gd`；作品层 `scripts/rules/series/fuel.gd` |
| 战役补给阶段 | `works/third-winter/rules/campaign_supply_stage.gd` |
| 08 匹配器 | `works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd` |
| 08 阶段收口 | `works/third-winter/rules/phase_flow.gd` |
| 会话 | `scripts/session/local_session.gd`、`native_bridge.gd` |
| 视图菜单 | `scripts/view/dnieper_view.gd`、`scorpion_view.gd`、`kirovograd_view.gd` |
| 回归入口 | `tests/runner.gd`、`run-tests.ps1` |

新增规则的验收方式：L1 判据用例放 `tests/cases/series_*_cases.gd`；作品行为放 `tests/cases/dnieper_*`、`scenario_*`、`third_winter_*`；需要真实盘面时用 `LocalSession` 提交 `apply`，不要只测静态函数。

## 6. 已知缺口与风险

### 6.1 验收缺口（最高优先级）

- **九个剧本的实盘验收未完成**：阶段审计能到 `ended`，但没有逐剧本覆盖真实移动、战斗、炮击、增援、随机事件、方面军边界拉线、存读档续跑。
- **01 没有跑 63 回合全本**：按用户口径只做快速回放/抽样；T39 突然死亡是当前最强证据。
- **07 的方面军边界是玩家运行时输入**：快速回放需要在脚本里补“划界”动作；实盘还要验证拉线 UI、编成归属、跨回合继承。
- **08/09 的 UI 面板覆盖不足**：08 的匹配器/规则用例较厚，但专用面板、续档、全流程实盘仍需补。
- **08 仍是独立匹配器 + 共用阶段机/补给机**：命令路由和战役层不是同一入口；是否合并未定，改 08 时不要假设它走 `campaign.gd`。

### 6.2 静态门禁（2026-12-14 复跑）

1. **L2→L3 动态钩子已消**：`campaign_formation_bounds.gd` 现在是 L2 通用实现，按数据包 `view.scenario.formationBounds` 决定是否启用；07 的 `front_bounds.gd` 只剩转发。`check-layers` 通过。
2. **L2 剧本号字面已消**：`campaign_front_barrage.gd` 的 Army HQ 类别改为读 `view.scenario.armyHqKinds`；07 数据包声明 `army/tank_army/guard_army/guard_tank_army/shock_army`。`check-master-discipline` 通过。
3. `check-judgements` 当前 307 条零引用全部在白名单，没有新增缺口。
4. `clause-coverage` 为 451=442+9+0；新增 `§` 引用后要重跑，未引用必须保持 0。

### 6.3 文档漂移

- 根目录 `README.md` 的统计数字可能滞后，以本文 §3.1 为准。
- 2026-12-13 已把三份日期文档（12-02 旧交接、12-03 通规上移TODO、12-09 专规代码审查TODO）合并进 `ttw-交接.md` / `ttw-遗留TODO.md`，原文取 `76f3997` 历史版本。
- 2026-12-15 把 `三层架构落地规范.md` 的规范条文并入 `东线架构路线.md`；旧文件只剩跳转说明，不要再往旧文件追加。
- 旧口径“2 RE 多步单位每档 4T”已在 `540e28d` 后改为 2T，现行代码即 2T。
- 外部审查报告 `E:\OCS\工作文件\2026-12-09-第三冬通规集代码审查.md` 已同步为修正后版本，可作为规则修正依据；它不在仓库内。

### 6.4 其他工程债

- 根目录临时文件与探针已在 `25f8f89` 清空并写入 `.gitignore`（`/_*.txt`、`/_*.log`、`/_*.bin`、`/tests/_probe*.gd` 等）；新增临时产物请落在 `E:\OCS\工作文件\`。
- `run-tests.ps1` 约 55 分钟；前台命令超时会截断，不等于回归失败。
- `check-judgements` 还有 8 条可摘白名单，属清理项，不是失败。

## 7. 禁区与工作约定

- **不跑内置 AI 对打回归**（`ai-selfplay`，单轮 4–5 分钟），除非用户明确授意。
- **不跑全剧本全回合**；按单剧本前两回合或快速回放抽样。
- **不 `git add -A`**；代码、用例、工具、文档分开提交，按路径 add。提交信息写清规则条款和验证结果。
- **不在 L2 写剧本分支**：`check-scenarios` / `check-master-discipline` 会拦；剧本差异走数据包字段（如 `formationBounds`、`armyHqKinds`）。
- **不凭旧 TS 注释或印象改规则**：条款以 `_ocs_v43_clean.txt`、`ttw_rules_living_clean.txt` / 规则数据库原文为准。
- **不把“测试全绿”当规则正确**：本轮就出现过测试把 2 RE 恢复费写成 4T 的情况；规则争议先回到原文和用户口径。
- **不改已裁决口径**：见 §4；尤其不要把 Internal Stocks 改回 `RE × 2T`，不要恢复 08 增援超堆检查。
- **临时文件放 `E:\OCS\工作文件`**，不要放仓库根；项目仓库保持在 `E:\godot\OCS_EASTERN`。
- **推送**：本地分支叫 `master`、上游是 `origin/main`；本仓库已设 `push.default=upstream`，直接 `git push` 会推到 `origin/main`。若换机器后 `git push` 报 upstream 名称不匹配，用 `git push origin HEAD:main`。

## 8. 接手第一天建议

1. 打开 Godot，跑一次 `.\run-tests.ps1`，确认 `15822/15822`、无 `SCRIPT ERROR`（末尾两条 `Parse JSON failed` 是故意造坏存档的噪声；全量运行器若在 `save_resume` 段挂起，改用单模块探针）。
2. 跑 §1.4 的五个静态门禁，当前应全绿。
3. 读 `docs/ttw-遗留TODO.md` 的「仍开放」与本文 §4 的已裁决口径；不要从旧交接的“下一步”直接开工。
4. 选一个剧本做实盘验收，优先 01 或 07；先从正式开局进入，按移动→战斗→增援→事件→存档续跑逐段记录，不要只跑审计脚本。
5. 若要改规则，先写能复现的定向用例（正向 + 拒绝路径），再改 L1/L2，最后跑全量；不要先改测试预期来“变绿”。

## 9. 文档索引

| 文档 | 用途 |
| --- | --- |
| `docs/ttw-交接.md` | 本文：环境、架构、现状、已裁决口径、禁区 |
| `docs/ttw-架构.md` | 2026-12-01 迁移期架构快照与结构证据；开头校注说明哪些结论已过时 |
| `docs/ttw-遗留TODO.md` | 仍开放事项与已结清摘要 |
| `docs/ttw-规则资料.md` | 盘面例外、TTW/TFB/克里米亚专规对照、四作接入盘点 |
| `docs/东线架构路线.md` | 分层定名、七条硬规则、三作与两套联动的目标结构与改造顺序；改架构前先读 |
| `docs/三层架构落地规范.md` | 旧链接占位，内容已并入 `东线架构路线.md` |
| `docs/series-ledger.md` / `docs/clause-catalog.md` | 通规台账与条款索引（工具生成，勿手改） |
| `docs/unwired-judgements.md` | 未接线判据白名单（只能减不能增） |
| `docs/delegation-audit.md` / `docs/duplicate-accepted.md` | 委派审计、重复实现白名单（工具生成） |
| `E:\OCS\工作文件\2026-12-09-第三冬通规集代码审查.md` | 通规集审查/修正报告（仓库外） |
| `D:\OCS\备忘录\2026-12-11-第三冬规则复核待修清单.md` | 逐轮复核原始记录（仓库外，含未进本文的细节） |
| `README.md` | 运行/目录说明；统计数字以本交接为准 |

## 10. 2026-12-11 规则复核修正

本轮从 `83ed648` 起，按 `D:\OCS\备忘录\2026-12-11-第三冬规则复核待修清单.md` 的 11 项逐条核原文修正，再按通规 §4.6 全量校正 RE 数据。

### 10.1 待修清单 11 项（`a0aeaaa`）

| 项 | 条款 | 落地 |
| --- | --- | --- |
| P1-1 | 12.5a / 12.5c-C | 反应、进击移动环节可对单独单位支付 1T 燃料，效力止于该阶段 |
| P1-2 | TTW 2.2f-A/B | 反坦克轰炸损失承担者按**战斗面**战斗值比较 |
| P1-3 | 14.7d / TTW 2.2a 勘误 | 01–07 战役入口在移动环节接通低空扫射，独立于该格常规轰炸名额 |
| P1-4 | 4.8a / 13.6a | 09 `complete-movement` 强制解决超堆叠，增援收口仍豁免 |
| P1-5 | 4.5b | 08 移动接入 ZOC 锁（按格记账：格内最后一名战斗单位不能花 MP，见 §10.9） |
| P1-6 | 12.3c–d / 12.6 | 补给覆盖与路径枚举共用相邻规则、12.3d 离格 ZOC 阻挡 |
| P1-7 | 3.5c / 5.8 | RVGK 入盒按战略模式 Dijkstra 判实际可达 |
| P2-8 | 3.5d-B / 12.5c-C | 主动释放的免费油只在释放阶段有效 |
| P2-9 | 3.5b / 3.5d-A | 首个可行机会恢复最低保有量 |
| P2-10 | 4.6 / 4.8a | 战役超堆叠保留小数 RE |
| P2-11 | 12.3a / 12.3c–d | 直接拖取的相邻通融只用一次 |

`af8d0a8` 把 P1-6 收尾做彻底：`trace()` 对受压制的格一律以相邻取给来源带 `adjacent` 字段列出；`runner.gd` 的路径枚举改为“不窄于 TS”单向校验；`TS_COVERAGE_GAPS` 降级为差异记录（TS 只作备份，Godot 为主力）。

### 10.2 RE 按 §4.6 全量校正

原文：只有地面战斗单位有 RE；营级 ½、补员与连级 ¼、其他规模 1 RE；多军力单位每损失 1 点军力 RE 减 1；游戏专属规则可例外（TTW 未重定义）。

- **数据包**：9 个数据包的 `definitions.re` 与开局单位实例按定义名后缀 ` Bn` / ` Co` 改为 ½ / ¼，多步单位保留印值（08 的定义无 `combatStats`，改用 `faces.combat` 判定）。
- **非战斗保持 0**：运输、卡车等 `combat=false` 的实例 `printedRe` 仍为 0（4.6 只有地面战斗单位有 RE），不可按定义拉平。
- **模板对齐**：`catalog.counters`、`faces[*].combat`、`faces[*].move` 与定义同值（08 126 格、09 9 格）。08 此前只有 counter 与 combat 面被同步过，`faces.move` 仍留 1。
- **08 对照向量**：`records[*]` 里 `printedRe` 旧值 1 → 新值 <1 的格共 8,367 处同步（`printedRe=0` 的非战斗卡车不动）。
- **运行时改浮点**：`campaign_supply.current_re`、`campaign_supply_stage`、`campaign_combat_losses.current_re_after`、`fixed_reinforcements`、`campaign_volga.ferry_charges`、`campaign_combat`（伏尔加推进记账与 `_facts`）、`remnants`、`ground_airlift`、`campaign_rvgk`、`scorpion_view`（攻击补给 token 改走 `SeriesCombatSupply.attack_supply_cost`、地面空运当量）、`barrage` / `combat` 的 `facts.printedRe`。
- **9.5b 口径**：战斗补给按存活步数付 token，与 RE 分开算；½ RE 的营防守也要 1T。`scorpion_view` 原先用 `printedRe` 当其 token 数，营变 0 后没有攻击条目，已改为走 series 口径。
- **16.0b / 15.4 收紧**：两处原文均写“需要 1RE 的单位”，据此按**单枚单位**达 1 RE 判定，两枚 ½ 营不再凑成 1 RE 作业；`hedgehogs.local_re`、`airfield_work.local_re` 改为返回单枚最强 RE。
- **用例**：退出 RE 断言与 `dnieper_supply_stage` 改浮点；`session_wiring` 的筑垒工人从 ½ 营换成 RE 1 的 Ge 617 Arty Rgt；`barrage_cases` 的单位投影改浮点（原先 `int()` 截断）；`opening_data_cases` 的 RE 自洽断言改为容差比较（原先两侧都 `int()`，½ 与 1 会互相糊过去）。

回归：`Godot 迁移基础检查 14574/14574 通过`，五项静态门禁通过。

### 10.3 第聂伯河罚分按原文落地

`TTW_Scenarios.pdf` p.53（Korsun / Scorpions in a Bottle）原文：自 **1 Feb** 回合起，每有一支贴着第聂伯河的德国**战斗步数**，苏军 -1 VP，**上限 4 VP**，Thaw 回合不计、可每回合重复。

- 罚分算的是 **step**，不是 RE：按 4.6，½/¼ RE 的营连算 1 步、多步单位的步数等于印 RE 整数值，所以 `int(印 RE)` 保底 1 就是步数，**不需要 4.1 取整**（4.1 只在需要把小数转成整数结果时才用，例如攻防比、轰炸列）。
- 08 数据包原先没有 `campaign.dnieperRules`，`DnieperRiver.hexes()` 退回 `B8.35`（战役格号，08 里不存在），河段集合为空——**罚分一直是 0，等于没实现**。现按剧本给的范围补 `campaign.dnieperRules.riverFrom = "s15.17"`，取大河连通段（26 格，s15.15–s22.11），与原文"the Major River running from s15.17 to s22.08"一致。
- 回合门禁沿用 `round.gd`：`number >= 3` 即 1 Feb（08 的 `view.dates` 第 3 项正是 1944-02-01），Thaw 跳过，`min(steps, 4)` 封顶。
- 新增回归 6 条断言（河段范围、步数计数、第 3 回合扣满 4、Thaw 不扣、第 2 回合不扣）。

### 10.4 本轮遗留

- RE 分类依赖定义名后缀（` Bn` / ` Co`），已用印面抽样核对，非逐张 OCR；若某张自相矛盾需单列例外。
- P1-7 仍缺两条断言：5.8b“终点无追溯补给要拒”、整编成员中有一枚不可达时整编不许入（代码已按整编处理）。
- 08 属另一作，RE 一并修正后未单独验收。
- 克里米亚、TFB 转入第三冬完成后的低优先待办。

### 10.5 08 迷你图按全图补城市名

08 是 22×17 的迷你图，本来就是全图的一块切片。对齐关系已用数据证死：

> **注**：本节的对齐公式只对第 2–17 行成立，且 `s6.01` 的判断有误；正确的映射与随后的重裁见 **10.6**。

- **坐标**：`s(c,r)` ↔ 全图 `B(c-4, r-2)`；`c≤4` 的四列接 B 图西侧的 A 图，即 `A(c+58, r-2)`。
- **地形**：288 个可对齐格全部是全图地形的**子集**（278 格完全相等，10 格少一个 Swamp 组件），无一处冲突。
- **格边**：428/429 条格边特征（river/road/rail/bridge）与全图一致。
- **城市**：12 个城市格里 11 格与全图同名同等级，Cherkassy 三格簇（`s21.09`/`s21.10`/`s22.09` ↔ `B17.7`/`B17.8`/`B18.7`）形状也对得上；只剩 `s6.01` 落在 B 图北缘之外。

本轮把 08 的城市表从裸字符串 `"Village"`/`"Minor City"` 改成 `{"name","level"}`（与 01 同构），11 格名字取自全图，`s6.01` 取自印刷版剧本图 `Scorpion-Map-200929.png`（Topolivka）。改的原因：`campaign_supply`、`campaign_rebuild` 直接读 `cities[hex].get("level")`，`campaign_arrivals`、`campaign_victory`、`campaign_event_effects` 靠 `name` 找格——字符串形态下这些入口对 08 全部失效。键集合没变，所以补给 trace、聚落判定（`hex_control.settlements` 只看键）行为不变。

**仍挂起的两项**（不是放弃，是改动会波及 08 全套矢量）：

| 项 | 与全图的差异 | 挂起原因 |
| --- | --- | --- |
| 地形 | 10 格缺 `Swamp`（第聂伯河漫滩，全图与印刷图同位置都有沼泽） | `s18.11`/`s18.12` 上有初设单位，`08-scorpion-extended` 等包对这两格有 488 处期望值；改地形必须整批重算，否则是假绿 |
| 轨级 | `s22.02\|s22.03` 全图 double、08 single | 同上，取费对照 `08-terrain.json` 的 `costs`/`dry` 是按现地形算的 |

另有一条**方向相反**的差异，未动：08 有 6 条 `railGauge` 写 `broad`，全图写 `standard`（都在 Cherkassy 一带）。08 的轨距表像是专门改过（其余 70 条与全图一致），不像是提取时丢的，先按剧本原样保留，待定。

补完城市名后回归 `Godot 迁移基础检查 14586/14586 通过`（新增 12 条城市表断言在 `opening_data_cases`），五项静态门禁通过。

### 10.6 08 迷你图按全图重裁（10 格 Swamp、1 条轨级）

10.5 的挂起项本轮全部落地。先说清对齐：小图不是独立判读的，而是 `地图判读/scripts/p200_build_scorpion_db.py` 从全图裁出的**投影**，映射为 `gcol=S.col+58`、`grow=S.row+32`，`gcol≤62` 走 A/C 幅、`>62` 走 B/D 幅，`grow≥34` 取 A/B、`<34` 取 C/D，行号取 `grow-34` 或 `grow`。因为 `A行0 ≡ C行34` 的横缝，**S 第 1 行落在 C/D 行 33，第 2–17 行落在 A/B 行 0–15**。按此 374 格全部能在全图找到对应格；10.5 里“`s6.01` 落在 B 图北缘之外”是旧公式的误判，它其实对应 `D2.33`。

**根因**：全图在 2026-11-30 的 pano 同步（`pano_sync_20261130`，源格 `M75.74`）给第聂伯河漫滩补了 `Swamp`，`s22.02|s22.03` 的轨级也在全图侧被裁定为双轨（`user_ruling_route`，`seam_align:follow D18.34|D18.35`）。两次都只改了全图，小图裁剪没重跑，于是 08 一直停在旧地形上。小图与全图逐格比对的差异恰好是这 10 格加 1 条边，其余 364 格地形、1044 条边零差异——这也反证了裁剪逻辑本身没问题。

**做法**（不再手改单格，改从裁剪源头对齐）：

1. 用 p200 的同一套逻辑重裁，三处副本一次对齐：资料库 `地图数据库/`、Godot 工程 `works/third-winter/data/map/地图数据库/`、TS 生成器读的暂存目录 `games/third-winter/godot/data/map/地图数据库/`。**三者都必须裁，只改 Godot 侧会被生成器覆盖回去**——`godot-scorpion-opening-data.mjs` 的 `projectMapRoot` 指向 TS 仓里的暂存副本，`godot-scorpion-terrain.mjs` 读的才是资料库。
2. `08-opening-data.json` 只动 `view.mapGraph`：10 格 `terrains` 追加 `Swamp`，`edges["s22.02|s22.03"].rail` 由 `single` 改 `double`。**不整包重生成**：TS 侧仍是旧词汇（`wheel`→`truck`、`bombardment`→`artillery`、`铁路容量`→`铁路运力`），也没有 `campaign.dnieperRules`，重生成会把 `7cfffcc`/`d8aef7d`/`435c985` 的修正一起回滚。
3. `08-terrain.json` 由 `godot-scorpion-terrain.mjs` 重算：`terrains` 10 格、`edges` 1 条，连带 `costs` 303 项、`dry` 150 项变化（沼泽在 thaw/dry 对 track/wheel 不可通行、freeze 5/6/3，与 `terrain_cost.gd` 的 TEC 表一致）。生成器写 `truck`，入库时改回 `wheel`。
4. `08-trace.json` 重算、`08-scorpion.json` 的 `records[*].state.supply` 只刷第 40/41 修订（其余字段保留仓库内词汇）；两者的 `fingerprint` 与初设包对齐。核对过 `08-trace.json` 的差异只落在距沼泽带 ≤2 格的 6（wheel）/7（leg）格上，轴心侧零差异——即纯地形效应，没把 TS 的后续逻辑漂移带进来。

**顺带定下的两条口径**：

- 6 条 `railGauge=broad` **不是缺陷**。`src/ttw/scorpion/initial-map.ts` 的 `sovietRails` 按剧本 p.53 原文点名了 s22.13 起的两条支线（终到 `s21.13`、`s21.09`），注释写明“TTW Scenarios p.53”；全图走 01 自己的初始控制表所以那里是 `standard`。保留 08 的 `broad`。
- `s6.01` 城名由 `Topolivka` 改为 **`Torgovilsa`**：印刷图 `Scorpion-Map-200929.png` 该格标的就是 Torgovilsa（10.5 记的 Topolivka 是误读），全图 `D2.33` 同名、同为 Village。

**库尔松（Korsun）的定性**：它**不是城市，是一处交通节点**，不进城市表。

- 原文位置：TTW Living Rules 历史注把 Korsun-Schevchenkovsky 定在 **`B09.09`**（与 Kirovograd `D16.28` 并列出现）；按裁切映射 `B9.09` → **`S13.11`**。
- 数据一致：全图 `B9.09` 与 08 `S13.11` 的六条格边逐条同构——`B9.08|B9.09`（↔`S13.10|S13.11`）双轨 + 桥、`B9.09|B9.10`（↔`S13.11|S13.12`）双轨，另有三条 Secondary Road 分别指向 `B8.09`/`B9.08`/`B10.09`（↔`S12.11`/`S13.10`/`S14.11`）。两套库与 01/08 两个城市表都没有 Korsun 条目，`supply_source` 为空。
- 印刷图上该处只印地名与节点圆点，没有棕褐小房（城市符号），所以城市检测判为非城市是对的；它不提供补给，也不进胜利判定。
- 回归守住这一点：`opening_data_cases._check_map_cities` 断言 08 城市表里既无 `Korsun` 也无 `s13.11`。

**结果**：08 地形与全图现在 **374/374 格完全一致**；`railGauge` 差异仅剩那 6 条剧本专门设定。回归 `Godot 迁移基础检查 14586/14586 通过`，五项静态门禁通过。

`run-tests.ps1` 的六参数回归用到的 08 对照是 `08-opening-data` / `08-scorpion` / `08-supply` / `08-terrain` / `08-trace` / `08-arrivals`，外加 `combat_terrain_cases` 读的 `08-combat-terrain`。`08-scorpion-extended.json` 已无任何用例引用，本轮不重算；`08-combat-terrain.json` 重算后除 `fingerprint` 外零差异，故也保持原样。

## 10.7 补给覆盖与来源枚举：12.3c 只放宽一次（2026-12-12）

`SupplyNetwork` 原先有两套补给判定，本轮合成一套：

- **覆盖**（`has_trace`）对未抵消 ZOC 内的轮式格走「相邻格 `_trace_ok` 为真」；而 `_trace_ok` 自己已经用过一次相邻（12.3a 的「站相邻」，或 HQ 投送只盖到邻格）。于是同一条格边被放宽两次，出现「判有补给、补给面板却一条来源都报不出来」的格（08 实库双方各 8 格，如 `s19.01`–`s19.11`、`s16.01`–`s16.08`）。
- 原文 12.3a 只有两种取法：单位在补给站 5 MP 内，或单位在补给站相邻格；12.3c 再放宽**单位本格**那一条格边。相邻再相邻不是补给路径。

**改法**：`has_trace` 直接取 `not trace(hex, mobility).is_empty()`（`prepare_trace_coverage` 有批量表时仍走表）；`trace()` 的受压制分支要求相邻格 `draw_sources` 非空（真拖得到站）；HQ 选项不加 `adjacent` 标注——`headquarters_in_range` 本来就是「投送盖到本格或邻格」。

**结果**：08 实库 374 格 × 2 方 × 3 机动，覆盖判定与来源枚举**零漂移**；六格（轴心 `s17.16`/`s18.14`/`s19.09`/`s19.10`、苏军 `s16.11`/`s16.13`）改为无追溯；08 轮式受补格轴心 262→236、苏军 171→150，减少的正是原先双跳通融的格。01 的 314/325 与 488/490 不变。

**断言**：`runner.gd` 的 `_test_supply_trace` 逐格对照覆盖与来源（2 方 × 2 机动），并把六格改成「无双跳即无来源」的逐格断言；`series_supply_network_cases` 用合成盘面钉住「HQ 投送只盖到相邻格：M 有补给，与 M 相邻的 U 没有」；`dnieper_supply_stage_cases` 钉住编队锚点过滤（选中锚点可用、换锚点仍可用、选到够不到的锚点不算有 trace）。

回归 `14608/14608 通过`，五项静态门禁通过（clause-coverage 451 = 448 + 9 + 0）。

## 10.8 收口断言：14.7d-A 轰炸名额 / TTW 4.8a 增援超堆叠 / 4.5b 抵消债（2026-12-12）

这三条都是"行为早已实现、只缺断言"的补测，未改规则代码。

- `dnieper_air_barrage_cases`：低空扫射不占同格常规轰炸名额；同格打过一次常规轰炸后名额被占；名额按格记。
- `scenario_09_work_cases._test_arrival_placement`：D13.23 预置 10 RE 造超堆叠后 `place-arrival` 仍被接受，`complete-reinforcement` 仍成功——4.8a 增援收口容忍临时超堆叠。
- `dnieper_movement_cases._check_zoc_negation`：提供 ZOC 的轴心单位被消灭后，抵消债消失，最后一名战斗单位不再判 `movement_zoc_negation`。**（2026-12-15 一度改为单位承诺，2026-12-16 复核原文后恢复此格级口径，见 §10.9）**
- `series_zoc_cases._test_negation_debt`（新增）：起点格不算债、停在 ZOC 格不需抵消、穿格记一笔、锁落最后一个战斗单位、有他人顶替则解锁、敌 ZOC 消失解锁、非战斗单位不承担债。**（同上，恢复生效）**

原文口径：4.5b 限制的是"不能消耗 MP 直到当前阶段结束"，战后推进／突围明确例外。实现上该锁只在 MP 移动门（`ground_movement.check` → `Zoc.negation_locked`）生效，其余窗口不过这道门；08 `breakoutAllowed=false`，所以没有在剧本里伪造突围用例。

回归：14616/14616（`9dd592f`）→ 14625/14625（`b144b66`），五项静态门禁全过。
**2026-12-12 复核补正**：以上三条按原文再核了一遍，并把两处"只在注释里"的口径落成断言。
- 09 增援超堆叠的原文依据是 OCS §4.8a"在增援阶段中没有超堆叠限制(见 13.6)" + §13.6a"地面单位在放置时可以超堆叠"，测试注释原写"TTW 4.8a"（TTW 活规则无 4.8 条）已改正。
- 4.5b 括号里的"战后推进或突围等行动不需要消耗 MP"，原先没有断言。08 实库 `s4.12` 正好是"只剩一枚战斗单位且在敌方 ZOC 内"的真实局面，`breakdown_advance_cases` 新增 `_debt_exception`：先断言该格在 ZOC 内、`negation_locked` 为真，再断言同盘面 `advance-after-combat` 放行且不改写 `zocNegated`。
- `dnieper_movement_cases` 里两条"解锁"断言从 `!= movement_zoc_negation` 收紧为 `ok`，避免被别的错误码顶替而空过。
## 10.9 2026-12-15～16 复核：4.5b 抵消 ZOC 的格级口径（单位承诺曾改，复核后改回）

4.5b 原文："如果敌方 ZOC 格子内有己方的战斗单位，且该战斗单位直至当前阶段结束，不再消耗 MP，则该格的敌方 ZOC 被抵消。" 例证："44 师要么在本阶段开始时位于该格，且本阶段不准备移动，**要么已经完成移动后，停在那里**，这样他才能抵消 ZOC。"

现口径（`scripts/rules/series/zoc.gd`）：
- 抵消是**格级判定**：格内有友方战斗单位且本阶段不再花 MP 就算，不绑借道那一瞬间在场的人；中途调进并停下的友军同样算顶格者（例证原话"已经完成移动后，停在那里"）。
- 账本只记格号（`zocNegated: ["格号", ...]`，`merge_negations` 排序去重）；`negated_hexes` 只取路径中间格（起点/终点不算），该格此刻有除移动者外的友方战斗单位才记。
- `negation_locked(debt, raw_zoc, units, side, id)`：非战斗单位不锁；账内格**仍在敌方 ZOC 内**、且格内除本人外已无其他友方战斗单位时才锁。有友军接手（含中途调进的）即解锁；敌方 ZOC 消失也解锁；换阶段账本清空。
- 只在消耗 MP 的入口生效：系列层普通移动、战役层移动（含整堆走空的 `_empties_negation_debt`）、08 切片移动、08 与战役突袭的 3 MP 门；战后推进、拆分等不耗 MP 的行动照常放行。
- 08 切片与战役层共用同一账本语义；徒步/履带同样受锁，不只锁轮式。

沿革：2026-12-15 commit `8273bb4` 曾把口径收窄为"借道时在场单位的承诺名单、名单外新进格不算、敌方 ZOC 消失不解锁"。2026-12-16 按 4.5b 例证复核，确认单位承诺过窄，回退到上述格级判定；保留 8273bb4 的两项独立改进（08 与战役突袭入口的抵消锁、08 移动锁去掉只锁轮式的门）。`58e70ee`（08 快照重生成）与 `87aabf1`（9.14c 夺取表收口）不受影响。

测试：`series_zoc_cases`、`series_ground_move_cases`、`breakdown_advance_cases`、`dnieper_movement_cases`、`move_menu_cases`、`overrun_cases`、`dnieper_overrun_cases` 回到格号账本断言，并补「中途调进并停下的友军接手顶格」「敌方 ZOC 消失解锁」用例；`dnieper_overrun_cases` 的合成守方补 `attackCapable`，让 A01.01 真的落在敌方 ZOC 内（4.5b 锁的前提），并给合成盘面补有效 RNG（夺取表要掷骰，旧夹具 `rng:{}` 会报 `rng_draw_count`）。
`08-scorpion.json` 的 `records` 按 Godot 现状重生成（`58e70ee`）：TS 版已退役，该文件从"跨实现对照"转为 Godot 回归快照；差异仅为 `optionalRules`、`refittedAirbases`、`phaseOccupancy`、`groundCaptureMove` 等后续 schema 演进。
## 11. 2026-12-12～13 收尾（补给口径、接缝格号、常量去零、仓库清理）

本轮四笔提交，全部已推送；`76f3997` 是文档合并前的最后一个版本。

- `ffecd98` / `b2ad86e` / `f633ecd` / `6cc8245`：补给按通规 12.x「1 SP = 4T」折算。02–07 的 `opening.dumps` 由“原文 SP 数直接当 T”改成 `tokens × 4`，并把 `opening.supplyTons` 并入 `supply:<side>:<hex>`；01 的 `A42.11` 由 1T 改 9T。合计：01=172T、02=365T、03=262T、04=106T、05=132T、06=139T、07=267T。同批落地 04 重建落任意 HQ（`rebuiltAtAnyHq` + `_friendly_hq_hexes`）、盘上标记与运输点接线（新增 `works/third-winter/data/air-army-hq.json` 4 枚、`_assemble_map_markers`、`_normalize_transport_units`）、06 补 `C21.35` 8T 与 `C58.35` 1T。
- `6de06e7`：格号写法消歧。11 处规则字段写成两位行号（`D7.05`、`A13.05`、`C55.04`、`A01.30` 等），与包内 `hexIds` 的去零写法不匹配，统一改成包内写法；`printedHex` 保留印刷式不动。02 另补 `supply:soviet:B19.0 = 4T`（361T→365T）。
  **性质要写清**：这 11 处消费方极少——`dnieperRules` 的四个列表、`view.scenario.fortresses`、`offMapAir.hexes`、`hedgehogs-line` 的 `from/to` 在当前 head 里都没有功能性读取者，所以这轮是“消歧”，不是修 bug；唯一的行为变化是 02 的 +4T。要塞真正由盘上带 `fortress_defense` 能力的要塞单位驱动（05 `A13.5`/`A14.22`、06 `C55.4`/`C55.5`/`C26.20`），02 桥况走包内边键 `D24.4|D25.4`。
- `76f3997`：05/06/02 专规常量同步去零（`ii_ss_rules.gd` `A13.05→A13.5`、`rumanian_rules.gd` `C55.04→C55.4`、`gotterdammerung_rules.gd` 桥键 `D25.04→D25.4`），对应断言改为包内写法。克里米亚 `third_winter_crimea.gd` 的 `KHERSON_NEAR/FAR` 故意未动（低优先）。
- `25f8f89`：仓库清理。删根目录 63 个调试产物与 4 个 `tools/_probe*.gd`，8 个一次性 python 脚本移到仓库外 `E:\OCS\工作文件\ttw_tools\`，`.gitignore` 增补 `/_*.txt`、`/_*.log`、`/_*.err`、`/_*.exit`、`/_*.bin`、`/tests/_probe*.gd`、`/tools/_probe*.gd`。

格号口径（踩过坑，记牢）：包内 `hexIds` 去零（`A1.0`、`D14.3`、`C55.4`）；地图库 `map_hexes.json` 与纸面印刷用两位行（`A1.00`、`D14.03`），接缝靠 `seam_dup_of`/`seam_twin`/`seam_primary` 标注；`scripts/rules/series/hex_grid.gd::hex_id()` 只给 `s` 前缀补零，其余原样，所以数据侧必须自洽。C/D 第 34/35 行与 A/B 第 0/1 行是**重合**的同一批格（`hexIds` 8677 = 8925 − 248），不是缺行。

回归基线：`15752/15752` 通过、`SCRIPT ERROR` 0；五项静态门禁全过（`clause-coverage` 451＝448＋9＋0）。

文档合并：2026-12-13 `docs/` 的手写叙事文档由 14 份收敛为 7 份；2026-12-15 又把 `三层架构落地规范.md` 的规范条文并入 `东线架构路线.md`，旧文件留作占位（见 §9）。

## 12. 2026-12-18 联动：辅助卡 / 08 盒轨 / 盘面 同一个 link

目标：同一枚标记或算子在「辅助卡槽位」「08 小图印好的盒区（盒轨）」「盘面堆叠」任一处选中，其余两处同步高亮，数量随局面刷新；盒里看到的算子与卡上、盘上是同一批。

做法（只在投影顶层**新增**键，绝不往既有结构里加字段）：

- `ScorpionView.box_items(state, data, viewer)` → `frame.boxItems`：`[{cell, id, link, asset, label, side, badges, kind}]`。`cell` 就是 08 小图印好的盒号（`view.model.boxes[].id`，11–53），把 `trackers(data)` 的回合/地况/飞行/VP 四个轨道标记与 `inventories(...)` 的各盒算子合成一条盒轨；初设阶段额外把 `location.kind == "air-setup"` 的待部署飞机按己方并入盒 20（轴心）/26（苏军），对手方按战雾跳过。
- `ScorpionView.link_targets(state, data, link)` → `frame.linkTargets`：`{hexes, points}`，把 link 反投成盘面格并换算世界坐标，支持 `reserve:` / `airfield:` / `barrage:` / `dump:`。
- `ScorpionView._selection_link(...)` → `frame.link`：显式 `selection.link` 优先；否则选中带 `reserve` 的单位时返回 `reserve:<side>`。
- link 键规范：`track:turn|ground|flight|vp|year|month|player-turn`、`dead:<side>`、`air:<side>`、`reserve:<side>`、`airfield:<definition>`、`barrage:first-ukrainian|second-ukrainian`、`kessel:<definition>`、`alert:<id>`、`remnant:<definition>`、`pax:<side>`、`dump`。
- UI：`map_view.gd` 的 `_draw_boxes` / `_box_rail` / `_box_item_at` 按同一套格子绘制与命中，选中那一类画金框，超容量画 `+N`；`ttw_shell.gd` 的卡片槽位用 `link_of_id(id)` 折成同一个 link 键并加金框；`local_session.dispatch` 增 `link` 分支（空串即清除），`select-unit` 在 roster 未命中时回退 `_select_box_piece`（盒内算子不在 roster 上）。

踩过的坑（重要）：`tests/runner.gd::_view_slice()` 只切 `trackers/inventories/aidCounters/auxiliaryCards/mapStacks/selectedUnits/targets/route/selectedHex` 九个 frame 字段，`_first_difference()` 对 Dictionary 取双方键并集逐键比较——**在既有结构里加字段必挂**（第一版往 `inventories[].counters[]` 塞 `side`/`link`，48 条失败）。因此盒轨只能走 `frame` 顶层新键，卡片槽位的 link 由 id 前缀推导。

范围说明：盒轨只在 08（Scorpion 投影）生效；01–07 走 `dnieper_view.gd`、09 走 `kirovograd_view.gd`，其 `trackers/inventories/auxiliaryCards` 为空数组，且战役图/09 图上没有印盒区，故未接。

验证：全量回归 `16374/16374` 通过、失败 0（日志 `E:\OCS\工作文件\run_tests_link2.log`，其中两条 `Parse JSON failed` 是 `save_resume_cases` 故意喂坏数据的用例）；`check-layers.ps1`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1` 全过；`tools/check-judgements.ps1` 仍有 1 条既有项 `air_interception.sweep_segment`（`81088e3` 删 air_operations 扫荡阶段门禁所致，与 UI 无关，待规则层决定恢复或登记豁免）。

## 13. 2026-12-18 续：01–07 / 09 辅助卡接通、实盘共享库装订

§12 的“只在 08 生效”作废：01–07（`dnieper_view.gd`）与 09（`kirovograd_view.gd`）用同一张大地图、同 8 张辅助卡，现在与 08 走同一套 link 语义（`frame` 顶层 `boxItems / link / linkTargets` 与 `auxiliaryCards`）。

- `DnieperView.auxiliary_cards(state, data, viewer)`：
  - `turn-weather`：年（`1943 or 1944` 印格中心 106.5/119）、月（9–4 月槽，槽心 247.5+90k）、日（Half-Week Record Track 1/5/8/12/15/19/22/26/29，非印日取最近格）、玩家回合、地况（dry/mud/freeze/thaw）、飞行（normal/limited/none）；`state.when.date` → `state.turn` → `view.turnDates`/`dates` → `view.firstTurn` 逐级回退（09 初设 `state.when/weather` 缺失时落到 `firstTurn`）。印位常量都是**印格中心**，`_at_center()` 统一换成壳要的左上角（壳按 `(x,y)+size` 摆放）。
  - `axis-off-map` / `soviet-off-map`：预备标记与 tracker（数随 `Reserve.balance` 实时变）；苏方另加 4 方面军姿态标记（3.3c/d：offensive 槽 1–9 或满回合落红格、regrouping 槽 1–3 或满 3 回合落 Ready 印位；Ready 四个印格画的是 A 面，守势满 3 回合即翻回 `faces.combat`，仍在 regrouping 轨上的用 `faces.move`）与 4 炮兵弹幕标记（3.4：Ready 正面 / 轨槽号 `10 - (readyTurn - turn)`、即刚打完第 1 格、到期第 9 格，背面）。
  - 同格多枚标记按槽宽高比取列数（`_grid_cell` 两种排法取标记更大的一种，竖长槽两枚就竖排）。
  - `axis-dead` / `soviet-dead`：`opening.units[].deadPile` 与 `opening.pieces[].location.kind == "dead-pile"`（飞机减员取 `faces.move`），格网公式同 08。
  - `soviet-rvgk`：`CampaignRvgk.contents` 的 ready / rebuilding 格网（`RVGK-1` x0=34、`RVGK-2` x0=510，w=424），轴心视角空卡。
  - `axis-breakdowns` / `soviet-breakdowns`：空壳（战役没有拆分队池）。
- `DnieperView.box_items` / `link_fields` / `link_targets`：`dead:<side>`（死人堆卡 + 盘面 `deadPile` 单位）、`rvgk:<box>`（盒卡 + 带 `rvgkBox` 的单位）、`reserve:<side>`（tracker、预备标记 + 带 `reserve` 的单位）、`front:<n>`（方面军标记 → 该方面军 HQ 单位所在格）、`barrage:<n>`（弹幕标记 → HQ 格；`FrontBarrage.active` 命中时另含 center）、`track:*`（只高亮卡上槽位）。`_selection_link` 显式 `selection.link` 优先，否则由选中单位的 `reserve` / `rvgkBox` 推导。
- `kirovograd_view.gd`：`_setup` / `_playing` 的 frame 补 `auxiliaryCards` 与 `link_fields`（09 无 fronts / 弹幕 / RVGK，只出双方离图与回合天气）。
- `ttw_shell.gd`：`LINK_ID_PREFIXES` / `link_of_id` 增 `front:`；`_layout_overlay` 的金框判定优先用计数器自带的 `link` 键（同图不同 link 的计数器互不点亮）。
- `scorpion_view.gd::map_stacks`：`hqKind == "front"` 的单位按 `state.campaign.fronts[].posture` 翻面（regrouping 用 `faces.move`，否则 `faces.combat`），与卡上的方面军标记同图。

### 实盘数据装订缺口（实机截图暴露，已在运行时装订修掉）

`native_bridge._boot` 直接读包 JSON 后 `LocalSession.open/resume`，不经过 `ScorpionData.read_for` 的共享库装订，导致实盘与测试看到的数据不同：

- `ScorpionData.attach_shared_libraries(document)`：与 `read_for` 共用同一批 `_assemble_*`（RVGK 盒内定义、警戒营定义、运输印值与初设、空军集团军标记、专规边界、简易跑道）。`_assemble_transport` 增 `allow_existing` 形参（已装订过的文档跳过已落的运输初设，幂等）；`local_session._assemble_series`（`open` 与 `resume` 共用）在末尾调用它。修后 01 的 86 枚 RVGK 单位全部有定义有图（修前 73 枚是 `land:id:xxxx`、无图），并补齐运输初设 6 条与 6 条 `view.airstrips`。
- `works/third-winter/data/alert-units.json`（新共享库）：2.4b 的三枚警戒营定义（`land:id:4011/4012/4013`，取 01/09 包的完整条目），`_assemble_alert_units` 按缺失合并（已有条目不覆盖，08 自带的精简条目保持原样）。此前 02 缺 4011、03/05/06 缺全部三枚、04 缺 4012/4013、07 缺 4011/4013——实盘盘面上这些算子无图无名（`load_image <null>`）。
- `transport.json` 增两枚 STE 定义 `ste:soviet:1/2`（`TTW S7 R05 C09.png`，VASSAL `Sov Sp Truck Extender` gpid 4369）：`Extender.ste_unit` 的 `definition` 就是 `ste:soviet:N`，此前无定义，01 的 B18.15 实机报 `load_image <null>`。

### 验证（本轮）

- 探针（都在 `E:\OCS\工作文件\`）：`probe_data_assembly.gd`（open 后与 `read_for` 的定义/单位/跑道计数 01–07/09 全一致）；`probe_cards.gd`（八卡计数器与 link 目标）；`probe_link_campaign.gd`（`link`/`select-unit` dispatch 与合成预备/阵亡联动）；`probe_front_face.gd`（HQ 翻面）；`probe_null_asset.gd`（九包实盘启动 `mapStacks` 无 `asset` 为空，01/02/03/04/05/06/07/09 均 0）。
- 实机截图（`capture_01_cards.gd` / `capture_cards.gd`，`OCS_NATIVE_DATA` 指向 `ui_probe_<剧本>.json`，imageDirectory 指 vmod/images）：01、02、07、09 的 `soviet-off-map` / `soviet-rvgk` / `turn-weather` / `axis-off-map` 已核，无 `load_image` 报错；01 RVGK 卡 29+57 枚、02 卡 75 枚 + 3 枚 Rebuilding。
- 全量回归 `16374/16374` 通过、`SCRIPT ERROR` 0（日志 `E:\OCS\工作文件\run_tests_after_assembly.log`）；`check-layers.ps1`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1` 通过；`tools/check-judgements.ps1` 仍只有既有 1 条 `air_interception.sweep_segment`。

## 14. 2026-12-18 复核 §12/§13 的辅助卡投影（三处真缺陷已修）

复核对象是 `3a2fd9e` 本身，口径按 `doubao-coding-review-code`：只认本次变更新引入、当前可触发、证据闭合的缺陷。结论：**四处要改，三处是缺陷、一处是观感取舍**，其余核对项无问题。

- **弹幕计时轨方向反了（功能缺陷）**。`campaign_front_barrage.gd` 的 `close()` 把“应恢复回合号”`turn+9` 写进 `trackSlot`/`readyTurn`，`recover()` 用 `turn >= due` 复位；`_barrage_counters` 旧式 `clampi(trackSlot - turn + 10, 1, 9)` 符号相反，导致整段恢复期标记钉在第 9 格不动、到期直接跳 Ready。改为先取 `readyTurn`（空则回退 `trackSlot`）再算 `clampi(10 - (due - turn), 1, 9)`：刚打完落第 1 格、每回合右移一格、到期第 9 格。01 初设 `trackSlot=2`、`turn=1` 时错误式得 11 被 clamp 到 9、正确式也得 9，所以老截图看不出来——这是它一直没被截图抓到原因。
- **回合天气卡把印格中心当左上角（系统性偏移）**。`ttw_shell._layout_overlay` 按 `position=(x,y)*scale`、`size=(size,size)` 摆放，(x,y) 是**左上角**；而 `_turn_weather_card`（与 08 的 `_turn_card`）常量全是印格中心，于是每枚标记右下各偏半个身位、压框线甚至出框。01–07/09 新增 `_at_center()`+`_stamp_counter()`，08 拆出 `_with_stamp()`，中心值按 `Turn Record b.jpg`（966×715）重新量测：年 (106.5,119)，月 (247.5+90k,122)，日 (120.5+90×最近印格,311.5)，玩家回合 (795,219)，地况 (379/462/546.5/630.5,501)，飞行 (737.5/817/903.5,656)。08 旧常量（606/696/547/631/742/825/909，y 113/324/504/659）是同源缺陷，一并改。
- **同槽多枚标记被压成 28px 微算子（排版退化）**。旧 `_slot_layout` 只要两枚就强行两列，`64×126` 竖槽算出 28px；改为 `_grid_cell` 同求一列/两列两种排法的标记尺寸、取更大者定列数（竖槽两枚 → 一列两行、cell 59）。
- **口径取舍**：方面军守势满 3 回合进 Ready 改用 A 面（`faces.combat`）——卡面 Ready 四格印的就是 `Turns Offensive` 面，3.3e 正文未规定翻面；盘面 HQ 仍按真实姿态保持 B 面。非印日从“落第 1 格”改成“取最近印格”（两处视图同改）。
- **复查确认无问题**：`attach_shared_libraries` 幂等（08 open 后 units 155→155、pieces 26→26、airstrips 6→6）；01 八张卡无空 asset；Ready 四槽 (677.5,743)/(729,743)/(677.5,833)/(729,833)、regrouping 轨 (452/525/599,790)、offensive 轨原点 (250.5,600) pitch 75、弹幕轨原点 (246,992) pitch 75、苏/轴预备行印位均与卡图吻合；08 包无 `campaign.fronts`/`barrageMarkers`，走不到 3.3/3.4 轨道，`aid_counters` 是静态美术；`boxItems` 的 `cell: 0` 对 01–07/09 惰性（无 `model.boxes`）。
- **录制视图同步**：改了视图几何必须刷 08 录制基线，否则是假绿/假红。按 `track-turn` 标签日期、`track-ground`/`track-flight` 标签反推格位重算（与直接按新常量换算结果一致）：`08-scorpion.json` 280 枚、`08-scorpion-extended.json` 692 枚计数器改 `x/y`，`size` 不动；两文件都验证过 `json.dumps(ensure_ascii=False, separators=(',',':'))` 可字节级原样往返，所以 diff 只有这些坐标。
- **验证**：全量回归 `16374/16374` 通过、`SCRIPT ERROR` 0（`E:\OCS\工作文件\run_tests_after_repatch.log`）；`check-layers.ps1`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1` 通过，`tools/check-judgements.ps1` 仍是既有 1 条 `air_interception.sweep_segment`；实机截图核过 01（含 `soviet-off-map` 竖排两枚方面军、Ready/regrouping 印位）、08 与 09 的回合天气卡（`ui_capture_fix02_*`、`ui_capture_fix08_turn-weather.png`、`ui_capture_fix09_turn-weather.png`）。

素材口径（2026-12-19）：`works/third-winter/assets/images` 只带 08 的卡图与少量素材；01–07/09 的算子/卡图放本机 `local_assets/third-winter/images`（已列入 `local_assets/.gitignore`，不随仓库推送）。`native_bridge._native_model` 生成 `imageDirectories` 候选链（包内目录 → `OCS_NATIVE_IMAGES`/`OCS_TTW_IMAGES` → `local_assets/third-winter/images` → 仓库内 images），`scripts/view/asset_paths.gd` 供地图与壳共用；缺图时盘面/格盒/堆叠/辅助卡画占位块，不再整盘跳过绘制。08 的盒轨和地图照常。

## 15. 2026-12-27 批次6收尾：九剧本 walker 实盘到 `ended`

- `tools/turn-chain-walker.gd`：campaign 战斗宣告只在 `lateTurnSegment == "ground-combat"` 时尝试，修掉旧逻辑在 `shooting` 段被 `CampaignCombat._declare_combat` 拒绝后仍记 `combatKey`、整回合不再宣告战斗的缺陷；01 `stop_turn=2` 复核 `RESULT status=stop-turn ... move=true combat=true ...`。
- 九剧本从正式初设重跑（`max_steps=6000`，日志 `E:\OCS\工作文件\walker_final_20261227\walker_0*.log`，存档 `save_0*.json`）全部 `status=ended`，且全部 `move=true combat=true save=true resume=true`：
  01 2604 步/39 回合/1944-02-01（placements=266 withdrawals=147，event=true）；02 1487/22/1944-04-08（151/120，event=true）；03 440/6/1944-04-26（42/1，event=true）；04 604/9/1944-01-22（78/12）；05 379/6/1944-04-26（20/13）；06 342/6/1944-04-26（24/1）；07 458/8/1944-04-15（37/7）；08 120/3/phase=cleanup（0/0）；09 198/5/1944-01-19（0/0）。04–09 本次路线未触发随机事件（`event=false`）；九份日志均零 `SCRIPT ERROR`/断言。
- 08 走独立分支：初设 `__apply`，移动/战斗经显式 `ground-move` / `declare-combat` 命令进入 `ScorpionMatch.submit`，存读档经 `LocalSession.save_to` → `NativeStore.read/restore` → `LocalSession.resume`；`phase=cleanup` 为 3 回合短剧本正常终局。
- 全量回归 `21441/21441`、`EXIT=0`、无 `SCRIPT ERROR`/断言失败（`E:\OCS\工作文件\full_tests_20261227_fix1.log`）；补给预计算覆盖修复及 8 个可用基地/`B10.12` 线网目标回归断言已随 `0b3f07b` 推送；门禁 check-layers / check-master-discipline / check-scenarios 通过。已同步 `docs/ttw-遗留TODO.md` 与 `docs/东线专规UI分层方案.md`。
