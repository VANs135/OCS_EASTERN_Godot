extends RefCounted

const Session := preload("res://scripts/session/series_session.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Rng := preload("res://scripts/core/rng.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")
const Overrun := preload("res://scripts/rules/series/overrun.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const JansenFuel := preload("res://scripts/rules/series/jansen_fuel.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const CrimeaTables := preload("res://works/crimea/rules/reinforcement_tables.gd")
const CrimeaRebuild := preload("res://works/crimea/rules/rebuild.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const TfbMatch := preload("res://works/tfb/runtime/match.gd")


static func run(ctx: Dictionary) -> void:
	_turn(ctx.expect)
	_phase_origins(ctx.expect)
	_tfb(ctx.expect)
	_tfb03_vitebsk_flow(ctx.expect)
	_tfb_partisan_activities(ctx.expect)
	_tfb_partisan_rules_ext(ctx.expect)
	_tfb_rear_area_rules(ctx.expect)
	_tfb_allied_restrictions(ctx.expect)
	_tfb_hungarian_hq_supply(ctx.expect)
	_tfb_jansen(ctx.expect)
	_tfb_alert_return(ctx.expect)
	_tfb_air_army_markers(ctx.expect)
	_tfb_air_flak(ctx.expect)
	_tfb_reinforce_dg_hq(ctx.expect)
	_tfb_control(ctx.expect)
	_eastern_artillery_stats(ctx.expect)
	_crimea(ctx.expect)
	_crimea_03_special_rules(ctx.expect)
	_crimea_03_ferry(ctx.expect)
	_crimea_03_ferry_risk(ctx.expect)
	_crimea_breakdown(ctx.expect)
	_crimea_breakdown_window(ctx.expect)
	_crimea_transport_rail(ctx.expect)
	_crimea_control(ctx.expect)
	_turn_end_advance(ctx.expect)
	_crimea_04_tables(ctx.expect)
	_crimea_04_rebuild(ctx.expect)
	_crimea_off_map_payment(ctx.expect)
	_tfb_partisan_victory(ctx.expect)
	_smolensk(ctx.expect)
	_standard_actions(ctx.expect)


static func _turn(expect: Callable) -> void:
	var cursor := Phase.player_turn_start("soviet")
	cursor.phase = Phase.REACTION
	expect.call(not Turn.advance(cursor, "soviet").ok, "通规状态机 · 非阶段玩家负责反应")
	var reaction := Turn.advance(cursor, "axis")
	expect.call(reaction.ok and reaction.value.cursor.phase == Phase.COMBAT, "通规状态机 · 反应结束回到阶段玩家")
	cursor.phase = Phase.CLEANUP
	var handoff := Turn.advance(cursor, "soviet")
	expect.call(handoff.ok and handoff.value.kind == "handoff" and handoff.value.cursor.phasing == "axis"
		and handoff.value.cursor.phase == Phase.AIRCRAFT_REFIT, "通规状态机 · 双玩家回合交接")
	if not handoff.ok:
		return
	cursor = handoff.value.cursor
	cursor.phase = Phase.CLEANUP
	var end := Turn.advance(cursor, "axis")
	expect.call(end.ok and end.value.kind == "turn-end", "通规状态机 · 后手清理后返回回合结束")


static func _phase_origins(expect: Callable) -> void:
	var setup := {"kind": "setup", "setupSide": "axis", "setupConfirmed": [],
		"units": {"u": {"id": "u", "hex": "A", "side": "axis"}}}
	var first := Turn.confirm_setup(setup, "axis", false)
	var second := Turn.confirm_setup(first.value, "soviet", false) if first.ok else {}
	expect.call(second.get("ok", false) and second.value.kind == "playing"
		and second.value.phaseStartOrigins == {"u": "A"},
		"通规状态机 · 初设结束进入对局时记录阶段开始位置")
	var state := {"kind": "playing", "turn": 1,
		"units": {"u": {"id": "u", "hex": "A", "side": "axis"},
			"v": {"id": "v", "hex": "C", "side": "axis"}},
		"cursor": Phase.player_turn_start("axis"), "pending": {}}
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	Turn.snapshot_origins(state)
	state.units.u.hex = "B"
	state.units.v.hex = "B"
	var origins: Dictionary = state.phaseStartOrigins
	expect.call(origins.get("u", "") == "A" and origins.get("v", "") == "C"
		and Overrun.stack_start_refusal(origins, "u", "v") == "stack_start",
		"通规状态机 · 本阶段错开出发的堆叠合流后仍按阶段开始位置拒绝同堆突袭")
	var moved := StandardPhaseState.finish_phase(state, "axis")
	expect.call(moved.ok and state.phaseStartOrigins.get("u", "") == "B"
		and state.phaseStartOrigins.get("v", "") == "B",
		"通规状态机 · 阶段交接后按新阶段初始位置重拍快照")


static func _tfb(expect: Callable) -> void:
	var opened := Session.open("tfb", "05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · 会话进入游击队军团 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var start: Dictionary = session.view()
	expect.call(start.actor == "axis" and start.state.openingAlerts.is_empty()
		and start.state.openingAlertDraws.size() == 1
		and start.state.partisanDraws.size() == 6 and start.state.aircraft.size() == 3,
		"TFB · 轴心固定格预警自动抽取落位，且已导入六枚游击队与三架图上飞机")
	var pick: Dictionary = start.state.openingAlertDraws[0]
	expect.call(pick.hex == "C31.21" and start.state.units.has(pick.unitId)
		and start.state.alertCandidates.size() == 15,
		"TFB · 按专规印刷十六枚 PG/AG 池抽一枚落指定格并扣减池")
	var baseline_rng: Dictionary = start.state.rng
	var manual := _send(session, "draw-opening-alert")
	expect.call(not manual.ok and session.view().state.rng == baseline_rng,
		"TFB · 固定格预警不再由玩家手动抽取")
	expect.call(_send(session, "confirm-setup").ok and session.view().actor == "soviet", "TFB · 轴心交接给苏军")
	expect.call(session.view().state.rng == baseline_rng and session.view().state.openingAlertDraws.size() == 1,
		"TFB · 交接不重复掷骰或重复落位")
	expect.call(not _send(session, "confirm-setup").ok, "TFB · 未定游击队小径朝向不能确认")
	expect.call(not _send(session, "orient-partisan-track", {"hex": "C38.17", "target": "C48.18"}).ok,
		"TFB · 拒绝朝向非邻格")
	expect.call(_send(session, "orient-partisan-track", {"hex": "C38.17", "target": "C38.18"}).ok
		and _send(session, "orient-partisan-track", {"hex": "C39.18", "target": "C39.19"}).ok, "TFB · 记录两处小径朝向")
	expect.call(_send(session, "confirm-setup").ok and session.view().phase == Phase.AIRCRAFT_REFIT
		and session.view().actor == "soviet", "TFB · 苏军先手进入整备")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.REINFORCEMENT,
		"TFB · 走通规增援窗口")
	expect.call(_send(session, "complete-phase").ok, "TFB · 结算印刷剧本的补给和补员")
	var move: Dictionary = session.view()
	expect.call(move.phase == Phase.MOVEMENT and move.state.dumps.get("soviet:hex:C48.18", {}).get("tokens") == 8
		and move.state.replacements.soviet == {"pax": 1, "hex": "C48.18"} and move.state.rng == baseline_rng
		and move.state.weather == {"ground": "freeze", "flight": "none", "ice": true},
		"TFB · 冻结、禁飞、冰河，司令部收到 2 SP、1 Pax 且免掷表")
	expect.call(_send(session, "complete-phase").get("errorCode") == "stacking_limit",
		"TFB · 骑兵集结格超堆叠，须在阶段交接前疏解")
	var unfueled: Array = move.movementUnits.filter(
		func(piece: Dictionary) -> bool: return piece.ref == "Sov 6.Gd Cav 1813 SU Bn")
	expect.call(unfueled.size() == 1 and session.dispatch(
		{"kind": "plan-movement", "unitId": unfueled[0].id}).get("errorCode") == "move:fuel",
		"TFB · 履带突击炮确需供油，普通移动不能跳过")
	_move_printed(session, "Sov 6.Gd Cav 8 Gd Cav Div", "leg", "C30.16", expect)
	_move_printed(session, "Sov 6.Gd Cav 13 Gd Cav Div", "leg", "C49.17", expect)
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.SUPPLY,
		"TFB · 疏解后经通规进入补给")
	var summary: Dictionary = session.view().state.get("supplySummary", {})
	expect.call(not summary.is_empty() and not (summary.get("groups", []) as Array).is_empty()
		and not bool(summary.get("canClose", true)),
		"TFB · 补给阶段生成断补堆叠摘要且不能直接跳过")
	var initial_assess: Dictionary = summary.get("assess", {}) if summary.get("assess") is Dictionary else {}
	expect.call(int(initial_assess.get("inSupply", 0)) > 0 and int(initial_assess.get("outOfSupply", 0)) >= 3,
		"TFB · 方面军指挥半径使正规部队在补给中，敌后游击队断补")
	_tfb_supply_payment_bridge(expect, session.view().state)
	var paid := false
	var guard := 0
	while not bool((session.view().state.get("supplySummary", {}) as Dictionary).get("canClose", false)) \
			and guard < 120:
		guard += 1
		summary = session.view().state.get("supplySummary", {})
		var pending: Dictionary = summary.get("pending", {}) if summary.get("pending") is Dictionary else {}
		if not pending.is_empty():
			var losses := {}
			var need := int(pending.get("losses", 0))
			for raw_row: Variant in pending.get("units", []):
				if need <= 0:
					break
				var piece: Dictionary = raw_row
				var take: int = mini(need, int(piece.get("steps", 0)))
				if take > 0:
					losses[str(piece.get("id", ""))] = take
					need -= take
			if not _send(session, "supply-assign", {"losses": losses}).ok:
				break
			continue
		var groups: Array = summary.get("groups", []) if summary.get("groups") is Array else []
		if groups.is_empty():
			break
		var group: Dictionary = groups[0]
		var payments: Array = group.get("payments", []) if group.get("payments") is Array else []
		var source := str((payments[0] as Dictionary).get("id", "")) if not payments.is_empty() else ""
		if not _send(session, "supply-choose", {"hex": str(group.get("hex", "")), "source": source}).ok:
			break
		if not source.is_empty():
			paid = true
	var decisions: Dictionary = session.view().state.get("supplyPhase", {}).get("supplyDecisions", {})
	expect.call(not paid and decisions.values().has("cut"),
		"TFB · 断补游击队按断补骰结算并分配步损")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.REACTION
		and session.view().actor == "axis", "TFB · 处理完断补堆叠后补给结束进入反应")
	var reaction_actor := str(session.view().actor)
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.COMBAT
		and session.view().actor == Phase.other_side(reaction_actor),
		"TFB · 反应阶段结束进入战斗，阶段玩家接手")
	var combat_actor := str(session.view().actor)
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.EXPLOITATION
		and session.view().actor == combat_actor, "TFB · 战斗阶段结束进入进击")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.CLEANUP,
		"TFB · 进击阶段结束进入清理")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.AIRCRAFT_REFIT,
		"TFB · 清理阶段结束交接下一玩家回合")
	expect.call(session.view().actor == "axis"
		and _send(session, "complete-phase").ok and session.view().phase == Phase.REINFORCEMENT,
		"TFB · 轴心整备结束进入增援")
	var axis_reinforce: Dictionary = session.view()
	var axis_hqs: Array = axis_reinforce.state.get("axisReinforcementHqs", [])
	var axis_hq := str(axis_hqs[0]) if not axis_hqs.is_empty() else ""
	expect.call(axis_hq == "C38.20", "TFB · 轴心增援合法 HQ 为补给中的 20 军司令部")
	var l2_reinforce: Dictionary = session.l2_view()
	var replacement_module: Dictionary = l2_reinforce.get("modules", {}).get("replacement", {})
	var replacement_window: Dictionary = replacement_module.get("window", {})
	var reinforce_options: Array = replacement_window.get("options", [])
	expect.call(reinforce_options.size() == 3,
		"TFB · 共享 L2 补员窗给出 1 SP / 2 SP / 抽 Alert 三个动作")
	expect.call(_send(session, "complete-phase").get("errorCode") == "tfb:reinforcements-open",
		"TFB · 未放置 2 SP 与抽取 Alert 前不能结束轴心增援")
	expect.call(not _send(session, "tfb-reinforce-sp", {"hex": axis_hq, "sp": 3}).ok,
		"TFB · 拒绝超过每回合配额的 3 SP")
	var alert_send := _send(session, "tfb-reinforce-alert", {"hex": axis_hq})
	var after_alert: Dictionary = session.view().state
	var alert_draw: Dictionary = (after_alert.get("alertDraws", []) as Array)[0] \
		if not (after_alert.get("alertDraws", []) as Array).is_empty() else {}
	var expected_pool := "pg_ag" if int(alert_draw.get("die", 0)) in [1, 2] \
		else ("flak" if int(alert_draw.get("die", 0)) == 3 else "infantry")
	expect.call(alert_send.ok and after_alert.alertDraws.size() == 1
		and str(alert_draw.get("pool", "")) == expected_pool
		and after_alert.units.has(str(alert_draw.get("unitId", "")))
		and int(after_alert.axisReinforcement.alerts) == 1,
		"TFB · 轴心 Alert 按 1D6 对应池抽取并落到 HQ 格")
	expect.call(not _send(session, "tfb-reinforce-alert", {"hex": axis_hq}).ok,
		"TFB · 每回合只能抽取一次 Alert 单位")
	var sp_send := _send(session, "tfb-reinforce-sp", {"hex": axis_hq, "sp": 2})
	var after_sp: Dictionary = session.view().state
	expect.call(sp_send.ok and int(after_sp.dumps.get("axis:hex:C38.20", {}).get("tokens", 0)) == 8
		and int(after_sp.axisReinforcement.sp) == 2,
		"TFB · 轴心 2 SP 放入补给中的 HQ 格（8T）")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.MOVEMENT
		and session.view().actor == "axis", "TFB · 轴心增援结算后进入轴心移动阶段")


## 13.1a：DG 不影响 HQ 特殊功能，处于 DG 的轴心 HQ 仍可作为增援落点。
static func _tfb_reinforce_dg_hq(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/tfb/runtime/match.gd")
	var opened: Dictionary = adapter.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · DG HQ 增援落点场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var hq_id := ""
	for raw_id: Variant in state.units:
		if str((state.units[raw_id] as Dictionary).get("ref", "")) == "Ge HQ 20 Corps":
			hq_id = str(raw_id)
			break
	expect.call(hq_id != "", "TFB · 可找到 20 军司令部")
	if hq_id == "":
		return
	state.units[hq_id]["disorganized"] = true
	var hqs: Array = adapter._legal_reinforcement_hqs(state, "axis", game)
	expect.call(hqs.has("C38.20"), "TFB · DG 的 HQ 仍在追溯补给中并可接收增援")


## §14.2f/§14.4f：防空击毁减损任务机后保留防空损失；唯一任务机被击毁则任务中止，不再因编成失效把防空回滚。
static func _eastern_artillery_stats(expect: Callable) -> void:
	var tfb: GDScript = preload("res://works/tfb/runtime/match.gd")
	var tfb_opened: Dictionary = tfb.open("05-partisan-army", 1977)
	expect.call(tfb_opened.ok, "东线炮兵统计 · TFB 场景可装配")
	if tfb_opened.ok:
		var tfb_game: Dictionary = tfb_opened.value
		var tfb_state: Dictionary = tfb_game.record.state
		var tfb_ctx: Dictionary = tfb._standard_context(tfb_state, "axis", tfb_game)
		var stats_cb: Callable = tfb_ctx.get("unitStats")
		var found: Dictionary = {}
		for raw_unit: Variant in (tfb_ctx.state.units as Dictionary).values():
			if raw_unit is Dictionary:
				var stats: Dictionary = stats_cb.call(raw_unit)
				if float(stats.get("barrage", 0.0)) > 0.0:
					found = stats
					break
		expect.call(float(found.get("barrage", 0.0)) > 0.0 and int(found.get("range", 0)) > 0
			and found.has("canBarrage") and found.has("canAttack") and found.has("printedRe")
			and found.has("remainingSteps") and found.has("barrageFactor"),
			"TFB runtime 炮击 unitStats 含轰炸值、射程与模式资格")
		tfb_state["kind"] = "playing"
		tfb_state["cursor"] = Phase.player_turn_start("axis")
		tfb_state.cursor["phase"] = Phase.MOVEMENT
		tfb_state.cursor["phasing"] = "axis"
		if not (tfb_state.get("weather", null) is Dictionary):
			tfb_state["weather"] = {}
		var tfb_options: Dictionary = tfb.standard_options(tfb_state, "axis", tfb_game)
		expect.call(tfb_options.has("flips") and tfb_options.has("reserveReleases")
			and tfb_options.has("combats") and tfb_options.has("overruns")
			and tfb_options.has("barrages"), "TFB 共享阶段选项向 UI 输出战斗/突袭/炮击/翻面/预备候选")
	var crimea: GDScript = preload("res://works/crimea/runtime/match.gd")
	var crimea_opened: Dictionary = crimea.open("03-eviction-notice", 1977)
	expect.call(crimea_opened.ok, "东线炮兵统计 · 克里米亚场景可装配")
	if crimea_opened.ok:
		var crimea_game: Dictionary = crimea_opened.value
		var crimea_state: Dictionary = crimea_game.record.state
		var crimea_ctx: Dictionary = crimea._standard_context(crimea_state, "axis", crimea_game)
		var crimea_cb: Callable = crimea_ctx.get("unitStats")
		var crimea_found: Dictionary = {}
		for raw_unit: Variant in (crimea_ctx.state.units as Dictionary).values():
			if raw_unit is Dictionary:
				var stats: Dictionary = crimea_cb.call(raw_unit)
				if float(stats.get("barrage", 0.0)) > 0.0:
					crimea_found = stats
					break
		expect.call(float(crimea_found.get("barrage", 0.0)) > 0.0 and int(crimea_found.get("range", 0)) > 0
			and crimea_found.has("canBarrage") and crimea_found.has("canAttack"),
			"克里米亚 runtime 炮击 unitStats 含轰炸值、射程与模式资格")


static func _tfb_air_flak(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/tfb/runtime/match.gd")
	var opened: Dictionary = adapter.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · 防空击毁飞机复现场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("axis")
	state["cursor"]["phase"] = Phase.MOVEMENT
	state["cursor"]["phasing"] = "axis"
	if not (state.get("weather", null) is Dictionary):
		state["weather"] = {}
	state.weather["flight"] = "normal"
	var board: Dictionary = adapter._board(game)
	var axis_id := ""
	var sov_id := ""
	var target := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "axis" and unit.get("combat", false) \
				and str(unit.get("hex", "")) != "":
			axis_id = str(raw_id)
			break
	if axis_id != "":
		for raw_neighbor: Variant in board.neighbors.get(str(state.units[axis_id].hex), []):
			if board.inPlay.call(str(raw_neighbor)):
				target = str(raw_neighbor)
				break
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "soviet" and unit.get("combat", false):
			sov_id = str(raw_id)
			break
	expect.call(target != "" and sov_id != "", "TFB · 防空复现场景可找到相邻目标格与苏军守军")
	if target == "" or sov_id == "":
		return
	var defender: Dictionary = state.units[sov_id]
	defender["hex"] = target
	if defender.has("location"):
		defender["location"] = {"kind": "hex", "hex": target}
	var bf := ""
	for raw_id: Variant in state.aircraft:
		var plane: Dictionary = state.aircraft[raw_id]
		if str(raw_id).ends_with(":air:2") or str(plane.get("ref", "")).contains("Bf.109"):
			bf = str(raw_id)
			break
	expect.call(bf != "", "TFB · 防空复现场景存在缩减 Bf.109G")
	if bf == "":
		return
	state.aircraft[bf]["active"] = true
	state.aircraft[bf]["reduced"] = true
	state.aircraft[bf]["stepsLost"] = 1
	if not (state.get("dumps", null) is Dictionary):
		state["dumps"] = {}
	state.dumps["air_flak_probe"] = {"side": "axis", "location": "hex",
		"hex": str(state.aircraft[bf].get("hex", "")), "tokens": 8}
	state["rng"] = Rng.create_rng_state(33)
	var options: Dictionary = adapter.standard_options(state, "axis", game)
	var pick: Dictionary = {}
	for raw_mission: Variant in options.get("airMissions", []):
		if raw_mission is Dictionary and str((raw_mission as Dictionary).get("kind", "")) == "barrage" \
				and (raw_mission as Dictionary).get("aircraftIds", []) == [bf]:
			pick = raw_mission
			break
	expect.call(not pick.is_empty(), "TFB · 缩减 Bf.109G 可单独规划轰炸任务")
	if pick.is_empty():
		return
	var result: Dictionary = adapter.apply(state, "axis",
		{"type": "air-mission", "kind": "barrage", "aircraftIds": [bf], "target": str(pick.target)}, game)
	expect.call(result.ok, "TFB · 防空击毁唯一任务机后任务中止而非动作失败 %s" % result.get("errorMessage", ""))
	expect.call(result.ok and not state.aircraft.has(bf),
		"TFB · 防空击毁的任务机从 aircraft 移除")
	var in_pile := false
	for raw_row: Variant in state.get("deadPile", []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("id", "")) == bf:
			in_pile = true
	expect.call(in_pile, "TFB · 防空击毁的任务机进入 deadPile")
	var flak_report: Dictionary = state.get("airFlak", {}).get("axis", {}) \
		if state.get("airFlak", {}) is Dictionary else {}
	expect.call(bool(flak_report.get("hit", false)) and str(flak_report.get("lossAircraftId", "")) == bf,
		"TFB · 防空命中与损失机记录保留")
	expect.call(int(state.rng.get("drawCount", 0)) >= 3, "TFB · 防空掷骰结果落盘")
	expect.call((state.get("airMissions", {}) as Dictionary).get("axis", {}).is_empty(),
		"TFB · 全机被击毁时不登记已执行任务")


static func _tfb_supply_payment_bridge(expect: Callable, live_state: Dictionary) -> void:
	var Tfb := preload("res://works/tfb/runtime/match.gd")
	var SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")
	var opened: Dictionary = Tfb.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · 补给桥接测试可独立装配剧本数据")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = live_state.duplicate(true)
	## 通规 §13.1a：DG 不阻断 HQ 投送，测试断补堆时把两个集团军 HQ 移出地图而非置 DG。
	for raw_unit: Variant in state.units.values():
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) == "soviet" and str(unit.get("ref", "")) in [
				"Sov HQ 65th Army", "Sov HQ 70th Army"]:
			unit["hex"] = ""
			if unit.get("location") is Dictionary:
				unit["location"] = {"kind": "off-map"}
	var options: Dictionary = Tfb._supply_options(state, "soviet", game)
	SupplyPhase._refresh(state, "soviet", options)
	var summary: Dictionary = state.get("supplySummary", {})
	var groups: Array = summary.get("groups", []) if summary.get("groups") is Array else []
	var chosen: Dictionary = {}
	for raw_group: Variant in groups:
		var group: Dictionary = raw_group
		var payments: Array = group.get("payments", []) if group.get("payments") is Array else []
		if not payments.is_empty():
			chosen = group
			break
	expect.call(not chosen.is_empty(), "TFB · 断补堆可由圈内补给堆付款")
	if chosen.is_empty():
		return
	var payment: Dictionary = (chosen.payments as Array)[0]
	var dump_id := str(payment.get("id", ""))
	var before := int((state.get("dumps", {}) as Dictionary).get(dump_id, {}).get("tokens", 0))
	var result: Dictionary = Tfb.apply(state, "soviet",
		{"type": "supply-choose", "hex": str(chosen.get("hex", "")), "source": dump_id}, game)
	expect.call(result.ok, "TFB · 补给付款命令经桥接落盘 %s" % result.get("errorMessage", ""))
	var after := int((state.get("dumps", {}) as Dictionary).get(dump_id, {}).get("tokens", 0))
	var decisions: Dictionary = state.get("supplyPhase", {}).get("supplyDecisions", {})
	expect.call(result.ok and after < before and str(decisions.get(str(chosen.get("hex", "")), "")) == "fed",
		"TFB · 圈内补给堆按累计等价物扣 T 并记为已供养")
	expect.call(not state.dumps[dump_id].has("id"), "TFB · 补给桥接不向原补给堆写入临时 id")


static func _tfb_hungarian_hq_supply(expect: Callable) -> void:
	var Tfb := preload("res://works/tfb/runtime/match.gd")
	var SupplyActions := preload("res://scripts/rules/series/actions/supply_actions.gd")
	var opened: Dictionary = Tfb.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · 匈牙利 HQ 补给限制可独立装配场景数据")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = {
		"weather": {"ground": "freeze", "flight": "none", "ice": true},
		"units": {}, "dumps": {"d1": {"side": "axis", "hex": "C37.23", "tokens": 4}},
		"phase": "Supply",
	}
	var options: Dictionary = Tfb._supply_options(state, "axis", game)
	var normalize: Callable = options.normalizeUnit
	var hq: Dictionary = normalize.call("hq", {"side": "axis", "hex": "C37.22", "ref": "Hun HQ Ost Korps"})
	hq["combat"] = false
	var hu: Dictionary = normalize.call("hu", {"side": "axis", "hex": "C36.20", "ref": "Hun 11 Inf Div"})
	hu["combat"] = true
	var ge: Dictionary = normalize.call("ge", {"side": "axis", "hex": "C36.20", "ref": "Ge 3-3-3 拆分单位"})
	ge["combat"] = true
	state.units = {"hq": hq, "hu": hu, "ge": ge}
	var network: Variant = options.networkFor.call("axis")
	expect.call(not (network.trace("C36.20", "wheel", hu) as Array).is_empty()
		and (network.trace("C36.20", "wheel", ge) as Array).is_empty()
		and network.has_trace("C36.20", "wheel", hu)
		and not network.has_trace("C36.20", "wheel", ge),
		"TFB §2.3e/§2.5b · 匈牙利 HQ 只给匈牙利单位提供补给追溯，德军单位不能借其补给")
	expect.call(network.in_throw_range("hq", "C36.20", hu)
		and not network.in_throw_range("hq", "C36.20", ge),
		"TFB §2.5b · 投送范围同样按 HQ 可补给国籍过滤")
	var hu_pay: Array = options.paymentSources.call(hu, 1)
	var ge_pay: Array = options.paymentSources.call(ge, 1)
	expect.call(hu_pay.any(func(item: Dictionary) -> bool: return str(item.get("id", "")) == "d1")
		and not ge_pay.any(func(item: Dictionary) -> bool: return str(item.get("id", "")) == "d1"),
		"TFB §2.3e · 补给堆经匈牙利 HQ 付款时同样按国籍过滤")
	var ctx: Dictionary = {
		"state": state, "actor": "axis", "errorNamespace": "tfb",
		"definitions": options.definitions,
		"networkFor": options.networkFor, "paymentSources": options.paymentSources,
		"alwaysInTrace": options.alwaysInTrace, "unitStats": options.unitStats,
		"normalizeUnit": options.normalizeUnit,
	}
	var rows: Array = SupplyActions.groups(ctx)
	var mixed: Dictionary = {}
	for raw_row: Variant in rows:
		if raw_row is Dictionary and str((raw_row as Dictionary).get("hex", "")) == "C36.20":
			mixed = raw_row
	expect.call((mixed.get("unitIds", []) as Array) == ["ge"],
		"通规补给分组 · 混合堆中受匈牙利 HQ 追溯的匈牙利单位不列入待处理，德军单位单独成组")
	state["supplyDecisions"] = {"C36.20": "cut"}
	var closed: Dictionary = SupplyActions.plan_close(ctx)
	var upserts: Dictionary = closed.get("value", {}).get("patch", {}).get("unitUpserts", {})
	expect.call(closed.get("ok", false) and upserts.has("ge") and upserts.has("hu")
		and bool(upserts["hu"].get("outOfSupply", true)) == false
		and bool(upserts["ge"].get("outOfSupply", false)) == true,
		"通规补给收尾 · 按单位国籍判定断补，匈牙利单位不断补而德军单位断补")
	state.erase("supplyDecisions")
	state.units.erase("ge")
	rows = SupplyActions.groups(ctx)
	var still_pending := false
	for raw_row: Variant in rows:
		if raw_row is Dictionary and str((raw_row as Dictionary).get("hex", "")) == "C36.20" \
				and (raw_row as Dictionary).has("unitIds"):
			still_pending = true
	expect.call(not still_pending, "通规补给分组 · 纯匈牙利单位经匈牙利 HQ 追溯后不再生成待处理组")
	# 通规燃料付款路径也要带单位身份过滤：德军不能借匈牙利 HQ 与补给站付 fuel-unit。
	var FuelActions := preload("res://scripts/rules/series/actions/fuel_actions.gd")
	var std_ctx: Dictionary = Tfb._standard_context(state, "axis", game)
	var ge_fuel_sources: Array = FuelActions.payment_sources(std_ctx, ge, 1, "fuel")
	var hu_fuel_sources: Array = FuelActions.payment_sources(std_ctx, hu, 1, "fuel")
	expect.call(not ge_fuel_sources.any(func(item: Variant) -> bool:
		return item is Dictionary and str((item as Dictionary).get("id", "")) == "d1")
		and hu_fuel_sources.any(func(item: Variant) -> bool:
		return item is Dictionary and str((item as Dictionary).get("id", "")) == "d1"),
		"通规燃料付款 · 德军不能经匈牙利 HQ 从补给站付油，匈牙利单位可以")


static func _crimea(expect: Callable) -> void:
	var opened := Session.open("crimea", "03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚 · 会话进入逐客通知 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var start: Dictionary = session.view()
	expect.call(start.actor == "soviet" and start.state.pendingPlacements.size() == 21,
		"克里米亚 · 苏军先布设，双方 21 架飞机待选址")
	var stale: Dictionary = session.dispatch({"kind": "command", "revision": 0.5,
		"action": {"type": "place-opening-supply", "sp": 1, "hex": "F1.01"}})
	expect.call(stale.get("errorCode") == "stale_revision", "通规状态机 · 拒绝非整数命令修订")
	expect.call(not _send(session, "confirm-setup").ok, "克里米亚 · 未完成初设不能交接")
	for side: String in ["soviet", "axis"]:
		var state: Dictionary = session.view().state
		var bases: Array = state.openingAirbases.keys().filter(
			func(hex: String) -> bool: return state.openingAirbases[hex].side == side)
		var enemy_base: Array = state.openingAirbases.keys().filter(
			func(hex: String) -> bool: return state.openingAirbases[hex].side != side)
		expect.call(not bases.is_empty() and not enemy_base.is_empty(), "克里米亚 · 解析双方印刷空军基地")
		if bases.is_empty() or enemy_base.is_empty():
			return
		var own: Array = state.pendingPlacements.values().filter(func(piece: Dictionary) -> bool: return piece.side == side)
		if not own.is_empty():
			var rejected := _send(session, "base-opening-aircraft", {"unitId": own[0].id, "hex": enemy_base[0]})
			expect.call(rejected.get("errorCode") == "setup:airbase", "克里米亚 · 飞机不可布设在敌空军基地")
		var base_index := 0
		var capacity := 0
		for piece: Dictionary in own:
			if capacity == 0:
				if base_index >= bases.size():
					expect.call(false, "克里米亚 · 印刷空军基地容量不足")
					return
				capacity = Airbase.active_stack_limit(int(state.openingAirbases[bases[base_index]].level))
				base_index += 1
			var placed := _send(session, "base-opening-aircraft", {"unitId": piece.id, "hex": "F" + bases[base_index - 1]})
			expect.call(placed.ok, "克里米亚 · 飞机按印刷格号落位 %s" % placed.get("errorMessage", ""))
			capacity -= 1
		var amount := 7 if side == "axis" else 4
		expect.call(not _send(session, "place-opening-supply", {"hex": bases[0], "sp": amount + 1}).ok,
			"克里米亚 · 初设 SP 不可超出预算")
		expect.call(_send(session, "place-opening-supply", {"hex": bases[0], "sp": amount}).ok,
			"克里米亚 · 落位剧本规定的初设补给")
		expect.call(_send(session, "confirm-setup").ok, "克里米亚 · 布设完成后能确认")
	var first: Dictionary = session.view()
	expect.call(first.phase == "opening-first" and first.actor == "axis" and first.state.pendingPlacements.is_empty()
		and first.state.aircraft.size() == 21, "克里米亚 · 布设后由轴心决定先后且 21 架均已落位")
	expect.call(_send(session, "choose-opening-first", {"choice": "first"}).ok and session.view().actor == "axis",
		"克里米亚 · 轴心可选择本方先手")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.REINFORCEMENT,
		"克里米亚 · 开局整备后进入增援")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.MOVEMENT
		and session.view().state.get("movementFreeFuel", false), "克里米亚 · 核对无到达后打开轴心特殊供油移动窗口")
	_move_printed(session, "Ge 249 AG Bn", "track", "F27.11", expect)
	_move_printed(session, "Ge 197 AG Bn", "track", "F33.16", expect)
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.SUPPLY
		and not session.view().state.has("movementFreeFuel"),
		"克里米亚 · 轴心机动单位免供油移动，随后接入补给阶段")
	var summary: Dictionary = session.view().state.get("supplySummary", {})
	expect.call(not summary.is_empty() and int((summary.get("assess", {}) as Dictionary).get("inSupply", 0)) > 0
		and bool(summary.get("canClose", false)),
		"克里米亚 · 补给阶段由通规网络评估轴心部队并允许结算")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.REACTION
		and session.view().actor == "soviet", "克里米亚 · 结束补给进入反应")
	var reaction_actor := str(session.view().actor)
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.COMBAT
		and session.view().actor == Phase.other_side(reaction_actor),
		"克里米亚 · 反应阶段结束进入战斗，阶段玩家接手")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.EXPLOITATION,
		"克里米亚 · 战斗阶段结束进入进击")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.CLEANUP,
		"克里米亚 · 进击阶段结束进入清理")
	expect.call(_send(session, "complete-phase").ok and session.view().phase == Phase.AIRCRAFT_REFIT,
		"克里米亚 · 清理阶段结束交接下一玩家回合")


static func _tfb_control(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/tfb/runtime/match.gd")
	var opened: Dictionary = adapter.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB 控制权 · 05 场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var detrainable: Array = adapter._detrainable_hexes(state, game)
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	expect.call(detrainable.size() == 10 and control.size() == detrainable.size(),
		"TFB 控制权 · 05 开局全部 10 个可卸车节点均有归属")
	var missing: Array = []
	for raw_hex: Variant in detrainable:
		if str(control.get(str(raw_hex), "")) not in ["axis", "soviet"]:
			missing.append(raw_hex)
	expect.call(missing.is_empty() and str(control.get("C31.21", "")) == "axis"
		and str(control.get("C41.17", "")) == "axis"
		and str(control.get("C37.18", "")) == "axis"
		and str(control.get("C48.18", "")) == "soviet",
		"TFB 控制权 · 初始归属按初设前沿推导并按 runtime 显式控制补齐 C37.18")
	var axis_net: RefCounted = adapter._supply_network(state, "axis", game)
	var soviet_net: RefCounted = adapter._supply_network(state, "soviet", game)
	expect.call((axis_net.get("_controlled") as Dictionary).has("C31.21")
		and (axis_net.get("_controlled") as Dictionary).has("C41.17")
		and not (axis_net.get("_controlled") as Dictionary).has("C48.18")
		and (soviet_net.get("_controlled") as Dictionary).has("C48.18")
		and not (soviet_net.get("_controlled") as Dictionary).has("C41.17"),
		"TFB 控制权 · 补给网络只认本方控制的可卸车节点")
	var hq_id := ""
	var hq_hex := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "axis" \
				and adapter._hq_throw_range(adapter._unit_profile(game, unit), str(unit.get("mode", "combat"))) > 0:
			hq_id = str(raw_id)
			hq_hex = str(unit.get("hex", ""))
			break
	expect.call(hq_id != "", "TFB 补给 · 可取轴心 HQ")
	if hq_id != "":
		state.units[hq_id]["disorganized"] = true
		var dg_net: RefCounted = adapter._supply_network(state, "axis", game)
		var dg_kept: bool = (dg_net.get("_headquarters") as Array).any(
			func(row: Variant) -> bool: return row is Dictionary and str(row.get("id", "")) == hq_id)
		var legal: Array = adapter._legal_reinforcement_hqs(state, "axis", game)
		expect.call(dg_kept and legal.has(hq_hex),
			"TFB 补给 · DG 不影响 HQ 投送与增援落点（§13.1a）")
		state.units[hq_id]["disorganized"] = false
	var mover := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "soviet" and bool(unit.get("attackCapable", false)):
			mover = str(raw_id)
			break
	expect.call(mover != "", "TFB 控制权 · 可取苏方地面战斗单位")
	if mover == "":
		return
	state["kind"] = "playing"
	state["turn"] = 1
	state["spent"] = {}
	state.cursor = Phase.player_turn_start("soviet")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	state.units[mover]["hex"] = "C37.19"
	state.units[mover]["mode"] = "move"
	var moved: Dictionary = adapter.apply(state, "soviet",
		{"type": "move-ground", "unitId": mover, "target": "C37.18"}, game)
	expect.call(moved.ok and str(state.units[mover].hex) == "C37.18"
		and str(state.control.get("C37.18", "")) == "soviet",
		"TFB 控制权 · 地面战斗单位进入可卸车格即换控制")
	var axis_after: RefCounted = adapter._supply_network(state, "axis", game)
	var soviet_after: RefCounted = adapter._supply_network(state, "soviet", game)
	expect.call((soviet_after.get("_controlled") as Dictionary).has("C37.18")
		and not (axis_after.get("_controlled") as Dictionary).has("C37.18"),
		"TFB 控制权 · 换手后旧控制方补给网络不再使用该卸车节点")


static func _crimea_control(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚控制权 · 03 场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	var detrainable: Array = adapter._detrainable_hexes(game.map)
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var tracked: Array = adapter._tracked_control_hexes(game, state)
	var tracked_ok := control.keys().all(func(hex: Variant) -> bool: return tracked.has(str(hex)))
	expect.call(detrainable.size() == 68 and control.size() >= 68 and tracked_ok,
		"克里米亚控制权 · 03 开局全部 68 个可卸车节点均有归属（记账格另含港口与空军基地）")
	var missing: Array = []
	for raw_hex: Variant in detrainable:
		if str(control.get(str(raw_hex), "")) not in ["axis", "soviet"]:
			missing.append(raw_hex)
	expect.call(missing.is_empty() and str(control.get("33.10", "")) == "axis"
		and str(control.get("45.10", "")) == "soviet",
		"克里米亚控制权 · 初始归属按剧本初设单位最近距离推导且无缺格")
	var axis_net: RefCounted = adapter._supply_network(state, "axis", game)
	var soviet_net: RefCounted = adapter._supply_network(state, "soviet", game)
	expect.call((axis_net.get("_controlled") as Dictionary).has("33.10")
		and not (axis_net.get("_controlled") as Dictionary).has("45.10")
		and (soviet_net.get("_controlled") as Dictionary).has("45.10")
		and not (soviet_net.get("_controlled") as Dictionary).has("33.10"),
		"克里米亚控制权 · 补给网络只认本方控制的可卸车节点")
	var crimea_hq := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "axis" \
				and adapter._hq_throw_range(adapter._unit_profile(game, unit), str(unit.get("mode", "combat"))) > 0:
			crimea_hq = str(raw_id)
			break
	expect.call(crimea_hq != "", "克里米亚补给 · 可取轴心 HQ")
	if crimea_hq != "":
		state.units[crimea_hq]["disorganized"] = true
		var dg_net: RefCounted = adapter._supply_network(state, "axis", game)
		var dg_kept: bool = (dg_net.get("_headquarters") as Array).any(
			func(row: Variant) -> bool: return row is Dictionary and str(row.get("id", "")) == crimea_hq)
		expect.call(dg_kept, "克里米亚补给 · DG 不影响 HQ 投送（§13.1a）")
		state.units[crimea_hq]["disorganized"] = false
	var picks: Array = []
	for raw_unit: Variant in state.units.values():
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) == "axis" and bool(unit.get("attackCapable", false)):
			picks.append(str(unit.id))
			if picks.size() == 2:
				break
	expect.call(picks.size() == 2, "克里米亚控制权 · 可取两个轴心地面战斗单位")
	if picks.size() < 2:
		return
	state["kind"] = "playing"
	state["turn"] = 1
	state["spent"] = {}
	state.cursor = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	var mover: String = picks[1]
	state.units[mover]["hex"] = "44.10"
	state.units[mover]["mode"] = "move"
	var moved: Dictionary = adapter.apply(state, "axis",
		{"type": "move-ground", "unitId": mover, "target": "F45.10"}, game)
	expect.call(moved.ok and str(state.units[mover].hex) == "45.10"
		and str(state.control.get("45.10", "")) == "axis",
		"克里米亚控制权 · 地面战斗单位进入可卸车城市格即换控制")
	var axis_after: RefCounted = adapter._supply_network(state, "axis", game)
	var soviet_after: RefCounted = adapter._supply_network(state, "soviet", game)
	expect.call((axis_after.get("_controlled") as Dictionary).has("45.10")
		and not (soviet_after.get("_controlled") as Dictionary).has("45.10"),
		"克里米亚控制权 · 换手后旧控制方补给网络不再使用该卸车节点")
	var ferry_unit: String = picks[0]
	state.units[ferry_unit]["hex"] = "48.08"
	state.units[ferry_unit]["mode"] = "move"
	var ferried: Dictionary = adapter.apply(state, "axis",
		{"type": "ferry-move", "unitId": ferry_unit, "to": "F44.09"}, game)
	expect.call(ferried.ok and str(state.units[ferry_unit].hex) == "44.09"
		and str(state.control.get("44.09", "")) == "axis",
		"克里米亚控制权 · 渡轮进入敌控可卸车城市格同样换控制")
	var soviet_after_ferry: RefCounted = adapter._supply_network(state, "soviet", game)
	expect.call(not (soviet_after_ferry.get("_controlled") as Dictionary).has("44.09"),
		"克里米亚控制权 · 渡运换手后苏方补给网络排除该卸车节点")


static func _tfb_alert_return(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/tfb/runtime/match.gd")
	var opened: Dictionary = adapter.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB · Alert 回池场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("axis")
	state["cursor"]["phase"] = Phase.REINFORCEMENT
	var draws: Array = state.get("openingAlertDraws", [])
	expect.call(draws.size() == 1, "TFB · 初设固定格 Alert 已抽取一枚")
	if draws.is_empty():
		return
	var unit_id := str((draws[0] as Dictionary).get("unitId", ""))
	expect.call(state.units.has(unit_id), "TFB · 初设 Alert 单位在盘")
	if not state.units.has(unit_id):
		return
	var unit: Dictionary = state.units[unit_id]
	var ref := str(unit.get("ref", ""))
	var pool_name := ""
	var pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
	for raw_pool: Variant in pools.keys():
		var counts: Variant = pools[raw_pool]
		if counts is Dictionary and (counts as Dictionary).has(ref):
			pool_name = str(raw_pool)
			break
	expect.call(pool_name != "", "TFB · 可定位该 Alert 单位所属算子池")
	if pool_name == "":
		return
	var before := int((pools[pool_name] as Dictionary)[ref])
	if not state.get("deadPile") is Array:
		state["deadPile"] = []
	(state.deadPile as Array).append(unit.duplicate(true))
	state.units.erase(unit_id)
	var hqs: Array = state.get("axisReinforcementHqs", [])
	var hq := str(hqs[0]) if not hqs.is_empty() else ""
	expect.call(hq != "", "TFB · 轴心增援存在合法 HQ 落点")
	if hq == "":
		return
	var first: Dictionary = adapter.apply(state, "axis", {"type": "tfb-reinforce-sp", "hex": hq, "sp": 1}, game)
	expect.call(first.ok and int(state.alertPools[pool_name][ref]) == before + 1
		and int(state.get("alertReturned", 0)) == 1,
		"TFB · 2.4c 被消灭的 Alert 单位回到原算子池")
	var second: Dictionary = adapter.apply(state, "axis", {"type": "tfb-reinforce-sp", "hex": hq, "sp": 1}, game)
	expect.call(second.ok and int(state.alertPools[pool_name][ref]) == before + 1
		and int(state.get("alertReturned", 0)) == 1,
		"TFB · 同一条死亡记录不会重复回池")


## 克里米亚 03：场景外基地免费整备、海岸炮击支援一次性 DRM 与排除范围、铁路端点推进、早期苏军飞行限制。
static func _crimea_03_special_rules(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚03专规 · 场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	expect.call(str((state.get("railhead", {}) as Dictionary).get("hex", "")) == "33.10",
		"克里米亚03专规 · 铁路端点初设于 F33.10")
	var ctx: Dictionary = adapter._standard_context(state, "axis", game)
	var free_cb: Callable = ctx.get("airRefitFree")
	expect.call(free_cb.call("F18.08") and not free_cb.call("F33.08"),
		"克里米亚03专规 · 仅场景边界外的空军基地免费整备")
	expect.call(not adapter._coastal_drm_hex(game, "36.11") and not adapter._coastal_drm_hex(game, "38.12")
		and adapter._coastal_drm_hex(game, "45.10") and adapter._coastal_drm_hex(game, "44.09"),
		"克里米亚03专规 · 海岸格判定排除 Kerch 半岛北岸且保留刻赤/南岸")
	var blocked: Variant = adapter._combat_modifier(state, "axis", game,
		{"hex": "36.11", "options": {"useCoastalDrm": true},
		"defenders": [{"side": "soviet", "hex": "36.11"}]})
	expect.call(blocked is Dictionary and blocked.has("error") and str(blocked.error.code) == "crimea:coastal-drm",
		"克里米亚03专规 · 北岸战斗不得声明海岸炮击支援")
	var no_defender: Variant = adapter._combat_modifier(state, "axis", game,
		{"hex": "45.10", "options": {"useCoastalDrm": true},
		"defenders": [{"side": "axis", "hex": "45.10"}]})
	expect.call(no_defender is Dictionary and no_defender.has("error")
		and str(no_defender.error.code) == "crimea:coastal-drm",
		"克里米亚03专规 · 海岸炮击支援须用于敌方守方")
	var defenders := [{"side": "soviet", "hex": "45.10"}]
	var allowed: Variant = adapter._combat_modifier(state, "axis", game,
		{"hex": "45.10", "options": {"useCoastalDrm": true}, "defenders": defenders})
	expect.call(allowed is Dictionary and int(allowed.get("drm", 0)) == 2
		and bool(allowed.stateSets.get("axisCoastalDrmUsed", false)),
		"克里米亚03专规 · 第 1 回合海岸炮击支援 +2 DRM 并记录一次性消耗")
	state["axisCoastalDrmUsed"] = true
	var reused: Variant = adapter._combat_modifier(state, "axis", game,
		{"hex": "45.10", "options": {"useCoastalDrm": true}, "defenders": defenders})
	expect.call(reused is Dictionary and reused.has("error"), "克里米亚03专规 · 海岸炮击支援每局仅一次")
	state["axisCoastalDrmUsed"] = false
	state["turn"] = 2
	var later: Variant = adapter._combat_modifier(state, "axis", game,
		{"hex": "45.10", "options": {"useCoastalDrm": true}, "defenders": defenders})
	expect.call(later is Dictionary and int(later.get("drm", 0)) == 1, "克里米亚03专规 · 第 2 回合起海岸炮击支援 +1 DRM")
	state["turn"] = 1
	var units: Dictionary = ctx.state.units
	var soviet_plane := ""
	for raw_id: Variant in state.aircraft:
		if str((state.aircraft[raw_id] as Dictionary).get("side", "")) == "soviet":
			soviet_plane = str(raw_id)
			break
	if soviet_plane != "":
		var refusal: Variant = adapter._air_mission_refusal(state, ctx.state, game,
			{"side": "soviet", "phase": Phase.COMBAT, "kind": "barrage", "aircraftIds": [soviet_plane], "target": "45.10"})
		expect.call(refusal is Dictionary and str((refusal as Dictionary).get("code", "")) == "crimea:early-soviet-flight",
			"克里米亚03专规 · 早期苏军空军不得在战斗阶段出任务")
	state.cursor.phase = Phase.MOVEMENT
	## 初设下苏军前沿紧贴 F33.10，先清空苏军战斗单位以模拟轴心推进条件满足。
	for raw_id: Variant in state.units.keys():
		if str((state.units[raw_id] as Dictionary).get("side", "")) == "soviet":
			state.units.erase(raw_id)
	var advanced: Dictionary = adapter._advance_railhead(state, "axis", game)
	expect.call(advanced.ok and str(state.railhead.hex) != "33.10", "克里米亚03专规 · 铁路端点每回合可向刻赤推进一步")
	expect.call(not adapter._advance_railhead(state, "axis", game).ok, "克里米亚03专规 · 铁路端点每回合仅推进一次")
	expect.call(not units.is_empty(), "克里米亚03专规 · 初设单位已装入状态")


static func _crimea_03_ferry(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚渡轮 · 03 场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["turn"] = 1
	state["spent"] = {}
	state.cursor = Phase.player_turn_start("soviet")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	var template := {}
	for raw: Variant in state.units.values():
		if str((raw as Dictionary).get("side", "")) == "soviet":
			template = (raw as Dictionary).duplicate(true)
			break
	expect.call(not template.is_empty(), "克里米亚渡轮 · 可取苏军单位模板")
	if template.is_empty():
		return
	for index: int in [1, 2, 3, 4]:
		var piece: Dictionary = template.duplicate(true)
		piece["id"] = "ferry_test_%d" % index
		piece["hex"] = "48.08" if index != 4 else "47.10"
		piece["mode"] = "move" if index != 4 else "combat"
		piece["side"] = "soviet"
		state.units[piece.id] = piece
	var draws_before := int(state.rng.drawCount)
	var first: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_1", "to": "F45.10"}, game)
	expect.call(first.ok and str(state.units["ferry_test_1"].hex) == "45.10"
		and bool(state.spent.get("ferry_test_1", false))
		and bool((state.get("groundActivity", {}).get("spent", {}) as Dictionary).has("ferry_test_1"))
		and int(((state.kerchLedger.routes.get("45.10", {}) as Dictionary)).get("units", 0)) == 1
		and int(first.value.get("riskRoll", -1)) == 0 and int(state.rng.drawCount) == draws_before,
		"克里米亚渡轮 · 塔曼至刻赤渡运落地、停移动并记航线名额（无 EZOC 不掷骰）")
	var stuck_plan: Dictionary = adapter.plan_movement(state, "soviet", "ferry_test_1", game)
	expect.call(not stuck_plan.ok and str(stuck_plan.get("errorCode", "")) == "move:unit",
		"克里米亚渡轮 · 渡运后共享 plan_movement 拒绝再次普通移动")
	var stuck_move: Dictionary = adapter.apply(state, "soviet",
		{"type": "move-ground", "unitId": "ferry_test_1", "target": "F45.09"}, game)
	expect.call(not stuck_move.ok and str(stuck_move.get("errorCode", "")) == "move:unit",
		"克里米亚渡轮 · 渡运后普通移动命令同样拒绝")
	var second: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_2", "to": "F44.09"}, game)
	expect.call(second.ok and str(state.units["ferry_test_2"].hex) == "44.09",
		"克里米亚渡轮 · 塔曼至卡梅什布伦为另一条航线")
	var third: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_1", "to": "F44.09"}, game)
	expect.call(not third.ok, "克里米亚渡轮 · 已渡运单位本回合不可再动")
	var combat_mode: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_4", "to": "F45.10"}, game)
	expect.call(not combat_mode.ok, "克里米亚渡轮 · 战斗模式或非端点单位不可渡运")
	state.spent.erase("ferry_test_1")
	state.units["ferry_test_1"]["hex"] = "45.10"
	var reverse: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_1", "to": "F48.08"}, game)
	expect.call(reverse.ok and str(state.units["ferry_test_1"].hex) == "48.08",
		"克里米亚渡轮 · 可从刻赤返回塔曼并记同一航线名额")
	expect.call(int(((state.kerchLedger.routes.get("45.10", {}) as Dictionary)).get("units", 0)) == 2,
		"克里米亚渡轮 · 同一航线往返共用每回合 2 个单位名额")
	state.spent.erase("ferry_test_2")
	state.units["ferry_test_2"]["hex"] = "44.09"
	state.units["ferry_test_1"]["hex"] = "48.08"
	var blocked: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_2", "to": "F48.08"}, game)
	expect.call(blocked.ok, "克里米亚渡轮 · 卡梅什布伦航线仍有空余名额")
	state.spent.erase("ferry_test_2")
	state.units["ferry_test_2"]["hex"] = "44.09"
	state.kerchLedger.routes["44.09"]["units"] = 2
	var capped: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_test_2", "to": "F48.08"}, game)
	expect.call(not capped.ok and str(capped.get("errorCode", "")) == "crimea:kerch-unit-cap",
		"克里米亚渡轮 · 单航线每回合超过 2 个单位被拒绝")


static func _crimea_03_ferry_risk(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚渡轮风险 · 03 场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state["turn"] = 1
	state["spent"] = {}
	state.cursor = Phase.player_turn_start("soviet")
	state.cursor.phase = Phase.MOVEMENT
	StandardPhaseState.sync_cursor(state)
	var soviet_template := {}
	var axis_template := {}
	for raw: Variant in state.units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if unit.get("combat") != true or unit.get("attackCapable") != true:
			continue
		if str(unit.get("side", "")) == "soviet" and soviet_template.is_empty():
			soviet_template = unit
		elif str(unit.get("side", "")) == "axis" and axis_template.is_empty():
			axis_template = unit
	expect.call(not soviet_template.is_empty() and not axis_template.is_empty(),
		"克里米亚渡轮风险 · 可取得双方可攻击战斗单位模板")
	if soviet_template.is_empty() or axis_template.is_empty():
		return
	var enemy: Dictionary = axis_template.duplicate(true)
	enemy["id"] = "ferry_route_enemy"
	enemy["hex"] = "45.09"
	enemy["side"] = "axis"
	enemy["mode"] = "combat"
	enemy["moveMode"] = false
	enemy["reserve"] = false
	enemy["strat"] = false
	enemy["disorganized"] = false
	enemy["outOfSupply"] = false
	enemy["combat"] = true
	enemy["attackCapable"] = true
	state.units["ferry_route_enemy"] = enemy
	for spec: Array in [["ferry_guard_4409", "44.09"], ["ferry_guard_4510", "45.10"]]:
		var guard: Dictionary = soviet_template.duplicate(true)
		guard["id"] = str(spec[0])
		guard["hex"] = str(spec[1])
		guard["side"] = "soviet"
		guard["mode"] = "combat"
		guard["moveMode"] = false
		guard["reserve"] = false
		guard["disorganized"] = false
		guard["outOfSupply"] = false
		state.units[str(spec[0])] = guard
	for spec: Array in [["ferry_risk_a", 2.0], ["ferry_risk_b", 1.0], ["ferry_risk_c", 1.0]]:
		var carrier: Dictionary = soviet_template.duplicate(true)
		carrier["id"] = str(spec[0])
		carrier["hex"] = "48.08"
		carrier["side"] = "soviet"
		carrier["mode"] = "move"
		carrier["moveMode"] = true
		carrier["reserve"] = false
		carrier["disorganized"] = false
		carrier["outOfSupply"] = false
		carrier["reduced"] = false
		carrier["stepsLost"] = 0
		carrier["printedRe"] = float(spec[1])
		state.units[str(spec[0])] = carrier
	var high_seed := 0
	var low_seed := 0
	for candidate: int in range(1, 200):
		var probe: Dictionary = Rng.roll_die(Rng.create_rng_state(candidate))
		if not probe.ok:
			continue
		var face := int(probe.value.value)
		if high_seed == 0 and face >= 4:
			high_seed = candidate
		if low_seed == 0 and face <= 3:
			low_seed = candidate
		if high_seed != 0 and low_seed != 0:
			break
	expect.call(high_seed != 0 and low_seed != 0, "克里米亚渡轮风险 · 找到高低骰种子")
	if high_seed == 0 or low_seed == 0:
		return
	state.rng = Rng.create_rng_state(high_seed)
	var draws_before := int(state.rng.drawCount)
	var moved_a: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_risk_a", "to": "F44.09"}, game)
	var carried_a: Dictionary = state.units.get("ferry_risk_a", {})
	expect.call(moved_a.ok and str(carried_a.get("hex", "")) == "44.09"
		and int(carried_a.get("stepsLost", 0)) == 1 and int(carried_a.get("steps", -1)) == 1
		and int(state.rng.drawCount) == draws_before + 1,
		"克里米亚渡轮风险 · 航线位于 EZOC 时高骰造成 1 步损失并消耗 1 次掷骰")
	var stuck_after_loss: Dictionary = adapter.plan_movement(state, "soviet", "ferry_risk_a", game)
	expect.call(not stuck_after_loss.ok and str(stuck_after_loss.get("errorCode", "")) == "move:unit",
		"克里米亚渡轮风险 · 受损失后仍保留渡后停移限制")
	state.rng = Rng.create_rng_state(low_seed)
	draws_before = int(state.rng.drawCount)
	var moved_b: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_risk_b", "to": "F44.09"}, game)
	var carried_b: Dictionary = state.units.get("ferry_risk_b", {})
	expect.call(moved_b.ok and str(carried_b.get("hex", "")) == "44.09"
		and int(carried_b.get("stepsLost", 0)) == 0
		and int(state.rng.drawCount) == draws_before + 1,
		"克里米亚渡轮风险 · 低骰无步损但仍消耗 1 次掷骰")
	state.rng = Rng.create_rng_state(high_seed)
	var dead_before: int = (state.get("deadPile", []) as Array).size()
	var moved_c: Dictionary = adapter.apply(state, "soviet",
		{"type": "ferry-move", "unitId": "ferry_risk_c", "to": "F45.10"}, game)
	var dead_after: Array = state.get("deadPile", []) if state.get("deadPile") is Array else []
	var last_dead: Dictionary = dead_after[dead_after.size() - 1] if not dead_after.is_empty() else {}
	expect.call(moved_c.ok and not state.units.has("ferry_risk_c")
		and dead_after.size() == dead_before + 1
		and str(last_dead.get("id", "")) == "ferry_risk_c"
		and bool(last_dead.get("destroyedByEnemy", false))
		and int(((state.kerchLedger.routes.get("45.10", {}) as Dictionary)).get("units", 0)) == 1,
		"克里米亚渡轮风险 · 一步单位受损失后入 deadPile 并保留航线名额记账")


static func _crimea_breakdown(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚 · 03 拆分池场景可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state.cursor = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	var pools: Dictionary = state.get("breakdownPool", {})
	expect.call(int((pools.get("axis", {}) as Dictionary).get("crm_0385", 0)) == 6
		and int((pools.get("axis", {}) as Dictionary).get("crm_0407", 0)) == 2
		and int((pools.get("axis", {}) as Dictionary).get("crm_0397", 0)) == 2
		and int((pools.get("soviet", {}) as Dictionary).get("crm_0183", 0)) == 2
		and int((pools.get("soviet", {}) as Dictionary).get("crm_0184", 0)) == 4,
		"克里米亚 · 03 初设拆分池按剧本数量落盘")
	var parent_id := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) != "axis":
			continue
		if str(adapter._unit_profile(game, unit).get("name", "")) == "Ge 46 Inf Div":
			parent_id = str(raw_id)
			break
	expect.call(parent_id != "", "克里米亚 · 03 可找到德军普通步兵师")
	if parent_id == "":
		return
	var parent: Dictionary = state.units[parent_id]
	var parent_tpl: Dictionary = adapter._breakdown_template_for(state, game, parent, 4)
	expect.call(str(parent_tpl.get("definitionId", "")) == "crm_0385"
		and str(parent_tpl.get("breakdownFamily", "")) == "Ge:regular",
		"克里米亚 · 德军普通师取德军普通拆分模板")
	var jager_tpl: Dictionary = adapter._breakdown_template_for(state, game,
		{"side": "axis", "definitionId": "crm_0254"}, 4)
	expect.call(str(jager_tpl.get("definitionId", "")) == "crm_0407"
		and str(jager_tpl.get("breakdownFamily", "")) == "Ge:jager",
		"克里米亚 · 1.9f 猎兵师只能取猎兵拆分模板")
	var rum_tpl: Dictionary = adapter._breakdown_template_for(state, game,
		{"side": "axis", "definitionId": "crm_0367"}, 2)
	expect.call(str(rum_tpl.get("definitionId", "")) == "crm_0397"
		and str(rum_tpl.get("breakdownFamily", "")) == "Rum:regular",
		"克里米亚 · 1.9f 罗军师取罗军拆分模板")
	var mtn_tpl: Dictionary = adapter._breakdown_template_for(state, game,
		{"side": "soviet", "definitionId": "crm_0049"}, 3)
	expect.call(str(mtn_tpl.get("definitionId", "")) == "crm_0183",
		"克里米亚 · 1.9f 普通山地师取普通同 AR 拆分模板")
	expect.call(adapter._breakdown_family(adapter._unit_profile_by_id(game, "crm_0171")) == "Sov:guards",
		"克里米亚 · 1.9f 识别苏近卫算子族")
	var guard_tpl: Dictionary = adapter._breakdown_template_for(state, game,
		{"side": "soviet", "definitionId": "crm_0171"}, 3)
	expect.call(guard_tpl.is_empty(),
		"克里米亚 · 1.9f 苏近卫拆分算子不与普通拆分池互换")
	var options: Dictionary = adapter.standard_options(state, "axis", game)
	var create_action := {}
	for raw_row: Variant in options.get("breakdowns", []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")).contains("Ge 46 Inf Div"):
			create_action = ((raw_row as Dictionary).get("action", {}) as Dictionary).duplicate()
			break
	expect.call(str(create_action.get("type", "")) == "breakdown-create",
		"克里米亚 · 移动阶段共享菜单列出开始移动拆分")
	if create_action.is_empty():
		return
	var parent_steps_before := int((adapter._standard_context(state, "axis", game).state.units[parent_id] as Dictionary).get("steps", 0))
	var created: Dictionary = adapter.apply(state, "axis", create_action, game)
	expect.call(created.ok
		and int((state.get("breakdownPool", {}).get("axis", {}) as Dictionary).get("crm_0385", 0)) == 5
		and int(state.units[parent_id].get("steps", 0)) == parent_steps_before - 1
		and int(state.units[parent_id].get("stepsLost", 0)) == 1,
		"克里米亚 · 20.0 拆分扣 1 步并扣减普通拆分池")
	var child_id := ""
	for raw_id: Variant in state.units:
		if str(raw_id).begins_with("breakdown:axis:"):
			child_id = str(raw_id)
			break
	expect.call(child_id != "" and bool(state.units[child_id].get("breakdown", false))
		and str(state.units[child_id].get("definitionId", "")) == "crm_0385"
		and int(state.units[child_id].get("steps", 0)) == 1,
		"克里米亚 · 20.0f 拆分单位落为 1 步独立算子")
	if child_id == "":
		return
	var options2: Dictionary = adapter.standard_options(state, "axis", game)
	var absorb_action := {}
	for raw_row: Variant in options2.get("breakdowns", []):
		if raw_row is Dictionary and str(((raw_row as Dictionary).get("action", {}) as Dictionary).get("type", "")) == "breakdown-absorb":
			absorb_action = ((raw_row as Dictionary).get("action", {}) as Dictionary).duplicate()
			break
	expect.call(absorb_action.is_empty(), "克里米亚 · 20.0d 阶段中途不列吸收行")
	var early: Dictionary = adapter.apply(state, "axis", {"type": "breakdown-absorb", "parentId": parent_id,
		"breakdownId": child_id, "timing": "segmentEnd"}, game)
	expect.call(not early.ok and str(early.get("errorCode", "")) == "action:breakdown-timing",
		"克里米亚 · 20.0d 阶段中途直接吸收被拒绝")
	var blocked: Dictionary = adapter.apply(state, "axis", {"type": "complete-phase"}, game)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "crimea:breakdown-absorb",
		"克里米亚 · 20.0d 未吸收同格拆分单位前不能结束阶段")
	var options3: Dictionary = adapter.standard_options(state, "axis", game)
	for raw_row: Variant in options3.get("breakdowns", []):
		if raw_row is Dictionary and str(((raw_row as Dictionary).get("action", {}) as Dictionary).get("type", "")) == "breakdown-absorb":
			absorb_action = ((raw_row as Dictionary).get("action", {}) as Dictionary).duplicate()
			break
	expect.call(not absorb_action.is_empty(), "克里米亚 · 20.0d 收口被拒后才打开阶段末吸收窗口并列出吸收行")
	if absorb_action.is_empty():
		return
	var absorbed: Dictionary = adapter.apply(state, "axis", absorb_action, game)
	expect.call(absorbed.ok
		and int((state.get("breakdownPool", {}).get("axis", {}) as Dictionary).get("crm_0385", 0)) == 6
		and int(state.units[parent_id].get("steps", 0)) == parent_steps_before
		and int(state.units[parent_id].get("stepsLost", 0)) == 0
		and not state.units.has(child_id),
		"克里米亚 · 20.0d 吸收拆分单位恢复军力并归还池")
	var finished: Dictionary = adapter.apply(state, "axis", {"type": "complete-phase"}, game)
	expect.call(finished.ok and not state.has("breakdownWindow"),
		"克里米亚 · 吸收完成后阶段可正常收口并关闭吸收窗口")


static func _crimea_breakdown_window(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚 · 03 场景可装配以核对战后拆分窗口")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state.cursor = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.COMBAT
	StandardPhaseState.sync_cursor(state)
	var parent_id := ""
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("side", "")) == "axis" \
				and str(adapter._unit_profile(game, unit).get("name", "")) == "Ge 46 Inf Div":
			parent_id = str(raw_id)
			break
	expect.call(parent_id != "", "克里米亚 · 03 战斗阶段可找到德军普通步兵师")
	if parent_id == "":
		return
	state["breakdownWindow"] = {"timing": "advanceAfterCombat", "side": "axis",
		"eligible": [parent_id], "phase": Phase.COMBAT}
	var in_combat: Dictionary = adapter.standard_options(state, "axis", game)
	var listed := false
	for raw_row: Variant in in_combat.get("breakdowns", []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")).contains("战后推进拆分") \
				and str((raw_row as Dictionary).get("label", "")).contains("Ge 46 Inf Div"):
			listed = true
			break
	expect.call(listed, "克里米亚 · 20.0a 战斗阶段战后推进窗口列出拆分")
	var finished: Dictionary = adapter.apply(state, "axis", {"type": "complete-phase"}, game)
	expect.call(finished.ok and str(state.cursor.phase) == Phase.EXPLOITATION
		and not state.has("breakdownWindow"),
		"克里米亚 · 进入进击阶段时清除战后拆分窗口")
	var in_exploitation: Dictionary = adapter.standard_options(state, "axis", game)
	var stale := false
	for raw_row: Variant in in_exploitation.get("breakdowns", []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")).contains("战后推进拆分"):
			stale = true
			break
	expect.call(not stale, "克里米亚 · 进击阶段不再残留上一阶段战后推进拆分")
	var late: Dictionary = adapter.apply(state, "axis", {"type": "breakdown-create", "unitId": parent_id,
		"timing": "advanceAfterCombat"}, game)
	expect.call(not late.ok and str(late.get("errorCode", "")) == "action:breakdown-window",
		"克里米亚 · 进击阶段直接提交旧战后推进拆分被拒绝")


static func _tfb_air_army_markers(expect: Callable) -> void:
	var opening: GDScript = preload("res://works/tfb/runtime/opening.gd")
	var opened: Dictionary = opening.create("01-red-army-resurgent", 1977)
	expect.call(opened.ok, "TFB · 01 初设可装配以核对空军 HQ 标记")
	if not opened.ok:
		return
	var state: Dictionary = opened.value.record.state
	var markers: Dictionary = state.get("markers", {}) if state.get("markers") is Dictionary else {}
	var pending: Array = state.get("pendingMarkerPlacements", []) if state.get("pendingMarkerPlacements") is Array else []
	expect.call(markers.size() == 3
		and str((markers.get("01-red-army-resurgent:air-army-hq:18th", {}) as Dictionary).get("hex", "")) == "B34.3"
		and str((markers.get("01-red-army-resurgent:air-army-hq:16th", {}) as Dictionary).get("hex", "")) == "D19.9"
		and str((markers.get("01-red-army-resurgent:air-army-hq:1st", {}) as Dictionary).get("hex", "")) == "D29.16",
		"TFB · 01 印刷格的三枚空军集团军 HQ 标记自动落盘")
	expect.call(pending.size() == 1
		and str((pending[0] as Dictionary).get("army", "")) == "3rd"
		and str((pending[0] as Dictionary).get("placement", "")).contains("任选"),
		"TFB · 01 第 3 空军集团军 HQ 仅写任选，留给玩家摆放")


static func _crimea_transport_rail(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/crimea/runtime/match.gd")
	var opened: Dictionary = adapter.open("03-eviction-notice", 1977)
	expect.call(opened.ok, "克里米亚 · 03 可装配以核对运输点与轨距")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state
	state["kind"] = "playing"
	state.cursor = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	var wagons: Array = []
	var transport_count := 0
	for raw_id: Variant in state.units:
		var unit: Dictionary = state.units[raw_id]
		if str(unit.get("kind", "")) == "transport":
			transport_count += 1
		if str(unit.get("kind", "")) == "transport" and str(unit.get("transportKind", "")) == "wagon":
			wagons.append(str(raw_id))
	expect.call(transport_count == 3, "克里米亚 · 03 初设三枚运输点算子全部识别为通规 transport")
	expect.call(wagons.size() == 2, "克里米亚 · 03 初设两枚 Axis Wagon 识别为 1 点运输点")
	var options: Dictionary = adapter.standard_options(state, "axis", game)
	var merged_option := ""
	for raw_row: Variant in options.get("transports", []):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("action", "")) == "transport-merge" \
				and str((raw_row as Dictionary).get("unitId", "")) == str(wagons[0] if not wagons.is_empty() else ""):
			merged_option = str((raw_row as Dictionary).get("unitId", ""))
			break
	expect.call(merged_option != "", "克里米亚 · 通规移动菜单列出同格运输点合并")
	if not wagons.is_empty() and merged_option != "":
		var before_count: int = int(state.units.size())
		var merged: Dictionary = adapter.apply(state, "axis",
			{"type": "transport-merge", "unitId": str(wagons[0])}, game)
		expect.call(merged.ok and state.units.size() == before_count - 1
			and int(state.units[wagons[0]].get("transportPoints", 0)) == 2,
			"克里米亚 · 两枚 1 点 Wagon 合并为 2 点")
		var split: Dictionary = adapter.apply(state, "axis",
			{"type": "transport-split", "unitId": str(wagons[0])}, game)
		var new_id := ""
		for raw_id: Variant in state.units:
			if str(raw_id) != str(wagons[0]) and str(raw_id) != str(wagons[1]) \
					and str((state.units[raw_id] as Dictionary).get("transportKind", "")) == "wagon":
				new_id = str(raw_id)
				break
		expect.call(split.ok and new_id != "" and state.units.size() == before_count
			and int(state.units[wagons[0]].get("transportPoints", 0)) == 1
			and int(state.units[new_id].get("transportPoints", 0)) == 1
			and str(state.units[new_id].get("transportKind", "")) == "wagon",
			"克里米亚 · 2 点 Wagon 拆出 1 点新算子（共享回退无需作品回调）")
	var defs: Dictionary = adapter._standard_definitions(game)
	var rr: Dictionary = defs.get("crm_0357", {}) if defs.get("crm_0357") is Dictionary else {}
	expect.call((rr.get("abilities", []) as Array).has("rail_repair"),
		"克里米亚 · 铁路修理单位档案映射 13.3f rail_repair 能力")
	expect.call(adapter._initial_rail_gauge("30.10", "31.10") == "standard"
		and adapter._initial_rail_gauge("34.10", "35.10") == "broad",
		"克里米亚 · 03 专规 F34.09 以西标准轨、以东苏军宽轨")
	var ctx: Dictionary = adapter._standard_context(state, "axis", game)
	expect.call((ctx.get("railGaugeBySide", {}) as Dictionary).get("axis", "") == "standard"
		and (ctx.get("railGaugeBySide", {}) as Dictionary).get("soviet", "") == "broad",
		"克里米亚 · 通规换轨上下文注入双方轨距")
	# 端到端：轴方铁路修理单位进入苏方宽轨格，经 move-ground 自动写回换轨边与阶段账。
	for raw_id: Variant in state.units.keys():
		if str((state.units[raw_id] as Dictionary).get("side", "")) == "soviet":
			state.units.erase(raw_id)
	state["movementFreeFuel"] = true
	state.units["test:rr"] = {"id": "test:rr", "side": "axis", "unitId": "crm_0357",
		"definitionId": "crm_0357", "ref": "Ge Krim RR Rgt", "hex": "40.11", "mode": "combat",
		"kind": "ground", "mobility": "wheel", "allowance": 999.0, "combat": true,
		"attackCapable": true, "reduced": false, "printedRe": 1.0, "stepsLost": 0, "steps": 1}
	var rail_move: Dictionary = adapter.apply(state, "axis",
		{"type": "move-ground", "unitId": "test:rr", "target": "41.11"}, game)
	var converted: Dictionary = state.get("convertedRailEdges", {}) if state.get("convertedRailEdges") is Dictionary else {}
	expect.call(rail_move.ok and str(state.units["test:rr"].get("hex", "")) == "41.11"
		and converted.has("40.11|41.11") and converted.has("41.11|42.11")
		and int((state.get("railConvertedThisPhase", {}) as Dictionary).get("axis", 0)) == 1,
		"克里米亚 · move-ground 进入苏轨自动换轨并写回阶段账")


static func _turn_end_advance(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var CrimeaMatch := preload("res://works/crimea/runtime/match.gd")
	var tfb := TfbMatch.open("05-partisan-army", 1977)
	expect.call(tfb.ok, "回合收尾 · TFB 可装配")
	if tfb.ok:
		var game: Dictionary = tfb.value
		var state: Dictionary = game.record.state
		state["turn"] = 2
		var advanced: Dictionary = TfbMatch._on_turn_end(state, game)
		expect.call(advanced.ok and state.date == "1944-02-22" and state.weather.ground == "freeze"
			and state.weather.flight == "none" and state.weather.ice == true,
			"回合收尾 · TFB 05 第 2 回合按固定天气表推进到 2 月 22 日")
		state["kind"] = "playing"
		state["turn"] = 3
		state["date"] = "1944-02-26"
		state["cursor"] = Phase.player_turn_start("soviet")
		state["cursor"]["phasing"] = "axis"
		state["cursor"]["phase"] = Phase.CLEANUP
		var ended: Dictionary = TfbMatch.apply(state, "axis", {"type": "complete-phase"}, game)
		expect.call(ended.ok and state.turn == 3 and bool(state.get("ended", false))
			and str(state.get("outcome", "")) == "axis"
			and float((state.get("victory", {}) as Dictionary).get("axisVP", -1.0)) == 1.0
			and float((state.get("victory", {}) as Dictionary).get("sovietVP", -1.0)) == 0.0,
			"回合收尾 · TFB 05 第 3 回合结束标记剧本终了、不越过回合上限并按目标计分")
		var rejected: Dictionary = TfbMatch.apply(state, "soviet", {"type": "complete-phase"}, game)
		expect.call(not rejected.ok and rejected.get("errorCode") == "tfb:finished"
			and TfbMatch.standard_options(state, "soviet", game).is_empty(),
			"回合收尾 · TFB 05 终了后拒绝后续命令且不再给动作")
	var crimea := CrimeaMatch.open("03-eviction-notice", 1977)
	expect.call(crimea.ok, "回合收尾 · 克里米亚可装配")
	if crimea.ok:
		var game: Dictionary = crimea.value
		var state: Dictionary = game.record.state
		var draws := int(state.rng.drawCount)
		state["kind"] = "playing"
		state["turn"] = 2
		var advanced: Dictionary = CrimeaMatch._on_turn_end(state, game)
		expect.call(advanced.ok and state.date == "1942-05-12" and bool(state.weather.rolled)
			and state.ice.turn == 2 and int(state.ice.streak) == 0 and int(state.rng.drawCount) >= draws + 2,
			"回合收尾 · 克里米亚 03 第 2 回合掷地面/飞行各 1D6 并推进日期与冰情")
		expect.call(advanced.ok and str(state.get("kind", "")) == "opening-first"
			and str(state.get("firstChooser", "")) in ["axis", "soviet"],
			"回合收尾 · 克里米亚 03 新回合先按 §2.3 打开先手选择窗口")
		state["kind"] = "playing"
		state["firstChooser"] = ""
		var base: Dictionary = state.duplicate(true)
		CrimeaMatch._settle_terminal(base, game)
		expect.call(str(base.get("outcome", "")) == "soviet",
			"终局 · 克里米亚 03 半岛仍有能追溯补给的苏军时判苏军胜")
		var cleared: Dictionary = state.duplicate(true)
		for raw_id: Variant in cleared.units:
			var unit: Dictionary = cleared.units[raw_id]
			if str(unit.get("side", "")) != "soviet":
				continue
			var hex := str(unit.get("hex", ""))
			var col := int(hex.get_slice(".", 0).replace("F", "")) if not hex.is_empty() else 0
			var row := int(hex.get_slice(".", 1)) if not hex.is_empty() else 0
			if col > 34 and row <= 15:
				unit["hex"] = "F28.10"
		CrimeaMatch._settle_terminal(cleared, game)
		expect.call(str(cleared.get("outcome", "")) == "axis"
			and str((cleared.get("victory", {}) as Dictionary).get("level", "")) == "decisive",
			"终局 · 克里米亚 03 半岛清空苏军判轴心决定性胜利")
		var kerch_only: Dictionary = state.duplicate(true)
		var kept := false
		for raw_id: Variant in kerch_only.units:
			var unit: Dictionary = kerch_only.units[raw_id]
			if str(unit.get("side", "")) != "soviet":
				continue
			var hex := str(unit.get("hex", ""))
			var col := int(hex.get_slice(".", 0).replace("F", "")) if not hex.is_empty() else 0
			var row := int(hex.get_slice(".", 1)) if not hex.is_empty() else 0
			if col > 34 and row <= 15:
				if kept:
					unit["hex"] = "F28.10"
				else:
					unit["hex"] = "F45.10"
					kept = true
		CrimeaMatch._settle_terminal(kerch_only, game)
		expect.call(str(kerch_only.get("outcome", "")) == "axis"
			and str((kerch_only.get("victory", {}) as Dictionary).get("level", "")) == "substantial",
			"终局 · 克里米亚 03 仅余 F45.10 内苏军判轴心重大胜利")
		state["turn"] = 4
		state["cursor"] = Phase.player_turn_start("axis")
		state["cursor"]["phasing"] = "soviet"
		state["cursor"]["phase"] = Phase.CLEANUP
		var finished: Dictionary = CrimeaMatch.apply(state, "soviet", {"type": "complete-phase"}, game)
		expect.call(finished.ok and state.turn == 4 and str(state.get("outcome", "")) != ""
			and state.has("victory"), "终局 · 克里米亚 03 第 4 回合收尾触发终局判定并保留回合号")
		var locked: Dictionary = CrimeaMatch.apply(state, "axis", {"type": "complete-phase"}, game)
		expect.call(not locked.ok and locked.get("errorCode") == "crimea:finished"
			and CrimeaMatch.standard_options(state, "axis", game).is_empty(),
			"终局 · 克里米亚 03 终局后拒绝后续命令且不再给动作")
	var sturgeon := CrimeaMatch.open("04-sturgeon-catch", 1977)
	expect.call(sturgeon.ok and sturgeon.value.record.state.setupSide == "axis"
		and str(sturgeon.value.record.state.get("firstChooser", "")) == ""
		and not Turn.actor(sturgeon.value.record.state).is_empty(),
		"克里米亚 04 可装配：固定苏军先手、轴心先布设，进入设局阶段")
	if sturgeon.ok:
		var sgame: Dictionary = sturgeon.value
		var base04: Dictionary = sgame.record.state.duplicate(true)
		expect.call(CrimeaMatch._outside_ground_bounds(sgame, "F23.05")
			and CrimeaMatch._outside_ground_bounds(sgame, "F12.11")
			and not CrimeaMatch._outside_ground_bounds(sgame, "F22.10")
			and not CrimeaMatch._outside_ground_bounds(sgame, "F12.04"),
			"克里米亚 04 战斗范围限制在 F22.xx 以西且 xx.10 以南")
		expect.call(CrimeaMatch._supply_sources(sgame.record.state, "soviet", sgame).has("10.04")
			and CrimeaMatch._supply_sources(sgame.record.state, "axis", sgame).has("36.35"),
			"克里米亚 04 苏军可向塞瓦斯托波尔港追溯、轴心保留北线补给源")
		var BoardC := preload("res://scripts/rules/series/contracts/board.gd")
		var CrimeaProj := preload("res://works/crimea/view/series_projection.gd")
		var dumps04: Dictionary = sgame.record.state.get("dumps", {})
		var on_map_marker_left := false
		for raw_marker: Variant in sgame.record.state.get("markers", []):
			if raw_marker is Dictionary and str(raw_marker.get("ref", "")).begins_with("Supply Point "):
				on_map_marker_left = true
		var box_marker_left := false
		for raw_box_piece: Variant in sgame.record.state.offMap.get("novorossiysk", []):
			if raw_box_piece is Dictionary and str(raw_box_piece.get("ref", "")).begins_with("Supply Point "):
				box_marker_left = true
		expect.call(int(dumps04.get(BoardC.dump_id("axis", "18.08"), {}).get("tokens", 0)) == 20
			and int(dumps04.get(BoardC.dump_id("soviet", "10.04"), {}).get("tokens", 0)) == 20
			and int(dumps04.get(BoardC.dump_id_off_map("soviet", "novorossiysk"), {}).get("tokens", 0)) == 12
			and not on_map_marker_left and not box_marker_left,
			"克里米亚 04 固定初设补给落地：轴心 F18.08 5SP、苏军 F10.04 5SP 与 Novorossiysk Box 3SP")
		var init_hogs: Dictionary = sgame.record.state.get("hedgehogs", {})
		expect.call(int(init_hogs.get("10.03", {}).get("level", 0)) == 4
			and int(init_hogs.get("11.05", {}).get("level", 0)) == 4
			and str(init_hogs.get("10.03", {}).get("side", "")) == "neutral",
			"克里米亚 04 初设 Hedgehog 标记同步进入通规 hedgehogs 工事状态")
		var axis_at_dump := {}
		var soviet_at_dump := {}
		for raw_uid: Variant in sgame.record.state.units:
			var unit_row: Dictionary = sgame.record.state.units[raw_uid]
			var unit_hex := str(unit_row.get("hex", ""))
			if unit_hex == "18.08" and str(unit_row.get("side", "")) == "axis" and axis_at_dump.is_empty():
				axis_at_dump = unit_row
			if unit_hex == "10.04" and str(unit_row.get("side", "")) == "soviet" and soviet_at_dump.is_empty():
				soviet_at_dump = unit_row
		var axis_net: RefCounted = CrimeaMatch._supply_network(sgame.record.state, "axis", sgame)
		var soviet_net: RefCounted = CrimeaMatch._supply_network(sgame.record.state, "soviet", sgame)
		expect.call(not axis_at_dump.is_empty() and not soviet_at_dump.is_empty()
			and not CrimeaMatch._payment_sources(sgame.record.state, axis_at_dump, axis_net).is_empty()
			and not CrimeaMatch._payment_sources(sgame.record.state, soviet_at_dump, soviet_net).is_empty(),
			"克里米亚 04 固定初始 dump 可为 F18.08 / F10.04 单位支付补给")
		var captured: Dictionary = base04.duplicate(true)
		captured["control"]["10.04"] = "axis"
		captured["control"]["11.05"] = "axis"
		captured["turn"] = 6
		CrimeaMatch._settle_terminal(captured, sgame)
		expect.call(str(captured.get("outcome", "")) == "axis"
			and str((captured.get("victory", {}) as Dictionary).get("level", "")) == "decisive",
			"终局 · 克里米亚 04 第 6 回合（22 Jun）占领两城判轴心决定性胜利")
		captured["turn"] = 7
		captured["victory"] = {}
		CrimeaMatch._settle_terminal(captured, sgame)
		var marginal_status := str(CrimeaProj.project({"phase": "cleanup", "actor": "soviet"},
			captured).modules.weather_victory.victory.get("status", ""))
		expect.call(str(captured.get("outcome", "")) == "axis"
			and str((captured.get("victory", {}) as Dictionary).get("level", "")) == "marginal"
			and marginal_status == "对局结束：轴心 边际胜利",
			"终局 · 克里米亚 04 第 7 回合（26 Jun）占领两城判轴心边际胜利并显示中文档位")
		captured["turn"] = 9
		captured["victory"] = {}
		CrimeaMatch._settle_terminal(captured, sgame)
		var draw_status := str(CrimeaProj.project({"phase": "cleanup", "actor": "soviet"},
			captured).modules.weather_victory.victory.get("status", ""))
		expect.call(str(captured.get("outcome", "")) == "draw"
			and str((captured.get("victory", {}) as Dictionary).get("winner", "")) == "draw"
			and str((captured.get("victory", {}) as Dictionary).get("level", "")) == "draw"
			and draw_status == "对局结束：平局",
			"终局 · 克里米亚 04 第 9 回合（1 Jul）占领两城判平局：outcome/winner=draw 且状态栏显示平局")
		captured["turn"] = 4
		captured["optionalReinforcementSets"] = 2
		captured["victory"] = {}
		CrimeaMatch._settle_terminal(captured, sgame)
		expect.call(str(captured.get("outcome", "")) == "axis"
			and str((captured.get("victory", {}) as Dictionary).get("level", "")) == "decisive",
			"终局 · 克里米亚 04 选两套可选增援时第 4 回合占领判决定性胜利（档位提前两回合）")
		captured["turn"] = 6
		captured["victory"] = {}
		CrimeaMatch._settle_terminal(captured, sgame)
		expect.call(str((captured.get("victory", {}) as Dictionary).get("level", "")) == "marginal",
			"终局 · 克里米亚 04 选两套可选增援时第 6 回合占领判边际胜利")
		captured["turn"] = 8
		captured["victory"] = {}
		CrimeaMatch._settle_terminal(captured, sgame)
		expect.call(str(captured.get("outcome", "")) == "draw"
			and str((captured.get("victory", {}) as Dictionary).get("level", "")) == "draw",
			"终局 · 克里米亚 04 选两套可选增援时第 8 回合占领判平局")
		var held: Dictionary = base04.duplicate(true)
		held["control"]["10.04"] = "axis"
		held["turn"] = 10
		CrimeaMatch._settle_terminal(held, sgame)
		expect.call(str(held.get("outcome", "")) == "soviet"
			and str((held.get("victory", {}) as Dictionary).get("level", "")) == "victory",
			"终局 · 克里米亚 04 第 10 回合结束仍控制任一塞瓦斯托波尔城市格判苏军胜利")
		var mid: Dictionary = base04.duplicate(true)
		mid["kind"] = "playing"
		mid["cursor"] = Phase.player_turn_start("soviet")
		mid["cursor"]["turn"] = 7
		mid["turn"] = 7
		mid["control"]["10.04"] = "axis"
		mid["control"]["11.05"] = "axis"
		var ended_mid: Dictionary = CrimeaMatch._on_turn_end(mid, sgame)
		expect.call(ended_mid.ok and str(mid.get("outcome", "")) == "axis"
			and str((mid.get("victory", {}) as Dictionary).get("level", "")) == "decisive",
			"回合收尾 · 克里米亚 04 第 6 回合结束即按占领时点终局（结束回合 6）")
		var early: Dictionary = base04.duplicate(true)
		early["kind"] = "playing"
		early["cursor"] = Phase.player_turn_start("soviet")
		early["cursor"]["turn"] = 9
		early["turn"] = 9
		early["optionalReinforcementSets"] = 2
		var ended_early: Dictionary = CrimeaMatch._on_turn_end(early, sgame)
		expect.call(ended_early.ok and str(early.get("outcome", "")) == "soviet"
			and int(early.get("turn", 0)) == 10,
			"回合收尾 · 克里米亚 04 选两套可选增援时截止提前到第 8 回合末未占领即判苏军胜")
		var late: Dictionary = base04.duplicate(true)
		late["kind"] = "playing"
		late["cursor"] = Phase.player_turn_start("soviet")
		late["cursor"]["turn"] = 11
		late["turn"] = 11
		var ended_late: Dictionary = CrimeaMatch._on_turn_end(late, sgame)
		expect.call(ended_late.ok and str(late.get("outcome", "")) == "soviet"
			and int(late.get("turn", 0)) == 10,
			"回合收尾 · 克里米亚 04 第 10 回合结束未占领两城判苏军胜利并保留回合号")
		var opt_cfg: Dictionary = sgame.runtime.get("optionalReinforcements", {})
		expect.call(str(opt_cfg.get("axis", {}).get("groundHqRef", "")) == "Ge HQ 11 Army"
			and str(opt_cfg.get("axis", {}).get("supplyHqRef", "")) == "Ge HQ 11 Army"
			and not opt_cfg.get("axis", {}).has("groundHex")
			and str(opt_cfg.get("soviet", {}).get("groundBox", "")) == "novorossiysk",
			"克里米亚 04 可选增援进场配置来自 runtime.json（按 11 集团军 HQ 动态定位）")
		var sov_reinf: Dictionary = base04.duplicate(true)
		sov_reinf["kind"] = "playing"
		sov_reinf["cursor"] = Phase.player_turn_start("soviet")
		sov_reinf.cursor["phase"] = Phase.REINFORCEMENT
		var wrong_phase: Dictionary = sov_reinf.duplicate(true)
		wrong_phase.cursor["phase"] = Phase.MOVEMENT
		var wrong_phase_res: Dictionary = CrimeaMatch.apply(wrong_phase, "soviet",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		expect.call(not wrong_phase_res.ok
			and wrong_phase_res.get("errorCode") == "crimea:optional-reinforcement-phase"
			and int(wrong_phase.get("optionalReinforcementSets", -1)) == 0,
			"克里米亚 04 可选增援只能在本方增援阶段选择")
		var sov_proj_before: Dictionary = CrimeaProj.project(
			{"phase": "reinforcement", "actor": "soviet"}, sov_reinf)
		var sov_opts: Array = sov_proj_before.modules.replacement.window.options
		var sov_optional_btns: Array = sov_opts.filter(
			func(opt: Dictionary) -> bool: return str(opt.get("action", {}).get("type", "")) == "choose-optional-reinforcement")
		var sov_rebuild_btns: Array = sov_opts.filter(
			func(opt: Dictionary) -> bool: return str(opt.get("action", {}).get("type", "")) == "rebuild-dead-unit")
		expect.call(sov_opts.size() == 12 and sov_optional_btns.size() == 2
			and sov_rebuild_btns.size() == 10
			and str(sov_opts[0].action.get("type", "")) == "choose-optional-reinforcement"
			and int(sov_opts[0].action.get("set", 0)) == 1
			and str(sov_opts[0].label) == "选苏军套件1"
			and str(sov_opts[0].tooltip).contains("Sov I.16×2")
			and str(sov_opts[1].label) == "选苏军套件2",
			"克里米亚 04 苏军增援阶段 L2 投影给出两套可选增援按钮与内容提示，并列出死亡堆 Pax 重建按钮")
		var bogus: Dictionary = CrimeaMatch.apply(sov_reinf, "soviet",
			{"type": "choose-optional-reinforcement", "set": 3}, sgame)
		expect.call(not bogus.ok and bogus.get("errorCode") == "crimea:optional-set",
			"克里米亚 04 不存在的可选增援套件被拒绝")
		var sov_set1: Dictionary = CrimeaMatch.apply(sov_reinf, "soviet",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		var sov_box_opt: Array = (sov_reinf.offMap.get("novorossiysk", []) as Array).filter(
			func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "optional")
		var sov_box_refs: Array = sov_box_opt.map(
			func(piece: Dictionary) -> String: return str(piece.get("ref", "")))
		var sov_air_opt: Array = (sov_reinf.aircraft as Dictionary).values().filter(
			func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "optional")
		var sov_air_bases_ok := not sov_air_opt.is_empty()
		for raw_plane: Variant in sov_air_opt:
			var plane: Dictionary = raw_plane
			var base: Dictionary = sov_reinf.openingAirbases.get(
				str(plane.get("hex", "")), {})
			if str(base.get("side", "")) != "soviet" or plane.get("active", false) != true:
				sov_air_bases_ok = false
		var hog_added := false
		for raw_marker: Variant in sov_reinf.markers:
			if raw_marker is Dictionary and str(raw_marker.get("ref", "")) == "Hedgehog 1" \
					and str(raw_marker.get("hex", "")) == "10.04":
				hog_added = true
		var sov_ctx: Dictionary = CrimeaMatch._standard_context(sov_reinf, "soviet", sgame)
		var sov_fort_at_1004: int = int(sov_ctx.fortLevel.call("10.04"))
		expect.call(sov_set1.ok and int(sov_reinf.optionalReinforcementSets) == 1
			and (sov_reinf.optionalChosen.soviet as Array) == [1]
			and sov_box_opt.size() == 6 and sov_box_refs.has("Sov Light Cruiser")
			and sov_box_refs.has("Sov 156 Rifle Div")
			and sov_air_opt.size() == 3 and sov_air_bases_ok and hog_added
			and int(sov_reinf.hedgehogs.get("10.04", {}).get("level", 0)) == 1
			and sov_fort_at_1004 == 1,
			"克里米亚 04 苏军套件1：地面/舰船进 Novorossiysk Box、3 架飞机活跃入本方基地、F10.04 Level-1 Hog 接入工事状态")
		var sov_dup: Dictionary = CrimeaMatch.apply(sov_reinf, "soviet",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		expect.call(not sov_dup.ok and sov_dup.get("errorCode") == "crimea:optional-chosen"
			and int(sov_reinf.optionalReinforcementSets) == 1,
			"克里米亚 04 已选可选套件不可重复选择")
		var sov_set2: Dictionary = CrimeaMatch.apply(sov_reinf, "soviet",
			{"type": "choose-optional-reinforcement", "set": 2}, sgame)
		var sov_proj_after: Dictionary = CrimeaProj.project(
			{"phase": "reinforcement", "actor": "soviet"}, sov_reinf)
		var sov_opt_rows: Array = (sov_proj_after.modules.replacement.window.rows as Array).filter(
			func(row: Dictionary) -> bool: return str(row.get("label", "")) == "苏军可选增援")
		expect.call(sov_set2.ok and int(sov_reinf.optionalReinforcementSets) == 2
			and (sov_reinf.optionalChosen.soviet as Array) == [1, 2]
			and not (sov_proj_after.modules.replacement.window.options as Array).any(
				func(opt: Dictionary) -> bool: return str(opt.get("action", {}).get("type", "")) == "choose-optional-reinforcement")
			and (sov_proj_after.modules.replacement.window.options as Array).filter(
				func(opt: Dictionary) -> bool: return str(opt.get("action", {}).get("type", "")) == "rebuild-dead-unit").size() == 10
			and not sov_opt_rows.is_empty()
			and str(sov_opt_rows[0].get("value", "")) == "2/2（套件1、套件2）",
			"克里米亚 04 苏军可同回合选两套可选增援，投影显示 2/2 且不再给可选增援按钮（保留重建按钮）")
		var axis_reinf: Dictionary = base04.duplicate(true)
		axis_reinf["kind"] = "playing"
		axis_reinf["cursor"] = Phase.player_turn_start("axis")
		axis_reinf.cursor["phase"] = Phase.REINFORCEMENT
		var axis_proj: Dictionary = CrimeaProj.project(
			{"phase": "reinforcement", "actor": "axis"}, axis_reinf)
		var axis_opts: Array = axis_proj.modules.replacement.window.options
		expect.call(axis_opts.size() == 2
			and str(axis_opts[0].label) == "选轴心套件1"
			and str(axis_opts[0].tooltip).contains("2 SP")
			and str(axis_opts[1].label) == "选轴心套件2",
			"克里米亚 04 轴心增援阶段 L2 投影给出两套可选增援按钮与 2 SP 提示")
		var axis_ui_proj: Dictionary = CrimeaProj.project(
			{"phase": "reinforcement", "actor": "axis"}, axis_reinf.duplicate(true), sgame)
		var axis_ui_set1_hexes: Array = []
		var axis_ui_ok := true
		for raw_opt: Variant in (axis_ui_proj.modules.replacement.window.options as Array):
			var opt: Dictionary = raw_opt
			var act: Variant = opt.get("action", {})
			if not act is Dictionary or str((act as Dictionary).get("type", "")) != "choose-optional-reinforcement" \
					or int((act as Dictionary).get("set", 0)) != 1:
				continue
			var hex := str((act as Dictionary).get("hex", ""))
			axis_ui_set1_hexes.append(hex)
			if str(opt.get("label", "")) != "选轴心套件1（→%s）" % hex \
					or not str(opt.get("tooltip", "")).contains("空军基地 %s" % hex) \
					or str(axis_reinf.openingAirbases.get(hex, {}).get("side", "")) != "axis":
				axis_ui_ok = false
		expect.call(axis_ui_set1_hexes.size() >= 2 and axis_ui_ok
			and axis_ui_set1_hexes.has("18.08") and axis_ui_set1_hexes.has("10.13"),
			"克里米亚 04 轴心可选增援飞机在传入运行态时逐本方空军基地给出按钮与容量提示")
		var sov_ui_state: Dictionary = base04.duplicate(true)
		sov_ui_state["kind"] = "playing"
		sov_ui_state["cursor"] = Phase.player_turn_start("soviet")
		sov_ui_state.cursor["phase"] = Phase.REINFORCEMENT
		var sov_ui_proj: Dictionary = CrimeaProj.project(
			{"phase": "reinforcement", "actor": "soviet"}, sov_ui_state.duplicate(true), sgame)
		var sov_ui_set2_opt: Dictionary = {}
		for raw_opt: Variant in (sov_ui_proj.modules.replacement.window.options as Array):
			var opt: Dictionary = raw_opt
			var act: Variant = opt.get("action", {})
			if act is Dictionary and str((act as Dictionary).get("type", "")) == "choose-optional-reinforcement" \
					and int((act as Dictionary).get("set", 0)) == 2 \
					and str((act as Dictionary).get("hex", "")) == "48.08":
				sov_ui_set2_opt = opt
		var sov_ui_res: Dictionary = CrimeaMatch.apply(sov_ui_state, "soviet",
			sov_ui_set2_opt.get("action", {}), sgame)
		var sov_ui_planes: Array = (sov_ui_state.aircraft as Dictionary).values().filter(
			func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "optional")
		var sov_ui_base_ok := sov_ui_planes.size() == 2
		for raw_plane: Variant in sov_ui_planes:
			if str((raw_plane as Dictionary).get("hex", "")) != "48.08" \
					or (raw_plane as Dictionary).get("active", false) != true:
				sov_ui_base_ok = false
		expect.call(not sov_ui_set2_opt.is_empty()
			and str(sov_ui_set2_opt.label) == "选苏军套件2（→48.08）"
			and sov_ui_res.ok and sov_ui_base_ok,
			"克里米亚 04 苏军可选增援按 L3 逐基地按钮指定的 F48.08 落机并保持活跃")
		var axis_bad_base: Dictionary = axis_reinf.duplicate(true)
		var bad_base_res: Dictionary = CrimeaMatch.apply(axis_bad_base, "axis",
			{"type": "choose-optional-reinforcement", "set": 2, "hex": "F10.04"}, sgame)
		expect.call(not bad_base_res.ok and bad_base_res.get("errorCode") == "crimea:optional-airbase"
			and int(axis_bad_base.optionalReinforcementSets) == 0,
			"克里米亚 04 轴心可选增援飞机不能落在非本方基地且失败不改状态")
		var axis_full: Dictionary = axis_reinf.duplicate(true)
		for idx in 6:
			axis_full.aircraft["test-full-%d" % idx] = {"id": "test-full-%d" % idx,
				"side": "axis", "hex": "18.08", "active": true}
		var full_res: Dictionary = CrimeaMatch.apply(axis_full, "axis",
			{"type": "choose-optional-reinforcement", "set": 2, "hex": "18.08"}, sgame)
		expect.call(not full_res.ok and full_res.get("errorCode") == "crimea:optional-air-stack"
			and int(axis_full.optionalReinforcementSets) == 0,
			"克里米亚 04 可选增援飞机超出基地活跃容量时整批拒绝")
		var axis_set1: Dictionary = CrimeaMatch.apply(axis_reinf, "axis",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		var axis_ground_refs: Array = []
		var wagon_points := 0
		var axis_ground_ok := true
		for raw_uid: Variant in axis_reinf.units:
			var unit_row: Dictionary = axis_reinf.units[raw_uid]
			if str(unit_row.get("group", "")) != "optional":
				continue
			axis_ground_refs.append(str(unit_row.get("ref", "")))
			if str(unit_row.get("hex", "")) != "18.08":
				axis_ground_ok = false
			if str(unit_row.get("ref", "")) == "Axis Wagon":
				wagon_points += int(unit_row.get("transportPoints", 0))
				if unit_row.get("reduced", false) != true:
					axis_ground_ok = false
		var axis_air_1: Array = (axis_reinf.aircraft as Dictionary).values().filter(
			func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "optional")
		var axis_air_ok := axis_air_1.size() == 3
		for raw_plane: Variant in axis_air_1:
			var plane: Dictionary = raw_plane
			var base: Dictionary = axis_reinf.openingAirbases.get(
				str(plane.get("hex", "")), {})
			if str(base.get("side", "")) != "axis" or plane.get("active", false) != true:
				axis_air_ok = false
		expect.call(axis_set1.ok and int(axis_reinf.optionalReinforcementSets) == 1
			and axis_ground_refs.size() == 8 and axis_ground_refs.has("Ge HQ 42 Corps")
			and axis_ground_refs.has("Ge 170 Inf Div") and axis_ground_refs.has("Rum 57 Cav Bn")
			and wagon_points == 4 and axis_ground_ok and axis_air_ok
			and int(axis_reinf.dumps.get(BoardC.dump_id("axis", "18.08"), {}).get("tokens", 0)) == 28,
			"克里米亚 04 轴心套件1：地面在 F18.08、4 枚减步 Wagon=4T、3 架飞机活跃入本方基地、+2 SP")
		var axis_set2: Dictionary = CrimeaMatch.apply(axis_reinf, "axis",
			{"type": "choose-optional-reinforcement", "set": 2, "hex": "F18.08"}, sgame)
		var ge46_steps_lost := 0
		var axis_unit_count := 0
		for raw_uid: Variant in axis_reinf.units:
			var unit_row: Dictionary = axis_reinf.units[raw_uid]
			if str(unit_row.get("group", "")) != "optional":
				continue
			axis_unit_count += 1
			if str(unit_row.get("ref", "")) == "Ge 46 Inf Div":
				ge46_steps_lost = int(unit_row.get("stepsLost", 0))
		var axis_air_2: Array = (axis_reinf.aircraft as Dictionary).values().filter(
			func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "optional")
		var axis_at_1808 := 0
		for raw_plane: Variant in axis_air_2:
			if str((raw_plane as Dictionary).get("hex", "")) == "18.08":
				axis_at_1808 += 1
		expect.call(axis_set2.ok and int(axis_reinf.optionalReinforcementSets) == 2
			and (axis_reinf.optionalChosen.axis as Array) == [1, 2]
			and axis_unit_count == 13 and ge46_steps_lost == 1
			and axis_at_1808 == 3
			and int(axis_reinf.dumps.get(BoardC.dump_id("axis", "18.08"), {}).get("tokens", 0)) == 36,
			"克里米亚 04 轴心套件2：指定 F18.08 基地进场、Ge 46 减 1 步、+2 SP、累计 2 套")
		var axis_hq_moved: Dictionary = base04.duplicate(true)
		axis_hq_moved["kind"] = "playing"
		axis_hq_moved["cursor"] = Phase.player_turn_start("axis")
		axis_hq_moved.cursor["phase"] = Phase.REINFORCEMENT
		var moved_hq := false
		for raw_uid: Variant in axis_hq_moved.units:
			var hq_row: Dictionary = axis_hq_moved.units[raw_uid]
			if str(hq_row.get("ref", "")) == "Ge HQ 11 Army":
				hq_row["hex"] = "15.06"
				hq_row["location"] = {"kind": "hex", "hex": "15.06"}
				moved_hq = true
		if axis_hq_moved.control is Dictionary:
			axis_hq_moved.control["15.06"] = "axis"
		var moved_hq_res: Dictionary = CrimeaMatch.apply(axis_hq_moved, "axis",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		var moved_optional := 0
		var moved_all_ok := true
		for raw_uid: Variant in axis_hq_moved.units:
			var unit_row: Dictionary = axis_hq_moved.units[raw_uid]
			if str(unit_row.get("group", "")) != "optional":
				continue
			moved_optional += 1
			if str(unit_row.get("hex", "")) != "15.06":
				moved_all_ok = false
		expect.call(moved_hq and moved_hq_res.ok and moved_optional == 8 and moved_all_ok
			and int(axis_hq_moved.dumps.get(BoardC.dump_id("axis", "15.06"), {}).get("tokens", 0)) == 8
			and int(axis_hq_moved.dumps.get(BoardC.dump_id("axis", "18.08"), {}).get("tokens", 0)) == 20,
			"克里米亚 04 轴心可选地面与 SP 跟随 11 集团军 HQ 当前所在格，不固定落原初设格")
		var axis_no_hq: Dictionary = base04.duplicate(true)
		axis_no_hq["kind"] = "playing"
		axis_no_hq["cursor"] = Phase.player_turn_start("axis")
		axis_no_hq.cursor["phase"] = Phase.REINFORCEMENT
		var removed_hq := false
		for raw_uid: Variant in axis_no_hq.units.keys():
			if str(axis_no_hq.units[raw_uid].get("ref", "")) == "Ge HQ 11 Army":
				axis_no_hq.units.erase(raw_uid)
				removed_hq = true
		var no_hq_res: Dictionary = CrimeaMatch.apply(axis_no_hq, "axis",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		var no_hq_optional := 0
		for raw_uid: Variant in axis_no_hq.units:
			if str(axis_no_hq.units[raw_uid].get("group", "")) == "optional":
				no_hq_optional += 1
		expect.call(removed_hq and not no_hq_res.ok
			and no_hq_res.get("errorCode") == "crimea:optional-hq"
			and no_hq_optional == 0 and int(axis_no_hq.optionalReinforcementSets) == 0
			and int(axis_no_hq.dumps.get(BoardC.dump_id("axis", "18.08"), {}).get("tokens", 0)) == 20,
			"克里米亚 04 11 集团军 HQ 不在场时拒绝可选增援，不静默退回 F18.08")
		var axis_hq_held: Dictionary = base04.duplicate(true)
		axis_hq_held["kind"] = "playing"
		axis_hq_held["cursor"] = Phase.player_turn_start("axis")
		axis_hq_held.cursor["phase"] = Phase.REINFORCEMENT
		if axis_hq_held.control is Dictionary:
			axis_hq_held.control["18.08"] = "soviet"
		var held_hq_res: Dictionary = CrimeaMatch.apply(axis_hq_held, "axis",
			{"type": "choose-optional-reinforcement", "set": 1}, sgame)
		expect.call(not held_hq_res.ok and held_hq_res.get("errorCode") == "crimea:optional-hq"
			and int(axis_hq_held.optionalReinforcementSets) == 0,
			"克里米亚 04 HQ 所在格被敌方控制时拒绝轴心可选增援")


static func _crimea_04_tables(expect: Callable) -> void:
	var CrimeaMatch := preload("res://works/crimea/runtime/match.gd")
	var CrimeaProj := preload("res://works/crimea/view/series_projection.gd")
	var BoardC := preload("res://scripts/rules/series/contracts/board.gd")
	expect.call(CrimeaTables.period_for_date("1942-06-05") == "jun-jul-1942"
		and CrimeaTables.period_for_date("1941-10-01") == "sep-1941-mar-1942"
		and CrimeaTables.period_for_date("1944-04-08") == "sep-1943-may-1944"
		and CrimeaTables.period_for_date("1942-05-05") == "",
		"克里米亚印表 · 按剧本日期匹配辅助卡三个时期列")
	expect.call(int(CrimeaTables.supply_tokens("axis", "jun-jul-1942", 3).value) == 16
		and int(CrimeaTables.supply_tokens("axis", "jun-jul-1942", 4).value) == 20
		and int(CrimeaTables.supply_tokens("axis", "jun-jul-1942", 9).value) == 20
		and int(CrimeaTables.supply_tokens("axis", "jun-jul-1942", 10).value) == 24
		and int(CrimeaTables.supply_tokens("soviet", "jun-jul-1942", 2).value) == 12
		and int(CrimeaTables.supply_tokens("soviet", "jun-jul-1942", 12).value) == 12
		and int(CrimeaTables.supply_tokens("axis", "sep-1941-mar-1942", 2).value) == 2
		and int(CrimeaTables.supply_tokens("axis", "sep-1941-mar-1942", 8).value) == 6
		and int(CrimeaTables.supply_tokens("soviet", "sep-1941-mar-1942", 3).value) == 2
		and int(CrimeaTables.supply_tokens("soviet", "sep-1943-may-1944", 2).value) == 4
		and int(CrimeaTables.supply_tokens("soviet", "sep-1943-may-1944", 10).value) == 12,
		"克里米亚补给表 · June–July 1942 轴心 4/5/5/6 SP、苏军恒 3 SP，其余时期列值一致")
	expect.call(CrimeaTables.constanta_limit("axis", "jun-jul-1942") == 2
		and CrimeaTables.constanta_limit("axis", "sep-1941-mar-1942") == 2
		and CrimeaTables.constanta_limit("soviet", "jun-jul-1942") == 0
		and CrimeaTables.constanta_limit("axis", "sep-1943-may-1944") == 0,
		"克里米亚补给表 · 1941-42 轴心 Constanta Box 上限 2T，苏军与 1943-44 当前不给该选项")
	var rep0: Dictionary = CrimeaTables.replacement("soviet", "jun-jul-1942", 10, 10)
	var rep1: Dictionary = CrimeaTables.replacement("axis", "jun-jul-1942", 11, 11)
	expect.call(int(rep0.get("pax", -1)) == 0 and (rep0.get("eq", []) as Array).is_empty()
		and int(rep0.get("air", -1)) == 0 and int(rep0.get("special", -1)) == 0
		and int(rep1.get("pax", -1)) == 0 and int(rep1.get("special", 0)) == 1,
		"克里米亚补员表 · June–July 1942 无 Pax/Eq/Air，仅未修正 11-12 给特殊重建")
	var rep_sep1: Dictionary = CrimeaTables.replacement("soviet", "sep-1941-mar-1942", 8, 8)
	var rep_sep2: Dictionary = CrimeaTables.replacement("soviet", "sep-1941-mar-1942", 11, 11)
	var rep_axis: Dictionary = CrimeaTables.replacement("axis", "sep-1943-may-1944", 8, 8)
	expect.call(int(rep_sep1.get("pax", 0)) == 1 and int(rep_sep2.get("pax", 0)) == 1
		and (rep_sep2.get("eq", []) as Array) == [3] and int(rep_sep2.get("air", 0)) == 1
		and int(rep_sep2.get("special", 0)) == 1
		and int(rep_axis.get("pax", 0)) == 1 and int(rep_axis.get("alert", 0)) == 1,
		"克里米亚补员表 · 其余时期列 Pax/Eq/Air/Alert 与未修正 11-12 特殊重建均按卡面")
	var opened := CrimeaMatch.open("04-sturgeon-catch", 1977)
	expect.call(opened.ok, "克里米亚 04 印表 · 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state.duplicate(true)
	expect.call(int(base.get("replacements", {}).get("soviet", {}).get("pax", 0)) == 10
		and base.get("reinforcementTables", {}).get("enabled", false) == true
		and base.get("reinforcementTables", {}).get("skipFirstTurn", false) == true,
		"克里米亚 04 印表 · Saved Pax 10 入苏军补员池，启用首回合跳过的补给/补员印表")
	var proj_first: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, base)
	var first_window: Dictionary = proj_first.modules.replacement.window
	var first_rows: Array = (first_window.rows as Array).filter(
		func(row: Dictionary) -> bool: return str(row.get("label", "")) == "苏军")
	expect.call(first_rows.size() == 1 and str(first_rows[0].get("value", "")) == "Pax 10"
		and (first_window.lines as Array).has("首回合不掷补给表与补员表")
		and (first_window.options as Array).size() == 12
		and (first_window.options as Array).filter(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit").size() == 10
		and not (first_window.options as Array).any(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")).begins_with("roll-")),
		"克里米亚 04 印表 · 首回合只显示 Saved Pax 10、两套可选增援与死亡堆重建按钮，不给掷骰按钮")
	var t1: Dictionary = base.duplicate(true)
	t1["kind"] = "playing"
	t1["cursor"] = Phase.player_turn_start("soviet")
	t1.cursor["phase"] = Phase.REINFORCEMENT
	var rng_before: Dictionary = t1.rng.duplicate(true)
	var skip_sup: Dictionary = CrimeaMatch.apply(t1, "soviet", {"type": "roll-supply"}, game)
	var skip_rep: Dictionary = CrimeaMatch.apply(t1, "soviet", {"type": "roll-replacements"}, game)
	expect.call(not skip_sup.ok and skip_sup.get("errorCode") == "crimea:tables-first-turn"
		and not skip_rep.ok and skip_rep.get("errorCode") == "crimea:tables-first-turn"
		and t1.rng == rng_before and not t1.get("supplyRolls", {}).has("1:soviet")
		and not t1.get("replacementRolls", {}).has("1:soviet"),
		"克里米亚 04 印表 · 首回合拒绝补给/补员掷骰且不消耗随机数")
	var sov2: Dictionary = base.duplicate(true)
	sov2["kind"] = "playing"
	sov2["turn"] = 2
	sov2["date"] = "1942-06-08"
	sov2["cursor"] = Phase.player_turn_start("soviet")
	sov2.cursor["phase"] = Phase.REINFORCEMENT
	sov2["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	var box_key := BoardC.dump_id_off_map("soviet", "novorossiysk")
	var before_box := int((sov2.dumps.get(box_key, {}) as Dictionary).get("tokens", 0))
	var proj2: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, sov2)
	var opts2: Array = proj2.modules.replacement.window.options
	expect.call(opts2.size() == 14
		and str(opts2[0].label) == "掷补给表" and str(opts2[0].action.type) == "roll-supply"
		and str(opts2[1].label) == "掷补员表" and str(opts2[1].action.type) == "roll-replacements"
		and str(opts2[2].label) == "选苏军套件1" and str(opts2[3].label) == "选苏军套件2"
		and (opts2 as Array).filter(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit").size() == 10,
		"克里米亚 04 印表 · 第 2 回合苏军增援阶段给出掷补给表/掷补员表、可选增援与重建按钮")
	var sov_front: Dictionary = sov2.duplicate(true)
	sov_front["units"]["probe-front-hq"] = {"id": "probe-front-hq", "definitionId": "crm_0010",
		"unitId": "crm_0010", "side": "soviet", "hex": "10.04", "mode": "combat"}
	var front_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, sov_front)
	var front_opt: Dictionary = {}
	var front_roll_calls := 0
	for raw_opt: Variant in (front_proj.modules.replacement.window.options as Array):
		if not raw_opt is Dictionary:
			continue
		var opt: Dictionary = raw_opt
		var act: Variant = opt.get("action", {})
		if act is Dictionary and str((act as Dictionary).get("type", "")) == "roll-supply":
			front_roll_calls += 1
			if str((act as Dictionary).get("hex", "")) == "10.04":
				front_opt = opt
	var front_box_tokens := int((sov_front.dumps.get(box_key, {}) as Dictionary).get("tokens", 0))
	var front_key := BoardC.dump_id("soviet", "10.04")
	var front_hex_tokens := int((sov_front.dumps.get(front_key, {}) as Dictionary).get("tokens", 0))
	var front_res: Dictionary = CrimeaMatch.apply(sov_front, "soviet",
		front_opt.get("action", {}), game)
	var f_rec: Dictionary = sov_front.get("supplyRolls", {}).get("2:soviet", {})
	expect.call(front_roll_calls == 2 and not front_opt.is_empty()
		and str(front_opt.get("label", "")) == "掷补给表（→10.04）"
		and front_res.ok and str(f_rec.get("destination", {}).get("kind", "")) == "hex"
		and str(f_rec.get("destination", {}).get("hex", "")) == "10.04"
		and int((sov_front.dumps.get(front_key, {}) as Dictionary).get("tokens", 0)) == front_hex_tokens + 12
		and int((sov_front.dumps.get(box_key, {}) as Dictionary).get("tokens", 0)) == front_box_tokens,
		"克里米亚 04 印表 · L3 投影给在场苏军方面军 HQ 补给落点按钮，选择后补给入该格而不进 Novorossiysk Box")
	var sov_constanta: Dictionary = sov2.duplicate(true)
	var sov_constanta_before := int(sov_constanta.rng.drawCount)
	var sov_constanta_res: Dictionary = CrimeaMatch.apply(sov_constanta, "soviet",
		{"type": "roll-supply", "constantaTokens": 1}, game)
	expect.call(not sov_constanta_res.ok
		and str(sov_constanta_res.get("errorCode", "")) == "crimea:supply-constanta"
		and int(sov_constanta.rng.drawCount) == sov_constanta_before
		and not sov_constanta.get("supplyRolls", {}).has("2:soviet"),
		"克里米亚 04 印表 · 苏军补给表拒绝 Constanta Box 选项且不改状态")
	var blocked: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "complete-phase"}, game)
	expect.call(not blocked.ok and blocked.get("errorCode") == "crimea:rolls-required"
		and str(sov2.cursor.get("phase", "")) == Phase.REINFORCEMENT,
		"克里米亚 04 印表 · 第 2 回合未掷两张表不能结束增援阶段")
	var draw_before := int(sov2.rng.drawCount)
	var sup_res: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "roll-supply"}, game)
	var srec: Dictionary = sov2.get("supplyRolls", {}).get("2:soviet", {})
	var after_box := int((sov2.dumps.get(box_key, {}) as Dictionary).get("tokens", 0))
	expect.call(sup_res.ok and int(srec.get("tokens", 0)) == 12
		and int(srec.get("total", 0)) == int(srec.dice[0]) + int(srec.dice[1])
		and str(srec.get("destination", {}).get("kind", "")) == "box"
		and str(srec.get("destination", {}).get("box", "")) == "novorossiysk"
		and after_box == before_box + 12 and int(sov2.rng.drawCount) == draw_before + 2,
		"克里米亚 04 印表 · 苏军补给表恒 3 SP 入 Novorossiysk Box，消耗 2 枚骰子")
	var dup_sup: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "roll-supply"}, game)
	expect.call(not dup_sup.ok and dup_sup.get("errorCode") == "crimea:supply-rolled"
		and int((sov2.get("supplyRolls", {}).get("2:soviet", {}) as Dictionary).get("tokens", 0)) == 12
		and int(sov2.rng.drawCount) == draw_before + 2,
		"克里米亚 04 印表 · 同回合补给表不可重掷且失败不改状态")
	var mid_block: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "complete-phase"}, game)
	expect.call(not mid_block.ok and mid_block.get("errorCode") == "crimea:rolls-required",
		"克里米亚 04 印表 · 只掷补给表仍不能结束增援阶段")
	var rep_res: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "roll-replacements"}, game)
	var rrec: Dictionary = sov2.get("replacementRolls", {}).get("2:soviet", {})
	var rres: Dictionary = rrec.get("result", {}) if rrec.get("result") is Dictionary else {}
	var raw_total := int(rrec.get("total", 0))
	expect.call(rep_res.ok and int(sov2.replacements.soviet.pax) == 10
		and int(rres.get("pax", 0)) == 0 and int(rres.get("air", 0)) == 0
		and int(rres.get("special", 0)) == (1 if raw_total in [11, 12] else 0)
		and (raw_total < 11 or int(rrec.get("specialTargets", -1)) == 0)
		and int(sov2.rng.drawCount) == draw_before + 4,
		"克里米亚 04 印表 · 苏军补员表 June–July 1942 不加 Pax，仅未修正 11-12 记特殊重建且无可重建目标")
	var proj_after: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, sov2)
	var after_window: Dictionary = proj_after.modules.replacement.window
	var after_labels: Array = (after_window.options as Array).map(
		func(opt: Dictionary) -> String: return str(opt.label))
	var sup_row: Dictionary = {}
	var rep_row: Dictionary = {}
	for raw_row: Variant in after_window.rows:
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = raw_row
		if str(row.get("label", "")) == "补给表（本回合）":
			sup_row = row
		elif str(row.get("label", "")) == "补员表（本回合）":
			rep_row = row
	expect.call(after_labels.size() == 12 and after_labels.slice(0, 2) == ["选苏军套件1", "选苏军套件2"]
		and (after_window.options as Array).filter(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit").size() == 10
		and str(sup_row.get("value", "")) == "2D6 %d+%d=%d → 3 SP · Novorossiysk Box" % [
			int(srec.dice[0]), int(srec.dice[1]), int(srec.total)]
		and not rep_row.is_empty() and str(rep_row.get("value", "")).contains("→ "),
		"克里米亚 04 印表 · 掷完后投影显示两张表结果、可选增援与重建按钮")
	var complete_ok: Dictionary = CrimeaMatch.apply(sov2, "soviet", {"type": "complete-phase"}, game)
	expect.call(complete_ok.ok and str(sov2.cursor.get("phase", "")) != Phase.REINFORCEMENT,
		"克里米亚 04 印表 · 两张表都掷完才可结束增援阶段")
	var sov_bad_hex: Dictionary = base.duplicate(true)
	sov_bad_hex["kind"] = "playing"
	sov_bad_hex["turn"] = 2
	sov_bad_hex["date"] = "1942-06-08"
	sov_bad_hex["cursor"] = Phase.player_turn_start("soviet")
	sov_bad_hex.cursor["phase"] = Phase.REINFORCEMENT
	sov_bad_hex["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	var bad_hex_draw := int(sov_bad_hex.rng.drawCount)
	var bad_hex_res: Dictionary = CrimeaMatch.apply(sov_bad_hex, "soviet",
		{"type": "roll-supply", "hex": "F18.08"}, game)
	expect.call(not bad_hex_res.ok and bad_hex_res.get("errorCode") == "crimea:supply-front-hq"
		and int(sov_bad_hex.rng.drawCount) == bad_hex_draw
		and not sov_bad_hex.get("supplyRolls", {}).has("2:soviet"),
		"克里米亚 04 印表 · 苏军补给只能入盒或在场方面军 HQ 格，指定非方面军格拒绝且不耗随机数")
	var special_base: Dictionary = base.duplicate(true)
	special_base["kind"] = "playing"
	special_base["turn"] = 2
	special_base["date"] = "1942-06-08"
	special_base["cursor"] = Phase.player_turn_start("soviet")
	special_base.cursor["phase"] = Phase.REINFORCEMENT
	special_base["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	var special_found := false
	for seed: int in range(1, 400):
		var candidate: Dictionary = special_base.duplicate(true)
		candidate["rng"] = Rng.create_rng_state(seed)
		var candidate_res: Dictionary = CrimeaMatch.apply(candidate, "soviet",
			{"type": "roll-replacements"}, game)
		var crec: Dictionary = candidate.get("replacementRolls", {}).get("2:soviet", {})
		var cres: Dictionary = crec.get("result", {}) if crec.get("result") is Dictionary else {}
		if candidate_res.ok and int(cres.get("special", 0)) == 1:
			special_found = true
			var special_proj: Dictionary = CrimeaProj.project(
				{"phase": "reinforcement", "actor": "soviet"}, candidate)
			var special_row_text := ""
			for raw_row: Variant in special_proj.modules.replacement.window.rows:
				if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "补员表（本回合）":
					special_row_text = str((raw_row as Dictionary).get("value", ""))
			expect.call(int(crec.get("total", 0)) in [11, 12]
				and int(crec.get("specialTargets", -1)) == 0
				and int(candidate.replacements.soviet.pax) == 10
				and special_row_text.contains("特殊重建（无适用目标）"),
				"克里米亚 04 印表 · 未修正 11-12 记录特殊重建但无适用阵亡单位，不增加可保存 Pax")
			break
	expect.call(special_found, "克里米亚 04 印表 · 补员表未修正 11-12 可触发特殊重建")
	var axis2: Dictionary = base.duplicate(true)
	axis2["kind"] = "playing"
	axis2["turn"] = 2
	axis2["date"] = "1942-06-08"
	axis2["cursor"] = Phase.player_turn_start("axis")
	axis2.cursor["phase"] = Phase.REINFORCEMENT
	axis2["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	var axis_key := BoardC.dump_id("axis", "18.08")
	var before_axis := int((axis2.dumps.get(axis_key, {}) as Dictionary).get("tokens", 0))
	var axis_before_roll: Dictionary = axis2.duplicate(true)
	var axis_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, axis2)
	var axis_roll_labels: Array = []
	var axis_roll_tokens: Array = []
	for raw_opt: Variant in (axis_proj.modules.replacement.window.options as Array):
		if not raw_opt is Dictionary:
			continue
		var axis_opt: Dictionary = raw_opt
		var act: Variant = axis_opt.get("action", {})
		if act is Dictionary and str((act as Dictionary).get("type", "")) == "roll-supply":
			axis_roll_labels.append(str(axis_opt.get("label", "")))
			axis_roll_tokens.append(int((act as Dictionary).get("constantaTokens", 0)))
	expect.call(axis_roll_labels == ["掷补给表", "掷补给表（Constanta 1T）", "掷补给表（Constanta 2T）"]
		and axis_roll_tokens == [0, 1, 2],
		"克里米亚 04 印表 · L3 投影为轴心补给表提供 Constanta Box 0/1/2T 选项")
	var axis_sup: Dictionary = CrimeaMatch.apply(axis2, "axis", {"type": "roll-supply"}, game)
	var arec: Dictionary = axis2.get("supplyRolls", {}).get("2:axis", {})
	var axis_total := int(arec.get("total", 0))
	var axis_tokens := 16 if axis_total <= 3 else (20 if axis_total <= 9 else 24)
	expect.call(axis_sup.ok and int(arec.get("tokens", 0)) == axis_tokens
		and str(arec.get("destination", {}).get("kind", "")) == "hex"
		and str(arec.get("destination", {}).get("hex", "")) == "18.08"
		and int((axis2.dumps.get(axis_key, {}) as Dictionary).get("tokens", 0)) == before_axis + axis_tokens,
		"克里米亚 04 印表 · 轴心第 2 回合补给表 4/5/6 SP 落 11 集团军 HQ 的 F18.08")
	var axis_c: Dictionary = axis_before_roll.duplicate(true)
	var c_res: Dictionary = CrimeaMatch.apply(axis_c, "axis",
		{"type": "roll-supply", "constantaTokens": 2}, game)
	var crec2: Dictionary = axis_c.get("supplyRolls", {}).get("2:axis", {})
	var c_tokens := int(crec2.get("tokens", 0))
	var const_key := BoardC.dump_id_off_map("axis", "constanta")
	expect.call(c_res.ok and int(crec2.get("constantaTokens", 0)) == 2
		and int((axis_c.dumps.get(axis_key, {}) as Dictionary).get("tokens", 0)) == before_axis + c_tokens - 2
		and int((axis_c.dumps.get(const_key, {}) as Dictionary).get("tokens", 0)) == 2,
		"克里米亚 04 印表 · 轴心补给表可选最多 2T 放 Constanta Box，其余仍落 11 集团军 HQ")
	var axis_bad_c: Dictionary = axis_before_roll.duplicate(true)
	var axis_bad_draw := int(axis_bad_c.rng.drawCount)
	var bad_c_res: Dictionary = CrimeaMatch.apply(axis_bad_c, "axis",
		{"type": "roll-supply", "constantaTokens": 3}, game)
	expect.call(not bad_c_res.ok and bad_c_res.get("errorCode") == "crimea:supply-constanta"
		and int(axis_bad_c.rng.drawCount) == axis_bad_draw
		and not axis_bad_c.get("supplyRolls", {}).has("2:axis"),
		"克里米亚 04 印表 · Constanta Box 超过 2T 拒绝且不消耗随机数")
	var axis_edge: Dictionary = axis_before_roll.duplicate(true)
	for raw_uid: Variant in axis_edge.units.keys():
		if str((axis_edge.units[raw_uid] as Dictionary).get("ref", "")) == "Ge HQ 11 Army":
			axis_edge.units.erase(raw_uid)
	var edge_res: Dictionary = CrimeaMatch.apply(axis_edge, "axis", {"type": "roll-supply"}, game)
	var erec: Dictionary = axis_edge.get("supplyRolls", {}).get("2:axis", {})
	var edge_tokens := int(erec.get("tokens", 0))
	var edge_key := BoardC.dump_id("axis", "36.35")
	expect.call(edge_res.ok and str(erec.get("destination", {}).get("hex", "")) == "36.35"
		and int((axis_edge.dumps.get(edge_key, {}) as Dictionary).get("tokens", 0)) == edge_tokens
		and int((axis_edge.dumps.get(axis_key, {}) as Dictionary).get("tokens", 0)) == before_axis,
		"克里米亚 04 印表 · 11 集团军 HQ 不在合法卸车格时轴心补给改落地图边缘补给源 F36.35")


static func _tfb_partisan_state(base: Dictionary) -> Dictionary:
	var state: Dictionary = base.duplicate(true)
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("soviet")
	state.cursor.phase = Phase.MOVEMENT
	state.cursor["turn"] = int(state.get("turn", 1))
	state["spent"] = {}
	Turn.snapshot_origins(state)
	return state


static func _partisan_air_total(TfbMatch: GDScript, state: Dictionary) -> int:
	var total := 0
	for raw_id: Variant in state.get("aircraft", {}):
		total += int(TfbMatch._air_steps(state.aircraft[raw_id]))
	return total


static func _tfb_partisan_activities(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var Partisans := preload("res://works/tfb/rules/partisans.gd")
	var Terrain := preload("res://works/tfb/rules/terrain.gd")
	var Board := preload("res://scripts/rules/series/contracts/board.gd")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB 05 · 游击队活动测试可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state.duplicate(true)
	var id := "05-partisan-army:partisan:2"
	var other_id := "05-partisan-army:partisan:3"
	var active_ok := true
	var active_count := 0
	for raw_id: Variant in base.units:
		var unit: Dictionary = base.units[raw_id]
		if Partisans.is_unit(unit, TfbMatch._unit_profile(game, unit)):
			active_count += 1
			if not Partisans.active(unit, TfbMatch._unit_profile(game, unit)) \
					or unit.get("movementSupported", false) != true:
				active_ok = false
	expect.call(active_count == 6 and active_ok, "TFB 05 · 六枚活跃游击队均允许移动")

	var moved_state := _tfb_partisan_state(base)
	var moved := TfbMatch.apply(moved_state, "soviet",
		{"type": "move-ground", "unitId": id, "target": "C34.20"}, game)
	expect.call(moved.ok and str(moved_state.units[id].get("hex", "")) == "C34.20",
		"TFB 05 · 活跃游击队可进入沼泽并在移动阶段移动")

	var rows: Dictionary = game.movementTec
	var cell: Dictionary = game.data.board.hexes["C35.20"]
	var weather: Dictionary = base.get("weather", {}) if base.get("weather") is Dictionary else {}
	var primary_road := {"edge_terrain": "none", "road_present": true, "road_subclass": "Primary Road",
		"rail_present": false}
	var road_normal: Variant = Terrain.movement_cost(rows, cell, primary_road, weather, "leg", false, false)
	var road_partisan: Variant = Terrain.movement_cost(rows, cell, primary_road, weather, "leg", false, true)
	expect.call(road_normal is float and road_partisan is float and float(road_partisan) > float(road_normal),
		"TFB §3.7b · 游击队不从 Primary Road 获得移动收益")
	var trail := {"edge_terrain": "none", "road_present": true, "road_subclass": "Track", "rail_present": false}
	expect.call(Terrain.movement_cost(rows, cell, trail, weather, "leg", false, true) \
			== Terrain.movement_cost(rows, cell, trail, weather, "leg", false, false),
		"TFB §3.7b · 游击队仍可使用 Track（Trails）")

	var open_state := _tfb_partisan_state(base)
	open_state.units[id]["hex"] = "C31.18"
	var open_cost: Variant = TfbMatch._board(game).cost.call(open_state, open_state.units[id],
		"C31.18", "C32.18")
	expect.call(open_cost == null, "TFB §3.7b · 游击队不得进入 Open 地形")
	var zoc_state := _tfb_partisan_state(base)
	zoc_state.units["05-partisan-army:25"]["hex"] = "C35.21"
	var zoc_cost: Variant = TfbMatch._board(game).cost.call(zoc_state, zoc_state.units[id],
		"C35.20", "C35.21")
	var leave_cost: Variant = TfbMatch._board(game).cost.call(zoc_state, zoc_state.units[id],
		"C35.20", "C34.19")
	expect.call(zoc_cost == null and leave_cost != null,
		"TFB §3.7b · 游击队不得进入敌 ZOC，但可从起始 ZOC 撤出到非 ZOC 格")

	var track_limit := TfbMatch.apply(moved_state, "soviet",
		{"type": "partisan-track", "unitId": id, "hex": "C35.20", "target": "C34.20"}, game)
	expect.call(not track_limit.ok and str(track_limit.get("errorCode", "")) == "tfb:partisan-track-limit",
		"TFB §3.7c · Partisan Track 标记受算子存量限制")
	var freed := TfbMatch.apply(moved_state, "soviet",
		{"type": "remove-partisan-track", "hex": "C38.17"}, game)
	var track := TfbMatch.apply(moved_state, "soviet",
		{"type": "partisan-track", "unitId": id, "hex": "C35.20", "target": "C34.20"}, game)
	expect.call(freed.ok and track.ok and str(moved_state.partisanTracks.get("C35.20", "")) == "C34.20",
		"TFB §3.7b · 游击队可在起始格铺设游击小径")
	var fake_soviet := {"id": "probe-sov", "ref": "", "side": "soviet", "mobility": "leg", "hex": "C35.20"}
	var no_track := _tfb_partisan_state(base)
	no_track["partisanTracks"] = {"C38.17": "", "C39.18": ""}
	var cost_before: Variant = TfbMatch._board(game).cost.call(no_track, fake_soviet, "C35.20", "C34.20")
	var cost_after: Variant = TfbMatch._board(game).cost.call(moved_state, fake_soviet, "C35.20", "C34.20")
	expect.call(cost_before is float and cost_after is float and float(cost_after) < float(cost_before),
		"TFB §3.7b · 游击队小径为苏军降低该格边移动成本")
	var repeat_track := TfbMatch.apply(moved_state, "soviet",
		{"type": "partisan-track", "unitId": id, "hex": "C34.20", "target": "C33.20"}, game)
	expect.call(not repeat_track.ok and str(repeat_track.get("errorCode", "")) == "tfb:partisan-track-used",
		"TFB §3.7b · 每支游击队每阶段只能铺设一次小径")
	var bad_route := TfbMatch.apply(moved_state, "soviet",
		{"type": "partisan-track", "unitId": other_id, "hex": "C36.19", "target": "C35.18"}, game)
	expect.call(not bad_route.ok and str(bad_route.get("errorCode", "")) == "tfb:partisan-track-route",
		"TFB §3.7b · 小径只能铺在起始格或本阶段经过的格")
	var wrong_side := TfbMatch.apply(moved_state, "axis",
		{"type": "remove-partisan-track", "hex": "C35.20"}, game)
	expect.call(not wrong_side.ok, "TFB §3.7b · 轴方不能移除游击队小径")
	var removed := TfbMatch.apply(moved_state, "soviet",
		{"type": "remove-partisan-track", "hex": "C35.20"}, game)
	expect.call(removed.ok and not moved_state.partisanTracks.has("C35.20"),
		"TFB §3.7b · 苏方可主动移除游击队小径")

	var air_state := _tfb_partisan_state(base)
	air_state.units[id]["hex"] = "C36.22"
	var air_opts: Dictionary = TfbMatch.standard_options(air_state, "soviet", game)
	var has_air_target := false
	var partisan_view: Variant = air_opts.get("partisanActions", {})
	if partisan_view is Dictionary:
		for row: Variant in (partisan_view as Dictionary).get("units", []):
			if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
				for target: Variant in (row as Dictionary).get("targets", []):
					if target is Dictionary and str((target as Dictionary).get("kind", "")) == "airbase" \
							and str((target as Dictionary).get("hex", "")) == "C36.21":
						has_air_target = true
	expect.call(has_air_target, "TFB L3 投影 · 邻接轴心机场的游击队暴露破坏目标")
	var before_air := _partisan_air_total(TfbMatch, air_state)
	var air_act := TfbMatch.apply(air_state, "soviet",
		{"type": "partisan-activity", "unitId": id, "kind": "airbase", "hex": "C36.21"}, game)
	var air_log: Array = air_state.partisanActivity.get("log", []) if air_state.get("partisanActivity") is Dictionary else []
	var air_die := int((air_log.back() as Dictionary).get("die", 0)) if not air_log.is_empty() else 0
	var after_air := _partisan_air_total(TfbMatch, air_state)
	var expected_loss := 1 if air_die >= 5 else 0
	expect.call(air_act.ok and air_die >= 1 and after_air == before_air - expected_loss,
		"TFB §3.7c · 邻机场掷骰 5-6 随机毁 1 个空军步（掷 %d）" % air_die)
	var air_repeat := TfbMatch.apply(air_state, "soviet",
		{"type": "partisan-activity", "unitId": id, "kind": "airbase", "hex": "C36.21"}, game)
	expect.call(not air_repeat.ok and str(air_repeat.get("errorCode", "")) == "tfb:partisan-acted",
		"TFB §3.7c · 每支游击队每移动阶段只能影响一处目标")
	air_state.units[other_id]["hex"] = "C36.22"
	var air_other := TfbMatch.apply(air_state, "soviet",
		{"type": "partisan-activity", "unitId": other_id, "kind": "airbase", "hex": "C36.21"}, game)
	expect.call(not air_other.ok and str(air_other.get("errorCode", "")) == "tfb:partisan-target-used",
		"TFB §3.7c · 具体机场每移动阶段只能被游击队影响一次")

	var inactive_state := _tfb_partisan_state(base)
	inactive_state.units[other_id]["active"] = false
	var inactive_act := TfbMatch.apply(inactive_state, "soviet",
		{"type": "partisan-activity", "unitId": other_id, "kind": "airbase", "hex": "C36.21"}, game)
	expect.call(not inactive_act.ok and str(inactive_act.get("errorCode", "")) == "tfb:partisan-inactive",
		"TFB §3.7a · 未激活游击队不能执行破坏活动")

	var sup_state := _tfb_partisan_state(base)
	var dump_id := Board.dump_id("axis", "C35.21")
	sup_state.dumps[dump_id] = {"side": "axis", "location": "hex", "hex": "C35.21", "tokens": 28}
	var sup_act := TfbMatch.apply(sup_state, "soviet",
		{"type": "partisan-activity", "unitId": id, "kind": "supply", "hex": "C35.21"}, game)
	var sup_log: Array = sup_state.partisanActivity.get("log", []) if sup_state.get("partisanActivity") is Dictionary else []
	var sup_die := int((sup_log.back() as Dictionary).get("die", 0)) if not sup_log.is_empty() else 0
	var tokens_left := int(sup_state.dumps[dump_id].get("tokens", 0))
	expect.call(sup_act.ok and sup_die >= 1 and tokens_left == (24 if sup_die >= 5 else 28),
		"TFB §3.7c · 邻补给堆掷骰 5-6 毁 25%% 整 SP（7SP 掷 %d 剩 %d T）" % [sup_die, tokens_left])

	var rail_state := _tfb_partisan_state(base)
	var rail_hex := ""
	for raw_hex: Variant in game.data.board.hexes:
		var hx := str(raw_hex)
		if TfbMatch._in_play(game, hx) and TfbMatch._hex_has_rail(game.data.board, hx):
			rail_hex = hx
			break
	expect.call(rail_hex != "", "TFB 05 · 存在可被游击队破坏的铁路格")
	if rail_hex != "":
		rail_state.units[id]["hex"] = rail_hex
		var rail_act := TfbMatch.apply(rail_state, "soviet",
			{"type": "partisan-activity", "unitId": id, "kind": "rail", "hex": rail_hex}, game)
		var rail_log: Array = rail_state.partisanActivity.get("log", []) if rail_state.get("partisanActivity") is Dictionary else []
		var rail_die := int((rail_log.back() as Dictionary).get("die", 0)) if not rail_log.is_empty() else 0
		var has_marker := false
		for raw_marker: Variant in rail_state.get("partisanMarkers", []):
			if raw_marker is Dictionary and str((raw_marker as Dictionary).get("hex", "")) == rail_hex:
				has_marker = true
		expect.call(rail_act.ok and rail_die >= 1 and has_marker == (rail_die >= 4),
			"TFB §3.7c · 占铁路格掷骰 4-6 放置阻绝标记（掷 %d）" % rail_die)

	var tb_state := _tfb_partisan_state(base)
	var axis_probe := {"id": "probe-axis", "ref": "", "side": "axis", "mobility": "leg", "hex": "C34.19"}
	var tb_cost_0: Variant = TfbMatch._board(game).cost.call(tb_state, axis_probe, "C34.19", "C34.20")
	tb_state["partisanMarkers"] = [{"kind": "interdiction", "hex": "C34.20", "side": "soviet"}]
	var tb_cost_1: Variant = TfbMatch._board(game).cost.call(tb_state, axis_probe, "C34.19", "C34.20")
	expect.call(tb_cost_0 != null and tb_cost_1 != null \
			and is_equal_approx(float(tb_cost_1), float(tb_cost_0) + 1.0),
		"TFB 勘误 · Interdiction 等同 Trainbusting，轴军进入区域 +1 MP")
	expect.call(TfbMatch.partisan_options(_tfb_partisan_state(base), "axis", game).is_empty(),
		"TFB L3 投影 · 轴方不显示游击队控件数据")


static func _tfb_partisan_rules_ext(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var Partisans := preload("res://works/tfb/rules/partisans.gd")
	var CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
	var HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
	var OverrunActions := preload("res://scripts/rules/series/actions/overrun_actions.gd")
	var Zoc := preload("res://scripts/rules/series/zoc.gd")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB §3.7 扩展 · 剧本 5 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state.duplicate(true)
	var id := "05-partisan-army:partisan:2"
	var other_id := "05-partisan-army:partisan:3"
	var partisan: Dictionary = base.units[id]
	expect.call(bool(partisan.get("combatSupplyFree", false)) \
			and CombatSupply.attack_supply_cost(partisan) == 0,
		"TFB §3.7c · 游击队始终处于 Combat Supply（攻方免补给成本）")
	expect.call(TfbMatch._always_in_trace(base, game, partisan),
		"TFB §3.7c · 游击队始终处于 Trace Supply")
	var katy := {"side": "soviet", "ref": "Sov 2 Gd Katy Div"}
	expect.call(not Partisans.is_soviet_infantry_division(katy,
			{"type": "Div", "combat_category": "arty", "name": "Sov 2 Gd Katy Div"}),
		"TFB §3.7c · 火箭炮兵师不视为可吸收补员的步兵师")
	expect.call(Partisans.is_soviet_infantry_division({"side": "soviet", "ref": "Sov 7 Estonian Div"},
			{"type": "Div", "combat_category": "other", "name": "Sov 7 Estonian Div"}),
		"TFB §3.7c · 非 Rifle 称号的步兵师仍可吸收补员")

	var sec_ref := ""
	for raw_ref: Variant in game.data.counters:
		var low := str(raw_ref).to_lower()
		if low.contains("security") or low.contains("polizei"):
			sec_ref = str(raw_ref)
			break
	expect.call(sec_ref != "", "TFB §3.7d · 数据含 Axis Security/Police 单位")
	var far_hex := ""
	var sov_combat_hex := ""
	for raw_id: Variant in base.units:
		var u: Dictionary = base.units[raw_id]
		if str(u.get("side", "")) != "soviet" or Partisans.is_unit(u, TfbMatch._unit_profile(game, u)):
			continue
		var cat := str(TfbMatch._unit_profile(game, u).get("combat_category", ""))
		if cat in ["marker", "air", "hq", "transport"]:
			continue
		sov_combat_hex = str(u.get("hex", ""))
		break
	if sec_ref != "":
		for raw_hex: Variant in game.data.board.hexes:
			var hx := str(raw_hex)
			if not TfbMatch._in_play(game, hx):
				continue
			var probe := {"id": "probe-sec", "ref": sec_ref, "side": "axis", "hex": hx, "steps": 1}
			if TfbMatch._always_in_trace(base, game, probe):
				far_hex = hx
				break
	expect.call(sec_ref != "" and far_hex != "" and sov_combat_hex != "",
		"TFB §3.7d · 后方 Security/Police 可处于常态 Trace")
	if sec_ref != "" and far_hex != "":
		var sec_far := {"id": "probe-sec", "ref": sec_ref, "side": "axis", "hex": far_hex, "steps": 1}
		var sec_near := sec_far.duplicate(true)
		sec_near["hex"] = sov_combat_hex
		expect.call(TfbMatch._always_in_trace(base, game, sec_far) \
				and not TfbMatch._always_in_trace(base, game, sec_near),
			"TFB §3.7d · Security/Police 距苏军战斗单位 5 格内不再常态 Trace")
		var setup := {"attackers": [sec_far], "defenders": [partisan]}
		expect.call(TfbMatch._partisan_combat_modifier(setup, game) == 3 \
				and TfbMatch._partisan_attack_supply_free(sec_far, [partisan], game),
			"TFB §3.7d · Security/Police 攻游击队 +3 DRM 且不花 SP")
		var other_axis := {"id": "probe-axis", "ref": "Ge Korpsabteilung E Div", "side": "axis", "hex": far_hex, "steps": 1}
		expect.call(TfbMatch._partisan_combat_modifier({"attackers": [other_axis], "defenders": [partisan]}, game) == 0 \
				and not TfbMatch._partisan_attack_supply_free(other_axis, [partisan], game),
			"TFB §3.7d · 非 Security/Police 攻击游击队无 +3 DRM 或不免费")

	var disruptive: Dictionary = TfbMatch._disruptive_zoc(base, game)
	expect.call(disruptive.has("C34.20"), "TFB §3.7c · 邻 Hills/Woods/Swamp 的游击队施加 Disruptive ZOC")
	var without: Dictionary = base.duplicate(true)
	for raw_uid: Variant in base.units.keys():
		var uid := str(raw_uid)
		if Partisans.is_unit(without.units.get(uid, {}), TfbMatch._unit_profile(game, without.units.get(uid, {}))):
			without.units.erase(uid)
	var axis_probe := {"id": "probe-axis", "ref": "", "side": "axis", "mobility": "leg", "hex": "C34.19"}
	var cost_plain: Variant = TfbMatch._board(game).cost.call(without, axis_probe, "C34.19", "C34.20")
	var cost_disrupted: Variant = TfbMatch._board(game).cost.call(base, axis_probe, "C34.19", "C34.20")
	expect.call(cost_plain is float and cost_disrupted is float \
			and is_equal_approx(float(cost_disrupted), float(cost_plain) + 1.0),
		"TFB §3.7c · 轴军进入 Disruptive ZOC 格 +1 MP")
	var supply_ctx: Dictionary = TfbMatch._supply_context(base, "axis", game, game.data.board, [], [], [])
	expect.call(supply_ctx.get("traceCost").call("C34.19", "C34.20", "leg") == null \
			and supply_ctx.get("traceCost").call("C34.20", "C34.19", "leg") == null,
		"TFB §3.7c · 游击队扰乱 ZOC 阻断 Axis 补给 Trace（进入与离开）")

	var rb_state := _tfb_partisan_state(base)
	var div_id := ""
	for raw_uid: Variant in rb_state.units:
		var uid := str(raw_uid)
		if str(rb_state.units[uid].get("ref", "")) == "Sov 106 Rifle Div":
			div_id = uid
			break
	expect.call(div_id != "", "TFB §3.7c · 剧本内存在苏联步兵师可吸收游击队补员")
	if div_id != "":
		rb_state.units[div_id]["hex"] = "C35.19"
		rb_state.units[div_id]["stepsLost"] = 1
		rb_state.units[div_id]["reduced"] = false
		rb_state.units[div_id]["movementSupported"] = true
		rb_state.units[div_id]["allowance"] = 4.0
		var rb_opts: Dictionary = TfbMatch.partisan_options(rb_state, "soviet", game)
		var has_rebuild := false
		for raw_rb: Variant in rb_opts.get("rebuilds", []):
			if raw_rb is Dictionary and str((raw_rb as Dictionary).get("partisanId", "")) == id \
					and str((raw_rb as Dictionary).get("divisionId", "")) == div_id:
				has_rebuild = true
		expect.call(has_rebuild, "TFB §3.7c · 作品层投影给出相邻步兵师补员候选")
		var target_hex := ""
		for raw_neighbor: Variant in game.data.board.neighbors.get("C35.19", []):
			var hx := str(raw_neighbor)
			if not TfbMatch._in_play(game, hx):
				continue
			var occupied := false
			for raw_unit: Variant in rb_state.units.values():
				if raw_unit is Dictionary and str((raw_unit as Dictionary).get("hex", "")) == hx:
					occupied = true
					break
			if occupied:
				continue
			var step: Variant = TfbMatch._standard_context(rb_state, "soviet", game).board.cost.call(
				"C35.19", hx, "leg")
			if (step is int or step is float) and float(step) <= 3.0:
				target_hex = hx
				break
		if target_hex != "":
			rb_state.units["test-axis-overrun"] = {"id": "test-axis-overrun", "ref": "Ge Korpsabteilung E Div",
				"side": "axis", "hex": target_hex, "combat": true, "attackCapable": true, "mode": "combat",
				"mobility": "leg", "printedRe": 4.0, "steps": 4, "stepsLost": 0}
		Turn.snapshot_origins(rb_state)
		var overrun_ready := false
		if target_hex != "":
			var before_over := OverrunActions.options(TfbMatch._standard_context(rb_state, "soviet", game), target_hex)
			if before_over.ok and before_over.value.byOrigin.get("C35.19") is Array:
				for raw_row: Variant in before_over.value.byOrigin.get("C35.19"):
					if raw_row is Dictionary and str((raw_row as Dictionary).get("id", "")) == div_id:
						overrun_ready = true
			expect.call(overrun_ready, "TFB §3.7c · 吸收前受损步兵师进入突袭候选")
		var picked_ref := str(rb_state.units[id].get("ref", ""))
		var rebuilt := TfbMatch.apply(rb_state, "soviet",
			{"type": "partisan-rebuild", "unitId": id, "divisionId": div_id}, game)
		var pool: Array = rb_state.get("partisanPool", []) if rb_state.get("partisanPool") is Array else []
		expect.call(rebuilt.ok and not rb_state.units.has(id) \
				and int(rb_state.units[div_id].get("stepsLost", -1)) == 0 \
				and rb_state.units[div_id].get("movementSupported", true) == false \
				and pool.has(picked_ref),
			"TFB §3.7c · 游击队回池重建相邻步兵师 1 步并锁定该师移动")
		var locked_move := TfbMatch.apply(rb_state, "soviet",
			{"type": "move-ground", "unitId": div_id, "target": "C35.18"}, game)
		expect.call(not locked_move.ok and str(locked_move.get("errorCode", "")) == "tfb:partisan-rebuild-lock",
			"TFB §3.7c · 吸收补员的步兵师本移动阶段不能移动")
		if overrun_ready and target_hex != "":
			var after_ctx := TfbMatch._standard_context(rb_state, "soviet", game)
			var after_over := OverrunActions.options(after_ctx, target_hex)
			var after_listed := false
			if after_over.ok and after_over.value.byOrigin.get("C35.19") is Array:
				for raw_row: Variant in after_over.value.byOrigin.get("C35.19"):
					if raw_row is Dictionary and str((raw_row as Dictionary).get("id", "")) == div_id:
						after_listed = true
			expect.call(after_over.ok and not after_listed,
				"TFB §3.7c · 吸收补员的步兵师不再进入突袭候选")
			var blocked_overrun := OverrunActions.declare(after_ctx, [div_id], target_hex)
			expect.call(not blocked_overrun.ok and str(blocked_overrun.get("errorCode", "")) == "series:combat-attacker",
				"TFB §3.7c · 吸收补员的步兵师本移动阶段不能突袭")

		var moved_ok := false
		var moved_state: Dictionary = {}
		for raw_from: Variant in game.data.board.neighbors.get("C35.19", []):
			var from_hex := str(raw_from)
			if not TfbMatch._in_play(game, from_hex):
				continue
			var trial := _tfb_partisan_state(base)
			var from_free := true
			for raw_unit: Variant in trial.units.values():
				if raw_unit is Dictionary and str((raw_unit as Dictionary).get("hex", "")) == from_hex:
					from_free = false
					break
			if not from_free:
				continue
			trial.units[div_id]["hex"] = from_hex
			trial.units[div_id]["stepsLost"] = 1
			trial.units[div_id]["reduced"] = false
			trial.units[div_id]["movementSupported"] = true
			Turn.snapshot_origins(trial)
			var moved := TfbMatch.apply(trial, "soviet",
				{"type": "move-ground", "unitId": div_id, "target": "C35.19"}, game)
			if moved.ok:
				moved_state = trial
				moved_ok = true
				break
		expect.call(moved_ok, "TFB §3.7c · 可构造已移动且与游击队相邻的受损步兵师")
		if moved_ok:
			var moved_opts: Dictionary = TfbMatch.partisan_options(moved_state, "soviet", game)
			var moved_listed := false
			for raw_mrb: Variant in moved_opts.get("rebuilds", []):
				if raw_mrb is Dictionary and str((raw_mrb as Dictionary).get("divisionId", "")) == div_id:
					moved_listed = true
			expect.call(not moved_listed, "TFB §3.7c · 本移动阶段已移动的步兵师不列入吸收候选")
			var moved_absorb := TfbMatch.apply(moved_state, "soviet",
				{"type": "partisan-rebuild", "unitId": id, "divisionId": div_id}, game)
			expect.call(not moved_absorb.ok and str(moved_absorb.get("errorCode", "")) == "tfb:partisan-rebuild-moved",
				"TFB §3.7c · 已移动的步兵师不能在同一移动阶段吸收游击队补员")
		var spent_absorb_state := _tfb_partisan_state(base)
		spent_absorb_state.units[div_id]["hex"] = "C35.19"
		spent_absorb_state.units[div_id]["stepsLost"] = 1
		spent_absorb_state.units[div_id]["movementSupported"] = true
		spent_absorb_state["spent"] = {div_id: 1.0}
		var spent_absorb := TfbMatch.apply(spent_absorb_state, "soviet",
			{"type": "partisan-rebuild", "unitId": id, "divisionId": div_id}, game)
		expect.call(not spent_absorb.ok and str(spent_absorb.get("errorCode", "")) == "tfb:partisan-rebuild-moved",
			"TFB §3.7c · 本移动阶段已耗用（突袭/炮击）的步兵师同样不能吸收补员")

	var disp_state := _tfb_partisan_state(base)
	disp_state.units[other_id]["active"] = false
	var axis_id := ""
	for raw_uid: Variant in disp_state.units:
		var uid := str(raw_uid)
		if str(disp_state.units[uid].get("side", "")) == "axis" \
				and str(disp_state.units[uid].get("ref", "")) == "Ge Korpsabteilung E Div":
			axis_id = uid
			break
	if axis_id != "":
		var old_hex := str(disp_state.units[other_id].get("hex", ""))
		disp_state.units[axis_id]["hex"] = old_hex
		var axis_hexes := {}
		for raw_axis: Variant in disp_state.units.values():
			if raw_axis is Dictionary and str((raw_axis as Dictionary).get("side", "")) == "axis" \
					and str((raw_axis as Dictionary).get("hex", "")) != "":
				axis_hexes[str((raw_axis as Dictionary).get("hex", ""))] = true
		var axis_zoc := {}
		for raw_zoc: Variant in Zoc.enemy_zoc(disp_state.units, "soviet", game.data.board.neighbors):
			axis_zoc[str(raw_zoc)] = true
		TfbMatch._displace_inactive_partisans(disp_state, game)
		var moved_hex := str(disp_state.units[other_id].get("hex", ""))
		expect.call(moved_hex != old_hex and HexGrid.distance(old_hex, moved_hex) == 2,
			"TFB §3.7a · 轴军进入未激活游击队格时游击队立即位移 2 格")
		expect.call(Partisans.displacement_legal(game.data.board, moved_hex, axis_hexes, axis_zoc),
			"TFB §3.7a · 位移落点须为无道路/铁路的 Light/Heavy Woods 或 Swamp，且无轴军/EZOC")
		var strict_old := ""
		var strict_game := {}
		for panel: String in ["A", "B", "C", "D"]:
			strict_game = {"data": game.data, "runtime": {"bounds": {"panel": panel,
				"minCol": 0, "maxCol": 999, "minRow": 0, "maxRow": 999}}}
			for raw_candidate: Variant in game.data.board.hexes.keys():
				var candidate := str(raw_candidate)
				if not TfbMatch._in_play(strict_game, candidate):
					continue
				var first_bad := ""
				var has_legal := false
				for raw_to: Variant in TfbMatch._hexes_at_distance(strict_game, candidate, 2):
					var to := str(raw_to)
					if Partisans.displacement_legal(game.data.board, to, {candidate: true}, {}):
						has_legal = true
					elif first_bad == "":
						first_bad = to
				if first_bad != "" and has_legal:
					strict_old = candidate
					break
			if strict_old != "":
				break
		expect.call(strict_old != "", "TFB §3.7a · 可构造最近候选格不合法的位移夹具")
		if strict_old != "":
			var probe: Dictionary = disp_state.duplicate(true)
			probe["kind"] = "playing"
			probe["units"] = {
				"probe_partisan": {"id": "probe_partisan", "side": "soviet",
					"ref": "Soviet Partisan", "hex": strict_old, "active": false},
				"probe_axis": {"id": "probe_axis", "side": "axis",
					"ref": "Ge Korpsabteilung E Div", "hex": strict_old}}
			TfbMatch._displace_inactive_partisans(probe, strict_game)
			var probe_to := str(probe.units["probe_partisan"].get("hex", ""))
			expect.call(probe_to != strict_old
				and Partisans.displacement_legal(game.data.board, probe_to, {strict_old: true}, {}),
				"TFB §3.7a · 最近候选格不合法时继续寻找合法的林/沼落点")


static func _tfb_rear_area_rules(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var RearArea := preload("res://works/tfb/rules/rear_area.gd")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB §2.4h · 剧本 05 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var state: Dictionary = game.record.state.duplicate(true)
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	state["spent"] = {}
	Turn.snapshot_origins(state)
	var police_id := ""
	var sov_id := ""
	var normal_id := ""
	for raw_uid: Variant in state.units:
		var uid := str(raw_uid)
		match str(state.units[uid].get("ref", "")):
			"Hun 58 Police Rgt":
				police_id = uid
			"Sov 106 Rifle Div":
				sov_id = uid
			"Ge Korpsabteilung E Div":
				normal_id = uid
	expect.call(police_id != "" and sov_id != "" and normal_id != "",
		"TFB §2.4h · 剧本 05 含警察团、苏军步兵师与普通轴心师")
	if police_id == "" or sov_id == "" or normal_id == "":
		return
	var police: Dictionary = state.units[police_id]
	expect.call(RearArea.is_rear_area(police, TfbMatch._unit_profile(game, police)),
		"TFB §2.4h · 匈牙利警察团属于后方区域单位")
	var normal: Dictionary = state.units[normal_id]
	expect.call(not RearArea.is_rear_area(normal, TfbMatch._unit_profile(game, normal)),
		"TFB §2.4h · 普通步兵师不属于后方区域单位")
	var sov_hex := str(state.units[sov_id].get("hex", ""))
	var neighbors: Dictionary = game.data.board.neighbors
	var adj := ""
	var staging := ""
	for candidate: Variant in neighbors.get(sov_hex, []):
		var cand := str(candidate)
		if not TfbMatch._in_play(game, cand):
			continue
		for raw_stage: Variant in neighbors.get(cand, []):
			var stage := str(raw_stage)
			if stage != sov_hex and TfbMatch._in_play(game, stage) \
					and not (neighbors.get(sov_hex, []) as Array).has(stage):
				adj = cand
				staging = stage
				break
		if adj != "":
			break
	expect.call(adj != "" and staging != "", "TFB §2.4h · 找到苏军相邻格与其后方两格出发位")
	if adj == "" or staging == "":
		return
	var board: Dictionary = TfbMatch._board(game)
	expect.call(bool(board.entryRefusal.call(state, police, adj)),
		"TFB §2.4h · 后方区域单位禁止主动进入苏军可攻击战斗单位相邻格")
	expect.call(not bool(board.entryRefusal.call(state, normal, adj)),
		"TFB §2.4h · 普通单位仍可进入该相邻格")
	police["hex"] = staging
	normal["hex"] = staging
	var planned := TfbMatch.plan_movement(state, "axis", police_id, game)
	expect.call(planned.ok and not (planned.value.paths as Dictionary).has(adj),
		"TFB §2.4h · 普通地面移动路径不含苏军战斗单位相邻格")
	var blocked_move := TfbMatch.apply(state, "axis",
		{"type": "move-ground", "unitId": police_id, "target": adj}, game)
	expect.call(not blocked_move.ok and str(blocked_move.get("errorCode", "")) == "move:destination",
		"TFB §2.4h · 后方区域单位 move-ground 进入相邻格被拒绝")
	var ctx: Dictionary = TfbMatch._standard_context(state, "axis", game)
	expect.call(ctx.get("overrunRefusal").call(police, adj) == true \
			and ctx.get("overrunRefusal").call(normal, adj) == false,
		"TFB §2.4h · 禁止后方区域单位参与突袭（普通单位不受限）")


static func _tfb_allied_restrictions(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var Allies := preload("res://works/tfb/rules/allies.gd")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 1977)
	expect.call(opened.ok, "TFB §2.5 · 剧本 05 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var bounds: Variant = game.runtime.get("bounds", {})
	if bounds is Dictionary:
		(bounds as Dictionary)["maxRow"] = 28
	var state: Dictionary = game.record.state.duplicate(true)
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("axis")
	state.cursor.phase = Phase.MOVEMENT
	state.cursor.phasing = "axis"
	state["spent"] = {}
	if not state.get("weather", null) is Dictionary:
		state["weather"] = {}
	state.weather["flight"] = "normal"
	Turn.snapshot_origins(state)
	var police_id := ""
	var normal_id := ""
	var sov_hq_id := ""
	var sov_hq_hex := ""
	for raw_uid: Variant in state.units:
		var uid := str(raw_uid)
		var unit: Dictionary = state.units[uid]
		match str(unit.get("ref", "")):
			"Hun 58 Police Rgt":
				police_id = uid
			"Ge Korpsabteilung E Div":
				normal_id = uid
		if sov_hq_id == "" and str(unit.get("side", "")) == "soviet" \
				and bool(unit.get("combat", false)) and not bool(unit.get("attackCapable", false)):
			sov_hq_id = uid
			sov_hq_hex = str(unit.get("hex", ""))
	expect.call(police_id != "" and normal_id != "" and sov_hq_id != "",
		"TFB §2.5b · 剧本 05 含匈牙利单位、普通德军与非攻击型苏军战斗单位")
	if police_id == "" or normal_id == "" or sov_hq_id == "":
		return
	var police: Dictionary = state.units[police_id]
	var normal: Dictionary = state.units[normal_id]
	normal["hex"] = "C38.26"
	police["hex"] = "C38.26"
	# §2.5b 邻接：苏军 HQ 非攻击型，后方区域规则原本不拦；匈牙利限制仍应拦。
	state.units[sov_hq_id]["hex"] = "C38.28"
	var board: Dictionary = TfbMatch._board(game)
	expect.call(bool(board.entryRefusal.call(state, police, "C38.27")),
		"TFB §2.5b · 匈牙利地面单位不得移近任意苏军战斗单位（含不可攻击 HQ）")
	expect.call(not bool(board.entryRefusal.call(state, normal, "C38.27")),
		"TFB §2.5b · 普通德军不受苏军 HQ 邻接限制")
	# §2.5b 限制区：C38.28 位于 C 图 27 行以北。
	state.units[sov_hq_id]["hex"] = sov_hq_hex
	police["hex"] = "C38.27"
	expect.call(bool(board.entryRefusal.call(state, police, "C38.28")),
		"TFB §2.5b · 匈牙利地面单位不得进入 C 图 27 行以北限制区")
	expect.call(not bool(board.entryRefusal.call(state, normal, "C38.28")),
		"TFB §2.5b · 非匈牙利地面单位可进入限制区")
	var blocked := TfbMatch.apply(state, "axis",
		{"type": "move-ground", "unitId": police_id, "target": "C38.28"}, game)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "move:destination",
		"TFB §2.5b · move-ground 进入限制区被拒")
	# §2.5a 立陶宛边境：初始化与激活接线。
	var lith: Dictionary = {"id": "lith:test", "side": "axis", "hex": "A35.28",
		"ref": "Lith 1 Border Rgt", "combat": true, "attackCapable": true, "mode": "combat"}
	state.units["lith:test"] = lith
	state["lithuanianSetup"] = {"lith:test": "A35.28"}
	state["lithuanianActivation"] = {"all": false, "units": {}}
	expect.call(bool(board.entryRefusal.call(state, lith, "A35.27")),
		"TFB §2.5a · 未激活立陶宛边境团普通移动被拒")
	state.units[sov_hq_id]["hex"] = "A33.28"
	Allies.refresh_lithuanian_activation(state, game.data.board)
	expect.call(Allies.lithuanian_activated(state, lith)
		and not bool(board.entryRefusal.call(state, lith, "A35.27")),
		"TFB §2.5a · 苏军进入 5 格内后立陶宛边境团可移动")
	# §2.5b 匈牙利空军：基地与任务格均须在限制区内（巡逻区可越出）。
	state.units.erase("lith:test")
	var template := ""
	for raw_plane: Variant in state.aircraft:
		if str(state.aircraft[raw_plane].get("side", "")) == "axis":
			template = str(raw_plane)
			break
	expect.call(template != "", "TFB §2.5b · 剧本 05 含轴心飞机模板")
	if template == "":
		return
	var plane: Dictionary = state.aircraft[template].duplicate(true)
	plane["id"] = "test:hun:air"
	plane["ref"] = "Hun Bf.109G"
	plane["definitionId"] = "Hun Bf.109G"
	plane["hex"] = "D9.20"
	plane["box"] = ""
	plane["active"] = true
	plane["steps"] = 1
	plane["reduced"] = false
	state.aircraft["test:hun:air"] = plane
	var ctx: Dictionary = TfbMatch._standard_context(state, "axis", game)
	var ok_facts: Variant = ctx.missionRefusal.call({"side": "axis", "kind": "barrage",
		"aircraftIds": ["test:hun:air"], "target": "D10.20"})
	expect.call(ok_facts == null, "TFB §2.5b · 匈牙利飞机基地与任务格均在限制区内可执行任务")
	var bad_target: Variant = ctx.missionRefusal.call({"side": "axis", "kind": "barrage",
		"aircraftIds": ["test:hun:air"], "target": "C38.20"})
	expect.call(bad_target is Dictionary and str((bad_target as Dictionary).get("code", "")) == "tfb:hungarian-air",
		"TFB §2.5b · 匈牙利飞机任务格在限制区外被拒")
	state.aircraft["test:hun:air"]["hex"] = "C38.20"
	var ctx_bad_base: Dictionary = TfbMatch._standard_context(state, "axis", game)
	var bad_base: Variant = ctx_bad_base.missionRefusal.call({"side": "axis", "kind": "barrage",
		"aircraftIds": ["test:hun:air"], "target": "D10.20"})
	expect.call(bad_base is Dictionary and str((bad_base as Dictionary).get("code", "")) == "tfb:hungarian-air",
		"TFB §2.5b · 匈牙利飞机基地位于限制区外被拒")
	var refit: Variant = ctx_bad_base.missionRefusal.call({"side": "axis", "kind": "refit",
		"aircraftIds": ["test:hun:air"], "target": ""})
	expect.call(refit == null, "TFB §2.5b · 整备/拦截不受空军限制区约束")


static func _tfb_partisan_victory(expect: Callable) -> void:
	var TfbMatch := preload("res://works/tfb/runtime/match.gd")
	var TfbProj := preload("res://works/tfb/view/series_projection.gd")
	var opened: Dictionary = TfbMatch.open("05-partisan-army", 1977)
	expect.call(opened.ok, "剧本 5 终局 · TFB 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state.duplicate(true)
	var baseline: Dictionary = base.get("vpBaseline", {}) if base.get("vpBaseline") is Dictionary else {}
	expect.call((baseline.get("germanRegiments", []) as Array).size() == 6
		and (baseline.get("germanAircraft", []) as Array).size() == 3
		and (baseline.get("partisans", []) as Array).size() == 6
		and (baseline.get("cavalryDivisions", []) as Array).size() == 5,
		"剧本 5 终局 · 开局记录德军团级/空军、游击队与苏联骑兵师基线")

	var soviet_state: Dictionary = base.duplicate(true)
	var gorodok: String = TfbMatch._hex(game, "C41.17")
	var air_hit := false
	for raw_id: Variant in soviet_state.aircraft:
		var plane: Dictionary = soviet_state.aircraft[raw_id]
		if str(plane.get("ref", "")).contains("Ju.87D"):
			plane["steps"] = 1
			plane["reduced"] = true
			air_hit = true
			break
	var regiment_hit := false
	for raw_id: Variant in soviet_state.units:
		var unit: Dictionary = soviet_state.units[raw_id]
		if str(unit.get("ref", "")) == "Ge 3.SS Polizei Rgt":
			unit["steps"] = 1
			unit["stepsLost"] = 1
			regiment_hit = true
			break
	for raw_id: Variant in soviet_state.units:
		var unit: Dictionary = soviet_state.units[raw_id]
		if str(unit.get("hex", "")) == gorodok and str(unit.get("side", "")) == "axis":
			unit["hex"] = "C41.16"
	var entered := false
	for raw_id: Variant in soviet_state.units:
		var unit: Dictionary = soviet_state.units[raw_id]
		if str(unit.get("side", "")) == "soviet":
			unit["hex"] = gorodok
			entered = true
			break
	expect.call(air_hit and regiment_hit and entered, "剧本 5 终局 · 苏军胜夹具可构造")
	var settled: Dictionary = TfbMatch._settle_terminal(soviet_state, game)
	var scored: Dictionary = soviet_state.get("victory", {}) if soviet_state.get("victory") is Dictionary else {}
	expect.call(settled.ok and str(soviet_state.get("outcome", "")) == "soviet"
		and float(scored.get("sovietVP", -1.0)) == 2.0 and float(scored.get("axisVP", -1.0)) == 0.0
		and float(scored.get("netVP", 0.0)) == 2.0,
		"剧本 5 终局 · 占领 Gorodok(1) + 德军空军步损(0.5) + 团级步损(0.5) 判苏军胜")
	var projected: Dictionary = TfbProj.project({"phase": "cleanup", "actor": "soviet"}, soviet_state)
	var pv: Dictionary = projected.modules.weather_victory.victory
	expect.call(str(pv.get("status", "")) == "对局结束：苏军胜利"
		and str(pv.get("scoreText", "")).contains("苏军 2 : 德军 0")
		and (pv.get("rows", []) as Array).size() == 6,
		"剧本 5 终局 · 共享胜负面板显示终局状态、比分与分项")

	var axis_state: Dictionary = base.duplicate(true)
	var dead: Array = axis_state.get("deadPile", []) if axis_state.get("deadPile") is Array else []
	var removed_partisans := 0
	var removed_cavalry := 0
	for raw_id: Variant in axis_state.units.keys():
		var unit: Dictionary = axis_state.units[raw_id]
		var ref := str(unit.get("ref", ""))
		var profile: Dictionary = game.data.counters.get(ref, {}).get("definition", {})
		var is_partisan := ref.to_lower().contains("partisan") \
			or str(profile.get("type", "")).to_lower().contains("partisan")
		var is_cavalry := str(profile.get("type", "")) == "Cav Div"
		if removed_partisans < 2 and is_partisan:
			var fallen: Dictionary = unit.duplicate(true)
			fallen["id"] = str(raw_id)
			dead.append(fallen)
			axis_state.units.erase(raw_id)
			removed_partisans += 1
		elif removed_cavalry == 0 and is_cavalry:
			var fallen: Dictionary = unit.duplicate(true)
			fallen["id"] = str(raw_id)
			dead.append(fallen)
			axis_state.units.erase(raw_id)
			removed_cavalry += 1
	axis_state["deadPile"] = dead
	TfbMatch._settle_terminal(axis_state, game)
	var axis_scored: Dictionary = axis_state.get("victory", {}) if axis_state.get("victory") is Dictionary else {}
	expect.call(removed_partisans == 2 and removed_cavalry == 1
		and str(axis_state.get("outcome", "")) == "axis"
		and float(axis_scored.get("axisVP", -1.0)) == 2.0
		and float(axis_scored.get("sovietVP", -1.0)) == 0.0,
		"剧本 5 终局 · 轴心 Gorodok(1) + 2 游击队(0.5) + 1 骑兵师(0.5) 判德军胜")

	var cut: Dictionary = TfbMatch.open("05-partisan-army", 1977).value
	var supply: Dictionary = cut.data.setup.get("supply", {}) if cut.data.setup.get("supply") is Dictionary else {}
	supply["axis_supply_sources"] = []
	var cut_state: Dictionary = cut.record.state
	TfbMatch._settle_terminal(cut_state, cut)
	var cut_scored: Dictionary = cut_state.get("victory", {}) if cut_state.get("victory") is Dictionary else {}
	var cut_facts: Dictionary = cut_scored.get("facts", {}) if cut_scored.get("facts") is Dictionary else {}
	expect.call(str(cut_state.get("outcome", "")) == "draw"
		and float(cut_scored.get("sovietVP", -1.0)) == 1.0
		and cut_facts.get("gorodokSovietControlled") == false
		and cut_facts.get("gorodokAxisTrace") == false,
		"剧本 5 终局 · 轴心 Gorodok 断补时苏军得 1 分且净分 1 为平局")

	var supplied: Dictionary = base.duplicate(true)
	var cav_ids: Array = []
	for raw_id: Variant in supplied.units:
		var unit: Dictionary = supplied.units[raw_id]
		var profile: Dictionary = game.data.counters.get(str(unit.get("ref", "")), {}).get("definition", {})
		if str(profile.get("type", "")) == "Cav Div" and str(unit.get("hex", "")) == "C39.17":
			cav_ids.append(str(raw_id))
			if cav_ids.size() == 2:
				break
	var existing_dead: Array = supplied.get("deadPile", []) if supplied.get("deadPile") is Array else []
	existing_dead.append({"id": "existing-dead", "ref": "sentinel"})
	supplied["deadPile"] = existing_dead
	var regiment_rows: Array = baseline.get("germanRegiments", []) if baseline.get("germanRegiments") is Array else []
	var regiment_id := str((regiment_rows[0] as Dictionary).get("id", "")) if not regiment_rows.is_empty() else ""
	var regiment_unit: Dictionary = supplied.units.get(regiment_id, {}) if supplied.units.get(regiment_id) is Dictionary else {}
	regiment_unit["stepsLost"] = 2
	regiment_unit.erase("steps")
	supplied["kind"] = "playing"
	supplied["cursor"] = Phase.player_turn_start("soviet")
	supplied["cursor"]["phase"] = Phase.SUPPLY
	supplied["supplyPhase"] = {"pending": {"kind": "attrition", "hex": "C39.17", "units": cav_ids, "losses": 8}}
	var losses := {}
	for cid: Variant in cav_ids:
		losses[str(cid)] = 4
	var assigned: Dictionary = TfbMatch.apply(supplied, "soviet", {"type": "supply-assign", "losses": losses}, game)
	var dead_ids: Array = []
	for entry: Variant in supplied.get("deadPile", []):
		if entry is Dictionary:
			dead_ids.append(str((entry as Dictionary).get("id", "")))
	expect.call(assigned.ok and cav_ids.size() == 2 and dead_ids.has("existing-dead")
		and dead_ids.has(cav_ids[0]) and dead_ids.has(cav_ids[1])
		and not supplied.has("supplyDeadPile"),
		"剧本 5 终局 · 断补消灭骑兵师并入通规 deadPile 且保留既有阵亡单位")
	TfbMatch._settle_terminal(supplied, game)
	var supplied_scored: Dictionary = supplied.get("victory", {}) if supplied.get("victory") is Dictionary else {}
	var supplied_facts: Dictionary = supplied_scored.get("facts", {}) if supplied_scored.get("facts") is Dictionary else {}
	expect.call(str(supplied.get("outcome", "")) == "axis"
		and float(supplied_scored.get("sovietVP", -1.0)) == 1.0
		and float(supplied_scored.get("axisVP", -1.0)) == 2.0
		and int(supplied_facts.get("cavalryDivisionsDestroyed", 0)) == 2,
		"剧本 5 终局 · 断补消灭两个骑兵师计入轴心 1 分并判德军胜")


static func _move_printed(session: RefCounted, ref: String, mobility: String, outside: String,
		expect: Callable) -> void:
	var view: Dictionary = session.view()
	var by_ref: Array = view.movementUnits.filter(func(unit: Dictionary) -> bool: return unit.ref == ref)
	expect.call(by_ref.size() == 1 and by_ref[0].mobility == mobility, "地面移动 · 核对算子印刷机动类型 %s" % ref)
	if by_ref.size() != 1:
		return
	var unit: Dictionary = by_ref[0]
	var params := {"unitId": unit.id, "target": outside}
	expect.call(_send(session, "move-ground", params).get("errorCode") == "move:destination",
		"地面移动 · 拒绝剧本范围外的目标")
	expect.call(_send(session, "move-ground", params, Phase.other_side(view.actor)).get("errorCode") == "turn:actor",
		"地面移动 · 拒绝对方代下命令")
	var preview: Dictionary = session.dispatch({"kind": "plan-movement", "unitId": unit.id})
	expect.call(preview.ok and not preview.value.paths.is_empty(), "地面移动 · 预览真实地图路径 %s" % preview.get("errorMessage", ""))
	expect.call(session.revision() == view.revision, "地面移动 · 预览与拒绝均不占修订")
	if not preview.ok:
		return
	var occupied := {}
	for piece: Dictionary in view.state.units.values():
		occupied[piece.hex] = true
	var dest := ""
	for hex: String in preview.value.paths:
		if not occupied.has(hex):
			dest = hex
			break
	expect.call(not dest.is_empty(), "地面移动 · 存在可用空格")
	if dest.is_empty():
		return
	params.target = dest
	var moved := _send(session, "move-ground", params)
	expect.call(moved.ok and moved.value.state.units[unit.id].hex == dest,
		"地面移动 · 命令回执与盘面同一格 %s" % moved.get("errorMessage", ""))
	if not moved.ok:
		return
	var last: Dictionary = moved.value.state.groundMoves.back()
	expect.call(last.path == preview.value.paths[dest] and last.cost == preview.value.costs[dest]
		and moved.value.state.rng == view.state.rng, "地面移动 · 提交采用实际路径与 MP，普通移动不耗骰")
	expect.call(_send(session, "move-ground", params).get("errorCode") == "move:unit",
		"地面移动 · 已完成的单位不能再次花费移动力")


static func _smolensk(expect: Callable) -> void:
	var opened := Session.open("smolensk", "00-vitebsk", 1977)
	expect.call(opened.ok, "斯摩棱斯克 · 通用入口装配维捷布斯克")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var request := {"kind": "command", "id": "refit", "revision": 0, "action": {"type": "advance"}}
	expect.call(session.dispatch(request).ok and session.view().phase == Phase.MOVEMENT,
		"斯摩棱斯克 · 教学回合依剧本跳过空增援段")
	expect.call(session.dispatch(request).ok and session.revision() == 1 and session.record().receipts.size() == 1,
		"斯摩棱斯克 · 重复命令不会推进下一阶段")


## 通规标准动作在 TFB 与克里米亚走同一套 L1 规划器（翻面 / 战斗预览）。
static func _standard_actions(expect: Callable) -> void:
	for item: Array in [
		["tfb", preload("res://works/tfb/runtime/match.gd"), "05-partisan-army", "TFB"],
		["crimea", preload("res://works/crimea/runtime/match.gd"), "03-eviction-notice", "克里米亚"],
	]:
		var adapter: GDScript = item[1]
		var opened: Dictionary = adapter.open(item[2], 1977)
		expect.call(opened.ok, "%s · 通规动作测试可装配剧本" % str(item[3]))
		if not opened.ok:
			continue
		var game: Dictionary = opened.value
		var state: Dictionary = game.record.state
		state["kind"] = "playing"
		state["cursor"] = Phase.player_turn_start("axis")
		state["cursor"]["phase"] = Phase.MOVEMENT
		var board: Dictionary = adapter._board(game)
		var by_side := {"axis": [], "soviet": []}
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("hex", "")) != "" and unit.get("combat", false) \
					and unit.get("attackCapable", false):
				(by_side[str(unit.get("side", ""))] as Array).append(str(raw_id))
		expect.call(not by_side.axis.is_empty() and not by_side.soviet.is_empty(),
			"%s · 盘上有可参战单位" % str(item[3]))
		if by_side.axis.is_empty() or by_side.soviet.is_empty():
			continue
		var attacker: Dictionary = state.units[by_side.axis[0]]
		var defender: Dictionary = state.units[by_side.soviet[0]]
		var target := ""
		for raw_neighbor: Variant in board.neighbors.get(str(attacker.hex), []):
			var neighbor := str(raw_neighbor)
			if board.inPlay.call(neighbor):
				target = neighbor
				break
		expect.call(target != "", "%s · 可找到攻方相邻格" % str(item[3]))
		if target == "":
			continue
		defender["hex"] = target
		if defender.has("location"):
			defender["location"] = {"kind": "hex", "hex": target}
		var flip: Dictionary = adapter.apply(state, "axis",
			{"type": "flip-mode", "unitId": str(attacker.id)}, game)
		expect.call(flip.ok, "%s · 移动阶段翻面走通规翻面动作 %s" % [str(item[3]),
			flip.get("errorMessage", "")])
		attacker["mode"] = "combat"
		attacker["moveMode"] = false
		state.cursor["phase"] = Phase.COMBAT
		var preview: Dictionary = adapter.apply(state, "axis",
			{"type": "combat-preview", "ids": [str(attacker.id)], "hex": target}, game)
		expect.call(preview.ok and state.get("combatPreview", {}).get("attack", 0) > 0,
			"%s · 战斗预览走通规战斗规划器并写入窗口摘要 %s" % [str(item[3]),
			preview.get("errorMessage", "")])
		# §15.1 空军基地整备（有图上飞机时）
		var planes: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
		if not planes.is_empty():
			var plane_id := str(planes.keys()[0])
			var plane: Dictionary = planes[plane_id]
			plane["active"] = false
			state.cursor["phase"] = Phase.AIRCRAFT_REFIT
			state.cursor["phasing"] = str(plane.get("side", "axis"))
			var refit: Dictionary = adapter.apply(state, str(plane.get("side", "axis")),
				{"type": "air-refit", "baseHex": str(plane.get("hex", "")),
					"aircraftIds": [plane_id]}, game)
			expect.call(refit.ok and bool(state.aircraft[plane_id].get("active", false)),
				"%s · 空军整备走通规规划器并回写飞机激活 %s" % [str(item[3]),
				refit.get("errorMessage", "")])
		# §6.x 补给站销毁（移动阶段）
		state.cursor["phase"] = Phase.MOVEMENT
		state.cursor["phasing"] = "axis"
		var first_axis_hex := ""
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("side", "")) == "axis" and str(unit.get("hex", "")) != "" \
					and unit.get("combat", false):
				first_axis_hex = str(unit.hex)
				break
		state["dumps"] = {"probe_dump": {"side": "axis", "location": "hex",
			"hex": first_axis_hex, "tokens": 8}}
		var blow: Dictionary = adapter.apply(state, "axis",
			{"type": "dump-blow", "dumpId": "probe_dump", "die": 6}, game)
		expect.call(blow.ok and int(state.dumps.probe_dump.tokens) == 0,
			"%s · 补给站销毁走通规规划器并扣减等价物 %s" % [str(item[3]),
			blow.get("errorMessage", "")])
		# §12.5c 单枚供油（移动阶段）
		var fuel_id := ""
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("side", "")) == "axis" and unit.get("combat", false) \
					and str(unit.get("hex", "")) != "":
				fuel_id = str(raw_id)
				break
		if fuel_id != "":
			state.spent = {}
			state.dumps.probe_dump.tokens = 8
			var fuel_unit: Dictionary = state.units[fuel_id]
			fuel_unit["mobility"] = "tracked"
			fuel_unit["fueled"] = false
			state.dumps.probe_dump.hex = str(fuel_unit.hex)
			var fuel: Dictionary = adapter.apply(state, "axis",
				{"type": "fuel-unit", "unitId": fuel_id, "source": "probe_dump"}, game)
			expect.call(fuel.ok and bool(state.units[fuel_id].get("fueled", false)),
				"%s · 单枚供油走通规规划器并记油 %s" % [str(item[3]),
				fuel.get("errorMessage", "")])
		# §13.8 环形工事 / 机场施工（用工程兵定义验证）
		var defs: Dictionary = adapter._standard_definitions(game)
		var eng_def := ""
		for raw_def: Variant in defs:
			if (defs[raw_def].get("abilities", []) as Array).has("engineer"):
				eng_def = str(raw_def)
				break
		var eng_id := ""
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("side", "")) == "axis" and unit.get("combat", false) \
					and str(unit.get("hex", "")) != "":
				eng_id = str(raw_id)
				if str(item[0]) == "tfb":
					unit["ref"] = eng_def
				else:
					unit["definitionId"] = eng_def
				unit["mode"] = "combat"
				unit["moveMode"] = false
				break
		if eng_id != "" and eng_def != "":
			var eng_hex := str(state.units[eng_id].hex)
			state["spent"] = {}
			state["hedgehogs"] = {}
			state["hedgehogLedger"] = {}
			state.dumps = {"probe_dump": {"side": "axis", "location": "hex",
				"hex": eng_hex, "tokens": 16}}
			var hedgehog: Dictionary = adapter.apply(state, "axis",
				{"type": "hedgehog-work", "hex": eng_hex, "operation": "build"}, game)
			expect.call(hedgehog.ok \
				and state.get("hedgehogs", {}).get(eng_hex, {}).get("level", 0) >= 1,
				"%s · 环形工事施工走通规规划器 %s" % [str(item[3]),
				hedgehog.get("errorMessage", "")])
			state["spent"] = {}
			state["airBases"] = []
			state["openingAirbases"] = {}
			state["airBaseLedger"] = {}
			state.dumps.probe_dump.tokens = 16
			var airbase: Dictionary = adapter.apply(state, "axis",
				{"type": "airbase-work", "hex": eng_hex, "operation": "build"}, game)
			var built_base := false
			for raw_base: Variant in state.get("airBases", []):
				if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == eng_hex \
						and int((raw_base as Dictionary).get("level", 0)) >= 1:
					built_base = true
					break
			expect.call(airbase.ok and built_base,
				"%s · 空军基地施工走通规规划器 %s" % [str(item[3]),
				airbase.get("errorMessage", "")])
		# §14.10 空投计划登记 / 取消
		state.cursor["phase"] = Phase.AIRCRAFT_REFIT
		state.cursor["phasing"] = "axis"
		var drop_unit := ""
		for raw_id: Variant in state.units:
			var unit: Dictionary = state.units[raw_id]
			if str(unit.get("side", "")) == "axis" and unit.get("combat", false) \
					and str(unit.get("hex", "")) != "":
				drop_unit = str(raw_id)
				break
		var drop_target := ""
		if drop_unit != "":
			for raw_neighbor: Variant in board.neighbors.get(str(state.units[drop_unit].hex), []):
				if board.inPlay.call(str(raw_neighbor)):
					drop_target = str(raw_neighbor)
					break
		if drop_unit != "" and drop_target != "":
			state.erase("airDropPlans")
			var plan: Dictionary = adapter.apply(state, "axis",
				{"type": "airdrop-plan", "unitId": drop_unit, "target": drop_target}, game)
			expect.call(plan.ok, "%s · 空投计划登记走通规动作 %s" % [str(item[3]),
				plan.get("errorMessage", "")])
			var cancel: Dictionary = adapter.apply(state, "axis",
				{"type": "airdrop-cancel", "unitId": drop_unit}, game)
			var left := (state.get("airDropPlans", {}).get("axis", []) as Array).size() \
				if state.get("airDropPlans", {}) is Dictionary else 0
			expect.call(cancel.ok and left == 0,
				"%s · 空投计划取消走通规动作 %s" % [str(item[3]), cancel.get("errorMessage", "")])
		# §14 空军任务（仅测试有图上飞机的作品）
		state.cursor["phase"] = Phase.MOVEMENT
		state.cursor["phasing"] = "axis"
		if not (state.get("weather", null) is Dictionary):
			state["weather"] = {}
		var saved_flight := str((state.weather as Dictionary).get("flight", "none"))
		state.weather["flight"] = "none"
		var none_opts: Dictionary = adapter.standard_options(state, "axis", game)
		if str(item[0]) == "tfb":
			expect.call((none_opts.get("airMissions", []) as Array).is_empty(),
				"TFB · 无飞行天气不产出空军任务")
		state.weather["flight"] = "normal"
		var mission_opts: Dictionary = adapter.standard_options(state, "axis", game)
		var missions: Array = mission_opts.get("airMissions", []) \
			if mission_opts.get("airMissions", []) is Array else []
		if str(item[0]) == "tfb":
			expect.call(not missions.is_empty(), "TFB · 通规空军任务菜单按当前阶段产出")
			var bad_hip := false
			var good_hip := false
			for raw_mission: Variant in missions:
				if raw_mission is Dictionary and str(raw_mission.get("kind", "")) == "hip-shoot":
					var hip_label := str(raw_mission.get("label", ""))
					if hip_label.contains("Bf.109"):
						bad_hip = true
					if hip_label.contains("Ju.87D"):
						good_hip = true
			expect.call(not bad_hip, "TFB · 低空扫射仅轴方 Ju.87D/Hs.129")
			expect.call(good_hip, "TFB · 正常天气移动阶段 Ju.87D 可低空扫射")
		if not missions.is_empty():
			var pick: Dictionary = missions[0]
			var plane_id := str((pick.get("aircraftIds", []) as Array)[0])
			if not (state.get("dumps", null) is Dictionary):
				state["dumps"] = {}
			state.dumps["air_probe"] = {"side": "axis", "location": "hex",
				"hex": str(state.aircraft.get(plane_id, {}).get("hex", "")), "tokens": 8}
			var mission: Dictionary = adapter.apply(state, "axis",
				{"type": "air-mission", "kind": str(pick.get("kind", "")),
				"aircraftIds": pick.get("aircraftIds", []), "target": str(pick.get("target", ""))}, game)
			expect.call(mission.ok \
				and not bool(state.aircraft.get(plane_id, {}).get("active", true)),
				"%s · 空军任务走通规规划器并回写飞机非激活 %s" % [str(item[3]),
				mission.get("errorMessage", "")])
		state.weather["flight"] = saved_flight
		# §13.2c 运输点装卸/合并/拆分
		var tp_unit := ""
		for raw_id: Variant in state.units:
			var row: Dictionary = state.units[raw_id]
			if str(row.get("side", "")) == "axis" and row.get("combat", false) \
					and str(row.get("hex", "")) != "":
				tp_unit = str(raw_id)
				break
		if tp_unit != "":
			var unit_row: Dictionary = state.units[tp_unit]
			unit_row["kind"] = "transport"
			unit_row["transportPoints"] = 1
			unit_row["transportKind"] = "truck"
			unit_row["cargo"] = 0
			unit_row["allowance"] = 10.0
			unit_row["moveMode"] = true
			state.units[tp_unit] = unit_row
			if state.get("spent", null) is Dictionary:
				(state.spent as Dictionary).erase(tp_unit)
			state.cursor["phase"] = Phase.MOVEMENT
			state.cursor["phasing"] = "axis"
			if not (state.get("dumps", null) is Dictionary):
				state["dumps"] = {}
			state.dumps["tp_probe"] = {"side": "axis", "location": "hex",
				"hex": str(unit_row.hex), "tokens": 12}
			var tp_opts: Dictionary = adapter.standard_options(state, "axis", game)
			var transports: Array = tp_opts.get("transports", []) if tp_opts.get("transports", []) is Array else []
			expect.call(not transports.is_empty(),
				"%s · 运输点菜单按规划器产出" % str(item[3]))
			var load: Dictionary = adapter.apply(state, "axis",
				{"type": "transport-load", "unitId": tp_unit}, game)
			expect.call(load.ok and int(state.units[tp_unit].get("cargo", 0)) > 0,
				"%s · 运输点装载走通规动作 %s" % [str(item[3]), load.get("errorMessage", "")])
			if load.ok:
				var unload: Dictionary = adapter.apply(state, "axis",
					{"type": "transport-unload", "unitId": tp_unit}, game)
				expect.call(unload.ok and int(state.units[tp_unit].get("cargo", 0)) == 0,
					"%s · 运输点卸载走通规动作 %s" % [str(item[3]), unload.get("errorMessage", "")])


## TFB 4.2（可选）：勾选 4.2 后整编队只付 1T；仅战斗面、离敌相邻格的成员被加油，
## 邻敌成员留给 12.5c 单枚法；加油后的成员不得经过/停在敌相邻格且每格至少 1 MP。
static func _tfb_jansen(expect: Callable) -> void:
	var adapter: GDScript = preload("res://works/tfb/runtime/match.gd")
	var disabled_opened: Dictionary = adapter.open("05-partisan-army", 1977)
	expect.call(disabled_opened.ok and not JansenFuel.enabled(disabled_opened.value.record.state),
		"TFB 4.2 · 未勾选 4.2 时规则不启用")
	var opened := Session.open("tfb", "05-partisan-army", 1977, {}, ["4.2"])
	expect.call(opened.ok, "TFB 4.2 · 会话接受剧本选择页传入的 4.2 选项 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(session.view().state.get("optionalRules", []) == ["4.2"]
		and session.view().state.get("seriesRules", {}).get("options", {}).get("jansenFuel", false) == true,
		"TFB 4.2 · 勾选 4.2 写入通规系列选项并保留对局旧字段")
	_send(session, "confirm-setup")
	_send(session, "orient-partisan-track", {"hex": "C38.17", "target": "C38.18"})
	_send(session, "orient-partisan-track", {"hex": "C39.18", "target": "C39.19"})
	_send(session, "confirm-setup")
	_send(session, "complete-phase")
	_send(session, "complete-phase")
	var state: Dictionary = session._record.state
	expect.call(str(session.view().phase) == Phase.MOVEMENT and str(session.view().actor) == "soviet",
		"TFB 4.2 · 苏军移动阶段测试窗口")
	var members: Array = []
	for raw_id: Variant in state.units:
		var piece: Dictionary = state.units[raw_id]
		if str(piece.get("side", "")) == "soviet" and str(piece.get("formation", "")) == "6.Gd Cav" \
				and piece.get("combat", false):
			members.append(str(raw_id))
	members.sort()
	expect.call(members.size() == 5, "TFB 4.2 · 6.Gd Cav 五个战斗单位")
	if members.size() != 5:
		return
	# 留一枚在 C39.17（邻敌 C38.19），其余移到后方安全格。
	for index in range(1, members.size()):
		var piece: Dictionary = state.units[members[index]]
		piece["hex"] = "C44.16" if index <= 3 else "C45.16"
	state.units[members[0]]["hex"] = "C39.17"
	state.dumps["soviet:probe:jansen"] = {"hex": "C44.16", "location": "hex",
		"side": "soviet", "tokens": 4}
	var tracked_id := ""
	for raw_id: Variant in members:
		if str((state.units[raw_id] as Dictionary).get("mobility", "")) == "track":
			tracked_id = str(raw_id)
			break
	expect.call(tracked_id != "", "TFB 4.2 · 6.Gd Cav 编入履带突击炮")
	var before: Dictionary = session.view().standardOptions
	var options: Array = before.get("jansenFuel", []) if before.get("jansenFuel") is Array else []
	var row: Dictionary = {}
	for raw_row: Variant in options:
		if raw_row is Dictionary and str((raw_row as Dictionary).get("formation", "")) == "6.Gd Cav":
			row = raw_row
			break
	var source_ids: Array = []
	if not row.is_empty():
		for raw_source: Variant in row.get("sources", []):
			if raw_source is Dictionary:
				source_ids.append(str((raw_source as Dictionary).get("id", "")))
	expect.call(not row.is_empty() and source_ids.has("soviet:probe:jansen"),
		"TFB 4.2 · 标准选项列出 6.Gd Cav 的 1T 编队加油与可达补给站")
	var game: Dictionary = session._game
	var disabled_state: Dictionary = state.duplicate(true)
	disabled_state.erase("optionalRules")
	if disabled_state.get("seriesRules", {}) is Dictionary \
			and (disabled_state.seriesRules as Dictionary).get("options", {}) is Dictionary:
		(disabled_state.seriesRules.options as Dictionary)["jansenFuel"] = false
	var denied: Dictionary = adapter.apply(disabled_state, "soviet",
		{"type": "fuel-formation-jansen", "formation": "6.Gd Cav", "source": "soviet:probe:jansen"}, game)
	expect.call(not denied.ok and str(denied.get("errorCode", "")) == "tfb:jansen-disabled",
		"TFB 4.2 · 规则关闭时命令被拒绝")
	var fueled: Dictionary = _send(session, "fuel-formation-jansen",
		{"formation": "6.Gd Cav", "source": "soviet:probe:jansen"})
	expect.call(fueled.ok, "TFB 4.2 · 6.Gd Cav 编队 1T 加油成功 %s" % fueled.get("errorMessage", ""))
	if not fueled.ok:
		return
	state = session._record.state
	expect.call(int(state.dumps["soviet:probe:jansen"].tokens) == 3,
		"TFB 4.2 · 编队加油只扣 1T 而不是逐枚 4T")
	expect.call(bool(state.units[tracked_id].get("fueled", false))
		and JansenFuel.fueled_for(state, tracked_id)
		and not bool(state.units[members[0]].get("fueled", false)),
		"TFB 4.2 · 安全格成员被加油，邻敌成员未被覆盖")
	var after_options: Dictionary = session.view().standardOptions
	var remaining: Array = after_options.get("jansenFuel", []) if after_options.get("jansenFuel") is Array else []
	expect.call(not remaining.any(func(item: Variant) -> bool:
		return item is Dictionary and str((item as Dictionary).get("formation", "")) == "6.Gd Cav"),
		"TFB 4.2 · 本阶段已加油的编队不再重复列出")
	var again: Dictionary = _send(session, "fuel-formation-jansen",
		{"formation": "6.Gd Cav", "source": "soviet:probe:jansen"})
	expect.call(not again.ok and str(again.get("errorCode", "")) == "tfb:jansen-active",
		"TFB 4.2 · 同一编队本阶段不能二次加油")
	var board: Dictionary = adapter._board(game, state)
	var tracked: Dictionary = state.units[tracked_id]
	expect.call(bool(board.entryRefusal.call(state, tracked, "C41.16")),
		"TFB 4.2 · Jansen 加油单位不得进入敌相邻格 C41.16")
	var plain_state: Dictionary = state.duplicate(true)
	plain_state["jansenFuel"] = []
	var raw_cost: Variant = board.cost.call(plain_state, plain_state.units[tracked_id], "C43.30", "C44.29")
	var jansen_cost: Variant = board.cost.call(state, tracked, "C43.30", "C44.29")
	expect.call((raw_cost is int or raw_cost is float) and float(raw_cost) < 1.0,
		"TFB 4.2 · 对照道路半 MP 边 C43.30→C44.29")
	expect.call((jansen_cost is int or jansen_cost is float) and float(jansen_cost) >= 1.0,
		"TFB 4.2 · Jansen 加油单位道路移动每格至少 1 MP")
	expect.call(not Fuel.needs_fuel(state.units[tracked_id], "soviet", state),
		"TFB 4.2 · 本阶段已加油单位不再需要付油")
	var phase_before := str(state.cursor.get("phase", ""))
	var advanced: Dictionary = _send(session, "complete-phase")
	var next_state: Dictionary = session._record.state
	expect.call(advanced.ok and str(next_state.cursor.get("phase", "")) != phase_before,
		"TFB 4.2 · 移动阶段可正常交接（%s）" % advanced.get("errorMessage", ""))
	var next_unit: Dictionary = next_state.units[tracked_id]
	expect.call(next_unit.get("fueled") != true and not next_unit.has("fueledPhase")
		and Fuel.needs_fuel(next_unit, "soviet", next_state),
		"TFB 4.2 · 阶段交接清掉过期油戳，下一阶段重新需要加油")


static func _crimea_off_map_payment(expect: Callable) -> void:
	var CrimeaMatch := preload("res://works/crimea/runtime/match.gd")
	var Board := preload("res://scripts/rules/series/contracts/board.gd")
	var box_key := str(Board.dump_id_off_map("soviet", "novorossiysk"))
	var map_key := str(Board.dump_id("soviet", "F59.01"))
	var state := {"units": {}, "dumps": {
		box_key: {"side": "soviet", "location": "off-map", "box": "novorossiysk", "tokens": 12},
		map_key: {"side": "soviet", "location": "hex", "hex": "F59.01", "tokens": 8},
	}}
	var in_box := {"id": "box-unit", "side": "soviet",
		"location": {"kind": "box", "id": "novorossiysk"}}
	var box_sources: Array = CrimeaMatch._payment_sources(state, in_box, null)
	expect.call(box_sources.size() == 1 and str(box_sources[0].id) == box_key
		and int(box_sources[0].tokens) == 12,
		"克里米亚 §1.3a · 盒内单位只可支取同一盒内的 dump")
	var other_box := {"id": "box-unit-2", "side": "soviet",
		"location": {"kind": "box", "id": "constanta"}}
	expect.call((CrimeaMatch._payment_sources(state, other_box, null) as Array).is_empty(),
		"克里米亚 §1.3a · 盒内单位不得支取他盒 dump")
	var on_map := {"id": "map-unit", "side": "soviet", "hex": "F59.01"}
	var map_sources: Array = CrimeaMatch._payment_sources(state, on_map, _AllowAllNetwork.new())
	expect.call(map_sources.size() == 1 and str(map_sources[0].id) == map_key,
		"克里米亚 §1.3a · 图上单位不得支取盒内 dump")


class _AllowAllNetwork:
	extends RefCounted

	func can_use_dump(_from: String, _to: String, _mobility: String, _unit_id: String) -> bool:
		return true


static func _crimea_04_rebuild(expect: Callable) -> void:
	var CrimeaMatch := preload("res://works/crimea/runtime/match.gd")
	var CrimeaProj := preload("res://works/crimea/view/series_projection.gd")
	var opened := CrimeaMatch.open("04-sturgeon-catch", 1977)
	expect.call(opened.ok, "克里米亚 04 重建 · 可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var base: Dictionary = game.record.state.duplicate(true)
	var div_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0024")
	var bde_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0064")
	var naval_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0086")
	var div_cost_1: Dictionary = CrimeaRebuild.total_cost(div_profile, 1)
	var div_cost_2: Dictionary = CrimeaRebuild.total_cost(div_profile, 2)
	var div_cost_3: Dictionary = CrimeaRebuild.total_cost(div_profile, 3)
	var bde_cost: Dictionary = CrimeaRebuild.total_cost(bde_profile, 1)
	var naval_cost: Dictionary = CrimeaRebuild.total_cost(naval_profile, 1)
	expect.call(div_cost_1.get("ok", false) == true and int(div_cost_1.get("pax", 0)) == 2
		and div_cost_2.get("ok", false) == true and int(div_cost_2.get("pax", 0)) == 4
		and div_cost_3.get("ok", false) != true
		and bde_cost.get("ok", false) == true and int(bde_cost.get("pax", 0)) == 2
		and int(bde_cost.get("maxSteps", 0)) == 1
		and naval_cost.get("ok", false) == true and int(naval_cost.get("pax", 0)) == 2,
		"克里米亚重建表 · 04 步兵师每步 2 Pax 最多 2 步，步兵旅与海军步兵旅整单位 2 Pax")
	var arty_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0296")
	var arty_cost: Dictionary = CrimeaRebuild.cost(arty_profile)
	var flak_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0320")
	var flak_cost: Dictionary = CrimeaRebuild.cost(flak_profile)
	var siege_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0294")
	var ski_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0378")
	var assault_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0177")
	expect.call(arty_cost.get("ok", false) == true and int(arty_cost.get("special", 0)) == 1
		and int(arty_cost.get("pax", 0)) == 0
		and flak_cost.get("ok", false) == true and int(flak_cost.get("eq", 0)) == 1
		and CrimeaRebuild.cost(siege_profile).get("ok", false) != true
		and CrimeaRebuild.cost(ski_profile).get("ok", false) != true
		and CrimeaRebuild.cost(assault_profile).get("ok", false) != true,
		"克里米亚重建表 · 炮兵营 1 Eq、炮兵团需 Special，围城炮/滑雪/突击工兵带黄圈不可重建")
	var state: Dictionary = base.duplicate(true)
	state["kind"] = "playing"
	state["cursor"] = Phase.player_turn_start("soviet")
	state.cursor["phase"] = Phase.REINFORCEMENT
	var wrong_phase: Dictionary = state.duplicate(true)
	wrong_phase.cursor["phase"] = Phase.MOVEMENT
	var wrong_phase_res: Dictionary = CrimeaMatch.apply(wrong_phase, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1}, game)
	expect.call(not wrong_phase_res.ok and str(wrong_phase_res.get("errorCode", "")) == "crimea:rebuild-phase"
		and int(wrong_phase.replacements.soviet.pax) == 10 and (wrong_phase.deadPile as Array).size() == 6,
		"克里米亚 04 重建 · 非增援阶段拒绝重建且不改状态")
	var bad_index: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 6, "steps": 1}, game)
	expect.call(not bad_index.ok and str(bad_index.get("errorCode", "")) == "crimea:rebuild-unit",
		"克里米亚 04 重建 · 死亡堆索引越界被拒绝")
	var bad_steps: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 3}, game)
	var bde_steps: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 2, "steps": 2}, game)
	var bad_mode: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1, "mode": "flying"}, game)
	expect.call(not bad_steps.ok and str(bad_steps.get("errorCode", "")) == "crimea:rebuild-steps"
		and not bde_steps.ok and str(bde_steps.get("errorCode", "")) == "crimea:rebuild-steps"
		and not bad_mode.ok and str(bad_mode.get("errorCode", "")) == "crimea:rebuild-mode"
		and int(state.replacements.soviet.pax) == 10 and (state.deadPile as Array).size() == 6,
		"克里米亚 04 重建 · 非法步数、超出单步旅步数或非法模式均拒绝")
	var ok_one: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1, "mode": "reserve"}, game)
	var one_piece: Dictionary = _rebuilt_in_box(state, "novorossiysk", "crm_0024")
	expect.call(ok_one.ok and int(state.replacements.soviet.pax) == 8
		and (state.deadPile as Array).size() == 5 and int(state.rebuildSerial) == 1
		and (state.rebuilds as Array).size() == 1
		and not one_piece.is_empty() and str(one_piece.get("ref", "")) == "Sov 271 Rifle Div"
		and str(one_piece.get("id", "")) == "04-sturgeon-catch:rebuilt:1"
		and str(one_piece.get("location", {}).get("kind", "")) == "box"
		and str(one_piece.get("location", {}).get("id", "")) == "novorossiysk"
		and int(one_piece.get("steps_lost", -1)) == 1 and bool(one_piece.get("reduced", false))
		and str(one_piece.get("mode", "")) == "combat" and bool(one_piece.get("reserve", false))
		and not bool(one_piece.get("strat", false)) and Modes.has_reserve_marker(one_piece),
		"克里米亚 04 重建 · 1 步重建扣 2 Pax、移出死亡堆并按苏军无方面军 HQ 落 Novorossiysk Box，保留减少步并按通规写成战斗面+预备标记")
	var proj1: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, state)
	var win1: Dictionary = proj1.modules.replacement.window
	var row1: Dictionary = {}
	for raw_row: Variant in (win1.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "重建 Sov 271 Rifle Div":
			row1 = raw_row
			break
	var opts1: Array = win1.options
	expect.call(str(row1.get("value", "")) == "1步 · 2 Pax · Novorossiysk Box"
		and (opts1 as Array).filter(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit").size() == 8
		and not (opts1 as Array).any(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("label", "")).contains("Sov 271 Rifle Div")),
		"克里米亚 04 重建 · L3 投影显示本回合重建日志，移除该单位的重建按钮")
	var strat_state: Dictionary = base.duplicate(true)
	strat_state["kind"] = "playing"
	strat_state["cursor"] = Phase.player_turn_start("soviet")
	strat_state.cursor["phase"] = Phase.REINFORCEMENT
	var strat_res: Dictionary = CrimeaMatch.apply(strat_state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1, "mode": "strategic"}, game)
	var strat_piece: Dictionary = _rebuilt_in_box(strat_state, "novorossiysk", "crm_0024")
	var alias_state: Dictionary = base.duplicate(true)
	alias_state["kind"] = "playing"
	alias_state["cursor"] = Phase.player_turn_start("soviet")
	alias_state.cursor["phase"] = Phase.REINFORCEMENT
	var alias_res: Dictionary = CrimeaMatch.apply(alias_state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1, "mode": "strat"}, game)
	var alias_piece: Dictionary = _rebuilt_in_box(alias_state, "novorossiysk", "crm_0024")
	expect.call(strat_res.ok and int(strat_state.replacements.soviet.pax) == 8
		and str(strat_piece.get("mode", "")) == "move" and bool(strat_piece.get("moveMode", false))
		and bool(strat_piece.get("strat", false)) and Modes.is_strategic(strat_piece)
		and not bool(strat_piece.get("reserve", false))
		and alias_res.ok and int(alias_state.replacements.soviet.pax) == 8
		and str(alias_piece.get("mode", "")) == "move" and bool(alias_piece.get("strat", false))
		and Modes.is_strategic(alias_piece),
		"克里米亚 04 重建 · strategic/strat 按通规写成移动面+战略标记并识别为战略模式")
	var strat_shared := StandardContext.mode_state(strat_piece)
	var legacy_shared := StandardContext.mode_state({"mode": "strat"})
	var dg_priority := StandardContext.mode_state({"mode": "move", "strat": true, "disorganized": true})
	expect.call(str(strat_shared.get("face", "")) == "move"
		and str(strat_shared.get("marker", "")) == "strat"
		and str(legacy_shared.get("marker", "")) == "strat"
		and str(dg_priority.get("marker", "")) == "dg",
		"通规模式状态 · StandardContext 识别 strat 布尔标记与旧 mode=strat，DG 仍优先")
	var ok_full: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 2}, game)
	var full_piece: Dictionary = _rebuilt_in_box(state, "novorossiysk", "crm_0021")
	expect.call(ok_full.ok and int(state.replacements.soviet.pax) == 4
		and (state.deadPile as Array).size() == 4
		and not full_piece.is_empty() and str(full_piece.get("ref", "")) == "Sov 184 Rifle Div"
		and int(full_piece.get("steps_lost", -1)) == 0
		and not bool(full_piece.get("reduced", false))
		and str(full_piece.get("mode", "")) == "combat",
		"克里米亚 04 重建 · 满编 2 步重建扣 4 Pax 且不带减少步")
	var bde_bad: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 2}, game)
	expect.call(not bde_bad.ok and str(bde_bad.get("errorCode", "")) == "crimea:rebuild-steps"
		and int(state.replacements.soviet.pax) == 4,
		"克里米亚 04 重建 · 单步旅不能按 2 步重建")
	var dirty_bde: Dictionary = (state.deadPile as Array)[0]
	for key: String in ["disorganized", "exploit", "reserve", "released", "fueled", "outOfSupply"]:
		dirty_bde[key] = true
	dirty_bde["internalStocks"] = 2
	var ok_bde: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1}, game)
	var bde_piece: Dictionary = _rebuilt_in_box(state, "novorossiysk", "crm_0064")
	expect.call(ok_bde.ok and int(state.replacements.soviet.pax) == 2
		and (state.deadPile as Array).size() == 3
		and not bde_piece.is_empty() and str(bde_piece.get("ref", "")) == "Sov 143 Rifle Bde"
		and int(bde_piece.get("steps_lost", -1)) == 0
		and str(bde_piece.get("mode", "")) == "combat"
		and not bool(bde_piece.get("disorganized", false))
		and not bool(bde_piece.get("exploit", false))
		and not bool(bde_piece.get("reserve", false))
		and not bool(bde_piece.get("released", false))
		and not bool(bde_piece.get("fueled", false))
		and not bool(bde_piece.get("outOfSupply", false))
		and not bde_piece.has("internalStocks"),
		"克里米亚 04 重建 · 步兵旅整单位 2 Pax 重建落 Novorossiysk Box，且不带入死亡单位旧模式与补给/临时标记")
	var ok_naval: Dictionary = CrimeaMatch.apply(state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 2, "steps": 1}, game)
	var naval_piece: Dictionary = _rebuilt_in_box(state, "novorossiysk", "crm_0086")
	expect.call(ok_naval.ok and int(state.replacements.soviet.pax) == 0
		and (state.deadPile as Array).size() == 2
		and not naval_piece.is_empty() and str(naval_piece.get("ref", "")) == "Sov 138 Naval Bde",
		"克里米亚 04 重建 · 海军步兵旅整单位 2 Pax 重建")
	var poor: Dictionary = state.duplicate(true)
	var poor_res: Dictionary = CrimeaMatch.apply(poor, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1}, game)
	expect.call(not poor_res.ok and str(poor_res.get("errorCode", "")) == "crimea:rebuild-pax"
		and int(poor.replacements.soviet.pax) == 0 and (poor.deadPile as Array).size() == 2,
		"克里米亚 04 重建 · Pax 不足拒绝且不改状态")
	var axis_state: Dictionary = base.duplicate(true)
	axis_state["kind"] = "playing"
	axis_state["turn"] = 2
	axis_state["date"] = "1942-06-08"
	axis_state["cursor"] = Phase.player_turn_start("axis")
	axis_state.cursor["phase"] = Phase.REINFORCEMENT
	axis_state["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	axis_state["replacements"] = {"axis": {"pax": 4}}
	(axis_state.deadPile as Array).append({"ref": "Ge 24 Inf Div", "unitId": "crm_0253",
		"disorganized": true, "exploit": true, "reserve": true, "released": true,
		"fueled": true, "outOfSupply": true})
	var ax_index := (axis_state.deadPile as Array).size() - 1
	var ax_side_res: Dictionary = CrimeaMatch.apply(axis_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": 0, "steps": 1}, game)
	expect.call(not ax_side_res.ok and str(ax_side_res.get("errorCode", "")) == "crimea:rebuild-side"
		and int(axis_state.replacements.axis.pax) == 4,
		"克里米亚 04 重建 · 不能重建对方死亡堆单位")
	var ax_bad_hq: Dictionary = CrimeaMatch.apply(axis_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": ax_index, "steps": 1, "hqHex": "F10.04"}, game)
	expect.call(not ax_bad_hq.ok and str(ax_bad_hq.get("errorCode", "")) == "crimea:rebuild-hq"
		and int(axis_state.replacements.axis.pax) == 4,
		"克里米亚 04 重建 · 轴心指定非本方追溯补给 HQ 格作落点被拒绝")
	var ax_ui: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, axis_state, game)
	var ax_ui_opt: Dictionary = {}
	for raw_opt: Variant in (ax_ui.modules.replacement.window.options as Array):
		if raw_opt is Dictionary and str((raw_opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit":
			ax_ui_opt = raw_opt
			break
	expect.call(not ax_ui_opt.is_empty() and str(ax_ui_opt.get("tooltip", "")).contains("14.03"),
		"克里米亚 04 重建 · 轴心 L3 重建按钮在运行时落点可用时显示实际 HQ 格 14.03")
	var ax_ok: Dictionary = CrimeaMatch.apply(axis_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": ax_index, "steps": 1}, game)
	var ax_piece: Dictionary = _rebuilt_on_map(axis_state, "axis", "crm_0253")
	expect.call(ax_ok.ok and int(axis_state.replacements.axis.pax) == 2
		and not ax_piece.is_empty() and str(ax_piece.get("hex", "")) == "14.03"
		and int(ax_piece.get("steps_lost", -1)) == 3 and bool(ax_piece.get("reduced", false))
		and str(ax_piece.get("mode", "")) == "combat"
		and not bool(ax_piece.get("disorganized", false))
		and not bool(ax_piece.get("exploit", false))
		and not bool(ax_piece.get("reserve", false))
		and not bool(ax_piece.get("released", false))
		and not bool(ax_piece.get("fueled", false))
		and not bool(ax_piece.get("outOfSupply", false)),
		"克里米亚 04 重建 · 轴心灵活重建默认落追溯补给 HQ 格（14.03），4 步师 1 步扣 2 Pax 并少 3 步且不带入旧临时标记")
	var ax_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, axis_state)
	var ax_row: Dictionary = {}
	for raw_row: Variant in (ax_proj.modules.replacement.window.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "重建 Ge 24 Inf Div":
			ax_row = raw_row
			break
	expect.call(str(ax_row.get("value", "")) == "1步 · 2 Pax · 14.03",
		"克里米亚 04 重建 · 轴心 L3 投影显示落在 HQ 格的日志行")
	(axis_state.deadPile as Array).append({"ref": "Ge 24 Inf Div", "unitId": "crm_0253"})
	var ax_explicit: Dictionary = CrimeaMatch.apply(axis_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": ax_index, "steps": 1, "hqHex": "14.05"}, game)
	var explicit_piece: Dictionary = axis_state.units.get("04-sturgeon-catch:rebuilt:2", {})
	expect.call(ax_explicit.ok and int(axis_state.replacements.axis.pax) == 0
		and not explicit_piece.is_empty() and str(explicit_piece.get("hex", "")) == "14.05",
		"克里米亚 04 重建 · 轴心可指定另一个处于追溯补给的 HQ 格（14.05）落位")
	var strat_axis: Dictionary = axis_state.duplicate(true)
	strat_axis["replacements"] = {"axis": {"pax": 4}}
	(strat_axis.deadPile as Array).append({"ref": "Ge 24 Inf Div", "unitId": "crm_0253"})
	var strat_axis_index := (strat_axis.deadPile as Array).size() - 1
	var strat_axis_res: Dictionary = CrimeaMatch.apply(strat_axis, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": strat_axis_index, "steps": 1, "mode": "strat"}, game)
	var strat_axis_log: Array = strat_axis.get("rebuilds", []) if strat_axis.get("rebuilds") is Array else []
	var strat_axis_piece: Dictionary = {}
	if not strat_axis_log.is_empty():
		var last_log: Variant = strat_axis_log[strat_axis_log.size() - 1]
		if last_log is Dictionary:
			strat_axis_piece = (strat_axis.units as Dictionary).get(str((last_log as Dictionary).get("id", "")), {})
	var strat_ctx: Dictionary = CrimeaMatch._standard_context(strat_axis, "axis", game)
	var strat_stats: Dictionary = (strat_ctx.unitStats as Callable).call(strat_axis_piece)
	expect.call(strat_axis_res.ok and not strat_axis_piece.is_empty()
		and str(strat_axis_piece.get("mode", "")) == "move" and bool(strat_axis_piece.get("strat", false))
		and not bool(strat_stats.get("canAttack", true)) and not bool(strat_stats.get("canBarrage", true))
		and float(strat_stats.get("barrageFactor", -1.0)) == 0.0
		and int(strat_stats.get("ar", -1)) == 0,
		"通规模式状态 · 战略模式重建单位在克里米亚运行时上下文中攻防/轰炸/AR 归零")
	var no_hq: Dictionary = axis_state.duplicate(true)
	var hq_ids: Array = []
	for raw_id: Variant in (no_hq.units as Dictionary).keys():
		var unit: Dictionary = (no_hq.units as Dictionary)[raw_id]
		if str(unit.get("side", "")) == "axis" \
				and str(CrimeaMatch._unit_profile(game, unit).get("type", "")).begins_with("HQ"):
			hq_ids.append(raw_id)
	for raw_id: Variant in hq_ids:
		(no_hq.units as Dictionary).erase(raw_id)
	(no_hq.deadPile as Array).append({"ref": "Ge 24 Inf Div", "unitId": "crm_0253"})
	no_hq["replacements"] = {"axis": {"pax": 4}}
	var no_hq_res: Dictionary = CrimeaMatch.apply(no_hq, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": (no_hq.deadPile as Array).size() - 1, "steps": 1}, game)
	expect.call(not no_hq_res.ok and str(no_hq_res.get("errorCode", "")) == "crimea:rebuild-hq"
		and int(no_hq.replacements.axis.pax) == 4,
		"克里米亚 04 重建 · 轴心场上暂无至少一个处于追溯补给的 HQ 时拒绝重建")
	var hq_mode_state: Dictionary = base.duplicate(true)
	hq_mode_state["kind"] = "playing"
	hq_mode_state["turn"] = 2
	hq_mode_state["date"] = "1942-06-08"
	hq_mode_state["cursor"] = Phase.player_turn_start("axis")
	hq_mode_state.cursor["phase"] = Phase.REINFORCEMENT
	hq_mode_state["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	hq_mode_state["replacements"] = {"axis": {"pax": 4}}
	var hq_14_03_id := ""
	for raw_id: Variant in (hq_mode_state.units as Dictionary).keys():
		var hq_unit: Dictionary = (hq_mode_state.units as Dictionary)[raw_id]
		if str(hq_unit.get("side", "")) == "axis" \
				and CrimeaMatch._is_hq_profile(CrimeaMatch._unit_profile(game, hq_unit)):
			hq_unit["mode"] = "move"
			hq_unit["moveMode"] = true
			if str(hq_unit.get("hex", "")) == "14.03":
				hq_14_03_id = str(raw_id)
	(hq_mode_state.deadPile as Array).append({"ref": "Ge 24 Inf Div", "unitId": "crm_0253"})
	var hq_dead_index := (hq_mode_state.deadPile as Array).size() - 1
	var move_hq_res: Dictionary = CrimeaMatch.apply(hq_mode_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": hq_dead_index, "steps": 1, "hqHex": "14.03"}, game)
	expect.call(not move_hq_res.ok and str(move_hq_res.get("errorCode", "")) == "crimea:rebuild-hq"
		and int(hq_mode_state.replacements.axis.pax) == 4,
		"克里米亚 04 重建 · 处于移动模式的 HQ 不可作重建落点（13.5a）")
	var move_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, hq_mode_state, game)
	var move_rebuild_options := (move_proj.modules.replacement.window.options as Array).filter(
		func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit")
	expect.call(move_rebuild_options.is_empty(),
		"克里米亚 04 重建 · 轴心 HQ 均非战斗模式时 L3 不显示必然失败的重建按钮")
	if not hq_14_03_id.is_empty():
		var reserve_hq: Dictionary = (hq_mode_state.units as Dictionary)[hq_14_03_id]
		reserve_hq["mode"] = "combat"
		reserve_hq["moveMode"] = false
		reserve_hq["reserve"] = true
		var reserve_hq_res: Dictionary = CrimeaMatch.apply(hq_mode_state, "axis",
			{"type": "rebuild-dead-unit", "deadIndex": hq_dead_index, "steps": 1}, game)
		expect.call(not reserve_hq_res.ok and str(reserve_hq_res.get("errorCode", "")) == "crimea:rebuild-hq"
			and int(hq_mode_state.replacements.axis.pax) == 4,
			"克里米亚 04 重建 · 处于预备模式的 HQ 不可作重建落点")
		reserve_hq["reserve"] = false
		reserve_hq["disorganized"] = true
		var dg_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, hq_mode_state, game)
		var dg_rebuild_options := (dg_proj.modules.replacement.window.options as Array).filter(
			func(opt: Dictionary) -> bool: return str((opt as Dictionary).get("action", {}).get("type", "")) == "rebuild-dead-unit" \
				and str((opt as Dictionary).get("tooltip", "")).contains("14.03"))
		expect.call(not dg_rebuild_options.is_empty(),
			"克里米亚 04 重建 · DG 朝战斗面的 HQ 可作落点时 L3 恢复重建按钮并显示 14.03")
		var dg_hq_res: Dictionary = CrimeaMatch.apply(hq_mode_state, "axis",
			{"type": "rebuild-dead-unit", "deadIndex": hq_dead_index, "steps": 1}, game)
		var dg_hq_piece: Dictionary = _rebuilt_on_map(hq_mode_state, "axis", "crm_0253")
		expect.call(dg_hq_res.ok and int(hq_mode_state.replacements.axis.pax) == 2
			and not dg_hq_piece.is_empty() and str(dg_hq_piece.get("hex", "")) == "14.03",
			"克里米亚 04 重建 · DG 但朝战斗面的 HQ 仍可作重建落点（5.10e）")
	var eq_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0320")
	var special_profile: Dictionary = CrimeaMatch._unit_profile_by_id(game, "crm_0296")
	expect.call(CrimeaRebuild.ar(eq_profile) == 4
		and CrimeaRebuild.ar(special_profile) == 2
		and int(CrimeaRebuild.cost(eq_profile).get("eq", 0)) == 1
		and int(CrimeaRebuild.cost(eq_profile).get("special", 0)) == 0
		and int(CrimeaRebuild.cost(special_profile).get("special", 0)) == 1
		and int(CrimeaRebuild.cost(special_profile).get("eq", 0)) == 0,
		"克里米亚重建表 · 装备营需 Eq 且记录单位 AR，炮兵营需 Special")
	var eq_state: Dictionary = base.duplicate(true)
	eq_state["kind"] = "playing"
	eq_state["turn"] = 2
	eq_state["date"] = "1942-06-08"
	eq_state["cursor"] = Phase.player_turn_start("axis")
	eq_state.cursor["phase"] = Phase.REINFORCEMENT
	eq_state["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	eq_state["replacements"] = {"axis": {"pax": 0}}
	(eq_state.deadPile as Array).append({"ref": "Ge 22 Flak Bn", "unitId": "crm_0320"})
	var eq_index := (eq_state.deadPile as Array).size() - 1
	var no_eq_res: Dictionary = CrimeaMatch.apply(eq_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": eq_index, "steps": 1}, game)
	eq_state.replacements.axis["eq"] = [3]
	var low_eq_res: Dictionary = CrimeaMatch.apply(eq_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": eq_index, "steps": 1}, game)
	expect.call(not no_eq_res.ok and str(no_eq_res.get("errorCode", "")) == "crimea:rebuild-eq"
		and not low_eq_res.ok and str(low_eq_res.get("errorCode", "")) == "crimea:rebuild-eq"
		and (eq_state.deadPile as Array).size() == 7 and int(eq_state.rebuildSerial) == 0,
		"克里米亚 04 重建 · 无 Eq 或 Eq 的 AR 值低于单位 AR 时拒绝重建且不改状态")
	eq_state.replacements.axis["eq"] = [4]
	var eq_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, eq_state)
	var eq_opt: Dictionary = {}
	var eq_pool_row: Dictionary = {}
	for raw_row: Variant in (eq_proj.modules.replacement.window.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "轴心":
			eq_pool_row = raw_row
			break
	for raw_opt: Variant in (eq_proj.modules.replacement.window.options as Array):
		if raw_opt is Dictionary and str((raw_opt as Dictionary).get("label", "")) == "重建 Ge 22 Flak Bn":
			eq_opt = raw_opt
			break
	expect.call(str(eq_pool_row.get("value", "")) == "Eq(4)"
		and not eq_opt.is_empty()
		and str(eq_opt.get("tooltip", "")).contains("消耗 Eq×1（需 Eq AR≥4）")
		and str(eq_opt.get("tooltip", "")).contains("14.03"),
		"克里米亚 04 重建 · L3 投影显示本阶段 Eq(4) 与装备营重建按钮（AR 限制与落点提示）")
	var eq_res: Dictionary = CrimeaMatch.apply(eq_state, "axis",
		{"type": "rebuild-dead-unit", "deadIndex": eq_index, "steps": 1}, game)
	var eq_piece: Dictionary = _rebuilt_on_map(eq_state, "axis", "crm_0320")
	var eq_log: Array = eq_state.get("rebuilds", [])
	var eq_row: Dictionary = {}
	var eq_after_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "axis"}, eq_state)
	for raw_row: Variant in (eq_after_proj.modules.replacement.window.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "重建 Ge 22 Flak Bn":
			eq_row = raw_row
			break
	expect.call(eq_res.ok and int(eq_state.replacements.axis.pax) == 0
		and (eq_state.replacements.axis.get("eq", []) as Array).is_empty()
		and (eq_state.deadPile as Array).size() == 6
		and not eq_piece.is_empty() and str(eq_piece.get("hex", "")) == "14.03"
		and str(eq_piece.get("group", "")) == "rebuilt"
		and eq_log.size() == 1 and int(eq_log[0].get("pax", -1)) == 0
		and int(eq_log[0].get("eqUsed", [])[0]) == 4
		and str(eq_row.get("value", "")) == "1步 · Eq(4) · 14.03",
		"克里米亚 04 重建 · 1 个 AR4 的 Eq 可重建 AR4 装备营并消耗该 Eq，不扣 Pax，日志与投影显示 Eq(4)")
	var sp_state: Dictionary = base.duplicate(true)
	sp_state["kind"] = "playing"
	sp_state["cursor"] = Phase.player_turn_start("soviet")
	sp_state.cursor["phase"] = Phase.REINFORCEMENT
	sp_state["replacements"] = {"soviet": {"pax": 10, "special": 1}}
	(sp_state.deadPile as Array).append({"ref": "Sov 25 Arty Rgt", "unitId": "crm_0123"})
	var sp_index := (sp_state.deadPile as Array).size() - 1
	var sp_targets: int = CrimeaMatch._special_rebuild_targets(sp_state, game, "soviet")
	var sp_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, sp_state)
	var sp_opt: Dictionary = {}
	var sp_pool_row: Dictionary = {}
	for raw_row: Variant in (sp_proj.modules.replacement.window.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "苏军":
			sp_pool_row = raw_row
			break
	for raw_opt: Variant in (sp_proj.modules.replacement.window.options as Array):
		if raw_opt is Dictionary and str((raw_opt as Dictionary).get("label", "")) == "重建 Sov 25 Arty Rgt":
			sp_opt = raw_opt
			break
	expect.call(sp_targets == 1
		and str(sp_pool_row.get("value", "")) == "Pax 10 · 特殊重建×1"
		and not sp_opt.is_empty()
		and str(sp_opt.get("tooltip", "")).contains("消耗 特殊重建×1")
		and str(sp_opt.get("tooltip", "")).contains("Novorossiysk Box"),
		"克里米亚 04 重建 · Special 结果识别炮兵营目标并在 L3 投影显示特殊重建按钮（不耗 Pax）")
	var sp_no_special: Dictionary = sp_state.duplicate(true)
	sp_no_special.replacements.soviet.erase("special")
	var sp_missing_res: Dictionary = CrimeaMatch.apply(sp_no_special, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": sp_index, "steps": 1}, game)
	expect.call(not sp_missing_res.ok and str(sp_missing_res.get("errorCode", "")) == "crimea:rebuild-special"
		and (sp_no_special.deadPile as Array).size() == 7 and int(sp_no_special.replacements.soviet.pax) == 10,
		"克里米亚 04 重建 · 无 Special 结果时拒绝特殊重建且不改状态")
	var sp_res: Dictionary = CrimeaMatch.apply(sp_state, "soviet",
		{"type": "rebuild-dead-unit", "deadIndex": sp_index, "steps": 1}, game)
	var sp_piece: Dictionary = _rebuilt_in_box(sp_state, "novorossiysk", "crm_0123")
	var sp_log: Array = sp_state.get("rebuilds", [])
	var sp_after_proj: Dictionary = CrimeaProj.project({"phase": "reinforcement", "actor": "soviet"}, sp_state)
	var sp_row: Dictionary = {}
	for raw_row: Variant in (sp_after_proj.modules.replacement.window.rows as Array):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("label", "")) == "重建 Sov 25 Arty Rgt":
			sp_row = raw_row
			break
	expect.call(sp_res.ok and int(sp_state.replacements.soviet.pax) == 10
		and int(sp_state.replacements.soviet.get("special", 0)) == 0
		and (sp_state.deadPile as Array).size() == 6
		and not sp_piece.is_empty() and str(sp_piece.get("location", {}).get("id", "")) == "novorossiysk"
		and sp_log.size() == 1 and int(sp_log[0].get("special", 0)) == 1
		and int(sp_log[0].get("pax", -1)) == 0
		and str(sp_row.get("value", "")) == "1步 · 特殊重建×1 · Novorossiysk Box",
		"克里米亚 04 重建 · Special 重建炮兵营扣 1 个 Special、不扣 Pax，落 Novorossiysk Box 并记录投影行")
	var expiry_state: Dictionary = base.duplicate(true)
	expiry_state["kind"] = "playing"
	expiry_state["turn"] = 2
	expiry_state["date"] = "1942-06-08"
	expiry_state["cursor"] = Phase.player_turn_start("soviet")
	expiry_state.cursor["phase"] = Phase.REINFORCEMENT
	expiry_state["weather"] = {"ground": "dry", "flight": "normal", "rolled": true, "iceTrack": "inactive"}
	expiry_state["replacements"] = {"soviet": {"pax": 10, "eq": [4], "special": 1}}
	expiry_state["supplyRolls"] = {"2:soviet": {"turn": 2, "side": "soviet", "tokens": 0}}
	expiry_state["replacementRolls"] = {"2:soviet": {"turn": 2, "side": "soviet", "result": {}}}
	var expiry_res: Dictionary = CrimeaMatch.apply(expiry_state, "soviet", {"type": "complete-phase"}, game)
	expect.call(expiry_res.ok and int(expiry_state.replacements.soviet.pax) == 10
		and not expiry_state.replacements.soviet.has("eq")
		and not expiry_state.replacements.soviet.has("special"),
		"克里米亚 04 重建 · 结束增援阶段时未用 Eq/Special 结果作废，Pax 继续留存（1.10a）")


static func _rebuilt_in_box(state: Dictionary, box: String, def_id: String) -> Dictionary:
	var offmap: Variant = state.get("offMap", {})
	if not offmap is Dictionary:
		return {}
	var entries: Variant = (offmap as Dictionary).get(box, [])
	if not entries is Array:
		return {}
	for raw: Variant in (entries as Array):
		if raw is Dictionary and str((raw as Dictionary).get("group", "")) == "rebuilt" \
				and str((raw as Dictionary).get("unitId", "")) == def_id:
			return raw
	return {}


static func _rebuilt_on_map(state: Dictionary, side: String, def_id: String) -> Dictionary:
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("group", "")) == "rebuilt" \
				and str((raw as Dictionary).get("side", "")) == side \
				and str((raw as Dictionary).get("unitId", "")) == def_id:
			return raw
	return {}


static func _send(session: RefCounted, type: String, fields := {}, seat := "", id := "") -> Dictionary:
	var request := {"kind": "command", "action": fields.merged({"type": type})}
	if not seat.is_empty():
		request["seat"] = seat
	if not id.is_empty():
		request["id"] = id
	return session.dispatch(request)


## TFB 03「维捷布斯克：冬季围城」：初设（轴心先放机）→ 6 回合全流程 → 终局轴心胜利。
## 覆盖每回合苏军 3 SP 可变补员、轴心 4 SP / 2 Pax / 1 Alert、到达表（Tiger Co、Tiger Repl 记账、3rd Pz Army HQ）、
## 29 Dec 十条撤编、Turn 6 进攻姿态满 9 回合强制整编与维捷布斯克胜负判定。
static func _tfb03_vitebsk_flow(expect: Callable) -> void:
	var opened: Dictionary = Session.open("tfb", "03-vitebsk-winter-siege", 1234)
	expect.call(opened.ok, "TFB 03 会话可打开 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var view: Dictionary = session.view()
	expect.call(str(view.state.get("kind", "")) == "setup" and str(view.actor) == "axis"
		and (view.state.get("airPending", []) as Array).size() == 28
		and (view.state.units as Dictionary).size() == 246,
		"TFB 03 初设轴心先部署，28 架待置机与 246 枚盘面单位入库")
	var fronts_start: Array = session.l2_view().modules.get("front_posture", {}).get("fronts", [])
	expect.call(fronts_start.size() == 2
		and str((fronts_start[0] as Dictionary).get("postureLabel", "")) == "进攻"
		and int((fronts_start[0] as Dictionary).get("turnsInPosture", 0)) == 4
		and int((fronts_start[1] as Dictionary).get("turnsInPosture", 0)) == 4,
		"TFB 03 L2 投影给出两张方面军卡（进攻姿态第 4 回合）")
	var setup_guard := 0
	var axis_placed := 0
	var soviet_placed := 0
	while str(session.view().state.get("kind", "")) == "setup" and setup_guard < 6:
		setup_guard += 1
		var current: Dictionary = session.view()
		var actor := str(current.actor)
		var bases: Array = _tfb03_bases(session, actor)
		var plane_guard := 0
		while plane_guard < 60:
			plane_guard += 1
			var target_id := ""
			for raw_plane: Variant in current.state.get("airPending", []):
				if raw_plane is Dictionary and str((raw_plane as Dictionary).get("side", "")) == actor:
					target_id = str((raw_plane as Dictionary).get("id", ""))
					break
			if target_id == "":
				break
			var placed_count: int = axis_placed if actor == "axis" else soviet_placed
			var placed: Dictionary = _send(session, "place-aircraft", {"aircraftId": target_id,
				"hex": str(bases[placed_count % bases.size()]) if not bases.is_empty() else ""})
			expect.call(placed.ok, "TFB 03 %s 飞机可落三级/二级/一级空军基地（%s）" % [actor, placed.get("errorMessage", "")])
			if not placed.ok:
				return
			if actor == "axis":
				axis_placed += 1
			else:
				soviet_placed += 1
			current = session.view()
		var confirmed: Dictionary = _send(session, "confirm-setup")
		expect.call(confirmed.ok, "TFB 03 %s 确认初设（%s）" % [actor, confirmed.get("errorMessage", "")])
		if not confirmed.ok:
			return
	var playing: Dictionary = session.view()
	expect.call(axis_placed == 7 and soviet_placed == 21 and str(playing.state.get("kind", "")) == "playing"
		and str(playing.actor) == "soviet" and str(playing.date) == "1943-12-15",
		"TFB 03 初设轴心 7 架先落机、苏军 21 架后落机，进入 1943-12-15 苏军回合")
	var saw_soviet_gate := false
	var saw_regroup_gate := false
	var steps := 0
	while not bool(session.view().state.get("ended", false)) and steps < 400:
		steps += 1
		var vw: Dictionary = session.view()
		var actor := str(vw.actor)
		var phase := str(vw.phase)
		var turn := int(vw.get("turn", 1))
		if phase == "reinforcement" and actor == "soviet":
			var regroup_due := false
			for raw_front: Variant in TfbMatch._front_hq_units(vw.state, session._game):
				var fhq: Dictionary = raw_front
				if str(fhq.get("posture", "")) == "offensive" \
						and TfbMatch.Command.must_regroup(int(fhq.get("turnsInPosture", 0))):
					regroup_due = true
			if regroup_due:
				var blocked: Dictionary = _send(session, "complete-phase")
				expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "tfb:front-regroup"
					and not saw_regroup_gate,
					"TFB 03 第 6 回合方面军进攻姿态满 9 回合，未转整编前苏军增援阶段不得收口")
				saw_regroup_gate = true
				for raw_front: Variant in TfbMatch._front_hq_units(session.view().state, session._game):
					var fhq2: Dictionary = raw_front
					if str(fhq2.get("posture", "")) != "offensive":
						continue
					var switched: Dictionary = _send(session, "front-posture",
						{"unitId": str(fhq2.get("id", "")), "posture": "regrouping"})
					expect.call(switched.ok, "TFB 03 %s 在苏军增援阶段转为整编（%s）"
						% [str(fhq2.get("ref", "")), switched.get("errorMessage", "")])
					if not switched.ok:
						return
			if turn == 1 and not saw_soviet_gate:
				var early: Dictionary = _send(session, "complete-phase")
				expect.call(not early.ok and str(early.get("errorCode", "")) == "tfb:soviet-reinforcements-open",
					"TFB 03 苏军增援阶段未放完 3 SP 补员前不得收口")
				saw_soviet_gate = true
			var sov_hqs: Array = session.view().state.get("sovietReinforcementHqs", [])
			var sov_pick := str(sov_hqs[0]) if not sov_hqs.is_empty() else ""
			if sov_hqs.has("B25.21"):
				sov_pick = "B25.21"
			var sov_opt: Dictionary = session.view().standardOptions.get("sovietReinforcement", {})
			if int(sov_opt.get("remaining", 0)) > 0:
				var placed_sp: Dictionary = _send(session, "tfb-reinforce-soviet-sp",
					{"hex": sov_pick, "sp": int(sov_opt.get("remaining", 0))})
				expect.call(placed_sp.ok, "TFB 03 第 %d 回合苏军补员 SP 放到 %s（%s）"
					% [turn, sov_pick, placed_sp.get("errorMessage", "")])
				if not placed_sp.ok:
					return
		if phase == "reinforcement" and actor == "axis":
			var arrivals: Dictionary = session.view().standardOptions.get("arrivals", {})
			for raw_e: Variant in arrivals.get("entries", []):
				var entry: Dictionary = raw_e
				var spots: Array = entry.get("hexes", []) if entry.get("hexes") is Array else []
				var arr: Dictionary = _send(session, "tfb-arrival-place", {"ref": str(entry.get("ref", "")),
					"hex": str(spots[0]) if not spots.is_empty() else ""})
				expect.call(arr.ok, "TFB 03 第 %d 回合轴心到达表 %s 落盘（%s）"
					% [turn, str(entry.get("ref", "")), arr.get("errorMessage", "")])
				if not arr.ok:
					return
			var axis_view: Dictionary = session.view()
			var status: Dictionary = TfbMatch._axis_reinforcement_status(axis_view.state)
			var config: Dictionary = axis_view.state.axisReinforcementConfig
			var ahqs: Array = axis_view.state.get("axisReinforcementHqs", [])
			var hq := str(ahqs[0]) if not ahqs.is_empty() else ""
			var left_sp := int(config.get("sp", 0)) - int(status.get("sp", 0))
			if left_sp > 0:
				var placed_a: Dictionary = _send(session, "tfb-reinforce-sp", {"hex": hq, "sp": left_sp})
				expect.call(placed_a.ok, "TFB 03 第 %d 回合轴心 %d SP 放到 %s（%s）"
					% [turn, left_sp, hq, placed_a.get("errorMessage", "")])
				if not placed_a.ok:
					return
			var left_pax := int(config.get("pax", 0)) - int(status.get("pax", 0))
			if left_pax > 0:
				var placed_pax: Dictionary = _send(session, "tfb-reinforce-pax", {"hex": hq, "pax": left_pax})
				expect.call(placed_pax.ok, "TFB 03 第 %d 回合轴心 %d Pax 放到 %s（%s）"
					% [turn, left_pax, hq, placed_pax.get("errorMessage", "")])
				if not placed_pax.ok:
					return
			if int(status.get("alerts", 0)) < int(config.get("alertDraws", 0)):
				var drawn: Dictionary = _send(session, "tfb-reinforce-alert", {"hex": hq})
				expect.call(drawn.ok, "TFB 03 第 %d 回合轴心抽 1 枚随机 Alert（%s）"
					% [turn, drawn.get("errorMessage", "")])
				if not drawn.ok:
					return
		if phase == "supply":
			_tfb03_drive_supply(session, actor)
		if phase == "movement":
			_tfb03_relieve_stacking(session, actor)
		var done: Dictionary = _send(session, "complete-phase")
		expect.call(done.ok, "TFB 03 第 %d 回合 %s %s 阶段可收口（%s）"
			% [turn, actor, phase, done.get("errorMessage", "")])
		if not done.ok:
			return
		var after: Dictionary = session.view()
		if actor == "axis" and phase == "reinforcement" and turn == 1:
			expect.call(int((after.state.replacements.get("axis", {}) as Dictionary).get("pax", 0)) == 2
				and (after.state.get("arrivalsPlaced", []) as Array).size() == 3
				and (after.state.get("alertDraws", []) as Array).size() == 1,
				"TFB 03 第 1 回合轴心三枚 Tiger Co 落盘、2 Pax 入补员池并抽 1 枚 Alert")
		if actor == "soviet" and phase == "reinforcement" and turn == 1:
			expect.call(int((after.state.get("sovietReinforcement", {}) as Dictionary).get("sp", 0)) == 3,
				"TFB 03 第 1 回合苏军 3 SP 可变补员全部落盘")
		if actor == "axis" and phase == "cleanup" and turn == 1:
			var grants: Array = after.state.get("arrivalGrants", [])
			expect.call(int(after.state.turn) == 2 and str(after.state.get("date", "")) == "1943-12-19"
				and grants.size() == 1 and str((grants[0] as Dictionary).get("kind", "")) == "rp"
				and str(after.state.weather.get("ground", "")) == "freeze"
				and str(after.state.weather.get("flight", "")) == "limited",
				"TFB 03 第 2 回合 1943-12-19 开局记入 Tiger Repl 到达补员并保持 Freeze/Limited Flight")
		if actor == "axis" and phase == "cleanup" and turn == 4:
			var wd_refs: Array = []
			for raw_wd: Variant in after.state.get("withdrawals", []):
				wd_refs.append(str((raw_wd as Dictionary).get("ref", "")))
			var hq_left := false
			for raw_unit: Variant in (after.state.units as Dictionary).values():
				if raw_unit is Dictionary and str((raw_unit as Dictionary).get("ref", "")) == "Sov HQ 10th Gd Army":
					hq_left = true
					break
			expect.call(int(after.state.turn) == 5 and str(after.state.get("date", "")) == "1943-12-29"
				and (after.state.get("withdrawals", []) as Array).size() == 10
				and wd_refs.has("Sov HQ 10th Gd Army") and not hq_left
				and str(after.state.weather.get("ground", "")) == "deep-freeze"
				and str(after.state.weather.get("flight", "")) == "none",
				"TFB 03 第 5 回合 1943-12-29：十条撤编移出盘面，天气转 Deep Freeze / No Flight")
	var fin: Dictionary = session.view()
	var fin_state: Dictionary = fin.state
	var fin_victory: Dictionary = fin_state.get("victory", {}) if fin_state.get("victory") is Dictionary else {}
	expect.call(steps > 60 and bool(fin_state.get("ended", false)) and str(fin_state.get("outcome", "")) == "axis"
		and int(fin.get("turn", 0)) == 6 and str(fin.get("date", "")) == "1944-01-01"
		and str(fin_victory.get("level", "")) == "victory"
		and (fin_victory.get("facts", {}) as Dictionary).get("axisOccupiesVitebsk", false) == true
		and (fin_victory.get("facts", {}) as Dictionary).get("axisTraceWithoutKessel", false) == true,
		"TFB 03 走完 6 回合终局：轴心占住维捷布斯克且处于无需 Kessel HQ 的追溯补给，判轴心胜利")
	expect.call(saw_soviet_gate and saw_regroup_gate
		and (fin_state.get("withdrawals", []) as Array).size() == 10
		and (fin_state.get("arrivalGrants", []) as Array).size() == 1,
		"TFB 03 全流程触发苏军补员闸门与第 6 回合强制整编闸门，撤离 10 条、到达补员记账 1 条")
	var finish: Dictionary = session.view().standardOptions
	expect.call(finish is Dictionary, "TFB 03 终局后标准选项仍可投影")


static func _tfb03_bases(session: RefCounted, side: String) -> Array:
	var features: Dictionary = session._game.data.setup.get("features", {})
	var keys: Array = ["%s_level3_air_bases" % side, "%s_level2_air_bases" % side, "%s_level1_air_bases" % side] \
		if side == "axis" else ["level3_air_bases", "level2_air_bases", "level1_air_bases"]
	var out: Array = []
	for key: String in keys:
		for raw_hex: Variant in features.get(key, []):
			if not out.has(str(raw_hex)):
				out.append(str(raw_hex))
	return out


static func _tfb03_drive_supply(session: RefCounted, actor: String) -> void:
	var guard := 0
	while not bool((session.view().state.get("supplySummary", {}) as Dictionary).get("canClose", false)) and guard < 300:
		guard += 1
		var summary: Dictionary = session.view().state.get("supplySummary", {})
		var pending: Dictionary = summary.get("pending", {}) if summary.get("pending") is Dictionary else {}
		if not pending.is_empty():
			var losses := {}
			var need := int(pending.get("losses", 0))
			for raw_row: Variant in pending.get("units", []):
				if need <= 0:
					break
				var piece: Dictionary = raw_row
				var take: int = mini(need, int(piece.get("steps", 0)))
				if take > 0:
					losses[str(piece.get("id", ""))] = take
					need -= take
			_send(session, "supply-assign", {"losses": losses})
			continue
		var groups: Array = summary.get("groups", []) if summary.get("groups") is Array else []
		if groups.is_empty():
			break
		var group: Dictionary = groups[0]
		var payments: Array = group.get("payments", []) if group.get("payments") is Array else []
		var source := str((payments[0] as Dictionary).get("id", "")) if not payments.is_empty() else ""
		_send(session, "supply-choose", {"hex": str(group.get("hex", "")), "source": source})


## 测试侧 RE 口径（§4.6 印刷 RE 减步损，最低 0），只用于估算移动落点负载。
static func _tfb03_re(unit: Dictionary) -> float:
	return maxf(0.0, float(unit.get("printedRe", 0.0)) - int(unit.get("stepsLost", 0)))


## 初设三处超堆叠（B16.29 / B17.24 / B25.21）在苏军移动阶段疏解：可动者移出，需加油者用本格补给。
static func _tfb03_relieve_stacking(session: RefCounted, side: String) -> void:
	var guard := 0
	while guard < 12:
		guard += 1
		var overs: Array = Stacking.overstacked_hexes(session.view().state, side)
		if overs.is_empty():
			return
		var fixed := false
		var hex := str((overs[0] as Dictionary).get("hex", ""))
		var sums := {}
		for u: Dictionary in (session.view().state.units as Dictionary).values():
			if str(u.get("side", "")) != side:
				continue
			sums[str(u.get("hex", ""))] = float(sums.get(str(u.get("hex", "")), 0.0)) + _tfb03_re(u)
		for u: Dictionary in (session.view().state.units as Dictionary).values():
			if str(u.get("side", "")) != side or str(u.get("hex", "")) != hex or not bool(u.get("combat", false)):
				continue
			var planned: Dictionary = session.dispatch({"kind": "plan-movement", "unitId": str(u.get("id", ""))})
			if not planned.ok and str(planned.get("errorCode", "")) == "move:fuel":
				for dk: Variant in (session.view().state.dumps as Dictionary):
					var dump: Dictionary = session.view().state.dumps[dk]
					if str(dump.get("side", "")) != side or str(dump.get("hex", "")) != hex \
							or int(dump.get("tokens", 0)) < 1:
						continue
					var fueled: Dictionary = _send(session, "fuel-unit", {"unitId": str(u.get("id", "")),
						"source": str(dk)})
					if fueled.ok:
						planned = session.dispatch({"kind": "plan-movement", "unitId": str(u.get("id", ""))})
					break
			if not planned.ok:
				continue
			for dest: Variant in (planned.value.paths as Dictionary).keys():
				if float(sums.get(str(dest), 0.0)) + _tfb03_re(u) > float(Stacking.limit()):
					continue
				var moved: Dictionary = _send(session, "move-ground", {"unitId": str(u.get("id", "")),
					"target": str(dest)})
				if moved.ok:
					fixed = true
					break
			if fixed:
				break
		if not fixed:
			return