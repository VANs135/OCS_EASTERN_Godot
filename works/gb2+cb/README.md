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

[map_data.gd](data/map_data.gd) 只挂接实际存在的格边，保留 4 个孤格。多地形格的 `terrain` 为展示主地形，细项见 `terrainKeys` 和 `features`。移动应按对应布局及方向查 `movement_cost(board, a, b, mode)`，模式为 `leg`、`track` 或 `wheel`。当前使用图集的干燥天气静态费用。数字为 MP，`all` 表示全移动力，`blocked` 表示禁止，`null` 表示费用未知或无连边。不可将未知费用视为零。

## 复核范围

[待核清单](data/review.json) 和[补读地形](data/terrain-readings.json) 保留了具体格号及槽位。

- 原图集的 66 个地形空值中，已单次补读 63 格。GB C0.01、CB F62.00、GB F27.02 因图框或接缝遮挡保留为空。没有初设单位占用这三格。
- 图集仅对 9,372 格和 14,610 条格边标为 verified。其余保留原有来源等级。435 格的附加要素只有候选读数。合图有 1,114 个移动方向至少一项费用未知。补读地形不改写费用。
- GBII 5.1、5.2、5.3 各有一个 Boundary 标记位于图集未收录格号。保留原始格号和像素，`locationKind=unresolved_hex`。所有地面、空中和舰船实例的格号均可解析。
- 8 门铁路炮和 1 个铁路移动司令部保留特殊移动、炮击记号，状态为 `partial`。3 个舰船槽位只收录正反面印刷数字，未转为海战规则。

## 重建与验证

从 Godot 项目根目录执行。导入依赖本地 harness 的 `batch0-20261231`、6.25.0 模组、两版 E05 槽位、E02 初设、图集和图例。修改印刷值时先改 `data/annotations.json`。改动已经对照的组时需同时复查参考关系。可用 `--out` 指定另一个输出目录。

```powershell
python -B 'works/gb2+cb/tools/import_harness.py' --harness '../../ocs-decision-harness'
python -B 'works/gb2+cb/tests/verify_harness.py' --harness '../../ocs-decision-harness'
& '../Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script 'res://works/gb2+cb/tests/verify.gd'
```

Python 检查 5 种布局的全部双向费用、图面引用、初设逐项对应关系和增援索引。Godot 检查目录、文件校验值、实例引用、编队、数量层、孤格和接缝费用。大表每条记录占一行，便于按格号或槽位查找。
