extends SceneTree

## 08 战术剧本全流程审计：不投影视图，直接走 `ScorpionMatch.submit`，把《瓶中蝎》
## 从初设部署推进到第 8 回合收盘（`Round.complete_cleanup` 的 `_close_game`）。
##
## 与 `campaign-flow-audit.gd` 分工：那本走战役阶段链（01–07、09），这本走单图战术对局
## （`scorpion_match.gd`）的部署、整备、增援、补给、反应、战斗、进击、清理八段。
## 逐单位走位只在"解除超堆叠"时发生，战斗/轰炸不在本工具范围（由 08 各专项用例覆盖）。
##
## 用法：
##   Godot --headless --path . --script res://tools/scorpion-flow-audit.gd -- <bundle> <scenario> [步数上限] [停在第几回合] [随机种子]
## 输出 RESULT status=... steps=... turn=... date=... phase=... victory=...，ended 退出码 0。
## 走位策略：超堆叠先就地分散（腿机动优先，机械化算子按 1T 单枚油付款）；
## 没有超堆叠时按 `view.arrivals` 未来三回合的最大一批到场 RE 预清空落点，避免解冻回合挤爆堆叠。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ScorpionOpening := preload("res://works/third-winter/scenarios/08-korsun-pocket/opening.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const Reinforcement := preload("res://works/third-winter/rules/reinforcement.gd")
const ReinforcementBoard := preload("res://works/third-winter/rules/reinforcement_board.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")
const StockRecovery := preload("res://works/third-winter/rules/stock_recovery.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const PhaseFlow := preload("res://works/third-winter/rules/phase_flow.gd")
const GroundMove := preload("res://works/third-winter/rules/ground_move.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const SeriesStacking := preload("res://scripts/rules/series/stacking.gd")

const DEFAULT_MAX_STEPS := 1600
const SEED := 20261201.0
const STACK_LIMIT := 10


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("RESULT status=args")
		quit(2)
		return
	var bundle_path := str(args[0])
	var scenario := str(args[1])
	var max_steps := int(str(args[2])) if args.size() > 2 else DEFAULT_MAX_STEPS
	var stop_turn := int(str(args[3])) if args.size() > 3 else 0
	var seed := float(str(args[4])) if args.size() > 4 else SEED
	var bundle := ScorpionData.read_for(bundle_path, scenario)
	if not bundle.ok:
		print("RESULT status=bundle-fail err=", bundle.get("errorMessage", ""))
		quit(1)
		return
	var data: Dictionary = bundle.value
	var created := ScorpionOpening.create_record((data.opening as Dictionary).duplicate(true), seed)
	if not created.ok:
		print("RESULT status=create-fail err=", created.get("errorMessage", ""))
		quit(1)
		return
	var record: Dictionary = created.value
	var steps := 0
	var status := "max-steps"
	var clock := Time.get_ticks_msec()
	while steps < max_steps:
		var state: Dictionary = record.state
		if state.get("victory") != null or str(state.get("turn", {}).get("step", {}).get("kind", "")) == "ended":
			status = "ended"
			break
		var turn := int(state.get("turn", {}).get("number", 1))
		if stop_turn > 0 and turn > stop_turn:
			status = "turn-limit"
			break
		var actor := _actor(state)
		var action := _action(state, data, actor)
		if action.is_empty():
			status = "stuck"
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" date=", _date(state, data.view.dates), " phase=", _phase(state), " actor=", actor,
				" weather=", JSON.stringify(state.get("turn", {}).get("weather", {})),
				" step=", str(state.get("turn", {}).get("step", {}).get("kind", "")),
				" window=", JSON.stringify(state.get("window", {})))
			break
		var settled := ScorpionMatch.submit(record, actor, {"id": "audit:%d" % steps,
			"expectedRevision": int(record.revision), "action": action}, data)
		if OS.has_environment("TTW_FLOW_PROGRESS") and steps % 20 == 0:
			print("PROGRESS steps=", steps, " turn=", turn, " phase=", _phase(state),
				" type=", str(action.get("type", "")),
				" sec=", "%.1f" % (float(Time.get_ticks_msec() - clock) / 1000.0))
		if not settled.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" date=", _date(state, data.view.dates), " phase=", _phase(state), " actor=", actor,
				" type=", str(action.get("type", "")), " err=", settled.get("errorMessage", ""),
				" code=", str(settled.get("errorCode", "")))
			print("DETAIL step=", str(state.get("turn", {}).get("step", {}).get("kind", "")),
				" cursor=", JSON.stringify(state.get("cursor", {})),
				" window=", JSON.stringify(state.get("window", {})))
			break
		record = settled.value.record
		steps += 1
	var final_state: Dictionary = record.state
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", int(final_state.get("turn", {}).get("number", 0)),
		" date=", _date(final_state, data.view.dates),
		" phase=", _phase(final_state),
		" victory=", JSON.stringify(final_state.get("victory", {})))
	quit(0 if status == "ended" or status == "turn-limit" else 1)


static func _date(state: Dictionary, dates: Array) -> String:
	var turn := int(state.get("turn", {}).get("number", 1))
	if turn >= 1 and turn <= dates.size():
		return str(dates[turn - 1])
	return ""


static func _phase(state: Dictionary) -> String:
	if state.get("kind") != "playing":
		return "setup"
	return str(state.get("cursor", {}).get("phase", ""))


## 会话级挂起优先于阶段：夺取、段末吸收、残部、撤退都必须先结算。
static func _actor(state: Dictionary) -> String:
	if state.get("kind") != "playing":
		return str(state.get("opening", {}).get("seat", "axis"))
	var capture: Variant = state.get("capture")
	if capture is Dictionary:
		return str(capture.get("owner", ""))
	var absorb: Variant = state.get("breakdownAbsorb")
	if absorb is Dictionary:
		return str(absorb.get("side", ""))
	if state.get("reroll") is Dictionary:
		return str(state.get("rerollHolder", ""))
	var step: Dictionary = state.get("turn", {}).get("step", {})
	match str(step.get("kind", "")):
		"retention", "choose-order":
			return str(step.get("responder", ""))
		"roll":
			var retained := str(step.get("retention", ""))
			return "soviet" if retained == "closed" else retained
	return PhaseFlow.acting_side(state.get("cursor", {}))


static func _action(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	if state.get("kind") != "playing":
		return _setup_action(state, data)
	var capture: Variant = state.get("capture")
	if capture is Dictionary:
		return {"type": "settle-capture"}
	var absorb: Variant = state.get("breakdownAbsorb")
	if absorb is Dictionary:
		var obligations: Array = absorb.get("obligations", [])
		if obligations.is_empty():
			return {}
		var first: Dictionary = obligations[0]
		var ids: Array = first.get("breakdownIds", [])
		if ids.is_empty():
			return {}
		return {"type": "absorb-breakdown", "parentId": str(first.get("parentId", "")),
			"breakdownId": str(ids[0])}
	if state.get("reroll") is Dictionary:
		return {"type": "resolve-reroll", "decision": "keep"}
	var step: Dictionary = state.get("turn", {}).get("step", {})
	match str(step.get("kind", "")):
		"roll":
			return {"type": "roll-initiative"}
		"retention":
			return {"type": "roll-initiative"}
		"choose-order":
			return {"type": "choose-first", "first": str(step.get("responder", ""))}
	var phase := str(state.get("cursor", {}).get("phase", ""))
	match phase:
		"aircraft-refit":
			return {"type": "complete-refit"}
		"reinforcement":
			return _reinforcement(state, data, actor)
		"movement":
			return _movement(state, data, actor)
		"supply":
			return _supply(state, data, actor)
		"reaction":
			return {"type": "complete-reaction"}
		"combat":
			return {"type": "complete-combat"}
		"exploitation":
			return {"type": "complete-exploitation"}
		"cleanup":
			return {"type": "complete-cleanup"}
	return {}


## TTW S08 pp.53–56 — 轴心先摆飞机与 Alert，苏军选减员配对后由 `FirstTurn.start` 开局。
static func _setup_action(state: Dictionary, data: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var actor := str(opening.get("seat", "axis"))
	for piece: Dictionary in opening.get("pieces", []):
		if str(piece.get("side")) == actor and str((piece.get("location", {}) as Dictionary).get("kind")) == "air-setup":
			return {"type": "base-aircraft", "id": piece.id, "base": {"kind": "off-map-air"}}
	if actor == "axis":
		for alert: Dictionary in opening.get("drawnAlerts", []):
			if opening.get("units", {}).has(alert.get("id")):
				continue
			var hex := _alert_hex(opening, data, alert)
			if hex == "":
				return {}
			return {"type": "place-setup-alert", "id": alert.id, "hex": hex}
		return {"type": "confirm-setup"}
	for choice: Dictionary in opening.get("lossChoices", []):
		var selected: Variant = choice.get("selected")
		if selected is String and not str(selected).is_empty():
			continue
		var candidates: Array = choice.get("candidates", [])
		if candidates.is_empty():
			return {}
		return {"type": "choose-setup-loss", "id": str(candidates[0])}
	return {"type": "confirm-setup"}


## Alert 只能落在印刷轴心地面算子同格，且与既有堆叠合计不超过 10 RE。
static func _alert_hex(opening: Dictionary, data: Dictionary, alert: Dictionary) -> String:
	var profiles: Dictionary = data.get("deployment", {}).get("alertProfiles", {})
	var profile: Dictionary = profiles.get(alert.get("definition"), {})
	var need := float(profile.get("printedRe", 1))
	var best := ""
	var best_re := 1.0e9
	var seen := {}
	for unit_id: String in opening.get("units", {}):
		if not unit_id.begins_with("setup:"):
			continue
		var unit: Dictionary = opening.units[unit_id]
		if str(unit.get("side")) != "axis":
			continue
		var hex := str(unit.get("hex", ""))
		if seen.has(hex) or not (data.get("hexIds", []) as Array).has(hex):
			continue
		seen[hex] = true
		var total := _stack_re(opening.get("units", {}), hex)
		if total + need <= STACK_LIMIT and total < best_re:
			best = hex
			best_re = total
	return best


static func _reinforcement(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var window: Variant = state.get("window")
	if not window is Dictionary:
		return {}
	var stage := str(window.get("stage", ""))
	if stage == "scheduled":
		if int(window.get("fixedTokens", 0)) > 0:
			var destinations: Array = window.get("fixedDestinations", [])
			if destinations.is_empty():
				return {}
			return {"type": "place-supply", "target": {"kind": "hex", "id": str(destinations[0])},
				"tokens": int(window.fixedTokens)}
		var status := Reinforcement.scheduled(state, actor, data)
		var placeable: Array = status.get("placeable", [])
		if not placeable.is_empty():
			var entry: Dictionary = placeable[0]
			var legal := ReinforcementBoard.arrival_destinations(data.view.mapGraph, data, state, entry)
			if legal.is_empty():
				return {}
			return {"type": "place-arrival", "arrivalId": str(entry.get("id", "")),
				"hex": _pick_arrival_hex(state, data, entry, legal)}
		return {"type": "finish-scheduled-arrivals"}
	if window.get("pendingAlert") != null:
		var counter: Dictionary = window.pendingAlert
		var legal_alert := ReinforcementBoard.alert_destinations(data.view.mapGraph, data, state,
			counter, actor, str(state.turn.weather.ground))
		if legal_alert.is_empty():
			return {"type": "pass-alert"}
		return {"type": "place-alert", "hex": _pick_arrival_hex(state, data, counter, legal_alert)}
	if int(window.get("variableTokens", 0)) > 0:
		var enemy := "soviet" if actor == "axis" else "axis"
		for hex: String in data.view.supplySources.get(actor, []):
			if str(Reinforcement.control_of(state, hex, data)) != enemy:
				return {"type": "place-supply", "target": {"kind": "hex", "id": hex},
					"tokens": int(window.variableTokens)}
		return {"type": "place-supply", "target": {"kind": "air-box", "id": "air-box"},
			"tokens": int(window.variableTokens)}
	return {"type": "complete-reinforcement"}


## 落点优先选堆叠最轻的合法格；实在放不下才退回首个合法格（超堆叠留到本方移动阶段解除）。
static func _pick_arrival_hex(state: Dictionary, data: Dictionary, entry: Dictionary, legal: Array) -> String:
	var need := _arrival_re(data, entry)
	var best := ""
	var best_re := 1.0e9
	for hex: Variant in legal:
		var total := _stack_re(state.get("units", {}), str(hex))
		if total + need <= STACK_LIMIT and total < best_re:
			best = str(hex)
			best_re = total
	if best != "":
		return best
	return str(legal[0])


static func _arrival_re(data: Dictionary, entry: Dictionary) -> float:
	var counters: Dictionary = data.view.get("catalog", {}).get("counters", {})
	var counter: Dictionary = counters.get(entry.get("definition"), {})
	var re := float(counter.get("printedRe", 1))
	return maxf(1.0, re - float(entry.get("stepsLost", 0)))


static func _movement(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var illegal := SeriesStacking.overstacked_hexes(state, actor)
	if not illegal.is_empty():
		return _disperse(state, data, actor, illegal)
	var prepared := _preclear(state, data, actor)
	if not prepared.is_empty():
		return prepared
	return {"type": "complete-movement"}


## `_move_one_out` 的候选收集：该格中本方战斗算子。
static func _stack_units(state: Dictionary, actor: String, hex: String) -> Array:
	var ids: Array = []
	for unit_id: String in state.get("units", {}):
		var unit: Dictionary = state.units[unit_id]
		if str(unit.get("side")) == actor and str(unit.get("hex")) == hex and unit.get("combat") == true:
			ids.append(unit_id)
	return ids


## 把一格里的超堆叠算子挪到投递距离内、无敌方在场且不会超堆叠的格。
static func _disperse(state: Dictionary, data: Dictionary, actor: String, illegal: Array) -> Dictionary:
	var context := _move_context(data, actor)
	for row: Dictionary in illegal:
		var hex := str(row.get("hex", ""))
		var action := _move_one_out(state, data, actor, hex, _stack_units(state, actor, hex),
			context.neighbors, context.enemy)
		if not action.is_empty():
			return action
	if OS.has_environment("TTW_FLOW_DEBUG"):
		for row: Dictionary in illegal:
			var over := str(row.get("hex", ""))
			print("OVERSTACK hex=", over, " re=", str(row.get("re", 0)),
				" units=", _stack_units(state, actor, over).size(),
				" neighbors=", (context.neighbors.get(over, []) as Array).size())
			_probe(state, data, actor, over, context.enemy, context.neighbors)
	return {}


static func _move_context(data: Dictionary, actor: String) -> Dictionary:
	var graph: Dictionary = data.view.get("mapGraph", {})
	return {"neighbors": graph.get("neighbors", {}),
		"enemy": "soviet" if actor == "axis" else "axis"}


## OCS 13.6 的入场列若挤在同一条入场格上，下一回合就放不进堆叠上限；
## 本方在放得下的回合内先把该格腾到 `10 − 下一批到场 RE`。
static func _preclear(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var arrivals: Array = data.view.get("arrivals", [])
	var turn := int(state.get("turn", {}).get("number", 0))
	var need: Dictionary = {}
	var batches: Dictionary = {}
	for entry: Variant in arrivals:
		var row: Dictionary = entry
		if str(row.get("side")) != actor:
			continue
		var at := int(row.get("turn", 0))
		if at <= turn or at > turn + 3:
			continue
		var re := _arrival_re(data, row)
		for dest: Variant in row.get("destinations", []):
			var batch_key := "%d|%s" % [at, str(dest)]
			batches[batch_key] = float(batches.get(batch_key, 0.0)) + re
	for batch_key: String in batches:
		var hex := batch_key.split("|")[1]
		# 各回合的到场批是分开放的，容量按“未来三回合里最大的一批”预留，不能按合计。
		need[hex] = maxf(float(need.get(hex, 0.0)), float(batches[batch_key]))
	if need.is_empty():
		return {}
	if OS.has_environment("TTW_FLOW_DEBUG"):
		print("PRECLEAR turn=", turn, " actor=", actor, " need=", JSON.stringify(need))
	var context := _move_context(data, actor)
	for hex: String in need:
		var room := float(STACK_LIMIT) - float(need[hex])
		if room < 0.0 or _stack_re(state.get("units", {}), hex) <= room:
			continue
		var action := _move_one_out(state, data, actor, hex, _stack_units(state, actor, hex),
			context.neighbors, context.enemy)
		if not action.is_empty():
			return action
	return {}


## 先走不需要付油的腿机动算子，再走要 1T 单枚油的机械化算子；
## 机械化算子找不到能取油的补给站时跳过，交给后面的候选。
## 调用方按步重算堆叠，靠反复调用把源格压到目标值；终点只受 10 RE 上限约束。
static func _move_one_out(state: Dictionary, data: Dictionary, actor: String, hex: String, candidates: Array,
		neighbors: Dictionary, enemy: String) -> Dictionary:
	for pass_no in 2:
		for unit_id: String in candidates:
			var unit: Dictionary = state.units[unit_id]
			var needs := Fuel.needs_fuel(unit, actor)
			if (pass_no == 0) == needs:
				continue
			var re := maxf(0.0, float(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)))
			var path := _find_path(state, data, actor, unit_id, hex, re, neighbors, enemy)
			if path.is_empty():
				continue
			var action := {"type": "ground-move", "unitId": unit_id, "path": path}
			if needs:
				var ledger: RefCounted = SpPayment.new(state, actor, data)
				var sources: Array = ledger.available([unit], false)
				if sources.is_empty():
					continue
				action["fuelDumpId"] = str((sources[0] as Dictionary).get("dumpId", ""))
			return action
	return {}


static func _probe(state: Dictionary, data: Dictionary, actor: String, hex: String, enemy: String,
		neighbors: Dictionary) -> void:
	var shown := 0
	for unit_id: String in state.get("units", {}):
		var unit: Dictionary = state.units[unit_id]
		if shown >= 3 or str(unit.get("side")) != actor or str(unit.get("hex")) != hex or unit.get("combat") != true:
			continue
		shown += 1
		print("PROBE unit=", unit_id, " allowance=", str(unit.get("allowance", 0)),
			" moveMode=", str(unit.get("moveMode", "")), " moved=", str((state.get("moved", []) as Array).has(unit_id)),
			" needs_fuel=", str(Fuel.needs_fuel(unit, actor)))
		for neighbor: Variant in neighbors.get(hex, []):
			var target := str(neighbor)
			var checked := GroundMove.check(state, actor, unit_id, [target], data, true)
			print("  to=", target, " code=", str(checked.get("errorCode", "ok")),
				" enemy=", _enemy_present(state, data, target, enemy),
				" stack=", _stack_re(state.get("units", {}), target))


## 广度优先找一条合法走位：前缀必须过 `GroundMove.check`，终点堆叠放得下才收。
static func _find_path(state: Dictionary, data: Dictionary, actor: String, unit_id: String,
		from: String, re: float, neighbors: Dictionary, enemy: String) -> Array:
	var frontier: Array = [{"path": [], "hex": from}]
	for _depth in 3:
		var next: Array = []
		for node: Dictionary in frontier:
			for neighbor: Variant in neighbors.get(str(node.hex), []):
				var target := str(neighbor)
				var trail: Array = node.path
				if target == from or trail.has(target) or _enemy_present(state, data, target, enemy):
					continue
				var path: Array = trail.duplicate()
				path.append(target)
				var checked := GroundMove.check(state, actor, unit_id, path, data, true)
				if not checked.ok:
					continue
				if _stack_re(state.get("units", {}), target) + re <= STACK_LIMIT:
					return path
				next.append({"path": path, "hex": target})
		if next.is_empty():
			break
		frontier = next
	return []


static func _enemy_present(state: Dictionary, data: Dictionary, hex: String, enemy: String) -> bool:
	for unit: Dictionary in state.get("units", {}).values():
		if str(unit.get("side")) == enemy and str(unit.get("hex")) == hex and unit.get("combat") == true:
			return true
	for base: Dictionary in state.get("airBases", []):
		if str(base.get("side")) == enemy and str(base.get("hex")) == hex:
			return true
	var prefix := "%s:hex:" % enemy
	for id: String in state.get("dumps", {}):
		if id == prefix + hex and str(state.dumps[id].get("location")) == "on-map" \
				and int(state.dumps[id].get("tokens", 0)) > 0:
			return true
	for at: String in state.get("hedgehogs", {}):
		var hedgehog: Variant = state.hedgehogs[at]
		if hedgehog is Dictionary and str(hedgehog.get("side")) == enemy and str(at) == hex:
			return true
	return false


static func _supply(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var decision := SupplyPhase.decision(state, actor, data)
	if decision.is_empty():
		return {}
	match str(decision.get("step", "")):
		"recover-internal-stocks":
			var ids: Array = decision.get("unitIds", [])
			if ids.is_empty():
				return {}
			return _recover(state, data, actor, str(ids[0]))
		"choose-formation-trace":
			return _choose_trace(state, actor, str(decision.get("formation", "")))
		"settle-trace-and-feeding":
			var feed := _feed(state, data, actor)
			if not feed.is_empty():
				return feed
			return {"type": "check-attrition"}
		"assign-attrition":
			return _assign(state, actor, str(decision.get("hex", "")))
		"complete-supply":
			return {"type": "complete-supply"}
	return {}


static func _choose_trace(state: Dictionary, actor: String, formation: String) -> Dictionary:
	var window: Dictionary = state.get("supply", {})
	for split: Dictionary in window.get("splits", []):
		if str(split.get("formation")) != formation:
			continue
		var chosen: Variant = split.get("selected")
		if chosen is String and not str(chosen).is_empty():
			continue
		var anchors: Array = split.get("anchors", [])
		if anchors.is_empty():
			return {}
		return {"type": "choose-formation-trace", "formation": formation, "anchor": str(anchors[0])}
	return {}


## OCS 12.5 — 无追溯单位按 `ceil(RE/2)` 从可达补给站付款，同一来源合并成一行。
static func _feed(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var window: Dictionary = state.get("supply", {})
	var fed: Array = window.get("fed", [])
	var ledger: RefCounted = SpPayment.new(state, actor, data)
	var rows := {}
	var order: Array = []
	var trace: Dictionary = window.get("trace", {})
	for unit_id: String in trace:
		if fed.has(unit_id) or SupplyPhase.has_trace(window, unit_id):
			continue
		var unit: Dictionary = state.units.get(unit_id, {})
		if unit.is_empty() or unit.get("combat") != true or str(unit.get("side")) != actor:
			continue
		var re := _remaining(unit)
		for source: Dictionary in ledger.available([unit], true):
			var dump := str(source.get("dumpId", ""))
			var tokens := int(source.get("tokens", 0))
			var used := 0
			if rows.has(dump):
				used = int(rows[dump].re)
			if int(ceil(float(used + re) / 2.0)) > tokens:
				continue
			if not rows.has(dump):
				rows[dump] = {"dumpId": dump, "portions": [], "re": 0}
				order.append(dump)
			rows[dump].portions.append({"unitId": unit_id, "re": re})
			rows[dump].re = used + re
			break
	if order.is_empty():
		return {}
	var payments: Array = []
	for dump: String in order:
		payments.append({"dumpId": dump, "portions": rows[dump].portions})
	return {"type": "feed-units", "payments": payments}


static func _recover(state: Dictionary, data: Dictionary, actor: String, unit_id: String) -> Dictionary:
	var unit: Dictionary = state.units.get(unit_id, {})
	if unit.is_empty():
		return {}
	var ledger: RefCounted = SpPayment.new(state, actor, data)
	var payments := _pay(ledger.available([unit], false), int(StockRecovery.cost(unit)))
	if payments.is_empty():
		return {}
	return {"type": "recover-internal-stocks", "unitId": unit_id, "payments": payments}


static func _pay(sources: Array, amount: int) -> Array:
	var payments: Array = []
	var left := amount
	for source: Dictionary in sources:
		if left <= 0:
			break
		var take := mini(left, int(source.get("tokens", 0)))
		if take <= 0:
			continue
		payments.append({"dumpId": str(source.get("dumpId", "")), "tokens": take})
		left -= take
	if left > 0:
		return []
	return payments


static func _assign(state: Dictionary, actor: String, hex: String) -> Dictionary:
	var window: Dictionary = state.get("supply", {})
	for entry: Dictionary in window.get("attrition", []):
		if str(entry.get("hex")).to_lower() != hex.to_lower() or entry.get("assigned") == true:
			continue
		var left := int(entry.get("losses", 0))
		var allocation: Array = []
		for unit_id: Variant in entry.get("units", []):
			if left <= 0:
				break
			var unit: Dictionary = state.units.get(str(unit_id), {})
			if unit.is_empty():
				continue
			var take := mini(left, _remaining(unit))
			if take <= 0:
				continue
			allocation.append({"unitId": str(unit_id), "steps": take})
			left -= take
		if left > 0:
			return {}
		return {"type": "assign-attrition", "hex": str(entry.get("hex")), "allocation": allocation}
	return {}


static func _remaining(unit: Dictionary) -> int:
	return maxi(1, int(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)))


static func _stack_re(units: Dictionary, hex: String) -> float:
	var total := 0.0
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("hex")) != hex or unit.get("combat") != true:
			continue
		total += maxf(0.0, float(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)))
	return total
