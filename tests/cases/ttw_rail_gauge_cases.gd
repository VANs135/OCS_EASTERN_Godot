extends RefCounted

## 第三冬各剧本的逐边初始轨距：01 按手册逐条 "line" 原文（哪条线是苏军轨距、
## 哪些线段被 Wrong Gauge 标记格标为德轨）落边；02 用 02 版 railheads 口径
## （三图 10 个端头 + 1944-01-26 的 3.1a 已转格）；03/05/06/07 按 Soviet Railheads、
## "Rail paths between these hexes and Soviet supply sources are Soviet Gauge"
## 与 Wrong Gauge Markers 划定，补给源按剧本 Supply Sources 加专规 3.1a 的已转格；
## 09 按开局战线两侧默认归属落；08 按剧本"Rail lines are Soviet gauge from s22.13
## to s21.13 and s21.09, all other rail lines German gauge"落（6 条宽轨边，其余 70 德）。
## 断言四件事：rail 边与 railGauge 键集合一一对应、值只有 standard/broad、
## 频数与落定数一致、端头与 Wrong Gauge 标记格落点正确，并抽样验证 trace 语义。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

# total/broad/standard 是数据落定值，随手册或地图库改动同步更新。
const PACKS := [
	{"rel": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles",
		"total": 1833, "broad": 171, "standard": 1662, "sample": 8,
		"hubs": ["D55.5", "D55.9", "D51.21", "D55.26", "B46.3", "B32.18", "B16.28", "B16.35"],
		"seamMarkers": ["D57.1", "D56.4", "B20.28", "B54.9"],
		"sources": ["D62.6", "D62.19", "D62.27", "B62.15", "B62.31", "B16.35"]},
	{"rel": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung",
		"total": 1833, "broad": 131, "standard": 1702, "sample": 8,
		"hubs": ["D18.0", "D44.15", "D30.25", "D20.30", "B17.7", "B17.11",
			"A60.18", "A52.19", "A48.24", "A48.33"],
		"seamMarkers": ["A48.25", "A50.33", "D20.29", "D44.22"],
		"sources": ["A62.14", "A62.20", "A62.3", "C62.25", "D43.0", "D18.0", "A50.34"]},
	{"rel": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade",
		"total": 539, "broad": 39, "standard": 500, "sample": 8,
		"hubs": ["A55.31", "A62.20"],
		"sources": ["A62.20", "A62.26"]},
	{"rel": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder",
		"total": 966, "broad": 275, "standard": 691, "sample": 8,
		"hubs": ["A17.32", "A19.21", "A20.25", "A22.2", "A24.14",
			"C31.29", "C45.27", "C50.16", "C58.11"],
		"seamMarkers": ["A41.1"],
		"sources": ["A62.14", "A62.20", "A62.26", "A62.3", "C62.14", "C62.23", "C62.24", "C62.25", "C62.26", "C62.27", "A25.35", "A50.34", "A50.35"]},
	{"rel": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike",
		"total": 539, "broad": 196, "standard": 343, "sample": 8,
		"hubs": ["A17.32", "A19.21", "A20.25", "A22.2", "A24.14"],
		"seamMarkers": ["A19.32", "A21.5", "A24.13", "A29.1", "A38.6", "A41.1"],
		"sources": ["A62.14", "A62.20", "A62.26", "A62.3", "A25.35", "A50.34", "A50.35"]},
	{"rel": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish",
		"total": 444, "broad": 137, "standard": 307, "sample": 8,
		"hubs": ["C31.29", "C45.27", "C50.16", "C58.11"],
		"seamMarkers": ["C35.35", "C41.35"],
		"sources": ["C62.14", "C62.23", "C62.24", "C62.25", "C62.26", "C62.27"]},
	{"rel": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket",
		"total": 539, "broad": 105, "standard": 434, "sample": 8,
		"hubs": ["A20.25", "A29.23", "A41.15", "A42.1", "A42.11", "A49.4"],
		"seamMarkers": ["A29.22", "A41.16", "A44.13", "A45.13", "A49.5"],
		"sources": ["A5.35", "A9.35", "A10.35", "A11.35", "A12.35", "A25.35", "A48.35", "A49.35", "A50.35", "A62.14", "A62.20", "A62.26", "A62.3", "A50.34"]},
	{"rel": "works/third-winter/data/packs/09-opening-data.json", "scenario": "09-kirovograd-armor-defense",
		"total": 78, "broad": 43, "standard": 35, "sample": 6, "hubs": []},
	{"rel": "works/third-winter/data/packs/08-opening-data.json", "scenario": "08-korsun-pocket",
		"total": 76, "broad": 6, "standard": 70, "sample": 6,
		"hubs": ["s22.13"], "seamMarkers": [], "sources": ["s22.13"]},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for spec: Dictionary in PACKS:
		_check(expect, spec)


static func _check(expect: Callable, spec: Dictionary) -> void:
	var label := _label(spec)
	var bundle := ScorpionData.read_for(str(spec.rel), str(spec.scenario))
	expect.call(bundle.ok, "%s 铁路数据包可读%s" %
		[label, "" if bundle.ok else " · " + str(bundle.get("errorMessage", ""))])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var edges: Dictionary = graph.get("edges", {})
	var ledger: Dictionary = graph.get("railGauge", {})
	var rail := 0
	var broad := 0
	var standard := 0
	var missing := ""
	var extra := ""
	var bad := ""
	for key: String in edges:
		var edge: Dictionary = edges[key]
		if edge.get("rail") == null:
			if ledger.has(key) and extra == "":
				extra = key
			continue
		rail += 1
		if not ledger.has(key):
			if missing == "":
				missing = key
			continue
		var gauge := str(ledger[key])
		if gauge == "broad":
			broad += 1
		elif gauge == "standard":
			standard += 1
		elif bad == "":
			bad = key
	expect.call(rail == int(spec.total), "%s 铁路边 %d · 实 %d" % [label, int(spec.total), rail])
	expect.call(missing == "", "%s 每条铁路都有初始轨距%s" %
		[label, "" if missing == "" else " · 缺 " + missing])
	expect.call(extra == "", "%s 轨距表只含铁路边%s" %
		[label, "" if extra == "" else " · 多 " + extra])
	expect.call(bad == "", "%s 轨距只有 standard/broad%s" %
		[label, "" if bad == "" else " · " + bad])
	expect.call(broad == int(spec.broad) and standard == int(spec.standard),
		"%s 宽/标准 %d/%d · 实 %d/%d" % [label, int(spec.broad), int(spec.standard), broad, standard])
	for hub: String in (spec.get("hubs", []) as Array):
		expect.call(_hub_on_broad(edges, ledger, hub), "%s 端头 %s 在苏联宽轨区" % [label, hub])
	for marker: String in (spec.get("seamMarkers", []) as Array):
		var state := _wrong_gauge_state(edges, ledger, marker, spec.get("hubs", []) as Array)
		expect.call(state != "missing", "%s 接缝标记格 %s 在包内（C 图 row 34/35 已补通）" % [label, marker])
		expect.call(state == "standard", "%s 接缝标记格 %s 的铁路边全为德国标准轨（与端头格共用的边除外）" % [label, marker])
	var unreached := _unreached_hub(ledger, spec.get("sources", []) as Array, spec.get("hubs", []) as Array)
	expect.call(unreached == "", "%s 每个端头都能从苏军补给源沿宽轨走到%s" %
		[label, "" if unreached == "" else " · 断在 " + unreached])
	_sample_trace(expect, label, graph, ledger, int(spec.sample))


## 从补给源沿宽轨边 BFS，返回第一个走不到的端头；全部可达返回空串。
static func _unreached_hub(ledger: Dictionary, sources: Array, hubs: Array) -> String:
	var adj: Dictionary = {}
	for key: String in ledger:
		if str(ledger[key]) != "broad":
			continue
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		var a := str(parts[0])
		var b := str(parts[1])
		if not adj.has(a):
			adj[a] = []
		if not adj.has(b):
			adj[b] = []
		(adj[a] as Array).append(b)
		(adj[b] as Array).append(a)
	var seen: Dictionary = {}
	var queue: Array = []
	for src: Variant in sources:
		var hex := str(src)
		if adj.has(hex) and not seen.has(hex):
			seen[hex] = true
			queue.append(hex)
	while not queue.is_empty():
		var cur := str(queue.pop_front())
		for nxt: Variant in (adj.get(cur, []) as Array):
			var hex := str(nxt)
			if seen.has(hex):
				continue
			seen[hex] = true
			queue.append(hex)
	for hub: Variant in hubs:
		if not seen.has(str(hub)):
			return str(hub)
	return ""


static func _hub_on_broad(edges: Dictionary, ledger: Dictionary, hub: String) -> bool:
	for key: String in edges:
		if edges[key].get("rail") == null:
			continue
		if not (str(key).split("|") as PackedStringArray).has(hub):
			continue
		if str(ledger.get(key, "")) == "broad":
			return true
	return false



## Wrong Gauge 标记格：格内有铁路边时全部应为标准轨；格不在包里返回 "missing"。
static func _wrong_gauge_state(edges: Dictionary, ledger: Dictionary, hex: String,
		hubs: Array) -> String:
	var found := false
	for key: String in edges:
		if edges[key].get("rail") == null:
			continue
		var parts: PackedStringArray = str(key).split("|")
		if not parts.has(hex):
			continue
		# 端头格自身为宽轨，与它共用的边按端头走，不计入标记格的德轨判定。
		var other := str(parts[0]) if str(parts[1]) == hex else str(parts[1])
		if (hubs as Array).has(other):
			continue
		found = true
		if str(ledger.get(key, "")) != "standard":
			return "not-standard"
	return "standard" if found else "missing"



## 宽轨边只给苏军 trace；标准轨边只给轴心。取键排序后的前 N 条各验一次。
static func _sample_trace(expect: Callable, label: String, graph: Dictionary,
		ledger: Dictionary, count: int) -> void:
	var keys: Array = ledger.keys()
	keys.sort()
	var checked := 0
	for key: Variant in keys:
		if checked >= count:
			break
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		var from := str(parts[0])
		var to := str(parts[1])
		var gauge := str(ledger[key])
		var key_check := TerrainCost.edge_key(from, to) == str(key) \
				or TerrainCost.edge_key(to, from) == str(key)
		expect.call(key_check, "%s 轨距键与边键口径一致 %s" % [label, str(key)])
		if gauge == "broad":
			expect.call(SupplyTrace.rail_can_trace(graph, from, to, "soviet")
				and not SupplyTrace.rail_can_trace(graph, from, to, "axis"),
				"%s 宽轨边只给苏军 trace %s" % [label, str(key)])
		elif gauge == "standard":
			expect.call(SupplyTrace.rail_can_trace(graph, from, to, "axis")
				and not SupplyTrace.rail_can_trace(graph, from, to, "soviet"),
				"%s 标准轨边只给轴心 trace %s" % [label, str(key)])
		checked += 1


static func _label(spec: Dictionary) -> String:
	return str(spec.scenario).substr(0, 2)
