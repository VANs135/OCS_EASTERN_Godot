extends RefCounted

## 桥层取费：OCS §13.8b 架桥降档 + TTW §1.5 Pontoon Track Bridge。
## 全部走 scripts/rules/series/terrain_cost.gd::step_cost 的 overlay，不写回地图库。

const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const Bridges := preload("res://works/third-winter/rules/campaign_bridges.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_major_engineer(expect)
	_check_pontoon(expect)
	_check_minor_downgrade(expect)
	_check_untouched_edges(expect)
	_check_trace(expect)
	_check_definition_fallback(expect)
	_check_own_bridge_exception(expect)
	_check_scorpion_board(expect)


## 大连河：无桥不可通行 → 工程兵降为小河 4 → 舟桥按 track 1。
static func _check_major_engineer(expect: Callable) -> void:
	var graph := _graph("major")
	var hq := _unit("hq", "a1")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "track", "dry") == null,
		"大河无桥履带不可通行")
	var state := _state([hq])
	var overlay: Dictionary = Bridges.overlay(state, graph, "axis", "a1", "a2")
	expect.call(overlay == {"a1|a2": {"river": "minor"}}, "指挥部把大河格边降为小河")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "track", "dry", true, {}, overlay) == 4.0,
		"13.8b 降档后为大河格内 1 + 小河 3")
	hq["moveMode"] = true
	expect.call(Bridges.overlay(_state([hq]), graph, "axis", "a1", "a2").is_empty(),
		"翻到移动面不再具备工程能力")
	hq["moveMode"] = false
	hq["side"] = "soviet"
	expect.call(Bridges.overlay(_state([hq]), graph, "axis", "a1", "a2").is_empty(),
		"架桥只对友军生效")


## 舟桥：朝战斗面才架 track 桥，离开或翻面即消失。
static func _check_pontoon(expect: Callable) -> void:
	var graph := _graph("major")
	var pontoon := _unit("land", "a1")
	pontoon["abilities"] = ["engineering", "pontoon"]
	var state := _state([pontoon])
	var overlay: Dictionary = Bridges.overlay(state, graph, "axis", "a1", "a2")
	expect.call(overlay == {"a1|a2": {"bridge": true, "route": "track"}}, "舟桥战斗面架 track 桥")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "track", "dry", true, {}, overlay) == 1.0,
		"1.5 过桥按 track 1 MP")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "wheel", "mud", true, {}, overlay) == 4.0,
		"泥泞轮式过 track 桥按 TEC 4 MP")
	pontoon["moveMode"] = true
	expect.call(Bridges.overlay(_state([pontoon]), graph, "axis", "a1", "a2").is_empty(),
		"舟桥翻到移动面不出桥")
	pontoon["moveMode"] = false
	pontoon["mode"] = "strat"
	expect.call(Bridges.overlay(_state([pontoon]), graph, "axis", "a1", "a2").is_empty(),
		"战略模式舟桥不出桥")
	pontoon["mode"] = "combat"
	pontoon["hex"] = "a3"
	expect.call(Bridges.overlay(_state([pontoon]), graph, "axis", "a1", "a2").is_empty(),
		"舟桥离开该格桥即消失")
	expect.call(Bridges.pontoon_edges(_state([pontoon]), graph, pontoon).is_empty(),
		"离格后没有覆盖边")


## 小河：降为无额外消耗。
static func _check_minor_downgrade(expect: Callable) -> void:
	var graph := _graph("minor")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "track", "dry") == 4.0,
		"小河履带 1 + 3")
	var engineer := _unit("land", "a2")
	engineer["abilities"] = ["engineer"]
	var overlay: Dictionary = Bridges.overlay(_state([engineer]), graph, "axis", "a1", "a2")
	expect.call(overlay == {"a1|a2": {"river": "none"}}, "工程兵把小河降为无额外消耗")
	expect.call(TerrainCost.step_cost(graph, "a1", "a2", "track", "dry", true, {}, overlay) == 1.0,
		"降档后只算格内 1")
	engineer["abilities"] = ["pioneer"]
	expect.call(Bridges.overlay(_state([engineer]), graph, "axis", "a1", "a2").is_empty(),
		"普通工兵不算工程能力（13.8 开头）")


## 印刷桥与伏尔加级不受影响。
static func _check_untouched_edges(expect: Callable) -> void:
	var pontoon := _unit("land", "a1")
	pontoon["abilities"] = ["pontoon"]
	var printed := _graph("major")
	printed.edges["a1|a2"]["bridge"] = true
	expect.call(Bridges.overlay(_state([pontoon]), printed, "axis", "a1", "a2").is_empty(),
		"印刷桥不受舟桥影响")
	var volga := _graph("volga")
	expect.call(Bridges.overlay(_state([pontoon]), volga, "axis", "a1", "a2").is_empty(),
		"伏尔加级格边不归桥层处理")
	var open_edge := _graph("")
	expect.call(Bridges.overlay(_state([pontoon]), open_edge, "axis", "a1", "a2").is_empty(),
		"无河格边不需要桥")


static func _graph(river: String) -> Dictionary:
	var edge := {}
	if river != "":
		edge["river"] = river
	return {
		"terrains": {"a1": ["Open"], "a2": ["Open"], "a3": ["Open"]},
		"edges": {"a1|a2": edge},
		"neighbors": {"a1": ["a2"], "a2": ["a1"]},
	}


## 补给追溯（12.3d）：舟桥是图上桥，追溯能过；13.8b 架桥只管单位进出，追溯不算。
static func _check_trace(expect: Callable) -> void:
	var graph := _graph("major")
	var pontoon := _unit("land", "a1")
	pontoon["abilities"] = ["pontoon"]
	var by_hex := Bridges.occupied(_state([pontoon]))
	var ov: Dictionary = Bridges.overlay_from(by_hex, graph, "axis", "a1", "a2", false)
	expect.call(not ov.is_empty(), "追溯能看到舟桥 track 桥")
	expect.call(TerrainCost.campaign_trace_step_cost(graph, "a1", "a2", "leg", "dry", {}, ov) == 1.0,
		"追溯过舟桥按 1 MP")
	var hq := _unit("hq", "a1")
	by_hex = Bridges.occupied(_state([hq]))
	expect.call(Bridges.overlay_from(by_hex, graph, "axis", "a1", "a2", false).is_empty(),
		"追溯不吃 13.8b 架桥降档")
	var blocked: Variant = TerrainCost.campaign_trace_step_cost(graph, "a1", "a2", "leg", "dry", {})
	expect.call(not (blocked is float) and not (blocked is int), "无桥时追溯过不了大河")


static func _unit(kind: String, hex: String) -> Dictionary:
	return {"side": "axis", "combat": true, "kind": kind, "hex": hex, "mode": "combat",
		"moveMode": false, "reserve": false}


static func _state(units: Array) -> Dictionary:
	var indexed := {}
	for index in units.size():
		indexed["u%d" % index] = units[index]
	return {"opening": {"units": indexed}}


## 08 对局的单位只带 definition，工程/舟桥资格要回落到编成表（13.8a）。
static func _check_definition_fallback(expect: Callable) -> void:
	var graph := _graph("major")
	var definitions := {"hq:x": {"kind": "hq", "abilities": ["aa_mod", "engineering", "hq"]},
		"land:x": {"kind": "land", "abilities": ["pontoon"]}}
	var hq := {"side": "axis", "combat": true, "definition": "hq:x", "hex": "a1", "mode": "combat",
		"moveMode": false, "reserve": false}
	expect.call(Bridges.unit_kind(hq, definitions) == "hq", "编成表回落的 kind 是 hq")
	expect.call(Bridges.has_engineering_ability(hq, definitions), "只带 definition 的指挥部有工程能力")
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a1", "a2", true, definitions)
		== {"a1|a2": {"river": "minor"}}, "playing 盘面的 definition 单位也能降档")
	hq["moveMode"] = true
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a1", "a2", true, definitions).is_empty(),
		"翻到移动面即失能")
	var own := _unit("land", "a2")
	own["abilities"] = ["pontoon"]
	expect.call(Bridges.overlay(_playing([own]), graph, "axis", "a1", "a2")
		== {"a1|a2": {"bridge": true, "route": "track"}}, "单位自带 abilities 时按自身字段判")


## 13.8b 例外：工程单位切移动面后，别人不能用它的桥，它自己能靠这座桥离开。
static func _check_own_bridge_exception(expect: Callable) -> void:
	var graph := _graph("major")
	var definitions := {"hq:x": {"kind": "hq", "abilities": ["aa_mod", "engineering", "hq"]}}
	var hq := {"side": "axis", "combat": true, "definition": "hq:x", "hex": "a1", "mode": "combat",
		"moveMode": false, "reserve": false}
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a1", "a2", true, definitions, hq)
		== {"a1|a2": {"river": "minor"}}, "战斗面指挥部照常降档")
	hq["moveMode"] = true
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a1", "a2", true, definitions).is_empty(),
		"切移动面后对别的单位不再成桥")
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a1", "a2", true, definitions, hq)
		== {"a1|a2": {"river": "minor"}}, "失能后自己仍可用自己的桥离开")
	expect.call(Bridges.overlay(_playing([hq]), graph, "axis", "a2", "a1", true, definitions, hq).is_empty(),
		"例外只限离开自己所在格，反向进入不算")
	var reserve_hq := hq.duplicate(true)
	reserve_hq["moveMode"] = false
	reserve_hq["reserve"] = true
	expect.call(Bridges.overlay(_playing([reserve_hq]), graph, "axis", "a1", "a2", true, definitions,
		reserve_hq).is_empty(), "预备状态不是切模式，不享例外")
	var pontoon := {"side": "axis", "combat": true, "kind": "land", "hex": "a1", "mode": "combat",
		"moveMode": true, "abilities": ["pontoon"]}
	expect.call(Bridges.overlay(_playing([pontoon]), graph, "axis", "a1", "a2", true, {}, pontoon).is_empty(),
		"舟桥切移动面后本来就不成桥（1.5）")


## 08 实库：s3.16 的苏军指挥部挨着小河，降档后 s3.16→s3.17 只算格内 1。
static func _check_scorpion_board(expect: Callable) -> void:
	var loaded := JsonFile.read(
		ProjectSettings.globalize_path("res://").trim_suffix("/") \
		+ "/works/third-winter/data/packs/08-opening-data.json")
	expect.call(loaded.get("ok", false), "08 初设包可读")
	if not loaded.get("ok", false):
		return
	var data: Dictionary = loaded.value.document
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var state: Dictionary = {"opening": {"units": data.get("opening", {}).get("units", {}).duplicate(true)}}
	expect.call(Bridges.overlay(state, graph, "soviet", "s3.16", "s3.17", true, definitions)
		== {"s3.16|s3.17": {"river": "none"}}, "08 s3.16 的指挥部把小河格边降为无额外消耗")
	expect.call(TerrainCost.step_cost(graph, "s3.16", "s3.17", "leg", "dry", true, data,
		{"s3.16|s3.17": {"river": "none"}}) == 1.0, "降档后只算格内 1 MP")
	expect.call(TerrainCost.step_cost(graph, "s3.16", "s3.17", "leg", "dry", true, data) == 2.0,
		"不降档时小河格边另加")
	# 13.8b"冻结的河流是否应用架桥效果视具体规则而定"：TTW 无相反规定，按适用处理。
	expect.call(TerrainCost.step_cost(graph, "s3.16", "s3.17", "wheel", "freeze", true, data,
		{"s3.16|s3.17": {"river": "none"}}) == 3.0, "冻结轮式降档后只算 Woods 3")
	expect.call(TerrainCost.step_cost(graph, "s3.16", "s3.17", "wheel", "freeze", true, data) == 6.0,
		"冻结轮式不降档 3 + 3")
	var hq_id := "setup:hq:id:2530:1"
	state.opening.units[hq_id]["moveMode"] = true
	expect.call(Bridges.overlay(state, graph, "soviet", "s3.16", "s3.17", true, definitions).is_empty(),
		"该指挥部翻面后桥消失")
	expect.call(Bridges.overlay(state, graph, "soviet", "s3.16", "s3.17", true, definitions,
		state.opening.units[hq_id]) == {"s3.16|s3.17": {"river": "none"}},
		"翻面后它自己仍可用这座桥离开 s3.16")


static func _playing(units: Array) -> Dictionary:
	var indexed := {}
	for index in units.size():
		indexed["u%d" % index] = units[index]
	return {"kind": "playing", "units": indexed}