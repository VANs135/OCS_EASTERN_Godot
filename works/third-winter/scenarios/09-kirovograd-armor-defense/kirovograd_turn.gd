extends RefCounted

## TTW S09 p.62–64 — 玩家回合骨架：飞机整备 → 增援 → 移动 → 补给入口。
## 增援按 13.6 的印刷入场格落子；移动按 OCS 6.0 与 TTW TEC，29 坦克军按 p.62 在释放前不得移动。
## 玩家回合的后半段委托给作品层共用阶段。

const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")
const Extenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const SupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const FixedReinforcements := preload("res://works/third-winter/rules/fixed_reinforcements.gd")
const Objectives := preload("res://works/third-winter/rules/scenario_objectives.gd")
const CampaignKampfgruppe := preload("res://works/third-winter/rules/campaign_kampfgruppe.gd")
const CampaignOverrun := preload("res://works/third-winter/rules/campaign_overrun.gd")
const CampaignReaction := preload("res://works/third-winter/rules/campaign_reaction.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignAgs := preload("res://works/third-winter/rules/campaign_ags.gd")
const FormationHold := preload("res://works/third-winter/rules/formation_hold.gd")
const TTWStacking := preload("res://works/third-winter/rules/stacking.gd")
const CampaignHedgehogs := preload("res://works/third-winter/rules/campaign_hedgehogs.gd")

const TYPE_REFIT := "complete-refit"
const TYPE_ARRIVAL := "place-arrival"
const TYPE_SUPPLY_ARRIVAL := "place-fixed-reinforcement-supply"
const TYPE_REINFORCEMENT := "complete-reinforcement"
const TYPE_MOVE := "ground-move"
const TYPE_FUEL := "fuel-campaign-unit"
const TYPE_END_MOVEMENT := "complete-movement"
const MOVE_TYPES := [TYPE_MOVE, TYPE_FUEL, TYPE_END_MOVEMENT]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	# 旧存档与 09 的视图仍暴露顶层盘面。进入规则时对齐，成功后以共用模块的写回为准。
	var opening: Dictionary = state.get("opening", {})
	for key: String in ["units", "pieces"]:
		if state.has(key):
			opening[key] = state[key]
	state["opening"] = opening
	Objectives.prepare_control(state, data)
	if state.get("cursor", {}).get("phase") == "movement" and not state.has("movementSegment"):
		state["movementSegment"] = "movement"
		state["groundMovement"] = {"moved": state.get("moved", [])}
		CampaignAgs.begin_movement(state)
	var outcome := _apply_action(state, actor, action, data)
	if outcome.ok:
		var next: Dictionary = outcome.value
		for key: String in ["units", "pieces", "dumps"]:
			if next.opening.has(key):
				next[key] = next.opening[key]
		if next.get("cursor", {}).get("phase") == "movement":
			next["moved"] = next.get("groundMovement", {}).get("moved", [])
		Objectives.record_liberation(next, data)
	return outcome


static func _apply_action(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	# OCS 20.0d：阶段末吸收窗口是阻塞态——窗口在盘时只放行吸收（与 campaign.gd 同序）。
	if state.get("breakdownAbsorb") is Dictionary:
		if kind != CampaignBreakdown.TYPE_ABSORB:
			return Result.failure("breakdown_absorb_pending", "先吸收同格的拆分单位")
		return CampaignBreakdown.apply(state, actor, action, data)
	# OCS 20.0 拆分：创建/吸收命令与 20.0d 阶段末吸收阻塞窗口（与战役层共用同一模块）。
	if CampaignBreakdown.handles(kind):
		return CampaignBreakdown.apply(state, actor, action, data)
	var combat: Variant = state.get("combat")
	if combat is Dictionary and combat.get("step") == "defender-supply":
		return CampaignCombat.apply(state, actor, action, data) if kind == CampaignCombat.TYPE_DEFENSE_SUPPLY \
			else Result.failure("combat_pending", "先选择守方战斗补给")
	# OCS v4.3 §4.8a — 超堆叠拥有者自选消灭单位至 10 RE；增援阶段除外。
	if kind == TTWStacking.TYPE_REDUCE:
		return TTWStacking.reduce_overstack(state, actor, action)
	# OCS 4.8a 移动段收口：战役层自选消灭超堆叠战斗单位（09 走同一 CampaignMovement）。
	if str(state.get("cursor", {}).get("phase", "")) == "movement" \
			and kind == CampaignMovement.TYPE_DISCARD_OVERSTACK:
		return CampaignMovement.apply(state, actor, action, data)
	# TTW 1.1b + OCS 16.0b–c：移动阶段构筑/拆除环形工事。
	if kind == CampaignHedgehogs.TYPE:
		return CampaignHedgehogs.apply(state, actor, action, data)
	var phase := str(state.get("cursor", {}).get("phase", ""))
	if kind == TYPE_MOVE and phase != "movement":
		return Result.failure("movement_phase", "当前不是移动阶段")
	if phase == "movement" and kind in [Transport.CAMPAIGN_REPACK, Extenders.FORM, Extenders.DISMANTLE]:
		return CampaignMovement.apply(state, actor, action, data)
	if phase == "supply":
		return SupplyStage.apply(state, actor, action, data)
	if kind in [CampaignMovement.TYPE_MOVE, CampaignOverrun.TYPE_OVERRUN]:
		var movers: Array = action.get("movers", []) if action.get("movers") is Array else []
		for mover: Variant in movers:
			if mover is Dictionary and _held(state, str(mover.get("id", "")), data):
				return Result.failure("movement_hold", "29 坦克军尚未释放")
		for id: Variant in action.get("attackers", []) if action.get("attackers") is Array else []:
			if _held(state, str(id), data):
				return Result.failure("movement_hold", "29 坦克军尚未释放")
		if _held(state, str(action.get("unitId", "")), data):
			return Result.failure("movement_hold", "29 坦克军尚未释放")
	if kind in [CampaignKampfgruppe.TYPE_ROLL, CampaignKampfgruppe.TYPE_CLAIM,
			CampaignKampfgruppe.TYPE_PLACE, CampaignKampfgruppe.TYPE_RECALL, CampaignKampfgruppe.TYPE_SUPPLY]:
		return CampaignKampfgruppe.apply(state, actor, action, data)
	if kind == CampaignOverrun.TYPE_OVERRUN:
		return CampaignOverrun.apply(state, actor, action, data, phase == "reaction")
	if state.get("combat") is Dictionary and kind in [
			CampaignCombat.TYPE_RESOLVE, CampaignCombat.TYPE_DEFENDER_OPTION, CampaignCombat.TYPE_ADVANCE]:
		return CampaignCombat.apply(state, actor, action, data)
	if phase == "reaction":
		return CampaignReaction.apply(state, actor, action, data)
	if phase in ["combat", "exploitation", "cleanup"]:
		return CampaignCombat.apply(state, actor, action, data, Objectives.finish_game)
	if CampaignCombat.movement_barrage_open(state, data) and kind in [
			CampaignCombat.TYPE_BARRAGE, CampaignCombat.TYPE_BARRAGE_TERRAIN,
			CampaignCombat.TYPE_BARRAGE_LOSS, CampaignCombat.TYPE_AIR_FLAK]:
		return CampaignCombat.apply(state, actor, action, data)
	# 14.7d：低空扫射在移动环节进行，宣告、防空待决与损失结算都要在该环节放行。
	var hip_strike: bool = action.get("hipShoot", false) == true \
		or (state.get("barrage") is Dictionary and (state.barrage as Dictionary).get("hipShoot") == true) \
		or (state.get("airFlak") is Dictionary and (state.airFlak as Dictionary).get("hipShoot") == true)
	if hip_strike and kind in [CampaignCombat.TYPE_BARRAGE, CampaignCombat.TYPE_BARRAGE_TERRAIN,
			CampaignCombat.TYPE_BARRAGE_LOSS, CampaignCombat.TYPE_AIR_FLAK]:
		return CampaignCombat.apply(state, actor, action, data)
	match kind:
		TYPE_REFIT:
			return _complete_refit(state, actor, data)
		TYPE_ARRIVAL:
			return FixedReinforcements.place(state, actor, action, data)
		TYPE_SUPPLY_ARRIVAL:
			return FixedReinforcements.place_supply(state, actor, action, data)
		TYPE_REINFORCEMENT:
			return _complete_reinforcement(state, actor, data)
		TYPE_MOVE:
			return _move(state, actor, action, data)
		TYPE_FUEL:
			return CampaignFuel.apply(state, actor, action, data)
		CampaignMovement.TYPE_MODE, CampaignMovement.TYPE_MOVE, CampaignMovement.TYPE_END_MOVEMENT, CampaignMovement.TYPE_END_PHASE:
			return CampaignMovement.apply(state, actor, action, data)
		TYPE_END_MOVEMENT:
			return _complete_movement(state, actor)
	return Result.failure("unsupported_action", "该机制尚未接入原生 09 对局")


static func _complete_refit(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != Phase.AIRCRAFT_REFIT:
		return Result.failure("refit_phase", "当前不是飞机整备阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束飞机整备")
	var windows: Dictionary = data.get("setup", {}).get("airSupportThroughTurn", {})
	for piece: Dictionary in state.get("opening", {}).get("pieces", []):
		if piece.get("side") == actor and CampaignCombat.off_map_air_support(data, piece.get("location", {})):
			piece["active"] = int(state.get("turn", 1)) <= int(windows.get(actor, 0))
	state["cursor"] = Phase.advance_cursor(cursor.merged({"first": actor}), actor)
	state["window"] = {"stage": "opening", "turn": int(state.get("turn", 1)), "side": actor, "placed": []}
	return Result.success(state)


static func _complete_reinforcement(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("reinforcement_phase", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束增援")
	var window: Dictionary = state.get("window", {})
	if str(window.get("stage", "")) != "opening":
		return Result.failure("reinforcement_closed", "增援阶段已经结束")
	var pending := FixedReinforcements.pending_arrivals(state, data, actor)
	if not pending.is_empty() or not FixedReinforcements.supply_choices(state, data, actor).is_empty():
		return Result.failure("arrivals_pending", "先落位本回合的增援算子与补给")
	FixedReinforcements.settle_hq_supply(state, data, actor)
	state["cursor"] = Phase.advance_cursor(cursor.merged({"first": actor}), actor)
	state["moved"] = []
	state["movementSegment"] = "movement"
	state["groundMovement"] = {}
	return Result.success(state)


static func _complete_movement(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != Phase.MOVEMENT:
		return Result.failure("movement_phase", "当前不是移动阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束移动阶段")
	# OCS 4.8a：移动阶段结束时一格战斗单位不得超过 10 RE，拥有者须先摧毁到 10 RE 以内。
	var over := CampaignMovement.stack_error(state, actor)
	if over != "":
		return Result.failure("movement_overstack", over)
	# OCS 20.0d：阶段末有同格可吸收的拆分单位时挂起吸收窗口，并回后才允许结束移动阶段。
	if CampaignBreakdown.open_window(state, actor):
		return Result.success(state)
	state.erase("supplyPhase")
	state.erase("movementSegment")
	state["cursor"] = Phase.advance_cursor(cursor.merged({"first": actor}), actor)
	return Result.success(state)


static func _move(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var path := []
	for hex: Variant in action.get("path", []):
		path.append(str(hex))
	var checked := check_move(state, actor, unit_id, path, data)
	if not checked.get("ok", false):
		return Result.failure(str(checked.get("errorCode", "movement")), str(checked.get("message", "移动失败")))
	state["movementSegment"] = "movement"
	var progress: Dictionary = state.get("groundMovement", {})
	progress["moved"] = state.get("moved", [])
	state["groundMovement"] = progress
	var outcome := CampaignMovement.apply(state, actor,
		{"type": CampaignMovement.TYPE_MOVE, "unitId": unit_id, "path": path}, data)
	if outcome.ok:
		outcome.value["moved"] = outcome.value.groundMovement.get("moved", [])
	return outcome


## 视图与规则共用同一套校验；不改盘面。
## 除本剧本的 29 坦克军扣留外，其余移动规则一律交 L2 `campaign_movement.check`，
## 剧本层不再维护第二份 ZOC／最低移动／横渡／天气／燃料实现。
static func check_move(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("units", {})
	if _held(state, unit_id, data):
		return _refuse("movement_hold", "29 坦克军尚未释放")
	# 回合骨架以 `units` 为准、移动进度记在 `moved`；L2 读 `opening.units` 与
	# `groundMovement.moved`，这里只做形状适配，规则本身不复制。
	var adapted: Dictionary = state.duplicate(true)
	if not (adapted.get("opening") is Dictionary):
		adapted["opening"] = {}
	adapted.opening["units"] = units
	adapted["movementSegment"] = "movement"
	adapted["groundMovement"] = {"moved": (state.get("moved", []) as Array).duplicate()}
	var checked: Dictionary = CampaignMovement.check(adapted, actor, unit_id, path, data)
	if not checked.get("ok", false):
		return _refuse(str(checked.get("errorCode", "movement")),
			str(checked.get("errorMessage", str(checked.get("message", "移动失败")))))
	return checked


static func _held(state: Dictionary, unit_id: String, data: Dictionary) -> bool:
	var units: Dictionary = state.get("units", {})
	var city := str(state.get("kirovogradHex", ""))
	if city == "":
		city = str(data.get("setup", {}).get("kirovogradHex", ""))
	if state.get("liberatedObjective") == true:
		return false
	return FormationHold.blocks_move(units.get(unit_id, {}), units, data, city)


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}
