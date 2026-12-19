extends RefCounted

## 剧本 01「第聂伯河战役」原生验收：这是覆盖全部专规的底座
## （A-D 四图、63 回合、774 条初设、104 架飞机、4 个方面军司令部、
## RVGK/STE/KG、环形工事、Wrong Gauge、Pontoon Track Bridge 全在场）。
## 本模块只吃 TS 导出的只读切片：初设包 + 逐边取费对照。

const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const TERRAIN_REL := "works/third-winter/data/packs/01-terrain.json"

# 随源库验收基线：四图可玩格、去重格边随地图库改动同步更新，不是规则常量。
const HEX_COUNT := 8677
const EDGE_COUNT := 25643
const GROUND_UNITS := 876
const FIXED_AIRCRAFT := 3
const FREE_AIRCRAFT := 101
const HQS := 60
const TRANSPORTS := 15
const SETUP_CHOICES := 5


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle_result := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle_result.ok, bundle_result.get("errorMessage", "01 初设数据包有效"))
	if not bundle_result.ok:
		return
	var data: Dictionary = bundle_result.value
	var hexes: Array = data.hexIds
	var hex_set: Dictionary = {}
	for hex: String in hexes:
		hex_set[hex] = true
	var graph: Dictionary = data.view.mapGraph
	expect.call(hexes.size() == HEX_COUNT, "01 四图可玩格 %d · 实 %d" % [HEX_COUNT, hexes.size()])
	expect.call((graph.neighbors as Dictionary).size() == hexes.size(), "01 邻接表覆盖每一格")
	expect.call((graph.terrains as Dictionary).size() == hexes.size(), "01 地形表覆盖每一格")
	expect.call((graph.edges as Dictionary).size() == EDGE_COUNT,
		"01 去重格边 %d 条 · 实 %d" % [EDGE_COUNT, (graph.edges as Dictionary).size()])

	var units: Dictionary = data.opening.units
	var kinds := {"hq": 0, "transport": 0}
	for unit: Dictionary in units.values():
		var kind := str(unit.get("kind", ""))
		if kinds.has(kind):
			kinds[kind] += 1
	expect.call(units.size() == GROUND_UNITS, "01 地面/指挥部算子 %d 枚 · 实 %d" % [GROUND_UNITS, units.size()])
	expect.call((data.opening.pieces as Array).size() == FIXED_AIRCRAFT,
		"01 固定预置飞机 %d 架 · 实 %d" % [FIXED_AIRCRAFT, (data.opening.pieces as Array).size()])
	var pool_aircraft := 0
	for raw_pool: Variant in (data.opening.get("pool", []) as Array):
		if raw_pool is Dictionary and str((raw_pool as Dictionary).get("definition", "")).begins_with("aircraft:"):
			pool_aircraft += 1
	expect.call(pool_aircraft == FREE_AIRCRAFT,
		"01 自由初设飞机 %d 架（池内）· 实 %d" % [FREE_AIRCRAFT, pool_aircraft])
	expect.call((data.opening.get("setupChoices", []) as Array).size() == SETUP_CHOICES,
		"01 自由初设项 %d 条 · 实 %d" % [SETUP_CHOICES, (data.opening.get("setupChoices", []) as Array).size()])
	expect.call(kinds.hq == HQS, "01 指挥部 %d 个 · 实 %d" % [HQS, kinds.hq])
	expect.call(kinds.transport == TRANSPORTS, "01 运输队 %d 枚 · 实 %d" % [TRANSPORTS, kinds.transport])

	_check_topology(expect, graph, hex_set)
	_check_markers(expect, data, hex_set)
	_check_terrain(expect, data, TERRAIN_REL)


static func _check_topology(expect: Callable, graph: Dictionary, hex_set: Dictionary) -> void:
	var neighbors: Dictionary = graph.neighbors
	var bad_neighbor := ""
	var asymmetric := ""
	for hex: String in neighbors:
		for near: String in neighbors[hex]:
			if not hex_set.has(near):
				bad_neighbor = "%s→%s" % [hex, near]
				break
			if not (neighbors.get(near, []) as Array).has(hex):
				asymmetric = "%s↔%s" % [hex, near]
				break
		if bad_neighbor != "" or asymmetric != "":
			break
	expect.call(bad_neighbor == "", "01 邻接表不越界%s" % (" · " + bad_neighbor if bad_neighbor else ""))
	expect.call(asymmetric == "", "01 邻接双向对称%s" % (" · " + asymmetric if asymmetric else ""))
	var bad_edge := ""
	for key: String in graph.edges:
		var ends := key.split("|")
		if ends.size() != 2 or not hex_set.has(ends[0]) or not hex_set.has(ends[1]):
			bad_edge = key
			break
		if not (neighbors.get(ends[0], []) as Array).has(ends[1]):
			bad_edge = "%s 不相邻" % key
			break
	expect.call(bad_edge == "", "01 格边两端互为目标邻格%s" % (" · " + bad_edge if bad_edge else ""))


## 初设里的环形工事、空军基地、补给站、补给源都必须落在可玩格上。
static func _check_markers(expect: Callable, data: Dictionary, hex_set: Dictionary) -> void:
	var opening: Dictionary = data.opening
	var outside := ""
	for hedgehog: Dictionary in opening.get("hedgehogs", []):
		if not hex_set.has(str(hedgehog.get("hex", ""))):
			outside = "环形工事 %s" % str(hedgehog.get("hex", ""))
			break
	if outside == "":
		for base: Dictionary in opening.get("airBases", []):
			if not hex_set.has(str(base.get("hex", ""))):
				outside = "空军基地 %s" % str(base.get("hex", ""))
				break
	if outside == "":
		for dump: Dictionary in opening.get("dumps", {}).values():
			var hex := str(dump.get("hex", ""))
			if hex != "" and not hex_set.has(hex):
				outside = "补给站 %s" % hex
				break
	var sources: Dictionary = data.view.get("supplySources", {})
	if outside == "":
		for side: String in sources:
			for hex: String in sources[side]:
				if not hex_set.has(hex):
					outside = "补给源 %s" % hex
					break
	expect.call(outside == "", "01 标记与补给源全部落在可玩格上%s" % (" · " + outside if outside else ""))
	var levels := {}
	for hedgehog: Dictionary in opening.get("hedgehogs", []):
		levels[int(hedgehog.get("level", 0))] = true
	# 13 条固定初设环形工事；Map B 邻 Dnepr 的 5 处 Level 1 属自由初设（setupChoices）。
	var hedgehogs: int = (opening.get("hedgehogs", []) as Array).size()
	expect.call(hedgehogs == 13,
		"01 固定初设环形工事 13 处 · 实 %d" % hedgehogs)
	var free_hedgehog := 0
	for raw_choice: Variant in (opening.get("setupChoices", []) as Array):
		if raw_choice is Dictionary and str((raw_choice as Dictionary).get("kind", "")) == "hedgehog":
			free_hedgehog += int((raw_choice as Dictionary).get("count", 0))
	expect.call(free_hedgehog == 5, "01 自由初设 Level 1 环形工事 5 处 · 实 %d" % free_hedgehog)
	expect.call(levels.keys() == [1], "01 初设环形工事全为 1 级 · 级别 %s" % str(levels.keys()))


## 逐边取费：TS 是权威列，原生 terrain_cost.step_cost 必须逐条相等。
## 对照列是 TTW TEC 的普通地形取费（目的格 + 格边事实）；伏尔加格边另由
## volga-movement 专规定价，原生尚未迁移，故其条目在本切片只核对普通基线。
static func _check_terrain(expect: Callable, data: Dictionary, path: String) -> void:
	var read := JsonFile.read(path)
	expect.call(read.ok, read.get("errorMessage", "01 格边取费对照有效"))
	if not read.ok:
		return
	var fixture: Dictionary = read.value.document
	expect.call(str(fixture.get("fingerprint", "")) == str(data.fingerprint), "01 取费对照与初设包同源")
	var graph: Dictionary = data.view.mapGraph
	var tables: Dictionary = TerrainCost.GROUND_COSTS["dry"]
	var unknown := ""
	for hex: String in graph.terrains:
		for terrain: String in graph.terrains[hex]:
			if not tables.has(terrain):
				unknown = "%s %s" % [hex, terrain]
				break
		if unknown != "":
			break
	expect.call(unknown == "", "01 地形名全在 TEC 表内%s" % (" · " + unknown if unknown else ""))
	for column: String in fixture.get("columns", []):
		var verdict := _compare_column(fixture.costs, graph, column)
		expect.call(verdict.passed, "01 %s 全边普通地形取费与 TS 逐条一致 (%d 条，%d 条按 6.1d 跳过)%s"
			% [column, verdict.checked, verdict.skipped, verdict.detail])


## 键形如 "dry|track|A1.0|A1.1"；每一列独立核对，失败只留三例样本。
## OCS 6.1d 双向性：出发格若对该机动类型不可通行，这条移动本就不成立（真实盘面不可能停在那里），
## 原生返回 null，而 TS 基准只算目的格会给一个数——这类边不参与比对，数量记在用例名上。
static func _compare_column(rows: Dictionary, graph: Dictionary, column: String) -> Dictionary:
	var prefix := column + "|"
	var checked := 0
	var skipped := 0
	var samples: Array = []
	for key: String in rows:
		if not key.begins_with(prefix):
			continue
		var parts := key.split("|")
		if parts.size() != 4:
			continue
		var from_terrain: Variant = graph.get("terrains", {}).get(parts[2], null)
		if from_terrain is Array \
				and TerrainCost.ground_cell_cost(from_terrain, parts[1], column) == null:
			skipped += 1
			continue
		var actual: Variant = TerrainCost.step_cost(graph, parts[2], parts[3], parts[1], column, true)
		checked += 1
		if _same_cost(actual, rows[key]):
			continue
		if samples.size() < 3:
			samples.append(" · %s 原生 %s ≠ TS %s" % [key, JSON.stringify(actual), JSON.stringify(rows[key])])
	return {"checked": checked, "passed": checked > 0 and samples.is_empty(),
		"skipped": skipped, "detail": "".join(samples)}


static func _same_cost(actual: Variant, expected: Variant) -> bool:
	if actual == null or expected == null:
		return actual == null and expected == null
	if actual is String or expected is String:
		return str(actual) == str(expected)
	if not (actual is float or actual is int) or not (expected is float or expected is int):
		return false
	return is_equal_approx(float(actual), float(expected))
