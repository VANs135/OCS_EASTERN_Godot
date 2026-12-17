extends RefCounted

## 剧本 06 p.43：苏军到达补给可放进离图空军盒，并作为 Air Transport 的补给源。
## 覆盖：补给计划站点、落点选项、入账、战役→08 盒键投影、空运任务起飞扣减。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignSupplyPhase := preload("res://works/third-winter/rules/campaign_supply_phase.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "06-rumanian-finish"
const PACK := "works/third-winter/data/packs/06-opening-data.json"
const BOX := "off-map-air:east"
const BOARD_KEY := "soviet:air-box"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(PACK, SCENARIO)
	expect.call(bundle.ok, "06 数据包可读（离图空军盒补给）")
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	expect.call(DnieperView._supply_site_label(BOX) == "苏军离图空军盒",
		"06：补给方案显示苏军离图空军盒名称")
	var placed_supply := _check_supply_placement(expect, data)
	if placed_supply.is_empty():
		return
	_check_air_transport_source(expect, data, placed_supply)


static func _state(data: Dictionary) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	state.weather = {"ground": "dry", "flight": "normal"}
	state.opening.hexControl = {}
	state.groundMovement = {"moved": [], "zocNegated": []}
	return state


static func _check_supply_placement(expect: Callable, data: Dictionary) -> Dictionary:
	var state := _state(data)
	# 8 SP × 4T = 32T；按 06 的 2:1 补给表，前线和 2 SP 为强制配额，剩余是可自由分配的到达 SP。
	state.reinforcement = {"stage": "ordinary", "window": {"segment": "supply",
		"supplyAward": {"status": "awaiting-placement", "pools": [{"kind": "soviet-supply", "tokens": 32}],
			"grossTokens": 32, "tokensToPlace": 32}}}
	var plan: Array = CampaignSupplyPhase.plan(state, data, "soviet")
	var pool: Dictionary = {}
	for entry: Dictionary in plan:
		if str(entry.get("pool", "")) == "soviet-supply":
			pool = entry
	var box_site: Dictionary = {}
	for site: Dictionary in pool.get("sites", []):
		if str(site.get("hex", "")) == BOX:
			box_site = site
	expect.call(not box_site.is_empty() and int(box_site.get("maxTokens", 0)) >= 32,
		"06 p.43：苏军补给计划包含离图空军盒且不另设低于到达量的上限")
	var choices: Array = CampaignSupplyPhase.placement_choices(state, data, "soviet")
	var picked: Array = []
	var picked_amount := 0
	for choice: Array in choices:
		for row: Dictionary in choice:
			if str(row.get("pool", "")) == "soviet-supply" and str(row.get("hex", "")) == BOX \
					and int(row.get("tokens", 0)) == 2:
				picked = choice
				picked_amount = 2
	expect.call(not picked.is_empty() and picked_amount == 2,
		"06 p.43：苏军补给落点选项可把 2T 余量放进离图空军盒")
	if picked.is_empty():
		return {}
	var placed: Dictionary = CampaignSupplyPhase.apply(state, "soviet",
		{"type": "place-campaign-supply", "placements": picked}, data)
	expect.call(placed.ok, "06 p.43：可提交含离图空军盒的苏军补给分配（%s）" % str(placed.get("errorCode", "")))
	if not placed.ok:
		return {}
	var after: Dictionary = placed.value
	var dumps: Dictionary = after.get("supplyDumps", {}).get("soviet", {})
	expect.call(int(dumps.get(BOX, 0)) == picked_amount,
		"06 p.43：离图空军盒补给记入苏军补给账")
	var opening_dump: Dictionary = {}
	for id: String in after.get("opening", {}).get("dumps", {}):
		var dump: Variant = after.opening.dumps[id]
		if dump is Dictionary and str((dump as Dictionary).get("side", "")) == "soviet" \
				and str((dump as Dictionary).get("location", "")) == "off-map" \
				and str((dump as Dictionary).get("box", "")) == "east":
			opening_dump = dump
	expect.call(not opening_dump.is_empty() and int(opening_dump.get("tokens", 0)) == picked_amount,
		"06 p.43：离图空军盒补给写回 opening.dumps（location=off-map, box=east）")
	var board: Dictionary = CampaignAirOperations.board_view(after, data)
	var board_dump: Dictionary = board.get("dumps", {}).get(BOARD_KEY, {})
	expect.call(str(board_dump.get("location", "")) == "off-map"
		and str(board_dump.get("box", "")) == "east" \
		and int(board_dump.get("tokens", 0)) == picked_amount,
		"06 p.43：空军适配器用 soviet:air-box 键投影离图盒补给")
	expect.call(not (board.get("dumps", {}) as Dictionary).has("soviet:hex:" + BOX),
		"06 p.43：离图盒补给不再落到伪地图格键")
	return after


static func _check_air_transport_source(expect: Callable, data: Dictionary, placed_state: Dictionary) -> void:
	var state: Dictionary = placed_state.duplicate(true)
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	state.movementSegment = "movement"
	state.groundMovement = {"moved": [], "zocNegated": []}
	state.airMission = null
	var box_tokens := int((state.supplyDumps.soviet as Dictionary).get(BOX, 0))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var plane_def := ""
	var best_range := 0
	for definition_id: Variant in definitions:
		var entry: Variant = definitions[definition_id]
		if not entry is Dictionary or str((entry as Dictionary).get("side", "")) != "soviet" \
				or str((entry as Dictionary).get("kind", "")) != "aircraft":
			continue
		var stats: Variant = (entry as Dictionary).get("combatStats", {})
		if not stats is Dictionary:
			continue
		var transport_value: Variant = (stats as Dictionary).get("transport", 0)
		if transport_value == null or float(str(transport_value)) < 1.0:
			continue
		var range_value: Variant = (stats as Dictionary).get("range", 0)
		var reach := int(str(range_value)) if range_value != null else 0
		if reach > best_range:
			best_range = reach
			plane_def = str(definition_id)
	expect.call(plane_def != "", "06：数据包中有苏军运输机定义")
	if plane_def == "":
		return
	var piece_id := "test-06-offmap-transport"
	state.opening.pieces.append({"id": piece_id, "kind": "aircraft", "side": "soviet",
		"definition": plane_def, "location": {"kind": "off-map-air", "box": "east"},
		"active": true})
	var origin := {"kind": "off-map-air", "box": "east"}
	var target := ""
	for base: Dictionary in state.opening.airBases:
		if str(base.get("side", "")) != "soviet":
			continue
		var hex := str(base.get("hex", ""))
		if hex == "" or not AirBases.in_range(origin, {"kind": "hex", "hex": hex}, best_range, data):
			continue
		target = hex
		break
	expect.call(target != "", "06：离图空军盒起飞的运输机可到达苏军空军基地")
	if target == "":
		return
	var action := {"type": "launch-air-mission", "mission": "transport", "unitIds": [piece_id],
		"target": {"kind": "hex", "hex": target},
		"supplySource": {"kind": "off-map-air", "box": "east"}, "supplyTokens": 2}
	var outcome := CampaignAirOperations.apply(state, "soviet", action, data)
	expect.call(outcome.ok, "06 p.43：可从离图空军盒补给起飞空运任务（%s）" % str(outcome.get("errorCode", "")))
	if not outcome.ok:
		return
	var after: Dictionary = outcome.value
	expect.call(int((after.get("supplyDumps", {}).get("soviet", {}) as Dictionary).get(BOX, 0)) == box_tokens - 2,
		"06 p.43：空运起飞即从离图空军盒扣减 2T 补给")
	var opening_tokens := 0
	for id: String in after.get("opening", {}).get("dumps", {}):
		var dump: Variant = after.opening.dumps[id]
		if dump is Dictionary and str((dump as Dictionary).get("side", "")) == "soviet" \
				and str((dump as Dictionary).get("location", "")) == "off-map" \
				and str((dump as Dictionary).get("box", "")) == "east":
			opening_tokens += int((dump as Dictionary).get("tokens", 0))
	expect.call(opening_tokens == box_tokens - 2,
		"06 p.43：离图空军盒补给写回后不因同步丢失")