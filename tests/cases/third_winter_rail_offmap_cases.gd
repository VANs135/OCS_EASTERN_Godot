extends RefCounted

## TTW 1.2a：离图铁路。货物运出图再运回本方另一图边，运力只收一次；
## 出图/回图点必须是边缘且有该方可用轨距铁路的格；货物不得在图外结束。

const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _fixture_data()

	# 1) SP 从 h1 出图（off:h2）再从 h3 回图，走到 h4。运力只收 1 SP = 1 点。
	var loaded: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "supplyHex": "h1", "tokens": 4}, data)
	expect.call(loaded.ok, "SP 装车（离图用例）")
	if not loaded.ok:
		return
	var crossed: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE,
			"path": ["h1", "h2", "off:h2", "off:h3", "h3", "h4"]}, data)
	expect.call(crossed.ok, "SP 可以运出图再运回：" + str(crossed.get("errorMessage", "")))
	expect.call(crossed.ok and float(crossed.value.railTransport.used) == 1.0, "离图段不收额外运力")
	expect.call(crossed.ok and str(crossed.value.railTransport.aboardSp.hex) == "h4", "货物落在图上终点")

	# 2) 单位也能这样走；出图段对单位同样合法，终点必须在图上。
	var boarded: Dictionary = CampaignRailTransport.apply(_fixture_state(true), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "unitId": "u1"}, data)
	expect.call(boarded.ok, "单位登车（离图用例）")
	if boarded.ok:
		var moved: Dictionary = CampaignRailTransport.apply(boarded.value, "axis",
			{"type": CampaignRailTransport.TYPE_MOVE, "unitId": "u1",
				"path": ["h1", "h2", "off:h2", "off:h3", "h3", "h4"]}, data)
		expect.call(moved.ok, "单位可以运出图再运回：" + str(moved.get("errorMessage", "")))
		expect.call(moved.ok and str(moved.value.opening.units.u1.hex) == "h4", "单位落在图上终点")

	# 3) 只出图不回图：不允许（货物不得停在图外）。
	var dangling: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "path": ["h1", "h2", "off:h2"]}, data)
	expect.call(not dangling.ok and str(dangling.get("errorCode")) == "rail_offmap_end",
		"只出图不回图被拒")

	# 4) 出图点没有铁路（f1 是空地）：不是合法离图框。
	var no_rail: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "path": ["h1", "h2", "off:f1", "off:h3", "h3", "h4"]}, data)
	expect.call(not no_rail.ok and str(no_rail.get("errorCode")) == "rail_offmap_hex",
		"无铁路的边缘格不能作出图框")

	# 5) 出图点铁路是敌方轨距：也不可用。
	var broad := _fixture_data()
	(broad.view.mapGraph.railGauge as Dictionary)["h1|h2"] = "broad"
	(broad.view.mapGraph.railGauge as Dictionary)["h2|h3"] = "broad"
	var wrong_gauge: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "path": ["h1", "h2", "off:h2", "off:h3", "h3", "h4"]}, broad)
	expect.call(not wrong_gauge.ok and str(wrong_gauge.get("errorCode")) == "rail_offmap_hex",
		"敌方轨距的灯格不能用作离图框")


## h1–h2–h3–h4 一条标准轨铁路，四格都是边缘（邻格少于 6）；f1 是没铁路的空地边缘。
static func _fixture_data() -> Dictionary:
	var gauge := {}
	return {"view": {
		"mapGraph": {
			"neighbors": {"h1": ["h2", "f1"], "h2": ["h1", "h3"], "h3": ["h2", "h4"],
				"h4": ["h3"], "f1": ["h1"]},
			"edges": {"h1|h2": {"rail": "single"}, "h2|h3": {"rail": "single"},
				"h3|h4": {"rail": "single"}},
			"railGauge": gauge,
			"terrains": {"h1": ["Open"], "h2": ["Village"], "h3": ["Open"],
				"h4": ["Major City"], "f1": ["Open"]}},
		"railGauge": gauge}}


static func _fixture_state(with_unit := false) -> Dictionary:
	var units := {}
	if with_unit:
		units["u1"] = {"id": "u1", "side": "axis", "kind": "land", "combat": true, "hex": "h1",
			"mode": "move", "moveMode": true, "currentRe": 2, "printedRe": 2, "mobility": "wheel",
			"moveMa": 8, "allowance": 8}
	return {
		"kind": "playing",
		"turn": 1,
		"cursor": {"phase": "movement", "phasing": "axis"},
		"supplyDumps": {"axis": {"h1": 8}},
		"opening": {
			"units": units,
			"hexControl": {"h1": "axis", "h2": "axis", "h3": "axis", "h4": "axis"},
			"dumps": {"supply:axis:h1": {"side": "axis", "tokens": 8, "location": "on-map", "hex": "h1"}}},
	}
