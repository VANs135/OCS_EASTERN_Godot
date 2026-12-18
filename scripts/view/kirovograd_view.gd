extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 原生盘面投影。
## 初设按 setupPlan 投影当前步骤与候选格；首回合只投影规定天气入口，未迁移阶段不给操作。
## 地图格位沿用 01 的战役格心表（D 图窗口在合版图内），不另造网格。

const CampaignView := preload("res://scripts/view/dnieper_view.gd")
const Movement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CAMPAIGN_PHASES := ["movement", "supply", "reaction", "combat", "exploitation", "cleanup", "ended"]

const CampaignSetup := preload("res://works/third-winter/rules/campaign_setup.gd")
const CampaignLayout := preload("res://scripts/view/campaign_layout.gd")
const Deployment := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/deployment.gd")
const FixedReinforcements := preload("res://works/third-winter/rules/fixed_reinforcements.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const SIDE_NAMES := {"axis": "轴心", "soviet": "苏军"}
const PHASE_NAMES := {
	"pre-turn": "预回合", "aircraft-refit": "飞机整备", "reinforcement": "增援",
	"movement": "移动", "supply": "补给", "reaction": "反应", "combat": "战斗",
	"exploitation": "进击", "cleanup": "清理", "ended": "终局",
}


static func active_step(state: Dictionary) -> Dictionary:
	return Deployment.active_step(state)


static func decision_side(state: Dictionary) -> String:
	# OCS 20.0d：阶段末吸收窗口把席位交给窗口方（先收口方，清完切另一方）。
	var absorb: Variant = state.get("breakdownAbsorb")
	if absorb is Dictionary and str((absorb as Dictionary).get("side", "")) != "":
		return str((absorb as Dictionary).get("side", ""))
	if str(state.get("kind", "")) == "setup":
		var step := Deployment.active_step(state)
		if not step.is_empty():
			return str(step.get("side", ""))
		return str(state.get("opening", {}).get("seat", "axis"))
	var cursor: Dictionary = state.get("cursor", {})
	var initiative: Variant = state.get("initiativePending")
	if initiative is Dictionary:
		return str(initiative.winner)
	var barrage: Variant = state.get("barrage")
	if barrage is Dictionary:
		return str(barrage.get("defender", ""))
	var combat: Variant = state.get("combat")
	if combat is Dictionary and combat.get("step") in ["defender-supply", "defender-result"]:
		return str(combat.get("defender", ""))
	return Movement.acting_side(cursor) if cursor.has("phasing") else str(state.get("opening", {}).get("first", "soviet"))


static func uses_campaign_controls(state: Dictionary) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	return cursor.get("phase") in CAMPAIGN_PHASES \
		or (cursor.get("phase") == "pre-turn" and cursor.get("segment") == "initiative")


static func hex_at(data: Dictionary, x: float, y: float) -> String:
	return CampaignLayout.hex_at(data.get("view", {}).get("hexLayout", {}), x, y)


static func project(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	if uses_campaign_controls(state):
		var projected := CampaignView.project(record, selection, data, viewer)
		var barrage: Variant = state.get("barrage")
		var combat: Variant = state.get("combat")
		var pending: Variant = barrage if barrage is Dictionary else combat
		if pending is Dictionary and decision_side(state) == viewer:
			projected.actions = CampaignView.result_controls(state, data, viewer, int(record.revision))
		return projected
	var table: Dictionary = data.get("view", {}).get("hexLayout", {})
	var layout := func(hex: String) -> Dictionary: return CampaignLayout.layout(table, hex)
	var stacks: Array = ScorpionView.map_stacks(state, data, layout)
	var scenario: Dictionary = data.get("view", {}).get("scenario", {})
	if str(state.get("kind", "")) == "setup":
		return _setup(record, selection, data, viewer, scenario, stacks)
	return _playing(record, selection, data, viewer, scenario, stacks)


static func _setup(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String,
		scenario: Dictionary, stacks: Array) -> Dictionary:
	var state: Dictionary = record.state
	var step := Deployment.active_step(state)
	var actor := str(step.get("side", state.get("opening", {}).get("seat", "axis")))
	var roster := _roster(state, actor, data, step)
	var selected := str(selection.get("unitId", ""))
	if selected == "" and not step.is_empty() and str(step.get("kind", "")) == "place":
		selected = str(step.get("counterId", ""))
	var revision := int(record.revision)
	var actions: Array = []
	match str(step.get("kind", "")):
		"place":
			var name := _name(data, _definition_of(state, str(step.get("counterId", ""))))
			for hex: String in step.get("destinations", []):
				actions.append({"key": "action:%d:%d" % [revision, actions.size()],
					"label": "放置 %s → %s" % [name, hex], "kind": "command",
					"actions": [{"type": "setup-place", "stepId": str(step.get("id", "")), "hex": hex}]})
		"draw":
			actions.append({"key": "action:%d:draw" % revision, "label": "抽取警戒营（%s）" % str(step.get("hex", "")),
				"kind": "command", "actions": [{"type": "setup-draw", "stepId": str(step.get("id", ""))}]})
		"confirm":
			var unit: Dictionary = state.opening.get("units", {}).get(selected, {})
			if unit.get("side") == actor:
				var marked := unit.has("reserve")
				if marked or CampaignSetup.reserve_check(state, actor, selected, data).ok:
					actions.append({"key": "action:%d:reserve" % revision,
						"label": "取消预备" if marked else "标为预备（5.7）", "kind": "command",
						"actions": [{"type": CampaignSetup.TYPE_UNMARK if marked else CampaignSetup.TYPE_MARK,
							"unitId": selected}]})
			actions.append({"key": "action:%d:confirm" % revision,
				"label": "结束%s初设" % SIDE_NAMES.get(actor, actor), "kind": "command",
				"actions": [{"type": "setup-confirm", "stepId": str(step.get("id", ""))}]})
	var picked_hex: Variant = selection.get("hex")
	if not picked_hex is String or str(picked_hex).is_empty():
		for row: Dictionary in roster:
			if str(row.get("id", "")) == selected:
				picked_hex = row.get("hex")
				break
	var frame := {"trackers": [], "inventories": [], "aidCounters": [],
		"auxiliaryCards": CampaignView.auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": [] if selected == "" else [selected], "targets": [], "route": []}
	frame.merge(CampaignView.link_fields(state, data, viewer, selection), true)
	if step.get("kind") == "place":
		var destinations := []
		for hex: String in step.get("destinations", []):
			var point := CampaignLayout.layout(data.get("view", {}).get("hexLayout", {}), hex)
			if not point.is_empty():
				destinations.append(point)
		frame["targets"] = destinations
	return {
		"protocolVersion": 1, "revision": revision, "actor": actor,
		"headline": "%s · 开局部署" % str(scenario.get("title", "基洛沃格勒装甲防御")),
		"phase": "开局部署", "phaseId": "setup",
		"roster": roster, "stack": [], "stacking": [],
		"unitId": selected if selected != "" else null, "unitIds": [] if selected == "" else [selected],
		"hex": picked_hex if picked_hex is String and str(picked_hex) != "" else null,
		"route": [], "actions": actions, "menu": [], "ended": false, "frame": frame,
	}


static func _playing(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String,
		scenario: Dictionary, stacks: Array) -> Dictionary:
	var state: Dictionary = record.state
	var cursor: Dictionary = state.get("cursor", {})
	var revision := int(record.revision)
	var title := str(scenario.get("title", "基洛沃格勒装甲防御"))
	var turn := int(state.get("turn", 1))
	var date := str(state.get("when", {}).get("date", ""))
	var phase := str(cursor.get("phase", "pre-turn"))
	var label := str(PHASE_NAMES.get(phase, phase))
	if phase == "pre-turn":
		label += " · %s" % ("天气" if str(cursor.get("segment", "")) == "weather" else str(cursor.get("segment", "")))
	var roster := _roster(state, viewer, data, {})
	var selected := str(selection.get("unitId", ""))
	var actions: Array = []
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "weather" \
			and viewer == str(cursor.get("first", "soviet")):
		actions.append({"key": "action:%d:weather" % revision, "label": "确定天气（1.4b）",
			"kind": "command", "actions": [{"type": "determine-campaign-weather"}]})
	if viewer == str(cursor.get("phasing", "")):
		match phase:
			"aircraft-refit":
				actions.append({"key": "action:%d:refit" % revision, "label": "完成飞机整备（2.2）",
					"kind": "command", "actions": [{"type": "complete-refit"}]})
			"reinforcement":
				var pending := FixedReinforcements.pending_arrivals(state, data, viewer)
				var entry_hex := FixedReinforcements.entry_hex(data)
				for entry: Dictionary in pending:
					actions.append({"key": "action:%d:%s" % [revision, str(entry.get("id", ""))],
						"label": "落位 %s → %s" % [_name(data, str(entry.get("definition", ""))),
							entry_hex],
						"kind": "command", "actions": [{"type": "place-arrival",
							"arrivalId": str(entry.get("id", "")), "hex": entry_hex}]})
				var supplies := FixedReinforcements.supply_choices(state, data, viewer)
				for id: String in supplies:
					var row: Dictionary = supplies[id]
					var unit: Dictionary = state.opening.units[id]
					actions.append({"key": "action:%d:arrival-supply:%s" % [revision, id],
						"label": "接收 %dT 补给 → %s" % [int(row.tokens), _name(data, str(unit.definition))],
						"kind": "command", "actions": [{"type": "place-fixed-reinforcement-supply", "unitId": id}]})
				if pending.is_empty() and supplies.is_empty():
					actions.append({"key": "action:%d:reinforcement" % revision, "label": "完成增援开局（1.7）",
						"kind": "command", "actions": [{"type": "complete-reinforcement"}]})
	var frame := {"trackers": [], "inventories": [], "aidCounters": [],
		"auxiliaryCards": CampaignView.auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": [] if selected == "" else [selected], "targets": [], "route": []}
	frame.merge(CampaignView.link_fields(state, data, viewer, selection), true)
	return {
		"protocolVersion": 1, "revision": revision, "actor": viewer,
		"headline": "%s · 第 %d 回合 · %s · %s" % [title, turn, date, label],
		"phase": label, "phaseId": phase,
		"roster": roster, "stack": [], "stacking": [],
		"unitId": selected if selected != "" else null, "unitIds": [] if selected == "" else [selected],
		"hex": selection.get("hex") if selection.has("hex") else null,
		"route": [], "actions": actions, "menu": [], "ended": phase == "ended",
		"frame": frame,
	}


static func _roster(state: Dictionary, side: String, data: Dictionary, step: Dictionary) -> Array:
	var rows: Array = []
	var units: Dictionary = state.get("opening", {}).get("units", {}) if str(state.get("kind", "")) == "setup" \
		else state.get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		rows.append(_entry(id, unit, hex, data))
	if str(step.get("kind", "")) == "place":
		var available: Dictionary = state.get("opening", {}).get("availableUnits", {})
		var counter_id := str(step.get("counterId", ""))
		if available.has(counter_id):
			rows.append(_entry(counter_id, available[counter_id], "", data))
	return rows


static func _entry(id: String, unit: Dictionary, hex: String, data: Dictionary) -> Dictionary:
	return {"id": id, "unitId": id, "label": _name(data, str(unit.get("definition", ""))),
		"hex": hex, "kind": str(unit.get("kind", "")), "side": str(unit.get("side", "")),
		"strength": unit.get("strength"), "actionRating": unit.get("actionRating"),
		"mobility": str(unit.get("mobility", "leg")), "allowance": unit.get("allowance"),
		"mode": str(unit.get("mode", "combat")), "fueled": unit.get("fueled") == true,
		"moved": false, "reserve": unit.has("reserve"), "released": unit.get("released", false) == true}


static func _definition_of(state: Dictionary, counter_id: String) -> String:
	var available: Dictionary = state.get("opening", {}).get("availableUnits", {})
	var unit: Variant = available.get(counter_id)
	if unit is Dictionary:
		return str((unit as Dictionary).get("definition", ""))
	return ""


static func _name(data: Dictionary, definition: String) -> String:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	return str(definitions.get(definition, {}).get("name", definition))
