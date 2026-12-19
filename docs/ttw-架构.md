# OCS_EASTERN · 通规级工程架构梳理与迁移（TTW 为其一作）

2026-12-01 · 原仓库 `VANs135/OCS_EASTERN` · 代码基线 `1737336`（HEAD `7487818`，仅多 2 个文档提交）· 主工作树干净。

**定位**：`OCS_EASTERN` 是 OCS v4.3 通规的实现工程，不是"第三冬专用工程"。通规层（`scripts/rules/series`、`scripts/core`、`data/tables`）与作品层（`works/<work-id>/`）分开；TTW（第三冬）是当前主作品，位于 `works/third-winter/`，同仓还有 `smolensk`、`crimea`、`tfb` 与 `linked-campaigns`。

本文回答两件事：当前代码实际怎么分层、怎么跑；以及把 Godot 工程从 TS 仓里剥离成 `E:\godot\OCS_EASTERN` 独立工程、并按通规/作品重排之后的布局、路径映射和待办。本文是迁移期结构证据，与现行文档冲突时以 [`东线架构路线.md`](东线架构路线.md) 和 [`ttw-交接.md`](ttw-交接.md) 为准。

> **2026-12-15 校注**：本文主体是 2026-12-01 的迁移期快照。文中“目标三层”“TTW 是当前唯一作品”“入口硬编码 9 路”等判断已被后续实现与可达性实测推翻或改写；**现行分层口径与多作路线以 [`东线架构路线.md`](东线架构路线.md) 为准，当前状态以 [`ttw-交接.md`](ttw-交接.md) 为准**。本文只保留结构证据与迁移过程，引用具体结论前先核对当前代码。

## 0. 结论速览

- **（历史判断，已被后续可达性实测推翻）原目标是三层：通规集 / 专规集 / 剧本集**。目录上已经分开；归属上做了一半：`scripts/rules/series` 已按条款实现 34 条通规机制（`stacking`、`overrun`、`barrage`、`zoc`、`artillery`、`weather`、`naval/*` 等），`RULES` 能力点从 13 扩到 41（准入改为"实现落在 L1"），但另有 37 条条款在 `works/third-winter/rules` 还有一份实现，详见 §2.1、§2.2。现行口径是**规则两层、剧本为数据包**，见 `东线架构路线.md`。
- **规则侧已经是单一战役运行时**：01–07 全部经 `campaign.gd` 的 `apply()` 阶段路由，剧本差异走数据（`view.scenario`、`campaign` 块），规则层几乎不含剧本字面量。交接 §7.1 读起来像"每剧本一套引擎"，实际 04–07 的 `*_match.gd` 只是 `return Campaign.submit(...)` 的转发壳。
- **真正还分裂的是三处**：入口枚举（`menu.gd` 9 路 + `native_bridge.gd` 9 个存档常量 + `local_session.gd` 8 路分派）、视图层（`dnieper_view` / `kirovograd_view` / `scorpion_view` 三套）、开局包装配（每剧本一支 `godot-*-opening-data.mjs`）。
- **`*_rules.gd` 已不是运行时依赖**：五个剧本的规则常量只被 `tests/cases/scenario_0X_work_cases.gd` preload，运行时不读；同一批字面量在 `opening.gd` 里又抄了一遍。
- 边界门禁 `check-boundaries.mjs` 只扫 `games/*/src`、`packages/*/src`、`godot/scripts/rules/series`、`godot/works/*`；`scripts/session`、`scripts/view`、`scripts/menu.gd` 不在受检范围。
- 迁移后 **TS 全链路退出**：不再有 `npm run check`、`audit:campaign`、开局包生成器；`dist/godot/*.json` 与三张 v4.3 表转为仓内静态数据。重导出开局包必须回旧仓。

## 1. 身份与基线

| 项 | 实际 |
| --- | --- |
| 仓库 | `VANs135/OCS_EASTERN_Godot`，本地 `E:\godot\OCS_EASTERN` |
| 分支 / HEAD | `master` / `da5e28e`（跟踪 `origin/main`） |
| 工作树 | 主树干净 |
| Godot | 4.7.2 标准版，`E:\godot\Godot_v4.7.2-stable_win64_console.exe` |
| 外部资料根 | `D:\war game\OCS各作数据库\OCS第三个冬天`（单位、剧本数据） |

## 2. （历史）三层目标：通规集 / 专规集 / 剧本集

> 本节记录 2026-12-01 的迁移期判断。后续可达性实测表明剧本不承载规则，现行口径是**两层 + 数据包**；本节只作历史证据，不要据此新增“剧本层”。

当时的目标模型是三层，不是"通规 + 一作"两层：

| 层 | 集 | 判定内容 | 现在在哪 | 应有多少耦合 |
| --- | --- | --- | --- | --- |
| L1 | **通规集** | OCS v4.3 印刷通规：条款、规则点登记、通规表、无状态判定与流程片段 | `scripts/rules/series`（59）+ `data/tables`（3）+ `scripts/core` | 不依赖任何作品与剧本 |
| L2 | **专规集** | 某作的专规偏转（TTW 的冬季、河渡、Kessel、铁路轨距、天气与战役流程） | `works/third-winter/rules`（82）+ `runtime`（1） | 只依赖 L1；不依赖剧本 |
| L3 | **剧本集** | 单个剧本的初设、增援、目标、VP、部署与剧本专属判定 | `works/third-winter/scenarios/<id>`（9 目录） | 依赖 L1、L2 |

依赖方向是单向的：L3 → L2 → L1。2026-12-01 实测 preload 边（`.gd` 内 `res://…gd` 统计）：L1→L1 48、L1→内核 13，**L1 对 L2/L3 边为 0**（`scripts/rules/series` 不 preload 任何 `works/` 脚本）；L2→L1 通规 71、L2→内核 72、L2→L2 195，**L2 对 L3 边为 0**；L3→L2 44、L3→内核 16、L3→通规 1。三层的主干依赖是干净的。

### 2.1 现状与三层目标的偏差

| # | 偏差 | 证据 | 影响 |
| --- | --- | --- | --- |
| 1 | **通规判定有两份实现** | 台账（§2.2）37 条登记条款仍是"两层共用"：L1 有 `stacking.gd`、`overrun.gd`、`barrage.gd`、`zoc.gd`，L2 同时有 `works/third-winter/rules/stacking.gd`、`overrun.gd`、`barrage.gd`、`supply_position.gd`。其中 `stacking.gd`（19 行）已确认是转发壳，`overrun.gd`（232 行）/`barrage.gd`（717 行）仍各自成篇 | 同一条款两处实现，改一处漏一处；第二作来了要判断哪份可信 |
| 2 | **专规集里混着剧本判定** | `works/third-winter/rules/scenario_judges.gd` 出现 3 处剧本 id 字面量；`campaign.gd` 1 处 | 剧本差异没走 `scenario.json`，加剧本要改专规代码 |
| 3 | **作品级登记放在剧本集目录** | `scenario_registry.gd:16` 的 `PATH := "res://works/third-winter/scenarios/registry.json"` | `registry.json` 声明的是"本作有哪些剧本"，属 L2，却躺在 L3 目录 |
| 4 | **跨层代码穿透 L2 与 L3** | `scripts/session`/`view`/`menu.gd` → L2 54 条、→ L3 17 条 preload 边 | 入口/会话绕过 L2 直接抓剧本脚本（`local_session.gd` 的 8 路 preload） |
| 5 | **整段机制还没做成规则点** | `ruleset.gd` 的 `RULES` 13 条覆盖 `ground.*`、`supply.*`、`barrage.limits`、`phase.reaction`、`air.glider`、`naval.*`；`combat`（§9.5–9.13）、`breakdown`（20.0）、`airdrop`（§14.2f）只有 `CLAUSES` 登记，作品无法把它们声明为必需并校验 | 通规/专规的边界靠目录约定，不靠契约；作品漏装通规不会被发现 |

因此"三层"在**目录**上成立（L1 不依赖 L2/L3、L2 不依赖 L3），在**契约**上从 2026-12-01 起补到 41 个能力点（准入改为"实现落在 L1"）；剩下的是**归属**：37 条条款 L2 还有一份实现，`combat`/`airdrop` 这类整段机制还没搬进 L1。

### 2.2 通规台账与层界门禁

两个可重跑的基础设施（都在仓根，均为脚本，可直接跑）：

| 脚本 | 作用 | 当前结果 |
| --- | --- | --- |
| `check-layers.ps1` | 层界门禁：扫 preload 边，判定 L1→L2/L3/X、L2→L3/X、L3→X 是否为违规 | 0 违规 |
| `build-series-ledger.ps1` | 通规台账：把 `RULES` + `CLAUSES` 摊平，按 `.gd` 头部注释的条款号推定落在 L1/L2，产出 `docs/series-ledger.md` | 覆盖 34 / 共用 37 / 仅作品层 0 / 无引用 0 |

台账是**推定**，不是判定：注释没写条款号的文件不计入，字母后缀（`§14.10e`）会同时匹配 `14.10` 与 `14.10e`，裸写的 `10.1b` 也会被认。因此它只能回答"哪些条款两层都写了"，不能回答"哪份实现是对的"——后者要逐条读代码。

### 2.3 能力点扩表与首批上收

2026-12-01 两件落地的事：

1. **`RULES` 准入改口径**。原规则是"两侧（TS 与 GD）都有实现才登记"，由 `packages/series/src/contracts/surface.ts` 镜像校验；TS 退役后该前提消失，改为"实现落在 `scripts/rules/series` 即登记"。`RULES` 从 13 条扩到 41 条：`ground.zoc`、`overrun`、`weather`、`hq`、`artillery`、`barrage.supply/observation/limits`、`breakdown`、`breakout`、`engineering`、`ground.consolidation`、`formation.splitSources`、`airbase.work`、`combat.terrain`、`combat.special`、`supply.transport/capture/special`、`sequence.simulcast`、`visibility.fog`、`modes.reserve`、`modes.dg`、`phase.reaction/exploitation`、`air.glider`、`naval.carrier/landing` 全部成为可被 `scenario.json.requiredSeriesRules` 声明并要求校验的能力点。18 条"不冒充两侧能力点"的用例断言随之翻转为"已在 L1 登记"。
2. **首批五个模块上收**。`tools/migrate-to-series.ps1` 把 L2 模块的真实现搬进 `scripts/rules/series/`，作品层留同名转发壳（静态模块生成转发函数，实例化模块生成 `extends` 派生壳）。已上收：`breakdown`（17 个函数）、`combat_supply`（8）、`ground_activity`（6）、`supply_dumps`（4，壳与 `supply_transport` 契约用例同步改）、`combat_rolls`（继承壳）。
3. **仍只有条款的整段机制**：`combat`（§9.5–9.13）与 `airdrop`（§14.10b–d）登记在 `CLAUSES`，实现仍在 L2；上收它们要先把 `retreat`、`combat_result`、`combat_losses`、`remnants`、`terrain_cost` 等依赖做**依赖反转**（把盘面事实改成入参），不是搬文件能解决的。

### 2.4 第二批：依赖反转（2026-12-01 同日）

首批是"纯静态、无盘面耦合"的模块，机械搬运即可；第二批变成**算法上收、表值与专规开关留在作品层**，调用方签名不变：

| 模块 | 通规层（L1） | 作品层（L2）留下的 |
| --- | --- | --- |
| `terrain_cost` | `scripts/rules/series/terrain_cost.gd`：`edge_key`/`edge_between`/`cell_cost`/`ordinary_cost`/`step_cost`/`trace_step_cost`，TEC 表由 `tec` 参数注入 | TTW 的 `DRY/FREEZE/MUD`、`GROUND_COSTS`、`MINOR_*`/`MAJOR_*` 与 `TEC` 常量，加 01 战役专属 `campaign_*` 两条口径 |
| `combat_terrain` | 追加 `category(table,…)`、`strength(facts, table, options)`、`rating(unit, ground_state, data)`；§9.5 断补、§9.11d 步损、河岸列、§9.4e 反坦克降级全在 L1 | `TERRAIN_COMBAT` 倍率表 + `OPTIONS = {artilleryDivisionReDefense: true}`（TTW 1.6d 炮兵师防御按当前 RE）+ `_ground_state` 盘面折算 |
| `supply_trace` | 新增 `supply_board.gd`：把 `terrains/neighbors/edges` 图结构装配成 `supply_network` 要的 `hasHex/neighbors/incomingNeighbors/detrainable/railCanTrace/traceCost` 句柄 | 印刷放货站 `s13.11`、1.2 轨距归一、§2.3 Kessel 自给源标注、`options_of` 的 `kessel` 词表 |
| `combat_result` | 新增 `combat_outcome.gd`：§9.10/§9.11b `obligations`（选项损失折算撤退格）、§9.10d/§9.13b `exploit_eligibility`、CRT 结果码 `parse_result_code` | 七步窗口、`resolve_options` 侧栏展开、突袭收尾 `_finish_overrun`、`_adjacent` 的盘面图注入 |

`RULES` 随之上到 **43 条**（新增 `combat.outcome`、`supply.board`）。回归 7393/7393、层界门禁 0 违规、台账刷新为 共用 41 / 通规已覆盖 32。

**第二轮之后暴露的真问题**：剩下的大件（`combat`、`retreat`、`combat_result` 主体、`combat_losses`、`remnants`、`barrage`、`airdrop`、`air_operations`）不是"算法藏在作品层"，而是**算法和作品盘面 schema 长在一起**——入参是 `state` 整个字典（`units` 键、`combat` 窗口、`turn.weather`、`arrival.sovietVp` 等），函数体里既算规则又改盘面。所以：

- 能拆的部分已经拆完（纯表、纯判定、纯适配）。
- 不能拆的部分要**先有通规的盘面契约**（`state` 的形状、命令/回执形状、单位/堆叠/补给位的标准键），否则上收只是把 TTW 的 schema 搬进 L1，换个位置耦合。这正是下一步要做的第 8.5 节"契约层"，不是继续搬文件。
- 判定标准也因此固定下来：**算法只读入参、不识字盘面键 → 可上收**；**函数体里出现 `state.get("units")`、`combat.get(...)` 这类作品键 → 留作品层，等契约层**。

### 2.5 第三批：重复实现清理（同日）

前两批处理"算法藏在作品层"，这一批处理"同一套判定两层各写一份"。台账看不到这一类问题——它统计的是条款在哪层出现，L2 文件只要还提到条款就算"共用"，重复实现并不会让数字变化。因此补了一个独立门禁 `tools/duplicate-scan.ps1`：按"与 L1 同名 + 函数体仍是真实现 + 非单行委托"筛出候选。

本批清掉的重复：

| 重复物 | 原本 | 现在 |
| --- | --- | --- |
| 六角格号/格距/轴坐标 | `barrage`（两份）、`remnants`、`kessel`、`reinforcement_board` 各自实现一套 | 全部委托 `hex_grid.gd`，并给 L1 补 `axial`、`row` 两个入口 |
| 地面活动账本（spent/airlifted） | `barrage`、`ground_move`、`remnants`、`ground_mode_actions` 各写一份"回合/席位/阶段一致才认" | 委托 `ground_activity.activity_snapshot`（新增深拷贝版本，保持原先"就地改写不污染 state"的语义） |
| 失序落地 DG | `combat` 与 `retreat` 两份同构代码 | 上收 `modes.disorganize_hex`（§5.10e），两处改为委托 |
| 炮击列位/密度/齐射/列位修正/设施结果码 | 全在 L2 `barrage` | 新建 `barrage_resolution.gd`：`column`/`density`/`volley_strength`/`shifts`/`shift_sum`/`facility_code`/`numeric_range`；作品层只留掷骰、状态机与历史账本 |
| §9.7–§9.9 战斗掷骰 | L2 `combat_result.roll_combat` 内联取 odds 列、surprise 阈值、CRT 行列 | 上收 `combat_outcome.roll_combat`（overrun 阈值与环形工事修正作为入参），作品层一行委托 |

结果：`duplicate-scan.ps1` 从 40 处候选（首版脚本把多行签名算错，数字虚高）降到 **2 处**，复核后均为同名不同义（`campaign_replacement_bank.spend` 是补员池扣减、`campaign_victory.credit` 是 VP 账本），实际重复实现为 **0**。回归 7393/7393、门禁 0 违规。

**这门禁的边界**：它只保证"L2 没有 L1 规则的第二份实现"，不保证"L2 里没有 L1 缺的规则"。后者仍要靠 41 条共用条款逐条对账。

### 2.6 第四批：表格归入通规集、条款注释可核

两件事：把 v4.3 的印刷表搬进通规集本体；给"条款 → 实现文件"建立可机器核对的双向索引。

**表格归位。** 三张表原本在工程根的 `data/tables`（与 `scripts/`、`works/` 平级），层界门禁只查 `.gd` 的 preload，管不到它——作品层完全可以自带一份同名表而无人发现。现在表随通规集走：

| 项 | 之前 | 现在 |
| --- | --- | --- |
| 表文件 | `data/tables/ocs-v43-{crt,barrage,facility}.json` | `scripts/rules/series/data/tables/…`（现为 `{barrage,capture,crt,facility}` 四张） |
| 缺省目录常量 | `crt.gd` 与 L2 `barrage.gd` 各写 `"data/tables"` | 两者都写 `"scripts/rules/series/data/tables"` |
| L2 直读 | `campaign_combat._load_table` 拼 `base + "/data/tables/"` | 同新相对路径 |
| 门禁 | 无 | `check-layers.ps1` 增"表归属"：`ocs-v43-*.json` 只允许出现在通规集目录，且 `{barrage,capture,crt,facility}` 四张表必须齐 |

**夺取表补入（2026-12-15）。** 夺取表原先以 GDScript 常量住在作品层 `works/third-winter/rules/capture.gd`，只有补给站行落在 L1，`ruleset` 却把 `combat.special` 声明成 §9.14b–f——声明越界且表有两份。现整表搬进 `ocs-v43-capture.json`（补给站/卡车/马车三列、MA 分列阈值、转移距离 10/5 与表注），L1 `series/capture.gd` 出 `percent`/`taken`/`transport_class`/`displacement_limit`，L2 只留盘面扫描、骰序、挂起窗口与历史；`combat.special` 收窄为 §9.14b、§9.14d–h，`supply.capture` 改为 §9.14b–c、§12.11。战役适配器不再写死 TTW 算子 id，落点模板按目录里同阵营最小面额运输定义推导。

**条款注释口径。** 从中文规则书正文抽出条文首行，得到 **451 条**条款目录（`docs/clause-catalog.json`，随仓保存，脚本不再依赖 PDF）。通规集每个模块头部用 `## 条款：§…` 写清它实现哪几条；纯基础设施模块写 `## 条款：无（…服务 §…）`。`check-layers.ps1` 里加了这条门禁——没有条款号的 L1 模块直接判失败（本轮补了 16 个模块，现在 0 缺失）。

**覆盖率（实测，非估算）**：451 条中通规集已引用 **300 条（67%）**。口径是"整条引用含子条款"——注释写 `§13.1` 即视为覆盖 §13.1a–d，"`§5.0–§5.10`"这类范围的上界也含子条款。未引用的 154 条分布：

| 章 | 未引用 | 说明 |
| --- | --- | --- |
| §3 单位与标记 | 26 | 数据模型层（`units.json` 与算子面），L1 里还没有承接文件 |
| §4 通用概念 | 17 | 取整/小数/效果累计、RE 当量、战雾细节，实现了但未单独标注 |
| §14 空军 | 40 | 常规空战流程、拦截、空运、运输破坏主要在 L2 `air_operations.gd` |
| §13 特殊单位 | 31 | 运输点数（§13.2）、铁路（§13.3）、补员（§13.5）、增援（§13.6）大部仍在 L2 |
| §9 特殊战斗 | 10 | §9.14c 运输点夺取与 §9.14g/h 海军/港口仍在 L2 |
| §10 轰炸 | 7 | 空军/海军轰炸（§10.2/§10.3）在 L2 `air_operations`、`naval` |
| §15 空军基地 | 6 | 整备（§15.0a–d/§15.1）未落 L1 |
| §16 环形工事 | 5 | 建造/缩减（§16.0b/c/e/g）未有 L1 实现 |
| §12 补给 | 6 | §12.1/§12.7/§12.8/§12.9/§12.10 的整条引用还缺（子条款已覆盖） |
| §19 港口 | 2 | §19.0、§19.0c 未标注 |
| 其余 | 9 | §1.0、§2.0/§2.1、§6.0 |

这张表就是通规集下一步的待办顺序：**§13 → §14 → §15/§16 → §3/§4 的标注补齐**。§4/§12 多半不是"没实现"而是"写了子条款没写整条"，补注释即可；§13/§14 才是真缺口。

工具：`tools/clause-coverage.ps1`（`-Write` 重生成 `docs/clause-catalog.md`，`-MissingOnly` 只打印覆盖率与按章缺口）。

### 2.7 第五批：§13.2 运输点数 / §13.5 补员 / §13.6 增援上收

按 §2.6 的缺口排序，先做 §13 里三块"判定与表混在作品层"的机制。三块都按同一条口径处理：**纯判定进 L1，盘面事实由调用方注入**，作品层的状态机原样保留。

| 新模块 | 条款 | 上收的判定 |
| --- | --- | --- |
| `transport_points.gd` | §13.2a–§13.2i | 合法模式（普通只有移动面，编内卡车可进预备）、装载/卸载费用（印值 MA 的 10% 正常取整，45MA→5MP）、合并/拆分的同格同型资格、拆分守恒（总点数/总货载不变、每份点数>0、货载 ≤ 点数×每点容量）、装载（须同格有补给站）与卸载（须友方战斗单位/港口/空军基地/已卸载补给站）、空运禁令（骡子例外）、铁路海运费用=规模、合并零 MP、被夺取后的移动窗口 |
| `replacement.gd` | §13.5、§13.5a–§13.5c | 补员 1/4 RE 堆叠当量、可用模式（永不含战斗）、补损失须移动模式、可重建资格（AR 带黄点/通用/拆分单位不可重建）、重建落点（补员同格 + 指挥部 2 格内且具工程资格 + 格内无 EZOC）、有步损的单位须与补员同格、可重建步数取"缺失步数 ∩ 补员数"、重建零 MP |
| `reinforcement.gd` | §13.6、§13.6a–§13.6c | 入场模式（§5.3 的四种主动模式）、飞机以激活态到任意友方空军基地、港口入场的容量与 EZOC 限制、地面放置可超堆叠而飞机须过 §14.2a 堆叠、非港口可入 EZOC、铁路抵达免登车厢但须己方控制、边缘入场格被挡时退到最近未阻挡格、编内卡车抵达即装载而普通运输点数须与同回合 SP 同地 |

三块都登记进 `RULES`（`transport.points` / `replacement` / `reinforcement`），**RULES 43 → 46 条**，台账随之变为 两层共用 43 / 通规层已覆盖 33。

新增用例 `tests/cases/series_transport_repl_cases.gd`（85 条断言），覆盖三块条款的每条判定与登记。回归从 7393 升到 **7486/7486**。

**仍未动的部分**（下一步）：
- 作品层 `transport_points.gd`（重打包状态机）、`reinforcement.gd`（TTW 到期表与放置）、`campaign_replacement_bank/phase`（Eq/Pax 池与重建表）**尚未改为委托**——它们要等盘面契约（`state` 形状）定下来才能安全替换，否则只是把 L2 的 schema 搬进 L1。
- 重建费用表（每种单位每规模要多少 Eq/Pax）本质是作品重建表，按三层口径应留在 L2，不进 L1。
**2.8 第六批：§14.2 任务流程与 §14.4 防空上收**

空军是三层口径压力最大的一节：作品层 `air_operations.gd` 把任务宣告、拦截、空战、Flak、对地结算、返航、机场超容串成一个 927 行状态机。这次按"纯判定先走、状态机后走"切第一刀，不整体搬运。

| 新落点 | 条款 | 内容 |
| --- | --- | --- |
| `scripts/rules/series/air_mission.gd`（新建） | §14.2a–f、§14.4a–g | 单任务四架上限；基地激活容量委托 `airbase.gd` 的 `active_capacity`（4+等级）；任务结算环节表（轰炸/运输破坏在轰炸环节，空运/空投/转场/扫荡/低空扫射在移动环节）；每阶段一次任务；防空影响范围（轰炸/低空扫射/运输破坏始终受，空运/空投/转场只在敌巡逻区内受，扫荡与拦截永不受）；巡逻区半径 10 格且必须有激活战斗机；两骰加修正 ≥11 命中；命中后减损机再吃损失即摧毁；载货容量吃一步损失减半、按有利于货物存留取整（1T→1/2T 仍按 1T 算） |
| `scripts/rules/series/air.gd`（扩展） | §14.3a–c | 带括号空战值不能发起空战；双方全括号则无空战（`combat_possible`）；攻击方全括号时角色互换（`roles_swap`）；空战除 §21.4 外无修正 |

**作品层的动作**：`air_operations.gd` 的 `MAX_AIRCRAFT := 4` 与整张 `MISSION_SEGMENTS` 字典改为引用 `AirMission.MAX_AIRCRAFT_PER_MISSION` / `AirMission.MISSION_SEGMENTS`，不再自带第二份 14.2a、14.2e。改完编译通过，六参数回归仍全绿。

**数字**：`RULES` 46 → **47**（`air.mission`）；台账 两层共用 44 / 通规层已覆盖 33；条款覆盖 320 → **334 条（74%）**，§14 未引从 40 条降到 **27 条**（剩下的是 §14.1 返航与整备、§14.3d 主动返航、§14.5 拦截、§14.6 扫荡、§14.7 轰炸细则、§14.9 空运、§14.11 转移）。新增 `tests/cases/series_air_mission_cases.gd` 57 条断言，回归 7486 → **7543/7543**。

**这一刀为什么停在这里**：再往下的每一条都是"谁在什么时候能做什么"的时序判定——拦截候选怎么造、空战轮怎么轮转、返航选谁、空运卸在哪——全部读写 `state.airMission` 与 `state.pieces`。照旧口径（只读入参、不碰盘面键才上收），它们必须等盘面契约；硬搬只会把 TTW 的 `airMission` schema 变成事实上的通规契约。`airdrop`、`combat`、`retreat` 同此。
**2.9 第七批：§14.9 空运上收**

空运是空军里最适合先上收的一段：作品层 `air_transport.gd` 的三档运力模式（`normal` / `double-capacity` / `extended`）本来就是 §14.9e 的 A/B/C 三个选项，只是名字换过。

| 新落点 | 条款 | 内容 |
| --- | --- | --- |
| `scripts/rules/series/air_transport.gd`（新建） | §14.9a–f | 三档模式的距离倍数与容量倍数（2×距离留场 / 1×距离返航 / 0.5×距离容量翻倍）；模式名归一化；`max_task_distance` 与 `distance_ok` 的边界判定（航程 10 → 20/10/5 格）；容量加总（1/2T 粒度）；1/2T 不能自行取整成 1T（§14.4g 货物损失例外）；货类（SP 任意，战斗单位须移动面且步行 MA ≤ 10）；被空运的战斗单位可花一半 MA、反应阶段再折半（1/4）；每基地每环节卸载限额 2T × 等级与超额留场条件 |

**作品层的动作**：`air_transport.gd` 删掉自带的 `MODES` 字典，`mode_limits` / `normalize_mode` 各留一行委托 `SeriesAirTransport`；`airdrop.gd` 走 `AirTransport.mode_limits` 自动继承通规口径，无需改动。

**数字**：`RULES` 47 → **48**（`air.transport`）；台账 两层共用 45 / 通规层已覆盖 33；条款覆盖 334 → **340 条（75%）**，§14 未引降到 **21 条**。新增 `tests/cases/series_air_transport_cases.gd` 40 条断言，回归 7543 → **7583/7583**。

**剩下的 §14 已经不属于"判定"**：§14.1 返航与整备、§14.3d 主动返航、§14.5 拦截、§14.6 扫荡、§14.7 轰炸结算、§14.11 转场——每条都要动 `state.airMission` 的 `step`。§14.7c 的短距离修正与 §14.7d 的低空扫射例外其实是纯判定，但它们的落点在对地轰炸表（`barrage_resolution.gd` 的 `air` 段），要等那一段整体迁移时一起做，避免在这里再开第三份修正表。
**2.10 第八批：数值口径上收 + §3/§4 标注 + 覆盖工具修口径**

这一批一半是补实现、一半是把"实现了却量不出来"的地方量准。

| 动作 | 落点 | 条款 |
| --- | --- | --- |
| 新建取整模块 | `scripts/rules/series/rounding.gd` | §4.1 半进位（<0.5 下、≥0.5 上）、§4.2 先合并后取整与"移动力上限永不取整"、§4.3 修正累乘（地形减半 + 补给减半 = 1/4） |
| 补可攻击判定 | `modes.gd` 新增 `attackable` | §4.4/§4.4a：有印刷战斗值（含 0）且非括号值；战略/预备模式不是可攻击单位 |
| 补同阶段运输限制 | `transport_points.gd` 新增 `single_transport_type_ok` / `transported_mp_fraction` | §4.7d：同一阶段只用一种运输类型（铁路→空运接力不合法）；铁路/空运/ALT 登陆可花一半 MA，空投/滩头/海运阶段不耗 MP |
| §3 标注 | `supply_dumps`（3.3a）、`transport_points`（3.3b）、`airbase` 与 `naval/ports`（3.3c）、`modes`（3.6b）、`step_loss`（3.2d、3.6e）、`air`（3.5）、`stacking`（4.6） | 只在确实实现该概念处补号，不硬凑 |

**覆盖工具修了三处口径缺陷**（都在 `tools/clause-coverage.ps1`）：

1. 引用子条款（§4.5a）原先不计入父条 §4.5，导致整节都做完却仍报缺口——改为反向对称。
2. 缩写区间 `§4.9a–e`、`§19.0a–e` 的字母上界原先不被识别，只算到首条——现在按"同一节 + 字母上界"展开。
3. 目录里 `4.4.c` 这种把子条款写成第三段的键（PDF 抽行造成）归一到 `4.4c`。

**数字**：`RULES` 48 → **49**（`numbers.rounding`）；台账 两层共用 46 / 通规层已覆盖 33；条款覆盖 340 → **391 条（87%）**，§4 只剩 §4.0 一条（章标题本身）。新增 `tests/cases/series_rounding_cases.gd` 32 条断言 + 运输点数补 10 条，回归 7583 → **7625/7625**。

**§3 剩下的 16 条是"故意不补"**：§3.1 移动类型、§3.2 战斗/行动值、§3.4 舰船、§3.6 各类标记——这一章讲的是算子上印什么、颜色代表什么，落点是作品数据包（`works/*/data/packs/*.json`）与 `contracts/manifest.gd` 的字段定义，不是任何一条判定。把它们写成 L1 注释等于宣称"通规实现了算子数据模型"，那是假的。§3 里真正有判定含义的 3.2d/3.2f/3.3a–c/3.6b/3.6e 已经归位。

**2.11 第九批：§15 空军基地全套 + §14.1e/§14.7 轰炸细则（同日）**

本批先把 review 报的 P3 修掉，再补齐空军基地这一章——它是上一批"基地容量委托了一半"留下的硬缺口。

| 动作 | 落点 | 条款 |
| --- | --- | --- |
| 修 `ratio` 倒数 | `rounding.gd` | 攻方弱于守方时按 §9 战斗比值的倒数约定（1:2、1:3 走"守方/攻方"取整再取倒），不再被半进位抹成 1:1 |
| 重写基地模块 | `airbase.gd` | §15.0a–d 一格一基地、每级整备 2 架、防空值=等级、每环节卸载 2T×等级、激活堆叠 4+等级；§15.0d 不需追溯补给、不承受损耗 |
| 整备判定 | `airbase.gd` | §15.1 每阶段一次、费用固定 1T、最多 2×等级架（减损机按一架）、未抵消 ZOC 内禁止、天气从不禁止且不妨碍激活 |
| 简易机场 | `airbase.gd` | §15.2 每阶段整备 1 架、卸载 2T、堆叠 4、永不缩减、无防空值、可升为一级 |
| 建/升级/缩减资格 | `airbase.gd` | §15.3/§15.4 只给数值与资格（上限三级、不低于一级、简易机场只升不缩），"在移动阶段、要工程单位、要 1SP、每回合一级"仍留在作品层，因为要读盘面 |
| 轰炸细则 | `air_mission.gd` | §14.1e 战略轰炸机无观察员、不低空扫射、不享近距离横移；§14.7a 不与火炮或舰船合并、不需补给；§14.7c 全部飞机在起飞基地 10 格内才有额外右移；§14.7d 低空扫射须单独一架且专规注明国籍能力；§14.7 常规轰炸每阶段每格一次、低空扫射不计数 |

**一处行为变化**：`active_capacity(0)` 由 4 变 5——§15.0c 规定基地等级不低于 1，`level=0` 只可能是"简易机场"传错参数，按一级兜底（`4 + maxi(1, level)`）。

**数字**：`RULES` 49 → **50**（`airbase.base`；注意与 `airfield_work.gd` 的 `airbase.work` 不同名，第一次起名 `AIRBASE` 撞了常量导致编译失败，已改名）；台账 两层共用 46 / 通规层已覆盖 33；条款覆盖 391 → **403 条（89%）**，§15 整章清零，§14 未引从 16 条降到 **10 条**。新增 `tests/cases/series_airbase_cases.gd` 32 条断言，`series_air_mission_cases.gd` 补 14 条、`series_rounding_cases.gd` 补 3 条，回归 7625 → **7674/7674**。

**§14 剩下的 10 条**（§14.0、14.1a、14.1c、14.1d、14.1f、14.1g、14.3d、14.5、14.6、14.11）全是"谁在哪个环节能做什么"的时序：返航选机、主动返航、拦截候选、扫荡、转场。它们读写 `state.airMission` 的 `step`，同 §14 前几批的停手理由——等盘面契约。

**2.12 第十批：§16 环形工事全套 + §13.8 工程能力三段 + §13.3b/c/g 铁路三段（同日）**

§16 是通规里最"干净"的一章：环形工事不动、不吃补给、不带来任何盘面状态，只有等级和几处修正，可以整体上收。

| 动作 | 落点 | 条款 |
| --- | --- | --- |
| 新建工事模块 | `fortification.gd` | §16.0a 四级封顶；§16.0b 移动阶段才修、战斗模式 1RE 不动或工程单位、每级 2SP、每回合一级；§16.0c 缩减同资格但不耗 SP、降到 0 即移除；§16.0d 防御掷骰 = -等级、奇袭固定 -1；§16.0e 重型反坦克；§16.0f 阶段末预备不可留在工事内；§16.0g 一格一个；§16.0h 战斗与轰炸不缩减不摧毁；正文的不可移动/不需补给/非战斗单位 |
| 工程能力 | `engineering.gd` | §13.8a 须战斗模式或 DG 朝战斗面；§13.8c 只有指挥部能建火车卸货格、失工程能力即失效；§13.8d 建造只在移动阶段、半径 2 格按步行 MP、无视 EZOC、执行阶段不能移动 |
| 铁路三段 | `rail_transport.gd` | §13.3b 运量只在移动阶段、不能存到下一个移动阶段；§13.3c 卸货格三条件（村庄/城市/港口/工程指挥部 + 已控制 + 通往补给源且无 EZOC）、延补连接可算路径但不能运货；§13.3g 每阶段最多转换 4 格（MA 不足取 MA）、不得接力、可在任意铁路格装卸 |

**为什么 §16.0b/16.0c 只给资格不给流程**："在移动阶段、要 2SP、每回合一级"这三条要读阶段与库存，所以 L1 只暴露 `build_ok` / `reduce_ok`（把阶段、模式、是否移动、工程能力、SP 当入参喂进来），扣 SP 与改等级仍在作品层。

**数字**：`RULES` 50 → **51**（`fortification`）；台账 两层共用 48 / 通规层已覆盖 33；条款覆盖 403 → **412 条（91%）**，§16 整章清零、§13 未引从 8 条降到 **3 条**（§13.0 章标题、§13.3d 铁路端头标记、§13.7b 编队战雾选规）。新增 `tests/cases/series_fortification_cases.gd` 59 条断言，回归 7674 → **7734/7734**。

**2.13 第十一批：§10 轰炸剩余六条 + §9.14g/h 海军单位与港口（同日）**

§10 上一批已实现 10.0b/10.0e 与轰炸表结算，这一批把零散的"补给"和"阶段位置"补全，顺带把 §9.14 的特殊战斗补齐到 h。

| 动作 | 落点 | 条款 |
| --- | --- | --- |
| 火炮射程 | `artillery.gd` | §10.1a 射程以格计、不受天气与地形影响、射程 3 覆盖 1–3 格（不含同格） |
| 轰炸补给 | `barrage.gd` | §10.2c 空军轰炸无补给消耗；§10.3 海军轰炸无补给消耗（只有火炮按 §10.1b 付） |
| 空军轰炸时点 | `air_mission.gd` | §10.2a 在轰炸环节放飞机上目标格结算、完整轰炸后必须返基地并立即非激活、结算前先吃拦截与防空 |
| 短程横移 | `air_mission.gd` | §10.2b 与 §14.7c 同一条：全部飞机在起飞基地 10 格内 +1 右移，战略轰炸机永不适用 |
| 海军与港口 | `special_combat.gd` | §9.14g 进格即摧毁舰船（含作登陆艇的 DUKW）；§9.14h 港口被夺取后立即可用于海运与追溯补给源 |

特殊战斗的 `match` 里补了 `ship`（`destroyed`）与 `port`（`captured` + `usableImmediately`）两个分支，对应 9.14g/9.14h 的裁决，不再是"未登记类别"。

**量法上的一条教训**：`clause-coverage.ps1` 的引用模式要求带 `§` 前缀（`§\s*\d{1,2}\.\d+[a-z]?`），我最初写成"## 10.2a"没带 §，工具就判定未引；补上 § 才计入。写注释时按原文号带 § 最省事。

**数字**：`RULES` 仍 **51**（这六条挂在既有的 `barrage.*`/`artillery`/`air.mission`/`combat.special` 下，不新增能力点）；台账 两层共用 48 / 通规层已覆盖 33；条款覆盖 412 → **421 条（93%）**，§10 整章清零、§9 只剩 §9.0 章标题。用例补 18 条断言（火炮射程 6、轰炸补给 3、空军轰炸时点 2、海军与港口 7），回归 7734 → **7752/7752**。

**2.14 第十二批：通规盘面契约层第一刀（键面 + 访问器 + 校验）**

前面的批次一直在同一个地方停手：§14 剩下的 8 条时序、L2 三处状态机、`airdrop`/`combat`/`retreat` 都不肯上收，理由是"要读 `state`"。这次把这个理由变成可解的问题——不是把 TTW 的 schema 提升成通规，而是**先把 L1 允许读的那一层键面钉死**。

| 动作 | 落点 | 内容 |
| --- | --- | --- |
| 新建契约模块 | `scripts/rules/series/contracts/board.gd` | 必备键 `units`(Array)/`dumps`(Dict)/`cursor`(Dict)；可选键 `airBases`/`airHistory`/`weather`；游标三字段 `turn`/`phasing`/`phase`；补给站 id 形状 `<side>:hex:<hex>` 或 `<side>:off-map:<name>`，条目必有 `side`/`location`/`tokens` |
| 访问器 | 同上 | `cursor_of`/`stamp_of`/`dumps`/`dump_id`/`dump_id_off_map`/`dump_parts`/`dump_at`/`units`/`units_of`/`units_at`/`air_bases`/`air_bases_of`/`air_base_at`/`air_history`。缺键一律给空容器，不抛错 |
| 校验 | 同上 | `validate(state)` 返回 `{ok, violations[{path,rule,detail}]}`，只校 L1 依赖那一层，作品私有键不检查 |
| 第一个消费者 | `supply_dumps.gd` | 由直接读 `state.cursor` / `state.get("airHistory")` 改为走 `Board`；`credit`/`spend` 的阶段戳统一由 `stamp_of` 生成 |

**为什么只钉键面、不钉单位 schema**：`units` 的字段（`mode`、`steps`、`ma`、`isHedgehog`、`train`…）是作品数据模型，TTW 用 `isHedgehog` 这类布尔，斯摩棱斯克用别的名字。把其中一套写成通规契约，等于让第二作被动改数据包——这正是要避免的耦合法。键面钉住、元素形状留给作品，是这两者之间的最小公约。

**下一步能接上的东西**：§14.5 拦截候选（谁在巡逻区内可被拦、同一格能不能重复拦）、§14.1 返航选机、L2 的 `transport_points` 重打包与 `reinforcement` 到期表，都可以改成"读 `Board` 提供的单位/基地集合 + 自己的时序"。拦截这条尤其关键：它现在只是被 §10.2a 的注释提了一句，算虚账，契约层落地后可以真上收。

**数字**：`RULES` 仍 **51**（契约层不是能力点，不进表；门禁照旧要求它写 `## 条款：无（…）`）；条款覆盖仍 **421/451**；新增 `tests/cases/series_board_contract_cases.gd` 28 条断言（校验 9、访问器 12、游标 4、id 形状 3），回归 7752 → **7780/7780**。

**2.15 第十三批：§14.1 飞机基事实与 §14.5/§14.6 拦截扫荡上收（§14 整章收口）**

契约层落地后，§14 剩下的 8 条终于能按"纯判定 + 作品供数"切开——这一批把 §14 除章标题外全部清空。

| 新模块 | 条款 | 内容 |
| --- | --- | --- |
| `aircraft.gd`（新建） | §14.1a/b/c/d/f/g、§14.11 | 每机两点军力、损第二点即摧毁；激活可无限期保持、非激活不能出任务；返航须回距离内友方基地并转非激活（例外只两条：成功拦截的战斗机、正常航程内转场的战斗机）；基地格内空战必须回该基地；整备是唯一耗补给的环节；天气可禁飞行但不影响保持激活与整备；飞行阶段只有移动/进击/反应；转场两倍航程且战斗机仅正常航程内保持激活 |
| `air_interception.gd`（新建） | §14.2b、§14.3d、§14.5、§14.6 | 只有受防空影响的任务可被拦截且任务格须在巡逻区内；一个任务只能被拦截一次；拦截由单架战斗机执行、不强制、不受天气与阶段限制；拦截获胜保持激活且不算执行过任务；空战前可主动返航但至少留一架应战；战机扫荡在移动环节、目标须有激活敌机、同格可任意次、每次一架、无论胜负都返航非激活 |

两处实现细节：拦截的"可被拦截"直接复用 `AirMission.flak_affects(kind, true)`，不另立第四份防空范围表；巡逻区覆盖由调用方用 §14.4c 的 `in_patrol_zone` 判好再传入，L1 不自造六角几何。

**作品层同步**：`works/third-winter/rules/air_bases.gd` 的 `PATROL_RADIUS` / `BASE_TRANSFER_RANGE_MULTIPLIER` 改为引用 `AirMission.PATROL_ZONE_RANGE` 与 `Aircraft.TRANSFER_RANGE_MULTIPLIER`，不再自带常量。踩坑记录：`const X := 别的模块.const` 依赖该 preload 仍在文件里；我一度把 `SeriesAircraft` 的 preload 换掉，直接报 Identifier not declared 与 constant expression 两条解析错误。

**数字**：`RULES` 51 → **53**（`air.aircraft`、`air.interception`）；台账 两层共用 48 → **50** / 通规层已覆盖 33；条款覆盖 421 → **429 条（95%）**，§14 未引从 9 条降到 **1 条**（只剩 §14.0 章标题）。新增 `tests/cases/series_air_ops_cases.gd` 49 条断言，回归 7780 → **7829/7829**。

**§14.5 的虚账消掉了**：上一批它只是被 §10.2a 的注释提一句就算覆盖，现在拦截资格、次数、拦截机去留、返航例外都是真函数，注释与实现对得上。
### 2.16 第十四批：专规集第一批（运输点数委托 + units 形状修正）

通规判定层收口（429/451）后转专规集。第一批不动扩大面，先拿 `works/third-winter/rules/transport_points.gd` 做样板，顺带把契约层里一处写错的形状改掉。

**契约层的形状错**：`contracts/board.gd` 最初把 `units` 钉成 `Array[unit]`（照斯摩棱斯克 TS 版的假定）。TTW 存档里 `units` 是 `Dictionary[id -> unit]`（`transport_points.gd` 的 `units[new_id] = ...`、`units.erase(...)` 都是字典操作）。若照原契约执行，真存档会被判违规。现在 `units` 接受两种形状：`Array` 或 `Dictionary`；`REQUIRED` 里移出通用类型表单独处理，字典形只要求每条有 `side`（id 由键给），数组形仍要求 `id` 与 `side`。新增访问器 `unit_rows`（行视图）与 `unit_by_id`（两种形状都能取），`units()` 保留为 `unit_rows` 的别名。

**L2 委托**：`transport_points.gd` 的三处判定交回 `series/transport_points.gd`。

- 窗口：《13.2c 只在友方移动阶段 → `window_ok(phase, phasing, side)`；作品仍负责 `kind`/`victory`/`step.kind`/解冻/待决战斗这些 TTW 事实。
- 可合并：同格、同方、同移动类型、同印值、非编内卡车/延伸器/战斗单位 → `mergeable(_facts(a), _facts(b))`；`_facts` 把作品字段 `organicTruck`/`extender` 翻成通规面。
- 单份边界：点数 > 0 且货载 ≤ 点数 × 每点容量 → `division_ok(count, load, CARGO_PER_POINT)`，`CARGO_PER_POINT := 4` 标为作品表值（通规只说"以 SP 为单位"）。

`series/transport_points.gd` 为此新增 `division_ok`，并让 `divisions_ok` 改为逐份调用它——两处原本各写一遍的边界条件就此只剩一份。

**为什么没搬状态机**：`repack` 的序列号（`nextTransportSerial`）、移动账本（`groundActivity.spent`/`moved`）、续跑游标（`continueWith`）、计数器库存（`view.transportRows` 上限）都是 TTW 盘面与作品表，属专规/作品侧；搬过去要么给通规塞作品键，要么逼第二作改数据包。

**数字**：`RULES` 仍 53（无新能力点）；台账 两层共用 50 / 通规层 33；条款覆盖 429 条（95%）不变；回归 7829 → **7835/7835**（`series_board_contract_cases.gd` 加 6 条：字典形 units 合法、字典形缺 side 违规、非数组非字典违规、行视图、按 id 取、不存在 id 给空）。门禁三道全过，重复扫描仍 2 处（`dnieper_*`，与上批同）。

**下一批候选**：`reinforcement.gd`（371 行，TTW 到期表与放置）与 `campaign_replacement_bank.gd`（133 行，Eq/Pax 池）。前者有 §13.6 判定可上收；后者通篇是 TTW SR §1.7a/b 的池形状与旧档折算，判为留在 L2。













### 2.17 第十五批：专规集第二批（增援入场）

上一批把运输点数交回通规，这批把增援的入场判定交回。两处 L2 文件改委托：`works/third-winter/rules/reinforcement.gd` 与 `reinforcement_board.gd`。

**通规补的两处**（`scripts/rules/series/reinforcement.gd`）：

- `arrival_turn_ok(printed_turn, current_turn, optional)`：日程增援只在印刷回合入场（§13.6 不许延后），可选力量在其印刷回合之后各回合仍可入场。L2 原先写的是三元条件表达式，口径藏在状态机里；现在是一条真函数。
- `nearest_open_edges(open_edges, distances)`：§13.6b 的"最近的未阻挡边缘格"改为并列全给——原 L2 实现会返回所有等距候选，通规旧接口只返回一个，直接搬会改行为。旧接口 `nearest_open_edge` 保留为"并列取首个"的便利入口，不破坏已有调用。

**L2 改委托的位置**：`_place_arrival` 的入场回合判定改调 `arrival_turn_ok`；`_place_supply` 的补给点 id 改调 `contracts/board.gd` 的 `dump_id`/`dump_id_off_map`（`<side>:hex:<hex>` 与 `<side>:off-map:<name>` 这套形状本来就写在契约里，作品层不该再手拼字符串，之前是两处各写一遍）；`reinforcement_board.arrival_destinations` 的"最近边缘格"改调 `nearest_open_edges`，作品侧只负责算距离表与阻挡集合。

**踩坑**：L2 `reinforcement.gd` 里已经有个 `const Board := reinforcement_board.gd`，我新加的契约层别名撞名，编译器直接报 `Constant "Board" has the same name as a previously declared constant`，改名 `BoardContract` 才好。这类撞名在作品层很常见，新增别名时先查同名常量。

**没搬的部分**：`scheduled()` 的"`placed`/`forfeited` 两个集合与 `optionalForce` 归属"、TTW 可变增援表（S08 p.53 的掷骰分档）、固定补给表、Alert 的 HQ 落点、`_sudden_death` 的 VP 门槛、阶段推进 `advance`——都是作品/剧本数据与盘面写入，留在 L2。

**数字**：`RULES` 仍 53；条款覆盖 429（95%）不变；回归 7835 → **7862/7862**（新增 `tests/cases/series_reinforcement_cases.gd` 27 条：并列最近、单格入口、空候选、缺距离视为无穷远、日程/可选回合的四向组合、主动模式、ZOC 与铁路入场、编内卡车装载、补给点 id 形状与解析）。门禁三道全过，重复扫描仍 2 处 `dnieper_*`。

**下一步**：阶段顺序（`PHASES` 八段 + 反应段换手）目前还写在 L2 `advance()` 里，是通规 §2.2 的内容。要做这条得先把规则书里阶段顺序的条款号核准，再建 `series/phase_order.gd`，并把 `barrage.gd`、`simulcast.gd` 里各自散写的阶段名并进去。


### 2.18 第十六批：阶段顺序入通规（八段词汇表统一）

专规集前两批把判定交回通规，这批解决的是**词汇表重复**：`PHASES` 八段在作品层有两份副本（`reinforcement.gd` 与 `phase_flow.gd`），反应段由谁执行也各写一遍。这类重复在第二作进来时最容易走形，所以先统一。

**通规新模块** `scripts/rules/series/phase_order.gd`（`RULES` 新增 `phase.order`）：

- `PHASES` 八段顺序，直接复用 `ReactionPhase.PHASE` 与 `ExploitationPhase.PHASE` 两个既有常量，不再硬写字符串；
- `next_phase(phase)`：清理之后返回空串（本玩家回合结束）；未知阶段也按回合末处理；
- `conducted_by(phase, phasing)` 与 `conducted_by_actor(...)`：§2.2／§7.0 的反应阶段归非阶段玩家，其余归阶段玩家；
- `turn_ends_after(phase)`、`other_side(side)`。

**口径来源**：为核准条款号，从 `D:\war game\OCS各作数据库\通用规则PDF\OCSv43_Rules_CN.pdf` 重新抽了全文（41 页、76390 字）。§2.2「游戏流程概览」的条目是：回合前阶段（天气、先手）→ 先手玩家回合（整备、增援、移动〔突围+移动+空/海轰炸〕、补给、反应〔非阶段玩家；移动+轰炸〕、战斗〔轰炸+战斗〕、进击〔移动+轰炸+战斗〕、清理）→ 后手玩家重复 → 游戏回合结束。所以八段顺序与"反应归非阶段玩家"都落在 §2.2，反应段的细节在 §7.0。

**作品层改动**：`reinforcement.gd` 的 `PHASES` 改为引用通规常量，`advance()` 重写为「谁能执行这一段 → 取下一段 → 走到清理后按 `first` 判换手」；`phase_flow.gd` 的 `PHASES` 与 `acting_side()` 同样改委托。两处副本就此消失。

**数字**：`RULES` 53 → **54**（`phase.order`）；条款覆盖 429 → **430 条（95%）**（§2.1 从缺口里消掉，现在 §2 只剩章标题 §2.0）；回归 7862 → **7891/7891**（新增 `tests/cases/series_phase_order_cases.gd` 29 条：八段顺序、逐段推进、清理收尾、反应归属双向、词汇表与阶段模块常量对齐、`advance` 四个换手点）。门禁三道全过。

**下一步**：`barrage.gd` 的 `BARRAGE_PHASES` 与 `simulcast.gd` 的 `SKIPPED_PHASES` 仍各自写段名，可以改成引用 `phase.order` 的常量；之后是 L2 的 `combat.gd`／`retreat.gd` 委托，前提是把契约层加厚到 `command → receipt` 形状。


### 2.19 第十七批：阶段名不再散写（三张表改引用常量）

上一批建了 `phase.order`，但通规内部还有三张表把段名写成字面量——这类重复是第二作最容易踩的坑：一处改了、另一处没改，行为会悄悄分叉。

**改的三处**：

- `barrage.gd` 的 `BARRAGE_PHASES`（炮兵/空中/舰炮各能轰炸的阶段）改引用 `SeriesPhaseOrder.COMBAT`/`REACTION`/`EXPLOITATION` 等常量；
- `simulcast.gd` 的 `SKIPPED_PHASES`（同步操作回合跳过的三段）同上；
- `aircraft.gd` 的 `MISSION_PHASES`（飞机任务可在哪几段执行）同上。

`phase_order.gd` 为此补了 `REACTION := ReactionPhase.PHASE` 与 `EXPLOITATION := ExploitationPhase.PHASE` 两个别名，`PHASES` 自身也改用别名，段名的唯一来源仍是两个阶段模块。

**仍散写的**：`modes.gd`/`fuel.gd`/`ground_activity.gd`/`ships.gd`/`amphibious.gd` 里 `if phase == "reaction"` 这类单点比较，以及 `fire_timing.gd` 把段名当字典键的表。这些是"比较一个阶段"而不是"声明一张阶段表"，改成常量收益有限、改动面反而大，留作后续同批处理（真要改，得连 `fire_timing` 的键一起重排）。

**数字**：`RULES` 仍 54；条款覆盖 430（95%）不变；回归 7891 → **7901/7901**（`series_phase_order_cases.gd` 加 10 条守卫：炮兵/空中/舰炮的轰炸阶段边界、同步回合跳过哪三段、飞机任务阶段表与 `phase.order` 同序）。门禁三道全过。

**注意**：`phase_order.gd` 现在被 `barrage.gd`、`simulcast.gd`、`aircraft.gd` 引用，`check-layers` 的"L1 不引用 L2/L3"仍然通过——三个被引用方都是通规集内部，没有把作品层拖进依赖链。


### 2.20 第十八批：撤回判定入通规（§9.12）

`retreat.gd`（481 行）是专规集里最难搬的一块，因为它一半是通规判定、一半是第三冬的待决状态形状。这一批先把**判定那一半**剥出来，落成 `scripts/rules/series/retreat.gd`（`RULES` 增 `retreat`，来源 `§9.12–§9.12g`）。

**从规则书原文摘的条文口径**（`OCSv43_Rules_CN.pdf` §9.12，逐句核过）：

- §9.12 — "完整撤退距离"等于剩余选项数；路径可以之字形绕过禁入地形，但**终点格**与出发格的直线距离必须正好等于该格数；被迫穿过敌方占据格或禁入地形时消灭该单位。
- §9.12a — 战斗表的 DG 结果先落地（正因为 §9.12e 才强调"先"）；撤退满两格以上时，战斗单位**进入第二个格的瞬间**承受一次 DG。
- §9.12b — MA 为 0 的单位可以先切移动面；任何模式都动不了的单位被迫撤退时直接摧毁。
- §9.12c — 可按整堆也可分散撤退；"向后方"的定义允许通融。
- §9.12d — 可跟随的只有**未参加战斗的战斗单位**与**编内卡车**；舰船/飞机/港口/工事/非编内卡车的运输点数/补给站必须留格。
- §9.12e — 进敌方 ZOC 即 DG，且恰好同格的友方战斗单位一起 DG；该效果不可被友方单位抵消、不受地形影响；堆进 ZOC 之前已有 DG 单位则整堆损失一点军力。
- §9.12f — 不可穿越**战斗开始时**含敌方战斗单位的格（因此攻击方损失/选项腾空的格也不能过）。
- §9.12g — 只有花过战斗补给的单位（含战斗值为零的）才能推进，攻击方在选项里选了撤退就不能推进；成功突袭后必须推进，常规战斗后由拥有者选。

**L1 导出的判定**：`full_retreat_distance`、`end_distance_ok`/`path_ends_at_distance`（走 `hex_grid.distance`）、`dg_on_step`/`hex_takes_dg`、`may_switch_to_move_before_retreat`/`destroyed_if_immobile`/`may_split_retreat`、`may_follow(facts)`、`ezoc_takes_dg`/`ezoc_stack_loses_step`、`entry_blocked`、`crossing_destroys`、`may_advance(facts)`/`advance_required`。

**作品层改委托的三处**（行为不变，只换判据来源）：`_retreat_step` 的 `disorganize_hex` 由手写 `entered_zoc or (index == 1 and combat_present)` 改为 `SeriesRetreat.hex_takes_dg(entered_zoc, index, combat_present)`；同一函数里"堆内有 DG 单位 → 损一步"改用 `ezoc_stack_loses_step`；`_retreat_neighbors` 的 `held.has(hex_id)` 改用 `entry_blocked`。盘面事实（哪格有 ZOC、谁在原格、剩余选项、补给是否已付）仍留作品层——这正是上收判据的边界。

**为什么没整段搬**：`retreat`/`resume`/`_follow` 本体是"待决进度 → 续跑"的状态机，函数体里全是 `units`、`combat.heldAtStart`、`view.mapGraph` 这类作品盘面键，且带着三处已知缺口（残部落点、进格夺取的飞机/Extender/运输队分配、Kessel 司令部离场返还）。要整段搬，得先有 `command → receipt` 形状的契约层；目前契约层只到键面，所以这批只做判定。

**数字**：`RULES` 54 → **55**；条款覆盖 430 → **431（96%）**；回归 7901 → **7940/7940**（`series_retreat_cases.gd` 39 条）；`build-series-ledger` 两层共用 50 → **51**，通规层已覆盖仍 33；`duplicate-scan` 仍是 2 处同名不同义；门禁三道全过。

### 2.21 第十九批：command → receipt 契约层

第十八批判定"整段搬 `combat.gd`/`retreat.gd` 得先有命令形状"。这一批把**信封**先钉死：`scripts/rules/series/contracts/command.gd`。

**从现有实现里读出来的真实形状**（不是照 TS 猜的）：`scripts/core/command_log.gd` 的入口是 `accept_command(record, seat, command, apply)`，`command` 由会话层给，`apply` 是作品层的 `apply(state, seat, action)`。

- 命令 = `{id: String(非空), expectedRevision: int, action: {type: String(非空), …}}`；`action` 的其余载荷归作品/剧本，契约不管。
- 回执 = `{side, id, action, revision}` —— 会话层写进 `record.receipts` 的就是这一形，`action` 原样留档以便回放。
- 错误码词表固定在契约里：`invalid_command_id` / `stale_revision` / `invalid_command_action` / `revision_exhausted`，会话层只是把 `violation.rule` 换成 `code`，不许另造词。

**契约导出的东西**：`validate(command)`（整封校验，返回 `{ok, violations[{path, rule, detail}]}`，与 `board.gd` 同形）、`validate_receipt`、`command_id`/`action_of`/`expected_revision_of`（单项访问器）、`revision_ok`/`revision_exhausted`、`receipt_for`、`acknowledged(receipts, side, id)`、`revision_of`、`error_code`。

**为什么拆成单项访问器而不是只留 `validate`**：`accept_command` 的判定顺序有语义——先认 id，再查重放（同一席位的同一 id 要按"已确认"返回，不能因为信封别的字段坏了就变成报错），再比修订，再看上限，最后才碰 `action`。一次整体 `validate` 会把顺序压平，重放路径的行为就变了。所以会话层按原来的顺序逐项取用契约，`validate` 留给工具与用例。

**顺带的行为收敛**：`expectedRevision` 现在接受整数与浮点（Godot 读回的 JSON 数字是浮点），`revision_ok` 必须 `>= 0`；`receipt_for` 与 `action_of` 都返回深拷贝，回执与调用方的 `action` 不再共享引用。

**这一批没解决的事，写清楚**：信封钉死只说明"命令长什么样"，**不**等于 L1 能接 `combat.gd`/`retreat.gd` 那类状态机。那些模块要上收还缺另一半——"规则模块只吃事实、不吃盘面"的 facts 形状（目前 `board.gd` 的访问器只覆盖补给站/单位/机场，`combat.heldAtStart`、`view.mapGraph`、`zocLosses` 这些还没有对应访问器）。这一批只是把会话层与作品层之间那层不再各写一套。

**数字**：`RULES` 仍 55（契约层不进 `RULES`，它是基础设施）；条款覆盖 431 不变；回归 7940 → **7974/7974**（`series_command_contract_cases.gd` 34 条，含会话层重放/旧修订/坏动作/空 id 四条路径）；`check-layers` 新增依赖 `scripts/core → contracts/command.gd` 仍过（core 不属 L2/L3）；台账两层共用 51 不变；门禁三道全过。

### 2.22 第二十批：结算摊开（derivation）入通规

看斯摩棱斯克仓库（`D:\OCS\smolensk`）时有一条值得拿走的做法：`src/engine/derivation.ts` + `derivation-builders.ts`。它把一次结算摊成**有出处**的步骤——`骰点 → 修正（值＋来源＋规则号）→ 合计 → 查表 → 结果`，并规定"不重算任何规则"：每个修正项的值要么直接取自引擎已算出的结论，要么由同一个常量来源逐项加总；每个构造器与对应引擎函数成对，在测试里做**等价性核对**（修正之和 === 该函数用的 DRM、合计 === 该函数算出的值）。写入方把 derivation 放进 `outcome.data`，日志层单独渲染。

这一批只拿"摊开"这一件，落成 `scripts/rules/series/derivation.gd`：

- 步骤类别与对方一致：`dice` / `modifier` / `subtotal` / `fact` / `lookup` / `result`，每步强制 `label` + `rule`，`rule` 必须带 `§` 前缀（这正是"通规注释里要能看到条款号"的运行时版本）。
- 构造器：`dice`/`modifier`/`subtotal`/`fact`/`lookup`/`result`；辅助 `modifier_total`、`steps_for_rule`、`format_step`/`format`（单行摊开文字）、`validate`（形状校验，违规项报 `{index, path, rule, detail}`）。
- `combat(input)` 构造器覆盖 §9.5 强度 → §9.7 原始比值不先取整/初始列/奇袭 2d6 → §9.6 行动值差 → §16.0d 环形工事 −等级 → §9.7 奇袭修正合计 → §9.8 阈值与移位 → §9.8 列 → §9.9 战斗 2d6 与行值 → §9.10 结果码。

**等价性怎么核的**：用例里手工搭一张三列 CRT（`1:2`/`1:1`/`2:1`、行标 `2…12`），用 `CombatRolls` 的骰面回放（`{"surprise": [3,4], "combat": [5,6]}`）喂 `combat_outcome.roll_combat`，再把它的返回值原样交给 `Derivation.combat`，逐项断言：摊开的行值 === `combatDice` 之和、摊开的列 === `column`、摊开的结果码 === `code`。这就是斯摩棱斯克那种"界面看到的算式 === 引擎实际用的算式"的最小版本。

**为什么这一批没接进状态**：`combat.gd` 把 `roll_combat` 的返回值整体写进 `state.combat.roll`，而 08 夹具是与 TS oracle 逐字段对照的——此刻往里加一个 `derivation` 键就是行为变化，会打穿对照。所以这一批只交付"能摊开"的能力与等价性用例，接入口留到有独立回执载荷（`receipt.derivation`）的时候一起做。

**数字**：`RULES` 仍 55（摊开属基础设施，不进 `RULES`）；条款覆盖 431 不变；回归 7974 → **8004/8004**（`series_derivation_cases.gd` 30 条）；`duplicate-scan` 一度因 `_sum` 同名多出一处（`transport_points`），已把摊开模块的私有函数改名 `_dice_total`，回到 2 处；门禁三道全过。

### 2.23 第二十一批：§3 单位数据模型入契约层

之前把 §3 的 15 条记成"算子数据模型，写成 L1 注释就是假账"。这一批把这个判断翻过来但换了做法：不是给 §3 写空注释，而是**把字段词表本身做成契约**，让每条条款落在具体可校验的字段上。新建 `scripts/rules/series/contracts/unit_model.gd`。

**字段是怎么定的**：全部取自第三冬 08 实库的真实键名（`land`/`hq`/`transport` 三类样例），不是照 TS 猜的。`definition`（`land:id:1723` 前缀给类型）、`combat`、`allowance`、`mobility`、`printedRe`、`actionRating`、`strength`、`combatClass`、`attackCapable`、`headquarters`、`stepsLost`、`noRebuild`、`sizeClass`、`formation`。

**条款与判定的对应**：

- §3.1a/§3.1b —— `mobility_of`：徒步 `leg`、轮式 `wheel`、履带 `track`；旧词 `truck`/`halftrack` 只作读入别名，分别归一为 `wheel`/`track`。
- §3.1d —— `rebuildable`：行动值下方带黄点者不可重建（13.5c）。
- §3.2a —— `combat_class`：装甲/机械化/其他，未知归 `other`（与 `combat_terrain.class_index` 同口径）。
- §3.2b + §4.4 —— `attackable`：括号战斗值、战略模式、预备模式三者都不算可攻击；`attackCapable` 是作品折算后的结论。
- §3.2c —— `printed_rating`：印刷 AR（模式造成的负值属运行时修正）。
- §3.2d + §4.6 —— `printed_re` / `re_by_class` / `re_of`：有印刷值用印刷值，否则营 1/2、连与补员 1/4、其余 1。
- §3.1c/§3.2f —— `independent`：不在 `formation`、且不是多军力单位。
- §3.2e —— `special_kinds`：指挥部/轨道修理/火炮/补员/工程兵/拆分的六个标志键。
- §3.3/§3.3a-c —— `noncombat_kind`：补员点、运输点、港口、空军基地、工事五类的 `definition` 前缀映射。
- §3.6a-f —— `marker_kind`：补给/模式/天气/回合阶段/军力损失/编队六类标记。
- §4.7b —— `transport_equivalent`：步行且印刷 MA 1–6 的单位运输当量减半。

**校验**：`validate(unit)` 返回 `{ok, violations[{path, rule, detail}]}`，与 `board.gd`、`command.gd` 同形；只校字段名与类型（`side`/`definition` 非空、`combat` 布尔、`allowance` 数字、`combatClass` 三选一、`printedRe` 非负），不校作品私有语义。

**确认为什么没去改调用方**：`stacking`/`combat_supply`/`step_loss`/`fuel`/`breakdown` 现在各读各的 `int(unit.printedRe)`，语义是"只认印刷值、缺省 0"，与本模块"缺省按类别折算"不同——直接替换会改行为。所以这一批只交付词表与校验，消费方留给后面的数据包校验工具（`validate-packs`）与本作以外的作品接进来时用，这一点当明账记在这里。

**数字**：`RULES` 仍 55（契约层不进 `RULES`）；条款覆盖 431 → **447（99%）**，未引用从 26 条降到 **10 条**（9 个章标题 §1.0/§2.0/§4.0/§6.0/§9.0/§12.0/§13.0/§14.0 + §13.3d 铁路端头标记 + §13.7b 编队战雾可选）；回归 8004 → **8053/8053**（`series_unit_model_cases.gd` 49 条）；`duplicate-scan` 仍 2 处；门禁三道全过。

**说明覆盖率的算法**：`clause-coverage.ps1` 会展开 `§3.0–§3.6f` 这类区间，也会把"引用整条"（如 §13.1）算成含其子条款。所以 447 这个数不是靠写一个区间刷出来的——本批把 §3.1b/§3.1c/§3.3a–c/§3.6e 都补到了具体函数头上，逐条对得上实现。

### 2.24 第二十二批：段名词汇表收敛到一处

第二十一批留了一条明账："通规内部仍散写段名"——`modes`/`fuel`/`ground_activity`/`ships`/`amphibious` 等模块里各写 `"reaction"` 这类字面量。这一批把它清掉。

**为什么不能直接塞进 `phase_order.gd`**：`phase_order` 引 `reaction_phase`/`exploitation_phase`，那两个又引 `modes`；若 `modes` 再引 `phase_order`，静态 preload 就成环，编译直接炸。所以新增一个叶子模块 `scripts/rules/series/phase_names.gd`：只有八个段名常量与 `ALL`/`all()`/`is_phase_name()`，不引任何东西，谁都能引。

**四个转出点**：`phase_order.gd` 的 `REACTION`/`EXPLOITATION`/`AIRCRAFT_REFIT`/`REINFORCEMENT`/`MOVEMENT`/`SUPPLY`/`COMBAT`/`CLEANUP` 全部改成 `PhaseNames.X`（`PHASES` 数组与 `next_phase` 等行为一字未变）；`reaction_phase.PHASE`、`exploitation_phase.PHASE` 同理。改完之后段名在整个工程里只有 `phase_names.gd` 一份字面量。

**20 个消费点改用常量**：`modes`、`fuel`、`ground_activity`、`engineering`、`fortification`、`fire_timing`（表键）、`transport_points`、`rail_transport`、`breakdown`、`air_transport`，以及 `naval/` 下的 `amphibious`、`beach_assault`、`ports`、`sealift`、`ships`、`landing_craft`；`air_mission` 的行动→窗口表与 `air_interception` 的返回值也一并改。字符串值完全相同，判定行为不变——这点由回归兜住。

**没有动的两处，理由是语义不是段名**：

- `modes.gd` 里的 `"combat"`/`"exploit"` 大半是**单位模式与标记**（`face`、`marker`、`exploit`），不是阶段；`zoc`、`stacking`、`step_loss`、`hq`、`replacement` 的 `"reserve"`/`"strategy"` 同理。这些行没有出现 `phase` 变量，改常量反而会假装它们在判阶段。
- `exploitation_phase.EXPLOITATION_WINDOWS` 的 `movement`/`overrun`/`barrage`/`combat` 是**进击段内的四个环节**，与八阶段词汇同名不同义，保持原样。

**踩到的两个坑**：一是批量替换按"行里出现 `phase` 一词"筛，`unit_model.gd` 的 `"turn-phase"` 标记名被误判（`-` 不是单词边界），把 `"supply"` 换成了常量——回滚该文件并把筛选条件收紧到"整词 `phase` 或 `"phase"` 键"；二是文件从 CRLF 转 LF 后 `~No newline at end of file` 一并被吃掉，写完统一补行尾。

**数字**：`RULES` 仍 55（词汇表不进 `RULES`）；条款覆盖仍 447/451（无新增条款，`phase_names` 标 §2.2/§7.0）；回归 8053 → **8077/8077**（`series_phase_names_cases.gd` 24 条：八名与顺序、四个转出点同源、轰炸来源表、以及改用常量后的 `can_move` 行为）；`duplicate-scan` 仍 2 处；门禁三道全过（表归属仍是"三张表只在通规集内"）。

### 2.25 第二十三批：战斗结算的只读摊开（专规集起步）

前二十二批都在通规层。这一批第一次把刀伸进作品层，但只做**只读复核**，不动结算结果、不写状态、不消耗随机数。

**先上收一段口径**：`roll_combat` 里"比值怎么取整、落在哪一列"原来是内联代码。抽成 `combat_outcome.odds_value(attack, defend)` 与 `combat_outcome.column_index(table, terrain, attack, defend)` 后，`roll_combat` 改为调用它们，行为一字未变（`2.5:2 → 1:1`、`5:2 → 3:1`、`2:5 → 1:3` 三条口径由新用例钉住）。理由很实际：作品层要复核取列，就得有个不重复的口径可用。

**L2 做了什么**：`works/third-winter/rules/combat.gd` 里把"双方强度 + 行动值差"从 `choose_terrain` 抽成 `_strengths`（原来这 18 行直接内联在窗口函数里），`choose_terrain` 改成取它的返回值，判定顺序不变。新增 `audit_derivation(state, data, action, table)`：

- 输入只有盘面、作品数据包、守方那次地形选择（含各原点进攻地形）与 CRT 表；
- 强度按当前盘面重算，骰点/列/行/结果码取 `state.combat.roll` 的存量；
- 产出 `Derivation.combat(...)` 的步骤数组（骰点→修正→合计→查表→结果），再过一遍 `Derivation.validate`；
- 额外给三项独立核对：`oddsOk`（用重算强度取列，是否等于掷骰时记下的 `initialColumn`）、`rowOk`（`diceRows` 对"掷骰行值"的匹配是否等于记下的 `row`）、结果码是否与掷骰记录一致。

**为什么它有意义而不是自证**：`oddsOk` 验的是"审计重算的强度与掷骰当刻用的强度一致"——这是盘面重算路径容易漂的地方（DG、围工事抗坦、内部库存补给都要重放一遍）；`rowOk` 验的是行值→行号的取表口径；两项都不是把同一个数抄两遍。

**接进用例**：`combat_cases.gd` 的 `_run_scenario` 在"守方选地形"之后追加四条断言（步骤形状、初始列、行、结果码），六个 08 夹具场景各四条，共 24 条全过。

**踩坑**：`_dice_total` 与 `derivation.gd` 的同名私有函数被 duplicate-scan 抓成第三处重复，于是把 `derivation` 的那个转成公开 `dice_total`（摊开与外部复核共用），L2 删掉自己那份，重复回落到原来的 2 处。另有一次 `_odds_index` 自己写了个"取第一个不小于比值的列"，方向反了（实际口径是取最后一个 `a/b ≤ 比值`），六个场景全红——正好说明这项核对有用。

**数字**：回归 8077 → **8120/8120**（组合 24 条 + `series_combat_odds_cases.gd` 19 条）；`RULES` 仍 55；条款覆盖仍 447/451；`duplicate-scan` 2 处；门禁三道全过，层界仍是"L1 不引 L2/L3"。

**顺带核到的一条事实**：印刷 CRT 的 `Open` 列是 `1:5 1:4 1:3 1:2 1:1 2:1 3:1 4:1 5:1 7:1 9:1 11:1 13:1`，没有半档列，所以"四舍五入取整后必然落到某个印刷列"，不存在取不到列的情况。

旧仓的依赖方向（`check-boundaries.mjs` 实际执行的规则）：共享包不依赖作品；`ttw`、`import` 不依赖 `match`/`view`；`match` 不依赖 `view`；`works/<work>/rules` 只能依赖 `scripts/rules/series`、`scripts/core`、`scripts/data`；专规不得依赖剧本，剧本之间互不依赖。2026-12-01 实跑 `node check-boundaries.mjs` → `Source boundaries passed.`

**盲区**：`scripts/session`、`scripts/view`、`scripts/menu.gd`、`godot/tests` 不在任何检查里，因此 `local_session.gd` 可以合法 preload 任意剧本脚本——8 路分派正是靠这个盲区存在。

### 2.26 第二十四批：损耗、天气、奇袭三支结算摊开（并按规则书回改条款号）

第二十三批只摊开了战斗。结算摊开要成套才成立——同样"骰点→修正→合计→查表→结果"的还有三支：断补损耗（§12.8b）、天气（§17.0）、奇袭（§9.8）。这一批把三支补上，同时按 OCS v4.3 原文把上一批留下的条款号错误清掉。

**形态照斯摩棱斯克的做法，条款号不照它的注释**。参考仓 `src/engine/derivation-builders.ts` 有七个构造器，本工程只取其中三个能对上的：`attrition`、`weather`、`surprise`。另两个明确不搬——`flak`（14.4e 防空 DRM 逐项）本工程未实现（这边的 §14.4f 是任务损失表，走 `air.flak_loss_candidates`），`initiative` 在 TTW 是专规 1d6 对掷（`round.gd` 的 `roll-initiative`），与 OCS 2.3 的双方 2d6 不是一回事。斯摩棱斯克那七份构造器的注释条款号多处串号（奇袭标 9.8 却把横移标 9.1g、`flak` 混用 14.4e/15.0b-B/15.2F），所以只学形态与纪律：**不重查表、只摆已算出的数，每个修正项带值、来源、规则号**。

**新增三个构造器**（`scripts/rules/series/derivation.gd`）：

- `attrition({steps, rating, dice, loss})`：骰点 → 堆叠步数修正 → 修正后骰值 → 取列（格内最高 AR）→ 查损耗表 → 损失点数。
- `weather({date, prescribed, groundDie, flightDice, ground, air})`：剧本指定值时走"指定/指定"两条事实，否则走"日期行 → 地面 1d6 → 飞行 2d6 → 两张表 → 两条结果"。地面与飞行结果各配一个中文标签辅助。
- `surprise({surpriseDice, ratingDifference, hedgehog, overrun, shift, band})`：奇袭 2d6 → 行动值差 → 工事（任意等级 −1）→ 修正后合计 → 阈值（正规 5/10，突袭 6/9）→ 横移 1d6（有横移才列）→ 判定。

**顺势清掉三处条款号错误**（这是按规则书原文回改，不是重排）：

1. `combat()` 与 `surprise()` 原来把"奇袭 2d6""奇袭掷骰修正后"标成 `§9.7`。规则书 `9.7 确定攻防比` 只管攻防比，奇袭掷骰、工事 −1、横移 1d6 全在 `9.8 奇袭`；已改为 `§9.8`。`combat_outcome.surprise_band` 的头注释同样从"§9.7/§9.8"收成 `§9.8`。
2. `combat()` 的环形工事原来只有一条 `-hedgehog` 修正项、挂在 `§16.0d`，摆在奇袭小计之前。规则书 `9.9` 的"重要提示"写得很死：**奇袭掷骰的工事修正是恒 −1，战斗掷骰才减完整等级**。所以拆成两条：`环形工事（奇袭）§9.8 −1` 与 `环形工事（战斗）§9.9 −hedgehog`。原来的写法在 1 级工事上看不出问题，2 级以上摊开就是错的（奇袭小计按 −1 算、却列着 −2 的修正项，自相矛盾）。
3. `attrition()` 的 "+3" 原来标 `§12.8b`。`12.8b` 正文只说"掷两枚骰、用断补单位中最高 AR 取列、数格内断补军力数量、表给总损失点数、拥有者自选承受者"，**没有 +3 这句话**；+3 出自印刷损耗表（Charts p.2）的步数列档位。现在来源写成"损耗表步数列：堆叠 N 步，达/未达 +3 档"，规则号保留 `§12.8b`（表本身是该条的检索对象），"损失点数"的结果项也从误标的 `§12.8c` 改回 `§12.8b`（`12.8c` 讲的是 DG 不修正 AR）。

**用例**：新建 `tests/cases/series_derivation_builders_cases.gd`，五组。形状组钉住三支各自的步骤与标签；两组等价性横扫——损耗 `6 个 AR × 7 种步数 × 4 种骰面 = 168` 组对 `attrition.loss`，奇袭 `2 种攻击类型 × 4 种工事 × 5 种骰面 × 3 个行动值差 = 120` 组对 `combat_outcome.surprise_band`，**只比对构造器摆出来的合计/判定与真函数算出的值，不重算表**。原有 `series_derivation_cases.gd` 里那条"有工事就减等级"的断言按规则书改成分档断言（奇袭 −1、战斗 −2、奇袭小计只扣 1）。

**踩坑**：`dice()` 构造器只存 `rolls` 数组、没有 `value` 字段，第一版断言写了 `int(s.value)` 直接红了一条；改成 `s.rolls == [4]`。

**数字**：回归 8120 → **8137/8137**；`RULES` 仍 55、`CLAUSES` 33；条款覆盖仍 447/451（三支原本就有引用，这一批是补摊开、不是补引用）；`duplicate-scan` 仍 2 处；三道门禁全过。

### 2.27 第二十五批：专规集体检——撤退判定接线，并给"判据有没有人用"造了个工具

通规集收口之后转专规集。专规集的毛病不会是"缺条款"，而是**两套口径并存**：L1 写好了判据、L2 却自己又算一遍，编译和回归都不会报，重复扫描也抓不到（它比的是函数体，而 L2 往往只是三五行内联判断）。所以先造一把量尺，再照量尺改。

**新工具 `tools/delegation-audit.ps1`**：扫 `scripts/rules/series` 里所有公开 `static func`（下划线开头视为内部辅助），统计它在 `scripts/` 与 `works/`（排除定义文件自身）里被调用几次，`tests/` 的引用只作旁证。三类结论——生产路径有引用（已接通）、只有测试（口径摆着但运行时没人用）、测试也没有（连口径都还没钉）。`-Write` 落 `docs/delegation-audit.md`，`-MissingOnly` 只列零引用。

**审计结果（603 个判据）**：生产路径有引用 **205**，零引用 **398**，其中仅测试 376、**测试也没有 22**。这 398 条不是"多余代码"，恰恰是专规集接下来要一条条接上的工单；但顺序要按"哪块有真实盘面路径"排，不能按文件字母排。

22 条连测试都没有的（先当缺陷看，不当待办看）：`barrage.single_kind`、`board.air_bases`、`board.dump_at`、`combat_steps.is_step`、`consolidation.aircraft_group_key`、`fog_of_war.is_hq_like`、`fuel.is_headquarter`、`ground_terrain.most_expensive`、`ground_terrain.select_cost`、`modes.active_marker`、`modes.can_convert_gauge`、`modes.can_flip_orientation`、`modes.flip_orientation`、`modes.marker_effects`、`modes.mode_unit_class`、`rail_transport.capacity_factor`、`special_combat.enemy_of`、`special_combat.same_hex`、`trace_path.bounded_reach`、`trace_path.incoming_coverage`、`trace_path.trace_reach`、`unit_model.printed_re`。

**这一批先改撤退**（`retreat` 是 L2 里"通用判定最该只剩委托"的一个，487 行里状态机与作品差异之外还夹着三处自己算）：

1. `_validate_route` 的终点距离原来走 `ReinforcementBoard.hex_distance(origin, endpoint) != distance`，改成 `SeriesRetreat.end_distance_ok(...)`（§9.12 的"终点直线距离恰等于撤退格数"，顺手带上 `distance <= 0` 不成立的守卫）。
2. `_validate_truck` 的"编内卡车不能脱离战斗单位单独撤退"原来是内联的 `has_truck and not has_combat`，这句判据 L1 里没有，于是**补进 L1** `SeriesRetreat.truck_alone_illegal(has_organic_truck, has_combat_unit)`（§9.12d），L2 改为委托。
3. `_retreat_step` 的 `entered_zoc = raw_zoc.has(to) and combat_present` 改成 `SeriesRetreat.ezoc_takes_dg(raw_zoc.has(to), combat_present)`（§9.12e）。三处行为等价，改的是"口径只有一个出处"。

改完撤退模块的委托点是 6 处：`end_distance_ok`、`truck_alone_illegal`、`entry_blocked`、`ezoc_takes_dg`、`hex_takes_dg`、`ezoc_stack_loses_step`。剩下 10 条 L1 撤退判据（`full_retreat_distance`、`path_ends_at_distance`、`dg_on_step`、`may_switch_to_move_before_retreat`、`destroyed_if_immobile`、`may_split_retreat`、`may_follow`、`crossing_destroys`、`may_advance`、`advance_required`）生产路径仍零引用——不是漏了，是这些位置 L2 目前用别的形态在做（如 `_retreat_mode_result` 直接投影移动面、`combat_result.advance` 直接用"步进到 advance"控制），要么下批接上、要么在文档里标成"未接线"。

**一条没敢动的**：§9.12g 战后推进的补给门槛（`may_advance`）在 `combat_result.advance()` 里没有对应校验，因为攻方战斗补给在 `combat.declare` 时就已 `CombatSupply.attack_with_supply` 付过，"花过补给"在现有流程里近乎恒真；而"零战斗值单位也能推进"这类边角没有夹具覆盖。接它需要先有"未付补给仍参战"的夹具，硬接会造出假绿。记在这里，不假装做完。

**数字**：回归 8137 → **8142/8142**（撤退补 4 条卡车判据用例；外加 1 条距离守卫命中的旧用例）；`RULES` 55、`CLAUSES` 33；条款 447/451；重复扫描 2 处；三道门禁全过。

### 2.28 第二十六批：专攻剧本 01——撤退判定归通规，并列出 01 的功能缺口

转 01 之后的第一个判断不是"缺哪个功能"，而是"哪块已经实现了两遍"。01 的撤退窗口早在 `campaign_combat.gd` 里自成一套（`_retreat_step_effects`、`_retreat_hex_ok`、`_retreat_path`、`_execute_retreat`），比通规 §9.12 那套和 08 那套都早；三套并存的情况下谁也不敢改。这一批只做一件事：**把 01 的判定接回通规，状态机留在原地**。

**改了什么**（`works/third-winter/rules/campaign_combat.gd`）：

1. 预载 `SeriesRetreat`，文件头的旧口径"撤退窗口尚未迁移"改成实际状态（撤退窗口已接、判定走 §9.12、本文件只留盘面事实与落位顺序）。
2. `_retreat_hex_ok` 原来自己遍历单位判"格内有敌方战斗单位"，改为只收集事实、判定交给 `SeriesRetreat.entry_blocked`（§9.12f）。
3. `_retreat_step_effects` 的 `entered_zoc` 与 `disorganize` 两句改为 `SeriesRetreat.ezoc_takes_dg` 与 `SeriesRetreat.hex_takes_dg`（§9.12a/§9.12e），"第二步"按 `step_index = 1` 传进去，正好对上通规那条 `dg_on_step`。损失候选人列表仍在本文件算（那是盘面事实：哪些是战斗单位、哪些已 DG）。

**为什么不把 01 的整个撤退状态机换成 08 那套**：08 的 `retreat.gd`（专规层）带着 08 的进度字典形状与待决窗口（夺取位移、残部落点），01 这边有自己的一串作品规则——伏尔加级河岸的撤退资格（`CampaignVolga.retreat_eligible`）、舟桥被逼撤退即移除渡口（1.5a）、战略单位被迫撤入原始 ZOC 整枚消灭（§5.8a）、要塞城市撤退范围限制。硬换会把四件事一起搬进专规层，反而是新的耦合。现在的切法是：**判定（§9.12 的"能不能、掉不掉、一步还是两步"）只有一个出处，编排与作品规则各留原地**。

**护栏**：新建 `tests/cases/dnieper_retreat_delegation_cases.gd`，8 组"ZOC × 第二步 × 堆内有无战斗单位"事实下比对 `_retreat_step_effects` 与 `ezoc_takes_dg`/`hex_takes_dg` 的结论，外加 4 条 `_retreat_hex_ok`（敌方战斗/敌方非战斗/本方/空格）。回归 8142 → **8150/8150**。

**01 的功能缺口清点**（扫 `dnieper_*` 的拒绝分支得到，按影响面排）：

1. ~~**反应阶段的飞机/舰船轰炸未接**~~ —— **§2.32 复核后作废**：当年是照着 `campaign_reaction.gd` 的旧头注释抄的缺口，实际早已接在 `campaign_combat` 上并有正向用例；只补了越权断言与注释。
2. **铁路装运的登车/卸货/货载结算未迁移**（`campaign_rail_transport.gd` 只有 51 行，头注释写明"仍属 campaign-rail-transport，尚未迁移"）；通规 `rail_transport` 有 5 条判据零生产引用，其中 `capacity_factor` 连测试都没有。
3. **补员的特殊类别未支持**（`campaign_rebuild.gd:212` `campaign_special_unsupported`）。
4. **KG 无数据**（`campaign_kampfgruppe.gd` 头注释：缺 KG 标记身份/所属单位/"3 RE+1 连"的连级标识，界面不给入口）——这是数据缺口，不是代码缺口，得从剧本书补标记定义。
5. 战斗选项（o）一律按额外步损（`campaign_combat` 口径）：规则书 9.10 的 o 是"按选项表逐项吃"，现在折成步损等价，边角（如"o1 换一步但可保留 AR"）没区分。

下一批就按这个顺序动，先做 1（反应阶段轰炸）——它是 01 唯一还完全空着的阶段动作，且 L1 判据已经现成。

### 2.29 第二十七批：拆 campaign（第 1 步），并给剧本 01 立专规清单

按规范里的迁移顺序，第 1 步是把"01 的实现住在专规层"这件事先拆开。`campaign.gd` 原本 342 行，混着三样东西：① 01 的初设记录装配（哪方、日期、战役层 VP/补员池/方面军）；② 命令分发顺序（跨阶段动作先接管、再按 `cursor.phase` 路由）；③ 换哪本剧本都一样通用机械（提交收口、飞机整备关闭、增援开局关闭、预回合天气/事件、首回合跳表）。

只把 ③ 上收，落成 `works/third-winter/rules/campaign_turn_engine.gd`（228 行）。它不认识任何剧本号、阶段名或胜利条件，靠调用方注入 hooks 才能干活：

- `hooks.apply`：剧本自己的动作表；
- `hooks.victory.{score, sudden_death, finish}`：胜负怎么判、收局怎么写；
- `hooks.on_end_game`：天气致终局时剧本自己怎么收场。

搬过去的是 `submit`（收口 + 突判胜负）、`after_event_cursor`、`complete_refit`（回填回调由剧本给）、`close_reinforcement_opening`、`weather_step`、`event_step`、`roll_check`、`first_turn_skip`、`skip_first_turn_tables`。留下的仍然是剧本自己的东西：`create_record`（含 VP/补员池/方面军装配）、`_apply` 的分发顺序（TTW 2.4a 要塞、8.0 突袭、2.4e KG 在阶段路由前接管；渡口操作走移动模块；移动段的炮兵段再分到战斗模块）。`campaign.gd` 从 342 行降到 198 行，对外 API 一条没变——`create_record`/`submit`/`apply`/`first_turn_skip` 与 `SKIP_*` 常量都原样保留，所以 88 处 `submit`、30 处 `create_record` 的调用点一个没动。

**护栏**：新建 `tests/cases/campaign_engine_cases.gd`，喂引擎一个"假剧本"（桩 apply 只打标记、桩胜利判定固定归 axis），验证五件事：提交链路能跑通且突判胜负即收局、apply 失败时不许问胜负、没有胜利判定就不收局、`after_event_cursor` 在第 1/第 2 回合的分岔、整备与增援开局的错误码与回填回调、跳表动作与剧本壳 `first_turn_skip` 结论一致并记账带上出处。最后一条是架构护栏：引擎源码里不许出现 `dnepr`/`Dnieper` 字样，否则它就不是共用层。

**剧本 01 的专规清单**（`works/third-winter/scenarios/01-dnepr-battles/rules.gd`，补上 R3b 缺的那件）：只声明"本剧本独有的条款 + 实现落点"，共九条——1.4b/1.8 天气表、1.4c 桥与封冻撤退、1.5a 舟桥被逼撤退、2.4a 要塞宣布、2.4e KG 反应、S02 p.11 首回合跳表、8.1e 突袭不给进击、5.0 战役 VP。每条带 `probe`（源码里必须出现的字面），用例 `scenario_01_rules_cases.gd` 逐条核对"模块存在 + 源码里真有这个出处"，挡"清单写了、代码里没有"。

**门禁也补了一处自欺**：`tools/check-scenarios.ps1` 原来只过滤豁免、不报过期，一条修好的违规会永远躺在 `docs/gate-whitelist.txt` 里挡住后续同类问题。现在未命中的豁免直接算违规（"豁免过期，请删除"），表头注释统一加 `#`（原来续行没加，被当成豁免行匹配）。01 那条 `R3b 缺 rules 模块` 豁免随本次删掉。

校验：回归 8150 → **8210/8210**；`check-layers -Quiet` 三道、`check-scenarios`、`check-judgements`（398 条仍在白名单）、`duplicate-scan`（2 处）全绿。提交 `807bf11`（01 清单+用例）、`8d07b0c`（门禁）、`cdc7a53`（第 1 步拆分）。

下一步回到 §2.28 缺口清单的第 1 项（反应阶段的飞机/舰船轰炸），它正好是检验这套分层的第一个探针：L1 判据现成、01 缺分派，而分派现在可以按"剧本动作表"的形式放进 01 自己的层里。

### 2.30 第二十八批：剧本到底算不算"一层"——用可达性数据回答

问题：是不是只要通规 + 专规两层，剧本不必单独一层。

先造了个测量工具 `tools/scenario-reachability.ps1`：从每本剧本目录下的 `.gd` 出发，沿 `preload` 边做传递闭包，统计作品层每个模块被哪几本剧本触达。结果（`third-winter/rules` 83 个模块）：

- 被 **两本以上**剧本触达：**48**；
- 只被 **一本**触达：**32**；
- 剧本入口一个都没到：**3**。

再看这 32 个"单本专用"落在谁头上：**全部是 08**（`phase_flow`、`round`、`supply_phase`、`air_operations`、`ground_move`、`combat`、`barrage`、`kessel`…）。也就是说它们不是"08 的私货"，而是 **08 那一套标准 OCS 相位机**——只是 01 与 09 走的是另一套战役回合机，所以它们看起来只服务一本剧本。

反过来最刺眼的一条：**01 的 29 个 `dnieper_*` 模块，没有一个是"只有 01 用"**。09 的 `kirovograd_turn.gd` 直接 preload 了 `campaign_movement`/`campaign_supply`/`campaign_fuel`/`campaign_supply_stage`，再往下把 `campaign_volga`/`campaign_victory`/`campaign_fortress` 一起拖进闭包。文件名里的剧本标识是假的。

一个必须写明的口径偏差：02/04/05/06/07 的"共用"来自它们**转发 01 的引擎**（`submit` 一行转发），不是自己独立用到；真正独立于 01 的第二证据只有 08 与 09。所以"48 共用"应读成"48 个能跨越剧本边界复用"，其中 08/09 是实测、02–07 是经由 01。

**结论一：承载规则确实只需要两层。** 通规（L1）与作品（L2）是判据与状态机的两个归宿，剧本里没有一条"换剧本才成立"的判据。现在被称为第三层的东西，装的是三样非规则内容：数据包（`scenario.json`、opening 盘面）、声明（启用哪些条款、跳过哪几张表、胜利阈值）与**装配**（这本剧本选哪套引擎、动作表怎么排）。

**结论二：但不能因此取消剧本目录。** 装配是真的有差异而且很大：08 的 `scorpion_match.gd` 316 行、09 的 `kirovograd_turn.gd` 359 行、01 的 `campaign.gd` 198 行，各自是一部"这本剧本怎么跑回合"的编排。取消目录 = 这些编排全部回作品层，于是作品层同时躺着两套引擎（战役回合机与标准相位机）和它们的混装，正是要躲的坑。

**结论三：所以要么承认是三层（第三层叫实例层，不承载判据），要么承认是两层 + 一个装配目录。两种说法在文件系统上是同一件事**，差别只在门禁口径：前者要求"剧本层不许写判据"（难自动判定），后者要求"作品层不许出现剧本标识"（已经能判，就是现在的 R2）。

**据此建议的收敛动作**（按代价从低到高）：

1. 把第三层改称**实例层**：文档与门禁口径统一为"数据 + 声明 + 装配"，不再叫"剧本规则层"。规范里 R3 由"三件齐"升级为"三件各司其职"（json 只有数据、rules.gd 只有声明、`*_match|*_turn` 只有编排）。
2. **去掉作品层的剧本前缀**：`dnieper_*` → 去掉 `dnieper_`（`campaign_` 或按内容命名）。29 个文件、约 100 处引用，纯机械改名，改完靠回归 8210 + 四道门禁兜底。
3. 把 01 的编排从 `rules/` 移到 `scenarios/01-dnepr-battles/`，与 08/09 同构——这正是规范第 2 步要干的事，改名后天然完成一半。
4. 两套引擎的事单独记一笔：`phase_flow`/`round`/`supply_phase` 那套是**通规相位机**，迟早该上收 L1；`campaign` 那套是**战役级回合机**，属作品层。两者并存不是错，错在没人说明谁是谁。

### 2.31 第二十九批：母版纪律门禁（B0）

下一步计划的第一批不是功能，是规矩。做"01 改出其余剧本"时最省事的堕落方式是往共用层塞一个具体日期、一个年份、一个剧本号，再补个 `if`——那就是《斯摩棱斯克》那版毛病的平移。所以先立 `tools/check-master-discipline.ps1`（R7）。

拦两类会驱动逻辑的字面，注释里的规则书条款号不拦（剥掉 `#` 之后再看）：

- **R7a 具体日期**：`19xx-xx-xx` 与 `19xx 年 x 月 x 日`；
- **R7b 剧本号**：从各作品 `registry.json` 读 `scenarioId`（不把剧本号写进脚本，否则脚本自己就是脏数据）。

扫描面是两层承载规则的地方：`scripts/rules/series`（L1）与 `works/**`（L2，跳过 `scenarios/`）。首跑 12 条，分布很集中：`campaign_supply_phase.gd` 4 条日期（补给表的期段边界）、`campaign_victory.gd` 2 条（VP 时限）、`campaign.gd` 1 条日期 + 1 条剧本号（`DATE` 与 `DNEPR` 常量）、`scenario_judges.gd` 3 条剧本号、`runtime/campaign_scenario.gd` 1 条默认剧本号。

这 12 条**恰好就是 B6 要搬进数据包的那批**，所以没有就地改写，登记进 `docs/r7-whitelist.txt`（12 条，只能减不能增，过期即报错）。验证过门禁真能拦新债：临时塞一行 `const X := "1944-03-01"` 进作品层，立刻报 `R7a 具体日期「1944-03-01」…`。

下一步进 B1（反应阶段的飞机/舰船轰炸）。
### 2.32 第三十批：B1 反应阶段轰炸——查下去是"陈旧注释"，不是缺口

按计划补"01 反应阶段的飞机/舰船轰炸"，第一件事是回规则书核对这块到底允不允许，而不是照着缺口清单写代码。规则书原文：

- **§7.0** 反应阶段是非阶段玩家用"移动、突袭和轰炸"打乱计划的机会（该阶段没有战斗环节）；
- **§7.0a** 此阶段唯一能行动的地面单位是释放的预备（5.7b），"从预备中释放的火炮可在该阶段中的轰炸环节进行轰炸"；
- **§7.0b** 反应阶段里轰炸与突袭"照常结算"；
- **§7.0c** 非阶段玩家的舰船和**激活的**飞机均可在此阶段使用。

然后去代码里查，结论是**这块早就通了**：`campaign_combat._declare_air_barrage` 要的就是 `BARRAGE_PHASES = ["reaction","combat","exploitation"]`、`acting_side(cursor) == actor`（反应阶段 `acting_side` 返回非阶段方）、`lateTurnSegment == "shooting"`、飞机 `active == true`、单次最多四架、结算后转 Inactive；火炮侧还有 `barrage_reserve`（有 `reserve` 标记）与 `barrage_reaction`（反应阶段要求 `released`）两道守卫。`tests/cases/dnieper_air_barrage_cases.gd` 的 `_check_real` 本来就把 `reaction` 与 `exploitation` 两个阶段从菜单到 `submit` 走了一遍。

所以缺口清单第 1 项是我抄旧注释抄出来的假缺口——`campaign_reaction.gd` 的文件头还写着"飞机/舰船轰炸尚未迁移"，而下面两行的 `apply` 早就把三种轰炸动作转给 `campaign_combat` 了。

**这一批实际改了三件小事：**

1. **分派层的门挪走**。`campaign_reaction.apply` 原先写的是"只有 `lateTurnSegment == shooting` 才转给轰炸模块"，于是在反应移动段尝试轰炸会报 `campaign_action_unavailable`（"这项反应阶段操作尚未迁移"）——把一个"还没到射击段"报成"没实现"。改成无条件过桥，射击段的门留给轰炸模块自己（`barrage_segment`）。这属于**错误码说谎**，比缺功能更麻烦。
2. **补越权断言**（`tests/cases/dnieper_reaction_barrage_cases.gd`）：阶段方不能借反应阶段用自己的飞机轰炸（`barrage_phase`）、未激活飞机不能用（`barrage_aircraft`）、有 `reserve` 标记的火炮不能炮击（`barrage_reserve`）、仅擦掉 `reserve` 但没置 `released` 也不行（`barrage_reaction`）、释放后的火炮在移动段仍报 `barrage_segment`、越过两道门之后下一关才落在补给费（`barrage_supply`）。另附一条"01 盘面无舰船"，把 §7.0c 的舰炮分支记成**数据缺口**而不是代码缺口。
3. **改掉说谎的文件头**：`campaign_reaction.gd` 头注释改写为实际状态（轰炸由 `campaign_combat` 结算、射击段与资格审查都在那边）。

回归 8210 → **8218/8218**；四道门禁（层界/剧本数据包/判据接线/母版纪律）与重复扫描全绿。缺口清单第 1 项就此作废，下一批直接进 B2 铁路装运——那一项是实测过的真缺口（`campaign_rail_transport.gd` 只有 51 行壳，`rail_transport` 5 条判据零生产引用）。
## 3. 通规契约

`godot/scripts/rules/series/ruleset.gd`：

- `VERSION = "4.3"`、`IMPLEMENTATION_VERSION = 1`，`DATA_KEY = "_activeSeriesRules"`。
- `RULES` 表把能力点映射到具体脚本，共 41 条，并登记 `source`（印刷条款）与 `window`（生效窗口）。准入口径 2026-12-01 起是"实现落在 `scripts/rules/series`"（TS 退役后不再要求两侧镜像）。
- `resolve(version, options, required)`：版本不符、选项未登记、选项值非布尔、选项"尚未接通"、必需规则点不存在，全部直接失败并在消息里带作品/剧本标签。
- 剧本通过 `scenario.json` 的 `requiredSeriesRules` 声明依赖（04 现为 `ground.terrain-cost`、`ground.modes`、`ground.stacking`、`supply.trace`、`supply.attrition`）。
- 解析结果只读（`make_read_only`），`selection()` 参与续档校验——存档与当前通规版本/实现版本/选项不一致时拒绝续档。
- `CLAUSES` 是条款窗口登记表（33 条，含 `combat`、`airdrop` 这类 L1 还没有独立实现的整段机制），供作品层与用例追溯，不参与结算。

## 4. 主链：从菜单到一步命令

```
menu.tscn
  → scripts/menu.gd:_enter_scenario()          设置 OCS_NATIVE_DATA / OCS_NATIVE_SAVE（9 路硬编码）
  → change_scene("res://main-native.tscn")
  → scripts/session/native_bridge.gd:_boot(path)
  → LocalSession.resume(saved, …) 或 LocalSession.open(parsed, seed)
      → _assemble_series(data)                SeriesRules.resolve 装配通规
      → 剧本 opening.create_record(facts, seed, data)
          → works/third-winter/runtime/campaign_scenario.gd:9   （01–07 统一入口）
          → works/third-winter/rules/campaign.gd:35 create_record
      → CommandLog.create_record(state)       {state, revision:0, receipts:[]}
  → session.dispatch({kind:"command", seat, action})
      → _run([action])                        按 scenarioId 8 路分派（local_session.gd:446）
      → *_match.submit / CampaignScenario.submit
      → campaign.gd:94 submit
          → CommandLog.accept_command         id 去重 → expectedRevision → duplicate(true) 出草稿
          → campaign.gd:106 apply    阶段路由
      → 成功才 revision+1 并追加回执
  → _render() → project(viewer)               按观察方投影到视图
```

`apply()` 的分派顺序（`campaign.gd:106-164`）：

1. 前置接管（与阶段无关）：前沿炮击 `FrontBarrage`、首回合跳表、要塞宣布 `CampaignFortress`、突袭 `CampaignOverrun`、KG `CampaignKampfgruppe`、渡口 `CampaignVolga`。
2. 按 `cursor.phase` 路由：`setup` → `aircraft-refit` → `reinforcement` → `movement`（含炮击段 → `CampaignCombat`）→ `supply` → `reaction` → `combat`/`exploitation`/`cleanup` → `pre-turn`（天气、随机事件、先手）。
3. 未识别动作统一 `campaign_action_unavailable`。

## 5. 三套运行时

| 运行时 | 覆盖 | 入口 | 阶段覆盖 |
| --- | --- | --- | --- |
| 通用战役 | 01–07 | `campaign_scenario.gd` → `campaign.gd` | 初设到清理完整；剧本差异靠数据 |
| 09 基洛沃格勒 | 09 | `kirovograd_turn.gd` | `aircraft-refit`、`reinforcement`（含到达落位）、`movement`、`supply`；补给收口后进 `reaction` 即 `unsupported_action` |
| 08 瓶中之蝎 | 08 | `scorpion_match.gd` + `native_bridge.gd` | 独立小图全流程，另有 `engine_bridge.gd` 的 Node 对照路径 |

视图同样是三套：`dnieper_view.gd`（27KB，覆盖 01–07）、`kirovograd_view.gd`、`scorpion_view.gd`（142KB）。

## 6. 关键约束（现有实现）

1. **单一状态写入口**：`CommandLog.accept_command` 是唯一把草稿变成新 `record` 的地方；规则模块只接收并返回 `state`，不直接持有记录。
2. **拒绝不改局面**：校验失败在 `apply` 之前返回；`apply` 收到的也是 `state.duplicate(true)`，失败即丢弃。同 `id` 重试返回 `duplicate=true` 的旧回执，不重放。
3. **随机可复现**：`rng.gd` 的 `drawCount` 随命令递增，`record.rng` 存档后可回放；同一次检定连续掷骰合并成一条 `preTurnRolls`。
4. **观察方投影**：`project(viewer)` 负责裁剪对方盒区与隐藏信息；`_actor()` 在反应阶段切到非行动方（OCS 2.2），阶段末吸收窗口（20.0d）把席位交给窗口方（`breakdownAbsorb.side`，双方义务都进窗时先收口方、清完切另一方）。窗口期按 viewer 做 1v1 隔离：只窗口方的投影带吸收行（`_actions` → `DnieperMenu._breakdown_absorb_rows`）与本方名册，非窗口方 `actions`/`roster` 均为空。
5. **数据边界**：外部 JSON 从 `unknown` 进入导入层，形状/唯一性/引用校验后才归一；印刷格号与运行时键分开（`S5.16`→`s5.16`、`D14.03`→`D14.3`）。

## 7. 已知结构性问题

| # | 问题 | 证据 | 影响 |
| --- | --- | --- | --- |
| 1 | 剧本常量三处同值 | `04/opening.gd` 的 date/first/turns 与 `fire_brigade_rules.gd` 常量重复，`scenario.json` 无 `rules` 块 | 改一个忘两个就是静默漂移 |
| 2 | 入口枚举三处重复 | `menu.gd` 的 `SCENARIOS`/`SAVE_SCENARIOS`/9 路 `elif`、`native_bridge.gd` 9 个存档常量、`local_session.gd` 8 路分派 | 加剧本要改 4 个文件 |
| 3 | `*_rules.gd` 是测试夹具冒充源码 | 5 个 `preload` 全在 `tests/cases/scenario_0X_work_cases.gd` | 运行时与测试真源分裂 |
| 4 | 装配层按剧本分裂 | 8 支 `godot-*-opening-data.mjs`，各自 15–31KB | 学剧本 10 的成本在装配器 |
| 5 | 边界门禁不覆盖会话/视图 | `check-boundaries.mjs` 的遍历范围 | 层级约束对入口层失效 |
| 6 | 双实现漂移 | TS `packages/series` 与 GD `scripts/rules/series` 同名机制各自演进，对拍只覆盖核心向量 | 迁移需人工比对 |

## 8. 迁移决策：剥离 TS，改为独立的通规级 Godot 工程

**目标**：`E:\godot\OCS_EASTERN`，GDScript 为唯一实现语言；通规层留在仓根，TTW 的全部内容收进 `works/third-winter/`，以后加作品只需加同级目录。项目自包含（地图、图件、开局包、v4.3 表全部在仓内）。

### 8.1 保留 / 裁掉

| 对象 | 处理 |
| --- | --- |
| `godot/` 全部脚本、场景、`assets/images`、`data/map`、`works/`、`tests/` | 保留，成为新仓根；随后按层重排（见 8.5） |
| `dist/godot/*.json`（26 个，含 8 个开局包与 08 夹具） | → `works/third-winter/data/packs/` |
| `dist/ocs-v43-barrage.json`、`ocs-v43-crt.json`、`ocs-v43-facility.json` | → `data/tables/`；最终采用 `packages/series/data/tables` 版本（多 `seriesVersion`/`rule` 元数据，三张表 matrix 与 `dist` 版逐字符相同） |
| `games/third-winter/scenarios/*/scenario.json`（9 个） | → `works/third-winter/scenarios/`（原测试按 `res://../scenarios/` 读，与 `godot/` 同级） |
| `games/third-winter/src`、`scripts/*.mjs`、`packages/*`、根 `check-boundaries.mjs` | 不迁移，留在旧仓作历史与再导出工具；`dist/` 亦留在旧仓 |
| `bridge/eastern_bridge.mjs`、`engine_bridge.gd`、`main.tscn` | **已退役并删除**（2026-12-01）：grep 确认无测试引用后移除，`menu.gd` 去掉 `_native_enabled()` 回落分支，`bridge.config.json` 只留 `seed`/`native`/`native_data`/`map_root`/`asset_root` |

### 8.2 路径映射

| 旧 | 新 |
| --- | --- |
| `"../../../dist/godot/<file>"`（相对 `res://`） | `"works/third-winter/data/packs/<file>"` |
| `base + "/../../../dist/godot/" + name`（`globalize_path` 拼接） | `base + "/works/third-winter/data/packs/" + name` |
| `base + "/../../../dist/" + file_name`（v4.3 表） | `base + "/scripts/rules/series/data/tables/" + file_name` |
| `root + "../scenarios/%s/scenario.json"`（`globalize_path("res://")`） | `root + "works/third-winter/scenarios/%s/scenario.json"`（清单与剧本脚本同目录） |
| `crt.gd:12`、`barrage.gd:21` 的 `SERIES_TABLE_DIR_REL := "../../../packages/series/data/tables"` | `SERIES_TABLE_DIR_REL := "data/tables"`（通规层留在仓根） |
| `bridge.config.json` 的 `tables` / `native_data` / `map_root` / `asset_root` | 删死键；保留 `native_data: works/third-winter/data/packs/08-opening-data.json`、`map_root: works/third-winter/data/map`、`asset_root: works/third-winter/assets/images` |

### 8.5 通规级重排（迁移后同日执行）

迁移完成后按"通规层 + 作品层"重排，把原本堆在仓根的 TTW 内容收进作品目录：

| 原位置 | 新位置 | 说明 |
| --- | --- | --- |
| `data/packs/`（26 个 JSON） | `works/third-winter/data/packs/` | 开局包与 08 夹具都是 TTW 数据 |
| `data/map/` | `works/third-winter/data/map/` | 地图库与标定按作分开 |
| `assets/`（15.6MB） | `works/third-winter/assets/` | 算子与地图图像 |
| `scenarios/<id>/scenario.json` | `works/third-winter/scenarios/<id>/scenario.json` | 清单与剧本脚本同目录；原 `03-red-thunder` 在作品层没有脚本目录，本次补建 |
| `data/tables/` | 不动 | v4.3 三张表是通规资产 |

同时把工程目录 `E:\godot\ThirdWinter` 改名为 `E:\godot\OCS_EASTERN`，`project.godot` 的 `config/name` 改为 `OCS_EASTERN`、描述改为"通规级 GDScript 引擎（v4.3），TTW 第三冬为 works/third-winter 下的一作"。

批量改写细则：`.gd`/`.ps1`/`.tscn`/`.json` 共 87 个文件的路径字面量（`data/packs/` → `works/third-winter/data/packs/`、`data/map` → 加作品前缀、`res://assets/images` → 加作品前缀、`res://scenarios/` → 加作品前缀、`manifest.gd` 的 `scenarios/%s/scenario.json` 期望路径、`session_integration_cases.gd` 的 `DIST_REL`）。其中 `manifest.gd:63` 是"作品清单里剧本 path 必须等于 `<作品>/scenarios/<id>/scenario.json`"的硬契约，改动它等于改了清单 schema，需与 `registry`/`work.json` 的写入方对齐。

**遗留**：`scripts/session`、`scripts/view`、`menu.gd` 仍属跨层代码却写死 TTW 剧本 id；它们没有随数据下沉，是"再加一作"时的第一道改造点。

### 8.3 门禁变化

- 消失：`npm run check`（边界 + 三个 workspace）、`audit:campaign`、`audit:data`、开局包生成器。
- 保留：Godot 六参数无头回归（`tests/runner.gd`），第 6 个参数仍是 `08-arrivals.json`。
- 新增要求：数据包指纹校验、`scenario_registry` 用例、逐剧本 work 用例继续跑；包更新只能手工替换 + 更新 `scenario.json.data.fingerprint`。

### 8.4 代价与风险

1. 开局包不能再生成，只能沿用 `2026-12-01` 这一版；地图库若改，开局包无法跟着重导（须回旧仓跑 `scripts/godot-*-opening-data.mjs`）。
2. 外部资料根的单位/剧本数据校验（`loadThirdWinterV2Units`）消失，数据错误要到运行时才暴露。
3. 旧仓与新仓会出现同源代码分叉，迁移完成前不要在两边同时改规则。

## 9. 迁移后待办（按优先级）

| # | 事项 | 状态 |
| --- | --- | --- |
| 1 | **registry 收口 + 上移**：`registry.json` 从 `works/third-winter/scenarios/` 提到 `works/third-winter/`（作品级登记属 L2），同时 `menu.gd`、`native_bridge.gd`、`local_session.gd` 三处枚举改为读它，存档名与包路径进 registry 字段 | 未做 |
| 2 | **删 04–07 空壳**：`*_match.gd`、`opening.gd`、`*_rules.gd` 删除；常量迁进 `scenarios/<id>/scenario.json.rules`；work 用例改读 `scenario.json.rules` + 运行期包 | 未做 |
| 3 | **退役 Node 桥**：删 `main.tscn`、`engine_bridge.gd`、`bridge/`，`menu.gd` 去掉 `_native_enabled()` | ✅ 2026-12-01 完成，退役后回归仍 7392/7392 |
| 4 | **09 阶段补齐**：反应 → 战斗 → 进击 → 清理 → 换方，再接逐回合天气与终局 VP | 未做（现状止于 `reaction` 报 `unsupported_action`） |
| 5 | **视图收敛评估**：`dnieper_view` 已覆盖 7 个剧本，评估 09/08 能否并入同一投影契约 | 未做 |
| 6 | **门禁重建**：给 Godot 用例加一键脚本 `run-tests.ps1`，固化六参数顺序 | ✅ 2026-12-01 完成，脚本内置第 6 参数为 `08-arrivals.json` |
| 7 | **README 重写**：原 58KB 描述的是桥接时代，与纯 GDScript 现状不符 | ✅ 2026-12-01 完成，头部改为独立工程说明，历史章节保留并在开头标注不适用 |
| 8 | **`native_bridge.gd:3` 注释**仍引用已删的 `engine_bridge.gd` | 未做（低风险） |
| 9 | **通规对账（L1 vs L2）**：首批 5 个纯静态模块（`breakdown`、`combat_supply`、`ground_activity`、`supply_dumps`、`combat_rolls`）机械上收；第二批做依赖反转（`terrain_cost`、`combat_terrain`、`supply_trace`→`supply_board`、`combat_result`→`combat_outcome`）。剩余大件要等下一步的盘面契约层 | 进行中（两批已入库）；**下一关：通规盘面契约** |
| 10 | **专规瘦身（L2）**：只留 TTW 偏转（冬季、伏尔加河渡、Kessel、铁路轨距、天气、战役流程、08/09 专属），`scenario_judges.gd` 的剧本字面量移进 `scenario.json` | 未做 |
| 11 | **层界门禁**：`check-layers.ps1` 固化"L1 不得 preload L2/L3、L2 不得 preload L3、L3 只许 L1/L2"三条，替代随 TS 一起消失的 `check-boundaries.mjs` | ✅ 2026-12-01 完成，0 违规 |
| 12 | **规则点补齐**：`RULES` 从 13 扩到 41（第二批再上 `combat.outcome`、`supply.board` 共 43），准入改为"实现落在 L1"；`combat`（§9.5–9.13）、`airdrop`（§14.10b–d）在 L1 落地前只登记 `CLAUSES` | ✅ 扩表完成（43 条），`combat`/`airdrop` 整段机制待契约层 |
| 13 | **通规台账固化**：`build-series-ledger.ps1` 与 `docs/series-ledger.md` 纳入提交，改 `ruleset.gd` 后重跑 | ✅ 2026-12-01 完成 |
| 14 | **通规盘面契约（下一步）**：定 `state` 形状、单位/堆叠/补给位标准键、命令与回执形状；`combat`/`retreat`/`barrage`/`airdrop` 上收以它为前置 | 未做，下一步 |

## 10. 校验记录

| 项 | 结果 |
| --- | --- |
| `node check-boundaries.mjs`（旧仓） | 通过 |
| Godot 六参数无头回归（新仓 `E:\godot\OCS_EASTERN`） | 见下方"迁移校验" |
| 迁移前后文件数 / 体积 | 350 个文件 / 55.9MB（`godot/`）+ 26 个包 / 3 张表 |

## 11. 迁移校验

执行日期 2026-12-01。

| 项 | 实测 |
| --- | --- |
| 新工程位置 | `E:\godot\OCS_EASTERN`（`project.godot` 在根） |
| 复制方式 | `robocopy /E /XD .godot`，350 文件 / 55.9MB；退出码 1（= 有文件复制，非错误） |
| 数据落地 | `works/third-winter/data/packs/` 26 个 JSON、`data/tables/` 3 张表、`works/third-winter/scenarios/` 9 个 `scenario.json` |
| 路径改写 | 76 个文件（`../../../dist/godot/` → `works/third-winter/data/packs/`、`../../../dist` → `data/tables`、`res://../scenarios/` → `res://scenarios/`），UTF-8 无 BOM |
| 覆盖核对 | 源目录 350 文件，目标缺失仅 4 个：`main.tscn`、`bridge/eastern_bridge.mjs`、`scripts/engine_bridge.gd`、`scripts/engine_bridge.gd.uid`（均为主动删除）；`.gd` 301 → 300 |
| 首轮回归 | 6585 项 6553 通过 / 32 失败：剧本清单路径（9）、`SERIES_TABLE_DIR_REL`（2 处）、`ruleset_contracts` 表路径、`session_integration` 的 `DIST_REL`、09 清单路径 |
| 末轮回归 | **7392/7392 通过，exit 0**（`.\run-tests.ps1`，与旧仓文档记载基数一致） |
| 退役 Node 桥后回归 | **7392/7392 通过，exit 0** |
| 通规级重排后回归 | 首轮 7339/7344（5 项：`manifest.gd` 期望路径、清单 `path` 前缀被写成双重 `scenarios/scenarios`、`session_integration` 的 `DIST_REL` 未加前缀）→ 修正后 **7392/7392 通过，exit 0** |
| 重排范围 | 87 个文件的路径字面量；`works/third-winter/` 新增 `data/`、`assets/`，`scenarios/03-red-thunder/` 为补建 |
| 层界门禁 | `.\check-layers.ps1` → 0 违规，exit 0 |
| 通规台账 | `.\build-series-ledger.ps1` → `RULES` 41 + `CLAUSES` 33，覆盖 34 / 共用 37 / 仅作品层 0 / 无引用 0 |
| 首批上收后回归 | **7393/7393 通过，exit 0**（较 7392 多一条：`supply_dumps` 拆分断言） |
| 能力点扩表后回归 | **7393/7393 通过，exit 0**（18 个用例的"不冒充两侧能力点"断言翻转为"已在 L1 登记"） |
| 工程体量 | 381 个受版本控制文件；工作树合计 831 文件（含 `.godot` 导入缓存） |
| 仓库 | `E:\godot\OCS_EASTERN` 本地 git，首提交 `3e7cbe8`，工作树干净 |

已知预期日志（非失败）：`Parse JSON failed` 与大段 `[Native] 失败：局面已更新，请重新选择` 来自续档/陈旧修订拒绝用例。

## 12. 仓库边界（搬迁后）

- **新仓 `E:\godot\OCS_EASTERN`**：唯一开发地点，纯 GDScript，通规级结构。仓根只有 `scripts/`（`core`、`rules/series`、`session`、`view`、`menu.gd`）、`data/tables/`、`works/third-winter/`（`rules`、`runtime`、`scenarios`、`data/{packs,map}`、`assets`）、`tests/`、`docs/`、`README.md`、`run.ps1`、`run-tests.ps1`、`bridge.config.json`、`menu.tscn`、`main-native.tscn`、`project.godot`。
- **旧仓 `D:\OCS\OCS_EASTERN`**：`games/third-winter/godot` 目录已删（删除在旧仓单独提交），`dist/`、`packages/series/data/tables`、`games/third-winter/src`、`scripts/*.mjs` 保留，仅用于再导出开局包与 v4.3 表。
- 数据再导出流程：旧仓跑 `npm run` 生成 → 手工拷贝进 `E:\godot\OCS_EASTERN\works\third-winter\data\packs`（表进 `scripts\rules\series\data\tables`）→ 更新 `scenario.json.data.fingerprint` → 跑 `run-tests.ps1` 确认 7392 不减。
- 加第二作的最小动作：新建 `works/<work-id>/{rules,scenarios,data,assets}`，在 `works/*/scenarios/registry.json` 之外再有一份作品级登记，然后把 §9 第 1 条的 registry 收口做完——否则 `menu.gd`、`local_session.gd`、`native_bridge.gd` 仍只认 TTW。


## 2.33 B2 铁路装运：01 从"只读运力表"补到 13.3 全流程

**起因**：`campaign_rail_transport.gd` 只有 `capacity` / `route_board` / `inspect` 三件，L1 `rail_transport.gd` 的 12 个判据里 `capacity_cost`、`capacity_usable_in`、`capacity_carries_over`、`train_unload_ok` 在 01 侧零消费者，`capacity_factor` 连测试都没有——13.3 的整段规则只有"算路线"活着。

**落位**：判据一条不复制，全部回到 L1；L2 只留作品事实与三类动作。

| 条款 | 判据（L1） | L2 动作里的位置 |
|---|---|---|
| 13.3b 窗口 | `capacity_usable_in` / `capacity_carries_over` | `_window`：只在移动阶段、只有行动方；换回合清零 |
| 13.3a 倍率 | `capacity_factor` / `capacity_cost` | `_move`：破路整笔×2、全程复线×0.5，相乘只作用一次 |
| 4.7a-c 当量 | `transport_equivalent` | `_move`：按单位 RE/步行折半算货载 |
| 13.3e-f 逐格 | `inspect_route` | `_move`：轨距/敌战斗格/控制阻断/敌 ZOC 全走通规，破路区只记倍率 |
| 13.3c 卸货格 | `train_unload_ok` | `_unload`：节点地形 + `opening.hexControl` + 铁路通补给源三个事实一起过 |

**三类动作**：`load-campaign-rail`（登车，不扣运力）、`move-campaign-rail`（沿铁路走，逐格检查后按当量扣运力）、`unload-campaign-rail`（清 aboard）。战役分派在 movement 段先看这三类，再落 `CampaignMovement`。

**拒绝即不写状态**：运力不足（`rail_capacity`）、越权（`rail_side`/`rail_unit`）、未登车（`rail_aboard`）、敌方战斗格（`rail-enemy-combat`）、卸货三缺（`rail_unload_hex`/`control`/`trace`），全部在 `duplicate(true)` 之前返回，被拒后单位仍在原格（有用例钉住）。

**有意没做**：货车自己的 MA 消耗（13.3 给的是运力，不是移动力）；运力表数据化（属 B6 的 `scenario.json.setup`）。01 盘面的港口/HQ 卸货点无数据，`NODE_TERRAINS` 只列 Village/Minor City/Major City，头注释已写明这是数据缺口。

**验收**：回归 8218 → **8245 全绿**；判据白名单 398 → 394；层界/剧本/判据/母版/重复五道门禁全绿（R7 的 12 条因 `campaign` 行号位移被 `-Refresh` 重排）。

## 2.34 B3 战斗选项 o：01 的两份私有算法交回通规

**复核结论**：`campaign_combat` 里 `_combat_result_obligations`、`_exploit_eligible` 是通规 `combat_outcome.obligations` / `exploit_eligibility` 的手抄副本。抄的时候漏了 §9.10a 的"o 可拆成步损 + 撤退格"以外的分支细节，也把错误码写成了 `combat_option`，与通规的 `combat_option_losses` 两套。

**改法**：两个函数都改成委托，参数字面（`optionLosses` / `ignoreOption` / `attackers[{id,rating,disorganized}]` / `origins` / 相邻判定）由本层提供，判定不再有第二份。头注释里"o 一律按额外步损结算"是旧口径，已删。

**顺带确认**：§9.10a 的折算、§9.11b 的截断、"兵尽则不折算撤退"、§9.10c 的守方可忽略选项、§9.10d 的"选项全吃成步损才给进击"这五条在通规里本来就齐，此前只是 01 自己绕开了。

**验收**：回归 8245 → **8266 全绿**（新增 `series_combat_outcome_cases.gd` 21 条）；五道门禁全绿。

## 2.35 B4 特殊补员：真实数据上的一个崩溃

**复核结论**：01 数据包 `campaign.replacementPools.<side>.special` 印的是**数量**（`0`），而 `campaign_replacement_bank` 一直按类别数组读（`pool.special.duplicate()`）。也就是说："特殊补员"这条链路在 01 的真实数据上根本没跑到过——一调就崩在 int 上，`campaign_special_unsupported` 那个"该类别尚未支持"的分支永远轮不到。

**改法**：
1. `_pools` 对已存在的 `replacementPools` 一律走 `initial` 归一，不再原样返回。
2. `initial` 支持两种形状：类别数组原样保留；纯数量折成 `untyped` 占位。
3. `special_results` 对非数组 `special` 兜底，未知类别继续走 `campaign_special_unsupported` 的干净拒绝。

**口径**：`untyped` 是"数据只给了数量、没给类别"的占位，**不是**替玩家猜类别；要真正支持某类特殊补员，得先把类别写进数据包（属 B6 的数据统一）。

**验收**：回归 8266 → **8277 全绿**（`dnieper_special_pool_cases.gd` 11 条，含"真实 01 数据包读出来是空表而不是崩"）；门禁全绿。

## 2.36 B6a/B6b：剧本只做数据包（清单与初设参数都回到数据）

**B6a 清单**：01 的 `rules.gd` 是"条款+落点+探针"的声明文件，纯数据。搬进 `scenario.json` 时撞了一次键名：03 早已把 `rules` 用作初设块（turns/first/weather/victory），所以 01 用 `ruleClauses`。门禁同步改口径：R3b 不再要求 `opening.gd`/`rules.gd`（有 `scenario.json` 即可），新增 R3d 校验清单里每个 `module` 在 `works/<work>/rules` 真实存在——清单不能指向空气。四条"缺件"豁免（03 的 opening/rules、08/09 的 rules）当场删掉。

**B6b 初设参数**：席位、日期、总回合、首回合天气、VP、跳表这些原本散在代码常量里（`SEAT`/`DATE`/`63`），而数据包 `view.scenario` 与 `view.firstTurn` 早就有同一份。现在 `create_record` 只认数据，缺了就报 `campaign_setup_missing`，不留"代码里的第二真相"；`campaign_scenario.gd` 与 02/04/05/06/07 的 `opening.gd` 全部退化为纯转发（原本各抄一遍日期与回合数）。

**踩到的连带**：`create_record` 第三个参数以前是 `data.campaign`、现在是整份 `data`，24 个用例与三个合成初设依次跟进；`local_session` 展示席位改为从记录里读，不再借 01 的 `SEAT`。

**验收**：回归 8277 全绿；R7 存量 12 → **9**（`campaign` 的日期/剧本号、`runtime` 的剧本号清掉）；五道门禁全绿；01 目录只剩 `scenario.json` + `opening.gd`（转发壳，等改名批一并收）。

**有意未做**：`scenario.json` 没再存一份 `setup` 块——初设参数已经在数据包 `view` 里，两处存必分叉；`scenario.json` 保持"元数据 + 专规清单"。

## 2.37 B6d 去剧本前缀：dnieper_* → campaign_*

**为什么改名**：这 29 个模块是 01 最先做出来的，名字就跟着 01 叫 `dnieper_*`。但可达性实测（`tools/scenario-reachability.ps1`）里，01 没有独占任何一个——02/04–09 都在用，它们是"战役态耦合层"，不是 01 的实现。名字带着剧本名，等于把 L3 的身份贴在 L2 身上，R2 只能靠 29 条豁免压着。

**新名**：`campaign.gd`（根，原 `dnieper_campaign`）+ `campaign_combat`/`campaign_combat_losses`/`campaign_events`/`campaign_flak`/`campaign_fortress`/`campaign_front_barrage`/`campaign_fuel`/`campaign_initiative`/`campaign_kampfgruppe`/`campaign_movement`/`campaign_overrun`/`campaign_posture`/`campaign_rail`(+`_conversion`/`_transport`)/`campaign_reaction`/`campaign_rebuild`(+`_phase`)/`campaign_reinforcement`/`campaign_replacement_bank`(+`_phase`)/`campaign_reserve`/`campaign_setup`/`campaign_supply`(+`_phase`/`_stage`)/`campaign_victory`/`campaign_volga`。类名 `Dnieper*` → `Campaign*`。`dnieper_view.gd`/`dnieper_menu.gd`/`dnieper_rebuild_view.gd` 是 X 层视图，名字不动。

**两个坑**：① 直接字符串替换会把 `dnieper_rebuild` 打穿 `dnieper_rebuild_view.gd` 的文件名，视图 preload 当场断，29 个用例挂掉——改成按词边界替换后复原；② 白名单文件本身也被替换了，于是门禁报"豁免过期 29 条"，正好整块删空。

**验收**：回归 8277 全绿；`docs/gate-whitelist.txt` 只剩文件头，R2 豁免 29 → **0**；R7 存量仍 9；四道门禁全绿。

## 2.38 B6 收尾：13 个转发壳被删，会话只剩两份入口

B6b 把参数赶回数据包后，`scenarios/*/opening.gd` 与 `runtime/campaign_scenario.gd` 就变成一行转发，`*_match.gd` 也是。它们没有判断、没有数据，只把调用转一手——留着就是"剧本还有个 .gd"的假象，也让 R3 的"`.gd` 可选"永远用不上。

**删了什么**：6 个 `opening.gd`（01/02/04/05/06/07）+ `runtime/campaign_scenario.gd` + 5 个 `*_match.gd`（02/04/05/06/07）。`local_session.open()` 的七分支合并成一次 `Campaign.create_record(data.opening, seed, data)`；`_run()` 里六个 `*Match.submit` 分支合并成一次 `Campaign.submit(...)`。

**保留了什么**：08 的 `opening.gd`/`scorpion_match.gd`（自己的相位机）与 09 的 `opening.gd`（警戒营抽签、setupPlan 逐步执行）——它们有真逻辑，不是转发。

**净效果**：01 目录只剩 `scenario.json`；02/04/05/06/07 只剩 `scenario.json`（数据包在 `data/packs`）。R3 的"`.gd` 可选"从此有实例可证。

**验收**：回归 8277 全绿；五道门禁全绿；`git status` 只有 1 改 13 删。

## 2.39 B7 起手：六本剧本用真实包跑通"开档→初设收口→预回合天气"

**用例** `tests/cases/scenario_open_smoke_cases.gd`：02/03/04/05/06/07 各读自己的包（`data/packs/0N-opening-data.json`），断言 `create_record` 的整套装配——`turn==1`、`when.date` 来自 `view.firstTurn`、`opening.seat` 来自 `view.scenario.first`、`cursor.phase=="setup"`；再两方依次 `complete-campaign-setup`，断言落到 `pre-turn/weather`；最后 `determine-campaign-weather`，断言 `state.weather` 有地面状态且离开天气段。任何一本偷偷依赖 01 的数据形状，这条会先炸。

**顺带修了一把尺子**：`scorpion_opening_data.read_for` 的 `_valid_deployment` 原本对 `opening.pool` 逐条要求能在 `deployment.alertProfiles` 里找到对应档案。但 02–07 的 pool 是**飞机池**（`definition` 是机型 id），`alertProfiles` 为空，于是六本全被误判"部署数据引用无效"。改成只在 `alertProfiles` 非空时逐条对表——08 的警戒营档案照旧验，02–07 不再拿错尺子。

**没做的**：① 09 的烟测（它有自己的初设执行器，得单独写）；② "打到清理"的整回合链——目前只到预回合天气，完整对局需要逐本剧本的动作序列，不是母版能在一次提交里覆盖的。

## 2.40 B7：09 烟测落地，初设校验器按三作实际形状放宽

**09 用例** `tests/cases/scenario_09_open_smoke_cases.gd`：真实包直接喂进 09 自己的初设器（`KirovogradOpening`），钉住 初设态 `kind=="setup"`、顺序与步骤数与 `setup` 块一致（13 步）、目标城格 `D16.28` 来自数据、先手方来自 `view.scenario.first`、算子/警戒营池非空、视图停在初始部署且名册与下一步动作都在。它不复刻 `scenario_09_work_cases` 的逐步流程——那本验的是流程本身，这本验的是"数据能不能开档"。

**校验器放宽三处**，都是拿 08 的尺子量别人：
- `lossChoices` 只有战役家族用，09 没有这一步 → 改为"有则必须是数组"；
- 池子两种叫法：08/02–07 是 `pool`，09 是 `alertPool` → 二者至少其一且为数组；
- `deployment` 原来要求四个键齐全，09 的部署块只有 `airBases` → 改为 `airBases` 必填，控制点/方面军线/警戒档案缺省按空表（08 的档案非空时照旧逐条对表）。

**验收**：回归 8319 → **8333/8333** 全绿；五道门禁全绿。

## 2.41 B7：整回合链——先把死路打通，再钉住能走多远

拿 02 的真实包从初设往下走，链在第一回合就撞死了：没人上补给，229 个堆在 12.8 的损耗检查里等着分配；而视图只给"某一枚算子独吞整堆损耗"这一种分配，堆里没有单枚算子扛得下时界面就没有按钮，卡片永远不会变成"可结算"。这不是数据问题，是投影把规则写窄了——12.8 的损耗步数本来就允许在整堆内拆分承担。

再往下走，撞到第二个死路：02 开局 15 条增援令里有 11 条是同日撤编（`operation.kind="withdraw"`）。日程层的 `base_status` 只认 `arrival`，直接判 `unsupported`；`unsupported` 又算 outstanding，于是"完成增援日程（1.7）"永远不出现。撤编与到达共用一张日程表，但结算语义不是"放到某格"，是把该编成从图上撤走——此前这一支根本没实现。

第三处死在第二回合的先手：2.3 掷完骰子、等胜者选先/后时，会话的镜头还留在旧行动方，胜者看不到"选为先手／选为后手"。

三处都补了：

- **撤编**：`Arrivals.withdraws()` 认 `withdraw`；`base_status` 允许 arrival/withdraw 两类；`CampaignReinforcement` 在进度里打 `withdraw` 标记，`_execute` 转 `_withdraw`（按 `definition` + 阵营把在图的算子撤掉再结算，首日就撤、从未上图的只结算），视图同一行给"撤出编成"按钮（不需要选格）。
- **损耗拆分**：视图按剩余步数在整堆内贪心拆分；全部结算完补一行"完成补给阶段（12.0）"。
- **先手镜头**：`_actor()` 在 `initiativePending` 有胜者时返回胜者。

补完后 02 的链能一路走到第一回合清理、进入第二回合：`setup → pre-turn → aircraft-refit → reinforcement → movement → supply → reaction → combat → exploitation → cleanup`，第二回合再走天气、事件、先手（胜者选先后）到整备与增援，最后停在第二回合轴心补给放置——那里给出 60 点额度，但 `default_placements` 在"最低配额之和超过本次额度"时返回空表，界面于是没有落点按钮。

**用例** `tests/cases/scenario_turn_chain_cases.gd` 只钉前半段（到进入移动）：走会话层、每步取视图那一行、"放置增援"按钮要换算成真正的放置命令或撤编命令。为什么不钉到清理：损耗段 200 多堆，每堆都要重新投影整份 4 MB 包，常驻回归会从 94 秒涨到 200 秒以上。整条链的走通由一次性探针人工验证，探针已删；要把它变成常驻用例，得先让视图投影不再每次重算整包。

**验收**：回归 **8369/8369**、五道门禁全绿。

**新暴露的两个边界（未修）**：① 第二回合轴心补给放置，最低配额超过额度时 `default_placements` 空表；② 04（曼施坦因的消防队）第一回合走完增援开局后视图无任何动作，连"完成增援日程"都不出现——它的开局没有增援令，需要单独看 opening→ordinary 的推进。

## 2.42 B7 收口：02–07 六本全部从初设打到 `ended`

用同一套通用 walker（`tools/_walk.gd`，按包路径切换，不认剧本号）跑完六本，全部走到 `ended`：02 **2290 步**、03 489、04 643、05 266、06 489、07 564。02 最长，因为它有 63 个回合、每回合两方各走一遍完整相位机；其余五本回合数少、且 04/05 的增援令稀。

**为打通 02 补的四类"非地图入场"通道**，全部在 L2 通用代码里，没有任何 `if scenario == ...`：

| 通道 | 数据形状 | 语义 | 出处 |
| --- | --- | --- | --- |
| `rvgk` | `operation.channel.kind="rvgk"` | 进场入 RVGK 盒（盒 1/2 由玩家选），不占地图格 | TTW 3.5a–3.5d |
| `dead-pile` | `operation.kind="dead-pile"` | 直接进阵亡堆，不占格 | OOA 原文 "add to dead pile" |
| `variable` | `channel.kind="variable"` + `roll{min,max}` + 内层 `channel` | 先掷 1d6，落在区间才进场，内层通道决定落点 | 轴心 OOA "Variable: Roll a die. On a roll of 4-6…" |
| `quantity` | `channel.kind="quantity"` + `die`/`subtract` + `counter` + 内层 `channel` | 掷骰算出份数（如 1d6−1 个 AR5 Eq），0 份则本回合不来 | 苏军 OOA "Special Arrival: Roll one die and subtract one…" |

两处投影细节值得记：`variable`/`quantity` 这类"先掷骰再要落点"的订单，**candidates 为空时也必须保持 `ready`**，否则界面永远不会把掷骰那一步发出去；`rvgk` 的盒号若不指定就默认盒 1（walker 的简化，真人界面应给玩家选）。

**02 数据侧补齐**：`land:id:3960`（Ge 113 Inf Div，14-3-3 / 7-3-4）、`marker:id:eq_ar5`（全库原本没有 AR5 Eq 标记，`units_markers.json` 只有 4405 Tiger Eq Tracker）、`transport:id:tp_003`（Truck Points，从 05 包复制定义）；126 整批 46 条按 OOA "if using Optional Rule 4.1 on or after this turn" 标 `optional:"4.1"`。

**01 卡在天气**：19 条非 classified 订单按 OOA 回填过一版（169 的 variable、242 的 withdraw、260 的运输点与补给点、4:5 的马车点），能推到 T7，然后在 `1943-10-02` 报 `weather-requires-scenario-value`。根因不是数据：`campaign_combat._next_date` 是每个 player turn +1 天，而 TTW 天气表在 10/1 之后直接跳到 10/5——**回合日期轨本身跳过 10/2–10/4**，+1 天的推法从第三天起就与 63 回合轨脱节。这版回填同时把回归从 8370 打到 8353（`dnieper_campaign_cases` 的开局断言 + "已分类订单逐条绑定"），已整体回退；先定日期轨口径再重做，不要在错误日期上继续堆数据。

**验收**：回退后回归 **8370/8370** 全绿；`check-layers`、`check-scenarios`、`check-judgements`、`check-master-discipline`、`duplicate-scan`、`build-series-ledger`、`clause-coverage`、`delegation-audit`、`scenario-reachability` 全绿。

**下一步三件事**：① 定 01 日期轨（按剧本回合表逐回合同步，而非 +1 天）并打通 01；② 把 `tools/_walk.gd` 固化成常驻用例覆盖 02–07，替掉只钉前半段的 `scenario_turn_chain_cases.gd`；③ `rvgk` 出盒（3.5d：战斗单位进 5 格内自动放出、玩家主动释放、最低保有量）尚未实现，盒内状态目前只有 `opening.units` 的 `rvgkBox` 字段。

## 2.43 回合日期轨数据化：TTW 是半周轨，不是每天一回合

01 卡在 T7 天气的根因不在天气表：`campaign_combat._next_date` 给每个 player turn 加一天，1943-09-26 起算，T7 落到 10/02，而天气表在 "Through October 1" 之后直接是 "October 5-15"——10/2–10/4 本来就不存在。真正的回合轨印在辅助卡 `Turn Record b`（`辅助卡标定/Turn Record b.boxes.json`）：**Half-Week Record Track**，每月日期固定为 **1、5、8、12、15、19、22、26、29**，29 号格上印着 **"SKIP IN FEB"**。按这条轨，01 从 1943-09-26 到 1944-04-26 正好 63 回合（9月 2 + 10/11/12/1月各 9 + 2月 8 + 3月 9 + 4月 8 = 63），与剧本表 "First Turn 26 Sept 43 / Last Turn 26 April 44 / 63 turns" 完全吻合。

实现上把日历交给数据：每包 `view.turnDates` 按回合号给日期，`_next_date(date, turn, data)` 优先查表，缺表才退回 +1 天（只作无日历包的兜底）。七本剧本都补了表并断言末日与剧本末回合一致：01 63 条、02 27 条、03/05/06 各 6 条、04 9 条、07 8 条。01 的 63 个日期逐个核对过天气段，T7=10/15 命中 "October 5-15"，T8=10/19 命中 "October 19-29"，不再有空档。

同日把 01 的 19 条 pending 增援令全部落地：补给点 6 条（走 `supplyOrders`）、运输点 3 条（`transport:id:tp_001` 1 枚、`tp_003` 2+2 枚，bindings 用 `#1/#2`）、Sov Reserve 与 Supply Extender 标记 6 条（marker 分支只结算不落子）、5 Mar 44 两条可变到达（`variable` 掷 4-6 进 `army-hq`）、4 Ukr 炮兵与 8th Air Army HQ 两条撤编。数据里已无 `pending`，`bindings` 656 条。

顺带修了一处视图门控：可选规则 4.1 的启用按钮原来只要包里出现该字段就在任何回合挂出，导致 01 首回合日程段多一条动作；按原文 "on or after this turn"，改为以包内该规则最早订单的回合为门。

**验收**：回归 8373/8373 全绿；层界、剧本数据包、母版纪律、判据接线全绿。

**未验证**：01 还没有用 walker 从初设跑到 `ended`；日期轨与 19 条订单目前只由回归与数据核对背书。

## 2.44 B7 收口：01 从初设打到 `ended`，通用 walker 落地

01 用端到端 walker 一路推进，依次撞到三个真断点，都不是"数据没回填"的表面问题：

**T36 增援（1944-01-22）**：两条轴心/苏军飞机到达被写成 `army-or-army-group-hq` 与 `lvov-west-edge`。到达通道里 `aircraft` 只在 `airbase` 分支给候选格，其余通道直接返回空表——飞机只能进机场（OCS 4.x 到达）。数据改回 `airbase` 后推进到 T48。

**T48 增援（1944-03-05）**：5 Mar 44 的两条 Variable 到达，数据原先写成 `operation.kind = "variable"`，而代码约定是 `operation.kind = "arrival"` + `channel.kind = "variable"`；形状不对，`variable_roll` 与 `supports` 都认不出。改形状后暴露第二个 bug：`campaign_arrivals.candidates` 在 variable/quantity 分支递归时递的是扁平字典 `{"kind":"arrival","channel":…}`，而 `supports` 读的是 `order.operation.channel`，于是递归恒返回空表——视图照旧给"放置增援"按钮，却没有一个候选格，walker 报 `NO_PLACEMENT`。修法是新增 `_arrival_order()`，把内层通道包回完整到达令形状并保留 `counterKind`（机场判定要用）。同时补齐 3 条缺绑定的订单（`169:1`、`169:2` 用自身 id，`242:1` 撤编令也用自身 id——绑到盘上对象反而会被判 `counter-unavailable`）。

**T50 预回合（1944-03-12）**：天气判定失败，原因是 `thaw-timing-required`。通用层要求作品明确"连续三回合非冻结后冰情何时解除"，作品层主流程却传空串。按 TTW 1.4b（**Volga-Class River**，第聂伯河段）：连续三回合 Freeze 成冰、之后连续三回合 Mud/Thaw/Dry 恢复 normal。作品层据此给出常量 `CampaignWeather.THAW_TIMING = "during-third-turn"`，由 `weather_step` 显式传入；作品层 `resolve()` 的默认值仍是空串，保留通用层的拒绝行为（现有用例依赖它）。

**结果**：01 `RESULT status=ended steps=4031 turn=59 date=1944-04-12 phase=ended placements=416 withdrawals=256`——提前结束是规则本身（四月连续三次泥泞触发终局），不是断链。02 `steps=2128 turn=25 date=1944-04-19 ended`。

**walker 工具化**：临时探针固化为 `tools/turn-chain-walker.gd`，参数是"数据包 + 剧本号 + 可选停回合/步数上限"，输出统一 `RESULT status=… steps=… turn=… date=… phase=…`，`ended` 退出码 0、其它 1。动作策略保守（每阶段优先"完成/结束"类动作），只为验证链路；增援落点仍按规则层候选格算，因此该工具借用作品层 `campaign_reinforcement.progress`，换作品时替换这一处。临时 `tools/_walk01.gd`、`tools/_probe_air.gd` 与其输出已删。

**验收**：回归 **8390/8390** 全绿（新增掷骰到达内层通道与冰情时机两组用例）；层界、剧本数据包、母版纪律三条门禁全绿。

## 2.45 剩余功能点：RVGK 盒、08 引擎声明、常驻用例口径

**RVGK 盒（TTW 3.5b–3.5d）**：新增 `works/third-winter/rules/campaign_rvgk.gd`，只做判定、不改协议。

- 3.5b 最低保有量：`unit_class()` 把定义分成坦克/机械军、骑兵军、炮兵师（非旅）、步兵师、坦克集团军 HQ 五类，`minimums()` 两盒合计报 `{need, have, gap}`；05/06 这类剧本在 `view.scenario.rvgkMinimum=false` 时需求量按 0 算，不用改模块。
- 3.5c 入盒：20 格内、未在盒、属于本方才允许；进盒写 `rvgkBox` 与 `rvgkTurn`。重建/增援两条落盒路径同步补 `rvgkTurn`（`campaign_rebuild._restore_in_place` 加 `turn` 参数，`campaign_reinforcement._place_off_map` 直接取 `state.turn`），否则 3.5d 的"同回合不得进出"永远判不出来。
- 3.5d A 自动放出：`auto_boxes()` 只认战斗单位（`is_combat=false` 直接空表），标记 5 格内触发，`force_release()` 整盒落到标记 3 格内、跳过最低量与满员。Kessel HQ 的供给单位豁免由调用方从名单里剔除，模块不猜。
- 3.5d B 主动释放：五条拒绝（非苏军、盒里没有、本回合才进盒、未满员、落点超 5 格）+ 独立单位须随坦克集团军 HQ 且每 HQ ≤ 5 RE + 释放后不得跌破 3.5b 最低量；通过后清 `rvgkBox`、写 `hex`、记一条 `rvgk.releases`。

**距离口径**：`HexGrid` 与 `barrage`/`reinforcement_board` 的 `hex_distance` 只认 Scorpion 的 `s` 图，TTW 的 `D60.19` 会返回 999。RVGK 模块内部按同一轴向公式自算印刷格距，跨图一律 999。这是作品层补丁，不动通规——通规要支持四张字母图得另开一次口径变更。

**08 引擎声明**：`08-korsun-pocket/scenario.json` 加 `"engine": "phase"`，表示它保留自建相位机（`deployment.gd`/`first_turn.gd`/`scorpion_match.gd`）。`tools/check-scenarios.ps1` 增 R3e，取值只能是 `campaign` 或 `phase`，其它一律报错——声明不再是无消费者的自由文本。

**常驻用例口径**：`scenario_turn_chain_cases.gd` 文件头改为写实：它是常驻回归里唯一一条走会话层的短烟测（02 第一回合到移动、40 步上限），整本到终局由 `tools/turn-chain-walker.gd` 单独跑、不进回归。按用户口径，**不再跑全剧本全回合**，功能验证以用例 + 局部 walker 为准。

**界面入口（已接）**：苏军移动段、尚未移动任何单位时，`dnieper_view._actions` 按盒给出一条“从 RVGK-1 盒放出 N 个单位（3.5d）”，载荷是 `CampaignRvgk.release_plan()` 算好的 `placements`——按 3.5b 各类余量各取 1 个、只取军/师与坦克集团军 HQ、落点按 4 RE/格分配到标记 5 格内。会话把这条直接交给 `campaign_movement.apply`，由 `TYPE_RELEASE_RVGK` 分支转到 `release()`；`groundMovement.moved` 非空即拒绝（3.5d B 是“移动阶段开始时”）。3.5d A 接在一次轴心战斗单位移动结算之后：`auto_release()` 整盒落到标记 3 格内，不受最低量与满员限制。

**3.5a 标记与盒内容**：`contents()` 按 3.5a D 把盒内容对轴心隐藏（只给标记位置与 `hidden`），苏军侧按 3.5 分成 Ready（`stepsLost==0`）与 Rebuilding 两节，并附 3.5b 达标表；视图把这份投影挂在 `rvgkBoxes`。`marker_move_check()` 照 3.5a A/B 四条判：路径须从当前标记格出发、每段是苏方可用的印刷铁路边（`SupplyTrace.rail_can_trace`）、终点是印刷可卸车格、终点图必须是 RVGK-1 的 C/D 或 RVGK-2 的 A/B、全程离轴心战斗单位 10 格以外（非战斗模式与带 `kessel_supply` 能力的单位不计）。`marker_move()` 只改 `opening.rvgkMarkers` 并记日志，运力按 `cost=5 RE` 交给调用方扣，多轨与 Trainbusting 不在本模块。

**仍未接的**：盒清单只以状态栏一行呈现，没有可展开的面板。标记铁路移动已有界面入口但只以“终点一行”呈现，没有逐格拖拽。`campaign_rvgk` 的“编成不得部分在盘上”用 `name` 前缀近似，数据里没有 formation 归属字段，正式接界面时要补。

**3.5a 标记铁路移动接线（本轮）**：`marker_move()` 不再把运力交给调用方，而是自己走 `CampaignRailTransport.usable()` 判窗口（移动阶段、行动方）、`marker_route_cost()` 判路线与运费（§13.3a 复线减半、破路区翻倍，经 `inspect` 的 `hasTrainbustingZone`/`entirePathMultiTrack`）、`remaining()` 判余量，再用 `charge()` 把 `5 RE × factor` 记进苏军运力账。为此 `campaign_rail_transport.gd` 公开 `usable()`/`charge()`，并删掉它对 `campaign_movement` 的 preload（改在本文件内联 `_acting_side`），否则 movement → rvgk → rail_transport → movement 成环。视图 `_rvgk_marker_rows()` 在苏军移动段（`movementSegment == "movement"`，突破段不给）逐条列出“走到某个可卸车终点”的动作，并用 `remaining()` 过滤掉付不起的路线；`campaign.gd::_apply` 在阶段路由前接管 `move-campaign-rvgk-marker`。BFS 限深 16 格、一格只入队一次，因此不会枚举绕行路径。顺带修掉一个存量炸点：`campaign.gd` 建记录时 `rvgkMarkers` 的默认值是数组，02–09 的 `view.rvgkBoxes` 一进来就类型错，改成 `{}` 并在 `campaign_rvgk` 里用 `_marker_table()` 容错。

**盒视图**：`project()` 给每个盒加 `point`（`CampaignLayout.layout(hexLayout, marker)` 的实测格心），`map_view._draw_rvgk()` 在盘面上画紫圈 + 盒号，`_refresh_ui()` 在状态栏补一行“RVGK-1 D60.19 · 可用 13 / 重建 1”。轴心侧仍只看到标记圈、看不到清单。

**3.5d B 独立单位**：`independent_plans()` 按“每个坦克集团军 HQ 至多带 5 RE”成批——取盒里一个满员 HQ，把满员的旅/团/营按 RE 累加到 5 为止，`independent_placements()` 再按 4 RE/格把这一批摊到标记 5 格内；视图一行一个 HQ 批次，走现有的 `release-campaign-rvgk`，由 `_hq_rule_ok` 卡“HQ 同批在场 + 独立单位 RE ≤ 5×HQ 数”。规则不要求事实编制绑定，所以不校验“这个营原本属哪个集团军”。盒里只有 1 个 HQ 时不列批次（HQ 必须留 1 个满足 3.5b）。

**B6e 初设 schema 归一**：`scenario.json` 的初设声明块统一为 `setup`——01 原来的 `declaredSurfaces`（weather/victory/firstTurnSkips/crossPhaseActions）与 03 原来的 `rules`（turns/first/首回合天气/barrage/postures/fortresses/victory/mudEndAfter）合并成同一个键，01 顺带补上 `first`/`turns` 让声明能与数据包对账。真正生效的数据仍在数据包 `view.scenario`（`campaign_turn_engine` 读 `firstTurnSkips`、`campaign` 读首方与回合数），manifest 的 `setup` 只是声明面，因此 `check-scenarios` 新增 R3f：旧键 `rules`/`declaredSurfaces` 一律不许再出现；`setup.first` 只能是 `soviet`/`axis`；`firstTurnSkips` 只认 `supply`/`replacements`；有数据包时 `setup.first`/`setup.turns` 必须与 `view.scenario` 一致，防止声明与生效漂移。02/04–09 没有声明需求，只留数据包，不强制补 `setup`。

**验收**：回归 **10810/10810** 全绿（含标记移动扣 5 RE、视图给行、轴心无入口、付不起不给行、盒标记带盘面坐标、独立单位随 HQ 出盒、01/03 按 `setup` 声明）；层界、剧本数据包（含 R3e/R3f）、判据接线、母版纪律全绿；01 用 walker 跑到第 3 回合 `RESULT status=stop-turn steps=252 turn=3 date=1943-10-01 phase=pre-turn placements=10 withdrawals=1`（252 步 46 秒），短程复核第 2 回合 `steps=145`；03 复核两回合 `steps=321 turn=2 phase=pre-turn`。HEAD 链：`509a6d8` → `46bb4d6` → `6b93332` → `f6afe06` → `a9422a5` → `61589cd` → `a1551be` → `1a7fcf6` → `b9f0457` → `6490a2b` → `f992cfd` → `67a2339`（标记接运力）→ `4a5e64d`（文档）→ `9b619b3`（盒视图）→ `c5c95a9`（文档）→ `63ee587`（独立单位随 HQ）→ `f5c6b42`（文档）→ `8114a6f`（HQ 批次）→ `2453919`（文档）→ `503c084`（setup 归一）→ `17f215e`（setup 用例）。

**B5 KG 标记（2.4e，本轮）**：`campaign_kampfgruppe.gd` 从“只有反应骰与认领”扩到整条标记链。标记池为 4 枚具名标记（Balck / Breith / Hube / Vorman），载体在数据包 `opening.kgMarkers`（01 已声明 4 枚空池），缺省时 `marker_table()` 按池中 4 枚处理。`place()` 在轴心移动段把标记放到选中单位所在格，要求格内有德军轮式/履带单位且容量合规；`recall()` 只许在放下之后的轴心移动阶段回池；`prune()` 在最后一个合格单位消失时把标记立即回池。`capacity()` 落“3 RE 再加一个连”：一个 RE=1 的合格单位当连，其余 RE 计入 3 RE 上限——单位表没有连级字段，这是已知近似（数据补 `unitSize` 后收紧）。`claim()` 改为按标记认领（不再按任意单位名单），认领的是标记同格的整组单位，须在盘、容量合规、非战略模式、无预备标记；`place_supply()` 也改按标记定位格。视图在轴心移动段给“放置/收回 KG 标记”行，在反应段给“掷 KG 骰 / 认领 KG（带 RE 与配额）/ 在某格放 2T”三档。

**B5 剩余**：2.4e 另两条效果还没接：`12.6f` trace 豁免（KG 单位可脱离母编队另选源）要在补给阶段的 trace 锚点生成处把 KG 单位从编队剥离，`12.5c para A` 编制加油法要确认 `formationFuel` 的 recipients 能收 KG 单位。两条都不影响本轮标记链本身。

**验收（本轮）**：回归 **10824/10824** 全绿（新增 KG 池/放置/重复放置/腿与罗军拒收/超容量拒收/同回合不可收回/下一回合回池/最后单位消失回池/池中不可认领/重复认领/2T 位置与每阶段一次/配额/未认领不放 2T）；层界、剧本数据包、判据接线、母版纪律、条款覆盖全绿；01 walker 短程 `RESULT status=stop-turn steps=147 turn=2 date=1943-09-29 phase=pre-turn`。HEAD 链续：`1e969ee` → `94a86d5`（KG 规则）→ `bd88aed`（路由与默认）→ `31b3ac1`（视图）→ `2f5b65b`（数据）→ `343c1c5`（用例）。
**B5 收尾（2.4e 的两条补给效果）**：`12.6f` trace 豁免已接——`campaign_supply_stage.position()` 会读 `opening.kgMarkers` 的在盘格，把与标记同格、且符合 2.4e 资格的单位打上 `traceExempt`，`open_feeding()` 因此把它从编队锚点分组里摘出来（不参与“整编队同源”）。同时修正了 `has_trace()` 的语义：原先 `exempt` 直接判真，等于“KG 单位永不缺补给”；按原文，豁免只解“与母编队同源”的约束，单位仍须自己 trace 到某个源，trace 不到就得喂食，否则照 12.8 断补——现在 `exempt` 单位按自身 `trace` 列表判定。`12.5c para A` 的编制加油法不需要新代码：`fuel.buy_formation_fuel()` 按 `unit.formation` 收 recipients，KG 不改变单位的编制归属，编队油标记会自动覆盖它。

**数据齐**：02–09 八个包也补了同形的 `opening.kgMarkers` 空池（4 枚具名标记、`hex` 空、`turn` 0），与 01 一致；规则层本来就有缺省，补数据只是让“声明面”齐整，不改行为。

**§9.12g 评估结论**：通规原文（玩家翻译版第 20 页）a) 是“只有产生战斗补给花费的单位才可以推进”。现有 `_pay_combat_supply` 强制整批支付、且只支持具象补给堆直取，所以 a) 自动满足，不需要在 `advance()` 里加门槛；真正缺的是“用部队储备（internal stocks）支付战斗补给”的通道，那才会出现“部分单位没花费”的情形。这条记在这里，等做储备支付时一起处理。

**验收**：回归 **10830/10830** 全绿；层界、剧本数据包、判据接线、母版纪律、条款覆盖全绿。HEAD 链续：`343c1c5` → `c0e48b3`（文档 §2.46）→ `c29157f`（trace 豁免）→ `491bd4f`（用例）→ `203eb96`（02–09 数据）。

**R1 判据审计口径修正（§2.47）**：`tools/delegation-audit.ps1` 原来把 `scripts/rules/series` 整块排除在生产文本之外，于是 L1 模块之间互相装配也算"零引用"——`trace_path.trace_reach` 只被 `supply_network` 用、`unit_model.printed_re` 只被 `re_of` 用，都被判成没人用。现在生产文本包含全部 `scripts/` 与 `works/`，并逐个模块扣掉定义文件自身的命中；"只在本模块内被别的公开函数调用"另立一档"仅模块内"（`bounded_reach`、`printed_re`、`active_marker` 等 11 条），不再与真缺口混在一起。白名单 `docs/unwired-judgements.md` 因此 394 → 348 条，"测试也没有"从 22 条清零：`board.dump_at`、`combat_steps.is_step`、`fuel.is_headquarter` 补断言；`modes.can_flip_orientation`／`flip_orientation`／`marker_effects`／`mode_unit_class` 补断言或改由生产接管。

**duplicate-scan 判定白名单**：三处同名候选逐条看过，语义不同，写进 `docs/duplicate-accepted.md`（`campaign_replacement_bank.spend` 扣补员池、`campaign_victory.credit` 记 VP、`scenario_judges.overlay` 是剧本注册表，分别对应 `supply_dumps.spend`／`credit`、`hex_control.overlay`）。工具认这份白名单后候选降为 0，不再每轮重复报。

**08 换面接 L1**：`ground_mode_actions.set_ground_mode` 不再自己写模式合法性，改调 `modes.can_switch_mode({to, orientation, phase, unitClass})`；`unitClass` 由 `modes.mode_unit_class` 按盘上字段折算（编内卡车 → organicTruck、延补队 → transportPoint、运输点数 → transportPoint、其余 → combat）。本作的补员是点数池（`campaign.replacementPools`，重建时扣点数），盘上**没有**具象补员单位，故作品层不折 `repl` 类别——通规 5.5c 的补员分支在本作不会出现在换面命令上；而且这条命令只接受 `combat == true` 的算子，设施（6.1b）与运输点数（5.5c）本来也走不到这里。接线价值在于"模式合法性只由通规集判一份"，不再在作品层复制一套。作品层"单位 → 模式状态"的适配仍只有 `reserves._mode_state` 一份，本轮未改。

**增援绑定断言改结构**：原来写死"659 条已分类订单逐条绑定"。核实后发现 672 条全部 `classified`，缺绑定的 13 条正是 6 条 SP 与 7 条标记——这两类由补给、标记分支接管，本来就不进 `bindings`。断言改为按 `counterKind` 分流：进盘订单（land／formation／hq／aircraft／transport／air-army-hq）逐条必有绑定、绑定不得指向不存在的订单、每条绑定都有落点。

**验收（§2.47）**：回归 **10853/10853** 全绿；层界、剧本数据包、判据接线（348 条白名单）、母版纪律全绿；duplicate-scan 0 候选（3 处已判定）。HEAD 链续：`188ed09` → `e36a693`（增援绑定断言）→ `8f5bd89`（审计口径）→ `39216c2`（换面接线）→ `ee4706b`（重复白名单）→ `12079db`（判据标签）→ `1e42f70`（类别接管与判据测试）。

**铁路域接线（§2.48）**：按 R1 的"真实盘面路径"走到 13.3g（铁路修理单位），补上一处真缺口——`campaign_rail_transport._unload` 原来**所有**单位都要求卸货格是村庄／城市／港口，而 13.3g C 明写修理单位可在任意铁路格卸货。现在先判 `RailTransport.rail_repair_needs_unload_hex()`（当前恒 false），再确认该格确有可用轨距铁路（`_on_rail`）；资格看盘上算子的 `abilities`，缺失时回落到 `view.catalog.definitions` 的同名字段。

同时消掉一处跨模块重复口径：`rail_conversion.refusal` 原来自己写 `min(4.0, current_ma)` 与 `used_newly_converted` 分支，与 `rail_transport.rail_repair_conversions`（`min(4, floor(MA))`）／`rail_repair_relay_ok` 是同一套 13.3g D/A 判据。现在 `refusal` 直接调这两条，上限与接力只有一份实现；对整数和非整数 MA 逐个核对过等价（3.5 → 允许 3 格、4.5 → 允许 4 格）。

`extender_link_counts_for_trace`／`for_cargo`（13.3c 延补队连接算 trace 段、不算运货）仍只有测试：TTW 的延补队连接目前只走 `supply_trace` 把 `extenders` 传给 L1 `supply_network`，没有铁路运货侧的调用点，暂不强行接线。

**验收（§2.48）**：回归 **10855/10855** 全绿（新增 2 条：修理单位在无节点铁路格可卸、在非铁路格仍拒）；判据白名单 348 → 345（铁路修理三条出列），"测试也没有"仍为 0。HEAD 链续：`1e42f70` → `94f0972`（铁路修理）→ `3d4af1c`（用例）→ `b87fc0f`（白名单）。

**苏军特殊卡车延补队（§2.49）**：12.7 的延补队接续照斯摩棱斯克已验收的那套走——`supply_network._connects_extender` 按延补队的印值 MP（`reach(hex, range, mobility)`）判回连，接上后把相邻铁路格纳入，`supply_position` 只把地图上带 `extender` 的算子交给它。第三冬在这之上只多一条专规 3.6，本轮把它落下来：

- **枚数**：苏军不得按 12.7 常规使用卡车延补队，只有两枚 STE。`extender.ste_limit` 缺省 2，作品数据可覆盖；未在地图上的 STE 记在 `state.steHolding`（`ready` / `moving`），在地图上的就是 `units` 里带 `ste` 的标记条目，两边相加恒为 2。
- **移动方式**：只有一条通道。本方**移动阶段**把地图上的 STE 取回 Moving 区；本方**清理阶段**由 Moving 转 Ready；之后的本方**移动阶段**从 Ready 区部署到盘上任意格。Moving 区的当回合不能重新部署。选择格时菜单出"部署特殊卡车延补队 → 该格"，选 STE 时出"取回特殊卡车延补队"，两行都只在自己方的移动阶段出现。
- **进格回箱**：轴心战斗单位进入 STE 所在格，即刻把它放回 Moving 区，与 12.7d–f 的"崩溃到有补给的格"分流——STE 不崩到别的格，也不按普通运输队被夺取（`capture.resolve_entry` 先把它挑出来走回箱，再从夺取骰的候选里剔除，历史记 `steReturned`）。
- **禁转运输点数**：`ste_may_convert_to_transport` 对苏军返回假；STE 带 `isExtender`，在 13.2c 的合并口径里本来就不能与运输点数合并。
- `_append_extender_menu` 对 `ste` 条目直接返回，避免玩家从 12.7 的崩溃入口把 STE 当普通延补队用。

**验收（§2.49）**：回归 **10886/10886** 全绿（新增 31 条断言：枚数与初始 Ready、部署/落点校验/阶段与席位门禁、按 20MP 进补给事实、取回后当回合不得重部署、清理阶段转 Ready、轴心进格回箱、夺取不进窗口、合并口径拒绝）；层界、剧本数据包、判据接线（345 条）全绿。HEAD 链续：`ddfc354` → `8601bef`（STE 实现）→ `65f9d27`（用例）。

**航空域判据接线（§2.50）**：R1 剩余白名单里航空域是最大一块。本轮只做"作品层已经有等价判断、只是没调通规集"的那几条，把隐式条件换成一次显式调用，行为不变：

- **防空是否影响这类任务（14.4a）**：`_resolve_air_mission` 原来靠 `strike == null and patrol != true` 早退——轰炸/扫射/破路必有 `strike`，空运/空投/转场只在敌巡逻区内才带 `patrol`，扫荡提前 return，拦截不走这条路径，四种情形恰好与 `AirMission.flak_affects` 的表一一对应。现在直接调该判据。
- **防空命中（14.4e）**：`两骰 + 修正 ≥ 11` 的阈值原样写在作品层，改为 `AirMission.flak_hits(dice, modifier)`。
- **可拦截（14.5）**：`_offer_interception` 原来只按"有巡逻战斗机就有拦截候选"出 `step`。现在先调 `AirInterception.interceptable(kind, 在巡逻区内)` 再要求候选非空，两者都不成立才直接结算——与原来的"候选为空就结算"等价，但"哪些任务可被拦截"这一条归通规。
- **扫荡目标（14.6）**：扫荡必须打有 Active 敌机的敌方机场，原判断写成 `active_at(...).is_empty()`，改为 `AirInterception.sweep_target_ok(数量)`（短路顺序保持不变，非 hex 目标不会去查基地）。
- **同格每阶段轰炸次数（14.7）**：原来用 `barrage_segment and fired.has(hex)`，而 `barrage_segment` 就等于"barrage 或 trainbusting 属炮击段"，与 `AirMission.bombing_hex_limit_per_phase` 的 1／-1 表一致；改为调该判据，低空扫射的 -1 由通规集显式给出。

**没接的**：`base_active_ok`／`active_base_capacity` 只是把已有的 `Airbase.active_capacity` 再包一层，接过去反而让底层那条从"生产引用"掉回"仅模块内"，净收益为零，跳过；`air_barrage_deactivates_after`／`air_barrage_preceded_by_interception_and_flak` 是流程声明常量，盘面上没有判点可接；`mission_aircraft_limit` 的作品侧常量本来就取自 `AirMission.MAX_AIRCRAFT_PER_MISSION`。`air_interception` 剩下的 10 条（单机拦截、只拦一次、扫荡机返航即非激活等）目前都由状态机结构保证，没有独立判点，留到下一次逐条落实。

**验收（§2.50）**：回归 **10890/10890** 全绿（补员口径更正后基数由 10886 增至 10890）；判据审计 606 个：生产引用 250 → 254、零引用 356 → 352，"只有测试" 345 → 341、"仅模块内" 11、"测试也没有" 仍为 0；层界、剧本数据包、母版纪律、duplicate-scan（0 候选）全绿。

**扫荡环节门禁（§2.51）**：这是本轮发现的一处**真缺口**，不是等价替换。通规 14.6 原文写"移动环节：战斗机移至敌活跃飞机关基地格并进行空战"，即扫荡只在移动环节；而作品层 `_launch` 的阶段门禁只按 14.2f 的一般口径检查"移动/反应/追击三阶段可起飞"，天气正常时反应与追击阶段也能起扫荡任务——这条通道按规则不成立。现在在天气检查之后补一条：`phase != AirInterception.sweep_segment()` 即拒（`air_mission_phase`）。放在天气之后是为了让"有限飞行"的既有拒绝仍先命中 `air_weather`，不改动既有用例语义。同时扫荡的单机限制改调 `AirInterception.sweep_aircraft_per_mission()`；低空扫射的"只许一架"仍单独判——它属 §14.7d，与扫荡不是同一条款。

**验收（§2.51）**：回归 **10892/10892** 全绿（新增 2 条：反应阶段与追击阶段起扫荡均被拒，移动阶段由既有 `fighterSweep` 用例继续覆盖）；判据审计 606 个：生产引用 254 → 256、零引用 352 → 350（"只有测试" 341 → 339）；层界、图版归属、条款注释全绿。

**§2.51 现状（2026-12-18 订正）**：`81088e3` 已把 `air_operations._launch` 里那条 `phase != AirInterception.sweep_segment()` 门禁删掉——08 的 `_launch` 只按阶段放行，环节细分统一由战役层 `campaign_air_operations.gd` 负责。现在扫荡归环节的判据不写死：`campaign_air_operations.movement_missions()` 读 `AirInterception.sweep_segment()`（§14.6 = movement）决定 `fighter-sweep` 是否进移动环节任务表，`segment_missions(state)`（UI 预筛与 `_launch_checks` 共用）调之。同文件旧的 `MOVEMENT_MISSIONS` 常量已删；`series_air_ops_cases` 的 `sweep_segment() == "movement"` 与 `third_winter_campaign_air_operations_cases` 的段矩阵共同守住两侧。

**任务归属与巡逻区半径（§2.52）**：两处"读了一份 L1 常量副本、自己算"的写法改成调判据：作品层的 `barrage_segment` 与炮击段目标过滤（`_regular_targets`）原来各读一次 `MISSION_SEGMENTS` 副本，现在都调 `AirMission.mission_segment(kind)`，该副本删除；`air_bases.patrol_fighters` 的 10 格判断改用 `AirMission.in_patrol_zone(distance, true)`，本地 `PATROL_RADIUS` 副本删除。两处都是等价替换，行为不变。

**验收（§2.52）**：回归 **10892/10892** 全绿（基数不变）；判据审计 606 个：生产引用 256 → 258、零引用 350 → 348（"只有测试" 339 → 337）；层界、剧本数据包、母版纪律、duplicate-scan 全绿。

**09 移动规则收口（§2.53）**：`kirovograd_turn.gd` 里 `check_move` 是一份 76 行的移动校验副本——阶段、算子资格、天气、燃料、敌方阻挡、最低移动、ZOC、横渡全部自己写了一遍，且比 L2 `campaign_movement.check` 少了战略模式 ZOC、渡口容量、要塞城不得移出、进击/反应段等分支。任何一项在 L2 改进，09 都不会跟随。现在 09 只保留自己的专规是非（29 坦克军未解放不得移动），其余交 `campaign_movement.check`；往返形状做三处适配：`opening.units ← state.units`（09 的回合骨架以 `units` 为准）、`movementSegment = "movement"`、`groundMovement.moved ← state.moved`。失败时把 L2 的 `errorMessage` 折回剧本层既有的 `errorCode / message` 形状，视图与 `_move` 不用改。

顺带删掉因此失效的死依赖：`TerrainCost`、`CampaignSupply` 两个 preload 与只被旧实现使用的 `_ground` / `_hex_set`。文件 359 → 288 行。

**KG 标记身份（数据核实，不改数据）**：用户给出素材 `TTW1 S5 R13 C09` 及其余七张（S5 R13 C10、S5 R14 C09、S5 R14 C10 的正反面），逐张核对为 **KG Breith / KG Hube / KG Balck / KG Vorman** 四枚具名标记，与九个数据包 `opening.kgMarkers` 里已有的四枚同名条目完全一致，故数据不改。此前"扫描件无法证实四枚归属"的欠账到此结清；2.4e 的实现（3 RE + 一个连、同格即成员、反应阶段掷骰取半、2T 补给、最后一单位被消灭即回池）在 `campaign_kampfgruppe.gd` 已按原文落地，未发现与原文冲突的额外限制。

**验收（§2.53）**：回归 **10892/10892** 全绿；09 四个用例组（火炮、要塞、开局冒烟、工事）全部通过；判据与白名单不变（本次不动判据引用）。

**最小移动统一（§2.54）**：08 与 campaign 两套地面移动实现里，6.1c 只有 campaign 有。08 的 `ground_move.check` 原来在"本格成本超过剩余 MP"时一律拒绝，即 MP 不足时连一格都走不了；通规 6.1c 是"即使 MP 不足也可移动一格，但不可突袭、不可违反模式限制、不可进入禁入地形"。现改为：首步（`index == 0`）且不是续行、不是空运后半程时可以耗尽剩余 MP 进一格，且必须停在该格——多步路线的首格与续行仍按原样拒绝。判据抽到 L1 `ground_activity.minimum_move_step(index, started)`；`campaign_movement` 原先内联的 `index != 0 or spent > 0.0` 也改调同一条，两处不再各写一份。6.1d 双向性两边都没有代码判据，这是对的——它约束的是格边数据本身（两向成本一致），`edge_key` 与地形表已保证，不需要再加判点。

**08 分发的性质（本轮核实，不改）**：`scorpion_match._dispatch` 的 130 行是"命令名 → L2 模块"的路由加五条会话级挂起守卫（待决夺取、残部、撤退、拆分吸收、空军任务），`_combat_command` / `_combat_result_command` / `_resolve_combat_command` 共 75 行是同一形状的战斗路由与待决窗口续跑（把规则层的 `pending` 存进 `pendingCombat` / `pendingRetreat`，下一次只补落点或路线）。这些是交互层职责，不含规则判定，所以 08 的厚度来自"命令种类多"，不是规则副本——批次 B8 里"把分发上收 L1"的必要性因此下调。

**两套移动实现仍存的差异（§2.55–2.58 后的实况）**：取费已统一到 `terrain_cost.step_cost`（08 与 01–07 共用，含 6.1d 双向性）；燃料条件两边同为"战斗单位"；阻挡两边都只认敌方战斗单位格。08 走 `terrain_cost.step_cost` 并带 trainbusting 加 MP；campaign 仍独有沃尔加渡口与渡口 3 RE 容量、要塞城禁移出、`movement_must_stop` 统一收尾。战略模式两边都有：08 用 `strat` 布尔 + `ground_move` 校验（原始敌方 ZOC、trace 收尾），campaign 用 `mode == "strat"` + `movement_profile`——同一规则的两种表示，尚未统一为一个判据。

**验收（§2.54）**：回归 **10895/10895** 全绿（新增 3 条：首步 MP 不足仍可进一格、只耗尽剩余 MP、不能借这一格连走两格，落在 `move_menu_cases._minimum_move`）；判据审计新增 1 条（`minimum_move_step`，生产引用 2）；层界、图版归属、条款注释、剧本数据包、母版纪律、duplicate-scan（0 候选）全绿。

**专规地形表收成一个入口（§2.55）**：`terrain_cost.gd` 一直有两个取费入口——08 用 `step_cost`（查出发格与目的格、含 6.1d 双向性），01–07 用 `campaign_ordinary_step_cost`（只算目的格、手工剔除 Village 再拼格边）。表本身只有一份 `TEC`（Axis Player Booklet p.8），分歧在取费口径。现在删掉后者：`campaign_movement` 的普通步、`campaign_front_barrage` 的可达 BFS、`campaign_trace_step_cost` 全部改调 `step_cost(graph, from, to, mobility, weather, true, data)`。Village 在 dry/freeze/mud 三张表里都是 `[0,0,0]`，格子取"最贵"，所以原来那句"剔除 Village"与保留它数值等价，删掉不影响任何一条边。

**这一步收出来的是 01–07 的 6.1d 缺口**：通规 6.1d 双向性要求"A→B"与"B→A"都成立，即出发格对该机动类型必须可进入；旧入口不查出发格，等于允许从卡车根本进不去的格（Mountain、dry 的 Swamp、mud 的 Woods/Forest）往外走。改调 `step_cost` 后这类移动一律不可达，与 08 一致。

**夹具处理**：`dnieper_cases` 的三条全边比对（dry/freeze/mud 各 76,929 条）改调 `step_cost`，并对"出发格对该机动类型不可进入"的虚拟边跳过——真实盘面不可能停在那类格。跳过数 dry 3,686 / freeze 1,904 / mud 3,686，其余 73,243 / 75,025 / 73,243 条仍与 TS 基准逐条相等。这说明 TS 源头的这套基准同样没做 6.1d，不是本轮引入的偏差。

**验收（§2.55）**：回归 **10895/10895** 全绿；层界、图版归属、条款注释、剧本数据包、母版纪律、duplicate-scan、clause-coverage（447/451）全绿；判据与白名单不变。

**燃料口径对齐 12.5a（§2.56）**：通规 12.5a 原文是"**履带/卡车 MP 的战斗单位**移动前必须补给燃料（即使移动 1 格）；其他无需"。08 的 `ground_move` 按这条判 `combat == true and mobility != "leg"`；01–07 的 `campaign_movement` 只判 `mobility != "leg"`，把 12.5a 里"战斗单位"这个限定丢了。01 包 824 枚单位里有 49 枚卡车（31 枚 land + 18 枚 transport）是 `combat = false`，08 包 155 枚里有 8 枚同型——这些纯运输/非战斗卡车按旧口径每次移动都被要求先加 1T，属过度限制。现在 campaign 的条件收窄为 `unit.get("combat") != false and mobility != "leg"`，与 08 一致。

**验收（§2.56）**：回归 **10896/10896** 全绿（新增 1 条：把同枚履带单位置为非战斗后，未加油不再被 `movement_fuel` 拒）；层界、剧本数据包、母版纪律、duplicate-scan 全绿。

**去掉 08 的"敌方补给源格阻挡"（§2.57）**：`ground_move.check` 有两个阻挡源——敌方战斗单位占据格（`SupplyPosition.position.enemyCombat`）与 `data.view.supplySources[敌方]` 整排补给源格。后者没有出处：通规 6.3 只写"单阶段只有一方移动、卡车 MP 遇未抵消 EZOC 必停"，4.5/9.x 禁的是"敌方战斗单位占据的格"；TTW 专规 2.1a / 3.1a 只定义补给源归属与转换日期（B2.35 等），没有一条禁止进入敌方补给源格。08 数据里苏军 13 个补给源有 12 个没有任何战斗单位驻守，这条分支等于凭印值位置造了一条 12 格宽的禁入线，而进格夺取本来由 `capture.gd` 处理。

现在删掉该分支，只保留敌方战斗单位格阻挡；测试辅助 `_blocked_hexes` 同步只算敌方战斗单位，新增断言"敌方补给源格不阻挡进入"（取苏军补给源中无单位驻守的一格，跳过 `s1.14` 那种有苏军单位的情况）。

> **2026-12-15 订正（S08 专规）**：本条结论只适用于通规与其他 TTW 剧本；S08 剧本册 p.53 另有 `Units may not enter enemy map-edge supply source hexes (however, they may be barraged).`。08 的 `ground_move.check`、`overrun.check` / `continue_check`、`retreat` 路径/手动路线/逐格执行，以及战役层 `campaign_combat._retreat_path` / `_retreat_step` 现按 `scenarioId=08-korsun-pocket` 恢复图缘补给源禁入；其他剧本仍按 9.12f/9.14 允许穿越非战斗补给设施。原 §2.57 的“不阻挡进入”断言只保留给非 S08 场景。

**验收（§2.57）**：回归 **10897/10897** 全绿（新增 1 条）；层界、剧本数据包、母版纪律、duplicate-scan 全绿。
**给 08 补战略模式（§2.58）**：TTW 专规 3.5c 明确"苏军 RVGK 用 Strat Mode（OCS 5.8）判定可进入箱"，但 08 的 `set-ground-mode` 只做战斗面↔移动面，专项规则在 08 走不到。5.8 原文四条：战略模式必须移动面朝上、2 倍 MA、可不沿道路；AR=0、不可射击/战斗、不得进入 EZOC。

四处接线：①L1 `ground_activity.allowance` 的标记序列加 `strat`（`dg → strat → exploit → reserve`），移动力系数由 `modes.ground_mode_movement_factor` 给出 2.0；②`supply_position.position` 的返回字典新增 `enemyZoc`（原始敌方 ZOC，不带友方抵消），并新增 `trace_network(state, side, data)` 把 08 接到与战役层同一个 `supply_trace.network_for`；③`ground_mode_actions` 接受 `face == "strat"`（投影到移动面并写 `strat=true`，换回战斗面/普通移动面时清标），`RUNTIME_KEYS` 补 `strat` 以免投影丢掉标记；④`ground_move.check` 在循环内加"战略模式不得进入原始敌方 ZOC"、在循环后加"须在有 trace 的格结束"，两条都只在 `strat == true` 时生效。视图侧在战斗面未移动算子的菜单加"进入战略模式"项。

**为什么看原始 ZOC**：campaign 层的注释口径是"§4.5b、§5.8a：友方抵消不解除战略模式的原始敌方 ZOC 限制"，与卡车移动"遇未抵消 EZOC 必停"不同——这是 5.8 特意收紧的一条，故 08 也用 `enemyZoc` 而不是 `unnegatedEnemyZoc`。

**未显式校验的两条罚则**：5.8 的"AR=0、不可射击/战斗"目前只靠"战略模式必然在移动面、移动面不能攻击"间接挡住，没有在战斗/炮击入口再断开一次。战略模式在两处是两种表示（08 的 `strat` 布尔 vs campaign 的 `mode == "strat"`），统一成一个判据留到后续。

**验收（§2.58）**：回归 **10905/10905** 全绿（新增 8 条：战略模式 MA 翻倍、原始敌方 ZOC 禁入、trace 收尾、非战略模式不受该条限制、换面接受战略模式、投影写标记、换回战斗面清标、08 原始 ZOC 集合与 TS 对照一致）；层界、图版归属、条款注释、剧本数据包、判据接线（337 条白名单不变）全绿。

**盘上模式状态收成一处（§2.59）**：08 的"盘上算子 → GroundModeState"折算有三份实现——`combat_terrain._ground_state`（战斗侧，认 `mode` 字段）、`barrage._ground_state`（炮击侧，缺 `mode` 与 `strat`）、`reserves._mode_state`（预备侧，用 `reserve != null`）。三份都不认 08 新加的 `strat` 布尔，所以战略模式单位防守时 AR 仍按印刷值算——5.8 的"AR=0"在 08 不生效，这是 §2.58 只接移动侧留下的真缺口。

现在只留 `combat_terrain._ground_state`：`barrage` 与 `reserves` 的副本删除、改为调用它；它在 marker 判定里加 `strat` 布尔，并把 `reserve` 判定从 `== true` 改成"存在且不为 false"——08 的联席字段是字符串 id（`"setup:land:id:2073:1"`），旧的布尔判据在 08 恒假，之前是 `reserves` 自己那份 `!= null` 在兜着。顺带踩到 GDScript 的坑：`Variant != false` 对不同类型会抛 "Invalid operands 'String' and 'bool'"，必须用 `is bool and == false` 的短路写法。

**验收（§2.59）**：回归 **10908/10908** 全绿（新增 3 条：盘上状态识别战略标记、战略模式单位不能攻击、AR=0）；层界、图版归属、条款注释、剧本数据包、判据接线、duplicate-scan（0 候选）全绿。

**战略模式进入的门禁补齐（§2.60）**：`set_ground_mode` 调 `can_switch_mode` 时把战略模式折成了 `to = "move"`，于是 5.8a（不可在敌方 ZOC 内进入战略模式）与 5.8c（运输点数不能进入）两条在 08 都不会触发；同时也没传 `inEnemyZoc`。现在 `to` 直接传 `"strat"`（朝向仍 `"move"`，满足 5.8 的"必须移动面朝上"），并在 `face == "strat"` 时用 `SupplyPosition.enemy_zoc` 算出该格是否在原始敌方 ZOC 里，作为 `inEnemyZoc` 交给通规判决。作品层仍然不写自己的门禁。

**验收（§2.60）**：回归 **10909/10909** 全绿（新增 1 条：敌方 ZOC 内的轴心单位进战略模式被 `can_switch_mode` 按 5.8a 拒）；层界、剧本数据包、判据接线全绿。**战略模式判据统一（§2.61）**

通规 `modes.is_strategic(unit)` 用布尔型 `strat` 优先识别当前模式，缺省时兼容旧记录的 `mode` 字段。08 与战役移动、补给阶段、铁路装运、战斗与炮击、KG 和 HQ 都通过同一判据读取，视图沿用规则结果。混合字段的记录在退出战略模式时会清除旧标记。两种数据形状都验证了战略移动力，HQ 断言覆盖布尔值为 true 和 false 时与旧字段的优先关系。

**09 扣留和固定格增援（§2.62）**

`09-opening-data.json` 声明 29 坦克军的标记、定义名前缀、释放半径和增援入场格。L2 的 `formation_hold.gd` 判断指定格占领与敌方战斗单位进入半径，`fixed_reinforcements.gd` 提供待落位名单、固定格校验和算子装配。回合流程和增援菜单共用同一数据。剧本回合脚本从 288 行降到 139 行，新断言覆盖占领指定格和敌军到达配置半径内外的释放条件。实包仍使用 5 格半径和 D13.23 入场格。

**航空判据接线（§2.63）**

在 08 的现有动作中接入 7 条通规判据，分别用于单任务机数上限、同阶段单机出动限制、空战前最低留机数、不可二次拦截、防空再损失、近距离轰炸横移和空军轰炸补给成本。白名单 337 → 330。判据审计共 608 条，267 条有生产引用，330 条只有测试，11 条仅模块内使用。

其余航空白名单条目的保留依据如下。

- 拦截的单机应答、阶段可用性、获胜保留 Active 和同阶段再次出动由任务状态与回执结构约束。同格可再次扫荡、扫荡后返航失活也由现有流程处理。
- 空军轰炸的拦截与防空先后、结算后返航失活和炮击兵力来源由任务流程约束。
- 空军基地容量走 `airbase` 的生产判据。`air_mission` 的两个容量接口留作通规测试。
- 低空扫射的 TTW 入口根据单机与印刷机型资格放行。战略轰炸机的三条约束留在通规，当前 TTW 航空档案未提供这一类别。
- 空运失步后按剩余飞机的减损面重算运力。通规中的整数减半判据缺少可直接替换的生产调用。

**修复提前退出的回归用例（§2.64）**

接手基线与首轮改动的脚本错误逐条对照一致。修复了战役引擎夹具、02–07 开局烟测、命令回执和结算明细的读取路径，恢复相应断言。02–07 的烟测通过两方初设与首回合天气判定，覆盖范围止于开局。

**验收**

完整回归 10982/10982，较接手基线多执行 73 条断言，其中 6 条为新断言，67 条为恢复执行的断言。基线的 18 条脚本错误已消除。层界、剧本数据包、母版纪律、判据接线、重复扫描和条款覆盖检查全部通过。01 短程回合链与接手基线一致，147 步到第 2 回合预回合。

**09 的反应、战斗与进击接线（§2.65）**

09 的初设确认步骤可放置预备标记。玩家回合进入移动或补给后，侧栏与棋盘菜单复用战役投影，反应时交给非行动方，炮击地形和战斗结果交给当前应答方。战斗、进击和清理由共用阶段推进，旧记录的顶层盘面与共用模块写回的 `opening` 盘面同步。测例通过预备释放和实际移动、带补给的地面战斗、待决结果结算与换边。

**09 的固定补给、炮兵与空援（§2.66）**

依据剧本手册 p.62–63，苏军在增援阶段选择有资格的 HQ 接收当回合补给，轴心在收口时由第 8 集团军 HQ 和在图的军 HQ 各获 1SP。七枚开局 HQ 的投送数据从已有印刷档案补齐，固定格到达的战斗单位从同一档案取得攻击资格和 AR。轴心炮兵折扣参与实际扣费，回归用印刷炮击表的 3T 栏验证实扣 1T。盒外空援可打图内目标并免费整备，按有限飞行只在本方移动射击环节使用，轴心截止第 5 回合，苏军截止第 3 回合。

**09 的回合及终局（§2.67）**

双方清理完后按五回合日期推进，全程封冻、有限飞行，第 2 回合起复用通规先手判定。第 5 回合双方清理后，按首次解放、终局控制、具名编队战损与轴心 HQ 计净 VP，判定四档胜负。留在盘面字典中的阵亡算子以空格号和阵亡标志保存，续档保留计分及命令序号。实包短程验证包含轴心预备释放与移动，并走到 1944-01-08 的第 2 回合预回合。

**预备判据与轨距核对（§2.68）**

通规统一识别布尔和字符串预备标记，ZOC、08 铁路旁 HQ 卸载资格与模式折算复用该读法。

- 03 的 966 条铁路边全部标为标准轨。Vinnitsa 的 A41.12 没有铁路边，A42.11 和 Uman 的 A58.1 有印刷铁路，但 03 数据包的轴心补给源为空。城市卸载容量为 0 的原因需要连同轴心补给源与入场规则一起核对。
- 05 与 06 分别有 539 和 417 条铁路边，全部标为标准轨。手册明确列有苏军宽轨铁路端头。按印刷端头与错轨标记截断后，05 的拓扑仍可触及轴心补给源，06 则无法连到列明的 C31.29。逐边补录前需要核实这些分支。
- 09 有 78 条印刷铁路边，西、东两侧铁路补给源分别是 D1.26 与 D31.26，与手册描述相符。双方铁路运力为 0，铁路追溯仍缺逐边初始轨距。

**验证**

完整回归 11028/11028，新增 46 条通过的断言。分层、数据包、母版纪律、判据接线、重复扫描和条款覆盖检查通过。判据白名单仍为 330 条。09 使用实包从初设标记预备、在反应阶段释放并走子，54 步进入 1944-01-08 第 2 回合预回合。第五回合终局用例验证结算、重放和续档。01 短程仍是 147 步到第 2 回合预回合。
