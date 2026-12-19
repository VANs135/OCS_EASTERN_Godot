extends RefCounted

## OCS 10.2/14.7 — 空军轰炸：与火炮同表、无补给费、最多四架、结算后转 Inactive；
## 反应/战斗射击段右键给出入口。01 无舰船，舰炮不作数据内用例。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const CampaignAirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()
	var state := _state()
	var declared := CampaignCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1", "p2"]}, data)
	expect.call(declared.ok, declared.get("errorMessage", "空军轰炸可宣告"))
	if not declared.ok:
		return
	expect.call(str(declared.value.barrage.kind) == "air", "14.7：记录空军轰炸类型")
	expect.call(int(declared.value.barrage.cost) == 0, "10.2c：空军轰炸没有补给费用")
	expect.call(is_equal_approx(float(declared.value.barrage.strength), 6.0),
		"10.0：空军轰炸强度为各机轰炸值之和")
	var inactive := CampaignCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p3"]}, data)
	expect.call(not inactive.ok and inactive.errorCode == "barrage_aircraft",
		"14.7：非现役飞机不能轰炸")
	var many := CampaignCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1", "p2", "p4", "p5"]}, data)
	expect.call(many.ok, many.get("errorMessage", "四架飞机可同批轰炸"))
	if many.ok:
		var five: Dictionary = many.value.duplicate(true)
		five.erase("barrage")
		var too_many := CampaignCombat.apply(five, "soviet", {"type": "declare-campaign-barrage",
			"target": "t1", "aircraft": ["p1", "p2", "p4", "p5", "p6"]}, data)
		expect.call(not too_many.ok and too_many.errorCode == "barrage_aircraft",
			"10.0：单次空军轰炸最多四架")
	var mixed := CampaignCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1"], "batteries": [{"unitId": "d1"}]}, data)
	expect.call(not mixed.ok and mixed.errorCode == "barrage_mix",
		"14.7a：空军不能与火炮合并")
	var combat := _state()
	combat.cursor = {"phase": "combat", "phasing": "soviet", "first": "soviet"}
	var no_air := CampaignCombat.apply(combat, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1"]}, data)
	expect.call(not no_air.ok and no_air.errorCode == "barrage_air_phase",
		"10.0e-D：战斗阶段只有炮兵可以轰炸")
	var resolved := CampaignCombat.apply(declared.value, "axis",
		{"type": "choose-campaign-barrage-terrain", "terrain": "Open"}, data)
	expect.call(resolved.ok, resolved.get("errorMessage", "空军轰炸可结算"))
	if resolved.ok:
		var after: Dictionary = resolved.value
		for raw: Variant in after.opening.pieces:
			var piece: Dictionary = raw
			if str(piece.id) in ["p1", "p2"]:
				expect.call(piece.get("active") != true, "14.7b：轰炸后飞机转为 Inactive")
		expect.call((after.get("barrageHistory", []) as Array).size() == 1,
			"14.7：空军轰炸写入本阶段历史")
		if after.get("barrage") != null:
			var due := int(after.barrage.get("lossesDue", 0))
			var allocation := [{"unitId": "d1", "steps": due}] if due > 0 else []
			var settled := CampaignCombat.apply(after, "axis",
				{"type": "assign-campaign-barrage-loss", "allocation": allocation}, data)
			expect.call(settled.ok, settled.get("errorMessage", "空军轰炸损失可分配"))
			if settled.ok:
				after = settled.value
		var again := CampaignCombat.apply(after, "soviet", {"type": "declare-campaign-barrage",
			"target": "t1", "aircraft": ["p1"]}, data)
		expect.call(not again.ok, "14.7：同一格本阶段不能再次轰炸")
		var reused: Dictionary = after.duplicate(true)
		for raw: Variant in reused.opening.pieces:
			var piece: Dictionary = raw
			if str(piece.id) == "p1":
				piece["active"] = true
		var spent := CampaignCombat.apply(reused, "soviet", {"type": "declare-campaign-barrage",
			"target": "t2", "aircraft": ["p1"]}, data)
		expect.call(not spent.ok and spent.errorCode == "barrage_aircraft",
			"10.0e-B：一架飞机每阶段只能轰炸一次")
	# OCS 14.7d：低空扫射在移动环节打，且不占该格每阶段一次的常规轰炸名额。
	# 01–07 的战役入口必须把这条命令交给轰炸模块，不能落到地面移动。
	var hip_state := _state()
	hip_state.cursor = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
	hip_state.movementSegment = "movement"
	hip_state.erase("lateTurnSegment")
	expect.call(CampaignCombat.hip_shoot_route_open(hip_state,
		{"type": "declare-campaign-barrage", "hipShoot": true}),
		"移动段的低空扫射路由到轰炸模块")
	expect.call(not CampaignCombat.hip_shoot_route_open(hip_state,
		{"type": "declare-campaign-barrage"}),
		"移动段的常规轰炸仍归地面移动段")
	hip_state.barrage = {"kind": "air", "hipShoot": true, "target": {"kind": "hex", "hex": "t1"}}
	expect.call(CampaignCombat.hip_shoot_route_open(hip_state,
		{"type": "choose-campaign-barrage-terrain", "terrain": "Open"}),
		"低空扫射结算中的后续命令继续留在轰炸模块")
	hip_state.erase("barrage")
	var hip_applied := Campaign.apply(hip_state, "soviet",
		{"type": "declare-campaign-barrage", "target": "t1", "aircraft": ["p1"], "hipShoot": true}, data)
	expect.call(str(hip_applied.get("errorCode", "")) != "campaign_action_unavailable",
		"战役入口不再把移动段低空扫射退给地面移动（%s）" % str(hip_applied.get("errorCode", "")))
	# 反坦克轰炸候选按战斗面战斗值：移动模式的红符号单位同样带战斗值，不能因朝向被排除。
	var buster_state := {"opening": {"units": {
		"mb": {"side": "axis", "combat": true, "hex": "t1", "moveMode": true,
			"strength": 6, "combatClass": "armor", "printedSteps": 2, "stepsLost": 0},
		"cb": {"side": "axis", "combat": true, "hex": "t1", "strength": 8,
			"combatClass": "armor", "printedSteps": 2, "stepsLost": 0}}}}
	var candidates: Array = CampaignCombat.tank_buster_loss_candidates(buster_state, "axis", "t1", {})
	expect.call(candidates == ["cb"], "反坦克轰炸候选取战斗面战斗值最高者（%s）" % str(candidates))
	buster_state.opening.units["cb"]["strength"] = 6
	var tied: Array = CampaignCombat.tank_buster_loss_candidates(buster_state, "axis", "t1", {})
	expect.call(tied == ["cb", "mb"], "并列最高时两枚都留在候选内，由守方任选（%s）" % str(tied))
	# 14.7d-A：低空扫射不占每格每阶段一次的常规轰炸名额；名额按格记，只有常规轰炸才占。
	var slot := _state()
	var slot_turn := int(slot.get("turn", 1))
	var hip_record := {"turn": slot_turn, "phasing": "soviet", "phase": "exploitation",
		"target": "t2", "hipShoot": true}
	slot["barrageHistory"] = [hip_record]
	expect.call(not CampaignCombat._phase_barraged(slot, "t2"),
		"14.7d-A 低空扫射后同格常规轰炸名额仍在")
	var plain_record := {"turn": slot_turn, "phasing": "soviet", "phase": "exploitation", "target": "t2"}
	slot["barrageHistory"] = [hip_record, plain_record]
	expect.call(CampaignCombat._phase_barraged(slot, "t2"),
		"14.7d-A 同格打过一次常规轰炸后名额才被占用")
	expect.call(not CampaignCombat._phase_barraged(slot, "t1"),
		"14.7d-A 轰炸名额按格记，不牵连别的格")

	_check_real(ctx, data)


## 真实数据：反应与战斗射击段右键都能给出空军轰炸入口，并经战役入口落地。
static func _check_real(ctx: Dictionary, _synthetic: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 空军轰炸数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	for phase: String in ["reaction", "exploitation"]:
		var record := _record(data, phase)
		var target := _enemy_hex(record.state, data)
		expect.call(target != "", "01 盘面存在空军轰炸目标")
		if target == "":
			continue
		# 14.4b：目标格空军基地等级计入防空判定（战役态基地在 opening.airBases）。
		var with_base: Dictionary = record.state.duplicate(true)
		with_base.opening.airBases = [{"hex": target, "side": "axis", "level": 2}]
		var without_base: Dictionary = record.state.duplicate(true)
		without_base.opening.airBases = []
		var base_delta := CampaignCombat._air_flak_site_modifier(with_base, data, target, "axis") \
			- CampaignCombat._air_flak_site_modifier(without_base, data, target, "axis")
		expect.call(base_delta == 2, "目标格 2 级空军基地使防空修正 +2")
		var rows := DnieperMenu.build(record.state, {}, data, "soviet", target, "",
			int(record.revision))
		var action := {}
		for row: Dictionary in rows:
			for candidate: Dictionary in row.get("actions", []):
				if str(candidate.get("type", "")) == "declare-campaign-barrage" \
						and (candidate.get("aircraft", []) as Array).size() > 0:
					action = candidate
		expect.call(not action.is_empty(), "%s 射击段右键提供空军轰炸" % phase)
		if action.is_empty():
			continue
		# 3.2c/3.2d：右键菜单仍可能列出超出 15 格或混编的任务；
		# 这里筛出一架满足任务限制的飞机，验证规则入口允许的落地路径。
		var usable := []
		for id: Variant in action.get("aircraft", []):
			if CampaignAirMission.mission_error(record.state, data, "soviet", target, [str(id)]) == "":
				usable.append(str(id))
				break
		if not usable.is_empty():
			action["aircraft"] = usable
		var submitted := Campaign.submit(record, "soviet", {"id": "air-%s" % phase,
			"expectedRevision": int(record.revision), "action": action}, data)
		expect.call(submitted.ok, submitted.get("errorMessage", "%s 段空军轰炸可落地" % phase))


static func _record(data: Dictionary, phase: String) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 7.0, data).value
	if phase == "reaction":
		record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
	else:
		record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	record.state.lateTurnSegment = "shooting"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	_place_soviet_aircraft(record.state)
	return record


## 初设结束后苏军自由初设飞机已落位：把池里的苏军飞机轮流放到本方空军基地，供空军轰炸菜单筛选。
static func _place_soviet_aircraft(state: Dictionary) -> void:
	var bases := []
	for raw_base: Variant in state.opening.airBases:
		if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) == "soviet":
			var hex := str((raw_base as Dictionary).get("hex", ""))
			if hex != "":
				bases.append(hex)
	if bases.is_empty():
		return
	var remaining := []
	var cursor := 0
	for raw_pool: Variant in state.get("airPool", []):
		if not raw_pool is Dictionary:
			continue
		var entry: Dictionary = raw_pool
		if str(entry.get("side", "")) != "soviet":
			remaining.append(entry)
			continue
		var base: String = bases[cursor % bases.size()]
		cursor += 1
		(state.opening.pieces as Array).append({
			"id": str(entry.get("id", "")), "kind": "aircraft", "side": "soviet",
			"definition": str(entry.get("definition", "")),
			"location": {"kind": "hex", "hex": base},
			"stepsLost": 0, "reduced": entry.get("reduced") == true, "active": true,
			"setupPlaced": true})
	state["airPool"] = remaining


## TTW 3.2c：任务格须在任一 Front/Air Army HQ 15 格内；取一个满足此条的轴心目标。
static func _enemy_hex(state: Dictionary, data: Dictionary) -> String:
	var hqs := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "soviet":
			continue
		if str(unit.get("kind", "")) == "air-army-hq" or unit.get("hqKind") == "front":
			hqs.append(str(unit.get("hex", "")))
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("combat") != true \
				or str(unit.get("hex", "")) == "":
			continue
		for hq: String in hqs:
			if _distance(data, hq, str(unit.hex)) <= 15:
				return str(unit.hex)
	return ""


static func _distance(data: Dictionary, from_hex: String, to_hex: String) -> int:
	if from_hex == to_hex:
		return 0
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var frontier: Array = [from_hex]
	var seen := {from_hex: true}
	var depth := 0
	while not frontier.is_empty() and depth < 20:
		depth += 1
		var next: Array = []
		for hex: String in frontier:
			for raw: Variant in (neighbors.get(hex, []) as Array):
				var step := str(raw)
				if seen.has(step):
					continue
				if step == to_hex:
					return depth
				seen[step] = true
				next.append(step)
		frontier = next
	return 9999


static func _state() -> Dictionary:
	return {"opening": {"units": {
		"d1": {"side": "axis", "combat": true, "hex": "t1", "printedRe": 2, "currentRe": 2,
			"stepsLost": 0, "printedSteps": 2, "actionRating": 2, "kind": "land"},
		"d2": {"side": "axis", "combat": true, "hex": "t2", "printedRe": 1, "currentRe": 1,
			"stepsLost": 0, "printedSteps": 1, "actionRating": 2, "kind": "land"}},
		"pieces": [
			{"id": "p1", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p2", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b1"}, "reduced": false, "active": true},
			{"id": "p3", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": false},
			{"id": "p4", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p5", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p6", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true}],
		"hexControl": {}},
		"cursor": {"phase": "exploitation", "phasing": "soviet", "first": "soviet"},
		"lateTurnSegment": "shooting", "weather": {"ground": "dry", "flight": "normal"},
		"rng": Rng.create_rng_state(11.0), "supplyDumps": {"soviet": {}, "axis": {}}}


static func _data() -> Dictionary:
	return {"view": {"mapGraph": {
		"neighbors": {"b0": ["t1", "t2"], "b1": ["t1", "t2"], "t1": ["b0", "b1"],
			"t2": ["b0", "b1"]},
		"terrains": {"t1": ["Open"], "t2": ["Open"]},
		"edges": {"b0|t1": {}, "b1|t1": {}, "b0|t2": {}, "b1|t2": {}}},
		"catalog": {"definitions": {"air1": {"kind": "aircraft", "side": "soviet",
			"combatStats": {"bombing": 3, "range": 81},
			"moveStats": {"bombing": 2, "range": 81}}}}}}
