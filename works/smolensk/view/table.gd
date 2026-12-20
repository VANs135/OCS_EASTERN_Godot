extends Control

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Canvas := preload("res://works/smolensk/view/map_canvas.gd")
const Hud := preload("res://scripts/view/series_ui/series_shell.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const ActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")
const Face := preload("res://works/smolensk/view/counter_face.gd")
const Assets := preload("res://works/smolensk/view/assets.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")

const TITLES := {"aircraft-refit": "整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理"}
const TERRAIN_NAMES := {"Open": "开阔地", "Woods": "树林", "Forest": "森林", "Swamp": "沼泽",
	"Village": "村镇", "Minor City": "城市", "Major City": "大城市"}
const SCENARIO_TITLES := {"00-vitebsk": "维捷布斯克", "01-smolensk-campaign": "斯摩棱斯克战役",
	"02-short-campaign": "短战役", "03-late-july-start": "七月下旬开局",
	"04-first-counteroffensive": "第一次反攻", "05-early-august-start": "八月上旬开局",
	"06-second-counteroffensive": "第二次反攻", "07-third-counteroffensive": "第三次反攻"}
const SETUP_TABS := [["units", "战斗单位"], ["sp", "SP 与运输点"], ["air", "飞机"]]
const INSPECT_ACTIONS := ["view-settings", "exit", "log", "tables", "feedback", "record", "reinfostatus", "supplyledger", "victory", "track"]
const CHART_SCREENS := [["crt", "CRT"], ["supply", "补给与补员"], ["tec", "TEC"], ["vars", "变量与事件"]]
const LAYER_OPTIONS := [["image", "扫描图"], ["grid", "网格"], ["labels", "格号"], ["edges", "河 / 路 / 铁"], ["control", "控制标记"], ["zoc", "ZOC"]]
const AIR_KINDS := [["barrage", "轰炸"], ["hip-shoot", "低空扫射"], ["fighter-sweep", "战斗扫荡"],
	["trainbusting", "铁路破坏"], ["air-drop", "空投"], ["transport", "空运"], ["base-transfer", "转场"]]

var _game: RefCounted
var _session: RefCounted
var _map: Control
var _hud: VBoxContainer
var _ui: RefCounted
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
var _combat_loss_key := ""
var _combat_loss := {"attacker": 0, "defender": 0}
var _attrition_hex := ""
var _attrition_alloc := {}
var _retreat_unit := ""
var _retreat_index := 0
var _inspect_id := ""
var _supply_hex := ""
var _supply_pick: Array = []
var _dump_blow_hex := ""
var _consolidate_keep := ""
var _result_step := 0
var _advance_ids: Array = []
var _briefing := true
var _font: SystemFont
var _setup_tab := "units"
var _setup_unit := ""
var _context_panel: PanelContainer
var _context_hex := ""
var _refit_hex := ""
var _refit_ids: Array = []
var _refit_source := ""
var _box_units: Array = []
var _air_planes: Array = []
var _air_target := ""
var _air_kind := "barrage"
var _barrage_units: Array = []
var _barrage_target := ""
var _barrage_preview: Dictionary = {}
var _barrage_source := ""
var _arrival_index := -1
var _arrival_record := ""
var _arrival_pick := false
var _special_return := ""
var _rebuild_key := ""
var _rebuild_type := ""
var _rebuild_mode := "combat"
var _slow_picks := {}
var _slow_notice := ""
var _start_seed := 0
var _start_scenario := ""
var _agreed_checked := {}
var _chart_screen := "crt"
var _layers := {"image": true, "grid": false, "labels": true, "edges": true, "control": true, "zoc": false}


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
	_start_seed = seed
	_start_scenario = scenario_id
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
	_hud.build(_map, {
		"sides": [
			{"id": "axis", "label": "轴心", "color": Style32.AXIS},
			{"id": "soviet", "label": "苏军", "color": Style32.SOVIET},
		],
		"tileFactory": Callable(self, "_tray_tile"),
	})
	_ui = ActionUI.new(_hud, _font, Callable(self, "_tile_factory"), self, Callable(_map, "screen_center"))
	_hud.requested.connect(_command)
	_hud.stack_picked.connect(_select_unit)
	_hud.stack_context_requested.connect(_stack_context)
	_map.configure(_game, _font)
	_map.hex_selected.connect(_pick_hex)
	_map.inspect_requested.connect(_context_requested)
	_map.hovered.connect(_hover_hex)
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--smolensk-open-board":
			_briefing = false
		elif arg.begins_with("--smolensk-capture="):
			_capture(arg.trim_prefix("--smolensk-capture="))
	_render()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	if _hud.menu_open():
		_hud.close_menu()
	elif _context_panel != null:
		_close_context()
	elif not _briefing:
		if _action != "" and _action not in INSPECT_ACTIONS:
			_dismiss()
		elif _action in INSPECT_ACTIONS:
			_show("")
		elif _setup_unit != "":
			_setup_unit = ""
			_render()
		else:
			_unit_id = ""
			_selected_hex = ""
			_target = ""
			_render()
	get_viewport().set_input_as_handled()


func _command(action: String) -> void:
	match action:
		"advance": _next_phase()
		"minus": _map.zoom_by(0.86, _map.size / 2.0)
		"plus": _map.zoom_by(1.16, _map.size / 2.0)
		"fit": _map.fit()
		"close": _dismiss()
		"undo":
			if not _briefing and _game.state.outcome == "" and _session.can_undo() and _session.undo():
				_unit_id = ""
				_selected_hex = ""
				_target = ""
				_action = ""
				_attackers = []
				_combat_step = 0
				_declaring_defender = false
				_attack_lead = ""
				_defend_lead = ""
				_payment_selected = ""
				_result_step = 0
				_advance_ids = []
				_inspect_id = ""
				_barrage_units = []
				_barrage_target = ""
				_barrage_preview = {}
				_air_planes = []
				_air_target = ""
				_notice = "已撤回上一步"
				_render()
		"status":
			_hud.show_status_menu(_status_menu_items())
		"menu":
			get_tree().change_scene_to_file("res://menu.tscn")
		"settings":
			_hud.show_gear_menu()
		_:
			if action in INSPECT_ACTIONS:
				_show(action)
			elif not _briefing and _game.state.pending.is_empty() and _game.state.outcome == "":
				if action.begins_with("air-") and action == "air-" + _game.actor() \
						and _action != action and _game.state.phase == Phase.AIRCRAFT_REFIT:
					_refit_ids = _box_air_candidates(_game.actor()).map(func(unit: Dictionary) -> String: return str(unit.id))
				_show("" if action == _action else action)


func _pick_hex(hex: String) -> void:
	_close_context()
	_hud.close_menu()
	if _action in INSPECT_ACTIONS:
		_action = ""
	if _briefing or _game.state.outcome != "":
		return
	if _game.is_setup_open():
		_pick_setup_hex(hex)
		return
	if _action == "air-refit" and not _base_at(hex).is_empty():
		_open_refit(hex)
		return
	if _action.begins_with("rail:"):
		var rail_unit := _action.trim_prefix("rail:")
		var moved := _dispatch({"type": "rail-transport", "unitId": rail_unit, "hex": hex})
		if moved.ok:
			_unit_id = rail_unit
			_selected_hex = hex
			_action = ""
		_apply(moved, "")
		return
	if _action == "air":
		_air_target = hex
		_notice = ""
		_render()
		return
	if _action == "arrival" and _arrival_index >= 0:
		_arrival_place(hex, false)
		return
	if _action == "variable-supply":
		var placed := _dispatch({"type": "variable-supply", "hex": hex})
		if placed.ok:
			_notice = "SP 落到 %s，剩余 %d" % [hex, int((placed.value as Dictionary).get("remaining", 0))]
		_render()
		return
	if _action == "special-place" and _special_return != "":
		var placed := _dispatch({"type": "special-return", "unitId": _special_return, "hex": hex})
		if placed.ok:
			_notice = "返场到 %s" % hex
			_special_return = ""
		else:
			_notice = placed.errorMessage
		_render()
		return
	if _action == "rebuild-place" and _rebuild_key != "":
		var rebuilt := _dispatch({"type": "rebuild", "key": _rebuild_key, "hex": hex,
			"steps": 0, "rebuildType": _rebuild_type, "mode": _rebuild_mode})
		if rebuilt.ok:
			var history: Array = _game.state.get("history", [])
			_notice = str(history[history.size() - 1]) if not history.is_empty() else "已重建"
			_rebuild_key = ""
			_rebuild_type = ""
			_action = "rebuild"
		else:
			_notice = rebuilt.errorMessage
		_render()
		return
	if _action == "barrage":
		if _barrage_units.is_empty():
			return
		var preview: Dictionary = _game.artillery_barrage_preview(_barrage_units, hex)
		if preview.ok:
			_barrage_target = hex
			_barrage_preview = preview.value
			var sources: Array = _barrage_preview.get("sources", [])
			_barrage_source = str(sources[0].get("id", "")) if sources.size() == 1 else ""
			_notice = ""
			_render()
		else:
			_notice = preview.errorMessage
			_render()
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
			_submit({"type": "move", "unitId": _unit_id, "target": hex}, "")
			return
	_inspect_hex(hex, false)


func _inspect_hex(hex: String, open_panel: bool) -> void:
	_close_context()
	if _briefing or not _game.state.pending.is_empty():
		return
	_selected_hex = hex
	_target = ""
	_refit_hex = ""
	_refit_ids = []
	_unit_id = ""
	_inspect_id = ""
	if _game.is_setup_open():
		_setup_unit = ""
		for unit: Dictionary in _setup_units(_game.actor(), "units"):
			if unit.hex == hex:
				_setup_unit = unit.id
				break
		_show("")
		return
	for unit: Dictionary in _game.units_at(hex):
		if unit.side == _game.actor():
			_unit_id = unit.id
			break
	_show("unit" if open_panel else "")


func _pick_setup_hex(hex: String) -> void:
	var actor: String = _game.actor()
	var unit: Dictionary = _game.state.units.get(_setup_unit, {})
	if unit.is_empty() or unit.side != actor or unit.get("hex", "") == "":
		_setup_unit = ""
		_selected_hex = hex
		for candidate: Dictionary in _setup_units(actor, _setup_tab):
			if candidate.hex == hex:
				_setup_unit = candidate.id
				break
		_render()
		return
	if unit.hex == hex:
		_selected_hex = hex
		_render()
		return
	var result := _dispatch({"type": "setup-move", "unitId": _setup_unit, "target": hex})
	if result.ok:
		_selected_hex = hex
		_notice = ""
	else:
		_notice = result.errorMessage
	_render()


func _context_requested(hex: String) -> void:
	if _briefing or _game.state.outcome != "" or not _game.state.pending.is_empty():
		return
	_context_hex = hex
	_selected_hex = hex
	var items: Array = []
	if _game.is_setup_open():
		var actor: String = _game.actor()
		var stack: Array = _game.units_at(hex).filter(func(unit: Dictionary): return unit.side == actor)
		if stack.is_empty():
			if not _setup_unit.is_empty() and not _game.state.units.get(_setup_unit, {}).is_empty():
				items.append({"label": "移动到此", "action": _setup_move_selected.bind(hex)})
		else:
			for unit: Dictionary in stack:
				var short := _short_name(unit)
				items.append({"label": "%s · %s" % [short, "取消预备" if unit.get("reserve", false) else "改为预备"],
					"action": _setup_command.bind({"type": "setup-reserve", "unitId": unit.id})})
				if unit.get("combat", false):
					items.append({"label": "%s · 翻面" % short,
						"action": _setup_command.bind({"type": "setup-flip", "unitId": unit.id})})
			if not _setup_unit.is_empty():
				items.append({"label": "选中并查看", "action": _setup_select.bind(stack[0].id)})
	else:
		var stack: Array = _game.units_at(hex)
		var own: Dictionary = {}
		for unit: Dictionary in stack:
			if unit.side == _game.actor() and (unit.id == _unit_id or own.is_empty()):
				own = unit
		var panzer_ids := {}
		for obligation: Dictionary in _game.panzer_dg_obligations():
			for obligated_id: String in obligation.get("unitIds", []):
				panzer_ids[obligated_id] = true
		for unit: Dictionary in stack:
			if unit.side == _game.actor():
				items.append({"label": "选择 %s" % _short_name(unit), "action": _select_from_context.bind(unit.id, hex)})
				if panzer_ids.has(unit.id):
					items.append({"label": "%s · 投 DG（3.4a）" % _short_name(unit), "action": _play_command.bind({"type": "panzer-dg", "unitId": unit.id})})
		if not own.is_empty():
			var short := _short_name(own)
			var consolidation: Dictionary = _game.consolidation_options(own.id)
			if consolidation.ok and not (consolidation.value.options as Array).is_empty():
				items.append({"label": "%s · 整编" % short, "action": _open_consolidate.bind(own.id)})
			if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION] and not _game.state.spent.has(own.id) and _game.move_plan(own.id).ok:
				items.append({"label": "%s · 移动" % short, "action": _select_from_context.bind(own.id, hex)})
			var own_stats: Dictionary = _game.unit_stats(own) if own.get("combat", false) else {}
			if float(own_stats.get("barrage", 0)) >= 1.0 and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION] and not _game.state.spent.has(own.id):
				items.append({"label": "%s · 炮击" % short, "action": _start_barrage.bind(own.id)})
			if _game.state.phase == Phase.MOVEMENT and not _game.state.spent.has(own.id) and own.get("combat", false):
				items.append({"label": "%s · 翻面" % short, "action": _play_command.bind({"type": "flip", "unitId": own.id})})
				if Fuel.needs_fuel(own, _game.actor()):
					items.append({"label": "%s · 供油 1T" % short, "action": _open_fuel.bind(own.id)})
			for release_row: Dictionary in _game.reserve_release_options(hex):
				var release_unit: Dictionary = _game.state.units.get(str(release_row.unitId), own)
				items.append({"label": "%s · 释放预备" % _short_name(release_unit),
					"action": _play_command.bind({"type": "reserve-release", "unitId": str(release_row.unitId)})})
			if _game.state.phase == Phase.MOVEMENT and own.side == _game.actor():
				if _game.is_cargo_carrier(own):
					if int(own.get("cargo", 0)) > 0:
						items.append({"label": "%s · 卸载" % short, "action": _play_command.bind({"type": "transport-unload", "unitId": own.id})})
					if not _game._dumps_at(hex, own.side).is_empty() and int(own.get("cargo", 0)) < _game.transport_capacity(own):
						items.append({"label": "%s · 装载" % short, "action": _play_command.bind({"type": "transport-load", "unitId": own.id})})
				if _game.is_transport_point(own):
					if _game.extender_group(own.id).ok:
						var group_ids: Array = _game.extender_group(own.id).value.ids
						items.append({"label": "%s · 转为延补队" % short,
							"action": _play_command.bind({"type": "extender-convert", "ids": group_ids})})
					items.append({"label": "%s · 合并" % short, "action": _play_command.bind({"type": "transport-merge", "unitId": own.id})})
					if int(own.get("transportPoints", 0)) >= 2:
						items.append({"label": "%s · 拆分" % short, "action": _play_command.bind({"type": "transport-split", "unitId": own.id})})
				if _game.is_extender(own):
					items.append({"label": "%s · 翻回运输点" % short, "action": _play_command.bind({"type": "extender-split", "unitId": own.id})})
				if not _game.rail_targets(own.id).is_empty():
					items.append({"label": "%s · 铁路运输" % short, "action": _start_rail.bind(own.id)})
		var base := _base_at(hex)
		if not base.is_empty() and base.get("side") == _game.actor() and _game.state.phase == Phase.AIRCRAFT_REFIT:
			items.append({"label": "整备基地", "action": _open_refit.bind(hex)})
		var airbase_ops: Array = _game.airbase_options(hex, _game.actor())
		if airbase_ops.has("build"):
			items.append({"label": "修建空军基地", "action": _play_command.bind({"type": "airbase-work", "hex": hex, "operation": "build"})})
		if airbase_ops.has("reduce"):
			items.append({"label": "降低空军基地", "action": _play_command.bind({"type": "airbase-work", "hex": hex, "operation": "reduce"})})
		var hedgehog_ops: Array = _game.hedgehog_options(hex, _game.actor())
		if hedgehog_ops.has("build"):
			items.append({"label": "修建环形工事", "action": _play_command.bind({"type": "hedgehog-work", "hex": hex, "operation": "build"})})
		if hedgehog_ops.has("reduce"):
			items.append({"label": "降低环形工事", "action": _play_command.bind({"type": "hedgehog-work", "hex": hex, "operation": "reduce"})})
		if not _game.dump_blow_options(hex).is_empty():
			items.append({"label": "销毁补给站", "action": _open_dump_blow.bind(hex)})
		var has_active_air := false
		for air_unit: Dictionary in _game.state.units.values():
			if air_unit.kind == "aircraft" and air_unit.side == _game.actor() and air_unit.get("active", false) == true:
				has_active_air = true
				break
		if has_active_air and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
			items.append({"label": "空军任务", "action": _open_air.bind(hex)})
		if not stack.is_empty() or not _game.state.airBases.is_empty():
			items.append({"label": "查看堆叠", "action": _inspect_hex.bind(hex, true)})
		if _game.state.phase == Phase.REINFORCEMENT:
			items.append({"label": "可变增援", "action": _show.bind("repl")})
			items.append({"label": "慢动员", "action": _show.bind("slow")})
			items.append({"label": "特殊补员", "action": _show.bind("special")})
			items.append({"label": "重建", "action": _show.bind("rebuild")})
			items.append({"label": "增援到达", "action": _open_arrival})
		if _game._panzer_rules_active():
			var dump: Dictionary = _game.state.dumps.get("axis:hex:%s" % hex, {})
			if not dump.is_empty() and int(dump.get("tokens", 0)) > 0:
				for group: String in ["guderian", "hoth"]:
					if str(dump.get("panzerGroup", "")) != group:
						var group_label := "Guderian" if group == "guderian" else "Hoth"
						items.append({"label": "补给归 %s（3.4b）" % group_label,
							"action": _play_command.bind({"type": "dump-panzer", "dumpId": "axis:hex:%s" % hex, "group": group})})
		var security: Dictionary = _game.security_review()
		if security.get("placeAt", []).has(hex):
			items.append({"label": "放置治安标记", "action": _play_command.bind({"type": "security-place", "hex": hex})})
		if security.get("removeAt", []).has(hex) and _game.state.phase == Phase.CLEANUP:
			items.append({"label": "移除治安标记", "action": _play_command.bind({"type": "security-remove", "hex": hex})})
		if items.is_empty():
			return
	_render()
	_show_context(items)


func _short_name(unit: Dictionary) -> String:
	return ActionUI.short_name(unit)


func _setup_select(id: String) -> void:
	_setup_unit = id
	var unit: Dictionary = _game.state.units.get(id, {})
	if not unit.is_empty():
		_selected_hex = unit.hex
		if unit.kind == "aircraft":
			_setup_tab = "air"
	_render()


func _setup_move_selected(hex: String) -> void:
	if _setup_unit.is_empty():
		return
	_pick_setup_hex(hex)


func _setup_command(action: Dictionary) -> void:
	_close_context()
	var result := _dispatch(action)
	_notice = "" if result.ok else result.errorMessage
	var unit: Dictionary = _game.state.units.get(str(action.get("unitId", "")), {})
	if not unit.is_empty() and unit.hex != "":
		_selected_hex = unit.hex
	_render()


func _play_command(action: Dictionary) -> void:
	_close_context()
	_submit(action, "unit")


func _start_rail(id: String) -> void:
	_close_context()
	_unit_id = id
	_action = "rail:" + id
	_notice = ""
	_render()


func _open_fuel(id: String) -> void:
	_close_context()
	_unit_id = id
	_show("fuel")


func _close_context() -> void:
	if _context_panel != null and is_instance_valid(_context_panel):
		_context_panel.queue_free()
	_context_panel = null
	_context_hex = ""


func _show_context(items: Array) -> void:
	_close_context()
	_context_hex = _selected_hex
	var panel: PanelContainer = _ui.show_context(items, _context_hex)
	panel.connect("picked", _on_context_picked)
	_context_panel = panel


func _on_context_picked(_label: String, item: Dictionary) -> void:
	var action: Variant = item.get("action", null)
	if action is Callable and (action as Callable).is_valid():
		(action as Callable).call()


func _hover_hex(hex: String) -> void:
	_hover = hex
	_update_hex_box()


func _show(action: String) -> void:
	if action == "":
		_refit_ids = []
	_action = action
	_supply_pick = []
	_notice = ""
	_hud.close_menu()
	_render()


func _dismiss() -> void:
	if _action in INSPECT_ACTIONS:
		_show("")
		return
	if not _game.state.pending.is_empty() or _briefing or _game.state.outcome != "":
		return
	_target = ""
	_payment_selected = ""
	_supply_pick = []
	_refit_hex = ""
	_refit_ids = []
	_barrage_units = []
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_air_planes = []
	_air_target = ""
	_consolidate_keep = ""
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
	var action := "supply" if _game.state.phase == Phase.SUPPLY else ("arrival" if _game.state.phase == Phase.REINFORCEMENT else "")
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
		if action != "supply-pay":
			_supply_pick = []
		_action = action
	_render()


func _render() -> void:
	if _map == null:
		return
	_close_context()
	var pending: Dictionary = _game.state.pending
	var setup_open: bool = _game.is_setup_open()
	var inspection: bool = _action in INSPECT_ACTIONS
	var mode := _action
	if setup_open and not inspection:
		mode = "setup"
	if not inspection:
		if mode.begins_with("supply") or pending.get("kind") == "attrition":
			mode = "supply"
		if not pending.is_empty() or _briefing or _game.state.outcome != "":
			mode = "supply" if pending.get("kind") == "attrition" else "sheet"
	var show := mode != "" or setup_open
	_hud.set_band_side("" if _briefing else _game.actor())
	_hud.reset_drawer(show, mode)
	_map.show_image = bool(_layers.image)
	_map.show_grid = bool(_layers.grid)
	_map.show_labels = bool(_layers.labels)
	_map.show_edges = bool(_layers.edges)
	_map.show_control = bool(_layers.control)
	_map.show_zoc = bool(_layers.zoc)
	_map.selected = _selected_hex if _target == "" else _target
	_map.focused_unit = _setup_unit if setup_open else _unit_id
	_map.visible_side = _game.actor() if setup_open and not _briefing else ""
	_map.preview = []
	_map.reach = {}
	_map.coverage = {}
	_map.payment_hexes = {}
	if _action == "barrage" and _barrage_preview.is_empty() and not _barrage_units.is_empty():
		for candidate: String in _barrage_target_hexes():
			_map.reach[candidate] = true
	if _action == "air":
		_map.selected = _air_target if _air_target != "" else _selected_hex
		if not _air_planes.is_empty():
			for candidate: String in _air_target_hexes():
				_map.reach[candidate] = true
	_payment = []
	var stack: Array = _game.units_at(_selected_hex)
	if _action == "variable-supply":
		for candidate: String in _game.variable_supply_candidates():
			_map.reach[candidate] = true
	if _action == "arrival" and _arrival_index >= 0:
		var data: Dictionary = _game.arrival_plan()
		if _arrival_index < data.demands.size():
			for candidate: Variant in data.demands[_arrival_index].candidates:
				_map.reach[str(candidate)] = true
	if _action == "special-place" and _special_return != "":
		for candidate: String in _game.special_return_candidates():
			_map.reach[candidate] = true
	if _action == "rebuild-place" and _rebuild_key != "":
		for candidate: String in _game.rebuild_hexes(_rebuild_key):
			_map.reach[candidate] = true
	if setup_open and not _briefing:
		stack = stack.filter(func(unit: Dictionary): return unit.side == _game.actor())
	if inspection:
		_inspection_drawer()
	elif _briefing:
		_brief_drawer()
	elif setup_open:
		_setup_drawer()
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
			"air-refit": _refit_drawer()
			"move": _move_drawer()
			"unit": _unit_drawer()
			"combat": _combat_drawer()
			"supply", "supply-pay": _supply_drawer()
			"dump-blow": _dump_blow_drawer()
			"consolidate": _consolidate_drawer()
			"barrage": _barrage_drawer()
			"air": _air_drawer()
			"arrival": _arrival_drawer()
			"repl", "variable-supply": _variable_drawer()
			"special", "special-place": _special_drawer()
			"slow": _slow_drawer()
			"rebuild", "rebuild-place": _rebuild_drawer()
			"": _plot_reach()
			_: _inspection_drawer()
	_hud.finish_drawer()
	_hud.set_drawer_locked(_briefing or setup_open or _game.state.outcome != "" or not pending.is_empty())
	_hud.show_band_selection(_action)
	_hud.update_tray(stack, _game.catalog.groundUnits, _setup_unit if setup_open and not inspection else ("" if inspection else _unit_id),
		show and mode not in ["unit", "move", "view-settings", "setup"])
	_update_hex_box()
	_update_status()
	if show and mode not in ["unit", "move", "view-settings"] and _action == "combat" or (
			show and mode not in ["unit", "move", "view-settings"] and (not pending.is_empty() or _payment_selected != "")):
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
		_game.fort_level(hex))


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
	var setup_open: bool = _game.is_setup_open() and not _briefing
	var flow := "决策方 %s   %s" % [decision, "初设" if _game.is_setup_open() else TITLES[phase] + "阶段"]
	var step := "开局" if _briefing else ""
	if _action == "move":
		step = "模式与移动"
	elif _action.begins_with("supply"):
		step = "补给检查"
	elif _action == "combat" or not state.pending.is_empty():
		step = "待确认"
	if step != "" and not _action in INSPECT_ACTIONS:
		flow += " · " + step
	var date_parts: PackedStringArray = _game.board.date.split("-")
	var date := "%d.%d.%d" % [int(date_parts[0]), int(date_parts[1]), int(date_parts[2])]
	var when := "%s   回合 %s/%s   %s" % [date, state.turn,
		_game.scenario.turnDates.size(), "受限飞行" if state.weather.air == "limited" else "正常飞行"]
	var counts := {"axis": 0, "soviet": 0}
	for hex: String in state.control:
		var who: String = state.control[hex]
		if counts.has(who):
			counts[who] += 1
	var score := "控制  轴 %d · 苏 %d" % [counts.axis, counts.soviet]
	var hint := "开局" if _briefing else ("完成初设" if setup_open else ("结算" if phase == Phase.CLEANUP else "推进至下一阶段"))
	_hud.set_advance_visible(not _briefing and not setup_open and state.outcome == "")
	_hud.set_undo_available(not _briefing and state.outcome == "" and _session.can_undo())
	_hud.update_footer(when, flow, _notice, score, hint, not state.pending.is_empty() or state.outcome != "")


func _status_menu_items() -> Array:
	var items: Array = [
		{"label": "操作反馈", "action": "feedback"},
		{"label": "记录轨与盒", "action": "record"},
		{"label": "增援", "action": "reinfostatus"},
	]
	if _game.state.phase == Phase.SUPPLY:
		items.append({"label": "补给账本", "action": "supplyledger"})
	items.append({"label": "胜利条件", "action": "victory"})
	return items


func _scenario_title() -> String:
	var sid := str(_game.scenario.manifest.get("scenarioId", ""))
	return SCENARIO_TITLES.get(sid, str(_game.scenario.scenario.get("name", "斯摩棱斯克")))


func _brief_drawer() -> void:
	var profile := str(_game.scenario.manifest.data.get("victoryProfile", "intro"))
	var title := _scenario_title()
	_heading(title, "剧本目标")
	_kv("先行动", _side(str(_game.scenario.manifest.setup.get("first", "axis"))))
	_kv("回合", "%d 回合" % int(_game.scenario.manifest.setup.get("turns", 1)))
	_rule()
	if profile == "intro":
		var victory: Dictionary = _game.rule_data().victory
		var vhexes: Array = victory.cities.axis.Vitebsk
		_row("大胜  ·  控制维捷布斯克 %s" % " 与 ".join(PackedStringArray(vhexes)), Style32.TITLE)
		_row("小胜  ·  %s 均无法追溯苏军抽象补给" % "、".join(PackedStringArray(vhexes)))
	else:
		var victory: Dictionary = _game.rule_data().victory
		if profile == "short":
			_row("终局  ·  轴 %s  /  苏 %s" % [victory.shortFinal.axis, victory.shortFinal.soviet], Style32.TITLE)
		else:
			_row("大胜  ·  轴 %s  /  苏 %s" % [victory.decisive.axis, victory.decisive.soviet], Style32.TITLE)
			_row("终局  ·  轴 %s  /  苏 %s" % [victory.final.axis, victory.final.soviet])
	var options: Array = _game.catalog.documents.scenarios.get("agreedOptions", {}).get("items", [])
	if not options.is_empty():
		_rule()
		_row("开局共识", Style32.TITLE)
		for raw: Variant in options:
			var item := str(raw)
			var check := CheckBox.new()
			check.text = item
			check.button_pressed = _agreed_checked.has(item)
			check.add_theme_font_size_override("font_size", 11)
			check.toggled.connect(_toggle_agreed.bind(item))
			_hud.content.add_child(check)
	_add_action("进入初设" if _game.is_setup_open() else "开局", _start_with_agreed, true)


func _toggle_agreed(pressed: bool, item: String) -> void:
	if pressed:
		_agreed_checked[item] = true
	else:
		_agreed_checked.erase(item)


func _start_with_agreed() -> void:
	if not _agreed_checked.is_empty():
		var options := {"agreedOptions": _agreed_checked.keys()}
		var opened := Match.start(_start_seed, _start_scenario, options)
		if not opened.ok:
			_notice = opened.errorMessage
			_render()
			return
		_game = opened.value
		_session = MatchSession.from_match(_game)
		_starting_units = _game.state.units.duplicate(true)
		_map.configure(_game, _font)
	_briefing = false
	_show("")


func _end_drawer() -> void:
	var labels := {"major": "轴心方大胜", "minor": "轴心方小胜", "axis": "轴心方胜", "soviet": "苏军胜", "draw": "平局"}
	_heading(_scenario_title(), "终局")
	_kv("结果", str(labels.get(str(_game.state.outcome), str(_game.state.outcome))))
	_kv("回合", "%d / %d" % [int(_game.state.turn), _game.scenario.turnDates.size()])
	_add_action("重新开局", func(): get_tree().reload_current_scene(), true)


func _setup_drawer() -> void:
	var actor: String = _game.actor()
	_heading("初设与开局", "IV / 2.2  ·  " + _side(actor))
	var tabs: Control = _hud.tabs
	_match_setup_unit(actor)
	for entry: Array in SETUP_TABS:
		var key := str(entry[0])
		var active: bool = key == _setup_tab
		var count: int = _setup_units(actor, key).size()
		var button := Style32.button("%s  %d" % [str(entry[1]), count], _set_setup_tab.bind(key), active)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 32
		button.add_theme_font_size_override("font_size", 10)
		if count == 0 and not active:
			button.add_theme_color_override("font_color", Style32.MUTED)
		tabs.add_child(button)
	var list := _setup_units(actor, _setup_tab)
	if not _setup_unit.is_empty() and _game.state.units.has(_setup_unit):
		var unit: Dictionary = _game.state.units[_setup_unit]
		_rule()
		_kv(_short_name(unit), "%s  ·  %s" % [unit.hex if unit.hex != "" else "盒",
			("预备 " if unit.get("reserve", false) else "") + ("移动面" if unit.get("moveMode", false) else "战斗面")])
		if unit.kind != "aircraft":
			_kv("步数", "%d / %d" % [int(unit.get("steps", 0)), int(unit.get("printedSteps", unit.get("steps", 0)))])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		_hud.content.add_child(row)
		var cancel := Style32.button("取消选格", _setup_cancel)
		cancel.custom_minimum_size.y = 24
		cancel.add_theme_font_size_override("font_size", 11)
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cancel)
		if unit.kind != "aircraft" and unit.get("combat", false):
			var flip := Style32.button("翻面", _setup_command.bind({"type": "setup-flip", "unitId": unit.id}))
			flip.custom_minimum_size.y = 24
			flip.add_theme_font_size_override("font_size", 11)
			flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(flip)
			var reserve := Style32.button("预备", _setup_command.bind({"type": "setup-reserve", "unitId": unit.id}))
			reserve.custom_minimum_size.y = 24
			reserve.add_theme_font_size_override("font_size", 11)
			reserve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(reserve)
		_rule()
	if _setup_tab == "units":
		_map.reach = {}
	elif _setup_tab == "sp":
		var own_dumps: Array = []
		for dump: Dictionary in _game.state.dumps.values():
			if dump.side == actor and int(dump.tokens) > 0:
				own_dumps.append(dump)
		for dump: Dictionary in own_dumps:
			_kv(dump.hex, "%d T" % int(dump.tokens))
	var grid := _grid()
	for unit: Dictionary in list:
		_tile(grid, unit, unit.id == _setup_unit, _setup_select.bind(unit.id))
	if list.is_empty():
		_row("—", Style32.MUTED)
	_hud.note.text = "%d 枚" % list.size()
	_add_action("完成初设", func(): _dispatch_and_render({"type": "advance"}), true)


func _setup_cancel() -> void:
	_setup_unit = ""
	_notice = ""
	_render()


func _dispatch_and_render(action: Dictionary) -> void:
	var result := _dispatch(action)
	if result.ok:
		_setup_unit = ""
		_notice = ""
		_target = ""
		_render()
	else:
		_notice = result.errorMessage
		_render()


func _set_setup_tab(key: String) -> void:
	_setup_tab = key
	_setup_unit = ""
	_render()


func _match_setup_unit(actor: String) -> void:
	if _setup_unit.is_empty():
		return
	var unit: Dictionary = _game.state.units.get(_setup_unit, {})
	if unit.is_empty() or unit.side != actor:
		_setup_unit = ""


func _setup_units(actor: String, kind: String) -> Array:
	var list: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.side != actor:
			continue
		if kind == "units" and unit.kind == "ground" and unit.hex != "":
			list.append(unit)
		elif kind == "sp" and unit.kind == "transport" and unit.hex != "":
			list.append(unit)
		elif kind == "air" and unit.kind == "aircraft" and unit.hex != "":
			list.append(unit)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.hex != b.hex:
			return a.hex < b.hex
		return a.id < b.id)
	return list


func _inspection_drawer() -> void:
	if _action.begins_with("air-") or _action.begins_with("dead-") or _action.begins_with("offmap-"):
		_boxes_drawer()
		return
	match _action:
		"view-settings":
			_settings_view()
		"exit":
			_heading("退出对局")
			_add_action("取消", _show.bind(""))
			_add_action("退出", func(): get_tree().change_scene_to_file("res://menu.tscn"), true)
		"log":
			_heading("战报")
			if _game.state.history.is_empty():
				_row("暂无记录", Style32.MUTED)
			for message: String in _game.state.history:
				_row(message)
		"tables":
			_charts_view()
		"track":
			_capacity_view()
		"feedback":
			_feedback_view()
		"record":
			_record_view()
		"reinfostatus":
			_reinforcement_status_view()
		"supplyledger":
			_supply_ledger_view()
		"victory":
			_victory_view()
		_:
			_victory_view()


func _settings_view() -> void:
	_heading("设置")
	_row("视图", Style32.TITLE)
	for option: Array in LAYER_OPTIONS:
		var key := str(option[0])
		var check := CheckBox.new()
		check.text = str(option[1])
		check.button_pressed = bool(_layers.get(key, false))
		check.add_theme_font_size_override("font_size", 11)
		check.toggled.connect(_toggle_layer.bind(key))
		_hud.content.add_child(check)
	_rule()
	_row("对局控制", Style32.TITLE)
	_kv("对局模式", "本地热座")
	var viewer := "当前行动方 · " + _side(_game.actor())
	if _briefing:
		viewer = "初设方 · " + _side(_game.actor())
	_kv("视角", viewer)
	var state: String = _game.state.outcome
	if state != "":
		_rule()
		_kv("对局", "已终局")


func _toggle_layer(pressed: bool, key: String) -> void:
	_layers[key] = pressed
	_map.show_image = bool(_layers.image)
	_map.show_grid = bool(_layers.grid)
	_map.show_labels = bool(_layers.labels)
	_map.show_edges = bool(_layers.edges)
	_map.show_control = bool(_layers.control)
	_map.show_zoc = bool(_layers.zoc)
	_map.queue_redraw()


func _charts_view() -> void:
	_heading("表")
	for entry: Array in CHART_SCREENS:
		var key := str(entry[0])
		var button := Style32.button(str(entry[1]), _set_chart_screen.bind(key), key == _chart_screen)
		button.custom_minimum_size.y = 24
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 11)
		_hud.tabs.add_child(button)
	var scans: Array = _game.catalog.get("documents", {}).get("panelScans", {}).get("scans", [])
	for scan: Dictionary in scans:
		if str(scan.get("screen", "")) != _chart_screen:
			continue
		_add_scan(str(scan.get("image", "")), str(scan.get("title", "")))


func _set_chart_screen(key: String) -> void:
	_chart_screen = key
	_render()


func _add_scan(image: String, caption: String) -> void:
	var texture := Assets.aux_texture(image)
	if texture == null:
		_row("缺少素材  %s" % image, Style32.MUTED)
		return
	var width := maxf(220.0, float(Style32.SHEET_WIDTH - 18))
	var item := TextureRect.new()
	item.texture = texture
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.custom_minimum_size = Vector2(width, roundf(width * float(texture.get_height()) / float(texture.get_width())))
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.content.add_child(item)
	if caption != "":
		var label := Style32.label(caption, Style32.DIM, 11)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hud.content.add_child(label)
	_rule()


func _capacity_view() -> void:
	_heading("容量轨", "1.2")
	var cards: Array = _game.catalog.get("documents", {}).get("auxCards", {}).get("cards", [])
	for card: Dictionary in cards:
		if str(card.get("boxKind", "")) == "capacity_track":
			_add_scan(str(card.get("image", "")), str(card.get("name", "")))
			break
	for side: String in ["axis", "soviet"]:
		_kv(_side(side), "%s" % _game.scenario.scenario.setup.railCap[side])


func _feedback_view() -> void:
	_heading("操作反馈", "最近 6 条")
	if _notice != "":
		_row(_notice, Style32.ALERT)
	var history: Array = _game.state.history
	var start := maxi(0, history.size() - 6)
	for index in range(history.size() - 1, start - 1, -1):
		_row(str(history[index]))
	if _notice == "" and history.is_empty():
		_row("暂无反馈", Style32.MUTED)


func _record_view() -> void:
	_heading("记录轨与盒")
	var side: String = _game.actor()
	var state: Dictionary = _game.state
	var date := _short_date(_game.board.date)
	var dates: int = _game.scenario.turnDates.size()
	var rail: Dictionary = _game.scenario.scenario.setup.railCap
	var cache: Dictionary = state.get("supplyCaches", {})
	var dead: Array = state.get("deadPile", [])
	var cards: Array = _game.catalog.get("documents", {}).get("auxCards", {}).get("cards", [])
	var box_count := 0
	for card: Dictionary in cards:
		if str(card.get("side", "")) in [side, "both"]:
			box_count += 1
	var air_in_box := 0
	for unit: Dictionary in state.units.values():
		if unit.side == side and unit.kind == "aircraft" and unit.hex == "":
			air_in_box += 1
	var drawn: Array[String] = []
	for item: Dictionary in state.get("formationDraw", []):
		for formation: String in item.get("formations", []):
			drawn.append(formation)
	var rows: Array = [
		["回合", "T%d · %s" % [int(state.turn), date]],
		["轨位", "%d/%d" % [int(state.turn), dates]],
		["天气", "正常飞行" if state.weather.air == "normal" else "受限飞行"],
		["铁路容量", "轴 %s · 苏 %s" % [rail.axis, rail.soviet]],
		["缓存 · %s" % _side(side), str(int(cache.get(side, 0)))],
		["盒 · 名册 · %s" % _side(side), "%d 盒" % box_count],
		["死亡堆", "%d 枚" % dead.size()],
		["损毁池", "—"],
		["编队抽牌", "、".join(drawn) if not drawn.is_empty() else "—"],
		["空军盒 · %s" % _side(side), "%d 枚" % air_in_box],
	]
	for row: Array in rows:
		_kv(str(row[0]), str(row[1]))


func _short_date(text: String) -> String:
	var parts := text.split("-")
	if parts.size() != 3:
		return text
	return "%d.%d.%d" % [int(parts[0]), int(parts[1]), int(parts[2])]


func _reinforcement_status_view() -> void:
	_heading("增援", _short_date(_game.board.date))
	var plan: Dictionary = _game.arrival_plan()
	var pending_demands := 0
	for demand: Dictionary in plan.demands:
		if not bool(demand.get("placed", false)):
			pending_demands += 1
	var undone := 0
	for removal: Dictionary in plan.removals:
		if not bool(removal.done):
			undone += 1
	_kv("到达", "%d 项未落位" % pending_demands)
	_kv("移除", "%d 项未执行" % undone)
	var holdings: Dictionary = _game.state.get("replHoldings", {}).get(_game.actor(), {})
	_kv("Ftr / Tac", "%d / %d" % [int(holdings.get("ftr", 0)), int(holdings.get("tac", 0))])
	_kv("Pax / Eq", "%d / %d" % [int(holdings.get("pax", 0)), int(holdings.get("eq", 0))])
	var record: Dictionary = _game.variable_reinforcement_record(_game.actor())
	if not record.is_empty():
		_rule()
		_row(str(record.get("detail", "")))
	if _game.state.phase == Phase.REINFORCEMENT and _game.state.pending.is_empty() and _game.state.outcome == "":
		_add_action("增援表", _show.bind("repl"), true)
		_add_action("到达投放", _open_arrival)
		_add_action("重建", _show.bind("rebuild"))


func _supply_ledger_view() -> void:
	_heading("补给账本", "12.6")
	var caches: Dictionary = _game.state.get("supplyCaches", {})
	_kv("缓存 · 轴心", str(int(caches.get("axis", 0))))
	_kv("缓存 · 苏军", str(int(caches.get("soviet", 0))))
	_rule()
	for side: String in ["axis", "soviet"]:
		for dump: Dictionary in _game.state.dumps.values():
			if dump.side == side and int(dump.tokens) > 0:
				_kv("%s · %s" % [_side(side), dump.hex], "%d T" % int(dump.tokens))
	var rows: Array = Supply.groups(_game)
	if not rows.is_empty():
		_rule()
		var unresolved := 0
		for row: Dictionary in rows:
			if row.has("unitIds"):
				unresolved += 1
		_kv("待处理堆叠", str(unresolved))
	if _game.state.phase == Phase.SUPPLY and _game.state.pending.is_empty() and _game.state.outcome == "":
		_add_action("补给阶段", _show.bind("supply"), true)


func _victory_view() -> void:
	_heading("胜利条件", "5.0")
	var manifest: Dictionary = _game.scenario.manifest
	var profile := str(manifest.data.get("victoryProfile", "intro"))
	var config: Dictionary = _game.catalog.get("victoryConfig", {})
	var control: Dictionary = _game.state.control
	_kv("剧本", _scenario_title())
	if profile == "intro":
		var vhexes: Array = config.get("cities", {}).get("axis", {}).get("Vitebsk", [])
		var held := 0
		for hex: String in vhexes:
			if control.get(hex, "") == "axis":
				held += 1
		_kv("维捷布斯克", "%d/%d" % [held, vhexes.size()])
		_row("大胜：控制 %s" % " 与 ".join(PackedStringArray(vhexes)), Style32.TITLE)
		_row("小胜：%s 均无法追溯苏军抽象补给" % "、".join(PackedStringArray(vhexes)))
	else:
		var listed: Array = config.get("shortListedHexes" if profile == "short" else "listedHexes", [])
		var counts := {"axis": 0, "soviet": 0}
		for hex: String in listed:
			var owner: String = control.get(hex, "")
			if counts.has(owner):
				counts[owner] += 1
		var threshold: Dictionary = config.get("shortFinal" if profile == "short" else "final", {})
		_kv("目标格", "轴 %d/%s · 苏 %d/%s" % [counts.axis, threshold.get("axis", "—"),
			counts.soviet, threshold.get("soviet", "—")])
		for side: String in ["axis", "soviet"]:
			var cities: Dictionary = config.get("cities", {}).get(side, {})
			var parts: Array[String] = []
			for city: String in cities:
				var all_held := true
				for hex: String in cities[city]:
					if control.get(hex, "") != side:
						all_held = false
						break
				parts.append("%s%s" % [city, "✓" if all_held else "·"])
			_row("%s：%s" % [_side(side), "  ".join(parts)], Style32.DIM)
		if profile == "standard" and _game.board.date >= str(config.get("decisiveFrom", "")):
			var decisive: Dictionary = config.get("decisive", {})
			_kv("决胜线", "轴 %s · 苏 %s" % [decisive.get("axis", "—"), decisive.get("soviet", "—")])
	var outcome := str(_game.state.outcome)
	if outcome != "":
		_rule()
		var labels := {"major": "轴心方大胜", "minor": "轴心方小胜", "axis": "轴心方胜", "soviet": "苏军胜", "draw": "平局"}
		_kv("结果", str(labels.get(outcome, outcome)))


func _boxes_drawer() -> void:
	var kind := _action.get_slice("-", 0)
	var side := _action.get_slice("-", 1)
	var labels := {"air": "空军盒", "dead": "死亡堆", "offmap": "地图外盒"}
	_heading(_side(side) + labels[kind], "1.4" if kind != "dead" else "")
	var box_kind: String = str({"air": "air_box", "dead": "dead_pile", "offmap": "offboard"}.get(kind, ""))
	var cards: Array = _game.catalog.get("documents", {}).get("auxCards", {}).get("cards", [])
	var card := {}
	for entry: Dictionary in cards:
		if str(entry.get("boxKind", "")) == box_kind and str(entry.get("side", "")) == side:
			card = entry
			break
	if not card.is_empty():
		_add_scan(str(card.get("image", "")), str(card.get("name", "")))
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
	_box_units = units
	var refit_box: bool = kind == "air" and side == _game.actor() and _game.state.phase == Phase.AIRCRAFT_REFIT
	var grid := _grid()
	for unit: Dictionary in units:
		if refit_box and unit.get("active", false) != true:
			_tile(grid, unit, unit.id in _refit_ids, _toggle_box_air.bind(unit.id))
		else:
			_tile(grid, unit, false)
	if refit_box:
		var refit := _add_action("整备 %d 架" % _refit_ids.size(), _refit_air_box, true)
		refit.disabled = _refit_ids.is_empty()

func _box_air_candidates(side: String) -> Array:
	var rows: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.side == side and unit.kind == "aircraft" and unit.hex == "" and unit.get("active", false) != true:
			rows.append(unit)
	return rows


func _base_at(hex: String) -> Dictionary:
	for base: Dictionary in _game.state.airBases:
		if base.get("hex") == hex and base.get("kind", "hex") == "hex":
			return base
	return {}


func _select_from_context(id: String, hex: String) -> void:
	_close_context()
	_unit_id = id
	_selected_hex = hex
	_target = ""
	_show("unit")


func _open_refit(hex: String) -> void:
	_close_context()
	var reason: String = _game.refit_block_reason(hex)
	_refit_hex = hex
	_refit_source = ""
	if reason != "":
		_refit_ids = []
		_action = "air-refit"
		_notice = reason
		_render()
		return
	_refit_ids = _game.refit_candidates(hex).map(func(unit: Dictionary) -> String: return unit.id)
	var sources: Array = _game.refit_payment_sources(hex)
	if not sources.is_empty():
		_refit_source = str(sources[0].id)
	_show("air-refit")


func _toggle_refit(id: String) -> void:
	if id in _refit_ids:
		_refit_ids.erase(id)
	else:
		_refit_ids.append(id)
	_render()


func _choose_refit_source(id: String) -> void:
	_refit_source = id
	_render()


func _confirm_refit() -> void:
	_submit({"type": "refit-base", "hex": _refit_hex, "aircraftIds": _refit_ids.duplicate(), "source": _refit_source}, "air-refit")


func _refit_drawer() -> void:
	_heading("整备基地", "15.1")
	var base := _base_at(_refit_hex)
	_kv(_refit_hex, "等级 %d" % int(base.get("level", 1)))
	var candidates: Array = _game.refit_candidates(_refit_hex)
	_kv("待整备", "%d 架 / 容量 %d" % [candidates.size(), _game.refit_capacity(_refit_hex)])
	var grid := _grid()
	for unit: Dictionary in candidates:
		_tile(grid, unit, unit.id in _refit_ids, _toggle_refit.bind(unit.id))
	_rule()
	var sources: Array = _game.refit_payment_sources(_refit_hex)
	for source: Dictionary in sources:
		var active: bool = str(source.id) == _refit_source
		var button := Style32.button("%s · %dT" % [source.hex, int(source.tokens)], _choose_refit_source.bind(str(source.id)), active)
		_hud.content.add_child(button)
	_add_action("取消", _dismiss)
	_add_action("确认整备 1T", _confirm_refit, true)


func _toggle_box_air(id: String) -> void:
	if id in _refit_ids:
		_refit_ids.erase(id)
	else:
		_refit_ids.append(id)
	_render()


func _refit_air_box() -> void:
	var ids := _refit_ids.filter(func(id: String) -> bool:
		var unit: Dictionary = _game.state.units.get(id, {})
		return not unit.is_empty() and unit.kind == "aircraft" and unit.hex == "" and unit.side == _game.actor() and unit.get("active", false) != true)
	_submit({"type": "refit-air-box", "aircraftIds": ids}, "air-" + _game.actor())


func _start_barrage(id: String) -> void:
	_barrage_units = [id]
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_air_target = ""
	_show("barrage")


func _barrage_target_hexes() -> Array:
	var seen := {}
	var rows: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.get("side") == _game.actor() or unit.get("combat", false) != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or seen.has(hex):
			continue
		seen[hex] = true
		if _game.artillery_barrage_preview(_barrage_units, hex).ok:
			rows.append(hex)
	return rows


func _barrage_drawer() -> void:
	_heading("炮兵炮击", "10.0")
	if not _barrage_preview.is_empty():
		_barrage_pay_drawer()
		return
	_hud.set_steps(["炮兵", "目标"], 0)
	var grid := _grid()
	for unit: Dictionary in _game.artillery_candidates():
		var chosen: bool = unit.id in _barrage_units
		_tile(grid, unit, chosen, _toggle_barrage.bind(unit.id))
	_rule()
	_kv("已选", "%d 门" % _barrage_units.size())
	_add_action("取消", _dismiss)


func _barrage_pay_drawer() -> void:
	_hud.set_steps(["炮兵", "目标", "补给"], 2)
	var grid := _grid()
	for id: String in _barrage_units:
		if _game.state.units.has(id):
			_tile(grid, _game.state.units[id], true)
	_kv("目标", _barrage_target)
	_kv("强度", _number_text(float(_barrage_preview.get("strength", 0))))
	var columns: Array = _game.barrage_table("barrage").get("columns", [])
	var initial := int(_barrage_preview.get("initialColumn", 0))
	var final := int(_barrage_preview.get("column", 0))
	if initial < columns.size() and final < columns.size():
		_kv("列位", "%s → %s" % [str(columns[initial]), str(columns[final])])
	_kv("费用", "%dT" % int(_barrage_preview.get("cost", 0)))
	_kv("观察员", "有" if _barrage_preview.get("hasSpotter", false) else "无")
	var shifts: Dictionary = _barrage_preview.get("shifts", {})
	for key: String in ["density", "terrain", "hedgehog", "spotter", "strategicTarget", "shortRange"]:
		var amount := float(shifts.get(key, 0))
		if not is_zero_approx(amount):
			_kv(_shift_label(key), "%+d" % int(roundi(amount)))
	_rule()
	var sources: Array = _barrage_preview.get("sources", [])
	if int(_barrage_preview.get("cost", 0)) > 0:
		if sources.is_empty():
			_kv("补给", "不可用")
		else:
			var entries: Array = []
			for entry: Dictionary in sources:
				entries.append({"id": str(entry.get("id", "")),
					"label": "%s · %dT" % [str(entry.get("hex", "")), int(entry.get("tokens", 0))]})
			_ui.chips(_hud.content, entries, _choose_barrage_source, _barrage_source)
	_add_action("返回", _barrage_back)
	var fire := _add_action("开火", _barrage_fire, true)
	fire.disabled = int(_barrage_preview.get("cost", 0)) > 0 and _barrage_source == ""


func _shift_label(key: String) -> String:
	match key:
		"density": return "密度"
		"terrain": return "地形"
		"hedgehog": return "环形工事"
		"spotter": return "缺观察员"
		"strategicTarget": return "战略目标"
		"shortRange": return "近距空袭"
	return key


func _number_text(value: float) -> String:
	return str(int(roundi(value))) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.01))


func _choose_barrage_source(id: String) -> void:
	_barrage_source = id
	_render()


func _barrage_back() -> void:
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_render()


func _barrage_fire() -> void:
	var result: Dictionary = _dispatch({"type": "artillery-barrage", "units": _barrage_units,
		"target": _barrage_target, "source": _barrage_source})
	if not result.ok:
		_notice = result.errorMessage
		_render()
		return
	_notice = "炮击 %s：%s" % [_barrage_target, str(result.value.get("code", ""))]
	_barrage_units = []
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_dismiss()


func _toggle_barrage(id: String) -> void:
	if id in _barrage_units:
		_barrage_units.erase(id)
	else:
		_barrage_units.append(id)
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_render()


func _open_air(hex: String) -> void:
	_air_target = hex
	_air_kind = _default_air_kind(hex)
	_air_planes = []
	_notice = ""
	_show("air")


func _default_air_kind(hex: String) -> String:
	var side: String = _game.actor()
	var base := _base_at(hex)
	if not base.is_empty() and base.get("side") == side:
		return "base-transfer"
	var enemy_ground := false
	var enemy_plane := false
	for unit: Dictionary in _game.units_at(hex):
		if unit.side != side:
			enemy_ground = enemy_ground or unit.get("combat", false)
			enemy_plane = enemy_plane or (unit.kind == "aircraft" and unit.get("active", false))
	if enemy_ground:
		return "barrage"
	if not base.is_empty() and base.get("side") != side:
		return "fighter-sweep" if enemy_plane else "barrage"
	for neighbor: String in _game.board.neighbors_of(hex):
		if _game.board.edge_of(hex, neighbor).get("rail") == true:
			return "trainbusting"
	return "air-drop"


func _active_planes() -> Array:
	var rows: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.kind == "aircraft" and unit.side == _game.actor() and unit.get("active", false) == true \
				and int(unit.get("steps", 0)) > 0:
			rows.append(unit)
	return rows


func _set_air_kind(kind: String) -> void:
	if _air_kind == kind:
		return
	_air_kind = kind
	_air_planes = []
	_notice = ""
	_render()


func _air_drawer() -> void:
	_heading("空军任务", _air_target)
	var entries: Array = []
	for entry: Array in AIR_KINDS:
		entries.append({"id": str(entry[0]), "label": str(entry[1])})
	_ui.chips(_hud.content, entries, _set_air_kind, _air_kind)
	_rule()
	var planes: Array = _active_planes()
	var grid := _grid()
	for unit: Dictionary in planes:
		_tile(grid, unit, unit.id in _air_planes, _toggle_air.bind(unit.id))
	if planes.is_empty():
		_row("无激活飞机", Style32.MUTED)
	_rule()
	_kv("目标", _air_target)
	_kv("已选", "%d 架" % _air_planes.size())
	var plan_ok := false
	if not _air_planes.is_empty() and _air_target != "":
		var plan: Dictionary = _game.air_mission_plan(_air_kind, _air_planes, _air_target)
		if not plan.ok:
			_row(str(plan.errorMessage), Style32.ALERT)
		else:
			plan_ok = true
			var legs: Dictionary = plan.value.get("aircraft", {})
			var used := 0
			var maximum := 0
			for id: Variant in legs:
				var leg: Dictionary = legs[id]
				used = maxi(used, int(leg.get("distance", 0)))
				maximum = maxi(maximum, int(leg.get("maximum", 0)))
			_kv("航程", "%d / %d" % [used, maximum])
			if _air_kind == "barrage":
				var strength := 0.0
				for id: String in _air_planes:
					var plane: Dictionary = _game.state.units.get(id, {})
					var definition: Dictionary = _game.catalog.aircraft.get(plane.definitionId, {})
					strength += float(definition.get("barrageStrengthBack", 0) if plane.get("reduced", false) else definition.get("barrageStrength", 0))
				_kv("强度", _number_text(strength))
	_add_action("取消", _dismiss)
	var fire := _add_action("轰炸" if _air_kind == "barrage" else "出击", _confirm_air, true)
	fire.disabled = not plan_ok


func _air_target_type_ok(hex: String, side: String) -> bool:
	if not _game.board.area.has(hex):
		return false
	var friendly_base := false
	var enemy_base := false
	for base: Dictionary in _game.state.airBases:
		if base.get("hex") == hex:
			friendly_base = friendly_base or base.get("side") == side
			enemy_base = enemy_base or base.get("side") != side
	var enemy_ground := false
	var enemy_plane := false
	for unit: Dictionary in _game.units_at(hex):
		if unit.side != side:
			enemy_ground = enemy_ground or unit.get("combat", false)
			enemy_plane = enemy_plane or (unit.kind == "aircraft" and unit.get("active", false))
	match _air_kind:
		"transport", "base-transfer": return friendly_base
		"barrage": return enemy_ground or enemy_base
		"hip-shoot": return enemy_ground
		"air-drop": return not enemy_ground
		"fighter-sweep": return enemy_base and enemy_plane
		"trainbusting":
			for neighbor: String in _game.board.neighbors_of(hex):
				if _game.board.edge_of(hex, neighbor).get("rail") == true:
					return true
	return false


func _air_target_hexes() -> Array:
	var rows: Array = []
	if _air_planes.is_empty():
		return rows
	var side: String = _game.actor()
	var range_limit := 9999
	var on_map := true
	for id: String in _air_planes:
		var plane: Dictionary = _game.state.units.get(id, {})
		var definition: Dictionary = _game.catalog.aircraft.get(plane.get("definitionId", ""), {})
		var maximum := int(definition.get("rangeHexes", 0))
		if _air_kind == "base-transfer":
			maximum *= 2
		range_limit = mini(range_limit, maximum)
		if str(plane.get("hex", "")) == "":
			on_map = false
	for hex: String in _game.board.area:
		if not _air_target_type_ok(hex, side):
			continue
		if on_map and range_limit < 9999:
			var reachable := true
			for id: String in _air_planes:
				var plane: Dictionary = _game.state.units.get(id, {})
				if _game.board.distance(str(plane.hex), hex) > range_limit:
					reachable = false
					break
			if not reachable:
				continue
		if _game.air_mission_plan(_air_kind, _air_planes, hex).ok:
			rows.append(hex)
	return rows


func _toggle_air(id: String) -> void:
	if id in _air_planes:
		_air_planes.erase(id)
	else:
		_air_planes.append(id)
	_notice = ""
	_render()


func _confirm_air() -> void:
	var result := _dispatch({"type": "air-mission", "kind": _air_kind, "planeIds": _air_planes, "target": _air_target})
	if result.ok:
		if _air_kind == "barrage":
			_notice = "轰炸 %s：%s" % [_air_target, str(result.value.get("code", ""))]
		else:
			_notice = "空军任务 %s → %s" % [_air_label(_air_kind), _air_target]
		_air_planes = []
		_air_target = ""
		_dump_blow_hex = ""
		_show("")
	else:
		_notice = str(result.errorMessage)
		_render()


func _air_label(kind: String) -> String:
	for entry: Array in AIR_KINDS:
		if entry[0] == kind:
			return str(entry[1])
	return kind


func _roll_variable_repl() -> void:
	var result := _dispatch({"type": "variable-repl"})
	if not result.ok:
		_notice = result.errorMessage
	_render()


func _reinforcement_tabs(active: String) -> void:
	var entries: Array = [
		["增援表", "repl", _show.bind("repl")],
		["到达投放", "arrival", _open_arrival],
		["特殊补员", "special", _show.bind("special")],
		["重建", "rebuild", _show.bind("rebuild")],
		["慢动员", "slow", _show.bind("slow")],
	]
	for entry: Array in entries:
		var key := str(entry[1])
		var button := Style32.button(str(entry[0]), entry[2], key == active)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 26
		button.add_theme_font_size_override("font_size", 10)
		_hud.tabs.add_child(button)


func _variable_drawer() -> void:
	var side: String = _game.actor()
	_heading("增援与编制", "1.6 / 13.5")
	_reinforcement_tabs("repl")
	_kv("执行方", _side(side))
	var record: Dictionary = _game.variable_reinforcement_record(side)
	var holdings: Dictionary = _game.state.get("replHoldings", {}).get(side, {})
	if record.is_empty():
		_add_action("掷表", _roll_variable_repl, true)
	else:
		_row(str(record.get("detail", "")))
		_rule()
		_kv("Ftr / Tac", "%d / %d" % [int(holdings.get("ftr", 0)), int(holdings.get("tac", 0))])
		_kv("Pax / Eq", "%d / %d" % [int(holdings.get("pax", 0)), int(holdings.get("eq", 0))])
		var pending := int(_game.state.get("replSupplyPending", {}).get(side, 0))
		if pending > 0:
			_kv("待放 SP", str(pending))
			if _action == "variable-supply":
				_add_action("返回", _show.bind("repl"))
			else:
				_add_action("放置 SP", _show.bind("variable-supply"), true)
	_add_action("本阶段", _show.bind(""), false)


func _unit_piece(unit: Dictionary) -> Dictionary:
	var definition_id := str(unit.get("definitionId", ""))
	var aircraft := str(unit.get("kind", "")) == "aircraft"
	var definition: Dictionary = _game.catalog.aircraft.get(definition_id, {}) if aircraft \
		else _game.catalog.groundUnits.get(definition_id, {})
	var steps_value: Variant = definition.get("steps", 1)
	var total := int(steps_value.get("total", 1)) if steps_value is Dictionary else int(steps_value)
	return {"id": str(unit.get("id", "__special__")), "definitionId": definition_id,
		"kind": "aircraft" if aircraft else "ground", "side": str(unit.get("side", _game.actor())),
		"name": str(unit.get("name", definition.get("vassalName", definition.get("name", "")))),
		"mode": str(unit.get("mode", "combat")), "combat": bool(definition.get("isCombat", false)),
		"steps": maxi(1, int(unit.get("steps", total))), "reduced": bool(unit.get("reduced", false))}


func _special_drawer() -> void:
	var side: String = _game.actor()
	_heading("增援与编制", "1.6c")
	_reinforcement_tabs("special")
	var status: Dictionary = _game.special_replacement_status(side)
	var choice: Dictionary = status.choice
	if not choice.is_empty():
		_row("第二项")
		var ids: Array = choice.get("candidateIds", [])
		var grid := _grid()
		for view: Dictionary in _game.special_replacement_candidates(str(choice.get("secondKind", ""))):
			if not ids.has(str(view.get("id", ""))):
				continue
			var unit := {"id": str(view.id), "definitionId": str(view.definitionId), "side": side,
				"name": str(view.name), "steps": int(view.steps), "kind": "ground"}
			_tile(grid, _unit_piece(unit), false, _pick_special.bind(str(view.id)))
	elif bool(status.due):
		_add_action("掷表", _roll_special_repl, true)
	elif bool(status.done) and not status.result.is_empty():
		_row(str(status.result.get("detail", "")))
	elif bool(status.stopped):
		_row("1941-08-19 起停止", Style32.DIM)
	var returns: Array = status.returns
	if not returns.is_empty():
		_rule()
		_kv("待返场", str(returns.size()))
		var grid := _grid()
		for unit: Dictionary in returns:
			_tile(grid, _unit_piece(unit), str(unit.get("id", "")) == _special_return,
				_select_special_return.bind(str(unit.get("id", ""))))
		if _action == "special-place":
			_add_action("返回", _show.bind("special"))
		elif _special_return != "":
			_add_action("选择落点", _special_map, true)
	_add_action("返回", _show.bind("repl"))


func _roll_special_repl() -> void:
	var result := _dispatch({"type": "special-repl"})
	if result.ok:
		var status: Dictionary = _game.special_replacement_status(_game.actor())
		if not status.choice.is_empty():
			_notice = "选择第二项"
		elif bool(status.done) and not status.result.is_empty():
			_notice = str(status.result.get("detail", ""))
		else:
			_notice = ""
	else:
		_notice = result.errorMessage
	_render()


func _pick_special(unit_id: String) -> void:
	var result := _dispatch({"type": "special-pick", "unitId": unit_id})
	if result.ok:
		var status: Dictionary = _game.special_replacement_status(_game.actor())
		_notice = str(status.result.get("detail", "")) if not status.result.is_empty() else ""
	else:
		_notice = result.errorMessage
	_render()


func _select_special_return(unit_id: String) -> void:
	_special_return = "" if _special_return == unit_id else unit_id
	_render()


func _special_map() -> void:
	if _special_return == "":
		return
	if _game.special_return_candidates().is_empty():
		_notice = "没有合法返场格（2.1）"
		_render()
		return
	_action = "special-place"
	_notice = "选择高亮落点"
	_render()


func _slow_drawer() -> void:
	_heading("增援与编制", "2.4")
	_reinforcement_tabs("slow")
	var status: Dictionary = _game.mobilization_status("soviet")
	var has_group := false
	for army: String in ["30th", "28th", "24th"]:
		if not status.has(army):
			continue
		var group: Dictionary = status[army]
		var required := int(group.get("required", 0))
		if required <= 0:
			continue
		has_group = true
		if not _slow_picks.has(army):
			_slow_picks[army] = []
		var picks: Array = _slow_picks[army]
		picks = picks.filter(func(id: String) -> bool: return group.get("lockedIds", []).has(id))
		_slow_picks[army] = picks
		_row("%s 集团军" % army, Style32.TITLE)
		_kv("配额 / 应解锁 / 已选", "%d / %d / %d" % [int(group.get("quota", 0)), required, picks.size()])
		var grid := _grid()
		for unit_id: String in group.get("lockedIds", []):
			var unit: Dictionary = _game.state.units.get(unit_id, {})
			if unit.is_empty():
				continue
			_tile(grid, _unit_piece(unit), picks.has(unit_id), _toggle_slow_pick.bind(army, unit_id))
	if not has_group:
		_row("本回合无需解锁", Style32.MUTED)
	if _slow_notice != "":
		_row(_slow_notice, Style32.ALERT)
	if has_group:
		_rule()
		_add_action("提交", _submit_slow_mobilization, true)
	_add_action("返回", _show.bind("repl"))


func _toggle_slow_pick(army: String, unit_id: String) -> void:
	_slow_notice = ""
	if not _slow_picks.has(army):
		_slow_picks[army] = []
	var picks: Array = _slow_picks[army]
	if picks.has(unit_id):
		picks.erase(unit_id)
	else:
		var status: Dictionary = _game.mobilization_status("soviet")
		var quota := int(status.get(army, {}).get("remaining", 0))
		if picks.size() >= quota:
			_slow_notice = "本回合该集团军最多选择 %d 个师" % quota
			_render()
			return
		picks.append(unit_id)
	_render()


func _submit_slow_mobilization() -> void:
	_slow_notice = ""
	var status: Dictionary = _game.mobilization_status("soviet")
	for army: String in ["30th", "28th", "24th"]:
		if not status.has(army):
			continue
		var required := int(status[army].get("required", 0))
		if required <= 0:
			continue
		var picks: Array = _slow_picks.get(army, [])
		if picks.size() != required:
			_slow_notice = "%s 集团军须等额选择 %d 个师（已选 %d）" % [army, required, picks.size()]
			_render()
			return
		var result := _dispatch({"type": "mobilization-batch", "army": army, "ids": picks.duplicate()})
		if not result.ok:
			_slow_notice = result.errorMessage
			_render()
			return
		_slow_picks[army] = []
	_render()


func _rebuild_drawer() -> void:
	var side: String = _game.actor()
	_heading("增援与编制", "13.5")
	_reinforcement_tabs("rebuild")
	var holdings: Dictionary = _game.state.get("replHoldings", {}).get(side, {})
	_kv("Ftr / Tac", "%d / %d" % [int(holdings.get("ftr", 0)), int(holdings.get("tac", 0))])
	_kv("Pax / Eq", "%d / %d" % [int(holdings.get("pax", 0)), int(holdings.get("eq", 0))])
	var candidates: Array = _game.rebuild_candidates(side)
	var selected: Dictionary = {}
	var grid := _grid()
	for candidate: Dictionary in candidates:
		if str(candidate.key) == _rebuild_key:
			selected = candidate
		var piece := {"id": str(candidate.key), "definitionId": str(candidate.definitionId),
			"kind": "aircraft" if bool(candidate.aircraft) else "ground", "side": side,
			"name": str(candidate.name), "mode": "combat",
			"combat": bool(_game.catalog.groundUnits.get(str(candidate.definitionId), {}).get("isCombat", false)),
			"steps": int(candidate.steps), "reduced": int(candidate.steps) < int(candidate.printedSteps)}
		_tile(grid, piece, str(candidate.key) == _rebuild_key, _select_rebuild.bind(str(candidate.key)))
	if selected.is_empty():
		_rebuild_key = ""
	elif str(selected.suggestedType) != "":
		_rebuild_type = str(selected.suggestedType)
	if not selected.is_empty():
		_rule()
		_kv("单位", "%s  %d/%d" % [str(selected.name), int(selected.steps), int(selected.printedSteps)])
		if str(selected.suggestedType) == "":
			var options: Array = []
			for row: Dictionary in _game.rebuild_table_rows(side):
				if str(row.get("rebuild", {}).get("kind", "")) == "normal":
					options.append(str(row.unitType))
			if _rebuild_type == "" and not options.is_empty():
				_rebuild_type = options[0]
			var types := HFlowContainer.new()
			types.add_theme_constant_override("h_separation", 3)
			types.add_theme_constant_override("v_separation", 3)
			_hud.content.add_child(types)
			for option: String in options:
				types.add_child(Style32.button(option, _set_rebuild_type.bind(option), option == _rebuild_type))
		else:
			_kv("重建表行", _rebuild_type)
		_kv("模式", "战斗面" if _rebuild_mode == "combat" else "移动面")
		_add_action("战斗面", _set_rebuild_mode.bind("combat"))
		_add_action("移动面", _set_rebuild_mode.bind("move"))
		_add_action("选择落点", _rebuild_map, true)
	_add_action("返回", _show.bind("repl"))


func _select_rebuild(key: String) -> void:
	_rebuild_key = key
	_rebuild_type = ""
	_rebuild_mode = "combat"
	for candidate: Dictionary in _game.rebuild_candidates(_game.actor()):
		if str(candidate.key) == key:
			_rebuild_type = str(candidate.suggestedType)
			break
	_render()


func _set_rebuild_type(kind: String) -> void:
	_rebuild_type = kind
	_render()


func _set_rebuild_mode(mode: String) -> void:
	_rebuild_mode = mode
	_render()


func _rebuild_map() -> void:
	if _rebuild_key == "":
		return
	if _game.rebuild_hexes(_rebuild_key).is_empty():
		_notice = "没有合法重建落点（13.5a / 13.5f）"
		_render()
		return
	_action = "rebuild-place"
	_notice = "选择高亮落点"
	_render()


func _open_arrival() -> void:
	_arrival_index = -1
	_arrival_record = ""
	_arrival_pick = false
	_show("arrival")


func _select_arrival(index: int) -> void:
	_arrival_index = index
	_arrival_record = ""
	_arrival_pick = false
	var data: Dictionary = _game.arrival_plan()
	if index >= 0 and index < data.demands.size():
		var demand: Dictionary = data.demands[index]
		_arrival_pick = str(demand.get("recordId", "")) == "" and str(demand.kind) in ["unit", "hq", "transportPoint", "aircraft"]
	_render()


func _choose_arrival_record(id: String) -> void:
	_arrival_record = id
	_arrival_pick = false
	_render()


func _arrival_place(hex: String, in_box: bool) -> void:
	var result := _dispatch({"type": "arrival-place", "index": _arrival_index, "hex": hex,
		"recordId": _arrival_record, "airBox": in_box})
	if result.ok:
		_notice = "增援 %s 到达 %s" % ["盒" if in_box else "图", hex if not in_box else "盒"]
		_arrival_index = -1
		_arrival_record = ""
		_arrival_pick = false
	else:
		_notice = result.errorMessage
	_render()


func _arrival_place_box() -> void:
	_arrival_place("", true)


func _arrival_remove(index: int) -> void:
	var result := _dispatch({"type": "arrival-remove", "index": index})
	_notice = "" if result.ok else result.errorMessage
	_render()


func _arrival_piece(demand: Dictionary) -> Dictionary:
	var kind := "aircraft" if str(demand.kind) == "aircraft" else "ground"
	var record: Dictionary = demand.get("record", {})
	var id := str(record.get("id", ""))
	if kind == "aircraft":
		id = str(demand.get("recordId", ""))
		if id in ["__named__", "__formation__"]:
			id = ""
		record = _game.catalog.aircraft.get(id, {})
	if id.begins_with("__"):
		id = ""
	var name := str(record.get("vassalName", record.get("name", demand.raw)))
	var steps_value: Variant = record.get("steps", 1)
	var total := int(steps_value.get("total", 1)) if steps_value is Dictionary else int(steps_value)
	return {"id": "arrival-" + demand.raw, "definitionId": id, "kind": kind, "side": _game.actor(),
		"name": name, "mode": "combat", "combat": bool(record.get("isCombat", false)),
		"steps": maxi(1, total), "reduced": false}


func _arrival_removal_piece(raw: String) -> Dictionary:
	var lower := raw.to_lower()
	for unit: Dictionary in _game.state.units.values():
		if unit.side != _game.actor():
			continue
		var name := str(unit.get("name", "")).to_lower()
		if name == "":
			continue
		var words: Array = lower.replace("(", " ").replace(")", " ").replace(",", " ").replace(";", " ").split(" ", false)
		for word: String in words:
			if word.length() >= 3 and _has_ascii_letter(word) and name.contains(word):
				return unit
	return {}


func _has_ascii_letter(text: String) -> bool:
	for ch in text:
		if ch >= "a" and ch <= "z":
			return true
	return false


func _arrival_filter(demand: Dictionary) -> String:
	for token: String in str(demand.get("name", demand.raw)).to_lower().replace("(", " ").replace(")", " ").split(" ", false):
		if token.length() >= 2 and _has_ascii_letter(token) and not token in ["div", "grp", "hq", "corps", "army", "inf", "pz", "mot", "cav"]:
			return token
	return ""


func _arrival_drawer() -> void:
	var data: Dictionary = _game.arrival_plan()
	_heading("增援与编制", "到达投放  ·  " + str(data.date))
	_reinforcement_tabs("arrival")
	var undone: Array = []
	for index in data.removals.size():
		if not data.removals[index].done:
			undone.append(index)
	var grid := _grid()
	for index: int in undone:
		var raw := str(data.removals[index].raw)
		var unit: Dictionary = _arrival_removal_piece(raw)
		if not unit.is_empty():
			_tile(grid, unit, false, _arrival_remove.bind(index))
		else:
			var button := Style32.button(str(index + 1), _arrival_remove.bind(index))
			button.tooltip_text = raw
			grid.add_child(button)
	grid = _grid()
	var placeable: Array = []
	for demand: Dictionary in data.demands:
		if bool(demand.get("placed", false)) or not str(demand.kind) in ["unit", "hq", "transportPoint", "aircraft"]:
			continue
		placeable.append(demand)
		_tile(grid, _arrival_piece(demand), int(demand.index) == _arrival_index, _select_arrival.bind(int(demand.index)))
	var selected: Dictionary = {}
	for demand: Dictionary in data.demands:
		if int(demand.index) == _arrival_index:
			selected = demand
			break
	if _arrival_pick and not selected.is_empty():
		grid = _grid()
		if str(selected.kind) == "aircraft":
			for aircraft: Dictionary in _game.arrival_aircraft_library(_game.actor()):
				var piece := {"id": "arrival-option-" + str(aircraft.aircraftId), "definitionId": str(aircraft.aircraftId),
					"kind": "aircraft", "side": _game.actor(), "name": str(aircraft.get("name", "")), "mode": "combat"}
				_tile(grid, piece, str(aircraft.aircraftId) == _arrival_record, _choose_arrival_record.bind(str(aircraft.aircraftId)))
		else:
			var options: Array = _game.arrival_library(_game.actor(), _arrival_filter(selected))
			if options.is_empty():
				options = _game.arrival_library(_game.actor(), "")
			for record: Dictionary in options:
				var piece := {"id": "arrival-option-" + str(record.id), "definitionId": str(record.id), "kind": "ground",
					"side": _game.actor(), "name": str(record.get("vassalName", "")), "mode": "combat",
					"combat": bool(record.get("isCombat", false)), "steps": 1, "reduced": false}
				_tile(grid, piece, str(record.id) == _arrival_record, _choose_arrival_record.bind(str(record.id)))
	_rule()
	_kv("已选", "—" if selected.is_empty() else str(selected.raw))
	if not selected.is_empty() and bool(selected.get("airBox", false)):
		_add_action("空军盒", _arrival_place_box)
	_add_action("取消", _dismiss)
	_add_action("选择落点", _arrival_map, true)


func _arrival_map() -> void:
	if _arrival_index < 0:
		return
	var data: Dictionary = _game.arrival_plan()
	var demand: Dictionary = data.demands[_arrival_index]
	if demand.candidates.is_empty() and not bool(demand.get("airBox", false)):
		_notice = "没有合法落点（13.6）"
		_render()
		return
	_notice = "选择高亮落点"
	_render()


func _plot_reach() -> void:
	if _unit_id == "":
		return
	var plan: Dictionary = _game.move_plan(_unit_id)
	if plan.ok:
		_map.reach = plan.value.costs


func _unit_drawer() -> void:
	_heading("单位", _selected_hex)
	var stack: Array = _game.units_at(_selected_hex)
	if stack.is_empty():
		_row("无单位", Style32.MUTED)
		return
	var focus: Dictionary = _game.state.units.get(_inspect_id, {})
	if focus.is_empty() or str(focus.get("hex", "")) != _selected_hex:
		focus = _game.state.units.get(_unit_id, {})
	if focus.is_empty() or str(focus.get("hex", "")) != _selected_hex:
		focus = stack[0]
	_inspect_id = str(focus.id)
	var grid := _grid()
	for other: Dictionary in stack:
		_tile(grid, other, other.id == _inspect_id, _pick_inspect.bind(other.id))
	_rule()
	_row("%s  ·  %s" % [_side(focus.side), focus.name], Style32.TITLE)
	var stats: Dictionary = _game.unit_stats(focus)
	_kv("战力 · 行动值 · 移动力", "%s  /  %s  /  %s" % [_num(stats.attack), stats.ar, _num(_game.move_budget(focus))])
	_kv("模式", "移动面" if focus.get("moveMode", false) else "战斗面")
	var states: Array = []
	if focus.get("disorganized", false):
		states.append("DG")
	if focus.get("reserve", false):
		states.append("预备")
	if focus.kind == "aircraft":
		states.append("激活" if focus.get("active", false) else "未激活")
	elif focus.get("spent", false) or _game.state.spent.has(str(focus.id)):
		states.append("已行动")
	if not states.is_empty():
		_kv("状态", " · ".join(states))
	if focus.side != _game.actor() or str(focus.id) != _unit_id:
		return
	_plot_reach()
	if _game.state.phase == Phase.MOVEMENT and not _game.state.spent.has(_unit_id) and focus.get("combat", false):
		_add_action("翻面", func(): _submit({"type": "flip", "unitId": _unit_id}, "unit"))
		if Fuel.needs_fuel(focus, _game.actor()):
			_add_action("供油 1T", _show.bind("fuel"), true)
	for artillery: Dictionary in _game.artillery_candidates():
		if artillery.id == _unit_id:
			_add_action("炮击", _start_barrage.bind(_unit_id), true)
			break


func _pick_inspect(id: String) -> void:
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty():
		return
	_inspect_id = id
	_selected_hex = str(unit.hex)
	if unit.side == _game.actor():
		_unit_id = id
		_payment_selected = ""
	_render()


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
	if _game.is_setup_open():
		if unit.side != _game.actor():
			return
		_setup_tab = "air" if unit.kind == "aircraft" else ("sp" if unit.kind == "transport" else "units")
		_setup_unit = "" if _setup_unit == id else id
		_selected_hex = unit.hex
		_notice = ""
		_render()
		return
	if _action in INSPECT_ACTIONS:
		_action = ""
	_selected_hex = unit.hex
	_inspect_id = id
	if unit.side != _game.actor():
		_unit_id = ""
		_target = ""
		_show("unit")
		return
	if _unit_id == id and _action == "unit":
		_unit_id = ""
		_show("")
		return
	_unit_id = id
	_target = ""
	_payment_selected = ""
	_show("unit")


func _stack_context(id: String) -> void:
	if _briefing or _game.state.outcome != "" or not _game.state.pending.is_empty():
		return
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty():
		return
	_hud.close_menu()
	if not _game.is_setup_open():
		_unit_id = id
	_inspect_id = id
	_context_requested(unit.hex)


func _confirm_move() -> void:
	_submit({"type": "move", "unitId": _unit_id, "target": _target}, "")


func _fuel_drawer() -> void:
	var unit: Dictionary = _game.state.units[_unit_id]
	var cost := Fuel.single_unit_tokens()
	_heading("供油", "12.5c")
	var grid := _grid()
	_tile(grid, unit, true)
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


func _open_dump_blow(hex: String) -> void:
	_close_context()
	_dump_blow_hex = hex
	_selected_hex = hex
	_show("dump-blow")


func _dump_blow_drawer() -> void:
	var options: Array = _game.dump_blow_options(_dump_blow_hex)
	_heading("销毁补给站", "12.11a")
	if options.is_empty():
		_row("—", Style32.MUTED)
		_add_action("返回", _dismiss)
		return
	if options.size() == 1:
		var option: Dictionary = options[0]
		_kv("补给站", str(option.hex))
		_kv("持有", "%d SP + %d T" % [int(option.sp), int(option.t)])
		_kv("目标", "全部 SP")
	else:
		for index: int in range(options.size()):
			var row: Dictionary = options[index]
			_kv("补给站 %d" % (index + 1), "%s · %d SP + %d T" % [
				str(row.hex), int(row.sp), int(row.t)])
	for index: int in range(options.size()):
		var row: Dictionary = options[index]
		var label := "销毁" if options.size() == 1 else "销毁 %d" % (index + 1)
		_add_action(label, _confirm_dump_blow.bind(str(row.id)), index == 0)
	_add_action("取消", _dismiss)


func _confirm_dump_blow(dump_id: String) -> void:
	var result := _dispatch({"type": "dump-blow", "dumpId": dump_id})
	if result.ok:
		var history: Array = _game.state.get("history", [])
		_notice = str(history[-1]) if not history.is_empty() else ""
		_action = ""
		_dump_blow_hex = ""
	else:
		_notice = str(result.get("errorMessage", ""))
	_render()


func _open_consolidate(id: String) -> void:
	_close_context()
	_unit_id = id
	_consolidate_keep = id
	_show("consolidate")


func _consolidate_drawer() -> void:
	var keep: Dictionary = _game.state.units.get(_consolidate_keep, {})
	_heading("整编", "13.9")
	if keep.is_empty():
		_row("—", Style32.MUTED)
		_add_action("返回", _dismiss)
		return
	_kv("保留", _short_name(keep))
	var result: Dictionary = _game.consolidation_options(_consolidate_keep)
	if not result.ok:
		_row(str(result.get("errorMessage", "—")), Style32.MUTED)
		_add_action("返回", _dismiss)
		return
	var rows: Array = result.value.options
	if rows.is_empty():
		_row("无可合并伙伴", Style32.MUTED)
	for index: int in range(rows.size()):
		var choice := ActionUI.consolidation_choice(rows[index], _game.state.units)
		_add_action(str(choice.label), _confirm_consolidate.bind(choice.command), index == 0)
	_add_action("返回", _dismiss)


func _confirm_consolidate(command: Dictionary) -> void:
	var result := _dispatch(command)
	if result.ok:
		var history: Array = _game.state.get("history", [])
		_notice = str(history[-1]) if not history.is_empty() else ""
		_show("")
	else:
		_notice = str(result.get("errorMessage", ""))
		_render()


func _supply_drawer() -> void:
	var rows: Array = Supply.groups(_game)
	var paying := _action == "supply-pay"
	var duties: Array = Supply.recovery_duties(_game)
	var recovered: bool = bool(_game.state.get("supplyRecoveryDone", false)) or duties.is_empty()
	if not recovered and not paying:
		_heading("补给阶段", "12.10e  ·  1/3")
		_hud.set_steps(["恢复", "选堆叠", "付补给"], 0)
		for duty: Dictionary in duties:
			_row(ActionUI.supply_recovery_label(duty))
		_hud.note.text = "待恢复 %s 单位" % duties.size()
		_add_action("结算恢复", func(): _submit(ActionUI.supply_recovery_command(), "supply"), true)
		return
	_heading("补给阶段", "12.6c  ·  %s/3" % (3 if paying else 2))
	_hud.set_steps(["恢复", "选堆叠", "付补给"], 2 if paying else 1)
	if paying:
		for row: Dictionary in rows:
			if row.hex == _supply_hex and row.has("unitIds"):
				_k_plain(row)
				_payment_lines(row.payments, int(row.cost))
				_hud.note.text = "待处理 %s 堆" % _pending_supply_count(rows)
				_add_action("返回", _show.bind("supply"))
				if _supply_pick.is_empty():
					var confirm := _add_action("支付完成", func(): _submit({"type": "supply-choose",
						"hex": _supply_hex, "source": _payment_selected}, "supply"), true)
					confirm.disabled = _payment_selected == ""
				else:
					_kv("供养选中", "%d 单位 · %.1f RE" % [_supply_pick.size(), _supply_pick_re()])
					var eat := _add_action("供养选中", func(): _submit({"type": "supply-eat",
						"unitIds": _supply_pick.duplicate(), "source": _payment_selected}, "supply"), true)
					eat.disabled = _payment_selected == ""
				return
		_kv("状态", "已处理")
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


## 付款抽屉的堆叠区：算子塔可点选/取消，选中子集后改走逐单位吃地图（12.6c）。
func _k_plain(row: Dictionary) -> void:
	_kv("堆叠", "%s  ·  %s 单位" % [row.hex, row.unitIds.size()])
	var grid := _grid()
	for id: String in row.unitIds:
		_tile(grid, _game.state.units[id], _supply_pick.has(id), _toggle_supply_pick.bind(id))
	var eq := 0.0
	for id: String in _supply_pick:
		eq += _unit_re(_game.state.units.get(id, {}))
	if not _supply_pick.is_empty():
		_kv("选中", "%d 单位 · %.1f RE" % [_supply_pick.size(), eq])
		var fed_map: Dictionary = _game.state.get("supplyFedReBySource", {})
		var cost := Supply.feeding_cost(float(fed_map.get(_payment_selected, 0.0)), eq)
		if int(cost) != int(row.cost):
			_kv("本批需付", "%d T（整堆 %d T）" % [cost, int(row.cost)])


func _supply_pick_re() -> float:
	var eq := 0.0
	for id: Variant in _supply_pick:
		eq += _unit_re(_game.state.units.get(str(id), {}))
	return eq


func _unit_re(unit: Dictionary) -> float:
	if unit.is_empty():
		return 0.0
	return maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))


func _toggle_supply_pick(id: String) -> void:
	if _supply_pick.has(id):
		_supply_pick.erase(id)
	else:
		_supply_pick.append(id)
	_render()


func _forage(id: String) -> void:
	_submit({"type": "supply-forage", "unitId": id}, "supply")


func _pending_supply_count(rows: Array) -> int:
	return rows.filter(func(row: Dictionary): return row.has("unitIds")).size()


func _select_supply(hex: String) -> void:
	_supply_hex = hex
	_payment_selected = ""
	_supply_pick = []
	_show("supply-pay")


func _roll_supply(hex: String) -> void:
	_submit({"type": "supply-choose", "hex": hex}, "supply")


func _attrition_drawer(pending: Dictionary) -> void:
	var key := "%s:%s:%s" % [pending.hex, pending.dice, pending.losses]
	if _attrition_hex != key:
		_attrition_hex = key
		_attrition_alloc = {}
	_heading("补给阶段", "12.8 · 断补损耗")
	_kv("堆叠", pending.hex)
	_kv("骰点", str(pending.dice))
	_kv("须分配", "%d 步" % pending.losses)
	var used := 0
	for id: String in _attrition_alloc:
		used += int(_attrition_alloc[id])
	_kv("已分配", "%d / %d" % [used, pending.losses])
	_rule()
	var grid := _grid()
	for id: String in pending.units:
		if _game.state.units.has(id):
			_tile(grid, _game.state.units[id], int(_attrition_alloc.get(id, 0)) > 0,
				_add_attrition_loss.bind(id))
	var parts: Array = []
	for id: String in pending.units:
		var amount := int(_attrition_alloc.get(id, 0))
		if amount > 0 and _game.state.units.has(id):
			parts.append("%s −%d" % [str(_game.state.units[id].name), amount])
	if not parts.is_empty():
		_row(" · ".join(parts), Style32.DIM)
	if used > 0:
		_add_action("清空", _clear_attrition)
	var confirm := _add_action("确认损耗", func():
		_submit({"type": "supply-assign-losses", "losses": _attrition_alloc.duplicate()}, "supply"), true)
	confirm.disabled = used != int(pending.losses)


func _add_attrition_loss(id: String) -> void:
	var pending: Dictionary = _game.state.pending
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty():
		return
	var used := 0
	for key: String in _attrition_alloc:
		used += int(_attrition_alloc[key])
	var total := int(pending.get("losses", 0))
	if used >= total or int(_attrition_alloc.get(id, 0)) >= int(unit.get("steps", 0)):
		return
	_attrition_alloc[id] = int(_attrition_alloc.get(id, 0)) + 1
	_render()


func _clear_attrition() -> void:
	_attrition_alloc = {}
	_render()


func _combat_drawer() -> void:
	var setup := LandCombat.declare(_game, _attackers, _target)
	_heading("战斗", ["9.5 / 12.4 · 1/4", "12.5c · 2/4", "9.6 · 3/4"][clampi(_combat_step, 0, 2)])
	_hud.set_steps(["攻方补给", "守方补给", "宣布", "结算"], clampi(_combat_step, 0, 2))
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
		var grid := _grid()
		for unit: Dictionary in battle.defenders:
			_tile(grid, unit, false)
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
		_hud.note.text = "%d T" % int(battle.attackCost)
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
	var key := "%s:%s:%s" % [report.hex, report.code, str(report.combatDice)]
	if _combat_loss_key != key:
		_combat_loss_key = key
		_combat_loss = {"attacker": 0, "defender": 0}
	var amax := _loss_max(report.attacker, report.attackers)
	var dmax := _loss_max(report.defender, report.defenders)
	_combat_loss.attacker = clampi(int(_combat_loss.attacker), 0, amax)
	_combat_loss.defender = clampi(int(_combat_loss.defender), 0, dmax)
	var mandatory: bool = int(report.attacker.loss) + int(report.defender.loss) > 0
	var optional: bool = amax + dmax > 0
	_heading("战斗结算", "9.11 · 4/4")
	_hud.set_steps(["攻方补给", "守方补给", "宣布", "结算"], 3)
	_kv("目标", report.hex)
	_kv("攻 / 守", "%s / %s" % [_number_text(float(report.get("attack", 0))), _number_text(float(report.get("defense", 0)))])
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
				if _game.state.units.has(id):
					_tile(side, _game.state.units[id], false)
		_add_action("确认强制战果", func():
			if optional:
				_result_step = 1
				_render()
			else:
				_submit({"type": "combat-settle", "attackingLosses": 0, "defendingLosses": 0}, ""), true)
	else:
		_row("可选战果" if optional else "确认战果", Style32.TITLE)
		_loss_choice(report.attacker, report.attackers, "attacker", "攻方")
		_loss_choice(report.defender, report.defenders, "defender", "守方")
		_add_action("确认战果", func(): _submit({"type": "combat-settle",
			"attackingLosses": int(_combat_loss.attacker), "defendingLosses": int(_combat_loss.defender)}, ""), true)


func _loss_max(result: Dictionary, ids: Array) -> int:
	var available := 0
	for id: String in ids:
		if _game.state.units.has(id):
			available += int(_game.state.units[id].get("steps", 0))
	return maxi(0, mini(int(result.option), available - int(result.loss)))


func _loss_choice(result: Dictionary, ids: Array, side: String, label: String) -> void:
	var maximum := _loss_max(result, ids)
	var current := int(_combat_loss.get(side, 0))
	_row("%s吃损  %d" % [label, current], Style32.DIM)
	var grid := _grid()
	for id: String in ids:
		if _game.state.units.has(id):
			_tile(grid, _game.state.units[id], false)
	if maximum > 0:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 3)
		flow.add_theme_constant_override("v_separation", 3)
		_hud.content.add_child(flow)
		for amount in range(maximum + 1):
			flow.add_child(Style32.button(str(amount), _pick_loss.bind(side, amount), amount == current))


func _pick_loss(side: String, amount: int) -> void:
	_combat_loss[side] = amount
	_render()


func _retreat_drawer(pending: Dictionary) -> void:
	_heading("撤退", "9.12")
	if _retreat_unit != pending.unitId:
		_retreat_unit = pending.unitId
		_retreat_index = 0
	_retreat_index = clampi(_retreat_index, 0, maxi(0, pending.routes.size() - 1))
	var unit: Dictionary = _game.state.units[pending.unitId]
	var grid := _grid()
	_tile(grid, unit, true)
	_kv("单位", unit.name)
	_map.preview = pending.routes[_retreat_index]
	_map.selected = pending.hex
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 3)
	_hud.content.add_child(flow)
	for index in pending.routes.size():
		flow.add_child(Style32.button(" → ".join(pending.routes[index]),
			_choose_retreat.bind(index), index == _retreat_index))
	_add_action("确认撤退", func(): _submit({"type": "combat-retreat",
		"path": pending.routes[_retreat_index]}, ""), true)


func _choose_retreat(index: int) -> void:
	_retreat_index = index
	_render()


func _advance_drawer(pending: Dictionary) -> void:
	_heading("战斗结算", "9.12g · 4/4")
	_hud.set_steps(["攻方补给", "守方补给", "宣布", "结算"], 3)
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
	_hud.title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hud.title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hud.tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.heading(value, "  " + rule if rule != "" else "")


func _row(value: String, color: Color = Style32.TEXT) -> void:
	_ui.row(value, color)


func _kv(label: String, value: String) -> void:
	_ui.kv(label, value)


func _rule() -> void:
	_ui.rule()


func _grid() -> GridContainer:
	return _ui.grid()


## 通规壳堆叠条棋子格：斯摩棱斯克算子贴图由作品层注入。
func _tray_tile(unit: Dictionary, definition: Dictionary, selected: bool) -> Control:
	var library: Dictionary = _game.catalog.aircraft if unit.get("kind", "") == "aircraft" else _game.catalog.groundUnits
	return _make_tile(unit, definition if not definition.is_empty() else library.get(unit.get("definitionId", ""), {}), selected)


func _tile_factory(piece: Dictionary, definition: Dictionary, selected: bool) -> Control:
	return _make_tile(piece, definition, selected)


func _make_tile(piece: Dictionary, definition: Dictionary, selected: bool) -> Control:
	var tile := Face.new()
	tile.flat = true
	tile.piece = piece
	tile.definition = definition
	tile.selected = selected
	return tile


func _tile(parent: Control, piece: Dictionary, selected: bool, action := Callable()) -> void:
	var library: Dictionary = _game.catalog.aircraft if piece.kind == "aircraft" else _game.catalog.groundUnits
	_ui.tile(parent, piece, library.get(piece.get("definitionId", ""), {}), selected, action)


func _add_action(value: String, action: Callable, primary := false) -> Button:
	return _ui.action(value, action, primary)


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
