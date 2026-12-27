extends RefCounted

## Crimea：把印刷初设与首个玩家的整备、增援窗口交给通规状态机。
const Opening := preload("res://works/crimea/runtime/opening.gd")
const Catalog := preload("res://works/crimea/data/catalog.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Setup := preload("res://scripts/rules/series/setup_placement.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")
const SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const Terrain := preload("res://works/crimea/rules/terrain.gd")
const Weather := preload("res://works/crimea/rules/weather.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const StandardProfiles := preload("res://scripts/rules/series/standard_profiles.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const Command := preload("res://works/crimea/rules/command.gd")
const Kerch := preload("res://works/crimea/rules/kerch.gd")
const Tables := preload("res://works/crimea/rules/reinforcement_tables.gd")
const Rebuild := preload("res://works/crimea/rules/rebuild.gd")
const Victory := preload("res://works/crimea/rules/victory.gd")
const Ports := preload("res://works/crimea/rules/ports.gd")
const SeaCap := preload("res://works/crimea/rules/sea_cap.gd")
const Naval := preload("res://works/crimea/rules/naval.gd")
const FourthUkrainian := preload("res://works/crimea/rules/fourth_ukrainian.gd")
const RailGauge := preload("res://works/crimea/rules/rail_gauge.gd")
const Regions := preload("res://works/crimea/rules/regions.gd")
const Supply := preload("res://works/crimea/rules/supply.gd")
const Restricted := preload("res://works/crimea/rules/restricted.gd")
const OdessaBox := preload("res://works/crimea/rules/odessa_box.gd")
const Convoy := preload("res://works/crimea/rules/convoy.gd")
const RandomEvents := preload("res://works/crimea/rules/random_events.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")
const AirRefitActions := preload("res://scripts/rules/series/actions/air_refit_actions.gd")
const Trainbusting := preload("res://scripts/rules/series/trainbusting.gd")
const InitiativeWindow := preload("res://scripts/rules/series/initiative_window.gd")
## 01 专规 3.6c 敖德萨撤运：Sea Cap 与港口容量直接复用通规 L1 规划器（19.0f / 19.0a）。
const NavalActions := preload("res://scripts/rules/series/actions/naval_actions.gd")
const NavalPorts := preload("res://scripts/rules/series/naval/ports.gd")
const Sealift := preload("res://scripts/rules/series/naval/sealift.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
## §3.1a：苏军铁路端头标记（06/07 初设 markers 同 ref；05 由 4th Ukr 到场/前推落子）。
const RAILHEAD_MARKER_REF := "Railhead"


static func open(scenario_id: String, seed: int, series_options: Dictionary = {},
		_optional_rules: Array = []) -> Dictionary:
	var opened := Opening.prepare(scenario_id, seed, series_options)
	if not opened.ok:
		return opened
	var config := JsonFile.read(Catalog.ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not config.ok:
		return Result.failure("crimea:runtime-scenario", "该剧本的回合入口尚未装配")
	var game: Dictionary = opened.value
	game["runtime"] = config.value.document
	var state: Dictionary = game.record.state
	state["firstChooser"] = game.runtime.firstChooser
	state["openingAirbases"] = {}
	state["dumps"] = {}
	state["openingSupply"] = {}
	state["openingSupplyRules"] = []
	state["hedgehogs"] = {}
	state["hedgehogLedger"] = {}
	for piece: Dictionary in state.markers:
		var ref := str(piece.ref)
		if ref.begins_with("Airbase Strength "):
			state.openingAirbases[piece.hex] = {"side": piece.side, "level": int(ref.get_slice(" ", 2))}
		elif ref.begins_with("Hedgehog "):
			var level := int(ref.get_slice(" ", 1))
			var hex := MapData.normalize_hex(str(piece.hex))
			if level > 0 and not hex.is_empty() \
					and MapData.hex_at(game.map, hex).get("on_map", false):
				_record_hedgehog(state, hex, level, str(piece.get("side", "neutral")))
	state["airBases"] = _opening_airbase_records(state)
	state["continuation"] = _continuation_initial(game)
	state["massiveAssault"] = {"turn": 0}
	state["seaborneAssault"] = _initial_seaborne_assault(_merged_scenario_meta(game))
	for row: Dictionary in game.scenario.setup.pools.get("supply", []):
		state.openingSupply[row.side] = int(state.openingSupply.get(row.side, 0)) + int(row.sp)
	_materialize_fixed_supply(state)
	_apply_setup_placement_overrides(state, game)
	_apply_setup_supply_overrides(state, game)
	for id: String in state.units:
		var piece: Dictionary = state.units[id]
		var normalized_unit := Counter.ground(piece, game.unitDefinitions[piece.unitId].profile)
		state.units[id] = _with_naval_fields(normalized_unit, game.unitDefinitions[piece.unitId].profile)
	## §13.3h：开局控制权按印刷初设的双方地面战斗单位前沿推导（可被 runtime 显式控制覆盖）。
	## 记账格＝可卸车聚落格 + 全套港口格 + 空军基地格 + 开局环形工事格 + 剧本 VP 来源格（海防工事）；终局 VP 台账要查。
	state["control"] = HexControl.seed(game.map, _controlling_units(state.units),
		_tracked_control_hexes(game, state), _initial_control(game))
	var breakdown := _initial_breakdown(game)
	state["breakdownPool"] = breakdown.pool
	state["breakdownTemplates"] = breakdown.templates
	state["breakdownSerial"] = {}
	var meta: Dictionary = game.scenario.setup.get("meta", {}) if game.scenario.setup.get("meta") is Dictionary else {}
	state["sovietInterdictionHex"] = _first_hex_in_text(str(meta.get("soviet_interdiction_hex", "")))
	state["axisSeaCapHalving"] = not str(meta.get("soviet_interdiction_hex", "")).is_empty()
	state["ports"] = Ports.initial_ports(state.control, str(state.get("date", "")), meta)
	state["beachhead"] = _initial_beachhead(meta)
	state["seaCap"] = _sea_cap_values(state, game)
	_init_off_map_boxes(state, game)
	state["railCap"] = _rail_cap_values(state, game)
	state["railCapRemaining"] = (state["railCap"] as Dictionary).duplicate(true)
	state["randomEvents"] = {"log": [], "last": {}, "counters": {}}
	state["eventTimers"] = []
	state["eventTurnMods"] = {"turn": int(state.get("turn", 1))}
	state["eventMarkers"] = []
	state["reserveMarkers"] = _initial_reserve_markers(game)
	var railhead: Variant = meta.get("railhead", null)
	if railhead is Dictionary:
		state["railhead"] = {"hex": MapData.normalize_hex(str((railhead as Dictionary).get("at", ""))),
			"side": str((railhead as Dictionary).get("side", ""))}
	## §3.1a / 06、07 初设：苏军铁路端头（Railhead）；05 随 4th Ukr 到场与前推更新。
	state["railheads"] = RailGauge.normalize_heads(meta.get("railheads", meta.get("soviet_railheads", [])))
	state["kerchLedger"] = Kerch.empty_ledger(int(state.get("turn", 1)))
	state["convoyLedger"] = {"turn": int(state.get("turn", 1)), "usage": {}}
	state["optionalReinforcementSets"] = int(state.get("optionalReinforcementSets", 0))
	state["optionalChosen"] = {"axis": [], "soviet": []}
	state["optionalSerial"] = int(state.get("optionalSerial", 0))
	state["arrivalLog"] = {}
	state["arrivalSerial"] = int(state.get("arrivalSerial", 0))
	state["fourthUkrainian"] = _fourth_ukrainian_initial()
	state["restricted"] = _restricted_initial()
	_init_reinforcement_tables(state, game)
	## 01 专规：开局初设落盘后立刻按账本判一遍（已在轴心 ZOC 内的苏军单位、带预备标记的单位即激活）。
	_restricted_refresh(state, game)
	if OdessaBox.has_box(game.scenario):
		state["odessaBox"] = _odessa_initial()
		_odessa_refresh(state, game)
	return Result.success(game)


static func standard_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if str(state.get("outcome", "")) != "":
		return {}
	var ctx := _standard_context(state, side, game)
	return StandardPhaseActions.options(ctx.state, side, ctx)


## 所有对局动作的统一外层：执行成功后回收阵亡清单中的 Alert 单位回场外池（2.4b），
## 并按 01 专规刷新受限单位账本（ZOC/受击/预备/重建/激活回合/22 Inf Div 受击释放）。
static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var result := _apply_action(state, side, action, game)
	if result.ok:
		if str(state.get("kind", "")) == "playing":
			_recycle_destroyed_alerts(state)
		_restricted_refresh(state, game)
		_odessa_refresh(state, game)
	return result


static func _apply_action(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if action.type == "continuation-agree":
		return _set_continuation_agreement(state, action, game)
	if action.type == "announce-continuation":
		return _announce_continuation(state, side, game)
	if action.type == "choose-partisan-airbase":
		return _choose_partisan_airbase(state, action, game)
	if action.type == "event-axis-reserve":
		return _apply_event_axis_reserve(state, action, game)
	if action.type == "event-return-reserve":
		return _apply_event_return_reserve(state, action, game)
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if str(state.get("outcome", "")) != "":
		return Result.failure("crimea:finished", "对局已结束")
	if str(state.kind) == "setup":
		return _setup(state, side, action, game)
	if str(state.kind) == "opening-first":
		if action.type == "choose-opening-first":
			var chosen := Turn.choose_opening_first(state, side, str(action.get("choice", "")))
			if chosen.ok:
				var chosen_state: Dictionary = chosen.value
				chosen_state["control"] = HexControl.seed(game.map, _controlling_units(chosen_state.units),
					_tracked_control_hexes(game, chosen_state), _initial_control(game))
				_sync_ports(chosen_state, game)
				chosen_state["seaCap"] = _sea_cap_values(chosen_state, game)
				## 05 专规：轴心进入乌克兰格的待触发激活，在下一个苏军玩家回合开始时落地。
				var fu_started := _fourth_ukrainian_begin_turn(chosen_state, game)
				if not fu_started.ok:
					return fu_started
			return chosen
		return Result.failure("crimea:command", "当前窗口不能执行该命令")
	if str(state.kind) != "playing":
		return Result.failure("crimea:command", "当前窗口不能执行该命令")
	StandardPhaseState.sync_cursor(state)
	var phase: String = state.cursor.phase
	if _simulcast_active(state) and _simulcast_forbidden(action):
		return Result.failure("crimea:simulcast", "Simulcast 回合禁止攻击性行动（OCS 2.4）")
	if action.type == "place-continuation-force":
		return _place_continuation_force(state, side, action, game)
	if action.type == "declare-massive-assault":
		return _declare_massive_assault(state, side, game)
	if action.type == "complete-phase":
		var due := StandardPhaseActions.begin_breakdown_phase_end(state, side, _standard_context(state, side, game))
		if not due.is_empty():
			return Result.failure("crimea:breakdown-absorb", "20.0d：阶段结束前须先吸收同格拆分单位")
	if action.type == "advance-railhead":
		return _advance_railhead(state, side, game)
	if action.type == "ferry-move":
		var ferry_refusal := _restricted_move_refusal(state, game, str(action.get("unitId", "")))
		if not ferry_refusal.is_empty():
			return ferry_refusal
		return _ferry_move(state, side, action, game)
	if action.type == "odessa-sealift":
		return _odessa_sealift(state, side, action, game)
	if action.type == "convoy-sail":
		var convoy_refusal := _restricted_move_refusal(state, game, str(action.get("unitId", "")))
		if not convoy_refusal.is_empty():
			return convoy_refusal
		return _convoy_sail(state, side, action, game)
	if phase == Phase.SUPPLY:
		return _apply_supply(state, side, action, game)
	if action.type == "choose-optional-reinforcement":
		return _choose_optional_reinforcement(state, side, action, game)
	if action.type == "roll-supply":
		return _roll_supply(state, side, action, game)
	if action.type == "roll-replacements":
		return _roll_replacements(state, side, action, game)
	if action.type == "resolve-arrivals":
		return _resolve_arrivals(state, side, action, game)
	if action.type == "roll-fourth-ukrainian-arrival":
		return _roll_fourth_ukrainian_arrival(state, side, game)
	if action.type == "roll-fourth-ukrainian-activation":
		return _roll_fourth_ukrainian_activation(state, side, action, game)
	if action.type == "roll-restricted-activation":
		return _roll_restricted_activation(state, side, game)
	if action.type == "roll-restricted-release":
		return _roll_restricted_release(state, side, game)
	if action.type == "rebuild-dead-unit":
		return _rebuild_dead_unit(state, side, action, game)
	if action.type == "recover-air-unit":
		return _recover_air_unit(state, side, action, game)
	if action.type == "rebuild-air-unit":
		return _rebuild_air_unit(state, side, action, game)
	if action.type == "place-alert-unit":
		return _place_alert_unit(state, side, action, game)
	if action.type == "move-ground":
		var move_refusal := _restricted_move_refusal(state, game, str(action.get("unitId", "")))
		if not move_refusal.is_empty():
			return move_refusal
		var planned := GroundMove.plan_move(state, side, str(action.get("unitId", "")),
			MapData.normalize_hex(str(action.get("target", ""))), _board(game, state), phase,
			_standard_context(state, side, game))
		if not planned.ok:
			return planned
		var move_path: Variant = planned.value.get("path", []) if planned.value is Dictionary else []
		ActionSupport.apply_patch_to_work(state, planned.value.patch)
		var mover: Variant = (state.get("units", {}) as Dictionary).get(str(action.get("unitId", "")), {})
		_check_beachhead_capture(state, move_path if move_path is Array else [], mover if mover is Dictionary else {})
		## 「even for a moment as an enemy stack moves past」：轴心战斗单位途经格的相邻苏军单位即激活。
		_restricted_watch_move(state, game, str(action.get("unitId", "")),
			move_path if move_path is Array else [])
		## 05 专规：轴心地面单位进入任一乌克兰格（§1.1a）→ 下一个苏军玩家回合 4 Ukr 转进攻姿态。
		var entered: Array = (move_path if move_path is Array else []).slice(1)
		_note_ukraine_incursion(state, game, [str(action.get("unitId", ""))], entered)
		return Result.success(state)
	if action.type == "rail-transport":
		var rail_refusal := _restricted_move_refusal(state, game, str(action.get("unitId", "")))
		if not rail_refusal.is_empty():
			return rail_refusal
		var rail_dest := str(action.get("target", action.get("dest", action.get("hex", ""))))
		var rail_planned := RailActions.plan_transport(_standard_context(state, side, game),
			str(action.get("unitId", "")), rail_dest)
		if not rail_planned.ok:
			return rail_planned
		ActionSupport.apply_patch_to_work(state, rail_planned.value.patch)
		var rail_path_raw: Variant = rail_planned.value.get("path", [])
		var rail_path: Array = rail_path_raw if rail_path_raw is Array else []
		var rail_mover: Variant = (state.get("units", {}) as Dictionary).get(str(action.get("unitId", "")), {})
		if rail_mover is Dictionary:
			for raw_hex: Variant in rail_path:
				_claim_detrainable(state, game, rail_mover, str(raw_hex))
			_check_beachhead_capture(state, rail_path, rail_mover)
			if bool((rail_mover as Dictionary).get("attackCapable", false)) and state.get("airBases") is Array:
				var rail_bases: Array = (state.airBases as Array).duplicate(true)
				var rail_base_changed := false
				for raw_base: Variant in rail_bases:
					if raw_base is Dictionary and rail_path.slice(1).has(
							MapData.normalize_hex(str((raw_base as Dictionary).get("hex", "")))) \
							and str((raw_base as Dictionary).get("side", "")) != side:
						(raw_base as Dictionary)["side"] = side
						rail_base_changed = true
				if rail_base_changed:
					state["airBases"] = rail_bases
		_sync_ports(state, game)
		_restricted_watch_move(state, game, str(action.get("unitId", "")), rail_path)
		## 05 专规：轴心地面单位乘铁路进入任一乌克兰格同样触发 4 Ukr 激活。
		_note_ukraine_incursion(state, game, [str(action.get("unitId", ""))], rail_path.slice(1))
		return Result.success(state)
	if action.type == "place-beachhead" or action.type == "remove-beachhead" or action.type == "relocate-beachhead":
		return _apply_beachhead(state, side, action, game)
	if action.type == "naval-move":
		var naval_refusal := _naval_move_refusal(state, side, action, game)
		if naval_refusal != "":
			return Result.failure("crimea:naval-move", naval_refusal)
	if action.type == "port-work":
		var port_hex := MapData.normalize_hex(str(action.get("hex", action.get("target", ""))))
		var operation := str(action.get("operation", ""))
		if operation == "reduce":
			var reduce_refusal := Ports.reduce_refusal({})
			return Result.failure("crimea:port-reduction", str(reduce_refusal.get("message", "禁止自愿降低港口容量")))
		if operation == "repair":
			var repair_refusal: Variant = Ports.repair_refusal({
				"era": Ports.era_of(str(state.get("date", ""))), "hex": port_hex,
			})
			if repair_refusal is Dictionary:
				return Result.failure("crimea:sevastopol-repair",
					str((repair_refusal as Dictionary).get("message", "该港不可修理")))
	if action.type == "port-capture":
		var captured := StandardPhaseActions.apply(state, side, action, _standard_context(state, side, game))
		if captured.ok:
			var capture_hex := MapData.normalize_hex(str(action.get("hex", action.get("target", ""))))
			var new_control := str(action.get("control", action.get("side", side)))
			if capture_hex != "" and new_control != "":
				var control_now: Variant = state.get("control", {})
				if not control_now is Dictionary:
					control_now = {}
				(control_now as Dictionary)[capture_hex] = new_control
				state["control"] = control_now
				_sync_ports(state, game)
				_check_beachhead_capture(state)
		return captured
	if StandardPhaseActions.handles(str(action.type)):
		if action.type in ["naval-sealift", "landing-craft-load", "naval-amphibious", "naval-beach-assault"]:
			var amphibious_refusal := _amphibious_refusal(state, side, action)
			if not amphibious_refusal.is_empty():
				return amphibious_refusal
			var sealift_refusal := _restricted_sealift_refusal(state, game, action)
			if not sealift_refusal.is_empty():
				return sealift_refusal
		var handled := StandardPhaseActions.apply(state, side, action, _standard_context(state, side, game))
		if handled.ok:
			_check_beachhead_capture(state)
			if str(action.type) == "air-mission" and str(action.get("kind", "")) == "interdiction":
				state["seaCap"] = _sea_cap_values(state, game)
			## 05 专规：轴心地面单位攻击（含突袭）任一乌克兰格 → 下一个苏军玩家回合 4 Ukr 转进攻姿态。
			if side == "axis" and str(action.type) in ["combat-roll", "overrun-roll"]:
				_note_ukraine_combat_attack(state, game, action)
		return handled
	if action.type == "complete-phase":
		if phase == Phase.MOVEMENT:
			var finished := Movement.finish(state, side)
			if not finished.ok:
				return finished
			_restricted_after_movement(state, side, game)
			if state.cursor.phase == Phase.SUPPLY:
				return SupplyPhase.open(state, side, _supply_options(state, side, game))
			return Result.success(state)
		return _complete_phase(state, side, game)
	return Result.failure("crimea:command", "当前窗口不能执行该命令")


static func plan_movement(state: Dictionary, side: String, id: String, game: Dictionary) -> Dictionary:
	var refusal := _restricted_move_refusal(state, game, id)
	if not refusal.is_empty():
		return refusal
	return Movement.plan(state, side, id, _board(game, state))


static func _on_turn_end(state: Dictionary, game: Dictionary) -> Dictionary:
	var total := _scenario_total_turns(state, game)
	var turn := int(state.get("turn", 1))
	var previous_first := str((state.get("cursor", {}) as Dictionary).get("first", ""))
	var capture_rule := _capture_victory_rule(game)
	if not capture_rule.is_empty():
		var ended_turn := mini(turn - 1, total)
		var shift := int(capture_rule.get("shiftPerSet", 1))
		var sets := _optional_reinforcement_sets(state, capture_rule)
		var deadline := maxi(1, total - sets * shift)
		if _capture_victory_achieved(state, capture_rule):
			return _finish_capture_victory(state, ended_turn, capture_rule)
		if ended_turn >= deadline:
			state["turn"] = total
			return _finish(state, str(capture_rule.get("defender", "soviet")), "victory",
				"第 %d 回合结束时仍未占领全部目标城市格" % ended_turn)
	if turn > total:
		state["turn"] = total
		return _settle_terminal(state, game)
	var dates: Array = _scenario_turn_dates(state, game)
	if turn - 1 < 0 or turn - 1 >= dates.size():
		return Result.failure("crimea:turn-date", "缺少第 %d 回合的剧本日期" % turn)
	var date := str(dates[turn - 1])
	var ground_die := Rng.roll_die(state.rng)
	if not ground_die.ok:
		return ground_die
	var flight_die := Rng.roll_die(ground_die.value.rng)
	if not flight_die.ok:
		return flight_die
	var rolled := Weather.weather_for_turn(date, {}, int(ground_die.value.value), int(flight_die.value.value))
	if not rolled.ok:
		return rolled
	var ice := Weather.advance_ice(state.get("ice", {}), turn, rolled.value)
	if not ice.ok:
		return ice
	state.rng = flight_die.value.rng
	state["date"] = date
	state["weather"] = rolled.value
	state["ice"] = ice.value
	state["kerchLedger"] = Kerch.empty_ledger(turn)
	## 01 专规：换回合先撤掉上回合激活骰的半 MA，并按印刷日程推进（22 Inf Div 22 Oct 无条件释放）。
	_restricted_turn_start(state, game)
	## 01 专规 3.6c：敖德萨盒新回合起算（10-26 撤运起点、第 4 苏军回合后清盒、盒清空下回合转轴心、预备标志解锁）。
	_odessa_turn_start(state, game)
	## 05 专规：第 4 乌克兰方面军的到达/到场后两回合/姿态按印刷日程在新回合开始推进。
	_fourth_ukrainian_turn_start(state, game)
	## OCS 1.11：除迷你剧本外，每回合天气后、先手掷骰前结算随机事件；事件先清过期计时器。
	_reset_event_turn(state, turn)
	var event_result := _roll_random_event(state, game, turn, previous_first)
	if not event_result.ok:
		return event_result
	## §13.3b：铁路运力每回合回满（按 01/02 克里米亚/塔曼分区，含随机事件折减）。
	_reset_rail_cap(state, game)
	## §2.3：新回合开始前双方掷先手，胜方在共享「先手选择」窗口里选先后（剧本可固定先手）。
	## 续玩/02 剧本 Massive Assault：宣布回合的下一回合苏军仍拥有先手（double-move）。
	var policy: Dictionary = InitiativeWindow.policy_of(game.runtime).duplicate(true)
	var massive_turn := _massive_assault_turn(state)
	if massive_turn > 0 and turn == massive_turn + 1:
		var auto_first: Variant = policy.get("autoFirst", {})
		if not auto_first is Dictionary:
			auto_first = {}
		(auto_first as Dictionary)[str(turn)] = "soviet"
		policy["autoFirst"] = auto_first
	## Event 26 Inertia：上一回合先手本回合自动获先手（Massive Assault 的剧本专规优先）。
	var event_first := str((state.get("eventTurnMods", {}) as Dictionary).get("forcedFirst", ""))
	if event_first != "":
		var event_auto: Variant = policy.get("autoFirst", {})
		if not event_auto is Dictionary:
			event_auto = {}
		if not (event_auto as Dictionary).has(str(turn)):
			(event_auto as Dictionary)[str(turn)] = event_first
		policy["autoFirst"] = event_auto
	var window := InitiativeWindow.open(state, turn, policy)
	if not window.ok:
		return window
	return Result.success(null)


## 剧本终局：配置了 captureVictory 的剧本按目标城市格占领时点分档；声明了结构化胜负条件的
## 剧本（`objectives.terminal.bands[].conditions`）按剧本数据判定；其余按刻赤半岛补给追溯。
static func _settle_terminal(state: Dictionary, game: Dictionary) -> Dictionary:
	var capture_rule := _capture_victory_rule(game)
	if not capture_rule.is_empty():
		if _capture_victory_achieved(state, capture_rule):
			return _finish_capture_victory(state, int(state.get("turn", 10)), capture_rule)
		return _finish(state, str(capture_rule.get("defender", "soviet")), "victory",
			"终局时仍未占领全部目标城市格")
	var banded := Victory.evaluate(state, game, _victory_context(state, game))
	if not banded.is_empty():
		return _finish(state, str(banded.winner), str(banded.level), str(banded.reason))
	var kerch := MapData.normalize_hex("F45.10")
	var peninsula: Array = []
	for raw_id: Variant in state.units:
		var piece: Variant = state.units[raw_id]
		if not piece is Dictionary or str((piece as Dictionary).get("side", "")) != "soviet":
			continue
		var unit: Dictionary = piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex.is_empty():
			continue
		var cell := MapData.hex_at(game.map, hex)
		if not cell.get("on_map", false) or int(cell.get("col", 0)) <= 34 \
				or int(cell.get("print_row", 0)) > 15:
			continue
		peninsula.append({"id": str(raw_id), "hex": hex})
	if peninsula.is_empty():
		return _finish(state, "axis", "decisive", "克里米亚 34.xx 以东的刻赤半岛上已无苏军单位")
	var network: Variant = null
	for row: Dictionary in peninsula:
		var hex := str(row.hex)
		if hex == kerch:
			continue
		if network == null:
			network = _supply_network(state, "soviet", game, [kerch])
		if network.can_use_dump(hex, kerch, "wheel", str(row.id)):
			return _finish(state, "soviet", "victory", "半岛上仍有苏军能向刻赤追溯补给")
	return _finish(state, "axis", "substantial", "除 F45.10 内单位外，半岛上无苏军能向刻赤追溯补给")


## 剧本数据的结构化胜负条件需要盘面事实：是否在图、格距、本方补给追溯网络。
static func _victory_context(state: Dictionary, game: Dictionary) -> Dictionary:
	return {
		"on_map": func(hex: String) -> bool:
			return bool(MapData.hex_at(game.map, hex).get("on_map", false)),
		"distance": func(a: String, b: String) -> int: return _hex_distance(game.map, a, b),
		"network_for": func(side: String) -> RefCounted:
			return _supply_network(state, side, game, []),
	}


## 剧本层配置：目标城市格占领分档（不写死剧本号，由 runtime.json 的 captureVictory 提供）。
static func _capture_victory_rule(game: Dictionary) -> Dictionary:
	var runtime: Variant = game.get("runtime", {})
	if not runtime is Dictionary:
		return {}
	var raw: Variant = (runtime as Dictionary).get("captureVictory", {})
	return raw if raw is Dictionary else {}


static func _capture_victory_achieved(state: Dictionary, rule: Dictionary) -> bool:
	var raw_cities: Variant = rule.get("cities", [])
	if not raw_cities is Array or (raw_cities as Array).is_empty():
		return false
	var control: Variant = state.get("control", {})
	if not control is Dictionary:
		return false
	var attacker := str(rule.get("attacker", "axis"))
	for raw_hex: Variant in (raw_cities as Array):
		var hex := MapData.normalize_hex(str(raw_hex))
		if hex.is_empty() or str((control as Dictionary).get(hex, "")) != attacker:
			return false
	return true


## 每选一套可选增援，攻方须提前一回合达成胜利档位（双方各最多两套）。
static func _optional_reinforcement_sets(state: Dictionary, rule: Dictionary) -> int:
	return clampi(int(state.get("optionalReinforcementSets", 0)), 0,
		maxi(0, int(rule.get("maxSets", 4))))


## 按配置档位按占领时点分档；每选一套可选增援，全部档位提前 shiftPerSet 回合。
static func _finish_capture_victory(state: Dictionary, captured_turn: int, rule: Dictionary) -> Dictionary:
	var sets := _optional_reinforcement_sets(state, rule)
	var shift := int(rule.get("shiftPerSet", 1))
	var level := "draw"
	if captured_turn <= int(rule.get("decisiveByTurn", 6)) - sets * shift:
		level = "decisive"
	elif captured_turn <= int(rule.get("marginalByTurn", 8)) - sets * shift:
		level = "marginal"
	var detail := "第 %d 回合占领全部目标城市格" % captured_turn
	if sets > 0:
		detail += "（可选增援 %d 套，胜利档位提前 %d 回合）" % [sets, sets * shift]
	if level == "draw":
		return _finish(state, "draw", "draw", detail)
	return _finish(state, str(rule.get("attacker", "axis")), level, detail)


static func _finish(state: Dictionary, winner: String, level: String, reason: String) -> Dictionary:
	state["outcome"] = winner
	state["victory"] = {"winner": winner, "level": level, "reason": reason}
	return Result.success(null)


## §13.3c：城市等级格与 F7.34 可按 §1.7 作为铁路装卸节点。
static func _detrainable_hex(map: Dictionary, hex: String) -> bool:
	var key := MapData.normalize_hex(hex)
	var cell := MapData.hex_at(map, key)
	if not cell.get("on_map", false):
		return false
	return str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"] \
		or Terrain.kherson_detrainable(key)


static func _detrainable_hexes(map: Dictionary) -> Array:
	var out: Array = []
	for raw_hex: Variant in map.hexes:
		var hex := str(raw_hex)
		if _detrainable_hex(map, hex):
			out.append(hex)
	out.sort()
	return out


## §13.3h：控制权随地面战斗单位（§3.2，含 HQ 与炮兵）易手；补给/渡运/铁路节点判定只看控制格。
static func _controlling_units(units: Dictionary) -> Dictionary:
	var out := {}
	for raw_id: Variant in units:
		var piece: Variant = units[raw_id]
		if piece is Dictionary and bool((piece as Dictionary).get("combat", false)) \
				and str((piece as Dictionary).get("hex", "")) != "":
			out[str(raw_id)] = piece
	return out


## 剧本 runtime 可选的显式开局控制（axis / soviet 格号数组），优先于单位距离推导。
static func _initial_control(game: Dictionary) -> Dictionary:
	var explicit := {}
	var raw: Variant = game.runtime.get("initialControl", {})
	if not raw is Dictionary:
		return explicit
	for side: String in ["axis", "soviet"]:
		var rows: Variant = (raw as Dictionary).get(side, [])
		if not rows is Array:
			continue
		for raw_hex: Variant in (rows as Array):
			var hex := MapData.normalize_hex(str(raw_hex))
			if hex != "":
				explicit[hex] = side
	return explicit


## §13.3h：本剧本记账控制权的格——可卸车聚落格、全套港口格、空军基地格、开局在场环形工事格、剧本 VP 来源格。
## 开局推导（open）、普通移动易手（board.settlement）与进入换手（_claim_detrainable）共用这一份判据。
static func _tracked_control_hexes(game: Dictionary, state: Dictionary) -> Array:
	var tracked: Array = []
	for raw_hex: Variant in _detrainable_hexes(game.map):
		if not tracked.has(str(raw_hex)):
			tracked.append(str(raw_hex))
	for raw_port: Variant in Ports.port_hexes():
		var port_hex := MapData.normalize_hex(str(raw_port))
		if port_hex != "" and not tracked.has(port_hex):
			tracked.append(port_hex)
	for vp_hex: Variant in Victory.vp_hexes(game, state):
		if not tracked.has(str(vp_hex)):
			tracked.append(str(vp_hex))
	var opening_bases: Variant = state.get("openingAirbases", {})
	if opening_bases is Dictionary:
		for raw_hex: Variant in (opening_bases as Dictionary):
			var base_hex := MapData.normalize_hex(str(raw_hex))
			if base_hex != "" and not tracked.has(base_hex):
				tracked.append(base_hex)
	var hedgehogs: Variant = state.get("hedgehogs", {})
	if hedgehogs is Dictionary:
		for raw_hex: Variant in (hedgehogs as Dictionary):
			var hedge_hex := MapData.normalize_hex(str(raw_hex))
			if hedge_hex != "" and not tracked.has(hedge_hex):
				tracked.append(hedge_hex)
	return tracked


static func _claim_detrainable(state: Dictionary, game: Dictionary, unit: Dictionary, hex: String) -> void:
	if not bool(unit.get("combat", false)):
		return
	var side := str(unit.get("side", ""))
	if side not in ["axis", "soviet"]:
		return
	## §3.5b：滩头格被敌方地面战斗单位进入即被占，须由苏军选择移位或移除（与追踪格控制权分开）。
	var key := MapData.normalize_hex(hex)
	_check_beachhead_capture(state, [key], unit)
	var control: Variant = state.get("control", {})
	if not control is Dictionary:
		control = {}
	## §13.3h：敌方战斗单位进入某格即易手——记账格与开局 seed / 普通移动 settlement 同源。
	if not _tracked_control_hexes(game, state).has(key) and not (control as Dictionary).has(key):
		return
	if str((control as Dictionary).get(key, "")) != side:
		(control as Dictionary)[key] = side
	state["control"] = control


static func _in_ground_bounds(game: Dictionary, cell: Dictionary) -> bool:
	if not cell.get("on_map", false) or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	var raw_bounds: Variant = game.runtime.get("groundBounds", {})
	var bounds: Dictionary = raw_bounds if raw_bounds is Dictionary else {}
	var col := int(cell.get("col", 0))
	var row := int(cell.get("print_row", 0))
	if col < int(bounds.get("minCol", 0)) or col > int(bounds.get("maxCol", 999)):
		return false
	if row < int(bounds.get("minRow", 0)) or row > int(bounds.get("maxRow", 999)):
		return false
	return true


## 盘面契约：`settlement` 是 L1 普通移动（ground_move_actions）判断换手的回调；
## §13.3h 记账格（_tracked_control_hexes）与开局 seed / _claim_detrainable 同源，不限于可卸车聚落格。
static func _board(game: Dictionary, state: Dictionary = {}) -> Dictionary:
	var tracked := _tracked_control_hexes(game, state)
	return {"neighbors": game.map.neighbors,
		"inPlay": func(hex: String) -> bool:
			return _in_ground_bounds(game, MapData.hex_at(game.map, hex)),
		"settlement": func(hex: String) -> bool:
			return tracked.has(MapData.normalize_hex(hex)),
		"cost": func(_state: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
			var base: Variant = Terrain.dry_movement_cost(game.map, from, to, unit.mobility)
			if (base is int or base is float) \
					and Trainbusting.in_zone(_trainbusting_markers(state), str(unit.get("side", "")),
						to, game.map.neighbors, str(unit.get("mobility", "leg"))):
				return float(base) + 1.0
			return base}


static func _setup(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	match str(action.type):
		"base-opening-aircraft":
			var id := str(action.get("unitId", ""))
			var piece: Dictionary = state.pendingPlacements.get(id, {})
			if piece.get("group") != "air" or piece.get("location", {}).get("kind") != "airbase-choice":
				return Result.failure("setup:aircraft", "请选择本方待部署的飞机")
			var target := MapData.normalize_hex(str(action.get("hex", "")))
			var based := Setup.base_aircraft(side, piece, state.openingAirbases, state.aircraft, target)
			if not based.ok:
				return based
			state.pendingPlacements.erase(id)
			state.aircraft[id] = based.value
			return Result.success(state)
		"place-opening-supply":
			return _place_supply(state, side, action, game)
		"place-opening-unit":
			return _place_pending_unit(state, side, action, game)
		"confirm-setup":
			var pending: Dictionary = state.pendingPlacements
			var missing := int(state.openingSupply.get(side, 0)) > 0 or pending.values().any(
				func(piece: Dictionary) -> bool: return piece.side == side)
			return Turn.confirm_setup(state, side, missing)
	return Result.failure("crimea:setup-action", "当前初设不支持该操作")


## 剧本初设的自由落位：`location.kind == "within"`（在锚点 N 格内选格）与 `"choice"`（任意格，如 In any hex）。
static func _place_pending_unit(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var id := str(action.get("unitId", ""))
	var piece: Dictionary = state.pendingPlacements.get(id, {})
	if piece.is_empty() or str(piece.get("side", "")) != side or str(piece.get("group", "")) != "units":
		return Result.failure("setup:unit", "请选择本方待布设的地面单位")
	var location: Variant = piece.get("location", {})
	var loc: Dictionary = location if location is Dictionary else {}
	var kind := str(loc.get("kind", ""))
	if kind != "within" and kind != "choice":
		return Result.failure("setup:unit-placement", "该单位不是自由或范围布设单位")
	var anchor := MapData.normalize_hex(str(loc.get("anchor", "")))
	var radius := int(loc.get("radius", 0))
	if kind == "within" and (anchor == "" or radius <= 0):
		return Result.failure("setup:unit-range", "该单位缺少范围布设锚点")
	var target := MapData.normalize_hex(str(action.get("hex", "")))
	if target == "" or not _in_ground_bounds(game, MapData.hex_at(game.map, target)):
		return Result.failure("setup:unit-hex", "请选择可占据的图上格")
	if kind == "within" and _hex_distance(game.map, anchor, target) > radius:
		return Result.failure("setup:unit-range", "布设格须在 %s %d 格内" % [anchor, radius])
	var excluded: Variant = loc.get("exclude", [])
	if excluded is Array and (excluded as Array).has(target):
		return Result.failure("setup:unit-range", "该格禁止布设：%s" % target)
	if bool(loc.get("withFriendly", false)) and not _friendly_unit_at(state, side, target):
		return Result.failure("setup:unit-friendly", "须布设在有本方地面单位的格内")
	state.pendingPlacements.erase(id)
	piece["hex"] = target
	piece["location"] = {"kind": "hex", "hex": target}
	state.units[id] = Counter.ground(piece, game.unitDefinitions[piece.unitId].profile)
	return Result.success(state)


## 剧本初设范围覆盖：data.json 的固定锚点在规则原文允许「锚点 N 格内」时，改回待布设条目（runtime.setupPlacementOverrides）。
static func _apply_setup_placement_overrides(state: Dictionary, game: Dictionary) -> void:
	var raw: Variant = game.runtime.get("setupPlacementOverrides", [])
	if not raw is Array:
		return
	var pending: Dictionary = state.pendingPlacements
	for row: Variant in (raw as Array):
		if not row is Dictionary:
			continue
		var side := str((row as Dictionary).get("side", ""))
		var kind := str((row as Dictionary).get("kind", ""))
		if kind != "within" and kind != "choice":
			continue
		var refs: Array = (row as Dictionary).get("refs", [])
		var location: Dictionary = {"kind": kind}
		if kind == "within":
			location["anchor"] = MapData.normalize_hex(str((row as Dictionary).get("anchor", "")))
			location["radius"] = int((row as Dictionary).get("radius", 0))
			var exclude: Array = (row as Dictionary).get("exclude", [])
			if not exclude.is_empty():
				location["exclude"] = exclude.map(func(hex: Variant) -> String: return MapData.normalize_hex(str(hex)))
		if bool((row as Dictionary).get("withFriendly", false)):
			location["withFriendly"] = true
		var moved: Array = []
		for id: Variant in state.units:
			var piece: Dictionary = state.units[id]
			if str(piece.get("side", "")) != side or str(piece.get("group", "")) != "units":
				continue
			if not refs.has(str(piece.get("ref", ""))):
				continue
			moved.append(id)
		for id: Variant in moved:
			var piece: Dictionary = state.units[id]
			state.units.erase(id)
			piece["location"] = location.duplicate(true)
			pending[id] = piece


## 剧本初设补给范围覆盖：data.json 的固定 Supply Point 锚点在规则原文允许「锚点 N 格内」时，
## 转为待布设 `openingSupply`（runtime.setupSupplyOverrides），并从同格固定 dump 扣除对应 token。
static func _apply_setup_supply_overrides(state: Dictionary, game: Dictionary) -> void:
	var raw: Variant = game.runtime.get("setupSupplyOverrides", [])
	if not raw is Array:
		return
	var rules: Array = []
	for row: Variant in (raw as Array):
		if not row is Dictionary:
			continue
		var side := str((row as Dictionary).get("side", ""))
		var sp := int((row as Dictionary).get("sp", 0))
		var from_hex := MapData.normalize_hex(str((row as Dictionary).get("from", "")))
		if side.is_empty() or sp <= 0 or from_hex.is_empty():
			continue
		var dumps: Dictionary = state.dumps
		var key := Board.dump_id(side, from_hex)
		var dump: Variant = dumps.get(key, null)
		if not dump is Dictionary or int((dump as Dictionary).get("tokens", 0)) < sp * 4:
			continue
		var left_tokens := int((dump as Dictionary).get("tokens", 0)) - sp * 4
		if left_tokens <= 0:
			dumps.erase(key)
		else:
			(dump as Dictionary)["tokens"] = left_tokens
		state.openingSupply[side] = int(state.openingSupply.get(side, 0)) + sp
		var kind := str((row as Dictionary).get("kind", ""))
		var rule: Dictionary = {"side": side, "remaining": sp,
			"kind": kind if kind in ["within", "choice"] else "choice"}
		if kind == "within":
			rule["anchor"] = MapData.normalize_hex(str((row as Dictionary).get("anchor", "")))
			rule["radius"] = int((row as Dictionary).get("radius", 0))
			var exclude: Array = (row as Dictionary).get("exclude", [])
			if not exclude.is_empty():
				rule["exclude"] = exclude.map(func(hex: Variant) -> String: return MapData.normalize_hex(str(hex)))
		rules.append(rule)
	state["openingSupplyRules"] = rules


static func _supply_rule_accepts(rule: Dictionary, target: String, game: Dictionary) -> bool:
	if str(rule.get("kind", "choice")) != "within":
		return true
	var anchor := MapData.normalize_hex(str(rule.get("anchor", "")))
	var radius := int(rule.get("radius", 0))
	if anchor == "" or radius <= 0 or _hex_distance(game.map, anchor, target) > radius:
		return false
	var excluded: Variant = rule.get("exclude", [])
	return not (excluded is Array and (excluded as Array).has(target))


static func _supply_rule_text(rule: Dictionary) -> String:
	if str(rule.get("kind", "choice")) != "within":
		return "任意格"
	var text := "%s 起 %d 格内" % [str(rule.get("anchor", "")), int(rule.get("radius", 0))]
	var excluded: Variant = rule.get("exclude", [])
	if excluded is Array and not (excluded as Array).is_empty():
		text += "（不含 %s）" % "、".join((excluded as Array).map(func(hex: Variant) -> String: return str(hex)))
	return text


static func _materialize_fixed_supply(state: Dictionary) -> void:
	var pools: Variant = state.get("pools", {})
	if pools is Dictionary and (pools as Dictionary).get("supply") is Array \
			and not ((pools as Dictionary)["supply"] as Array).is_empty():
		return
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var kept_markers: Array = []
	var raw_markers: Variant = state.get("markers", [])
	if raw_markers is Array:
		for raw: Variant in (raw_markers as Array):
			if raw is Dictionary and _is_supply_marker(raw):
				_put_fixed_dump(dumps, raw)
			else:
				kept_markers.append(raw)
	state["markers"] = kept_markers
	var offmap: Variant = state.get("offMap", {})
	if offmap is Dictionary:
		for box: Variant in (offmap as Dictionary).keys():
			var rows: Variant = (offmap as Dictionary)[box]
			if not rows is Array:
				continue
			var kept: Array = []
			for raw: Variant in (rows as Array):
				if raw is Dictionary and _is_supply_marker(raw):
					_put_fixed_dump(dumps, raw)
				else:
					kept.append(raw)
			(offmap as Dictionary)[box] = kept
	state["dumps"] = dumps


static func _is_supply_marker(piece: Dictionary) -> bool:
	return str(piece.get("group", "")) == "markers" \
		and str(piece.get("ref", "")).begins_with("Supply Point ")


static func _put_fixed_dump(dumps: Dictionary, piece: Dictionary) -> void:
	var side := str(piece.get("side", ""))
	var count := int(piece.get("count", 0))
	if side.is_empty() or count <= 0:
		return
	var location: Variant = piece.get("location", {})
	var loc: Dictionary = location if location is Dictionary else {}
	var kind := str(loc.get("kind", ""))
	var key := ""
	var row: Dictionary = {"side": side, "tokens": count * 4}
	if kind == "box":
		var box := str(loc.get("id", ""))
		if box.is_empty():
			return
		key = Board.dump_id_off_map(side, box)
		row["location"] = "off-map"
		row["box"] = box
	else:
		var hex := MapData.normalize_hex(str(piece.get("hex", loc.get("hex", ""))))
		if hex.is_empty():
			return
		key = Board.dump_id(side, hex)
		row["location"] = "hex"
		row["hex"] = hex
	var prior: Variant = dumps.get(key, null)
	if prior is Dictionary:
		row = (prior as Dictionary).duplicate(true)
		row["tokens"] = int(row.get("tokens", 0)) + count * 4
	dumps[key] = row


static func _place_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var amount: Variant = action.get("sp")
	var left := int(state.openingSupply.get(side, 0))
	if not (amount is int or amount is float) or amount < 1 or amount > left or amount != floor(amount):
		return Result.failure("crimea:opening-sp", "请在本方初设余额内按整 SP 放置")
	var target := MapData.normalize_hex(str(action.get("hex", "")))
	var site := MapData.hex_at(game.map, target)
	if not site.get("on_map", false) or site.terrain in ["Blocked", "Kerch Strait"]:
		return Result.failure("crimea:opening-sp-hex", "初设补给必须放在可占据的图上格")
	var raw_placement: Variant = game.runtime.get("initialSupplyPlacement", {})
	var placement: Dictionary = raw_placement if raw_placement is Dictionary else {}
	if str(placement.get(side, "any")) == "friendly" and not _friendly_setup(state, side, target):
		return Result.failure("crimea:opening-sp-control", "请选择有本方已核对初设的友方格")
	var matched_rule: Dictionary = {}
	var raw_rules: Variant = state.get("openingSupplyRules", [])
	if raw_rules is Array and not (raw_rules as Array).is_empty():
		var active_rules: Array = (raw_rules as Array).filter(
			func(raw_rule: Variant) -> bool:
				return raw_rule is Dictionary and str((raw_rule as Dictionary).get("side", "")) == side \
					and int((raw_rule as Dictionary).get("remaining", 0)) > 0)
		if active_rules.is_empty():
			return Result.failure("crimea:opening-sp-rule", "本方初设补给已全部布设")
		for raw_rule: Variant in active_rules:
			var rule: Dictionary = raw_rule
			if int(rule.get("remaining", 0)) >= int(amount) and _supply_rule_accepts(rule, target, game):
				matched_rule = rule
				break
		if matched_rule.is_empty():
			var hints: Array = active_rules.map(func(raw_rule: Variant) -> String: return _supply_rule_text(raw_rule as Dictionary))
			return Result.failure("crimea:opening-sp-range", "初设补给须放在 %s" % "；".join(hints))
	var key := Board.dump_id(side, target)
	var dump: Dictionary = state.dumps.get(key, {"side": side, "location": "hex", "hex": target, "tokens": 0})
	dump.tokens += int(amount) * 4
	state.dumps[key] = dump
	state.openingSupply[side] = left - int(amount)
	if not matched_rule.is_empty():
		matched_rule["remaining"] = int(matched_rule.get("remaining", 0)) - int(amount)
	return Result.success(state)


static func _friendly_unit_at(state: Dictionary, side: String, hex: String) -> bool:
	return state.units.values().any(
		func(piece: Dictionary) -> bool: return str(piece.get("side", "")) == side and str(piece.get("hex", "")) == hex)


static func _friendly_setup(state: Dictionary, side: String, hex: String) -> bool:
	return state.openingAirbases.get(hex, {}).get("side") == side or state.units.values().any(
		func(piece: Dictionary) -> bool: return piece.side == side and piece.hex == hex)


static func _arrivals_settled(state: Dictionary, date: String, side: String) -> bool:
	var logbook: Variant = state.get("arrivalLog", {})
	if not logbook is Dictionary:
		return false
	return (logbook as Dictionary).has("%s:%s" % [date, side])


static func _complete_phase(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var phase: String = state.cursor.phase
	var date := str(state.get("date", ""))
	if phase == Phase.REINFORCEMENT and side == "soviet" and _continuation_force_pending(state, game):
		return Result.failure("crimea:continuation-force-open", "须先放置塔曼兵力")
	if phase == Phase.REINFORCEMENT and not Catalog.arrivals_for(game.scenario, date, side).is_empty() \
			and not _arrivals_settled(state, date, side):
		return Result.failure("crimea:arrivals-open", "须结算本方到达与补员")
	if phase == Phase.REINFORCEMENT:
		var missing := _missing_reinforcement_rolls(state, side)
		if not missing.is_empty():
			return Result.failure("crimea:rolls-required", "须先进行本方%s掷骰" % "、".join(missing))
		var pending_alert: Variant = state.get("pendingAlert", null)
		if pending_alert is Dictionary and not (pending_alert as Dictionary).is_empty() \
				and str((pending_alert as Dictionary).get("side", "")) == side:
			if alert_hq_hexes(state, side, game).is_empty():
				state.erase("pendingAlert")
			else:
				return Result.failure("crimea:alert-open", "须先把 Alert 抽到的警戒单位放到任意轴心国 HQ")
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT, Phase.REACTION,
			Phase.COMBAT, Phase.EXPLOITATION, Phase.CLEANUP]:
		return Result.failure("crimea:phase", "当前阶段不能收口")
	var single_player := InitiativeWindow.is_single_player_turn(
		InitiativeWindow.policy_of(game.runtime), int(state.get("turn", 1)))
	var finished := StandardPhaseState.finish_phase(state, side, {
		"singlePlayerTurn": single_player,
		"skipPhases": _simulcast_skip_phases(state),
		"onTurnEnd": func(s: Dictionary) -> Dictionary: return _on_turn_end(s, game),
		"onPhase": func(s: Dictionary, _previous: String) -> Dictionary:
			if str(s.cursor.get("phase", "")) == Phase.MOVEMENT:
				s["movementFreeFuel"] = int(s.get("turn", 1)) == 1 \
					and str(s.cursor.get("phasing", "")) == "axis" and game.runtime.axisFreeMovementFuel
			## 05 专规：4th Ukr 的待触发激活在苏军玩家回合开始时落地（先手交接或回合内换手）。
			if str(s.cursor.get("phase", "")) == Phase.AIRCRAFT_REFIT:
				return _fourth_ukrainian_begin_turn(s, game)
			return Result.success(null),
	})
	if not finished.ok:
		return finished
	if phase == Phase.REINFORCEMENT:
		_clear_immediate_replacements(state, side)
	elif phase == Phase.CLEANUP:
		_clear_convoy_interdiction(state, side, game)
		## 05 专规：4th Ukr 的进攻姿态在玩家回合结束时回到 Regrouping（只认苏军玩家回合）。
		_fourth_ukrainian_end_player_turn(state, game, side)
	return Result.success(state)


## §1.6 / §1.9h：封锁标志持续至对方下一次清理阶段；清理阶段完成时移除对方的封锁标志。
static func _clear_convoy_interdiction(state: Dictionary, side: String, game: Dictionary) -> void:
	var raw: Variant = state.get("markers", [])
	if not raw is Array:
		return
	var kept: Array = []
	var removed := false
	for item: Variant in (raw as Array):
		if item is Dictionary and str((item as Dictionary).get("kind", "")) == "interdiction" \
				and str((item as Dictionary).get("side", "")) in ["soviet", "axis"] \
				and str((item as Dictionary).get("side", "")) != side:
			removed = true
			continue
		kept.append(item)
	if removed:
		state["markers"] = kept
		state["seaCap"] = _sea_cap_values(state, game)


## 1.10a：Eq 与 Special 重建结果不可留存，只在本方增援阶段内有效。
static func _clear_immediate_replacements(state: Dictionary, side: String) -> void:
	var replacements: Variant = state.get("replacements", {})
	if not replacements is Dictionary:
		return
	var row: Variant = (replacements as Dictionary).get(side, {})
	if not row is Dictionary:
		return
	(row as Dictionary).erase("eq")
	(row as Dictionary).erase("special")
	(row as Dictionary).erase("air")


## 剧本可选增援（Playbook p7）：本方增援阶段可选一套或两套；每套使胜利档位提前 1 回合。
static func _choose_optional_reinforcement(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.phase) != Phase.REINFORCEMENT:
		return Result.failure("crimea:optional-reinforcement-phase", "可选增援只能在本方增援阶段选择")
	var raw_set: Variant = action.get("set", null)
	if not (raw_set is int or raw_set is float):
		return Result.failure("crimea:optional-set", "请选择可选增援套件 1 或 2")
	var set_no := int(raw_set)
	if float(raw_set) != float(set_no):
		return Result.failure("crimea:optional-set", "请选择可选增援套件 1 或 2")
	var blocks := _optional_blocks_for_side(game, side)
	if set_no < 1 or set_no > blocks.size():
		return Result.failure("crimea:optional-set", "该可选增援套件不存在")
	var block: Dictionary = blocks[set_no - 1]
	var chosen: Variant = state.get("optionalChosen", {})
	if not chosen is Dictionary:
		chosen = {}
	if not (chosen as Dictionary).get(side) is Array:
		(chosen as Dictionary)[side] = []
	if ((chosen as Dictionary)[side] as Array).has(set_no):
		return Result.failure("crimea:optional-chosen", "该可选增援套件已选择")
	var runtime := _optional_runtime(game)
	var raw_config: Variant = runtime.get(side, {})
	var config: Dictionary = raw_config if raw_config is Dictionary else {}
	var markers_result := _plan_optional_markers(game, block)
	if not markers_result.ok:
		return markers_result
	var entries_plan := _plan_optional_entries(state, side, action, block, config, game)
	if not entries_plan.ok:
		return entries_plan
	var supply_plan := _plan_optional_supply(state, side, block, config, game)
	if not supply_plan.ok:
		return supply_plan

	var scenario_id := str(state.get("scenarioId", ""))
	var serial := int(state.get("optionalSerial", 0))
	for raw_marker: Variant in (markers_result.value as Array):
		var marker: Dictionary = raw_marker
		serial += 1
		var hex := str(marker.hex)
		var ref := str(marker.ref)
		state.markers.append({"id": "%s:optional:%d" % [scenario_id, serial],
			"group": "markers", "side": "neutral", "ref": ref, "hex": hex,
			"location": {"kind": "hex", "hex": hex}, "count": 1})
		if ref.begins_with("Hedgehog "):
			var hog_level := int(ref.get_slice(" ", 1))
			if hog_level > 0:
				_record_hedgehog(state, hex, hog_level, "neutral")
	var supply_sp := int(block.get("supply", 0))
	var supply_hex := str(supply_plan.value)
	if supply_sp > 0 and not supply_hex.is_empty():
		var dump_key := Board.dump_id(side, supply_hex)
		var existing: Variant = state.dumps.get(dump_key, null)
		var dump: Dictionary = (existing as Dictionary).duplicate(true) if existing is Dictionary \
			else {"side": side, "location": "hex", "hex": supply_hex, "tokens": 0}
		dump["tokens"] = int(dump.get("tokens", 0)) + supply_sp * 4
		state.dumps[dump_key] = dump
	for raw_plan: Variant in (entries_plan.value as Array):
		var plan: Dictionary = raw_plan
		var entry: Dictionary = plan.entry
		var profile: Dictionary = plan.profile
		serial += 1
		var unit_id := str(plan.unitId)
		var id := "%s:optional:%d" % [scenario_id, serial]
		var piece := {"id": id, "definitionId": unit_id, "unitId": unit_id,
			"group": "optional", "side": side,
			"ref": str(entry.get("ref", profile.get("name", unit_id))),
			"scenarioId": scenario_id}
		if entry.has("steps_lost"):
			piece["steps_lost"] = int(entry.get("steps_lost", 0))
		if str(entry.get("face", "")) == "reduced" or bool(entry.get("reduced", false)):
			piece["reduced"] = true
		var placement := str(plan.placement)
		if placement == "air":
			var base_hex := str(plan.hex)
			piece["hex"] = base_hex
			piece["active"] = true
			piece["location"] = {"kind": "hex", "hex": base_hex}
			state.aircraft[id] = piece
		elif placement == "box":
			var box := str(plan.box)
			piece["location"] = {"kind": "box", "id": box}
			if not state.offMap.has(box):
				state.offMap[box] = []
			(state.offMap[box] as Array).append(piece)
		else:
			var hex := str(plan.hex)
			piece["hex"] = hex
			piece["location"] = {"kind": "hex", "hex": hex}
			var normalized := Counter.ground(piece, profile)
			state.units[id] = normalized
			_claim_detrainable(state, game, normalized, hex)
	state["optionalSerial"] = serial
	((chosen as Dictionary)[side] as Array).append(set_no)
	state["optionalChosen"] = chosen
	state["optionalReinforcementSets"] = int(state.get("optionalReinforcementSets", 0)) + 1
	return Result.success(state)


## 初设与可选增援的 Hedgehog 标记同步为通规工事状态；同级或更低不覆盖已有更高等级。
static func _record_hedgehog(state: Dictionary, hex: String, level: int, side: String) -> void:
	if level <= 0:
		return
	level = mini(4, level)
	var hedgehogs: Variant = state.get("hedgehogs", {})
	if not hedgehogs is Dictionary:
		hedgehogs = {}
	var prev: Variant = (hedgehogs as Dictionary).get(hex, {})
	var prev_level := int((prev as Dictionary).get("level", 0)) if prev is Dictionary else int(prev)
	if level > prev_level:
		(hedgehogs as Dictionary)[hex] = {"level": level, "side": side}
	state["hedgehogs"] = hedgehogs


static func _optional_runtime(game: Dictionary) -> Dictionary:
	var runtime: Variant = game.get("runtime", {})
	if not runtime is Dictionary:
		return {}
	var raw: Variant = (runtime as Dictionary).get("optionalReinforcements", {})
	return raw if raw is Dictionary else {}


static func _optional_blocks_for_side(game: Dictionary, side: String) -> Array:
	var raw: Variant = game.scenario.get("optional", [])
	var blocks: Array = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Dictionary and str((item as Dictionary).get("side", "")) == side:
				blocks.append(item)
	return blocks


static func _plan_optional_markers(game: Dictionary, block: Dictionary) -> Dictionary:
	var plan: Array = []
	var raw: Variant = block.get("markers", [])
	if not raw is Array:
		return Result.failure("crimea:optional-marker", "可选增援标记格式错误")
	for item: Variant in (raw as Array):
		var spec := str(item).strip_edges()
		var split := spec.rfind(" at ")
		if split <= 0:
			return Result.failure("crimea:optional-marker", "可选增援标记缺少落点：%s" % spec)
		var label := spec.substr(0, split).strip_edges()
		var hex := MapData.normalize_hex(spec.substr(split + 4))
		if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
			return Result.failure("crimea:optional-marker", "可选增援标记落点不在图上：%s" % spec)
		var ref := label
		var token := label.get_slice(" ", 0)
		if token.to_lower().begins_with("level-") and label.to_lower().ends_with("hog"):
			ref = "Hedgehog %s" % token.get_slice("-", 1)
		plan.append({"ref": ref, "hex": hex})
	return Result.success(plan)


static func _optional_ground_hex_ok(state: Dictionary, game: Dictionary, side: String, hex: String) -> bool:
	if hex.is_empty():
		return false
	var cell := MapData.hex_at(game.map, hex)
	if not cell.get("on_map", false) or not _in_ground_bounds(game, cell):
		return false
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		var owner := str((control as Dictionary).get(hex, ""))
		if not owner.is_empty() and owner != side:
			return false
	for raw_piece: Variant in state.get("units", {}).values():
		if raw_piece is Dictionary:
			var other: Dictionary = raw_piece
			if str(other.get("side", "")) != side and str(other.get("hex", "")) == hex:
				return false
	return _friendly_setup(state, side, hex)


## 专规 2.1b：轴心可选地面/SP 随第 11 集团军 HQ 当前所在格进场，不固定原初设格。
static func _optional_hq_hex(state: Dictionary, side: String, hq_ref: String) -> Dictionary:
	var wanted := hq_ref.strip_edges()
	if wanted.is_empty():
		return Result.failure("crimea:optional-hq", "缺少可选增援集团军 HQ 配置")
	var hits: Array = []
	for raw_id: Variant in state.get("units", {}):
		var raw_piece: Variant = state.units[raw_id]
		if not raw_piece is Dictionary:
			continue
		var unit: Dictionary = raw_piece
		if str(unit.get("side", "")) != side or str(unit.get("ref", "")) != wanted:
			continue
		if unit.has("steps") and int(unit.get("steps", 0)) <= 0:
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if not hex.is_empty() and not hits.has(hex):
			hits.append(hex)
	if hits.is_empty():
		return Result.failure("crimea:optional-hq", "可选增援须由在场的 %s 所在格进场" % wanted)
	hits.sort()
	return Result.success(str(hits[0]))


static func _optional_destination_hex(state: Dictionary, side: String, config: Dictionary,
		hq_key: String, hex_key: String, game: Dictionary) -> Dictionary:
	var raw_hq := str(config.get(hq_key, "")).strip_edges()
	if raw_hq.is_empty() and hq_key != "groundHqRef":
		raw_hq = str(config.get("groundHqRef", "")).strip_edges()
	if not raw_hq.is_empty():
		var found := _optional_hq_hex(state, side, raw_hq)
		if not found.ok:
			return found
		var hq_hex := str(found.value)
		if not _optional_ground_hex_ok(state, game, side, hq_hex):
			return Result.failure("crimea:optional-hq", "可选增援集团军 HQ 所在格不合法：%s" % hq_hex)
		if not _detrainable_hex(game.map, hq_hex):
			return Result.failure("crimea:optional-hq", "可选增援集团军 HQ 须位于卸车格：%s" % hq_hex)
		if side == "axis" and int(hq_hex.get_slice(".", 0)) >= 34:
			return Result.failure("crimea:optional-hq", "可选增援集团军 HQ 须位于德国轨距卸车格：%s" % hq_hex)
		return Result.success(hq_hex)
	var raw_hex := str(config.get(hex_key, "")).strip_edges()
	if raw_hex.is_empty() and hex_key != "groundHex":
		raw_hex = str(config.get("groundHex", "")).strip_edges()
	var hex := MapData.normalize_hex(raw_hex)
	if not _optional_ground_hex_ok(state, game, side, hex):
		return Result.failure("crimea:optional-placement", "可选增援进场格不合法：%s" % hex)
	return Result.success(hex)


static func _plan_optional_entries(state: Dictionary, side: String, action: Dictionary, block: Dictionary,
		config: Dictionary, game: Dictionary) -> Dictionary:
	var raw_entries: Variant = block.get("entries", [])
	if not raw_entries is Array:
		return Result.failure("crimea:optional-entries", "可选增援单位格式错误")
	var plan: Array = []
	for raw_entry: Variant in (raw_entries as Array):
		if not raw_entry is Dictionary:
			return Result.failure("crimea:optional-entries", "可选增援单位格式错误")
		var entry: Dictionary = raw_entry
		var unit_id := str(entry.get("unitId", ""))
		var definition: Variant = game.unitDefinitions.get(unit_id, null)
		if not definition is Dictionary:
			return Result.failure("crimea:optional-unit", "可选增援缺少单位定义：%s" % unit_id)
		var profile: Variant = (definition as Dictionary).get("profile", {})
		if not profile is Dictionary:
			return Result.failure("crimea:optional-unit", "可选增援单位缺少档案：%s" % unit_id)
		var category := str((profile as Dictionary).get("combat_category", "")).to_lower()
		var quantity := int(entry.get("quantity", 1))
		if quantity < 1:
			return Result.failure("crimea:optional-quantity", "可选增援数量无效：%s" % unit_id)
		var placement := "air"
		var hex := ""
		var box := ""
		if category != "air":
			var raw_box := str(config.get("groundBox", "")).strip_edges()
			if not raw_box.is_empty():
				placement = "box"
				box = raw_box
			else:
				var destination := _optional_destination_hex(state, side, config,
					"groundHqRef", "groundHex", game)
				if not destination.ok:
					return destination
				placement = "hex"
				hex = str(destination.value)
		for _copy in quantity:
			plan.append({"unitId": unit_id, "entry": entry, "profile": profile,
				"category": category, "placement": placement, "hex": hex, "box": box})
	var air_count := 0
	for raw_piece: Variant in plan:
		if str((raw_piece as Dictionary).placement) == "air":
			air_count += 1
	if air_count > 0:
		var bases := _plan_optional_air_bases(state, side, action, air_count, game)
		if not bases.ok:
			return bases
		var assignments: Array = bases.value
		var index := 0
		for raw_piece: Variant in plan:
			var piece_plan: Dictionary = raw_piece
			if str(piece_plan.placement) == "air":
				piece_plan["hex"] = str(assignments[index])
				index += 1
	return Result.success(plan)


## 可选增援套件内的飞机数量与可落空军基地（供 L3 投影逐基地选择；最终判定仍走 apply）。
static func optional_airbase_choices(state: Dictionary, side: String, block: Dictionary,
		game: Dictionary) -> Dictionary:
	var count := _optional_air_count(block, game)
	if count <= 0:
		return {}
	var pool := _optional_airbase_pool(state, side, game)
	if pool.is_empty():
		return {"airCount": count, "bases": [], "combinedAvailable": 0}
	var bases: Array = []
	var used: Dictionary = pool.used
	var combined := 0
	for raw_base: Variant in (pool.bases as Array):
		var base: Dictionary = raw_base
		var hex := str(base.hex)
		var occupied := int(used.get(hex, 0))
		var available := maxi(0, int(base.limit) - occupied)
		combined += available
		bases.append({"hex": hex, "limit": int(base.limit),
			"used": occupied, "available": available})
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.hex) < str(b.hex))
	return {"airCount": count, "bases": bases, "combinedAvailable": combined}


static func _optional_air_count(block: Dictionary, game: Dictionary) -> int:
	var raw_entries: Variant = block.get("entries", [])
	if not raw_entries is Array:
		return 0
	var definitions: Variant = game.get("unitDefinitions", {})
	if not definitions is Dictionary:
		return 0
	var count := 0
	for raw_entry: Variant in (raw_entries as Array):
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var definition: Variant = (definitions as Dictionary).get(str(entry.get("unitId", "")), null)
		if not definition is Dictionary:
			continue
		var profile: Variant = (definition as Dictionary).get("profile", {})
		if not profile is Dictionary:
			continue
		if str((profile as Dictionary).get("combat_category", "")).to_lower() != "air":
			continue
		count += maxi(0, int(entry.get("quantity", 1)))
	return count


static func _opening_airbase_records(state: Dictionary) -> Array:
	var bases: Array = []
	var opening: Variant = state.get("openingAirbases", {})
	if not opening is Dictionary:
		return bases
	for raw_hex: Variant in (opening as Dictionary):
		var raw_base: Variant = (opening as Dictionary)[raw_hex]
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		var hex := MapData.normalize_hex(str(raw_hex))
		if hex.is_empty():
			continue
		bases.append({"hex": hex, "side": str(base.get("side", "")),
			"level": maxi(1, int(base.get("level", 1)))})
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.hex) < str(b.hex))
	return bases


## 开局印值基地与运行期换手表同源：`state.airBases` 存在即用，否则从 `openingAirbases` 投影。
static func _airbase_records(state: Dictionary) -> Array:
	var current: Variant = state.get("airBases", [])
	if current is Array and not (current as Array).is_empty():
		return current
	return _opening_airbase_records(state)


static func _optional_airbase_pool(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var network: Variant = _supply_network(state, side, game)
	var bases: Array = []
	for raw_base: Variant in _airbase_records(state):
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if str(base.get("side", "")) != side:
			continue
		var hex := MapData.normalize_hex(str(base.get("hex", "")))
		if hex.is_empty() or not network.has_trace(hex, "wheel"):
			continue
		var level := int(base.get("level", 1))
		bases.append({"hex": hex,
			"limit": Airbase.active_stack_limit(level, bool(base.get("airstrip", false)))})
	if bases.is_empty():
		return {}
	var used := {}
	for raw_plane: Variant in state.aircraft.values():
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if str(plane.get("side", "")) != side or not bool(plane.get("active", true)):
			continue
		var hex := MapData.normalize_hex(str(plane.get("hex", "")))
		if not hex.is_empty():
			used[hex] = int(used.get(hex, 0)) + 1
	return {"bases": bases, "used": used}


static func _plan_optional_air_bases(state: Dictionary, side: String, action: Dictionary, count: int,
		game: Dictionary) -> Dictionary:
	var pool := _optional_airbase_pool(state, side, game)
	if pool.is_empty():
		return Result.failure("crimea:optional-airbase", "没有处于追溯补给中的本方空军基地")
	var bases: Array = pool.bases
	var used: Dictionary = (pool.used as Dictionary).duplicate()
	var requested := MapData.normalize_hex(str(action.get("hex", "")).strip_edges())
	if not requested.is_empty():
		var target: Dictionary = {}
		for raw_base: Variant in bases:
			if str((raw_base as Dictionary).hex) == requested:
				target = raw_base
				break
		if target.is_empty():
			return Result.failure("crimea:optional-airbase", "增援飞机须前往处于追溯补给中的本方空军基地")
		if int(used.get(requested, 0)) + count > int(target.limit):
			return Result.failure("crimea:optional-air-stack", "该空军基地的活跃飞机容量不足")
		var explicit: Array = []
		for _index in count:
			explicit.append(requested)
		return Result.success(explicit)
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.limit) != int(b.limit):
			return int(a.limit) > int(b.limit)
		return str(a.hex) < str(b.hex))
	var assignments: Array = []
	for _index in count:
		var picked := ""
		for raw_base: Variant in bases:
			var base: Dictionary = raw_base
			var hex := str(base.hex)
			if int(used.get(hex, 0)) < int(base.limit):
				picked = hex
				break
		if picked.is_empty():
			return Result.failure("crimea:optional-air-stack", "本方处于追溯补给中的空军基地没有足够活跃容量")
		used[picked] = int(used.get(picked, 0)) + 1
		assignments.append(picked)
	return Result.success(assignments)


static func _plan_optional_supply(state: Dictionary, side: String, block: Dictionary,
		config: Dictionary, game: Dictionary) -> Dictionary:
	var amount := int(block.get("supply", 0))
	if amount <= 0:
		return Result.success("")
	var destination := _optional_destination_hex(state, side, config,
		"supplyHqRef", "supplyHex", game)
	if not destination.ok:
		return destination
	return Result.success(str(destination.value))


## 通规动作上下文：只注入作品盘面/单位定义/补给来源；动作判定全部走 L1。
static func _standard_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var definitions := _standard_definitions(game)
	var area: Array = []
	var cells := {}
	for raw_hex: Variant in game.map.hexes:
		var hex := str(raw_hex)
		var cell: Dictionary = game.map.hexes[raw_hex]
		if not _in_ground_bounds(game, cell):
			continue
		area.append(hex)
		var terrains: Array = cell.get("terrains_present", [])
		if terrains.is_empty():
			terrains = [str(cell.get("terrain", "Open"))]
		cells[hex] = {"terrainsPresent": terrains, "terrain": str(cell.get("terrain", "Open"))}
	var normalize := func(id: String, piece: Dictionary) -> Dictionary:
		var unit := _supply_unit(game, id, piece)
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		return StandardProfiles.unit(unit, def)
	_sync_ports(state, game)
	state["seaCap"] = _sea_cap_values(state, game)
	var state_for_actions := StandardContext.combat_state(state, normalize)
	var rail_gauge_broad: Variant = _rail_gauge_broad(state, game)
	var network_cache := {}
	var payment_sources := func(unit: Dictionary, _amount: int = 1, _purpose: String = "combat") -> Array:
		var who := str(unit.get("side", ""))
		if not network_cache.has(who):
			network_cache[who] = _supply_network(state_for_actions, who, game)
		return _payment_sources(state_for_actions, unit, network_cache[who])
	var board_ctx := StandardContext.build_board(area, cells, game.map.neighbors,
		StandardProfiles.features(),
		func(from: String, to: String) -> Dictionary:
			var edge := MapData.edge_at(game.map, from, to)
			if edge.is_empty():
				return {}
			var out := {}
			if edge.get("lake_edge", false):
				out = {"river": "lake"}
			elif str(edge.get("edge_terrain", "none")) in ["river", "blocked"]:
				if edge.get("blocked_kind", "") == "lake" or edge.get("lake_edge", false):
					out = {"river": "lake"}
				elif edge.get("edge_terrain", "none") == "river":
					out = {"river": "major" if str(edge.get("river_class", "")) == "major" else "minor"}
			if bool(edge.get("rail_present", false)):
				out["rail"] = true
				out["gauge"] = _rail_gauge_for(rail_gauge_broad, from, to)
			return out,
		func(from: String, to: String, mobility: String) -> Variant:
			var value: Variant = Terrain.dry_movement_cost(game.map, from, to, mobility)
			if value == null or str(value) == "P":
				return null
			if str(value) == "all":
				return 999.0
			var base := float(value) if value is int or value is float or str(value).is_valid_float() else 1.0
			if Trainbusting.in_zone(_trainbusting_markers(state), side, to, game.map.neighbors, mobility):
				base += 1.0
			return base,
		func(a: String, b: String) -> int: return _hex_distance(game.map, a, b),
		func(hex: String, owner: String) -> bool: return _supply_sources(state_for_actions, owner, game).has(hex))
	var unit_stats := func(unit: Dictionary) -> Dictionary:
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		var face: Dictionary = (def.get("factors", {}) as Dictionary).get(
			str(unit.get("mode", "combat")), {})
		var effect := Modes.ground_mode_effect(StandardContext.mode_state(unit))
		## 01 专规：未激活苏军地面单位 / 未释放的 22 Inf Div 单位不得攻击，也不得炮击。
		var bound := Restricted.is_restricted(game.scenario, state, unit)
		var can_attack := bool(unit.get("attackCapable", false)) and float(face.get("attack", 0.0)) > 0.0 \
			and bool(effect.get("canAttack", true)) and not bound
		return {"ar": int(round(float(face.get("ar", 0.0)) * float(effect.get("actionRatingFactor", 1.0))
			+ float(effect.get("actionRatingModifier", 0.0)))), "canAttack": can_attack,
			"canBarrage": bool(effect.get("canBarrage", true)) and not bound,
			"barrage": float(face.get("barrage", 0.0)), "range": int(face.get("range", 0.0)),
			"printedRe": float(unit.get("printedRe", 1.0)),
			"remainingSteps": int(unit.get("steps", maxi(1, int(unit.get("printedSteps", 1))))),
			"usedRe": int(unit.get("usedRe", 0)),
			"independentRe": unit.get("independentRe", def.get("independentRe", false)) == true,
			"barrageFactor": float(effect.get("barrageFactor", 1.0))}
	return {
		"state": state_for_actions,
		"actor": side,
		"definitions": definitions,
		"aircraftDefinitions": definitions,
		"board": board_ctx,
		"unitStats": unit_stats,
		"modeState": func(unit: Dictionary) -> Dictionary: return StandardContext.mode_state(unit),
		"paymentSources": payment_sources,
		"canUseSource": func(who: String, unit_hex: String, source_hex: String) -> bool:
			if not network_cache.has(who):
				network_cache[who] = _supply_network(state_for_actions, who, game)
			return network_cache[who].can_use_dump(unit_hex, source_hex, "wheel", ""),
		"railGaugeBySide": {"axis": "standard", "soviet": "broad"},
		"isDetrainable": func(hex: String) -> bool:
			return _detrainable_hex(game.map, hex),
		"barrageTable": func(id: String) -> Dictionary: return StandardContext.shared_barrage_table(id),
		"fortLevel": func(_hex: String) -> int:
			var hh: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var row: Variant = hh.get(_hex, 0)
			return int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row),
		"normalizeHex": func(raw: String) -> String: return MapData.normalize_hex(raw),
		"portAt": func(hex: String) -> Dictionary: return _beachhead_port(state, hex),
		"enemyZocAt": func(hex: String, who: String) -> bool: return _port_enemy_zoc(state, game, hex, who),
		"zocNegatedAt": func(hex: String, who: String) -> bool: return _port_zoc_negated(state, game, hex, who),
		"seaCap": state.get("seaCap", {}),
		"railCapKey": func(unit: Dictionary, current: Dictionary) -> String:
			return _rail_cap_key(current, game, unit),
		"trainbustingInZone": func(who: String, hex: String, mobility: String) -> bool:
			return Trainbusting.in_zone(_trainbusting_markers(state), who, hex, game.map.neighbors, mobility),
		"refitBlockedAt": func(base_hex: String) -> String:
			return _event_refit_block_reason(state, base_hex),
		"barrageCostAdjust": func(setup: Dictionary) -> Variant:
			return _event_barrage_cost_adjust(state, side, setup),
		"barrageCostConsume": func(setup: Dictionary) -> Dictionary:
			return _event_barrage_cost_consume(state, side, setup),
		"seaFactsAt": func(hex: String) -> Dictionary: return _sea_facts_at(game, state, side, hex),
		"coastalHexAt": func(hex: String) -> bool: return _is_coastal_hex(game, hex),
		"canAct": func(unit: Dictionary) -> bool:
			return state.cursor.phase == Phase.MOVEMENT and not state.get("spent", {}).has(
				str(unit.get("id", ""))) and str(unit.get("hex", "")) != "",
		"breakdownTemplate": func(parent: Dictionary, ar: int) -> Dictionary:
			return _breakdown_template_for(state_for_actions, game, parent, ar),
		"airRefitFree": func(base_hex: String) -> bool:
			return _air_refit_free(game, base_hex),
		"overrunRefusal": func(unit: Dictionary, _target: String) -> bool:
			return Restricted.is_restricted(game.scenario, state, unit),
		"missionRefusal": func(details: Dictionary) -> Variant:
			return _air_mission_refusal(state, state_for_actions, game, details),
		"airMissionTargets": func(kind: String, who: String) -> Array:
			if kind != "interdiction":
				return []
			var hex := Convoy.interdiction_hex(who)
			return [hex] if hex != "" else [],
		"airMissionTargetAllowed": func(who: String, kind: String, target: String) -> bool:
			return kind == "interdiction" and Convoy.interdiction_target(who, true, target, true) != "",
		"combatModifier": func(setup: Dictionary) -> Variant:
			return _combat_modifier(state, side, game, setup),
	}


## §3.5c/e：苏军舰船与海军运输归一为通规海军单位（保留作品层专有字段）。
static func _with_naval_fields(unit: Dictionary, profile: Dictionary) -> Dictionary:
	var out: Dictionary = unit.duplicate(true)
	var ptype := str(profile.get("type", ""))
	if ptype in ["BB", "CL", "Fleet"]:
		out["kind"] = "naval"
		out["navalKind"] = "ship"
		out["shipType"] = ptype
		out["speedClass"] = "fast"
		out["combat"] = false
		out["attackCapable"] = false
		if ptype == "Fleet" or str(profile.get("name", "")).to_lower().contains("black sea"):
			out["blackSeaShip"] = true
	elif ptype == "Transport" and str(profile.get("name", "")).to_lower().contains("naval"):
		var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
		var cap := str(front.get("transport", "2")).strip_edges()
		out["kind"] = "landingCraft"
		out["navalKind"] = "landingCraft"
		out["transportForm"] = "landingCraft"
		out["points"] = float(cap) if cap.is_valid_float() else 2.0
		out["navalSpeed"] = 20.0
		out["navalTransport"] = true
		out["shipType"] = "Naval Transport"
		out["combat"] = false
		out["attackCapable"] = false
	return out


## setup.meta 为底、顶层 meta 覆盖，与 L3 投影合 meta 口径一致（仅作品层读剧本专规元数据）。
static func _merged_scenario_meta(game: Dictionary) -> Dictionary:
	var scenario: Variant = game.get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var out: Dictionary = {}
	var setup: Variant = (scenario as Dictionary).get("setup", {})
	if setup is Dictionary and (setup as Dictionary).get("meta") is Dictionary:
		out = ((setup as Dictionary).meta as Dictionary).duplicate(true)
	if (scenario as Dictionary).get("meta") is Dictionary:
		var top: Dictionary = (scenario as Dictionary).meta
		for key: Variant in top.keys():
			out[key] = top[key]
	return out


## Playbook 5.1/5.2：Seaborne Assault Marker 起始 Ready box；01 明令苏军不得两栖登陆。
static func _initial_seaborne_assault(meta: Dictionary) -> Dictionary:
	var marker: Variant = meta.get("seaborne_assault_marker", null)
	if marker is Dictionary:
		var row: Dictionary = marker
		var ready := str(row.get("placement", "")).to_lower().contains("ready")
		return {"side": str(row.get("side", "soviet")),
			"ref": str(row.get("ref", "Amphib Assault Planning")),
			"status": "ready" if ready else "not-ready", "box": "ready" if ready else ""}
	if meta.has("soviet_amphibious_landings") \
			and meta.get("soviet_amphibious_landings") == false:
		return {"side": "soviet", "ref": "Amphib Assault Planning", "status": "forbidden", "box": ""}
	return {}


static func _amphibious_refusal(state: Dictionary, side: String, action: Dictionary) -> Dictionary:
	if str(action.get("type", "")) not in ["naval-amphibious", "naval-beach-assault"]:
		return {}
	var raw: Variant = state.get("seaborneAssault", null)
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return {}
	var row: Dictionary = raw
	if str(row.get("side", "soviet")) != side:
		return {}
	var status := str(row.get("status", ""))
	if status == "forbidden":
		return Result.failure("crimea:amphibious-forbidden", "本剧本该方不得进行两栖登陆")
	if status != "ready":
		return Result.failure("crimea:amphibious-not-ready", "两栖突击计划尚未就绪")
	return {}


static func _initial_beachhead(meta: Dictionary) -> Dictionary:
	var marker := str(meta.get("beachhead_marker", ""))
	if marker == "":
		return {}
	var hex := _first_hex_in_text(marker)
	if hex != "" and marker.to_lower().contains("deployed"):
		return {"side": "soviet", "status": "deployed", "hex": hex,
			"placedTurn": 0, "removedTurn": 0}
	return {"side": "soviet", "status": "ready", "hex": "",
		"placedTurn": 0, "removedTurn": 0}


static func _first_hex_in_text(text: String) -> String:
	var regex := RegEx.new()
	if regex.compile("F?(\\d{1,2}\\.\\d{2})") != OK:
		return ""
	var found := regex.search(text)
	if found == null:
		return ""
	return MapData.normalize_hex(found.get_string(1))


static func _sync_ports(state: Dictionary, game: Dictionary) -> void:
	var meta: Dictionary = game.scenario.setup.get("meta", {}) if game.scenario.setup.get("meta") is Dictionary else {}
	var control: Variant = state.get("control", {})
	var control_map: Dictionary = control if control is Dictionary else {}
	var ports: Variant = state.get("ports", {})
	if not ports is Dictionary or (ports as Dictionary).is_empty():
		state["ports"] = Ports.initial_ports(control_map, str(state.get("date", "")), meta)
	else:
		state["ports"] = Ports.synced_ports(ports as Dictionary, control_map)


## Playbook 07：三项苏军条件逐项减半轴心 Sea Cap（只在该剧本数据给出封锁格时启用）。
static func _sea_cap_halving_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var facts := {"artilleryInRange": false, "hqCoastal": false, "interdiction": false}
	if MapData.normalize_hex(str(state.get("sovietInterdictionHex", ""))) == "9.06":
		facts["interdiction"] = true
	var hq_hex := _hq56_hex(state)
	if hq_hex != "" and _is_coastal_hex(game, hq_hex) \
			and _hex_distance(game.map, hq_hex, "10.04") <= 7:
		facts["hqCoastal"] = true
	var definitions := _standard_definitions(game)
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "soviet" or str(unit.get("mode", "combat")) != "combat":
			continue
		if str(unit.get("navalKind", "")) != "" or str(unit.get("carriedBy", "")) != "" \
				or str(unit.get("kind", "")) in ["naval", "landingCraft", "dukw", "lst", "aircraft", "plane"]:
			continue
		var def: Dictionary = definitions.get(str(unit.get("definitionId", unit.get("unitId", ""))), {})
		var type_text := str(def.get("type", "")).to_lower()
		var label_text := (type_text + " " + str(def.get("name", "")).to_lower() + " "
			+ str(unit.get("ref", "")).to_lower() + " " + str(unit.get("name", "")).to_lower())
		if label_text.contains("katy") or label_text.contains("mortar") or label_text.contains("mtr"):
			continue
		var factors: Dictionary = def.get("factors", {}) if def.get("factors") is Dictionary else {}
		var face: Dictionary = factors.get("combat", {}) if factors.get("combat") is Dictionary else {}
		if float(face.get("barrage", 0.0)) <= 0.0:
			continue
		var range_hexes := int(face.get("range", 0))
		if range_hexes <= 0:
			continue
		var unit_hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if unit_hex != "" and _hex_distance(game.map, unit_hex, "10.04") <= range_hexes:
			facts["artilleryInRange"] = true
			break
	return facts


static func _hq56_hex(state: Dictionary) -> String:
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "soviet":
			continue
		var label := (str(unit.get("ref", "")) + " " + str(unit.get("name", ""))).to_lower()
		if label.contains("56") and label.contains("coastal"):
			return MapData.normalize_hex(str(unit.get("hex", "")))
	return ""


static func _sea_cap_values(state: Dictionary, game: Dictionary) -> Dictionary:
	## 剧本 Sea Cap 可写在顶层 meta（01 的 sea_cap_sp、03/04 的标量）或 setup.meta；setup 覆盖顶层同名键。
	var meta: Dictionary = {}
	if game.scenario.get("meta") is Dictionary:
		meta = (game.scenario.meta as Dictionary).duplicate(true)
	if game.scenario.setup.get("meta") is Dictionary:
		meta.merge(game.scenario.setup.meta, true)
	var halve_axis := bool(state.get("axisSeaCapHalving", false))
	var halve_soviet: bool = Convoy.interdiction_active(state.get("markers", []), "axis")
	var values := SeaCap.values(meta, str(state.get("date", "")),
		_sea_cap_halving_facts(state, game), halve_axis, halve_soviet)
	var turn := int(state.get("turn", 1))
	if _event_timer_active(state, "sea_cap_halve", "soviet", turn):
		values["soviet"] = float(values.get("soviet", 0.0)) * 0.5
	if _event_timer_active(state, "sea_cap_halve", "axis", turn) \
			or bool((state.get("eventTurnMods", {}) as Dictionary).get("axisSeaCapHalf", false)):
		values["axis"] = float(values.get("axis", 0.0)) * 0.5
	return values


static func _init_off_map_boxes(state: Dictionary, game: Dictionary) -> void:
	var meta := _merged_scenario_meta(game)
	var off_map: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var control: Dictionary = state.get("boxControl", {}) if state.get("boxControl") is Dictionary else {}
	if not control.has("constanta"):
		control["constanta"] = "axis"
	var raw_boxes: Variant = meta.get("off_map_boxes", [])
	if raw_boxes is Array:
		for raw_name: Variant in (raw_boxes as Array):
			var label := str(raw_name)
			var box := str(Catalog.BOX_IDS.get(label, str(Catalog.BOX_IDS.get(label + " Box", label.to_lower()))))
			if box.is_empty():
				continue
			if not off_map.has(box):
				off_map[box] = []
			if box == "odessa" and not OdessaBox.has_box(game.scenario) and not control.has(box):
				control[box] = "axis"
	state["offMap"] = off_map
	state["boxControl"] = control


static func _rail_cap_values(state: Dictionary, game: Dictionary) -> Dictionary:
	var runtime: Variant = game.get("runtime", {})
	var raw: Variant = (runtime as Dictionary).get("railCap", {}) if runtime is Dictionary else {}
	var out := {}
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		for raw_key: Variant in (raw as Dictionary).keys():
			out[str(raw_key)] = float((raw as Dictionary)[raw_key])
	else:
		var meta := _merged_scenario_meta(game)
		var values: Variant = meta.get("rail_cap_values", {})
		if values is Dictionary:
			var table: Dictionary = values
			if table.has("axis_t"):
				out["axis"] = float(table.get("axis_t", 0))
			if table.has("soviet_crimea_sp"):
				out["soviet_crimea"] = float(table.get("soviet_crimea_sp", 0))
			if table.has("soviet_taman_sp"):
				out["soviet_taman"] = float(table.get("soviet_taman_sp", 0))
		for fallback: String in ["axis", "soviet"]:
			if fallback == "axis" and not out.has("axis") and meta.has("rail_cap"):
				out["axis"] = 2.0
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	var factors: Variant = mods.get("railFactor", {}) if mods.get("railFactor") is Dictionary else {}
	if factors is Dictionary:
		for key: Variant in (factors as Dictionary).keys():
			if out.has(str(key)):
				out[str(key)] = float(out[str(key)]) * float((factors as Dictionary)[key])
	return out


static func _rail_cap_key(state: Dictionary, game: Dictionary, unit: Dictionary) -> String:
	var side := str(unit.get("side", ""))
	if side != "soviet":
		return side
	var raw: Variant = game.get("runtime", {})
	var cfg: Dictionary = (raw as Dictionary).get("railCap", {}) if raw is Dictionary and (raw as Dictionary).get("railCap") is Dictionary else {}
	if not (cfg.has("soviet_crimea") or cfg.has("soviet_taman")):
		return side
	var hex := MapData.normalize_hex(str(unit.get("hex", "")))
	if _is_taman_hex(game, hex):
		return "soviet_taman"
	return "soviet_crimea"


static func _reset_rail_cap(state: Dictionary, game: Dictionary) -> void:
	var reset := RailActions.plan_turn_reset(state, _rail_cap_values(state, game))
	if not reset.ok:
		return
	var sets: Dictionary = reset.value.patch.stateSets
	for key: Variant in sets.keys():
		state[key] = (sets[key] as Dictionary).duplicate(true)


static func _random_events_enabled(game: Dictionary) -> bool:
	var runtime: Variant = game.get("runtime", {})
	var cfg: Variant = (runtime as Dictionary).get("randomEvents", {}) if runtime is Dictionary else {}
	return cfg is Dictionary and bool((cfg as Dictionary).get("enabled", false))


static func _random_events_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("randomEvents", {})
	if not raw is Dictionary:
		raw = {"log": [], "last": {}, "counters": {}}
	var row: Dictionary = raw
	if not row.get("log") is Array:
		row["log"] = []
	if not row.get("last") is Dictionary:
		row["last"] = {}
	if not row.get("counters") is Dictionary:
		row["counters"] = {}
	state["randomEvents"] = row
	return row


static func _restore_anti_partisan_returns(state: Dictionary, turn: int) -> void:
	var rec := _random_events_state(state)
	var counters: Dictionary = rec.counters
	var raw_entries: Variant = counters.get("antiPartisanOffMap", [])
	if not raw_entries is Array:
		return
	var keep: Array = []
	var returned := 0
	for raw: Variant in (raw_entries as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		if int(entry.get("returnTurn", 0)) > turn:
			keep.append(entry)
			continue
		var unit_id := str(entry.get("unitId", ""))
		var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
		if bool(entry.get("partial", false)):
			if units.has(unit_id) and units[unit_id] is Dictionary:
				var unit: Dictionary = units[unit_id]
				unit["stepsLost"] = maxi(0, int(unit.get("stepsLost", 0)) - 1)
				unit["steps"] = int(unit.get("steps", 0)) + 1
				units[unit_id] = unit
		else:
			var piece: Variant = entry.get("piece", null)
			if piece is Dictionary and not units.has(unit_id):
				units[unit_id] = (piece as Dictionary).duplicate(true)
		state["units"] = units
		returned += 1
	counters["antiPartisanOffMap"] = keep
	rec["counters"] = counters
	state["randomEvents"] = rec


static func _anti_partisan_off_map(state: Dictionary, turn: int) -> bool:
	var rec := _random_events_state(state)
	var raw_entries: Variant = rec.counters.get("antiPartisanOffMap", [])
	if not raw_entries is Array:
		return false
	for raw: Variant in (raw_entries as Array):
		if raw is Dictionary and int((raw as Dictionary).get("returnTurn", 0)) > turn:
			return true
	return false


static func _reset_event_turn(state: Dictionary, turn: int) -> void:
	_restore_anti_partisan_returns(state, turn)
	var timers: Array = []
	for raw: Variant in (state.get("eventTimers", []) if state.get("eventTimers") is Array else []):
		if raw is Dictionary and int((raw as Dictionary).get("untilTurn", 0)) >= turn:
			timers.append((raw as Dictionary).duplicate(true))
	state["eventTimers"] = timers
	state["eventTurnMods"] = {"turn": turn}
	var markers: Array = []
	for raw_marker: Variant in (state.get("eventMarkers", []) if state.get("eventMarkers") is Array else []):
		if not raw_marker is Dictionary:
			continue
		var marker: Dictionary = raw_marker
		if marker.has("untilTurn") and int(marker.get("untilTurn", 0)) < turn:
			continue
		markers.append(marker.duplicate(true))
	state["eventMarkers"] = markers


static func _event_timer_active(state: Dictionary, kind: String, side: String, turn: int) -> bool:
	for raw: Variant in (state.get("eventTimers", []) if state.get("eventTimers") is Array else []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("kind", "")) == kind and str(row.get("side", "")) == side \
				and int(row.get("untilTurn", 0)) >= turn:
			return true
	return false


static func _roll_random_event(state: Dictionary, game: Dictionary, turn: int,
		previous_first: String) -> Dictionary:
	if not _random_events_enabled(game):
		return Result.success(null)
	var rec := _random_events_state(state)
	var first := Rng.roll_die(state.get("rng", {}))
	if not first.ok:
		return first
	state["rng"] = first.value.rng
	var first_face := int(first.value.value)
	var entry_row := {"turn": turn, "date": str(state.get("date", "")), "firstDie": first_face,
		"code": "", "title": "无事件", "detail": ""}
	if not RandomEvents.triggers(first_face):
		rec["last"] = entry_row
		(rec["log"] as Array).append(entry_row.duplicate(true))
		return Result.success(null)
	var second := Rng.roll_dice(state.get("rng", {}), 2)
	if not second.ok:
		return second
	state["rng"] = second.value.rng
	var faces: Array = second.value.value.faces
	var code := RandomEvents.code_from_dice(int(faces[0]), int(faces[1]))
	entry_row["code"] = code
	entry_row["dice"] = [int(faces[0]), int(faces[1])]
	var table_row := RandomEvents.entry(code)
	var era := RandomEvents.era_of_date(str(state.get("date", "")))
	entry_row["title"] = str(table_row.get("title", "随机事件 " + code))
	if not RandomEvents.available_for_era(code, era):
		entry_row["title"] = "无事件（%s 不适用）" % str(table_row.get("title", code))
		entry_row["detail"] = "年代不适用：" + era
		rec["last"] = entry_row
		(rec["log"] as Array).append(entry_row.duplicate(true))
		return Result.success(null)
	if code in ["32", "35", "36", "41", "46", "51"] and _anti_partisan_off_map(state, turn):
		entry_row["title"] = "无事件（%s）" % str(table_row.get("title", code))
		entry_row["detail"] = "反游击作战移除的轴心部队仍在场外，本事件按无事件处理"
		rec["last"] = entry_row
		(rec["log"] as Array).append(entry_row.duplicate(true))
		return Result.success(null)
	var outcome := _apply_random_event(state, game, code, turn, era, previous_first)
	if not outcome.ok:
		return outcome
	entry_row["detail"] = str(outcome.value.get("detail", ""))
	entry_row["noEvent"] = bool(outcome.value.get("noEvent", false))
	if bool(outcome.value.get("noEvent", false)):
		entry_row["title"] = "无事件（" + str(table_row.get("title", code)) + "）"
	rec["last"] = entry_row
	(rec["log"] as Array).append(entry_row.duplicate(true))
	return Result.success(null)


static func _event_result(detail: String, no_event: bool = false) -> Dictionary:
	return Result.success({"detail": detail, "noEvent": no_event})


static func _event_turn_mods(state: Dictionary) -> Dictionary:
	if not state.get("eventTurnMods") is Dictionary:
		state["eventTurnMods"] = {"turn": int(state.get("turn", 1))}
	return state.eventTurnMods


static func _event_add_air_replacement(state: Dictionary, side: String, count: int = 1) -> void:
	var replacements: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	var row: Dictionary = replacements.get(side, {}) if replacements.get(side) is Dictionary else {}
	row["air"] = int(row.get("air", 0)) + count
	replacements[side] = row
	state["replacements"] = replacements


static func _event_add_aircraft(state: Dictionary, game: Dictionary, side: String, ref: String) -> String:
	var def_id := _unit_id_by_name(game, ref)
	if def_id.is_empty():
		return ""
	var profile := _unit_profile_by_id(game, def_id)
	var serial := int(state.get("eventAirSerial", 0)) + 1
	state["eventAirSerial"] = serial
	var scenario_id := str(state.get("scenarioId", ""))
	var new_id := "%s:event_air:%d" % [scenario_id, serial]
	var bases := _available_airbase_hexes(state, side, game)
	var hex := str(bases[0]) if not bases.is_empty() else ""
	var piece := {"id": new_id, "definitionId": def_id, "unitId": def_id,
		"group": "event", "side": side, "ref": str(profile.get("name", ref)),
		"scenarioId": scenario_id, "active": true, "reduced": false}
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	if hex != "":
		piece["hex"] = hex
		piece["location"] = {"kind": "hex", "hex": hex}
	else:
		piece["location"] = {"kind": "box", "id": "novorossiysk"}
		_append_offmap_piece(state, "novorossiysk", piece.duplicate(true))
	aircraft[new_id] = piece
	state["aircraft"] = aircraft
	return new_id


static func _initial_reserve_markers(game: Dictionary) -> Dictionary:
	var meta := _merged_scenario_meta(game)
	var total := int(meta.get("reserve_markers", 0))
	var axis := int(meta.get("reserve_markers_axis", total))
	var soviet := int(meta.get("reserve_markers_soviet", total))
	return {"axis": maxi(0, axis), "soviet": maxi(0, soviet)}


static func _axis_reserve_base_cap(state: Dictionary, game: Dictionary) -> int:
	var ledger: Variant = state.get("reserveMarkers", null)
	if ledger is Dictionary and (ledger as Dictionary).has("axis"):
		return maxi(0, int((ledger as Dictionary).get("axis", 0)))
	return maxi(0, int(_initial_reserve_markers(game).get("axis", 0)))


static func _axis_reserve_cap(state: Dictionary, game: Dictionary) -> int:
	var cap := _axis_reserve_base_cap(state, game)
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	if int(mods.get("turn", 0)) == int(state.get("turn", 1)):
		cap = maxi(0, cap - int(mods.get("axisReservePenalty", 0)))
	return cap


static func _axis_reserve_hexes(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or not bool(unit.get("reserve", false)):
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex != "" and not out.has(hex):
			out.append(hex)
	out.sort()
	return out


static func _clear_reserve_hex(state: Dictionary, hex: String) -> int:
	var cleared := 0
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var raw: Variant = units[raw_id]
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or not bool(unit.get("reserve", false)):
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) != hex:
			continue
		unit["reserve"] = false
		units[raw_id] = unit
		cleared += 1
	state["units"] = units
	return cleared


static func _axis_reserve_candidate_hexes(state: Dictionary, game: Dictionary) -> Array:
	var occupied := _axis_reserve_hexes(state)
	var out: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or not _is_ground_combat(unit):
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex == "" or not MapData.hex_at(game.map, hex).get("on_map", false):
			continue
		if occupied.has(hex) or out.has(hex) or _port_enemy_zoc(state, game, hex, "axis"):
			continue
		out.append(hex)
	out.sort()
	return out


static func _simulcast_active(state: Dictionary) -> bool:
	var mods: Variant = state.get("eventTurnMods", {})
	if not mods is Dictionary:
		return false
	if not bool((mods as Dictionary).get("simulcast", false)):
		return false
	return int((mods as Dictionary).get("turn", 0)) == int(state.get("turn", 1))


static func _simulcast_skip_phases(state: Dictionary) -> Array:
	if not _simulcast_active(state):
		return []
	return [Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION]


static func _simulcast_forbidden(action: Dictionary) -> bool:
	var kind := str(action.get("type", ""))
	if kind in ["combat-roll", "overrun-roll", "barrage-fire", "naval-bombard", "naval-beach-assault"]:
		return true
	if kind == "air-mission":
		var mission := str(action.get("kind", action.get("mission", "")))
		return mission in ["barrage", "trainbusting", "interdiction", "strafing", "hip-shoot", "fighter-sweep"]
	return false


static func _trainbusting_markers(state: Dictionary) -> Array:
	var out: Array = []
	var raw_markers: Variant = state.get("markers", [])
	if raw_markers is Array:
		for raw: Variant in raw_markers:
			if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "trainbusting" \
					and str((raw as Dictionary).get("hex", "")) != "":
				out.append((raw as Dictionary).duplicate(true))
	var event_markers: Variant = state.get("eventMarkers", [])
	if event_markers is Array:
		for raw_event: Variant in event_markers:
			if not raw_event is Dictionary:
				continue
			var marker: Dictionary = raw_event
			if not str(marker.get("kind", "")) in ["interdiction", "trainbusting"]:
				continue
			if str(marker.get("hex", "")) == "":
				continue
			var row: Dictionary = marker.duplicate(true)
			row["kind"] = "trainbusting"
			out.append(row)
	return out


static func _event_refit_block_reason(state: Dictionary, base_hex: String) -> String:
	var mods: Variant = state.get("eventTurnMods", {})
	if not mods is Dictionary:
		return ""
	var turn := int(state.get("turn", 1))
	if int((mods as Dictionary).get("turn", 0)) != turn:
		return ""
	var pending: Variant = (mods as Dictionary).get("pendingPartisanAirbase", null)
	if pending is Dictionary and not bool((pending as Dictionary).get("resolved", false)):
		return "苏军须先选择游击队袭击的轴心机场（事件 46）"
	var blocked: Variant = (mods as Dictionary).get("noRefitHexes", [])
	if blocked is Array and (blocked as Array).has(MapData.normalize_hex(base_hex)):
		return "该机场本回合被游击队袭击，不可整备（事件 46）"
	return ""


static func _event_barrage_cost_adjust(state: Dictionary, side: String, setup: Dictionary) -> Dictionary:
	if side != "axis":
		return {}
	var mods: Variant = state.get("eventTurnMods", {})
	if not mods is Dictionary or int((mods as Dictionary).get("turn", 0)) != int(state.get("turn", 1)):
		return {}
	var discount: Variant = (mods as Dictionary).get("barrageDiscount", {})
	if not discount is Dictionary or int((discount as Dictionary).get("axis", 0)) <= 0:
		return {}
	var base_cost := maxi(0, int(setup.get("baseCost", 0)))
	var amount := mini(2, base_cost)
	return {"cost": base_cost - amount, "discount": amount}


static func _event_barrage_cost_consume(state: Dictionary, side: String, _setup: Dictionary) -> Dictionary:
	if side != "axis":
		return {}
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	if int(mods.get("turn", 0)) != int(state.get("turn", 1)):
		return {}
	var discount: Dictionary = mods.get("barrageDiscount", {}) if mods.get("barrageDiscount") is Dictionary else {}
	var left := int(discount.get("axis", 0))
	if left <= 0:
		return {}
	discount["axis"] = left - 1
	mods["barrageDiscount"] = discount
	return {"eventTurnMods": mods.duplicate(true)}


static func _partisan_airbase_hexes(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in (state.get("airBases", []) if state.get("airBases") is Array else []):
		if not raw is Dictionary:
			continue
		var base: Dictionary = raw
		if str(base.get("side", "")) != "axis":
			continue
		var hex := MapData.normalize_hex(str(base.get("hex", "")))
		if hex != "" and not out.has(hex):
			out.append(hex)
	for raw_plane: Variant in (state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}).values():
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if str(plane.get("side", "")) != "axis":
			continue
		var hex := MapData.normalize_hex(str(plane.get("hex", "")))
		if hex != "" and not out.has(hex):
			out.append(hex)
	out.sort()
	return out


static func _choose_partisan_airbase(state: Dictionary, action: Dictionary, _game: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return Result.failure("crimea:event-choice", "对局未开始")
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	var pending: Variant = mods.get("pendingPartisanAirbase", null)
	if not pending is Dictionary or bool((pending as Dictionary).get("resolved", false)) \
			or int((pending as Dictionary).get("turn", 0)) != int(state.get("turn", 1)):
		return Result.failure("crimea:event-choice", "当前没有待选的游击队袭机场事件")
	var hex := MapData.normalize_hex(str(action.get("hex", "")))
	if hex == "" or not _partisan_airbase_hexes(state).has(hex):
		return Result.failure("crimea:event-choice", "请选择一座轴心空军基地")
	var disabled := 0
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	for raw_id: Variant in aircraft.keys():
		var raw_plane: Variant = aircraft[raw_id]
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if MapData.normalize_hex(str(plane.get("hex", ""))) != hex:
			continue
		if plane.get("active", false) == true:
			disabled += 1
		plane["active"] = false
		aircraft[raw_id] = plane
	state["aircraft"] = aircraft
	var blocked: Array = (mods.get("noRefitHexes", []) as Array).duplicate() \
		if mods.get("noRefitHexes", []) is Array else []
	if not blocked.has(hex):
		blocked.append(hex)
	mods["noRefitHexes"] = blocked
	pending["resolved"] = true
	pending["hex"] = hex
	mods["pendingPartisanAirbase"] = pending
	state["eventTurnMods"] = mods
	return Result.success(state)


static func _apply_event_axis_reserve(state: Dictionary, action: Dictionary, game: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return Result.failure("crimea:event-choice", "对局未开始")
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	if int(mods.get("turn", 0)) != int(state.get("turn", 1)) or not bool(mods.get("axisFreeReserve", false)):
		return Result.failure("crimea:event-reserve", "本回合没有事件 62 的预备标记机会")
	if bool(mods.get("axisFreeReserveUsed", false)):
		return Result.failure("crimea:event-reserve", "事件 62 本回合已使用")
	StandardPhaseState.sync_cursor(state)
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT \
			or str(state.cursor.get("phasing", "")) != "soviet":
		return Result.failure("crimea:event-reserve", "事件 62 只能在苏军增援阶段放置")
	var hex := MapData.normalize_hex(str(action.get("hex", "")))
	if hex == "" or not _axis_reserve_candidate_hexes(state, game).has(hex):
		return Result.failure("crimea:event-reserve", "只能选择不在敌方 ZOC 内且无预备标记的轴心堆叠")
	var occupied := _axis_reserve_hexes(state)
	var cap := _axis_reserve_cap(state, game)
	var donor := ""
	if occupied.size() >= cap:
		for raw_hex: Variant in occupied:
			if str(raw_hex) != hex:
				donor = str(raw_hex)
				break
		if donor == "":
			return Result.failure("crimea:event-reserve", "没有可移用预备标记的堆叠")
		_clear_reserve_hex(state, donor)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units.keys():
		var raw: Variant = units[raw_id]
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) in ["aircraft", "naval", "landingCraft"]:
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) != hex:
			continue
		unit["reserve"] = true
		unit["released"] = false
		units[raw_id] = unit
	state["units"] = units
	mods["axisFreeReserveUsed"] = true
	state["eventTurnMods"] = mods
	return Result.success(state)


static func _apply_event_return_reserve(state: Dictionary, action: Dictionary, _game: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return Result.failure("crimea:event-choice", "对局未开始")
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	var pending: Variant = mods.get("axisReserveReturnPending", null)
	if not pending is Array or (pending as Array).is_empty():
		return Result.failure("crimea:event-reserve", "当前没有待移除的轴心预备标记")
	var hex := MapData.normalize_hex(str(action.get("hex", "")))
	if hex == "" or not (pending as Array).has(hex):
		return Result.failure("crimea:event-reserve", "请选择要移除预备标记的轴心堆叠")
	if _clear_reserve_hex(state, hex) <= 0:
		return Result.failure("crimea:event-reserve", "所选堆叠没有轴心预备标记")
	mods.erase("axisReserveReturnPending")
	state["eventTurnMods"] = mods
	return Result.success(state)


static func _event_remove_map_sp(state: Dictionary, side: String, sp: int) -> String:
	if sp <= 0:
		return ""
	var needed := sp * 4
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var total := 0
	for raw_key: Variant in dumps.keys():
		var row: Variant = dumps[raw_key]
		if row is Dictionary and str((row as Dictionary).get("side", "")) == side \
				and str((row as Dictionary).get("location", "")) == "hex":
			total += maxi(0, int((row as Dictionary).get("tokens", 0)))
	if total < needed:
		return ""
	var first_hex := ""
	for raw_key: Variant in dumps.keys():
		if needed <= 0:
			break
		var row: Variant = dumps[raw_key]
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		if str(entry.get("side", "")) != side or str(entry.get("location", "")) != "hex":
			continue
		var have := int(entry.get("tokens", 0))
		if have <= 0:
			continue
		var take := mini(have, needed)
		entry["tokens"] = have - take
		needed -= take
		if first_hex == "":
			first_hex = str(entry.get("hex", ""))
		if int(entry["tokens"]) <= 0:
			dumps.erase(raw_key)
	if needed <= 0:
		state["dumps"] = dumps
		return first_hex
	return ""


static func _event_place_hedgehog(state: Dictionary, game: Dictionary, side: String,
		level: int = 1) -> String:
	var hedgehogs: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
	for raw_hex: Variant in hedgehogs.keys():
		var row: Variant = hedgehogs[raw_hex]
		if row is Dictionary and int((row as Dictionary).get("level", 0)) == 1:
			var owner := str((row as Dictionary).get("side", ""))
			if owner == side or owner == "neutral":
				var hx := str(raw_hex)
				_record_hedgehog(state, hx, 2, owner)
				return hx
	var candidate := ""
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side:
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex == "" or not MapData.hex_at(game.map, hex).get("on_map", false) or hedgehogs.has(hex):
			continue
		candidate = hex
		break
	if candidate == "":
		for raw_hex: Variant in hedgehogs.keys():
			if not hedgehogs.has(raw_hex) and MapData.hex_at(game.map, str(raw_hex)).get("on_map", false):
				candidate = str(raw_hex)
				break
	if candidate == "":
		return ""
	_record_hedgehog(state, candidate, maxi(1, level), side)
	return candidate


static func _event_upgrade_werfer(state: Dictionary, game: Dictionary) -> bool:
	var new_def := _unit_id_by_name(game, "Ge 4 Werfer Rgt")
	if new_def.is_empty():
		return false
	var new_profile := _unit_profile_by_id(game, new_def)
	for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) != "axis":
			continue
		var profile := _unit_profile(game, unit)
		if str(profile.get("name", "")).contains("Werfer Bn") or str(unit.get("ref", "")).contains("Werfer Bn"):
			unit["unitId"] = new_def
			unit["definitionId"] = new_def
			unit["ref"] = str(new_profile.get("name", "Ge 4 Werfer Rgt"))
			state.units[raw_id] = Counter.ground(unit, new_profile)
			return true
	var dead: Array = state.get("deadPile", []) if state.get("deadPile") is Array else []
	for index in dead.size():
		var entry: Variant = dead[index]
		if not entry is Dictionary:
			continue
		var row: Dictionary = entry
		if str(row.get("ref", "")).contains("Werfer Bn"):
			row["unitId"] = new_def
			row["definitionId"] = new_def
			row["ref"] = str(new_profile.get("name", "Ge 4 Werfer Rgt"))
			dead[index] = row
			state["deadPile"] = dead
			return true
	return false


static func _event_marker_hexes(state: Dictionary, game: Dictionary, code: String, count: int) -> Array:
	var rail_pool: Array = []
	var land_pool: Array = []
	var coastal_pool: Array = []
	for raw_hex: Variant in game.map.hexes.keys():
		var hex := MapData.normalize_hex(str(raw_hex))
		var cell: Dictionary = MapData.hex_at(game.map, hex)
		if hex == "" or not cell.get("on_map", false):
			continue
		var terrain := str(cell.get("terrain", ""))
		if terrain in ["Blocked", "Kerch Strait"]:
			continue
		land_pool.append(hex)
		if _is_coastal_hex(game, hex) and terrain != "Sivash":
			coastal_pool.append(hex)
		for raw_next: Variant in MapData.neighbors_at(game.map, hex):
			if bool(MapData.edge_at(game.map, hex, str(raw_next)).get("rail_present", false)):
				if not rail_pool.has(hex):
					rail_pool.append(hex)
				break
	land_pool.sort()
	coastal_pool.sort()
	rail_pool.sort()
	var source: Array = coastal_pool if code == "33" else (rail_pool if not rail_pool.is_empty() else land_pool)
	var out: Array = []
	for i in mini(count, source.size()):
		out.append(str(source[i]))
	return out


static func _event_coastal_artillery(state: Dictionary, game: Dictionary, turn: int,
		counters: Dictionary) -> Dictionary:
	var all_ids: Array = []
	for raw_id: Variant in game.unitDefinitions.keys():
		var profile := _unit_profile_by_id(game, str(raw_id))
		if str(profile.get("type", "")) == "Coastal Arty Bn" \
				and str(profile.get("name", "")).begins_with("Ge KM "):
			all_ids.append(str(raw_id))
	all_ids.sort()
	var used: Array = counters.get("coastalArtilleryUsed", []) if counters.get("coastalArtilleryUsed") is Array else []
	var available: Array = []
	for id: String in all_ids:
		if not used.has(id):
			available.append(id)
	if available.is_empty():
		return _event_result("海岸炮兵 7 枚均已部署，转为无事件", true)
	var axis_ports: Array = []
	for raw_hex: Variant in (state.get("ports", {}) as Dictionary).keys():
		var port: Variant = state.ports[raw_hex]
		if port is Dictionary and str((port as Dictionary).get("control", "")) == "axis":
			axis_ports.append(MapData.normalize_hex(str(raw_hex)))
	axis_ports.sort()
	if axis_ports.is_empty():
		return _event_result("海岸炮兵：无轴心控制的港口，无法放置", true)
	var pick := Rng.pick_index(state.get("rng", {}), available.size())
	if not pick.ok:
		return pick
	state["rng"] = pick.value.rng
	var def_id := str(available[int(pick.value.value)])
	var profile := _unit_profile_by_id(game, def_id)
	var serial := int(counters.get("coastalArtillerySerial", 0)) + 1
	counters["coastalArtillerySerial"] = serial
	var scenario_id := str(state.get("scenarioId", ""))
	var unit_id := "%s:event_coastal:%d" % [scenario_id, serial]
	var port_hex := str(axis_ports[0])
	var piece := {"id": unit_id, "definitionId": def_id, "unitId": def_id,
		"group": "event", "side": "axis", "ref": str(profile.get("name", def_id)),
		"scenarioId": scenario_id, "hex": port_hex, "location": {"kind": "hex", "hex": port_hex}}
	var unit := Counter.ground(piece, profile)
	unit["coastalArtillery"] = true
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	units[unit_id] = unit
	state["units"] = units
	used.append(def_id)
	counters["coastalArtilleryUsed"] = used
	counters["coastalArtillery"] = {"side": "axis", "port": port_hex,
		"deployed": used.size(), "turn": turn}
	return _event_result("随机海岸炮兵 %s 置于轴心港口 %s（已部署 %d/%d）" % [
		str(profile.get("name", def_id)), port_hex, used.size(), all_ids.size()])


static func _event_anti_partisan(state: Dictionary, game: Dictionary, turn: int,
		counters: Dictionary) -> Dictionary:
	var eligible: Array = []
	for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var id := str(raw_id)
		var raw_unit: Variant = state.units[raw_id]
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "axis" or not bool(unit.get("combat", false)) \
				or not bool(unit.get("attackCapable", false)):
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) == "":
			continue
		var profile := _unit_profile(game, unit)
		var hint := (str(profile.get("type", "")) + " " + str(profile.get("name", ""))).to_lower()
		if hint.contains("police") or hint.contains("security") or hint.contains("sicherung"):
			continue
		eligible.append(id)
	eligible.sort()
	if eligible.is_empty():
		return _event_result("反游击作战：场上无合格轴心攻击单位可移除", true)
	var removed := 0
	var entries: Array = (counters.get("antiPartisanOffMap", []) as Array).duplicate() \
		if counters.get("antiPartisanOffMap", []) is Array else []
	var notes: Array = []
	for id: String in eligible:
		if removed >= 2:
			break
		if not (state.units as Dictionary).has(id):
			continue
		var piece: Dictionary = state.units[id]
		var normalized := _supply_unit(game, id, piece)
		var remaining := int(normalized.get("steps", 1))
		if remaining <= 0:
			continue
		while removed < 2 and remaining > 0:
			var die := Rng.roll_die(state.get("rng", {}))
			if not die.ok:
				return die
			state["rng"] = die.value.rng
			var turns_future := maxi(1, int(die.value.value))
			if remaining <= 1:
				var snapshot := piece.duplicate(true)
				(state.units as Dictionary).erase(id)
				entries.append({"unitId": id, "ref": str(piece.get("ref", id)), "partial": false,
					"piece": snapshot, "returnTurn": turn + turns_future, "turn": turn})
				notes.append("%s（第 %d 回合返场）" % [str(piece.get("ref", id)), turn + turns_future])
				remaining = 0
				removed += 1
				break
			piece["stepsLost"] = int(piece.get("stepsLost", 0)) + 1
			piece["steps"] = remaining - 1
			normalized["stepsLost"] = int(piece.get("stepsLost", 0))
			state.units[id] = piece
			entries.append({"unitId": id, "ref": str(piece.get("ref", id)), "partial": true,
				"returnTurn": turn + turns_future, "turn": turn})
			notes.append("%s 1 步（第 %d 回合返场）" % [str(piece.get("ref", id)), turn + turns_future])
			remaining -= 1
			removed += 1
	var parts: Array = counters.get("partisans", []) if counters.get("partisans") is Array else []
	var removed_partisan := false
	if not parts.is_empty():
		parts.remove_at(0)
		counters["partisans"] = parts
		removed_partisan = true
	counters["antiPartisanOffMap"] = entries
	counters["antiPartisan"] = {"steps": removed, "turn": turn}
	return _event_result("反游击作战：移除 %d 步（%s）；%s" % [
		removed, "；".join(notes),
		"移除 1 个 Partisan" if removed_partisan else "场上无 Partisan 可移除"])


static func _apply_random_event(state: Dictionary, game: Dictionary, code: String,
		turn: int, era: String, previous_first: String) -> Dictionary:
	var mods := _event_turn_mods(state)
	var rec := _random_events_state(state)
	var counters: Dictionary = rec.counters
	match code:
		"11":
			(state["eventTimers"] as Array).append({"kind": "sea_cap_halve", "side": "soviet",
				"untilTurn": turn + 2, "code": code})
			state["seaCap"] = _sea_cap_values(state, game)
			return _event_result("苏军 Sea Cap 本回合及后两回合减半")
		"12":
			var draw := Rng.roll_die(state.get("rng", {}))
			if not draw.ok:
				return draw
			state["rng"] = draw.value.rng
			var face := int(draw.value.value)
			var side := "axis" if face % 2 == 1 else "soviet"
			var box := "constanta" if side == "axis" else "novorossiysk"
			_place_supply_tokens(state, side, {"kind": "box", "box": box}, 2)
			return _event_result("掷 %d（%s）→ %s +2T（%s Box）" % [
				face, "奇" if face % 2 == 1 else "偶", "轴心" if side == "axis" else "苏军",
				"Constanta" if side == "axis" else "Novorossiysk"])
		"13":
			var ports: Array = []
			for raw_key: Variant in (state.get("ports", {}) as Dictionary).keys():
				ports.append(str(raw_key))
			ports.sort()
			if ports.is_empty():
				return _event_result("图上无港口可受水雷", true)
			var pick := Rng.pick_index(state.get("rng", {}), ports.size())
			if not pick.ok:
				return pick
			state["rng"] = pick.value.rng
			var port_hex := str(ports[int(pick.value.value)])
			var port_map: Dictionary = (state.get("ports", {}) as Dictionary).duplicate(true)
			var port_row: Dictionary = port_map.get(port_hex, {})
			port_row["hits"] = mini(4, int(port_row.get("hits", 0)) + 2)
			port_map[port_hex] = port_row
			state["ports"] = port_map
			return _event_result("随机港口 %s 受 2 点港口命中（现 %d）" % [
				port_hex, int(port_row.get("hits", 0))])
		"14":
			var hedgehogs: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var near_candidates: Array = []
			for raw_hex: Variant in hedgehogs.keys():
				var hx := str(raw_hex)
				if _hex_distance(game.map, hx, "10.04") <= 3:
					near_candidates.append(hx)
			near_candidates.sort()
			var hedge_note := ""
			var raised := false
			for raw_candidate: Variant in near_candidates:
				var hx := str(raw_candidate)
				var row: Variant = hedgehogs[hx]
				var prev_level := int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row)
				if prev_level >= 4:
					continue
				var owner := str((row as Dictionary).get("side", "soviet")) if row is Dictionary else "soviet"
				var next_level := mini(4, prev_level + 2)
				_record_hedgehog(state, hx, next_level, owner)
				hedge_note = "%s 的 Hedgehog 提升 2 级至 %d" % [hx, next_level]
				raised = true
				break
			if not raised:
				var target := ""
				var pool: Array = []
				for raw_map_hex: Variant in game.map.hexes.keys():
					var hx := MapData.normalize_hex(str(raw_map_hex))
					var cell: Dictionary = MapData.hex_at(game.map, hx)
					if hx != "" and cell.get("on_map", false) and _hex_distance(game.map, hx, "10.04") <= 3 \
							and not hedgehogs.has(hx):
						pool.append(hx)
				pool.sort()
				if not pool.is_empty():
					target = str(pool[0])
				if target != "":
					_record_hedgehog(state, target, 2, "soviet")
					hedge_note = "%s 放置 Level-2 Hedgehog" % target
				else:
					hedge_note = "塞瓦斯托波尔周边无可放置格"
			var flipped := false
			for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
				var unit: Dictionary = state.units[raw_id]
				if str(unit.get("side", "")) != "soviet":
					continue
				if str(unit.get("ref", "")).contains("BB Sevastopol") \
						or str(_unit_profile(game, unit).get("name", "")).contains("BB Sevastopol"):
					unit["reduced"] = true
					unit["damaged"] = true
					unit["vpExempt"] = true
					state.units[raw_id] = unit
					flipped = true
					break
			return _event_result("%s；BB Sevastopol %s（不计 VP）" % [
				hedge_note, "翻至受损面" if flipped else "未在图上/已受损"])
		"15":
			(state["eventMarkers"] as Array).append({"kind": "interdiction", "hex": "48.08",
				"side": "both", "turn": turn, "untilTurn": turn, "code": code})
			return _event_result("F48.08（Taman）放 Interdiction 标记，本回合第二玩家清理阶段移除")
		"16":
			counters["axisTamanSupply"] = int(counters.get("axisTamanSupply", 0)) + 2
			return _event_result("轴心空中索道容量 +2T（累计 %dT）：后续 Axis 收到的 SP 至多 2T 可放 Taman（F48.08，永久）" % \
				int(counters.get("axisTamanSupply", 0)))
		"21", "55", "56":
			var side := "axis" if code == "55" else "soviet"
			var hex := _event_place_hedgehog(state, game, side, 1)
			if hex == "":
				return _event_result("%s 筑垒：无可放置友方格" % ("轴心" if side == "axis" else "苏军"), true)
			return _event_result("%s 筑垒作业 → %s 放置/升级 Hedgehog" % [
				"轴心" if side == "axis" else "苏军", hex])
		"22":
			if era == "1941-42" and not bool(counters.get("su2Received", false)):
				counters["su2Received"] = true
				var id := _event_add_aircraft(state, game, "soviet", "Sov Su.2")
				return _event_result("苏军获得 Su.2%s" % ("（%s）" % id if id != "" else "（库内未找到，待核）"))
			_event_add_air_replacement(state, "soviet", 1)
			return _event_result("苏军本回合额外 +1 Air 补员")
		"23":
			var draw := Rng.roll_die(state.get("rng", {}))
			if not draw.ok:
				return draw
			state["rng"] = draw.value.rng
			var face := int(draw.value.value)
			var side := "axis" if face % 2 == 1 else "soviet"
			var replacements: Dictionary = state.get("replacements", {}) \
				if state.get("replacements") is Dictionary else {}
			var row: Dictionary = replacements.get(side, {}) if replacements.get(side) is Dictionary else {}
			row["pax"] = int(row.get("pax", 0)) + 1
			replacements[side] = row
			state["replacements"] = replacements
			return _event_result("掷 %d → %s +1 Pax" % [face, "轴心" if side == "axis" else "苏军"])
		"24":
			mods["simulcast"] = true
			return _event_result("本回合执行 Simulcast（跳过反应/战斗/进击阶段，禁止攻击性行动）")
		"25":
			_event_add_air_replacement(state, "axis", 1)
			return _event_result("轴心本回合额外 +1 Air 补员")
		"26":
			if previous_first in ["axis", "soviet"]:
				mods["forcedFirst"] = previous_first
				return _event_result("上一回合先手方（%s）本回合自动获先手" % previous_first)
			return _event_result("上一回合先手方未知，转为无事件", true)
		"31":
			if bool(counters.get("assaultBoat", false)):
				return _event_result("Assault Boat 已获得过，重复掷为无事件", true)
			counters["assaultBoat"] = true
			return _event_result("轴心获得 Assault Boat 标记（沿海格一次攻击主攻单位 +1 AR，不与 Hero 叠加）")
		"32":
			var marker_hexes := _event_marker_hexes(state, game, code, 2)
			for index in marker_hexes.size():
				(state["eventMarkers"] as Array).append({"kind": "interdiction",
					"hex": str(marker_hexes[index]), "side": "soviet", "turn": turn,
					"untilTurn": turn, "code": code, "index": index + 1})
			var removed_hex := _event_remove_map_sp(state, "axis", 1)
			mods["sovietCombatDrm"] = true
			return _event_result("苏军放 %d 个 Trainbusting/Interdiction（%s）；轴心%s；本回合苏军一次战斗掷骰可 ±1 DRM" % [
				marker_hexes.size(), "、".join(marker_hexes) if not marker_hexes.is_empty() else "无合法格",
				"图上移除 1 SP（%s）" % removed_hex if removed_hex != "" else "图上无 1 SP 可移除"])
		"33":
			var coastal_hexes := _event_marker_hexes(state, game, code, 2)
			for index in coastal_hexes.size():
				(state["eventMarkers"] as Array).append({"kind": "interdiction",
					"hex": str(coastal_hexes[index]), "side": "soviet", "turn": turn,
					"untilTurn": turn, "code": code, "index": index + 1,
					"restriction": "任意海岸格（不含 Sivash）"})
			return _event_result("苏军放 %d 个 Trainbusting/Interdiction（沿海 %s；不含 Sivash）" % [
				coastal_hexes.size(), "、".join(coastal_hexes) if not coastal_hexes.is_empty() else "无合法格"])
		"34":
			_event_add_air_replacement(state, "soviet", 1)
			return _event_result("苏军本回合额外 +1 Air 补员")
		"35", "36", "41":
			var draw := Rng.roll_die(state.get("rng", {}))
			if not draw.ok:
				return draw
			state["rng"] = draw.value.rng
			var face := int(draw.value.value)
			var count := 1 if face <= 3 else 2
			var partisans: Array = counters.get("partisans", []) if counters.get("partisans") is Array else []
			for index in count:
				partisans.append({"turn": turn, "code": code, "index": index + 1})
			counters["partisans"] = partisans
			return _event_result("掷 %d → 苏军可放 %d 个 Partisan" % [face, count])
		"42":
			var upgraded := _event_upgrade_werfer(state, game)
			if upgraded:
				return _event_result("8-2-3 Mot Werfer Bn 替换为 30-2-3 Mot Werfer Rgt（保留 Mode/标记）")
			return _event_result("场上/阵亡堆未找到 8-2-3 Werfer Bn，升级未执行", true)
		"43":
			if str(counters.get("reroll", "")) != "":
				return _event_result("Re-Roll 标记已在场上，重复掷为无事件", true)
			var draw := Rng.roll_die(state.get("rng", {}))
			if not draw.ok:
				return draw
			state["rng"] = draw.value.rng
			var face := int(draw.value.value)
			var side := "soviet" if face % 2 == 1 else "axis"
			counters["reroll"] = side
			return _event_result("掷 %d → %s 获得 Re-Roll 标记（可用于非先手骰重掷，用后交对手）" % [
				face, "苏军" if side == "soviet" else "轴心"])
		"44":
			var supply_drm: Dictionary = mods.get("supplyDrm", {}) if mods.get("supplyDrm") is Dictionary else {}
			var repl_drm: Dictionary = mods.get("replacementDrm", {}) if mods.get("replacementDrm") is Dictionary else {}
			supply_drm["soviet"] = int(supply_drm.get("soviet", 0)) - 1
			repl_drm["soviet"] = int(repl_drm.get("soviet", 0)) - 1
			mods["supplyDrm"] = supply_drm
			mods["replacementDrm"] = repl_drm
			return _event_result("本回合苏军补给表与变额增援掷骰 -1")
		"45":
			mods["axisSeaCapHalf"] = true
			state["seaCap"] = _sea_cap_values(state, game)
			return _event_result("本回合轴心 Sea Cap 减半（1943–44）")
		"46":
			mods["pendingPartisanAirbase"] = {"turn": turn, "resolved": false}
			var bases := _partisan_airbase_hexes(state)
			return _event_result("游击队袭击机场：苏军须选择一座轴心空军基地（可选 %s）；该基地飞机转 Inactive 且本回合不可 Refit" % (
				"、".join(bases) if not bases.is_empty() else "无可用轴心基地"))
		"51":
			var factors: Dictionary = mods.get("railFactor", {}) if mods.get("railFactor") is Dictionary else {}
			factors["axis"] = 0.5
			mods["railFactor"] = factors
			return _event_result("本回合仅轴心铁路运力减半（50%）")
		"52":
			var removed := _event_anti_partisan(state, game, turn, counters)
			return removed
		"53":
			var discount: Dictionary = {"axis": 2}
			mods["barrageDiscount"] = discount
			return _event_result("本回合轴心前两次炮兵炮击各减 2T（不论 Barrage Strength）")
		"54":
			mods["heroAvailable"] = true
			return _event_result("本回合赢得先手骰的玩家可选 1 个单位获得 +1 AR（第二玩家清理阶段移除）")
		"61":
			return _event_coastal_artillery(state, game, turn, counters)
		"62":
			mods["axisFreeReserve"] = true
			return _event_result("本回合苏军增援阶段，轴心可在任一非敌方 ZOC 轴心堆叠放置 1 个 Reserve 标记（无空闲时移用另一堆叠）")
		"63":
			mods["axisReservePenalty"] = 1
			var occupied := _axis_reserve_hexes(state)
			var cap_after := maxi(0, _axis_reserve_base_cap(state, game) - 1)
			if occupied.size() > cap_after:
				mods["axisReserveReturnPending"] = occupied.duplicate()
			state["eventTurnMods"] = mods
			return _event_result("本回合轴心可用 Reserve 标记少 1（%d→%d）%s" % [
				_axis_reserve_base_cap(state, game), cap_after,
				"；须立即选择移除 1 个预备标记：%s" % "、".join(occupied) if occupied.size() > cap_after else ""])
		"64":
			var trucks := int(counters.get("lendLeaseTrucks", 0))
			if trucks >= 2 or bool(counters.get("germansCapturedTruck", false)):
				return _event_result("Lend Lease 次数已达上限（1T/2T Truck）", true)
			counters["lendLeaseTrucks"] = trucks + 1
			var def_id := _unit_id_by_name(game, "Sov Truck")
			if def_id != "":
				var serial := int(state.get("eventTruckSerial", 0)) + 1
				state["eventTruckSerial"] = serial
				var piece := {"id": "%s:event_truck:%d" % [str(state.get("scenarioId", "")), serial],
					"definitionId": def_id, "unitId": def_id, "group": "event", "side": "soviet",
					"ref": "Sov Truck", "scenarioId": str(state.get("scenarioId", "")),
					"location": {"kind": "box", "id": "novorossiysk"},
					"points": float(trucks + 1)}
				_append_offmap_piece(state, "novorossiysk", piece)
			return _event_result("苏军获 %dT Truck 增援（Novorossiysk Box）" % (trucks + 1))
		"65":
			return _event_result("苏军潜艇（1943–44）威胁 Sevastopol–Constanta 护航；1941–42 视为无事件", true)
		"66":
			_place_supply_tokens(state, "axis", {"kind": "box", "box": "constanta"}, 4)
			counters["salvage"] = {"eq": 4, "sp": 1, "turn": turn}
			return _event_result("轴心额外获得 1 Eq4 与 1 SP（Constanta Box，4T）")
	return _event_result("未知随机事件 %s，按无事件处理" % code, true)


## §3.5b：滩头视为 1 SP LST 港（18.4f）；仅作为港口回调，不写入 state.ports。
static func _beachhead_port(state: Dictionary, hex: String) -> Dictionary:
	var beach: Variant = state.get("beachhead", null)
	if not beach is Dictionary:
		return {}
	var row: Dictionary = beach
	if str(row.get("status", "")) != "deployed":
		return {}
	if MapData.normalize_hex(str(row.get("hex", ""))) != MapData.normalize_hex(hex):
		return {}
	return {"hex": MapData.normalize_hex(hex), "lstPort": true, "control": str(row.get("side", "soviet")),
		"active": true, "region": "black-sea", "printedCapacitySp": 1.0, "hits": 0,
		"bombardable": false, "isBeachhead": true}


static func _is_water_cell(cell: Dictionary) -> bool:
	if cell.is_empty() or cell.get("on_map", false) != true:
		return false
	var terrain := str(cell.get("terrain", ""))
	var blocked := str(cell.get("blocked_kind", ""))
	if terrain in ["Blocked", "Kerch Strait"]:
		return blocked in ["sea", "kerch_strait", "sea_box"]
	return blocked == "sea"


static func _is_coastal_hex(game: Dictionary, hex: String) -> bool:
	var normalized := MapData.normalize_hex(hex)
	var cell := MapData.hex_at(game.map, normalized)
	if not cell.get("on_map", false) or _is_water_cell(cell):
		return false
	if str(cell.get("terrain", "")) in ["Sivash", "Spit"]:
		return false
	for raw: Variant in MapData.neighbors_at(game.map, normalized):
		if _is_water_cell(MapData.hex_at(game.map, str(raw))):
			return true
	return false


## §1.1a：亚速海＝刻赤海峡以北、不含锡瓦什湖的水域（专规 1.1a）；从捷姆留克港外水域
## 沿水格连通扩展并以刻赤海峡为屏障，避免将黑海（如安纳帕 F55.03 外海 F54.03）误判为亚速海。
static func _azov_water_hexes(game: Dictionary) -> Dictionary:
	if game.has("_azovWaterHexes") and game["_azovWaterHexes"] is Dictionary:
		return game["_azovWaterHexes"]
	var out := {}
	var map: Dictionary = game.get("map", {}) if game.get("map") is Dictionary else {}
	var neighbors: Dictionary = map.get("neighbors", {}) if map.get("neighbors") is Dictionary else {}
	var queue: Array = []
	var seed_hexes: Array = neighbors.get("55.09", []) if neighbors.get("55.09", []) is Array else []
	for raw: Variant in seed_hexes:
		var nxt := MapData.normalize_hex(str(raw))
		var cell := MapData.hex_at(map, nxt)
		if _is_water_cell(cell) and not _is_kerch_strait_cell(cell) and not out.has(nxt):
			out[nxt] = true
			queue.append(nxt)
	while not queue.is_empty():
		var cur := str(queue.pop_back())
		var around: Array = neighbors.get(cur, []) if neighbors.get(cur, []) is Array else []
		for raw: Variant in around:
			var nxt := MapData.normalize_hex(str(raw))
			if out.has(nxt):
				continue
			var cell := MapData.hex_at(map, nxt)
			if _is_water_cell(cell) and not _is_kerch_strait_cell(cell):
				out[nxt] = true
				queue.append(nxt)
	game["_azovWaterHexes"] = out
	return out


static func _is_kerch_strait_cell(cell: Dictionary) -> bool:
	if cell.is_empty():
		return false
	return str(cell.get("blocked_kind", "")) == "kerch_strait" \
		or str(cell.get("terrain", "")) == "Kerch Strait"


static func _is_azov_hex(game: Dictionary, hex: String) -> bool:
	return _azov_water_hexes(game).has(MapData.normalize_hex(hex))


## §3.5b/3.5c：滩头合法落点——苏军控制、海岸格、56 沿海集团军 HQ 十格内、非亚速海、
## 海峡未结冰且无敌方地面战斗单位占据；部署与捕获移位共用同一判据。
static func _beachhead_hex_legal(state: Dictionary, game: Dictionary, side: String, hex: String) -> bool:
	var normalized := MapData.normalize_hex(hex)
	if normalized == "" or side != "soviet":
		return false
	if Ports.era_of(str(state.get("date", ""))) != "1943-44":
		return false
	var control: Variant = state.get("control", {})
	if not control is Dictionary or str((control as Dictionary).get(normalized, "")) != side:
		return false
	if not _is_coastal_hex(game, normalized):
		return false
	var hq_hex := _hq56_hex(state)
	if hq_hex == "" or _hex_distance(game.map, normalized, hq_hex) > 10:
		return false
	if Ports.AZOV_PORTS.has(normalized) or _is_azov_hex(game, normalized):
		return false
	if _strait_frozen(game):
		return false
	if _enemy_ground_combat_at(state, side, normalized):
		return false
	return true


static func _is_ground_combat(unit: Dictionary) -> bool:
	if str(unit.get("carriedBy", "")) != "":
		return false
	if str(unit.get("navalKind", "")) != "" or str(unit.get("kind", "")) in ["naval", "landingCraft", "dukw", "lst", "aircraft", "plane"]:
		return false
	return bool(unit.get("combat", false))


static func _enemy_ground_combat_at(state: Dictionary, side: String, hex: String) -> bool:
	var target := MapData.normalize_hex(hex)
	var enemy := "axis" if side == "soviet" else "soviet"
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != enemy or not _is_ground_combat(unit):
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) == target:
			return true
	return false


## §3.5b：滩头部署格被敌方地面战斗单位进入（或经过）即被占，进入被占待选状态。
## 由苏军选择 relocate-beachhead（移至另一合法格）或 remove-beachhead（移除并计 9 回合）。
static func _check_beachhead_capture(state: Dictionary, path: Array = [], mover: Dictionary = {}) -> void:
	var beach: Variant = state.get("beachhead", null)
	if not beach is Dictionary:
		return
	var row: Dictionary = beach
	if str(row.get("status", "")) != "deployed":
		return
	var hex := MapData.normalize_hex(str(row.get("hex", "")))
	if hex == "":
		return
	var side := str(row.get("side", "soviet"))
	var captured := _enemy_ground_combat_at(state, side, hex)
	if not captured and not path.is_empty() and not mover.is_empty() \
			and _is_ground_combat(mover) and str(mover.get("side", "")) != side:
		for raw_hex: Variant in path:
			if MapData.normalize_hex(str(raw_hex)) == hex:
				captured = true
				break
	if not captured:
		return
	row["status"] = "displaced"
	row["displacedFrom"] = hex
	row["displacedTurn"] = int(state.get("turn", 1))
	state["beachhead"] = row


## §4.5a：港口是否处于敌方 ZOC（敌地面战斗单位在港口格或相邻格）。
static func _port_enemy_zoc(state: Dictionary, game: Dictionary, hex: String, side: String) -> bool:
	if side not in ["axis", "soviet"]:
		return false
	var enemy := "soviet" if side == "axis" else "axis"
	var zone: Array = [MapData.normalize_hex(hex)]
	for raw: Variant in MapData.neighbors_at(game.map, hex):
		zone.append(MapData.normalize_hex(str(raw)))
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != enemy or not _is_ground_combat(unit):
			continue
		if zone.has(MapData.normalize_hex(str(unit.get("hex", "")))):
			return true
	return false


## §4.5a：同格友军地面战斗单位抵消敌方 ZOC。
static func _port_zoc_negated(state: Dictionary, game: Dictionary, hex: String, side: String) -> bool:
	var target := MapData.normalize_hex(hex)
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side or not _is_ground_combat(unit):
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) == target:
			return true
	return false


## §3.5f + 18.1c：海域/沿海事实。舰船可在友方港口、滩头与三处通道进入沿海格。
static func _sea_facts_at(game: Dictionary, state: Dictionary, side: String, hex: String) -> Dictionary:
	var normalized := MapData.normalize_hex(hex)
	var cell := MapData.hex_at(game.map, normalized)
	if cell.is_empty() or not cell.get("on_map", false):
		return {}
	var water := _is_water_cell(cell)
	var coastal := _is_coastal_hex(game, normalized)
	var all_sea := water
	if coastal:
		var beach: Variant = state.get("beachhead", null)
		if beach is Dictionary and str((beach as Dictionary).get("status", "")) == "deployed" \
				and MapData.normalize_hex(str((beach as Dictionary).get("hex", ""))) == normalized \
				and str((beach as Dictionary).get("side", "")) == side:
			all_sea = true
		var ports: Variant = state.get("ports", {})
		if ports is Dictionary and (ports as Dictionary).get(normalized) is Dictionary:
			var port: Dictionary = (ports as Dictionary)[normalized]
			if str(port.get("control", "")) == side and port.get("active", false) == true:
				all_sea = true
		if Naval.COASTAL_PASSAGES.has(normalized):
			all_sea = true
	var terrains: Array = cell.get("terrains_present", []) if cell.get("terrains_present") is Array else []
	if terrains.is_empty():
		terrains = [str(cell.get("terrain", "Open"))]
	return {"terrain": "Sea" if water else str(cell.get("terrain", "Open")),
		"isAllSeaHex": all_sea, "isCoastalHex": coastal, "riverMouth": false,
		"terrainsPresent": terrains}


## §3.5c：战列舰、轻巡洋舰与黑海舰船不得进入亚速海。
static func _naval_move_refusal(state: Dictionary, _side: String, action: Dictionary, game: Dictionary) -> String:
	var unit: Variant = (state.get("units", {}) as Dictionary).get(str(action.get("unitId", "")), {})
	if not unit is Dictionary or str((unit as Dictionary).get("navalKind", "")) != "ship":
		return ""
	var ship: Dictionary = unit
	var forbidden: bool = str(ship.get("shipType", "")) in ["BB", "CL"] \
		or ship.get("blackSeaShip", false) == true \
		or str(ship.get("ref", "")).contains("Black Sea") or str(ship.get("name", "")).contains("Black Sea")
	if not forbidden:
		return ""
	var raw_path: Variant = action.get("path", action.get("hexes", []))
	var path: Array = raw_path if raw_path is Array else []
	if path.is_empty():
		var one := str(action.get("hex", action.get("target", action.get("location", ""))))
		if one != "":
			path = [one]
	for raw: Variant in path:
		var dest := MapData.normalize_hex(str(raw))
		if dest == "":
			continue
		if Ports.AZOV_PORTS.has(dest) or _is_azov_hex(game, dest):
			return "战列舰、轻巡洋舰与黑海舰船不得进入亚速海"
	return ""


static func _strait_frozen(game: Dictionary) -> bool:
	var meta: Dictionary = game.scenario.setup.get("meta", {}) if game.scenario.setup.get("meta") is Dictionary else {}
	var text := str(meta.get("kerch_strait", "")).to_lower()
	return text.contains("frozen") or text.contains("ice")


static func _beachhead_facts(state: Dictionary, game: Dictionary, side: String, hex: String) -> Dictionary:
	var beach: Variant = state.get("beachhead", {})
	var row: Dictionary = beach if beach is Dictionary else {}
	var hq_hex := _hq56_hex(state)
	var distance := 9999
	if hq_hex != "":
		distance = _hex_distance(game.map, hex, hq_hex)
	var control: Variant = state.get("control", {})
	var owner := str((control as Dictionary).get(hex, "")) if control is Dictionary else ""
	var phase_value := ""
	var cursor: Variant = state.get("cursor", {})
	if cursor is Dictionary:
		phase_value = str((cursor as Dictionary).get("phase", ""))
	if phase_value == "":
		phase_value = str(state.get("phase", ""))
	return {
		"side": side, "phase": phase_value, "era": Ports.era_of(str(state.get("date", ""))),
		"turn": int(state.get("turn", 1)), "readyTurn": int(row.get("readyTurn", 0)),
		"friendlyCoast": owner == side and _is_coastal_hex(game, hex),
		"distanceToCoastalFront": distance,
		"inAzov": Ports.AZOV_PORTS.has(hex) or _is_azov_hex(game, hex),
		"inFrozenStrait": _strait_frozen(game),
	}


## §3.5b：苏军在增援阶段于沿海方面军十格内友方海岸格部署滩头标记；被占时可选择移至另一合法格或移除。
static func _apply_beachhead(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var raw_beach: Variant = state.get("beachhead", {})
	if not raw_beach is Dictionary or (raw_beach as Dictionary).is_empty():
		return Result.failure("crimea:beachhead", "本剧本没有滩头标记")
	var beach: Dictionary = raw_beach
	var kind := str(action.type)
	if side != str(beach.get("side", "soviet")):
		return Result.failure("crimea:beachhead", "只有苏军可操作滩头标记")
	var status := str(beach.get("status", ""))
	if kind == "remove-beachhead":
		if status not in ["deployed", "displaced"]:
			return Result.failure("crimea:beachhead", "滩头标记当前未部署")
		beach.erase("displacedFrom")
		beach.erase("displacedTurn")
		beach["status"] = "ready"
		beach["hex"] = ""
		beach["removedTurn"] = int(state.get("turn", 1))
		beach["readyTurn"] = int(state.get("turn", 1)) + 9
		state["beachhead"] = beach
		return Result.success(state)
	if kind == "relocate-beachhead":
		if status != "displaced":
			return Result.failure("crimea:beachhead", "滩头标记未被敌军占据，无需移位")
		var relocate_hex := MapData.normalize_hex(str(action.get("hex", action.get("target", ""))))
		if relocate_hex.is_empty():
			return Result.failure("crimea:beachhead", "请选择沿海海岸格")
		if not _beachhead_hex_legal(state, game, side, relocate_hex):
			return Result.failure("crimea:beachhead", "仅可移至沿海方面军十格内苏军控制的非亚速海海岸格")
		beach.erase("displacedFrom")
		beach.erase("displacedTurn")
		beach["status"] = "deployed"
		beach["hex"] = relocate_hex
		beach["placedTurn"] = int(state.get("turn", 1))
		state["beachhead"] = beach
		return Result.success(state)
	if status == "deployed":
		return Result.failure("crimea:beachhead", "滩头标记已在 %s 部署" % str(beach.get("hex", "")))
	if status == "displaced":
		return Result.failure("crimea:beachhead", "滩头标记被占，须先选择移至另一合法格或移除")
	var hex := MapData.normalize_hex(str(action.get("hex", action.get("target", ""))))
	if hex.is_empty():
		return Result.failure("crimea:beachhead", "请选择沿海海岸格")
	var verdict := Naval.beachhead(_beachhead_facts(state, game, side, hex))
	if not bool(verdict.get("ok", false)):
		return Result.failure(str(verdict.get("code", "crimea:beachhead")),
			str(verdict.get("message", "无法在此部署滩头")))
	if not _beachhead_hex_legal(state, game, side, hex):
		return Result.failure("crimea:beachhead", "仅可部署在沿海方面军十格内苏军控制的非亚速海无敌军海岸格")
	beach["status"] = "deployed"
	beach["hex"] = hex
	beach["placedTurn"] = int(state.get("turn", 1))
	state["beachhead"] = beach
	return Result.success(state)


static func _standard_definitions(game: Dictionary) -> Dictionary:
	if game.has("_standardDefinitions"):
		return game["_standardDefinitions"]
	var definitions := {}
	for raw_id: Variant in game.unitDefinitions:
		var wrapper: Dictionary = game.unitDefinitions[raw_id]
		var profile: Dictionary = wrapper.get("profile", {}) if wrapper.get("profile") is Dictionary else {}
		if profile.is_empty():
			continue
		definitions[str(raw_id)] = StandardProfiles.definition(profile, {"id": str(raw_id),
			"category": str(profile.get("combat_category", wrapper.get("category", "")))})
	game["_standardDefinitions"] = definitions
	return definitions


static func _hex_distance(map: Dictionary, a: String, b: String) -> int:
	var first := MapData.hex_at(map, a)
	var second := MapData.hex_at(map, b)
	if first.is_empty() or second.is_empty():
		return 999
	var aq := int(first.get("col", 0))
	var ar := int(first.get("print_row", first.get("row", 0))) - int(floor(float(aq - 1) / 2.0))
	var bq := int(second.get("col", 0))
	var br := int(second.get("print_row", second.get("row", 0))) - int(floor(float(bq - 1) / 2.0))
	var q := aq - bq
	var r := ar - br
	return maxi(maxi(absi(q), absi(r)), absi(q + r))


static func _apply_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var options := _supply_options(state, side, game)
	match str(action.type):
		"supply-choose":
			return SupplyPhase.choose(state, side, MapData.normalize_hex(str(action.get("hex", ""))),
				str(action.get("source", "")), options)
		"supply-assign":
			var raw_losses: Variant = action.get("losses", {})
			if not raw_losses is Dictionary:
				return Result.failure("crimea:supply-assign", "步损分配格式无效")
			var losses := {}
			for raw_id: Variant in raw_losses:
				losses[str(raw_id)] = int((raw_losses as Dictionary)[raw_id])
			return SupplyPhase.assign(state, side, losses, options)
		"supply-recover":
			return SupplyPhase.recover(state, side, options)
		"supply-forage":
			return SupplyPhase.forage(state, side, str(action.get("hqId", "")), options)
		"complete-phase":
			return SupplyPhase.finish(state, side, options, _massive_assault_skips_reaction(state, side),
				_simulcast_skip_phases(state))
	return Result.failure("crimea:supply-command", "当前补给窗口不能执行该命令")


static func _supply_options(state: Dictionary, _side: String, game: Dictionary) -> Dictionary:
	var cache := {}
	var definitions := _supply_definitions(game)
	return {
		"errorNamespace": "crimea",
		"definitions": definitions,
		"cache": cache,
		"normalizeUnit": func(id: String, piece: Dictionary) -> Dictionary:
			return _supply_unit(game, id, piece),
		"networkFor": func(who: String) -> Variant:
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return cache[who],
		"paymentSources": func(unit: Dictionary, _amount: int = 0) -> Array:
			var who := str(unit.get("side", ""))
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return _payment_sources(state, unit, cache[who]),
		"unitStats": func(unit: Dictionary) -> Dictionary:
			return {"ar": int(unit.get("actionRating", 0))},
	}


static func _supply_definitions(game: Dictionary) -> Dictionary:
	var definitions := {}
	for raw_id: Variant in game.unitDefinitions:
		var wrapper: Dictionary = game.unitDefinitions[raw_id]
		if not wrapper.get("profile") is Dictionary:
			continue
		var profile: Dictionary = (wrapper["profile"] as Dictionary).duplicate(true)
		var range := _hq_throw_range(profile, "combat")
		if range > 0:
			profile["throwRange"] = range
		definitions[str(raw_id)] = profile
	return definitions


static func _supply_unit(game: Dictionary, id: String, piece: Dictionary) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	unit["id"] = id
	var def_id := str(unit.get("definitionId", unit.get("unitId", "")))
	unit["definitionId"] = def_id
	var profile := _unit_profile(game, unit)
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	unit["printedRe"] = printed_re
	unit["printedSteps"] = printed_steps
	unit["steps"] = maxi(0, printed_steps - int(unit.get("stepsLost", 0)))
	var reduced := bool(unit.get("reduced", false))
	var mode := "move" if str(unit.get("mode", "combat")) == "move" or reduced else "combat"
	if not unit.has("name"):
		unit["name"] = str(profile.get("name", def_id))
	unit["actionRating"] = 0 if _is_hq_profile(profile) else _action_rating(profile, mode)
	return unit


static func _is_hq_profile(profile: Dictionary) -> bool:
	return Rebuild.is_hq(profile)


static func _action_rating(profile: Dictionary, mode: String) -> int:
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("AR", ""))
	return int(raw) if raw.is_valid_int() else 0


static func _hq_throw_range(profile: Dictionary, mode: String) -> int:
	var kind := str(profile.get("type", ""))
	if kind == "Front":
		return 0
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("hq_range", ""))
	if raw.is_valid_int():
		return int(raw)
	if raw.contains("-") and raw.get_slice("-", 0).is_valid_int():
		return int(raw.get_slice("-", 0))
	var radius: Variant = profile.get("command_radius", 0)
	if _is_hq_profile(profile) and (radius is int or radius is float):
		return int(radius)
	return 0


## 专规 §2.1a / §3.1a / §1.4b：有铁路端头剧本（05/06/07）按日期、4th Ukr 到场与控制格取固定补给源；
## 其余剧本沿用印刷准入（meta.supply_source / 03 刻赤港）。
static func _supply_sources(state: Dictionary, side: String, game: Dictionary) -> Array:
	var meta: Dictionary = _merged_scenario_meta(game)
	var sources: Array = []
	if RailGauge.meta_declares_railheads(meta):
		var control: Variant = state.get("control", {})
		var ice: Variant = state.get("ice", {})
		var facts := {
			"side": side,
			"date": str(state.get("date", "")),
			"fourthUkrainianFrontArrived": _axis_fourth_ukr_arrived(state, game),
			"northByFrontArrival": FourthUkrainian.has_flow(game.scenario),
			"controlsSevastopol": control is Dictionary and str((control as Dictionary).get("10.04", "")) == "axis",
			"straitFrozen": ice is Dictionary and bool((ice as Dictionary).get("frozen", false)),
			"tamanRailConnected": control is Dictionary \
				and str((control as Dictionary).get("48.08", "")) == "axis" \
				and (str((control as Dictionary).get("45.10", "")) == "axis" \
					or str((control as Dictionary).get("44.09", "")) == "axis"),
		}
		sources = Supply.fixed_sources(_supply_calendar(game), facts)
	else:
		if side == "axis":
			var printed := str(meta.get("supply_source", ""))
			if not printed.is_empty():
				sources.append(MapData.normalize_hex(printed))
			else:
				sources.append_array(["36.35", "7.34"])
		else:
			sources.append_array(["59.01", "62.02"])
			## 03：图上苏方以刻赤港 F45.10 为追溯锚点（海运容量与港口修复归 P4）。
			if int(meta.get("scenario", 0)) == 3:
				sources.append(MapData.normalize_hex("F45.10"))
	var extra: Variant = game.runtime.get("extraSupplySources", {})
	if extra is Dictionary and (extra as Dictionary).get(side) is Array:
		for raw_extra: Variant in (extra as Dictionary)[side]:
			sources.append(str(raw_extra))
	var result: Array = []
	for raw_hex: Variant in sources:
		var hex := MapData.normalize_hex(str(raw_hex))
		if not hex.is_empty() and not result.has(hex):
			result.append(hex)
	return result


static func _supply_calendar(game: Dictionary) -> Dictionary:
	if game.has("_supplyCalendar"):
		return game["_supplyCalendar"]
	var rules := JsonFile.read(Catalog.ROOT + "data/rules.json")
	var calendar: Dictionary = {}
	if rules.ok:
		var doc: Variant = rules.value.document
		if doc is Dictionary and (doc as Dictionary).get("supplyCalendar") is Dictionary:
			calendar = (doc["supplyCalendar"] as Dictionary).duplicate(true)
	game["_supplyCalendar"] = calendar
	return calendar


## 专规 §3.1a / §2.1a + §1.1d：按当前控制图与盘面事实列出可作为补给源的本方控制港口格。
static func _port_supply_sources(state: Dictionary, side: String, game: Dictionary) -> Array:
	var out: Array = []
	var control_now: Variant = state.get("control", {})
	if not control_now is Dictionary:
		return out
	var candidates: Array = []
	if side == "soviet":
		candidates = Victory.port_hexes(game)
	elif side == "axis":
		var ice: Variant = state.get("ice", {})
		var frozen: bool = ice is Dictionary and bool((ice as Dictionary).get("frozen", false))
		var both_shores: bool = str((control_now as Dictionary).get("48.08", "")) == "axis" \
			and (str((control_now as Dictionary).get("45.10", "")) == "axis" \
				or str((control_now as Dictionary).get("44.09", "")) == "axis")
		candidates = Ports.axis_supply_sources(control_now, str(state.get("date", "")),
			{"straitFrozen": frozen, "controlsBothShores": both_shores})
	for raw_port: Variant in candidates:
		var port_hex := MapData.normalize_hex(str(raw_port))
		if port_hex != "" and str((control_now as Dictionary).get(port_hex, "")) == side \
				and not out.has(port_hex):
			out.append(port_hex)
	return out


static func _supply_network(state: Dictionary, side: String, game: Dictionary,
		sources_override: Array = []) -> RefCounted:
	var map: Dictionary = game.map
	var sources: Array = []
	if not sources_override.is_empty():
		sources = sources_override
	else:
		sources = _supply_sources(state, side, game).duplicate()
		## 克里米亚 3.1a / 2.1a（1.1d）：本方控制且符合专规门槛的港口格也是补给源。
		for port_hex: String in _port_supply_sources(state, side, game):
			if not sources.has(port_hex):
				sources.append(port_hex)
	## 通规 §13.1a：DG 不影响 HQ 特殊功能，DG HQ 仍按正常范围投送补给。
	var hqs: Array = []
	for raw_piece: Variant in state.units.values():
		if not raw_piece is Dictionary:
			continue
		var unit: Dictionary = raw_piece
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if str(unit.get("side", "")) != side or hex.is_empty() \
				or not MapData.hex_at(map, hex).get("on_map", false):
			continue
		var profile := _unit_profile(game, unit)
		var range := _hq_throw_range(profile, str(unit.get("mode", "combat")))
		if range > 0:
			hqs.append({"id": str(unit.get("id", "")), "hex": hex,
				"throwRange": range, "mobility": "wheel"})
	## §13.3c/13.3h + 克里米亚 §1.2a：卸车节点仅认本方控制格；敌方控制格不能作为铁路节点。
	var controlled: Array = []
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		for raw_hex: Variant in (control as Dictionary).keys():
			var hex := MapData.normalize_hex(str(raw_hex))
			if str((control as Dictionary)[raw_hex]) == side \
					and MapData.hex_at(map, hex).get("on_map", false):
				controlled.append(hex)
	var broad_gauge: Variant = _rail_gauge_broad(state, game)
	var context := {
		"state": state,
		"side": side,
		"board": {"neighbors": map.neighbors},
		"hasHex": func(hex: String) -> bool:
			return MapData.hex_at(map, hex).get("on_map", false),
		"neighborsOf": func(hex: String) -> Array:
			return MapData.neighbors_at(map, hex),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			return Terrain.dry_movement_cost(map, from, to, mobility),
		"detrainable": func(hex: String) -> bool:
			return _detrainable_hex(map, hex),
		"roadCanTrace": func(from: String, to: String) -> bool:
			return _edge_line_open(map, side, from, to, false, broad_gauge),
		"railCanTrace": func(from: String, to: String) -> bool:
			return _edge_line_open(map, side, from, to, true, broad_gauge),
		"sources": sources,
		"controlled": controlled,
		"headquarters": hqs,
		"extenders": [],
	}
	return SupplyNetworkActions.build(context)


static func _scenario_meta(game: Dictionary) -> Dictionary:
	return game.scenario.setup.get("meta", {}) if game.scenario.setup.get("meta") is Dictionary else {}


## 剧本 03：场景边界外的空军基地整备免费（air_refit_outside_boundary=free）。
static func _air_refit_free(game: Dictionary, base_hex: String) -> bool:
	var meta := _scenario_meta(game)
	if str(meta.get("air_refit_outside_boundary", "")) != "free":
		return false
	return _outside_ground_bounds(game, base_hex)


static func _outside_ground_bounds(game: Dictionary, hex: String) -> bool:
	var normalized := MapData.normalize_hex(hex)
	var cell := MapData.hex_at(game.map, normalized)
	if not cell.get("on_map", false):
		return true
	return not _in_ground_bounds(game, cell)


static func _era_for_date(date: String) -> String:
	var year := int(date.substr(0, 4)) if date.length() >= 4 and date.substr(0, 4).is_valid_int() else 0
	return "1941-42" if year <= 1942 else "1943-44"


static func _aircraft_model(profile: Dictionary) -> String:
	var raw := str(profile.get("name", "")).strip_edges()
	for prefix: String in ["Ge ", "Rum ", "Sov "]:
		if raw.begins_with(prefix):
			raw = raw.substr(prefix.length()).strip_edges()
			break
	return raw


static func _operations_calendar(game: Dictionary) -> Dictionary:
	if game.has("_operationsCalendar"):
		return game["_operationsCalendar"]
	var rules := JsonFile.read(Catalog.ROOT + "data/rules.json")
	var calendar: Dictionary = {}
	if rules.ok:
		var doc: Variant = rules.value.document
		if doc is Dictionary and (doc as Dictionary).get("operationsCalendar") is Dictionary:
			calendar = (doc["operationsCalendar"] as Dictionary).duplicate(true)
	game["_operationsCalendar"] = calendar
	return calendar


## 克里米亚 v1.1 §2.2：把 L1 细节补成规则层需要的事实，再交 Command.air_refusal。
static func _air_mission_refusal(state: Dictionary, state_for_actions: Dictionary, game: Dictionary,
		details: Dictionary) -> Variant:
	var facts: Dictionary = details.duplicate(true)
	var weather_now: Dictionary = state.get("weather", {}) if state.get("weather") is Dictionary else {}
	facts["airWeather"] = str(weather_now.get("flight", facts.get("airWeather", "")))
	facts["phasing"] = str(state_for_actions.get("phasing", state.get("phasing", "")))
	var date := str(state.get("date", ""))
	facts["date"] = date
	facts["era"] = _era_for_date(date)
	var units: Dictionary = state_for_actions.get("units", {}) if state_for_actions.get("units") is Dictionary else {}
	var target := MapData.normalize_hex(str(details.get("target", "")))
	var models: Array = []
	var nations: Array = []
	var min_distance := INF
	var regrouping := false
	var torpedo := true
	for raw_id: Variant in details.get("aircraftIds", []):
		var plane: Dictionary = units.get(str(raw_id), {}) if units.get(str(raw_id)) is Dictionary else {}
		var profile: Dictionary = _unit_profile(game, plane)
		models.append(_aircraft_model(profile))
		nations.append(str(profile.get("nation", "")))
		var abilities: Variant = profile.get("abilities", [])
		if not (abilities is Array and (abilities as Array).has("torpedo")):
			torpedo = false
		if bool(plane.get("regrouping", false)):
			regrouping = true
		var base_hex := str(plane.get("hex", ""))
		if not base_hex.is_empty() and not target.is_empty():
			min_distance = minf(min_distance, float(_hex_distance(game.map, base_hex, target)))
	facts["aircraftType"] = models[0] if models.size() == 1 else ("__mixed__" if not models.is_empty() else "")
	facts["isGerman"] = not nations.is_empty() and nations.all(func(n: Variant) -> bool: return str(n) == "Ge")
	facts["torpedo"] = torpedo and not models.is_empty()
	facts["distanceFromBase"] = 0.0 if min_distance == INF else min_distance
	facts["commandDistance"] = 0.0
	facts["mixedAirArmies"] = false
	facts["regroupingAircraft"] = regrouping
	facts["targetKind"] = "air-base" if state.get("openingAirbases", {}).has(target) else ""
	facts["groundCargo"] = str(details.get("kind", "")) == "air_drop"
	return Command.air_refusal(facts, _operations_calendar(game))


## 剧本 03：轴心海岸炮击支援（每局一次；第 1 回合 +2 DRM，第 2 回合起 +1 DRM；守方须在海岸格，
## 不得用于 Kerch 半岛北岸；须在战斗掷骰声明时显式选择 useCoastalDrm）。
static func _combat_modifier(state: Dictionary, side: String, game: Dictionary,
		setup: Dictionary) -> Variant:
	var meta := _scenario_meta(game)
	var options: Dictionary = setup.get("options", {}) if setup.get("options") is Dictionary else {}
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	var total := 0
	var row_drm := 0
	var state_sets := {}
	var turn := int(state.get("turn", 1))
	if options.has("eventCombatDrm"):
		if side != "soviet" or not bool(mods.get("sovietCombatDrm", false)):
			return {"error": {"code": "crimea:event-combat-drm",
				"message": "本回合没有可用的游击队战斗 DRM（事件 32）"}}
		if int(state.get("eventCombatDrmUsedTurn", 0)) == turn:
			return {"error": {"code": "crimea:event-combat-drm",
				"message": "本回合游击队战斗 DRM 已使用一次"}}
		var value := int(options.eventCombatDrm)
		if value != 1 and value != -1:
			return {"error": {"code": "crimea:event-combat-drm",
				"message": "游击队战斗 DRM 只能为 +1 或 -1"}}
		row_drm += value
		state_sets["eventCombatDrmUsedTurn"] = turn
	if bool(options.get("useHero", false)):
		if not bool(mods.get("heroAvailable", false)):
			return {"error": {"code": "crimea:event-hero", "message": "本回合没有 Hero 标记可用"}}
		var winner := str((state.get("initiative", {}) as Dictionary).get("winner", ""))
		if winner != side:
			return {"error": {"code": "crimea:event-hero",
				"message": "Hero 仅限赢得本回合先手骰的玩家使用"}}
		if int(state.get("heroUsedTurn", 0)) == turn:
			return {"error": {"code": "crimea:event-hero", "message": "本回合 Hero 已使用"}}
		total += 1
		state_sets["heroUsedTurn"] = turn
	if bool(options.get("useAssaultBoat", false)):
		var rec := _random_events_state(state)
		if side != "axis" or not bool((rec.counters as Dictionary).get("assaultBoat", false)):
			return {"error": {"code": "crimea:event-assault-boat",
				"message": "轴心没有可用的 Assault Boat 标记"}}
		if bool(options.get("useHero", false)):
			return {"error": {"code": "crimea:event-assault-boat",
				"message": "Assault Boat（+1 AR）不可与 Hero（+1 AR）叠加"}}
		var hex := MapData.normalize_hex(str(setup.get("hex", "")))
		if not _is_coastal_hex(game, hex):
			return {"error": {"code": "crimea:event-assault-boat",
				"message": "Assault Boat 只能用于对沿海格的攻击"}}
		total += 1
		var next_rec: Dictionary = rec.duplicate(true)
		(next_rec.counters as Dictionary)["assaultBoat"] = false
		state_sets["randomEvents"] = next_rec
	if meta.has("axis_coastal_drm") and bool(options.get("useCoastalDrm", false)):
		if side != "axis":
			return {"error": {"code": "crimea:coastal-drm", "message": "海岸炮击支援仅限轴心方在战斗声明时使用"}}
		if setup.has("defenders"):
			var defending: Array = setup.get("defenders", []) if setup.get("defenders") is Array else []
			if defending.is_empty() or not defending.any(func(row: Variant) -> bool:
					return row is Dictionary and str((row as Dictionary).get("side", "")) != side):
				return {"error": {"code": "crimea:coastal-drm", "message": "海岸炮击支援须用于对敌方守方的战斗"}}
		if bool(state.get("axisCoastalDrmUsed", false)):
			return {"error": {"code": "crimea:coastal-drm", "message": "海岸炮击支援每局只能使用一次"}}
		var hex := MapData.normalize_hex(str(setup.get("hex", "")))
		if not _coastal_drm_hex(game, hex):
			return {"error": {"code": "crimea:coastal-drm",
				"message": "海岸炮击支援仅限守方位于海岸格（不含 Kerch 半岛北岸）"}}
		total += 2 if turn == 1 else 1
		state_sets["axisCoastalDrmUsed"] = true
		state_sets["axisCoastalDrmTurn"] = turn
	if not state_sets.is_empty() or row_drm != 0:
		var out := {"drm": total, "stateSets": state_sets}
		if row_drm != 0:
			out["combatDrm"] = row_drm
		return out
	return total


static func _is_sea_cell(game: Dictionary, cell: Dictionary) -> bool:
	if cell.get("on_map", false) and str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return true
	return str(cell.get("blocked_kind", "")) in ["sea", "kerch_strait", "sea_box"]


static func _coastal_drm_hex(game: Dictionary, hex: String) -> bool:
	var cell := MapData.hex_at(game.map, hex)
	if not cell.get("on_map", false) or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	var row := int(cell.get("print_row", cell.get("row", 0)))
	var col := int(cell.get("col", 0))
	var coastal := false
	var north_shore := false
	for raw_neighbor: Variant in MapData.neighbors_at(game.map, hex):
		var neighbor := MapData.normalize_hex(str(raw_neighbor))
		var other := MapData.hex_at(game.map, neighbor)
		var sea := _is_sea_cell(game, other) or str(MapData.edge_at(game.map, hex, neighbor).get("edge_terrain", "")) == "blocked" \
			and str(MapData.edge_at(game.map, hex, neighbor).get("blocked_kind", "")) in ["sea", "kerch_strait", "sea_box"]
		if not sea:
			continue
		coastal = true
		if col <= 45 and int(other.get("print_row", other.get("row", 0))) > row:
			north_shore = true  # 更高 print_row 一侧为北（Azov）；col>45 属 Taman 不计
	return coastal and not north_shore


## 剧本 03：轴心铁路端点每回合可向 Kerch 推进一步，新格不得邻近苏军战斗单位。
static func _advance_railhead(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var head: Variant = state.get("railhead", null)
	if not head is Dictionary:
		return Result.failure("crimea:railhead", "本剧本没有可推进的铁路端点")
	var head_row: Dictionary = head
	if str(head_row.get("side", "")) != side:
		return Result.failure("crimea:railhead", "铁路端点只能由其所属一方推进")
	if str(state.cursor.phase) != Phase.MOVEMENT:
		return Result.failure("crimea:railhead", "铁路端点只能在移动阶段推进")
	if int(head_row.get("turn", 0)) == int(state.get("turn", 1)):
		return Result.failure("crimea:railhead", "铁路端点本回合已推进")
	var current := MapData.normalize_hex(str(head_row.get("hex", "")))
	var kerch := MapData.normalize_hex("F45.10")
	var current_distance := _hex_distance(game.map, current, kerch)
	var next_hex := ""
	var best_distance := current_distance
	var best_rail := false
	for raw_neighbor: Variant in MapData.neighbors_at(game.map, current):
		var neighbor := MapData.normalize_hex(str(raw_neighbor))
		if neighbor.is_empty() or _outside_ground_bounds(game, neighbor):
			continue
		var distance := _hex_distance(game.map, neighbor, kerch)
		if distance >= current_distance:
			continue
		var near_soviet := false
		for raw_piece: Variant in state.units.values():
			if not raw_piece is Dictionary:
				continue
			var unit: Dictionary = raw_piece
			if str(unit.get("side", "")) != "soviet" or not bool(unit.get("combat", false)):
				continue
			var unit_hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if not unit_hex.is_empty() and _hex_distance(game.map, neighbor, unit_hex) <= 1:
				near_soviet = true
				break
		if near_soviet:
			continue
		var rail := bool(MapData.edge_at(game.map, current, neighbor).get("rail_present", false))
		if distance < best_distance or (distance == best_distance and rail and not best_rail):
			best_distance = distance
			best_rail = rail
			next_hex = neighbor
	if next_hex.is_empty():
		return Result.failure("crimea:railhead", "铁路端点无可向 Kerch 推进且不邻接苏军战斗单位的下一格")
	head_row["hex"] = next_hex
	head_row["turn"] = int(state.get("turn", 1))
	state["railhead"] = head_row
	return Result.success(state)


## 克里米亚 §1.4a–b：塔曼（48.08）与刻赤（45.10）/卡梅什布伦（44.09）间永久渡轮。
## 每回合每条航线 2 个单位名额；货载须在移动模式、从端点开始且未移动，渡运后停止移动。
static func _ferry_move(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if str(state.cursor.phase) != Phase.MOVEMENT:
		return Result.failure("crimea:kerch-phase", "刻赤渡轮仅用于移动阶段")
	var unit_id := str(action.get("unitId", ""))
	var unit: Variant = state.get("units", {}).get(unit_id, null)
	if not unit is Dictionary:
		return Result.failure("crimea:kerch-unit", "请选择要渡运的单位")
	var piece: Dictionary = unit
	if str(piece.get("side", "")) != side:
		return Result.failure("crimea:kerch-unit", "只能渡运本方单位")
	var from := MapData.normalize_hex(str(piece.get("hex", "")))
	var to := MapData.normalize_hex(str(action.get("to", "")))
	var profile := _unit_profile(game, piece)
	var turn := int(state.get("turn", 1))
	var ledger: Variant = state.get("kerchLedger", {})
	if not ledger is Dictionary:
		return Result.failure("crimea:kerch-ledger", "渡轮台账尚未初始化")
	var ice: Variant = state.get("ice", {})
	var frozen: bool = ice is Dictionary and bool((ice as Dictionary).get("frozen", false))
	var spent: Dictionary = state.get("spent", {}) if state.get("spent", {}) is Dictionary else {}
	var line_enemy_zoc := _ferry_route_in_enemy_zoc(state, game, side, from, to)
	## §1.4a：运输点（TP）恒为 Move 模式，可载货渡运；所载 SP 受接收港容量与单向限制。
	var is_tp := _is_transport_point_piece(piece)
	var cargo_t := int(piece.get("cargo", 0)) if is_tp else 0
	var receiving_capacity_t := 0
	if is_tp:
		var port_row: Variant = (state.get("ports", {}) as Dictionary).get(to, {}) \
			if state.get("ports", {}) is Dictionary else {}
		if port_row is Dictionary and not (port_row as Dictionary).is_empty():
			receiving_capacity_t = int(roundf(NavalPorts.port_capacity_t(port_row)))
	var planned := Kerch.ferry({
		"from": from, "to": to, "phase": str(state.cursor.phase), "operation": "transport",
		"frozen": frozen, "blockedTerminus": _ferry_blocked(state, game, side, from)
			or _ferry_blocked(state, game, side, to),
		"startsAtTerminus": from == Kerch.TAMAN or Kerch.WEST_BANKS.has(from),
		"movedBefore": spent.has(unit_id), "turn": turn,
		"kind": "transportPoint" if is_tp else "unit",
		"mode": "move" if is_tp else str(piece.get("mode", "combat")),
		"frontHq": str(profile.get("type", "")) == "Front",
		"supplyT": cargo_t, "receivingCapacityT": receiving_capacity_t,
		"lineEnemyZoc": line_enemy_zoc,
	}, ledger)
	if not planned.ok:
		return planned
	var risk_roll := 0
	if bool(planned.value.get("riskRoll", false)):
		var rolled := Rng.roll_die(state.rng)
		if not rolled.ok:
			return rolled
		risk_roll = int(rolled.value.value)
		state.rng = rolled.value.rng
	state["kerchLedger"] = planned.value.ledger
	piece["hex"] = to
	_claim_detrainable(state, game, piece, to)
	var lost_step := 0
	var lost_tokens := 0
	var destroyed := false
	if risk_roll >= 4:
		if is_tp:
			var tp_loss := Kerch.line_loss("transportPoint", cargo_t, risk_roll)
			if tp_loss.ok and int(tp_loss.value.get("tokens", 0)) > 0:
				lost_tokens = int(tp_loss.value.tokens)
				piece["cargo"] = maxi(0, cargo_t - lost_tokens)
		else:
			var loss := Kerch.line_loss("unit", 0, risk_roll)
			if loss.ok and int(loss.value.get("steps", 0)) > 0:
				lost_step = 1
				destroyed = _apply_ferry_step_loss(state, game, unit_id, piece)
	if not (state.cursor as Dictionary).has("turn"):
		state.cursor["turn"] = int(state.get("turn", 1))
	var ground := GroundActivity.activity_snapshot(state)
	ground.spent[unit_id] = 1.0
	state["groundActivity"] = ground
	if destroyed:
		return Result.success({"stopMovement": true, "from": from, "to": to, "riskRoll": risk_roll,
			"lostStep": lost_step, "lostTokens": lost_tokens, "destroyed": true})
	var spent_next: Dictionary = spent.duplicate()
	spent_next[unit_id] = true
	state["spent"] = spent_next
	return Result.success({"stopMovement": true, "from": from, "to": to, "riskRoll": risk_roll,
		"lostStep": lost_step, "lostTokens": lost_tokens, "destroyed": false})


## §1.4a：印刷渡轮虚线经过的中间格处于未抵消 EZOC 时，本次渡运须掷 1D6；端点格风险另由 _ferry_blocked 处理。
static func _ferry_route_in_enemy_zoc(state: Dictionary, game: Dictionary, side: String,
		from: String, to: String) -> bool:
	var route: Array = Kerch.route_hexes(from, to)
	if route.is_empty():
		return false
	var raw_zoc: Array = Zoc.enemy_zoc(state.get("units", {}), side, game.map.neighbors)
	var friendly_hexes := {}
	for raw: Variant in state.get("units", {}).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)):
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if not hex.is_empty():
			friendly_hexes[hex] = true
	for raw_hex: Variant in Zoc.unnegated(raw_zoc, friendly_hexes):
		if route.has(str(raw_hex)):
			return true
	return false


## 渡轮航线风险损失一步：保留减法同共享战斗步损口径；最后一步落在 deadPile 并从盘面移除。
static func _apply_ferry_step_loss(state: Dictionary, game: Dictionary, unit_id: String,
		piece: Dictionary) -> bool:
	var normalized := _supply_unit(game, unit_id, piece)
	var remaining := int(normalized.get("steps", 1))
	if remaining <= 1:
		var dead: Variant = state.get("deadPile", [])
		if not dead is Array:
			dead = []
		var dead_piece: Dictionary = piece.duplicate(true)
		dead_piece["destroyedByEnemy"] = true
		(dead as Array).append(dead_piece)
		state["deadPile"] = dead
		(state.units as Dictionary).erase(unit_id)
		return true
	piece["stepsLost"] = int(normalized.get("stepsLost", 0)) + 1
	piece["steps"] = remaining - 1
	return false


## 端点不得为敌战斗单位占据，也不得处于未抵消的敌方 ZOC。
static func _ferry_blocked(state: Dictionary, game: Dictionary, side: String, hex: String) -> bool:
	var friendly_negates := false
	var enemy_adjacent := false
	var neighbors: Array = []
	for raw_neighbor: Variant in MapData.neighbors_at(game.map, hex):
		neighbors.append(MapData.normalize_hex(str(raw_neighbor)))
	for raw: Variant in state.get("units", {}).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var unit_hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if unit_hex.is_empty():
			continue
		var who := str(unit.get("side", ""))
		if not bool(unit.get("combat", false)):
			continue
		if who == side:
			if unit_hex == hex:
				friendly_negates = true
			continue
		if unit_hex == hex:
			return true
		if neighbors.has(unit_hex):
			enemy_adjacent = true
	return enemy_adjacent and not friendly_negates


## ── §1.6（1943–44）：轴心护航航线 —— 塞瓦斯托波尔港 F10.04 ↔ Constanta Box ─────────────
## 原文：经 F1.02 连接塞瓦斯托波尔与康斯坦察盒，仅轴心；容量每向 2 RE；仅轴心移动阶段；
## 单位须移动模式、在端点开始且整阶段停移；塞瓦斯托波尔处于未抵消敌方 ZOC 则停运
## （被抵消仍运作）；苏军地面单位进入 F10.04 相邻格前不得把地面单位从塞瓦斯托波尔撤往
## 康斯坦察。判定在 rules/convoy.gd::sail，本段只做端点校验、落盘与台账记账。
const CONVOY_TERMINUS := "10.04"
const CONVOY_BOX := "constanta"
const CONVOY_CAP := 2.0
const CONVOY_NON_GROUND_KINDS := ["naval", "landingCraft", "dukw", "lst", "aircraft", "plane"]


static func _convoy_ledger(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("convoyLedger", null)
	if raw is Dictionary and (raw as Dictionary).has("turn") and (raw as Dictionary).get("usage") is Dictionary:
		return raw
	return {"turn": 0, "usage": {}}


## 投影/UI 与运行层共用：本回合每向已用 RE 与上限（换回合自动归零）。
static func convoy_status(state: Dictionary) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var ledger := _convoy_ledger(state)
	var usage: Dictionary = {}
	if int(ledger.get("turn", 0)) == turn and ledger.get("usage") is Dictionary:
		usage = ledger["usage"]
	return {"turn": turn, "cap": CONVOY_CAP,
		"usedOut": float(usage.get("out-of-crimea", 0.0)),
		"usedIn": float(usage.get("into-crimea", 0.0))}


static func _is_convoy_ground(unit: Dictionary) -> bool:
	if str(unit.get("carriedBy", "")) != "":
		return false
	if str(unit.get("navalKind", "")) != "" or str(unit.get("kind", "")) in CONVOY_NON_GROUND_KINDS:
		return false
	return true


## §1.6：苏军地面单位（非空军/舰船）进入 F10.04 相邻格——解除出向地面单位限制的唯一条件。
static func _soviet_ground_adjacent(state: Dictionary, game: Dictionary, hex: String) -> bool:
	var zone: Array = []
	for raw: Variant in MapData.neighbors_at(game.map, hex):
		zone.append(MapData.normalize_hex(str(raw)))
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "soviet" or not _is_convoy_ground(unit):
			continue
		if zone.has(MapData.normalize_hex(str(unit.get("hex", "")))):
			return true
	return false


## §1.6 路线当前状态：非停运原因（空串=可运作）。
static func convoy_block_reason(state: Dictionary, game: Dictionary) -> String:
	if Ports.era_of(str(state.get("date", ""))) != "1943-44":
		return "仅 1943–44 年生效"
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	if str(control.get(CONVOY_TERMINUS, "")) != "axis":
		return "塞瓦斯托波尔不在轴心控制下"
	if _port_enemy_zoc(state, game, CONVOY_TERMINUS, "axis") \
			and not _port_zoc_negated(state, game, CONVOY_TERMINUS, "axis"):
		return "塞瓦斯托波尔处于未抵消敌方 ZOC"
	return ""


## OCS §13.2：运输点（TP）恒为 Move 模式、按点数计 RE（无论是否载货）。
static func _is_transport_point_piece(piece: Dictionary) -> bool:
	return str(piece.get("kind", "")) == "transport" and int(piece.get("transportPoints", 0)) > 0


static func _convoy_unit_re(game: Dictionary, unit_id: String, piece: Dictionary) -> float:
	if _is_transport_point_piece(piece):
		return float(piece.get("transportPoints", 0))
	return NavalActions._unit_re(_supply_unit(game, unit_id, piece))


## §1.6 端点处可发运的补给点（出向=10.04 格堆，入向=Constanta 盒堆），供投影列按钮。
static func convoy_supply_tokens(state: Dictionary, direction: String) -> int:
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var key := Board.dump_id_off_map("axis", CONVOY_BOX) if direction == "into-crimea" \
		else Board.dump_id("axis", CONVOY_TERMINUS)
	var row: Variant = dumps.get(key, null)
	return int((row as Dictionary).get("tokens", 0)) if row is Dictionary else 0


## §1.6 可运载清单（供投影/UI 列按钮）：出向=F10.04 内 Move 面且本阶段未动的轴心地面单位；
## 入向=Constanta 盒内轴心地面单位（本阶段刚出向入盒的件须等下一阶段，§1.6 耗整阶段）。
## 能否真正发运仍由 _convoy_sail → Convoy.sail 判定。
static func convoy_candidates(state: Dictionary, game: Dictionary, direction: String) -> Array:
	var out: Array = []
	var phase_key := "%s|%s|%s" % [str(state.get("turn", 1)),
		str((state.get("cursor", {}) as Dictionary).get("phase", "movement")), "axis"]
	## 本阶段经由护航出向入盒的件带 navalMovedPhase=本阶段键，不得再作入向候选。
	if direction == "out-of-crimea":
		var spent: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
		var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
		for raw_id: Variant in units:
			var raw: Variant = units[raw_id]
			if not raw is Dictionary:
				continue
			var unit: Dictionary = raw
			if str(unit.get("side", "")) != "axis" or not _is_convoy_ground(unit):
				continue
			if MapData.normalize_hex(str(unit.get("hex", ""))) != CONVOY_TERMINUS:
				continue
			if (str(unit.get("mode", "combat")) != "move" and not _is_transport_point_piece(unit)) \
					or spent.has(str(raw_id)) or str(unit.get("navalMovedPhase", "")) == phase_key:
				continue
			var re := _convoy_unit_re(game, str(raw_id), unit)
			if re <= 0.0:
				continue
			out.append({"id": str(raw_id), "ref": str(unit.get("ref", unit.get("name", raw_id))), "re": re})
		return out
	var off_map: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var pieces: Array = off_map.get(CONVOY_BOX, []) if off_map.get(CONVOY_BOX, []) is Array else []
	for raw_piece: Variant in pieces:
		if not raw_piece is Dictionary:
			continue
		var piece: Dictionary = raw_piece
		if str(piece.get("side", "")) != "axis" or not _is_convoy_ground(piece):
			continue
		if str(piece.get("mode", "move")) != "move" and not _is_transport_point_piece(piece):
			continue
		if str(piece.get("navalMovedPhase", "")) == phase_key:
			continue
		var uid := str(piece.get("id", ""))
		if uid.is_empty():
			continue
		var re := _convoy_unit_re(game, uid, piece)
		if re <= 0.0:
			continue
		out.append({"id": uid, "ref": str(piece.get("ref", piece.get("name", uid))), "re": re})
	return out


static func _convoy_sail(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if side != "axis":
		return Result.failure("crimea:convoy-side", "护航航线仅对轴心国开放")
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	var phase := str(cursor.get("phase", ""))
	if phase != Phase.MOVEMENT:
		return Result.failure("crimea:convoy-phase", "护航航线只能在轴心移动阶段使用")
	var direction := str(action.get("direction", "out-of-crimea"))
	if direction not in ["out-of-crimea", "into-crimea"]:
		return Result.failure("crimea:convoy-direction", "护航方向无效")
	var kind := str(action.get("kind", "unit"))
	if kind not in ["unit", "supply"]:
		return Result.failure("crimea:convoy-kind", "护航货载只支持单位或补给点")
	var turn := int(state.get("turn", 1))
	var phase_key := "%s|%s|%s" % [str(turn), phase, side]
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var facts := {
		"direction": direction, "turn": turn, "side": side, "phase": phase,
		"era": Ports.era_of(str(state.get("date", ""))), "operation": "transport",
		"sevastopolControl": str(control.get(CONVOY_TERMINUS, "")),
		"sevastopolEnemyZoc": _port_enemy_zoc(state, game, CONVOY_TERMINUS, side),
		"sevastopolZocNegated": _port_zoc_negated(state, game, CONVOY_TERMINUS, side),
		"sovietAdjacentSevastopol": _soviet_ground_adjacent(state, game, CONVOY_TERMINUS),
	}
	var ledger: Dictionary = _convoy_ledger(state).duplicate(true)
	var interdicted: bool = Convoy.interdiction_active(state.get("markers", []), "soviet")
	if kind == "supply":
		var tokens := int(action.get("tokens", 0))
		if tokens <= 0:
			return Result.failure("crimea:convoy-cargo", "护航运送的补给点须为正整数 T")
		var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
		var from_key := Board.dump_id_off_map(side, CONVOY_BOX) if direction == "into-crimea" \
			else Board.dump_id(side, CONVOY_TERMINUS)
		var from_row: Dictionary = dumps.get(from_key, {}) if dumps.get(from_key) is Dictionary else {}
		if int(from_row.get("tokens", 0)) < tokens:
			return Result.failure("crimea:convoy-cargo", "%s 处补给点不足 %dT" % [
				"Constanta Box" if direction == "into-crimea" else ("F" + CONVOY_TERMINUS), tokens])
		facts["kind"] = "supply"
		facts["tokens"] = tokens
		facts["fromTerminusAtPhaseStart"] = true
		var planned_supply := Convoy.sail(facts, ledger)
		if not planned_supply.ok:
			return planned_supply
		var tokens_lost := 0
		if interdicted:
			var supply_loss := Convoy.losses(tokens, [], true)
			if not supply_loss.ok:
				return supply_loss
			tokens_lost = int(supply_loss.value.get("tokensLost", 0))
		var dumps_out: Dictionary = dumps.duplicate(true)
		var left := int(from_row.get("tokens", 0)) - tokens
		if left <= 0:
			dumps_out.erase(from_key)
		else:
			var kept: Dictionary = from_row.duplicate(true)
			kept["tokens"] = left
			dumps_out[from_key] = kept
		state["dumps"] = dumps_out
		state["convoyLedger"] = planned_supply.value.ledger
		var dest := {"kind": "box", "box": CONVOY_BOX} if direction == "out-of-crimea" \
			else {"kind": "hex", "hex": CONVOY_TERMINUS}
		_place_supply_tokens(state, side, dest, tokens - tokens_lost)
		return Result.success({"direction": direction, "kind": "supply", "tokens": tokens,
			"tokensLost": tokens_lost, "interdicted": interdicted,
			"ledger": state["convoyLedger"], "stopMovement": true})
	## 单位：出向取 F10.04 上盘面件，入向取 Constanta 盒内件。
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var off_map: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var box_pieces: Array = off_map.get(CONVOY_BOX, []) if off_map.get(CONVOY_BOX, []) is Array else []
	var piece: Dictionary = {}
	var box_index := -1
	if direction == "out-of-crimea":
		var raw_unit: Variant = units.get(unit_id, null)
		if not raw_unit is Dictionary:
			return Result.failure("crimea:convoy-unit",
				"请选择塞瓦斯托波尔港 F%s 内的轴心地面单位" % CONVOY_TERMINUS)
		piece = raw_unit
		if str(piece.get("side", "")) != side:
			return Result.failure("crimea:convoy-unit", "只能经护航航线运送轴心地面单位")
		if not _is_convoy_ground(piece):
			return Result.failure("crimea:convoy-unit", "护航航线只运送地面单位")
		if MapData.normalize_hex(str(piece.get("hex", ""))) != CONVOY_TERMINUS:
			return Result.failure("crimea:convoy-terminus",
				"护航出向单位须位于塞瓦斯托波尔港 F%s" % CONVOY_TERMINUS)
		var spent: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
		if spent.has(unit_id) or str(piece.get("navalMovedPhase", "")) == phase_key:
			return Result.failure("crimea:convoy-moved", "单位须在阶段开始时位于端点且本阶段未移动")
		facts["fromTerminusAtPhaseStart"] = true
		facts["mode"] = "move" if _is_transport_point_piece(piece) else str(piece.get("mode", "combat"))
		facts["re"] = _convoy_unit_re(game, unit_id, piece)
	else:
		for index in box_pieces.size():
			var raw_piece: Variant = box_pieces[index]
			if raw_piece is Dictionary and str((raw_piece as Dictionary).get("id", "")) == unit_id:
				piece = raw_piece
				box_index = index
				break
		if piece.is_empty():
			return Result.failure("crimea:convoy-unit", "Constanta Box 内没有该单位")
		if str(piece.get("side", "")) != side:
			return Result.failure("crimea:convoy-unit", "只能经护航航线运送轴心地面单位")
		if not _is_convoy_ground(piece):
			return Result.failure("crimea:convoy-unit", "护航航线只运送地面单位")
		if str(piece.get("navalMovedPhase", "")) == phase_key:
			return Result.failure("crimea:convoy-moved", "单位须在阶段开始时位于端点且本阶段未移动")
		facts["fromTerminusAtPhaseStart"] = true
		facts["mode"] = "move" if _is_transport_point_piece(piece) else str(piece.get("mode", "move"))
		facts["re"] = _convoy_unit_re(game, unit_id, piece)
	facts["kind"] = "transportPoint" if _is_transport_point_piece(piece) else "unit"
	var planned := Convoy.sail(facts, ledger)
	if not planned.ok:
		return planned
	## §1.6 护航封锁生效时：SP 损一半（向上取整至 1T）；每个海运战斗单位按每步掷 1D6，1–2 损失一步；
	## TP 只毁其所载 SP 的一半（TP 本身非战斗单位，不掷步损骰）。
	var is_tp := _is_transport_point_piece(piece)
	var dice: Array = []
	var steps_lost := 0
	var tokens_lost := 0
	if interdicted and not is_tp and bool(piece.get("combat", false)):
		var steps := int(_supply_unit(game, unit_id, piece).get("steps", 1))
		var rng_now: Dictionary = state.rng
		for _i in maxi(0, steps):
			var rolled := Rng.roll_die(rng_now)
			if not rolled.ok:
				return rolled
			dice.append(int(rolled.value.value))
			rng_now = rolled.value.rng
		var unit_loss := Convoy.losses(0, dice, true)
		if not unit_loss.ok:
			return unit_loss
		steps_lost = int(unit_loss.value.get("stepsLost", 0))
		state.rng = rng_now
	elif is_tp and interdicted:
		var cargo := int(piece.get("cargo", 0))
		if cargo > 0:
			tokens_lost = ceili(float(cargo) / 2.0)
			piece["cargo"] = cargo - tokens_lost
	## 校验全部通过后才落盘，失败不留半截状态。
	state["convoyLedger"] = planned.value.ledger
	if not cursor.has("turn"):
		cursor["turn"] = turn
	var ground := GroundActivity.activity_snapshot(state)
	ground.spent[unit_id] = 1.0
	state["groundActivity"] = ground
	if direction == "out-of-crimea":
		for _i in steps_lost:
			if _apply_ferry_step_loss(state, game, unit_id, piece):
				return Result.success({"direction": direction, "kind": str(facts.get("kind", "unit")),
					"unitId": unit_id, "re": float(facts.get("re", 0.0)), "box": CONVOY_BOX,
					"interdicted": true, "dice": dice, "stepsLost": steps_lost, "destroyed": true,
					"ledger": state["convoyLedger"], "stopMovement": true})
		var boxed: Dictionary = piece.duplicate(true)
		boxed.erase("hex")
		boxed["location"] = {"kind": "box", "id": CONVOY_BOX}
		boxed["convoyed"] = true
		boxed["convoyedTurn"] = turn
		boxed["navalMovedPhase"] = phase_key
		units.erase(unit_id)
		state["units"] = units
		_append_offmap_piece(state, CONVOY_BOX, boxed)
		var spent_map: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
		if spent_map.has(unit_id):
			var spent_clean: Dictionary = spent_map.duplicate(true)
			spent_clean.erase(unit_id)
			state["spent"] = spent_clean
		return Result.success({"direction": direction, "kind": str(facts.get("kind", "unit")),
			"unitId": unit_id, "re": float(facts.get("re", 0.0)), "box": CONVOY_BOX,
			"interdicted": interdicted, "dice": dice, "stepsLost": steps_lost,
			"tokensLost": tokens_lost, "destroyed": false,
			"ledger": state["convoyLedger"], "stopMovement": true})
	var remaining: Array = box_pieces.duplicate()
	remaining.remove_at(box_index)
	var offmap_out: Dictionary = off_map.duplicate(true)
	offmap_out[CONVOY_BOX] = remaining
	state["offMap"] = offmap_out
	var landed: Dictionary = piece.duplicate(true)
	landed.erase("convoyed")
	landed.erase("convoyedTurn")
	landed["hex"] = CONVOY_TERMINUS
	landed["location"] = {"kind": "hex", "hex": CONVOY_TERMINUS}
	var profile := _unit_profile(game, landed)
	var unit: Dictionary = _with_naval_fields(Counter.ground(landed, profile), profile)
	unit = _supply_unit(game, unit_id, unit)
	units[unit_id] = unit
	state["units"] = units
	for _i in steps_lost:
		if _apply_ferry_step_loss(state, game, unit_id, unit):
			return Result.success({"direction": direction, "kind": str(facts.get("kind", "unit")),
				"unitId": unit_id, "re": float(facts.get("re", 0.0)), "hex": CONVOY_TERMINUS,
				"interdicted": true, "dice": dice, "stepsLost": steps_lost, "destroyed": true,
				"ledger": state["convoyLedger"], "stopMovement": true})
	_claim_detrainable(state, game, unit, CONVOY_TERMINUS)
	var spent_out: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
	var spent_next: Dictionary = spent_out.duplicate(true)
	spent_next[unit_id] = true
	state["spent"] = spent_next
	return Result.success({"direction": direction, "kind": str(facts.get("kind", "unit")),
		"unitId": unit_id, "re": float(facts.get("re", 0.0)), "hex": CONVOY_TERMINUS,
		"interdicted": interdicted, "dice": dice, "stepsLost": steps_lost,
		"tokensLost": tokens_lost, "destroyed": false,
		"ledger": state["convoyLedger"], "stopMovement": true})


## 剧本 03 专规：F34.09 及其以东（含 Taman）为苏军轨距，以西为轴心标准轨。
static func _initial_rail_gauge(from: String, to: String) -> String:
	var col_a := int(MapData.normalize_hex(from).get_slice(".", 0))
	var col_b := int(MapData.normalize_hex(to).get_slice(".", 0))
	return "standard" if col_a < 34 and col_b < 34 else "broad"


## 05/06/07：苏军宽轨格集（自当前 Railheads 沿铁路不越轴心分界可达）；其余剧本返回 null 走印刷分界。
static func _rail_gauge_broad(state: Dictionary, game: Dictionary) -> Variant:
	var meta: Dictionary = _merged_scenario_meta(game)
	if not RailGauge.meta_declares_railheads(meta):
		return null
	var map: Dictionary = game.map
	return RailGauge.broad_hexes(map, RailGauge.heads_of(meta, state))


static func _rail_gauge_for(broad: Variant, from: String, to: String) -> String:
	if broad is Dictionary:
		return RailGauge.edge_gauge(broad, from, to)
	return _initial_rail_gauge(from, to)


static func _edge_line_open(map: Dictionary, side: String, from: String, to: String, rail: bool,
		broad: Variant = null) -> bool:
	var edge := MapData.edge_at(map, from, to)
	if edge.is_empty() or Terrain.edge_blocks_movement(edge, false):
		return false
	if str(edge.get("edge_terrain", "none")) in ["blocked", "lake"]:
		return false
	if str(edge.get("edge_terrain", "none")) == "river" and not edge.get("bridge", false):
		return false
	if not rail:
		return bool(edge.get("road_present", false))
	if not bool(edge.get("rail_present", false)):
		return false
	if broad is Dictionary:
		var gauge := RailGauge.edge_gauge(broad, from, to)
		return gauge == ("broad" if side == "soviet" else "standard")
	var col_a := int(MapData.normalize_hex(from).get_slice(".", 0))
	var col_b := int(MapData.normalize_hex(to).get_slice(".", 0))
	var axis_gauge := col_a < 34 and col_b < 34
	var soviet_gauge := col_a >= 34 and col_b >= 34
	return axis_gauge if side == "axis" else soviet_gauge


## Crimea 1.9f / OCS §20.0：拆分池按 1.9f 的类型族（苏近卫/苏普通/德猎兵/德军/罗军）取用与归还。
static func _initial_breakdown(game: Dictionary) -> Dictionary:
	var pools := {}
	var templates := {}
	var setup_pools: Variant = game.scenario.setup.get("pools", {})
	var breakdown: Variant = setup_pools.get("breakdown", {}) if setup_pools is Dictionary else {}
	for side: String in ["axis", "soviet"]:
		var counts := {}
		var rows: Variant = breakdown.get(side, []) if breakdown is Dictionary else []
		if rows is Array:
			for raw: Variant in (rows as Array):
				if not raw is Dictionary:
					continue
				var row: Dictionary = raw
				var def_id := str(row.get("unitId", ""))
				if def_id.is_empty():
					var ref_name := str(row.get("ref", ""))
					def_id = _unit_id_by_name(game, ref_name)
				if def_id.is_empty():
					continue
				var profile := _unit_profile_by_id(game, def_id)
				if profile.is_empty():
					continue
				var amount := int(row.get("count", row.get("qty", 0)))
				if amount <= 0:
					continue
				counts[def_id] = int(counts.get(def_id, 0)) + amount
				templates[def_id] = {
					"definitionId": def_id,
					"poolKey": def_id,
					"name": str(profile.get("name", def_id)),
					"ar": int((profile.get("front", {}) as Dictionary).get("AR", 0)),
					"classKind": "other",
					"printedRe": 1.0,
					"breakdownFamily": _breakdown_family(profile),
				}
		pools[side] = counts
	return {"pool": pools, "templates": templates}


static func _unit_id_by_name(game: Dictionary, printed: String) -> String:
	for raw_id: Variant in game.unitDefinitions.keys():
		var wrapper: Variant = game.unitDefinitions[raw_id]
		if not wrapper is Dictionary or not (wrapper as Dictionary).get("profile") is Dictionary:
			continue
		var profile: Dictionary = (wrapper as Dictionary)["profile"]
		if str(profile.get("name", "")) == printed:
			return str(raw_id)
	return ""


static func _unit_profile_by_id(game: Dictionary, def_id: String) -> Dictionary:
	var wrapper: Variant = game.unitDefinitions.get(def_id, {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("profile") is Dictionary:
		return (wrapper as Dictionary)["profile"]
	return {}


static func _breakdown_family(profile: Dictionary) -> String:
	var nation := str(profile.get("nation", ""))
	var name_text := str(profile.get("name", ""))
	var group := str(profile.get("army_group", ""))
	var color := str(profile.get("base_color", ""))
	var category: Variant = profile.get("indep_category", {})
	var code := str((category as Dictionary).get("code", "")) if category is Dictionary else ""
	if nation == "Sov" or group == "soviet":
		var guards := color == "guards" or code.contains("guard") \
			or name_text.contains(" Gd ") or name_text.begins_with("Sov Gd")
		return "Sov:guards" if guards else "Sov:regular"
	if nation == "Rum" or color == "rum" or group == "rum":
		return "Rum:regular"
	if nation == "Ge" or color == "heer" or group == "heer":
		if code == "jaeger_inf" or str(profile.get("type", "")).contains("Jager") \
				or name_text.contains("Jager"):
			return "Ge:jager"
		return "Ge:regular"
	return "%s:regular" % (nation if nation != "" else "axis")


static func _breakdown_template_for(state: Dictionary, game: Dictionary, parent: Dictionary, ar: int) -> Dictionary:
	var parent_profile := _unit_profile(game, parent)
	if parent_profile.is_empty():
		return {}
	var family := _breakdown_family(parent_profile)
	var pools: Variant = state.get("breakdownPool", {})
	var templates: Variant = state.get("breakdownTemplates", {})
	if not pools is Dictionary or not templates is Dictionary:
		return {}
	var side := str(parent.get("side", ""))
	var side_pool: Variant = (pools as Dictionary).get(side, {})
	if not side_pool is Dictionary:
		return {}
	var best: Dictionary = {}
	var best_ar := -1
	var best_key := ""
	var keys: Array = (side_pool as Dictionary).keys()
	keys.sort()
	for raw_key: Variant in keys:
		var key := str(raw_key)
		if int((side_pool as Dictionary)[raw_key]) <= 0:
			continue
		var raw_template: Variant = (templates as Dictionary).get(key, {})
		if not raw_template is Dictionary:
			continue
		var template: Dictionary = raw_template
		if str(template.get("breakdownFamily", "")) != family:
			continue
		var template_ar := int(template.get("ar", 0))
		if template_ar > ar:
			continue
		if template_ar > best_ar or (template_ar == best_ar and key < best_key):
			best = template.duplicate(true)
			best_ar = template_ar
			best_key = key
	if best.is_empty():
		return {}
	best["poolKey"] = best_key
	best["mobility"] = str(parent.get("mobility", "leg"))
	best["mode"] = str(parent.get("mode", "combat"))
	best["reserve"] = bool(parent.get("reserve", false))
	best["dg"] = bool(parent.get("dg", false)) or bool(parent.get("disorganized", false))
	best["internalStocks"] = parent.get("internalStocks", null)
	return best


static func _unit_profile(game: Dictionary, unit: Dictionary) -> Dictionary:
	var def_id := str(unit.get("definitionId", unit.get("unitId", "")))
	var wrapper: Variant = game.unitDefinitions.get(def_id, {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("profile") is Dictionary:
		return (wrapper as Dictionary)["profile"]
	return {}


## §1.3a：单位在地图外盒时的盒名；图上单位返回空串。
static func _unit_box(unit: Dictionary) -> String:
	var location: Variant = unit.get("location", {})
	if location is Dictionary and str((location as Dictionary).get("kind", "")) == "box":
		return str((location as Dictionary).get("id", ""))
	return str(unit.get("box", ""))


## §1.3a：图上单位不得自盒取 SP 或 trace；盒内单位只能支取同一盒内的 dump。
static func _payment_sources(state: Dictionary, unit: Dictionary, network: Variant) -> Array:
	var rows: Array = []
	var box := _unit_box(unit)
	if box == "" and (network == null or str(unit.get("hex", "")) == ""):
		return rows
	var side := str(unit.get("side", ""))
	var unit_id := str(unit.get("id", ""))
	var hex := str(unit.get("hex", ""))
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	for raw_id: Variant in dumps:
		if not dumps[raw_id] is Dictionary:
			continue
		var dump: Dictionary = dumps[raw_id]
		if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) <= 0:
			continue
		if box != "":
			if str(dump.get("location", "")) != "off-map" or str(dump.get("box", "")) != box:
				continue
			rows.append({"id": str(raw_id), "hex": "", "box": box,
				"tokens": int(dump.get("tokens", 0))})
			continue
		if str(dump.get("location", "")) == "off-map":
			continue
		if network.can_use_dump(hex, str(dump.get("hex", "")), "wheel", unit_id):
			rows.append({"id": str(raw_id), "hex": str(dump.get("hex", "")),
				"tokens": int(dump.get("tokens", 0))})
	if box != "":
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		return rows
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var carrier: Dictionary = units[raw_id]
		if str(carrier.get("side", "")) != side or str(raw_id) == unit_id \
				or int(carrier.get("cargo", 0)) <= 0:
			continue
		if network.can_use_dump(hex, str(carrier.get("hex", "")), "wheel", unit_id):
			rows.append({"id": str(raw_id), "hex": str(carrier.get("hex", "")),
				"tokens": int(carrier.get("cargo", 0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return rows


## 1.10b / 2.1b / 3.1b：结算本方增援阶段的到达、撤编、替换与事件；任何失败不落盘。
static func _resolve_arrivals(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:arrivals-phase", "到达与撤编只能在本方增援阶段结算")
	var date := str(state.get("date", ""))
	var blocks := Catalog.arrivals_for(game.scenario, date, side)
	if blocks.is_empty():
		return Result.failure("crimea:arrivals-none", "本回合没有到达或撤编")
	var key := "%s:%s" % [date, side]
	var logbook: Dictionary = state.get("arrivalLog", {}) \
		if state.get("arrivalLog") is Dictionary else {}
	if logbook.has(key):
		return Result.failure("crimea:arrivals-done", "本回合到达与撤编已结算")
	var runtime: Variant = game.get("runtime", {})
	var raw_cfg: Variant = (runtime as Dictionary).get("arrivals", {}) if runtime is Dictionary else {}
	if not raw_cfg is Dictionary:
		return Result.failure("crimea:arrivals-config", "该剧本尚未配置到达结算规则")
	var cfg: Dictionary = raw_cfg
	var next: Dictionary = state.duplicate(true)
	var rows: Array = []
	var captured := {}
	var raw_replacements: Variant = cfg.get("replacements", [])
	if raw_replacements is Array:
		for raw_rep: Variant in (raw_replacements as Array):
			if not raw_rep is Dictionary:
				continue
			var rep: Dictionary = raw_rep
			if str(rep.get("date", "")) != date or str(rep.get("side", "")) != side:
				continue
			var old_ref := str(rep.get("oldRef", ""))
			var new_ref := str(rep.get("newRef", ""))
			if old_ref.is_empty() or new_ref.is_empty():
				return Result.failure("crimea:arrivals-config", "替换配置缺少 oldRef/newRef")
			var removed := _remove_one_arrival_unit(next, side, old_ref)
			captured[new_ref] = {"oldRef": old_ref, "removed": removed, "consumed": false}
	for raw_block: Variant in blocks:
		if not raw_block is Dictionary:
			continue
		var block: Dictionary = raw_block
		if str(block.get("phase", "")) != "withdraw":
			continue
		var raw_entries: Variant = block.get("entries", [])
		if not raw_entries is Array:
			return Result.failure("crimea:arrivals-entries", "撤编条目格式错误")
		for raw_entry: Variant in (raw_entries as Array):
			if not raw_entry is Dictionary:
				continue
			var entry: Dictionary = raw_entry
			var ref := str(entry.get("ref", entry.get("unitId", "")))
			var qty := maxi(1, int(entry.get("quantity", 1)))
			var skip := false
			for raw_cap: Variant in captured.values():
				if raw_cap is Dictionary \
						and str((raw_cap as Dictionary).get("oldRef", "")) == ref \
						and not bool((raw_cap as Dictionary).get("consumed", false)):
					(raw_cap as Dictionary)["consumed"] = true
					skip = true
					break
			if skip:
				continue
			_remove_arrival_units(next, side, ref, qty)
			rows.append({"label": "撤编", "value": ref if qty <= 1 else "%s×%d" % [ref, qty]})
	for raw_block: Variant in blocks:
		if not raw_block is Dictionary:
			continue
		var block: Dictionary = raw_block
		if str(block.get("phase", "")) == "withdraw":
			continue
		var raw_entries: Variant = block.get("entries", [])
		if not raw_entries is Array:
			return Result.failure("crimea:arrivals-entries", "到达条目格式错误")
		var pending: Array = []
		for raw_entry: Variant in (raw_entries as Array):
			if not raw_entry is Dictionary:
				continue
			var entry: Dictionary = raw_entry
			var ref := str(entry.get("ref", ""))
			if captured.has(ref):
				var info: Dictionary = captured[ref]
				captured.erase(ref)
				var replaced := _place_arrival_replacement(next, game, side, action, cfg,
					str(info.get("oldRef", "")), entry, info.get("removed", {}))
				if not replaced.ok:
					return replaced
				rows.append({"label": "替换", "value": str(replaced.value)})
			else:
				pending.append(entry)
		if not pending.is_empty():
			var placed := _place_arrival_entries(next, game, side, action, cfg, pending, rows)
			if not placed.ok:
				return placed
		var event_name := str(block.get("event", ""))
		if not event_name.is_empty():
			var event_result := _apply_arrival_event(next, game, side, event_name, cfg, rows)
			if not event_result.ok:
				return event_result
		var pax := int(block.get("pax", 0))
		if pax > 0:
			_add_arrival_pax(next, side, pax)
			rows.append({"label": "补员", "value": "Pax +%d" % pax})
		## 05 第 30 回合：苏军铁路端头前推（F10.31→F13.29、F36.35→F27.25），轨距随之重算。
		var advances: Variant = block.get("railhead_advance", [])
		if advances is Array and not (advances as Array).is_empty():
			rows.append_array(_advance_railheads(next, game, advances as Array))
	logbook[key] = {"turn": int(next.get("turn", 1)), "date": date, "side": side, "rows": rows}
	next["arrivalLog"] = logbook
	_commit_state(state, next)
	return Result.success(state)


static func _add_arrival_pax(state: Dictionary, side: String, amount: int) -> void:
	var replacements: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	var row: Dictionary = replacements.get(side, {}) \
		if replacements.get(side) is Dictionary else {}
	row["pax"] = int(row.get("pax", 0)) + amount
	replacements[side] = row
	state["replacements"] = replacements


static func _arrival_side_matches(piece: Dictionary, side: String) -> bool:
	var owner := str(piece.get("side", ""))
	return owner.is_empty() or owner == side


static func _arrival_unit_matches(piece: Dictionary, side: String, ref: String) -> bool:
	if not _arrival_side_matches(piece, side):
		return false
	if str(piece.get("ref", "")) == ref:
		return true
	return str(piece.get("definitionId", piece.get("unitId", ""))) == ref


static func _capture_arrival_status(piece: Dictionary) -> Dictionary:
	var status := {}
	for key: String in ["disorganized", "dg", "reserve", "exploit", "exploitRating",
			"released", "strat", "mode"]:
		if piece.has(key):
			status[key] = piece[key]
	return status


static func _apply_arrival_status(piece: Dictionary, status: Dictionary) -> void:
	for key: Variant in status.keys():
		piece[str(key)] = status[key]
	if bool(status.get("strat", false)) or str(status.get("mode", "")) == "move":
		piece["mode"] = "move"
		piece["moveMode"] = true


## 1.10b：从在场单位、飞机、地图外盒或死亡堆移出一枚指定单位；返回位置与状态标记供替换继承。
static func _remove_one_arrival_unit(state: Dictionary, side: String, ref: String) -> Dictionary:
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var unit_ids: Array = units.keys()
	unit_ids.sort()
	for raw_id: Variant in unit_ids:
		var raw_unit: Variant = units[raw_id]
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if not _arrival_unit_matches(unit, side, ref):
			continue
		units.erase(raw_id)
		state["units"] = units
		return {"found": true, "location": "hex",
			"hex": MapData.normalize_hex(str(unit.get("hex", ""))),
			"status": _capture_arrival_status(unit)}
	var aircraft: Dictionary = state.get("aircraft", {}) \
		if state.get("aircraft") is Dictionary else {}
	var plane_ids: Array = aircraft.keys()
	plane_ids.sort()
	for raw_id: Variant in plane_ids:
		var raw_plane: Variant = aircraft[raw_id]
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if not _arrival_unit_matches(plane, side, ref):
			continue
		aircraft.erase(raw_id)
		state["aircraft"] = aircraft
		return {"found": true, "location": "air",
			"hex": MapData.normalize_hex(str(plane.get("hex", ""))),
			"status": _capture_arrival_status(plane)}
	var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var boxes: Array = offmap.keys()
	boxes.sort()
	for raw_box: Variant in boxes:
		var raw_list: Variant = offmap[raw_box]
		if not raw_list is Array:
			continue
		var list: Array = raw_list
		for index in list.size():
			var raw_piece: Variant = list[index]
			if raw_piece is Dictionary and _arrival_unit_matches(raw_piece, side, ref):
				var piece: Dictionary = raw_piece
				list.remove_at(index)
				offmap[raw_box] = list
				state["offMap"] = offmap
				return {"found": true, "location": "box", "box": str(raw_box),
					"status": _capture_arrival_status(piece)}
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		var dead_list: Array = dead
		for index in dead_list.size():
			var raw_dead: Variant = dead_list[index]
			if raw_dead is Dictionary and _arrival_unit_matches(raw_dead, side, ref):
				var removed: Dictionary = raw_dead
				dead_list.remove_at(index)
				state["deadPile"] = dead_list
				return {"found": true, "location": "dead",
					"status": _capture_arrival_status(removed)}
	return {"found": false, "location": ""}


static func _remove_arrival_units(state: Dictionary, side: String, ref: String, qty: int) -> Array:
	var removed: Array = []
	for _index in maxi(1, qty):
		var one := _remove_one_arrival_unit(state, side, ref)
		if not bool(one.get("found", false)):
			break
		removed.append(one)
	return removed


static func _next_arrival_id(state: Dictionary) -> String:
	var serial := int(state.get("arrivalSerial", 0)) + 1
	state["arrivalSerial"] = serial
	return "%s:arrival:%d" % [str(state.get("scenarioId", "")), serial]


static func _arrival_piece(state: Dictionary, side: String, entry: Dictionary, unit_id: String,
		ref: String, status: Dictionary) -> Dictionary:
	var piece := {"id": _next_arrival_id(state), "definitionId": unit_id, "unitId": unit_id,
		"group": "arrival", "side": side, "ref": ref,
		"scenarioId": str(state.get("scenarioId", ""))}
	if entry.has("steps_lost"):
		piece["steps_lost"] = int(entry.get("steps_lost", 0))
	if str(entry.get("face", "")) == "reduced" or bool(entry.get("reduced", false)):
		piece["reduced"] = true
	_apply_arrival_status(piece, status)
	return piece


static func _append_offmap_piece(state: Dictionary, box: String, piece: Dictionary) -> void:
	var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	if not offmap.has(box) or not offmap[box] is Array:
		offmap[box] = []
	(offmap[box] as Array).append(piece)
	state["offMap"] = offmap


static func _arrival_box_label(box: String) -> String:
	match box:
		"novorossiysk":
			return "Novorossiysk Box"
		"odessa":
			return "Odessa Holding Box"
		"constanta":
			return "Constanta Box"
	return box


static func _arrival_config_section(cfg: Dictionary, key: String) -> Dictionary:
	var raw: Variant = cfg.get(key, {})
	return raw if raw is Dictionary else {}


static func _arrival_soviet_hex_config(soviet: Dictionary) -> Dictionary:
	var out := {}
	var raw: Variant = soviet.get("hexes", {})
	if raw is Dictionary:
		for raw_key: Variant in (raw as Dictionary).keys():
			var hex := MapData.normalize_hex(str(raw_key))
			if not hex.is_empty():
				out[hex] = str((raw as Dictionary)[raw_key])
	return out


static func _arrival_soviet_choices_text(boxes: Array, hexes: Dictionary) -> String:
	var parts: Array = []
	for box: Variant in boxes:
		parts.append(_arrival_box_label(str(box)))
	var hex_keys: Array = hexes.keys()
	hex_keys.sort()
	for hex: Variant in hex_keys:
		parts.append("F%s（%s）" % [str(hex), str(hexes[hex])])
	return "、".join(parts)


## 2.1b：轴心 1941–42 新地面到达落 11 集团军 HQ 的德国轨距卸车格，否则落地图边缘补给源。
static func _arrival_axis_ground_destination(state: Dictionary, game: Dictionary,
		cfg: Dictionary) -> Dictionary:
	var axis: Dictionary = _arrival_config_section(cfg, "axisGround")
	var box := str(axis.get("box", "")).strip_edges()
	if not box.is_empty():
		return Result.success({"kind": "box", "box": box, "label": _arrival_box_label(box)})
	var hq_ref := str(axis.get("hqRef", "Ge HQ 11 Army")).strip_edges()
	var found := _optional_hq_hex(state, "axis", hq_ref)
	if found.ok:
		var candidate := str(found.value)
		if _optional_ground_hex_ok(state, game, "axis", candidate) \
				and _detrainable_hex(game.map, candidate) \
				and int(candidate.get_slice(".", 0)) < 34:
			return Result.success({"kind": "hex", "hex": candidate,
				"label": "F%s（%s）" % [candidate, hq_ref]})
	var edge := _map_edge_supply_source(state, game, "axis")
	if not edge.is_empty():
		return Result.success({"kind": "hex", "hex": edge, "label": "地图边缘补给源 F%s" % edge})
	return Result.failure("crimea:arrival-ground",
		"%s 不在合法德国轨距卸车格，且无可用地图边缘补给源" % hq_ref)


static func _arrival_soviet_hex_ok(state: Dictionary, game: Dictionary, hex: String) -> bool:
	var cell := MapData.hex_at(game.map, hex)
	if not cell.get("on_map", false) \
			or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	if not _in_ground_bounds(game, cell):
		return false
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		var owner := str((control as Dictionary).get(hex, ""))
		if not owner.is_empty() and owner != "soviet":
			return false
	for raw_piece: Variant in state.get("units", {}).values():
		if raw_piece is Dictionary \
				and str((raw_piece as Dictionary).get("hex", "")) == hex \
				and str((raw_piece as Dictionary).get("side", "")) != "soviet":
			return false
	return true


## 3.1b：苏军 1941–42 新地面到达落 Temryuk / Taman 或 Novorossiysk Box（除非条目指定 Entry Hex）。
static func _arrival_soviet_ground_destination(state: Dictionary, game: Dictionary,
		cfg: Dictionary, action: Dictionary) -> Dictionary:
	var soviet: Dictionary = _arrival_config_section(cfg, "sovietGround")
	var boxes: Array = []
	var raw_boxes: Variant = soviet.get("boxes", ["novorossiysk"])
	if raw_boxes is Array:
		for raw_box: Variant in (raw_boxes as Array):
			var box := str(raw_box)
			if not box.is_empty() and not boxes.has(box):
				boxes.append(box)
	var hexes := _arrival_soviet_hex_config(soviet)
	var requested_hex := str(action.get("groundHex", "")).strip_edges()
	var requested_box := str(action.get("groundBox", "")).strip_edges()
	if not requested_hex.is_empty() and not requested_box.is_empty():
		return Result.failure("crimea:arrival-destination", "地面到达落点只能指定六角格或地图外盒之一")
	if not requested_hex.is_empty():
		var hex := MapData.normalize_hex(requested_hex)
		if not hexes.has(hex):
			return Result.failure("crimea:arrival-hex",
				"苏军地面到达只可落在 %s" % _arrival_soviet_choices_text(boxes, hexes))
		if not _arrival_soviet_hex_ok(state, game, hex):
			return Result.failure("crimea:arrival-hex", "所选苏军到达格当前不可用：F%s" % hex)
		return Result.success({"kind": "hex", "hex": hex,
			"label": "F%s（%s）" % [hex, str(hexes[hex])]})
	if not requested_box.is_empty():
		if not boxes.has(requested_box):
			return Result.failure("crimea:arrival-box",
				"苏军地面到达只可落在 %s" % _arrival_soviet_choices_text(boxes, hexes))
		return Result.success({"kind": "box", "box": requested_box,
			"label": _arrival_box_label(requested_box)})
	var default_box := str(soviet.get("defaultBox", "")).strip_edges()
	if default_box.is_empty() and not boxes.is_empty():
		default_box = str(boxes[0])
	if default_box.is_empty():
		return Result.failure("crimea:arrival-box", "苏军地面到达缺少 Novorossiysk Box 配置")
	return Result.success({"kind": "box", "box": default_box,
		"label": _arrival_box_label(default_box)})


static func _arrival_ground_destination(state: Dictionary, game: Dictionary, side: String,
		cfg: Dictionary, action: Dictionary) -> Dictionary:
	if side == "axis":
		return _arrival_axis_ground_destination(state, game, cfg)
	if side == "soviet":
		return _arrival_soviet_ground_destination(state, game, cfg, action)
	return Result.failure("crimea:arrival-ground", "未知阵营：%s" % side)


static func _arrival_entry_destination(state: Dictionary, game: Dictionary, side: String,
		cfg: Dictionary, action: Dictionary, entry: Dictionary, default_dest: Dictionary) -> Dictionary:
	var raw_loc: Variant = entry.get("location", {})
	if raw_loc is Dictionary:
		var loc: Dictionary = raw_loc
		var kind := str(loc.get("kind", ""))
		if kind == "box":
			var box := str(loc.get("id", ""))
			if not box.is_empty():
				return Result.success({"kind": "box", "box": box,
					"label": _arrival_box_label(box)})
		elif kind == "hex":
			var hex := MapData.normalize_hex(str(loc.get("hex", "")))
			if not hex.is_empty() and MapData.hex_at(game.map, hex).get("on_map", false):
				return Result.success({"kind": "hex", "hex": hex, "label": "F%s" % hex})
	if default_dest.is_empty():
		return _arrival_ground_destination(state, game, side, cfg, action)
	return Result.success(default_dest)


static func _spawn_arrival_ground(state: Dictionary, game: Dictionary, side: String, entry: Dictionary,
		unit_id: String, ref: String, profile: Dictionary, dest: Dictionary,
		status: Dictionary) -> Dictionary:
	var piece := _arrival_piece(state, side, entry, unit_id, ref, status)
	if str(dest.get("kind", "")) == "box":
		var box := str(dest.get("box", ""))
		piece["location"] = {"kind": "box", "id": box}
		_append_offmap_piece(state, box, piece)
		return piece
	var hex := str(dest.get("hex", ""))
	piece["hex"] = hex
	piece["location"] = {"kind": "hex", "hex": hex}
	var normalized := Counter.ground(piece, profile)
	normalized = _supply_unit(game, str(piece.id), normalized)
	state.units[piece.id] = normalized
	_claim_detrainable(state, game, normalized, hex)
	return normalized


## 2.1b / 3.1b：新到飞机 Active 落任意处于追溯补给的空军基地；可按 action.airHex 指定基地。
static func _arrival_air_assignments(state: Dictionary, side: String, action: Dictionary, count: int,
		game: Dictionary) -> Dictionary:
	var pool := _optional_airbase_pool(state, side, game)
	if pool.is_empty():
		return Result.failure("crimea:arrival-airbase", "没有处于追溯补给中的本方空军基地")
	var bases: Array = pool.bases
	var used: Dictionary = (pool.used as Dictionary).duplicate()
	var requested := MapData.normalize_hex(str(action.get("airHex", "")).strip_edges())
	if not requested.is_empty():
		var target: Dictionary = {}
		for raw_base: Variant in bases:
			if str((raw_base as Dictionary).hex) == requested:
				target = raw_base
				break
		if target.is_empty():
			return Result.failure("crimea:arrival-airbase", "到达飞机须前往处于追溯补给中的本方空军基地")
		if int(used.get(requested, 0)) + count > int(target.limit):
			return Result.failure("crimea:arrival-air-stack", "该空军基地的活跃飞机容量不足")
		var explicit: Array = []
		for _index in count:
			explicit.append(requested)
		return Result.success(explicit)
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.limit) != int(b.limit):
			return int(a.limit) > int(b.limit)
		return str(a.hex) < str(b.hex))
	var assignments: Array = []
	for _index in count:
		var picked := ""
		for raw_base: Variant in bases:
			var base: Dictionary = raw_base
			var hex := str(base.hex)
			if int(used.get(hex, 0)) < int(base.limit):
				picked = hex
				break
		if picked.is_empty():
			return Result.failure("crimea:arrival-air-stack", "本方处于追溯补给中的空军基地没有足够活跃容量")
		used[picked] = int(used.get(picked, 0)) + 1
		assignments.append(picked)
	return Result.success(assignments)


static func _place_arrival_replacement(state: Dictionary, game: Dictionary, side: String,
		action: Dictionary, cfg: Dictionary, old_ref: String, entry: Dictionary,
		removed: Dictionary) -> Dictionary:
	var unit_id := str(entry.get("unitId", ""))
	var definition: Variant = game.unitDefinitions.get(unit_id, null)
	if not definition is Dictionary:
		return Result.failure("crimea:arrival-unit", "替换单位缺少定义：%s" % unit_id)
	var profile: Variant = (definition as Dictionary).get("profile", {})
	if not profile is Dictionary:
		return Result.failure("crimea:arrival-unit", "替换单位缺少档案：%s" % unit_id)
	if str((profile as Dictionary).get("combat_category", "")).to_lower() == "air":
		return Result.failure("crimea:arrival-replace", "替换仅支持地面单位：%s" % unit_id)
	var ref := str(entry.get("ref", (profile as Dictionary).get("name", unit_id)))
	var status: Dictionary = removed.get("status", {}) if removed is Dictionary \
		and removed.get("status") is Dictionary else {}
	var location := str(removed.get("location", "")) if removed is Dictionary else ""
	if location == "hex":
		var hex := MapData.normalize_hex(str(removed.get("hex", "")))
		if not hex.is_empty():
			var piece := _arrival_piece(state, side, entry, unit_id, ref, status)
			piece["hex"] = hex
			piece["location"] = {"kind": "hex", "hex": hex}
			var normalized := Counter.ground(piece, profile)
			normalized = _supply_unit(game, str(piece.id), normalized)
			state.units[piece.id] = normalized
			_claim_detrainable(state, game, normalized, hex)
			return Result.success("%s → %s（原位 F%s，保留状态标记）" % [old_ref, ref, hex])
	if location == "box":
		var box := str(removed.get("box", ""))
		var piece := _arrival_piece(state, side, entry, unit_id, ref, status)
		piece["location"] = {"kind": "box", "id": box}
		_append_offmap_piece(state, box, piece)
		return Result.success("%s → %s（%s 盒内替换）" % [old_ref, ref, _arrival_box_label(box)])
	var dest := _arrival_ground_destination(state, game, side, cfg, action)
	if not dest.ok:
		return dest
	_spawn_arrival_ground(state, game, side, entry, unit_id, ref, profile, dest.value, status)
	return Result.success("%s → %s（%s）" % [old_ref, ref,
		str((dest.value as Dictionary).get("label", ""))])


static func _place_arrival_entries(state: Dictionary, game: Dictionary, side: String,
		action: Dictionary, cfg: Dictionary, entries: Array, rows: Array) -> Dictionary:
	var ground_items: Array = []
	var marker_items: Array = []
	var air_items: Array = []
	for raw_entry: Variant in entries:
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var unit_id := str(entry.get("unitId", ""))
		var definition: Variant = game.unitDefinitions.get(unit_id, null)
		if not definition is Dictionary:
			return Result.failure("crimea:arrival-unit", "到达单位缺少定义：%s" % unit_id)
		var profile: Variant = (definition as Dictionary).get("profile", {})
		if not profile is Dictionary:
			return Result.failure("crimea:arrival-unit", "到达单位缺少档案：%s" % unit_id)
		var category := str((profile as Dictionary).get("combat_category", "")).to_lower()
		var unit_type := str((profile as Dictionary).get("type", ""))
		var qty := maxi(1, int(entry.get("quantity", 1)))
		var item := {"entry": entry, "unitId": unit_id, "profile": profile,
			"ref": str(entry.get("ref", (profile as Dictionary).get("name", unit_id))),
			"quantity": qty}
		if unit_type == "Marker":
			marker_items.append(item)
		elif category == "air":
			air_items.append(item)
		else:
			ground_items.append(item)
	var default_dest := {}
	if not ground_items.is_empty() or not marker_items.is_empty():
		var dest := _arrival_ground_destination(state, game, side, cfg, action)
		if not dest.ok:
			return dest
		default_dest = dest.value
	for item: Dictionary in ground_items:
		var entry: Dictionary = item.entry
		var profile: Dictionary = item.profile
		var dest := _arrival_entry_destination(state, game, side, cfg, action, entry, default_dest)
		if not dest.ok:
			return dest
		var qty := int(item.quantity)
		for _copy in qty:
			_spawn_arrival_ground(state, game, side, entry, str(item.unitId), str(item.ref),
				profile, dest.value, {})
		rows.append({"label": "到达", "value": "%s%s → %s" % [str(item.ref),
			"" if qty <= 1 else "×%d" % qty, str((dest.value as Dictionary).get("label", ""))]})
	for item: Dictionary in marker_items:
		var entry: Dictionary = item.entry
		var dest := _arrival_entry_destination(state, game, side, cfg, action, entry, default_dest)
		if not dest.ok:
			return dest
		if str((dest.value as Dictionary).get("kind", "")) != "hex":
			return Result.failure("crimea:arrival-marker", "到达标记须落在图上格：%s" % str(item.ref))
		var hex := str((dest.value as Dictionary).get("hex", ""))
		var qty := int(item.quantity)
		for _copy in qty:
			state.markers.append({"id": _next_arrival_id(state), "definitionId": str(item.unitId),
				"unitId": str(item.unitId), "group": "arrival", "side": side, "ref": str(item.ref),
				"hex": hex, "location": {"kind": "hex", "hex": hex}, "count": 1})
		rows.append({"label": "到达", "value": "%s%s → %s" % [str(item.ref),
			"" if qty <= 1 else "×%d" % qty, str((dest.value as Dictionary).get("label", ""))]})
	if not air_items.is_empty():
		var air_count := 0
		for item: Dictionary in air_items:
			air_count += int(item.quantity)
		var assignments_result := _arrival_air_assignments(state, side, action, air_count, game)
		if not assignments_result.ok:
			return assignments_result
		var assignments: Array = assignments_result.value
		var cursor := 0
		for item: Dictionary in air_items:
			var entry: Dictionary = item.entry
			var qty := int(item.quantity)
			var used_hexes: Array = []
			for _copy in qty:
				var base_hex := str(assignments[cursor])
				cursor += 1
				if not used_hexes.has(base_hex):
					used_hexes.append(base_hex)
				var piece := _arrival_piece(state, side, entry, str(item.unitId), str(item.ref), {})
				piece["hex"] = base_hex
				piece["active"] = true
				piece["location"] = {"kind": "hex", "hex": base_hex}
				state.aircraft[str(piece.id)] = piece
			rows.append({"label": "到达", "value": "%s%s → 空军基地 %s" % [str(item.ref),
				"" if qty <= 1 else "×%d" % qty, " / ".join(used_hexes)]})
	return Result.success(null)


static func _apply_arrival_event(state: Dictionary, game: Dictionary, side: String, event: String,
		cfg: Dictionary, rows: Array) -> Dictionary:
	var events: Variant = cfg.get("events", {})
	var event_cfg: Dictionary = {}
	if events is Dictionary and (events as Dictionary).get(event) is Dictionary:
		event_cfg = (events as Dictionary)[event]
	match event:
		"release_from_box":
			var box := str(event_cfg.get("box", ""))
			if box.is_empty():
				return Result.failure("crimea:arrivals-config", "release_from_box 缺少 box 配置")
			var refs: Array = []
			var raw_refs: Variant = event_cfg.get("refs", [])
			if raw_refs is Array:
				for raw_ref: Variant in (raw_refs as Array):
					refs.append(str(raw_ref))
			var names: Array = []
			var offmap: Dictionary = state.get("offMap", {}) \
				if state.get("offMap") is Dictionary else {}
			var box_list: Array = offmap.get(box, []) if offmap.get(box, []) is Array else []
			for raw_ref: Variant in refs:
				var ref := str(raw_ref)
				var found := false
				for raw_piece: Variant in box_list:
					if raw_piece is Dictionary and _arrival_unit_matches(raw_piece, side, ref):
						(raw_piece as Dictionary)["boxRelease"] = true
						found = true
						break
				names.append(ref if found else "%s（不在盒内）" % ref)
			if names.is_empty():
				names.append(_arrival_box_label(box))
			rows.append({"label": "可运出", "value": "%s（%s）" % [
				"、".join(names), _arrival_box_label(box)]})
			return Result.success(null)
		"naval_transport_roll", "naval_transport_roll_secret":
			if event_cfg.is_empty():
				return Result.failure("crimea:arrivals-config", "缺少事件配置：%s" % event)
			var threshold := int(event_cfg.get("min", 5))
			var box := str(event_cfg.get("box", "novorossiysk"))
			var ref := str(event_cfg.get("ref", "Sov Naval Transport"))
			var quantity := maxi(1, int(event_cfg.get("quantity", 1)))
			var secret := event == "naval_transport_roll_secret" \
				or bool(event_cfg.get("secret", false))
			var draw := Rng.roll_1d6(state.get("rng", {}))
			if not draw.ok:
				return draw
			state["rng"] = draw.value.rng
			var die := int(draw.value.value.total)
			var success := die >= threshold
			if success:
				var unit_id := _unit_id_by_name(game, ref)
				if unit_id.is_empty():
					return Result.failure("crimea:arrival-event", "事件单位未登记：%s" % ref)
				for _index in quantity:
					var piece := {"id": _next_arrival_id(state), "definitionId": unit_id,
						"unitId": unit_id, "group": "arrival", "side": side, "ref": ref,
						"scenarioId": str(state.get("scenarioId", "")),
						"location": {"kind": "box", "id": box}}
					_append_offmap_piece(state, box, piece)
			var outcome_text := ("%s +%d（%s）" % [ref, quantity, _arrival_box_label(box)]) \
				if success else "未获得"
			rows.append({"label": "海军运输（秘密）" if secret else "海军运输",
				"value": "掷骰 %d（%d–6 成功）→ %s" % [die, threshold, outcome_text]})
			return Result.success(null)
	return Result.failure("crimea:arrivals-event", "未接入的到达事件：%s" % event)


## L3 投影只读入口：本日期本方到达块、是否已结算、可用地面落点与空军基地。
static func arrival_choices(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var date := str(state.get("date", ""))
	var blocks := Catalog.arrivals_for(game.scenario, date, side)
	var out := {"exists": not blocks.is_empty(), "settled": false, "rows": [],
		"groundChoices": [], "airBases": [], "airCount": 0,
		"hasGround": false, "hasMarker": false, "hasAir": false, "error": ""}
	if blocks.is_empty():
		return out
	var key := "%s:%s" % [date, side]
	var logbook: Dictionary = state.get("arrivalLog", {}) \
		if state.get("arrivalLog") is Dictionary else {}
	if logbook.has(key):
		out["settled"] = true
		var rec: Variant = logbook[key]
		if rec is Dictionary and (rec as Dictionary).get("rows") is Array:
			out["rows"] = (rec as Dictionary)["rows"]
		return out
	var has_ground := false
	var has_marker := false
	var has_air := false
	var air_count := 0
	var pending_rows: Array = []
	var runtime: Variant = game.get("runtime", {})
	var raw_cfg: Variant = (runtime as Dictionary).get("arrivals", {}) if runtime is Dictionary else {}
	var cfg: Dictionary = raw_cfg if raw_cfg is Dictionary else {}
	var events_cfg: Variant = cfg.get("events", {})
	var config_events: Dictionary = events_cfg if events_cfg is Dictionary else {}
	for raw_block: Variant in blocks:
		if not raw_block is Dictionary:
			continue
		var block: Dictionary = raw_block
		var is_withdraw := str(block.get("phase", "")) == "withdraw"
		var raw_entries: Variant = block.get("entries", [])
		if raw_entries is Array:
			for raw_entry: Variant in (raw_entries as Array):
				if not raw_entry is Dictionary:
					continue
				var entry: Dictionary = raw_entry
				var ref := str(entry.get("ref", ""))
				var qty := maxi(1, int(entry.get("quantity", 1)))
				var text := ref if qty <= 1 else "%s×%d" % [ref, qty]
				if is_withdraw:
					pending_rows.append({"label": "撤编（待结算）", "value": text})
					continue
				var unit_id := str(entry.get("unitId", ""))
				var definition: Variant = game.unitDefinitions.get(unit_id, null)
				var profile: Dictionary = {}
				if definition is Dictionary and (definition as Dictionary).get("profile") is Dictionary:
					profile = (definition as Dictionary).get("profile", {})
				var unit_type := str(profile.get("type", ""))
				var category := str(profile.get("combat_category", "")).to_lower()
				pending_rows.append({"label": "到达（待结算）", "value": text})
				if unit_type == "Marker":
					has_marker = true
				elif category == "air":
					has_air = true
					air_count += qty
				else:
					has_ground = true
		var event_name := str(block.get("event", ""))
		if not event_name.is_empty():
			var ev_cfg: Dictionary = config_events.get(event_name, {}) \
				if config_events.get(event_name, {}) is Dictionary else {}
			var ev_text := event_name
			if event_name == "release_from_box":
				ev_text = "盒内单位可运出"
			elif event_name.begins_with("naval_transport_roll"):
				ev_text = "海军运输掷骰（%d–6 得 %s）" % [int(ev_cfg.get("min", 5)),
					_arrival_box_label(str(ev_cfg.get("box", "novorossiysk")))]
			pending_rows.append({"label": "事件（待结算）", "value": ev_text})
		var pax := int(block.get("pax", 0))
		if pax > 0:
			pending_rows.append({"label": "补员（待结算）", "value": "Pax +%d" % pax})
	out["rows"] = pending_rows
	out["hasGround"] = has_ground
	out["hasMarker"] = has_marker
	out["hasAir"] = has_air
	out["airCount"] = air_count
	if cfg.is_empty():
		out["error"] = "该剧本尚未配置到达结算规则"
		return out
	if has_ground or has_marker:
		if side == "soviet":
			var soviet: Dictionary = _arrival_config_section(cfg, "sovietGround")
			var boxes: Array = []
			var raw_boxes: Variant = soviet.get("boxes", ["novorossiysk"])
			if raw_boxes is Array:
				for raw_box: Variant in (raw_boxes as Array):
					var box := str(raw_box)
					if not box.is_empty() and not boxes.has(box):
						boxes.append(box)
			var hexes := _arrival_soviet_hex_config(soviet)
			for box: Variant in boxes:
				(out["groundChoices"] as Array).append({"label": _arrival_box_label(str(box)),
					"params": {"groundBox": str(box)}})
			var hex_keys: Array = hexes.keys()
			hex_keys.sort()
			for hex: Variant in hex_keys:
				if _arrival_soviet_hex_ok(state, game, str(hex)):
					(out["groundChoices"] as Array).append({
						"label": "F%s（%s）" % [str(hex), str(hexes[hex])],
						"params": {"groundHex": str(hex)}})
			if (out["groundChoices"] as Array).is_empty():
				out["error"] = "苏军地面到达无可用落点"
		else:
			var dest := _arrival_axis_ground_destination(state, game, cfg)
			if dest.ok:
				(out["groundChoices"] as Array).append({
					"label": str((dest.value as Dictionary).get("label", "")), "params": {}})
			else:
				out["error"] = str(dest.get("errorMessage", "轴心地面到达无可用落点"))
	if has_air:
		var pool := _optional_airbase_pool(state, side, game)
		if pool.is_empty():
			if str(out["error"]).is_empty():
				out["error"] = "没有处于追溯补给中的本方空军基地"
		else:
			var used: Dictionary = pool.used as Dictionary
			for raw_base: Variant in (pool.bases as Array):
				var base: Dictionary = raw_base
				var hex := str(base.hex)
				(out["airBases"] as Array).append({"hex": hex,
					"available": maxi(0, int(base.limit) - int(used.get(hex, 0)))})
			(out["airBases"] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return str(a.hex) < str(b.hex))
	return out


## 克里米亚 1.10a / 2.1b：配置启用后，把初始 Saved Pax 写入补员池并准备好印表记录。
static func _init_reinforcement_tables(state: Dictionary, game: Dictionary) -> void:
	var runtime: Variant = game.get("runtime", {})
	var raw: Variant = (runtime as Dictionary).get("reinforcementTables", {}) if runtime is Dictionary else {}
	if not raw is Dictionary or (raw as Dictionary).get("enabled", false) != true:
		return
	var cfg: Dictionary = raw
	state["reinforcementTables"] = {"enabled": true,
		"skipFirstTurn": bool(cfg.get("skipFirstTurn", false))}
	state["supplyRolls"] = {}
	state["replacementRolls"] = {}
	state["rebuildSerial"] = int(state.get("rebuildSerial", 0))
	state["rebuilds"] = state.get("rebuilds", []) if state.get("rebuilds") is Array else []
	_init_alert_pool(state, game)
	var saved: Variant = cfg.get("savedPax", {})
	if not saved is Dictionary:
		return
	var replacements: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	for raw_side: Variant in (saved as Dictionary).keys():
		var side := str(raw_side)
		var amount := int((saved as Dictionary)[raw_side])
		if amount <= 0 or side not in ["axis", "soviet"]:
			continue
		var row: Dictionary = replacements.get(side, {}) if replacements.get(side) is Dictionary else {}
		row["pax"] = int(row.get("pax", 0)) + amount
		replacements[side] = row
	state["replacements"] = replacements


## 2.4b：1943-44 未上板的警戒单位保存在场外池；补员表掷出 Alert 时随机抽取 1 个。
static func _init_alert_pool(state: Dictionary, game: Dictionary) -> void:
	var pool: Dictionary = {}
	var pools: Variant = state.get("pools", {})
	var rows: Variant = (pools as Dictionary).get("alert", []) if pools is Dictionary else []
	if rows is Array:
		for raw_row: Variant in (rows as Array):
			if not raw_row is Dictionary:
				continue
			var row: Dictionary = raw_row
			var ref := str(row.get("ref", ""))
			var count := int(row.get("count", 0))
			if ref.is_empty() or count <= 0:
				continue
			var def_id := str(row.get("definitionId", row.get("unitId", "")))
			if def_id.is_empty():
				def_id = _unit_id_by_name(game, ref)
			if pool.has(ref) and pool[ref] is Dictionary:
				pool[ref]["count"] = int(pool[ref].get("count", 0)) + count
			else:
				pool[ref] = {"ref": ref, "definitionId": def_id, "count": count}
	state["alertPool"] = pool


## 2.1b：Alert 可落在任意轴心国 HQ 格（即使被包围），不要求追溯补给或战斗模式。
static func alert_hq_hexes(state: Dictionary, side: String, game: Dictionary) -> Array:
	var out: Array = []
	for raw_unit: Variant in state.get("units", {}).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side:
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
			continue
		if not Rebuild.is_hq(_unit_profile(game, unit)):
			continue
		if not out.has(hex):
			out.append(hex)
	out.sort()
	return out


static func _draw_alert_unit(next: Dictionary) -> Dictionary:
	var pool: Dictionary = next.get("alertPool", {}) if next.get("alertPool") is Dictionary else {}
	var refs: Array = []
	var total := 0
	for raw_ref: Variant in pool.keys():
		var ref := str(raw_ref)
		var entry: Dictionary = pool[raw_ref] if pool[raw_ref] is Dictionary else {}
		var count := int(entry.get("count", 0))
		if count <= 0:
			continue
		refs.append(ref)
		total += count
	if total <= 0:
		return {}
	var picked := Rng.pick_index(next.get("rng", {}), total)
	if not picked.ok:
		return {}
	next["rng"] = picked.value.rng
	var index := int(picked.value.value)
	var chosen := ""
	for raw_ref: Variant in refs:
		var ref := str(raw_ref)
		var count := int((pool[ref] as Dictionary).get("count", 0))
		if index < count:
			chosen = ref
			break
		index -= count
	if chosen.is_empty():
		return {}
	var entry: Dictionary = pool[chosen]
	entry["count"] = int(entry.get("count", 0)) - 1
	if int(entry.get("count", 0)) <= 0:
		pool.erase(chosen)
	else:
		pool[chosen] = entry
	next["alertPool"] = pool
	return {"ref": chosen, "definitionId": str(entry.get("definitionId", ""))}


## 所有动作成功后的统一回收：带 isAlert 标记的阵亡警戒单位放回场外池（2.4b）。
static func _recycle_destroyed_alerts(state: Dictionary) -> void:
	var raw_dead: Variant = state.get("deadPile", [])
	if not raw_dead is Array:
		return
	var pool: Dictionary = state.get("alertPool", {}) if state.get("alertPool") is Dictionary else {}
	var keep: Array = []
	var changed := false
	for raw_entry: Variant in (raw_dead as Array):
		if not raw_entry is Dictionary or bool((raw_entry as Dictionary).get("isAlert", false)) != true:
			keep.append(raw_entry)
			continue
		var entry: Dictionary = raw_entry
		var ref := str(entry.get("alertPoolRef", entry.get("ref", "")))
		if ref.is_empty():
			keep.append(raw_entry)
			continue
		if pool.has(ref) and pool[ref] is Dictionary:
			pool[ref]["count"] = int((pool[ref] as Dictionary).get("count", 0)) + 1
		else:
			pool[ref] = {"ref": ref,
				"definitionId": str(entry.get("definitionId", entry.get("unitId", ""))), "count": 1}
		changed = true
	if changed:
		state["deadPile"] = keep
		state["alertPool"] = pool


## 1.10a 轴心 -2 DRM：1943-44 且 Taman（F48.08）由苏军控制。
static func _taman_soviet_controlled(state: Dictionary) -> bool:
	var hex := "48.08"
	var control: Variant = state.get("control", {})
	if control is Dictionary and (control as Dictionary).has(hex):
		return str((control as Dictionary).get(hex, "")) == "soviet"
	for raw_unit: Variant in state.get("units", {}).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if MapData.normalize_hex(str(unit.get("hex", ""))) == hex:
			return str(unit.get("side", "")) == "soviet"
	return false


static func _axis_taman_friendly(state: Dictionary) -> bool:
	var hex := "48.08"
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		var holder := str((control as Dictionary).get(hex, ""))
		if holder == "axis":
			return true
		if holder == "soviet":
			return false
	var box: Variant = state.get("boxControl", {})
	if box is Dictionary and str((box as Dictionary).get("taman", "")) == "axis":
		return true
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if raw_unit is Dictionary and MapData.normalize_hex(str((raw_unit as Dictionary).get("hex", ""))) == hex \
				and str((raw_unit as Dictionary).get("side", "")) == "axis":
			return true
	return false


## 地图区域 1.1a：Taman 半岛 = 刻赤海峡以东、F62.17 以南的陆地。
## 海峡斜穿地图，北端又接亚速海，不能按列号切：F46.10（Kolonka）/F46.11/F47.11
## 都在海峡西侧、属 1.1a 的克里米亚（「延伸至 F47.11」）。因此按陆地块判定：
## 半岛是含 Taman 城 F48.08 的那块连续陆地，海峡与锡瓦什湖把它同克里米亚隔开。
const TAMAN_ANCHOR := "48.08"
## 1.1a 的南界 F62.17（行号向南减小，故以南为 print_row <= 17）。
const TAMAN_SOUTH_ROW := 17


static func _is_taman_hex(game: Dictionary, hex: String) -> bool:
	return _taman_hex_set(game).has(MapData.normalize_hex(hex))


## 陆地块按需求一次求出并挂在本次对局的地图字典上，避免逐单位重算。
static func _taman_hex_set(game: Dictionary) -> Dictionary:
	var map: Dictionary = game.get("map", {})
	var cached: Variant = map.get("_taman_hexes", null)
	if cached is Dictionary:
		return cached
	var block := {}
	if not MapData.hex_at(map, TAMAN_ANCHOR).get("on_map", false):
		return block
	block[TAMAN_ANCHOR] = true
	var queue: Array = [TAMAN_ANCHOR]
	while not queue.is_empty():
		var hex: String = queue.pop_back()
		for raw_next: Variant in MapData.neighbors_at(map, hex):
			var next := str(raw_next)
			if block.has(next) or not _is_plain_land_hex(map, next):
				continue
			block[next] = true
			queue.append(next)
	map["_taman_hexes"] = block
	return block


static func _is_plain_land_hex(map: Dictionary, hex: String) -> bool:
	var cell: Dictionary = MapData.hex_at(map, hex)
	if not cell.get("on_map", false):
		return false
	if int(cell.get("print_row", 0)) > TAMAN_SOUTH_ROW:
		return false
	if str(cell.get("terrain_status", "")) == "blocked_water":
		return false
	return str(cell.get("terrain", "")) not in ["Blocked", "Kerch Strait"]


static func _axis_taman_ground(state: Dictionary, game: Dictionary) -> bool:
	for raw_unit: Variant in state.get("units", {}).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "axis":
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if not hex.is_empty() and _is_taman_hex(game, hex):
			return true
	return false


## 2.1b 轴心 -2 DRM / §2.1a F7.34 停源：4th Ukrainian Front 已抵达（含 05 OoA 掷骰到场
## 的 fu.arrived），或与第三冬合用时克里米亚自乌克兰孤立。
static func _axis_fourth_ukr_arrived(state: Dictionary, game: Dictionary) -> bool:
	if bool(state.get("fourthUkrainianFrontArrived", false)) \
			or bool(state.get("crimeaIsolatedFromUkraine", false)):
		return true
	var raw_fu: Variant = state.get("fourthUkrainian", {})
	if raw_fu is Dictionary and bool((raw_fu as Dictionary).get("arrived", false)):
		return true
	for raw_unit: Variant in state.get("units", {}).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "soviet":
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
			continue
		var profile := _unit_profile(game, unit)
		if Rebuild.is_front_hq(profile) and str(profile.get("name", "")).contains("4th Ukr"):
			return true
	return false


static func _reinforcement_tables_enabled(state: Dictionary) -> bool:
	var raw: Variant = state.get("reinforcementTables", {})
	return raw is Dictionary and (raw as Dictionary).get("enabled", false) == true


static func _skip_reinforcement_rolls(state: Dictionary) -> bool:
	if not _reinforcement_tables_enabled(state):
		return false
	var raw: Dictionary = state.reinforcementTables
	return bool(raw.get("skipFirstTurn", false)) and int(state.get("turn", 1)) <= 1


static func _roll_key(state: Dictionary, side: String) -> String:
	return "%d:%s" % [int(state.get("turn", 1)), side]


static func _missing_reinforcement_rolls(state: Dictionary, side: String) -> Array:
	if not _reinforcement_tables_enabled(state) or _skip_reinforcement_rolls(state):
		return []
	var key := _roll_key(state, side)
	var missing: Array = []
	var supply: Variant = state.get("supplyRolls", {})
	if not supply is Dictionary or not (supply as Dictionary).has(key):
		missing.append("补给表")
	var replacements: Variant = state.get("replacementRolls", {})
	if not replacements is Dictionary or not (replacements as Dictionary).has(key):
		missing.append("补员表")
	return missing


static func _table_roll_phase_check(state: Dictionary, label: String) -> Variant:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:table-phase", "%s只能在本方增援阶段掷骰" % label)
	if not _reinforcement_tables_enabled(state):
		return Result.failure("crimea:tables-disabled", "本剧本未启用补给/补员印表")
	if _skip_reinforcement_rolls(state):
		return Result.failure("crimea:tables-first-turn", "首回合不进行补给或补员掷骰")
	return null


static func _commit_state(state: Dictionary, next: Dictionary) -> void:
	for key: Variant in next.keys():
		state[key] = next[key]


## 辅助卡 Supply 表掷骰：Axis 1941-42 放 11 集团军 HQ 的德国轨距卸车格，否则放地图边缘补给源，
## 1943-44 全部 SP 入 Constanta Box；苏军放 Novorossiysk Box（或 action.hex 指定的在场方面军 HQ 格）。
static func _roll_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var blocked: Variant = _table_roll_phase_check(state, "补给表")
	if blocked != null:
		return blocked
	var key := _roll_key(state, side)
	var rolls: Variant = state.get("supplyRolls", {})
	if rolls is Dictionary and (rolls as Dictionary).has(key):
		return Result.failure("crimea:supply-rolled", "本回合补给表已掷过")
	var date := str(state.get("date", ""))
	var period := Tables.period_for_date(date)
	if period.is_empty():
		return Result.failure("crimea:supply-period", "当前日期没有可用补给表列")
	var supply_period := Tables.supply_period_for_date(side, date)
	var constanta_limit := Tables.constanta_limit(side, period)
	var constanta_forced := Tables.constanta_forced(side, period)
	var raw_constanta: Variant = action.get("constantaTokens", 0)
	if not (raw_constanta is int or raw_constanta is float) \
			or float(raw_constanta) != float(int(raw_constanta)) \
			or int(raw_constanta) < 0 or int(raw_constanta) > constanta_limit:
		return Result.failure("crimea:supply-constanta",
			"Constanta Box 最多可放 %dT" % constanta_limit)
	var constanta := int(raw_constanta)
	var raw_taman: Variant = action.get("tamanTokens", 0)
	if not (raw_taman is int or raw_taman is float) \
			or float(raw_taman) != float(int(raw_taman)) or int(raw_taman) < 0:
		return Result.failure("crimea:supply-taman", "Taman 放置 T 数无效")
	var taman := int(raw_taman)
	if taman > 0:
		if side != "axis":
			return Result.failure("crimea:supply-taman", "只有轴心可用事件 16 的 Taman 放置")
		var counters0: Dictionary = _random_events_state(state).counters
		var cap0 := int(counters0.get("axisTamanSupply", 0))
		if taman > cap0:
			return Result.failure("crimea:supply-taman", "Taman 空中索道容量不足（剩 %dT）" % cap0)
		if not _axis_taman_friendly(state):
			return Result.failure("crimea:supply-taman", "Taman（F48.08）须由轴心控制才能放置")
	var dest: Dictionary
	if constanta_forced:
		dest = Result.success({"kind": "box", "box": "constanta"})
	else:
		dest = _supply_table_destination(state, game, side, action)
	if not dest.ok:
		return dest
	var next: Dictionary = state.duplicate(true)
	var draw := Rng.roll_dice(next.get("rng", {}), 2)
	if not draw.ok:
		return draw
	var value: Dictionary = draw.value.value
	var faces: Array = value.faces
	var total := int(value.total)
	var drm := 0
	if side == "axis":
		if str(next.get("weather", {}).get("ground", "")) == "mud":
			drm -= 1
		if _axis_fourth_ukr_arrived(next, game):
			drm -= 2
	elif side == "soviet":
		if Tables.soviet_taman_supply_drm_window(date) and not _axis_taman_ground(next, game):
			drm -= 5
	var event_supply_drm: Variant = (next.get("eventTurnMods", {}) as Dictionary).get("supplyDrm", {}) \
		if next.get("eventTurnMods") is Dictionary else {}
	if event_supply_drm is Dictionary:
		drm += int((event_supply_drm as Dictionary).get(side, 0))
	var modified := clampi(total + drm, 2, 12)
	var result := Tables.supply_tokens(side, supply_period, modified)
	if not result.ok:
		return result
	var tokens := int(result.value)
	if constanta > tokens:
		return Result.failure("crimea:supply-constanta", "Constanta Box 的 T 数超过本次补给")
	if constanta + taman > tokens:
		return Result.failure("crimea:supply-taman", "Constanta/Taman 放置总量超过本次补给所得")
	var main_tokens := tokens - constanta - taman
	if main_tokens > 0:
		_place_supply_tokens(next, side, dest.value, main_tokens)
	if constanta > 0:
		_place_supply_tokens(next, "axis", {"kind": "box", "box": "constanta"}, constanta)
	if taman > 0:
		_place_supply_tokens(next, "axis", {"kind": "hex", "hex": "48.08"}, taman)
		var rec_taman := _random_events_state(next)
		var counters_taman: Dictionary = rec_taman.counters
		counters_taman["axisTamanSupply"] = maxi(0, int(counters_taman.get("axisTamanSupply", 0)) - taman)
		rec_taman["counters"] = counters_taman
		next["randomEvents"] = rec_taman
	var front_breakdown: Array = []
	if supply_period == Tables.PERIOD_APR_MAY_44:
		var coastal_sp := 3 if modified >= 8 else 2
		front_breakdown = [
			{"front": "4th Ukrainian Front", "sp": 5, "tokens": 20},
			{"front": "Coastal Front", "sp": coastal_sp, "tokens": coastal_sp * 4},
		]
	var next_rolls: Dictionary = next.get("supplyRolls", {}) \
		if next.get("supplyRolls") is Dictionary else {}
	next_rolls[key] = {"turn": int(state.get("turn", 1)), "side": side, "dice": faces,
		"total": total, "drm": drm, "modified": modified, "tokens": tokens,
		"supplyPeriod": supply_period, "destination": dest.value,
		"constantaTokens": constanta, "constantaForced": constanta_forced,
		"tamanTokens": taman, "frontBreakdown": front_breakdown}
	next["supplyRolls"] = next_rolls
	next["rng"] = draw.value.rng
	_commit_state(state, next)
	return Result.success(state)


## 辅助卡 Replacement 表掷骰：Pax 入可保存补员池；11-12 未修正骰另给 Special Result。
static func _roll_replacements(state: Dictionary, side: String, _action: Dictionary, game: Dictionary) -> Dictionary:
	var blocked: Variant = _table_roll_phase_check(state, "补员表")
	if blocked != null:
		return blocked
	var key := _roll_key(state, side)
	var rolls: Variant = state.get("replacementRolls", {})
	if rolls is Dictionary and (rolls as Dictionary).has(key):
		return Result.failure("crimea:replacement-rolled", "本回合补员表已掷过")
	var period := Tables.period_for_date(str(state.get("date", "")))
	if period.is_empty():
		return Result.failure("crimea:replacement-period", "当前日期没有可用补员表列")
	var next: Dictionary = state.duplicate(true)
	var draw := Rng.roll_dice(next.get("rng", {}), 2)
	if not draw.ok:
		return draw
	var value: Dictionary = draw.value.value
	var faces: Array = value.faces
	var total := int(value.total)
	var drm := 0
	if side == "axis":
		if str(next.get("weather", {}).get("ground", "")) == "mud":
			drm -= 1
		if period == Tables.PERIOD_SEP_43_MAY_44 and _taman_soviet_controlled(next):
			drm -= 2
	var event_repl_drm: Variant = (next.get("eventTurnMods", {}) as Dictionary).get("replacementDrm", {}) \
		if next.get("eventTurnMods") is Dictionary else {}
	if event_repl_drm is Dictionary:
		drm += int((event_repl_drm as Dictionary).get(side, 0))
	var modified := clampi(total + drm, 2, 12)
	var outcome := Tables.replacement(side, period, modified, total)
	if outcome.is_empty():
		return Result.failure("crimea:replacement-table", "当前日期没有可用补员表列")
	var pax := int(outcome.get("pax", 0))
	var eq_gain: Array = []
	var raw_eq_gain: Variant = outcome.get("eq", [])
	if raw_eq_gain is Array:
		for raw_value: Variant in (raw_eq_gain as Array):
			if raw_value is int or raw_value is float:
				eq_gain.append(int(raw_value))
	var air_gain := int(outcome.get("air", 0))
	var alert_gain := int(outcome.get("alert", 0))
	var special_gain := int(outcome.get("special", 0))
	var replacements: Dictionary = next.get("replacements", {}) \
		if next.get("replacements") is Dictionary else {}
	var row: Dictionary = replacements.get(side, {}) \
		if replacements.get(side) is Dictionary else {}
	var changed := false
	if pax > 0:
		row["pax"] = int(row.get("pax", 0)) + pax
		changed = true
	if not eq_gain.is_empty():
		var pool: Array = row.get("eq", []) if row.get("eq") is Array else []
		pool = pool.duplicate()
		pool.append_array(eq_gain)
		row["eq"] = pool
		changed = true
	if air_gain > 0:
		row["air"] = int(row.get("air", 0)) + air_gain
		changed = true
	if special_gain > 0:
		row["special"] = int(row.get("special", 0)) + special_gain
		changed = true
	if changed:
		replacements[side] = row
		next["replacements"] = replacements
	next["rng"] = draw.value.rng
	var alert_drawn: Dictionary = {}
	var alert_discarded := ""
	if alert_gain > 0 and side == "axis":
		if alert_hq_hexes(next, side, game).is_empty():
			alert_discarded = "no-hq"
		else:
			var drawn := _draw_alert_unit(next)
			if drawn.is_empty():
				alert_discarded = "empty-pool"
			else:
				alert_drawn = drawn
				next["pendingAlert"] = {"side": side, "definitionId": str(drawn.definitionId),
					"ref": str(drawn.ref), "turn": int(next.get("turn", 1))}
	var next_rolls: Dictionary = next.get("replacementRolls", {}) \
		if next.get("replacementRolls") is Dictionary else {}
	next_rolls[key] = {"turn": int(state.get("turn", 1)), "side": side, "dice": faces,
		"total": total, "drm": drm, "modified": modified, "result": outcome,
		"alertDrawn": alert_drawn, "alertDiscarded": alert_discarded,
		"specialTargets": _special_rebuild_targets(next, game, side)}
	next["replacementRolls"] = next_rolls
	_commit_state(state, next)
	return Result.success(state)


## 1.10a + 13.5 + 第 12 页 Common Rebuild Table：从死亡堆重建地面单位。
## 消耗可保存 Pax；轴心落任意处于追溯补给的 HQ 格，苏军落在场方面军 HQ 格或 Novorossiysk Box。
static func _rebuild_dead_unit(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:rebuild-phase", "重建只能在本方增援阶段进行")
	if not _reinforcement_tables_enabled(state):
		return Result.failure("crimea:rebuild-disabled", "本剧本未启用补给/补员印表")
	if _scenario_meta(game).get("no_rebuilds", false) == true:
		return Result.failure("crimea:rebuild-disabled", "本剧本禁止重建")
	var raw_dead: Variant = state.get("deadPile", [])
	if not raw_dead is Array:
		return Result.failure("crimea:rebuild-unit", "死亡堆记录不可用")
	var raw_index: Variant = action.get("deadIndex", null)
	if not (raw_index is int or raw_index is float) \
			or float(raw_index) != float(int(raw_index)):
		return Result.failure("crimea:rebuild-unit", "请选择死亡堆中的单位")
	var index := int(raw_index)
	if index < 0 or index >= (raw_dead as Array).size():
		return Result.failure("crimea:rebuild-unit", "死亡堆中没有该单位")
	var entry: Dictionary = (raw_dead as Array)[index]
	var def_id := str(entry.get("definitionId", entry.get("unitId", "")))
	if def_id.is_empty():
		def_id = _unit_id_by_name(game, str(entry.get("ref", "")))
	var profile := _unit_profile_by_id(game, def_id)
	if profile.is_empty():
		return Result.failure("crimea:rebuild-unit", "死亡堆单位缺少定义")
	if str(profile.get("combat_category", "")) == "air":
		return Result.failure("crimea:rebuild-air", "空军单位须用 Air 补员结果恢复或重建")
	var faction := str(profile.get("faction", ""))
	var owner := "soviet" if faction == "SOV" else ("axis" if faction == "AXIS" else "")
	if owner != side:
		return Result.failure("crimea:rebuild-side", "只能重建本方的死亡堆单位")
	var raw_steps: Variant = action.get("steps", 1)
	if not (raw_steps is int or raw_steps is float) \
			or float(raw_steps) != float(int(raw_steps)):
		return Result.failure("crimea:rebuild-steps", "重建步数无效")
	var steps := int(raw_steps)
	var cost := Rebuild.total_cost(profile, steps)
	if cost.get("ok", false) != true:
		return Result.failure("crimea:rebuild-steps", str(cost.get("reason", "该单位不能重建")))
	var resources: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	var row: Dictionary = resources.get(side, {}) if resources.get(side) is Dictionary else {}
	var payment := Rebuild.payment(profile, steps, row)
	if payment.get("ok", false) != true:
		match str(payment.get("resource", "")):
			"pax":
				return Result.failure("crimea:rebuild-pax", str(payment.get("reason", "Pax 不足")))
			"eq":
				return Result.failure("crimea:rebuild-eq", str(payment.get("reason", "Eq 不足")))
			"special":
				return Result.failure("crimea:rebuild-special", str(payment.get("reason", "特殊重建结果不足")))
			_:
				return Result.failure("crimea:rebuild-steps", str(payment.get("reason", "该单位不能重建")))
	var pax_cost := int(payment.get("pax", 0))
	var eq_cost := int(payment.get("eq", 0))
	var eq_values: Array = payment.get("eqValues", []) if payment.get("eqValues") is Array else []
	var special_cost := int(payment.get("special", 0))
	var period := Tables.period_for_date(str(state.get("date", "")))
	if side == "axis" and str(profile.get("nation", "")) != "Ge":
		if eq_cost > 0:
			return Result.failure("crimea:rebuild-axis-nation", "Eq 只能用于重建德军单位")
		if period == Tables.PERIOD_SEP_43_MAY_44 and pax_cost > 0:
			return Result.failure("crimea:rebuild-axis-nation", "1943-44 轴心 Pax 只能用于重建德军单位")
	var requested_mode := str(action.get("mode", "combat"))
	var active_mode := "strat" if requested_mode == "strategic" else requested_mode
	if Modes.active_mode_fields(active_mode).get("ok", false) != true:
		return Result.failure("crimea:rebuild-mode", "重建后的模式无效")
	var placement := _rebuild_destination(state, side, action, game)
	if not placement.ok:
		return placement
	var next: Dictionary = state.duplicate(true)
	var next_dead: Array = next.deadPile
	next_dead.remove_at(index)
	next["deadPile"] = next_dead
	var next_replacements: Dictionary = next.replacements
	var next_row: Dictionary = next_replacements[side]
	next_row["pax"] = int(next_row.get("pax", 0)) - pax_cost
	if eq_cost > 0:
		var remaining_eq: Array = next_row.get("eq", []) \
			if next_row.get("eq") is Array else []
		remaining_eq = remaining_eq.duplicate()
		for raw_used: Variant in eq_values:
			for i in range(remaining_eq.size()):
				if int(remaining_eq[i]) == int(raw_used):
					remaining_eq.remove_at(i)
					break
		next_row["eq"] = remaining_eq
	if special_cost > 0:
		next_row["special"] = int(next_row.get("special", 0)) - special_cost
	next_replacements[side] = next_row
	next["replacements"] = next_replacements
	var scenario_id := str(next.get("scenarioId", ""))
	var serial := int(next.get("rebuildSerial", 0)) + 1
	next["rebuildSerial"] = serial
	var new_id := "%s:rebuilt:%d" % [scenario_id, serial]
	var max_steps := int(cost.get("maxSteps", 1))
	var profile_name := str(profile.get("name", entry.get("ref", def_id)))
	## 通规 13.5b：原单位的补给状态与模式不带入重建单位；只从定义生成干净的新算子。
	var piece := {
		"id": new_id,
		"definitionId": def_id,
		"unitId": def_id,
		"group": "rebuilt",
		"side": side,
		"ref": profile_name,
		"scenarioId": scenario_id,
		"steps_lost": max_steps - steps,
		"stepsLost": max_steps - steps,
	}
	if steps < max_steps:
		piece["reduced"] = true
	Modes.set_active_mode(piece, active_mode)
	var placed: Dictionary = placement.value
	if str(placed.get("kind", "")) == "hex":
		var hex := str(placed.get("hex", ""))
		piece["hex"] = hex
		piece["location"] = {"kind": "hex", "hex": hex}
		var normalized := Counter.ground(piece, profile)
		normalized = _supply_unit(game, new_id, normalized)
		Modes.set_active_mode(normalized, active_mode)
		next.units[new_id] = normalized
		_claim_detrainable(next, game, normalized, hex)
	else:
		var box := str(placed.get("box", ""))
		piece["location"] = {"kind": "box", "id": box}
		var offmap: Dictionary = next.get("offMap", {}) if next.get("offMap") is Dictionary else {}
		if not offmap.has(box) or not offmap[box] is Array:
			offmap[box] = []
		(offmap[box] as Array).append(piece)
		next["offMap"] = offmap
	var log: Array = next.get("rebuilds", []) if next.get("rebuilds") is Array else []
	log.append({"turn": int(next.get("turn", 1)), "side": side, "id": new_id,
		"unitId": def_id, "ref": profile_name, "steps": steps, "maxSteps": max_steps,
		"pax": pax_cost, "eqUsed": eq_values, "special": special_cost,
		"location": piece.location})
	next["rebuilds"] = log
	_commit_state(state, next)
	return Result.success(state)


## 1.10a Alert：把抽到的警戒单位放到轴心任一出场 HQ 格（即使被包围），随后清除待放置回执。
static func _place_alert_unit(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:alert-phase", "放置 Alert 单位只能在本方增援阶段进行")
	var raw_pending: Variant = state.get("pendingAlert", null)
	if not raw_pending is Dictionary or (raw_pending as Dictionary).is_empty():
		return Result.failure("crimea:alert-none", "没有待放置的 Alert 警戒单位")
	var pending: Dictionary = raw_pending
	if str(pending.get("side", "")) != side:
		return Result.failure("crimea:alert-none", "没有本方待放置的 Alert 警戒单位")
	var hex := MapData.normalize_hex(str(action.get("hex", "")))
	if hex.is_empty() or not alert_hq_hexes(state, side, game).has(hex):
		return Result.failure("crimea:alert-hq", "Alert 警戒单位须放到任一本方 HQ 格")
	var def_id := str(pending.get("definitionId", ""))
	if def_id.is_empty():
		def_id = _unit_id_by_name(game, str(pending.get("ref", "")))
	var profile := _unit_profile_by_id(game, def_id)
	if profile.is_empty():
		return Result.failure("crimea:alert-unit", "警戒单位缺少定义")
	var next: Dictionary = state.duplicate(true)
	var serial := int(next.get("alertSerial", 0)) + 1
	next["alertSerial"] = serial
	var new_id := "%s:alert:%d" % [str(next.get("scenarioId", "")), serial]
	var ref := str(pending.get("ref", profile.get("name", def_id)))
	var piece := {"id": new_id, "definitionId": def_id, "unitId": def_id,
		"group": "alert", "side": side, "ref": ref, "hex": hex,
		"location": {"kind": "hex", "hex": hex}, "mode": "combat",
		"isAlert": true, "alertPoolRef": ref, "alertPlacedTurn": int(next.get("turn", 1))}
	var normalized := Counter.ground(piece, profile)
	next.units[new_id] = normalized
	var log: Array = next.get("alertPlacements", []) if next.get("alertPlacements") is Array else []
	log.append({"turn": int(next.get("turn", 1)), "side": side, "id": new_id,
		"unitId": def_id, "ref": ref, "hex": hex})
	next["alertPlacements"] = log
	_commit_state(state, next)
	state.erase("pendingAlert")
	return Result.success(state)


## 1.10a Air：把图上受损空军单位恢复完整，消耗 1 次 Air 结果。
static func _recover_air_unit(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:air-replacement-phase", "Air 补员只能在本方增援阶段进行")
	if not _reinforcement_tables_enabled(state):
		return Result.failure("crimea:air-replacement-disabled", "本剧本未启用补给/补员印表")
	var id := str(action.get("aircraftId", ""))
	var raw_plane: Variant = (state.get("aircraft", {}) as Dictionary).get(id, null)
	if not raw_plane is Dictionary:
		return Result.failure("crimea:air-replacement-unit", "未找到该空军单位")
	var plane: Dictionary = raw_plane
	if str(plane.get("side", "")) != side:
		return Result.failure("crimea:air-replacement-side", "只能恢复本方的受损空军单位")
	var hex := MapData.normalize_hex(str(plane.get("hex", "")))
	if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
		return Result.failure("crimea:air-replacement-unit", "只能恢复图上的受损空军单位")
	if bool(plane.get("reduced", false)) != true:
		return Result.failure("crimea:air-replacement-unit", "该空军单位未受损，无需恢复")
	var replacements: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	var row: Dictionary = replacements.get(side, {}) if replacements.get(side) is Dictionary else {}
	if int(row.get("air", 0)) <= 0:
		return Result.failure("crimea:air-replacement-resource", "当前没有可用的 Air 补员结果")
	var next: Dictionary = state.duplicate(true)
	var next_row: Dictionary = next.replacements[side]
	next_row["air"] = int(next_row.get("air", 0)) - 1
	next.replacements[side] = next_row
	var next_plane: Dictionary = next.aircraft[id]
	next_plane["reduced"] = false
	if next_plane.has("steps_lost"):
		next_plane["steps_lost"] = 0
	next.aircraft[id] = next_plane
	var log: Array = next.get("airReplacements", []) if next.get("airReplacements") is Array else []
	log.append({"turn": int(next.get("turn", 1)), "side": side, "kind": "recover",
		"aircraftId": id, "unitId": str(next_plane.get("unitId", next_plane.get("definitionId", ""))),
		"ref": str(next_plane.get("ref", "")), "hex": hex})
	next["airReplacements"] = log
	_commit_state(state, next)
	return Result.success(state)


static func _available_airbase_hexes(state: Dictionary, side: String, game: Dictionary) -> Array:
	var pool := _optional_airbase_pool(state, side, game)
	if pool.is_empty():
		return []
	var used: Dictionary = pool.used if pool.get("used") is Dictionary else {}
	var bases: Array = []
	for raw_base: Variant in (pool.get("bases", []) as Array):
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		var hex := str(base.get("hex", ""))
		if int(used.get(hex, 0)) < int(base.get("limit", 0)):
			bases.append(base)
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.limit) != int(b.limit):
			return int(a.limit) > int(b.limit)
		return str(a.hex) < str(b.hex))
	var out: Array = []
	for raw_base: Variant in bases:
		out.append(str((raw_base as Dictionary).hex))
	return out


## 1.10a Air：从死亡堆重建 1 个完整空军单位，落在处于追溯补给且有空余活跃容量的本方空军基地。
static func _rebuild_air_unit(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:air-replacement-phase", "Air 补员只能在本方增援阶段进行")
	if not _reinforcement_tables_enabled(state):
		return Result.failure("crimea:air-replacement-disabled", "本剧本未启用补给/补员印表")
	var raw_dead: Variant = state.get("deadPile", [])
	if not raw_dead is Array:
		return Result.failure("crimea:air-replacement-unit", "死亡堆记录不可用")
	var raw_index: Variant = action.get("deadIndex", null)
	if not (raw_index is int or raw_index is float) \
			or float(raw_index) != float(int(raw_index)):
		return Result.failure("crimea:air-replacement-unit", "请选择死亡堆中的空军单位")
	var index := int(raw_index)
	if index < 0 or index >= (raw_dead as Array).size():
		return Result.failure("crimea:air-replacement-unit", "死亡堆中没有该空军单位")
	var entry: Dictionary = (raw_dead as Array)[index]
	var def_id := str(entry.get("definitionId", entry.get("unitId", "")))
	if def_id.is_empty():
		def_id = _unit_id_by_name(game, str(entry.get("ref", "")))
	var profile := _unit_profile_by_id(game, def_id)
	if profile.is_empty() or str(profile.get("combat_category", "")) != "air":
		return Result.failure("crimea:air-replacement-unit", "死亡堆中的该条目不是空军单位")
	var faction := str(profile.get("faction", ""))
	var owner := "soviet" if faction == "SOV" else ("axis" if faction == "AXIS" else "")
	if owner != side:
		return Result.failure("crimea:air-replacement-side", "只能重建本方的死亡堆空军单位")
	var replacements: Dictionary = state.get("replacements", {}) \
		if state.get("replacements") is Dictionary else {}
	var row: Dictionary = replacements.get(side, {}) if replacements.get(side) is Dictionary else {}
	if int(row.get("air", 0)) <= 0:
		return Result.failure("crimea:air-replacement-resource", "当前没有可用的 Air 补员结果")
	var bases := _available_airbase_hexes(state, side, game)
	if bases.is_empty():
		return Result.failure("crimea:air-replacement-base", "没有处于追溯补给且有空余容量的本方空军基地")
	var requested := MapData.normalize_hex(str(action.get("airHex", action.get("hex", ""))))
	var base_hex := str(bases[0])
	if not requested.is_empty():
		if not bases.has(requested):
			return Result.failure("crimea:air-replacement-base", "该空军基地不在追溯补给中或无空余活跃容量")
		base_hex = requested
	var next: Dictionary = state.duplicate(true)
	var next_dead: Array = next.deadPile
	next_dead.remove_at(index)
	next["deadPile"] = next_dead
	var next_row: Dictionary = next.replacements[side]
	next_row["air"] = int(next_row.get("air", 0)) - 1
	next.replacements[side] = next_row
	var serial := int(next.get("airRebuildSerial", 0)) + 1
	next["airRebuildSerial"] = serial
	var scenario_id := str(next.get("scenarioId", ""))
	var new_id := "%s:air_rebuilt:%d" % [scenario_id, serial]
	var profile_name := str(profile.get("name", entry.get("ref", def_id)))
	var piece := {"id": new_id, "definitionId": def_id, "unitId": def_id,
		"group": "air", "side": side, "ref": profile_name, "scenarioId": scenario_id,
		"hex": base_hex, "location": {"kind": "hex", "hex": base_hex},
		"active": true, "reduced": false}
	next.aircraft[new_id] = piece
	var log: Array = next.get("airReplacements", []) if next.get("airReplacements") is Array else []
	log.append({"turn": int(next.get("turn", 1)), "side": side, "kind": "rebuild",
		"aircraftId": new_id, "unitId": def_id, "ref": profile_name, "hex": base_hex})
	next["airReplacements"] = log
	_commit_state(state, next)
	return Result.success(state)


## 供 L3 投影读取与运行时同口径的 Air 恢复/重建候选；只读，不修改状态。
static func air_replacement_choices(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var out := {"recover": [], "rebuild": [], "noBase": false}
	if not _reinforcement_tables_enabled(state):
		return out
	for raw_id: Variant in (state.get("aircraft", {}) as Dictionary).keys():
		var plane: Variant = state.aircraft[raw_id]
		if not plane is Dictionary:
			continue
		var row: Dictionary = plane
		if str(row.get("side", "")) != side or bool(row.get("reduced", false)) != true:
			continue
		var hex := MapData.normalize_hex(str(row.get("hex", "")))
		if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
			continue
		out["recover"].append({"id": str(raw_id), "ref": str(row.get("ref", "")), "hex": hex})
	(out["recover"] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.id) < str(b.id))
	var bases := _available_airbase_hexes(state, side, game)
	for index in (state.get("deadPile", []) as Array).size():
		var raw_entry: Variant = state.deadPile[index]
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var def_id := str(entry.get("definitionId", entry.get("unitId", "")))
		if def_id.is_empty():
			def_id = _unit_id_by_name(game, str(entry.get("ref", "")))
		var profile := _unit_profile_by_id(game, def_id)
		if profile.is_empty() or str(profile.get("combat_category", "")) != "air":
			continue
		var faction := str(profile.get("faction", ""))
		var owner := "soviet" if faction == "SOV" else ("axis" if faction == "AXIS" else "")
		if owner != side:
			continue
		var wing := {"deadIndex": index, "ref": str(profile.get("name", entry.get("ref", def_id))),
			"unitId": def_id, "bases": bases.duplicate()}
		out["rebuild"].append(wing)
		if bases.is_empty():
			out["noBase"] = true
	return out


## 供 L3 投影读取与运行时同口径的重建落点资格；只读，不修改状态。
static func rebuild_placement(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	return _rebuild_destination(state, side, action, game)


static func _rebuild_destination(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var requested := MapData.normalize_hex(str(action.get("hqHex", "")))
	if side == "axis":
		var date := str(state.get("date", ""))
		## 2.1b：1943-10-26 起轴心重建只在 Constanta Box 进行。
		if Tables.axis_constanta_rebuild_only(date):
			return Result.success({"kind": "box", "box": "constanta"})
		var network := _supply_network(state, "axis", game)
		var candidates: Array = []
		for raw_unit: Variant in state.get("units", {}).values():
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != "axis":
				continue
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
				continue
			if not _is_hq_profile(_unit_profile(game, unit)) or not _hq_can_host_rebuild(unit):
				continue
			if network.has_trace(hex, "wheel"):
				candidates.append({"hex": hex, "id": str(unit.get("id", ""))})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.hex) < str(b.hex))
		if candidates.is_empty():
			return Result.failure("crimea:rebuild-hq", "没有处于追溯补给的轴心 HQ 可作重建落点")
		if not requested.is_empty():
			for raw_candidate: Variant in candidates:
				if str((raw_candidate as Dictionary).hex) == requested:
					return Result.success({"kind": "hex", "hex": requested})
			return Result.failure("crimea:rebuild-hq", "该 HQ 格不在追溯补给中或不是轴心 HQ")
		return Result.success({"kind": "hex", "hex": str(candidates[0].hex)})
	if side == "soviet":
		var fronts: Array = []
		for raw_unit: Variant in state.get("units", {}).values():
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != "soviet":
				continue
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if hex.is_empty() or not MapData.hex_at(game.map, hex).get("on_map", false):
				continue
			if Rebuild.is_front_hq(_unit_profile(game, unit)) and _hq_can_host_rebuild(unit):
				fronts.append(hex)
		fronts.sort()
		if not requested.is_empty():
			if fronts.has(requested):
				return Result.success({"kind": "hex", "hex": requested})
			return Result.failure("crimea:rebuild-hq", "苏军重建须落在场方面军 HQ 格或 Novorossiysk Box")
		if not fronts.is_empty():
			return Result.success({"kind": "hex", "hex": str(fronts[0])})
		return Result.success({"kind": "box", "box": "novorossiysk"})
	return Result.failure("crimea:rebuild-hq", "未知阵营：%s" % side)


## 通规 13.5a / 5.10e：可承接重建的 HQ 须处于战斗模式；DG 朝战斗面仍可重建。
static func _hq_can_host_rebuild(unit: Dictionary) -> bool:
	if Modes.is_strategic(unit):
		return false
	return Modes.hq_can_rebuild(StandardContext.mode_state(unit))


static func _supply_table_destination(state: Dictionary, game: Dictionary, side: String,
		action: Dictionary) -> Dictionary:
	if side == "axis":
		var hq_hex := ""
		var found := _optional_hq_hex(state, "axis", "Ge HQ 11 Army")
		if found.ok:
			var candidate := str(found.value)
			if _optional_ground_hex_ok(state, game, "axis", candidate) \
					and _detrainable_hex(game.map, candidate) \
					and int(candidate.get_slice(".", 0)) < 34:
				hq_hex = candidate
		if not hq_hex.is_empty():
			return Result.success({"kind": "hex", "hex": hq_hex})
		var edge := _map_edge_supply_source(state, game, "axis")
		if edge.is_empty():
			return Result.failure("crimea:supply-destination",
				"11 集团军 HQ 不在合法德国轨距卸车格，且无可用地图边缘补给源")
		return Result.success({"kind": "hex", "hex": edge})
	if side == "soviet":
		var raw_hex := str(action.get("hex", "")).strip_edges()
		if not raw_hex.is_empty():
			var hex := MapData.normalize_hex(raw_hex)
			if not _front_hq_hex_in_play(state, game, "soviet", hex):
				return Result.failure("crimea:supply-front-hq",
					"苏军补给只可放 Novorossiysk Box 或在场方面军 HQ 格")
			return Result.success({"kind": "hex", "hex": hex})
		return Result.success({"kind": "box", "box": "novorossiysk"})
	return Result.failure("crimea:supply-destination", "未知阵营：%s" % side)


static func _map_edge_supply_source(state: Dictionary, game: Dictionary, side: String) -> String:
	for raw: Variant in _supply_sources(state, side, game):
		var hex := MapData.normalize_hex(str(raw))
		if hex.is_empty():
			continue
		var cell := MapData.hex_at(game.map, hex)
		if not cell.get("on_map", false) or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
			continue
		var control: Variant = state.get("control", {})
		if control is Dictionary:
			var owner := str((control as Dictionary).get(hex, ""))
			if not owner.is_empty() and owner != side:
				continue
		var enemy := false
		for raw_unit: Variant in state.get("units", {}).values():
			if raw_unit is Dictionary and str((raw_unit as Dictionary).get("hex", "")) == hex \
					and str((raw_unit as Dictionary).get("side", "")) != side:
				enemy = true
				break
		if not enemy:
			return hex
	return ""


static func _front_hq_hex_in_play(state: Dictionary, game: Dictionary, side: String, hex: String) -> bool:
	for raw_unit: Variant in state.get("units", {}).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side or MapData.normalize_hex(str(unit.get("hex", ""))) != hex:
			continue
		if unit.has("steps") and int(unit.get("steps", 0)) <= 0:
			continue
		var profile := _unit_profile(game, unit)
		var type := str(profile.get("type", ""))
		if type.begins_with("HQ") and type.contains("Front"):
			return true
	return false


static func _place_supply_tokens(state: Dictionary, side: String, dest: Dictionary, tokens: int) -> void:
	if tokens <= 0:
		return
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var key := ""
	var row: Dictionary = {}
	if str(dest.get("kind", "")) == "box":
		var box := str(dest.get("box", ""))
		if box.is_empty():
			return
		key = Board.dump_id_off_map(side, box)
		row = dumps.get(key, {"side": side, "location": "off-map", "box": box, "tokens": 0})
	else:
		var hex := MapData.normalize_hex(str(dest.get("hex", "")))
		if hex.is_empty():
			return
		key = Board.dump_id(side, hex)
		row = dumps.get(key, {"side": side, "location": "hex", "hex": hex, "tokens": 0})
	row["tokens"] = int(row.get("tokens", 0)) + tokens
	dumps[key] = row
	state["dumps"] = dumps


## 1.10a：Special 仅适用于需要特殊重建的装备类团/旅或多步师的一步（炮兵/迫击炮/火箭炮/高射炮/防空）。
static func _special_rebuild_targets(state: Dictionary, game: Dictionary, side: String) -> int:
	var count := 0
	var raw_dead: Variant = state.get("deadPile", [])
	if not raw_dead is Array:
		return 0
	for raw: Variant in (raw_dead as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var def_id := str(entry.get("definitionId", entry.get("unitId", "")))
		if def_id.is_empty():
			def_id = _unit_id_by_name(game, str(entry.get("ref", "")))
		var profile := _unit_profile_by_id(game, def_id)
		if profile.is_empty():
			continue
		var faction := str(profile.get("faction", ""))
		if (side == "soviet" and faction != "SOV") or (side == "axis" and faction != "AXIS"):
			continue
		var cost := Rebuild.cost(profile)
		if cost.get("ok", false) == true and int(cost.get("special", 0)) > 0:
			count += 1
	return count

## ── 05 专规（L3 作品层）：第 4 乌克兰方面军条件增援 ──────────────────────────────
## 原文：Crimea Playbook p17–p18（Scenario 5.5「Cross of Iron」专用）。判定与落点解析见
## `works/crimea/rules/fourth_ukrainian.gd`；本段只做盘面落子、记日志与姿态投影。

static func _fourth_ukrainian_initial() -> Dictionary:
	return {"rolled": {}, "arrived": false, "arrivedTurn": 0, "placed": [],
		"posture": "", "activationTurn": 0, "activations": 0, "hqs": [], "log": [],
		"pendingActivation": false}


static func _fourth_ukrainian_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("fourthUkrainian", {})
	var fu: Dictionary = raw if raw is Dictionary else _fourth_ukrainian_initial()
	for key: Variant in _fourth_ukrainian_initial().keys():
		if not fu.has(key):
			fu[key] = _fourth_ukrainian_initial()[key]
	state["fourthUkrainian"] = fu
	return fu


## 增援阶段掷到达骰：当日档命中即到场，并把「Turn of Arrival」整块落到印刷格。
static func _roll_fourth_ukrainian_arrival(state: Dictionary, side: String,
		game: Dictionary) -> Dictionary:
	if side != "soviet":
		return Result.failure("crimea:fourth-ukrainian-side", "第 4 乌克兰方面军属苏军")
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario):
		return Result.failure("crimea:fourth-ukrainian-none", "该剧本没有第 4 乌克兰方面军到达流程")
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:fourth-ukrainian-phase", "到达骰只能在本方增援阶段掷")
	var date := str(state.get("date", ""))
	var row := FourthUkrainian.schedule_row(scenario, date)
	if row.is_empty():
		return Result.failure("crimea:fourth-ukrainian-window", "本回合不在第 4 乌克兰方面军到达窗口")
	var next: Dictionary = state.duplicate(true)
	var fu := _fourth_ukrainian_state(next)
	if bool(fu.get("arrived", false)):
		return Result.failure("crimea:fourth-ukrainian-arrived", "第 4 乌克兰方面军已到场")
	var rolled: Dictionary = fu.get("rolled", {}) if fu.get("rolled") is Dictionary else {}
	if rolled.has(date):
		return Result.failure("crimea:fourth-ukrainian-rolled", "本回合的到达骰已掷过")
	var roll := 0
	if not FourthUkrainian.automatic(row):
		var draw := Rng.roll_1d6(next.get("rng", {}))
		if not draw.ok:
			return draw
		next["rng"] = draw.value.rng
		roll = int(draw.value.value.total)
	rolled[date] = roll
	fu["rolled"] = rolled
	if not FourthUkrainian.roll_succeeds(row, roll):
		_commit_state(state, next)
		return Result.success(state)
	fu["arrived"] = true
	fu["arrivedTurn"] = int(next.get("turn", 1))
	var block := FourthUkrainian.block(scenario, FourthUkrainian.CH_OF_ARRIVAL)
	var placed := _fourth_ukrainian_place(next, game, block, fu, "")
	if not placed.ok:
		return placed
	_commit_state(state, next)
	return Result.success(state)


## 增援阶段掷姿态激活骰（2d6 命中 target）→ 本回合进攻姿态，并放「任何激活回合」块。
static func _roll_fourth_ukrainian_activation(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if side != "soviet":
		return Result.failure("crimea:fourth-ukrainian-side", "第 4 乌克兰方面军属苏军")
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario):
		return Result.failure("crimea:fourth-ukrainian-none", "该剧本没有第 4 乌克兰方面军到达流程")
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:fourth-ukrainian-phase", "姿态激活骰只能在本方增援阶段掷")
	var next: Dictionary = state.duplicate(true)
	var fu := _fourth_ukrainian_state(next)
	if not bool(fu.get("arrived", false)):
		return Result.failure("crimea:fourth-ukrainian-not-arrived", "第 4 乌克兰方面军尚未到场")
	var turn := int(next.get("turn", 1))
	if not FourthUkrainian.in_regrouping_window(fu, turn):
		return Result.failure("crimea:fourth-ukrainian-regrouping-pending",
			"到场后第二回合起才处于 Regrouping，此时才能改姿态")
	if str(fu.get("posture", "")) == "offensive" and int(fu.get("activationTurn", 0)) == turn:
		return Result.failure("crimea:fourth-ukrainian-active", "本回合已按进攻姿态激活")
	var check := FourthUkrainian.block(scenario, FourthUkrainian.CH_ACTIVATION_CHECK)
	if check.is_empty():
		return Result.failure("crimea:fourth-ukrainian-check", "本剧本未配置第 4 乌克兰方面军激活检查")
	var draw := Rng.roll_2d6(next.get("rng", {}))
	if not draw.ok:
		return draw
	next["rng"] = draw.value.rng
	var total := int(draw.value.value.total)
	((fu.get("log", []) as Array)).append({"turn": turn, "activationRoll": total})
	if not FourthUkrainian.activation_succeeds(check, total):
		_commit_state(state, next)
		return Result.success(state)
	var any_block := FourthUkrainian.block(scenario, FourthUkrainian.CH_ANY_TURN_ACTIVATED)
	var hq_hex := MapData.normalize_hex(str(action.get("hqHex", action.get("hex", ""))))
	if not any_block.is_empty():
		if hq_hex.is_empty():
			return Result.failure("crimea:fourth-ukrainian-hq", "请选择第 4 乌克兰方面军 HQ 所在格作为落点")
		if not _fourth_ukrainian_hq_ok(next, fu, hq_hex):
			return Result.failure("crimea:fourth-ukrainian-hq", "该格没有在场的第 4 乌克兰方面军 HQ")
	var placed := _fourth_ukrainian_place(next, game, any_block, fu, hq_hex)
	if not placed.ok:
		return placed
	fu["activationTurn"] = turn
	fu["activations"] = int(fu.get("activations", 0)) + 1
	_fourth_ukrainian_set_posture(next, fu, "offensive")
	_commit_state(state, next)
	return Result.success(state)


## 新回合开始：自动到场档（1943-11-12）、「到场后」与「到场后第二回合」两块按印刷节奏推进。
static func _fourth_ukrainian_turn_start(state: Dictionary, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario):
		return
	var fu := _fourth_ukrainian_state(state)
	var turn := int(state.get("turn", 1))
	if str(fu.get("posture", "")) == "offensive" and turn > int(fu.get("activationTurn", 0)):
		_fourth_ukrainian_set_posture(state, fu, "regrouping")
	if not bool(fu.get("arrived", false)):
		var date := str(state.get("date", ""))
		var row := FourthUkrainian.schedule_row(scenario, date)
		var rolled: Dictionary = fu.get("rolled", {}) if fu.get("rolled") is Dictionary else {}
		if row.is_empty() or not FourthUkrainian.automatic(row) or rolled.has(date):
			return
		rolled[date] = 0
		fu["rolled"] = rolled
		fu["arrived"] = true
		fu["arrivedTurn"] = turn
		var block := FourthUkrainian.block(scenario, FourthUkrainian.CH_OF_ARRIVAL)
		_fourth_ukrainian_place(state, game, block, fu, "")
		return
	var arrived_turn := int(fu.get("arrivedTurn", 0))
	if arrived_turn <= 0:
		return
	var placed: Array = fu.get("placed", []) if fu.get("placed") is Array else []
	if turn == FourthUkrainian.due_turn(arrived_turn, 1):
		var after := FourthUkrainian.block(scenario, FourthUkrainian.CH_AFTER_ARRIVAL)
		if not after.is_empty() and not placed.has(str(after.get("channel", ""))):
			_fourth_ukrainian_place(state, game, after, fu, "")
	elif turn == FourthUkrainian.due_turn(arrived_turn, 2):
		_fourth_ukrainian_set_posture(state, fu, "regrouping")


## 姿态：`Regrouping` 时本方 4 Ukr 飞机带 regroup 标记（§14/15 已消费：不得扫荡/普通轰炸）。
## 地面侧 Regrouping 影响属通规「方面军姿态」缺口，本批不改。
static func _fourth_ukrainian_set_posture(state: Dictionary, fu: Dictionary, posture: String) -> void:
	fu["posture"] = posture
	((fu.get("log", []) as Array)).append({"turn": int(state.get("turn", 1)), "posture": posture})
	for raw_plane: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw_plane is Dictionary and bool((raw_plane as Dictionary).get("fourthUkrainian", false)):
			(raw_plane as Dictionary)["regrouping"] = posture == "regrouping"


## 把条件块落到盘面：Level-I 基地 → 地面/空军条目 → 印刷补给。
static func _fourth_ukrainian_place(state: Dictionary, game: Dictionary, block: Dictionary,
		fu: Dictionary, override_hex: String) -> Dictionary:
	if block.is_empty():
		return Result.success(null)
	var scenario_id := str(state.get("scenarioId", ""))
	var serial := int(state.get("fourthUkrainianSerial", 0))
	var bases: Array = []
	for raw_hex: Variant in FourthUkrainian.level_one_airbases(block):
		var base_hex := MapData.normalize_hex(str(raw_hex))
		if base_hex.is_empty() or not MapData.hex_at(game.map, base_hex).get("on_map", false):
			return Result.failure("crimea:fourth-ukrainian-base",
				"第 4 乌克兰方面军的 Level-I 空军基地不在图上：%s" % str(raw_hex))
		_fourth_ukrainian_airbase(state, scenario_id, base_hex)
		bases.append(base_hex)
	var air_pending: Array = []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var raw_entries: Variant = block.get("entries", [])
	if not raw_entries is Array:
		return Result.failure("crimea:fourth-ukrainian-entries", "条件增援条目格式错误")
	for raw_entry: Variant in (raw_entries as Array):
		if not raw_entry is Dictionary:
			return Result.failure("crimea:fourth-ukrainian-entries", "条件增援条目格式错误")
		var entry: Dictionary = raw_entry
		var unit_id := str(entry.get("unitId", ""))
		var definition: Variant = game.unitDefinitions.get(unit_id, null)
		if not definition is Dictionary:
			return Result.failure("crimea:fourth-ukrainian-unit", "条件增援缺少单位定义：%s" % unit_id)
		var profile: Variant = (definition as Dictionary).get("profile", {})
		if not profile is Dictionary:
			return Result.failure("crimea:fourth-ukrainian-unit", "条件增援单位缺少档案：%s" % unit_id)
		var profile_data: Dictionary = profile
		var quantity := maxi(1, int(entry.get("quantity", 1)))
		## 印刷「Army 8th Air Marker（static until 8 Apr 44）」是一枚标记，不是飞机。
		if str(entry.get("note", "")).to_lower().contains("marker"):
			var marker_hex := MapData.normalize_hex(FourthUkrainian.note_hex(entry))
			if marker_hex.is_empty() or not MapData.hex_at(game.map, marker_hex).get("on_map", false):
				return Result.failure("crimea:fourth-ukrainian-marker",
					"条件增援标记落点不在图上：%s" % str(entry.get("ref", unit_id)))
			var markers: Array = state.get("markers", []) if state.get("markers") is Array else []
			for _copy in quantity:
				serial += 1
				markers.append({"id": "%s:fourth-ukrainian:%d" % [scenario_id, serial],
					"group": "markers", "side": "soviet", "ref": str(entry.get("ref", unit_id)),
					"hex": marker_hex, "location": {"kind": "hex", "hex": marker_hex},
					"count": 1, "fourthUkrainian": true})
			state["markers"] = markers
			continue
		if str(profile_data.get("combat_category", "")).to_lower() == "air":
			for _copy in quantity:
				air_pending.append({"entry": entry, "unitId": unit_id, "profile": profile_data})
			continue
		var hex := ""
		var location: Variant = entry.get("location", {})
		if location is Dictionary and str((location as Dictionary).get("kind", "")) == "hex":
			hex = MapData.normalize_hex(str((location as Dictionary).get("hex", "")))
		if hex.is_empty():
			hex = MapData.normalize_hex(FourthUkrainian.note_hex(entry))
		if hex.is_empty():
			hex = override_hex
		if hex.is_empty():
			return Result.failure("crimea:fourth-ukrainian-hex", "条目缺少印刷落点：%s" % str(entry.get("ref", unit_id)))
		if not MapData.hex_at(game.map, hex).get("on_map", false):
			return Result.failure("crimea:fourth-ukrainian-hex", "条目落点不在图上：%s" % hex)
		for _copy in quantity:
			serial += 1
			var piece := {"id": "%s:fourth-ukrainian:%d" % [scenario_id, serial],
				"definitionId": unit_id, "unitId": unit_id, "group": "arrival", "side": "soviet",
				"ref": str(entry.get("ref", unit_id)), "scenarioId": scenario_id,
				"fourthUkrainian": true, "hex": hex, "location": {"kind": "hex", "hex": hex}}
			if entry.has("steps_lost"):
				piece["steps_lost"] = int(entry.get("steps_lost", 0))
			if str(entry.get("face", "")) == "reduced" or bool(entry.get("reduced", false)):
				piece["reduced"] = true
			var normalized := Counter.ground(piece, profile_data)
			normalized["fourthUkrainian"] = true
			units[str(piece.id)] = normalized
		if str(entry.get("ref", "")).to_lower().contains("hq"):
			var hqs: Array = fu.get("hqs", []) if fu.get("hqs") is Array else []
			if not hqs.has(str(entry.get("ref", ""))):
				hqs.append(str(entry.get("ref", "")))
			fu["hqs"] = hqs
	state["units"] = units
	if not air_pending.is_empty():
		var assigned := _fourth_ukrainian_airbases_for(state, bases)
		if not assigned.ok:
			return assigned
		var hexes: Array = assigned.value
		var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
		var index := 0
		for raw_plan: Variant in air_pending:
			var plan: Dictionary = raw_plan
			if index >= hexes.size():
				return Result.failure("crimea:fourth-ukrainian-air",
					"乌克兰空军基地没有足够活跃容量接收方面军飞机")
			var base_hex := str(hexes[index])
			index += 1
			serial += 1
			var entry: Dictionary = plan.entry
			var unit_id := str(plan.unitId)
			var plane := {"id": "%s:fourth-ukrainian:%d" % [scenario_id, serial],
				"definitionId": unit_id, "unitId": unit_id, "group": "arrival", "side": "soviet",
				"ref": str(entry.get("ref", unit_id)), "scenarioId": scenario_id,
				"fourthUkrainian": true, "hex": base_hex, "active": true,
				"location": {"kind": "hex", "hex": base_hex}}
			aircraft[str(plane.id)] = plane
		state["aircraft"] = aircraft
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	var supply_rows := FourthUkrainian.supply_placements(block)
	## 「Any turn 4th Ukrainian activated」块用 `supply` 记量、落点由玩家选的 HQ 格给出。
	if supply_rows.is_empty() and int(block.get("supply", 0)) > 0 and not override_hex.is_empty():
		supply_rows = [{"hex": override_hex, "sp": int(block.get("supply", 0))}]
	for raw_supply: Variant in supply_rows:
		var supply: Dictionary = raw_supply
		var supply_hex := MapData.normalize_hex(str(supply.get("hex", "")))
		if supply_hex.is_empty():
			return Result.failure("crimea:fourth-ukrainian-supply", "条件增援补给落点无效")
		var key := Board.dump_id("soviet", supply_hex)
		var dump: Dictionary = dumps.get(key, {"side": "soviet", "location": "hex",
			"hex": supply_hex, "tokens": 0})
		dump["tokens"] = int(dump.get("tokens", 0)) + int(supply.get("sp", 0)) * 4
		dumps[key] = dump
	state["dumps"] = dumps
	## §3.1a：4th Ukr 到场块把 F10.31/F36.35 转为苏军铁路端头（并入 state.railheads 并落 Railhead 标记）。
	var raw_heads: Variant = block.get("railheads", [])
	if raw_heads is Array:
		var heads: Array = RailGauge.heads_of(_merged_scenario_meta(game), state)
		for raw_head: Variant in (raw_heads as Array):
			var head_hex := MapData.normalize_hex(str(raw_head))
			if head_hex.is_empty() or not MapData.hex_at(game.map, head_hex).get("on_map", false):
				return Result.failure("crimea:fourth-ukrainian-railhead",
					"第 4 乌克兰方面军的铁路端头不在图上：%s" % str(raw_head))
			if not heads.has(head_hex):
				heads.append(head_hex)
			serial += 1
			_append_railhead_marker(state, scenario_id, serial, head_hex)
		state["railheads"] = RailGauge.normalize_heads(heads)
	state["fourthUkrainianSerial"] = serial
	var placed: Array = fu.get("placed", []) if fu.get("placed") is Array else []
	placed.append(str(block.get("channel", "")))
	fu["placed"] = placed
	return Result.success(null)


## 印刷的 Level-I 基地：登记基地本体 + 落 Airbase Strength 1 标记（能力 4+1）。
static func _fourth_ukrainian_airbase(state: Dictionary, scenario_id: String, hex: String) -> void:
	var opening: Dictionary = state.get("openingAirbases", {}) \
		if state.get("openingAirbases") is Dictionary else {}
	if opening.has(hex):
		return
	opening[hex] = {"side": "soviet", "level": 1}
	state["openingAirbases"] = opening
	var bases: Array = state.get("airBases", []) if state.get("airBases") is Array else []
	var exists := false
	for raw_base: Variant in bases:
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == hex:
			exists = true
			break
	if not exists:
		bases.append({"hex": hex, "side": "soviet", "level": 1})
		bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.hex) < str(b.hex))
	state["airBases"] = bases
	var markers: Array = state.get("markers", []) if state.get("markers") is Array else []
	markers.append({"id": "%s:fourth-ukrainian-base:%s" % [scenario_id, hex],
		"group": "markers", "side": "soviet", "ref": "Airbase Strength 1", "hex": hex,
		"location": {"kind": "hex", "hex": hex}, "count": 1})
	state["markers"] = markers


## 「Any Airbase in Ukraine」：05 初设的乌克兰本方基地只有本块新建的 Level-I 基地，
## 按容量依次填充（不另造乌克兰格几何判据）。
static func _fourth_ukrainian_airbases_for(state: Dictionary, bases: Array) -> Dictionary:
	var used := {}
	for raw_plane: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if str(plane.get("side", "")) != "soviet" or not bool(plane.get("active", true)):
			continue
		var hex := MapData.normalize_hex(str(plane.get("hex", "")))
		if bases.has(hex):
			used[hex] = int(used.get(hex, 0)) + 1
	var levels := {}
	for raw_base: Variant in (state.get("airBases", []) as Array):
		if raw_base is Dictionary:
			levels[str((raw_base as Dictionary).get("hex", ""))] = \
				maxi(1, int((raw_base as Dictionary).get("level", 1)))
	var sorted_bases: Array = bases.duplicate()
	sorted_bases.sort()
	var capacity := 0
	for raw_hex: Variant in sorted_bases:
		var hex := str(raw_hex)
		capacity += maxi(0, Airbase.active_stack_limit(int(levels.get(hex, 1)), false) - int(used.get(hex, 0)))
	return Result.success(_fourth_ukrainian_fill(sorted_bases, levels, used, capacity))


static func _fourth_ukrainian_fill(bases: Array, levels: Dictionary, used: Dictionary,
		capacity: int) -> Array:
	var out: Array = []
	var counts := used.duplicate()
	for _index in capacity:
		var picked := ""
		for raw_hex: Variant in bases:
			var hex := str(raw_hex)
			if int(counts.get(hex, 0)) < Airbase.active_stack_limit(int(levels.get(hex, 1)), false):
				picked = hex
				break
		if picked.is_empty():
			break
		counts[picked] = int(counts.get(picked, 0)) + 1
		out.append(picked)
	return out


static func _fourth_ukrainian_hq_ok(state: Dictionary, fu: Dictionary, hex: String) -> bool:
	var hqs: Array = fu.get("hqs", []) if fu.get("hqs") is Array else []
	if hqs.is_empty():
		return false
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "soviet":
			continue
		if not hqs.has(str(unit.get("ref", ""))):
			continue
		if MapData.normalize_hex(str(unit.get("hex", ""))) == hex:
			return true
	return false


## §3.1a：落一枚苏军铁路端头 Railhead 标记（同格已有则跳过）。
static func _append_railhead_marker(state: Dictionary, scenario_id: String, serial: int, hex: String) -> void:
	var markers: Array = state.get("markers", []) if state.get("markers") is Array else []
	for raw_marker: Variant in markers:
		if not raw_marker is Dictionary:
			continue
		var marker: Dictionary = raw_marker
		if str(marker.get("ref", "")) == RAILHEAD_MARKER_REF \
				and MapData.normalize_hex(str(marker.get("hex", ""))) == hex:
			return
	markers.append({"id": "%s:fourth-ukrainian:%d" % [scenario_id, serial],
		"group": "markers", "side": "soviet", "ref": RAILHEAD_MARKER_REF,
		"hex": hex, "location": {"kind": "hex", "hex": hex}, "count": 1, "fourthUkrainian": true})
	state["markers"] = markers


## §3.1a：端头前推时把同格 Railhead 标记移到新格；无旧标记则补一枚新标记。
static func _move_railhead_marker(state: Dictionary, from_hex: String, to_hex: String) -> void:
	var markers: Array = state.get("markers", []) if state.get("markers") is Array else []
	for raw_marker: Variant in markers:
		if not raw_marker is Dictionary:
			continue
		var marker: Dictionary = raw_marker
		if str(marker.get("ref", "")) != RAILHEAD_MARKER_REF:
			continue
		if MapData.normalize_hex(str(marker.get("hex", ""))) != from_hex:
			continue
		marker["hex"] = to_hex
		marker["location"] = {"kind": "hex", "hex": to_hex}
		return
	var serial := int(state.get("fourthUkrainianSerial", 0)) + 1
	state["fourthUkrainianSerial"] = serial
	_append_railhead_marker(state, str(state.get("scenarioId", "")), serial, to_hex)


## 05 第 30 回合：把印刷的端头前推对（from→to）落到 state.railheads 与 Railhead 标记上；返回日志行。
static func _advance_railheads(state: Dictionary, game: Dictionary, pairs: Array) -> Array:
	var rows: Array = []
	var heads: Array = RailGauge.heads_of(_merged_scenario_meta(game), state)
	for raw_pair: Variant in pairs:
		if not raw_pair is Dictionary:
			continue
		var pair: Dictionary = raw_pair
		var from_hex := MapData.normalize_hex(str(pair.get("from", "")))
		var to_hex := MapData.normalize_hex(str(pair.get("to", "")))
		if from_hex.is_empty() or to_hex.is_empty() \
				or not MapData.hex_at(game.map, to_hex).get("on_map", false):
			continue
		var index := heads.find(from_hex)
		if index < 0:
			continue
		heads[index] = to_hex
		_move_railhead_marker(state, from_hex, to_hex)
		rows.append({"label": "铁路端头前推", "value": "F%s → F%s" % [from_hex, to_hex]})
	state["railheads"] = RailGauge.normalize_heads(heads)
	return rows


## §3.1a 05 专规：轴心地面单位进入/攻击任一乌克兰格（§1.1a）→ 标记待激活，
## 于下一个苏军玩家回合开始时把 4th Ukr 转 Offensive Posture 并落「Any turn activated」块。
static func _note_ukraine_incursion(state: Dictionary, game: Dictionary, actor_ids: Array,
		entered_hexes: Array) -> void:
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario) or entered_hexes.is_empty():
		return
	var fu := _fourth_ukrainian_state(state)
	var turn := int(state.get("turn", 1))
	if not FourthUkrainian.in_regrouping_window(fu, turn) \
			or bool(fu.get("pendingActivation", false)):
		return
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var ukraine := Regions.ukraine_hexes(game.map)
	for raw_id: Variant in actor_ids:
		var raw_unit: Variant = units.get(str(raw_id), null)
		if not raw_unit is Dictionary or not _is_axis_ground_unit(raw_unit as Dictionary):
			continue
		for raw_hex: Variant in entered_hexes:
			var hex := MapData.normalize_hex(str(raw_hex))
			if hex.is_empty() or not ukraine.has(hex):
				continue
			fu["pendingActivation"] = true
			var log: Array = fu.get("log", []) if fu.get("log") is Array else []
			log.append({"turn": turn, "ukraineIncursion": hex, "unitId": str(raw_id)})
			fu["log"] = log
			return


## 战斗/突袭行动：从 action 取攻方单位与目标格，按同口径入账。
static func _note_ukraine_combat_attack(state: Dictionary, game: Dictionary, action: Dictionary) -> void:
	var hex := MapData.normalize_hex(str(action.get("hex", action.get("target", ""))))
	if hex.is_empty():
		return
	var raw_ids: Variant = action.get("ids", action.get("attackers", []))
	var ids: Array = raw_ids if raw_ids is Array else []
	_note_ukraine_incursion(state, game, ids, [hex])


static func _is_axis_ground_unit(unit: Dictionary) -> bool:
	return str(unit.get("side", "")) == "axis" and _is_convoy_ground(unit)


## 苏军玩家回合开始：若处于待激活状态则落地（只认对局进行中且 cursor 停在苏军 AIRCRAFT_REFIT 起点时）。
## 回合终点先手选择窗口的占位 cursor（kind=opening-first）不算苏军玩家回合开始。
static func _fourth_ukrainian_begin_turn(state: Dictionary, game: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return Result.success(null)
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if str(cursor.get("phase", "")) != Phase.AIRCRAFT_REFIT \
			or str(cursor.get("phasing", "")) != "soviet":
		return Result.success(null)
	return _fourth_ukrainian_apply_pending(state, game)


static func _fourth_ukrainian_apply_pending(state: Dictionary, game: Dictionary) -> Dictionary:
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario):
		return Result.success(null)
	var fu := _fourth_ukrainian_state(state)
	if not bool(fu.get("pendingActivation", false)):
		return Result.success(null)
	## 深拷贝工作副本，全部成功后再提交；失败时不改原 state、待激活保留可重试。
	var next: Dictionary = state.duplicate(true)
	var next_fu := _fourth_ukrainian_state(next)
	next_fu["pendingActivation"] = false
	var turn := int(next.get("turn", 1))
	if not FourthUkrainian.in_regrouping_window(next_fu, turn):
		_commit_state(state, next)
		return Result.success(null)
	var any_block := FourthUkrainian.block(scenario, FourthUkrainian.CH_ANY_TURN_ACTIVATED)
	var hq_hex := ""
	if not any_block.is_empty():
		hq_hex = _fourth_ukrainian_first_hq_hex(next, next_fu)
		if hq_hex.is_empty():
			return Result.failure("crimea:fourth-ukrainian-hq",
				"未找到在场的第 4 乌克兰方面军 HQ 格，无法落入激活增援")
		var placed := _fourth_ukrainian_place(next, game, any_block, next_fu, hq_hex)
		if not placed.ok:
			return placed
	next_fu["activationTurn"] = turn
	next_fu["activations"] = int(next_fu.get("activations", 0)) + 1
	_fourth_ukrainian_set_posture(next, next_fu, "offensive")
	((next_fu.get("log", []) as Array)).append({"turn": turn, "activationTrigger": "ukraine", "hex": hq_hex})
	_commit_state(state, next)
	return Result.success(null)


## 在盘上找在场的 4th Ukr HQ（按 fu.hqs 的 ref），取 hex 最小者作为自动落点。
static func _fourth_ukrainian_first_hq_hex(state: Dictionary, fu: Dictionary) -> String:
	var hqs: Array = fu.get("hqs", []) if fu.get("hqs") is Array else []
	if hqs.is_empty():
		return ""
	var hits: Array = []
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "soviet" or not hqs.has(str(unit.get("ref", ""))):
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		if not hex.is_empty():
			hits.append(hex)
	if hits.is_empty():
		return ""
	hits.sort()
	return str(hits[0])


## 05 专规：苏军玩家回合结束时 4th Ukr 由 Offensive 回到 Regrouping Posture。
static func _fourth_ukrainian_end_player_turn(state: Dictionary, game: Dictionary, side: String) -> void:
	if side != "soviet":
		return
	var scenario: Dictionary = game.scenario
	if not FourthUkrainian.has_flow(scenario):
		return
	var fu := _fourth_ukrainian_state(state)
	if str(fu.get("posture", "")) != "offensive":
		return
	_fourth_ukrainian_set_posture(state, fu, "regrouping")


## ── 01「通往克里米亚之门」专规：5.1 Phantom Threat & Group Batov、22 Inf Div Order of Arrival 释放 ──

static func _restricted_initial() -> Dictionary:
	return {"active": {}, "allActive": false, "rolls": [], "rollTurn": 0, "halfMa": {},
		"released": false, "releaseRolls": {}, "log": []}


static func _restricted_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("restricted", {})
	var info: Dictionary = raw if raw is Dictionary else _restricted_initial()
	for key: Variant in _restricted_initial().keys():
		if not info.has(key):
			info[key] = _restricted_initial()[key]
	state["restricted"] = info
	return info


static func _restricted_log(info: Dictionary, row: Dictionary) -> void:
	var log: Variant = info.get("log", [])
	if not (log is Array):
		log = []
	(log as Array).append(row)
	info["log"] = log


## 「Even for a moment as an enemy stack moves past」：投射 ZOC 的轴心战斗单位途经的每一格
## （含起点）都算进入其 ZOC；走完后的常驻 ZOC 由 _restricted_refresh 再判。
static func _restricted_watch_move(state: Dictionary, game: Dictionary, mover_id: String, path: Array) -> void:
	var scenario: Dictionary = game.scenario
	if not Restricted.has_phantom(scenario) or path.is_empty():
		return
	var info := _restricted_state(state)
	if bool(info.get("allActive", false)):
		return
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var mover: Variant = units.get(mover_id, null)
	if not (mover is Dictionary) or str((mover as Dictionary).get("side", "")) != "axis":
		return
	if not Zoc.projects_zoc(mover):
		return
	var neighbors: Dictionary = game.map.neighbors
	var zoc := {}
	for raw_hex: Variant in path:
		for raw_near: Variant in neighbors.get(str(raw_hex), []):
			zoc[MapData.normalize_hex(str(raw_near))] = true
	_restricted_activate(state, info, scenario, int(state.get("turn", 1)), zoc, {})


## 把当前满足 Phantom Threat 激活条件的苏军地面单位写进账本：Group Batov 印刷回合、进预备、
## 在轴心 ZOC 内（zoc_hexes）、受攻击/炮击（struck_hexes）、1941-10-05 前重建落场。
static func _restricted_activate(state: Dictionary, info: Dictionary, scenario: Dictionary, turn: int,
		zoc_hexes: Dictionary, struck_hexes: Dictionary) -> int:
	if not Restricted.has_phantom(scenario):
		return 0
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var active: Dictionary = info.get("active", {}) if info.get("active") is Dictionary else {}
	var date := str(state.get("date", ""))
	var rebuild_before := Restricted.rebuild_active_before(scenario)
	var rebuilt_ok := date != "" and rebuild_before != "" and date < rebuild_before
	var changed := 0
	for raw_id: Variant in units:
		var raw_unit: Variant = units[raw_id]
		if not (raw_unit is Dictionary):
			continue
		var unit: Dictionary = raw_unit
		if not Restricted.phantom_unit(unit):
			continue
		var id := str(unit.get("id", raw_id))
		if bool(active.get(id, false)):
			continue
		var hex := MapData.normalize_hex(str(unit.get("hex", "")))
		var reason := ""
		var activate_turn := int(unit.get("activate_turn", 0))
		if activate_turn > 0 and turn >= activate_turn:
			reason = "Group Batov 印刷激活回合（第 %d 回合）" % activate_turn
		elif Modes.has_reserve_marker(unit):
			reason = "进入预备模式即激活"
		elif zoc_hexes.has(hex):
			reason = "在轴心 ZOC 内"
		elif struck_hexes.has(hex):
			reason = "遭到攻击或炮击"
		elif str(unit.get("group", "")) == "rebuilt" and rebuilt_ok:
			reason = "重建落场（早于 %s）即激活" % rebuild_before
		if reason == "":
			continue
		active[id] = true
		changed += 1
		_restricted_log(info, {"turn": turn, "unitId": id, "ref": str(unit.get("ref", "")),
			"hex": hex, "reason": reason})
	info["active"] = active
	return changed


## 受击格：L1 写在状态上的 `attacked`（`phase:hex`）/ `barraged`（`turn:phasing:phase:target`）
## 与待结算 `pending`（战斗格 `hex`、炮击 `target`、撤退起格 `hex`）。
static func _restricted_struck_hexes(state: Dictionary) -> Dictionary:
	var out := {}
	var attacked: Variant = state.get("attacked", {})
	if attacked is Dictionary:
		for raw_key: Variant in (attacked as Dictionary).keys():
			var key := str(raw_key)
			var at := key.rfind(":")
			if at >= 0 and at + 1 < key.length():
				out[MapData.normalize_hex(key.substr(at + 1))] = true
	var barraged: Variant = state.get("barraged", {})
	if barraged is Dictionary:
		for raw_key: Variant in (barraged as Dictionary).keys():
			var parts := str(raw_key).split(":")
			if parts.size() >= 4 and not str(parts[3]).is_empty():
				out[MapData.normalize_hex(str(parts[3]))] = true
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary:
		for field: String in ["hex", "target"]:
			var value := str((pending as Dictionary).get(field, ""))
			if value != "":
				out[MapData.normalize_hex(value)] = true
	return out


## 每次成功动作后的受限账本刷新：① 轴心 ZOC ② 受击/炮击 ③ 预备 ④ Batov 回合 ⑤ 重建
## ⑥ 22 Inf Div 任一枚受击即全部释放 ⑦ 半 MA 随翻面/整编重算。
static func _restricted_refresh(state: Dictionary, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	var phantom := Restricted.has_phantom(scenario)
	var ooa := not Restricted.ooa_flow(scenario).is_empty()
	if not phantom and not ooa:
		return
	var info := _restricted_state(state)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	_restricted_sync_half_ma(info, units)
	if phantom and not bool(info.get("allActive", false)):
		var zoc := {}
		for raw_hex: Variant in Zoc.enemy_zoc(units, "soviet", game.map.neighbors):
			zoc[MapData.normalize_hex(str(raw_hex))] = true
		_restricted_activate(state, info, scenario, int(state.get("turn", 1)), zoc,
			_restricted_struck_hexes(state))
	if ooa and not bool(info.get("released", false)):
		var struck := _restricted_struck_hexes(state)
		for raw_id: Variant in units:
			var raw_unit: Variant = units[raw_id]
			if not (raw_unit is Dictionary) or not Restricted.ooa_unit(raw_unit):
				continue
			var unit: Dictionary = raw_unit
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if not struck.has(hex):
				continue
			info["released"] = true
			_restricted_log(info, {"turn": int(state.get("turn", 1)), "unitId": str(unit.get("id", raw_id)),
				"hex": hex, "reason": "22 Inf Div 任一枚受攻击或炮击，全部立即释放"})
			break


## 半 MA 账本（`halfMa[id] = {base, value}`）：翻面/整编把 allowance 改回印刷值后重新折半。
static func _restricted_sync_half_ma(info: Dictionary, units: Dictionary) -> void:
	var half: Variant = info.get("halfMa", {})
	if not (half is Dictionary):
		return
	for raw_id: Variant in (half as Dictionary).keys():
		var row: Variant = (half as Dictionary)[raw_id]
		var unit: Variant = units.get(str(raw_id), null)
		if not (row is Dictionary) or not (unit is Dictionary):
			continue
		var current := float((unit as Dictionary).get("allowance", 0.0))
		if absf(current - float((row as Dictionary).get("value", 0.0))) > 0.0001:
			(row as Dictionary)["base"] = current
			(row as Dictionary)["value"] = current * 0.5
			(unit as Dictionary)["allowance"] = current * 0.5


## 换回合撤掉半 MA：单位 allowance 恢复成本回合骰点前的值。
static func _restricted_clear_half_ma(info: Dictionary, units: Dictionary) -> void:
	var half: Variant = info.get("halfMa", {})
	if half is Dictionary:
		for raw_id: Variant in (half as Dictionary).keys():
			var row: Variant = (half as Dictionary)[raw_id]
			var unit: Variant = units.get(str(raw_id), null)
			if not (row is Dictionary) or not (unit is Dictionary):
				continue
			(unit as Dictionary)["allowance"] = float((row as Dictionary).get("base",
				(unit as Dictionary).get("allowance", 0.0)))
	info["halfMa"] = {}


## 新回合开始（state.date 已是新回合日期）：撤掉半 MA 惩罚；骰点回合过后兜底全部正常；
## 22 Inf Div 到无条件释放档（22 Oct）直接释放。
static func _restricted_turn_start(state: Dictionary, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	if not Restricted.has_phantom(scenario) and Restricted.ooa_flow(scenario).is_empty():
		return
	var info := _restricted_state(state)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	_restricted_clear_half_ma(info, units)
	var turn := int(state.get("turn", 1))
	var roll_turn := Restricted.activation_roll_turn(scenario)
	if Restricted.has_phantom(scenario) and not bool(info.get("allActive", false)) and turn > roll_turn:
		info["allActive"] = true
		_restricted_log(info, {"turn": turn,
			"reason": "第 %d 回合苏军移动阶段已过，苏军单位全部正常移动与攻击" % roll_turn})
	if not Restricted.ooa_flow(scenario).is_empty() and not bool(info.get("released", false)):
		var date := str(state.get("date", ""))
		var row := Restricted.ooa_row(scenario, date)
		if Restricted.row_automatic(row):
			info["released"] = true
			_restricted_log(info, {"turn": turn, "date": date, "reason": "22 Inf Div Order of Arrival 无条件释放"})


## 「After the Soviet Movement Phase this turn, all Soviet units move and attack normally」：
## 第 3 回合苏军移动阶段结束时全部解除 Phantom Threat。
static func _restricted_after_movement(state: Dictionary, side: String, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	if not Restricted.has_phantom(scenario) or side != "soviet":
		return
	if int(state.get("turn", 1)) < Restricted.activation_roll_turn(scenario):
		return
	var info := _restricted_state(state)
	if bool(info.get("allActive", false)):
		return
	info["allActive"] = true
	_restricted_log(info, {"turn": int(state.get("turn", 1)),
		"reason": "苏军移动阶段结束，苏军单位全部正常移动与攻击"})


## 5.1 / 初设表脚注：未激活苏军地面单位与未释放的 22 Inf Div 单位不得移动或攻击。
static func _restricted_move_refusal(state: Dictionary, game: Dictionary, unit_id: String) -> Dictionary:
	var units: Variant = state.get("units", {})
	if not (units is Dictionary):
		return {}
	var raw: Variant = (units as Dictionary).get(unit_id, null)
	if not (raw is Dictionary):
		return {}
	var unit: Dictionary = raw
	if not Restricted.is_restricted(game.scenario, state, unit):
		return {}
	var label := str(unit.get("ref", unit.get("name", unit_id)))
	if Restricted.ooa_unit(unit):
		return Result.failure("crimea:restricted-ooa",
			"%s 尚未按 Order of Arrival 释放，不得移动或攻击" % label)
	return Result.failure("crimea:restricted-phantom",
		"%s 尚未激活（Phantom Threat），不得移动或攻击" % label)


## 「Activated units may use strategic, rail or sea transport movement」：未激活/未释放的地面
## 单位不得作为海运货物（19.0f）也不得执行滩头突击；舰船与登陆艇自身不受限。
static func _restricted_sealift_refusal(state: Dictionary, game: Dictionary, action: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	var ids: Array = []
	if kind == "landing-craft-load":
		if str(action.get("cargoKind", "unit")) != "sp" and str(action.get("cargoId", "")) != "":
			ids.append(str(action.get("cargoId", "")))
	elif kind == "naval-amphibious":
		var raw_cargo: Variant = action.get("cargoIds", null)
		if raw_cargo is Array and not (raw_cargo as Array).is_empty():
			ids = (raw_cargo as Array).duplicate()
		elif str(action.get("cargoId", "")) != "":
			ids.append(str(action.get("cargoId", "")))
		else:
			ids = _restricted_cargo_ids(state, str(action.get("craftId", action.get("unitId", ""))))
	elif kind == "naval-beach-assault":
		var raw_attackers: Variant = action.get("attackerIds", action.get("ids", []))
		if raw_attackers is Array:
			ids = (raw_attackers as Array).duplicate()
	else:
		var raw: Variant = action.get("unitIds", action.get("ids", []))
		ids = (raw as Array).duplicate() if raw is Array else []
		if ids.is_empty() and str(action.get("unitId", "")) != "":
			ids.append(str(action.get("unitId", "")))
	for raw_id: Variant in ids:
		var refusal := _restricted_move_refusal(state, game, str(raw_id))
		if not refusal.is_empty():
			return refusal
	return {}


static func _restricted_cargo_ids(state: Dictionary, craft_id: String) -> Array:
	if craft_id == "":
		return []
	var units: Variant = state.get("units", {})
	if not (units is Dictionary):
		return []
	var craft: Variant = (units as Dictionary).get(craft_id, null)
	if craft is Dictionary and (craft as Dictionary).get("cargoIds", null) is Array \
			and not ((craft as Dictionary)["cargoIds"] as Array).is_empty():
		return ((craft as Dictionary)["cargoIds"] as Array).duplicate()
	var claimed: Array = []
	for raw_id: Variant in units:
		var unit: Variant = (units as Dictionary)[raw_id]
		if unit is Dictionary and str((unit as Dictionary).get("carriedBy", "")) == craft_id:
			claimed.append(str(raw_id))
	return claimed


## 5.1 第 ④ 条：1 Oct 1941（第 3 回合）苏军移动阶段，对每个含未激活苏军地面单位的格各掷 1 骰：
## 1 → 该格全部激活且本回合可用满 MA；2–6 → 该格全部激活但本回合仅半 MA。
static func _roll_restricted_activation(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var scenario: Dictionary = game.scenario
	if not Restricted.has_phantom(scenario):
		return Result.failure("crimea:restricted-rule", "本剧本没有 Phantom Threat 专规")
	if side != "soviet" or str(state.cursor.get("phase", "")) != Phase.MOVEMENT:
		return Result.failure("crimea:restricted-phase", "Phantom Threat 激活骰只能在苏军移动阶段掷")
	var turn := int(state.get("turn", 1))
	var roll_turn := Restricted.activation_roll_turn(scenario)
	if turn != roll_turn:
		return Result.failure("crimea:restricted-turn", "Phantom Threat 激活骰只在第 %d 回合掷" % roll_turn)
	var next: Dictionary = state.duplicate(true)
	var info := _restricted_state(next)
	if bool(info.get("allActive", false)) or int(info.get("rollTurn", 0)) == turn:
		return Result.failure("crimea:restricted-rolled", "本回合已掷过 Phantom Threat 激活骰")
	var units: Dictionary = next.get("units", {}) if next.get("units") is Dictionary else {}
	var active: Dictionary = info.get("active", {}) if info.get("active") is Dictionary else {}
	var half: Dictionary = info.get("halfMa", {}) if info.get("halfMa") is Dictionary else {}
	var by_hex := {}
	for raw_id: Variant in units:
		var raw_unit: Variant = units[raw_id]
		if not (raw_unit is Dictionary) or not Restricted.phantom_unit(raw_unit):
			continue
		var id := str((raw_unit as Dictionary).get("id", raw_id))
		if bool(active.get(id, false)):
			continue
		var hex := MapData.normalize_hex(str((raw_unit as Dictionary).get("hex", "")))
		if hex == "":
			continue
		if not by_hex.has(hex):
			by_hex[hex] = []
		(by_hex[hex] as Array).append(id)
	var hexes: Array = by_hex.keys()
	hexes.sort()
	var rolls: Array = []
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		var draw := Rng.roll_die(next.get("rng", {}))
		if not draw.ok:
			return draw
		next["rng"] = draw.value.rng
		var die := int(draw.value.value)
		var full := Restricted.activation_roll_full(die)
		var ids: Array = by_hex[hex]
		for raw_member: Variant in ids:
			var member := str(raw_member)
			active[member] = true
			if full:
				continue
			var raw_member_unit: Variant = units.get(member, null)
			if not (raw_member_unit is Dictionary):
				continue
			var member_unit: Dictionary = raw_member_unit
			var base := float(member_unit.get("allowance", 0.0))
			half[member] = {"base": base, "value": base * 0.5}
			member_unit["allowance"] = base * 0.5
		rolls.append({"hex": hex, "die": die, "full": full, "unitIds": ids.duplicate()})
		_restricted_log(info, {"turn": turn, "hex": hex, "roll": die, "unitIds": ids.duplicate(),
			"reason": "激活骰 1：该格全部激活，本回合可用满 MA" if full \
				else "激活骰 2–6：该格全部激活，本回合仅半 MA"})
	info["active"] = active
	info["halfMa"] = half
	info["rolls"] = rolls
	info["rollTurn"] = turn
	_commit_state(state, next)
	return Result.success(state)


## p15–p16 Axis Order of Arrival：22 Inf Div 逐档释放骰（5/8/12/15/19 Oct：1 / 1–2 / 1–3 / 1–4 /
## 1–5）；22 Oct 档无条件释放。任一枚受攻击或炮击已在 _restricted_refresh 里直接释放。
static func _roll_restricted_release(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var scenario: Dictionary = game.scenario
	if Restricted.ooa_flow(scenario).is_empty():
		return Result.failure("crimea:restricted-rule", "本剧本没有 22 Inf Div 释放日程")
	if side != "axis" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:restricted-phase", "22 Inf Div 释放骰只能在轴心增援阶段掷")
	var date := str(state.get("date", ""))
	var row := Restricted.ooa_row(scenario, date)
	if row.is_empty():
		return Result.failure("crimea:restricted-window", "本回合不在 22 Inf Div 释放日程内")
	var next: Dictionary = state.duplicate(true)
	var info := _restricted_state(next)
	if bool(info.get("released", false)):
		return Result.failure("crimea:restricted-released", "22 Inf Div 已释放")
	var turn := int(next.get("turn", 1))
	if Restricted.row_automatic(row):
		info["released"] = true
		_restricted_log(info, {"turn": turn, "date": date, "reason": "22 Inf Div Order of Arrival 无条件释放"})
		_commit_state(state, next)
		return Result.success(state)
	var rolls: Dictionary = info.get("releaseRolls", {}) if info.get("releaseRolls") is Dictionary else {}
	if rolls.has(date):
		return Result.failure("crimea:restricted-rolled", "本回合的 22 Inf Div 释放骰已掷过")
	var draw := Rng.roll_die(next.get("rng", {}))
	if not draw.ok:
		return draw
	next["rng"] = draw.value.rng
	var die := int(draw.value.value)
	rolls[date] = die
	info["releaseRolls"] = rolls
	var hit := Restricted.row_releases(row, die)
	if hit:
		info["released"] = true
	_restricted_log(info, {"turn": turn, "date": date, "roll": die, "released": hit,
		"reason": "22 Inf Div 释放骰 %d：%s" % [die, "全部释放" if hit else "未命中"]})
	_commit_state(state, next)
	return Result.success(state)


## ── 01「通往克里米亚之门」专规 3.6c：Odessa Holding Box 激活、撤运、清盒与预备标志 ──

static func _odessa_initial() -> Dictionary:
	return {"active": false, "activatedTurn": 0, "activatedDate": "", "reason": "",
		"deadlineTurn": 0, "purged": false, "purgedTurn": 0, "evacuated": [],
		"emptyTurn": 0, "control": "soviet", "controlTurn": 0,
		"hqLeftTurn": 0, "reserveAvailable": false, "reserveTurn": 0, "log": []}


static func _odessa_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("odessaBox", {})
	var info: Dictionary = raw if raw is Dictionary else _odessa_initial()
	var initial := _odessa_initial()
	for key: Variant in initial.keys():
		if not info.has(key):
			info[key] = initial[key]
	state["odessaBox"] = info
	return info


static func _odessa_log(info: Dictionary, row: Dictionary) -> void:
	var log: Variant = info.get("log", [])
	if not (log is Array):
		log = []
	(log as Array).append(row)
	info["log"] = log


static func _odessa_ground(unit: Dictionary) -> bool:
	if str(unit.get("carriedBy", "")) != "" or str(unit.get("navalKind", "")) != "":
		return false
	if str(unit.get("kind", "")) in ["naval", "landingCraft", "dukw", "lst", "aircraft", "plane"]:
		return false
	return bool(unit.get("combat", false)) or str(unit.get("kind", "")) == "transport"


static func _odessa_activate(info: Dictionary, scenario: Dictionary, turn: int, date: String,
		reason: String) -> void:
	if bool(info.get("active", false)):
		return
	info["active"] = true
	info["activatedTurn"] = turn
	info["activatedDate"] = date
	## 3.6c：激活后 4 个苏军玩家回合，第 N 回合末清盒；激活当回合即第 1 个苏军玩家回合。
	info["deadlineTurn"] = OdessaBox.deadline_turn(turn, OdessaBox.withdraw_turns(scenario))
	info["reason"] = reason
	_odessa_log(info, {"turn": turn, "date": date, "reason": reason})


## HQ 移出盒的下个回合起预备标志可用（3.6c）。
static func _odessa_sync_reserve(info: Dictionary, turn: int) -> void:
	if bool(info.get("reserveAvailable", false)):
		return
	if not bool(info.get("active", false)) or int(info.get("hqLeftTurn", 0)) <= 0:
		return
	if turn < int(info.get("reserveTurn", 0)):
		return
	info["reserveAvailable"] = true
	_odessa_log(info, {"turn": turn, "reason": "海上作战群 HQ 已移出敖德萨盒，盒内预备标志对苏军可用"})


## 每次成功动作后的 3.6c 账本刷新：① 轴心地面单位进入 xx21 行以南即激活 ② 盒空记回合
## ③ 海上作战群 HQ 移出盒 ④ 预备标志可用。
static func _odessa_refresh(state: Dictionary, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	if not OdessaBox.has_box(scenario):
		return
	var info := _odessa_state(state)
	var turn := int(state.get("turn", 1))
	var date := str(state.get("date", ""))
	var box := OdessaBox.box_id(scenario)
	if not bool(info.get("active", false)) and str(state.get("kind", "")) == "playing":
		var row := OdessaBox.trigger_row(scenario)
		var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
		var unit_ids: Array = units.keys()
		unit_ids.sort()
		for raw_id: Variant in unit_ids:
			var raw_unit: Variant = units[raw_id]
			if not (raw_unit is Dictionary):
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != "axis" or not _odessa_ground(unit):
				continue
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if hex == "":
				continue
			var cell := MapData.hex_at(game.map, hex)
			if not bool(cell.get("on_map", false)) \
					or not OdessaBox.south_of_row(int(cell.get("print_row", 0)), row):
				continue
			_odessa_activate(info, scenario, turn, date,
				"轴心地面单位进入 F%s（xx%d 行以南）" % [hex, row])
			break
	if bool(info.get("active", false)) and not bool(info.get("purged", false)) \
			and int(info.get("emptyTurn", 0)) == 0 \
			and OdessaBox.box_units(state, box).is_empty():
		info["emptyTurn"] = turn
		_odessa_log(info, {"turn": turn, "reason": "Odessa Holding Box 清空，下回合控制权转交轴心国"})
	if bool(info.get("active", false)) and int(info.get("hqLeftTurn", 0)) == 0:
		var hq := OdessaBox.hq_ref(scenario)
		var evacuated: Variant = info.get("evacuated", [])
		if hq != "" and evacuated is Array:
			for raw_move: Variant in (evacuated as Array):
				if raw_move is Dictionary and str((raw_move as Dictionary).get("ref", "")) == hq:
					info["hqLeftTurn"] = turn
					info["reserveTurn"] = turn + 1
					_odessa_log(info, {"turn": turn,
						"reason": "海上作战群 HQ 移出敖德萨盒，下回合起预备标志对苏军可用"})
					break
	_odessa_sync_reserve(info, turn)


## 换回合（新回合号与日期已写入 state）后的 3.6c 推进：撤运起点自动激活、第 4 个苏军玩家回合后
## 盒内余部入死亡堆、盒清空的下个回合控制权转轴心、预备标志解锁。
static func _odessa_turn_start(state: Dictionary, game: Dictionary) -> void:
	var scenario: Dictionary = game.scenario
	if not OdessaBox.has_box(scenario):
		return
	var info := _odessa_state(state)
	var turn := int(state.get("turn", 1))
	var date := str(state.get("date", ""))
	var box := OdessaBox.box_id(scenario)
	var start_turn := OdessaBox.start_turn(scenario)
	if not bool(info.get("active", false)) and start_turn > 0 and turn >= start_turn \
			and str(state.get("kind", "")) == "playing":
		_odessa_activate(info, scenario, turn, date,
			"印刷撤运起点：第 %d 回合（%s）" % [start_turn, OdessaBox.start_date(scenario)])
	if bool(info.get("active", false)) and not bool(info.get("purged", false)):
		var deadline := int(info.get("deadlineTurn", 0))
		if deadline > 0 and turn > deadline:
			var box_list := OdessaBox.box_units(state, box)
			if not box_list.is_empty():
				var dead: Variant = state.get("deadPile", [])
				var dead_list: Array = dead if dead is Array else []
				for raw_piece: Variant in box_list:
					if not (raw_piece is Dictionary):
						continue
					var dead_piece: Dictionary = (raw_piece as Dictionary).duplicate(true)
					dead_piece["destroyedByOdessaDeadline"] = true
					dead_list.append(dead_piece)
				var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
				offmap = offmap.duplicate()
				offmap[box] = []
				state["offMap"] = offmap
				state["deadPile"] = dead_list
				info["purged"] = true
				info["purgedTurn"] = turn
				if int(info.get("emptyTurn", 0)) == 0:
					info["emptyTurn"] = turn
				_odessa_log(info, {"turn": turn, "count": box_list.size(),
					"reason": "第 %d 个苏军玩家回合结束，盒内剩余 %d 枚单位入死亡堆" % [
						OdessaBox.withdraw_turns(scenario), box_list.size()]})
	if str(info.get("control", "soviet")) == "soviet" \
			and int(info.get("emptyTurn", 0)) > 0 and turn > int(info.get("emptyTurn", 0)):
		info["control"] = "axis"
		info["controlTurn"] = turn
		_odessa_log(info, {"turn": turn,
			"reason": "Odessa Holding Box 清空的下个回合，控制权转交轴心国"})
	_odessa_sync_reserve(info, turn)


## 01 专规 3.6c：敖德萨盒内单位经 Sea Cap 运出——至任意苏军可用港（卸入图上）或 Novorossiysk Box。
## 19.0f：盒内件无 mode 字段，装船即翻至 Move 面（Movement Phase 翻面免费）；Sea Cap 按方每阶段记账；
## 到达港容量按 19.0a 扣港台账（盒出发不占出发港容量）；盒内件不受图上移动前后限制。
static func _odessa_sealift(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var scenario: Dictionary = game.scenario
	if not OdessaBox.has_box(scenario):
		return Result.failure("crimea:odessa-none", "本剧本没有 Odessa Holding Box 专规")
	var phase := str(state.get("phase", ""))
	if side != "soviet" or phase != Phase.MOVEMENT:
		return Result.failure("crimea:odessa-phase", "敖德萨撤运只能在苏军移动阶段进行")
	var box := OdessaBox.box_id(scenario)
	var info := _odessa_state(state)
	var turn := int(state.get("turn", 1))
	var unit_id := str(action.get("unitId", ""))
	var offmap: Dictionary = state.get("offMap", {}) if state.get("offMap") is Dictionary else {}
	var pieces: Array = offmap.get(box, []) if offmap.get(box, []) is Array else []
	var piece_index := -1
	var piece: Dictionary = {}
	for index in pieces.size():
		var raw_piece: Variant = pieces[index]
		if raw_piece is Dictionary and str((raw_piece as Dictionary).get("id", "")) == unit_id:
			piece_index = index
			piece = raw_piece
			break
	if piece.is_empty():
		return Result.failure("crimea:odessa-unit", "Odessa Holding Box 内没有该单位")
	var ref := str(piece.get("ref", unit_id))
	if not OdessaBox.unit_evacuable(info, piece):
		return Result.failure("crimea:odessa-inactive",
			"敖德萨撤运尚未开始（须轴心地面单位到达 xx%d 行以南，或 %s 起）" % [
				OdessaBox.trigger_row(scenario), OdessaBox.start_date(scenario)])
	## 装船翻至 Move 面：盒内件无 mode 字段，19.0f-A 要求海运单位处于 Move Mode。
	var shipping: Dictionary = piece.duplicate(true)
	shipping["mode"] = "move"
	var profile := _unit_profile(game, shipping)
	var normalized := _supply_unit(game, unit_id, Counter.ground(shipping, profile))
	var cargo := [{"kind": "unit", "id": unit_id, "re": NavalActions._unit_re(normalized),
		"mobility": str(normalized.get("mobility", "leg")),
		"moveMa": float(normalized.get("allowance", 0.0))}]
	var cost := Sealift.sealift_cost(cargo)
	if cost <= 0.0:
		return Result.failure("crimea:odessa-cargo", "海运货载当量无效")
	var raw_dest := str(action.get("destination", action.get("to", action.get("target", "")))).strip_edges()
	var to_box := raw_dest.to_lower().contains("novorossiysk")
	var dest_hex := "" if to_box else MapData.normalize_hex(raw_dest)
	if not to_box and dest_hex == "":
		return Result.failure("crimea:odessa-destination", "敖德萨撤运须指定苏军可用港或 Novorossiysk Box")
	var phase_key := "%s|%s|%s" % [str(turn), phase, side]
	var used_map: Dictionary = state.get("sealiftUsed", {}) if state.get("sealiftUsed") is Dictionary else {}
	var used := float(used_map.get(phase_key, 0.0))
	var sea_cap := float(_sea_cap_values(state, game).get("soviet", 0.0))
	var dest_capacity_t := cost
	var dest_ledger: Dictionary = {}
	var ledger_key := "%s|%s|%s" % [str(turn), phase, dest_hex]
	if not to_box:
		var ctx := _standard_context(state, side, game)
		var port := NavalActions._port_at(ctx, dest_hex)
		if port.is_empty():
			return Result.failure("crimea:odessa-port", "到达格必须是港口")
		if not NavalActions._port_friendly(port, side):
			return Result.failure("crimea:odessa-port", "到达港须为苏军可用港口")
		var checked := NavalActions._port_capacity_check(ctx, side, dest_hex, port, "sealift", "unload",
			cost, true, true, NavalPorts.PORT_CAPACITY_RATIO, action)
		if not bool(checked.get("ok", false)):
			return checked.get("result")
		dest_capacity_t = float(checked.get("capacityT", 0.0))
		dest_ledger = checked.get("ledger", {})
	var verdict := Sealift.can_sealift({
		"seaCap": sea_cap, "seaCapUsed": used, "phase": phase, "mode": "move",
		"movedBefore": false, "movedAfter": false,
		"origin": {"friendly": true, "enemyZoc": false, "capacityT": cost},
		"destination": {"friendly": true, "enemyZoc": false, "capacityT": dest_capacity_t},
		"cargo": cargo,
	})
	if not bool(verdict.get("ok", false)):
		return Verdict.to_result(verdict)
	## 校验全部通过后才落盘，失败不留半截状态。
	var used_after := Sealift.sealift_used_after(used, cost)
	var sealift_used: Dictionary = used_map.duplicate(true)
	sealift_used[phase_key] = used_after
	state["sealiftUsed"] = sealift_used
	var destination_record := "box:" + OdessaBox.novorossiysk_box()
	var offmap_out: Dictionary = offmap.duplicate(true)
	var remaining: Array = pieces.duplicate()
	remaining.remove_at(piece_index)
	offmap_out[box] = remaining
	state["offMap"] = offmap_out
	if to_box:
		var boxed: Dictionary = shipping.duplicate(true)
		boxed["location"] = {"kind": "box", "id": OdessaBox.novorossiysk_box()}
		boxed["sealifted"] = true
		boxed["navalMovedPhase"] = phase_key
		_append_offmap_piece(state, OdessaBox.novorossiysk_box(), boxed)
	else:
		destination_record = "hex:" + dest_hex
		if not dest_ledger.is_empty():
			var ledgers: Dictionary = state.get("portLedgers", {}) \
				if state.get("portLedgers") is Dictionary else {}
			var ledgers_out: Dictionary = ledgers.duplicate(true)
			ledgers_out[ledger_key] = dest_ledger
			state["portLedgers"] = ledgers_out
		var landed: Dictionary = shipping.duplicate(true)
		landed.erase("boxRelease")
		landed["hex"] = dest_hex
		landed["location"] = {"kind": "hex", "hex": dest_hex}
		landed["navalMovedPhase"] = phase_key
		landed["sealifted"] = true
		var unit: Dictionary = _with_naval_fields(Counter.ground(landed, profile), profile)
		unit = _supply_unit(game, unit_id, unit)
		var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
		units[unit_id] = unit
		state["units"] = units
		_claim_detrainable(state, game, unit, dest_hex)
		var spent_map: Dictionary = state.get("spent", {}) if state.get("spent") is Dictionary else {}
		var spent_out: Dictionary = spent_map.duplicate(true)
		spent_out[unit_id] = maxf(NavalActions._spent_value(state, unit_id, unit),
			float(unit.get("allowance", 0.0)))
		state["spent"] = spent_out
	var evacuated: Array = info.get("evacuated", []) if info.get("evacuated") is Array else []
	evacuated.append({"turn": turn, "id": unit_id, "ref": ref,
		"destination": destination_record, "cost": cost})
	info["evacuated"] = evacuated
	_odessa_log(info, {"turn": turn, "unitId": unit_id, "ref": ref,
		"destination": destination_record, "cost": cost,
		"reason": "Odessa Holding Box 撤运（Sea Cap）"})
	return Result.success({"cost": cost, "used": used_after, "seaCap": sea_cap,
		"destination": destination_record, "unitId": unit_id})


## ── 01「通往克里米亚之门」专规：Playbook Optional Play Continuation（续玩）与 5.2 胜负 / Massive Assault ──

static func _continuation_config(game: Dictionary) -> Dictionary:
	var scenario: Variant = game.get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var raw: Variant = (scenario as Dictionary).get("continuation", {})
	return raw if raw is Dictionary else {}


static func _continuation_initial(game: Dictionary) -> Dictionary:
	if _continuation_config(game).is_empty():
		return {}
	return {"enabled": false, "announced": false, "announcedTurn": 0, "announcedDate": "",
		"tamanRoll": 0, "tamanTurn": 0, "forcePlaced": false, "forcePlacedTurn": 0,
		"massiveAssaultTurn": 0, "reserveAdded": false, "placementLog": [],
		"placedGroundCount": 0, "placedAircraftCount": 0, "placedWagons": 0}


static func _continuation_state(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get("continuation", {})
	return raw if raw is Dictionary else {}


static func _scenario_total_turns(state: Dictionary, game: Dictionary) -> int:
	var total := int(game.scenario.manifest.setup.turns)
	var cfg := _continuation_config(game)
	if not cfg.is_empty() and bool(_continuation_state(state).get("announced", false)):
		total = int(cfg.get("total_turns", total))
	return total


static func _scenario_turn_dates(state: Dictionary, game: Dictionary) -> Array:
	var dates: Array = (game.scenario.get("turnDates", []) as Array).duplicate()
	var cfg := _continuation_config(game)
	if not cfg.is_empty() and bool(_continuation_state(state).get("announced", false)) \
			and cfg.get("turnDates") is Array:
		for raw_date: Variant in (cfg.get("turnDates") as Array):
			dates.append(str(raw_date))
	return dates


static func _continuation_force_pending(state: Dictionary, game: Dictionary) -> bool:
	var cfg := _continuation_config(game)
	if cfg.is_empty():
		return false
	var cont := _continuation_state(state)
	if not bool(cont.get("announced", false)) or bool(cont.get("forcePlaced", false)):
		return false
	var taman_turn := int(cont.get("tamanTurn", 0))
	return taman_turn > 0 and int(state.get("turn", 1)) >= taman_turn


static func _set_continuation_agreement(state: Dictionary, action: Dictionary, game: Dictionary) -> Dictionary:
	if str(state.get("outcome", "")) != "":
		return Result.failure("crimea:finished", "对局已结束")
	var cfg := _continuation_config(game)
	if cfg.is_empty():
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	var cont_raw: Variant = state.get("continuation", {})
	if not cont_raw is Dictionary:
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	var cont: Dictionary = cont_raw
	if bool(cont.get("announced", false)):
		return Result.failure("crimea:continuation-locked", "续玩已宣布，不能更改开局约定")
	var kind := str(state.get("kind", ""))
	var at_start := kind in ["setup", "opening-first"] \
		or (kind == "playing" and int(state.get("turn", 1)) <= 1)
	if not at_start:
		return Result.failure("crimea:continuation-agree-window", "续玩约定只能在开局时选择")
	var enabled_raw: Variant = action.get("enabled", true)
	var enabled := bool(enabled_raw) if enabled_raw is bool else true
	cont["enabled"] = enabled
	state["continuation"] = cont
	return Result.success(state)


## 宣布窗口按阶段方（cursor.phasing）判定，不看当前阶段行动者（Reaction 阶段行动者会换边）。
static func continuation_announce_window(state: Dictionary) -> bool:
	var cursor: Variant = state.get("cursor", {})
	if not cursor is Dictionary:
		return false
	var phasing := str((cursor as Dictionary).get("phasing", ""))
	var phase := str((cursor as Dictionary).get("phase", ""))
	return phasing == "axis" \
		or (phasing == "soviet" and phase in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT])


static func _announce_continuation(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if str(state.get("outcome", "")) != "":
		return Result.failure("crimea:finished", "对局已结束")
	var cfg := _continuation_config(game)
	if cfg.is_empty():
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	if str(state.get("kind", "")) != "playing":
		return Result.failure("crimea:continuation-phase", "只能在续玩宣布回合宣布")
	var cont_raw: Variant = state.get("continuation", {})
	if not cont_raw is Dictionary:
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	var cont: Dictionary = cont_raw
	if not bool(cont.get("enabled", false)):
		return Result.failure("crimea:continuation-not-agreed", "双方开局未同意续玩")
	if bool(cont.get("announced", false)):
		return Result.failure("crimea:continuation-announced", "续玩已宣布")
	var turn := int(state.get("turn", 1))
	if turn != int(cfg.get("announce_turn", 0)):
		return Result.failure("crimea:continuation-turn", "只能在 22 Dec 回合宣布续玩")
	StandardPhaseState.sync_cursor(state)
	if not continuation_announce_window(state):
		return Result.failure("crimea:continuation-window", "宣布续玩须在该回合苏军增援阶段之前")
	var rolled := Rng.roll_die(state.rng)
	if not rolled.ok:
		return rolled
	state["rng"] = rolled.value.rng
	var die := int(rolled.value.value)
	var schedule: Dictionary = cfg.get("roll_schedule", {}) if cfg.get("roll_schedule") is Dictionary else {}
	cont["announced"] = true
	cont["announcedTurn"] = turn
	cont["announcedDate"] = str(state.get("date", ""))
	cont["tamanRoll"] = die
	cont["tamanTurn"] = int(schedule.get(str(die), turn))
	state["continuation"] = cont
	return Result.success(state)


## 01 续玩后的 Massive Assault（需塔曼兵力已放置）与 02 剧本专规（开局即可用一次）共用配置。
static func _massive_assault_config(state: Dictionary, game: Dictionary) -> Dictionary:
	var cfg := _continuation_config(game)
	if not cfg.is_empty():
		var raw_ms: Variant = cfg.get("massive_assault", null)
		if raw_ms is Dictionary and not (raw_ms as Dictionary).is_empty():
			var cont := _continuation_state(state)
			var ms: Dictionary = (raw_ms as Dictionary).duplicate(true)
			ms["continuation"] = true
			ms["side"] = str(ms.get("side", "soviet"))
			ms["phase"] = str(ms.get("phase", Phase.MOVEMENT))
			ms["tamanTurn"] = int(cont.get("tamanTurn", 0))
			ms["usedTurn"] = int(cont.get("massiveAssaultTurn", 0))
			return ms
	var meta := _merged_scenario_meta(game)
	var special: Variant = meta.get("special_rules", {})
	if not special is Dictionary:
		return {}
	var raw_sc: Variant = (special as Dictionary).get("soviet_massive_assault", null)
	if not raw_sc is Dictionary or not bool((raw_sc as Dictionary).get("available", false)):
		return {}
	var ledger: Variant = state.get("massiveAssault", {})
	return {"continuation": false, "side": "soviet", "phase": Phase.MOVEMENT,
		"skips_reaction": true, "initiative_first": "soviet",
		"usedTurn": int((ledger as Dictionary).get("turn", 0)) if ledger is Dictionary else 0}


static func _massive_assault_turn(state: Dictionary) -> int:
	var turn := int(_continuation_state(state).get("massiveAssaultTurn", 0))
	var ledger: Variant = state.get("massiveAssault", null)
	if ledger is Dictionary:
		turn = maxi(turn, int((ledger as Dictionary).get("turn", 0)))
	return turn


static func _declare_massive_assault(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var cfg := _massive_assault_config(state, game)
	if cfg.is_empty():
		return Result.failure("crimea:massive-assault-unavailable", "本剧本没有大规模突击")
	var is_continuation := bool(cfg.get("continuation", false))
	if is_continuation:
		var cont_raw: Variant = state.get("continuation", {})
		if not cont_raw is Dictionary:
			return Result.failure("crimea:massive-assault-unavailable", "本剧本没有大规模突击")
		var cont: Dictionary = cont_raw
		if not bool(cont.get("announced", false)) or not bool(cont.get("forcePlaced", false)):
			return Result.failure("crimea:massive-assault-not-ready", "塔曼兵力尚未放置")
	if int(cfg.get("usedTurn", 0)) > 0:
		return Result.failure("crimea:massive-assault-used", "本剧本大规模突击已宣布")
	StandardPhaseState.sync_cursor(state)
	var cursor: Dictionary = state.cursor
	var phase := str(cursor.get("phase", ""))
	var phasing := str(cursor.get("phasing", ""))
	var need_side := str(cfg.get("side", "soviet"))
	var need_phase := str(cfg.get("phase", Phase.MOVEMENT))
	if side != need_side or phasing != need_side or phase != need_phase:
		return Result.failure("crimea:massive-assault-window", "大规模突击只能在苏军移动阶段宣布")
	if is_continuation and int(state.get("turn", 1)) < int(cfg.get("tamanTurn", 0)):
		return Result.failure("crimea:massive-assault-not-ready", "塔曼兵力尚未到达")
	if is_continuation:
		var cont_state: Dictionary = state["continuation"]
		cont_state["massiveAssaultTurn"] = int(state.get("turn", 1))
		state["continuation"] = cont_state
	else:
		state["massiveAssault"] = {"turn": int(state.get("turn", 1)), "side": side}
	return Result.success(state)


static func _massive_assault_skips_reaction(state: Dictionary, side: String) -> bool:
	if side != "soviet":
		return false
	var massive := _massive_assault_turn(state)
	if massive <= 0 or massive != int(state.get("turn", 0)):
		return false
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	return str(cursor.get("phase", "")) == Phase.SUPPLY \
		and str(cursor.get("phasing", "")) == "soviet"


static func _continuation_skips_reaction(state: Dictionary, side: String) -> bool:
	return _massive_assault_skips_reaction(state, side)


static func _continuation_ref_alive(state: Dictionary, ref: String) -> bool:
	var units: Variant = state.get("units", {})
	if units is Dictionary:
		for raw_id: Variant in (units as Dictionary):
			var raw_unit: Variant = (units as Dictionary)[raw_id]
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("side", "")) != "soviet" or str(unit.get("ref", "")) != ref:
				continue
			if not unit.has("steps") or int(unit.get("steps", 1)) > 0:
				return true
	var offmap: Variant = state.get("offMap", {})
	if offmap is Dictionary:
		for raw_box: Variant in (offmap as Dictionary):
			var list: Variant = (offmap as Dictionary)[raw_box]
			if not list is Array:
				continue
			for raw_item: Variant in (list as Array):
				if raw_item is Dictionary and str((raw_item as Dictionary).get("ref", "")) == ref:
					return true
	var pending: Variant = state.get("pendingPlacements", {})
	if pending is Dictionary:
		for raw_id: Variant in (pending as Dictionary):
			var raw_item: Variant = (pending as Dictionary)[raw_id]
			if raw_item is Dictionary and str((raw_item as Dictionary).get("ref", "")) == ref:
				return true
	return false


static func _continuation_ref_dead(state: Dictionary, ref: String) -> bool:
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw_item: Variant in (dead as Array):
			if raw_item is Dictionary and str((raw_item as Dictionary).get("ref", "")) == ref:
				return true
			if raw_item is String and str(raw_item) == ref:
				return true
	elif dead is Dictionary:
		for raw_key: Variant in (dead as Dictionary):
			var raw_item: Variant = (dead as Dictionary)[raw_key]
			if raw_item is Dictionary and str((raw_item as Dictionary).get("ref", "")) == ref:
				return true
			if str(raw_key) == ref:
				return true
	return false


static func _continuation_airbase(state: Dictionary, scenario_id: String, hex: String, level: int) -> void:
	var opening: Dictionary = state.get("openingAirbases", {}) \
		if state.get("openingAirbases") is Dictionary else {}
	var previous: Variant = opening.get(hex, null)
	var current_level := maxi(1, int((previous as Dictionary).get("level", 1))) \
		if previous is Dictionary else 0
	if current_level < level:
		opening[hex] = {"side": "soviet", "level": level}
		state["openingAirbases"] = opening
	var bases: Array = state.get("airBases", []) if state.get("airBases") is Array else []
	var found := false
	for raw_base: Variant in bases:
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if MapData.normalize_hex(str(base.get("hex", ""))) != hex:
			continue
		found = true
		base["side"] = "soviet"
		if int(base.get("level", 1)) < level:
			base["level"] = level
		break
	if not found:
		bases.append({"hex": hex, "side": "soviet", "level": level})
		bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.hex) < str(b.hex))
	state["airBases"] = bases
	var markers: Array = state.get("markers", []) if state.get("markers") is Array else []
	var marker_id := "%s:continuation-base:%s" % [scenario_id, hex]
	for raw_marker: Variant in markers:
		if raw_marker is Dictionary and str((raw_marker as Dictionary).get("id", "")) == marker_id:
			return
	markers.append({"id": marker_id, "group": "markers", "side": "soviet",
		"ref": "Airbase Strength %d" % level, "hex": hex,
		"location": {"kind": "hex", "hex": hex}, "count": 1})
	state["markers"] = markers


## 续玩塔曼兵力到达时的苏军空军基地容量池：不要求当前补给追溯（F48.08 为新建基地），
## 但必须是苏军控制（control 未记或记为 soviet）的苏军基地。
static func _continuation_air_pool(state: Dictionary) -> Dictionary:
	var control: Variant = state.get("control", {})
	var bases: Array = []
	for raw_base: Variant in _airbase_records(state):
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if str(base.get("side", "")) != "soviet":
			continue
		var hex := MapData.normalize_hex(str(base.get("hex", "")))
		if hex.is_empty():
			continue
		if control is Dictionary:
			var owner := str((control as Dictionary).get(hex, ""))
			if not owner.is_empty() and owner != "soviet":
				continue
		bases.append({"hex": hex,
			"limit": Airbase.active_stack_limit(int(base.get("level", 1)), bool(base.get("airstrip", false)))})
	if bases.is_empty():
		return {}
	var used := {}
	for raw_plane: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if str(plane.get("side", "")) != "soviet" or not bool(plane.get("active", true)):
			continue
		var hex := MapData.normalize_hex(str(plane.get("hex", "")))
		if not hex.is_empty():
			used[hex] = int(used.get(hex, 0)) + 1
	return {"bases": bases, "used": used}


static func _continuation_air_assignments(state: Dictionary, action: Dictionary, count: int) -> Dictionary:
	var pool := _continuation_air_pool(state)
	if pool.is_empty():
		return Result.failure("crimea:continuation-airbase", "没有可用苏军空军基地")
	var bases: Array = pool.bases
	var used: Dictionary = (pool.used as Dictionary).duplicate()
	var requested := MapData.normalize_hex(str(action.get("airHex", "")).strip_edges())
	if not requested.is_empty():
		var target: Dictionary = {}
		for raw_base: Variant in bases:
			if str((raw_base as Dictionary).hex) == requested:
				target = raw_base
				break
		if target.is_empty():
			return Result.failure("crimea:continuation-airbase", "指定格不是可用苏军空军基地")
		if int(used.get(requested, 0)) + count > int(target.limit):
			return Result.failure("crimea:continuation-air-stack", "该空军基地的活跃飞机容量不足")
		var explicit: Array = []
		for _index in count:
			explicit.append(requested)
		return Result.success(explicit)
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.limit) != int(b.limit):
			return int(a.limit) > int(b.limit)
		return str(a.hex) < str(b.hex))
	var assignments: Array = []
	for _index in count:
		var picked := ""
		for raw_base: Variant in bases:
			var base: Dictionary = raw_base
			var hex := str(base.hex)
			if int(used.get(hex, 0)) < int(base.limit):
				picked = hex
				break
		if picked.is_empty():
			return Result.failure("crimea:continuation-air-stack", "苏军空军基地没有足够活跃容量")
		used[picked] = int(used.get(picked, 0)) + 1
		assignments.append(picked)
	return Result.success(assignments)


static func _continuation_wagon_hex_ok(state: Dictionary, game: Dictionary, hex: String) -> bool:
	if hex.is_empty():
		return false
	var cell := MapData.hex_at(game.map, hex)
	if not cell.get("on_map", false) or int(cell.get("col", 0)) < 48:
		return false
	if str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		var owner := str((control as Dictionary).get(hex, ""))
		if not owner.is_empty() and owner != "soviet":
			return false
	for raw_piece: Variant in (state.get("units", {}) as Dictionary).values():
		if raw_piece is Dictionary \
				and str((raw_piece as Dictionary).get("hex", "")) == hex \
				and str((raw_piece as Dictionary).get("side", "")) != "soviet":
			return false
	return true


static func _place_continuation_force(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var cfg := _continuation_config(game)
	if cfg.is_empty():
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	if side != "soviet":
		return Result.failure("crimea:continuation-force-side", "塔曼兵力只能由苏军在增援阶段放置")
	StandardPhaseState.sync_cursor(state)
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phasing", "")) != "soviet" or str(cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("crimea:continuation-force-phase", "塔曼兵力只能在本方增援阶段放置")
	var cont_raw: Variant = state.get("continuation", {})
	if not cont_raw is Dictionary:
		return Result.failure("crimea:continuation-unavailable", "本剧本没有可选续玩")
	var cont: Dictionary = (cont_raw as Dictionary).duplicate(true)
	if not bool(cont.get("announced", false)):
		return Result.failure("crimea:continuation-not-announced", "续玩尚未宣布")
	if bool(cont.get("forcePlaced", false)):
		return Result.failure("crimea:continuation-force-placed", "塔曼兵力已放置")
	var turn := int(state.get("turn", 1))
	var taman_turn := int(cont.get("tamanTurn", 0))
	if taman_turn <= 0 or turn < taman_turn:
		return Result.failure("crimea:continuation-force-early", "塔曼兵力尚未到达")
	var force: Dictionary = cfg.get("force", {}) if cfg.get("force") is Dictionary else {}
	var ground_specs: Array = force.get("ground", []) if force.get("ground") is Array else []
	if ground_specs.is_empty():
		return Result.failure("crimea:continuation-data", "续玩兵力配置缺失")
	var next := state.duplicate(true)
	var scenario_id := str(state.get("scenarioId", ""))
	var log: Array = []
	var placed_ground := 0
	var placed_aircraft := 0
	var placed_wagons := 0
	var airbase_spec: Dictionary = force.get("airbase", {}) if force.get("airbase") is Dictionary else {}
	var base_hex := MapData.normalize_hex(str(airbase_spec.get("hex", "48.08")))
	if base_hex.is_empty() or not MapData.hex_at(game.map, base_hex).get("on_map", false):
		return Result.failure("crimea:continuation-data", "续玩空军基地格非法")
	_continuation_airbase(next, scenario_id, base_hex, maxi(1, int(airbase_spec.get("level", 2))))
	next["continuation"] = cont
	## 地面：5.2 初设 F48.08 及其以东与 Novorossiysk Box 的苏军单位。已在场同 ref 跳过，阵亡不复活。
	for raw_spec: Variant in ground_specs:
		if not raw_spec is Dictionary:
			return Result.failure("crimea:continuation-data", "续玩兵力条目非法")
		var spec: Dictionary = raw_spec
		var ref := str(spec.get("ref", ""))
		if ref.is_empty():
			return Result.failure("crimea:continuation-data", "续玩兵力缺少单位名")
		var hex := MapData.normalize_hex(str(spec.get("hex", "")))
		var box := str(spec.get("box", ""))
		var dest := ""
		if not hex.is_empty():
			if not MapData.hex_at(game.map, hex).get("on_map", false):
				return Result.failure("crimea:continuation-data", "续玩兵力落点非法：%s" % ref)
			dest = "hex:" + hex
		elif not box.is_empty():
			if OdessaBox.novorossiysk_box() != box:
				return Result.failure("crimea:continuation-data", "续玩兵力盒非法：%s" % ref)
			dest = "box:" + box
		else:
			return Result.failure("crimea:continuation-data", "续玩兵力缺少落点：%s" % ref)
		if _continuation_ref_alive(next, ref):
			log.append({"ref": ref, "status": "already-in-play", "destination": dest})
			continue
		if _continuation_ref_dead(next, ref):
			log.append({"ref": ref, "status": "not-in-play", "destination": dest})
			continue
		var unit_id := _unit_id_by_name(game, ref)
		if unit_id.is_empty():
			return Result.failure("crimea:continuation-data", "续玩兵力缺少单位定义：%s" % ref)
		var profile := _unit_profile_by_id(game, unit_id)
		if profile.is_empty():
			return Result.failure("crimea:continuation-data", "续玩兵力缺少档案：%s" % ref)
		var destination := {"kind": "hex", "hex": hex} if not hex.is_empty() \
			else {"kind": "box", "box": box}
		var spawned := _spawn_arrival_ground(next, game, "soviet", {"ref": ref}, unit_id, ref,
			profile, destination, {})
		spawned["continuationForce"] = true
		placed_ground += 1
		log.append({"ref": ref, "status": "placed", "destination": dest})
	## 飞机：I.16/Yak.1/MiG.3/TB.3/Li.2/Po.2 各 1 架，Active 落任意苏军空军基地（容量内）。
	var aircraft_refs: Array = force.get("aircraft", []) if force.get("aircraft") is Array else []
	if not aircraft_refs.is_empty():
		var assigned := _continuation_air_assignments(next, action, aircraft_refs.size())
		if not assigned.ok:
			return assigned
		var aircraft: Dictionary = next.get("aircraft", {}) if next.get("aircraft") is Dictionary else {}
		for index in aircraft_refs.size():
			var ref := str(aircraft_refs[index])
			var unit_id := _unit_id_by_name(game, ref)
			if unit_id.is_empty() or _unit_profile_by_id(game, unit_id).is_empty():
				return Result.failure("crimea:continuation-data", "续玩飞机缺少定义：%s" % ref)
			var plane := _arrival_piece(next, "soviet", {"ref": ref}, unit_id, ref, {})
			var at_hex := str(assigned.value[index])
			plane["hex"] = at_hex
			plane["active"] = true
			plane["location"] = {"kind": "hex", "hex": at_hex}
			plane["continuationForce"] = true
			aircraft[str(plane.id)] = plane
			placed_aircraft += 1
			log.append({"ref": ref, "status": "placed", "destination": "airbase:" + at_hex})
		next["aircraft"] = aircraft
	## Wagon points：2 Wagon points 放 Taman Peninsula / Novorossiysk Box 任意处。
	var wagons_spec: Dictionary = force.get("wagons", {}) if force.get("wagons") is Dictionary else {}
	var wagon_ref := str(wagons_spec.get("ref", "Sov Wagon"))
	var wagon_count := maxi(0, int(wagons_spec.get("count", 0)))
	if wagon_count > 0:
		var wagon_box := str(action.get("wagonBox", "")).strip_edges().to_lower()
		var wagon_hex := MapData.normalize_hex(str(action.get("wagonHex", "")).strip_edges())
		if wagon_box != "" and wagon_hex != "":
			return Result.failure("crimea:continuation-wagon", "Wagon 落点只能二选一：塔曼半岛格或 Novorossiysk Box")
		if wagon_box in ["novorossiysk", "novorossiysk box", "novorossiysk_box"]:
			wagon_box = OdessaBox.novorossiysk_box()
		elif wagon_box != "":
			return Result.failure("crimea:continuation-wagon", "Wagon 只能放入 Novorossiysk Box 或塔曼半岛格")
		if wagon_hex.is_empty() and wagon_box.is_empty():
			wagon_hex = MapData.normalize_hex(str(wagons_spec.get("defaultHex", base_hex)))
		var wagon_dest := {}
		if not wagon_box.is_empty():
			wagon_dest = {"kind": "box", "box": wagon_box}
		else:
			if not _continuation_wagon_hex_ok(next, game, wagon_hex):
				return Result.failure("crimea:continuation-wagon", "Wagon 落点须为塔曼半岛苏控格（无敌军单位）或 Novorossiysk Box")
			wagon_dest = {"kind": "hex", "hex": wagon_hex}
		var wagon_id := _unit_id_by_name(game, wagon_ref)
		if wagon_id.is_empty() or _unit_profile_by_id(game, wagon_id).is_empty():
			return Result.failure("crimea:continuation-data", "续玩 Wagon 缺少定义：%s" % wagon_ref)
		for _index in wagon_count:
			var piece := _spawn_arrival_ground(next, game, "soviet", {"ref": wagon_ref}, wagon_id,
				wagon_ref, _unit_profile_by_id(game, wagon_id), wagon_dest, {})
			piece["continuationForce"] = true
			placed_wagons += 1
		log.append({"ref": wagon_ref, "status": "placed", "destination":
			"box:" + wagon_box if not wagon_box.is_empty() else "hex:" + wagon_hex,
			"count": wagon_count})
	## Reserve Marker +1（账本：投影补给箱计数 +1）；Amphibious Landing marker 入 Ready box。
	cont["reserveAdded"] = int(force.get("reserve_markers", 0)) > 0
	var added_reserve := int(force.get("reserve_markers", 0))
	if added_reserve > 0:
		var reserve_ledger: Dictionary = (next.get("reserveMarkers", _initial_reserve_markers(game)) as Dictionary).duplicate(true) \
			if next.get("reserveMarkers") is Dictionary else _initial_reserve_markers(game)
		reserve_ledger["soviet"] = int(reserve_ledger.get("soviet", 0)) + added_reserve
		next["reserveMarkers"] = reserve_ledger
	var amphib: Dictionary = force.get("amphibious_marker", {}) if force.get("amphibious_marker") is Dictionary else {}
	if not amphib.is_empty():
		var beachhead: Variant = next.get("beachhead", {})
		if not beachhead is Dictionary or (beachhead as Dictionary).is_empty() \
				or str((beachhead as Dictionary).get("status", "")) == "":
			next["beachhead"] = {"side": "soviet", "status": str(amphib.get("status", "ready")),
				"hex": "", "placedTurn": 0, "removedTurn": 0,
				"ref": str(amphib.get("ref", "Amphib Assault Planning"))}
	cont["forcePlaced"] = true
	cont["forcePlacedTurn"] = turn
	cont["placementLog"] = log
	cont["placedGroundCount"] = placed_ground
	cont["placedAircraftCount"] = placed_aircraft
	cont["placedWagons"] = placed_wagons
	next["continuation"] = cont
	_commit_state(state, next)
	return Result.success(state)
