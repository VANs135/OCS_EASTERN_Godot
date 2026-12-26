extends SceneTree

## 全流程阶段审计：不投影视图，直接走规则层，把一本剧本从初设推进到 ended。
## 只验证阶段链与增援日程能收口；逐单位走位、战斗、轰炸不在本工具范围
##（那些由各剧本用例覆盖）。用法：
##   Godot --headless --path . --script res://tools/campaign-flow-audit.gd -- <bundle> <scenario> [步数上限] [停在第几回合]
##
## 每回合按“完成当前阶段”策略推进，增援段按真实候选格落位，补给段按首个合法落点放置。
## 停在第几回合大于 0 时，进入该回合即停，用于超长剧本的阶段覆盖抽检。
## 输出 RESULT status=... steps=... turn=... phase=...，ended 退出码 0。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Result := preload("res://scripts/core/result.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const SupplyPhase := preload("res://works/third-winter/rules/campaign_supply_phase.gd")
const SupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const CampaignPanzerLoss := preload("res://works/third-winter/rules/campaign_panzer_loss.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")

const DEFAULT_MAX_STEPS := 4000
const SEED := 20261201.0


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
	# 第 6 个参数为存档路径：存在则从中续跑（二进制 var_to_bytes，保留整数类型）。
	var slot_path := str(args[5]) if args.size() > 5 else ""
	var bundle := ScorpionData.read_for(bundle_path, scenario)
	if not bundle.ok:
		print("RESULT status=bundle-fail err=", bundle.get("errorMessage", ""))
		quit(1)
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = {}
	if slot_path != "" and FileAccess.file_exists(slot_path):
		record = bytes_to_var(FileAccess.get_file_as_bytes(slot_path))
		if not record is Dictionary or not (record as Dictionary).has("state"):
			print("RESULT status=slot-fail path=", slot_path)
			quit(1)
			return
		print("RESUME from ", slot_path, " turn=", int((record.state as Dictionary).get("turn", 1)),
			" phase=", str(((record.state as Dictionary).get("cursor", {}) as Dictionary).get("phase", "")))
	else:
		var created := Campaign.create_record(_facts(data), SEED, data)
		if not created.ok:
			print("RESULT status=create-fail err=", created.get("errorMessage", ""))
			quit(1)
			return
		record = created.value
	var steps := 0
	var status := "max-steps"
	var clock := Time.get_ticks_msec()
	var action_us := 0
	var submit_us := 0
	var timed := 0
	var action_counts := {}
	while steps < max_steps:
		var state: Dictionary = record.state
		var cursor: Dictionary = state.get("cursor", {})
		var phase := str(cursor.get("phase", ""))
		if phase == "ended":
			status = "ended"
			break
		if stop_turn > 0 and int(state.get("turn", 1)) > stop_turn:
			status = "turn-limit"
			break
		var actor := _actor(state, data)
		var t0 := Time.get_ticks_usec()
		var action := _action(state, data, actor)
		if action.is_empty():
			status = "stuck"
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps,
				" turn=", int(state.get("turn", 1)), " phase=", phase,
				" phasing=", str(cursor.get("phasing", "")), " actor=", actor,
				" stage=", str(state.get("reinforcement", {}).get("stage", "")),
				" segment=", str(state.get("reinforcement", {}).get("window", {}).get("segment", "")))
			break
		var t1 := Time.get_ticks_usec()
		var settled := Campaign.submit(record, actor, {"id": "audit:%d" % steps,
			"expectedRevision": int(record.revision), "action": action}, data)
		var t2 := Time.get_ticks_usec()
		if OS.has_environment("TTW_FLOW_SLOW"):
			var elapsed_ms := float(t2 - t0) / 1000.0
			if elapsed_ms >= float(OS.get_environment("TTW_FLOW_SLOW")):
				print("SLOW step=", steps, " turn=", int(state.get("turn", 1)), " phase=", phase,
					" type=", str(action.get("type", "")), " ms=", "%.0f" % elapsed_ms,
					" actMs=", "%.0f" % (float(t1 - t0) / 1000.0),
					" subMs=", "%.0f" % (float(t2 - t1) / 1000.0))
		action_us += t1 - t0
		submit_us += t2 - t1
		timed += 1
		if OS.has_environment("TTW_FLOW_PROGRESS") and (steps % 20 == 0 or steps == 0):
			print("PROGRESS steps=", steps, " turn=", int(state.get("turn", 1)),
				" phase=", phase, " type=", str(action.get("type", "")),
				" sec=", "%.1f" % (float(Time.get_ticks_msec() - clock) / 1000.0),
				" actSum=", "%.1f" % (float(action_us) / 1000000.0),
				" subSum=", "%.1f" % (float(submit_us) / 1000000.0),
				" n=", timed)
		if not settled.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps,
				" turn=", int(state.get("turn", 1)), " phase=", phase, " actor=", actor,
				" type=", str(action.get("type", "")), " err=", settled.get("errorMessage", ""),
				" code=", str(settled.get("errorCode", "")))
			print("SEGMENT late=", str(state.get("lateTurnSegment", "")),
				" cursor=", JSON.stringify(state.get("cursor", {})))
			break
		record = settled.value.record
		steps += 1
		var kind := str(action.get("type", ""))
		action_counts[kind] = int(action_counts.get(kind, 0)) + 1
		# 每 200 步落一次存档：长跑被外部终止后可从未被污染的检查点续跑。
		if slot_path != "" and steps % 200 == 0:
			_save_slot(record, slot_path)
	var final_state: Dictionary = record.state
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", int(final_state.get("turn", 1)),
		" date=", str((final_state.get("when", {}) as Dictionary).get("date", "")),
		" phase=", str((final_state.get("cursor", {}) as Dictionary).get("phase", "")),
		" victory=", JSON.stringify(final_state.get("victory", {})))
	print("ACTIONS ", JSON.stringify(action_counts))
	if slot_path != "" and status != "ended":
		_save_slot(record, slot_path)
		print("SLOT saved=", slot_path, " turn=", int(final_state.get("turn", 1)),
			" revision=", int(record.get("revision", 0)))
	quit(0 if status == "ended" or status == "turn-limit" else 1)


static func _save_slot(record: Dictionary, path: String) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		print("SLOT fail path=", path)
		return
	handle.store_buffer(var_to_bytes(record))
	handle.close()


## 初设两侧没有 phasing，按轴心→苏军顺序完成；其余阶段看 cursor。
static func _actor(state: Dictionary, data: Dictionary) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var phasing := str(cursor.get("phasing", ""))
	var pending: Variant = state.get("initiativePending")
	if phase == "pre-turn" and pending is Dictionary:
		return str((pending as Dictionary).get("winner", ""))
	if phase == "setup":
		var done: Dictionary = state.get("setup", {}).get("done", {})
		if not bool(done.get("axis", false)):
			return "axis"
		if not bool(done.get("soviet", false)):
			return "soviet"
		return str(state.get("opening", {}).get("first", "soviet"))
	if phase in ["reaction"]:
		return "soviet" if phasing == "axis" else "axis"
	if phasing != "":
		return phasing
	return str(state.get("opening", {}).get("first", "soviet"))


static func _action(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var segment := str(cursor.get("segment", ""))
	if phase == "setup":
		return {"type": "complete-campaign-setup", "side": actor}
	if phase == "pre-turn":
		if segment == "weather":
			return {"type": "determine-campaign-weather"}
		if segment == "random-event":
			if cursor.has("event"):
				return {"type": "resolve-campaign-event"}
			return {"type": "roll-campaign-event"}
		if segment == "initiative":
			var pending: Variant = state.get("initiativePending")
			if pending is Dictionary:
				return {"type": "elect-campaign-initiative", "choice": "first"}
			return {"type": "roll-campaign-initiative"}
		return {}
	if phase == "aircraft-refit":
		return {"type": "complete-campaign-refit"}
	if phase == "reinforcement":
		return _reinforcement(state, data, actor)
	if phase == "movement":
		var move_segment := str(state.get("movementSegment", ""))
		if move_segment == "breakout":
			return {"type": "complete-campaign-breakout"}
		if move_segment == "barrage":
			return {"type": "complete-campaign-movement-phase"}
		var discard := _overstack_action(state, actor)
		if not discard.is_empty():
			return discard
		return {"type": "complete-campaign-ground-movement"}
	if phase == "supply":
		return _supply(state, data, actor)
	if phase == "reaction":
		if str(state.get("lateTurnSegment", "")) == "movement":
			return {"type": "complete-campaign-late-segment", "segment": "shooting"}
		return {"type": "complete-campaign-reaction"}
	if phase == "combat":
		if str(state.get("lateTurnSegment", "")) == "shooting":
			return {"type": "complete-campaign-late-segment", "segment": "ground-combat"}
		return {"type": "complete-campaign-combat"}
	if phase == "exploitation":
		if str(state.get("lateTurnSegment", "")) == "movement":
			return {"type": "complete-campaign-late-segment", "segment": "shooting"}
		if str(state.get("lateTurnSegment", "")) == "shooting":
			return {"type": "complete-campaign-late-segment", "segment": "ground-combat"}
		return {"type": "complete-campaign-exploitation"}
	if phase == "cleanup":
		return {"type": "complete-campaign-cleanup"}
	return {}


## OCS 4.8a：移动收口前把超堆叠格清到 10 RE 以内。审计只求合法推进，
## 由拥有者自选摧毁格内 RE 最小的一枚（并列出同 RE 时按 unitId 稳定排序）。
static func _overstack_action(state: Dictionary, actor: String) -> Dictionary:
	var over: Dictionary = CampaignMovement.overstacked(state, actor)
	if over.is_empty():
		return {}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var pick := ""
	var pick_re := INF
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) != actor or unit.get("deadPile") == true or unit.get("combat") != true:
			continue
		if not over.has(str(unit.get("hex", ""))):
			continue
		var re: float = CampaignMovement.stack_re(unit)
		if re < pick_re or (absf(re - pick_re) < 0.0001 and (pick == "" or unit_id < pick)):
			pick = unit_id
			pick_re = re
	if pick == "":
		return {}
	return {"type": CampaignMovement.TYPE_DISCARD_OVERSTACK, "unitId": pick}


## 补给阶段：先开喂食，按第一个可走通的源把缺 trace 的单位喂饱，再结算损耗。
static func _supply(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var window: Variant = state.get("supplyPhase")
	if not window is Dictionary:
		return {"type": "complete-campaign-stock-recovery"}
	var supply: Dictionary = window
	if supply.has("feeding"):
		var feeding: Dictionary = supply.feeding
		for entry: Dictionary in feeding.get("formations", []):
			if str(entry.get("selected", "")) == "":
				var anchors: Array = entry.get("anchors", [])
				if anchors.is_empty():
					continue
				return {"type": "choose-campaign-formation-trace",
					"formation": str(entry.get("formation", "")), "anchor": str(anchors[0])}
		if supply.get("attrition") == null:
			var payments := _feed_payments(state, data, actor, feeding)
			if not payments.is_empty():
				if OS.has_environment("TTW_FLOW_DEBUG"):
					print("FEED ", JSON.stringify(payments))
				return {"type": "feed-campaign-units", "payments": payments}
			return {"type": "check-campaign-attrition"}
		for item: Dictionary in supply.get("attrition", []):
			if item.get("assigned") == true:
				continue
			var allocation := _loss_allocation(item,
				SupplyStage.position(state, data, actor))
			if allocation.is_empty():
				return {"type": "check-campaign-attrition"}
			return {"type": "assign-campaign-attrition", "hex": str(item.get("hex", "")),
				"allocation": allocation}
	return {"type": "complete-campaign-supply"}


static func _feed_payments(state: Dictionary, data: Dictionary, actor: String,
		feeding: Dictionary) -> Array:
	var pos: Dictionary = SupplyStage.position(state, data, actor)
	var by_source := {}
	var used := {}
	var spent := {}
	for unit_id: String in pos.units:
		var unit: Dictionary = pos.units[unit_id]
		if bool(unit.get("strategic", false)) or SupplyStage.has_trace(feeding, unit_id):
			continue
		if (feeding.get("fed", []) as Array).has(unit_id):
			continue
		var chosen := ""
		for key: String in pos.sources:
			if not SupplyStage.can_use(pos, unit_id, key):
				continue
			var source: Dictionary = pos.sources[key]
			var before := float(used.get(key, 0.0))
			var after := before + float(unit.re)
			var cost := ceili(after / 2.0) - ceili(before / 2.0)
			if str(source.kind) != "edge" and int(source.tokens) - int(spent.get(key, 0)) < cost:
				continue
			chosen = key
			used[key] = after
			spent[key] = int(spent.get(key, 0)) + cost
			break
		if chosen == "":
			continue
		if not by_source.has(chosen):
			by_source[chosen] = {"source": pos.sources[chosen], "portions": []}
		by_source[chosen].portions.append({"unitId": unit_id, "re": float(unit.re)})
	var result := []
	for key: String in by_source:
		result.append(by_source[key])
	return result


static func _loss_allocation(item: Dictionary, pos: Dictionary) -> Array:
	var remaining := int(item.get("losses", 0))
	var result := []
	for raw: Variant in item.get("units", []):
		if remaining <= 0:
			break
		var unit_id := str(raw)
		var unit: Variant = pos.units.get(unit_id)
		if not unit is Dictionary:
			continue
		var steps := int((unit as Dictionary).get("steps", 0))
		if steps <= 0 or (unit as Dictionary).get("lossable", true) != true:
			continue
		var take := mini(steps, remaining)
		result.append({"unitId": unit_id, "steps": take})
		remaining -= take
	return result if remaining == 0 else []


## TTW 3.3b-B：在图 Army HQ 必须编入一个现存方面军，否则增援阶段收不了口。
## 审计按格心直线距离归最近的方面军 HQ（玩家实盘可在菜单里逐枚改），只求把
## 「未编属」这条阻断解除，不改规则判定。
static func _army_hq_assignment(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	if actor != "soviet":
		return {}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != "soviet":
		return {}
	var stage := str(state.get("reinforcement", {}).get("stage", ""))
	if stage != "opening" and stage != "ordinary" and stage != "closing":
		return {}
	var fronts: Array = FrontBarrage.fronts(state, data)
	if fronts.is_empty():
		return {}
	var centers: Dictionary = data.get("view", {}).get("hexLayout", {}).get("hexes", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var assigned: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if not FrontBarrage.is_army_hq_for(data, unit) or unit.get("deadPile") == true:
			continue
		if not graph.get("neighbors", {}).has(str(unit.get("hex", ""))):
			continue
		var known := int(assigned.get(unit_id, 0))
		var valid := false
		for front: Dictionary in fronts:
			if int(front.get("front", 0)) == known:
				valid = true
				break
		if valid:
			continue
		var pick := 0
		var best := INF
		var here: Variant = centers.get(str(unit.get("hex", "")))
		if not here is Array:
			continue
		for front: Dictionary in fronts:
			var hq: Dictionary = units.get(str(front.get("hqId", "")), {})
			var there: Variant = centers.get(str(hq.get("hex", "")))
			if not there is Array:
				continue
			var dx := float(here[0]) - float(there[0])
			var dy := float(here[1]) - float(there[1])
			var gap := dx * dx + dy * dy
			if gap < best:
				best = gap
				pick = int(front.get("front", 0))
		if pick > 0:
			return {"type": "assign-campaign-army-hq", "armyId": unit_id, "front": pick}
	return {}


static func _reinforcement(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	var reinforcement: Dictionary = state.get("reinforcement", {})
	var stage := str(reinforcement.get("stage", ""))
	var assignment := _army_hq_assignment(state, data, actor)
	if not assignment.is_empty():
		return assignment
	if stage == "opening":
		return {"type": "complete-campaign-reinforcement-opening"}
	var window: Dictionary = reinforcement.get("window", {})
	var segment := str(window.get("segment", ""))
	if segment == "scheduled":
		if CampaignPanzerLoss.due(state, data, actor):
			var ledger: Dictionary = CampaignPanzerLoss.ledger(state)
			if bool(ledger.get("loss", false)) and str(ledger.get("chosen", "")) == "" \
					and ledger.get("noCandidate", false) != true:
				var choices: Array = ledger.get("choices", [])
				if not choices.is_empty():
					var pick: Dictionary = choices[0]
					return {"type": "choose-campaign-panzer-loss",
						"unitId": str(pick.get("unitId", pick.get("id", "")))}
			return {"type": "roll-campaign-panzer-loss"}
		if actor == "soviet":
			var due_fronts: Array = CampaignPosture.required(state)
			if not due_fronts.is_empty() \
					and str(reinforcement.get("stage", "")) == "closing":
				return {"type": "change-campaign-front-posture",
					"front": int(due_fronts[0]), "posture": "regrouping"}
		var order := _ready_order(state, data, actor)
		if not order.is_empty():
			return order
		if OS.has_environment("TTW_FLOW_DEBUG"):
			for entry: Dictionary in CampaignReinforcement.progress(state, data, actor):
				print("ORDER ", str(entry.get("id", "")), " status=", str(entry.get("status", "")),
					" kind=", str(entry.get("kind", "")), " note=", str(entry.get("note", "")))
		return {"type": "complete-scheduled-reinforcements"}
	if segment == "supply":
		if window.get("supplyAward") == null:
			if Campaign.first_turn_skip(data, state, "supply"):
				return {"type": "skip-campaign-supply-tables"}
			return {"type": "roll-campaign-supply"}
		var placements := _supply_placements(state, data, actor)
		if not placements.is_empty():
			return {"type": "place-campaign-supply", "placements": placements}
		return {"type": "forfeit-campaign-supply"}
	if segment == "variable-replacements":
		if window.get("replacementAward") == null:
			if Campaign.first_turn_skip(data, state, "replacements") \
					and not CampaignReinforcement.rules(data, actor).has("fixedPax"):
				return {"type": "skip-campaign-replacement-tables"}
			return {"type": "roll-campaign-replacements"}
		var award: Dictionary = window.replacementAward
		if bool(award.get("special", false)) \
				and (window.get("specialReplacements", []) as Array).is_empty():
			return {"type": "roll-campaign-special-replacement"}
		return {}
	if segment == "rebuild-consolidate":
		if str(reinforcement.get("stage", "")) == "closing":
			if actor == "soviet":
				var due := CampaignPosture.required(state)
				if not due.is_empty():
					return {"type": "change-campaign-front-posture",
						"front": int(due[0]), "posture": "regrouping"}
			return {"type": "complete-campaign-reinforcement"}
		return {"type": "complete-campaign-rebuilds"}
	return {"type": "complete-campaign-reinforcement-opening"}


## 按 plan 的池配额落满：先满足每格下限，再依次填到上限；落不满就整段交给 forfeit。
static func _supply_placements(state: Dictionary, data: Dictionary, actor: String) -> Array:
	var placements := []
	for pool: Dictionary in SupplyPhase.plan(state, data, actor):
		if OS.has_environment("TTW_FLOW_DEBUG"):
			print("POOL ", JSON.stringify(pool))
		var sites: Array = pool.get("sites", [])
		if sites.is_empty():
			return []
		var remaining := int(pool.get("tokens", 0))
		var amounts := {}
		if str(pool.get("pool", "")) == "axis-cities" \
				and _city_split_amounts(sites, remaining, amounts):
			for hex: String in amounts:
				if int(amounts[hex]) > 0:
					placements.append({"pool": str(pool.get("pool", "")), "hex": hex,
						"tokens": int(amounts[hex])})
			continue
		for site: Dictionary in sites:
			var minimum := int(site.get("minTokens", 0))
			if minimum > remaining:
				return []
			amounts[str(site.get("hex", ""))] = minimum
			remaining -= minimum
		for site: Dictionary in sites:
			if remaining <= 0:
				break
			var hex := str(site.get("hex", ""))
			var room := int(site.get("maxTokens", 0)) - int(amounts.get(hex, 0))
			if room <= 0:
				continue
			var add := mini(room, remaining)
			amounts[hex] = int(amounts.get(hex, 0)) + add
			remaining -= add
		if remaining != 0:
			return []
		for hex: String in amounts:
			if int(amounts[hex]) > 0:
				placements.append({"pool": str(pool.get("pool", "")), "hex": hex,
					"tokens": int(amounts[hex])})
	return placements


static func _city_split_amounts(sites: Array, tokens: int, amounts: Dictionary) -> bool:
	var cities := {}
	for site: Dictionary in sites:
		var city := str(site.get("city", ""))
		if city == "" or int(site.get("minTokens", 0)) != 0:
			return false
		if not cities.has(city):
			cities[city] = []
		cities[city].append(site)
	if cities.size() < 2:
		return false
	var names: Array = cities.keys()
	if names.size() > 2:
		names = names.slice(0, 2)
	var base := tokens / names.size()
	var remainder := tokens % names.size()
	for index in names.size():
		var target := base + (1 if index < remainder else 0)
		var left := target
		for site: Dictionary in cities[names[index]]:
			if left <= 0:
				break
			var take := mini(left, int(site.get("maxTokens", 0)))
			amounts[str(site.get("hex", ""))] = take
			left -= take
		if left != 0:
			return false
	return true


static func _ready_order(state: Dictionary, data: Dictionary, actor: String) -> Dictionary:
	for entry: Dictionary in CampaignReinforcement.progress(state, data, actor):
		if str(entry.get("status", "")) != "ready":
			continue
		var order_id := str(entry.get("id", ""))
		if order_id == "":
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
			continue
		var hex := str((candidates.keys() as Array)[0])
		if entry.has("supply"):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "hex": hex}
		var rows := []
		for counter_id: String in (entry.get("counterIds", []) as Array):
			rows.append({"counterId": counter_id, "hex": hex})
		return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "placements": rows}
	return {}


static func _facts(data: Dictionary) -> Dictionary:
	var opening: Dictionary = data.get("opening", {})
	var facts := opening.duplicate(true)
	facts["scenarioId"] = str(data.get("scenarioId", ""))
	return facts
