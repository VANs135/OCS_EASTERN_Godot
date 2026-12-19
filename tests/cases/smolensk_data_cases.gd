extends RefCounted

const Catalog := preload("res://works/smolensk/data/catalog.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")
const Rules := preload("res://works/smolensk/rules/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var cmp: Callable = ctx.compare
	var loaded := Catalog.load_catalog()
	expect.call(loaded.ok, "斯摩棱斯克数据 · 读取并校验剧本清单 %s" % loaded.get("errorMessage", ""))
	if not loaded.ok:
		return
	var data: Dictionary = loaded.value
	cmp.call(data.source.files.size(), 18, "斯摩棱斯克数据 · 源数据文件数")
	for file: String in data.source.files:
		cmp.call(FileAccess.get_sha256(Catalog.ROOT + "/data/source/" + file), data.source.files[file],
			"斯摩棱斯克数据 · SHA-256 " + file)

	cmp.call(data.documents.axisUnits.units.size() + data.documents.sovietUnits.units.size(), 449,
		"斯摩棱斯克数据 · 原始地面算子记录")
	cmp.call(data.groundUnits.size(), 435, "斯摩棱斯克数据 · 合并同 ID 的 14 种中性算子")
	cmp.call(data.groundUnits["neutral-airbase-1"].side, "both", "斯摩棱斯克数据 · 共享中性算子可查")
	cmp.call(data.aircraft.size(), 22, "斯摩棱斯克数据 · 空军机型记录")
	cmp.call(data.formations.size(), 17, "斯摩棱斯克数据 · 编队记录")
	cmp.call(data.documents.axisArrivals.blocks.size(), 12, "斯摩棱斯克数据 · 轴方到达日期块")
	cmp.call(data.documents.sovietArrivals.blocks.size(), 14, "斯摩棱斯克数据 · 苏方到达日期块")
	cmp.call(data.documents.scenarioSetup.entries.size(), 1184, "斯摩棱斯克数据 · 逐条初设")
	cmp.call(_bad_setup_refs(data), [], "斯摩棱斯克数据 · 全部初设链接指向存在的格与单位")
	cmp.call(data.map.cells.size(), 2156, "斯摩棱斯克数据 · 图内格含半格")
	cmp.call(data.map.printedEdges.size(), 1511, "斯摩棱斯克数据 · 有要素的图内格边")
	cmp.call(data.map.offMapStubs.size(), 36, "斯摩棱斯克数据 · 边缘引入线")
	cmp.call(data.map.printedHedgehogs.size(), 57, "斯摩棱斯克数据 · 印刷环形工事")
	expect.call(data.map.cells.has("44.00") and not data.map.cells.has("43.00"),
		"斯摩棱斯克数据 · 保留真 .00 边格和裁切边界")
	expect.call(data.map.neighbors["19.27"].has("19.28") and data.map.neighbors["19.28"].has("19.27"),
		"斯摩棱斯克数据 · 维捷布斯克两格双向相邻")
	cmp.call(MapData.edge_key("44.00", "43.01"), MapData.edge_key("43.01", "44.00"),
		"斯摩棱斯克数据 · 跨格边无方向依赖")

	var expected := {"Intro": ["Intro", 29, 1, "intro"], "1": ["1", 197, 19, "standard"],
		"2": ["1", 197, 8, "short"], "3": ["3", 314, 15, "standard"],
		"4": ["3", 314, 4, "short"], "5": ["5", 376, 10, "standard"],
		"6": ["5", 376, 5, "standard"], "7": ["7", 268, 5, "standard"]}
	cmp.call(data.registry.size(), expected.size(), "斯摩棱斯克数据 · 八个剧本都登记")
	for item: Dictionary in data.registry:
		var result := Catalog.scenario_data(data, item.scenarioId)
		expect.call(result.ok, "斯摩棱斯克数据 · 按剧本读取 " + item.scenarioId)
		if not result.ok:
			continue
		var scenario: Dictionary = result.value
		var entry: Dictionary = scenario.manifest.data
		cmp.call([entry.setupSourceId, scenario.setupEntries.size(), scenario.turnDates.size(), entry.victoryProfile],
			expected[entry.sourceId], "斯摩棱斯克数据 · 初设来源、条数、回合及胜负 " + item.scenarioId)
		expect.call(bool(item.playable) and str(item.get("dataStatus", "")) == "data-pack",
			"斯摩棱斯克数据 · 八个剧本均可由原生入口开局 " + item.scenarioId)
	var intro: Dictionary = Catalog.scenario_data(data, "00-vitebsk").value
	cmp.call(intro.playArea.size(), 267, "斯摩棱斯克数据 · 入门活动范围")
	expect.call(intro.playArea.has("01.31") and not intro.playArea.has("02.31") and not intro.playArea.has("25.30"),
		"斯摩棱斯克数据 · 入门范围使用旧库逐格清单")
	cmp.call(intro.manifest.setup.firstWeather, {"ground": "good", "air": "limited"},
		"斯摩棱斯克数据 · 入门天气规范化为规则集可读值")
	expect.call(intro.scenario.singlePlayerTurn and intro.scenario.setup.optionalRulesForbidden,
		"斯摩棱斯克数据 · 保留入门的单玩家回合与选项限制")
	cmp.call(Catalog.scenario_data(data, "unknown").ok, false, "斯摩棱斯克数据 · 未知剧本明确拒绝")

	var compiled := Rules.compile()
	expect.call(compiled.ok, "斯摩棱斯克数据 · 装配既有专规集")
	if compiled.ok:
		var rule_data: Dictionary = compiled.value.provides["smolensk.ruleData"].value
		var short_hexes: Array = []
		for text: String in data.documents.scenarios.victory.scenario2HexList:
			short_hexes.append(MapData.normalize_hex(text.get_slice(" ", 0)))
		cmp.call(rule_data.victory.shortListedHexes, short_hexes, "斯摩棱斯克数据 · 短剧本胜利目标与专规相符")
		for side: String in rule_data.victory.cities:
			for city_hexes: Array in rule_data.victory.cities[side].values():
				for hex: String in city_hexes:
					expect.call(data.map.cells.has(hex), "斯摩棱斯克数据 · 专规胜利城市图上有格 " + hex)


static func _bad_setup_refs(catalog: Dictionary) -> Array:
	var missing: Array = []
	var definitions := {"unit": catalog.groundUnits, "formation": catalog.formations, "aircraft": catalog.aircraft}
	for entry: Dictionary in catalog.documents.scenarioSetup.entries:
		var id: Variant = entry.get("unitId")
		if id != null and not definitions.get(entry.get("unitIdKind"), {}).has(id):
			missing.append(id)
		for subordinate: Dictionary in entry.get("subordinates", []):
			var child_id: Variant = subordinate.get("unitId")
			if child_id != null and not catalog.groundUnits.has(child_id):
				missing.append(child_id)
		for hex: String in entry.locationHexes:
			if not catalog.map.cells.has(MapData.normalize_hex(hex)):
				missing.append(hex)
	return missing
