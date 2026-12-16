extends RefCounted

## TTW 1.4d 赫松（Kherson）永久铁路渡轮：D14.3 ↔ D15.3。
## 条件（河面 Normal、两端无敌 ZOC）、对象（移动面单位）、形态（整段只走这一跨）、
## 额度（双向合计 3 RE）、以及"渡完本阶段不能再铁路运输"。
## trace supply 的两岸连通由 campaign_supply.gd 的 Kherson 段覆盖，另有 dnieper_supply 用例。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const WEST := "D14.3"
const EAST := "D15.3"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（赫松渡轮）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	var graph: Dictionary = data["view"]["mapGraph"]
	var neighbors: Dictionary = graph.get("neighbors", {})
	expect.call((neighbors.get(WEST, []) as Array).has(EAST),
		"赫松两端 D14.3 / D15.3 印刷相邻")

	# 1) 正常渡运：移动面卡车单位 2 RE，D14.3 → D15.3。
	var units := {"u1": _unit("u1", WEST, 2), "u2": _unit("u2", WEST, 2)}
	var state := _state(units)
	var checked := CampaignMovement.check(state, "axis", "u1", [EAST], data)
	expect.call(checked.ok, "移动面单位可以从 D14.3 渡到 D15.3")
	var applied := CampaignMovement.apply(state, "axis", {
		"type": "move-campaign-ground", "unitId": "u1", "path": [EAST]}, data)
	expect.call(applied.ok, "渡运落盘")
	var after: Dictionary = applied.value
	expect.call(str(after["opening"]["units"]["u1"]["hex"]) == EAST, "渡运后单位落在 D15.3")
	expect.call(CampaignKherson.used(after) == 2 and CampaignKherson.ferried(after, "u1"),
		"渡运记账 2 RE，并记入本阶段渡运名单")
	expect.call((after["groundMovement"]["moved"] as Array).has("u1"),
		"渡运算作本阶段移动，不能再动")

	# 2) 双向合计 3 RE：再渡一枚 2 RE 单位即超限。
	var over := CampaignMovement.apply(after, "axis", {
		"type": "move-campaign-ground", "unitId": "u2", "path": [EAST]}, data)
	expect.call(not over.ok and str(over.errorCode) == "movement_ferry_capacity",
		"双向合计 3 RE：已渡 2 RE 后再渡 2 RE 被拒")

	# 3) 反向可用，且额度同样落在同一本双向账上。
	var back := CampaignMovement.apply(_state({"u1": _unit("u1", EAST, 3)}), "axis", {
		"type": "move-campaign-ground", "unitId": "u1", "path": [WEST]}, data)
	expect.call(back.ok and str(back.value["opening"]["units"]["u1"]["hex"]) == WEST,
		"反向 D15.3 → D14.3 也能渡，3 RE 刚好用满")

	# 4) 冰封期不可用。
	var frozen := CampaignMovement.check(_state({"u1": _unit("u1", WEST, 2)}, true), "axis",
		"u1", [EAST], data)
	expect.call(not frozen.ok and str(frozen.errorCode) == "kherson_ice", "冰封期拒绝渡运")

	# 5) 任一端在敌方 ZOC 不可用（敌单位放在对岸邻格，只压制 ZOC、不占格）。
	var zoc_hex := _free_neighbor(neighbors, EAST, WEST)
	expect.call(zoc_hex != "", "能取到 D15.3 的一个非对岸邻格")
	var zoc_units := {"u1": _unit("u1", WEST, 2), "e1": _enemy("e1", zoc_hex)}
	var zoc := CampaignMovement.check(_state(zoc_units), "axis", "u1", [EAST], data)
	expect.call(not zoc.ok and str(zoc.errorCode) == "kherson_zoc", "对岸有敌 ZOC 时拒绝渡运")
	expect.call(CampaignKherson.zoc_clear({"unnegatedEnemyZoc": [], "enemyZoc": [WEST]}),
		"友方抵消后的敌 ZOC 不再阻断渡轮")
	expect.call(not CampaignKherson.zoc_clear({"unnegatedEnemyZoc": [EAST], "enemyZoc": []}),
		"未被抵消的敌 ZOC 阻断渡轮")

	# 6) 渡运必须占满整段：多走一格要被拒。
	var extra := CampaignMovement.check(_state({"u1": _unit("u1", WEST, 2)}), "axis",
		"u1", [EAST, _free_neighbor(neighbors, EAST, WEST)], data)
	expect.call(not extra.ok and str(extra.errorCode) == "kherson_route",
		"渡运后继续走第二格被拒（本阶段不能再移动）")

	# 7) 战斗面单位不能渡。
	var combat := CampaignMovement.check(_state({"u1": _unit("u1", WEST, 2, "combat")}), "axis",
		"u1", [EAST], data)
	expect.call(not combat.ok and str(combat.errorCode) == "kherson_move_face",
		"战斗面单位不能渡运")

	# 8) 渡运后本阶段不能再接受铁路运输（不吃 Rail Cap，但也不许再运输）。
	var rail := CampaignRailTransport.apply(after, "axis", {
		"type": "load-campaign-rail", "unitId": "u1"}, data)
	expect.call(not rail.ok and str(rail.errorCode) == "rail_kherson",
		"已渡运单位本阶段不能再上铁路")

	# 9) 额度按移动段重建：换一本空账即重新可用。
	var fresh := CampaignMovement.apply(_state({"u1": _unit("u1", WEST, 2)}), "axis", {
		"type": "move-campaign-ground", "unitId": "u1", "path": [EAST]}, data)
	expect.call(fresh.ok and CampaignKherson.used(fresh.value) == 2,
		"新移动段重新计满 3 RE 额度")

	# 10) 1.4d：单位必须在移动阶段开始时就在渡口一端；本阶段中途进入渡口格不能渡。
	var late_state := _state({"u1": _unit("u1", WEST, 2)})
	late_state["khersonStart"] = {"turn": 1, "actor": "axis", "units": {}, "tokens": {WEST: 0, EAST: 0}}
	var late := CampaignMovement.apply(late_state, "axis", {
		"type": "move-campaign-ground", "unitId": "u1", "path": [EAST]}, data)
	expect.call(not late.ok and str(late.errorCode) == "kherson_route",
		"本阶段中途进入渡口格的单位不能使用赫松渡轮")
	_transport_ferry(data, expect)


static func _transport_ferry(data: Dictionary, expect: Callable) -> void:
	var truck := {"side": "axis", "kind": "transport", "combat": false, "hex": WEST,
		"definition": "transport:id:tp_002", "allowance": 45, "mobility": "wheel",
		"transportCargoTokens": 5, "currentRe": 0}
	var state := _state({"truck": truck, "u1": _unit("u1", EAST, 2)})
	var crossed := CampaignMovement.apply(state, "axis", {"type": CampaignMovement.TYPE_MOVE,
		"unitId": "truck", "path": [EAST]}, data)
	expect.call(crossed.ok and CampaignKherson.used(crossed.value) == 2.0
		and crossed.value.opening.units.truck.transportCargoTokens == 5,
		"载货的 2 点卡车按 2 RE 渡运，货载不重复计费")
	if not crossed.ok:
		return
	var repacked := Transport.repack_campaign(crossed.value, "axis", {"unitIds": ["truck"],
		"divisions": [{"points": 1, "tokens": 4}, {"points": 1, "tokens": 1}]}, data)
	expect.call(repacked.ok and CampaignKherson.ferried(repacked.value, "campaign-transport:axis:1")
		and repacked.value.groundMovement.transportSpent["campaign-transport:axis:1"] == 45,
		"渡运后拆分仍继承已移动和已渡运记录")


static func _state(units: Dictionary, ice := false) -> Dictionary:
	return {
		"turn": 1,
		"cursor": {"first": "axis", "phasing": "axis", "phase": "movement"},
		"movementSegment": "movement",
		"weather": {"ground": "dry"},
		"weatherHistory": {"ice": ice},
		"opening": {"units": units, "hexControl": {}, "airBases": [], "railheads": []},
		"groundMovement": {"moved": [], "zocNegated": []},
	}


static func _unit(id: String, hex: String, re: int, mode := "move", side := "axis") -> Dictionary:
	return {"id": id, "side": side, "kind": "land", "combat": true, "hex": hex,
		"mode": mode, "moveMode": mode == "move", "currentRe": re, "fueled": true,
		"allowance": 6, "mobility": "wheel"}


static func _enemy(id: String, hex: String) -> Dictionary:
	return {"id": id, "side": "soviet", "kind": "land", "combat": true, "hex": hex,
		"mode": "combat", "moveMode": false, "currentRe": 2, "allowance": 0, "mobility": "leg",
		"attackCapable": true}


static func _free_neighbor(neighbors: Dictionary, hex: String, forbidden: String) -> String:
	for raw: Variant in neighbors.get(hex, []):
		var to := str(raw)
		if to != forbidden:
			return to
	return ""
