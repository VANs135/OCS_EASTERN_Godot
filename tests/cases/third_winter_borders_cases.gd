extends RefCounted

## 剧本边界载体：边界格清单 + 从参考格不跨界的洪泛（供 1.3 的罗马尼亚境内判定）。
## 用 A 图 col 5 整列当假边界：西侧 A1–A4 被隔断，东侧 A6 起可达。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Borders := preload("res://works/third-winter/rules/borders.gd")
const AxisAllies := preload("res://works/third-winter/rules/campaign_axis_allies.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const SPECIAL_RULES := "res://works/third-winter/data/special-rules.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（边界）"))
	if not bundle.ok:
		return
	var raw := JsonFile.read(BUNDLE_REL)
	expect.call(raw.ok, "01 原始数据包可读")
	if not raw.ok:
		return
	var raw_campaign: Dictionary = (raw.value.document as Dictionary).get("campaign", {})
	expect.call(not raw_campaign.has("borders"), "01 包不再私存 campaign.borders")
	# 生产会话入口 native_bridge/local_session 直接解析 JSON，不经过 read_for；
	# 公开的 attach_special_rules 必须能对原始文档补上同一条国境线。
	var raw02 := JsonFile.read("works/third-winter/data/packs/02-opening-data.json")
	var raw02_doc: Dictionary = (raw02.value.document as Dictionary) if raw02.ok else {}
	expect.call(raw02.ok and not (raw02_doc.get("campaign", {}) as Dictionary).has("borders"),
		"02 包也不私存 campaign.borders")
	if raw02.ok:
		var attached := ScorpionData.attach_special_rules(raw02_doc)
		expect.call(attached.ok and (raw02_doc.get("campaign", {}) as Dictionary).get("borders", {}).has("rumania"),
			"原始 JSON 文档可直接注入专规集罗马尼亚边界")
	var special := JsonFile.read(SPECIAL_RULES)
	expect.call(special.ok and (special.value.document as Dictionary).get("schema") == "ttw-special-rules-v1",
		"专规集公共数据可读")
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	expect.call(Borders.inside("nosuch", data).is_empty(), "未配置的边界为空")
	var spec: Dictionary = data["campaign"]["borders"]["rumania"]
	var real: Array = spec.get("edge", [])
	expect.call(real.size() == 20 and real.has("A11.10") and real.has("A1.5"),
		"专规集已存 20 格苏罗边界段（A11.10→A1.5）")
	var line: Array = spec.get("line", [])
	expect.call(line.size() == 121 and line[0] == "C52.0" and line[13] == "C51.5" and line[14] == "C50.4"
		and line[101] == "A11.10" and line[120] == "A1.5",
		"边界线 = 海口 14 格 + 德涅茨河 88 格 + 陆上 19 格，共 121 点（主链严格逐格相邻）")
	expect.call((spec.get("edges", []) as Array).size() == 116, "边界格边 116 段（沿线逐段去重）")
	expect.call(str(spec.get("edgeOwner", "")) == "soviet", "口径：边界格归苏联侧")
	expect.call((spec.get("insideHexes", []) as Array).has("C51.1")
		and (spec.get("insideHexes", []) as Array).has("C50.1"), "海口段的 C51.1/C50.1 归罗马尼亚侧")
	expect.call((spec.get("seaBlock", []) as Array).has("C52.0")
		and (spec.get("seaBlock", []) as Array).has("C52.1")
		and (spec.get("seaBlock", []) as Array).has("C51.2"), "海口东侧封口格 C51.2/C52.0/C52.1 在 seaBlock")
	expect.call(Borders.edge("rumania", data).size() >= 115, "阻断集合含整条 line（减去 insideHexes）")
	var rum := Borders.inside("rumania", data)
	expect.call(rum.has("A1.4") and rum.has("C51.1") and not rum.has("C51.2")
		and not rum.has("A12.10") and rum.has("A10.9") and not rum.has("A10.10")
		and rum.size() == 1615,
		"罗马尼亚境内闭合：C51.1/A10.9 在内、C51.2/A10.10 在外，境内 1615 格")
	expect.call(not Borders.is_inside("rumania", "A11.10", data)
		and not Borders.is_inside("rumania", "A1.5", data), "边界格本身不入罗马尼亚境内")
	# 2.5a：境内罗军不得离开；边界格（罗军边境团开局格）算已进入边境；
	# 境外罗军只能留在 C/D。
	var rum_unit := {"definition": "land:id:4256"}
	expect.call(AxisAllies.step_error({}, data, rum_unit, "C11.33", "C55.4") == "allied_rumanian_leave",
		"2.5a 境内罗军进入境外 C 图格被拒")
	expect.call(AxisAllies.step_error({}, data, rum_unit, "A30.3", "A30.2") == "",
		"2.5a 边界格罗军可进入罗马尼亚内陆")
	expect.call(AxisAllies.step_error({}, data, rum_unit, "A30.3", "A30.4") == "allied_rumanian_leave",
		"2.5a 边界格罗军进入境外 A 图格被拒")
	expect.call(AxisAllies.step_error({}, data, rum_unit, "D44.1", "D24.6") == "",
		"2.5a 境外罗军留在 D 图内可移动")
	expect.call(AxisAllies.step_error({}, data, rum_unit, "D44.1", "A30.3") == "allied_rumanian_cd_only",
		"2.5a 境外罗军不得进入 A/B 图")
	var released := {"campaign": {"events": {"modifiers": {"geographyReleases": {"rumanian": 1}}}}}
	expect.call(AxisAllies.step_error(released, data, rum_unit, "C11.33", "C55.4") == "",
		"2.5a geography-release 后解除限制")
	# 图缘封边：走出地图没有格边可走，移动层按 movement_passable 拒（离图只能走 off: 虚拟框）。
	var graph: Dictionary = data["view"]["mapGraph"]
	expect.call(TerrainCost.step_cost(graph, "A1.5", "A0.5", "leg", "dry", true, data) == null,
		"图缘外无格：A1.5 往图外走没有可通行格边（除离图区外不得离图）")
	expect.call(TerrainCost.step_cost(graph, "A1.5", "A1.4", "leg", "dry", true, data) != null,
		"图内相邻格 A1.5→A1.4 可通行")
	var edge: Array = []
	for row in range(0, 36):
		var hex := "A5.%d" % row
		if data.view.mapGraph.neighbors.has(hex):
			edge.append(hex)
	data.campaign["borders"] = {"test": {"edge": edge, "inside": ["A7.5"]}}
	var inside := Borders.inside("test", data)
	expect.call(inside.has("A7.5"), "参考格落在境内")
	expect.call(not inside.has("A5.5"), "边界格本身不算境内")
	expect.call(inside.has("A6.5"), "边界东侧的邻格在境内")
	expect.call(inside.size() > 10, "境内洪泛到可达区域")
	expect.call(Borders.is_inside("test", "A7.5", data)
		and not Borders.is_inside("test", "A5.5", data), "单格查询与集合一致")
	expect.call(Borders.edge("test", data).size() == edge.size(), "边界格清单按配置返回")
	# 专规集边界不是 01 私产：02/03/06 的战役包也必须装配同一条国境线，2.5a 才不再只对 01 生效。
	_check_campaign_border(ctx, "02-gotterdammerung", "02", 1615, "A30.3", "A30.4")
	_check_campaign_border(ctx, "03-red-thunder", "03", 1615, "A30.3", "A30.4")
	_check_campaign_border(ctx, "06-rumanian-finish", "06", 2170, "", "")


static func _check_campaign_border(ctx: Dictionary, scenario_id: String, pack_no: String,
		inside_count: int, from_hex: String, to_hex: String) -> void:
	var expect: Callable = ctx.expect
	var path := "works/third-winter/data/packs/%s-opening-data.json" % pack_no
	var loaded := ScorpionData.read_for(path, scenario_id)
	expect.call(loaded.ok, "%s 数据包可读（专规集边界）" % pack_no)
	if not loaded.ok:
		return
	var data: Dictionary = loaded.value as Dictionary
	var borders: Dictionary = data["campaign"].get("borders", {})
	expect.call(borders.has("rumania"), "%s 装配专规集罗马尼亚边界" % pack_no)
	var inside := Borders.inside("rumania", data)
	expect.call(inside.size() == inside_count, "%s 境内洪泛 %d 格" % [pack_no, inside_count])
	var rum := _first_rumanian(data)
	expect.call(rum != "", "%s 目录含罗军定义" % pack_no)
	if rum == "" or to_hex == "":
		return
	expect.call(AxisAllies.step_error({}, data, {"definition": rum}, from_hex, to_hex) == "allied_rumanian_leave",
		"%s 2.5a 罗军从边界格进入境外被拒" % pack_no)


static func _first_rumanian(data: Dictionary) -> String:
	var rebuild: Dictionary = data.get("view", {}).get("catalog", {}).get("rebuild", {})
	for definition: String in rebuild:
		if str(rebuild[definition].get("nation", "")) == "Rum":
			return definition
	return ""
