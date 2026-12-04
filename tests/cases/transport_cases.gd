extends RefCounted

## OCS 13.2c — 运输点重新打包（`repack-transport`）：同格同型、点数与货载守恒、印值分母。

const JsonFile := preload("res://scripts/data/json_file.gd")
const TransportPoints := preload("res://works/third-winter/rules/transport_points.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const OpeningData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")

const BUNDLE_REL := "works/third-winter/data/packs/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle: Dictionary = _read_json(BUNDLE_REL)
	if bundle.is_empty():
		expect.call(false, "08 初设数据包可读（运输点重打包）")
		return
	var catalog: Dictionary = bundle.view.catalog
	var state := _state(catalog)
	var split: Dictionary = TransportPoints.repack(state, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}, {"points": 1, "tokens": 0}]}, bundle)
	expect.call(split.ok, "2 点拆成 1+1 · " + str(split.get("errorCode", "")))
	if split.ok:
		var after: Dictionary = split.value
		expect.call(after.units.size() == 3, "拆开后多出一枚运输计数器 · 实 %d" % after.units.size())
		expect.call(str(after.units.tp2.definition) == "transport:id:tp_013", "首枚沿用原 id 换成 1 点分母")
		expect.call(str(after.units["transport:soviet:1"].definition) == "transport:id:tp_013",
			"新 id 落第二枚 1 点计数器")
		expect.call(int(after.nextTransportSerial) == 2, "运输序号推进到 2")
	var loaded := _state(catalog)
	loaded.units.tp2.transportCargoTokens = 2
	var carry: Dictionary = TransportPoints.repack(loaded, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 1}, {"points": 1, "tokens": 1}]}, bundle)
	expect.call(carry.ok, "2T 货载随 1+1 拆开 · " + str(carry.get("errorCode", "")))
	if carry.ok:
		expect.call(int(carry.value.units.tp2.get("transportCargoTokens", -1)) == 1 \
			and int(carry.value.units["transport:soviet:1"].get("transportCargoTokens", -1)) == 1,
			"两盒各留 1T")
	var lost: Dictionary = TransportPoints.repack(_state(catalog), "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}]}, bundle)
	expect.call(not lost.ok and str(lost.get("errorCode", "")) == "transport_keep",
		"丢掉点数被拒 · " + str(lost.get("errorCode", "")))
	var over := _state(catalog)
	over.units.tp2.transportCargoTokens = 5
	var overloaded: Dictionary = TransportPoints.repack(over, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 5}, {"points": 1, "tokens": 0}]}, bundle)
	expect.call(not overloaded.ok and str(overloaded.get("errorCode", "")) == "transport_denomination",
		"货载超过 4×点数被拒 · " + str(overloaded.get("errorCode", "")))
	var thaw := _state(catalog)
	thaw.turn.weather.ground = "thaw"
	var closed: Dictionary = TransportPoints.repack(thaw, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}, {"points": 1, "tokens": 0}]}, bundle)
	expect.call(not closed.ok and str(closed.get("errorCode", "")) == "transport_window",
		"解冻时不能重打包 · " + str(closed.get("errorCode", "")))
	var moving := _state(catalog)
	moving.moved = ["tp2"]
	moving.groundActivity.transport = {"unitId": "tp2"}
	var resumed: Dictionary = TransportPoints.repack(moving, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}, {"points": 1, "tokens": 0}],
			"continueWith": 1}, bundle)
	expect.call(resumed.ok and str(resumed.value.groundActivity.transport.unitId) == "transport:soviet:1",
		"正在移动的运输队可续跑新盒 · " + str(resumed.get("errorCode", "")))
	var capped: Dictionary = bundle.duplicate(true)
	for row: Dictionary in capped.view.transportRows:
		if str(row.get("side", "")) == "soviet" and int(row.get("points", 0)) == 1:
			row["limit"] = 2
	var stock_state := _state(capped.view.catalog)
	var over_stock: Dictionary = TransportPoints.repack(stock_state, "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}, {"points": 1, "tokens": 0}]}, capped)
	expect.call(not over_stock.ok and str(over_stock.get("errorCode", "")) == "transport_stock",
		"拆出超过 1 点计数器上限被拒 · " + str(over_stock.get("errorCode", "")))
	for row: Dictionary in capped.view.transportRows:
		if str(row.get("side", "")) == "soviet" and int(row.get("points", 0)) == 1:
			row["limit"] = 3
	var in_stock: Dictionary = TransportPoints.repack(_state(capped.view.catalog), "soviet",
		{"unitIds": ["tp2"], "divisions": [{"points": 1, "tokens": 0}, {"points": 1, "tokens": 0}]}, capped)
	expect.call(in_stock.ok, "库存上限以内可拆 · " + str(in_stock.get("errorCode", "")))
	var menu: Array = ScorpionView.menu_entries(_state(catalog), "soviet", {"unitId": "tp2"}, bundle)
	var actions := _actions_of(menu, "repack-transport")
	expect.call(actions.any(func(action: Dictionary) -> bool: return action.unitIds == ["tp2"])
		and actions.any(func(action: Dictionary) -> bool: return action.unitIds == ["tp2", "tp1"]),
		"菜单同时列出单枚拆分和同格重包")
	var loaded_menu_state := _state(catalog)
	loaded_menu_state.units.tp2.transportCargoTokens = 2
	var loaded_menu: Array = ScorpionView.menu_entries(loaded_menu_state, "soviet", {"unitId": "tp2"}, bundle)
	var loaded_rows: Array = _actions_of(loaded_menu, "repack-transport").filter(
		func(action: Dictionary) -> bool: return action.unitIds == ["tp2"])
	expect.call(loaded_rows.size() == 3, "2T 货载按 1+1 分盒有三种装法 · 实 %d" % loaded_rows.size())
	var all_keep := true
	for action: Dictionary in loaded_rows:
		var tokens := 0
		for division: Dictionary in action.get("divisions", []):
			tokens += int(division.get("tokens", 0))
		if tokens != 2:
			all_keep = false
	expect.call(all_keep, "每种装法都保留全部 2T 货载")
	_check_campaign_continuation(expect)


static func _check_campaign_continuation(expect: Callable) -> void:
	var opened := OpeningData.read_for("works/third-winter/data/packs/01-opening-data.json", "01-dnepr-battles")
	if not opened.ok:
		expect.call(false, "战役运输重包初设可读")
		return
	var data: Dictionary = opened.value
	var record: Dictionary = Campaign.create_record(data.opening, 3, data).value
	var state: Dictionary = record.state
	var unit := {"side": "axis", "kind": "transport", "combat": false, "hex": "D14.3",
		"definition": "transport:id:tp_008", "allowance": 45, "mobility": "truck", "transportCargoTokens": 11}
	state.opening.units["tp4"] = unit
	state.cursor = {"phase": "movement", "phasing": "axis", "first": "axis"}
	state.movementSegment = "movement"
	state.weather = {"ground": "dry"}
	state.groundMovement = {"moved": ["tp4"], "transportSpent": {"tp4": 2.5}, "activeTransport": "tp4"}
	var option := {"type": TransportPoints.CAMPAIGN_REPACK, "unitIds": ["tp4"], "continueWith": 1,
		"divisions": [{"points": 3, "tokens": 8}, {"points": 1, "tokens": 3}]}
	var result := Campaign.submit(record, "axis", {"id": "repack", "expectedRevision": 0, "action": option}, data)
	expect.call(result.ok, result.get("errorMessage", "战役正式命令接受 4 拆 3+1 并选择续移"))
	if not result.ok:
		return
	var after: Dictionary = result.value.record.state
	var progress: Dictionary = after.groundMovement
	var continued: String = progress.get("activeTransport", "")
	expect.call(continued == "campaign-transport:axis:1" and progress.transportSpent.get(continued) == 2.5
		and progress.transportStopped == ["tp4"] and after.opening.units[continued].transportCargoTokens == 3
		and after.opening.units.tp4.transportCargoTokens == 8, "续移只留给所选分队，货载和已花 MP 守恒")


static func _state(catalog: Dictionary) -> Dictionary:
	var units := {}
	for id: String in ["tp2", "tp1"]:
		var key := "transport:id:tp_012" if id == "tp2" else "transport:id:tp_013"
		units[id] = catalog.counters[key].duplicate(true)
		units[id]["hex"] = "s1.14"
		units[id]["transportCargoTokens"] = 0
	return {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze", "flight": "clear"},
			"step": {"kind": "player-turn"}},
		"cursor": {"turn": 1, "phasing": "soviet", "phase": "movement"},
		"units": units,
		"dumps": {},
		"moved": [],
		"nextTransportSerial": 1,
		"groundActivity": {"spent": {}, "transport": null},
	}


static func _actions_of(menu: Array, type_name: String) -> Array:
	var rows: Array = []
	for row: Dictionary in menu:
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == type_name:
				rows.append(action)
	return rows


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var read: Dictionary = JsonFile.read((base + "/" + relative).simplify_path())
	if read.get("ok", false):
		return read.value.document
	return {}
