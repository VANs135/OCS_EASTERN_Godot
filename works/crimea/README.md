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
- runtime/opening.gd 的 prepare(id, seed) 装配六个独立剧本的数据、已编译专规和首回合预设天气。命令记录载入固定格和地图外盒算子，保留待选布设、初设标记、死堆和随机抽取要求。06 的 F 图底稿可读取，开局使用 [1 月联动](../linked-campaigns/README.md) 的合并初设。
- 03 可从菜单试跑布设、选择先手和普通地面移动，直至首个补给阶段。地面移动以印刷格号限制范围，轴心首个移动阶段享有剧本规定的免供油。F33.11 经原图核对有陆地格边，普通移动可沿图上的陆地出入该格。

从本机数据库重建时，给下列命令去掉 --check。1 月合并包从同级第三冬母库、联动标记库和克里米亚单位库补齐增援、死堆及标记的定义。

~~~powershell
python works/crimea/data/import_database.py 'D:/war game/OCS各作数据库/OCS克里米亚' --check
~~~

## 已实现的裁定

| 模块 | 条款与接口 |
| --- | --- |
| terrain.gd | §1.1b–c、§1.1e–f、§1.4c、§1.7。大城市、干湖、沙嘴、环形工事、条纹格冰面移动成本、F47.10 两条印刷封锁边的结冰例外及 F7.34 铁路装卸。 |
| weather.gd | §1.1g、§1.4c。剧本首回合天气、两次 1D6、受限飞行和刻赤冰情。首回合预设地况计入冰情，冰情在连续三次满足条件后的下一回合生效。剧本可提供首回合前的初始冰情和已累计进度。 |
| kerch.gd | §1.4a–b。两条渡轮各维护整回合台账，校验移动阶段、出发端点、单位名额、SP 方向和接收港容量。 |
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

- 接入补给与补员印表和逐回合随机事件，核对 Odessa、图外航空里程和特殊算子的细项。
- 扩展至其他剧本的玩家布设、到达结算、胜负与回合驱动，联调独立作与 1 月联动。9 月联动仍待合并初设。
- 项目回归自动加载 tests/cases/crimea_data_cases.gd、tests/cases/crimea_rules_cases.gd 和 tests/cases/crimea_operations_cases.gd。

术语及规则差异见 [三作专规对照](../../docs/2026-12-03-TTW-TFB-克里米亚专规对照.md)。
