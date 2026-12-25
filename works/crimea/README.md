# 克里米亚专规集

适用《Crimea: Conquest & Liberation》v1.1（2024-06-29）与同日勘误，复用 OCS v4.3 通规。当前入口面向独立 Map F，供后续剧本与回合驱动调用。

## 装配与数据

- 从 rules/ruleset.gd 调用 compile(scenario_overlay, series_tables)。两个参数均可省略。返回值使用通规 CompiledRuleset.veto，各判定带条款号。
- 从 data/map_data.gd 调用 load_map()。成功值提供 hexes、edges、neighbors 和 terrain 字典。对外查询接收 F7.34、7.34、07.34，索引统一用 7.34。几何邻接包含封锁边，由行动裁定决定是否可通行。
- data/map/ 使用独立作「地图判读/out」的 v1.10-20261130 数据。包括 2,304 格、6,547 条边和 18 项地图 TEC 条目。边库在封版后附加了一条空补丁记录，格边的键和字段逐条一致。data/map/snapshot.json 记录导入文件实际校验值。
- data/source/units.json 按 ID 合并 483 条母库算子与数值分库，保留算子图名、正反面、编队、专属单位、标记与来源信息。源文件校验值见 data/source-index.json。
- scenarios/ 登记六个独立剧本和 06 联动扩展，共 741 条初设单位、77 个印刷增援块。04 有四套可选增援，05 有七个第 4 乌克兰方面军条件增援块；两类都独立于常规到达日程。

## 剧本数据入口

- data/catalog.gd 的 load_catalog() 一次装配 Map F、单位 ID 与印刷名称索引和剧本登记。scenario_data(catalog, id) 读取初设、增援、可选套件、条件段、胜负分档和回合轨。固定格、范围内、任意格、机场选择和地图外盒分开表示。抽取请求和增援说明保留原始条件。
- arrivals_for(scenario, date, side) 按印刷日期查询增援与撤编。来源里的 turn 字段保留供核查。由盘面驱动处理数量、位置、撤编和条件触发。
- runtime/opening.gd 的 prepare(id, seed) 装配六个独立剧本的数据、已编译专规和首回合预设天气。命令记录载入固定格和地图外盒算子，保留待选布设、初设标记、死堆和随机抽取要求。06 为 `linkedOnly`：独立入口（`Opening.prepare` / `Session.open`）返回 `crimea:linked-scenario` 并指向 1 月联动设置；联动入口 `scripts/session/linked_campaigns.gd::prepare("ttw-crimea", "january", seed)` 按 `openings.json`（`scenarioId=06-sword-of-damocles`、27 回合、1944-01-26→1944-04-26、苏军先手）装配 1,068 个地面单位、120 架飞机、257 个标记、121 条死堆、146 个增援块（26 个日期）、7 条转隶与 A–D/F 分图首回合天气（A–D 封冻禁飞、F 封冻正常飞行且刻赤结冰）；终局沿用 TTW 战役计分，苏军同时控制塞瓦斯托波尔两格城市格 +2 VP。联动回合驱动（动作/阶段/区域运力台账/06 专属事件）与 9 月开局仍待接入。
- 03 可从共享对局入口试跑布设、选择先手、普通地面移动、补给、反应、战斗、进击与清理并交接下一回合；翻面、预备释放、战斗预览/掷骰/结算/撤退/推进、炮击与突袭均经共享通规动作层。地面移动以印刷格号限制范围，轴心首个移动阶段享有剧本规定的免供油。F33.11 经原图核对有陆地格边，普通移动可沿图上的陆地出入该格。补给网络按作品轨距（34 列及以西轴心轨、以东苏轨）、道路/铁路过河桥与补给源/图上锚点追溯；可卸车节点与城市格的控制权按通规 §13.3h 建模：开局由剧本初设中的地面战斗单位（§3.2，含 HQ 与炮兵）最近距离推导写入 `state.control`（可由 `runtime.initialControl.axis/soviet` 显式覆盖），地面战斗单位经普通移动、撤退/推进或刻赤渡轮进入可卸车格即换手，补给网络只把本方控制的可卸车格当作铁路节点；DG 不影响 HQ 特殊功能（通规 §13.1a），DG 的 HQ 仍按正常射程投送补给。按 Playbook p5–p6 逐条核对，03 适用的剧本专规已全部接入：场景边界、轴心首移动段免供油、无增援/补员/额外 SP/重建、场景外空军免费整备、海岸炮击支援 +2/+1 DRM（每局一次且排除北岸，战斗与移动阶段突袭共用同一选项）、胜利判定、铁路端点每回合向 Kerch 推进一格、20.0 拆分池、铁路换轨与刻赤渡轮与上述可卸车节点控制换手（`ferry-move`，每航线每回合 2 单位台账、端点与模式校验、渡后经共享 `groundActivity` 停移；航线中间格处于未抵消 EZOC 时按 §1.4a 掷 1D6，4–6 损 1 步或一步单位消灭）；作品层移动阶段控件与 L2 投影均已接通。03 列出但不产生实际扣减的 Rail/Sea Cap 已由 L2 模块按 meta 显示；港口容量/修复、海运/护航/登陆与特殊单位属于后续 1943–44 剧本（04–07）范围，不在 03 接入范围内。

- 04「捕鲟行动」可从共享对局入口装配并跑完 10 回合：轴心先布设空军基地、苏军固定先手；战斗范围按 `F22.xx 及其以西、xx.10 及其以南` 收紧，苏军向塞瓦斯托波尔港 F10.04 追溯补给；初始补给按 Playbook p7–p8 固定落地——轴心 F18.08 5 SP、苏军 F10.04 5 SP 与 Novorossiysk Box 3 SP 由初设 Supply Point 标记转为 dump（1 SP=4 tokens），不自由放置；胜利按轴心控制 F10.04/F11.05 两城市格的回合分档（第 6 回合或之前决定性、第 7–8 回合边际、其余平局，`optionalReinforcementSets` 每套使全部档位与截止回合提前 1 回合，第 10 回合结束仍未占两城则苏军胜利；平局以 `outcome=draw` 结算，状态栏显示「对局结束：平局」；目标城市格与分档参数由 `runtime.json` 的 `captureVictory` 提供，运行层不写死剧本号）。04 可选增援按 Playbook p7 接入：双方各有两套，可在本方增援阶段任选一套或两套（每套使胜利档位与截止回合提前 1 回合）；轴心可选地面与 SP 按专规 2.1b 随 11 集团军 HQ（Ge HQ 11 Army）当前所在的德国轨距卸车格进场（初设 F18.08，HQ 移位则跟随；HQ 取消或所在格失守即拒绝，不静默回退原格），苏军可选地面/舰船按 3.1b/3.5d 进入 Novorossiysk Box，双方可选飞机按通规 13.6 活跃落于处于追溯补给的本方空军基地（L3 投影逐基地列出满足整批活跃容量的本方基地按钮，动作参数 `hex` 指定；单基地容量不足但合计容量足够时保留自动分配）；套件减步面（Wagon 减步 1T、Ge 46 Inf Div 少 1 步）按印刷落地；初设与可选增援的 Hedgehog 标记均同步写入通规 `state.hedgehogs` 工事状态，供战斗 `fortLevel` 使用。04 按辅助卡 June–July 1942 列接入逐回合补给/补员印表：`runtime.json` 的 `reinforcementTables` 启用，首回合按剧本书跳过掷骰，第 2 回合起双方须在本方增援阶段各掷一次 2D6 补给表与补员表（未掷完不能结束增援阶段）；轴心补给表 4/5/5/6 SP 落 11 集团军 HQ 所在德国轨距卸车格，HQ 失效时按卡面注记改落地图边缘补给源 F36.35（L3 投影给出 Constanta Box 0/1/2T 选项，动作参数 `constantaTokens` 最多 2T），苏军补给恒 3 SP 入 Novorossiysk Box（L3 投影为每个在场方面军 HQ 格给出落点按钮，动作参数 `hex` 指定该格）；补员表 June–July 1942 无 Pax/Eq/Air，仅未修正 11–12 按脚注记录特殊重建（04 Dead Pile 为步兵师/旅，无适用装备类目标）；苏军 Setup 的 Saved Pax: 10 初始入补员池并显示为「苏军 Pax 10」。死亡堆可按 Common Rebuild Table 用 Pax、Eq 或 Special 重建：`rules/rebuild.gd` 按专规 1.10a/第 12 页表判定费用、可重建步数与单位 AR（步兵师每步 2 Pax、最多 2 步，步兵旅/海军步兵旅整单位 2 Pax；装备营需 1 个 AR 值不小于单位 AR 的 Eq，炮兵团/旅或多步师一步需 1 个 Special；围城炮/铁路炮兵/滑雪/突击工兵/独特装甲带黄圈不可重建）；补员表掷出的 Eq 与未修正 11–12 的 Special 写入本阶段可用结果并只能在本方增援阶段内重建，结束增援阶段时未用结果作废，Pax 继续留存。`rebuild-dead-unit` 动作校验本方增援阶段、死亡堆索引/阵营/步数/模式、Pax/Eq/Special 余额后扣费、移除死亡堆项并从单位定义生成干净新算子（按通规 13.5b 不带入原单位补给/临时标记；模式按通规模式模型写成朝向面加 `reserve`/`strat` 标记，战略模式朝移动面）：轴心落任意处于追溯补给且处于战斗模式的 HQ 格（DG 朝战斗面仍可，可用 `hqHex` 指定），苏军落处于战斗模式的在场方面军 HQ 格，无合格方面军 HQ 时按 1.10a 落 Novorossiysk Box；新算子 1 步为减步面、满编不带减步，L3 投影在存在合格落点时列出可支付的本方死亡堆重建按钮（含 Pax/Eq/Special 费用与落点提示；轴心由运行层落点校验驱动，显示实际 HQ 格，无处于追溯补给且朝战斗面的 HQ 时不显示按钮）及本回合「重建 X」日志行。1943–44 时期列的 Eq/Air/Alert 落账、补给/补员 DRM 与 All SP→Constanta 规则已在同一套印表运行时接入（见 05/07 条）。04 为 Mini-Scenario，按专规 1.11 不使用随机事件。

- 05「铁十字」与 07「解放攻势」已装配回合入口（`scenarios/<id>/runtime.json`）：`Match.open` 可开局、初设上盘、`_on_turn_end` 逐回合推进。§2.3 先手由 L1 `scripts/rules/series/initiative_window.gd` 统一处理——每回合双方各掷 2D6、平局重掷（上限 8 次），胜方在共享「先手选择」窗口选先后；`initiative.autoFirst` 固定某回合先手（07 第 2 回合苏军），`initiative.singlePlayerTurns` 让该回合只有先手方行动（07 第 1 回合无 Axis Player Turn，回合在苏军清理阶段后结束），策略全部来自剧本数据，L1 不写作品名与剧本号。两剧本的逐回合补给/补员印表按 `reinforcementTables` 启用并在首回合跳过掷骰（05/07 均为 Sep 1943–May 1944 列）。终局胜负改由剧本数据结构化判定：`objectives.terminal.bands[].conditions` 由 `rules/victory.gd` 逐档求值（`control` 控制指定格、`trace_within` 指定格 N 格内处于追溯补给、`presence`/`absence` 地图上有无地面战斗单位、`evacuated_re` 撤到 Romania/Constanta 的 RE 上限、`always` 兜底），05 五档（塞瓦斯托波尔两城 → F10.04 十格内追溯补给 → Feodosiya → Kerch → 平局）与 07 四档（轴心仍有地面单位 → 撤离 <4 RE → 4–8 RE → >8 RE）都读剧本数据，运行层不写死剧本号；未声明结构化条件的剧本仍按 `captureVictory` 或刻赤半岛追溯口径结算。两剧本在 `registry.json` 中已置 `playable`，对应回归集中在 `tests/cases/crimea_0507_cases.gd`。`trace_within` 按原文「in trace supply within N hexes of 锚点格」判：单位须对本方补给源处于追溯补给（通规 §12.6，`network.has_trace(hex, "wheel")`），锚点格只规定 N 格半径，不当作补给源，也不因锚点格被敌方战斗单位占领而失效。
- 1943–44 印表按辅助卡与专规 1.10a/2.1b 补齐：轴心补给表 1943-44 全部所得 SP 强制入 Constanta Box（`constanta_forced`，含 Mud -1、4th Ukrainian Front 到达 / 与第三冬联用时克里米亚孤立 -2 DRM；到场由 `fourthUkrainianFrontArrived`/`crimeaIsolatedFromUkraine` 标志或图上苏军方面军 HQ profile 含 `4th Ukr` 判定）；苏军 1944-04-08..05-12 改查 Apr 8–May 12 单独列（28/32 tokens = 4th Ukr 5 SP + Coastal 2/3 SP，`frontBreakdown` 记账），旧列至 1944-04-01 期间无轴心地面单位在 Taman 半岛时 -5 DRM（半岛按地图 1.1a 取含 Taman 城 F48.08 的那块连续陆地：刻赤海峡与锡瓦什把它同克里米亚隔开，故 F46.10 Kolonka/F46.11/F47.11 仍属克里米亚，不按列号切）。轴心补员表 1943-44 在 Taman 苏控（F48.08）时 -2 DRM；专规 2.1b 限制 Eq 只重建德军、1943-44 Pax 只重建德军（罗马尼亚 Pax/Eq 按钮在投影过滤并运行层拒绝）；1943-10-26 起轴心重建落点强制 Constanta Box。Air 结果消耗 1 次可恢复图上本方受损飞机（清 `reduced`/`steps_lost`）或从死亡堆重建满编空军单位并落追溯补给有空余活跃容量的本方空军基地（`recover-air-unit`/`rebuild-air-unit`，L3 逐基地按钮与「Air 恢复/重建」日志，阶段末未用作废）。Alert 结果从场外 `pools.alert` 池按权重随机抽 1 个，记 `pendingAlert` 并在 L3 给出任一本方 HQ 格（即使被包围）的 `place-alert-unit` 按钮；有 HQ 时未放置不能收口，无 HQ 时作废；阵亡入 `deadPile` 的 Alert 单位由 `apply` 统一回池（2.4b）。07/05 初设的 35 架（苏军 27 / 轴心 8）与 13 架（苏军 7 / 轴心 6）`any_airbase` 飞机走初设 `base-opening-aircraft` 逐基地落位，落位后各基地活跃架数受 §14.2a 的 4+等级约束，双方确认后进入对局第 1 回合，真实落位飞机可直接消费 Air 补员。测试 `crimea_0507_cases` 201 条覆盖上述列值、初设空军落基地与动作/投影链路。
- 05/07 仍待补齐：05 的七个第 4 乌克兰方面军条件增援块（`conditional` 段的到达掷骰与到场后 Regrouping→Offensive Posture 激活）尚未接线；07 的「撤离到 Constanta 的 RE」分档因 `BOX_IDS` 尚无 Romania/Constanta 盒而暂时恒为 0（撤离动作不可达，档位判定只能落在轴心留守与「<4 RE」两档）。

- 01「通往克里米亚之门」与 02「虎尾」已装配回合入口（`scenarios/<id>/runtime.json`）：`Match.open` 可开局进初设——固定先手由轴心选（`firstChooser=axis` → `opening-first`），双方逐项布设后进入普通回合。范围初设（`location.kind=within`）：`_setup` 新增 `place-opening-unit` 动作（校验锚点、半径、`groundBounds` 与格距，落位后从 `pendingPlacements` 移出并写入在场单位），苏军 01 的四个 Batov 群单位（锚 F19.21 起 2/3 格）与 02 轴心的七个战斗群单位（锚 F15.06 起 5 格）由克里米亚 L3 投影「待布设地面单位」逐个选格布设；`place-opening-unit` 同时支持剧本「In any hex」的 `location.kind=choice` 自由落位（07 的 8 个 Truck/Wagon 点，仅校验图上可占据格，L3 投影显示「任意格」）；飞机仍走 `base-opening-aircraft`。胜负改由 VP 台账判定（`rules/victory.gd::vp_ledger`）：港口格按 `state.control` 计分（01 共 17 VP、02 共 20 VP），海防工事格仅计「开局在场且受轴心控制」的 Hedgehog（01 每格 4 VP、02 每格 1 VP），苏联战列舰 Sevastopol 受损 1 VP / 击沉 2 VP，净差 ≥3 为决定性胜利、≥1 为普通胜利、平分平局（`vp_net` 条件，领先方写 `leader`）。记账格判据统一为 `_tracked_control_hexes`（可卸车聚落格 ∪ 全套港口格 ∪ 空军基地格 ∪ `Victory.vp_hexes` ∪ `state.hedgehogs` 键）：开局 `HexControl.seed`、普通移动 `board.settlement` 与 `_claim_detrainable` 共用同一份，地面战斗单位经普通移动/推进/撤退进入非聚落的海防工事格（如 01/02 的 F11.04）或敌方空军基地格即换手；`state.airBases` 由开局印刷基地初始化，普通移动（L1 `ground_move_actions`）与推进/撤退（L1 `movement_actions`）均在攻占时翻面，增援到达飞机选基地（`_optional_airbase_pool`）按当前归属而非开局归属筛选。`openingSupply` 支持同方多行累加，`groundBounds` 与 `initialSupplyPlacement` 缺省不再报错。05/07 的 `runtime.json` 补 `groundBounds: {}`，07 补 `initialSupplyPlacement: {axis: any, soviet: any}`（苏军 15+6 合并 21 SP 落任意格；区域限制因地图无 region 字段未校验，已在 `source` 注明）。02 苏军 F10.04 块由 `runtime.setupPlacementOverrides` 拆分：18 个锚定单位改为 `within` F10.04 两格内并排除 F12.03，4 个独立成行的 Sov Wagon（Playbook p04「With any friendly units」）改为 `choice` + `withFriendly` 随任意友军所在格；F10.04 的 5 SP 由 `runtime.setupSupplyOverrides` 从固定 dump 转为两格内（排除 F12.03）待布设，`place-opening-supply` 校验范围/排除，其余固定 dump（苏军 F55.09 6 SP、Novorossiysk Box 2 SP，轴心 F14.03 1 SP、F15.06 7 SP）保持原位；双方初设确认落位后 `choose-opening-first` 重算 `state.control`（否则待布设单位不参与开局控制权推导）。增援到达已接入 `resolve-arrivals`（按 `Catalog.arrivals_for` 印刷日程逐日期结算，`state.arrivalLog` 记账，`_complete_phase` 在增援阶段到达未结算时以 `crimea:arrivals-open` 阻断）：轴心 1941–42 新地面落 11 集团军 HQ 所在德国轨距卸车格（失效时落地图边缘补给源），苏军新地面落 Novorossiysk Box 或 Temryuk/Taman，到达飞机 Active 按通规 13.6/14.2a 逐基地分配并受活跃堆叠上限约束；撤编/替换（Odessa Rifle Bde→109 Rifle Div、73 Inf Div #2→KG Hitzfeld，原位保留状态标记，盒内替换留盒）、Pax 入池、`release_from_box`（Odessa Holding Box 的 Sov 157 Rifle Div 置 `boxRelease` 可运出标记）与 `naval_transport_roll(_secret)`（Novorossiysk Box 的 Sov Naval Transport 按掷骰结果入盒）均已落账；`_supply_network` 把本方控制且符合 1.1d 门槛的港口格作为补给源：苏军按全套 12 个地图港口（`ports.gd::port_hexes`，补齐 01 的 Taman/Temryuk/Anapa），轴心按 2.1a 仅在控制塞瓦斯托波尔（F10.04）后启用且容量须 ≥1 SP（1941–42 的 Alushta/Sudak/Anapa 排除）、亚速海港口另须控制刻赤海峡两岸且未结冰（`ports.gd::axis_supply_sources`）。01/02 全回合驱动链路已可跑通（探针 01 28 回合 / 02 20 回合无阻断），但 01 苏军未激活/22 Inf Div 五档掷骰释放与受击即释放/Odessa Holding Box 3.6c 完整激活撤离，以及 02 Massive Assault / Seaborne Assault Marker / Sea Cap / rail_cap / Odessa、Constanta 盒等剧本专规尚未全部接入，按方案“剧本专规齐备并通过入口门禁后再改 playable”的约束，两剧本在 `registry.json` 与 `data/catalog/works.json` 均保持 `locked`，不开放目录入口。已被攻击或炮击即释放的 22 Inf Div 与两份拆分单位在后续切片补齐后再复核解锁。

从本机数据库重建时，给下列命令去掉 --check。1 月合并包从同级第三冬母库、联动标记库和克里米亚单位库补齐增援、死堆及标记的定义。

~~~powershell
python works/crimea/data/import_database.py 'D:/war game/OCS各作数据库/OCS克里米亚' --check
~~~

## 已实现的裁定

| 模块 | 条款与接口 |
| --- | --- |
| terrain.gd | §1.1b–c、§1.1e–f、§1.4c、§1.7。大城市、干湖、沙嘴、环形工事、条纹格冰面移动成本、F47.10 两条印刷封锁边的结冰例外及 F7.34 铁路装卸。 |
| weather.gd | §1.1g、§1.4c。剧本首回合天气、两次 1D6、受限飞行和刻赤冰情。首回合预设地况计入冰情，冰情在连续三次满足条件后的下一回合生效。剧本可提供首回合前的初始冰情和已累计进度。 |
| kerch.gd | §1.4a–b。两条渡轮各维护整回合台账，校验移动阶段、出发端点、单位名额、SP 方向和接收港容量；`ROUTE_HEXES`/`route_hexes` 保存印刷渡轮虚线中间格供航线 EZOC 风险判定。 |
| ports.gd | §1.1d、§1.4c。分期港容、海域控制门槛、抵消 EZOC、苏方有限追溯、冰封条纹港和轴方海运限制。调用方提供港口所属海域、阵营控制与海峡状态。 |
| supply.gd | §1.2a、§1.3a、§1.3c、§2.1a、§3.1a。固定补给源候选、北线启用与关闭、离图盒补给和铁路拒绝条件。补给日期由 compile 的 crimea.supplyCalendar 提供。实际轨道连通、敌控与追溯路径由盘面与通规核验。 |

港口采用通规损伤轨和数据结构。印刷的专属损伤轨可通过 damageTrack 传入。海运返回以 T 表示的港口容量及对 Sea Cap 的费用系数。ferry 返回新台账、停移与风险标志，由回合驱动调用 line_loss 并确认写入。运输点以 transportPoint 渡运，占一个单位名额。随载补给通过 supplyT 计入接收容量和运输方向，line_loss 的运输点 tokens 表示以 T 计的运输容量损失。铁路追溯不受渡轮航线格上的 EZOC 影响。

勘误的冰情图分秋、春两轨，未列具体换季日。独立 Map F 的 weather_for_turn 会随天气返回 iceTrack，10 月至次年 1 月使用冻结轨、2 月至 4 月使用解冻轨、5 月至 9 月停用两轨。空军任务钩子沿用 airWeather，也接受旧调用的 flight。

## 本批补充

- crossings.gd 核验新罗西斯克地图外盒、锡瓦什跨越配额和浮桥工期。阵营、兵种和可用格边作为盘面事实传入。
- convoy.gd 核验康斯坦察航线、每向护航配额、鱼雷机拦截、补给与逐步损失。
- command.gd 和 naval.gd 接入分期空军、指挥范围、守势姿态和轴心集团军 HQ 重建裁定，以及登陆、滩头和海军运输。
- special_units.gd 提供高炮、铁路炮兵、Dora、锡瓦什筑垒及部分特殊单位的裁定接口。

## 待核对和接入

- 04 补给/补员印表已按辅助卡 June–July 1942 列接入并支持其余时期列查表，死亡堆的 Pax/Eq/Special 重建均已接入（含 Eq 的 AR 限制、Special 装备类目标、本阶段用不完作废与轴心追溯补给 HQ / 苏军方面军 HQ / Novorossiysk Box 落点），可选增援飞机已支持 L3 逐基地选择；1943–44 时期列的 Eq/Air/Alert 落账、补给/补员 DRM、Constraint Box 强制补给与重建限制已接入（见 05/07 条）；独立剧本 01/02 的玩家布设、先手、VP 台账终局与增援到达结算已接入（两作仍保持 `locked`，见上），逐回合随机事件、01 苏军未激活 / 22 Inf Div 释放 / Odessa 3.6c、02 Massive Assault 与海运容量、图外航空里程和特殊算子的细项仍待补齐（05/07 入口与印表已接入，细项见上）。
- 联调独立作与 1 月联动（06 联动入口）和 9 月联动仍待合并初设；盒内 dump 支付已按克里米亚专规 §1.3a 接入 `_payment_sources`（盒内单位只可支取同一盒内的 dump，图上单位不得支取盒内 dump），待盒内单位出入图与盒内进攻动作接入后由该判据统一付款。
- 项目回归自动加载 tests/cases/crimea_data_cases.gd、tests/cases/crimea_rules_cases.gd、tests/cases/crimea_operations_cases.gd、tests/cases/crimea_0507_cases.gd 与 tests/cases/crimea_0102_cases.gd。

术语及规则差异见 [三作专规对照](../../docs/ttw-规则资料.md)。
