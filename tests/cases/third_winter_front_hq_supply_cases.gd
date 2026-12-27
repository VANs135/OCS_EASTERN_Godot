extends RefCounted

## TTW 3.3a-B / 1.9 R-53-54 的静态用例：
## - 方面军 HQ 占据格进入可卸车格集合；
## - 运输破坏标记只妨碍对方；
## - 罗马尼亚铁路垮塌只妨碍轴心，并按“进入罗马尼亚的铁路边”展开。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const EventModifiers := preload("res://works/third-winter/rules/campaign_event_modifiers.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_front_hq_detrainable(expect, data)
	_check_trainbusting_owner(expect)
	_check_rumanian_rail(expect, data)


static func _check_front_hq_detrainable(expect: Callable, data: Dictionary) -> void:
	var unload := CampaignSupply.detrainable_hexes(data)
	expect.call(unload.has("B53.1"), "3.3a-B：B53.1 方面军 HQ 格是可卸车格")
	expect.call(unload.has("B35.17"), "3.3a-B：B35.17 方面军 HQ 格是可卸车格")
	expect.call(not unload.has("A10.16"), "3.3a-B：普通空地不因 HQ 规则变成可卸车格")

	var moved: Dictionary = data.opening.units.duplicate(true)
	moved["campaign-setup:698"]["hex"] = ""
	moved["test:front-hq"] = {"side": "soviet", "kind": "hq", "hqKind": "front",
		"hex": "A10.16", "deadPile": false}
	var with_hq := CampaignSupply.detrainable_hexes(data, moved)
	expect.call(with_hq.has("A10.16"), "3.3a-B：战役当前盘面的 HQ 位置优先于初设")
	expect.call(unload.has("B53.1") and not with_hq.has("B53.1"),
		"3.3a-B：HQ 离开后旧格不再因 HQ 规则保留卸车资格")
	var moved_state := data.duplicate(true)
	moved_state.opening.units = moved
	var moved_supply := CampaignSupply.facts(moved_state, "soviet")
	expect.call((moved_supply.controlled as Array).has("A10.16"),
		"3.3a-B：方面军 HQ 当前占据格必须按己方节点纳入 controlled")
	expect.call(not (moved_supply.controlled as Array).has("B53.1"),
		"3.3a-B：方面军 HQ 离开后不再把旧格当己方 controlled 节点")


static func _check_trainbusting_owner(expect: Callable) -> void:
	var state := {"turn": 5, "campaign": {"events": {"modifiers": {
		"trainbusting": [
			{"side": "soviet", "hex": "B1.1", "turn": 5},
			{"side": "axis", "hex": "B2.2", "turn": 5},
		]}}}}
	var axis: Array = EventModifiers.trainbusting_hexes(state, "axis", 5)
	var soviet: Array = EventModifiers.trainbusting_hexes(state, "soviet", 5)
	expect.call(axis == ["B1.1"], "1.9 运输破坏：苏军放的标记只妨碍轴心")
	expect.call(soviet == ["B2.2"], "1.9 运输破坏：轴心放的标记只妨碍苏军")


static func _check_rumanian_rail(expect: Callable, data: Dictionary) -> void:
	var state := {"turn": 5, "campaign": {"events": {"modifiers": {
		"railTrainbusting": {"rumania": true, "turn": 3}}}}}
	var axis: Array = EventModifiers.rail_trainbusting_hexes(state, data, "axis", 5)
	var soviet: Array = EventModifiers.rail_trainbusting_hexes(state, data, "soviet", 5)
	expect.call(not axis.is_empty(), "R-53-54：罗马尼亚铁路展开出运输破坏格")
	expect.call(soviet.is_empty(), "R-53-54：罗马尼亚铁路垮塌不妨碍苏军")
	var graph: Dictionary = data.view.mapGraph
	var on_rail := true
	for hex: String in axis:
		if not _has_rail(graph, hex):
			on_rail = false
	expect.call(on_rail, "R-53-54：展开出的每格都是铁路端点")

	var future := {"turn": 2, "campaign": {"events": {"modifiers": {
		"railTrainbusting": {"rumania": true, "turn": 3}}}}}
	expect.call(EventModifiers.rail_trainbusting_hexes(future, data, "axis", 2).is_empty(),
		"R-53-54：事件发生前不生效")


static func _has_rail(graph: Dictionary, hex: String) -> bool:
	for key: String in graph.get("edges", {}):
		var edge: Variant = graph.edges[key]
		if not edge is Dictionary or (edge as Dictionary).get("rail") == null:
			continue
		if key.split("|").has(hex):
			return true
	return false
