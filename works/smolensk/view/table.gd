extends Control

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Canvas := preload("res://works/smolensk/view/map_canvas.gd")
const Hud := preload("res://works/smolensk/view/v32_hud.gd")
const Style32 := preload("res://works/smolensk/view/v32_theme.gd")
const Face := preload("res://works/smolensk/view/counter_face.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")

const TITLES := {"aircraft-refit": "整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理"}
const TERRAIN_NAMES := {"Open": "开阔地", "Woods": "树林", "Forest": "森林", "Swamp": "沼泽",
	"Village": "村镇", "Minor City": "城市", "Major City": "大城市"}

var _game: RefCounted
var _session: RefCounted
var _map: Control
var _hud: VBoxContainer
var _starting_units: Dictionary
var _unit_id := ""
var _selected_hex := ""
var _hover := ""
var _target := ""
var _action := ""
var _notice := ""
var _payment: Array = []
var _payment_selected := ""
var _attackers: Array = []
var _combat_pay := {"attacker": "", "defender": ""}
var _combat_step := 0
var _attack_lead := ""
var _declaring_defender := false
var _defend_lead := ""
var _supply_hex := ""
var _result_step := 0
var _advance_ids: Array = []
var _briefing := true
var _font: SystemFont


func _ready() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Arial"])
	theme = Style32.create_theme(_font)
	var surface := ColorRect.new()
	surface.color = Style32.BACK
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var state := get_node_or_null("/root/AppState")
	var request: Dictionary = {}
	if state != null and state.opening is Dictionary:
		request = state.opening
	var scenario_id := str(request.get("scenarioId", ""))
	var seed := int(request.get("seed", 0))
	if seed <= 0:
		seed = int(Time.get_unix_time_from_system())
	var opened := Match.start(seed, scenario_id)
	if not opened.ok:
		var error := Style32.label(opened.errorMessage, Style32.ALERT)
		add_child(error)
		error.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		return
	_game = opened.value
	_session = MatchSession.from_match(_game)
	_starting_units = _game.state.units.duplicate(true)
	_map = Canvas.new()
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud = Hud.new()
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.build(_map)
	_hud.requested.connect(_command)
	_hud.stack_picked.connect(_select_unit)
	_map.configure(_game, _font)
	_map.hex_selected.connect(_pick_hex)
	_map.inspect_requested.connect(_inspect_hex.bind(true))
	_map.hovered.connect(_hover_hex)
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--smolensk-open-board":
			_briefing = false
		elif arg.begins_with("--smolensk-capture="):
			_capture(arg.trim_prefix("--smolensk-capture="))
	_render()


func _command(action: String) -> void:
	match action:
		"advance": _next_phase()
		"minus": _map.zoom_by(0.86, _map.size / 2.0)
		"plus": _map.zoom_by(1.16, _map.size / 2.0)
		"fit": _map.fit()
		"close": _dismiss()
		"undo": pass
		_:
			if not _briefing and _game.state.pending.is_empty() and _game.state.outcome == "":
				_show("" if action == _action else action)


func _pick_hex(hex: String) -> void:
	if _briefing or _game.state.outcome != "":
		return
	var pending: Dictionary = _game.state.pending
	if pending.has("advance") and hex == pending.hex and not _advance_ids.is_empty():
		_submit({"type": "combat-advance", "units": _advance_ids}, "")
	if not pending.is_empty():
		return
	if _action == "fuel" or _action == "supply-pay" or (_action == "combat" and _combat_step < 2):
		var sources := _payment.filter(func(entry: Dictionary): return entry.hex == hex)
		if not sources.is_empty():
			if sources.size() == 1:
				_choose_source(sources[0].id)
			else:
				_notice = "该格有多个来源，请在支付窗选定一项"
				_render()
		else:
			_notice = "请选择地图上高亮的补给来源"
			_render()
		return
	if _unit_id != "" and _game.state.phase in [Phase.COMBAT, Phase.EXPLOITATION]:
		var combat := LandCombat.declare(_game, [_unit_id], hex)
		if combat.ok:
			_attackers = [_unit_id]
			_target = hex
			_combat_step = 0
			_declaring_defender = false
			_combat_pay = {"attacker": "", "defender": ""}
			_attack_lead = ""
			_defend_lead = ""
			_payment_selected = ""
			_show("combat")
			return
	if _unit_id != "":
		var plan: Dictionary = _game.move_plan(_unit_id)
		if plan.ok and plan.value.paths.has(hex):
			_target = hex
			_show("move")
			return
	_inspect_hex(hex, false)


func _inspect_hex(hex: String, open_panel: bool) -> void:
	if _briefing or not _game.state.pending.is_empty():
		return
	_selected_hex = hex
	_target = ""
	_unit_id = ""
	for unit: Dictionary in _game.units_at(hex):
		if unit.side == _game.actor():
			_unit_id = unit.id
			break
	_show("unit" if open_panel else "")


func _hover_hex(hex: String) -> void:
	_hover = hex
	_update_hex_box()


func _show(action: String) -> void:
	_action = action
	_notice = ""
	_render()


func _dismiss() -> void:
	if not _game.state.pending.is_empty() or _briefing or _game.state.outcome != "":
		return
	_target = ""
	_payment_selected = ""
	_show("")


func _next_phase() -> void:
	if _briefing:
		_briefing = false
		_show("")
		return
	if not _game.state.pending.is_empty() or _game.state.outcome != "":
		return
	var result := _dispatch({"type": "advance"})
	if result.ok:
		_unit_id = ""
		_selected_hex = ""
		_hover = ""
		_target = ""
	var action := "supply" if _game.state.phase == Phase.SUPPLY else ""
	if not result.ok and action != "":
		_action = action
	_apply(result, action)


func _dispatch(action: Dictionary) -> Dictionary:
	return _session.dispatch({"kind": "command", "revision": _session.revision(), "action": action})


func _submit(command: Dictionary, panel: String) -> void:
	_apply(_dispatch(command), panel)


func _apply(result: Dictionary, action: String) -> void:
	if not result.ok:
		_notice = result.errorMessage
	else:
		_notice = ""
		if _game.state.units.has(_unit_id):
			_selected_hex = _game.state.units[_unit_id].hex
		_target = ""
		_payment_selected = ""
		_action = action
	_render()


func _render() -> void:
	if _map == null:
		return
	var pending: Dictionary = _game.state.pending
	var mode := _action
	if mode.begins_with("supply") or pending.get("kind") == "attrition":
		mode = "supply"
	if not pending.is_empty() or _briefing or _game.state.outcome != "":
		mode = "supply" if pending.get("kind") == "attrition" else "sheet"
	var show := mode != ""
	_hud.reset_drawer(show, mode)
	_map.selected = _selected_hex if _target == "" else _target
	_map.focused_unit = _unit_id
	_map.preview = []
	_map.reach = {}
	_map.coverage = {}
	_map.payment_hexes = {}
	_payment = []
	var stack: Array = _game.units_at(_selected_hex)
	if _briefing:
		_brief_drawer()
	elif _game.state.outcome != "":
		_end_drawer()
	elif pending.has("advance"):
		_advance_drawer(pending)
	elif pending.get("kind") == "attrition":
		_attrition_drawer(pending)
	elif pending.get("kind") == "retreat":
		_retreat_drawer(pending)
	elif not pending.is_empty():
		_combat_result(pending)
	else:
		match _action:
			"fuel": _fuel_drawer()
			"move": _move_drawer()
			"unit": _unit_drawer()
			"combat": _combat_drawer()
			"supply", "supply-pay": _supply_drawer()
			"": _plot_reach()
			_: _inspection_drawer()
	_hud.finish_drawer()
	_hud.show_band_selection(_action)
	_hud.update_tray(stack, _game.catalog.groundUnits, _unit_id, show and mode not in ["unit", "move", "settings"])
	_update_hex_box()
	_update_status()
	if show and mode not in ["unit", "move", "settings"] and (_action == "combat" or not pending.is_empty() or _payment_selected != ""):
		var focus: String = pending.get("hex", _map.selected)
		_map.reveal(focus, _hud.drawer.position.x)
	_map.queue_redraw()


func _update_hex_box() -> void:
	if _game == null:
		return
	var hex := _hover if _hover != "" else _selected_hex
	var cell: Dictionary = _game.board.cells.get(hex, {})
	if cell.is_empty():
		_hud.update_hex("", "", 0, 0)
		return
	var terrain: String = cell.get("city", {}).get("level", cell.terrain)
	var owner: String = _game.state.control.get(hex, "")
	_hud.update_hex("%s  %s" % [hex, TERRAIN_NAMES.get(terrain, TERRAIN_NAMES.get(cell.terrain, terrain))],
		"—" if owner == "" else _side(owner), _game.units_at(hex).size(),
		int(_game.board.forts.get(hex, {}).get("level", 0)))


func _update_status() -> void:
	var state: Dictionary = _game.state
	var phase: String = state.phase
	var decision := _side(_game.actor())
	if _action == "combat" and (_combat_step == 1 or (_combat_step == 2 and _declaring_defender)):
		decision = _side(Phase.other_side(_game.actor()))
	if state.pending.has("defender") and state.pending.has("attacker"):
		var pending: Dictionary = state.pending
		if _result_step == 0 and int(pending.defender.loss) > 0 and int(pending.attacker.loss) == 0:
			decision = _side(Phase.other_side(_game.actor()))
		else:
			decision = "双方"
	var flow := "决策方 %s   %s阶段" % [decision, TITLES[phase]]
	var step := "开局" if _briefing else ""
	if _action == "move":
		step = "模式与移动"
	elif _action.begins_with("supply"):
		step = "补给检查"
	elif _action == "combat" or not state.pending.is_empty():
		step = "待确认"
	if step != "":
		flow += "   " + step
	var date_parts: PackedStringArray = _game.board.date.split("-")
	var date := "%d.%d.%d" % [int(date_parts[0]), int(date_parts[1]), int(date_parts[2])]
	var when := "%s   回合 %s/%s   %s" % [date, state.turn,
		_game.scenario.turnDates.size(), "受限飞行" if state.weather.air == "limited" else "正常飞行"]
	var counts := {"axis": 0, "soviet": 0}
	for hex: String in _game.rule_data().victory.cities.axis.Vitebsk:
		var who: String = state.control.get(hex, "")
		if counts.has(who):
			counts[who] += 1
	var score := "控制  轴 %d · 苏 %d" % [counts.axis, counts.soviet]
	var hint := "开局" if _briefing else ("结算" if phase == Phase.CLEANUP else "推进至下一阶段")
	_hud.update_footer(when, flow, _notice, score, hint, not state.pending.is_empty() or state.outcome != "")


func _brief_drawer() -> void:
	_heading("维捷布斯克", "剧本目标")
	_kv("先行动", _side(_game.actor()))
	_kv("回合", "一个玩家回合")
	_rule()
	_row("大胜  ·  控制维捷布斯克 19.27 与 19.28", Style32.TITLE)
	_row("小胜  ·  两格均无法追溯苏军抽象补给")
	_add_action("开局", _next_phase, true)


func _end_drawer() -> void:
	_heading("维捷布斯克", "终局")
	_row({"major": "轴心方大胜", "minor": "轴心方小胜", "soviet": "苏军胜"}[_game.state.outcome], Style32.TITLE)
	_add_action("重新开局", func(): get_tree().reload_current_scene(), true)


func _inspection_drawer() -> void:
	if _action.begins_with("air-") or _action.begins_with("dead-") or _action.begins_with("offmap-"):
		_boxes_drawer()
		return
	match _action:
		"settings":
			_heading("设置")
			_hud.content.add_child(Style32.button("全图", _command.bind("fit")))
			_hud.content.add_child(Style32.button("放大", _command.bind("plus")))
			_hud.content.add_child(Style32.button("缩小", _command.bind("minus")))
			_rule()
			_hud.content.add_child(Style32.button("退出对局", _show.bind("exit")))
		"exit":
			_heading("退出对局")
			_row("退出会结束当前对局。")
			_add_action("取消", _show.bind("settings"))
			_add_action("退出", func(): get_tree().change_scene_to_file("res://menu.tscn"), true)
		"log":
			_heading("战报")
			if _game.state.history.is_empty():
				_row("暂无记录", Style32.MUTED)
			for message: String in _game.state.history:
				_row(message)
		"track":
			_heading("容量轨", "1.2")
			for side: String in ["axis", "soviet"]:
				_kv(_side(side), "%s" % _game.scenario.scenario.setup.railCap[side])
		"tables":
			_heading("地形效果表", "6.2")
			_kv("地形", "履带   /   轮式   /   徒步")
			_rule()
			for item: Dictionary in _game.catalog.documents.terrainChart.tec.features:
				var costs: Array[String] = []
				for mobility: String in ["track", "wheel", "leg"]:
					var point: Dictionary = item.mp[mobility]
					costs.append(str(point.get("value", {"prohibited": "禁", "all": "全", "otherTerrain": "—"}.get(point.kind, "—"))))
				_kv(TERRAIN_NAMES.get(item.feature, item.feature), "     /     ".join(costs))
		_:
			_heading("战况", TITLES[_game.state.phase] + "阶段")
			_kv("执行方", _side(_game.actor()))
			_kv("天气", "受限飞行" if _game.state.weather.air == "limited" else "正常飞行")
			_rule()
			for dump: Dictionary in _game.state.dumps.values():
				_kv(_side(dump.side) + "  " + dump.hex, "%s T" % dump.tokens)
			if _game.state.phase == Phase.SUPPLY:
				_add_action("补给阶段", _show.bind("supply"), true)


func _boxes_drawer() -> void:
	var kind := _action.get_slice("-", 0)
	var side := _action.get_slice("-", 1)
	var labels := {"air": "空军盒", "dead": "死亡堆", "offmap": "地图外盒"}
	_heading(_side(side) + labels[kind], "1.4" if kind != "dead" else "")
	var units: Array = []
	match kind:
		"air":
			for unit: Dictionary in _game.state.units.values():
				if unit.side == side and unit.kind == "aircraft" and unit.hex == "":
					units.append(unit)
		"dead":
			for unit: Dictionary in _starting_units.values():
				if unit.side == side and not _game.state.units.has(unit.id):
					units.append(unit)
		"offmap":
			for unit: Dictionary in _game.state.units.values():
				if unit.side == side and unit.kind != "aircraft" and unit.hex == "":
					units.append(unit)
	if units.is_empty():
		_row("空盒", Style32.MUTED)
		return
	var grid := _grid()
	for unit: Dictionary in units:
		_tile(grid, unit, false)

func _plot_reach() -> void:
	if _unit_id == "":
		return
	var plan: Dictionary = _game.move_plan(_unit_id)
	if plan.ok:
		_map.reach = plan.value.costs


func _unit_drawer() -> void:
	_heading("单位", _selected_hex)
	if not _game.state.units.has(_unit_id):
		for other: Dictionary in _game.units_at(_selected_hex):
			_row("%s  ·  %s" % [_side(other.side), other.name])
		return
	var unit: Dictionary = _game.state.units[_unit_id]
	var stats: Dictionary = _game.unit_stats(unit)
	_row(unit.name, Style32.TITLE)
	_kv("攻击 · 行动值 · 移动力", "%s  /  %s  /  %s" % [_num(stats.attack), stats.ar, _num(_game.move_budget(unit))])
	_kv("模式", "移动面" if unit.get("moveMode", false) else "战斗面")
	_plot_reach()
	if _game.state.phase == Phase.MOVEMENT and not _game.state.spent.has(_unit_id) and unit.get("combat", false):
		_add_action("翻面", func(): _submit({"type": "flip", "unitId": _unit_id}, "unit"))
		if Fuel.needs_fuel(unit, _game.actor()):
			_add_action("供油 1T", _show.bind("fuel"), true)
	if _game.state.phase in [Phase.COMBAT, Phase.EXPLOITATION]:
		_kv("攻击", "点相邻敌军格")


func _move_drawer() -> void:
	var plan: Dictionary = _game.move_plan(_unit_id)
	if not plan.ok or not plan.value.paths.has(_target):
		_unit_drawer()
		return
	var unit: Dictionary = _game.state.units[_unit_id]
	_heading("移动结算 · " + unit.name, "6.1")
	var grid := _grid()
	_tile(grid, unit, true)
	_map.reach = plan.value.costs
	_map.preview = plan.value.paths[_target]
	var cost: float = plan.value.costs[_target]
	var remaining: float = maxf(0.0, _game.move_budget(unit) - float(_game.state.spent.get(_unit_id, 0)) - cost)
	_rule()
	_kv("%s → %s" % [unit.hex, _target], "%s MP" % _num(cost))
	_row("路径 %s 格  ·  累计 %s MP  ·  剩 %s MP" % [_map.preview.size() - 1, _num(cost), _num(remaining)])
	_add_action("取消预览", _dismiss)
	_add_action("确认移动", _confirm_move, true)


func _select_unit(id: String) -> void:
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty() or not _game.state.pending.is_empty() or _briefing:
		return
	_selected_hex = unit.hex
	_unit_id = id if unit.side == _game.actor() else ""
	_target = ""
	_payment_selected = ""
	_show("unit")


func _confirm_move() -> void:
	_submit({"type": "move", "unitId": _unit_id, "target": _target}, "")


func _fuel_drawer() -> void:
	var unit: Dictionary = _game.state.units[_unit_id]
	var cost := Fuel.single_unit_tokens()
	_heading("供油", "12.5c")
	_kv("单位", unit.name)
	_payment_lines(_game.payment_sources(unit, cost), cost)
	_add_action("取消", _show.bind("unit"))
	var confirm := _add_action("支付完成", func():
		_submit({"type": "fuel", "unitId": _unit_id, "source": _payment_selected}, "unit"), true)
	confirm.disabled = _payment_selected == ""


func _payment_lines(sources: Array, cost: int) -> void:
	_payment = sources
	var selected := {}
	for stock: Dictionary in sources:
		_map.reach[stock.hex] = true
		_map.payment_hexes[stock.hex] = false
		if stock.id == _payment_selected:
			selected = stock
	if not selected.is_empty():
		_map.payment_hexes[selected.hex] = true
		_map.selected = selected.hex
	_kv("需付", "%s T" % cost)
	_row("在地图上点补给站或编内卡车", Style32.MUTED)
	if sources.is_empty():
		_row("无可达且足额的补给来源", Style32.ALERT)
		_payment_selected = ""
		return
	_kv("来源", "—" if selected.is_empty() else "%s  ·  %s T" % [selected.hex, selected.tokens])
	_kv("付后", "—" if selected.is_empty() else "%s T" % (int(selected.tokens) - cost))
	var collisions := {}
	for stock: Dictionary in sources:
		collisions[stock.hex] = int(collisions.get(stock.hex, 0)) + 1
	for stock: Dictionary in sources:
		if collisions[stock.hex] <= 1:
			continue
		var item: Dictionary = _game.state.units.get(stock.id, {})
		var subject := "补给站" if item.is_empty() else str(item.name)
		_hud.content.add_child(Style32.button("%s · %s · %sT" % [stock.hex, subject, stock.tokens],
			_choose_source.bind(stock.id), stock.id == _payment_selected))
	if selected.is_empty():
		_payment_selected = ""


func _choose_source(id: String) -> void:
	_payment_selected = id
	_notice = ""
	_render()


func _supply_drawer() -> void:
	var rows: Array = Supply.groups(_game)
	var paying := _action == "supply-pay"
	_heading("补给阶段", "12.6c  ·  %s/2" % (2 if paying else 1))
	_hud.set_steps(["选堆叠", "付补给"], 1 if paying else 0)
	if paying:
		for row: Dictionary in rows:
			if row.hex == _supply_hex and row.has("unitIds"):
				_kv("堆叠", "%s  ·  %s 单位" % [row.hex, row.unitIds.size()])
				_payment_lines(row.payments, row.cost)
				_hud.note.text = "本阶段待处理 %s 堆" % _pending_supply_count(rows)
				_add_action("返回", _show.bind("supply"))
				var confirm := _add_action("支付完成", func(): _submit({"type": "supply-choose",
					"hex": _supply_hex, "source": _payment_selected}, "supply"), true)
				confirm.disabled = _payment_selected == ""
				return
		_row("该堆叠已处理。")
		_add_action("返回", _show.bind("supply"))
		return
	var unresolved := 0
	for choice: Dictionary in Supply.forage_options(_game):
		_add_action("用缓存 · %s · %s 单位" % [choice.name, choice.unitIds.size()], _forage.bind(choice.hqId))
	for row: Dictionary in rows:
		var traced: bool = not row.trace.is_empty() or row.decision in ["fed", "forage"]
		_map.coverage[row.hex] = traced
		if not row.has("unitIds"):
			_kv(row.hex, "可追溯" if traced else "损耗已结算")
			continue
		unresolved += 1
		_rule()
		_kv(row.hex + "  ·  断补", "%s 单位" % row.unitIds.size())
		var grid := _grid()
		for id: String in row.unitIds:
			_tile(grid, _game.state.units[id], false, _select_supply.bind(row.hex))
		var buttons := HBoxContainer.new()
		_hud.content.add_child(buttons)
		var feed := Style32.button("付补给", _select_supply.bind(row.hex), not row.payments.is_empty())
		feed.disabled = row.payments.is_empty()
		buttons.add_child(feed)
		buttons.add_child(Style32.button("掷损耗", _roll_supply.bind(row.hex)))
	_hud.note.text = "待处理 %s 堆" % unresolved
	if unresolved == 0:
		_add_action("结束补给阶段", _next_phase, true)


func _forage(id: String) -> void:
	_submit({"type": "supply-forage", "unitId": id}, "supply")


func _pending_supply_count(rows: Array) -> int:
	return rows.filter(func(row: Dictionary): return row.has("unitIds")).size()


func _select_supply(hex: String) -> void:
	_supply_hex = hex
	_payment_selected = ""
	_show("supply-pay")


func _roll_supply(hex: String) -> void:
	_submit({"type": "supply-choose", "hex": hex}, "supply")


func _attrition_drawer(pending: Dictionary) -> void:
	_heading("补给阶段", "12.8  ·  断补损耗")
	_kv("堆叠", pending.hex)
	_kv("骰点", str(pending.dice))
	_kv("须分配", "%d 步" % pending.losses)
	_rule()
	var fields := {}
	for id: String in pending.units:
		var unit: Dictionary = _game.state.units[id]
		var row := HBoxContainer.new()
		_hud.content.add_child(row)
		_tile(row, unit, false)
		var item := Style32.label(unit.name, Style32.DIM)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item)
		var spin := SpinBox.new()
		spin.max_value = mini(int(unit.steps), int(pending.losses))
		spin.step = 1
		spin.value = 0
		spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(spin)
		fields[id] = spin
	_add_action("确认损耗", func():
		var allocation := {}
		for id: String in fields:
			allocation[id] = int(fields[id].value)
		_submit({"type": "supply-assign-losses", "losses": allocation}, "supply"), true)


func _combat_drawer() -> void:
	var setup := LandCombat.declare(_game, _attackers, _target)
	_heading("战斗", ("9.6  ·  2/3" if _combat_step == 2 else "9.5 / 12.4  ·  1/3"))
	_hud.set_steps(["补给", "宣布", "结算"], 1 if _combat_step == 2 else 0)
	if not setup.ok:
		_row(setup.errorMessage, Style32.ALERT)
		_add_action("取消", _dismiss)
		return
	var battle: Dictionary = setup.value
	if _combat_step == 2:
		_combat_declare(battle)
	elif _combat_step == 1:
		_kv("决策", "守方补给")
		_kv("目标格", battle.hex)
		_payment_lines(battle.defenseSources, battle.defenseCost)
		_add_action("不付补给", _confirm_defense.bind(""))
		var confirm := _add_action("支付完成", func(): _confirm_defense(_payment_selected), true)
		confirm.disabled = _payment_selected.is_empty()
	else:
		_kv("攻方参战", "%s 单位" % battle.attackers.size())
		var grid := _grid()
		for ring: String in _game.board.neighbors_of(_target):
			for unit: Dictionary in _game.units_at(ring):
				if LandCombat.candidate(_game, unit.id, _target):
					_tile(grid, unit, _attackers.has(unit.id), _toggle_attacker.bind(unit.id))
		_rule()
		_payment_lines(battle.attackSources, battle.attackCost)
		_hud.note.text = "攻方须全额支付"
		_add_action("取消", _dismiss)
		var confirm := _add_action("支付完成", _confirm_attack, true)
		confirm.disabled = _payment_selected.is_empty()


func _toggle_attacker(id: String) -> void:
	if id == _unit_id:
		return
	if _attackers.has(id):
		_attackers.erase(id)
	else:
		_attackers.append(id)
	_payment_selected = ""
	_render()


func _confirm_attack() -> void:
	_combat_pay.attacker = _payment_selected
	_payment_selected = ""
	_combat_step = 1
	_render()


func _confirm_defense(source: String) -> void:
	_combat_pay.defender = source
	_payment_selected = ""
	_combat_step = 2
	_render()


func _combat_declare(battle: Dictionary) -> void:
	_kv("目标", battle.hex)
	var attack_side := not _declaring_defender
	var candidates: Array = battle.attackers if attack_side else battle.defenders
	_kv("行动值", "攻方点名" if attack_side else "守方点名")
	var grid := _grid()
	for unit: Dictionary in candidates:
		_tile(grid, unit, unit.id == (_attack_lead if attack_side else _defend_lead), _choose_lead.bind(unit.id))
	_hud.note.text = "攻方点名中" if attack_side else "守方点名中"
	if attack_side:
		_add_action("返回补给", _reset_combat_payment)
		var confirm := _add_action("攻方宣布", _announce_attacker, true)
		confirm.disabled = _attack_lead == ""
	else:
		_add_action("重选攻方", _back_to_attacker)
		var roll := _add_action("守方宣布", func():
			_result_step = 0
			_advance_ids = []
			_submit({"type": "combat-roll", "attackers": _attackers, "hex": battle.hex,
				"attackSource": _combat_pay.attacker, "defenseSource": _combat_pay.defender,
				"attackerLead": _attack_lead, "defenderLead": _defend_lead}, "combat"), true)
		roll.disabled = _defend_lead == ""


func _choose_lead(id: String) -> void:
	if not _declaring_defender:
		_attack_lead = id
	else:
		_defend_lead = id
	_render()


func _announce_attacker() -> void:
	_declaring_defender = true
	_render()


func _back_to_attacker() -> void:
	_declaring_defender = false
	_defend_lead = ""
	_render()


func _reset_combat_payment() -> void:
	_combat_step = 0
	_declaring_defender = false
	_attack_lead = ""
	_defend_lead = ""
	_payment_selected = ""
	_render()


func _combat_result(report: Dictionary) -> void:
	var mandatory: bool = int(report.attacker.loss) + int(report.defender.loss) > 0
	var optional: bool = int(report.attacker.option) + int(report.defender.option) > 0
	_heading("战斗结算", "9.11  ·  3/3")
	_hud.set_steps(["补给", "宣布", "结算"], 2)
	_kv("目标", report.hex)
	_kv("战果", report.code)
	_kv("战斗骰", str(report.combatDice))
	_rule()
	if mandatory and _result_step == 0:
		_row("强制战果", Style32.TITLE)
		_kv("攻方必损", "%s 步" % report.attacker.loss)
		_kv("守方必损", "%s 步" % report.defender.loss)
		for ids: Array in [report.attackers, report.defenders]:
			var side := _grid()
			for id: String in ids:
				_tile(side, _game.state.units[id], false)
		_add_action("确认强制战果", func():
			if optional:
				_result_step = 1
				_render()
			else:
				_submit({"type": "combat-settle", "attackingLosses": 0, "defendingLosses": 0}, ""), true)
	else:
		_row("可选战果" if optional else "确认战果", Style32.TITLE)
		var a := _loss_choice(report.attacker, report.attackers, "攻方")
		var d := _loss_choice(report.defender, report.defenders, "守方")
		_add_action("确认战果", func(): _submit({"type": "combat-settle",
			"attackingLosses": a.selected, "defendingLosses": d.selected}, ""), true)


func _loss_choice(result: Dictionary, ids: Array, side: String) -> OptionButton:
	var menu := OptionButton.new()
	var available := 0
	for id: String in ids:
		available += int(_game.state.units[id].steps)
	for amount: int in range(1 + mini(result.option, maxi(0, available - int(result.loss)))):
		menu.add_item("%s · 吃 %d 个选项损失" % [side, amount])
	menu.select(menu.item_count - 1)
	menu.custom_minimum_size.y = Style32.CONTROL_HEIGHT
	_hud.content.add_child(menu)
	return menu


func _retreat_drawer(pending: Dictionary) -> void:
	_heading("选择撤退路线", "9.12")
	_kv("单位", _game.state.units[pending.unitId].name)
	var options := OptionButton.new()
	options.custom_minimum_size.y = Style32.CONTROL_HEIGHT
	for route: Array in pending.routes:
		options.add_item(" → ".join(route))
	_hud.content.add_child(options)
	_map.preview = pending.routes[0]
	_map.selected = pending.hex
	options.item_selected.connect(func(index: int) -> void:
		_map.preview = pending.routes[index]
		_map.queue_redraw())
	_add_action("确认撤退", func(): _submit({"type": "combat-retreat",
		"path": pending.routes[options.selected]}, ""), true)


func _advance_drawer(pending: Dictionary) -> void:
	_heading("战斗结算", "9.12g  ·  3/3")
	_hud.set_steps(["补给", "宣布", "结算"], 2)
	_kv("推进", pending.hex)
	var grid := _grid()
	for id: String in pending.advance:
		_tile(grid, _game.state.units[id], _advance_ids.has(id), _mark_advance.bind(id))
	_map.selected = pending.hex
	_hud.note.text = "已选 %s 枚  ·  点防御格推进" % _advance_ids.size()
	_add_action("不推进", func(): _submit({"type": "combat-advance", "units": []}, ""))
	var confirm := _add_action("确认推进", func(): _submit({"type": "combat-advance", "units": _advance_ids}, ""), true)
	confirm.disabled = _advance_ids.is_empty()


func _mark_advance(id: String) -> void:
	if _advance_ids.has(id):
		_advance_ids.erase(id)
	else:
		_advance_ids.append(id)
	_render()


func _heading(value: String, rule: String = "") -> void:
	_hud.title.text = value
	_hud.title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hud.title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, Style32.HEAD_SIZE).x
	_hud.title.custom_minimum_size.x = minf(width + 5.0, 243.0)
	_hud.tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud.tag.text = "  " + rule if rule != "" else ""


func _row(value: String, color: Color = Style32.TEXT) -> void:
	var label := Style32.label(value, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.content.add_child(label)


func _kv(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 18
	_hud.content.add_child(row)
	var left := Style32.label(label, Style32.TEXT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var right := Style32.label(value, Style32.DIM)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, Style32.BODY_SIZE).x
	right.custom_minimum_size.x = minf(width + 3.0, maxf(72, _hud.drawer.size.x - 95.0))
	row.add_child(right)


func _rule() -> void:
	_hud.content.add_child(Style32.divider())


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 4)
	_hud.content.add_child(grid)
	return grid


func _tile(parent: Control, piece: Dictionary, selected: bool, action := Callable()) -> void:
	var tile := Face.new()
	tile.flat = true
	tile.piece = piece
	tile.selected = selected
	tile.custom_minimum_size = Vector2(36, 36)
	var library: Dictionary = _game.catalog.aircraft if piece.kind == "aircraft" else _game.catalog.groundUnits
	tile.definition = library.get(piece.get("definitionId", ""), {})
	tile.tooltip_text = piece.name
	tile.accessibility_name = piece.name
	if action.is_valid():
		tile.pressed.connect(action)
	else:
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tile)


func _add_action(value: String, action: Callable, primary := false) -> Button:
	var control := Style32.button(value, action, primary)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud.actions.add_child(control)
	return control


func _side(side: String) -> String:
	return "轴心" if side == "axis" else "苏军"


func _num(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)


func _capture(path: String) -> void:
	await get_tree().create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("smolensk screenshot: ", error)
	get_tree().quit(error)
