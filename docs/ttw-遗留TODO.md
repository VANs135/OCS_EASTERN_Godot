# 第三冬遗留 TODO

2026-12-13 合并，2026-12-15 复核后更新。原四份清单（`2026-12-01-下一步计划`、`2026-12-03-第三冬通规上移TODO`、`2026-12-07-第三冬专规接入核查`、`2026-12-09-第三冬专规代码审查TODO`）的条目已 99% 结清，只剩下面「仍开放」这几项，所以合并成一份。历史原文取 `76f3997` 的 git 版本，逐条过程见 `D:\OCS\备忘录\2026-12-11-第三冬规则复核待修清单.md`。

## 一、仍开放

1. **九个剧本逐个从正式开局验收到结局**（唯一延续下来的硬项）。
   阶段审计已 9/9 跑到 `ended`，但实盘的移动、战斗、增援、随机事件与中途存读档仍待补；只跑审计脚本不算数。建议先 01（最大盘面）与 07（无 RVGK、全程进攻姿态），再 08/09。
2. ~~07 与 09「不掷补员」没被执行~~（2026-12-13 **已结清** `4fbbfd9`，同日按阵营改正）。
   落地：新增 `campaign_scenario_flags.gd`（只读 `view.scenario`，`after_supply_segment()` 决定补给段后去补员段还是重建段）；补给段 4 处推进、`_complete`、`_skip`（含 `SKIP_SUPPLY` 分支）全走它；`_roll_main` 无表返回 `campaign_replacements_none`；视图不再给按钮；旧存档停在补员段时可直接放行。用例 `tests/cases/dnieper_no_replacements_cases.gd`。
   **口径按阵营，不是按剧本一刀切**（原文 p.49 苏军块 `There are no Replacements at all`、p.51 轴心块 `1 Pax and 1 Alert unit per turn`、p.52 增援 `5 Apr 44 … Roll a die to see how many AR5 Eq arrive`）：07 只有苏军无补员，轴心保留 `fixedPax: 1` 与 5 Apr 起的 AR5 Eq 单骰（1-2／3-4／5-6 = 一／二／三），双方都不掷 1.7a 主表、不用 RVGK；09 双方都无补员。包字段 `noReplacementSides: ["soviet"]`（兼容旧布尔 `noReplacements` = 双方挡）。
3. ~~运行期桥层缺两层~~（2026-12-13 **已结清** `fff26e9`、`08462f5`）。
   `scripts/rules/series/terrain_cost.gd::step_cost` / `trace_step_cost` 增加末位可选 `overlay`（缺省空，现有调用不变）；新增 `works/third-winter/rules/campaign_bridges.gd` 按这一步现算：13.8a 资格（指挥部/工程兵、战斗面、非预备，DG 朝战斗面也算）、13.8b 大河降小河/小河降无额外消耗（只对友军进出该格生效）、1.5 舟桥对相邻 major/minor 格边出 track 桥（离格或翻面即消失，印刷桥与伏尔加级不参与）。接入 `campaign_movement` 两处取费；overrun 不加 overlay（13.8b 明文）。
   追溯口径（12.3d「6.1 节包含的所有移动限制都适用」）：舟桥是图上桥，追溯可过；13.8b 只管单位进出，追溯不吃降档。用例 `tests/cases/campaign_bridge_cases.gd`；05 `A19.34` 三条 minor 边实图核对通过。
   实测影响（01）：苏军舟桥 9 枚（D48.27／D48.30／D50.11×2／D49.6／B34.8／B17.17／B12.16 等）成桥后，开局在补给从 489/491 变为 491/491，`D48.27→D53.25` 的轮式距离与 `D47.22→D50.27` 的履带拖取都落回 5 格内；摘掉舟桥则全部回到旧值，可确认差异只来自 1.5。
   **其余取费点（2026-12-14）**：08 的 `ground_move`（移动）、`retreat`（9.12 无计划移动）、`kessel`（2.3a 正常地面移动）、`remnants`（2.4d）、`combat` 攻击可达性（13.8b 末句，overrun 仍空表）与战役 `campaign_rvgk._reach_within`（5.8 战略不限于沿路）全部接上同一 overlay。08 单位只带 `definition`，资格回落到 `view.catalog.definitions`；`occupied` 兼容 `kind=="playing"` 的顶层 `units` 与战役层 `opening.units`。`overrun` 依 8.1c 明文不加；`campaign_hedgehogs` 建造半径与 `campaign_front_barrage` 指挥半径是距离度量，不接。用例 23→33 条，含 08 实库 `s3.16→s3.17`（leg 1.0/2.0、wheel 3.0/6.0）。
   **13.8b 例外与其余四项（2026-12-14）**：`overlay_from/overlay` 加 `moving` 与 `_own_bridge`——工程单位切移动面失能后，仍可用自己的桥离开所在格；08 `ground_move`、战役 `campaign_movement` 与战役 `_retreat_terrain_ok` 传 unit（撤退也是离开该格），08 `retreat`（临时投影）与各 `combat` 攻击可达性不传。战役撤退补 9.12 禁入地形、`null`/`"all"` 判禁入与 `end_distance_ok`（`campaign_combat.gd::_retreat_terrain_ok/_retreat_path/_retreat_step`）；无路时按 9.12 原文消灭，但按 9.12c 先分单位：整组无共同路线时只消灭自身也无路的单位，有路单位继续成组/单独撤退（`Losses.apply`），不再整组连坐。08 层同步：`retreat.gd` 逐单位探测无路者，只消灭真正无路的单位，其余按 9.12c 重选共同路线；战斗单位 `StepLoss.apply` 进死人堆，非战斗单位直接入死人堆；`_passable` 把 `"all"` 字符串地形判禁入。thaw 期跳过地形。冻河按 13.8b 适用并补断言。工事半径改为 2 点腿式 MP 预算（森林/崎岖 1 格、沼泽/山地到不了，移除"穿友军格"限制）；方面军指挥半径按 3.3a-E 只吃 1.5 舟桥（`with_engineering=false`）。
4. ~~**4.5 系列可选规则**：21.2 比例损失、HR-7 炮兵因子~~（2026-12-14 **已结清**）。
   两条都做成默认关闭的系列选项，走 `seriesOptions`（`scripts/rules/series/ruleset.gd::OPTIONS`），开局前在菜单「对局选项」页勾选，进入对局后锁定；`state.optionalRules` 只放 4.1–4.4 专规可选。
   21.2：`scripts/rules/series/combat_terrain.gd::strength` 在多军力单位有损时按 `round(战斗值 × 当前军力 / 印刷军力)` 取整（通规 4.1 半上取整），并替代 9.11d 的减半；炮兵师防御与独立 RE 炮兵不走该分支。战役 `campaign_combat` 与 08 `combat` 都把开关写进战力事实。
   HR-7：`barrage_resolution.volley_strength` 接受 `firingFactors`（1..印刷轰炸值的整数），未启用而传因子、或独立 RE 炮兵再叠因子一律拒绝；战报的 `batteries` 记 `{id,re,factors}`，`barrage.gd`（08）与 `campaign_combat` 炮击都透传；炮击菜单（`dnieper_menu`）给单门选中的炮兵加「本炮打 n/total 因子／恢复全 total 因子」两行。
   用例 `tests/cases/series_optional_rules_cases.gd`；缺省两开关关闭（`series_ruleset_cases` 断言三键缺省值）。
5. ~~专规 4.0 整节都是可选规则~~（2026-12-14 核对原文后改写：4.1–4.4 已全部实现为开局前勾选、默认关）。4.1 Operation Margarethe（可选部队进场；部队真正上场时给苏军 +2 VP，Lvov 或西缘 10 格内；01/02/03/05 包内 `optional: "4.1"` 数据齐）、4.2 Jansen 1T 编队加油、4.3 第聂伯桥头堡（每回合 6 步兵 RE、跨伏尔加级「All」、战斗值 1/4）、4.4 山地单位 AR+1（`SpecialRules.mountain_ar_bonus` 接战役战斗）。4.2 的开关随 `opening.optionalRules` 带进 08/09 开局状态。剩下只有 4.5 指向的 21.2 / HR-7，并入第 4 项。
6. **克里米亚与 TFB 的同类条目**：低优先，等第三冬收尾后再继续（含 `works/linked-campaigns/rules/third_winter_crimea.gd` 的 `KHERSON_NEAR/FAR` 两位行号写法）。

## 二、观察项的核对结论（2026-12-13）

三项都查过代码链路，修法与断言写在 `D:\OCS\备忘录\2026-12-13-第三冬观察项修正TODO.md`；三项现已全部结清（07 苏军无补员／轴心 1 Pax+AR5 Eq、桥层两层、seam 补值）。

- **RVGK 入盒候选的性能缺陷**（2026-12-13 **已结清** `5a9ee89`）：`CampaignRvgk.`*`strat_reachable` 原先对每个候选单位重建整张补给网、并在数组上线性扫 Dijkstra 最小值，01 增援界面渲染 >1h 不返回（整树回到 `65616c8` 同样卡死，属既有缺陷）。改为 `reach_context()` 一次算好 graph/neighbors/blocked/weather/trace，战略走位换二叉堆有界 Dijkstra，单模块降到约 90 秒；规则口径不变。

- **地图库 D 34/35 的 `seam_dup_of` 为空**（**已补** `4554540`）：`p50_build_db.py` 用 4.0 px 阈值配对，D↔B 实测 5.7–5.8 px 未命中；`q230_seam_dedupe.py` 另按 70 px 写 `seam_twin`/`seam_primary`，所以 D 侧只有 twin。已按 twin+primary 补齐非主侧的 `seam_dup_of`（源库与仓库快照各 +124 格），248 对孪生格 terrain 逐对相等、twin 互指、0 异常；引擎不读 `seam_*`，属数据卫生。
- **其余「无消费者」字段是冗余不是缺口**：`view.scenario.fortresses` 与 `opening.fortresses` 重复；`missionHexRestriction` 由 2.2c 的「无 Luftflotte HQ 即放行」自然覆盖；`offMapAir.hexes`（07）与 `opening.airBases` 的免费整补登记互重；`mapMarkers` 的 Railhead / RVGK / Wrong Gauge / Special Truck Extender 分别由 `opening.railheads`、`opening.rvgkMarkers`、逐边 `mapGraph.railGauge`（14 个错轨格号的铁路边全为 `standard`）、`transport.json::specialExtenders` 承载。`Pontoon Track Bridge` 标记按 1.5 原文只是 play aid。

- **9.14f「场外空军盒算不算友方空军基地」（2026-12-14 按原文定案）**：算。1.3 原文 `The Axis player has an off-map air base in Rumania`，盒就是空军基地，9.14f 的「任意友方空军基地」自然覆盖它，但盒有归属与距离：轴心只有罗马尼亚盒（对 C 图西缘任意格计 10 格），苏军只有剧本配了 `offMapAir` 的离图基地（06 p.43，东缘外 10 格）。`Capture.air_destinations` 不再无条件附 `off-map-air`：按阵营取盒、按 1.3／06 口径量盒距、与地图格基地一样受 2 倍印刷航程约束；盒距算不出来（08 切片图没有 C 图边缘）时沿用旧口径给无归属的盒外落点，不编造 `box`。落点带 `box` 后 `_destination_allowed` 按盒比对，罗马尼亚盒与苏军东侧盒不能互顶。用例 `third_winter_rumania_air_box_cases` 24→29（轴心 10 格内可取、11 格不可取、苏军有／无 `offMapAir` 两态）。
  **08 苏军盒这条观察项已撤销（2026-12-14 按剧本原文定案）**：剧本手册 `TTW_Scenarios.pdf` p.53（Scenario 8 *Korsun Pocket: Scorpions in a Bottle*）Special Scenario Rules 原文 `Both sides may base air units off-map. These off-map boxes may refit aircraft for free, and air units may reach any part of the scenario map (but do not gain a Short-Range Barrage Modifier (OCS 14.7c)). … Air units in an off-map box do not have a Patrol Zone.` —— 08 本就是双方都有盒外空军盒，苏军转场入盒合规，`scorpion_view` 的无条件 `base-transfer` 与 `air_cases` 的断言都成立，1.3 只讲轴心的罗马尼亚盒并不排斥剧本自带的双方盒。随之确认两点：08 盒对剧本图任意格没有航程限制（`AirBases.in_range` 在未配 `borders.rumania` 时直接放行，与 p.53「reach any part of the scenario map」一致）；盒内飞机不产生巡逻区（`AirBases.patrol_fighters` 只认 `based_at` 为地图格的飞机，盒内机天然不入 14.5）。

- **9.14d 崩溃落点剔除原格 + 兜底分支补断言（2026-12-14）**：原文（`_ocs_v43_clean.txt` L1528–1535）要求「位移到该延补队特殊拖取距离内的任意格中，前提是该格此时拥有追溯补给」，末段另写明「如果不存在『合法』格，则无法进行崩溃。此时应在原格内不动，将延补队翻面，让它根据 9.14c 的规则进行夺取的判定」。原实现把原格（格距 0）也算候选，等于崩溃可以原地与进格敌军同格、且 9.14c 兜底分支实际走不到。现 `SpecialCombat.extender_displacement_candidates` 与 `resolve_extender_collapse` 都剔除 `extender.hex`；`series_special_combat_cases` 同步口径并新增「只有原格有补给也按无合法格处理」；`extender_cases` 新增末段用例（清空 `view.supplySources` 并摘掉各单位的 `headquarters`，因为 08 的 Kessel HQ 是自成一体补给源），断言延补队留在原格、翻回普通运输队面、并按 9.14c 进夺取骰。9.14e（环形工事降一级／level 1 夺取后消失）与 9.14d 其余分支此前已由 `08-capture.json` 的 `hedgehog-1/2` 与 `extender_cases` 覆盖，不再列为缺口。

## 三、已结清摘要

- **通规 L1 / 过河 / 补给**：12.x「1 SP = 4T」口径已全库统一（01–07 合计 172/365/262/106/132/139/267 T）；12.3d 离格 ZOC 阻挡、12.3c 相邻投递、12.3a 轮式计距、12.5a 换面支付燃料、12.5c-C 单独单位燃料时效、4.5b 格级抵消债、4.8a/13.6a 超堆叠收口、5.8a 战略移动判定均已落地并有正反用例。
- **专规 L2**：RVGK 全链（接缝距离、起点判圈、盘面落点、入盒与最低保有量、免费油阶段）、2.2a 低空扫射收紧为 Ju.87G/Hs.129、2.2f 反坦克轰炸、要塞宣布、图外空军基地、07 一次性 HQ 转移与进攻姿态、03 泥泞终局与补给源、02 第四乌克兰方面军与 Volga 桥逐边状态、04 重建落任意 HQ、06 补给补漏、盘上标记/吨位/运输点接线，全部完成。
- **4.5 系列可选规则（21.2 / HR-7，2026-12-14 已结清）**：两条都进 `ruleset.gd::OPTIONS`，开局前在菜单「对局选项」页勾选、经 `seriesOptions` 装配，进入对局后锁定，缺省关闭。21.2 走 `combat_terrain.strength` 的比例分支（战斗值×当前军力/印刷军力，按 4.1 半上取整），取代 9.11d 的减半，战役与 08 两层都按开关计算；HR-7 走 `barrage_resolution.volley_strength` 的 `firingFactors`（1..印刷值整数，独立 RE 炮兵不许叠因子），战报记 `factors`，08 炮击菜单与战役炮击都透传，菜单里可逐炮改因子。4.1–4.4 同样在开局前勾选，4.1 在部队上场时才记 +2 VP。用例 `series_optional_rules_cases.gd`。
- **KG 标记池**：按剧本原文重排（01–03 四枚；04 Balck+Breith；05 Balck+Hube；06 Vorman+Breith；07 Breith 在池、Hube 开局在 A27.9；08 Hube+Breith）。09 的原文（原石译剧本手册 p62–64，扫描页无文本层）**没有 KG 标记可用列表**，已清空其 `kgMarkers`；同日把 `marker_table` 的回落语义改成「未声明才给四枚，显式空表就是没有」，并补 09 的 `noReplacements` / `noRvGK` / `noRailCap`（原文：不进行补员掷骰、不使用 RVGK 区域与指示物、双方铁路运力 0）。07 的 `mapMarkers` 重复条目已删。
- **08 子层**：地图数据库按全图重建（城市名/地形/轨级），防空损失待决持久化、Ju.87G 轰炸值按印面改 17/9、Ju.87D 取消低空扫射资格、天气飞行门禁接通。
- **9.14b–f 战役层进格夺取（2026-12-14 已结清）**：新增 `works/third-winter/rules/campaign_capture.gd` 做战役状态与 08 `capture.gd` 的形状适配，复用补给站、运输队、延补队、环形工事、空军基地/停机飞机的既有权衡；接入 `campaign_movement` 逐格进入、`campaign_combat` 战后推进/突袭/撤退、`campaign_rail_transport` 卸货。9.14c 的「哪些运输点数被夺取、哪些被转移」交回原属方：待决夺取排进 `capturePending`，由 `settle-campaign-capture` 逐条结清（窗口未清时其它命令一律拒绝，提交座位与镜头切给原属方）；行菜单按成员的先后排列给「由某一枚优先承担夺取」候选，`Capture.order_candidates` 同时供 08 的临时面板使用。飞机按 9.14f 离开被夺基地、幸存机转 2 倍航程内友方基地并变非激活。`dnieper_movement_cases` 75/75 覆盖补给站、环形工事、空军基地、运输队挂起与结清、越权拒绝、混合队逐枚候选；08 `capture_cases` 121/121（含战报按捕获项索引回写）、`capture_menu_cases` 23/23、`series_capture_cases` 28/28、`dnieper_rail_transport_cases` 77/77、`dnieper_combat_cases` 116/116、`retreat_cases` 147/147。
- **可选规则改到开局前（2026-12-15 复审通过）**：`411833d..da5e28e` 的复审已覆盖菜单、开局请求、桥接、规则读取、08/09 注入与 4.1 记分；未发现当前可触发的本次变更缺陷。`21.2 / HR-7 / 4.1–4.4` 现在都在选剧本前勾选、进入对局锁定；4.1 只在部队真正上场时给苏军 +2 VP，只勾选不记分。旧存档迁移（旧版把 21.2/HR-7 放在 `state.optionalRules`）因当前没有旧档，不作为交付阻塞项；若以后发现旧档，再补续档迁移。
- **通规集静态复核（2026-12-15）**：按 `scripts/rules/series` 逐模块回原文核对，修掉 5 处当前可触发的偏差：
  1. **9.14f 空军基地夺取表按单骰实现**。`capture.gd` 每架飞机只掷 1d6，表却按 2d6 的 `≤6 损失 / ≥7 无损` 设计，导致损失率接近 100%。现改为每架掷两枚骰取和，`SpecialCombat.air_base_capture_loss` 参数改名 `roll2d6`，`resolve_special_combat` 缺 `roll2d6` 直接拒绝；08 `airbase-flip` / `airbase-flip-auto` 夹具按 2d6 重算（掷骰进度 15、两架损失）。
  2. **8.1a 突袭余量被截成整数**。`SeriesOverrun.remaining_refusal` 的 `int(remaining) < int(step)` 会放行 2.0 MP 对 2.5 MP 步费；08 `declare`、`continue_check`、`combat_result` 的余量/已耗也全用 `int` 截断。现统一用 float 比较与扣减，补 2.0/2.5、2.5/2.5、2.5/2.0 断言。
  3. **4.8c-A 敌方非战斗单位被当成移动阻挡**。`ground_movement.plan` 把敌方非战斗单位、补给站、空军基地一律塞进 `blocked`，可攻击单位也无法进格按 9.14 夺取。现只对**不可攻击单位**阻挡，可攻击单位放行；敌方战斗单位仍一律阻挡。
  4. **8.1d 被写成通规级“敌补给源格不能突袭/续走”**。通规 8.1 没有这条；真正禁入的是 TTW S08 p.54「不得进入敌方图缘补给源格（可轰炸）」。现把 `target_refusal` / `path_blocked` 的 `enemy_source` 保留为**作品层可选 veto**，只有 08 宣告端传 `view.supplySources`；通规调用方不传即不生效，其他作品不再被误挡。
  5. **20.0a 折分吸收未校验“本阶段拆出”**。`Breakdown.absorb` 只查 1 RE / 同型 / 同格，普通 1 RE 同型算子可被当拆分单位并回。现要求 `state.breakdownDetached` 含该 ID，并补拒绝用例。
  回归：`capture_cases` + `series_overrun` + `series_ground_move` + `breakdown` + `series_special_combat` 346/346；08 突袭/折分/夺取菜单 69/69；TFB 与克里米亚规则/初设 191/191；`check-layers`、`check-scenarios`、`check-master-discipline`、`clause-coverage` 全 exit 0。全量 `run-tests.ps1` 仍在 `save_resume` 段挂起，未取得完整全量。
- **工程**：仓库清理（`25f8f89`）、格号写法消歧（`6de06e7`）、专规常量去零（`76f3997`）、文档合并（`790b5a4`）。

## 四、验收基线

- 全量 `.\run-tests.ps1`：最近完整绿为 `15822/15822` 通过（`E:\OCS\工作文件\full-reg17.log`，2026-12-13），失败 0，`SCRIPT ERROR` 0；末尾两条 `ERROR: Parse JSON failed`（`native_store.gd`）是故意造坏存档的噪声。2026-12-14 08 层 9.12 无路消灭 +5 条、9.12f 敌补给源 +2 条断言后，`retreat_cases` 模块 147/0 通过；全量运行器仍会在 `save_resume` 段挂起（同前 `full-reg18/19`，单独探针 85/0），未取得完整全量。2026-12-14 9.14d 原格口径改动后模块回归全绿：`series_special_combat` 105、`extender` 25、`capture` 121、`capture_menu` 23、`series_capture` 28、`dnieper_movement` 75、`dnieper_combat` 116、`retreat` 147、`air` 128、`campaign_air_refit` 157、`third_winter_rumania_air_box` 29、`scenario_09_work` 162、`scenario_07_locks` 42，合计 1158 条、失败 0。2026-12-15 可选规则改动（`da5e28e`）的模块回归：可选规则/规则集/炮击/战斗/地形等 1768 checks、08/09/存档/战役 556 checks，均失败 0。2026-12-15 通规集复核：夺取/突袭/地面移动/折分/特殊战斗 346/346，08 突袭/折分/夺取菜单 69/69，TFB/克里米亚 191/191；全量仍挂起。五项门禁全 exit 0：`check-layers`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`（约 269 秒，307 条零引用全在白名单）、`tools/clause-coverage.ps1`（451＝已引用 442＋结构性豁免 9＋未引用 0；2026-12-14 修口径：只算目录内条码，此前把目录外写法也计入已引用而报 449，与 451 的总数不自洽）。
- 跑 `run-tests.ps1` 时把 `OCS_SAVE_TEST_DIR` 指向可写独立目录，否则续档用例会因默认目录不可写而红。