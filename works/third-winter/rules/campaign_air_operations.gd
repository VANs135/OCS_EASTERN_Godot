extends RefCounted

## OCS v4.3 ch.14 / TTW 1.3, 2.2c–2.2d, 3.2: 战役态空军任务适配。
## 08 的 `air_operations.gd` 已经是完整状态机；本文件只做状态形状适配，不复制规则：
## 战役 `opening.units/pieces/airBases/hexControl` + `supplyDumps` + `groundMovement`
## ↔ 08 的顶层 `units/pieces/airBases/railControl/dumps/moved`。
## 一次性任务状态（airMission/airHistory/dropPlan 等）直接落战役顶层专用字段，避免与地面战/炮击冲突。

const Result := preload("res://scripts/core/result.gd")
const AirOperations := preload("res://works/third-winter/rules/air_operations.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const AirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const PhaseOccupancy := preload("res://works/third-winter/rules/phase_occupancy.gd")
const AirInterception := preload("res://scripts/rules/series/air_interception.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const LAUNCH_TYPES := ["launch-air-mission"]
const RESPONSE_TYPES := ["respond-interception", "choose-air-aborts", "choose-air-combat-unit",
	"choose-flak-loss", "return-aircraft", "choose-airlift-landing", "choose-airlift-cargo",
	"choose-airdrop-cargo"]
const PLAN_TYPES := ["plan-air-drop", "delay-air-drop", "cancel-air-drop"]
const CAPACITY_TYPES := ["settle-airfield-capacity"]
## 战役层已有独立的轰炸/贴地射击状态机（CampaignCombat），这里只承接其余任务类型。
const OPS_MISSIONS := ["fighter-sweep", "trainbusting", "base-transfer", "transport", "air-drop"]
## OCS 2.3/14.2e：移动环节可做扫荡/转场/空运/空投；轰炸环节只做运输破坏（轰炸走 CampaignCombat）。
## 扫荡归哪个环节不写死在这里，由通规 §14.6 判据 `AirInterception.sweep_segment()` 给出。
const BARRAGE_MISSIONS := ["trainbusting"]


## 移动环节可起飞的非轰炸空军任务：除扫荡外固定在移动环节（OCS 14.2e），
## 扫荡只在系列判据 sweep_segment() 指定的环节放行。
static func movement_missions() -> Array:
	var missions := ["base-transfer", "transport", "air-drop"]
	if AirInterception.sweep_segment() == PhaseNames.MOVEMENT:
		missions.push_front("fighter-sweep")
	return missions


## 当前阶段/环节允许起飞的非轰炸空军任务；与 UI 预筛共用同一规则。
static func segment_missions(state: Dictionary) -> Array:
	var phase := str(state.get("cursor", {}).get("phase", ""))
	var segment := CampaignCombat.movement_segment(state)
	if phase == "movement":
		if segment == "movement":
			return movement_missions()
		if segment == "barrage":
			return BARRAGE_MISSIONS.duplicate()
		return []
	if phase in ["reaction", "exploitation"]:
		if segment == "movement":
			return movement_missions()
		if segment == "shooting":
			return BARRAGE_MISSIONS.duplicate()
	return []


static func handles(kind: String) -> bool:
	return LAUNCH_TYPES.has(kind) or RESPONSE_TYPES.has(kind) or PLAN_TYPES.has(kind) \
		or CAPACITY_TYPES.has(kind)


static func pending_actor(state: Dictionary, data: Dictionary = {}) -> String:
	var choice: Variant = state.get("airfieldCapacityChoice")
	if choice is Dictionary:
		return str((choice as Dictionary).get("side", ""))
	if not state.get("airMission") is Dictionary:
		return ""
	if data.is_empty():
		var step: Dictionary = (state.airMission as Dictionary).get("step", {})
		if str(step.get("kind", "")) == "return":
			var mission: Dictionary = state.airMission
			for id: Variant in mission.get("returning", []):
				var piece: Dictionary = _piece_by_id(state, str(id))
				if not piece.is_empty():
					return str(piece.get("side", ""))
			return str(mission.get("side", ""))
		return str(step.get("actor", ""))
	return AirOperations.pending_actor(_board(state, data))


static func board_view(state: Dictionary, data: Dictionary) -> Dictionary:
	return _board(state, data)


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var action_type := str(action.get("type", ""))
	var board := _board(state, data)
	var payload := action.duplicate(true)
	if LAUNCH_TYPES.has(action_type):
		var mission_kind := str(payload.get("mission", ""))
		if not OPS_MISSIONS.has(mission_kind):
			return Result.failure("air_mission_campaign_route",
				"轰炸与贴地射击走战役轰炸入口；此处只承接扫荡/运输破坏/转场/空运/空投")
		var checked := _launch_checks(state, data, actor, payload, mission_kind)
		if not checked.is_empty():
			return checked
		payload["type"] = "launch-air-mission"
	elif not handles(action_type):
		return Result.failure("air_action_unsupported", "未知空军动作")
	var outcome := AirOperations.apply(board, actor, payload, data)
	if not outcome.ok:
		return outcome
	var settled: Dictionary = outcome.value
	return Result.success(_sync_back(state, settled, data))


static func _launch_checks(state: Dictionary, data: Dictionary, actor: String, payload: Dictionary,
		mission_kind: String) -> Dictionary:
	if state.get("combat") != null or state.get("barrage") != null:
		return Result.failure("air_mission_phase", "先结算当前战斗或轰炸")
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if phase == "setup":
		return Result.failure("air_mission_phase", "初设阶段不能起飞空军任务")
	if phase not in ["movement", "reaction", "exploitation"]:
		return Result.failure("air_mission_phase", "当前阶段不能起飞空军任务")
	if not segment_missions(state).has(mission_kind):
		return Result.failure("air_mission_phase",
			"当前环节不能起飞该空军任务（扫荡/转场/空运/空投在移动环节，运输破坏在轰炸环节）")
	# 14.10b：战斗单位空投只能在移动阶段；补给空投没有阶段限制。
	if mission_kind == "air-drop" and phase != "movement" \
			and not (payload.get("cargoUnitIds", []) as Array).is_empty():
		return Result.failure("air_mission_phase", "战斗单位空投只能在移动阶段进行")
	if not CampaignCombat.air_barrage_available(state, data, actor):
		return Result.failure("air_mission_phase", "当前回合不能出动空军")
	var unit_ids: Array = payload.get("unitIds", [])
	var target: Variant = payload.get("target")
	var target_hex := ""
	if target is Dictionary and str((target as Dictionary).get("kind", "")) == "hex":
		target_hex = str((target as Dictionary).get("hex", ""))
	# 3.2c/3.2d + 2.2c：只对扫荡/运输破坏等任务格任务套任务范围与姿态限制；
	# 转场与空运/空投的目标格限制由各自规则（航程/离图盒）判定，混编禁令适用于所有任务。
	var restricted_hex := mission_kind in ["fighter-sweep", "trainbusting"]
	if restricted_hex:
		var error := _mission_rule_error(state, data, actor, target_hex, unit_ids, mission_kind)
		if error != "":
			return Result.failure(error, _mission_error_text(error))
	else:
		var mix := AirMission.mix_error(state, data, unit_ids)
		if mix != "":
			return Result.failure(mix, "不同空军集团军不能混编同一次任务")
	if actor == "axis":
		var box_error := _rumania_box_launch_error(state, data, actor, unit_ids)
		if box_error != "":
			return Result.failure(box_error, RumaniaAirBox.error_message(box_error))
	return {}


## 3.2c 任务格 15 格 + 3.2d 编组/姿态 + 2.2c 轴心 60 格；只针对扫荡与运输破坏。
## 战斗轰炸由 CampaignCombat 自己的 mission_error 走同一组辅助函数。
static func _mission_rule_error(state: Dictionary, data: Dictionary, actor: String, target: String,
		aircraft_ids: Array, mission_kind: String) -> String:
	if actor == "soviet":
		var range := AirMission.range_error(state, data, actor, target, aircraft_ids)
		if range != "":
			return range
		var mix := AirMission.mix_error(state, data, aircraft_ids)
		if mix != "":
			return mix
		if mission_kind == "fighter-sweep":
			var regroup := AirMission.regrouping_error(state, data, aircraft_ids)
			if regroup != "":
				return regroup
		return ""
	if actor == "axis":
		return AirMission.axis_range_error(state, data, target)
	return ""


static func _mission_error_text(code: String) -> String:
	match code:
		"air_mission_range":
			return "任务格距允许的方面军/空军集团军 HQ 超过 15 格"
		"air_mission_mix":
			return "不同空军集团军不能混编同一次任务"
		"air_mission_regrouping":
			return "Regrouping 方面军的飞机不得执行战斗机扫荡或 Barrage 表任务"
		"air_mission_luftflotte_range":
			return "任务格距 Luftflotte HQ 超过 60 格"
		"air_mission_hip_shoot":
			return "苏军不得贴地射击"
	return code


static func _rumania_box_launch_error(state: Dictionary, data: Dictionary, actor: String,
		aircraft_ids: Array) -> String:
	if not RumaniaAirBox.configured(data):
		return ""
	var pieces := {}
	for piece: Dictionary in (state.get("opening", {}).get("pieces", []) as Array):
		pieces[str(piece.get("id", ""))] = piece
	for id: Variant in aircraft_ids:
		var piece: Dictionary = pieces.get(str(id), {})
		if RumaniaAirBox.is_box(piece.get("location")):
			var error := RumaniaAirBox.capacity_error(state, actor)
			if error != "":
				return error
			break
	return ""


# ---------- 战役 ↔ 08 投影 ----------

static func _board(state: Dictionary, data: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var cursor: Dictionary = (state.get("cursor", {}) as Dictionary).duplicate(true)
	cursor["turn"] = int(state.get("turn", 1))
	var is_setup := str(cursor.get("phase", "")) == "setup"
	var board_opening: Dictionary = opening
	if is_setup:
		# 通规 14.10b：游戏开始前苏军即可制定空投计划；08 的 DropPlan 按 opening.seat 认席位。
		board_opening = opening.duplicate(true)
		board_opening["seat"] = "soviet"
	var progress: Dictionary = state.get("groundMovement", {}) if state.get("groundMovement") is Dictionary else {}
	var initial_plan: Variant = state.get("campaignDropPlan")
	if initial_plan == null and is_setup:
		initial_plan = opening.get("dropPlan")
	var board := {
		"_airData": data,
		"kind": "setup" if is_setup else "playing",
		"cursor": cursor,
		"turn": {"step": {"kind": "setup" if is_setup else "player-turn"},
			"weather": (state.get("weather", {}) as Dictionary).duplicate(true) if state.get("weather") is Dictionary else {}},
		"rng": state.get("rng", {}),
		"pieces": (opening.get("pieces", []) as Array).duplicate(true),
		"airBases": (opening.get("airBases", []) as Array).duplicate(true),
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"opening": board_opening,
		"dumps": _dumps_for_air(state),
		"moved": (progress.get("moved", []) as Array).duplicate(),
		"groundActivity": state.get("campaignGroundActivity", {}) if state.get("campaignGroundActivity") is Dictionary else {},
		"phaseOccupancy": state.get("campaignPhaseOccupancy"),
		"dropPlan": initial_plan,
		"dropTrace": state.get("campaignDropTrace"),
		"airHistory": (state.get("campaignAirHistory", []) as Array).duplicate(true),
		"barrageHistory": (state.get("barrageHistory", []) as Array).duplicate(true),
		"trainbusting": (state.get("trainbusting", []) as Array).duplicate(true) if state.get("trainbusting") is Array else [],
		"airMission": state.get("airMission"),
		"airfieldCapacityChoice": state.get("airfieldCapacityChoice"),
		"railControl": (opening.get("hexControl", {}) as Dictionary).duplicate(true),
		"hedgehogs": CampaignCapture._hedgehog_map(opening.get("hedgehogs", [])),
		"combat": state.get("combat"),
		"combatTargets": state.get("combatTargets", []),
		"captureHistory": (state.get("captureHistory", []) as Array).duplicate(true),
	}
	# 阶段起点占位：只在阶段内尚未发生动作时补拍，之后整个阶段固定。
	var stored: Variant = board.get("phaseOccupancy")
	if not (stored is Dictionary and PhaseOccupancy.in_phase(cursor, stored)):
		var dirty := not (board.moved as Array).is_empty() or board.get("airMission") is Dictionary \
			or board.get("combat") is Dictionary
		if not dirty:
			for report: Dictionary in (board.airHistory as Array):
				if PhaseOccupancy.in_phase(cursor, report):
					dirty = true
					break
		if not dirty:
			board["phaseOccupancy"] = _current_occupancy(board)
	return board


## 与 `PhaseOccupancy.current` 同形；战役 `opening.units` 允许没有 `hex` 的单位（盒/预备），
## 08 的 `ReinforcementBoard.occupancy` 直接下标访问，这里做空值保护。
static func _current_occupancy(board: Dictionary) -> Dictionary:
	var occupied := {"axis": {}, "soviet": {}}
	for unit_id: String in (board.get("units", {}) as Dictionary):
		var unit: Dictionary = (board.units as Dictionary)[unit_id]
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if occupied.has(side) and hex != "":
			occupied[side][hex] = true
	for base: Dictionary in (board.get("airBases", []) as Array):
		var side := str(base.get("side", ""))
		var hex := str(base.get("hex", ""))
		if occupied.has(side) and hex != "":
			occupied[side][hex] = true
	for piece: Dictionary in (board.get("pieces", []) as Array):
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "hex":
			continue
		var side := str(piece.get("side", ""))
		var hex := str((location as Dictionary).get("hex", ""))
		if occupied.has(side) and hex != "":
			occupied[side][hex] = true
	for dump_id: String in (board.get("dumps", {}) as Dictionary):
		var dump: Variant = (board.dumps as Dictionary)[dump_id]
		if not dump is Dictionary or str((dump as Dictionary).get("location", "")) != "on-map" \
				or int((dump as Dictionary).get("tokens", 0)) <= 0:
			continue
		var side := str((dump as Dictionary).get("side", ""))
		var hex := str((dump as Dictionary).get("hex", ""))
		if hex == "" and dump_id.begins_with("%s:hex:" % side):
			hex = dump_id.substr(("%s:hex:" % side).length())
		if occupied.has(side) and hex != "":
			occupied[side][hex] = true
	var cursor: Dictionary = board.get("cursor", {})
	return {
		"turn": int(cursor.get("turn", 0)),
		"phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", "")),
		"occupied": {
			"axis": (occupied.axis as Dictionary).keys(),
			"soviet": (occupied.soviet as Dictionary).keys(),
		},
	}


static func _sync_back(state: Dictionary, board: Dictionary, data: Dictionary) -> Dictionary:
	var next := state.duplicate(true)
	var opening: Dictionary = next.get("opening", {})
	opening["units"] = board.get("units", opening.get("units", {}))
	opening["pieces"] = board.get("pieces", opening.get("pieces", []))
	opening["airBases"] = board.get("airBases", opening.get("airBases", []))
	opening["hexControl"] = board.get("railControl", opening.get("hexControl", {}))
	opening["hedgehogs"] = CampaignCapture._hedgehog_array(board.get("hedgehogs", {}))
	var board_opening: Dictionary = board.get("opening", {}) if board.get("opening") is Dictionary else {}
	if board_opening.has("dropPlan"):
		opening["dropPlan"] = board_opening.get("dropPlan")
	next["opening"] = opening
	next["rng"] = board.get("rng", state.get("rng", {}))
	next["airMission"] = board.get("airMission")
	next["airfieldCapacityChoice"] = board.get("airfieldCapacityChoice")
	next["campaignAirHistory"] = board.get("airHistory", state.get("campaignAirHistory", []))
	next["campaignGroundActivity"] = board.get("groundActivity", state.get("campaignGroundActivity", {}))
	if board.get("phaseOccupancy") is Dictionary:
		next["campaignPhaseOccupancy"] = board.get("phaseOccupancy")
	if board_opening.has("dropPlan"):
		next["campaignDropPlan"] = board_opening.get("dropPlan")
	elif board.has("dropPlan"):
		next["campaignDropPlan"] = board.get("dropPlan")
	if board.has("dropTrace"):
		next["campaignDropTrace"] = board.get("dropTrace")
	next["trainbusting"] = board.get("trainbusting", state.get("trainbusting", []))
	next["barrageHistory"] = board.get("barrageHistory", state.get("barrageHistory", []))
	if board.has("captureHistory"):
		next["captureHistory"] = board.get("captureHistory")
	# 地面移动进度只回写 moved；保留 origins/activeTransport 等战役自有字段。
	var progress: Dictionary = (next.get("groundMovement", {}) as Dictionary).duplicate(true) \
		if next.get("groundMovement") is Dictionary else {"moved": [], "zocNegated": []}
	progress["moved"] = board.get("moved", [])
	next["groundMovement"] = progress
	_sync_dumps_and_unloaded(next, board.get("dumps", {}))
	# 空投落地触发敌方补给/基地夺取时，Capture 的挂起项改走战役 9.14c 队列。
	var capture: Variant = board.get("capture")
	if capture is Dictionary:
		var queue: Array = (next.get("capturePending", []) as Array).duplicate(true)
		var history: Array = (next.get("captureHistory", []) as Array)
		queue.append({
			"capture": capture,
			"historyIndex": history.size() - 1,
			"hex": str((capture as Dictionary).get("hex", "")),
			"owner": str((capture as Dictionary).get("owner", "")),
			"actor": str((capture as Dictionary).get("captor", "")),
			"route": [],
		})
		next["capturePending"] = queue
	return next


## 08 dumps 键 side:hex:<格> / side:air-box；战役 supplyDumps 为 side → 格/离图盒 → T。
## `unloaded` 元数据（12.2b 近期空运/空投补给不可被再装载）另存 campaignSupplyUnloaded 保温。
static func _dumps_for_air(state: Dictionary) -> Dictionary:
	var dumps := {}
	var supply: Dictionary = state.get("supplyDumps", {})
	var unloaded: Dictionary = state.get("campaignSupplyUnloaded", {}) \
		if state.get("campaignSupplyUnloaded") is Dictionary else {}
	for side: String in supply:
		var by_hex: Dictionary = supply[side]
		for hex: String in by_hex:
			var tokens := int(by_hex[hex])
			if tokens <= 0:
				continue
			var key := CampaignCapture.board_dump_key(side, hex)
			var dump := CampaignCapture.board_dump(side, hex, tokens)
			if unloaded.has(key):
				dump["unloaded"] = (unloaded[key] as Dictionary).duplicate(true)
			dumps[key] = dump
	return dumps


static func _sync_dumps_and_unloaded(state: Dictionary, raw: Dictionary) -> void:
	var unloaded := {}
	for key: String in raw:
		var dump: Variant = raw[key]
		if not dump is Dictionary:
			continue
		if dump.get("unloaded") is Dictionary:
			unloaded[key] = (dump.unloaded as Dictionary).duplicate(true)
	state["campaignSupplyUnloaded"] = unloaded
	CampaignCapture._sync_dumps(state, raw)


static func _piece_by_id(state: Dictionary, id: String) -> Dictionary:
	for piece: Dictionary in (state.get("opening", {}).get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			return piece
	return {}