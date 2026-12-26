extends SceneTree

## 通用回合链 walker：给一本剧本的初设数据包，从初设一路推进到 `ended`（或卡住时报告断点）。
## 用途是端到端实盘验收——规则两层 + 数据包架构下，任何一本剧本都应该只靠数据就能走完全程。
## 动作策略：每个阶段优先挑“完成/结束”类动作；移动阶段真实打一步 `move-campaign-ground`，
## 战斗阶段真实宣告并打完一场战斗，中途存读档一次再继续；增援段仍按真实候选格落位。
##
## 用法：
##   & Godot --headless --path . --script res://tools/turn-chain-walker.gd -- \
##       works/third-winter/data/packs/01-opening-data.json 01-dnepr-battles [停回合] [步数上限] [存档路径]
##
## 注意：增援落点判定借用作品层的 campaign_reinforcement.progress（视图只下 orderId，
## 候选格要由规则层算），因此本工具目前绑定 third-winter 作品层；换作品时替换该模块。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignCombatLosses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")

const DEFAULT_BUNDLE := "works/third-winter/data/packs/01-opening-data.json"
const DEFAULT_SCENARIO := "01-dnepr-battles"
const DEFAULT_MAX_STEPS := 6000
const SEED := 20261201.0
const END_PHASE := "ended"
const END_WORDS := ["完成", "结束", "跳过", "关闭", "确认"]
const INTERCEPT_TYPES := ["begin-reinforcement-placement", "execute-scheduled-reinforcement", "place-arrival"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var bundle_path: String = str(args[0]) if args.size() > 0 else DEFAULT_BUNDLE
	var scenario: String = str(args[1]) if args.size() > 1 else DEFAULT_SCENARIO
	var stop_turn: int = int(str(args[2])) if args.size() > 2 else 0
	var max_steps: int = int(str(args[3])) if args.size() > 3 else DEFAULT_MAX_STEPS
	var save_path: String = str(args[4]) if args.size() > 4 else "user://ttw_walker_%s.json" % scenario

	var bundle := ScorpionData.read_for(bundle_path, scenario)
	if not bundle.ok:
		print("RESULT status=bundle-fail bundle=", bundle_path, " err=", bundle.get("errorMessage", ""))
		quit(1)
		return
	var data: Dictionary = bundle.value
	var opened := LocalSession.open(data, SEED)
	if not opened.ok:
		print("RESULT status=open-fail bundle=", bundle_path, " err=", opened.get("errorMessage", ""))
		quit(1)
		return
	var session: RefCounted = opened.value
	var steps := 0
	var placements := 0
	var withdrawals := 0
	var flags := {"move": false, "combat": false, "event": false, "save": false, "resume": false}
	var status := "max-steps"
	while steps < max_steps:
		var state: Dictionary = session.state()
		var turn := int(state.get("turn", 1))
		var phase := str(state.get("cursor", {}).get("phase", ""))
		if stop_turn > 0 and turn >= stop_turn:
			status = "stop-turn"
			break
		if phase == END_PHASE:
			status = "ended"
			break
		# 09 的脚本初设：按 state.setup.steps 逐条落位/抽签/确认。
		var scripted := _scripted_setup_action(state)
		if not scripted.is_empty():
			var setup_outcome: Dictionary = session.dispatch({"kind": "command", "action": scripted})
			if not setup_outcome.ok:
				status = "fail"
				print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
					" phase=", phase, " type=", str(scripted.get("type", "")),
					" err=", setup_outcome.get("errorMessage", ""))
				break
			steps += 1
			continue
		# 苏军增援阶段：地图上每个集团军 HQ 都要编入一个方面军，缺的先补上再收口增援。
		if phase == "reinforcement" and str(state.get("cursor", {}).get("phasing", "")) == "soviet":
			var assign := _assignment_action(state, data)
			if not assign.is_empty():
				var assign_outcome: Dictionary = session.dispatch({"kind": "command", "action": assign})
				if not assign_outcome.ok:
					status = "assign-fail"
					print("RESULT status=assign-fail bundle=", bundle_path, " steps=", steps,
						" err=", assign_outcome.get("errorMessage", ""))
					break
				steps += 1
				continue
		# 真实移动一步（只走一格合法路线）。
		if not flags.move and state.get("combat") == null and phase == "movement":
			if _try_move(session, data, state, str(state.get("cursor", {}).get("phasing", ""))):
				flags.move = true
				steps += 1
				continue
		# 中途存读档一次：把当前会话写入磁盘，再从磁盘恢复并继续同一局。
		if flags.move and not flags.save and state.get("combat") == null:
			flags.save = true
			var saved: Dictionary = session.save_to(save_path, "ttw-walker-%s" % scenario)
			if not saved.ok:
				status = "save-fail"
				print("RESULT status=save-fail bundle=", bundle_path, " steps=", steps,
					" err=", saved.get("errorMessage", ""))
				break
			var read: Dictionary = NativeStore.read(save_path)
			if not read.ok:
				status = "read-fail"
				print("RESULT status=read-fail bundle=", bundle_path, " steps=", steps,
					" err=", read.get("errorMessage", ""))
				break
			var restored: Dictionary = NativeStore.restore(read.value, "ttw-walker-%s" % scenario, data)
			if not restored.ok:
				status = "restore-fail"
				print("RESULT status=restore-fail bundle=", bundle_path, " steps=", steps,
					" err=", restored.get("errorMessage", ""))
				break
			var resumed: Dictionary = LocalSession.resume(data, restored.value, read.value)
			if not resumed.ok:
				status = "resume-fail"
				print("RESULT status=resume-fail bundle=", bundle_path, " steps=", steps,
					" err=", resumed.get("errorMessage", ""))
				break
			session = resumed.value
			flags.resume = true
			continue
		# 战斗：宣告一场可打的战斗，然后按攻方→守方→进击把窗口打完。
		if state.get("combat") is Dictionary:
			var step_kind := str((state.combat as Dictionary).get("step", ""))
			var combat_outcome: Dictionary = _combat_action(session, data, state, step_kind)
			if combat_outcome.ok:
				steps += 1
				continue
			status = "combat-fail"
			print("RESULT status=combat-fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" step=", step_kind, " err=", combat_outcome.get("errorMessage", ""))
			break
		if not flags.combat and phase in ["combat", "exploitation"]:
			var combat_key := "%d:%s:%s" % [turn, phase, str(state.get("cursor", {}).get("phasing", ""))]
			if str(flags.get("combatKey", "")) != combat_key:
				flags["combatKey"] = combat_key
				if _try_declare_combat(session, data, state, str(state.get("cursor", {}).get("phasing", ""))):
					flags.combat = true
					steps += 1
					continue
		var action := _next_action(session.view(), state)
		if action.is_empty():
			status = "stuck"
			var phasing := str(state.get("cursor", {}).get("phasing", ""))
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " phasing=", phasing)
			_dump_progress(state, data, phasing)
			break
		var action_label := str(action.get("_label", ""))
		if action_label.find("事件") >= 0:
			flags.event = true
		action.erase("_label")
		if str(action.get("type", "")) == "begin-reinforcement-placement":
			action = _placement(state, data, str(state.get("cursor", {}).get("phasing", "")),
				str(action.get("orderId", "")))
			if action.is_empty():
				status = "no-placement"
				print("RESULT status=no-placement bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " orderId=", str(action.get("orderId", "")))
				break
			placements += 1
		if str(action.get("type", "")) == "execute-scheduled-reinforcement" \
				and not action.has("placements"):
			withdrawals += 1
		var outcome: Dictionary
		if action.has("__apply"):
			outcome = session.dispatch({"kind": "apply", "key": str(action.get("__apply", ""))})
		else:
			outcome = session.dispatch({"kind": "command", "action": action})
		if not outcome.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " type=", str(action.get("type", "__apply")),
				" err=", outcome.get("errorMessage", ""))
			break
		steps += 1
	var final_state: Dictionary = session.state()
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", int(final_state.get("turn", 1)),
		" date=", str((final_state.get("when", {}) as Dictionary).get("date", "")),
		" phase=", str((final_state.get("cursor", {}) as Dictionary).get("phase", "")),
		" placements=", placements, " withdrawals=", withdrawals,
		" move=", flags.move, " combat=", flags.combat, " event=", flags.event,
		" save=", flags.save, " resume=", flags.resume)
	quit(0 if status == "ended" else 1)


## 09 的脚本初设按 state.setup.steps 逐条推进。
static func _scripted_setup_action(state: Dictionary) -> Dictionary:
	if not state.get("setup") is Dictionary:
		return {}
	var setup: Dictionary = state.setup
	var entries: Array = setup.get("steps", [])
	var index := int(setup.get("stepIndex", 0))
	if index < 0 or index >= entries.size():
		return {}
	var step: Variant = entries[index]
	if not step is Dictionary:
		return {}
	var kind := str((step as Dictionary).get("kind", ""))
	match kind:
		"place":
			var destinations: Array = (step as Dictionary).get("destinations", [])
			if destinations.is_empty():
				return {}
			return {"type": "setup-place", "stepId": str(step.id), "hex": str(destinations[0])}
		"draw":
			return {"type": "setup-draw", "stepId": str(step.id)}
		"confirm":
			return {"type": "setup-confirm", "stepId": str(step.id)}
	return {}


## 苏军增援阶段：找一枚尚未编入有效方面军的在図集团军 HQ，编到当前 HQ 最少的方面军。
static func _assignment_action(state: Dictionary, data: Dictionary) -> Dictionary:
	if not FrontBarrage.assignment_window(state, "soviet"):
		return {}
	var fronts: Array = state.get("campaign", {}).get("fronts", data.get("campaign", {}).get("fronts", []))
	var numbers: Array = []
	for front: Variant in fronts:
		if front is Dictionary and int((front as Dictionary).get("front", 0)) > 0:
			numbers.append(int((front as Dictionary).front))
	if numbers.is_empty():
		return {}
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	var counts := {}
	for number: int in numbers:
		counts[number] = 0
	for id: Variant in assignments:
		var assigned := int(assignments[id])
		if counts.has(assigned):
			counts[assigned] = int(counts[assigned]) + 1
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary or not FrontBarrage.is_army_hq_for(data, unit):
			continue
		if bool((unit as Dictionary).get("deadPile", false)) \
				or str((unit as Dictionary).get("hex", "")) == "":
			continue
		var current := int(assignments.get(str(unit_id), 0))
		if numbers.has(current):
			continue
		var best: int = int(numbers[0])
		for number2: int in numbers:
			if int(counts.get(number2, 0)) < int(counts.get(best, 0)):
				best = number2
		return {"type": FrontBarrage.ASSIGN, "armyId": str(unit_id), "front": best}
	return {}


## 真实移动一步：找一枚本方可战且仍有 MP 的单位，向相邻格走一格。
static func _try_move(session: RefCounted, data: Dictionary, state: Dictionary, actor: String) -> bool:
	if actor != "axis" and actor != "soviet":
		return false
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var nine := data.has("setup")
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary:
			continue
		var unit_dict: Dictionary = unit
		if str(unit_dict.get("side", "")) != actor or unit_dict.get("combat") != true:
			continue
		if bool(unit_dict.get("deadPile", false)) or str(unit_dict.get("hex", "")) == "":
			continue
		var origin := str(unit_dict.hex)
		for neighbor: Variant in neighbors.get(origin, []):
			var path := [str(neighbor)]
			var checked: Dictionary = CampaignMovement.check(state, actor, str(unit_id), path, data)
			if not checked.ok:
				continue
			var action_type: String = "ground-move" if nine else CampaignMovement.TYPE_MOVE
			var outcome: Dictionary = session.dispatch({"kind": "command", "action": {
				"type": action_type, "unitId": str(unit_id), "path": path}})
			if outcome.ok:
				return true
	return false


## 宣告一场仗：目标格有敌方可战单位、相邻格有本方攻击手且战斗补给可追溯。
static func _try_declare_combat(session: RefCounted, data: Dictionary, state: Dictionary, actor: String) -> bool:
	if actor != "axis" and actor != "soviet":
		return false
	var enemy := "soviet" if actor == "axis" else "axis"
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var by_hex := {}
	for id: Variant in units:
		if not units[id] is Dictionary:
			continue
		var hex := str(units[id].get("hex", ""))
		if hex == "":
			continue
		if not by_hex.has(hex):
			by_hex[hex] = []
		(by_hex[hex] as Array).append(str(id))
	var attackers_done: Array = state.get("combatAttackers", []) if state.get("combatAttackers") is Array else []
	var network: Variant = CampaignSupply.network_for(state, data, actor)
	for target: Variant in by_hex:
		var defenders: Array = []
		for id: String in by_hex[target]:
			var du: Dictionary = units[id]
			if str(du.get("side", "")) == enemy and du.get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers: Array = []
		for near: Variant in neighbors.get(str(target), []):
			for id: String in by_hex.get(str(near), []):
				var au: Dictionary = units[id]
				if str(au.get("side", "")) == actor and au.get("attackCapable") == true \
						and not attackers_done.has(id):
					attackers.append(id)
		if attackers.is_empty():
			continue
		var supply := _combat_supply(state, actor, attackers, network)
		if supply.is_empty():
			continue
		var outcome: Dictionary = session.dispatch({"kind": "command", "action": {
			"type": CampaignCombat.TYPE_DECLARE, "target": str(target),
			"attackers": attackers, "supply": supply}})
		if outcome.ok:
			return true
	return false


static func _combat_supply(state: Dictionary, actor: String, attackers: Array, network: Variant) -> Dictionary:
	var cost := 0
	for id: String in attackers:
		cost += CampaignCombatLosses.remaining(state.opening.units[id])
	for hex: Variant in state.get("supplyDumps", {}).get(actor, {}):
		if int(state.supplyDumps[actor][hex]) < cost:
			continue
		var traceable := true
		for id: String in attackers:
			var unit: Dictionary = state.opening.units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), str(hex), str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if traceable:
			return {"source": {"kind": "dump", "hex": str(hex)}}
	return {}


## 战斗窗口内按当前步骤提交一条真实结算命令。
static func _combat_action(session: RefCounted, data: Dictionary, state: Dictionary, step_kind: String) -> Dictionary:
	var combat: Dictionary = state.combat
	match step_kind:
		"attacker-result":
			var ob := _obligations(state, combat, "attackers", "attacker", "attackerLeader")
			return session.dispatch({"kind": "command", "action": {
				"type": CampaignCombat.TYPE_RESOLVE, "lossOrder": ob.order, "optionLosses": ob.option}})
		"defender-result":
			var ob2 := _obligations(state, combat, "defenders", "defender", "defenderLeader")
			return session.dispatch({"kind": "command", "action": {
				"type": CampaignCombat.TYPE_DEFENDER_OPTION, "lossOrder": ob2.order, "optionLosses": ob2.option}})
		"advance":
			return session.dispatch({"kind": "command", "action": {"type": CampaignCombat.TYPE_ADVANCE}})
	return {"ok": false, "errorMessage": "未知战斗步骤 %s" % step_kind}


static func _obligations(state: Dictionary, combat: Dictionary, ids_key: String, roll_key: String,
		leader_key: String) -> Dictionary:
	var units: Dictionary = state.opening.units
	var remaining := {}
	var available := 0
	var ids: Array = combat.get(ids_key, [])
	for id: String in ids:
		var left := CampaignCombatLosses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var roll: Dictionary = (combat.get("roll", {}) as Dictionary).get(roll_key, {})
	var mandatory := mini(available, int(roll.get("loss", 0)))
	var option_limit := mini(int(roll.get("option", 0)), available - mandatory)
	var total := mandatory + option_limit
	return {"total": total, "option": option_limit,
		"order": CampaignCombat._default_loss_order(remaining, str(combat.get(leader_key, "")), total, ids)}


## 卡住时把当侧增援日程逐条打出来：没有动作多半是某条订单停在 no-destination/counter-unavailable，
## 而那一条恰恰是视图不给按钮、也不许关闭的原因。
static func _dump_progress(state: Dictionary, data: Dictionary, side: String) -> void:
	if side != "axis" and side != "soviet":
		return
	for entry: Variant in CampaignReinforcement.progress(state, data, side):
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		if str(item.get("status", "")) == "settled":
			continue
		print("  ORDER ", str(item.get("id", "")), " status=", str(item.get("status", "")),
			" ref=", str(item.get("ref", "")), " candidates=", (item.get("candidates", {}) as Dictionary).size())


## 增援段：视图只给 orderId，落点由规则层算；没有候选格就报告，而不是瞎猜一格。
static func _placement(state: Dictionary, data: Dictionary, side: String, order_id: String) -> Dictionary:
	for entry: Dictionary in CampaignReinforcement.progress(state, data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		if entry.get("marker", false) or entry.get("withdraw", false):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id}
		var off_map := str(entry.get("offMap", ""))
		if off_map != "":
			var off := {"type": "execute-scheduled-reinforcement", "orderId": order_id}
			if off_map == "rvgk":
				off["box"] = "1"
			return off
		var candidates: Dictionary = entry.get("candidates", {})
		if candidates.is_empty():
			return {}
		var hex := str((candidates.keys() as Array)[0])
		if entry.has("supply"):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "hex": hex}
		var rows: Array = []
		for counter_id: String in (entry.get("counterIds", []) as Array):
			rows.append({"counterId": counter_id, "hex": hex})
		return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "placements": rows}
	return {}


## 优先“完成/结束”类动作，其次第一个动作。
## 08 的初设动作是 `kind=command` 的包装行（只有 key + actionTypes，没有 type），用 `__apply` 交回会话执行整组。
static func _next_action(frame: Dictionary, state: Dictionary = {}) -> Dictionary:
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	var in_setup := str(state.get("kind", "")) == "setup" or phase == "setup"
	var all: Array = []
	for act: Variant in (frame.get("actions", []) as Array):
		if not act is Dictionary:
			continue
		var row: Dictionary = act
		if str(row.get("type", "")) != "":
			all.append(row)
			continue
		var inner_actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if not inner_actions.is_empty():
			var intercept := false
			for inner: Variant in inner_actions:
				if inner is Dictionary and str((inner as Dictionary).get("type", "")) in INTERCEPT_TYPES:
					intercept = true
					break
			if intercept or str(row.get("key", "")) == "" or not in_setup:
				for inner2: Variant in inner_actions:
					if inner2 is Dictionary and str((inner2 as Dictionary).get("type", "")) != "":
						all.append(inner2)
			else:
				all.append({"__apply": str(row.key), "_label": str(row.get("label", ""))})
			continue
		if str(row.get("key", "")) != "" and row.get("actionTypes") is Array:
			all.append({"__apply": str(row.key), "_label": str(row.get("label", ""))})
	for act2: Variant in all:
		var label := str((act2 as Dictionary).get("_label", (act2 as Dictionary).get("label", "")))
		for word: String in END_WORDS:
			if label.find(word) >= 0:
				return act2
	return all[0] if not all.is_empty() else {}