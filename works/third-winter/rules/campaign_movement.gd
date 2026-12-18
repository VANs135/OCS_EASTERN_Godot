extends RefCounted

## 剧本 01 突破段收口与普通地面移动：TTW 6.0 / 6.1。
## 支持单枚或同格堆叠一起行军；每枚各自付 MP，任一失败整次移动不改盘。
## 路线一次校验完再改盘，失败不留下半格移动。

const Result := preload("res://scripts/core/result.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignRvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const Reserve := preload("res://works/third-winter/rules/campaign_reserve.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const OpeningAlerts := preload("res://works/third-winter/rules/opening_alerts.gd")
const SeriesGroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const SeriesTransport := preload("res://scripts/rules/series/transport_points.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")
const ExitZones := preload("res://works/third-winter/rules/exit_zones.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const CampaignRailConversion := preload("res://works/third-winter/rules/campaign_rail_conversion.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const CampaignBridgehead := preload("res://works/third-winter/rules/campaign_bridgehead.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")
const JansenFuel := preload("res://works/third-winter/rules/jansen_fuel.gd")
const CampaignAirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const SpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const AxisAllies := preload("res://works/third-winter/rules/campaign_axis_allies.gd")
const Borders := preload("res://works/third-winter/rules/borders.gd")
const CampaignFrontHq := preload("res://works/third-winter/rules/campaign_front_hq.gd")
const CampaignFormationBounds := preload("res://works/third-winter/rules/campaign_formation_bounds.gd")
const EventModifiers := preload("res://works/third-winter/rules/campaign_event_modifiers.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")

const TYPE_MOVE := "move-campaign-ground"
const TYPE_MODE := "set-campaign-mode"
const TYPE_END_BREAKOUT := "complete-campaign-breakout"
const TYPE_END_MOVEMENT := "complete-campaign-ground-movement"
const TYPE_END_PHASE := "complete-campaign-movement-phase"
const TYPE_RELEASE_RVGK := "release-campaign-rvgk"
## OCS 4.8a：超堆叠由拥有者任选单位摧毁，降到 10 RE 才允许收口。
const TYPE_DISCARD_OVERSTACK := "eliminate-campaign-overstack"
const STACK_LIMIT_RE := 10
const TYPE_FERRY_SUPPLY := "ferry-campaign-supply"
const MODES := ["combat", "move", "strat", "reserve"]


## OCS 2.2：反应阶段由非行动方行动，`cursor.phasing` 保持不变。
static func acting_side(cursor: Dictionary) -> String:
	return PhaseOrder.conducted_by(str(cursor.get("phase", "")), str(cursor.get("phasing", "")))


## reaction=true 时改走反应阶段的放行口径：非行动方、lateTurnSegment 仍为 movement。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var result := _apply(state, actor, action, data, reaction)
	if result.get("ok", false) and str(action.get("type", "")) == TYPE_MOVE:
		var next: Dictionary = result.value
		CampaignFrontHq.enforce(next, data)
		CampaignLuftflotte.enforce(next, data)
		result["value"] = next
	return result


static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var kind := str(action.get("type", ""))
	var opening_cursor: Dictionary = state.get("cursor", {})
	if str(opening_cursor.get("phase", "")) == "movement" \
			and str(opening_cursor.get("phasing", "")) == actor:
		# TTW 1.5b：第五个移动阶段开始时启用修好的桥；敌占桥端则清空进度。
		CampaignVolga.begin_movement_phase(state, actor, data)
		# TTW 1.4d：赫松渡轮对象须在移动阶段开始时位于渡口一端。
		CampaignKherson.ensure_start(state, actor)
	if reaction and kind != TYPE_MOVE:
		return Result.failure("campaign_action_unavailable", "反应阶段只接地面移动与阶段收口")
	if kind in [CampaignExtenders.FORM, CampaignExtenders.DISMANTLE,
			CampaignExtenders.RECALL_STE, CampaignExtenders.DEPLOY_STE]:
		return CampaignExtenders.apply(state, actor, action, data)
	if kind == Transport.CAMPAIGN_REPACK:
		return Transport.repack_campaign(state, actor, action, data)
	if kind == CampaignVolga.TYPE_DEPLOY_FERRY:
		return CampaignVolga.deploy_ferry(state, actor, action, data)
	if kind == CampaignVolga.TYPE_REMOVE_FERRY:
		return CampaignVolga.remove_ferry(state, actor, action, data)
	if kind == CampaignVolga.TYPE_REPAIR_BRIDGE:
		return CampaignVolga.declare_repair(state, actor, action, data)
	if kind == TYPE_END_BREAKOUT:
		return _complete_breakout(state, actor)
	if kind == TYPE_END_MOVEMENT:
		return _complete_movement(state, actor, data)
	if kind == TYPE_END_PHASE:
		return _complete_phase(state, actor, data)
	if kind == TYPE_MODE:
		return _set_mode(state, actor, action, data)
	if kind == TYPE_RELEASE_RVGK:
		return _release_rvgk(state, actor, action, data)
	if kind == TYPE_DISCARD_OVERSTACK:
		return _discard_overstack(state, actor, action, data)
	if kind == TYPE_FERRY_SUPPLY:
		return _ferry_supply(state, actor, action, data)
	if kind != TYPE_MOVE:
		return Result.failure("campaign_action_unavailable", "这项移动操作尚未迁移")
	var unit_ids := []
	var movers: Variant = action.get("movers")
	if movers is Array and not (movers as Array).is_empty():
		for mover: Variant in movers:
			if not mover is Dictionary or str((mover as Dictionary).get("id", "")) == "":
				return Result.failure("movement_mover", "无法识别的移动单位")
			unit_ids.append(str((mover as Dictionary).get("id", "")))
	else:
		unit_ids.append(str(action.get("unitId", "")))
	if unit_ids.is_empty() or str(unit_ids[0]).is_empty():
		return Result.failure("movement_unit", "请选择移动单位")
	if _has_duplicate(unit_ids):
		return Result.failure("movement_stack_duplicate", "同一枚单位不能重复出现在堆叠里")
	var raw_path: Variant = action.get("path")
	if not raw_path is Array:
		return Result.failure("movement_path", "请选择移动路线")
	var path := []
	for hex: Variant in raw_path:
		path.append(str(hex))
	var free_move := bool(action.get("kesselFreeMove", false))
	var checked := check_stack(state, actor, unit_ids, path, data, reaction, free_move)
	if not checked.ok:
		return Result.failure(str(checked.errorCode), str(checked.message))
	# TTW 1.4a：苏军战斗单位首次进入伏尔加桥端时，轴心须当场选择炸或不炸。
	var settled := state
	var mover: Dictionary = state.get("opening", {}).get("units", {}).get(unit_ids[0], {})
	# TTW 2.2b：航空队 HQ 只做拾取放置；不征用格控制，也不触发桥/渡口/延补队。
	if str(mover.get("kind", "")) == CampaignLuftflotte.KIND:
		return CampaignLuftflotte.apply_move(state, actor, str(unit_ids[0]), str(checked.to), data)
	var transport := CampaignExtenders.transport_on_board(mover, data)
	var offers := CampaignVolga.decisions_for_path(state, data.get("view", {}).get("mapGraph", {}),
		mover, path)
	if not offers.is_empty():
		var decided := CampaignVolga.settle_decisions(state, offers, action.get("bridgeDecisions"))
		if not decided.ok:
			return decided
		settled = decided.value
	var next: Dictionary = settled.duplicate(true)
	var to := str(checked.to)
	var exiting := to.begins_with("off:")
	var controls: Dictionary = next.opening.get("hexControl", {})
	if not transport:
		for hex: String in path:
			if hex.begins_with("off:"):
				continue
			if controls.has(hex) and not checked.enemyCombat.has(hex):
				controls[hex] = actor
	next.opening.hexControl = controls
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": [], "zocNegated": []}
	var charges: Dictionary = checked.get("ferryCharges", {})
	if not charges.is_empty():
		var ledger: Dictionary = (progress.get("crossedReByHexside", {}) as Dictionary).duplicate()
		for key: String in charges:
			ledger[key] = float(ledger.get(key, 0)) + float(charges[key])
		progress["crossedReByHexside"] = ledger
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for unit_id: String in unit_ids:
		if not moved.has(unit_id):
			moved.append(unit_id)
		if exiting:
			_exit_unit(next, actor, unit_id, to.substr(4))
			continue
		next.opening.units[unit_id].hex = to
	# OCS 9.14b–f：逐格进入结算敌方补给站/运输队/空军基地/环形工事。
	# 先按实际路线把移动单位放到每一格，再进入下一格，保证中途格的夺取也落账。
	if not transport and not exiting:
		for index in path.size():
			var at := str(path[index])
			if at.begins_with("off:"):
				continue
			for unit_id: String in unit_ids:
				if next.opening.units.has(unit_id):
					next.opening.units[unit_id].hex = at
			var entered := CampaignCapture.resolve_entry(next, actor, at, unit_ids, data, false,
				path.slice(index + 1))
			if not entered.ok:
				return entered
			next = entered.value
		for unit_id: String in unit_ids:
			if next.opening.units.has(unit_id):
				next.opening.units[unit_id].hex = to
	# TTW 3.2b：轴心战斗单位进入 Air Army HQ 格，标记立即位移。
	if actor == "axis":
		next = CampaignAirMission.displace_after_axis_entry(next, data)
	progress["moved"] = moved
	# OCS 4.5b：本次移动用掉的抵消格记进本阶段账本，阶段结束前该格都得留着战斗单位
	# （中途调进并停下的友军也算顶格的人）。
	var debts: Array = SeriesZoc.merge_negations(progress.get("zocNegated", []),
		checked.get("zocNegated", []))
	# 只在真的用到抵消时才写字段，避免未发生抵消的存档平白多出一项。
	if not debts.is_empty() or progress.has("zocNegated"):
		progress["zocNegated"] = debts
	progress.erase("activeTransport")
	if transport:
		var id: String = unit_ids[0]
		var transit: Dictionary = checked.moves[id]
		var costs: Dictionary = progress.get("transportSpent", {})
		costs[id] = transit.spent
		progress["transportSpent"] = costs
		if transit.stopped:
			var stops: Array = progress.get("transportStopped", [])
			stops.append(id)
			progress["transportStopped"] = stops
		else:
			progress["activeTransport"] = id
	next["groundMovement"] = progress
	# TTW 1.4d：赫松渡轮的 3 RE 双向账与渡运名单（本阶段不能再运输），在账本落定后写入。
	CampaignKherson.settle(next, float(checked.get("khersonRe", 0.0)), unit_ids)
	# TTW 4.3：过河 RE 计入本回合 6 RE 桥头堡账。
	CampaignBridgehead.commit_crossing(next, int(next.get("turn", 1)),
		float(checked.get("bridgeheadRe", 0.0)))
	# TTW 1.5b：可攻单位占桥端会清空对方修复进度。
	CampaignVolga.reconcile_repairs(next, data)
	if mover.get("combat") == true:
		CampaignExtenders.axis_entry(next, actor, path)
	# TTW 3.5d A：轴心战斗单位进入任一途经格的 5 格圈就整盒放出；不看 mode，
	# 仅 Kessel HQ 供给的单位不计。
	if actor == "axis":
		next = CampaignRvgk.auto_release_path(next, data, path, unit_ids, "soviet",
			str(checked.get("from", "")))
	# OCS 13.3f-B / 13.3g：铁路修理单位移动进入铁路格即整格换轨；只在移动阶段普通移动段。
	if not reaction and not transport and str(next.get("cursor", {}).get("phase", "")) == "movement" \
			and str(next.get("movementSegment", "")) == "movement":
		for unit_id: String in unit_ids:
			var entered_unit: Dictionary = next.opening.units.get(unit_id, {})
			if CampaignRailConversion.is_repair_unit(entered_unit):
				CampaignRailConversion.convert_entered(next, actor, unit_id, path,
					movement_profile(entered_unit, data, false), data)
	if free_move:
		CampaignKessel.record_free_move(next, unit_ids, str(checked.get("kesselHq", "")))
	return Result.success(next)


## 同格堆叠校验：每枚都走同一路线，各付各的 MP；任何一枚不合格整次拒绝。
static func check_stack(state: Dictionary, actor: String, unit_ids: Array, path: Array, data: Dictionary,
		reaction: bool = false, free_move: bool = false) -> Dictionary:
	var first_hex := ""
	var enemy_combat := {}
	var kherson_re := 0.0
	var bridgehead_re := 0.0
	var to := ""
	var moves := {}
	var kessel_hq := ""
	var units: Dictionary = state.get("opening", {}).get("units", {})
	# TTW 3.2b：Air Army HQ 标记直接拾取放置，不走普通 MA 路线。
	if unit_ids.size() == 1:
		var solo: Dictionary = units.get(str(unit_ids[0]), {})
		if str(solo.get("kind", "")) == "air-army-hq" and not free_move:
			return CampaignAirMission.check_move(state, actor, str(unit_ids[0]), path, data, reaction)
		# TTW 2.2b：航空队 HQ 同样是移动阶段的拾取放置，不是普通地面移动。
		if str(solo.get("kind", "")) == CampaignLuftflotte.KIND and not free_move:
			return CampaignLuftflotte.check_move(state, actor, str(unit_ids[0]), path, data, reaction)
	if free_move:
		var hq_candidates := CampaignKessel.hqs_for_path(state, data, path)
		if hq_candidates.is_empty():
			return _refuse("movement_kessel_distance", "Kessel 免费行军的每个进入格都须在 Kessel HQ 两格内")
		for raw: Variant in hq_candidates:
			if CampaignKessel.chain_hq_error(state, str(unit_ids[0]), str(raw)) == "":
				kessel_hq = str(raw)
				break
		if kessel_hq == "":
			return _refuse("kessel_free_daisy", "同一单位一回合只能受一个 Kessel HQ 的免费行军加成")
	for unit_id: String in unit_ids:
		var unit: Dictionary = units.get(unit_id, {})
		if unit_ids.size() > 1 and CampaignExtenders.transport_on_board(unit, data):
			return _refuse("movement_transport_stack", "请分别移动运输算子，再在会合格组成延补队")
		var hex := str(unit.get("hex", ""))
		if first_hex == "":
			first_hex = hex
		elif hex != first_hex:
			return _refuse("movement_stack_mixed", "整堆移动的单位必须在同一格")
		var checked := check(state, actor, unit_id, path, data, reaction, free_move)
		if not checked.ok:
			return checked
		if free_move and kessel_hq != "" and str(checked.get("kesselHq", "")) != kessel_hq:
			return _refuse("kessel_free_daisy", "同一单位一回合只能受一个 Kessel HQ 的免费行军加成")
		moves[unit_id] = checked
		enemy_combat = checked.enemyCombat
		kherson_re += float(checked.get("khersonRe", 0.0))
		bridgehead_re += float(checked.get("bridgeheadRe", 0.0))
		to = str(checked.to)
	if first_hex == "":
		return _refuse("movement_unit", "请选择移动单位")
	# OCS 4.5b：整堆一起走时按"移动后"的局面判——该格若一枚本方战斗单位都不剩，
	# 而格内抵消债还在（敌方 ZOC 仍在），整次移动不合法。
	if _empties_negation_debt(state, actor, units, unit_ids, first_hex, data):
		return _refuse("movement_zoc_negation", "该格仍在敌方控制区内，本阶段不能走空最后一个战斗单位")
	if bridgehead_re > 0.0:
		var bridgehead_limit := CampaignBridgehead.attack_limit_error(state, bridgehead_re)
		if not bridgehead_limit.ok:
			return _refuse("movement_bridgehead_limit", "本回合桥头堡 6 RE 已用尽")
	if Reserve.hexes(units, actor, unit_ids, to).size() > Reserve.marker_limit(data, actor):
		return _refuse("movement_reserve_limit", "移动后的预备格数超过本方标记额度")
	var charges := {}
	for move: Dictionary in moves.values():
		for edge: String in move.ferryCharges:
			charges[edge] = float(charges.get(edge, 0)) + float(move.ferryCharges[edge])
	# 4.5b：同堆各枚的抵消账合并（按格并），整次移动一起记进本阶段账本。
	var zoc_negated: Array = []
	for move: Dictionary in moves.values():
		zoc_negated = SeriesZoc.merge_negations(zoc_negated, move.get("zocNegated", []))
	if CampaignVolga.ferry_capacity_error(state, charges) != "":
		return _refuse("movement_ferry_capacity", "该渡口河岸本阶段已满 3 RE")
	if CampaignKherson.capacity_error(state, kherson_re):
		return _refuse("movement_ferry_capacity", CampaignKherson.message("kherson_capacity"))
	return {"ok": true, "to": to, "from": first_hex, "enemyCombat": enemy_combat, "ferryCharges": charges,
		"khersonRe": kherson_re, "bridgeheadRe": bridgehead_re, "moves": moves,
		"zocNegated": zoc_negated, "kesselHq": kessel_hq}


## OCS 4.5b：抵消债在格上。整堆移动时把本次要走的战斗单位一起扣掉，看该格是否还留得下
## 一枚本方战斗单位（中途调进并停下的友军也算）；留不下且敌方 ZOC 仍在，就该拒绝。
static func _empties_negation_debt(state: Dictionary, actor: String, units: Dictionary,
		unit_ids: Array, hex: String, data: Dictionary) -> bool:
	var debts_value: Variant = (state.get("groundMovement", {}) as Dictionary).get("zocNegated", [])
	var debts: Array = debts_value if debts_value is Array else []
	if hex == "" or not debts.has(hex):
		return false
	var leaving := {}
	for raw: Variant in unit_ids:
		leaving[str(raw)] = true
	var remaining := 0
	for id: String in units:
		var unit: Dictionary = units[id]
		if leaving.has(id) or str(unit.get("side", "")) != actor or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == hex:
			remaining += 1
	if remaining > 0:
		return false
	var facts := CampaignSupply.facts(data, actor, units, state.get("opening", {}).get("hexControl", {}))
	return bool((facts.get("enemyZoc", []) as Array).has(hex))


## 剧本级移动边界：目前只有 07「胡贝口袋」登记 `view.scenario.movementBounds`。
## 北界按格号点后的行号判：行号 >= `northOfRow` 即第 25 行（含）以北。
## 南界不另截主河：德涅斯特河与罗马尼亚边界线大部重合到入海口，直接复用专规集
## `borders.rumania` 的境内集合；`dnestr` 两端格号只保留规则原文，不再参与几何。
static func scenario_bound_error(data: Dictionary, hex: String) -> String:
	var scenario_value: Variant = data.get("view", {}).get("scenario", {})
	var scenario: Dictionary = scenario_value if scenario_value is Dictionary else {}
	var bounds_value: Variant = scenario.get("movementBounds")
	if not bounds_value is Dictionary:
		return ""
	var bounds: Dictionary = bounds_value
	if bounds.has("northOfRow") and _row_of(hex) >= int(bounds.northOfRow):
		return "剧本边界：不得移至第 %d 行（含）以北" % int(bounds.northOfRow)
	if bounds.has("dnestr") and Borders.is_inside("rumania", hex, data):
		return "剧本边界：不得移至德涅斯特河以南"
	return ""


## 纯校验：视图的“移动到 X”与规则落地共用。
static func check(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary,
		reaction: bool = false, free_move: bool = false) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if reaction:
		if str(cursor.get("phase", "")) != "reaction":
			return _refuse("movement_phase", "当前不是反应阶段")
		if acting_side(cursor) != actor:
			return _refuse("movement_wrong_side", "反应阶段只有非行动方可以移动")
		if str(state.get("lateTurnSegment", "")) != "movement":
			return _refuse("movement_breakout", "反应阶段的移动段已经结束")
	else:
		var phase := str(cursor.get("phase", ""))
		if phase == "movement":
			if str(cursor.get("phasing", "")) != actor:
				return _refuse("movement_wrong_side", "只有当前行动方可以移动")
			if str(state.get("movementSegment", "")) != "movement":
				return _refuse("movement_breakout", "突破段尚未结束")
		elif phase == "exploitation":
			if str(cursor.get("phasing", "")) != actor:
				return _refuse("movement_wrong_side", "只有当前行动方可以进击移动")
			if str(state.get("lateTurnSegment", "")) != "movement":
				return _refuse("movement_breakout", "进击移动段已经结束")
		else:
			return _refuse("movement_phase", "当前不是移动阶段")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return _refuse("movement_unit", "请选择本方的地面算子")
	# 剧本锁死算子（07 p.52：Luftflotte 4 HQ 不得移动）：任何移动段都先拒。
	var immobile := CampaignScenarioRules.immobile_error(data, unit)
	if immobile != "":
		return _refuse("movement_scenario_immobile", immobile)
	# 3.5d A 的自动释放要用移动前起点判"首格进入"，先记下原格。
	var origin_hex := str(unit.get("hex", ""))
	# TTW 4.2：本阶段按 Jansen 加过油的单位，逐格加"不得与敌相邻"与"每格至少 1 MP"。
	var jansen := JansenFuel.fueled_for(state, unit_id)
	var transport := CampaignExtenders.transport_on_board(unit, data)
	if transport and (unit.get("extender") != null or cursor.get("phase") != "movement"):
		return _refuse("movement_transport", "普通运输算子只能在本方移动段行进，延补队须先翻面")
	if not transport and (unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"])):
		return _refuse("movement_unit", "只有地面战斗算子可以移动")
	# TTW 1.6b：列车炮只能铁路移动。
	if not transport:
		var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
		if SpecialRules.railway_gun_ground_move_blocked(unit, definitions):
			return _refuse("movement_railway_gun_rail_only", "列车炮只能铁路移动")
	# TTW 2.3b-A / 2.3c-A：Axis Army / Army Group HQ 只能铁路移动。
	if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
			and str(unit.get("hqKind", "")) in ["army", "pz_army", "ags"]:
		return _refuse("movement_axis_hq_rail_only", "军/集团军群 HQ 只能铁路移动")
	if unit.get("hqKind") == "front":
		for front: Dictionary in FrontBarrage.fronts(state, data):
			if str(front.get("hqId", "")) == unit_id and front.get("posture") == "offensive":
				return _refuse("movement_offensive_front", "攻势姿态的方面军 HQ 不能移动")
			if str(front.get("hqId", "")) == unit_id and front.get("posture") == "regrouping":
				return _refuse("movement_regrouping_front_rail", "守势姿态的方面军 HQ 只能铁路移动")
	# OCS 7.0a：反应阶段只有已释放的预备可以移动。
	if reaction and unit.get("released", false) != true:
		return _refuse("movement_reserve_release", "反应阶段只有已释放的预备可以移动")
	# OCS 11.0a：进击移动只限带进击标记的单位或本阶段释放的预备。
	if not reaction and str(cursor.get("phase", "")) == "exploitation" \
			and unit.get("exploit", false) != true and unit.get("released", false) != true:
		return _refuse("movement_exploit", "进击阶段只有带进击标记或已释放的预备可以移动")
	# TTW 1.5a：渡口未撤除前，舟桥单位不能移动。
	if CampaignVolga.ferry_of(state, unit_id) != null:
		return _refuse("movement_ferry_lock", "舟桥须先撤除渡口才能移动")
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	if (progress.get("moved", []) as Array).has(unit_id) and (not transport or progress.get("activeTransport") != unit_id):
		return _refuse("movement_spent", "该算子本阶段已经移动")
	var profile := movement_profile(unit, data, reaction)
	if transport:
		profile["face"] = "move"
	var allowance := float(profile.get("allowance", 0))
	# OCS 11.0a：进击模式半 MA；本阶段释放的预备全 MA。
	if not reaction and str(cursor.get("phase", "")) == "exploitation" \
			and unit.get("released", false) != true:
		allowance *= 0.5
	var mobility := UnitModel.normalize_mobility(profile.get("mobility", "leg"))
	var strategic: bool = profile.mode == "strat"
	var prior_spent := float(progress.get("transportSpent", {}).get(unit_id, 0)) if transport else 0.0
	if allowance <= prior_spent:
		return _refuse("movement_allowance", "该算子没有移动力")
	# OCS 12.5a：只有"履带/轮式 MP 的战斗单位"移动前要加油，纯运输单位与步行单位不需。
	if unit.get("combat") != false and UnitModel.is_fuel_mobility(mobility) \
			and not SeriesFuel.has_phase_fuel(state, unit):
		return _refuse("movement_fuel", "履带/轮式 MP 的战斗单位需要先加油")
	var weather := "dry"
	var weather_state: Variant = state.get("weather")
	if weather_state is Dictionary:
		weather = str((weather_state as Dictionary).get("ground", "dry"))
	if weather == "thaw":
		return _refuse("movement_weather", "解冻天气禁止移动")
	if path.is_empty():
		return _refuse("movement_path", "请选择移动路线")
	var kessel_hq := ""
	if free_move:
		if actor != "axis" or reaction or str(cursor.get("phase", "")) != "movement" \
				or str(cursor.get("phasing", "")) != actor \
				or str(state.get("movementSegment", "")) != "movement":
			return _refuse("movement_kessel_window", "Kessel 免费行军只在轴心本方移动段进行")
		if transport:
			return _refuse("movement_kessel_unit", "Kessel 免费行军不适用于运输算子/延补队")
		if str(profile.get("mode", "")) not in ["combat", "move"] or mobility != "leg":
			return _refuse("movement_kessel_unit", "Kessel 免费行军要求战斗/移动模式下的步行（Leg MA）单位")
		if path.size() > 4:
			return _refuse("movement_kessel_path", "Kessel 免费行军最多 4 格")
		if CampaignKessel.further_east(data, origin_hex, str(path[path.size() - 1])):
			return _refuse("movement_kessel_east", "Kessel 免费行军的终点不得比起始格更靠东")
		var hq_candidates := CampaignKessel.hqs_for_path(state, data, path)
		if hq_candidates.is_empty():
			return _refuse("movement_kessel_distance", "Kessel 免费行军的每个进入格都须在 Kessel HQ 两格内")
		for raw_hq: Variant in hq_candidates:
			if CampaignKessel.chain_hq_error(state, unit_id, str(raw_hq)) == "":
				kessel_hq = str(raw_hq)
				break
		if kessel_hq == "":
			return _refuse("kessel_free_daisy", "同一单位一回合只能受一个 Kessel HQ 的免费行军加成")
	var facts := CampaignSupply.facts(data, actor, units, state.get("opening", {}).get("hexControl", {}))
	var enemy_combat := {}
	for hex: Variant in facts.get("enemyCombat", []):
		enemy_combat[str(hex)] = true
	var enemy_sources: Array = data.get("view", {}).get("supplySources", {}).get(
		"soviet" if actor == "axis" else "axis", [])
	var zoc := {}
	for hex: Variant in facts.get("unnegatedEnemyZoc", []):
		zoc[str(hex)] = true
	# OCS 4.5b：抵消债记在格上——该格仍在敌方 ZOC 内时，最后一个友方战斗单位不能再花 MP。
	# 只要还有别的战斗单位顶着（中途调进并停下的友军也算），或者敌方 ZOC 已经消失，就可以照常移动。
	var debts_value: Variant = (state.get("groundMovement", {}) as Dictionary).get("zocNegated", [])
	var debts: Array = debts_value if debts_value is Array else []
	if SeriesZoc.negation_locked(debts, facts.get("enemyZoc", []), units, actor, unit_id):
		return _refuse("movement_zoc_negation", "该格仍在敌方控制区内，本阶段不能移走最后一个战斗单位")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var from := str(unit.get("hex", ""))
	var cargo_tokens := Transport.tokens(unit) if transport else 0
	var organic_cargo: bool = unit.get("organicTruck") != null or unit.get("isOrganicTruck") == true
	var spent := prior_spent
	var must_stop := false
	var kherson_re := 0.0
	var bridgehead_re := 0.0
	var last_bridgehead_error := ""
	var ferry_charges := {}
	var transit_re := SeriesTransport.transport_equivalent(unit, Transport.points(unit, data) if transport else 0)
	for index in path.size():
		var to := str(path[index])
		var last := index == path.size() - 1
		# TTW 07：第 25 行（含）以北与德涅斯特河以南的剧本边界，整条路线逐格校验。
		var bound_error := scenario_bound_error(data, to)
		if bound_error != "":
			return _refuse("movement_scenario_bound", bound_error)
		# 剧本可选钩子：07 的多单位编成必须留在本方面军中线一侧。
		var formation_error := CampaignFormationBounds.movement_error(state, data, unit, to)
		if formation_error != "":
			return _refuse("movement_front_boundary", formation_error)
		# TTW 3.3b-E：装载 SP 的普通运输点不能把补给运出当前所在方面军边界；
		# 装载的 Organic Truck 属规则例外，随编队携带时不受此限。
		if cargo_tokens > 0 and not organic_cargo:
			var cargo_error := CampaignPosture.supply_transport_error(state, data, from, to)
			if cargo_error != "":
				return _refuse(cargo_error, "该补给受方面军边界限制，不能运出边界")
		# TTW 3.3a-A：方面军 HQ 只能占据有连续苏联轨距铁路的格；地面移动
		# 先保证每一条格边都是可用的苏联轨距铁路，连通源由位移/补给网复核。
		if str(unit.get("hqKind", "")) == "front" and not _soviet_rail_edge(graph, from, to):
			return _refuse("movement_front_hq_rail_only", "方面军 HQ 只能沿苏联轨距铁路移动")
		# TTW 2.5a / 2.5c：罗马尼亚/匈牙利盟军的地理限制（匈牙利含撤退）。
		var allied_error := AxisAllies.step_error(state, data, unit, from, to)
		if allied_error != "":
			return _refuse(allied_error, AxisAllies.message(allied_error))
		# TTW 1.2a / 2.5b：离图虚拟框 `off:<hex>` 只能当路线终点，宿主格必须是本方可出图的铁路端。
		if to.begins_with("off:"):
			if transport:
				return _refuse("movement_exit", "运输算子须从图内移动到延补队会合格")
			if not last:
				return _refuse("movement_exit", "离图区域只能作为路线终点")
			var host := to.substr(4)
			if not ExitZones.is_exit(host, data, actor, state.get("railGauge", {})):
				return _refuse("movement_exit", "该格不是本方可出图的铁路端")
			var edge: Variant = TerrainCost.step_cost(graph, from, host, mobility, weather, true, data,
				CampaignBridges.overlay(state, graph, actor, from, host, true, {}, unit))
			if edge == null:
				return _refuse("movement_passable", "没有可通行的格边")
			if edge is String:
				spent = allowance
			elif spent + float(edge) > allowance:
				if not SeriesGroundActivity.minimum_move_step(index, spent > 0.0):
					return _refuse("movement_allowance", "移动力不足以走到离图格")
				spent = allowance
			else:
				spent += float(edge)
			from = to
			break
		# TTW 2.4a：要塞城内的轴心地面单位不得自愿移出城市。
		if CampaignFortress.exit_refusal(state, unit_id, from, to) != "":
			return _refuse("fortress_city_no_exit", "要塞城内的轴心单位不得移出城市")
		if enemy_combat.has(to):
			return _refuse("movement_blocked", "敌方战斗算子阻挡移动")
		# TTW S08 p.53：单位不得进入敌方图缘补给源格（可轰炸）。
		var source_refusal: Variant = ScenarioJudges.supply_source_entry_refusal(
			str(data.get("scenarioId", "")), to, enemy_sources)
		if source_refusal is Dictionary:
			return _refuse(str(source_refusal.get("code", "s08:enemy-supply-source-entry")),
				str(source_refusal.get("message", "单位不得进入敌方图缘补给源格")))
		# TTW 4.2 第一条：Jansen 加油的单位也不能经过或停在敌相邻格（含补给点/运输点/空军基地）。
		if jansen and JansenFuel.adjacent(state, actor, to, data):
			return _refuse("movement_jansen_adjacent", "Jansen 加油的单位不能经过或停在敌方相邻格")
		if must_stop and not last:
			return _refuse("movement_must_stop", "上一格已要求停下")
		# OCS v4.3 §4.5b、§5.8a：友方抵消不解除战略模式的原始敌方 ZOC 限制。
		if strategic and to in facts.enemyZoc:
			return _refuse("movement_strategic_zoc", "战略模式不能进入敌方 ZOC")
		# TTW 1.4d：赫松永久铁路渡轮。大河在 dry 时对非步行单位是"不可通行"，
		# 渡轮是例外：移动面单位整车过河，但必须整段只走这一跨，且双向合计 ≤3 RE。
		if CampaignKherson.is_edge(from, to):
			if free_move:
				return _refuse("movement_kessel_ferry", "Kessel 免费行军不能借赫松铁路渡轮过河")
			if prior_spent > 0.0 or CampaignKherson.ferried(state, unit_id):
				return _refuse("kherson_route", CampaignKherson.message("kherson_route"))
			if not CampaignKherson.started_with_unit(state, actor, unit_id, from):
				return _refuse("kherson_route", CampaignKherson.message("kherson_route"))
			var verdict := CampaignKherson.check_crossing(state, unit, profile, facts, index, path.size())
			if verdict != "":
				return _refuse(verdict, CampaignKherson.message(verdict))
			kherson_re += transit_re
			if not last:
				return _refuse("movement_crossing", "渡运必须作为整段移动的终点")
			spent = allowance
			must_stop = true
			from = to
			continue
		var step: Variant
		if CampaignVolga.is_volga(graph, from, to):
			step = CampaignVolga.crossing_cost(state, graph, actor, from, to, mobility, weather, data)
			if free_move:
				# TTW 2.3a(B)：未架桥或 Normal 状态 Volga 级河不能靠 Kessel 免费行军通过。
				if step == null or step is String:
					return _refuse("movement_kessel_volga", "未架桥或 Normal 级 Volga 河不能靠 Kessel 免费行军通过")
			elif step == null:
				# TTW 4.3：无桥可过时，满足兵种/追溯的苏军步兵可走桥头堡，按 All 成本过河。
				var bridgehead := CampaignBridgehead.crossing_allowed(state, data, unit, from)
				if bridgehead.ok:
					step = "all"
					bridgehead_re += float(bridgehead.value.re)
				else:
					last_bridgehead_error = str(bridgehead.errorCode)
		else:
			# 桥层：13.8b 架桥降档与 1.5 舟桥 track 桥都只在本步取费里生效。
			step = TerrainCost.step_cost(graph, from, to, mobility, weather, true, data,
				CampaignBridges.overlay(state, graph, actor, from, to, true, {}, unit))
		# TTW 4.2 第二条：道路移动每格至少 1 MP（普通道路 1/2 MP），道路仍否掉格内其他地形。
		if jansen and (step is int or step is float):
			step = maxf(float(step), JansenFuel.COST_MP_FLOOR)
		if step == null:
			return _refuse("movement_passable", "没有可通行的格边")
		# TTW 1.5a：每阶段每渡口河岸两侧合计 ≤3 RE。
		if CampaignVolga.ferry_crossing(state, graph, actor, from, to, mobility):
			var key := TerrainCost.edge_key(from, to)
			ferry_charges[key] = float(ferry_charges.get(key, 0.0)) + transit_re
			if CampaignVolga.ferry_capacity_error(state, ferry_charges) != "":
				return _refuse("movement_ferry_capacity", "该渡口河岸本阶段已满 3 RE")
		# OCS 地面移动：第一步不够付时可耗尽剩余 MP，但只能停在那一格。
		if free_move:
			if step is String:
				must_stop = true
				if not last:
					return _refuse("movement_kessel_stop", "Kessel 免费行军须在 All 成本格/格边停下")
			if zoc.has(to):
				must_stop = true
				if not last:
					return _refuse("movement_kessel_zoc", "Kessel 免费行军进入未抵消敌 ZOC 必须停下")
		elif step is String:
			if not last:
				return _refuse("movement_crossing", "该横渡必须作为路线终点")
			spent = allowance
		# OCS v4.3 §6.1c 最小移动：只有从零开始的第一步可以耗尽剩余 MP，且只能停在那一格。
		elif spent + float(step) > allowance:
			if not SeriesGroundActivity.minimum_move_step(index, spent > 0.0):
				return _refuse("movement_allowance", "移动力不足以继续走到该格")
			spent = allowance
			must_stop = true
			if not last:
				return _refuse("movement_must_stop", "最低移动只能走到该格")
		else:
			spent += float(step)
		if not free_move and mobility == "wheel" and zoc.has(to):
			must_stop = true
			if not last:
				return _refuse("movement_zoc", "轮式单位进入敌方控制区必须停下")
		if not free_move and spent >= allowance:
			must_stop = true
			if not last:
				return _refuse("movement_must_stop", "移动力已用尽")
		from = to
		# TTW 1.9 R-43-44：平民恐慌——轴心单位进入城市格必须停下。
		if EventModifiers.city_stop_hit(state, data, actor, int(state.get("turn", 1)), to):
			must_stop = true
			if not last:
				return _refuse("movement_city_stop", "平民恐慌：轴心单位进入该城市格后必须停止移动")
	if strategic:
		var network := CampaignSupply.network_for(state, data, actor)
		if not network.has_trace(from, _trace_mobility(unit)):
			return _refuse("movement_strategic_trace", "战略模式必须在有补给 trace 的格结束移动")
	# OCS 4.5b：轮式单位穿过已由友军抵消的敌方 ZOC 格，该格本阶段必须留一个战斗单位，
	# 所以账记在格上，不锁具体哪一枚。
	var negated: Array = []
	if mobility == "wheel":
		var raw_zoc: Array = facts.get("enemyZoc", [])
		negated = SeriesZoc.negated_hexes([str(unit.get("hex", ""))] + path, raw_zoc, units, actor, unit_id)
	return {"ok": true, "spent": spent, "to": from, "from": origin_hex,
		"enemyCombat": enemy_combat, "khersonRe": kherson_re,
		"bridgeheadRe": bridgehead_re, "zocNegated": negated,
		"stopped": must_stop, "ferryCharges": ferry_charges, "kesselHq": kessel_hq}


## OCS 5.7：预备在普通移动阶段只走 1/4 MA；5.7b：反应阶段已释放预备走 1/2 MA。
static func movement_profile(unit: Dictionary, data: Dictionary, reaction: bool = false) -> Dictionary:
	var strategic := Modes.is_strategic(unit)
	var native_mode := str(unit.get("mode", "combat"))
	var face := "move" if strategic or native_mode in ["move", "strat"] else "combat"
	var mode := "strat" if strategic else (face if native_mode == "strat" else native_mode)
	var view_value: Variant = data.get("view")
	var view: Dictionary = view_value if view_value is Dictionary else {}
	var catalog_value: Variant = view.get("catalog")
	var catalog: Dictionary = catalog_value if catalog_value is Dictionary else {}
	var definitions_value: Variant = catalog.get("definitions")
	var definitions: Dictionary = definitions_value if definitions_value is Dictionary else {}
	var definition_value: Variant = definitions.get(str(unit.get("definition", "")))
	var definition := {}
	if definition_value is Dictionary:
		definition = definition_value
	var profile_value: Variant = definition.get("moveFaceProfile" if face == "move" else "moveProfile")
	var profile := {}
	if profile_value is Dictionary:
		profile = profile_value
	var allowance := float(profile.get("allowance", unit.get("allowance", 0)))
	var mobility := str(profile.get("mobility", unit.get("mobility", "leg")))
	if strategic or reaction or unit.has("reserve"):
		var rules := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
		if strategic:
			allowance *= rules.ground_mode_movement_factor({"face": face, "marker": "strat"}, "movement")
		# 反应移动调用方已检查释放资格。保留阶段倍率与普通移动模式倍率分开。
		if reaction:
			allowance *= rules.ground_mode_movement_factor({"face": face, "released": true}, "reaction")
		elif unit.has("reserve"):
			allowance *= rules.ground_mode_movement_factor({"face": face, "marker": "reserve"}, "movement")
	return {"ok": allowance > 0.0, "mode": mode, "face": face, "allowance": allowance, "mobility": mobility}


static func mode_options(state: Dictionary, data: Dictionary, side: String, unit_id: String) -> Array:
	var rows := []
	for target: String in MODES:
		var faces := ["combat", "move"] if target == "reserve" else [""]
		for face: String in faces:
			var verdict := _mode_check(state, data, side, unit_id, target, face)
			if bool(verdict.get("ok", false)) and target != str(verdict.get("current", "")):
				rows.append({"mode": target, "orientation": face, "label": _mode_label(target, face)})
	return rows


static func _mode_check(state: Dictionary, data: Dictionary, side: String, unit_id: String,
		target: String, orientation := "") -> Dictionary:
	if not (target in MODES):
		return {"ok": false, "errorCode": "movement_mode", "message": "未知的地面模式"}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return {"ok": false, "errorCode": "movement_phase", "message": "只有移动阶段才能切换模式"}
	if str(cursor.get("phasing", "")) != side:
		return {"ok": false, "errorCode": "movement_wrong_side", "message": "不是该方行动"}
	if str(state.get("movementSegment", "")) != "movement":
		return {"ok": false, "errorCode": "movement_mode_segment", "message": "突破段不能切换模式"}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return {"ok": false, "errorCode": "movement_unit", "message": "找不到该地面单位"}
	if unit.get("combat", false) != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return {"ok": false, "errorCode": "movement_unit", "message": "该单位不是地面战斗单位"}
	if str(unit.get("hex", "")) == "":
		return _refuse("movement_unit", "只能切换在图单位的模式")
	var current := "reserve" if unit.has("reserve") else str(movement_profile(unit, data).mode)
	if target == current:
		return {"ok": true, "current": current}
	var progress: Dictionary = state.get("groundMovement", {})
	var repairs: Dictionary = progress.get("railRepairRides", {}) if progress.get("railRepairRides") is Dictionary else {}
	if repairs.has(unit_id):
		return {"ok": false, "errorCode": "movement_mode_rail", "message": "铁路修理后的单位不能再切换模式"}
	if (progress.get("moved", []) as Array).has(unit_id):
		return {"ok": false, "errorCode": "movement_mode_moved", "message": "已移动的单位不能再切换模式"}
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var face := orientation if target == "reserve" else ("move" if target in ["move", "strat"] else "combat")
	if face not in ["combat", "move"]:
		return _refuse("movement_mode_face", "请选择预备单位的战斗面或移动面")
	var profile_key := "moveFaceProfile" if face == "move" else "moveProfile"
	if not definition.has(profile_key):
		return {"ok": false, "errorCode": "movement_mode_face", "message": "该单位没有对应的模式面"}
	if target in ["strat", "reserve"]:
		if unit.get("disorganized", false) == true:
			return _refuse("movement_mode_disorganized", "混乱单位不能进入战略或预备模式")
		var facts := CampaignSupply.facts(data, side, units, state.get("opening", {}).get("hexControl", {}))
		if str(unit.hex) in facts.enemyZoc:
			return _refuse("movement_mode_zoc", "敌方 ZOC 内不能进入战略或预备模式")
	if target == "reserve" and not Reserve.can_add(units, data, side, str(unit.hex)):
		return _refuse("movement_reserve_limit", "本方预备标记已用完")
	var probe := unit.duplicate(true)
	_apply_mode(probe, target, face)
	var profile := movement_profile(probe, data)
	if not bool(profile.get("ok", false)):
		return {"ok": false, "errorCode": "movement_mode_allowance", "message": "该模式没有可用移动力"}
	return {"ok": true, "current": current}


## TTW 1.4d：SP 与移动面单位同一渡轮、同一 3 RE 双向额度（1 SP = 1 RE = 4 token）。
static func _ferry_supply(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return _refuse("movement_window", "渡运只在行动方的移动阶段可用")
	var from := str(action.get("fromHex", ""))
	var tokens := int(action.get("tokens", 0))
	var to := CampaignKherson.other_hex(from)
	if to == "" or tokens <= 0:
		return _refuse("kherson_route", CampaignKherson.message("kherson_route"))
	if not CampaignKherson.river_normal(state):
		return _refuse("kherson_ice", CampaignKherson.message("kherson_ice"))
	if not CampaignKherson.zoc_clear(CampaignSupply.facts(data, actor,
			state.get("opening", {}).get("units", {}), state.get("opening", {}).get("hexControl", {}))):
		return _refuse("kherson_zoc", CampaignKherson.message("kherson_zoc"))
	# TTW 3.3b-E：Front HQ 指挥半径内的补给不得运出方面军边界。
	var boundary_error := CampaignPosture.supply_transport_error(state, data, from, to)
	if boundary_error != "":
		return _refuse(boundary_error, "该补给受方面军边界限制，不能运出边界")
	var re := float(tokens) / 4.0
	if CampaignKherson.capacity_error(state, re):
		return _refuse("movement_ferry_capacity", CampaignKherson.message("kherson_capacity"))
	var next: Dictionary = state.duplicate(true)
	if not CampaignSupply.debit_dump(next, actor, from, tokens):
		return _refuse("kherson_supply", "该格没有足够的补给可以渡运")
	if CampaignKherson.supply_start_error(state, actor, from, tokens):
		return _refuse("kherson_route", CampaignKherson.message("kherson_route"))
	CampaignSupply.credit_dump(next, actor, to, tokens)
	CampaignKherson.note_supply_moved(next, actor, from, tokens)
	CampaignKherson.settle(next, re, [])
	return Result.success(next)


## TTW 3.5d B：苏军移动阶段开始、尚未移动任何单位时，可从 RVGK 盒主动释放。
static func _release_rvgk(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return _refuse("campaign_rvgk_phase", "只在苏军自己的移动阶段能放出 RVGK 盒")
	if str(state.get("movementSegment", "")) != "movement":
		return _refuse("campaign_rvgk_segment", "只在移动段内放出 RVGK 盒")
	var progress: Variant = state.get("groundMovement")
	var moved: Array = (progress as Dictionary).get("moved", []) if progress is Dictionary else []
	if not moved.is_empty():
		return _refuse("campaign_rvgk_not_at_start", "3.5d B 规定在移动阶段开始时释放，本阶段已开始移动")
	return CampaignRvgk.release(state, data, str(action.get("boxId", "")),
		action.get("placements", []), actor)


static func _set_mode(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var target := str(action.get("mode", ""))
	var orientation := str(action.get("orientation", ""))
	var verdict := _mode_check(state, data, actor, unit_id, target, orientation)
	if not bool(verdict.get("ok", false)):
		return Result.failure(str(verdict.get("errorCode", "movement_mode")), str(verdict.get("message", "模式切换失败")))
	var next := state.duplicate(true)
	if target == str(verdict.current):
		return Result.success(next)
	_apply_mode(next.opening.units[unit_id], target, orientation)
	if target == "strat":
		var movement: Dictionary = next.get("groundMovement", {})
		var entered: Array = movement.get("enteredStrategic", [])
		if not entered.has(unit_id):
			entered.append(unit_id)
		movement["enteredStrategic"] = entered
		next["groundMovement"] = movement
	return Result.success(next)


static func _apply_mode(unit: Dictionary, mode: String, orientation: String) -> void:
	unit.erase("strat")
	if mode == "reserve":
		unit["mode"] = orientation
		unit["reserve"] = true
		return
	unit["mode"] = mode
	unit.erase("reserve")


static func _trace_mobility(unit: Dictionary) -> String:
	return str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))


static func _mode_label(mode: String, orientation: String = "") -> String:
	match mode:
		"move":
			return "切换移动面（5.4）"
		"strat":
			return "进入战略模式（5.8）"
		"reserve":
			return "进入预备（移动面）" if orientation == "move" else "进入预备（战斗面）"
		_:
			return "切换战斗面（5.4）"


static func _complete_breakout(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束突破段")
	if str(state.get("movementSegment", "")) != "breakout":
		return Result.failure("movement_breakout_closed", "当前不是突破段")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "movement"
	# 8.1：记下移动段开始时的格，供“本阶段开始时就同堆”的突袭判定。
	var origins := {}
	for id: String in next.get("opening", {}).get("units", {}):
		var hex := str(next.opening.units[id].get("hex", ""))
		if hex != "":
			origins[id] = hex
	next["groundMovement"] = {"moved": [], "zocNegated": [], "origins": origins}
	return Result.success(next)


## OCS 4.8a：任一环节或阶段结束时，一格战斗单位不得超过 10 RE（增援阶段豁免，13.6）。
## 4.6：营 1/2 RE、连与补员 1/4 RE，所以 RE 必须按小数累加——9 RE + 两枚 0.5 RE 是 10 RE，不是 11。
static func overstacked(state: Dictionary, side: String) -> Dictionary:
	var totals := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or unit.get("deadPile") == true:
			continue
		if unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or hex.begins_with("off:"):
			continue
		totals[hex] = float(totals.get(hex, 0.0)) + stack_re(unit)
	var bad := {}
	for hex: String in totals:
		if float(totals[hex]) > STACK_LIMIT_RE + 0.0001:
			bad[hex] = float(totals[hex])
	return bad


## 4.6 的 RE 面额：营 1/2、连与补员 1/4；其余按算子印刷值。缺 `currentRe` 时退回印值。
static func stack_re(unit: Dictionary) -> float:
	var current: Variant = unit.get("currentRe")
	if current is int or current is float:
		return float(current)
	var printed: Variant = unit.get("printedRe")
	if printed is int or printed is float:
		return float(printed)
	return 1.0


## 移动阶段（含 09）收口前的统一判据：返回空串表示可以结束。
static func stack_error(state: Dictionary, side: String) -> String:
	var over := overstacked(state, side)
	return "" if over.is_empty() else _overstack_message(over)


## 4.8a：拥有者任选摧毁，直到该格回到 10 RE 以内。
static func _discard_overstack(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return _refuse("movement_overstack_unit", "请选择本方的单位")
	if unit.get("deadPile") == true:
		return _refuse("movement_overstack_unit", "该单位已经在死亡堆")
	var hex := str(unit.get("hex", ""))
	if not overstacked(state, actor).has(hex):
		return _refuse("movement_overstack", "该格没有超堆叠，不需要摧毁单位")
	var next: Dictionary = state.duplicate(true)
	var target: Dictionary = next.opening.units[unit_id]
	target["hex"] = ""
	target["deadPile"] = true
	target["outOfSupply"] = false
	target["currentRe"] = 0
	target["stepsLost"] = int(target.get("printedSteps", 1))
	OpeningAlerts.return_to_pool(next, target)
	return Result.success(next)


static func _overstack_message(over: Dictionary) -> String:
	var parts := []
	for hex: String in over:
		var total := float(over[hex])
		var text := "%d RE" % int(round(total)) if absf(total - round(total)) < 0.001 \
			else "%.1f RE" % total
		parts.append("%s %s" % [hex, text])
	return "超堆叠须先摧毁单位降到 %d RE（4.8a）：%s" % [STACK_LIMIT_RE, "、".join(parts)]


## 6.0：结束移动段进入轰炸准备。轰炸本身与战斗仍未迁移。
static func _complete_movement(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束移动段")
	if str(state.get("movementSegment", "")) != "movement":
		return Result.failure("movement_segment_closed", "当前不是普通移动段")
	var overweight := stack_error(state, actor)
	if overweight != "":
		return Result.failure("movement_overstack", overweight)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var progress: Dictionary = state.get("groundMovement", {})
	var network: RefCounted
	for id: String in progress.get("enteredStrategic", []):
		var unit: Dictionary = units.get(id, {})
		if not Modes.is_strategic(unit) or id in progress.get("moved", []):
			continue
		if network == null:
			network = CampaignSupply.network_for(state, data, actor)
		if not network.has_trace(str(unit.get("hex", "")), _trace_mobility(unit)):
			return Result.failure("movement_strategic_trace", "新切换战略模式的单位必须在有追溯补给的格结束移动")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "barrage"
	return Result.success(next)


## TS campaign-match：移动阶段只能在 barrage 子段结束（轰炸义务先清），
## 结束后按 playerPhases 推进到补给阶段；01 未迁移轰炸，barrage 无待办。
static func _complete_phase(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束移动阶段")
	if str(state.get("movementSegment", "")) != "barrage":
		return Result.failure("movement_barrage_open", "先结束普通移动段再关闭移动阶段")
	if state.get("barrage") != null or not FrontBarrage.active(state).is_empty():
		return Result.failure("front_barrage_pending", "先结束方面军炮兵标记及待决轰炸")
	var over := stack_error(state, actor)
	if over != "":
		return Result.failure("movement_overstack", over)
	var next: Dictionary = state.duplicate(true)
	# OCS 20.0d：阶段末同格有可吸收的拆分单位时挂起吸收窗口，并回后才允许关闭移动阶段。
	if CampaignBreakdown.open_window(next, actor):
		return Result.success(next)
	# TTW 1.5b：整段未移动的舟桥使修复进度 +1，四回合后于下个移动阶段启用。
	CampaignVolga.finish_repair_phase(next, actor, data)
	next.erase("movementSegment")
	next.erase("khersonFerryPhase")
	next.erase("supplyPhase")
	next.erase("breakdownAbsorb")
	# resetCampaignCombatLedgers：轰炸/攻击账本随阶段关闭。
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("overrunMarch")
	next.erase("barrageHistory")
	next.erase("volgaAdvance")
	next.cursor = PhaseOrder.advance_cursor(cursor, actor)
	return Result.success(next)


## TTW 1.2a / 2.5b：地面单位经离图框离开地图——从盘面移除并记入 `offMapExits`，
## 供 2.5b 的"从 C13.x–C19.x 离图 3 RE"计数；离图不是死亡，不置 deadPile、不扣步。
static func _exit_unit(state: Dictionary, side: String, unit_id: String, host: String) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty():
		return
	var re := stack_re(unit)
	# 2.5b 只算战斗单位的 RE（HQ 按印刷值算 1）：记账时把 combat / kind 一并落下，
	# 否则统计侧分不出 HQ、卡车与纯运输，非战斗单位也会凑满 3 RE。
	var exits: Array = state.get("offMapExits", [])
	exits.append({"side": side, "unitId": unit_id, "hex": host, "combat": bool(unit.get("combat", true)),
		"kind": str(unit.get("kind", "")), "turn": int(state.get("turn", 1)), "re": re,
		"divisionId": str(unit.get("divisionId", ""))})
	state["offMapExits"] = exits
	unit["hex"] = ""
	unit["offMap"] = true


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}


## 格号 `A20.25` 的行号是点后整数；离图框 `off:A20.25` 同法取宿主格行号。
static func _row_of(hex: String) -> int:
	var pieces := hex.split(".")
	return int(pieces[1]) if pieces.size() == 2 and pieces[1].is_valid_int() else 0


## TTW 3.3a-A：格边必须是铁路，且未标注非苏联轨距。
static func _soviet_rail_edge(graph: Dictionary, from: String, to: String) -> bool:
	var edge: Variant = TerrainCost.edge_between(graph, from, to)
	if edge == null or not (edge is Dictionary):
		return false
	if not (edge as Dictionary).has("rail"):
		return false
	var gauge := str((edge as Dictionary).get("gauge", ""))
	return gauge == "" or gauge == "soviet" or gauge == "rus" or gauge == "russian"

static func _has_duplicate(ids: Array) -> bool:
	var seen := {}
	for id: String in ids:
		if seen.has(id):
			return true
		seen[id] = true
	return false
