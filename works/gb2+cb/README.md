# GBII + Case Blue 标注库

本目录对应启动器工程下的 `res://works/gb2+cb/`。数据来自本地 harness 的 Case Blue + GBII 6.25.0 合并模组，含 Crimea 附加内容。沿用 SMO 的 `data/source` 分表和目录加载接口，增加了多图板、双向费用、原始槽位、舰船和初设实例字段。只保存结构数据、图片成员名与校验信息。原图需从相同版本的本地模组取得。

本作品处于 `data_only` 阶段。36 个条目对应模组自带的初设文件，一个文件可能涵盖多个规则书剧本。登记表的 `number` 是列表序号。没有接入启动菜单或规则执行，也没有移植 SMO 的胜利条件、补充表、战斗表和专属规则。

## 如何查找

- [来源与统计](data/source-index.json) 记录 VMOD、harness 批次及数据指纹。文件改动后可按下文重建。
- [原始槽位](data/source/counter-slots.json) 按 `slot` 保留 3,118 个设计槽位、6,082 条图面引用、图层和原型。按 `slot` 回查[印刷值](data/annotations.json)。不同槽位可共用同一设计或图片。
- [轴心](data/source/units-axis.json) 与[苏军](data/source/units-soviet.json) 共有 2,814 条地面和支援规格。支援单位用 `noncombatKind` 区分编队卡车、普通运输点、延伸线、机场、工事和补给点。中立共用品只收录一次，标为 `side=both`。数量层按原模组从 1 开始计数，运输和补给量以 SP 为单位，1T 为 0.25 SP。
- [飞机](data/source/aircraft.json) 收录 84 个机型槽位，Rudel 加成牌列入[标记](data/source/markers.json)。[编队](data/source/formations.json) 以 `unitIds` 连接 113 个编队的成员，`byLocation` 汇集各初设中出现过的格号。各剧本的实际位置以初设为准。
- [初设](data/source/scenario-setup.json) 以 `scenarioId + instanceId` 唯一识别 67,935 个实例。用 `unitIdKind` 和 `unitId` 查表。原先的窗口、位置、堆叠顺序、图层状态和损失步数均可回查。两方增援表按初设及 OOA 窗口分组，日期未从背景图推断，`date` 保留空值。
- [辅助卡](data/source/aux-cards.json) 和[面板](data/source/panel-scans.json) 保留编队卡、图外盒、死亡堆、运力表和其他窗口。区域多边形来自模组定义。[地形效果表](data/source/charts-tec.json) 采用本版图集所引用的 6.22.0 图例，保留 CB 与 Crimea 分表、天气变体及特殊记号。

## 读图和坐标

`startup.piece_reading.draw` 用于核读正反面，`startup.library_reading` 的图块用于补读缺失地形。印刷值来源有四类。

| 来源 | 槽位 | 处理 |
| --- | ---: | --- |
| same_art_6.22 | 1,448 | 对应面图片的 SHA-256 全部一致，复用本地 6.22.0 已标值 |
| read | 708 | 从本版图面读数或更正 |
| print_compared | 664 | 将印刷区相似的算子与样本逐面对照，保留参考槽位 |
| harness_read | 2 | 采用 E05 已读数据并经对照 |

印刷值与规则字段分开处理。兵种、规模和 RE 等还用到名称、原型及同图旧标注。目读、相似图对照和字段推导均可能出错。各项测试验证结构、来源与链接，不能证明全部印刷数值或规则已获独立复核。

[地图配置](data/source/map-config.json) 记录 6 块图板、分区、格网和 5 种实际布局。[图层](data/source/map-layers.json) 的合图包含 26,753 格、79,180 条无向格边。按图集方向重建全局 flat / even-q 坐标，列为 1 到 186，行为 1 到 224。原图格号保留在 `printedHex`，包括 GB、CB 和 EatG 前缀。常规格的 `at` 是板内像素坐标，`@seam` 用布局像素坐标。初设的 `at` 则是原窗口坐标。合图的 `geometry` 仅用于逻辑绘制，图像配准应使用原图板的分区和格心。

用 [catalog.gd](data/catalog.gd) 的 `load_catalog()` 取得合图。调用 `scenario_data(catalog, "gbii-7-1")` 可获得指定初设及对应布局。可用 `board.byPrintedHex["GB C15.28"]` 查全局格号。Crimea 双板保留独立的接缝修正，裁切时全局坐标不变。

[map_data.gd](data/map_data.gd) 只挂接实际存在的格边，保留 4 个孤格。多地形格的 `terrain` 为展示主地形，细项见 `terrainKeys` 和 `features`。移动应按对应布局及方向查 `movement_cost(board, a, b, mode)`，模式为 `leg`、`track` 或 `wheel`。当前使用图集的干燥天气静态费用。数字为 MP，`all` 表示全移动力，`blocked` 表示禁止，已收录的格边在五种布局下都具有三类双向费用。不存在的格边或未知模式返回 `null`。行军时仍需按当前单位与阶段检查剩余移动力、敌军、天气及临时桥梁等动态条件。

## 6.25.0 原图复核

[复核结果](data/review.json) 记录缺项、特殊算子和初设重叠区。[逐格记录](data/vmod-review.json) 用印刷格号或有序两端格号定位，绑定本版 VMOD 的 SHA-256。原图只在本机通过 harness 的 `startup.library_reading.tiles.crop` 和 `startup.piece_reading.draw` 核读。图板拼接依据 `startup.atlas_seams` 的板间偏移。图集的 `verified` 等级和本次复核分别存放。

- [旧补读表](data/terrain-readings.json) 的 63 格与新增的 3 格合计覆盖 66 个原始地形空值。GB C0.01 露出开阔地，CB F62.00 可见丘陵、崎岖地和水面。GB F27.02 在图框外，按 harness 读图约定标为 `_void`，不能作为合图通道。
- `features` 按格保留 435 条候选和核读结果。跨格目标在 `victoryLocations` 中按地点合并，七个莫斯科格共用 50 分。Novaya Zbur'yevka 的图符压在三格交点，`symbolAtVertex` 标出共用图符的三格。塞瓦斯托波尔只见港口符号，`port: true` 表示图上没有标明容量。
- `edges` 覆盖合图原先缺费的 557 条格边，其中 238 条补读格边地物或道路，合计补齐 1,114 个方向。Crimea 双板另有两条接缝采用同一对图板在合图上的完整读数。EatG E22.33 附近两段河流被厂标遮挡，根据露出的河岸和相邻格边推定。CB G62.14 一带小路接近格顶点，按连续走向归入 CB H1.14。这些判断在 `basis` 中单独标出。
- `estimatedTerrain` 覆盖图集原先的 1,007 个估算格，修订其中 482 格的地形组合。`approximateEdges` 记录 604 条近似格边，修订 307 条。复核时按同板已确认地形的配色、山脊轮廓、格线与河岸走向识别，并补入里海沿岸两处港口。图集的原估计见 `atlas`，已修正的旧费用见 `atlasCosts`。合图有 2,043 个原有方向的费用因此变化，原图集已验证的格边费用保持不变。其他仅有一次读数的地形仍标为 `one_reader`。
- 导入器使用 harness 的 `Weights.direction` 分别按目标格、格边地物和路网取数，再用 `Weights.pair` 处理双向通行限制。保留 `all` 和 `blocked`，不为特殊费用指定数字。运行时无需 Python。
- GBII 5.1、5.2、5.3 的三个 Boundary 标记保留原始格号和像素。重叠区 GB C57.01 对应 EatG A49.35，GB B51.35 对应 GB A51.01。用 `canonicalPrintedHex` 查看合图格号，两个名称均可在对应布局中查找。

### 特殊算子

8 门铁路炮、德军第 11 集团军司令部和 [3 个舰船槽位](data/source/ships.json) 标为 `reviewed_special`。以下字段提供规则数据，尚未接入推演逻辑。

- `printedMA` 与 `printedBarrage` 保留横线、星号、数字 0 和 rr 的区别。铁路移动没有常规 MP，`ma` 留空并由 `railRules` 说明。1126、1128、3037 的移动面射程为横线。CB 1.12g/h 和 Crimea 1.9b/c、2.3a 分开登记，特别是多拉炮在 CB 需占铁路运力和架设，在 Crimea 不可移动。
- 依据 OCS 4.3 第 18 节与 Crimea 3.5c/e，运输船背面改变数量，战列舰和轻巡洋舰背面表示受损。速度以每阶段可移动的海格数记录。战列舰受损后减速，巡洋舰群仍保持原速。

## 重建与验证

从 Godot 项目根目录执行。导入依赖本地 harness 的 `batch0-20261231`、6.25.0 模组、两版 E05 槽位、E02 初设、图集和图例。修改印刷值时先改 `data/annotations.json`。改动已经对照的组时需同时复查参考关系。可用 `--out` 指定另一个输出目录。

```powershell
python -B 'works/gb2+cb/tools/import_harness.py' --harness '../../ocs-decision-harness'
python -B 'works/gb2+cb/tests/verify_harness.py' --harness '../../ocs-decision-harness'
& '../Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script 'res://works/gb2+cb/tests/verify.gd'
```

Python 对 5 种布局逐方向核对原费用，并通过 `ma_cost.Costs.step_kind` 重算复核项。还会用模组内的图片字节校验 6,082 条 SHA-256，检查特殊算子、初设和增援索引。Godot 检查目录、文件校验值、实例引用、编队、数量层、孤格和接缝费用。大表每条记录占一行，便于按格号或槽位查找。
