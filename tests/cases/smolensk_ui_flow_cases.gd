extends RefCounted

## 斯摩棱斯克真实接入回归：单枚停车/逐步撤销、初设飞机容量与盒位、四题界面接线守卫。

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const SetupUI := preload("res://scripts/view/series_ui/series_setup_ui.gd")
const CombatUI := preload("res://scripts/view/series_ui/series_combat_ui.gd")
const MoveUI := preload("res://scripts/view/series_ui/series_move_ui.gd")
const AirBasing := preload("res://works/smolensk/runtime/air_basing.gd")
const StackMovement := preload("res://works/smolensk/runtime/stack_movement.gd")
const Table := preload("res://works/smolensk/view/table.gd")
const AdvanceUI := preload("res://scripts/view/series_ui/series_advance_ui.gd")
const RetreatUI := preload("res://scripts/view/series_ui/series_retreat_ui.gd")
const Canvas := preload("res://works/smolensk/view/map_canvas.gd")
const ReinfUI := preload("res://scripts/view/series_ui/series_reinforcement_ui.gd")
const PaymentUI := preload("res://scripts/view/series_ui/series_payment_ui.gd")
const AirUI := preload("res://scripts/view/series_ui/series_air_ui.gd")
const ActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")
const SetupPlacement := preload("res://works/smolensk/runtime/setup_placement.gd")
const SupplyUI := preload("res://scripts/view/series_ui/series_supply_ui.gd")
const FuelUI := preload("res://scripts/view/series_ui/series_fuel_ui.gd")
const BarrageUI := preload("res://scripts/view/series_ui/series_barrage_ui.gd")
const Rng := preload("res://scripts/core/rng.gd")
const SupplyRuntime := preload("res://works/smolensk/runtime/supply.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_stop_and_session(expect, compare)
	_wagon_stop(expect, compare)
	_stack_stop(expect, compare)
	_undo_step(expect, compare)
	_setup_air(expect, compare)
	_fixed_setup(expect, compare)
	_combat_fixed(expect, compare)
	_overrun_fixed(expect, compare)
	_advance_flow(expect, compare)
	_retreat_attacker_multi(expect, compare)
	_retreat_both_sides(expect, compare)
	_retreat_defender_multi(expect, compare)
	_retreat_rule_atomic(expect, compare)
	_retreat_unable(expect, compare)
	_retreat_stale_feedback(expect, compare)
	_retreat_followers_flow(expect, compare)
	_retreat_extra_two_stacks(expect, compare)
	_reinforcement_screens(expect, compare)
	_reinforcement_arrival_flow(expect, compare)
	_reinforcement_roll_same_window(expect, compare)
	_reinforcement_slow_flow(expect, compare)
	_reinforcement_rebuild_flow(expect, compare)
	_refit_payment_flow(expect, compare)
	_air_flow_no_combat(expect, compare)
	_air_flow_combat(expect, compare)
	_air_flow_interception(expect, compare)
	_air_transfer_capacity(expect, compare)
	_rail_status_help_flow(expect, compare)
	_fog_projection_flow(expect, compare)
	_supply_phase_flow(expect, compare)
	_fuel_three_paths_flow(expect, compare)
	_barrage_ui_flow(expect, compare)
	_source_guards(expect)


static func _movement_game() -> RefCounted:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	if game.state.phase == Phase.AIRCRAFT_REFIT:
		game.advance()
	return game


static func _stop_and_session(expect: Callable, compare: Callable) -> void:
	var game := _movement_game()
	if game == null:
		expect.call(false, "停车回归 · 开局面可用")
		return
	compare.call(game.state.phase, Phase.MOVEMENT, "停车回归 · 已到移动阶段")
	var motor := ""
	for unit: Dictionary in game.state.units.values():
		if unit.side == "axis" and unit.kind == "ground" and unit.hex != "" and str(unit.get("definitionId", "")).contains("motorized"):
			motor = str(unit.id)
			break
	expect.call(motor != "", "停车回归 · 有轴心机动单位")
	if motor == "":
		return
	var other := ""
	for unit: Dictionary in game.state.units.values():
		if str(unit.id) != motor and unit.side == "axis" and unit.kind == "ground" and unit.hex != "":
			other = str(unit.id)
			break
	expect.call(other != "", "停车回归 · 有另一枚本方单位作对照")
	var session: RefCounted = MatchSession.from_match(game)
	var stopped: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "stop", "unitId": motor}})
	expect.call(stopped.ok, "停车回归 · 会话 stop 命令成功 %s" % str(stopped.get("errorMessage", "")))
	expect.call(bool(game.state.stopped.get(motor, false)), "停车回归 · 停车写入段内状态")
	expect.call(not game.state.stopped.has(other), "停车回归 · 只停该枚不牵连同堆其它枚")
	var denied: Dictionary = game.move_plan(motor)
	expect.call(not denied.ok, "停车回归 · 停车后该枚不能再移动")
	game.clear_caches()
	var again: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "stop", "unitId": motor}})
	expect.call(again.ok and str(session.view().get("phase", "")) == "movement", "停车回归 · 重复停车幂等")
	var enemy := ""
	for unit: Dictionary in game.state.units.values():
		if unit.side == "soviet" and unit.hex != "":
			enemy = str(unit.id)
			break
	if enemy != "":
		var bad: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
			"action": {"type": "stop", "unitId": enemy}})
		expect.call(not bad.ok and str(bad.get("errorCode", "")) == "smolensk:stop-owner",
			"停车回归 · 不能替对方单位停车")



static func _stack_stop(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "00-vitebsk")
	expect.call(loaded.ok, "堆叠停车 · 开局面可用")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.advance()
	var session: RefCounted = MatchSession.from_match(game)
	var ids := ["land-39", "land-40"]
	var destination := "15.27"
	var moved: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "move", "unitIds": ids, "target": destination}})
	expect.call(moved.ok and game.state.moving == ids, "堆叠停车 · 两枚走一格后保持移动组")
	if not moved.ok:
		return
	# 底栏选中 A：只停 A，B 仍可继续移动；A 留在原地不动。
	var table := Table.new()
	table._game = game
	table._session = session
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	table._unit_id = ids[0]
	table._selected_hex = destination
	table._action = "unit"
	table._select_unit(ids[0])
	expect.call(bool(game.state.stopped.get(ids[0], false)), "堆叠停车 · 点底栏 A 只停 A")
	expect.call(not game.state.stopped.has(ids[1]), "堆叠停车 · 同组 B 未被牵连")
	expect.call(game.state.units[ids[0]].hex == destination, "堆叠停车 · A 留在原地")
	expect.call(game.state.moving == [ids[1]] and game.move_plan(ids[1]).ok,
		"堆叠停车 · B 仍可继续移动")
	expect.call(not game.move_plan(ids[0]).ok, "堆叠停车 · A 不能再走")
	# 再点 B：最后一枚停下才收窗。
	table._select_unit(ids[1])
	expect.call(game.state.moving.is_empty() and bool(game.state.stopped.get(ids[1], false)),
		"堆叠停车 · 最后一枚停下收窗")
	expect.call(table._unit_id == "" and table._action == "", "堆叠停车 · 最后一枚停后关闭窗口")
	table.free()
	# 逐步撤销：两枚一起移动后退回一格（单格路径即退回起点）。
	var loaded2 := Match.start(1977, "00-vitebsk")
	var game2: RefCounted = loaded2.value
	game2.advance()
	var session2: RefCounted = MatchSession.from_match(game2)
	var plan: Dictionary = StackMovement.plan(game2, ids)
	expect.call(plan.ok and plan.value.paths.has(destination), "堆叠停车 · 堆叠路径可规划")
	var before_hexes := {}
	for id: String in ids:
		before_hexes[id] = game2.state.units[id].hex
	expect.call(session2.dispatch({"kind": "command", "revision": session2.revision(),
		"action": {"type": "move", "unitIds": ids, "target": destination}}).ok, "堆叠停车 · 堆叠移动成功")
	expect.call(session2.can_undo_step(), "堆叠停车 · 堆叠移动后可撤销一步")
	var undone: Dictionary = session2.undo_step()
	expect.call(undone.ok and bool(undone.value.get("atOrigin", false)), "堆叠停车 · 单格移动撤回退至起点")
	for id: String in ids:
		compare.call(game2.state.units[id].hex, str(before_hexes[id]), "堆叠停车 · 撤销后 %s 回起点" % id)
	expect.call(session2.can_undo_step() == false, "堆叠停车 · 起点后不再提供撤销")
	expect.call(session2.dispatch({"kind": "command", "revision": session2.revision(),
		"action": {"type": "move", "unitIds": ids, "target": destination}}).ok,
		"堆叠停车 · 退至起点可重走")

static func _undo_step(expect: Callable, compare: Callable) -> void:
	var game := _movement_game()
	if game == null:
		expect.call(false, "撤销回归 · 开局面可用")
		return
	var motor := ""
	for unit: Dictionary in game.units_at("14.27"):
		if str(unit.get("definitionId", "")) == "ax-motorized-ge-20-mtr-76-mot-inf":
			motor = str(unit.id)
			break
	expect.call(motor != "", "撤销回归 · 找到可移动单位")
	if motor == "":
		return
	game.flip_unit(motor)
	var motor_unit: Dictionary = game.state.units[motor]
	var sources: Array = game.payment_sources(motor_unit, 1)
	expect.call(not sources.is_empty(), "撤销回归 · 有供油来源")
	if sources.is_empty():
		return
	expect.call(game.fuel_unit(motor, str(sources[0].id)).ok, "撤销回归 · 供油后开拔")
	game.clear_caches()
	var plan: Dictionary = game.move_plan(motor)
	expect.call(plan.ok, "撤销回归 · 移动规划成功")
	if not plan.ok:
		return
	var origin := str(game.state.units[motor].hex)
	var target := ""
	var target_path: Array = []
	for hex: Variant in plan.value.paths:
		var path: Array = plan.value.paths[hex]
		if path.size() >= 3:
			target = str(hex)
			target_path = path.duplicate()
			break
	expect.call(target != "" and target_path.size() >= 3, "撤销回归 · 存在至少两格路径")
	if target == "":
		return
	var session: RefCounted = MatchSession.from_match(game)
	var moved: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "move", "unitId": motor, "target": target}})
	expect.call(moved.ok, "撤销回归 · 会话移动成功 %s" % str(moved.get("errorMessage", "")))
	if not moved.ok:
		return
	compare.call(str(game.state.units[motor].hex), target, "撤销回归 · 已到目的地")
	expect.call(session.can_undo_step(), "撤销回归 · 未封账可逐步撤销")
	var once: Dictionary = session.undo_step()
	expect.call(once.ok and not bool(once.value.atOrigin), "撤销回归 · 撤回一次退最后一格")
	compare.call(str(game.state.units[motor].hex), str(target_path[target_path.size() - 2]),
		"撤销回归 · 落在路径倒数第二格")
	expect.call(session.can_undo_step(), "撤销回归 · 仍可继续撤到起点")
	while session.can_undo_step():
		var step: Dictionary = session.undo_step()
		if not step.ok:
			break
	compare.call(str(game.state.units[motor].hex), origin, "撤销回归 · 撤至起点")
	expect.call(not session.can_undo_step(), "撤销回归 · 起点处无更多步可撤")
	# 重新移动后执行其它命令即封账，不可再越界回到上一格。
	var again: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "move", "unitId": motor, "target": str(target_path[1])}})
	if again.ok:
		expect.call(session.can_undo_step(), "撤销回归 · 再次移动后可撤一步")
		var parked: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
			"action": {"type": "stop", "unitId": motor}})
		expect.call(parked.ok, "撤销回归 · 停车使移动封账")
		expect.call(not session.can_undo_step(), "撤销回归 · 封账后不再提供逐步撤销")
		var sealed: Dictionary = session.undo_step()
		expect.call(not sealed.ok and str(sealed.get("errorCode", "")) == "move-undo-sealed",
			"撤销回归 · 封账后撤销被拒")
	else:
		expect.call(false, "撤销回归 · 起点可重新移动 %s" % str(again.get("errorMessage", "")))


static func _air_unit(id: String, hex: String, active: bool, steps := 2) -> Dictionary:
	return {"id": id, "side": "axis", "kind": "aircraft", "hex": hex, "box": "" if hex != "" else "air",
		"active": active, "steps": steps, "printedSteps": 2, "stepsLost": 2 - steps,
		"definitionId": "fixture-air", "name": id, "reduced": steps < 2}


static func _setup_air(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "初设飞机 · 战役剧本可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	expect.call(game.is_setup_open() and game.actor() == "axis", "初设飞机 · 开局在轴心初设")
	var base_hex := ""
	for base: Dictionary in game.state.airBases:
		if str(base.get("side", "")) == "axis" and game.board.area.has(str(base.get("hex", ""))):
			base_hex = str(base.hex)
			base["level"] = 3
			base["airstrip"] = false
			break
	expect.call(base_hex != "", "初设飞机 · 有轴心基地作三级测试格")
	if base_hex == "":
		return
	var units := {}
	for index: int in range(7):
		var id := "fixture-active-%d" % index
		units[id] = _air_unit(id, base_hex, true)
	units["fixture-box-active"] = _air_unit("fixture-box-active", "", true)
	units["fixture-box-active2"] = _air_unit("fixture-box-active2", "", true)
	units["fixture-box-inactive"] = _air_unit("fixture-box-inactive", "", false)
	game.state["units"] = units
	game.clear_caches()
	compare.call(SetupUI.sole_active_count(units.values(), base_hex), 7, "初设飞机 · 三级基地已满 7 架激活")
	var eighth: Dictionary = game.setup_move_unit("fixture-box-active", base_hex)
	expect.call(not eighth.ok and str(eighth.get("errorCode", "")) == "14.2a",
		"初设飞机 · 三级机场 7 架后拒绝第 8 架")
	expect.call(str(game.state.units["fixture-box-active"].hex) == "", "初设飞机 · 拒绝后飞机仍留在盒内")
	var inactive: Dictionary = game.setup_move_unit("fixture-box-inactive", base_hex)
	expect.call(inactive.ok and str(game.state.units["fixture-box-inactive"].hex) == base_hex,
		"初设飞机 · 非激活不占机位可落位")
	var non_base := ""
	for hex: Variant in game.board.area:
		if str(hex) == base_hex:
			continue
		var has_base := false
		for base: Dictionary in game.state.airBases:
			if str(base.get("hex", "")) == str(hex):
				has_base = true
				break
		if not has_base:
			non_base = str(hex)
			break
	if non_base != "":
		var bad_place: Dictionary = game.setup_move_unit("fixture-box-active", non_base)
		expect.call(not bad_place.ok and str(bad_place.get("errorCode", "")) == "setup:airbase",
			"初设飞机 · 非机场格拒绝飞机落位")
		expect.call(str(game.state.units["fixture-box-active"].hex) == "", "初设飞机 · 非机场拒绝不改变位置")
	var batch_full: Dictionary = game.setup_move_units(["fixture-box-active", "fixture-box-active2"], base_hex)
	expect.call(not batch_full.ok and str(batch_full.get("errorCode", "")) == "14.2a",
		"初设飞机 · 批量超容量整批拒绝")
	expect.call(str(game.state.units["fixture-box-active"].hex) == ""
		and str(game.state.units["fixture-box-active2"].hex) == "",
		"初设飞机 · 批量拒绝不做部分落位")
	var boxed: Dictionary = game.setup_move_unit("fixture-active-0", AirBasing.BOX)
	expect.call(boxed.ok and str(game.state.units["fixture-active-0"].hex) == ""
		and str(game.state.units["fixture-active-0"].get("box", "")) == "air",
		"初设飞机 · 激活飞机可收入图外空军盒")
	expect.call(game.setup_move_unit("fixture-active-1", AirBasing.BOX).ok, "初设飞机 · 再腾出一个机位")
	game.clear_caches()
	var batch_ok: Dictionary = game.setup_move_units(["fixture-box-active", "fixture-box-active2"], base_hex)
	expect.call(batch_ok.ok and str(game.state.units["fixture-box-active"].hex) == base_hex
		and str(game.state.units["fixture-box-active2"].hex) == base_hex,
		"初设飞机 · 批量容量内整批落位")
	var session: RefCounted = MatchSession.from_match(game)
	var via_session: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "setup-air-batch", "unitIds": ["fixture-active-0", "fixture-active-1"], "hex": base_hex}})
	expect.call(not via_session.ok and str(via_session.get("errorCode", "")) == "14.2a",
		"初设飞机 · 会话批量命令整批校验")
	expect.call(str(game.state.units["fixture-active-0"].hex) == "", "初设飞机 · 会话批量拒绝不改盘面")



static func _wagon_stop(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "马车停车 · 战役开局可用")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.clear_caches()
	var wagon := ""
	for unit: Dictionary in game.units_at("05.27"):
		if unit.kind == "transport" and int(unit.get("transportPoints", 0)) == 3:
			wagon = str(unit.id)
			break
	expect.call(wagon != "", "马车停车 · Lepel 05.27 有 3 点马车")
	if wagon == "":
		return
	var plan: Dictionary = game.move_plan(wagon)
	expect.call(plan.ok, "马车停车 · 马车可规划移动")
	if not plan.ok:
		return
	var destination := ""
	var friendly_id := ""
	for raw_hex: Variant in plan.value.paths:
		var hex := str(raw_hex)
		var path: Array = plan.value.paths[hex]
		if path.size() < 2:
			continue
		for unit: Dictionary in game.units_at(hex):
			if unit.side == "axis" and str(unit.id) != wagon and game.move_plan(str(unit.id)).ok:
				destination = hex
				friendly_id = str(unit.id)
				break
		if destination != "":
			break
	expect.call(destination != "" and friendly_id != "", "马车停车 · 存在进友军格的路线")
	if destination == "":
		return
	var session: RefCounted = MatchSession.from_match(game)
	var moved: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "move", "unitId": wagon, "target": destination}})
	expect.call(moved.ok and str(game.state.units[wagon].hex) == destination, "马车停车 · 进入有友军的格")
	expect.call(not game.state.stopped.has(wagon), "马车停车 · 到达友军格后尚未停车")
	var tray_state := {"moving": [wagon, friendly_id], "actor": "axis", "phase": "movement",
		"units": {wagon: game.state.units[wagon], friendly_id: game.state.units[friendly_id]}}
	var clicked: Dictionary = MoveUI.tray_click(tray_state, wagon)
	expect.call(clicked.action == "stop" and clicked.command == {"type": "stop", "unitId": wagon}
		and not clicked.close, "马车停车 · 底栏点马车只停该枚")
	var stopped: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": clicked.command})
	expect.call(stopped.ok and bool(game.state.stopped.get(wagon, false)), "马车停车 · 停车命令落盘")
	expect.call(not game.state.stopped.has(friendly_id), "马车停车 · 同堆友军未被牵连")
	game.clear_caches()
	expect.call(not game.move_plan(wagon).ok, "马车停车 · 停车后该枚不能再走")
	expect.call(game.move_plan(friendly_id).ok, "马车停车 · 同堆友军仍可继续行动")


static func _fixed_setup(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "固定初设 · 开局可用")
		return
	var game: RefCounted = loaded.value
	var unit := _air_unit("fixture-fixed", "05.27", false)
	unit["side"] = "axis"
	unit["kind"] = "ground"
	unit["compliant"] = true
	unit["combat"] = true
	unit["setupFixed"] = true
	unit["mode"] = "combat"
	unit["moveMode"] = false
	unit["reserve"] = false
	game.state.units[unit.id] = unit
	game.clear_caches()
	var moved: Dictionary = game.setup_move_unit("fixture-fixed", "05.28")
	expect.call(not moved.ok and str(moved.get("errorCode", "")) == "setup:fixed",
		"固定初设 · 移动被拒绝")
	var flipped: Dictionary = game.setup_flip_unit("fixture-fixed")
	expect.call(not flipped.ok and str(flipped.get("errorCode", "")) == "setup:fixed",
		"固定初设 · 翻面被拒绝")
	var reserved: Dictionary = game.setup_toggle_reserve("fixture-fixed")
	expect.call(not reserved.ok and str(reserved.get("errorCode", "")) == "setup:fixed",
		"固定初设 · 预备标记调整被拒绝")
	var batch: Dictionary = game.setup_move_units(["fixture-fixed"], "05.28")
	expect.call(not batch.ok and str(batch.get("errorCode", "")) == "setup:fixed",
		"固定初设 · 批量移动整批拒绝")


static func _combat_fixed(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		expect.call(false, "固定战斗 · 开局可用")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.COMBAT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	var motor: Dictionary = {}
	for unit: Dictionary in game.units_at("14.27"):
		if str(unit.get("definitionId", "")) == "ax-motorized-ge-20-mtr-76-mot-inf":
			motor = unit
			break
	expect.call(not motor.is_empty(), "固定战斗 · 找到攻方")
	if motor.is_empty():
		return
	motor.hex = "19.29"
	motor["steps"] = 2
	motor["stepsLost"] = 0
	game.state.dumps["axis:hex:19.29"] = {"side": "axis", "location": "hex", "hex": "19.29", "tokens": 10}
	game.clear_caches()
	var initial: Dictionary = game.state.duplicate(true)
	var declaration: Dictionary = game.state.duplicate(true)
	var before_rng: Dictionary = game.state.rng.duplicate(true)
	var declared: Dictionary = LandCombat.declare(game, [motor.id], "19.28")
	expect.call(declared.ok, "固定战斗 · 宣布战斗成功 %s" % str(declared.get("errorMessage", "")))
	if not declared.ok:
		return
	var defender_id := str(declared.value.defenders[0].id)
	var first: Dictionary = LandCombat.roll(game, [motor.id], "19.28", "axis:hex:19.29", "",
		str(motor.id), defender_id)
	expect.call(first.ok, "固定战斗 · 第一次掷骰成功 %s" % str(first.get("errorMessage", "")))
	if not first.ok:
		return
	var report_first: Dictionary = game.state.pending.duplicate(true)
	var rng_first: Dictionary = game.state.rng.duplicate(true)
	compare.call(report_first.get("code", ""), "AL1o1", "固定战斗 · 固定骰流战果码")
	compare.call(report_first.get("combatDice", []), [4, 1], "固定战斗 · 固定骰流骰面")
	var tokens_first := int(game.state.dumps["axis:hex:19.29"].tokens)
	var decision: Dictionary = CombatUI.first_decision(report_first, {
		"attacker": _steps(game, report_first.get("attackers", [])),
		"defender": _steps(game, report_first.get("defenders", []))})
	var lines: Array = CombatUI.report_lines(report_first)
	expect.call(not lines.is_empty() and decision.stop, "固定战斗 · 结果展示与停点不改骰序")
	expect.call(CombatUI.action_guard(CombatUI.report_signature(report_first),
		CombatUI.report_signature(report_first), "roll").allow == false,
		"固定战斗 · 重复点击不重复掷骰")
	# 同一固定局面与骰流，经过界面分类/展示后重放，战果与骰序一致。
	game.state = initial.duplicate(true)
	game.clear_caches()
	compare.call(game.state.rng, before_rng, "固定战斗 · 重放前骰序一致")
	var redeclared: Dictionary = LandCombat.declare(game, [motor.id], "19.28")
	expect.call(redeclared.ok, "固定战斗 · 重放宣布成功")
	var second: Dictionary = LandCombat.roll(game, [motor.id], "19.28", "axis:hex:19.29", "",
		str(motor.id), str(redeclared.value.defenders[0].id))
	expect.call(second.ok, "固定战斗 · 重放掷骰成功")
	var report_second: Dictionary = game.state.pending.duplicate(true)
	for key: String in ["code", "combatDice", "surpriseDice", "shift", "initialColumn", "column",
			"row", "attack", "defense", "attacker", "defender"]:
		compare.call(report_second.get(key), report_first.get(key), "固定战斗 · 调整前后一致 " + key)
	compare.call(game.state.rng, rng_first, "固定战斗 · 调整前后骰序一致")
	compare.call(int(game.state.dumps["axis:hex:19.29"].tokens), tokens_first,
		"固定战斗 · 不重复扣补给")
	var before_tokens := int(game.state.dumps["axis:hex:19.29"].tokens)
	var again: Dictionary = LandCombat.roll(game, [motor.id], "19.28", "axis:hex:19.29", "",
		str(motor.id), defender_id)
	expect.call(not again.ok and int(game.state.dumps["axis:hex:19.29"].tokens) == before_tokens,
		"固定战斗 · 待结算时重复点击不重扣补给不重掷")
	var report: Dictionary = game.state.pending
	var a := mini(int(report.attacker.option), maxi(0, _steps(game, report.attackers) - int(report.attacker.loss)))
	var d := mini(int(report.defender.option), maxi(0, _steps(game, report.defenders) - int(report.defender.loss)))
	var settled: Dictionary = LandCombat.settle(game, a, d, true)
	expect.call(settled.ok, "固定战斗 · 应用战果进入后续窗口")
	expect.call(CombatUI.next_window(game.state.pending) == _window_of(game.state.pending),
		"固定战斗 · 提交后进入正确撤退或推进窗口")
	compare.call(CombatUI.classify_scenario("no-loss", {"attacker": 2, "defender": 2}).autoSettle,
		true, "固定战斗 · 无损模型自动结算")


static func _steps(game: RefCounted, ids: Variant) -> int:
	var total := 0
	if not ids is Array:
		return 0
	for raw: Variant in ids:
		var id := str(raw)
		if game.state.units.has(id):
			total += int(game.state.units[id].get("steps", 0))
	return total


static func _window_of(pending: Dictionary) -> String:
	if str(pending.get("kind", "")) == "retreat":
		return "retreat"
	if pending.has("advance"):
		return "advance"
	return "closed"


static func _overrun_fixed(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		expect.call(false, "突袭入口 · 开局可用")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state["weather"] = {"ground": "good", "air": "normal"}
	game.state["phaseStartOrigins"] = {}
	var motor: Dictionary = {}
	for unit: Dictionary in game.units_at("14.27"):
		if str(unit.get("definitionId", "")) == "ax-motorized-ge-20-mtr-76-mot-inf":
			motor = unit
			break
	expect.call(not motor.is_empty(), "突袭入口 · 找到攻方")
	if motor.is_empty():
		return
	motor.hex = "19.29"
	motor["fueled"] = true
	motor["allowance"] = 8.0
	game.state.dumps["axis:hex:19.29"] = {"side": "axis", "location": "hex", "hex": "19.29", "tokens": 10}
	game.state["phaseStartOrigins"] = {str(motor.id): "19.29"}
	game.clear_caches()
	var options: Dictionary = LandCombat.overrun_options(game, "19.28")
	expect.call(options.ok, "突袭入口 · 相邻敌格可突袭 %s" % str(options.get("errorMessage", "")))
	if not options.ok:
		return
	var ids: Array = []
	for row: Dictionary in options.value.byOrigin.get("19.29", []):
		ids.append(str(row.id))
	expect.call(ids.has(str(motor.id)), "突袭入口 · 攻方进入突袭名单")
	var declared: Dictionary = LandCombat.overrun_declare(game, ids, "19.28")
	expect.call(declared.ok, "突袭入口 · 宣布突袭成功 %s" % str(declared.get("errorMessage", "")))
	if not declared.ok:
		return
	var defender_id := str(declared.value.defenders[0].id)
	var rolled: Dictionary = LandCombat.overrun_roll(game, ids, "19.28", "axis:hex:19.29", "",
		str(motor.id), defender_id)
	expect.call(rolled.ok and bool(game.state.pending.get("overrun", false)),
		"突袭入口 · 突袭结算进入战果 %s" % str(rolled.get("errorMessage", "")))
	if not rolled.ok:
		return
	var pending: Dictionary = game.state.pending
	expect.call(not CombatUI.report_lines(pending).is_empty(), "突袭入口 · 结果窗可展示奇袭与战果")
	var decision: Dictionary = CombatUI.first_decision(pending, {
		"attacker": _steps(game, pending.get("attackers", [])),
		"defender": _steps(game, pending.get("defenders", []))})
	expect.call(str(decision.get("stage", "")) != "idle", "突袭入口 · 首停点可判定")
	var a := mini(int(pending.attacker.option), maxi(0, _steps(game, pending.attackers) - int(pending.attacker.loss)))
	var d := mini(int(pending.defender.option), maxi(0, _steps(game, pending.defenders) - int(pending.defender.loss)))
	var settled: Dictionary = LandCombat.settle(game, a, d, true)
	expect.call(settled.ok and _window_of(game.state.pending) in ["advance", "closed"],
		"突袭入口 · 提交后可进入推进或结束")


static func _advance_flow(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "00-vitebsk")
	expect.call(loaded.ok, "战后推进 · 开局面可用")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.COMBAT
	game.state.phasing = "axis"
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.units["land-39"].hex = "14.27"
	game.state.units["land-40"].hex = "15.27"
	game.state.pending = {"advance": ["land-39", "land-40"], "hex": "19.29",
		"advanceRequired": true}
	game.clear_caches()
	var session: RefCounted = MatchSession.from_match(game)
	var revision: int = session.revision()
	var before_state: Dictionary = session.state()
	var before_rng: Dictionary = before_state.rng.duplicate(true)
	# 强制推进时运行时拒绝空名单。
	var forced_decline: Dictionary = session.dispatch({"kind": "command", "revision": revision,
		"action": {"type": "combat-advance", "units": []}})
	expect.call(not forced_decline.ok
		and str(forced_decline.get("errorCode", "")) == "smolensk:combat-advance",
		"战后推进 · 强制时运行时拒绝不推进")
	expect.call(session.revision() == revision and session.state().pending.has("advance"),
		"战后推进 · 拒绝不改变修订与待办")
	var table := Table.new()
	table._game = game
	table._session = session
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	# 点防御格全选，预选不改变位置/修订/骰序。
	table._pick_hex("19.29")
	compare.call(table._advance_ids, ["land-39", "land-40"], "战后推进 · 点防御格全选可推进者")
	expect.call(session.revision() == revision, "战后推进 · 预选不推进修订")
	expect.call(session.state().units["land-39"].hex == "14.27"
		and session.state().units["land-40"].hex == "15.27", "战后推进 · 预选不改变位置")
	compare.call(session.state().rng, before_rng, "战后推进 · 预选不改变骰序")
	compare.call(session.state().pending, before_state.pending, "战后推进 · 预选不改变待办")
	# 面板取消一枚后再点格恢复全选。
	table._mark_advance("land-39")
	compare.call(table._advance_ids, ["land-40"], "战后推进 · 面板逐枚取消")
	table._pick_hex("19.29")
	compare.call(table._advance_ids, ["land-39", "land-40"], "战后推进 · 再点防御格恢复全选")
	# 点图逐枚增减；不可推进单位不入预选。
	table._pick_hex("14.27")
	compare.call(table._advance_ids, ["land-40"], "战后推进 · 点图逐枚取消该格可推进者")
	game.state.units["land-41"].hex = "16.27"
	table._pick_hex("16.27")
	compare.call(table._advance_ids, ["land-40"], "战后推进 · 不可推进单位不入预选")
	expect.call(str(table._notice).contains("不可战后推进"), "战后推进 · 不可推进给出拒绝原因")
	compare.call(session.revision(), revision, "战后推进 · 点图选择不消耗修订")
	# 强制时不可放弃。
	table._decline_advance()
	expect.call(session.state().pending.has("advance") and session.revision() == revision,
		"战后推进 · 强制时面板不推进被运行时拒绝")
	# 确认只推进选中者一次。
	var confirm: Dictionary = AdvanceUI.confirm_command(table._advance_state)
	expect.call(bool(confirm.ok) and confirm.command.units == ["land-40"],
		"战后推进 · 确认命令只带选中者")
	table._confirm_advance()
	var after: Dictionary = session.state()
	expect.call(not after.pending.has("advance") and after.units["land-40"].hex == "19.29"
		and after.units["land-39"].hex == "14.27", "战后推进 · 只推进选中者一次")
	compare.call(session.revision(), revision + 1, "战后推进 · 确认只产生一次修订")
	expect.call(table._advance_ids.is_empty() and table._unit_id == "" and table._action == "",
		"战后推进 · 结束后清理预选与旧战斗选择")
	var rev_after: int = session.revision()
	table._pick_hex("19.29")
	expect.call(session.revision() == rev_after and not session.state().pending.has("advance"),
		"战后推进 · 结束后点图不重开旧战斗")
	table.free()
	# 可选推进：不推进允许并清掉待办，不移动任何单位。
	var loaded2 := Match.start(1977, "00-vitebsk")
	var game2: RefCounted = loaded2.value
	game2.state.setupFinished = true
	game2.state.setupSide = ""
	game2.state.phase = Phase.COMBAT
	game2.state.phasing = "axis"
	game2.state.outcome = ""
	game2.state.spent = {}
	game2.state["stopped"] = {}
	game2.state.units["land-39"].hex = "14.27"
	game2.state.pending = {"advance": ["land-39"], "hex": "19.29", "advanceRequired": false}
	game2.clear_caches()
	var session2: RefCounted = MatchSession.from_match(game2)
	var rev2: int = session2.revision()
	var table2 := Table.new()
	table2._game = game2
	table2._session = session2
	table2._hud = Table.Hud.new()
	table2.add_child(table2._hud)
	table2._briefing = false
	table2._pick_hex("19.29")
	compare.call(table2._advance_ids, ["land-39"], "战后推进 · 可选局面预选")
	table2._decline_advance()
	expect.call(not session2.state().pending.has("advance")
		and session2.state().units["land-39"].hex == "14.27", "战后推进 · 可选时可不推进结束")
	compare.call(session2.revision(), rev2 + 1, "战后推进 · 不推进只记一次命令")
	expect.call(table2._advance_ids.is_empty(), "战后推进 · 不推进后清理预选")
	table2.free()

static func _retreat_unit(id: String, side: String, hex: String, label: String) -> Dictionary:
	return {"id": id, "definitionId": "", "name": label, "kind": "ground", "side": side,
		"hex": hex, "combat": true, "attackCapable": true, "mode": "combat", "moveMode": false,
		"disorganized": false, "fueled": true, "allowance": 4.0, "mobility": "leg",
		"printedRe": 4.0, "printedSteps": 4, "steps": 4, "stepsLost": 0}


static func _retreat_battle(attackers: Array, defenders: Array, attacker_option: int,
		defender_option: int, defending_losses: int, extras: Dictionary = {},
		attacker_fields: Dictionary = {}, defender_fields: Dictionary = {}) -> Dictionary:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		return {}
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.COMBAT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	var atk_ids: Array = []
	var def_ids: Array = []
	for index: int in range(attackers.size()):
		var id := "atk-%d" % (index + 1)
		var atk := _retreat_unit(id, "axis", str(attackers[index]), "Attack%d" % index)
		for key: Variant in attacker_fields:
			atk[str(key)] = attacker_fields[key]
		game.state.units[id] = atk
		atk_ids.append(id)
	for index: int in range(defenders.size()):
		var id := "def-%d" % (index + 1)
		var dfn := _retreat_unit(id, "soviet", str(defenders[index]), "Defend%d" % index)
		for key: Variant in defender_fields:
			dfn[str(key)] = defender_fields[key]
		game.state.units[id] = dfn
		def_ids.append(id)
	for key: Variant in extras:
		var extra: Variant = extras[key]
		if extra is Dictionary:
			game.state.units[str(key)] = (extra as Dictionary).duplicate(true)
	game.state.pending = {"attacker": {"loss": 0, "option": attacker_option, "exploit": null},
		"defender": {"loss": 0, "option": defender_option}, "code": "Do2", "hex": str(defenders[0]),
		"attackers": atk_ids, "defenders": def_ids, "attackerLead": atk_ids[0],
		"defenderLead": def_ids[0], "disorganize": false, "exploit": null}
	var settled: Dictionary = LandCombat.settle(game, 0, defending_losses, true)
	return {"game": game, "settled": settled, "attackers": atk_ids, "defenders": def_ids}


static func _retreat_table(game: RefCounted) -> Dictionary:
	var session: RefCounted = MatchSession.from_match(game)
	var table := Table.new()
	table._game = game
	table._session = session
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	return {"table": table, "session": session}


static func _dest_hexes(plan_unit: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in plan_unit.get("destinations", []):
		out.append(str((raw as Dictionary).get("hex", "")))
	return out


static func _retreat_attacker_multi(expect: Callable, compare: Callable) -> void:
	var setup := _retreat_battle(["02.01", "02.00"], ["01.01"], 2, 0, 0)
	expect.call(not setup.is_empty() and bool(setup.settled.ok), "撤退接入 · 攻方多单位可进入撤退")
	if setup.is_empty() or not bool(setup.settled.ok):
		return
	var game: RefCounted = setup.game
	compare.call(str(game.state.pending.get("kind", "")), "retreat", "撤退接入 · 待办为撤退")
	var planned: Dictionary = LandCombat.retreat_plan(game)
	expect.call(bool(planned.ok) and planned.value.side == "axis" and planned.value.units.size() == 2,
		"撤退接入 · 攻方整方预演含两枚单位")
	if not planned.ok:
		return
	var plan: Dictionary = planned.value
	var atk1_dests := _dest_hexes(plan.units[0])
	var atk2_dests := _dest_hexes(plan.units[1])
	expect.call(not atk1_dests.is_empty() and not atk2_dests.is_empty() and atk1_dests != atk2_dests,
		"撤退接入 · 两枚攻方候选不同以便验证只亮当前枚")
	var bind := _retreat_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var map := Canvas.new()
	table._map = map
	var rev: int = session.revision()
	var before_rng: Dictionary = session.state().rng.duplicate(true)
	var pending_before: Dictionary = game.state.pending.duplicate(true)
	var orig_a := str(game.state.units["atk-1"].hex)
	var orig_b := str(game.state.units["atk-2"].hex)
	table._retreat_sync_map(game.state.pending)
	var model: Dictionary = table._retreat_model(game.state.pending)
	compare.call(RetreatUI.current_id(model), "atk-1", "撤退接入 · 当前单位为第一枚")
	compare.call(map.retreat_marks.keys(), atk1_dests, "撤退接入 · 地图只高亮当前枚候选")
	expect.call(not map.retreat_marks.has(atk2_dests[0]), "撤退接入 · 不亮别枚单位候选")
	compare.call(map.selected_ids, ["atk-1"], "撤退接入 · 选中环只给当前枚")
	var d1: Dictionary = plan.units[0].destinations[0]
	table._map = null
	table._pick_hex(str(d1.hex))
	compare.call(RetreatUI.current_id(table._retreat_state), "atk-2", "撤退接入 · 点落点后转下一枚")
	compare.call(RetreatUI.staged_hex(table._retreat_state, "atk-1"), str(d1.hex),
		"撤退接入 · 暂选记下第一枚落点")
	expect.call(str(table._notice).contains("撤退至") and str(table._notice).contains("结果："),
		"撤退接入 · 提示落点与引擎后果")
	table._map = map
	table._retreat_sync_map(game.state.pending)
	compare.call(map.retreat_marks.keys(), atk2_dests, "撤退接入 · 高亮切到第二枚候选")
	compare.call(map.preview, d1.path, "撤退接入 · 预览为最近点选路径")
	table._map = null
	expect.call(session.revision() == rev and session.state().pending == pending_before
		and session.state().rng == before_rng, "撤退接入 · 暂选不改权威状态/修订/骰序")
	expect.call(str(game.state.units["atk-1"].hex) == orig_a and str(game.state.units["atk-2"].hex) == orig_b,
		"撤退接入 · 确认前位置不变")
	# 未选齐：UI 拒绝并给反馈，无部分生效。
	table._confirm_retreat()
	expect.call(str(table._notice).contains("还有 1 枚单位未选"), "撤退接入 · 未选齐给出对应反馈")
	expect.call(session.revision() == rev and str(game.state.units["atk-1"].hex) == orig_a
		and str(game.state.units["atk-2"].hex) == orig_b, "撤退接入 · 未选齐不落盘不部分生效")
	# 回选改点第一枚。
	table._retreat_pick_unit("atk-1")
	compare.call(RetreatUI.current_id(table._retreat_state), "atk-1", "撤退接入 · 面板回选已选单位")
	var d1b: Dictionary = plan.units[0].destinations[mini(1, plan.units[0].destinations.size() - 1)]
	table._pick_hex(str(d1b.hex))
	compare.call(RetreatUI.staged_hex(table._retreat_state, "atk-1"), str(d1b.hex),
		"撤退接入 · 回选改点更新暂选")
	expect.call(session.revision() == rev and str(game.state.units["atk-1"].hex) == orig_a,
		"撤退接入 · 改点仍不改权威状态")
	var d2: Dictionary = plan.units[1].destinations[0]
	table._pick_hex(str(d2.hex))
	expect.call(RetreatUI.all_selected(table._retreat_state), "撤退接入 · 两枚选齐")
	var no_extra: Dictionary = RetreatUI.summary(table._retreat_state)
	expect.call(int(no_extra.extraPoints) == 0
		and RetreatUI.extra_rows(table._retreat_state, game.state.units).is_empty(),
		"撤退接入 · 无触发时跳过额外损失段")
	expect.call(not RetreatUI.confirm_command(table._retreat_state, game.state.units).command.has("extraLossTakers"),
		"撤退接入 · 无触发命令不带承受者")
	expect.call(session.revision() == rev and str(game.state.units["atk-1"].hex) == orig_a,
		"撤退接入 · 选齐后确认前仍不落盘")
	var old_model: Dictionary = table._retreat_state
	table._confirm_retreat()
	expect.call(session.revision() == rev + 1, "撤退接入 · 确认只产生一次修订")
	compare.call(str(game.state.units["atk-1"].hex), str(d1b.path.back()), "撤退接入 · 第一枚落到改选落点")
	compare.call(str(game.state.units["atk-2"].hex), str(d2.path.back()), "撤退接入 · 第二枚落到暂选落点")
	expect.call(RetreatUI.is_closed(old_model) and RetreatUI.marks(old_model).is_empty()
		and RetreatUI.focus_ids(old_model).is_empty(), "撤退接入 · 确认后旧模型关闭且清高亮")
	expect.call(table._retreat_state.is_empty() and table._retreat_plan_value.is_empty()
		and RetreatUI.marks(old_model).is_empty(), "撤退接入 · 确认后清本地暂选与旧候选缓存")
	expect.call(not game.state.pending.has("advance") and game.state.pending.is_empty(),
		"撤退接入 · 攻方撤退后不产生推进待办")
	var rev_after: int = session.revision()
	table._pick_hex(str(d1.hex))
	expect.call(session.revision() == rev_after and game.state.pending.is_empty(),
		"撤退接入 · 结束后点图不重开旧战斗")
	map.free()
	table.free()


static func _retreat_both_sides(expect: Callable, compare: Callable) -> void:
	var setup := _retreat_battle(["02.01", "02.00"], ["01.01"], 2, 2, 1)
	expect.call(not setup.is_empty() and bool(setup.settled.ok), "撤退接入 · 双方撤退可结算")
	if setup.is_empty() or not bool(setup.settled.ok):
		return
	var game: RefCounted = setup.game
	compare.call(str(game.state.pending.get("unitId", "")), "atk-1", "撤退接入 · 攻方先撤")
	var bind := _retreat_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var plan1: Dictionary = LandCombat.retreat_plan(game).value
	expect.call(plan1.side == "axis" and plan1.units.size() == 2, "撤退接入 · 整方先给攻方两枚")
	var d1: Dictionary = plan1.units[0].destinations[0]
	var d2: Dictionary = plan1.units[1].destinations[0]
	table._pick_hex(str(d1.hex))
	table._pick_hex(str(d2.hex))
	var old_model: Dictionary = table._retreat_state
	table._confirm_retreat()
	expect.call(RetreatUI.is_closed(old_model) and RetreatUI.marks(old_model).is_empty(),
		"撤退接入 · 攻方确认后关闭旧高亮")
	compare.call(str(game.state.pending.get("kind", "")), "retreat", "撤退接入 · 转入下一方撤退")
	compare.call(str(game.state.pending.get("unitId", "")), "def-1", "撤退接入 · 后继决定为守方撤退")
	var plan2: Dictionary = LandCombat.retreat_plan(game).value
	expect.call(plan2.side == "soviet" and not plan2.units.is_empty(),
		"撤退接入 · 守方得到自己的整方预演")
	if plan2.side != "soviet" or plan2.units.is_empty():
		return
	var model2: Dictionary = table._retreat_model(game.state.pending)
	compare.call(RetreatUI.current_id(model2), "def-1", "撤退接入 · 新方从第一枚守方开始")
	expect.call(table._retreat_state != old_model, "撤退接入 · 新方重建本地暂选态")
	var def_dests := _dest_hexes(plan2.units[0])
	compare.call(RetreatUI.marks(model2).keys(), def_dests, "撤退接入 · 高亮切到守方当前枚候选")
	var rev: int = session.revision()
	for index: int in range(plan2.units.size()):
		var row: Dictionary = plan2.units[index]
		if bool(row.get("noLanding", false)):
			continue
		table._retreat_pick_unit(str(row.id))
		table._pick_hex(str(row.destinations[0].hex))
	expect.call(RetreatUI.all_selected(table._retreat_state), "撤退接入 · 守方整方选齐")
	expect.call(session.revision() == rev, "撤退接入 · 守方暂选不改修订")
	table._confirm_retreat()
	expect.call(session.revision() == rev + 1, "撤退接入 · 守方确认只产生一次修订")
	expect.call(game.state.pending.is_empty(), "撤退接入 · 双方撤退完成后待办清空")
	table.free()


static func _retreat_defender_multi(expect: Callable, compare: Callable) -> void:
	var setup := _retreat_battle(["02.01"], ["01.01", "01.01"], 0, 2, 0)
	expect.call(not setup.is_empty() and bool(setup.settled.ok), "撤退接入 · 守方多单位可进入撤退")
	if setup.is_empty() or not bool(setup.settled.ok):
		return
	var game: RefCounted = setup.game
	var planned: Dictionary = LandCombat.retreat_plan(game)
	expect.call(bool(planned.ok) and planned.value.side == "soviet" and planned.value.units.size() == 2,
		"撤退接入 · 守方整方预演含两枚")
	if not planned.ok:
		return
	var plan: Dictionary = planned.value
	var bind := _retreat_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var rev: int = session.revision()
	var d1: Dictionary = plan.units[0].destinations[0]
	var second_dests: Array = plan.units[1].destinations
	var d2: Dictionary = second_dests[mini(1, second_dests.size() - 1)]
	table._pick_hex(str(d1.hex))
	expect.call(RetreatUI.staged_hex(table._retreat_state, "def-1") != ""
		and RetreatUI.current_id(table._retreat_state) == "def-2", "撤退接入 · 守方选第一枚后转第二枚")
	table._confirm_retreat()
	expect.call(str(table._notice).contains("还有 1 枚单位未选"), "撤退接入 · 守方未选齐被拒")
	expect.call(session.revision() == rev and str(game.state.units["def-1"].hex) == "01.01"
		and str(game.state.units["def-2"].hex) == "01.01", "撤退接入 · 守方未选齐不部分移动")
	table._pick_hex(str(d2.hex))
	expect.call(RetreatUI.all_selected(table._retreat_state), "撤退接入 · 守方两枚选齐")
	var extra_info: Dictionary = RetreatUI.summary(table._retreat_state)
	if int(extra_info.extraPoints) > 0:
		expect.call(int(extra_info.extraWaiting) == int(extra_info.extraPoints)
			and not bool(extra_info.canConfirm), "撤退接入 · 9.12e 触发堆叠需先选承受者")
		var extra_rows: Array = RetreatUI.extra_rows(table._retreat_state, game.state.units)
		expect.call(extra_rows.size() == 1 and (extra_rows[0].choices as Array).size() >= 1,
			"撤退接入 · 单堆触发列出合格承受者")
		table._confirm_retreat()
		expect.call(str(table._notice).contains("未选择额外损失承受者")
			and session.revision() == rev, "撤退接入 · 未选承受者不得提交且不落盘")
		table._retreat_pick_taker("atk-1")
		expect.call(str(table._notice).contains("不是当前撤退堆叠的合格承受者")
			and int(RetreatUI.summary(table._retreat_state).extraWaiting) == 1,
			"撤退接入 · 错误方/非候选承受者被拒且不落盘")
		var pick_id := str((extra_rows[0].choices as Array)[0].id)
		table._retreat_pick_taker(pick_id)
		compare.call(RetreatUI.summary(table._retreat_state).extraWaiting, 0,
			"撤退接入 · 点选承受者后额外损失就绪")
	else:
		expect.call(RetreatUI.extra_rows(table._retreat_state, game.state.units).is_empty(),
			"撤退接入 · 未触发时无额外损失段")
	expect.call(session.revision() == rev, "撤退接入 · 选承受者不改修订/不落盘")
	var old_model: Dictionary = table._retreat_state
	var chosen_taker := ""
	if int(extra_info.extraPoints) > 0:
		var picked_rows: Array = RetreatUI.extra_rows(table._retreat_state, game.state.units)
		for choice: Dictionary in picked_rows[0].choices:
			if bool(choice.selected):
				chosen_taker = str(choice.id)
	var before_steps := {"def-1": int(game.state.units["def-1"].steps),
		"def-2": int(game.state.units["def-2"].steps)}
	table._confirm_retreat()
	expect.call(session.revision() == rev + 1, "撤退接入 · 守方确认一次只记一条命令")
	compare.call(str(game.state.units["def-1"].hex), str(d1.path.back()), "撤退接入 · 守方第一枚落点")
	compare.call(str(game.state.units["def-2"].hex), str(d2.path.back()), "撤退接入 · 守方第二枚落点")
	if chosen_taker != "":
		compare.call(int(game.state.units[chosen_taker].steps), int(before_steps[chosen_taker]) - 1,
			"撤退接入 · 额外损失只扣所选承受者 1 步")
		var other_taker := "def-2" if chosen_taker == "def-1" else "def-1"
		compare.call(int(game.state.units[other_taker].steps), int(before_steps[other_taker]),
			"撤退接入 · 同堆其它合格者不扣步")
	expect.call(RetreatUI.is_closed(old_model) and table._retreat_state.is_empty(),
		"撤退接入 · 守方确认后关闭旧高亮")
	expect.call(game.state.pending.has("advance") and (game.state.pending.advance as Array).has("atk-1"),
		"撤退接入 · 守方撤走后开放攻方推进后继决定")
	table.free()



static func _retreat_rule_atomic(expect: Callable, compare: Callable) -> void:
	var setup := _retreat_battle(["02.01", "02.00"], ["01.01"], 2, 0, 0)
	if setup.is_empty() or not bool(setup.settled.ok):
		expect.call(false, "撤退接入 · 原子提交夹具可用")
		return
	var game: RefCounted = setup.game
	var session: RefCounted = MatchSession.from_match(game)
	var plan: Dictionary = LandCombat.retreat_plan(game).value
	var rev: int = session.revision()
	var before: Dictionary = session.state()
	var p1: Array = plan.units[0].destinations[0].path
	var p2: Array = plan.units[1].destinations[0].path
	# 只给第一枚：运行时整方拒绝且不落部分。
	var partial: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": {"atk-1": p1}}})
	expect.call(not partial.ok and str(partial.get("errorCode", "")) == "smolensk:retreat-incomplete",
		"撤退接入 · 运行时整方未选齐拒绝")
	expect.call(session.revision() == rev and session.state().pending == before.pending
		and session.state().units == before.units, "撤退接入 · 整方未选齐不留部分生效状态")
	# 非法路径与未知单位：整方拒绝。
	var bad_path: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": {"atk-1": ["02.01", "09.99"], "atk-2": p2}}})
	expect.call(not bad_path.ok and str(bad_path.get("errorCode", "")) == "smolensk:retreat-path",
		"撤退接入 · 失效路线整方拒绝")
	expect.call(session.revision() == rev and session.state().units == before.units,
		"撤退接入 · 失效路线不部分落盘")
	var unknown: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": {"atk-1": p1, "atk-2": p2, "ghost": p1}}})
	expect.call(not unknown.ok and str(unknown.get("errorCode", "")) == "smolensk:retreat-path",
		"撤退接入 · 名单外单位整方拒绝")
	expect.call(session.revision() == rev and session.state().units == before.units,
		"撤退接入 · 名单外单位不部分落盘")
	# 整方合法：一条命令一次落盘。
	var ok: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": {"atk-1": p1, "atk-2": p2}}})
	expect.call(ok.ok and session.revision() == rev + 1, "撤退接入 · 整方合法一次提交")
	compare.call(str(game.state.units["atk-1"].hex), str(p1.back()), "撤退接入 · 运行时第一枚落点")
	compare.call(str(game.state.units["atk-2"].hex), str(p2.back()), "撤退接入 · 运行时第二枚落点")


static func _retreat_unable(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "撤退接入 · 无落点夹具开局可用")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.COMBAT
	game.state.phasing = "axis"
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.units["def-lost"] = _retreat_unit("def-lost", "soviet", "01.01", "Lost")
	game.state.pending = {"kind": "retreat", "hex": "01.01", "unitId": "def-lost",
		"routes": [], "resolution": {"queue": []}}
	var planned: Dictionary = LandCombat.retreat_plan(game)
	expect.call(bool(planned.ok) and planned.value.units.size() == 1
		and bool(planned.value.units[0].get("noLanding", false)), "撤退接入 · 无合法落点由规则层标明")
	if not bool(planned.ok):
		return
	var model: Dictionary = RetreatUI.create(planned.value)
	var info: Dictionary = RetreatUI.summary(model)
	expect.call(int(info.noLandingCount) == 1 and bool(info.canConfirm)
		and str(info.hint).contains("消灭"), "撤退接入 · 无落点单位不需要选点但确认时明示消灭")
	var rows: Array = RetreatUI.rows_view(model, game.state.units)
	expect.call(rows.size() == 1 and str(rows[0].warning).contains("无合法落点")
		and str(rows[0].warning).contains("消灭"), "撤退接入 · 无落点行明示确认后被消灭")
	# 规则层确认：空路径不触发未选齐（无落点免选），该单位按 9.12 消灭并清待办。
	var check: Dictionary = RetreatUI.confirm_command(model)
	expect.call(bool(check.ok) and check.command.paths.is_empty(), "撤退接入 · 无落点无需路径即可确认")
	var session: RefCounted = MatchSession.from_match(game)
	var rev: int = session.revision()
	var committed: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": check.command})
	expect.call(committed.ok and session.revision() == rev + 1, "撤退接入 · 无落点确认落盘")
	expect.call(not game.state.units.has("def-lost"), "撤退接入 · 无合法落点单位被消灭")
	expect.call(game.state.pending.is_empty(), "撤退接入 · 无落点消灭后待办清空")
	expect.call((game.state.get("deadPile", []) as Array).size() >= 1, "撤退接入 · 被消灭单位进入阵亡堆")


static func _retreat_stale_feedback(expect: Callable, compare: Callable) -> void:
	var setup := _retreat_battle(["02.01"], ["01.01"], 2, 0, 0)
	if setup.is_empty() or not bool(setup.settled.ok):
		expect.call(false, "撤退接入 · 候选失效夹具可用")
		return
	var game: RefCounted = setup.game
	var bind := _retreat_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var plan: Dictionary = LandCombat.retreat_plan(game).value
	var dests: Array = plan.units[0].destinations
	var first: Dictionary = dests[0]
	table._pick_hex(str(first.hex))
	compare.call(RetreatUI.staged_hex(table._retreat_state, "atk-1"), str(first.hex),
		"撤退接入 · 失效前已暂选")
	var trimmed: Dictionary = plan.duplicate(true)
	var kept: Array = []
	for raw: Variant in dests:
		if str((raw as Dictionary).get("hex", "")) != str(first.hex):
			kept.append(raw)
	trimmed.units[0].destinations = kept
	trimmed["key"] = "trimmed-plan"
	var refreshed: Dictionary = RetreatUI.refresh(table._retreat_state, trimmed)
	expect.call(bool(refreshed.ok) and (refreshed.stale as Array).has("atk-1"),
		"撤退接入 · 预演刷新标出候选失效")
	var rev: int = session.revision()
	var pending_before: Dictionary = game.state.pending.duplicate(true)
	table._confirm_retreat()
	expect.call(str(table._notice).contains("失效"), "撤退接入 · 候选失效确认给出对应反馈")
	expect.call(session.revision() == rev and game.state.pending == pending_before
		and str(game.state.units["atk-1"].hex) == "02.01", "撤退接入 · 候选失效不落盘不留部分状态")
	compare.call(RetreatUI.current_id(table._retreat_state), "atk-1", "撤退接入 · 失效自动聚焦该单位重选")
	# 重选有效落点后清除失效标记并可确认。
	table._pick_hex(str(first.hex))
	expect.call(RetreatUI.all_selected(table._retreat_state)
		and (RetreatUI.summary(table._retreat_state).stale as Array).is_empty(),
		"撤退接入 · 重选有效落点清除失效标记")
	table._confirm_retreat()
	expect.call(session.revision() == rev + 1
		and str(game.state.units["atk-1"].hex) == str(first.path.back()),
		"撤退接入 · 重选后确认落盘")
	table.free()


static func _extra_destination(unit_rows: Array) -> Dictionary:
	for raw: Variant in unit_rows:
		var dest: Dictionary = raw if raw is Dictionary else {}
		if bool(_dict_outcome(dest.get("outcome", {})).get("extraLoss", false)):
			return dest
	return {}


static func _dict_outcome(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _retreat_followers_flow(expect: Callable, compare: Callable) -> void:
	var extras := {
		"fol-1": _retreat_unit("fol-1", "soviet", "01.01", "Follow1"),
		"fol-2": _retreat_unit("fol-2", "soviet", "01.01", "Follow2"),
		"truck-1": _retreat_unit("truck-1", "soviet", "01.01", "OrganicTruck"),
		"other-1": _retreat_unit("other-1", "soviet", "01.01", "TransportPoint"),
	}
	extras["truck-1"]["kind"] = "transport"
	extras["truck-1"]["combat"] = false
	extras["truck-1"]["attackCapable"] = false
	extras["truck-1"]["noncombatKind"] = "organic_truck"
	extras["truck-1"]["transportPoints"] = 0
	extras["other-1"]["kind"] = "transport"
	extras["other-1"]["combat"] = false
	extras["other-1"]["attackCapable"] = false
	extras["other-1"]["noncombatKind"] = "transport_point"
	extras["other-1"]["transportPoints"] = 1
	var setup := _retreat_battle(["02.01"], ["01.01"], 0, 2, 0, extras)
	expect.call(not setup.is_empty() and bool(setup.settled.ok), "撤退跟随 · 真实战斗可进入撤退")
	if setup.is_empty() or not bool(setup.settled.ok):
		return
	var game: RefCounted = setup.game
	var planned: Dictionary = LandCombat.retreat_plan(game)
	expect.call(bool(planned.ok) and planned.value.followers.size() == 3,
		"撤退跟随 · 规则层只列未参战战斗单位与编内卡车（排除运输点）")
	if not planned.ok:
		return
	var plan: Dictionary = planned.value
	var follower_ids: Array = []
	for raw_follower: Variant in plan.followers:
		follower_ids.append(str((raw_follower as Dictionary).get("id", "")))
	expect.call(follower_ids.has("fol-1") and follower_ids.has("fol-2") and follower_ids.has("truck-1")
		and not follower_ids.has("other-1"), "撤退跟随 · 候选成员与规则层一致")
	var bind := _retreat_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var rev: int = session.revision()
	var pending_before: Dictionary = game.state.pending.duplicate(true)
	table._pick_hex(str(plan.units[0].destinations[0].hex))
	var model: Dictionary = table._retreat_state
	compare.call(RetreatUI.joined_ids(model), [], "撤退跟随 · 初始不自动加入跟随者")
	table._retreat_toggle_follower("other-1")
	expect.call(str(table._notice).contains("不能跟随撤退")
		and RetreatUI.joined_ids(model).is_empty(), "撤退跟随 · 名单外/非战斗单位加入被拒")
	table._retreat_toggle_follower("fol-1")
	expect.call(RetreatUI.joined_ids(model) == ["fol-1"] and RetreatUI.current_id(model) == "fol-1",
		"撤退跟随 · 加入第一枚跟随者并切当前")
	var fol1_dest: Dictionary = _extra_destination(plan.followers[0].destinations)
	if fol1_dest.is_empty():
		fol1_dest = plan.followers[0].destinations[0]
	table._pick_hex(str(fol1_dest.hex))
	compare.call(RetreatUI.staged_hex(model, "fol-1"), str(fol1_dest.hex), "撤退跟随 · 跟随者选定落点")
	table._retreat_toggle_follower("fol-2")
	expect.call(RetreatUI.joined_ids(model) == ["fol-1", "fol-2"], "撤退跟随 · 加入第二枚跟随者")
	var fol2_dest: Dictionary = {}
	for raw: Variant in plan.followers[1].destinations:
		var dest: Dictionary = raw
		if str(dest.hex) != str(fol1_dest.hex) and bool(_dict_outcome(dest.outcome).get("extraLoss", false)):
			fol2_dest = dest
			break
	if fol2_dest.is_empty():
		for raw: Variant in plan.followers[1].destinations:
			if str((raw as Dictionary).hex) != str(fol1_dest.hex):
				fol2_dest = raw
				break
	if not fol2_dest.is_empty():
		table._pick_hex(str(fol2_dest.hex))
	expect.call(RetreatUI.staged_hex(model, "fol-2") != ""
		and RetreatUI.staged_hex(model, "fol-2") != RetreatUI.staged_hex(model, "fol-1"),
		"撤退跟随 · 两名可跟随对象走不同落点")
	table._retreat_toggle_follower("truck-1")
	expect.call(RetreatUI.joined_ids(model).has("truck-1"), "撤退跟随 · 编内卡车可加入且单独选落点")
	var truck_dest: Dictionary = {}
	for raw: Variant in plan.followers[2].destinations:
		if str((raw as Dictionary).hex) != str(RetreatUI.staged_hex(model, "fol-2")):
			truck_dest = raw
			break
	if truck_dest.is_empty():
		truck_dest = plan.followers[2].destinations[0]
	table._pick_hex(str(truck_dest.hex))
	expect.call(RetreatUI.all_selected(model), "撤退跟随 · 跟随者全部选完参战单位已选齐")
	var rows: Array = RetreatUI.rows_view(model, game.state.units)
	var tag_rows := rows.filter(func(row: Dictionary) -> bool: return bool(row.tagalong))
	expect.call(tag_rows.size() == 3 and rows.size() == 4, "撤退跟随 · 面板逐枚含三枚跟随者")
	var info: Dictionary = RetreatUI.summary(model)
	expect.call(int(info.joinedCount) == 3, "撤退跟随 · 摘要统计跟随者")
	expect.call(int(info.extraPoints) == 1 and int(info.extraWaiting) == 1
		and not bool(info.canConfirm), "撤退跟随 · 触发单堆额外损失须先选承受者")
	var extra_rows: Array = RetreatUI.extra_rows(model, game.state.units)
	expect.call(extra_rows.size() == 1, "撤退跟随 · 逐堆列出额外损失")
	var choice_ids: Array = []
	for choice: Dictionary in extra_rows[0].choices:
		choice_ids.append(str(choice.id))
	expect.call(choice_ids.has("def-1") and choice_ids.has("fol-1") and choice_ids.has("fol-2")
		and not choice_ids.has("truck-1") and not choice_ids.has("other-1"),
		"撤退跟随 · 承受者只含该堆撤退中 DG 单位")
	table._confirm_retreat()
	expect.call(str(table._notice).contains("未选择额外损失承受者")
		and session.revision() == rev and session.state().pending == pending_before,
		"撤退跟随 · 未选承受者整方不落盘")
	table._retreat_pick_taker("truck-1")
	expect.call(str(table._notice).contains("不是当前撤退堆叠的合格承受者")
		and int(RetreatUI.summary(model).extraWaiting) == 1, "撤退跟随 · 非 DG/错误单位不能当承受者")
	table._retreat_pick_taker("fol-1")
	expect.call(int(RetreatUI.summary(model).extraWaiting) == 0, "撤退跟随 · 点选合格承受者")
	var steps_before := {}
	for id: String in ["def-1", "fol-1", "fol-2", "truck-1", "other-1"]:
		steps_before[id] = int(game.state.units[id].steps)
	var confirm: Dictionary = RetreatUI.confirm_command(model, game.state.units)
	expect.call(bool(confirm.ok) and confirm.command.tagalongs == ["fol-1", "fol-2", "truck-1"]
		and confirm.command.extraLossTakers == {"01.01": "fol-1"},
		"撤退跟随 · 确认命令带跟随名单与逐堆承受者")
	table._confirm_retreat()
	expect.call(session.revision() == rev + 1, "撤退跟随 · 整方确认只记一次修订")
	compare.call(str(game.state.units["def-1"].hex), str(plan.units[0].destinations[0].hex),
		"撤退跟随 · 参战单位按所选落点撤离")
	compare.call(str(game.state.units["fol-1"].hex), str(fol1_dest.hex), "撤退跟随 · 跟随者一落到自己的落点")
	if not fol2_dest.is_empty():
		compare.call(str(game.state.units["fol-2"].hex), str(fol2_dest.hex),
			"撤退跟随 · 跟随者二落到与一不同的落点")
	compare.call(str(game.state.units["truck-1"].hex), str(truck_dest.hex), "撤退跟随 · 编内卡车跟到所选落点")
	compare.call(str(game.state.units["other-1"].hex), "01.01", "撤退跟随 · 运输点必须留在原格")
	compare.call(int(game.state.units["fol-1"].steps), int(steps_before["fol-1"]) - 1,
		"撤退跟随 · 额外损失只扣所选承受者 1 步")
	compare.call(int(game.state.units["def-1"].steps), int(steps_before["def-1"]),
		"撤退跟随 · 同堆未选者不扣步")
	compare.call(int(game.state.units["truck-1"].steps), int(steps_before["truck-1"]),
		"撤退跟随 · 卡车不承担额外损失")
	table.free()
	# 宿主改选（移出已选承受者的跟随者）后重新校验：清除失效承受者，不部分落盘。
	var setup2 := _retreat_battle(["02.01"], ["01.01"], 0, 2, 0, extras)
	var game2: RefCounted = setup2.game
	var plan2: Dictionary = LandCombat.retreat_plan(game2).value
	var bind2 := _retreat_table(game2)
	var table2: Control = bind2.table
	var session2: RefCounted = bind2.session
	var rev2: int = session2.revision()
	table2._pick_hex(str(plan2.units[0].destinations[0].hex))
	var model2: Dictionary = table2._retreat_state
	table2._retreat_toggle_follower("fol-1")
	var f1_dest: Dictionary = _extra_destination(plan2.followers[0].destinations)
	if f1_dest.is_empty():
		f1_dest = plan2.followers[0].destinations[0]
	table2._pick_hex(str(f1_dest.hex))
	expect.call(RetreatUI.all_selected(model2), "撤退跟随 · 改选前先选齐")
	table2._retreat_pick_taker("fol-1")
	compare.call(int(RetreatUI.summary(model2).extraWaiting), 0, "撤退跟随 · 改选前已选承受者")
	table2._retreat_toggle_follower("fol-1")
	expect.call(str(table2._notice).contains("承受者已失效"),
		"撤退跟随 · 宿主移出跟随者后提示承受者已失效")
	expect.call(int(RetreatUI.summary(model2).extraWaiting) == 1
		and not bool(RetreatUI.summary(model2).canConfirm),
		"撤退跟随 · 改选后重新校验回到待选")
	table2._confirm_retreat()
	expect.call(str(table2._notice).contains("未选择额外损失承受者")
		and session2.revision() == rev2 and str(game2.state.units["def-1"].hex) == "01.01",
		"撤退跟随 · 改选失效后确认不落盘")
	table2._retreat_pick_taker("def-1")
	table2._confirm_retreat()
	expect.call(session2.revision() == rev2 + 1, "撤退跟随 · 重选承受者后可确认")
	compare.call(str(game2.state.units["fol-1"].hex), "01.01", "撤退跟随 · 退出跟随者留在原格")
	compare.call(int(game2.state.units["def-1"].steps), 3, "撤退跟随 · 改选后新承受者扣 1 步")
	compare.call(int(game2.state.units["fol-1"].steps), 4, "撤退跟随 · 退出跟随者不扣步")
	table2.free()


static func _retreat_extra_two_stacks(expect: Callable, compare: Callable) -> void:
	var extras := {
		"zoc-1": _retreat_unit("zoc-1", "soviet", "03.02", "ZocSource"),
		"af-1": _retreat_unit("af-1", "axis", "02.01", "FollowA1"),
		"af-2": _retreat_unit("af-2", "axis", "02.01", "FollowA2"),
	}
	var setup := _retreat_battle(["02.01", "02.00"], ["01.01"], 2, 0, 0, extras,
		{"disorganized": true})
	expect.call(not setup.is_empty() and bool(setup.settled.ok), "撤退额外 · 两堆夹具可进入撤退")
	if setup.is_empty() or not bool(setup.settled.ok):
		return
	var game: RefCounted = setup.game
	var planned: Dictionary = LandCombat.retreat_plan(game)
	expect.call(bool(planned.ok) and planned.value.side == "axis"
		and planned.value.units.size() == 2 and planned.value.followers.size() == 2,
		"撤退额外 · 攻方两堆与两名跟随候选")
	if not planned.ok:
		return
	var plan: Dictionary = planned.value
	var atk1_dest: Dictionary = _extra_destination(plan.units[0].destinations)
	var atk2_dest: Dictionary = _extra_destination(plan.units[1].destinations)
	var af1_dest: Dictionary = _extra_destination(plan.followers[0].destinations)
	var af2_dest: Dictionary = _extra_destination(plan.followers[1].destinations)
	expect.call(not atk1_dest.is_empty() and not atk2_dest.is_empty()
		and not af1_dest.is_empty() and not af2_dest.is_empty(),
		"撤退额外 · 两堆夹具存在触发额外损失的落点")
	if atk1_dest.is_empty() or atk2_dest.is_empty() or af1_dest.is_empty() or af2_dest.is_empty():
		return
	# 规则层预演：两起始堆各自成组，同堆多名合格者可承受。
	var probe_paths := {"atk-1": atk1_dest.path, "atk-2": atk2_dest.path,
		"af-1": af1_dest.path, "af-2": af2_dest.path}
	var preview: Dictionary = LandCombat.retreat_extra_loss(game, probe_paths, ["af-1", "af-2"])
	expect.call(bool(preview.ok) and int(preview.value.points) == 2,
		"撤退额外 · 规则层按起始堆叠分两组")
	if not preview.ok:
		table_free_none()
		return
	var groups: Array = preview.value.groups
	expect.call(groups.size() == 2 and str(groups[0].hex) == "02.01" and str(groups[1].hex) == "02.00",
		"撤退额外 · 两组按起始格区分")
	expect.call((groups[0].unitIds as Array).has("atk-1") and (groups[0].unitIds as Array).has("af-1")
		and (groups[0].unitIds as Array).has("af-2"), "撤退额外 · 第一堆含多名合格承受者")
	expect.call(groups[1].unitIds == ["atk-2"], "撤退额外 · 第二堆承受者")
	# 运行时原子校验：缺承受者/错误方/多余承受者都整方拒绝；成功只扣所选者一次。
	var session: RefCounted = MatchSession.from_match(game)
	var rev: int = session.revision()
	var before: Dictionary = session.state()
	var missing: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": probe_paths,
			"tagalongs": ["af-1", "af-2"]}})
	expect.call(not missing.ok and str(missing.get("errorCode", "")) == "smolensk:retreat-extra-loss",
		"撤退额外 · 缺承受者运行时整方拒绝")
	expect.call(session.revision() == rev and session.state().units == before.units,
		"撤退额外 · 缺承受者不留部分生效状态")
	var wrong: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": probe_paths,
			"tagalongs": ["af-1", "af-2"], "extraLossTakers": {"02.01": "zoc-1", "02.00": "atk-2"}}})
	expect.call(not wrong.ok and str(wrong.get("errorCode", "")) == "smolensk:retreat-extra-loss",
		"撤退额外 · 错误方承受者整方拒绝")
	expect.call(session.revision() == rev and session.state().units == before.units,
		"撤退额外 · 错误方不留部分生效状态")
	var ok: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "combat-retreat-paths", "paths": probe_paths,
			"tagalongs": ["af-1", "af-2"],
			"extraLossTakers": {"02.01": "af-1", "02.00": "atk-2"}}})
	expect.call(ok.ok and session.revision() == rev + 1, "撤退额外 · 选齐承受者后按方一次提交")
	compare.call(int(game.state.units["af-1"].steps), 3, "撤退额外 · 第一堆承受者扣 1 步")
	compare.call(int(game.state.units["atk-1"].steps), 4, "撤退额外 · 同堆未选者不扣步")
	compare.call(int(game.state.units["atk-2"].steps), 3, "撤退额外 · 第二堆承受者扣 1 步")
	compare.call(int(game.state.units["zoc-1"].steps), 4, "撤退额外 · 非承受者不扣步")
	var again: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "combat-retreat-paths", "paths": probe_paths,
			"tagalongs": ["af-1", "af-2"],
			"extraLossTakers": {"02.01": "af-1", "02.00": "atk-2"}}})
	expect.call(not again.ok, "撤退额外 · 重复确认被拒")
	compare.call(int(game.state.units["af-1"].steps), 3, "撤退额外 · 重复确认不多扣步")
	compare.call(int(game.state.units["atk-2"].steps), 3, "撤退额外 · 重复确认不多扣第二堆")
	# 真实界面接入：两堆各自列承受者、同堆多人点选、未选齐不可提交。
	var setup2 := _retreat_battle(["02.01", "02.00"], ["01.01"], 2, 0, 0, extras,
		{"disorganized": true})
	var game2: RefCounted = setup2.game
	var plan2: Dictionary = LandCombat.retreat_plan(game2).value
	var bind := _retreat_table(game2)
	var table: Control = bind.table
	var session2: RefCounted = bind.session
	var rev2: int = session2.revision()
	var d1: Dictionary = _extra_destination(plan2.units[0].destinations)
	var d2: Dictionary = _extra_destination(plan2.units[1].destinations)
	var f1: Dictionary = _extra_destination(plan2.followers[0].destinations)
	var f2: Dictionary = _extra_destination(plan2.followers[1].destinations)
	table._pick_hex(str(d1.hex))
	table._pick_hex(str(d2.hex))
	table._retreat_toggle_follower("af-1")
	table._pick_hex(str(f1.hex))
	table._retreat_toggle_follower("af-2")
	table._pick_hex(str(f2.hex))
	var model: Dictionary = table._retreat_state
	expect.call(RetreatUI.all_selected(model), "撤退额外 · 两堆攻方与跟随者选齐")
	var ui_rows: Array = RetreatUI.extra_rows(model, game2.state.units)
	expect.call(ui_rows.size() == 2, "撤退额外 · 界面逐堆列出承受者")
	var first_choices: Array = ui_rows[0].choices
	expect.call(first_choices.size() >= 3 and ui_rows[1].choices.size() == 1,
		"撤退额外 · 同堆多候选与另一堆单候选分别成行")
	table._confirm_retreat()
	expect.call(str(table._notice).contains("未选择额外损失承受者")
		and session2.revision() == rev2, "撤退额外 · 两堆未选齐均不得提交")
	table._retreat_pick_taker("af-1")
	expect.call(int(RetreatUI.summary(model).extraWaiting) == 1
		and not bool(RetreatUI.summary(model).canConfirm), "撤退额外 · 只选一堆仍不可提交")
	table._confirm_retreat()
	expect.call(str(table._notice).contains("1 个撤退堆叠未选择")
		and session2.revision() == rev2, "撤退额外 · 另一堆未选时给出数量反馈")
	table._retreat_pick_taker("atk-2")
	expect.call(int(RetreatUI.summary(model).extraWaiting) == 0
		and bool(RetreatUI.summary(model).canConfirm), "撤退额外 · 两堆选齐可提交")
	var command: Dictionary = RetreatUI.confirm_command(model, game2.state.units).command
	expect.call(command.extraLossTakers == {"02.01": "af-1", "02.00": "atk-2"},
		"撤退额外 · 界面命令带逐堆承受者")
	table._confirm_retreat()
	expect.call(session2.revision() == rev2 + 1, "撤退额外 · 界面确认一次落盘")
	compare.call(int(game2.state.units["af-1"].steps), 3, "撤退额外 · 界面所选第一堆承受者扣 1 步")
	compare.call(int(game2.state.units["atk-2"].steps), 3, "撤退额外 · 界面所选第二堆承受者扣 1 步")
	compare.call(str(game2.state.units["af-1"].hex), str(f1.hex), "撤退额外 · 跟随者按自己的落点撤离")
	table.free()


static func table_free_none() -> void:
	pass


static func _reinforcement_game(side: String, turn: int, date: String) -> RefCounted:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.setupConfirmed = ["axis", "soviet"]
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = side
	game.state.turn = turn
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.deadPile = []
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.control.clear()
	game.board.date = date
	game.state["date"] = date
	game.state["variableRepl"] = {}
	game.state["replSupplyPending"] = {"axis": 0, "soviet": 0}
	game.state["supplyTrainPending"] = {"axis": 0, "soviet": 0}
	game.state["replHoldings"] = {"axis": {"pax": 0, "eq": 0, "ftr": 0, "tac": 0},
		"soviet": {"pax": 0, "eq": 0, "ftr": 0, "tac": 0}}
	game.state["specialReplDone"] = {}
	game.state["specialReplChoice"] = {}
	game.state["specialReplPending"] = {"axis": [], "soviet": []}
	game.state["specialReplResult"] = {}
	game.state["mobilizationUnlocked"] = {}
	game.state["arrivalPlaced"] = {}
	game.state["arrivalRemovals"] = {}
	return game


static func _reinf_table(game: RefCounted) -> Control:
	var table := Table.new()
	table._game = game
	table._session = MatchSession.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	return table


static func _mark_arrivals_complete(game: RefCounted, side: String, date: String) -> void:
	var plan: Dictionary = game.arrival_plan(side, date)
	var ledger: Dictionary = game.state.get("arrivalPlaced", {})
	var key := side + "|" + date
	if not ledger.has(key):
		ledger[key] = {}
	for raw: Variant in plan.demands:
		var demand: Dictionary = raw
		var kind := str(demand.get("kind", ""))
		if kind in ["unit", "hq", "transportPoint", "aircraft"] and not bool(demand.get("placed", false)):
			ledger[key][int(demand.get("index", 0))] = {"slots": [], "units": []}
	game.state["arrivalPlaced"] = ledger
	var removals: Dictionary = game.state.get("arrivalRemovals", {})
	for raw: Variant in plan.removals:
		var removal: Dictionary = raw
		removals[side + "|" + date + "|" + str(removal.get("kind", "")) + "|" + str(removal.get("raw", ""))] = true
	game.state["arrivalRemovals"] = removals


static func _mark_removals_done(game: RefCounted, side: String, date: String) -> void:
	var plan: Dictionary = game.arrival_plan(side, date)
	var removals: Dictionary = game.state.get("arrivalRemovals", {})
	for raw: Variant in plan.removals:
		var removal: Dictionary = raw
		removals[side + "|" + date + "|" + str(removal.get("kind", "")) + "|" + str(removal.get("raw", ""))] = true
	game.state["arrivalRemovals"] = removals


static func _locked_division(id: String, side: String, army: String, label: String) -> Dictionary:
	return {"id": id, "definitionId": "su-infantry-ru-5-inf-div", "name": label, "side": side,
		"hex": "05.27", "kind": "ground", "combat": true, "attackCapable": true, "mode": "combat",
		"moveMode": false, "disorganized": false, "locked": true, "slowMobilizationArmy": army,
		"steps": 4, "printedSteps": 4, "printedRe": 4.0, "allowance": 4.0, "mobility": "leg"}


static func _reinforcement_screens(expect: Callable, compare: Callable) -> void:
	# 苏方 7 月 8 日无慢动员。
	var game1 := _reinforcement_game("soviet", 1, "1941-07-08")
	var table1 := _reinf_table(game1)
	compare.call(ReinfUI.screen_step_ids(table1._reinf_screen_model()), ["arrival", "roll", "rebuild"],
		"增援分屏 · 苏方 7/8 无慢动员不留空步骤")
	compare.call(table1._action if table1._action != "" else "arrival", "arrival", "增援分屏 · 初始到达屏")
	var rev1: int = table1._session.revision()
	table1._finish_arrival_screen()
	expect.call(str(game1.state.phase) == Phase.REINFORCEMENT and table1._session.revision() == rev1,
		"增援分屏 · 第一屏完成不提前结束阶段")
	compare.call(table1._action, "repl", "增援分屏 · 第一屏完成换到掷骰屏")
	compare.call(str(table1._notice), "", "增援分屏 · 7/8 到达无需落子可直接换屏")
	table1.free()
	# 苏方 7/15：有锁定师与配额时慢动员出现在重建前。
	var game2 := _reinforcement_game("soviet", 3, "1941-07-15")
	game2.state.units["locked-30"] = _locked_division("locked-30", "soviet", "30th", "30th Div")
	game2.state.units["locked-28"] = _locked_division("locked-28", "soviet", "28th", "28th Div")
	game2.state.units["locked-24"] = _locked_division("locked-24", "soviet", "24th", "24th Div")
	var table2 := _reinf_table(game2)
	var ids2: Array = ReinfUI.screen_step_ids(table2._reinf_screen_model())
	compare.call(ids2, ["arrival", "roll", "slow", "rebuild"], "增援分屏 · 慢动员在重建前出现")
	expect.call(ids2.find("slow") < ids2.find("rebuild"), "增援分屏 · 慢动员序位早于重建")
	# 轴方不显示慢动员（即使错标轴方算子带 30th 归属）。
	var game3 := _reinforcement_game("axis", 3, "1941-07-15")
	game3.state.units["ax-slow"] = _locked_division("ax-slow", "axis", "30th", "German 30th")
	var table3 := _reinf_table(game3)
	compare.call(ReinfUI.screen_step_ids(table3._reinf_screen_model()),
		["arrival", "roll", "rebuild"], "增援分屏 · 轴方不显示慢动员")
	expect.call(not bool(table3._reinforcement_slow_visible()), "增援分屏 · 轴方慢动员不可见")
	table2.free()
	table3.free()


static func _reinforcement_arrival_flow(expect: Callable, compare: Callable) -> void:
	var game := _reinforcement_game("axis", 2, "1941-07-12")
	_mark_removals_done(game, "axis", "1941-07-12")
	var table := _reinf_table(game)
	table._show("arrival")
	var model: Dictionary = table._arrival_model()
	var before: Dictionary = ReinfUI.arrival_stats(model)
	expect.call(int(before.remaining) > 0 and int(before.removalsPending) == 0,
		"增援到达 · 移除完成后仍有待投放条目")
	var plan: Dictionary = game.arrival_plan("axis", "1941-07-12")
	var target_index := -1
	var target_hex := ""
	for raw: Variant in plan.demands:
		var demand: Dictionary = raw
		if bool(demand.get("placed", false)) or not str(demand.get("kind", "")) in ["unit", "hq", "transportPoint"]:
			continue
		if str(demand.get("recordId", "")) == "" or (demand.get("candidates", []) as Array).is_empty():
			continue
		target_index = int(demand.index)
		target_hex = str((demand.candidates as Array)[0])
		break
	expect.call(target_index >= 0, "增援到达 · 夹具存在可直接投放的条目")
	if target_index < 0:
		table.free()
		return
	table._select_arrival(target_index)
	compare.call(table._arrival_index, target_index, "增援到达 · 选择条目同步当前项")
	compare.call(int(ReinfUI.arrival_stats(table._arrival_ui).selected), target_index,
		"增援到达 · 共享模型记录当前项")
	var rev: int = table._session.revision()
	var remaining_before := int(before.remaining)
	table._pick_hex("00.00")
	expect.call(str(table._notice).contains("入场格") and table._session.revision() == rev
		and int(ReinfUI.arrival_stats(table._arrival_ui).remaining) == remaining_before,
		"增援到达 · 非入场格拒绝且剩余与修订不变")
	table._pick_hex(target_hex)
	expect.call(table._session.revision() == rev + 1 and str(table._notice).contains("增援到达"),
		"增援到达 · 合法落点投放落盘并提示")
	expect.call(int(ReinfUI.arrival_stats(table._arrival_ui).remaining) == remaining_before - 1,
		"增援到达 · 投放后剩余同步减一")
	table._finish_arrival_screen()
	expect.call(table._action == "arrival" and str(table._notice).contains("到达未投放")
		and str(game.state.phase) == Phase.REINFORCEMENT,
		"增援到达 · 尚有未投放时换屏被拒且阶段不结束")
	_mark_arrivals_complete(game, "axis", "1941-07-12")
	table._finish_arrival_screen()
	expect.call(table._action == "repl" and str(game.state.phase) == Phase.REINFORCEMENT,
		"增援到达 · 全部投放后换到掷骰屏且不结束阶段")
	compare.call(table._session.revision(), rev + 1, "增援到达 · 换屏不产生额外修订")
	table.free()


static func _reinforcement_roll_same_window(expect: Callable, compare: Callable) -> void:
	var game := _reinforcement_game("axis", 4, "1941-07-19")
	_mark_arrivals_complete(game, "axis", "1941-07-19")
	var table := _reinf_table(game)
	table._show("arrival")
	table._finish_arrival_screen()
	compare.call(table._action, "repl", "增援掷骰 · 第一屏完成后同窗换屏")
	var model: Dictionary = table._roll_screen_model()
	var before_stats: Dictionary = ReinfUI.roll_stats(model)
	expect.call(bool(before_stats.needRoll), "增援掷骰 · 首屏未掷骰")
	table._finish_roll_screen()
	expect.call(table._action == "repl" and str(table._notice).contains("先掷骰检定"),
		"增援掷骰 · 未掷骰不得换屏")
	var rev: int = table._session.revision()
	table._roll_reinforcement_check()
	expect.call(table._session.revision() > rev, "增援掷骰 · 掷骰检定落盘")
	var record: Dictionary = game.variable_reinforcement_record("axis")
	expect.call(not record.is_empty(), "增援掷骰 · 本回合记录已生成")
	table._roll_screen_model()
	var rows: Array = ReinfUI.roll_rows(table._roll_ui)
	var events: Array = ReinfUI.roll_event_rows(table._roll_ui)
	var row_labels: Array = []
	for raw: Variant in rows:
		row_labels.append(str((raw as Dictionary).get("label", "")))
	var has_event := false
	for raw: Variant in events:
		if str((raw as Dictionary).get("label", "")).contains("3.6 随机事件"):
			has_event = true
	expect.call(row_labels.has("1.6b 补给表") and row_labels.has("1.6b 补员表") and has_event,
		"增援掷骰 · 当日援军与随机事件结果同窗显示")
	if record.get("randomEvent", null) is Dictionary and not (record.get("randomEvent", {}) as Dictionary).is_empty():
		var event_text := ""
		for raw: Variant in events:
			if str((raw as Dictionary).get("label", "")).contains("3.6 随机事件"):
				event_text = str((raw as Dictionary).get("value", ""))
		expect.call(event_text != "本日无随机事件", "增援掷骰 · 随机事件结果进入同窗行")
	# 返回第一屏再回掷骰屏：不重掷、结果与 RNG 不变。
	var rng_before: Dictionary = game.state.rng.duplicate(true)
	var record_before: Dictionary = record.duplicate(true)
	table._reinforcement_prev_screen()
	compare.call(table._action, "arrival", "增援掷骰 · 可返回到达屏")
	table._show("repl")
	compare.call(game.variable_reinforcement_record("axis").get("detail", ""), record_before.get("detail", ""),
		"增援掷骰 · 往返不改本回合记录")
	compare.call(game.state.rng, rng_before, "增援掷骰 · 往返不重掷骰")
	table._roll_reinforcement_check()
	compare.call(game.state.rng, rng_before, "增援掷骰 · 已掷后再次检定不重掷")
	table.free()


static func _reinforcement_slow_flow(expect: Callable, compare: Callable) -> void:
	# 运行时原子提交：缺组拒绝、整方一次提交。
	var game := _reinforcement_game("soviet", 3, "1941-07-15")
	for pair: Array in [["locked-30", "30th"], ["locked-28", "28th"], ["locked-24", "24th"]]:
		game.state.units[str(pair[0])] = _locked_division(str(pair[0]), "soviet",
			str(pair[1]), str(pair[1]) + " Div")
	var session: RefCounted = MatchSession.from_match(game)
	var rev: int = session.revision()
	var incomplete: Dictionary = session.dispatch({"kind": "command", "revision": rev,
		"action": {"type": "mobilization-submit", "groups": {"30th": ["locked-30"]}}})
	expect.call(not incomplete.ok and str(incomplete.get("errorCode", "")) == "smolensk:mobilization-incomplete",
		"慢动员 · 运行时缺组整批拒绝")
	expect.call(session.revision() == rev and bool(game.state.units["locked-30"].locked)
		and bool(game.state.units["locked-28"].locked),
		"慢动员 · 缺组拒绝不留部分解锁")
	# 共享模型 + 界面：返回不重置配额选择；一次提交三组。
	var table := _reinf_table(game)
	table._show("slow")
	var model: Dictionary = table._slow_screen_model()
	compare.call(ReinfUI.groups_view(model).size(), 3, "慢动员 · 三支集团军同窗成组")
	table._toggle_slow_pick("30th", "locked-30")
	expect.call(ReinfUI.groups_view(model)[0].selectedCount == 1, "慢动员 · 点选算子记入配额")
	table._toggle_slow_pick("30th", "locked-30")
	expect.call(ReinfUI.groups_view(model)[0].selectedCount == 0, "慢动员 · 再点取消选择")
	table._toggle_slow_pick("30th", "locked-30")
	table._reinforcement_prev_screen()
	expect.call(table._action != "slow", "慢动员 · 返回上一屏")
	table._show("slow")
	compare.call(ReinfUI.groups_view(table._slow_screen_model())[0].selectedCount, 1,
		"慢动员 · 返回不重置配额选择")
	table._submit_slow_mobilization()
	expect.call(str(table._notice).contains("还有 2 个集团军未选满配额")
		and table._session.revision() == rev, "慢动员 · 未选齐提交被拒且不落盘")
	table._toggle_slow_pick("28th", "locked-28")
	table._toggle_slow_pick("24th", "locked-24")
	table._submit_slow_mobilization()
	expect.call(table._session.revision() == rev + 1, "慢动员 · 多集团军一次提交只记一条命令")
	expect.call(not bool(game.state.units["locked-30"].locked)
		and not bool(game.state.units["locked-28"].locked)
		and not bool(game.state.units["locked-24"].locked), "慢动员 · 三支集团军全部解锁")
	expect.call(not table._reinforcement_slow_visible(), "慢动员 · 提交后当日无待解锁步骤")
	compare.call(ReinfUI.screen_step_ids(table._reinf_screen_model()), ["arrival", "roll", "rebuild"],
		"慢动员 · 提交完成后自动收束到重建前")
	compare.call(table._action, "rebuild", "慢动员 · 自动进入重建屏")
	var again: Dictionary = session.dispatch({"kind": "command", "revision": rev + 1,
		"action": {"type": "mobilization-submit",
			"groups": {"30th": ["locked-30"], "28th": ["locked-28"], "24th": ["locked-24"]}}})
	expect.call(not again.ok, "慢动员 · 重复提交不再获配额")
	# 轴方拒绝。
	var axis_game := _reinforcement_game("axis", 3, "1941-07-15")
	var axis_session: RefCounted = MatchSession.from_match(axis_game)
	var axis_submit: Dictionary = axis_session.dispatch({"kind": "command",
		"revision": axis_session.revision(),
		"action": {"type": "mobilization-submit", "groups": {}}})
	expect.call(not axis_submit.ok, "慢动员 · 轴方运行时拒绝")
	table.free()


static func _reinforcement_rebuild_flow(expect: Callable, compare: Callable) -> void:
	var game: RefCounted = Match.start(5, "01-smolensk-campaign").value
	game.confirm_setup()
	for item: Dictionary in SetupPlacement.items(game, game.actor()):
		if item.hex == "":
			game.setup_move_unit(item.id, SetupPlacement.candidates(game, item).keys()[0])
	expect.call(game.confirm_setup().ok, "重建流程 · 完成初设夹具")
	game.state.phase = Phase.REINFORCEMENT
	game.state.replHoldings.axis = {"pax": 1, "eq": 3, "ftr": 0, "tac": 0}
	var table := _reinf_table(game)
	table._show("rebuild")
	var target_key := ""
	for candidate: Dictionary in game.rebuild_candidates("axis"):
		if str(candidate.get("definitionId", "")) == "ax-armor_pz-ge-7-pz-6-mot-inf":
			target_key = str(candidate.get("key", ""))
			break
	expect.call(target_key != "", "重建流程 · 找到合格对象")
	if target_key == "":
		table.free()
		return
	var rev: int = table._session.revision()
	table._select_rebuild(target_key)
	expect.call(table._action == "rebuild-place" and table._rebuild_key == target_key,
		"重建流程 · 选中合格对象进入落点")
	var detail: Dictionary = ReinfUI.rebuild_view(table._rebuild_ui, game.state.replHoldings.axis).selected
	expect.call(bool(detail.get("quoteOk", false)) and str(detail.get("costText", "")).contains("Pax"),
		"重建流程 · 报价显示费用并判定可付款")
	table._cancel_rebuild()
	expect.call(table._session.revision() == rev and table._action == "rebuild"
		and table._rebuild_key == "" and int(game.state.replHoldings.axis.pax) == 1
		and int(game.state.replHoldings.axis.eq) == 3 and str(table._notice).contains("未付款"),
		"重建流程 · 取消重建不扣费不改盘面")
	table._select_rebuild(target_key)
	table._pick_hex("04.07")
	expect.call(table._session.revision() == rev + 1 and table._action == "rebuild"
		and table._rebuild_key == "" and int(game.state.replHoldings.axis.pax) == 0
		and int(game.state.replHoldings.axis.eq) == 2,
		"重建流程 · 付款并落位成功")
	table.free()


static func _refit_air(id: String, hex: String, active := false) -> Dictionary:
	return {"id": id, "side": "axis", "kind": "aircraft", "hex": hex,
		"box": "air" if hex == "" else "", "active": active,
		"steps": 2, "printedSteps": 2, "stepsLost": 0 if active else 2,
		"definitionId": "fixture-air", "name": id, "reduced": false}


static func _refit_game(multi := false) -> RefCounted:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.AIRCRAFT_REFIT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.control.clear()
	game.state["refittedBases"] = {}
	game.state.airBases = [
		{"side": "axis", "kind": "hex", "hex": "05.28", "level": 1},
		{"side": "axis", "kind": "hex", "hex": "05.27", "level": 1},
	]
	game.state.dumps = {
		"axis:dA": {"id": "axis:dA", "side": "axis", "location": "hex", "hex": "05.28", "tokens": 2},
		"axis:dB": {"id": "axis:dB", "side": "axis", "location": "hex", "hex": "05.27", "tokens": 3},
	}
	if multi:
		game.state.dumps["axis:dB2"] = {"id": "axis:dB2", "side": "axis", "location": "hex",
			"hex": "05.27", "tokens": 1}
	game.state.units = {
		"refit-a1": _refit_air("refit-a1", "05.28"),
		"refit-a2": _refit_air("refit-a2", "05.28"),
		"refit-a3": _refit_air("refit-a3", "05.28"),
		"refit-b1": _refit_air("refit-b1", "05.27"),
		"refit-box": _refit_air("refit-box", ""),
	}
	game.clear_caches()
	return game


static func _refit_table(game: RefCounted) -> Dictionary:
	var table := Table.new()
	table._game = game
	table._session = MatchSession.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	return {"table": table, "session": table._session}


static func _refit_payment_flow(expect: Callable, compare: Callable) -> void:
	# ① 打开基地 A 整备并选机；付款时点含基地 B 的合法补给站，只换付款来源。
	var game := _refit_game(false)
	expect.call(game != null, "整备付款 · 真实战役夹具可用")
	if game == null:
		return
	var bind := _refit_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	var rev: int = session.revision()
	table._open_refit("05.28")
	expect.call(table._refit_hex == "05.28" and not table._refit_state.is_empty()
		and PaymentUI.step_of(table._refit_state) == "select",
		"整备付款 · 打开基地 A 的整备进入选机")
	table._toggle_refit("refit-a1")
	compare.call(table._refit_ids, ["refit-a1"], "整备付款 · 勾选基地 A 的待整备飞机")
	table._confirm_refit()
	expect.call(PaymentUI.step_of(table._refit_state) == "pay"
		and table._refit_source != "" and session.revision() == rev,
		"整备付款 · 确认选机进入付款且不消耗修订")
	table._choose_refit_source("axis:dA")
	compare.call(table._refit_source, "axis:dA", "整备付款 · 来源清单可选 A 格来源")
	table._pick_hex("05.27")
	compare.call(table._refit_source, "axis:dB", "整备付款 · 点含基地 B 的合法补给站只换付款来源")
	compare.call(table._refit_hex, "05.28", "整备付款 · 点基地 B 所在补给格不改整备基地 A")
	compare.call(table._refit_ids, ["refit-a1"], "整备付款 · 点基地 B 所在补给格不改已选机")
	compare.call(table._action, "air-refit", "整备付款 · 点基地 B 所在格不弹 B 的整备/菜单")
	compare.call(PaymentUI.base_of(table._refit_state), "05.28", "整备付款 · 共享状态基地保持 A")
	compare.call(PaymentUI.aircraft_ids(table._refit_state), ["refit-a1"], "整备付款 · 共享状态飞机保持")
	compare.call(str(table._notice), "", "整备付款 · 切换来源不产生多余提示")
	var rev_before_pay: int = session.revision()
	var d_a_before := int(game.state.dumps["axis:dA"].tokens)
	var d_b_before := int(game.state.dumps["axis:dB"].tokens)
	table._confirm_refit_pay()
	expect.call(session.revision() == rev_before_pay + 1
		and bool(game.state.units["refit-a1"].active),
		"整备付款 · 确认支付只记一次修订并激活飞机")
	expect.call(int(game.state.dumps["axis:dB"].tokens) == d_b_before - 1
		and int(game.state.dumps["axis:dA"].tokens) == d_a_before,
		"整备付款 · 确认只扣选中的 B 格来源 1T，未选来源不动")
	expect.call(table._refit_state.is_empty() and table._action == ""
		and table._refit_hex == "" and table._refit_ids.is_empty(),
		"整备付款 · 确认后刷新整备状态并关闭窗口")
	expect.call(game.state.refittedBases.has("05.28")
		and game.refit_block_reason("05.28").contains("15.1A"),
		"整备付款 · 刷新后该基地本阶段不可再整备")
	table._confirm_refit_pay()
	expect.call(session.revision() == rev_before_pay + 1
		and int(game.state.dumps["axis:dB"].tokens) == d_b_before - 1,
		"整备付款 · 重复确认不产生第二次扣费或修订")
	table._open_refit("05.28")
	expect.call(table._refit_state.is_empty() and str(table._notice).contains("15.1A"),
		"整备付款 · 已整备基地再开只显示拒绝原因")
	table.free()

	# ② 同格多站可区分：地图点击不默认取第一条，清单可选精确某一份；确认只扣该份一次。
	var game2 := _refit_game(true)
	var bind2 := _refit_table(game2)
	var table2: Control = bind2.table
	var session2: RefCounted = bind2.session
	table2._open_refit("05.28")
	table2._toggle_refit("refit-a1")
	table2._confirm_refit()
	table2._choose_refit_source("axis:dB")
	compare.call(table2._refit_source, "axis:dB", "整备付款 · 同格多站先选第一份")
	var at_b: Array = PaymentUI.sources_view(table2._refit_state).filter(
		func(row: Dictionary) -> bool: return str(row.get("hex", "")) == "05.27")
	expect.call(at_b.size() == 2 and str(at_b[0].id) != str(at_b[1].id)
		and str(at_b[0].label) != str(at_b[1].label)
		and str(at_b[0].label).contains("#") and str(at_b[1].label).contains("#"),
		"整备付款 · 同格多站清单行可区分")
	table2._pick_hex("05.27")
	expect.call(table2._refit_source == "axis:dB"
		and str(table2._notice).contains("2 个来源")
		and table2._refit_hex == "05.28"
		and table2._refit_ids == ["refit-a1"]
		and table2._action == "air-refit",
		"整备付款 · 点同格多站不默认取第一条且不改基地/飞机")
	table2._choose_refit_source("axis:dB2")
	compare.call(table2._refit_source, "axis:dB2", "整备付款 · 同格多站可在清单精确改选第二份")
	var rev2: int = session2.revision()
	var db_before := int(game2.state.dumps["axis:dB"].tokens)
	var db2_before := int(game2.state.dumps["axis:dB2"].tokens)
	var da2_before := int(game2.state.dumps["axis:dA"].tokens)
	table2._confirm_refit_pay()
	expect.call(session2.revision() == rev2 + 1
		and int(game2.state.dumps["axis:dB2"].tokens) == db2_before - 1
		and int(game2.state.dumps["axis:dB"].tokens) == db_before
		and int(game2.state.dumps["axis:dA"].tokens) == da2_before
		and bool(game2.state.units["refit-a1"].active),
		"整备付款 · 同格改选后只从精确选中的那份来源扣 1T")
	table2.free()

	# ③ 取消/返回选机：取消不扣费；退出付款后同格恢复普通选格/普通基地。
	var game3 := _refit_game(false)
	var bind3 := _refit_table(game3)
	var table3: Control = bind3.table
	var session3: RefCounted = bind3.session
	var rev3: int = session3.revision()
	table3._open_refit("05.28")
	table3._toggle_refit("refit-a1")
	table3._confirm_refit()
	table3._pick_hex("05.27")
	compare.call(table3._refit_source, "axis:dB", "整备付款 · 取消前先切到 B 格来源")
	table3._dismiss()
	expect.call(table3._refit_state.is_empty() and table3._action == ""
		and table3._refit_hex == "" and table3._refit_source == ""
		and session3.revision() == rev3
		and int(game3.state.dumps["axis:dA"].tokens) == 2
		and int(game3.state.dumps["axis:dB"].tokens) == 3
		and not bool(game3.state.units["refit-a1"].active),
		"整备付款 · 取消退出不扣费不消耗修订")
	table3._pick_hex("05.27")
	expect.call(table3._selected_hex == "05.27"
		and table3._refit_state.is_empty() and table3._refit_source == ""
		and session3.revision() == rev3,
		"整备付款 · 退出付款后同格按普通选格处理")
	table3._open_refit("05.28")
	table3._toggle_refit("refit-a1")
	table3._confirm_refit()
	table3._refit_back()
	expect.call(PaymentUI.step_of(table3._refit_state) == "select"
		and table3._refit_source == "" and table3._action == "air-refit",
		"整备付款 · 返回选机退出付款并清来源")
	table3._pick_hex("05.27")
	expect.call(table3._refit_hex == "05.27"
		and PaymentUI.base_of(table3._refit_state) == "05.27"
		and table3._refit_ids.is_empty(),
		"整备付款 · 返回选机后点同格基地 B 按普通基地处理切到 B")
	table3.free()

	# ④ 无来源：进入付款被拒，不扣费不改盘面；运行时同样拒绝。
	var game4 := _refit_game(false)
	game4.state.dumps.clear()
	game4.clear_caches()
	var bind4 := _refit_table(game4)
	var table4: Control = bind4.table
	var session4: RefCounted = bind4.session
	var rev4: int = session4.revision()
	table4._open_refit("05.28")
	table4._toggle_refit("refit-a1")
	expect.call(PaymentUI.step_of(table4._refit_state) == "select"
		and str(PaymentUI.summary(table4._refit_state).blocked) == "no-source",
		"整备付款 · 无来源在选机摘要标注阻挡")
	table4._confirm_refit()
	expect.call(PaymentUI.step_of(table4._refit_state) == "select"
		and str(table4._notice).contains("来源")
		and session4.revision() == rev4
		and not bool(game4.state.units["refit-a1"].active),
		"整备付款 · 无来源不能进入付款也不改盘面")
	var runtime_none: Dictionary = game4.refit_base("05.28", ["refit-a1"], "")
	expect.call(not runtime_none.ok
		and str(runtime_none.get("errorCode", "")) == "smolensk:refit-supply",
		"整备付款 · 运行时无来源拒绝整备")
	table4.free()

	# ⑤ 容量不足：选机上限拦住第 3 架，运行时超容量拒绝；激活堆叠满时入口直接拒绝。
	var game5 := _refit_game(false)
	var bind5 := _refit_table(game5)
	var table5: Control = bind5.table
	table5._open_refit("05.28")
	table5._toggle_refit("refit-a1")
	table5._toggle_refit("refit-a2")
	table5._toggle_refit("refit-a3")
	expect.call(table5._refit_ids == ["refit-a1", "refit-a2"]
		and str(table5._notice).contains("容量"),
		"整备付款 · 一级基地容量 2 架，第三架被拒")
	var too_many: Dictionary = game5.refit_base("05.28",
		["refit-a1", "refit-a2", "refit-a3"], "axis:dA")
	expect.call(not too_many.ok
		and str(too_many.get("errorCode", "")) == "smolensk:refit-limit",
		"整备付款 · 运行时超容量拒绝整备")
	game5.state.units.clear()
	for index: int in range(5):
		game5.state.units["full-%d" % index] = _refit_air("full-%d" % index, "05.28", true)
	game5.state.units["refit-a1"] = _refit_air("refit-a1", "05.28")
	game5.clear_caches()
	table5._open_refit("05.28")
	expect.call(table5._refit_state.is_empty()
		and str(table5._notice).contains("容量") and str(table5._notice).contains("满"),
		"整备付款 · 激活堆叠已满时打开整备直接拒绝")
	table5.free()

	# ⑥ 图外免费整备：不选来源、不扣任何补给，飞机转为激活。
	var game6 := _refit_game(false)
	var bind6 := _refit_table(game6)
	var table6: Control = bind6.table
	var session6: RefCounted = bind6.session
	var rev6: int = session6.revision()
	var tokens_before: Dictionary = {}
	for raw_id: Variant in game6.state.dumps:
		tokens_before[str(raw_id)] = int((game6.state.dumps[raw_id] as Dictionary).tokens)
	table6._refit_ids = ["refit-box"]
	table6._refit_air_box()
	expect.call(bool(game6.state.units["refit-box"].active)
		and session6.revision() == rev6 + 1,
		"整备付款 · 图外空军盒免费整备成功")
	var unchanged := true
	for raw_id: Variant in tokens_before:
		unchanged = unchanged and int((game6.state.dumps[raw_id] as Dictionary).tokens) == int(tokens_before[raw_id])
	expect.call(unchanged, "整备付款 · 图外免费整备不扣任何来源")
	table6.free()


static func _air_plane(id: String, definition_id: String, hex: String, side := "axis",
		active := true, steps := 2, reduced := false, definition_name := "") -> Dictionary:
	return {"id": id, "definitionId": definition_id, "name": definition_name if definition_name != "" else id,
		"kind": "aircraft", "side": side, "hex": hex, "active": active, "steps": steps,
		"stepsLost": 2 - steps, "reduced": reduced, "box": "", "mode": "combat"}


static func _air_fixture(mode := "ground_only") -> RefCounted:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.control.clear()
	game.state["airSegment"] = "movement"
	game.state["airMissionFlow"] = {}
	game.state["airMissions"] = {}
	game.state["weather"] = {"ground": "good", "air": "normal", "die": 6}
	game.catalog.aircraft["probe-bomber"] = {"id": "probe-bomber", "name": "Probe Bomber",
		"aircraftType": "B", "rangeHexes": 60, "barrageStrength": 3.0, "barrageStrengthBack": 2.0,
		"airCombatRating": 0, "airCombatRatingBack": 0, "transportCapacity": 0,
		"airAbilities": {"canBarrage": true, "canHipShoot": true}}
	game.catalog.aircraft["probe-fighter"] = {"id": "probe-fighter", "name": "Probe Fighter",
		"aircraftType": "F", "rangeHexes": 60, "barrageStrength": 2.0, "barrageStrengthBack": 1.0,
		"airCombatRating": 4, "airCombatRatingBack": 2, "transportCapacity": 0,
		"airAbilities": {"canBarrage": true, "canInitiateAirCombat": true, "canPatrolZone": true}}
	game.catalog.aircraft["probe-transport"] = {"id": "probe-transport", "name": "Probe Transport",
		"aircraftType": "T", "rangeHexes": 60, "barrageStrength": 0, "barrageStrengthBack": 0,
		"airCombatRating": 0, "airCombatRatingBack": 0, "transportCapacity": 1,
		"airAbilities": {"canAirDrop": true}}
	game.catalog.aircraft["enemy-transport"] = {"id": "enemy-transport", "name": "Enemy Transport",
		"aircraftType": "T", "rangeHexes": 60, "barrageStrength": 0, "airCombatRating": 0,
		"airCombatRatingBack": 0, "transportCapacity": 0, "airAbilities": {}}
	game.catalog.aircraft["enemy-fighter"] = {"id": "enemy-fighter", "name": "Enemy Fighter",
		"aircraftType": "F", "rangeHexes": 60, "barrageStrength": 2.0, "barrageStrengthBack": 1.0,
		"airCombatRating": 4, "airCombatRatingBack": 2, "transportCapacity": 0,
		"airAbilities": {"canInitiateAirCombat": true, "canPatrolZone": true}}
	game.state.airBases = [
		{"side": "axis", "kind": "hex", "hex": "05.27", "level": 2},
		{"side": "axis", "kind": "hex", "hex": "05.28", "level": 1},
	]
	if mode in ["enemy_transport", "enemy_fighter"]:
		game.state.airBases.append({"side": "soviet", "kind": "hex", "hex": "19.28", "level": 2})
	game.state.units = {
		"pb1": _air_plane("pb1", "probe-bomber", "05.27", "axis", true, 2, false, "Probe Bomber"),
		"pf1": _air_plane("pf1", "probe-fighter", "05.27", "axis", true, 2, false, "Probe Fighter"),
		"eg1": {"id": "eg1", "definitionId": "", "name": "Enemy Inf", "kind": "ground",
			"side": "soviet", "hex": "19.28", "combat": true, "attackCapable": true,
			"mode": "combat", "steps": 2, "stepsLost": 0, "printedRe": 1.0},
		"eg2": {"id": "eg2", "definitionId": "", "name": "Enemy Inf 2", "kind": "ground",
			"side": "soviet", "hex": "20.28", "combat": true, "attackCapable": true,
			"mode": "combat", "steps": 2, "stepsLost": 0, "printedRe": 1.0},
		"spot": {"id": "spot", "definitionId": "", "name": "Spotter", "kind": "ground",
			"side": "axis", "hex": "19.27", "combat": true, "attackCapable": true,
			"mode": "combat", "steps": 2, "stepsLost": 0, "printedRe": 1.0},
	}
	if mode == "enemy_transport":
		game.state.units["et1"] = _air_plane("et1", "enemy-transport", "19.28", "soviet", true, 2, false, "Enemy Transport")
	if mode == "enemy_fighter":
		game.state.units["ef1"] = _air_plane("ef1", "enemy-fighter", "19.28", "soviet", true, 2, false, "Enemy Fighter")
	game.clear_caches()
	return game


static func _air_table(game: RefCounted) -> Dictionary:
	var table := Table.new()
	table._game = game
	table._session = MatchSession.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	return {"table": table, "session": table._session}


static func _air_context_labels(table: Control, hex: String) -> Array:
	table._context_requested(hex)
	var labels: Array = []
	if table._context_panel != null:
		var rows: Variant = table._context_panel.get_meta("rows", null)
		if rows != null and rows is Node:
			for child: Node in (rows as Node).get_children():
				if child is Button:
					labels.append(str((child as Button).text))
	table._close_context()
	return labels


static func _air_flow_no_combat(expect: Callable, compare: Callable) -> void:
	var game := _air_fixture("ground_only")
	expect.call(game != null, "空军接入 · 真实战役夹具可用")
	if game == null:
		return
	var bind := _air_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	table._ui = ActionUI.new(table._hud, ThemeDB.fallback_font, Callable(), null, Callable())
	# ① 环节菜单：移动环节只出移动类任务，轰炸环节只出轰炸类任务。
	var move_menu_labels := _air_context_labels(table, "19.28")
	expect.call(move_menu_labels.has("空军任务 · 低空扫射")
		and not move_menu_labels.has("空军任务 · 轰炸")
		and move_menu_labels.has("空军转场（14.11）"),
		"空军接入 · 右键移动环节菜单有低空扫射、无普通轰炸且转场走专用入口")
	var move_kinds: Array = game.air_menu_kinds("19.28")
	expect.call(move_kinds.has("hip-shoot") and not move_kinds.has("barrage")
		and not move_kinds.has("base-transfer") and not move_kinds.has("interception"),
		"空军接入 · 移动环节菜单有低空扫射且无普通轰炸/专用入口")
	var move_labels: Array = AirUI.menu_items(move_kinds).map(
		func(row: Dictionary) -> String: return str(row.get("label", "")))
	expect.call(move_labels.has("空军任务 · 低空扫射") and not move_labels.has("空军任务 · 轰炸"),
		"空军接入 · 移动环节菜单文案按共享模型")
	var seg_result: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "air-segment", "segment": "barrage"}})
	expect.call(seg_result.ok and game.air_segment() == "barrage", "空军接入 · 会话可切到轰炸环节")
	var barrage_menu_labels := _air_context_labels(table, "19.28")
	expect.call(barrage_menu_labels.has("空军任务 · 轰炸")
		and not barrage_menu_labels.has("空军任务 · 低空扫射"),
		"空军接入 · 右键轰炸环节菜单有普通轰炸且无低空扫射")
	var barrage_kinds: Array = game.air_menu_kinds("19.28")
	expect.call(barrage_kinds.has("barrage") and not barrage_kinds.has("hip-shoot"),
		"空军接入 · 轰炸环节菜单有普通轰炸且无低空扫射")
	var bad_begin: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "air-mission-begin", "kind": "hip-shoot", "planeIds": ["pb1"], "target": "19.28"}})
	expect.call(not bad_begin.ok and str(bad_begin.get("errorCode", "")) == "smolensk:air-segment",
		"空军接入 · 轰炸环节绕过菜单宣布低空扫射被 14.2e 拒")
	# ② 选机后在地图改目标；宣布后点图不改写任务。
	table._open_air("19.28", "barrage")
	expect.call(table._air_kind == "barrage" and table._air_target == "19.28"
		and table._action == "air" and table._air_planes.is_empty(),
		"空军接入 · 右键选任务类型后窗口固定类型并进入选机")
	table._toggle_air("pb1")
	compare.call(table._air_planes, ["pb1"], "空军接入 · 选机面板勾选任务机")
	table._pick_hex("20.28")
	expect.call(table._air_target == "20.28" and str(table._notice) == "",
		"空军接入 · 选机后在地图改合法目标格")
	table._pick_hex("05.27")
	expect.call(table._air_target == "20.28" and str(table._notice) != "",
		"空军接入 · 非法目标被拒且保留已选目标")
	table._pick_hex("19.28")
	expect.call(table._air_target == "19.28", "空军接入 · 改回原目标")
	var draws_before := int(game.state.rng.get("drawCount", 0))
	var rev_before: int = session.revision()
	table._confirm_air()
	var flow: Dictionary = game.air_mission_flow()
	expect.call(table._action == "air" and not flow.is_empty()
		and str(flow.get("step", "")) == "resolveMission"
		and str(flow.get("kind", "")) == "barrage" and str(flow.get("target", "")) == "19.28"
		and session.revision() == rev_before + 1,
		"空军接入 · 无空战任务自动防空后停在任务结算")
	expect.call(int(game.state.rng.get("drawCount", 0)) > draws_before
		and (flow.get("flak", {}) as Dictionary).has("dice")
		and (flow.get("airCombat", {}) as Dictionary).is_empty(),
		"空军接入 · 防空已自动掷骰且未发生空战")
	table._pick_hex("05.28")
	flow = game.air_mission_flow()
	expect.call(str(flow.get("target", "")) == "19.28" and table._air_target == "19.28"
		and table._action == "air"
		and (flow.get("airCombat", {}) as Dictionary).is_empty()
		and str(flow.get("step", "")) == "resolveMission",
		"空军接入 · 任务宣布后普通选格不改写任务目标")
	# ③ 结算任务后选返航基地/图外盒，已选状态清楚，确认后清掉旧任务。
	table._air_flow_settle()
	flow = game.air_mission_flow()
	expect.call(str(flow.get("step", "")) == "returnToBase"
		and (flow.get("returning", []) as Array).has("pb1")
		and not table._air_return_state.is_empty(),
		"空军接入 · 结算任务后进入返航并建立逐机候选")
	var rows: Array = AirUI.return_rows(table._air_return_state)
	expect.call(rows.size() == 1 and bool(rows[0].chosen)
		and str(rows[0].choiceLabel).contains("05.27"),
		"空军接入 · 返航默认选中出发基地且已选状态可见")
	var other_base_ok := false
	for raw_base: Variant in (rows[0].bases as Array):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("hex", "")) == "05.28":
			other_base_ok = true
	expect.call(other_base_ok, "空军接入 · 返航候选含另一座本方基地")
	table._air_return_choice("pb1", "05.28")
	rows = AirUI.return_rows(table._air_return_state)
	expect.call(str(rows[0].baseHex) == "05.28" and str(rows[0].choiceLabel) == "基地 05.28",
		"空军接入 · 可改选其它本方基地并显示已选")
	table._air_return_choice("pb1", "__box__")
	rows = AirUI.return_rows(table._air_return_state)
	expect.call(bool(rows[0].offMapBox) and str(rows[0].choiceLabel) == "图外机场",
		"空军接入 · 可改选图外机场并显示已选")
	table._pick_hex("19.27")
	rows = AirUI.return_rows(table._air_return_state)
	expect.call(bool(rows[0].offMapBox) and str(table._notice) != "",
		"空军接入 · 返航点非法格不改已选图外机场")
	table._pick_hex("05.28")
	rows = AirUI.return_rows(table._air_return_state)
	expect.call(not bool(rows[0].offMapBox) and str(rows[0].baseHex) == "05.28",
		"空军接入 · 地图点合法基地改选当前返航机")
	table._air_return_choice("pb1", "__box__")
	var rev_return: int = session.revision()
	table._air_flow_return()
	expect.call(game.air_mission_flow().is_empty() and table._action == ""
		and table._air_return_state.is_empty() and session.revision() == rev_return + 1,
		"空军接入 · 确认返航后清空旧任务并消耗一次修订")
	var pb1: Dictionary = game.state.units.get("pb1", {})
	expect.call(str(pb1.get("hex", "x")) == "" and str(pb1.get("box", "")) == "air"
		and not bool(pb1.get("active", true)) and str(table._notice).contains("返航"),
		"空军接入 · 图外返航落盒并转非激活")
	table._pick_hex("19.28")
	expect.call(table._action == "" and game.air_mission_flow().is_empty()
		and table._selected_hex == "19.28",
		"空军接入 · 任务结束后点图按普通选格处理，不恢复旧任务")
	table.free()


static func _air_flow_combat(expect: Callable, compare: Callable) -> void:
	var game := _air_fixture("enemy_transport")
	expect.call(game != null, "空军接入 · 空战夹具可用")
	if game == null:
		return
	var bind := _air_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "air-segment", "segment": "barrage"}})
	table._open_air("19.28", "barrage")
	table._toggle_air("pb1")
	table._toggle_air("pf1")
	compare.call(table._air_planes, ["pb1", "pf1"], "空军接入 · 空战任务选两架")
	var draws_before := int(game.state.rng.get("drawCount", 0))
	var rev_before: int = session.revision()
	table._confirm_air()
	var flow: Dictionary = game.air_mission_flow()
	expect.call(str(flow.get("step", "")) == "airCombat"
		and bool((flow.get("combat", {}) as Dictionary).get("occurs", false))
		and (flow.get("airCombat", {}) as Dictionary).is_empty()
		and int(game.state.rng.get("drawCount", 0)) == draws_before
		and session.revision() == rev_before + 1,
		"空军接入 · 有空战任务宣布后先停在空战决策点且不掷骰")
	table._pick_hex("20.28")
	flow = game.air_mission_flow()
	expect.call(str(flow.get("target", "")) == "19.28" and table._action == "air"
		and bool((flow.get("combat", {}) as Dictionary).get("occurs", false)),
		"空军接入 · 等待空战时普通选格不改写任务")
	table._air_flow_continue()
	flow = game.air_mission_flow()
	var combat: Dictionary = flow.get("airCombat", {}) if flow.get("airCombat", {}) is Dictionary else {}
	expect.call(not combat.is_empty() and (combat.get("rounds", []) as Array).size() > 0
		and int(game.state.rng.get("drawCount", 0)) > draws_before
		and str(flow.get("step", "")) == "resolveMission",
		"空军接入 · 点结算空战并继续后逐轮掷骰并推进到任务结算")
	expect.call((flow.get("flak", {}) as Dictionary).has("dice")
		and (flow.get("flying", []) as Array).size() > 0,
		"空军接入 · 空战后续接防空掷骰并保留在飞任务机")
	table._air_flow_settle()
	flow = game.air_mission_flow()
	if str(flow.get("step", "")) == "returnToBase":
		expect.call((flow.get("outcome", {}) as Dictionary).has("kind")
			or (flow.get("outcome", {}) as Dictionary).has("code")
			or not (flow.get("outcome", {}) as Dictionary).is_empty(),
			"空军接入 · 空战任务结算后保留战果并进入返航")
		table._air_flow_return()
	expect.call(game.air_mission_flow().is_empty() and table._action == "",
		"空军接入 · 空战任务返航完成后收窗")
	table.free()


static func _air_flow_interception(expect: Callable, compare: Callable) -> void:
	var game := _air_fixture("enemy_fighter")
	expect.call(game != null, "空军接入 · 拦截夹具可用")
	if game == null:
		return
	var bind := _air_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	session.dispatch({"kind": "command", "revision": session.revision(),
		"action": {"type": "air-segment", "segment": "barrage"}})
	table._open_air("19.28", "barrage")
	table._toggle_air("pb1")
	table._toggle_air("pf1")
	table._confirm_air()
	table._air_flow_continue()
	var flow: Dictionary = game.air_mission_flow()
	if str(flow.get("step", "")) == "interception":
		var view: Dictionary = AirUI.interception_view(flow)
		expect.call(bool(view.get("eligible", false)) and (view.get("candidates", []) as Array).size() > 0,
			"空军接入 · 空战后有合格拦截机时停在拦截应答")
		var cand: Array = view.get("candidates", [])
		table._air_interceptor_choice = str((cand[0] as Dictionary).get("id", ""))
		table._air_flow_respond(false)
		flow = game.air_mission_flow()
		expect.call(str(flow.get("step", "")) == "resolveMission"
			and (flow.get("flak", {}) as Dictionary).has("dice"),
			"空军接入 · 不拦截并继续后自动防空并停在任务结算")
		table._air_flow_settle()
		table._air_flow_return()
		expect.call(game.air_mission_flow().is_empty() and table._action == "",
			"空军接入 · 拦截应答分支可完成返航收窗")
	else:
		# 固定种子下空战若已直接推进到任务结算，同样满足不悬挂。
		expect.call(str(flow.get("step", "")) == "resolveMission",
			"空军接入 · 空战后续推进到任务结算或拦截应答")
		table._air_flow_settle()
		table._air_flow_return()
	table.free()


static func _air_transfer_capacity(expect: Callable, compare: Callable) -> void:
	var game := _air_fixture("ground_only")
	if game == null:
		expect.call(false, "空军转场 · 夹具可用")
		return
	for index in range(3):
		var id := "cap%d" % index
		game.state.units[id] = _air_plane(id, "probe-fighter", "05.27", "axis", true, 2, false, "Cap %d" % index)
	game.state.units["tf1"] = _air_plane("tf1", "probe-fighter", "05.28", "axis", true, 2, false, "Transfer 1")
	game.state.units["tf2"] = _air_plane("tf2", "probe-fighter", "05.28", "axis", true, 2, false, "Transfer 2")
	game.clear_caches()
	var bind := _air_table(game)
	var table: Control = bind.table
	var session: RefCounted = bind.session
	table._open_air_transfer("05.27")
	expect.call(table._air_mode == "transfer" and table._air_kind == "base-transfer"
		and table._air_target == "05.27" and table._action == "air",
		"空军转场 · 专用入口固定转场类型与目标基地")
	table._toggle_air("tf1")
	table._toggle_air("tf2")
	compare.call(table._air_planes, ["tf1", "tf2"], "空军转场 · 选两架转场机")
	var rev_before: int = session.revision()
	var draws_before := int(game.state.rng.get("drawCount", 0))
	table._confirm_air()
	expect.call(session.revision() == rev_before
		and int(game.state.rng.get("drawCount", 0)) == draws_before
		and str(game.state.units["tf1"].hex) == "05.28"
		and str(game.state.units["tf2"].hex) == "05.28"
		and table._action == "air" and str(table._notice).contains("14.2a"),
		"空军转场 · 超容量整组拒绝且两架都不动、不掷骰")
	table._toggle_air("tf2")
	compare.call(table._air_planes, ["tf1"], "空军转场 · 去掉一架后只余单机")
	var rev_ok: int = session.revision()
	table._confirm_air()
	expect.call(session.revision() == rev_ok + 1
		and str(game.state.units["tf1"].hex) == "05.27"
		and bool(game.state.units["tf1"].active)
		and str(game.state.units["tf2"].hex) == "05.28"
		and table._action == "" and table._air_planes.is_empty()
		and str(table._notice).contains("转场"),
		"空军转场 · 容量内的单机转场成功并清窗")
	table.free()


static func _temp_save() -> String:
	return OS.get_temp_dir().path_join("ocs_issue15_%d.json" % Time.get_ticks_usec())


static func _built_table(game: RefCounted, save_path := "") -> Control:
	var table := Table.new()
	table._game = game
	table._session = MatchSession.from_match(game, save_path)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._map = Canvas.new()
	table._map.size = Vector2(1200, 800)
	table._briefing = false
	table._hud.build(table._map, {
		"tileFactory": Callable(table, "_tray_tile"),
		"gearItems": table._gear_items(),
	})
	table._ui = ActionUI.new(table._hud, ThemeDB.fallback_font, Callable(table, "_tile_factory"),
		table, Callable(table._map, "screen_center"))
	table._hud.requested.connect(Callable(table, "_command"))
	table._build_save_layer()
	table._build_help_layer()
	table._render()
	return table


static func _ui_button_texts(node: Node) -> Array:
	var out: Array = []
	for child: Node in node.get_children():
		if child is Button:
			out.append(str((child as Button).text))
	return out


static func _ui_labels(node: Node, out: Array) -> void:
	if node is Label:
		out.append(str((node as Label).text))
	for child: Node in node.get_children():
		_ui_labels(child, out)


static func _hotkey(code: int, ctrl := false) -> InputEventKey:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	key.ctrl_pressed = ctrl
	return key


static func _rail_status_help_flow(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "顶栏接入 · 战役可开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["airSegment"] = "movement"
	game.state["airMissionFlow"] = {}
	game.clear_caches()
	var save_path := _temp_save()
	var table := _built_table(game, save_path)
	# ① 顶栏按决策方只列三枚盒：死人堆 / 地图外空军盒 / 地图外盒。
	compare.call(table._hud._side_buttons.keys(), ["axis"], "顶栏接入 · 只建决策方盒组")
	var axis_buttons: Array = table._hud._side_buttons["axis"]
	compare.call(axis_buttons.size(), 3, "顶栏接入 · 决策方三枚盒")
	var axis_tips: Array = []
	var axis_names: Array = []
	for button: Button in axis_buttons:
		axis_tips.append(button.tooltip_text)
		axis_names.append(button.name)
	compare.call(axis_tips, ["死人堆 · 轴", "地图外空军盒 · 轴", "地图外盒 · 轴"],
		"顶栏接入 · 盒组顺序与方短名")
	for action: String in ["track", "status", "log", "undo", "settings"]:
		expect.call(table._hud._inspector_buttons.has(action), "顶栏接入 · 保留入口 " + action)
	var track_button: Button = table._hud._inspector_buttons["track"]
	var log_button: Button = table._hud._inspector_buttons["log"]
	var undo_button: Button = table._hud._inspector_buttons["undo"]
	var settings_button: Button = table._hud._inspector_buttons["settings"]
	compare.call(track_button.tooltip_text, "容量轨", "顶栏接入 · 容量轨入口")
	compare.call(log_button.tooltip_text, "战报", "顶栏接入 · 战报入口")
	expect.call(str(undo_button.tooltip_text).begins_with("撤回"), "顶栏接入 · 撤回入口")
	compare.call(undo_button.disabled, true, "顶栏接入 · 无步可撤时撤回禁用")
	compare.call(settings_button.tooltip_text, "设置与菜单", "顶栏接入 · 设置齿轮入口")
	# 点盒开对应抽屉：死亡堆 / 空军盒 / 地图外盒都走决策方。
	axis_buttons[0].pressed.emit()
	expect.call(str(table._action) == "dead-axis" and str(table._hud.title.text).contains("死亡堆"),
		"顶栏接入 · 点死人堆开决策方死亡堆抽屉")
	axis_buttons[1].pressed.emit()
	expect.call(str(table._action) == "air-axis" and str(table._hud.title.text).contains("图外机场"),
		"顶栏接入 · 点空军盒开图外机场抽屉")
	axis_buttons[2].pressed.emit()
	expect.call(str(table._action) == "offmap-axis" and str(table._hud.title.text).contains("地图外盒"),
		"顶栏接入 · 点地图外盒开地图外盒抽屉")
	# 对手盒不能从决策方界面打开（不泄露敌方盒内容）。
	table._command("dead-soviet")
	expect.call(str(table._action) == "dead-soviet"
		and str(table._hud.title.text).contains("仅决策方")
		and str(table._notice) == "" and table._box_units.is_empty(),
		"顶栏接入 · 对手盒拒绝查看且不列算子")
	table._command("log")
	expect.call(str(table._action) == "log" and table._hud.title.text == "战报",
		"顶栏接入 · 点战报开战报抽屉")
	table._command("track")
	expect.call(str(table._action) == "track" and table._hud.title.text == "容量轨",
		"顶栏接入 · 点容量轨开容量轨抽屉")
	table._command("settings")
	expect.call(table._hud.menu_open(), "顶栏接入 · 齿轮打开菜单")
	compare.call(_ui_button_texts(table._hud._menu_box), ["设置", "表", "存读档", "退出对局"],
		"顶栏接入 · 齿轮内为设置/表/存读档/退出对局")
	table._hud.close_menu()
	# ② 战况菜单固定四项，仅补给阶段插入补给账本。
	table._clear_selection()
	table._command("status")
	compare.call(_ui_button_texts(table._hud._menu_box), ["操作反馈", "记录轨与盒", "增援", "胜利条件"],
		"战况接入 · 非补给阶段四项")
	table._command("status")
	game.state.phase = Phase.SUPPLY
	table._command("status")
	compare.call(_ui_button_texts(table._hud._menu_box), ["操作反馈", "记录轨与盒", "增援", "补给账本", "胜利条件"],
		"战况接入 · 补给阶段插入补给账本")
	table._handle_cancel()
	expect.call(not table._hud.menu_open(), "战况接入 · Esc 收起战况菜单")
	game.state.phase = Phase.MOVEMENT
	# ③ 终局窗。
	table._clear_selection()
	game.state.outcome = "axis"
	table._render()
	expect.call(table._hud.drawer.visible and table._hud.tag.text.strip_edges() == "终局"
		and str(table._hud.title.text) == table._scenario_title(),
		"终局接入 · 终局窗标题与“终局”标记")
	var end_labels: Array = []
	_ui_labels(table._hud.content, end_labels)
	expect.call(end_labels.has("结果") and end_labels.any(func(text: String) -> bool:
		return text == "轴心方胜") and end_labels.any(func(text: String) -> bool:
		return text.contains("回合")),
		"终局接入 · 终局窗展示结果与回合")
	game.state.outcome = ""
	table._render()
	# ④ 问号帮助：图标打开、Esc 只退一层、输入框焦点不触发。
	table._command("log")
	table._handle_hotkey_event(_hotkey(KEY_QUESTION), null)
	expect.call(table._help_window_open() and table._help_window.title_label.text == "快捷键说明",
		"帮助接入 · 问号打开快捷键说明窗")
	var help_labels: Array = []
	_ui_labels(table._help_window, help_labels)
	var help_text := "\n".join(PackedStringArray(help_labels))
	expect.call(help_text.contains("1 / M") and help_text.contains("Ctrl + S")
		and help_text.contains("?"), "帮助接入 · 说明窗列出按键与说明")
	table._handle_cancel()
	expect.call(not table._help_window_open() and str(table._action) == "log",
		"帮助接入 · Esc 先关帮助且不误关下层动作")
	table._handle_cancel()
	expect.call(str(table._action) == "", "帮助接入 · 再按 Esc 才关下层动作")
	var edit := LineEdit.new()
	table._handle_hotkey_event(_hotkey(KEY_QUESTION), edit)
	expect.call(not table._help_window_open(), "帮助接入 · 输入框聚焦时问号不触发帮助")
	edit.free()
	# ⑤ Ctrl+S 打开存读档；Esc 关上；T 切方后顶栏与盒组跟决策方；H 折叠抽屉。
	table._handle_hotkey_event(_hotkey(KEY_S, true), null)
	expect.call(table._save_window_open(), "热键接入 · Ctrl+S 打开存读档窗")
	table._handle_cancel()
	expect.call(not table._save_window_open(), "热键接入 · Esc 关存读档窗")
	table._handle_hotkey_event(_hotkey(KEY_T), null)
	expect.call(str(game.actor()) == "soviet", "热键接入 · T 只翻行动方")
	table._render()
	compare.call(table._hud._side_buttons.keys(), ["soviet"], "热键接入 · 切方后顶栏只列苏方盒组")
	var soviet_tips: Array = []
	for button: Button in table._hud._side_buttons.get("soviet", []):
		soviet_tips.append(button.tooltip_text)
	compare.call(soviet_tips, ["死人堆 · 苏", "地图外空军盒 · 苏", "地图外盒 · 苏"],
		"热键接入 · 切方后盒组换方短名")
	table._command("log")
	expect.call(table._hud.drawer.visible, "热键接入 · 先开抽屉以便折叠")
	table._handle_hotkey_event(_hotkey(KEY_H), null)
	expect.call(table._hud.drawer_collapsed(), "热键接入 · H 折叠抽屉")
	table._handle_hotkey_event(_hotkey(KEY_H), null)
	expect.call(not table._hud.drawer_collapsed(), "热键接入 · H 再展开抽屉")
	table._command("log")
	table.free()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	# ⑥ 整堆叠 S 与工具键 1/2、Enter 结束移动/推进守卫。
	var loaded2 := Match.start(1977, "01-smolensk-campaign")
	if loaded2.ok:
		var game2: RefCounted = loaded2.value
		game2.state.setupFinished = true
		game2.state.setupSide = ""
		game2.state.phase = Phase.MOVEMENT
		game2.state.phasing = "axis"
		game2.state.pending = {}
		game2.state.outcome = ""
		game2.state.spent = {}
		game2.clear_caches()
		var stack_hex := ""
		var stack_ids: Array = []
		var by_hex := {}
		for unit: Dictionary in game2.state.units.values():
			if unit.side == "axis" and unit.kind != "aircraft" and str(unit.hex) != "":
				if not by_hex.has(str(unit.hex)):
					by_hex[str(unit.hex)] = []
				(by_hex[str(unit.hex)] as Array).append(str(unit.id))
		for hex: String in by_hex:
			if (by_hex[hex] as Array).size() >= 2:
				stack_hex = hex
				stack_ids = by_hex[hex]
				break
		expect.call(stack_hex != "", "热键接入 · 开局存在可整堆叠的己方堆叠")
		var table2 := _built_table(game2)
		if stack_hex != "":
			table2._unit_id = str(stack_ids[0])
			table2._inspect_id = str(stack_ids[0])
			table2._selected_hex = stack_hex
			table2._march = []
			table2._render()
			table2._handle_hotkey_event(_hotkey(KEY_S), null)
			compare.call(table2._march.size(), stack_ids.size(), "热键接入 · S 整堆叠选中同格本方地面单位")
			expect.call(str(table2._notice).contains("整堆叠"), "热键接入 · S 给整堆叠反馈")
			table2._handle_hotkey_event(_hotkey(KEY_S), null)
			compare.call(table2._march.size(), 0, "热键接入 · S 再按关闭整堆叠")
			table2._handle_hotkey_event(_hotkey(KEY_M), null)
			expect.call(str(table2._action) == "move", "热键接入 · M 对选中己方单位进入移动")
			table2._clear_selection()
			table2._handle_hotkey_event(_hotkey(KEY_B), null)
			compare.call(table2._action, "", "热键接入 · 未选单位按 B 不误入战斗")
			expect.call(str(table2._notice).contains("先选"), "热键接入 · 未选单位按 B 给出提示")
			var rev_before: int = table2._session.revision()
			var phase_before := str(game2.state.phase)
			table2._handle_move_end()
			expect.call(table2._session.revision() > rev_before and str(game2.state.phase) != phase_before,
				"热键接入 · 无待决时 Enter 进入下一阶段")
		table2.free()
	# ⑦ 源码守卫：热键入口先判输入框/控件焦点；顶栏经投影模型；战况/帮助走共享。
	var table_src := FileAccess.get_file_as_string("res://works/smolensk/view/table.gd")
	expect.call(table_src.contains("Hotkeys.is_typing_owner(focus)")
		and table_src.contains("Hotkeys.control_owns_key(event, focus)"),
		"接入守卫 · 热键先放行输入框与控件自有键")
	expect.call(table_src.contains("RailUI") and table_src.contains("_sync_rail_projection")
		and table_src.contains("rebuild_rail") and table_src.contains("boxKind"),
		"接入守卫 · 顶栏盒组由作品投影驱动并交共享模型建条")
	expect.call(table_src.contains("HelpUI") and table_src.contains("_toggle_help")
		and table_src.contains("_handle_cancel"), "接入守卫 · 问号帮助接共享窗并纳入 Esc 链")
	expect.call(table_src.contains("_status_menu_items()") and table_src.contains("show_status_menu"),
		"接入守卫 · 战况菜单仍走统一入口")


static func _fog_unit(id: String, side: String, hex: String, definition_id: String) -> Dictionary:
	return {"id": id, "definitionId": definition_id, "name": id, "side": side, "hex": hex,
		"kind": "ground", "combat": true, "attackCapable": true, "bracketed": false,
		"mode": "combat", "moveMode": false, "reserve": false, "fueled": true,
		"formation": "", "ability": [], "abilities": [], "printedRe": 1.0,
		"printedSteps": 2, "steps": 2, "stepsLost": 0, "allowance": 6.0,
		"mobility": "leg", "transportPoints": 0, "cargo": 0}


static func _fog_plane(id: String, side: String, hex: String, active: bool) -> Dictionary:
	return {"id": id, "definitionId": "", "name": id, "side": side, "hex": hex,
		"kind": "aircraft", "active": active, "steps": 2, "stepsLost": 0, "reduced": false,
		"mode": "combat", "ability": [], "abilities": []}


static func _fog_ids(rows: Array) -> Array:
	var out: Array = []
	for raw: Variant in rows:
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("id", "")))
	out.sort()
	return out


static func _fog_projection_flow(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "战雾接入 · 战役可开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.dumps.clear()
	game.state.airBases.clear()
	game.state.markers.clear()
	var definition_id := ""
	for key: Variant in game.catalog.groundUnits.keys():
		definition_id = str(key)
		break
	expect.call(definition_id != "", "战雾接入 · 有可用的地面单位定义")
	var hexes: Array = game.board.area.keys()
	expect.call(hexes.size() > 2, "战雾接入 · 地图有可用格")
	var own_hex := str(hexes[0])
	var enemy_hex := str(hexes[1])
	game.state.units = {
		"own1": _fog_unit("own1", "axis", own_hex, definition_id),
		"own2": _fog_unit("own2", "axis", own_hex, definition_id),
		"e1": _fog_unit("e1", "soviet", enemy_hex, definition_id),
		"e2": _fog_unit("e2", "soviet", enemy_hex, definition_id),
		"eplane": _fog_plane("eplane", "soviet", enemy_hex, true),
		"eplane2": _fog_plane("eplane2", "soviet", enemy_hex, false),
	}
	game.clear_caches()
	var table := Table.new()
	table._game = game
	table._session = MatchSession.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._map = Canvas.new()
	table._map.size = Vector2(1200, 800)
	table._briefing = false
	table._hud.build(table._map, {"tileFactory": Callable(table, "_tray_tile"),
		"gearItems": table._gear_items()})
	table._ui = ActionUI.new(table._hud, ThemeDB.fallback_font, Callable(table, "_tile_factory"),
		table, Callable(table._map, "screen_center"))
	table._render()
	# ① 观察方=决策方：己方全见；敌方格只见公开顶牌 + 最上方激活飞机。
	var fog: Dictionary = table._fog
	compare.call(str(fog.viewer), "axis", "战雾接入 · 投影观察方为决策方")
	compare.call(_fog_ids(fog.units), ["e1", "eplane", "own1", "own2"],
		"战雾接入 · 敌方只投影顶牌与激活飞机，己方全见")
	expect.call(not _fog_ids(fog.units).has("e2") and not _fog_ids(fog.units).has("eplane2"),
		"战雾接入 · 隐藏算子与未激活飞机不进入投影")
	expect.call(_fog_ids(table._map.display_units) == _fog_ids(fog.units),
		"战雾接入 · 地图只画投影算子而非自行筛敌情")
	expect.call(bool(table._map.stack_size_hidden.get(enemy_hex, false)),
		"战雾接入 · 敌方堆叠格不画枚数角标")
	var cell: Dictionary = fog.hexes.get(enemy_hex, {})
	expect.call(str(cell.get("mode", "")) == "topOnly" and bool(cell.get("stackSizeHidden", false))
		and bool(cell.get("hasZoc", false)), "战雾接入 · 敌方格投影题为 topOnly/隐藏枚数/有 ZOC")
	compare.call(str((fog.hexes.get(own_hex, {}) as Dictionary).get("mode", "")), "full",
		"战雾接入 · 己方格全见")
	# 底栏/抽屉不泄露敌方隐藏算子。
	table._pick_hex(enemy_hex)
	table._render()
	compare.call(_fog_ids(table._visible_stack(enemy_hex)), ["e1", "eplane"],
		"战雾接入 · 底栏/抽屉只见可见顶牌与激活飞机")
	expect.call(table._hud._tray_row.get_child_count() <= 2, "战雾接入 · 底栏不列敌方隐藏算子")
	compare.call(str(table._hud._hex_stack.text), "2", "战雾接入 · 格信息盒堆叠数按可见算子")
	expect.call(table._session.view().units.size() <= 4, "战雾接入 · 会话投影已按观察方过滤")
	# ② 整叠 DG：公开顶牌仍在场；新进入的 ZOC 单位优先。
	var dg_e1 := _fog_unit("e1", "soviet", enemy_hex, definition_id)
	dg_e1["disorganized"] = true
	var dg_e2 := _fog_unit("e2", "soviet", enemy_hex, definition_id)
	dg_e2["disorganized"] = true
	game._apply_action_patch({"unitUpserts": {"e1": dg_e1, "e2": dg_e2}})
	expect.call(str(game.state.units["e1"].get("dgTopHex", "")) == enemy_hex
		and not game.state.units["e2"].has("dgTopHex"),
		"战雾接入 · 整叠 DG 只在原公开顶牌记保留格")
	table._render()
	fog = table._fog
	expect.call(_fog_ids(fog.units).has("e1") and not _fog_ids(fog.units).has("e2"),
		"战雾接入 · 整叠 DG 后仍只公开原顶牌")
	expect.call(not bool((fog.hexes.get(enemy_hex, {}) as Dictionary).get("hasZoc", true)),
		"战雾接入 · 整叠 DG 无 ZOC 且顶牌不换人")
	game._apply_action_patch({"unitUpserts": {
		"e3": _fog_unit("e3", "soviet", enemy_hex, definition_id),
	}})
	table._render()
	fog = table._fog
	expect.call(_fog_ids(fog.units).has("e3") and not _fog_ids(fog.units).has("e1")
		and _fog_ids(fog.units).has("eplane"),
		"战雾接入 · 新进入 ZOC 单位优先公开并替换旧顶牌")
	# ③ 切方：行动方改苏军，投影与地图立刻改用苏方视角，不泄露旧视角隐藏单位。
	var switched: Dictionary = table._dispatch({"type": "side-next"})
	expect.call(switched.ok and str(game.actor()) == "soviet", "战雾接入 · 会话切方成功")
	table._render()
	fog = table._fog
	compare.call(str(fog.viewer), "soviet", "战雾接入 · 切方后投影观察方随行动方")
	var soviet_ids := _fog_ids(fog.units)
	expect.call(soviet_ids.has("e2") and soviet_ids.has("e1") and soviet_ids.has("e3")
		and soviet_ids.has("own1") and not soviet_ids.has("own2"),
		"战雾接入 · 切方后苏方全见己方、只给原轴方公开顶牌（不泄露 own2）")
	expect.call(_fog_ids(table._map.display_units) == soviet_ids,
		"战雾接入 · 切方后地图投影同步，不残留旧视角算子")
	expect.call(not _fog_ids(table._session.view().units).has("own2"),
		"战雾接入 · 切方后会话投影不泄露旧视角隐藏单位")
	table.free()


static func _supply_fixture(with_recovery := true, with_extra_far := true) -> RefCounted:
	var loaded := Match.start(2)
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.SUPPLY
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.units.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.airBases.clear()
	game.state["supplyCaches"] = {"axis": 2, "soviet": 2}
	game.state["supplyDecisions"] = {}
	game.state["forageUnits"] = {}
	game.state["foragedHqs"] = {}
	game.state["supplyFedUnits"] = {}
	game.state["supplyFedReBySource"] = {}
	game.state["supplyRecovery"] = {}
	game.state["supplyRecoveryDone"] = not with_recovery
	var definition_id := "ax-motorized-ge-900-mot-inf-bde"
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 8}
	game.state.dumps["axis:hex:05.28"] = {"side": "axis", "location": "hex", "hex": "05.28", "tokens": 3}
	game.state.dumps["axis:hex:05.27b"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 3}
	for row: Array in [["u1", "02.27"], ["u2", "02.27"], ["far", "19.28"]]:
		game.state.units[str(row[0])] = _fog_unit(str(row[0]), "axis", str(row[1]), definition_id)
		game.state.units[str(row[0])]["printedSteps"] = 1
		game.state.units[str(row[0])]["steps"] = 1
		game.state.units[str(row[0])]["printedRe"] = 1.0
		game.state.units[str(row[0])]["stepsLost"] = 0
	if with_extra_far:
		game.state.units["far2"] = _fog_unit("far2", "axis", "30.30", definition_id)
		game.state.units["far2"]["printedSteps"] = 1
		game.state.units["far2"]["steps"] = 1
		game.state.units["far2"]["printedRe"] = 1.0
		game.state.units["far2"]["stepsLost"] = 0
	if with_recovery:
		game.state.units["r1"] = _fog_unit("r1", "axis", "05.27", definition_id)
		game.state.units["r1"]["printedSteps"] = 1
		game.state.units["r1"]["steps"] = 1
		game.state.units["r1"]["printedRe"] = 1.0
		game.state.units["r1"]["stepsLost"] = 0
		game.state.units["r1"]["internalStocks"] = "exhausted"
	game.clear_caches()
	SupplyRuntime.open(game)
	return game


static func _supply_phase_flow(expect: Callable, compare: Callable) -> void:
	var game := _supply_fixture(true, true)
	expect.call(game != null, "补给接入 · 真实补给夹具可用")
	if game == null:
		return
	var table := _built_table(game)
	table._show("supply")
	var model: Dictionary = table._supply_state
	expect.call(not model.is_empty() and SupplyUI.mode_of(model) == "overview"
			and str(SupplyUI.summary(model).step) == "recovery",
		"补给接入 · 进入补给阶段先停部队储备恢复")
	compare.call(str(table._hud.title.text), "补给阶段", "补给接入 · 补给窗标题")
	# ① 恢复：点击结算扣一次补给站，重绘不重复扣。
	var rev0: int = table._session.revision()
	var draws0 := int(game.state.rng.drawCount)
	table._supply_recover()
	expect.call(table._session.revision() == rev0 + 1
			and int(game.state.dumps["axis:hex:05.27"].tokens) == 4
			and not game.state.units["r1"].has("internalStocks")
			and bool(game.state.get("supplyRecoveryDone", false))
			and str(SupplyUI.summary(model).step) == "check"
			and str(table._notice).contains("储备恢复"),
		"补给接入 · 恢复结算扣 4T 并进入补给检定")
	table._render()
	table._render()
	expect.call(table._session.revision() == rev0 + 1
			and int(game.state.dumps["axis:hex:05.27"].tokens) == 4
			and int(game.state.rng.drawCount) == draws0,
		"补给接入 · 重绘不重复扣恢复费不掷骰")
	var summary: Dictionary = SupplyUI.summary(model)
	expect.call(int(summary.counts.inSupply) == 1 and int(summary.counts.payable) == 2
			and int(summary.counts.attrition) == 2,
		"补给接入 · 逐单位区分有补给/可支付/需损耗")
	# ② 从待处置项定位地图，处置态同格多源不默认取第一条，改选 / 取消不扣费。
	table._supply_select_unit("r1")
	expect.call(SupplyUI.mode_of(model) == "overview" and SupplyUI.selected_hex(model) == "05.27"
			and SupplyUI.selected_unit(model) == "r1" and table._map.selected == "05.27",
		"补给接入 · 点有补给单位/判定行定位地图而不进处置")
	table._supply_select_entry("02.27")
	expect.call(SupplyUI.mode_of(model) == "dispose" and SupplyUI.selected_hex(model) == "02.27"
			and table._map.selected == "02.27"
			and table._session.revision() == rev0 + 1,
		"补给接入 · 点待处置项高亮并定位地图，定位不消耗修订")
	table._handle_cancel()
	table._pick_hex("02.27")
	expect.call(SupplyUI.mode_of(model) == "dispose" and SupplyUI.selected_hex(model) == "02.27"
			and SupplyUI.selected_source(model) == "axis:hex:05.27"
			and table._map.selected == "02.27",
		"补给接入 · 点待处置堆叠定位地图并进入处置")
	var marks: Dictionary = SupplyUI.map_marks(model)
	expect.call(marks.candidates.has("05.27") and marks.candidates.has("05.28")
			and bool(marks.marks.get("05.27", false)),
		"补给接入 · 地图高亮全部候选来源格并标出选中格")
	var rev1: int = table._session.revision()
	table._pick_hex("05.27")
	expect.call(str(table._notice).contains("2 个来源")
			and SupplyUI.selected_source(model) == "axis:hex:05.27"
			and table._session.revision() == rev1
			and int(game.state.dumps["axis:hex:05.27"].tokens) == 4,
		"补给接入 · 同格两座补给站须显式选清单且不扣费")
	table._pick_hex("05.28")
	expect.call(SupplyUI.selected_source(model) == "axis:hex:05.28"
			and table._session.revision() == rev1
			and int(game.state.dumps["axis:hex:05.28"].tokens) == 3
			and int(game.state.dumps["axis:hex:05.27"].tokens) == 4,
		"补给接入 · 地图改选另一座来源不扣费不推进修订")
	table._supply_toggle_unit("u1")
	compare.call(SupplyUI.selected_units(model), ["u1"], "补给接入 · 可勾选供养子集")
	table._handle_cancel()
	expect.call(SupplyUI.mode_of(model) == "overview" and SupplyUI.selected_hex(model) == ""
			and SupplyUI.selected_units(model).is_empty()
			and table._session.revision() == rev1
			and int(game.state.dumps["axis:hex:05.28"].tokens) == 3,
		"补给接入 · 取消处置返回总览且不扣费不撤销待办")
	# ③ 付款：来源选择与实际支付同一确认，只扣一次并移到下一项。
	table._pick_hex("02.27")
	table._pick_hex("05.28")
	var rev2: int = table._session.revision()
	table._supply_confirm()
	expect.call(table._session.revision() == rev2 + 1
			and int(game.state.dumps["axis:hex:05.28"].tokens) == 2
			and int(game.state.dumps["axis:hex:05.27"].tokens) == 4
			and int(game.state.dumps["axis:hex:05.27b"].tokens) == 3
			and str(game.state.supplyDecisions.get("02.27", "")) == "fed"
			and SupplyUI.mode_of(model) == "dispose"
			and SupplyUI.selected_hex(model) == "19.28"
			and str(table._notice).contains("下一项 → 19.28"),
		"补给接入 · 确认支付只扣所选来源一次并自动移到下一待处置项")
	var rev_feed: int = table._session.revision()
	var draws_feed := int(game.state.rng.drawCount)
	table._render()
	table._render()
	table._render()
	expect.call(table._session.revision() == rev_feed
			and int(game.state.rng.drawCount) == draws_feed
			and int(game.state.dumps["axis:hex:05.28"].tokens) == 2
			and SupplyUI.selected_hex(model) == "19.28",
		"补给接入 · 付款后重绘不重复扣费不丢下一项")
	# ④ 账本只读；打开与关闭不丢当前待办。
	table._command("supplyledger")
	expect.call(table._action == "supplyledger" and str(table._hud.title.text) == "补给账本"
			and SupplyUI.mode_of(model) == "dispose" and SupplyUI.selected_hex(model) == "19.28",
		"补给接入 · 战况补给账本只读打开且不改当前待办")
	var ledger_labels: Array = []
	_ui_labels(table._hud.content, ledger_labels)
	var ledger_text := "\n".join(PackedStringArray(ledger_labels))
	expect.call(ledger_text.contains("只读账本") and ledger_text.contains("待处理堆叠")
			and ledger_text.contains("05.27"),
		"补给接入 · 补给账本展示只读说明与库存")
	var ledger_buttons := _ui_button_texts(table._hud.actions)
	compare.call(ledger_buttons, ["返回补给阶段"], "补给接入 · 账本只提供返回入口无编辑动作")
	table._handle_cancel()
	expect.call(table._action == "supply" and SupplyUI.mode_of(model) == "dispose"
			and SupplyUI.selected_hex(model) == "19.28"
			and table._session.revision() == rev_feed
			and int(game.state.dumps["axis:hex:05.28"].tokens) == 2,
		"补给接入 · 关闭账本回到原待办且不扣费")
	# ⑤ 需损耗堆叠：接受断补掷骰，停在损耗分配；未分完不能跳阶段，重绘不重掷。
	table._supply_confirm()
	var pending: Dictionary = game.state.pending
	var rev3: int = table._session.revision()
	var draws3 := int(game.state.rng.drawCount)
	expect.call(str(pending.get("kind", "")) == "attrition" and str(pending.get("hex", "")) == "19.28"
			and int(pending.get("losses", 0)) > 0 and rev3 == rev_feed + 1
			and draws3 > draws_feed and SupplyUI.mode_of(model) == "attrition"
			and str(SupplyUI.summary(model).step) == "attrition",
		"补给接入 · 接受断补掷一次损耗骰并进入分配步骤")
	var pending_dice: Array = (pending.get("dice", []) as Array).duplicate()
	table._render()
	table._render()
	table._render()
	expect.call(table._session.revision() == rev3 and int(game.state.rng.drawCount) == draws3
			and game.state.pending.get("dice", []) == pending_dice
			and str(game.state.pending.get("hex", "")) == "19.28",
		"补给接入 · 损耗步骤重绘不重掷骰不重复结算")
	table._next_phase()
	var blocked_advance: Dictionary = table._session.dispatch({"kind": "command",
		"revision": table._session.revision(), "action": {"type": "advance"}})
	expect.call(not blocked_advance.ok
			and str(blocked_advance.get("errorCode", "")) == "smolensk:phase-pending"
			and str(game.state.phase) == Phase.SUPPLY
			and table._session.revision() == rev3,
		"补给接入 · 损耗未分配完运行时拒绝跳阶段")
	var incomplete_finish: Dictionary = SupplyUI.finish_command(model)
	expect.call(not bool(incomplete_finish.ok)
			and str(incomplete_finish.errorCode) == "supply:blocked",
		"补给接入 · 共享门禁也拒绝未分完就结束")
	table._supply_confirm()
	expect.call(table._session.revision() == rev3 and int(game.state.rng.drawCount) == draws3
			and str(table._notice).contains("尚未分配完")
			and not game.state.pending.is_empty(),
		"补给接入 · 未分完点确认不发命令不扣费不重掷")
	# 选损草稿：打开关闭账本保持草稿；分满后提交并移到下一项。
	var unit_id := str((game.state.pending.get("units", []) as Array)[0])
	var required := int(game.state.pending.get("losses", 0))
	table._supply_attrition_add(unit_id)
	expect.call(int((table._supply_state.attrition_alloc as Dictionary).get(unit_id, 0)) == 1
			and table._session.revision() == rev3 and int(game.state.rng.drawCount) == draws3,
		"补给接入 · 选损只改本地草稿不推进修订不掷骰")
	table._command("supplyledger")
	table._handle_cancel()
	expect.call(SupplyUI.mode_of(model) == "attrition"
			and int((table._supply_state.attrition_alloc as Dictionary).get(unit_id, 0)) == 1
			and game.state.pending.get("dice", []) == pending_dice
			and int(game.state.rng.drawCount) == draws3,
		"补给接入 · 账本打开关闭保留待分配骰面与选损草稿")
	var guard := 0
	while int(SupplyUI.summary(model).attrition.allocated) < required and guard < 8:
		var added: Dictionary = SupplyUI.add_loss(model, unit_id)
		if not bool(added.get("ok", false)):
			var other_units: Array = game.state.pending.get("units", [])
			var moved_alloc := false
			for raw_id: Variant in other_units:
				if str(raw_id) != unit_id and bool(SupplyUI.add_loss(model, str(raw_id)).get("ok", false)):
					moved_alloc = true
					break
			if not moved_alloc:
				break
		guard += 1
	table._supply_confirm()
	expect.call(table._session.revision() == rev3 + 1 and game.state.pending.is_empty()
			and SupplyUI.mode_of(model) == "dispose"
			and SupplyUI.selected_hex(model) == "30.30"
			and str(table._notice).contains("下一项 → 30.30"),
		"补给接入 · 合法分配损耗后落盘并移到下一项")
	# 第二处断补：继续跑完（可能无需分配），随后结束补给阶段。
	var rev4: int = table._session.revision()
	table._supply_confirm()
	if str(game.state.pending.get("kind", "")) == "attrition":
		var second_units: Array = game.state.pending.get("units", [])
		var second_required := int(game.state.pending.get("losses", 0))
		var second_guard := 0
		while int(SupplyUI.summary(model).attrition.allocated) < second_required and second_guard < 8:
			var progressed := false
			for raw_id: Variant in second_units:
				if bool(SupplyUI.add_loss(model, str(raw_id)).get("ok", false)):
					progressed = true
					break
			if not progressed:
				break
			second_guard += 1
		table._supply_confirm()
	expect.call(table._session.revision() > rev4 and game.state.pending.is_empty()
			and bool(SupplyUI.advance_summary(model).canFinish),
		"补给接入 · 第二处断补合法完成后可结束补给阶段")
	var rev_done: int = table._session.revision()
	table._render()
	table._render()
	expect.call(table._session.revision() == rev_done
			and int(SupplyUI.summary(model).advance.pendingCount) == 0,
		"补给接入 · 结束后重绘不复用旧草稿")
	table._supply_finish()
	expect.call(table._session.revision() == rev_done + 1 and str(game.state.phase) != Phase.SUPPLY,
		"补给接入 · 合法完成后结束补给阶段并进入下一阶段")
	table.free()


static func _fuel_fixture() -> RefCounted:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	if not game.advance().ok:
		return null
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.dumps["axis:hex:05.27b"] = {"side": "axis", "location": "hex",
		"hex": "05.27", "tokens": 6}
	var base: Dictionary = game.state.units["land-13"].duplicate(true)
	base["id"] = "ind-1"
	base["name"] = "Indep 1"
	base["hex"] = "05.27"
	base["formation"] = ""
	base["printedRe"] = 1.0
	game.state.units["ind-1"] = base
	var attached: Dictionary = game.state.units["land-13"].duplicate(true)
	attached["id"] = "att-1"
	attached["name"] = "Attached 1"
	attached["hex"] = "05.27"
	attached["formation"] = "9 Pz Div"
	attached["printedRe"] = 1.0
	game.state.units["att-1"] = attached
	game.clear_caches()
	return game


static func _fuel_context_labels(table: Control, hex: String, tray_id: String) -> Array:
	var previous_anchor: Callable = table._ui.anchor_provider
	table._ui.anchor_provider = Callable()
	table._context_requested(hex, tray_id)
	var labels: Array = []
	if table._context_panel != null:
		var rows: Variant = table._context_panel.get_meta("rows", null)
		if rows != null and rows is Node:
			for child: Node in (rows as Node).get_children():
				if child is Button:
					labels.append(str((child as Button).text))
	table._close_context()
	table._ui.anchor_provider = previous_anchor
	return labels


static func _fuel_three_paths_flow(expect: Callable, compare: Callable) -> void:
	var game := _fuel_fixture()
	expect.call(game != null, "燃料接入 · 真实战役夹具可用")
	if game == null:
		return
	# ① 运行时投影：只有合法方式进入菜单；来源带可付额与覆盖对象；无来源/已付状态可投影。
	compare.call(game.fuel_methods("land-13"), ["single", "formation"],
		"燃料接入 · 编队战斗单位菜单只列单单位与编队法")
	compare.call(game.fuel_methods("land-20"), ["single", "hq"],
		"燃料接入 · 指挥部菜单只列单单位与指挥部法")
	compare.call(game.fuel_methods("ind-1"), ["single"],
		"燃料接入 · 独立无编队单位只列单单位法")
	compare.call(game.fuel_methods("att-1"), ["single"],
		"燃料接入 · 单枚编队单位无同编队伙伴只列单单位法")
	compare.call(game.fuel_methods("land-19"), [],
		"燃料接入 · 非战斗运输队不出现在加油方式菜单")
	var single_proj: Dictionary = game.fuel_projection("land-13", "single")
	expect.call(bool(single_proj.ok) and int(single_proj.cost) == 1
		and str(single_proj.costLabel) == "1 T"
		and (single_proj.sources as Array).size() == 3
		and str((single_proj.sources as Array)[0].id) == "axis:hex:05.27"
		and str((single_proj.sources as Array)[1].id) == "axis:hex:05.27b"
		and (single_proj.sources as Array)[0].covered.size() == 1,
		"燃料接入 · 单单位投影给出三种可付来源与单枚覆盖")
	var formation_proj: Dictionary = game.fuel_projection("land-13", "formation")
	var form_source: Dictionary = (formation_proj.sources as Array)[0]
	var form_covered: Array = form_source.get("covered", [])
	var form_has_subject := false
	var form_has_outsider := false
	for raw_item: Variant in form_covered:
		var covered_id := str((raw_item as Dictionary).get("id", ""))
		if covered_id == "land-13":
			form_has_subject = true
		if covered_id in ["att-1", "ind-1"]:
			form_has_outsider = true
	expect.call(bool(formation_proj.ok) and int(formation_proj.cost) == 4
		and str(formation_proj.costLabel) == "4 SP"
		and not bool(formation_proj.paid)
		and str(form_source.hex) == "05.27"
		and form_covered.size() >= 2
		and form_has_subject and not form_has_outsider,
		"燃料接入 · 编队法投影按运行时算定覆盖对象")
	var hq_proj: Dictionary = game.fuel_projection("land-20", "hq")
	var hq_source: Dictionary = (hq_proj.sources as Array)[0]
	var hq_covered: Array = hq_source.get("covered", [])
	var hq_ids: Array = hq_covered.map(func(item: Dictionary) -> String: return str(item.id))
	expect.call(bool(hq_proj.ok) and int(hq_proj.cost) == 4
		and str(hq_proj.costLabel) == "4 SP"
		and (hq_proj.sources as Array).size() == 2
		and hq_ids.has("land-20") and hq_ids.has("ind-1")
		and not hq_ids.has("att-1"),
		"燃料接入 · 指挥部投影覆盖指挥部与投送距离内独立单位")
	var batch_proj: Dictionary = game.fuel_batch_projection(["land-13", "land-14"])
	expect.call(bool(batch_proj.ok) and str(batch_proj.method) == "batch"
		and int(batch_proj.cost) == 2 and str(batch_proj.costLabel) == "2 T"
		and batch_proj.targetIds == ["land-13", "land-14"]
		and (batch_proj.sources as Array).size() == 3
		and (batch_proj.sources as Array)[0].covered.size() == 2,
		"燃料接入 · 批量投影按共同足额来源与整批覆盖")
	var reaction_game := _fuel_fixture()
	reaction_game.state.phase = Phase.REACTION
	reaction_game.state.phasing = "axis"
	reaction_game.clear_caches()
	expect.call(reaction_game.fuel_methods("land-13").is_empty(),
		"燃料接入 · 非行动方在反应阶段不出现在右键加油方式")
	# ② 单单位路径：右键→只此一法窗口；地图选站/同格多源；改选/取消不扣费；付款后不可重复。
	var single_game := _fuel_fixture()
	var single_table := _built_table(single_game)
	var single_session: RefCounted = single_table._session
	var rev0: int = single_session.revision()
	var base_tokens := int(single_game.state.dumps["axis:hex:05.27"].tokens)
	var alt_tokens := int(single_game.state.dumps["axis:hex:05.27b"].tokens)
	var truck_cargo := int(single_game.state.units["land-19"].cargo)
	var menu_labels: Array = _fuel_context_labels(single_table, "03.25", "land-13")
	var land_short := ActionUI.short_name(single_game.state.units["land-13"])
	expect.call(menu_labels.has("%s · 供油 1T" % land_short)
		and menu_labels.has("%s · 编队加油 1SP" % land_short)
		and not menu_labels.has("%s · 指挥部加油 1SP" % land_short),
		"燃料接入 · 编队单位右键只列可用方式且不含指挥部法")
	single_table._open_fuel("land-13", "single")
	var single_summary: Dictionary = FuelUI.summary(single_table._fuel_state)
	expect.call(single_table._action == "fuel" and str(single_table._hud.title.text) == "供油"
		and str(single_summary.methodLabel) == "供油" and str(single_summary.costLabel) == "1 T"
		and (single_summary.sources as Array).size() == 3
		and str(single_summary.selected) == "" and str(single_summary.blocked) == "no-selection"
		and not bool(single_summary.canConfirm),
		"燃料接入 · 单单位窗专注本方式且初始不默认选来源")
	expect.call(single_table._map.payment_hexes.has("05.27")
		and single_table._map.payment_hexes.has("03.25")
		and bool(single_table._map.reach.get("05.27", false)),
		"燃料接入 · 单单位窗地图高亮候选补给格")
	single_table._pick_hex("05.27")
	var multi_notice := str(single_table._notice)
	expect.call(multi_notice.contains("2 个来源")
		and FuelUI.selected_source(single_table._fuel_state) == ""
		and single_session.revision() == rev0,
		"燃料接入 · 点同格多源不默认取第一条且不改修订")
	single_table._fuel_select_source("land-19")
	single_summary = FuelUI.summary(single_table._fuel_state)
	expect.call(FuelUI.selected_source(single_table._fuel_state) == "land-19"
		and int(single_summary.afterTokens) == truck_cargo - 1
		and str(single_summary.selectedLabel).contains("Truck")
		and bool(single_summary.canConfirm),
		"燃料接入 · 改选编队卡车来源同步余额")
	single_table._fuel_select_source("axis:hex:05.27b")
	single_summary = FuelUI.summary(single_table._fuel_state)
	expect.call(FuelUI.selected_source(single_table._fuel_state) == "axis:hex:05.27b"
		and int(single_summary.afterTokens) == alt_tokens - 1
		and str(single_summary.selectedLabel).contains("#2")
		and bool(single_table._map.payment_hexes.get("05.27", false)),
		"燃料接入 · 改选同格第二份来源同步余额与地图选中")
	single_table._dismiss()
	expect.call(single_table._fuel_state.is_empty() and str(single_table._action) == ""
		and single_session.revision() == rev0
		and int(single_game.state.dumps["axis:hex:05.27"].tokens) == base_tokens
		and int(single_game.state.dumps["axis:hex:05.27b"].tokens) == alt_tokens
		and int(single_game.state.units["land-19"].cargo) == truck_cargo
		and not bool(single_game.state.units["land-13"].fueled),
		"燃料接入 · 付款前取消不扣费不消耗修订")
	single_table._open_fuel("land-13", "single")
	single_table._fuel_select_source("axis:hex:05.27b")
	single_table._confirm_fuel_pay()
	expect.call(single_session.revision() == rev0 + 1
		and int(single_game.state.dumps["axis:hex:05.27b"].tokens) == alt_tokens - 1
		and int(single_game.state.dumps["axis:hex:05.27"].tokens) == base_tokens
		and int(single_game.state.units["land-19"].cargo) == truck_cargo
		and bool(single_game.state.units["land-13"].fueled)
		and str(single_game.state.units["land-13"].get("fueledPhase", "")) != ""
		and single_table._fuel_state.is_empty() and str(single_table._action) == "unit",
		"燃料接入 · 单单位确认只扣精确选中的来源并加阶段油标")
	expect.call(single_game.fuel_methods("land-13").is_empty(),
		"燃料接入 · 单单位付款后右键不再出加油方式")
	single_table._confirm_fuel_pay()
	var repeat_single: Dictionary = single_session.dispatch({"kind": "command",
		"revision": single_session.revision(),
		"action": {"type": "fuel", "method": "single", "unitId": "land-13",
			"source": "axis:hex:05.27b"}})
	expect.call(single_session.revision() == rev0 + 1
		and not repeat_single.ok
		and int(single_game.state.dumps["axis:hex:05.27b"].tokens) == alt_tokens - 1,
		"燃料接入 · 单单位付款后重复确认/重复命令都不再扣费")
	expect.call(single_session.undo() and int(single_game.state.dumps["axis:hex:05.27b"].tokens) == alt_tokens
		and not bool(single_game.state.units["land-13"].fueled),
		"燃料接入 · 撤回恢复单单位油料与油标")
	single_table.free()
	# ③ 编队路径：右键→编队法窗；地图/清单改选同步覆盖与余额；确认覆盖整个编队。
	var form_game := _fuel_fixture()
	var form_table := _built_table(form_game)
	var form_session: RefCounted = form_table._session
	var form_rev: int = form_session.revision()
	var d1_before := int(form_game.state.dumps["axis:hex:05.27"].tokens)
	var d2_before := int(form_game.state.dumps["axis:hex:05.27b"].tokens)
	var truck_before := int(form_game.state.units["land-19"].cargo)
	form_table._open_fuel("land-13", "formation")
	var form_summary: Dictionary = FuelUI.summary(form_table._fuel_state)
	expect.call(form_table._action == "fuel" and str(form_table._hud.title.text) == "编队加油"
		and str(form_summary.methodLabel) == "编队加油"
		and str(form_summary.rule) == "12.5c"
		and str(form_summary.costLabel) == "4 SP"
		and (form_summary.sources as Array).size() == 3
		and str(form_summary.selected) == "",
		"燃料接入 · 编队法窗专注编队方式与 1SP 费用")
	form_table._pick_hex("05.27")
	expect.call(str(form_table._notice).contains("2 个来源")
		and FuelUI.selected_source(form_table._fuel_state) == "",
		"燃料接入 · 编队法点同格多源要求显式选择")
	form_table._fuel_select_source("axis:hex:05.27")
	form_summary = FuelUI.summary(form_table._fuel_state)
	var cov_count := int(form_summary.coverageCount)
	expect.call(cov_count >= 2 and int(form_summary.afterTokens) == d1_before - 4
		and str(form_summary.coverageLabel).contains("Ge 12.Pz")
		and str(form_summary.selectedLabel).contains("#1"),
		"燃料接入 · 编队法选中来源显示覆盖名单与付后余额")
	form_table._fuel_select_source("axis:hex:05.27b")
	form_summary = FuelUI.summary(form_table._fuel_state)
	expect.call(FuelUI.selected_source(form_table._fuel_state) == "axis:hex:05.27b"
		and int(form_summary.afterTokens) == d2_before - 4
		and int(form_summary.coverageCount) == cov_count
		and form_session.revision() == form_rev,
		"燃料接入 · 编队法改选同格来源同步余额且不扣费")
	form_table._confirm_fuel_pay()
	var all_bulk := true
	for raw_item: Variant in form_covered:
		var covered_id := str((raw_item as Dictionary).get("id", ""))
		var member: Dictionary = form_game.state.units.get(covered_id, {})
		if str(member.get("bulkFuel", "")) != "formation" or not bool(member.get("fueled", false)):
			all_bulk = false
	expect.call(form_session.revision() == form_rev + 1
		and int(form_game.state.dumps["axis:hex:05.27b"].tokens) == d2_before - 4
		and int(form_game.state.dumps["axis:hex:05.27"].tokens) == d1_before
		and int(form_game.state.units["land-19"].cargo) == truck_before
		and all_bulk
		and not bool(form_game.state.units["att-1"].fueled)
		and form_table._fuel_state.is_empty() and str(form_table._action) == "unit",
		"燃料接入 · 编队法一次扣 1SP 并给覆盖内整编队加编队油标")
	expect.call(form_game.fuel_methods("land-13").is_empty(),
		"燃料接入 · 编队法付款后右键不再提供加油方式")
	var repeat_formation: Dictionary = form_session.dispatch({"kind": "command",
		"revision": form_session.revision(),
		"action": {"type": "fuel", "method": "formation", "unitId": "land-13",
			"source": "axis:hex:05.27b"}})
	expect.call(not repeat_formation.ok
		and int(form_game.state.dumps["axis:hex:05.27b"].tokens) == d2_before - 4,
		"燃料接入 · 编队法付款后重复命令被拒且不扣费")
	form_table._open_fuel("land-13", "formation")
	var paid_form: Dictionary = FuelUI.summary(form_table._fuel_state)
	expect.call(not form_table._fuel_state.is_empty() and bool(paid_form.paid)
		and not bool(paid_form.canConfirm) and str(form_table._hud.title.text) == "编队加油",
		"燃料接入 · 已付编队再次打开共享窗只显示已付款状态")
	form_table._dismiss()
	form_table.free()
	# ④ 指挥部路径：右键→指挥部法窗；只覆盖独立单位；改选/确认与重复支付。
	var hq_game := _fuel_fixture()
	var hq_table := _built_table(hq_game)
	var hq_session: RefCounted = hq_table._session
	var hq_rev: int = hq_session.revision()
	var hq_labels: Array = _fuel_context_labels(hq_table, "05.27", "land-20")
	var hq_short := ActionUI.short_name(hq_game.state.units["land-20"])
	expect.call(hq_labels.has("%s · 供油 1T" % hq_short)
		and hq_labels.has("%s · 指挥部加油 1SP" % hq_short)
		and not hq_labels.has("%s · 编队加油 1SP" % hq_short),
		"燃料接入 · 指挥部右键只列单单位与指挥部法")
	var hq_d1 := int(hq_game.state.dumps["axis:hex:05.27"].tokens)
	var hq_d2 := int(hq_game.state.dumps["axis:hex:05.27b"].tokens)
	hq_table._open_fuel("land-20", "hq")
	var hq_summary: Dictionary = FuelUI.summary(hq_table._fuel_state)
	expect.call(hq_table._action == "fuel" and str(hq_table._hud.title.text) == "指挥部加油"
		and str(hq_summary.methodLabel) == "指挥部加油"
		and str(hq_summary.costLabel) == "4 SP"
		and (hq_summary.sources as Array).size() == 2
		and str(hq_summary.selected) == "",
		"燃料接入 · 指挥部法窗专注指挥部方式与 1SP 费用")
	hq_table._pick_hex("05.27")
	expect.call(str(hq_table._notice).contains("2 个来源")
		and FuelUI.selected_source(hq_table._fuel_state) == "",
		"燃料接入 · 指挥部法同格双站要求显式选择")
	hq_table._fuel_select_source("axis:hex:05.27b")
	hq_summary = FuelUI.summary(hq_table._fuel_state)
	var hq_cov_label := str(hq_summary.coverageLabel)
	expect.call(str(hq_summary.selectedLabel).contains("#2")
		and int(hq_summary.afterTokens) == hq_d2 - 4
		and hq_cov_label.contains("Indep 1")
		and hq_cov_label.contains("Ge HQ 39th Corps")
		and not hq_cov_label.contains("Attached 1"),
		"燃料接入 · 指挥部覆盖预览含独立单位且不含编队单位")
	hq_table._fuel_select_source("axis:hex:05.27")
	hq_summary = FuelUI.summary(hq_table._fuel_state)
	expect.call(str(hq_summary.selectedLabel).contains("#1")
		and int(hq_summary.afterTokens) == hq_d1 - 4
		and hq_session.revision() == hq_rev,
		"燃料接入 · 指挥部法改选来源同步余额且不扣费")
	hq_table._confirm_fuel_pay()
	expect.call(hq_session.revision() == hq_rev + 1
		and int(hq_game.state.dumps["axis:hex:05.27"].tokens) == hq_d1 - 4
		and int(hq_game.state.dumps["axis:hex:05.27b"].tokens) == hq_d2
		and bool(hq_game.state.units["land-20"].fueled)
		and bool(hq_game.state.units["land-20"].hqFuelPaid)
		and bool(hq_game.state.units["ind-1"].fueled)
		and not bool(hq_game.state.units["att-1"].fueled)
		and hq_table._fuel_state.is_empty() and str(hq_table._action) == "unit",
		"燃料接入 · 指挥部付款覆盖指挥部及独立单位且不覆盖编队单位")
	expect.call(hq_game.fuel_methods("land-20").is_empty()
		and hq_game.fuel_methods("ind-1").is_empty()
		and hq_game.fuel_methods("att-1") == ["single"],
		"燃料接入 · 指挥部付款后仅未覆盖的编队单位仍需单单位法")
	var repeat_hq: Dictionary = hq_session.dispatch({"kind": "command",
		"revision": hq_session.revision(),
		"action": {"type": "fuel", "method": "hq", "unitId": "land-20",
			"source": "axis:hex:05.27"}})
	expect.call(not repeat_hq.ok
		and int(hq_game.state.dumps["axis:hex:05.27"].tokens) == hq_d1 - 4,
		"燃料接入 · 指挥部付款后重复命令被拒且不扣费")
	hq_table.free()
	# ⑤ 批量入口与已有撤销：逐枚供油列表/共同来源/同格多源/确认扣费/撤回恢复。
	var batch_game := _fuel_fixture()
	var batch_table := _built_table(batch_game)
	var batch_session: RefCounted = batch_table._session
	var batch_rev: int = batch_session.revision()
	batch_table._march = ["land-13", "land-14"]
	batch_table._unit_id = "land-13"
	batch_table._inspect_id = "land-13"
	batch_table._supply_selected()
	expect.call(batch_table._action == "fuel" and not batch_table._fuel_state.is_empty()
		and str(FuelUI.method_of(batch_table._fuel_state)) == "batch"
		and str(FuelUI.summary(batch_table._fuel_state).methodLabel) == "批量供油",
		"燃料接入 · 多选逐枚供油打开批量共享窗")
	var batch_summary: Dictionary = FuelUI.summary(batch_table._fuel_state)
	expect.call(str(batch_summary.costLabel) == "2 T" and int(batch_summary.coverageCount) == 0
		and (batch_summary.targets as Array).size() == 2
		and (batch_summary.sources as Array).size() == 3
		and str(batch_summary.selected) == "",
		"燃料接入 · 批量窗按两枚计 2T 并列出共同足额来源")
	batch_table._pick_hex("03.25")
	expect.call(FuelUI.selected_source(batch_table._fuel_state) == "land-19"
		and int(FuelUI.summary(batch_table._fuel_state).afterTokens)
			== int(batch_game.state.units["land-19"].cargo) - 2,
		"燃料接入 · 批量窗点单站格直接选定并显示整批余额")
	batch_table._fuel_select_source("axis:hex:05.27b")
	expect.call(FuelUI.selected_source(batch_table._fuel_state) == "axis:hex:05.27b"
		and int(FuelUI.summary(batch_table._fuel_state).coverageCount) == 2,
		"燃料接入 · 批量窗改选后整批覆盖与余额同步")
	batch_table._dismiss()
	expect.call(batch_table._fuel_state.is_empty() and batch_session.revision() == batch_rev
		and str(batch_game.state.units["land-13"].get("fueledPhase", "")) == ""
		and not bool(batch_game.state.units["land-13"].fueled),
		"燃料接入 · 批量窗取消不扣费")
	batch_table._open_batch_fuel(["land-13", "land-14"])
	batch_table._fuel_select_source("axis:hex:05.27")
	batch_table._confirm_fuel_pay()
	expect.call(batch_session.revision() == batch_rev + 1
		and int(batch_game.state.dumps["axis:hex:05.27"].tokens) == 18
		and bool(batch_game.state.units["land-13"].fueled)
		and bool(batch_game.state.units["land-14"].fueled)
		and str(batch_game.state.units["land-13"].get("fueledPhase", "")) != ""
		and batch_table._fuel_state.is_empty() and str(batch_table._action) == "unit",
		"燃料接入 · 批量确认一次扣 2T 并给两枚加单阶段油标")
	expect.call(batch_session.undo() and int(batch_game.state.dumps["axis:hex:05.27"].tokens) == 20
		and not bool(batch_game.state.units["land-13"].fueled)
		and not bool(batch_game.state.units["land-14"].fueled),
		"燃料接入 · 批量供油撤回恢复库存与两枚油标")
	batch_table.free()


static func _barrage_fixture() -> RefCounted:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		return null
	var game: RefCounted = loaded.value
	if game.state.phase == Phase.AIRCRAFT_REFIT:
		if not game.advance().ok:
			return null
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.COMBAT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.dumps["axis:hex:05.27b"] = {"side": "axis", "location": "hex",
		"hex": "05.27", "tokens": 6}
	var target: Dictionary = game.state.units["land-0"]
	target["hex"] = "11.32"
	var mate: Dictionary = target.duplicate(true)
	mate["id"] = "sov-2"
	mate["name"] = "Ru 2nd"
	mate["steps"] = 2
	mate["printedSteps"] = 2
	mate["stepsLost"] = 0
	game.state.units["sov-2"] = mate
	game.state.airBases.append({"side": "soviet", "kind": "hex", "hex": "12.31", "level": 2})
	game.state.units["enemy-plane"] = {"id": "enemy-plane", "definitionId": "",
		"name": "Enemy Plane", "kind": "aircraft", "side": "soviet", "hex": "12.31",
		"active": true, "steps": 2, "stepsLost": 0, "printedSteps": 2}
	game.clear_caches()
	return game


static func _rng_for_roll(faces: Array) -> Dictionary:
	for seed: int in range(1, 500):
		var rng: Dictionary = Rng.create_rng_state(seed)
		var rolled: Dictionary = Rng.roll_dice(rng, faces.size())
		if rolled.ok and rolled.value.value.faces == faces:
			return rng
	return Rng.create_rng_state(1)


static func _barrage_ui_flow(expect: Callable, compare: Callable) -> void:
	var game := _barrage_fixture()
	expect.call(game != null, "炮击接入 · 真实战役夹具可用")
	if game == null:
		return
	# ① 入口、选子与取消：只有本作炮兵候选；选/取消改清单；取消整次不付款；重复单位/目标按运行时反馈。
	var aircraft_id := ""
	var candidates_no_air := true
	for raw_id: Variant in game.state.units:
		var item: Dictionary = game.state.units[raw_id]
		if str(item.get("kind", "")) == "aircraft" and aircraft_id == "":
			aircraft_id = str(item.get("id", ""))
	for unit: Dictionary in game.artillery_candidates():
		if str(unit.get("kind", "")) == "aircraft":
			candidates_no_air = false
	expect.call(game.barrage_target_kinds().has("combat-units")
		and game.barrage_target_kinds().has("airbase")
		and not game.barrage_target_kinds().has("port") and candidates_no_air
		and aircraft_id != "",
		"炮击接入 · 目标类别由运行时注入且候选只含地面炮兵（不含空军）")
	var dup_preview: Dictionary = game.artillery_barrage_preview(["land-28", "land-28"], "11.32", {})
	expect.call(not dup_preview.ok and str(dup_preview.errorCode) == "smolensk:barrage-battery"
		and str(dup_preview.errorMessage).contains("重复"),
		"炮击接入 · 重复参炸单位由运行时拒绝并反馈")
	var table := _built_table(game)
	var session: RefCounted = table._session
	var rev0: int = session.revision()
	var tokens_a := int(game.state.dumps["axis:hex:05.27"].tokens)
	var tokens_b := int(game.state.dumps["axis:hex:05.27b"].tokens)
	table._start_barrage(aircraft_id)
	expect.call(table._barrage_state.is_empty() and str(table._notice).contains("不能执行炮击"),
		"炮击接入 · 空军单位不能从普通炮兵窗发起炮击")
	table._start_barrage("land-28")
	expect.call(table._action == "barrage" and not table._barrage_state.is_empty()
		and str(BarrageUI.stage_of(table._barrage_state)) == "select"
		and BarrageUI.selected_ids(table._barrage_state) == ["land-28"]
		and str(table._hud.title.text) == "炮兵炮击"
		and bool(table._map.reach.get("11.32", false)),
		"炮击接入 · 选中一门炮并在地图高亮合法目标格")
	table._toggle_barrage("land-18")
	expect.call(BarrageUI.selected_ids(table._barrage_state) == ["land-28", "land-18"]
		and int(BarrageUI.summary(table._barrage_state).selectedCount) == 2,
		"炮击接入 · 未宣布时加选一门炮清单同步变化")
	table._toggle_barrage("land-18")
	table._toggle_barrage("land-28")
	expect.call(BarrageUI.selected_ids(table._barrage_state) == [],
		"炮击接入 · 取消选中的炮清单同步清空")
	table._pick_hex("11.32")
	expect.call(not BarrageUI.is_declared(table._barrage_state)
		and str(table._notice).contains("先选择参炸单位"),
		"炮击接入 · 清单为空时不能宣布目标")
	table._toggle_barrage("land-28")
	table._dismiss()
	expect.call(table._barrage_state.is_empty() and str(table._action) == ""
		and session.revision() == rev0
		and int(game.state.dumps["axis:hex:05.27"].tokens) == tokens_a
		and int(game.state.dumps["axis:hex:05.27b"].tokens) == tokens_b
		and not game.state.spent.has("land-28") and game.state.barraged.is_empty(),
		"炮击接入 · 取消整次选择不付款不占额")
	# ② 宣布后同窗进入付款并锁定：地图点其他格不改写目标；来源/同格多源/弹药档同窗切换。
	table._start_barrage("land-28")
	table._pick_hex("11.32")
	var declared_summary: Dictionary = BarrageUI.summary(table._barrage_state)
	expect.call(table._action == "barrage" and BarrageUI.is_declared(table._barrage_state)
		and BarrageUI.target_of(table._barrage_state) == "11.32"
		and str(table._hud.title.text) == "炮兵炮击" and bool(declared_summary.declared)
		and str(declared_summary.stage) == "pay" and not bool(declared_summary.canFire)
		and str(declared_summary.blocked) == "no-selection"
		and bool(table._map.payment_hexes.has("05.27"))
		and bool(table._map.payment_hexes.has("10.29")),
		"炮击接入 · 宣布后同窗进入付款并高亮候选补给站")
	table._toggle_barrage("land-18")
	table._choose_barrage_kind("airbase")
	table._pick_hex("12.31")
	expect.call(table._action == "barrage"
		and BarrageUI.selected_ids(table._barrage_state) == ["land-28"]
		and BarrageUI.target_kind_of(table._barrage_state) == "combat-units"
		and BarrageUI.target_of(table._barrage_state) == "11.32"
		and str(table._notice).contains("锁定"),
		"炮击接入 · 宣布后改参炸单位/类别/点其他目标格均不能改写")
	table._pick_hex("05.27")
	expect.call(str(table._notice).contains("2 个来源")
		and BarrageUI.selected_source(table._barrage_state) == ""
		and BarrageUI.target_of(table._barrage_state) == "11.32",
		"炮击接入 · 同格双补给站不默认取第一条且不改目标")
	table._choose_barrage_source("axis:hex:05.27b")
	var source_summary: Dictionary = BarrageUI.summary(table._barrage_state)
	expect.call(BarrageUI.selected_source(table._barrage_state) == "axis:hex:05.27b"
		and str(source_summary.sourceChosen) == "axis:hex:05.27b"
		and bool(table._map.payment_hexes.get("05.27", false)),
		"炮击接入 · 清单可精确选定同格第二份来源并更新地图高亮")
	table._pick_hex("10.29")
	expect.call(BarrageUI.selected_source(table._barrage_state) == "land-29"
		and bool(table._map.payment_hexes.get("10.29", false))
		and not bool(table._map.payment_hexes.get("05.27", true)),
		"炮击接入 · 点地图单站格切换付款来源")
	table._choose_barrage_shells("1")
	var shell_summary: Dictionary = BarrageUI.summary(table._barrage_state)
	expect.call(int(shell_summary.shells) == 1 and int(shell_summary.remaining) == 1
		and BarrageUI.selected_source(table._barrage_state) == "land-29"
		and int(table._session.revision()) == rev0,
		"炮击接入 · 改弹药缓存档同步剩余费用并保留合法来源")
	table._choose_barrage_shells("2")
	var free_summary: Dictionary = BarrageUI.summary(table._barrage_state)
	expect.call(int(free_summary.remaining) == 0 and bool(free_summary.canFire)
		and BarrageUI.map_marks(table._barrage_state).is_empty(),
		"炮击接入 · 弹药缓存抵满后无需来源即可开火")
	table._pick_hex("12.31")
	expect.call(BarrageUI.target_of(table._barrage_state) == "11.32"
		and str(table._notice).contains("目标已锁定"),
		"炮击接入 · 免费档点击地图仍不能改写已宣布目标")
	table._choose_barrage_shells("0")
	table._choose_barrage_source("axis:hex:05.27b")
	# 过期选择：运行时状态漂移后刷新失败只标失效，不改写目标；再次投影可恢复。
	var key: String = str(game._barrage_hex_key("11.32"))
	game.state.barraged[key] = true
	game.clear_caches()
	table._barrage_refresh_projection()
	var stale_summary: Dictionary = BarrageUI.summary(table._barrage_state)
	expect.call(bool(stale_summary.stale) and str(table._notice).contains("已轰炸")
		and BarrageUI.target_of(table._barrage_state) == "11.32"
		and bool(table._action == "barrage"),
		"炮击接入 · 过期配置刷新失败只标失效且保留已宣布目标")
	table._pick_hex("12.31")
	expect.call(BarrageUI.target_of(table._barrage_state) == "11.32"
		and str(table._notice).contains("已轰炸"),
		"炮击接入 · 失效状态下点击地图仍不能改写目标")
	game.state.barraged.erase(key)
	game.clear_caches()
	table._barrage_refresh_projection()
	expect.call(not bool(BarrageUI.summary(table._barrage_state).stale)
		and BarrageUI.target_of(table._barrage_state) == "11.32"
		and str(BarrageUI.summary(table._barrage_state).blocked) == "no-selection",
		"炮击接入 · 恢复投影后目标保持且可继续选源")
	table._dismiss()
	expect.call(table._barrage_state.is_empty() and str(table._action) == ""
		and table._session.revision() == rev0
		and int(game.state.dumps["axis:hex:05.27"].tokens) == tokens_a,
		"炮击接入 · 宣布后开火前取消仍不扣费")
	table.free()
	# ③ 开火与目标方选损：真实掷骰出步损→挂起目标方分配→选不足拒绝→只结算一次；重复目标由运行时拒。
	var loss_game := _barrage_fixture()
	var loss_table := _built_table(loss_game)
	var loss_session: RefCounted = loss_table._session
	var loss_dump_before := int(loss_game.state.dumps["axis:hex:05.27"].tokens)
	var loss_rev: int = loss_session.revision()
	loss_table._start_barrage("land-28")
	loss_table._pick_hex("11.32")
	loss_table._choose_barrage_source("axis:hex:05.27")
	loss_game.state.rng = _rng_for_roll([6, 6])
	loss_table._barrage_fire()
	var loss_pending: Dictionary = loss_game.state.pending
	expect.call(loss_session.revision() == loss_rev + 1
		and str(loss_pending.get("kind", "")) == "barrage-losses"
		and str(loss_pending.get("side", "")) == "soviet"
		and str(loss_pending.get("target", "")) == "11.32"
		and loss_game.state.barraged.has(loss_game._barrage_hex_key("11.32"))
		and loss_game.state.spent.has("land-28")
		and int(loss_game.state.dumps["axis:hex:05.27"].tokens) == loss_dump_before - 3
		and loss_table._barrage_state.is_empty() and str(loss_table._action) == ""
		and not loss_table._barrage_loss_state.is_empty()
		and str(loss_table._hud.title.text) == "炮击损失",
		"炮击接入 · 战斗单位目标开火扣费并挂起目标方步损窗（不同时显示炮兵窗）")
	var loss_summary: Dictionary = BarrageUI.loss_summary(loss_table._barrage_loss_state)
	expect.call(int(loss_summary.required) == 1 and str(loss_summary.side) == "soviet"
		and int((loss_summary.units as Array).size()) == 2
		and not bool(loss_summary.canConfirm),
		"炮击接入 · 目标方选损候选来自目标格敌方战斗单位且未分不可确认")
	var wrong_side: Dictionary = loss_game.barrage_allocate_losses([
		{"unitId": "land-0", "steps": 1}], "axis")
	expect.call(not wrong_side.ok and not loss_game.state.pending.is_empty(),
		"炮击接入 · 非目标方运行时分损被拒且挂起保留")
	var rev_before_loss: int = loss_session.revision()
	var confirm_early: Dictionary = loss_session.dispatch({"kind": "command",
		"revision": loss_session.revision(),
		"action": {"type": "barrage-allocate", "losses": [], "side": "soviet"}})
	expect.call(not confirm_early.ok and loss_session.revision() == rev_before_loss
		and not loss_game.state.pending.is_empty(),
		"炮击接入 · 未分满前直接提交被运行时拒绝且不结算")
	loss_table._confirm_barrage_loss()
	expect.call(loss_session.revision() == rev_before_loss
		and str(loss_table._notice).contains("还需分配")
		and not loss_game.state.pending.is_empty(),
		"炮击接入 · 选损未分满时确认按钮被共享模型拒绝")
	loss_table._add_barrage_loss("sov-2")
	expect.call(bool(BarrageUI.loss_summary(loss_table._barrage_loss_state).canConfirm)
		and int(BarrageUI.loss_summary(loss_table._barrage_loss_state).used) == 1,
		"炮击接入 · 逐点分配步损达到要求后可确认")
	loss_table._add_barrage_loss("land-0")
	expect.call(int(BarrageUI.loss_summary(loss_table._barrage_loss_state).used) == 1
		and str(loss_table._notice).contains("分足"),
		"炮击接入 · 分满后不能再加损")
	loss_table._clear_barrage_loss()
	expect.call(int(BarrageUI.loss_summary(loss_table._barrage_loss_state).used) == 0,
		"炮击接入 · 清空选损草稿")
	loss_table._add_barrage_loss("sov-2")
	var sov_before: int = int(loss_game.state.units["sov-2"].steps)
	var land_before: int = int(loss_game.state.units["land-0"].steps)
	loss_table._confirm_barrage_loss()
	var settled_rev: int = loss_session.revision()
	var sov_after: int = int(loss_game.state.units["sov-2"].steps) \
		if loss_game.state.units.has("sov-2") else 0
	expect.call(settled_rev == rev_before_loss + 1
		and loss_game.state.pending.is_empty()
		and sov_after == sov_before - 1
		and int(loss_game.state.units["land-0"].steps) == land_before
		and loss_table._barrage_loss_state.is_empty()
		and str(loss_table._hud.tag.text) != "炮击损失",
		"炮击接入 · 目标方足额确认只结算一次并落步损")
	loss_table._confirm_barrage_loss()
	expect.call(loss_session.revision() == settled_rev
		and int(loss_game.state.units["sov-2"].steps) == sov_after,
		"炮击接入 · 结算完成后重复确认不再结算")
	var repeat_target: Dictionary = loss_game.artillery_barrage_preview(["land-28"], "11.32", {})
	expect.call(not repeat_target.ok and str(repeat_target.errorCode) == "smolensk:barrage-hex",
		"炮击接入 · 重复目标格由运行时账本拒绝")
	loss_table.free()
	# ④ 设施目标（空军基地）：投影给基地说明、开火走设施结果、不进入选损窗。
	var fac_game := _barrage_fixture()
	var fac_table := _built_table(fac_game)
	var fac_session: RefCounted = fac_table._session
	var fac_rev: int = fac_session.revision()
	var fac_tokens := int(fac_game.state.dumps["axis:hex:05.27"].tokens)
	fac_table._start_barrage("land-28")
	fac_table._choose_barrage_kind("airbase")
	expect.call(BarrageUI.target_kind_of(fac_table._barrage_state) == "airbase"
		and bool(fac_table._map.reach.get("12.31", false)),
		"炮击接入 · 切设施目标后地图只高亮敌方空军基地")
	fac_table._pick_hex("12.31")
	var fac_summary: Dictionary = BarrageUI.summary(fac_table._barrage_state)
	expect.call(BarrageUI.is_declared(fac_table._barrage_state)
		and bool(fac_summary.preview.get("facility", false))
		and str((fac_summary.projection as Dictionary).get("baseText", "")) == "2 级"
		and int(fac_summary.cost) == 2,
		"炮击接入 · 设施目标投影给基地等级与设施表费用")
	fac_table._choose_barrage_source("axis:hex:05.27")
	fac_game.state.rng = _rng_for_roll([6])
	fac_table._barrage_fire()
	var fac_base_level := 0
	for base: Dictionary in fac_game.state.airBases:
		if str(base.get("hex", "")) == "12.31" and str(base.get("side", "")) == "soviet":
			fac_base_level = int(base.get("level", 0))
	expect.call(fac_session.revision() == fac_rev + 1
		and fac_game.state.pending.is_empty()
		and int(fac_game.state.dumps["axis:hex:05.27"].tokens) == fac_tokens - 2
		and fac_base_level == 1 and fac_table._barrage_state.is_empty()
		and fac_table._barrage_loss_state.is_empty()
		and str(fac_table._notice).contains("12.31"),
		"炮击接入 · 设施目标结算扣费并降基地等级，不进入步损窗")
	fac_table.free()
	# ⑤ 空军轰炸结果只出现在所属空军任务，普通炮兵窗不混入空军操作。
	var air_game := _air_fixture("ground_only")
	var air_bind := _air_table(air_game)
	var air_table: Control = air_bind.table
	var air_session: RefCounted = air_bind.session
	air_table._ui = ActionUI.new(air_table._hud, ThemeDB.fallback_font, Callable(), null, Callable())
	var seg_to_barrage: Dictionary = air_session.dispatch({"kind": "command",
		"revision": air_session.revision(), "action": {"type": "air-segment", "segment": "barrage"}})
	expect.call(seg_to_barrage.ok and air_game.air_segment() == "barrage",
		"炮击接入 · 空军任务切换到轰炸环节")
	air_table._open_air("19.28", "barrage")
	air_table._toggle_air("pb1")
	air_table._confirm_air()
	var air_begin_flow: Dictionary = air_game.air_mission_flow()
	expect.call(air_table._action == "air" and not air_begin_flow.is_empty()
		and air_table._barrage_state.is_empty(),
		"炮击接入 · 空军轰炸走所属任务而非炮兵窗")
	air_table._air_flow_settle()
	var air_flow: Dictionary = air_game.air_mission_flow()
	var air_outcome: Dictionary = air_flow.get("outcome", {}) \
		if air_flow.get("outcome", {}) is Dictionary else {}
	var air_lines: Array = AirUI.outcome_lines(air_flow)
	expect.call(str(air_flow.get("step", "")) == "returnToBase"
		and str(air_outcome.get("code", "")) != ""
		and not air_lines.is_empty()
		and air_table._barrage_state.is_empty()
		and air_table._barrage_loss_state.is_empty()
		and str(air_table._action) == "air",
		"炮击接入 · 航空轰炸结果留在所属任务流与结果行，不进入炮兵窗")
	air_table.free()


static func _source_guards(expect: Callable) -> void:
	var table := FileAccess.get_file_as_string("res://works/smolensk/view/table.gd")
	var shell := FileAccess.get_file_as_string("res://scripts/view/series_ui/series_shell.gd")
	expect.call(table.contains("SetupUI.group_aircraft") and table.contains("本栏没有飞机"),
		"接入守卫 · 初设窗走共享飞机四态分组且空段不摆空按钮")
	expect.call(table.contains("CombatUI.after_terrain_confirmed") and table.contains("CombatUI.first_decision"),
		"接入守卫 · 战斗确认地形后自动滚骰并只停决策点")
	expect.call(table.contains("MoveUI.window_actions") and table.contains("_session.undo_step()"),
		"接入守卫 · 移动窗接共享撤销一步与暂停")
	expect.call(table.contains("func _stop_moving_member")
		and table.contains("_stop_moving_member(id)") and table.contains("_stop_moving_member.bind(id)"),
		"接入守卫 · 地图与底栏共用单枚停车入口")
	expect.call(not table.contains('_add_action("结束移动"'), "接入守卫 · 不设独立结束移动键")
	expect.call(table.contains('_add_action("撤销一步"') and table.contains('_add_action("暂停"'),
		"接入守卫 · 移动窗按需提供撤销一步与运输点暂停")
	expect.call(table.contains("setupFixed") and table.contains("固定不可调整"),
		"接入守卫 · 固定初设在初设窗与运行时均不可误动")
	expect.call(table.contains("MatchHost.new") and table.contains("set_task_window"),
		"接入守卫 · 斯摩棱斯克接入公共宿主契约")
	expect.call(table.contains("AirUI.menu_items") and table.contains("AirUI.step_view")
		and table.contains("AirUI.report_lines") and table.contains("AirUI.interception_view")
		and table.contains("AirUI.return_rows") and table.contains("AirUI.return_command")
		and table.contains("AirUI.selection_summary") and table.contains("AirUI.announce_command"),
		"接入守卫 · 空军任务菜单/分步/报告/拦截/返航走共享模型")
	expect.call(not table.contains("_set_air_kind") and not table.contains("_air_intercept()"),
		"接入守卫 · 空军窗不再窗内切任务类型或预置独立拦截按钮")
	expect.call(table.contains("air_menu_kinds") and table.contains("_air_flow_map_click")
		and table.contains("_air_selection_map_click") and table.contains("_sync_air_return_state")
		and table.contains("进入轰炸环节（10.0）") and table.contains("返回移动环节")
		and table.contains("air-segment-toggle"),
		"接入守卫 · 右键按环节列任务、宣布后地图点击不改写任务且战况菜单可切环节")
	expect.call(table.contains("AirUI.continue_command") and table.contains("AirUI.settle_command")
		and table.contains("AirUI.return_command") and table.contains("AirUI.interception_command")
		and table.contains("_open_air_transfer") and table.contains("air_menu_kinds"),
		"接入守卫 · 斯摩棱斯克接分步命令与转场专用入口")
	var air_session_src := FileAccess.get_file_as_string("res://scripts/session/match_session.gd")
	expect.call(air_session_src.contains("air-mission-begin") and air_session_src.contains("air-mission-continue")
		and air_session_src.contains("air-mission-settle") and air_session_src.contains("air-mission-return")
		and air_session_src.contains("air-segment"),
		"接入守卫 · 会话接入空军分步命令与环节切换")
	var air_flow_src := FileAccess.get_file_as_string("res://scripts/rules/series/actions/air_mission_flow.gd")
	expect.call(air_flow_src.contains("MOVEMENT_KINDS") and air_flow_src.contains("BARRAGE_KINDS")
		and air_flow_src.contains("combat_preview") and air_flow_src.contains("resolve_air_combat"),
		"接入守卫 · 规则层提供分环节任务种类与空战逐轮结算")
	var match_air_src := FileAccess.get_file_as_string("res://works/smolensk/runtime/match.gd")
	expect.call(match_air_src.contains("func air_mission_begin") and match_air_src.contains("func air_mission_continue")
		and match_air_src.contains("func air_mission_settle") and match_air_src.contains("func air_mission_return")
		and match_air_src.contains("func set_air_segment") and match_air_src.contains("func air_return_options"),
		"接入守卫 · 运行时提供空军分步流程与返航候选")
	expect.call(table.contains("AdvanceUI.click_hex") and table.contains("AdvanceUI.confirm_command")
		and table.contains("AdvanceUI.decline_command") and table.contains("AdvanceUI.ring_ids"),
		"接入守卫 · 战后推进走共享预选/确认模型")
	expect.call(not table.contains("hex == pending.hex and not _advance_ids.is_empty()"),
		"接入守卫 · 点防御格不再直接提交推进")
	expect.call(table.contains("set_advance_visible(not _briefing and not setup_open"),
		"接入守卫 · 初设隐藏顶栏推进、正常对局恢复")
	expect.call(shell.contains("func set_drawer_collapsed") and shell.contains("func reset_drawer_position"),
		"接入守卫 · 共享壳浮窗可折叠与双击复位")
	expect.call(table.contains("RetreatUI.click_hex") and table.contains("RetreatUI.confirm_command")
		and table.contains("RetreatUI.marks") and table.contains("RetreatUI.focus_ids")
		and table.contains("RetreatUI.refresh"), "接入守卫 · 撤退落点走共享预选模型与失效刷新")
	expect.call(table.contains("LandCombat.retreat_plan") and not table.contains("pending.routes[_retreat_index]"),
		"接入守卫 · 撤退不再用路线按钮列表，改地图预演")
	var canvas := FileAccess.get_file_as_string("res://works/smolensk/view/map_canvas.gd")
	expect.call(canvas.contains("retreat_marks") and canvas.contains("\"doomed\""),
		"接入守卫 · 地图按三色绘制当前单位撤退候选")
	var session_src := FileAccess.get_file_as_string("res://scripts/session/match_session.gd")
	expect.call(session_src.contains("combat-retreat-paths") and session_src.contains("LandCombat.retreat_paths"),
		"接入守卫 · 会话按方提交撤退命令")
	var actions := FileAccess.get_file_as_string("res://scripts/rules/series/actions/combat_actions.gd")
	expect.call(actions.contains("static func retreat_plan") and actions.contains("static func retreat_commit"),
		"接入守卫 · 规则层提供整方撤退预演与原子提交")
	expect.call(actions.contains("static func retreat_extra_loss") and actions.contains("_retreat_follower_entries")
		and actions.contains("retreat-extra-loss"), "接入守卫 · 规则层提供跟随候选与逐堆额外损失判据")
	expect.call(table.contains("RetreatUI.toggle_follower") and table.contains("RetreatUI.choose_extra_taker")
		and table.contains("RetreatUI.extra_rows") and table.contains("LandCombat.retreat_extra_loss"),
		"接入守卫 · 斯摩棱斯克接跟随者开关与逐堆承受者选择")
	expect.call(table.contains("9.12d 可跟随单位") and table.contains("9.12e 额外损失"),
		"接入守卫 · 撤退窗按组呈现跟随与必答额外损失")
	expect.call(session_src.contains("extraLossTakers") and session_src.contains("tagalongs"),
		"接入守卫 · 会话透传跟随名单与逐堆承受者")
	expect.call(table.contains("ReinfUI.screen_create") and table.contains("ReinfUI.arrival_create")
		and table.contains("ReinfUI.roll_create") and table.contains("ReinfUI.groups_create")
		and table.contains("ReinfUI.rebuild_create"), "接入守卫 · 增援窗走共享分屏/清单/配额/重建模型")
	expect.call(not table.contains("func _reinforcement_tabs") and table.contains("_open_reinforcement_window"),
		"接入守卫 · 不再常列五个切换项，改按环节显示")
	expect.call(table.contains("ReinfUI.groups_submit_command") and table.contains("取消重建")
		and table.contains("重建至图外机场"), "接入守卫 · 多集团军一次提交与重建取消接入")
	var reinf_shared := FileAccess.get_file_as_string(
		"res://scripts/view/series_ui/series_reinforcement_ui.gd")
	expect.call(reinf_shared.contains("mobilization-submit"), "接入守卫 · 共享配额模型产出整批提交命令")
	expect.call(table.contains("func _cancel_rebuild") and table.contains("rebuild_quote"),
		"接入守卫 · 重建报价与取消不扣费")
	var match_src := FileAccess.get_file_as_string("res://works/smolensk/runtime/match.gd")
	expect.call(match_src.contains("func mobilization_submit") and match_src.contains("func rebuild_quote"),
		"接入守卫 · 运行时提供慢动员一次提交与重建报价")
	expect.call(session_src.contains("mobilization-submit") and session_src.contains("mobilization_submit"),
		"接入守卫 · 会话接入慢动员整批提交")
	expect.call(table.contains("PaymentUI.create") and table.contains("PaymentUI.click_hex")
		and table.contains("PaymentUI.enter_pay") and table.contains("PaymentUI.confirm_command")
		and table.contains("PaymentUI.map_marks") and table.contains("PaymentUI.select_source"),
		"接入守卫 · 整备付款接入共享地图付款选择模型")
	expect.call(table.contains("_refit_state") and table.contains("_confirm_refit_pay")
		and table.contains("_refit_back"), "接入守卫 · 整备选机/付款步骤与取消返回接入")
	var payment_shared := FileAccess.get_file_as_string(
		"res://scripts/view/series_ui/series_payment_ui.gd")
	expect.call(payment_shared.contains("static func click_hex")
		and payment_shared.contains("static func map_marks")
		and payment_shared.contains("static func same_hex_groups")
		and payment_shared.contains("static func confirm_command"),
		"接入守卫 · 共享付款模型处理候选/高亮/同格/事件消费")
	expect.call(not payment_shared.contains("res://works/")
		and not payment_shared.contains("scripts/session"),
		"接入守卫 · 共享付款模型不引用作品或会话")
	expect.call(table.contains("SupplyUI.create") and table.contains("SupplyUI.sync")
		and table.contains("SupplyUI.select_entry") and table.contains("SupplyUI.select_unit")
		and table.contains("SupplyUI.click_hex") and table.contains("SupplyUI.confirm_command")
		and table.contains("SupplyUI.add_loss") and table.contains("SupplyUI.remove_loss")
		and table.contains("SupplyUI.clear_attrition")
		and table.contains("SupplyUI.ledger_summary") and table.contains("SupplyUI.forage_command")
		and table.contains("SupplyUI.finish_command"),
		"接入守卫 · 补给阶段走共享投影/定位/选站/损耗/账本/门禁模型")
	expect.call(table.contains("_supply_map_click") and table.contains("_supply_select_entry")
		and table.contains("_supply_select_source") and table.contains("_supply_sync")
		and table.contains("_close_supply_ledger"),
		"接入守卫 · 斯摩棱斯克接地图选站、待处置定位与账本返回")
	expect.call(not table.contains("func _attrition_drawer") and not table.contains("_attrition_alloc")
		and not table.contains("_supply_pick =") and not table.contains("_supply_hex"),
		"接入守卫 · 旧补给窗/损耗草稿局部状态已移除")
	var supply_shared := FileAccess.get_file_as_string(
		"res://scripts/view/series_ui/series_supply_ui.gd")
	expect.call(supply_shared.contains("supplyCache") and supply_shared.contains("capabilities")
		and supply_shared.contains("supply:attrition-incomplete")
		and supply_shared.contains("readOnly") and supply_shared.contains("open_ledger"),
		"接入守卫 · 共享补给模型按能力隐藏缓存并含只读账本与损耗门禁")
	expect.call(not supply_shared.contains("res://works/")
		and not supply_shared.contains("scripts/session")
		and not supply_shared.contains("Smolensk"),
		"接入守卫 · 共享补给模型不引用作品或会话")
	expect.call(match_src.contains("func supply_phase_projection")
		and match_src.contains("func supply_eat_quote")
		and match_src.contains("func _supply_payment_rows"),
		"接入守卫 · 运行时提供补给阶段只读投影与逐单位报价")
	expect.call(table.contains("FuelUI.create") and table.contains("_fuel_map_click")
		and table.contains("FuelUI.click_hex") and table.contains("FuelUI.select_source")
		and table.contains("FuelUI.confirm_command") and table.contains("FuelUI.map_marks")
		and table.contains("_open_batch_fuel") and table.contains("_confirm_fuel_pay")
		and table.contains("FuelUI.menu_label") and table.contains("fuel_methods"),
		"接入守卫 · 三种燃料方式接入共享选站付款模型并按运行时方式列菜单")
	expect.call(table.contains("FuelUI.method_label") and table.contains("_fuel_select_source")
		and table.contains("_fuel_context_from_projection")
		and not table.contains("func _batch_fuel_drawer") and not table.contains("_fuel_method"),
		"接入守卫 · 旧燃料局部选择态与批量私有抽屉已移除")
	var fuel_shared := FileAccess.get_file_as_string("res://scripts/view/series_ui/series_fuel_ui.gd")
	expect.call(fuel_shared.contains("static func create") and fuel_shared.contains("static func click_hex")
		and fuel_shared.contains("static func select_source")
		and fuel_shared.contains("static func confirm_command")
		and fuel_shared.contains("static func same_hex_groups")
		and fuel_shared.contains("static func summary")
		and fuel_shared.contains("fuel:paid") and fuel_shared.contains("no-coverage")
		and fuel_shared.contains("PaymentUI.click_hex") and fuel_shared.contains("PaymentUI.confirm_command"),
		"接入守卫 · 共享燃料模型处理同格/无来源/已付款并复用付款交互")
	expect.call(not fuel_shared.contains("res://works/")
		and not fuel_shared.contains("scripts/session")
		and not fuel_shared.contains("Smolensk"),
		"接入守卫 · 共享燃料模型不引用作品或会话")
	expect.call(match_src.contains("func fuel_methods") and match_src.contains("func fuel_projection")
		and match_src.contains("func fuel_batch_targets")
		and match_src.contains("func fuel_batch_projection")
		and match_src.contains("func _fuel_single_ready")
		and match_src.contains("func _fuel_paid"),
		"接入守卫 · 运行时提供加油方式/单枚/批量投影与已付款判据")
	expect.call(table.contains("BarrageUI.create") and table.contains("BarrageUI.toggle_unit")
		and table.contains("BarrageUI.declare_target") and table.contains("BarrageUI.click_hex")
		and table.contains("BarrageUI.select_source") and table.contains("BarrageUI.fire_order")
		and table.contains("BarrageUI.loss_confirm") and table.contains("BarrageUI.loss_add")
		and table.contains("BarrageUI.set_target_kind")
		and table.contains("barrage_projection") and table.contains("barrage_loss_projection")
		and not table.contains("var _barrage_units") and not table.contains("var _barrage_preview")
		and not table.contains("var _barrage_alloc") and not table.contains("_barrage_alloc_key"),
		"接入守卫 · 炮击选择/宣布/付款/目标方选损走共享模型并移除旧私有状态")
	var barrage_shared := FileAccess.get_file_as_string(
		"res://scripts/view/series_ui/series_barrage_ui.gd")
	expect.call(barrage_shared.contains("static func create") and barrage_shared.contains("static func declare_target")
		and barrage_shared.contains("static func click_hex") and barrage_shared.contains("static func fire_order")
		and barrage_shared.contains("static func create_loss") and barrage_shared.contains("static func loss_confirm")
		and barrage_shared.contains("PaymentUI.click_hex") and barrage_shared.contains("barrage:declared")
		and barrage_shared.contains("barrage:loss-incomplete"),
		"接入守卫 · 共享炮击模型处理选子/锁定/选站付款/防重与选损")
	expect.call(not barrage_shared.contains("res://works/")
		and not barrage_shared.contains("scripts/session")
		and not barrage_shared.contains("Smolensk")
		and not barrage_shared.contains("AirUI"),
		"接入守卫 · 共享炮击模型不引用作品/会话且不混入空军操作")
	expect.call(match_src.contains("func barrage_projection")
		and match_src.contains("func barrage_loss_projection")
		and match_src.contains("func barrage_target_kinds"),
		"接入守卫 · 运行时提供炮击预览/弹药来源/目标类别与目标方选损投影")
	var barrage_rules := FileAccess.get_file_as_string(
		"res://scripts/rules/series/actions/barrage_actions.gd")
	expect.call(barrage_rules.contains("参炸单位重复")
		and barrage_rules.contains("static func payment_sources_for")
		and barrage_rules.contains("static func has_friendly_hq"),
		"接入守卫 · 规则层拒绝重复参炸单位并提供只读来源/弹药投影")
