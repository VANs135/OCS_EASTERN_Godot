extends RefCounted

## 剧本 04「曼施坦因的救火队」重建落点（Scenario Book p.28）：
## “Do not use the RVGK box in this scenario; instead have rebuilt units appear at any HQ.
##  Soviet SP appears at A62.26.”
## 即苏军重建不走 RVGK-1/RVGK-2，改为落在任一己方 HQ 所在格；OCS 13.5a 的敌方 ZOC 否决照旧。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignRebuild := preload("res://works/third-winter/rules/campaign_rebuild.gd")
const ReplacementBank := preload("res://works/third-winter/rules/campaign_replacement_bank.gd")

const SCENARIO := "04-mansteins-fire-brigade"
const PACK := "works/third-winter/data/packs/04-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(PACK, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "04 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_flag(data, expect)
	_check_options(data, expect)
	_check_place(data, expect)
	_check_zoc(data, expect)


static func _check_flag(data: Dictionary, expect: Callable) -> void:
	var scenario: Dictionary = data.get("view", {}).get("scenario", {})
	expect.call(bool(scenario.get("noRvGK", false)), "04 明文不用 RVGK 盒")
	expect.call(bool(scenario.get("rebuiltAtAnyHq", false)), "04 声明重建落任一 HQ")


static func _check_options(data: Dictionary, expect: Callable) -> void:
	var state := _rebuild_state(data, {"pax": 8})
	var unit_id := _find_unit(data, state, "soviet", "Rifle Div")
	expect.call(unit_id != "", "04 含苏军步兵师")
	if unit_id == "":
		return
	_kill(state, unit_id)
	var options: Dictionary = CampaignRebuild.options(state, "soviet", data)
	var row: Dictionary = {}
	for candidate: Dictionary in (options.rebuild.candidates as Array):
		if str(candidate.get("counterId", "")) == unit_id:
			row = candidate
	expect.call(not row.is_empty(), "死亡堆步兵师进入重建候选")
	if row.is_empty():
		return
	var destinations: Array = row.get("destinations", [])
	expect.call(destinations.size() > 0, "04 重建落点非空")
	var hq_hexes := _hq_hexes(state, "soviet")
	var kinds := {}
	for entry: Dictionary in destinations:
		kinds[str(entry.get("kind", ""))] = true
		expect.call(hq_hexes.has(str(entry.get("key", ""))), "落点是盘上苏军 HQ 格：%s" % entry.get("key", ""))
	expect.call(not kinds.has("rvgk"), "落点不再指向 RVGK 盒")
	expect.call(destinations.size() == _destinations(state, data).size(), "候选落点与规则口径一致")


static func _check_place(data: Dictionary, expect: Callable) -> void:
	var state := _rebuild_state(data, {"pax": 8})
	var unit_id := _find_unit(data, state, "soviet", "Rifle Div")
	if unit_id == "":
		return
	var printed := int(state.opening.units[unit_id].printedSteps)
	_kill(state, unit_id)
	var destinations := _destinations(state, data)
	expect.call(destinations.size() > 0, "找到可用的 HQ 落点")
	if destinations.is_empty():
		return
	var destination: Dictionary = destinations[0]
	var rebuilt: Dictionary = CampaignRebuild.apply(state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax",
			"destination": destination}, data)
	expect.call(rebuilt.ok, rebuilt.get("errorMessage", "死亡堆单位可落到 HQ 格"))
	if rebuilt.ok:
		var unit: Dictionary = rebuilt.value.opening.units[unit_id]
		expect.call(str(unit.get("hex", "")) == str(destination.key)
			and str(unit.get("rvgkBox", "")) == "" and int(unit.get("currentRe", 0)) == printed
			and unit.get("deadPile", false) != true and str(unit.get("mode", "")) == "combat",
			"重建单位落在 HQ 格并恢复满编")
	var wrong_state := _rebuild_state(data, {"pax": 8})
	_kill(wrong_state, unit_id)
	var wrong: Dictionary = CampaignRebuild.apply(wrong_state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax",
			"destination": {"kind": "rvgk", "key": "RVGK-1"}}, data)
	expect.call(not wrong.ok and str(wrong.get("errorCode", "")) == "campaign_rebuild_invalid_destination",
		"04 拒绝把重建单位放进 RVGK 盒")


## 13.5a：落点不可在敌方 ZOC 内。合成一枚非战斗 HQ，旁边放一枚轴心战斗单位作对照。
static func _check_zoc(data: Dictionary, expect: Callable) -> void:
	var state := _rebuild_state(data, {"pax": 8})
	var probe := "test:anyhq-probe"
	var enemy := "test:zoc-enemy"
	var occupied := {}
	for raw_id: Variant in state.opening.units:
		var hex_in_use := str(state.opening.units[raw_id].get("hex", ""))
		if hex_in_use != "":
			occupied[hex_in_use] = true
	var hex := ""
	var neighbor := ""
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	for raw: Variant in neighbors:
		var candidate := str(raw)
		if occupied.has(candidate):
			continue
		for raw_next: Variant in (neighbors[raw] as Array):
			var next := str(raw_next)
			if occupied.has(next):
				continue
			hex = candidate
			neighbor = next
			break
		if hex != "":
			break
	expect.call(hex != "" and neighbor != "", "找到一对空相邻格作 ZOC 对照")
	if hex == "" or neighbor == "":
		return
	state.opening.units[probe] = {"id": probe, "side": "soviet", "kind": "hq", "definition": probe,
		"hex": hex, "combat": false, "printedSteps": 1, "currentRe": 1, "stepsLost": 0}
	var clean := _destinations(state, data)
	var clean_keys := {}
	for entry: Dictionary in clean:
		clean_keys[str(entry.get("key", ""))] = true
	expect.call(clean_keys.has(hex), "无敌方 ZOC 时该 HQ 格可作落点")
	state.opening.units[enemy] = {"id": enemy, "side": "axis", "kind": "land", "definition": enemy,
		"hex": neighbor, "combat": true, "attackCapable": true, "mode": "combat",
		"printedSteps": 1, "currentRe": 1, "stepsLost": 0}
	var blocked := _destinations(state, data)
	var blocked_keys := {}
	for entry: Dictionary in blocked:
		blocked_keys[str(entry.get("key", ""))] = true
	expect.call(not blocked_keys.has(hex), "敌方 ZOC 内的 HQ 格被剔除")


static func _destinations(state: Dictionary, data: Dictionary) -> Array:
	return CampaignRebuild._destinations(state, "soviet", {"isAircraft": false, "nation": "Sov"}, data)


static func _hq_hexes(state: Dictionary, side: String) -> Dictionary:
	var result := {}
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			result[hex] = true
	return result


static func _rebuild_state(data: Dictionary, award: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 11.0, data)
	var state: Dictionary = created.value.state
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	var composed := {"pax": 0, "air": 0, "eq": [], "ally": 0, "special": false}
	for key: Variant in award:
		composed[key] = award[key]
	state.reinforcement = {"stage": "ordinary", "window": {"settledOrders": [],
		"segment": "rebuild-consolidate", "rolls": []}}
	ReplacementBank.credit(state, "soviet", composed)
	return state


static func _kill(state: Dictionary, unit_id: String) -> void:
	var unit: Dictionary = state.opening.units[unit_id]
	unit["deadPile"] = true
	unit["hex"] = ""
	unit["currentRe"] = 0
	unit["stepsLost"] = int(unit.get("printedSteps", 1))
	unit.erase("rvgkBox")


static func _find_unit(data: Dictionary, state: Dictionary, side: String, needle: String) -> String:
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = data.view.catalog.definitions.get(str(unit.get("definition", "")), {})
		if str(definition.get("name", "")).contains(needle):
			return str(raw_id)
	return ""