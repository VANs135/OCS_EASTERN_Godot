extends RefCounted

## 各作聚落的开局控制：每个聚落都必须有归属（axis / soviet），不留无控制格。
## 口径（用户 2026-12-02 裁定）：按双方地面单位拉出的前线判定，苏军一侧（东）
## 为苏联控制，德军一侧（西）为德军控制；等距格按"格在该格两侧来源中点以东判苏"
## 兜底。数据里显式落 opening.hexControl，运行时不再依赖临时推导。
## 断言三件事：聚落全量有归属、两侧计数与落定数一致、显式控制与通规
## HexControl.seed（仅按单位距离推导）在它能判的格上一致。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")

const PACKS := [
	{"rel": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles",
		"total": 211, "axis": 159, "soviet": 52},
	{"rel": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung",
		"total": 211, "axis": 110, "soviet": 101},
	{"rel": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder",
		"total": 96, "axis": 38, "soviet": 58},
	{"rel": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade",
		"total": 47, "axis": 44, "soviet": 3},
	{"rel": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike",
		"total": 47, "axis": 9, "soviet": 38},
	{"rel": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish",
		"total": 52, "axis": 29, "soviet": 23},
	{"rel": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket",
		"total": 47, "axis": 19, "soviet": 28},
	{"rel": "works/third-winter/data/packs/08-opening-data.json", "scenario": "08-korsun-pocket",
		"total": 12, "axis": 7, "soviet": 5},
	{"rel": "works/third-winter/data/packs/09-opening-data.json", "scenario": "09-kirovograd-armor-defense",
		"total": 7, "axis": 5, "soviet": 2},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for spec: Dictionary in PACKS:
		_check(expect, spec)


static func _check(expect: Callable, spec: Dictionary) -> void:
	var label := str(spec.scenario).substr(0, 2)
	var bundle := ScorpionData.read_for(str(spec.rel), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读%s" %
		[label, "" if bundle.ok else " · " + str(bundle.get("errorMessage", ""))])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var cities: Dictionary = graph.get("cities", {})
	var control: Dictionary = data.get("opening", {}).get("hexControl", {})
	expect.call(cities.size() == int(spec.total), "%s 聚落 %d · 实 %d" %
		[label, int(spec.total), cities.size()])
	var missing: Array = []
	var bad: Array = []
	var axis := 0
	var soviet := 0
	for hex: String in cities:
		var side := str(control.get(hex, ""))
		if side != "axis" and side != "soviet":
			missing.append(hex)
		elif side == "axis":
			axis += 1
		else:
			soviet += 1
	expect.call(missing.is_empty(), "%s 每个聚落都有开局控制%s" %
		[label, "" if missing.is_empty() else " · 缺 " + str(missing.slice(0, 6))])
	expect.call(axis == int(spec.axis) and soviet == int(spec.soviet),
		"%s 德/苏控制 %d/%d · 实 %d/%d" % [label, int(spec.axis), int(spec.soviet), axis, soviet])
	var derived := HexControl.seed(graph, data.get("opening", {}).get("units", {}), cities.keys(), {})
	for hex: String in derived:
		if str(derived[hex]) != str(control.get(hex, "")):
			bad.append(hex)
	expect.call(bad.is_empty(), "%s 显式控制与通规按单位距离推导一致%s" %
		[label, "" if bad.is_empty() else " · 差 " + str(bad.slice(0, 6))])
