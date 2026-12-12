extends RefCounted

## TTW 4.2 Jansen Fueling Rule（4.0 可选规则）：整编队付 1T，附三条限制。
## 原文：MUF 可在本方移动阶段（不含反应/进击）以仅 1T 给整编队加油并移动；
##   ①拟动单位不得起始/移动/终止在任何敌方单位相邻格（含空军基地、补给点、运输点）；
##   ②只能处于战斗模式，道路移动每格至少 1 MP（道路仍否掉格内其他地形）；
##   ③编队内不强制全用 Jansen，需要的单枚可改用 12.5c 单枚法。
## 本用例在 01 实库上验证：未启用被拒、启用后 1T 成交、重复购买被拒、邻敌被拒、
## 移动层逐格复检（邻敌拒绝 + 道路 1 MP 下限），以及移动面成员不纳入整编队油。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const JansenFuel := preload("res://works/third-winter/rules/jansen_fuel.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	# 4.0 是可选规则节：4.2 不需要兵力表，因此任何剧本的可选清单里都该有它。
	expect.call(CampaignReinforcement.optional_rules(data).has("4.2"), "可选规则清单含 4.2")
	var plan := _plan(data)
	expect.call(not str(plan.formation).is_empty(), "01 里找得到满足 4.2 前置的编队")
	if str(plan.formation).is_empty():
		return

	var off := _record(data)
	var refused: Dictionary = Campaign.submit(off, "soviet",
		{"id": "jansen-off", "expectedRevision": off.revision,
			"action": {"type": "fuel-campaign-formation", "formation": plan.formation,
				"sourceKey": plan.source}}, data)
	expect.call(not refused.ok and refused.errorCode == "optional_4_2_disabled",
		"未启用 4.2 时整编队加油被拒（实 %s）" % str(refused.get("errorCode", "")))
	expect.call(_total_fueled(off.state, plan.members) == 0, "被拒时没有单位被标成已加油")

	var record := _record(data)
	record.state["optionalRules"] = ["4.2"]
	var bought: Dictionary = Campaign.submit(record, "soviet",
		{"id": "jansen-buy", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-formation", "formation": plan.formation,
				"sourceKey": plan.source}}, data)
	expect.call(bought.ok, bought.get("errorMessage", "启用 4.2 后整编队 1T 成交"))
	if not bought.ok:
		return
	record = bought.value.record
	var dump_hex := str(plan.source).substr("dump:".length())
	expect.call(int(record.state.supplyDumps.soviet[dump_hex]) == int(plan.tokens) - 1,
		"整编队只扣 1T（%d→%d）" % [int(plan.tokens), int(record.state.supplyDumps.soviet[dump_hex])])
	expect.call(_total_fueled(record.state, plan.members) == plan.members.size(),
		"参与成员全部标成已加油（%d 枚）" % plan.members.size())
	expect.call(JansenFuel.fueled_for(record.state, str(plan.members[0])), "首名成员带 Jansen 戳记")
	expect.call(JansenFuel.active_for(record.state, "soviet", plan.formation), "编队本阶段已按 4.2 加油")

	var again: Dictionary = Campaign.submit(record, "soviet",
		{"id": "jansen-again", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-formation", "formation": plan.formation,
				"sourceKey": plan.source}}, data)
	expect.call(not again.ok and again.errorCode == "jansen_active", "同一阶段不能对同一编队重复买 4.2 油")

	# 第二条：移动面成员不纳入整编队油（原文允许编队内混用 12.5c）。
	var mixed: Dictionary = record.state.duplicate(true)
	mixed.opening.units[str(plan.members[0])]["moveMode"] = true
	expect.call(not JansenFuel.recipients_of(mixed, "soviet", plan.formation).has(str(plan.members[0])),
		"移动面成员不参与 4.2 整编队油")

	# 第一条：任一成员与敌方任何单位相邻时整笔被拒（这里用一支后方编队人为制造相邻）。
	var adjacent_plan := _adjacency_case(data, record.state, plan)
	expect.call(adjacent_plan.get("ok", false), "能构造出邻敌的编队场景")
	if adjacent_plan.get("ok", false):
		var blocked_record := _record(data)
		blocked_record.state["optionalRules"] = ["4.2"]
		blocked_record.state.opening.units[str(adjacent_plan.enemy)]["hex"] = str(adjacent_plan.hex)
		var blocked: Dictionary = Campaign.submit(blocked_record, "soviet",
			{"id": "jansen-adjacent", "expectedRevision": blocked_record.revision,
				"action": {"type": "fuel-campaign-formation", "formation": str(adjacent_plan.formation),
					"sourceKey": str(adjacent_plan.source)}}, data)
		expect.call(not blocked.ok and blocked.errorCode == "jansen_enemy_adjacent",
			"与敌方单位相邻时整编队油被拒（实 %s）" % str(blocked.get("errorCode", "")))

	# 第一条在移动层：敌相邻格即使不是敌方战斗单位，Jansen 单位也不能进。
	var leap := _step_into_enemy_side(record.state, plan, data)
	expect.call(leap.get("ok", false), "能构造出 Jansen 单位踏入敌相邻格的路线")
	if leap.get("ok", false):
		var before: Dictionary = CampaignMovement.check(record.state, "soviet", str(plan.members[0]),
			[str(leap.hex)], data)
		expect.call(str(before.get("errorCode", "")) != "movement_jansen_adjacent",
			"未制造敌情前该步不是被 Jansen 规则拒绝")
		var probe: Dictionary = record.state.duplicate(true)
		probe.opening.units[str(leap.enemy)]["hex"] = str(leap.enemyHex)
		var stepped: Dictionary = CampaignMovement.check(probe, "soviet", str(plan.members[0]),
			[str(leap.hex)], data)
		expect.call(str(stepped.get("errorCode", "")) == "movement_jansen_adjacent",
			"敌相邻格被 Jansen 规则拒绝（实 %s）" % str(stepped.get("errorCode", "")))

	# 第二条在移动层：道路每格至少 1 MP。
	var road: Dictionary = plan.get("road", {})
	expect.call(not road.is_empty(), "编队成员旁有 1/2 MP 的道路格边")
	if not road.is_empty():
		var walked: Dictionary = CampaignMovement.check(record.state, "soviet", str(road.unit),
			[str(road.to)], data)
		expect.call(walked.ok, walked.get("message", "Jansen 单位可沿该道路格边移动"))
		if walked.ok:
			expect.call(float(walked.get("spent", 0.0)) >= 1.0,
				"Jansen 单位走 1/2 MP 道路按 1 MP 计（实 %.1f）" % float(walked.get("spent", 0.0)))

	# 侧栏：启用 4.2 后给编队加油行，且不是 12.5c 的单枚行。
	var view_record := _record(data)
	view_record.state["optionalRules"] = ["4.2"]
	var view := DnieperView.project(view_record, {"unitId": str(plan.members[0])}, data, "soviet")
	var jansen_rows := 0
	for row: Dictionary in view.get("actions", []):
		var actions: Array = row.get("actions", [])
		if not actions.is_empty() and str((actions[0] as Dictionary).get("type", "")) == "fuel-campaign-formation":
			jansen_rows += 1
	expect.call(jansen_rows > 0, "侧栏列出 Jansen 整编队加油行（实 %d）" % jansen_rows)

	# 08 家族走 `fuel-formation-jansen`：同一套 jansen_fuel 判定，付款在 fuel.gd。
	var off08 := _state08()
	var denied: Dictionary = Fuel.buy_jansen_fuel(off08, "soviet", "3.Gd Mech",
		[{"dumpId": "soviet:hex:s1.14", "tokens": 1}], data)
	expect.call(not denied.ok and denied.errorCode == "optional_4_2_disabled", "08：未启用 4.2 被拒")
	var cost08 := _state08()
	cost08["optionalRules"] = ["4.2"]
	var wrong_cost: Dictionary = Fuel.buy_jansen_fuel(cost08, "soviet", "3.Gd Mech",
		[{"dumpId": "soviet:hex:s1.14", "tokens": 4}], data)
	expect.call(not wrong_cost.ok and wrong_cost.errorCode == "jansen_cost", "08：Jansen 要的是 1T 不是 4T")


## 挑一个"所有战斗模式成员都不与敌相邻、且有补给站够得着"的苏军编队。
static func _plan(data: Dictionary) -> Dictionary:
	var state: Dictionary = _record(data).state
	state["optionalRules"] = ["4.2"]
	var units: Dictionary = state.opening.units
	var seen := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		var formation := str(unit.get("formation", ""))
		if formation.is_empty() or seen.has(formation):
			continue
		seen[formation] = true
		var members := JansenFuel.recipients_of(state, "soviet", formation)
		if members.size() < 2:
			continue
		var clear := true
		for raw: Variant in members:
			if JansenFuel.adjacent(state, "soviet", str(units[str(raw)].get("hex", "")), data):
				clear = false
				break
		if not clear:
			continue
		var sources := CampaignFuel.sources(state, data, "soviet", str(members[0]))
		for source: Dictionary in sources:
			var key := str(source.get("key", ""))
			if not key.begins_with("dump:"):
				continue
			var road := _road_edge(state, members, data)
			if road.is_empty():
				continue
			return {"formation": formation, "members": members, "source": key,
				"tokens": int(source.get("tokens", 0)), "road": road}
	return {}


## 找一支不与敌相邻的编队，把一枚轴心非战斗算子搬到该编队某成员旁边（用于邻敌拒绝）。
static func _adjacency_case(data: Dictionary, state: Dictionary, plan: Dictionary) -> Dictionary:
	var enemy := _enemy_noncombat(state)
	if enemy.is_empty():
		return {}
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	for raw: Variant in plan.members:
		var member: Dictionary = state.opening.units[str(raw)]
		for near: String in neighbors.get(str(member.get("hex", "")), []):
			if str(state.opening.units[str(raw)].get("hex", "")) == near:
				continue
			var moved: Dictionary = state.duplicate(true)
			moved.opening.units[enemy]["hex"] = near
			if JansenFuel.adjacent(moved, "soviet", str(member.get("hex", "")), data):
				return {"ok": true, "formation": str(plan.formation), "enemy": enemy, "hex": near,
					"source": str(plan.source)}
	return {}


## 找一条"Jansen 单位一步踏进敌相邻格"的路线：把一枚轴心非战斗算子放到目标格的另一个邻格里。
static func _step_into_enemy_side(state: Dictionary, plan: Dictionary, data: Dictionary) -> Dictionary:
	var enemy := _enemy_noncombat(state)
	if enemy.is_empty():
		return {}
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var member_hex := str(state.opening.units[str(plan.members[0])].get("hex", ""))
	for to: String in neighbors.get(member_hex, []):
		if JansenFuel.adjacent(state, "soviet", to, data):
			continue
		for side_hex: String in neighbors.get(to, []):
			if side_hex == member_hex:
				continue
			var probe: Dictionary = state.duplicate(true)
			probe.opening.units[enemy]["hex"] = side_hex
			if JansenFuel.adjacent(probe, "soviet", to, data):
				return {"ok": true, "hex": to, "enemy": enemy, "enemyHex": side_hex}
	return {}


## 找一条成员旁边的 1/2 MP 道路格边（用于验证 4.2 的"每格至少 1 MP"）。
static func _road_edge(state: Dictionary, members: Array, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	for raw: Variant in members:
		var unit: Dictionary = state.opening.units[str(raw)]
		var from := str(unit.get("hex", ""))
		if JansenFuel.adjacent(state, "soviet", from, data):
			continue
		for to: String in neighbors.get(from, []):
			var step: Variant = TerrainCost.step_cost(data.view.mapGraph, from, to,
				str(unit.get("mobility", "leg")), "dry", true, data)
			if not (step is int or step is float) or float(step) >= 1.0:
				continue
			return {"unit": str(raw), "to": to}
	return {}


static func _enemy_noncombat(state: Dictionary) -> String:
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == "axis" and unit.get("combat") != true \
				and str(unit.get("hex", "")) != "":
			return id
	return ""


static func _total_fueled(state: Dictionary, members: Array) -> int:
	var count := 0
	for raw: Variant in members:
		if state.opening.units[str(raw)].get("fueled") == true:
			count += 1
	return count


## 08 家族的最小盘面：单位放在 `state.units`，只用来验接线与 1T 面额。
static func _state08() -> Dictionary:
	return {"kind": "playing", "turn": {"weather": {"ground": "dry"}},
		"cursor": {"phasing": "soviet", "phase": "movement"},
		"units": {
			"a": {"side": "soviet", "combat": true, "mobility": "track", "formation": "3.Gd Mech",
				"hex": "s1.14", "fueled": false, "allowance": 6},
			"b": {"side": "soviet", "combat": true, "mobility": "track", "formation": "3.Gd Mech",
				"hex": "s1.14", "fueled": false, "allowance": 6},
		},
		"dumps": {"soviet:hex:s1.14": {"side": "soviet", "location": "on-map", "tokens": 6}}}


static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record