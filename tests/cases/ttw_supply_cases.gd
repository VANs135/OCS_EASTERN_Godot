extends RefCounted

## 各作开局补给源（view.supplySources）。口径按 TTW 专规 2.1a（轴心）、3.1a（苏军）
## 与各剧本 Supply Sources 原文逐作核算：
##   01（1943-09，四图）为 TS oracle 基准，集合不动，作为图边交通格模板；
##   02 同四图，按日期转换（Korosten 与以东 1944-01-01 转苏、D 南缘 1944-01-08 转苏、
##     B2.35 1943-10-08 转苏）；
##   03/05 地图裁到 A+C / 仅 A，轴心按 2.1a 限该图组，苏军取剧本写的东缘；
##   04 单 A 1943-12 开局，1-1 前 Korosten 仍属轴心；05 于 1944-02-05 把 Rovno 及以东转苏；
##   06 单 C；07 轴心由剧本明列 7 格覆盖推算，苏军北缘按前线（A5.35-A12.35 为德控）收窄；
##   08/09 剧本自列。
## 断言：源格都是可玩格、双方计数与落定一致、若干关键格的归属。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")

const PACKS := [
	{"rel": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles",
		"axis": 59, "soviet": 21,
		"in_axis": ["A50.34", "B2.35", "A1.11", "C1.5", "C34.0"],
		"in_soviet": ["B16.35", "B62.4", "D62.6"]},
	{"rel": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung",
		"axis": 46, "soviet": 34,
		"in_axis": ["A25.35", "A19.35", "A1.11", "C1.5", "C44.0"],
		"in_soviet": ["A50.34", "A50.35", "A59.35", "B2.35", "D10.0", "D59.0", "B16.35"]},
	{"rel": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder",
		"axis": 41, "soviet": 16,
		"in_axis": ["A1.11", "A12.35", "A5.35", "C1.5", "C34.0", "C14.0"],
		"in_soviet": ["A62.20", "A62.0", "C62.14", "C62.7"]},
	{"rel": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade",
		"axis": 27, "soviet": 2,
		"in_axis": ["A1.11", "A12.35", "A50.34", "A59.35"],
		"in_soviet": ["A62.20", "A62.26"]},
	{"rel": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike",
		"axis": 21, "soviet": 12,
		"in_axis": ["A7.1", "A12.1", "A1.11", "A19.35", "A5.35"],
		"in_soviet": ["A62.20", "A62.14", "A62.30"]},
	{"rel": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish",
		"axis": 22, "soviet": 4,
		"in_axis": ["C1.5", "C14.0", "C46.0"],
		"in_soviet": ["C62.14", "C62.25", "C62.30", "C62.7"]},
	{"rel": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket",
		"axis": 7, "soviet": 20,
		"in_axis": ["A33.3", "A21.7", "A11.11", "A7.16", "A4.18", "A1.22", "A1.24"],
		"in_soviet": ["A19.35", "A25.35", "A59.35", "A62.20"],
		"not_soviet": ["A1.35", "A5.35", "A8.35", "A12.35"]},
	{"rel": "works/third-winter/data/packs/08-opening-data.json", "scenario": "08-korsun-pocket",
		"axis": 4, "soviet": 13,
		"in_axis": ["s1.03", "s1.06", "s7.01", "s15.01"],
		"in_soviet": ["s22.02", "s1.14"]},
	{"rel": "works/third-winter/data/packs/09-opening-data.json", "scenario": "09-kirovograd-armor-defense",
		"axis": 1, "soviet": 1,
		"in_axis": ["D1.26"],
		"in_soviet": ["D31.26"]},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for spec: Dictionary in PACKS:
		_check(expect, spec)
	for spec: Dictionary in RAILHEAD_PACKS:
		_check_railheads(expect, spec)


## 03/05/06 的 `opening.railheads` 只给 hex 字符串（01 用 {side, hex} 字典）。
## 断言两件事：这些端头都进可卸车格（否则铁路 trace 无法在端头收尾），
## 以及每个端头都能沿宽轨铁路从本方补给源走到（手册写"端头到苏军补给源的铁路为苏军轨距"）。
const RAILHEAD_PACKS := [
	{"rel": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder"},
	{"rel": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike"},
	{"rel": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish"},
]


static func _check_railheads(expect: Callable, spec: Dictionary) -> void:
	var label := str(spec.scenario).substr(0, 2)
	var bundle := ScorpionData.read_for(str(spec.rel), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读" % label)
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var heads: Array = data.get("opening", {}).get("railheads", [])
	var unload: Dictionary = CampaignSupply.detrainable_hexes(data)
	var not_unloadable: Array = []
	for marker: Variant in heads:
		var hex := str(marker.get("hex", "")) if marker is Dictionary else str(marker)
		if hex != "" and not unload.has(hex):
			not_unloadable.append(hex)
	expect.call(not_unloadable.is_empty(), "%s %d 个铁路端头都可卸车%s" %
		[label, heads.size(), "" if not_unloadable.is_empty() else " · 缺 " + str(not_unloadable)])
	# 宽轨铁路可达：从本方补给源出发，只走 rail 且 gauge=broad 的边。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var edges: Dictionary = graph.get("edges", {})
	var ledger: Dictionary = graph.get("railGauge", {})
	var sources: Array = data.get("view", {}).get("supplySources", {}).get("soviet", [])
	var seen := {}
	var queue: Array = []
	for origin: String in sources:
		if not seen.has(origin):
			seen[origin] = true
			queue.append(origin)
	var index := 0
	while index < queue.size():
		var from: String = queue[index]
		index += 1
		for to: String in graph.get("neighbors", {}).get(from, []):
			var key := "%s|%s" % [from, to]
			var edge: Variant = edges.get(key, edges.get("%s|%s" % [to, from], null))
			if edge == null or edge.get("rail") == null:
				continue
			if str(ledger.get(key, ledger.get("%s|%s" % [to, from], "standard"))) != "broad":
				continue
			if not seen.has(to):
				seen[to] = true
				queue.append(to)
	var unreached: Array = []
	for marker: Variant in heads:
		var hex := str(marker.get("hex", "")) if marker is Dictionary else str(marker)
		if hex != "" and not seen.has(hex):
			unreached.append(hex)
	expect.call(unreached.is_empty(), "%s 端头沿宽轨铁路可达补给源%s" %
		[label, "" if unreached.is_empty() else " · 断 " + str(unreached)])


static func _check(expect: Callable, spec: Dictionary) -> void:
	var label := str(spec.scenario).substr(0, 2)
	var bundle := ScorpionData.read_for(str(spec.rel), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读%s" %
		[label, "" if bundle.ok else " · " + str(bundle.get("errorMessage", ""))])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var sources: Dictionary = data.get("view", {}).get("supplySources", {})
	var axis_list: Array = sources.get("axis", [])
	var soviet_list: Array = sources.get("soviet", [])
	expect.call(axis_list.size() == int(spec.axis) and soviet_list.size() == int(spec.soviet),
		"%s 补给源 德/苏 %d/%d · 实 %d/%d" %
		[label, int(spec.axis), int(spec.soviet), axis_list.size(), soviet_list.size()])
	var hex_ids := {}
	for hex: String in data.get("hexIds", []):
		hex_ids[hex] = true
	var outside: Array = []
	for side: String in ["axis", "soviet"]:
		for hex: String in sources.get(side, []):
			if not hex_ids.has(hex):
				outside.append("%s:%s" % [side, hex])
	expect.call(outside.is_empty(), "%s 补给源都落在可玩格上%s" %
		[label, "" if outside.is_empty() else " · 出界 " + str(outside.slice(0, 4))])
	var wrong: Array = []
	for hex: String in spec.get("in_axis", []):
		if not axis_list.has(hex):
			wrong.append("轴缺 " + hex)
		if soviet_list.has(hex):
			wrong.append("轴/苏重叠 " + hex)
	for hex: String in spec.get("in_soviet", []):
		if not soviet_list.has(hex):
			wrong.append("苏缺 " + hex)
		if axis_list.has(hex):
			wrong.append("苏/轴重叠 " + hex)
	for hex: String in spec.get("not_soviet", []):
		if soviet_list.has(hex):
			wrong.append("不应属苏 " + hex)
	expect.call(wrong.is_empty(), "%s 关键格归属%s" %
		[label, "" if wrong.is_empty() else " · " + str(wrong)])
