extends Control

const Match := preload("res://works/smolensk/runtime/match.gd")
const AirBasing := preload("res://works/smolensk/runtime/air_basing.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const Canvas := preload("res://works/smolensk/view/map_canvas.gd")
const Hud := preload("res://scripts/view/series_ui/series_shell.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const ActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")
const SetupUI := preload("res://scripts/view/series_ui/series_setup_ui.gd")
const MoveUI := preload("res://scripts/view/series_ui/series_move_ui.gd")
const CombatUI := preload("res://scripts/view/series_ui/series_combat_ui.gd")
const AdvanceUI := preload("res://scripts/view/series_ui/series_advance_ui.gd")
const RetreatUI := preload("res://scripts/view/series_ui/series_retreat_ui.gd")
const ReinfUI := preload("res://scripts/view/series_ui/series_reinforcement_ui.gd")
const PaymentUI := preload("res://scripts/view/series_ui/series_payment_ui.gd")
const SaveUI := preload("res://scripts/view/series_ui/series_save_ui.gd")
const AirUI := preload("res://scripts/view/series_ui/series_air_ui.gd")
const MatchHost := preload("res://scripts/view/series_ui/series_match_host.gd")
const Hotkeys := preload("res://scripts/view/series_ui/series_hotkeys.gd")
const RailUI := preload("res://scripts/view/series_ui/series_rail_ui.gd")
const HelpUI := preload("res://scripts/view/series_ui/series_help_ui.gd")
const SupplyUI := preload("res://scripts/view/series_ui/series_supply_ui.gd")
const FuelUI := preload("res://scripts/view/series_ui/series_fuel_ui.gd")
const BarrageUI := preload("res://scripts/view/series_ui/series_barrage_ui.gd")
const Face := preload("res://works/smolensk/view/counter_face.gd")
const Assets := preload("res://works/smolensk/view/assets.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const StackMovement := preload("res://works/smolensk/runtime/stack_movement.gd")
const SetupPlacement := preload("res://works/smolensk/runtime/setup_placement.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")
const CombatOptionsActions := preload("res://scripts/rules/series/actions/combat_options_actions.gd")

const TITLES := {"aircraft-refit": "整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理"}
const TERRAIN_NAMES := {"Open": "开阔地", "Woods": "树林", "Forest": "森林", "Swamp": "沼泽",
	"Village": "村镇", "Minor City": "城市", "Major City": "大城市"}
const SETUP_TABS := [["units", "战斗单位"], ["sp", "SP 与运输点"], ["air", "飞机"]]
const INSPECT_ACTIONS := ["view-settings", "exit", "log", "tables", "feedback", "record", "reinfostatus", "supplyledger", "victory", "track"]
const CHART_SCREENS := [["crt", "CRT"], ["supply", "补给与补员"], ["tec", "TEC"], ["vars", "变量与事件"]]
const LAYER_OPTIONS := [["image", "扫描图"], ["grid", "网格"], ["labels", "格号"], ["edges", "河 / 路 / 铁"], ["control", "控制标记"], ["zoc", "ZOC"]]
const AIR_KINDS := [["barrage", "轰炸"], ["hip-shoot", "低空扫射"], ["fighter-sweep", "战斗扫荡"],
	["trainbusting", "铁路破坏"], ["air-drop", "空投"], ["transport", "空运"], ["base-transfer", "转场"]]
const BOX_DEFS := {"dead_pile": ["dead", "死人堆"], "air_box": ["air", "地图外空军盒"],
	"offboard": ["offmap", "地图外盒"]}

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
var _fuel_state: Dictionary = {}
var _tray_click := Vector2.ZERO
var _attackers: Array = []
var _combat_pay := {"attacker": "", "defender": "", "defensePayments": [], "defenseInternal": []}
var _attack_internal: Array = []
var _combat_defense_option := -1
var _combat_step := 0
var _combat_overrun := false
var _combat_terrain := ""
var _combat_attacker_terrains := {}
var _attack_lead := ""
var _declaring_defender := false
var _defend_lead := ""
var _combat_loss_key := ""
var _combat_loss := {"attacker": 0, "defender": 0}
var _combat_loss_touched := {}
var _supply_state: Dictionary = {}
var _retreat_state: Dictionary = {}
var _retreat_plan_signature := ""
var _retreat_plan_value: Dictionary = {}
var _inspect_id := ""
var _dump_blow_hex := ""
var _consolidate_keep := ""
var _result_step := 0
var _advance_ids: Array = []
var _advance_state: Dictionary = {}
var _advance_closed_key := ""
var _briefing := true
var _font: SystemFont
var _setup_tab := "units"
var _setup_box_only := false
var _setup_unit := ""
var _setup_multi := false
var _setup_extra: Array = []
var _march: Array = []
var _hover_plan := {}
var _highlight_formation := ""
var _roll_panel: PanelContainer
var _setup_actor := ""
var _move_group: Array = []
var _last_auto_combat := ""
var _host: RefCounted
var _context_panel: PanelContainer
var _context_hex := ""
var _refit_hex := ""
var _refit_ids: Array = []
var _refit_source := ""
var _refit_state: Dictionary = {}
var _box_units: Array = []
var _air_planes: Array = []
var _air_target := ""
var _air_kind := ""
var _air_cargo: Array = []
var _air_interceptor := ""
var _air_defender := ""
var _air_stage := 0
var _airdrop_unit := ""
var _air_mode := "mission"
var _air_return_state: Dictionary = {}
var _air_return_sig := ""
var _air_interceptor_choice := ""
var _air_defender_choice := ""
var _barrage_units: Array = []
var _barrage_target := ""
var _barrage_preview: Dictionary = {}
var _barrage_source := ""
var _barrage_kind := "combat-units"
var _barrage_re: Dictionary = {}
var _barrage_shells := 0
var _barrage_alloc: Dictionary = {}
var _barrage_alloc_key := ""
var _arrival_index := -1
var _arrival_record := ""
var _arrival_pick := false
var _special_return := ""
var _frontal_hex := ""
var _frontal_choice := ""
var _rebuild_key := ""
var _rebuild_type := ""
var _rebuild_mode := "combat"
var _reinf_screen: Dictionary = {}
var _arrival_ui: Dictionary = {}
var _roll_ui: Dictionary = {}
var _slow_ui: Dictionary = {}
var _rebuild_ui: Dictionary = {}
var _start_seed := 0
var _start_scenario := ""
var _option_labels: Dictionary = {}
var _chart_screen := "crt"
var _layers := {"image": true, "grid": false, "labels": true, "edges": true, "control": true, "zoc": false}
var _save_layer: Control
var _save_backdrop: ColorRect
var _save_window: PanelContainer
var _save_state: Dictionary = {}
var _help_layer: Control
var _help_backdrop: ColorRect
var _help_window: PanelContainer
var _help_state: Dictionary = {}
var _fog: Dictionary = {}
var _rail_sig := ""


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
	var selected_options: Variant = request.get("optionalRules", [])
	var opened := Match.start(seed, scenario_id,
		{"optionalRules": selected_options if selected_options is Array else []})
	if not opened.ok:
		var error := Style32.label(opened.errorMessage, Style32.ALERT)
		add_child(error)
		error.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		return
	_game = opened.value
	_session = MatchSession.from_match(_game, MatchSession.DEFAULT_SAVE_PATH)
	_starting_units = _game.state.units.duplicate(true)
	if bool(request.get("skipBriefing", false)):
		_briefing = false
	if request.get("optionalRuleLabels", {}) is Dictionary:
		_option_labels = (request.get("optionalRuleLabels", {}) as Dictionary).duplicate(true)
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
		"gearItems": _gear_items(),
	})
	_ui = ActionUI.new(_hud, _font, Callable(self, "_tile_factory"), self, Callable(_map, "screen_center"))
	_build_save_layer()
	_build_help_layer()
	_host = MatchHost.new()
	_host.configure({
		"model": func() -> Dictionary: return _host_model(),
		"candidates": func(kind: String, query: Dictionary) -> Array: return _host_candidates(kind, query),
		"hexCenter": func(hex: String) -> Vector2: return _map.screen_center(hex),
		"unitFactory": Callable(self, "_tile_factory"),
		"submit": func(payload: Dictionary, _raw: Dictionary) -> Dictionary: return _host_submit(payload),
		"cancel": func(_payload: Dictionary, _raw: Dictionary) -> void: _dismiss(),
		"reject": func(payload: Dictionary, _raw: Dictionary) -> void: _host_reject(payload),
		"select": func(payload: Dictionary, _raw: Dictionary) -> void: _select_unit(str(payload.get("unitId", ""))),
		"close": func(_payload: Dictionary, _raw: Dictionary) -> void: _dismiss(),
		"undo": func(_payload: Dictionary, _raw: Dictionary) -> void: _undo_move_step(),
	})
	_hud.requested.connect(_command)
	_hud.stack_picked.connect(_select_unit)
	_hud.stack_context_requested.connect(_stack_context)
	_map.configure(_game, _font)
	_map.hex_selected.connect(_pick_hex)
	_map.hex_double_clicked.connect(_double_click_hex)
	_map.inspect_requested.connect(_context_requested)
	_map.hovered.connect(_hover_hex)
	_map.counters_selected.connect(_select_hexes)
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--smolensk-open-board":
			_briefing = false
		elif arg.begins_with("--smolensk-capture="):
			_capture(arg.trim_prefix("--smolensk-capture="))
	_render()


func _unhandled_input(event: InputEvent) -> void:
	if _game == null:
		return
	var viewport := get_viewport()
	if event is InputEventKey and _counter_shortcut(event):
		if viewport != null:
			viewport.set_input_as_handled()
		return
	var focus: Control = null
	if viewport != null:
		focus = viewport.gui_get_focus_owner()
	if _handle_hotkey_event(event, focus) and viewport != null:
		viewport.set_input_as_handled()


## 热键事件处理（返回是否消费）：输入框/控件自有键先放行，再按共享映射派发命令。
func _handle_hotkey_event(event: InputEvent, focus: Control) -> bool:
	if _game == null:
		return false
	if Hotkeys.is_typing_owner(focus):
		return false
	if Hotkeys.control_owns_key(event, focus):
		return false
	var command := Hotkeys.command_for(event)
	if command == "":
		return false
	if command == "cancel":
		_handle_cancel()
		return true
	if command == "help-toggle":
		_toggle_help()
		return true
	if command == "save-open":
		if _help_window_open() or _save_window_open() or _hud.menu_open():
			return false
		return _open_save_window()
	if _save_window_open() or _help_window_open() or _hud.menu_open() or _context_panel != null:
		return false
	match command:
		"move-end":
			return _handle_move_end()
		"advance":
			_command("advance")
			return true
		"undo":
			_command("undo")
			return true
		"zoom-in":
			_command("plus")
			return true
		"zoom-out":
			_command("minus")
			return true
		"fit":
			_command("fit")
			return true
		"side-next":
			_command("side-next")
			return true
		"panel-toggle":
			_command("panel-toggle")
			return true
		"stack-toggle":
			_command("stack-toggle")
			return true
		"tool-move":
			_command("tool-move")
			return true
		"tool-battle":
			_command("tool-battle")
			return true
	return false


func _can_select_counters() -> bool:
	return not _briefing and _game.state.outcome == "" and _game.state.pending.is_empty() \
		and _moving().is_empty() and _action in ["", "unit"] and (_game.is_setup_open() \
		or _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION])


func _counter_shortcut(key: InputEventKey) -> bool:
	if not key.pressed or key.echo or key.meta_pressed or key.shift_pressed or _hud.menu_open() \
			or _context_panel != null or _briefing or _action not in ["", "unit"] \
			or not _game.state.pending.is_empty() or _game.state.outcome != "":
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	if key.alt_pressed and not key.ctrl_pressed and key.keycode == KEY_A:
		_toggle_formation()
		return true
	if not key.ctrl_pressed or key.alt_pressed or not _can_select_counters():
		return false
	if key.keycode == KEY_F:
		_flip_selected()
		return true
	if key.keycode == KEY_U and not _game.is_setup_open():
		_supply_selected()
		return true
	return false


func _toggle_formation() -> void:
	var id := _setup_unit if _game.is_setup_open() else _unit_id
	var unit: Dictionary = _game.state.units.get(id, {})
	var group := str(unit.get("formation", "")) if unit.get("side") == _game.actor() else ""
	_highlight_formation = "" if _highlight_formation == group else group
	_notice = "编队高亮 · " + group if _highlight_formation != "" else ""
	if group == "":
		_notice = "请先选择有编队的本方算子"
	_render()


func _clear_selection() -> void:
	_march.clear()
	_setup_extra.clear()
	_setup_unit = ""
	_unit_id = ""
	_inspect_id = ""
	_selected_hex = ""
	_highlight_formation = ""
	_target = ""
	_notice = ""
	_show("")


func _select_hexes(hexes: Array, append: bool, toggle: bool) -> void:
	if not _can_select_counters() or _hud.menu_open():
		return
	_close_context()
	var setup: bool = _game.is_setup_open()
	var ids := _setup_ids() if setup else _march_ids()
	if not (append or toggle) or (not setup and _game.state.units.get(_unit_id, {}).get("kind") == "aircraft"):
		ids = []
	var area := {}
	for hex: String in hexes:
		if _game.board.area.has(hex):
			area[hex] = true
	var candidates: Array = _setup_units(_game.actor(), _setup_tab) if setup else _game.state.units.values()
	for unit: Dictionary in candidates:
		if unit.side != _game.actor() or not area.has(unit.hex) or (not setup and unit.kind == "aircraft"):
			continue
		if not ids.has(unit.id):
			ids.append(unit.id)
		elif toggle:
			ids.erase(unit.id)
	if ids.is_empty():
		_clear_selection()
		return
	_notice = ""
	_target = ""
	if setup:
		_setup_unit = ids[0]
		_setup_extra = ids.slice(1)
		_setup_box_only = false
		_selected_hex = SetupPlacement.piece(_game, _setup_unit).hex
		_render()
		return
	_unit_id = ids[0]
	_inspect_id = _unit_id
	_selected_hex = _game.state.units[_unit_id].hex
	_march = ids if ids.size() > 1 else []
	_show("unit")


func _flip_selected() -> void:
	if not _can_select_counters():
		return
	var setup: bool = _game.is_setup_open()
	var ids := _setup_ids() if setup else _march_ids()
	var targets := ids.filter(func(id: String): return _game.state.units.get(id, {}).get("combat", false))
	if targets.is_empty():
		_notice = "请选择可翻面的战斗单位"
	else:
		var result := _dispatch({"type": "setup-flip" if setup else "flip", "unitIds": targets})
		_notice = "已翻面 %d 枚战斗单位" % targets.size() if result.ok else result.errorMessage
	_render()


func _handle_cancel() -> void:
	if _save_window_open():
		_close_save_window()
	elif _help_window_open():
		_close_help()
	elif _hud.menu_open():
		_hud.close_menu()
	elif _context_panel != null:
		_close_context()
	elif _map != null and _map.cancel_box():
		return
	elif _supply_cancel_step():
		return
	elif _can_select_counters():
		_clear_selection()
	elif not _briefing:
		if _action != "" and _action not in INSPECT_ACTIONS:
			_dismiss()
		elif _action == "supplyledger":
			_close_supply_ledger()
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


func _double_click_hex(hex: String) -> void:
	if _briefing or _game.state.outcome != "" or not _game.state.pending.is_empty():
		return
	if _game.is_setup_open() or not _moving().is_empty():
		return
	_close_context()
	_hud.close_menu()
	var own: Dictionary = {}
	for unit: Dictionary in _game.units_at(hex):
		if unit.side == _game.actor():
			own = unit
			break
	if own.is_empty():
		return
	var own_id := str(own.get("id", ""))
	if _unit_id == own_id and _action != "" and _action != "unit" and _action not in INSPECT_ACTIONS:
		_dismiss()
		return
	_unit_id = own_id
	_selected_hex = hex
	_inspect_id = own_id
	_target = ""
	_show("unit")


func _host_model() -> Dictionary:
	var pending: Dictionary = _game.state.pending.duplicate(true)
	return {"phase": str(_game.state.phase), "actor": _game.actor(), "action": _action,
		"pending": pending, "readonly": true}


func _host_candidates(kind: String, query: Dictionary) -> Array:
	match kind:
		"hexes":
			var unit_id := str(query.get("unitId", _unit_id))
			var plan: Dictionary = _game.move_plan(unit_id)
			if plan.ok and plan.value.get("costs") is Dictionary:
				var out: Array = []
				for hex: Variant in (plan.value.get("costs") as Dictionary):
					out.append({"hex": str(hex), "cost": float((plan.value.costs as Dictionary)[hex])})
				return out
		"tray":
			return _game.units_at(_selected_hex).duplicate(true)
	return []


func _host_submit(payload: Dictionary) -> Dictionary:
	if payload.has("command") and payload.command is Dictionary:
		return _dispatch(payload.command)
	return {}


func _host_reject(payload: Dictionary) -> void:
	_notice = str(payload.get("message", "操作被拒绝"))
	_render()


func _command(action: String) -> void:
	match action:
		"advance": _next_phase()
		"supplyledger": _open_supply_ledger()
		"minus": _map.zoom_by(0.86, _map.size / 2.0)
		"plus": _map.zoom_by(1.16, _map.size / 2.0)
		"fit": _map.fit()
		"close":
			if _host != null:
				_host.dispatch_result({"outcome": "close"})
			else:
				_dismiss()
		"undo":
			if not _briefing and _game.state.outcome == "" and _session.can_undo() and _session.undo():
				_clear_rolls()
				_setup_unit = ""
				_march.clear()
				_highlight_formation = ""
				_setup_extra.clear()
				_setup_box_only = false
				_refit_ids = []
				_refit_hex = ""
				_refit_source = ""
				_refit_state = {}
				_unit_id = ""
				_selected_hex = ""
				_target = ""
				_action = ""
				_attackers = []
				_combat_step = 0
				_combat_overrun = false
				_declaring_defender = false
				_attack_lead = ""
				_defend_lead = ""
				_payment_selected = ""
				_fuel_state = {}
				_attack_internal = []
				_combat_defense_option = -1
				_combat_terrain = ""
				_result_step = 0
				_advance_ids = []
				_inspect_id = ""
				_frontal_hex = ""
				_frontal_choice = ""
				_barrage_units = []
				_barrage_target = ""
				_barrage_preview = {}
				_barrage_kind = "combat-units"
				_barrage_re = {}
				_barrage_shells = 0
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
		"save-load", "save-open":
			_open_save_window()
		"help", "help-toggle":
			_toggle_help()
		"side-next":
			_switch_actor_command()
		"panel-toggle":
			if _hud != null and _hud.drawer != null and _hud.drawer.visible:
				_hud.set_drawer_collapsed(not _hud.drawer_collapsed())
		"stack-toggle":
			_toggle_stack_march()
		"tool-move":
			_tool_move()
		"tool-battle":
			_tool_battle()
		"move-end":
			_handle_move_end()
		"air-segment-toggle":
			var next_segment := "barrage" if _game.air_segment() == "movement" else "movement"
			var segment_result := _dispatch({"type": "air-segment", "segment": next_segment})
			if segment_result.ok:
				_notice = "已进入%s" % AirUI.segment_label(next_segment)
				if _action == "air":
					_reset_air_ui()
					_action = ""
			else:
				_notice = str(segment_result.errorMessage)
			_render()
		_:
			if action in INSPECT_ACTIONS:
				_show(action)
			elif not _briefing and _game.state.pending.is_empty() and _game.state.outcome == "":
				if _game.is_setup_open() and action == "air-" + _game.actor():
					# 初设仍在专用面板里操作，不进入整备阶段的空军盒。
					_setup_box_only = not (_setup_tab == "air" and _setup_box_only)
					_setup_tab = "air"
					if _game.state.units.get(_setup_unit, {}).get("kind") != "aircraft":
						_setup_unit = ""
					_selected_hex = ""
					_show("")
					return
				if action.begins_with("air-") and action == "air-" + _game.actor() \
						and _action != action and _game.state.phase == Phase.AIRCRAFT_REFIT:
					_refit_ids = _box_air_candidates(_game.actor()).map(func(unit: Dictionary) -> String: return str(unit.id))
				_show("" if action == _action else action)


func _pick_hex(hex: String) -> void:
	var window_route: Dictionary = _host.route_map_click(hex) if _host != null else {"consumed": false, "route": "map"}
	_close_context()
	_hud.close_menu()
	if _action in INSPECT_ACTIONS:
		_action = ""
	if _briefing or _game.state.outcome != "":
		return
	if _game.is_setup_open():
		_pick_setup_hex(hex)
		return
	if _supply_map_click(hex):
		return
	if _action == "air-refit" and not _refit_state.is_empty():
		var pay_click: Dictionary = PaymentUI.click_hex(_refit_state, hex)
		if bool(pay_click.get("consumed", false)):
			_refit_sync()
			_notice = str(pay_click.get("notice", ""))
			_render()
			return
	if _action == "fuel" and not _fuel_state.is_empty():
		if _fuel_map_click(hex):
			return
	if _action == "move" and not _move_group.is_empty() and _game.state.pending.is_empty():
		for member: Dictionary in _game.units_at(hex):
			var member_id := str(member.get("id", ""))
			if _move_group.has(member_id) and member.side == _game.actor():
				if _stop_move_member(member_id):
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
		if not _game.air_mission_flow().is_empty():
			_air_flow_map_click(hex)
			return
		if _air_mode in ["mission", "transfer"]:
			_air_selection_map_click(hex)
			return
		_air_target = hex
		_air_interceptor = ""
		_air_defender = ""
		_air_stage = 0
		_notice = ""
		_render()
		return
	if _action == "arrival":
		_arrival_map_click(hex)
		return
	if _action == "variable-supply":
		var placed := _dispatch({"type": "variable-supply", "hex": hex})
		if placed.ok:
			_notice = "SP 落到 %s，剩余 %d" % [hex, int((placed.value as Dictionary).get("remaining", 0))]
			if int((placed.value as Dictionary).get("remaining", 0)) <= 0:
				_action = "repl"
		else:
			_notice = str(placed.errorMessage)
		_render()
		return
	if _action == "special-place" and _special_return != "":
		var placed := _dispatch({"type": "special-return", "unitId": _special_return, "hex": hex})
		if placed.ok:
			_notice = "返场到 %s" % hex
			_special_return = ""
			_action = "repl"
		else:
			_notice = placed.errorMessage
		_render()
		return
	if _action == "rebuild-place" and _rebuild_key != "":
		_place_rebuild(hex)
		return
	if _action == "barrage":
		if _barrage_units.is_empty():
			return
		var preview: Dictionary = _game.artillery_barrage_preview(_barrage_units, hex, _barrage_options())
		if preview.ok:
			_barrage_target = hex
			_barrage_preview = preview.value
			var sources: Array = _barrage_preview.get("sources", [])
			_barrage_source = str(sources[0].get("id", "")) if sources.size() == 1 else ""
			_barrage_shells = 0
			_notice = ""
			_render()
		else:
			_notice = preview.errorMessage
			_render()
		return
	var pending: Dictionary = _game.state.pending
	if pending.has("advance"):
		_advance_map_click(hex, pending)
		return
	if str(pending.get("kind", "")) == "retreat":
		_retreat_map_click(hex, pending)
		return
	if not pending.is_empty():
		return
	if _action == "frontal-reserve" and _frontal_hex != "":
		var option: Dictionary = _game.frontal_reserve_options()
		if not (option.get("airbases", []) as Array).has(hex):
			_notice = "选择处于补给的友方空军基地（2.3c）"
			_render()
			return
		var claim := {"type": "frontal-reserve", "hex": _frontal_hex, "rebuildHex": hex}
		if _frontal_choice != "":
			claim["rebuildChoice"] = _frontal_choice
		_frontal_hex = ""
		_frontal_choice = ""
		_action = ""
		_submit(claim, "unit")
		return
	if _action == "breakout-place":
		if _special_return == "":
			return
		var placed := _dispatch({"type": "breakout-return", "unitId": _special_return, "hex": hex})
		if placed.ok:
			_notice = "突围返场：%s" % hex
			_special_return = ""
			if _game.breakout_return_pending().is_empty():
				_show("")
				return
		else:
			_notice = placed.errorMessage
		_render()
		return
	if _action == "supply-pay" or (_action == "combat" and _combat_step == 1):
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
	if _action == "combat":
		return
	if _cross_hex_selection():
		_notice = "跨格选择可批量翻面或供油。一起移动须同格，Esc 取消选择。"
		_render()
		return
	if _unit_id != "" and _game.state.phase == Phase.COMBAT and not _battle_ids(hex, _unit_id).is_empty():
		_begin_battle(hex, _unit_id)
		return
	if _open_overrun(hex):
		return
	if _unit_id != "" and _game.state.phase == Phase.EXPLOITATION and not _battle_ids(hex, _unit_id).is_empty():
		_begin_battle(hex, _unit_id)
		return
	if _unit_id != "" and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		var plan := StackMovement.plan(_game, _march_ids())
		if plan.ok and plan.value.paths.has(hex):
			_move_to(hex)
			return
	if not _moving().is_empty():
		for id: String in _moving():
			if str(_game.state.units.get(id, {}).get("hex", "")) == hex:
				if _stop_moving_member(id):
					return
		_notice = StackMovement.LOCK_MESSAGE
		_render()
		return
	_march.clear()
	if bool(window_route.get("consumed", false)) and str(window_route.get("route", "")) != "map":
		return
	_inspect_hex(hex, false)


func _moving() -> Array:
	return StackMovement.active(_game)


func _march_ids() -> Array:
	if not _moving().is_empty():
		return _moving().duplicate()
	if _unit_id == "":
		return []
	return _march.duplicate() if _march.has(_unit_id) else [_unit_id]


func _cross_hex_selection() -> bool:
	if _march.size() < 2:
		return false
	var origin: String = _game.state.units.get(_march[0], {}).get("hex", "")
	return _march.any(func(id: String): return _game.state.units.get(id, {}).get("hex") != origin)


func _begin_march(id: String) -> void:
	_close_context()
	_unit_id = id
	_inspect_id = id
	_selected_hex = _game.state.units[id].hex
	_march = [id]
	_target = ""
	_show("unit")


## 选中未供油单位也可以批量操作，行军资格仍由 StackMovement 单独裁决。
func _extend_march(id: String) -> bool:
	if not _march.is_empty():
		_toggle_march(id)
		return true
	if not (Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL)):
		return false
	if _game.state.phase not in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION] \
			or _game.is_setup_open() or not _moving().is_empty() or not _game.state.pending.is_empty():
		return false
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.get("side") != _game.actor() or unit.get("kind") == "aircraft":
		return false
	if _unit_id == "" or _unit_id == id or _game.state.units.get(_unit_id, {}).get("kind", "aircraft") == "aircraft":
		_begin_march(id)
		return true
	_march = [_unit_id]
	_action = "unit"
	_toggle_march(id)
	return true


func _toggle_march(id: String) -> void:
	if _march.has(id):
		if _march.size() == 1:
			_clear_selection()
			return
		else:
			_march.erase(id)
			_unit_id = _march[0]
			_inspect_id = _unit_id
			_selected_hex = _game.state.units[_unit_id].hex
	else:
		var unit: Dictionary = _game.state.units.get(id, {})
		if unit.get("side") != _game.actor() or unit.kind == "aircraft":
			_notice = "请选择本方地面算子"
			_render()
			return
		_march.append(id)
	_notice = ""
	_render()


func _finish_march() -> void:
	_close_context()
	var result := _dispatch({"type": "finish-move"})
	if result.ok:
		_unit_id = ""
		_inspect_id = ""
		_march.clear()
	_apply(result, "")


func _handle_move_end() -> bool:
	if not _moving().is_empty():
		_finish_march()
		return true
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" \
			or not _game.state.pending.is_empty() or _action != "":
		return false
	_command("advance")
	return true


func _switch_actor_command() -> void:
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" \
			or not _game.state.pending.is_empty() or not _moving().is_empty():
		_notice = "当前不能切方"
		_render()
		return
	var result := _dispatch({"type": "side-next"})
	if result.ok:
		_notice = "已切到 " + _side(_game.actor())
		_unit_id = ""
		_inspect_id = ""
		_march.clear()
		_selected_hex = ""
		_target = ""
		_action = ""
	else:
		_notice = str(result.errorMessage)
	_render()


func _toggle_stack_march() -> void:
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" \
			or not _game.state.pending.is_empty() or _action not in ["", "unit"]:
		return
	if not _march.is_empty():
		_march.clear()
		_notice = "整堆叠已关闭"
		_render()
		return
	var lead := _unit_id
	if lead == "" and _selected_hex != "":
		for unit: Dictionary in _game.units_at(_selected_hex):
			if unit.side == _game.actor() and unit.kind != "aircraft":
				lead = str(unit.get("id", ""))
				break
	if lead == "":
		_notice = "先选一枚己方地面单位"
		_render()
		return
	var origin := str(_game.state.units.get(lead, {}).get("hex", ""))
	var ids: Array = []
	for unit: Dictionary in _game.units_at(origin):
		if unit.side == _game.actor() and unit.kind != "aircraft":
			ids.append(str(unit.get("id", "")))
	if ids.size() <= 1:
		_notice = "该格本方仅一枚单位，无需整堆叠"
		_render()
		return
	_unit_id = lead
	_inspect_id = lead
	_selected_hex = origin
	_march = ids
	_notice = "整堆叠 · 同格 %d 枚" % ids.size()
	_render()


func _tool_move() -> void:
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" \
			or not _game.state.pending.is_empty() or not _moving().is_empty():
		return
	var unit: Dictionary = _game.state.units.get(_unit_id, {})
	if unit.is_empty() or unit.side != _game.actor() or unit.kind == "aircraft" \
			or str(unit.get("hex", "")) == "":
		_notice = "先选一枚可移动的己方地面单位（6.1）"
		_render()
		return
	_notice = ""
	_show("move")


func _tool_battle() -> void:
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" \
			or not _game.state.pending.is_empty() or not _moving().is_empty():
		return
	var unit_id := _unit_id if _unit_id != "" else _inspect_id
	if unit_id == "":
		_notice = "先选一枚己方单位，再点敌格发起战斗（9.0）"
		_render()
		return
	if _attack_markers().is_empty():
		_notice = "当前选中单位没有可攻击目标"
	else:
		_notice = "右键标「突」敌格发起突袭，或标「战」敌格发起战斗"
	_render()


func _rail_projection() -> Dictionary:
	var cards: Array = []
	var docs: Variant = _game.catalog.get("documents", {})
	if docs is Dictionary:
		var aux: Variant = (docs as Dictionary).get("auxCards", {})
		if aux is Dictionary:
			var raw_cards: Variant = (aux as Dictionary).get("cards", [])
			if raw_cards is Array:
				cards = raw_cards
	var side_defs: Array = [
		{"id": "axis", "label": "轴心", "short": "轴", "color": Style32.AXIS},
		{"id": "soviet", "label": "苏军", "short": "苏", "color": Style32.SOVIET},
	]
	var sides: Array = []
	for raw_side: Variant in side_defs:
		var side: Dictionary = raw_side
		var boxes: Array = []
		for box_kind: String in ["dead_pile", "air_box", "offboard"]:
			var card: Dictionary = {}
			for raw_card: Variant in cards:
				if raw_card is Dictionary and str((raw_card as Dictionary).get("side", "")) == str(side.get("id", "")) \
						and str((raw_card as Dictionary).get("boxKind", "")) == box_kind:
					card = raw_card
					break
			if card.is_empty() or not BOX_DEFS.has(box_kind):
				continue
			var glyph := str(BOX_DEFS[box_kind][0])
			var caption := str(BOX_DEFS[box_kind][1])
			boxes.append({"kind": glyph, "glyph": glyph, "label": caption,
				"action": "%s-%s" % [glyph, str(side.get("id", ""))]})
		var spec: Dictionary = side.duplicate()
		spec["boxes"] = boxes
		sides.append(spec)
	return {
		"viewer": "" if _briefing else _game.actor(),
		"sides": sides,
		"capacity": {"glyph": "track", "label": "容量轨", "action": "track"},
		"actions": {"status": "status", "log": "log", "undo": "undo", "settings": "settings"},
		"backLabel": "开始台",
	}


func _rail_signature(projection: Dictionary) -> String:
	return "%s|%s" % [str(projection.get("viewer", "")), str(projection.get("sides", []))]


func _sync_rail_projection() -> void:
	if _hud == null:
		return
	var projection := _rail_projection()
	var sig := _rail_signature(projection)
	if sig == _rail_sig:
		return
	_rail_sig = sig
	_hud.rebuild_rail(projection)


func _move_to(hex: String) -> void:
	var ids := _march_ids()
	var result := _dispatch({"type": "move", "unitIds": ids, "target": hex})
	if result.ok:
		_march.clear()
	_apply(result, "unit" if not _moving().is_empty() else "")


func _march_panel(stack: Array) -> void:
	var moving := not _moving().is_empty()
	var ids := _march_ids()
	var cross_hex := _cross_hex_selection()
	var title := "跨格多选" if cross_hex else "同堆移动"
	_heading("移动中" if moving else title, "6.1 · %d 枚" % ids.size())
	_plot_reach()
	if not moving:
		if cross_hex:
			_row("跨格选择仅供批量操作，点算子可移出。")
			stack = ids.map(func(id: String): return _game.state.units[id])
		elif _map.reach.is_empty():
			_row("暂无共同可达格，请检查供油、行动状态或调整选择。", Style32.ALERT)
		else:
			_row("点选算子增减选择，悬停预览路线，点击高亮格一起移动。")
		var grid := _grid()
		for u: Dictionary in stack:
			if u.side == _game.actor() and u.kind != "aircraft":
				_tile(grid, u, ids.has(u.id), _toggle_march.bind(u.id))
		var combat := ids.filter(func(id: String): return _game.state.units[id].get("combat", false))
		if not combat.is_empty():
			_hud.content.add_child(Style32.button("翻面 %d 枚 · Ctrl+F" % combat.size(), _flip_selected))
		var need := _fuel_targets()
		if not need.is_empty():
			_hud.content.add_child(Style32.button("逐枚供油 %d 枚 · Ctrl+U" % need.size(), _supply_selected))
		if _game.state.units[_unit_id].get("formation", "") != "":
			_hud.content.add_child(Style32.button("编队高亮 · Alt+A", _toggle_formation))
	for id: String in ids:
		var u: Dictionary = _game.state.units[id]
		_kv(u.name, "%s · 剩 %s MP" % [u.hex, _num(StackMovement.remaining(_game, u))])
	if not cross_hex:
		_target_buttons(_unit_id)
	if moving:
		for id: String in ids:
			var unit: Dictionary = _game.state.units.get(id, {})
			if unit.is_empty():
				continue
			_add_action("停车 %s" % _short_name(unit), _stop_moving_member.bind(id))
		if _session.can_undo_step():
			_add_action("撤销一步", _undo_move_step)
	else:
		if _session.can_undo_step():
			_add_action("撤销一步", _undo_move_step)
		if ids.size() == 1 and _game.is_transport_point(_game.state.units.get(ids[0], {})):
			_add_action("暂停", _pause_transport)
		_add_action("取消多选 · Esc", _clear_selection)


func _battle_ids(hex: String, first := "") -> Array:
	if _game.state.phase not in [Phase.COMBAT, Phase.EXPLOITATION] or not _moving().is_empty():
		return []
	if not _game.board.area.has(hex) or _game.state.attacked.has(_game.state.phase + ":" + hex):
		return []
	if not _game.units_at(hex).any(func(u: Dictionary): return u.side != _game.actor() and u.get("combat", false)):
		return []
	var eligible: Array = []
	for origin: String in _game.board.neighbors_of(hex):
		for u: Dictionary in _game.units_at(origin):
			if (first == "" or u.id == first) and LandCombat.candidate(_game, u.id, hex):
				eligible.append(u.id)
	return eligible


func _attack_markers() -> Dictionary:
	var marks := {}
	if _cross_hex_selection():
		return marks
	if _briefing or _game.is_setup_open() or _game.state.outcome != "" or not _game.state.pending.is_empty() \
			or _action not in ["", "unit"]:
		return marks
	var selected: Dictionary = _game.state.units.get(_unit_id, {})
	if _game.state.phase in [Phase.COMBAT, Phase.EXPLOITATION] and _moving().is_empty():
		var checked := {}
		for u: Dictionary in _game.state.units.values():
			if u.side == _game.actor() or not u.get("combat", false) or u.hex == "" or checked.has(u.hex):
				continue
			checked[u.hex] = true
			if not _battle_ids(u.hex).is_empty():
				marks[u.hex] = "战"
	if not selected.is_empty() and selected.side == _game.actor() and selected.hex != "":
		for hex: String in _game.board.neighbors_of(selected.hex):
			if not _assault_ids(hex, _unit_id).is_empty():
				marks[hex] = "突"
	return marks


func _begin_battle(hex: String, first := "") -> void:
	_close_context()
	var ids := _battle_ids(hex, first)
	if ids.is_empty():
		_notice = "当前没有可攻击该格的单位"
		_render()
		return
	_march.clear()
	_unit_id = first if first != "" else ids[0]
	_inspect_id = _unit_id
	_attackers = [_unit_id]
	_target = hex
	_selected_hex = _game.state.units[_unit_id].hex
	_clear_combat_state()
	_show("combat")


func _assault_ids(hex: String, id: String) -> Array:
	if _game.state.phase not in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		return []
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty() or not _game.board.neighbors_of(unit.hex).has(hex):
		return []
	var options := LandCombat.overrun_options(_game, hex)
	if not options.ok:
		return []
	var group: Array = options.value.byOrigin.get(unit.hex, [])
	var eligible: Array = group.map(func(u: Dictionary): return u.id)
	var selected := _march_ids() if id == _unit_id or not _moving().is_empty() else [id]
	return selected.filter(func(uid: String): return eligible.has(uid))


func _target_buttons(id: String) -> void:
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty():
		return
	for hex: String in _game.board.neighbors_of(unit.hex):
		if not _battle_ids(hex, id).is_empty():
			_hud.content.add_child(Style32.button("发起战斗 → " + hex, _begin_battle.bind(hex, id)))
		if not _assault_ids(hex, id).is_empty():
			_hud.content.add_child(Style32.button("突袭（3 MP） → " + hex, _start_overrun.bind(hex, id)))


func _open_overrun(hex: String, id := "") -> bool:
	var leader := _unit_id if id == "" else id
	var ids := _assault_ids(hex, leader)
	if ids.is_empty() or not LandCombat.overrun_declare(_game, ids, hex).ok:
		return false
	_unit_id = ids[0]
	_attackers = ids
	_target = hex
	_clear_combat_state()
	_combat_overrun = true
	_show("combat")
	return true


func _start_overrun(hex: String, id := "") -> void:
	_close_context()
	if not _open_overrun(hex, id):
		_notice = "当前单位不能对该格突袭"
		_render()


func _inspect_hex(hex: String, open_panel: bool) -> void:
	_close_context()
	_move_group = []
	if _briefing or not _game.state.pending.is_empty():
		return
	_selected_hex = hex
	_target = ""
	_refit_hex = ""
	_refit_ids = []
	_refit_source = ""
	_refit_state = {}
	_fuel_state = {}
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
	var unit := SetupPlacement.piece(_game, _setup_unit)
	if unit.is_empty() or unit.side != actor:
		_setup_unit = ""
		_selected_hex = hex
		_setup_box_only = false
		for candidate: Dictionary in _setup_units(actor, _setup_tab):
			if candidate.hex == hex:
				_setup_unit = candidate.id
				break
		_render()
		return
	if unit.hex == hex and _setup_extra.is_empty():
		_selected_hex = hex
		_render()
		return
	var result := _dispatch({"type": "setup-move", "unitIds": _setup_ids(), "target": hex})
	if result.ok:
		_selected_hex = "" if hex == AirBasing.BOX else hex
		_setup_unit = ""
		if unit.kind == "aircraft" and hex != AirBasing.BOX:
			_setup_box_only = false
		_notice = ""
	else:
		_notice = result.errorMessage
	_render()


func _context_requested(hex: String, tray_id := "", anchor: Variant = null) -> void:
	if _briefing or _game.state.outcome != "" or not _game.state.pending.is_empty():
		return
	_context_hex = hex
	_selected_hex = hex
	var items: Array = []
	var air_flow_now: Dictionary = _game.air_mission_flow()
	if not air_flow_now.is_empty():
		items.append({"label": "空军任务 · 继续当前任务（%s）" % AirUI.kind_label(str(air_flow_now.get("kind", ""))),
			"action": _open_air_flow})
		_show_context(items, anchor)
		return
	if not _moving().is_empty():
		if not _assault_ids(hex, _moving()[0]).is_empty():
			items.append({"label": "突袭（3 MP）", "action": _start_overrun.bind(hex)})
		elif hex == _game.state.units[_moving()[0]].hex:
			for target: String in _game.board.neighbors_of(hex):
				if not _assault_ids(target, _moving()[0]).is_empty():
					items.append({"label": "突袭（3 MP） → " + target, "action": _start_overrun.bind(target)})
		if items.is_empty():
			_close_context()
			return
		_show_context(items, anchor)
		return
	if _game.is_setup_open():
		var picked := SetupPlacement.piece(_game, _setup_unit)
		if not picked.is_empty() and (picked.hex != hex or not _setup_extra.is_empty()):
			items.append({"label": "部署至 " + hex, "action": _setup_move_selected.bind(hex)})
		for unit: Dictionary in _game.units_at(hex):
			if unit.side != _game.actor() or (tray_id != "" and unit.id != tray_id):
				continue
			if unit.kind == "aircraft" or unit.has("setupRule"):
				items.append({"label": "选择 " + _short_name(unit), "action": _setup_select.bind(unit.id)})
		if items.is_empty():
			_close_context()
			_notice = "剧本固定初设" if tray_id != "" else ""
			_render()
			return
	else:
		var stack: Array = _game.units_at(hex)
		if tray_id != "":
			stack = stack.filter(func(u: Dictionary): return u.id == tray_id)
		var own: Dictionary = {}
		for unit: Dictionary in stack:
			if unit.side == _game.actor() and (unit.id == _unit_id or own.is_empty()):
				own = unit
		var battle_ids := _battle_ids(hex)
		if not battle_ids.is_empty():
			items.append({"label": "发起战斗 · 攻击 " + hex, "action": _begin_battle.bind(hex, _unit_id if battle_ids.has(_unit_id) else "")})
		if not own.is_empty():
			for target: String in _game.board.neighbors_of(hex):
				if not _battle_ids(target, own.id).is_empty():
					items.append({"label": "发起战斗 → " + target, "action": _begin_battle.bind(target, own.id)})
				if not _assault_ids(target, own.id).is_empty():
					items.append({"label": "突袭（3 MP） → " + target, "action": _start_overrun.bind(target, own.id)})
			if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION] and _game.move_plan(own.id).ok:
				items.append({"label": "同堆移动 · 多选", "action": _begin_march.bind(own.id)})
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
			for brk: Dictionary in _game.breakdown_options():
				if str(brk.get("id", "")) == str(own.id):
					items.append({"label": "%s · 拆分" % short, "action": _play_command.bind({
						"type": "breakdown-create", "unitId": own.id, "timing": str(brk.get("timing", "startMove"))})})
					break
			for child_id: String in _game.breakdown_absorb_options(str(own.id)):
				var child: Dictionary = _game.state.units.get(child_id, {})
				items.append({"label": "%s · 吸收 %s" % [short, _short_name(child)], "action": _play_command.bind({
					"type": "breakdown-absorb", "unitId": own.id, "removeId": child_id, "timing": "segmentEnd"})})
			if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION] and not _game.state.spent.has(own.id) and _game.move_plan(own.id).ok:
				items.append({"label": "%s · 移动" % short, "action": _select_from_context.bind(own.id, hex)})
			var own_stats: Dictionary = _game.unit_stats(own) if own.get("combat", false) else {}
			if float(own_stats.get("barrage", 0)) >= 1.0 and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.COMBAT, Phase.EXPLOITATION] and not _game.state.spent.has(own.id):
				items.append({"label": "%s · 炮击" % short, "action": _start_barrage.bind(own.id)})
			if _game.state.phase == Phase.MOVEMENT and not _game.state.spent.has(own.id) and own.get("combat", false):
				items.append({"label": "%s · 翻面" % short, "action": _play_command.bind({"type": "flip", "unitId": own.id})})
			for method: String in _game.fuel_methods(own.id):
				items.append({"label": "%s · %s" % [short, FuelUI.menu_label(method)],
					"action": _open_fuel.bind(own.id, method)})
			for release_row: Dictionary in _game.reserve_release_options(hex):
				var release_unit: Dictionary = _game.state.units.get(str(release_row.unitId), own)
				items.append({"label": "%s · 释放预备" % _short_name(release_unit),
					"action": _play_command.bind({"type": "reserve-release", "unitId": str(release_row.unitId)})})
			if _game.state.phase == Phase.MOVEMENT and own.side == _game.actor():
				var breakout := LandCombat.breakout_eligibility(_game, own.id)
				if breakout.ok and bool(breakout.value.eligible):
					items.append({"label": "%s · 突围（12.8e）" % short,
						"action": _attempt_breakout.bind(own.id)})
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
			if own.side == "axis" and _game.state.phase == Phase.MOVEMENT:
				for kind: String in _game.construction_options(hex):
					items.append({"label": "建造标记 · %s（3.5）" % ("桥梁" if kind == "bridge" else "简易机场"),
						"action": _play_command.bind({"type": "construction-marker", "hex": hex, "kind": kind})})
		if _game.state.phase == Phase.REINFORCEMENT and _game.actor() == "soviet" \
				and not _game.frontal_reserve_batch().is_empty() and _game.frontal_reserve_candidates().has(hex):
			var front_options: Dictionary = _game.frontal_reserve_options()
			var front_choices: Array = front_options.get("choices", [])
			if front_choices.is_empty():
				items.append({"label": "方面军预备队 · 领取（2.3c）",
					"action": _start_frontal_reserve.bind(hex, "")})
			else:
				for choice: String in front_choices:
					items.append({"label": "方面军预备队 · 重建 %s（2.3c）" % ("HQ" if choice == "hq" else "炮兵"),
						"action": _start_frontal_reserve.bind(hex, choice)})
		if not _assault_ids(hex, _unit_id).is_empty():
			items.push_front({"label": "突袭（3 MP）", "action": _start_overrun.bind(hex)})
		elif own.is_empty() and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
			var available := LandCombat.overrun_options(_game, hex)
			if available.ok:
				for origin: String in available.value.byOrigin:
					var leader: Dictionary = available.value.byOrigin[origin][0]
					items.append({"label": "从 %s 突袭（3 MP）" % origin, "action": _start_overrun.bind(hex, leader.id)})
		if _game.state.phase == Phase.AIRCRAFT_REFIT:
			items.append({"label": "空投计划", "action": _open_air.bind(hex)})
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
			for raw_item: Variant in AirUI.menu_items(_game.air_menu_kinds(hex)):
				var menu_item: Dictionary = raw_item if raw_item is Dictionary else {}
				items.append({"label": str(menu_item.get("label", "")),
					"action": _open_air.bind(hex, str(menu_item.get("kind", "")))})
			items.append({"label": "空军转场（14.11）", "action": _open_air_transfer.bind(hex)})
		if not stack.is_empty() or not _game.state.airBases.is_empty():
			items.append({"label": "查看堆叠", "action": _inspect_hex.bind(hex, true)})
		if _game.state.phase == Phase.REINFORCEMENT:
			items.append({"label": "增援窗口", "action": _open_reinforcement_window})
		if _game._panzer_rules_active():
			items.append({"label": "装甲义务（3.4）", "action": _show.bind("panzer")})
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
	_show_context(items, anchor)


func _short_name(unit: Dictionary) -> String:
	return ActionUI.short_name(unit)


func _setup_ids() -> Array:
	return [_setup_unit] + _setup_extra if _setup_unit != "" else []


func _toggle_setup_multi() -> void:
	_setup_multi = not _setup_multi
	_setup_extra.clear()
	_render()


func _setup_select(id: String) -> void:
	_close_context()
	var unit := SetupPlacement.piece(_game, id)
	if unit.is_empty() or unit.side != _game.actor() or (unit.kind != "aircraft" and not unit.has("setupRule")):
		return
	var tab := "air" if unit.kind == "aircraft" else ("units" if unit.kind == "ground" else "sp")
	var batch := _setup_multi or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_SHIFT)
	if not batch or tab != _setup_tab or _setup_unit == "":
		_setup_extra.clear()
		_setup_unit = id
	elif _setup_unit == id:
		_setup_unit = "" if _setup_extra.is_empty() else _setup_extra.pop_front()
	elif _setup_extra.has(id):
		_setup_extra.erase(id)
	else:
		_setup_extra.append(id)
	_notice = ""
	_selected_hex = unit.hex
	_setup_tab = tab
	if unit.hex != "":
		_setup_box_only = false
	elif unit.has("setupRule") and unit.setupRule.has("anchors"):
		_map.reveal(unit.setupRule.anchors[0], size.x * 0.7)
	_render()


func _setup_move_selected(hex: String) -> void:
	if _setup_unit.is_empty():
		return
	_close_context()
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


func _attempt_breakout(id: String) -> void:
	_close_context()
	var result := _dispatch({"type": "breakout", "unitId": id})
	if result.ok and bool(result.value.get("success", false)):
		_notice = "突围成功 · 第 %d 回合返回" % int(result.value.get("returnTurn", 0))
	else:
		_notice = result.errorMessage if not result.ok else "突围失败"
	_render()


func _start_frontal_reserve(hex: String, choice: String) -> void:
	_close_context()
	var options: Dictionary = _game.frontal_reserve_options()
	if options.is_empty():
		_notice = "当前无方面军预备队批次"
		_render()
		return
	var airbases: Array = options.get("airbases", [])
	if bool(options.get("needsIl2", false)):
		if airbases.is_empty():
			_notice = "没有处于补给的友方空军基地可重建 IL.2"
			_render()
			return
		if airbases.size() > 1:
			_frontal_hex = hex
			_frontal_choice = choice
			_action = "frontal-reserve"
			_selected_hex = hex
			_notice = "选择空军基地（2.3c）"
			_render()
			return
	var command := {"type": "frontal-reserve", "hex": hex}
	if choice != "":
		command["rebuildChoice"] = choice
	if bool(options.get("needsIl2", false)) and not airbases.is_empty():
		command["rebuildHex"] = str(airbases[0])
	_submit(command, "unit")


func _start_rail(id: String) -> void:
	_close_context()
	_unit_id = id
	_action = "rail:" + id
	_notice = ""
	_render()


func _fuel_label(method: String) -> String:
	return FuelUI.method_label(method)


func _fuel_context_from_projection(projection: Dictionary, command: Dictionary) -> Dictionary:
	return FuelUI.create({
		"method": str(projection.get("method", "single")),
		"rule": str(projection.get("rule", "12.5c")),
		"cost": int(projection.get("cost", 1)),
		"costUnit": str(projection.get("unitLabel", "T")),
		"subject": projection.get("subject", {}),
		"targets": projection.get("targets", []),
		"sources": projection.get("sources", []),
		"paid": bool(projection.get("paid", false)),
		"command": command,
	})


func _open_fuel(id: String, method := "single") -> void:
	_close_context()
	if method == "batch":
		_open_batch_fuel(_march_ids())
		return
	_unit_id = id
	var projection: Dictionary = _game.fuel_projection(id, method)
	if not bool(projection.get("ok", false)):
		_fuel_state = {}
		_notice = str(projection.get("message", "当前不能执行这项加油操作"))
		_render()
		return
	_fuel_state = _fuel_context_from_projection(projection,
		{"type": "fuel", "method": method, "unitId": id})
	_notice = ""
	_show("fuel")


func _open_batch_fuel(ids: Array) -> void:
	_close_context()
	var projection: Dictionary = _game.fuel_batch_projection(ids)
	if not bool(projection.get("ok", false)):
		_fuel_state = {}
		_notice = str(projection.get("message", "所选单位当前无需或不能逐枚供油"))
		_render()
		return
	_fuel_state = _fuel_context_from_projection(projection,
		{"type": "fuel", "unitIds": (projection.get("targetIds", []) as Array).duplicate()})
	_notice = ""
	_show("fuel")


func _fuel_map_click(hex: String) -> bool:
	if _action != "fuel" or _fuel_state.is_empty():
		return false
	var clicked: Dictionary = FuelUI.click_hex(_fuel_state, hex)
	if not bool(clicked.get("consumed", false)):
		return false
	_notice = str(clicked.get("notice", ""))
	_render()
	return true


func _fuel_select_source(id: String) -> void:
	if _fuel_state.is_empty():
		return
	var picked: Dictionary = FuelUI.select_source(_fuel_state, id)
	_notice = "" if bool(picked.get("ok", false)) else str(picked.get("message", ""))
	_render()


func _confirm_fuel_pay() -> void:
	if _fuel_state.is_empty():
		return
	var confirmed: Dictionary = FuelUI.confirm_command(_fuel_state)
	if not bool(confirmed.get("ok", false)):
		_notice = str(confirmed.get("message", "当前无法确认加油"))
		_render()
		return
	var result: Dictionary = _dispatch(confirmed.get("command", {}))
	if not result.ok:
		FuelUI.reopen(_fuel_state)
		_notice = result.errorMessage
		_render()
		return
	_fuel_state = {}
	_apply(result, "unit")


func _close_context() -> void:
	if _context_panel != null and is_instance_valid(_context_panel):
		_context_panel.queue_free()
	_context_panel = null
	_context_hex = ""


func _show_context(items: Array, anchor: Variant = null) -> void:
	_close_context()
	_context_hex = _selected_hex
	var panel: PanelContainer = _ui.show_context(items, _context_hex)
	if anchor is Vector2:
		panel.position = ActionUI.context_position(anchor, items.size(), _ui.workspace_size())
	panel.connect("picked", _on_context_picked)
	_context_panel = panel


func _on_context_picked(_label: String, item: Dictionary) -> void:
	var action: Variant = item.get("action", null)
	if action is Callable and (action as Callable).is_valid():
		(action as Callable).call()


func _hover_hex(hex: String) -> void:
	_hover = hex
	_preview_route()
	_update_hex_box()


## 悬停只读上次渲染的计划。整堆的 costs 是比例，实际 MP 须分别从 members 取。
func _preview_route() -> void:
	if _game != null and str(_game.state.pending.get("kind", "")) == "retreat":
		_retreat_sync_map(_game.state.pending)
		_map.queue_redraw()
		return
	if _hover_plan.is_empty():
		return
	var path: Array = _hover_plan.paths.get(_hover, [])
	_map.preview = path
	_map.preview_text = ""
	if not path.is_empty():
		var costs: Array = []
		var left: Array = []
		for id: String in _hover_plan.members:
			var cost: float = _hover_plan.members[id].costs[_hover]
			costs.append(cost)
			left.append(StackMovement.remaining(_game, _game.state.units[id]) - cost)
		_map.preview_text = "%d 格 · 耗 %s MP · 剩 %s MP" % [path.size() - 1, _range_text(costs), _range_text(left)]
	_map.queue_redraw()


func _range_text(values: Array) -> String:
	var low: float = values.min()
	var high: float = values.max()
	return _num(low) if is_equal_approx(low, high) else "%s–%s" % [_num(low), _num(high)]


func _show(action: String) -> void:
	if action != "air":
		_reset_air_ui()
	if action == "":
		_refit_hex = ""
		_refit_ids = []
		_refit_source = ""
		_refit_state = {}
	if _game != null and _game.state.phase == Phase.REINFORCEMENT and action != "" \
			and not action in INSPECT_ACTIONS:
		var mapped_step := _reinf_step_for_action(action)
		if mapped_step != "":
			var screen_model := _reinf_screen_model()
			if not screen_model.is_empty():
				if not ReinfUI.screen_step_ids(screen_model).has(mapped_step):
					mapped_step = _reinf_step_for_action(
						_reinf_default_action(ReinfUI.screen_current(screen_model)))
				if mapped_step != "":
					ReinfUI.screen_goto(screen_model, mapped_step)
					if mapped_step != "arrival" and not _arrival_ui.is_empty():
						ReinfUI.arrival_clear(_arrival_ui)
	if action != "combat":
		_clear_combat_state()
	if action != "frontal-reserve":
		_frontal_hex = ""
		_frontal_choice = ""
	if action not in ["supply", "supply-pay", "supplyledger"]:
		_supply_state = {}
	if action != "fuel":
		_fuel_state = {}
	_action = action
	_notice = ""
	_hud.close_menu()
	_render()


func _dismiss() -> void:
	if _action == "supplyledger":
		_close_supply_ledger()
		return
	if not _fuel_state.is_empty():
		FuelUI.cancel(_fuel_state)
		_fuel_state = {}
	if _action in INSPECT_ACTIONS:
		_show("")
		return
	if not _game.state.pending.is_empty() or _briefing or _game.state.outcome != "":
		return
	_target = ""
	_payment_selected = ""
	_refit_hex = ""
	_refit_ids = []
	_refit_source = ""
	_refit_state = {}
	_barrage_units = []
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_kind = "combat-units"
	_barrage_re = {}
	_barrage_shells = 0
	_reset_air_ui()
	_special_return = ""
	_frontal_hex = ""
	_frontal_choice = ""
	_attackers = []
	_clear_combat_state()
	_consolidate_keep = ""
	_move_group = []
	_show("")


func _next_phase() -> void:
	if _briefing:
		_finish_briefing()
		return
	if not _game.state.pending.is_empty() or _game.state.outcome != "":
		return
	var result := _dispatch({"type": "advance"})
	if result.ok:
		_highlight_formation = ""
		_unit_id = ""
		_selected_hex = ""
		_hover = ""
		_target = ""
	var action := "supply" if _game.state.phase == Phase.SUPPLY else ""
	if _game.state.phase == Phase.REINFORCEMENT:
		action = _reinf_default_action(ReinfUI.screen_current(_reinf_screen_model()))
	if not result.ok and action != "":
		_action = action
	_apply(result, action)


func _dispatch(action: Dictionary) -> Dictionary:
	var result: Dictionary = _session.dispatch({"kind": "command", "revision": _session.revision(), "action": action})
	if result.ok and result.value.has("rolls"):
		_show_rolls(result.value.rolls)
	elif result.ok and action.type == "panzer-dg":
		var unit: Dictionary = _game.state.units[action.unitId]
		_show_rolls({"title": "装甲集群  ·  3.4a", "rows": [unit.name + "  " + unit.hex], "outcome": "DG"})
	return result


func _clear_rolls() -> void:
	if is_instance_valid(_roll_panel):
		_roll_panel.hide()
		_roll_panel.queue_free()
	_roll_panel = null


func _show_rolls(rolls: Dictionary) -> void:
	if _hud == null or _hud.workspace == null:
		return
	_clear_rolls()
	var panel := PanelContainer.new()
	_roll_panel = panel
	panel.name = "RollResult"
	panel.position = Vector2(8, 106)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Style32.box(Style32.PANEL, Style32.GOLD, 12, 9, 5))
	_hud.workspace.add_child(panel)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	panel.add_child(body)
	body.add_child(Style32.label(rolls.title, Style32.GOLD, 14))
	for line: String in rolls.rows:
		body.add_child(Style32.label(line, Style32.TEXT, 14))
	if rolls.outcome != "":
		body.add_child(Style32.label("战果    " + str(rolls.outcome), Style32.ALERT if "DG" in rolls.outcome else Style32.TITLE, 14))
	for label: Control in body.get_children():
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var timer := Timer.new()
	timer.one_shot = true
	panel.add_child(timer)
	timer.timeout.connect(_clear_rolls)
	if panel.is_inside_tree():
		timer.start(8.0)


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
		if action != "move":
			_move_group = []
		var pending_now: Dictionary = _game.state.pending
		if pending_now.has("advance"):
			_combat_step = 8
		elif str(pending_now.get("kind", "")) == "retreat":
			_combat_step = 7
	_render()


func _render() -> void:
	if _action != "air-refit" and not _refit_state.is_empty():
		_refit_hex = ""
		_refit_ids = []
		_refit_source = ""
		_refit_state = {}
	if _map == null:
		return
	_close_context()
	if _game.state.phase != Phase.REINFORCEMENT:
		_reinf_screen = {}
		_arrival_ui = {}
		_roll_ui = {}
		_slow_ui = {}
		_rebuild_ui = {}
	# 死亡堆的候选键包含下标，离开重建或撤回时不能沿用上次的选择。
	if _action not in ["rebuild", "rebuild-place"]:
		_rebuild_key = ""
		_rebuild_ui = {}
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat" and not _retreat_state.is_empty():
		_retreat_state = {}
		_retreat_plan_signature = ""
		_retreat_plan_value = {}
	if _setup_unit == "":
		_setup_extra.clear()
	if not _march.has(_unit_id) or not _moving().is_empty():
		_march.clear()
	if not _moving().is_empty() and pending.is_empty() and _action != "combat" and _action not in INSPECT_ACTIONS:
		if _action not in ["unit", ""]:
			_notice = StackMovement.LOCK_MESSAGE
		_action = "unit"
		_unit_id = _moving()[0]
		_inspect_id = _unit_id
		_target = ""
		_selected_hex = _game.state.units[_unit_id].hex
	var setup_open: bool = _game.is_setup_open()
	var inspection: bool = _action in INSPECT_ACTIONS
	if not inspection and _game.state.phase == Phase.REINFORCEMENT and not _briefing \
			and _game.state.outcome == "" and pending.is_empty():
		var screen_model := _reinf_screen_model()
		var mapped := _reinf_step_for_action(_action)
		if _action == "":
			mapped = _reinf_default_action(ReinfUI.screen_current(screen_model))
			if mapped != "":
				_action = mapped
		if mapped != "" and ReinfUI.screen_current(screen_model) != mapped:
			ReinfUI.screen_goto(screen_model, mapped)
	var mode := _action
	if setup_open and not inspection:
		mode = "setup"
	if not inspection:
		if mode.begins_with("supply") or pending.get("kind") == "attrition":
			mode = "supply"
		if not pending.is_empty() or _briefing or _game.state.outcome != "":
			mode = "supply" if pending.get("kind") == "attrition" else "sheet"
	if _game.state.phase != Phase.SUPPLY:
		_supply_state = {}
	elif mode == "supply" or _action in ["supply", "supply-pay", "supplyledger"] \
			or pending.get("kind") == "attrition":
		_supply_sync(true)
	var show := mode != "" or setup_open
	_fog = _game.fog_projection(_game.actor())
	_sync_rail_projection()
	_hud.set_band_side("" if _briefing else _game.actor())
	_hud.reset_drawer(show, mode)
	_map.show_image = bool(_layers.image)
	_map.show_grid = bool(_layers.grid)
	_map.show_labels = bool(_layers.labels)
	_map.show_edges = bool(_layers.edges)
	_map.show_control = bool(_layers.control)
	_map.show_zoc = bool(_layers.zoc)
	_map.set_projection(_fog)
	_map.selected = _selected_hex if _target == "" else _target
	_map.focused_unit = _setup_unit if setup_open else _unit_id
	_map.visible_side = _game.actor() if setup_open and not _briefing else ""
	_map.box_enabled = _can_select_counters()
	if pending.has("advance"):
		var advance_model := _advance_model(pending)
		_map.selected_ids = AdvanceUI.ring_ids(advance_model, _advance_defenders_present(pending))
	elif str(pending.get("kind", "")) == "retreat":
		_map.selected_ids = RetreatUI.focus_ids(_retreat_model(pending))
	elif setup_open:
		_map.selected_ids = _setup_ids()
	else:
		_map.selected_ids = _march_ids()
	_map.formation = _highlight_formation
	_hover_plan = {}
	_map.preview_text = ""
	_map.preview = []
	_map.reach = {}
	_map.retreat_marks = {}
	_map.attack_markers = _attack_markers()
	_map.coverage = {}
	_map.payment_hexes = {}
	if _action == "air-refit" and not _refit_state.is_empty():
		for marked: Variant in PaymentUI.highlight_hexes(_refit_state):
			_map.reach[str(marked)] = true
		var refit_marks: Dictionary = PaymentUI.map_marks(_refit_state)
		for marked: Variant in refit_marks:
			_map.payment_hexes[str(marked)] = bool(refit_marks[marked])
		var refit_selected_hex := PaymentUI.selected_hex(_refit_state)
		if refit_selected_hex != "":
			_map.selected = refit_selected_hex
	if _action == "fuel" and not _fuel_state.is_empty():
		var fuel_marks: Dictionary = FuelUI.map_marks(_fuel_state)
		for marked: Variant in fuel_marks:
			_map.reach[str(marked)] = true
			_map.payment_hexes[str(marked)] = bool(fuel_marks[marked])
		var fuel_selected_hex := FuelUI.selected_hex(_fuel_state)
		if fuel_selected_hex != "":
			_map.selected = fuel_selected_hex
	elif not _fuel_state.is_empty():
		_fuel_state = {}
	if _game.state.phase == Phase.SUPPLY and not _supply_state.is_empty():
		if _action != "supplyledger":
			var supply_marks: Dictionary = SupplyUI.map_marks(_supply_state)
			if bool(supply_marks.get("active", false)):
				for raw_hex: Variant in (supply_marks.get("candidates", []) as Array):
					_map.reach[str(raw_hex)] = true
				var supply_mark_map: Dictionary = supply_marks.get("marks", {})
				for raw_hex: Variant in supply_mark_map:
					_map.payment_hexes[str(raw_hex)] = bool(supply_mark_map[raw_hex])
		var supply_focus := SupplyUI.selected_hex(_supply_state)
		if supply_focus != "":
			_map.selected = supply_focus
	_map.sources = _game.board.active_source_hexes(_game.state, _game.actor()) if _game.state.phase == Phase.SUPPLY else []
	if _action == "barrage" and _barrage_preview.is_empty() and not _barrage_units.is_empty():
		for candidate: String in _barrage_target_hexes():
			_map.reach[candidate] = true
	if _action == "air":
		var render_flow: Dictionary = _game.air_mission_flow()
		if not render_flow.is_empty():
			_map.selected = str(render_flow.get("target", _selected_hex))
			if str(render_flow.get("step", "")) == "returnToBase":
				if _air_return_state.is_empty() or _air_return_sig != _air_flow_sig(render_flow):
					_sync_air_return_state(render_flow)
				for candidate: Variant in AirUI.return_candidate_hexes(_air_return_state):
					_map.reach[str(candidate)] = true
			else:
				_air_return_state = {}
				_air_return_sig = ""
		else:
			_air_return_state = {}
			_air_return_sig = ""
			_map.selected = _air_target if (_air_target != "" and _air_target != AirBasing.BOX) else _selected_hex
			if _air_mode == "transfer":
				for candidate: String in _air_transfer_targets():
					_map.reach[candidate] = true
			elif _air_mode == "mission" and not _air_planes.is_empty():
				for candidate: String in _air_target_hexes():
					_map.reach[candidate] = true
	_payment = []
	var stack: Array = _visible_stack(_selected_hex)
	if _action == "variable-supply":
		for candidate: String in _game.variable_supply_candidates():
			_map.reach[candidate] = true
	if _action == "arrival":
		for candidate: Variant in ReinfUI.arrival_candidate_hexes(_arrival_model()):
			_map.reach[str(candidate)] = true
	if _action == "special-place" and _special_return != "":
		for candidate: String in _game.special_return_candidates():
			_map.reach[candidate] = true
	if _action == "breakout-place" and _special_return != "":
		for candidate: String in _game.breakout_return_candidates():
			_map.reach[candidate] = true
	if _action == "rebuild-place" and _rebuild_key != "":
		for candidate: String in _game.rebuild_hexes(_rebuild_key):
			_map.reach[candidate] = true
		if _map.reach.is_empty() and _notice == "":
			_notice = "没有合法地图落点（13.5a / 13.5f）"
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
		_supply_drawer()
	elif pending.get("kind") == "retreat":
		_retreat_drawer(pending)
	elif pending.get("kind") == "barrage-losses":
		_barrage_loss_drawer(pending)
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
			"panzer": _panzer_drawer()
			"repl", "variable-supply", "special", "special-place": _roll_screen_drawer()
			"breakout-place": _breakout_drawer()
			"slow": _slow_drawer()
			"rebuild", "rebuild-place": _rebuild_drawer()
			"": _plot_reach()
			_: _inspection_drawer()
	_hud.finish_drawer()
	_map.preview_obstacle = _hud.drawer.get_rect() if _hud.drawer.visible else Rect2()
	_preview_route()
	_hud.set_drawer_locked(_briefing or setup_open or _game.state.outcome != "" or not pending.is_empty())
	if _host != null:
		var task_open: bool = show and (mode not in ["", "unit"] or not pending.is_empty())
		_host.set_task_window({"open": task_open, "kind": mode,
			"mandatory": not pending.is_empty() or setup_open or _action in ["move", "combat"]})
	_hud.show_band_selection(_action)
	_hud.update_tray(stack, _game.catalog.groundUnits, _setup_unit if setup_open and not inspection else ("" if inspection else _unit_id),
		show and mode not in ["unit", "move", "view-settings", "setup"])
	_update_hex_box()
	_update_status()
	if show and mode not in ["unit", "move", "view-settings"] and _action == "combat" or (
			show and mode not in ["unit", "move", "view-settings"]
			and (not pending.is_empty() or _payment_selected != ""
				or FuelUI.selected_hex(_fuel_state) != "")):
		var focus: String = pending.get("hex", _map.selected)
		_map.reveal(focus, _hud.drawer.position.x)
	if _game.state.phase == Phase.SUPPLY and not _supply_state.is_empty() \
			and _action in ["supply", "supply-pay"]:
		var supply_focus := SupplyUI.selected_hex(_supply_state)
		if supply_focus != "":
			_map.reveal(supply_focus, _hud.drawer.position.x)
	if _session != null:
		_session.autosave_if_boundary()
	_map.queue_redraw()


## 界面可见堆叠：只取战雾投影放行的算子（4.9a），不在抽屉/底栏另行展示隐藏算子。
func _visible_stack(hex: String) -> Array:
	var rows: Array = _game.units_at(hex)
	if _fog.is_empty():
		return rows
	var visible_ids: Array = _fog.get("visibleIds", [])
	return rows.filter(func(unit: Dictionary) -> bool:
		return visible_ids.has(str(unit.get("id", ""))))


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
		"—" if owner == "" else _side(owner), _visible_stack(hex).size(), _game.fort_level(hex))


func _update_status() -> void:
	var state: Dictionary = _game.state
	var phase: String = state.phase
	var decision := _side(_game.actor())
	if _action == "combat" and (_combat_step == 1 or _combat_step == 3 or (_combat_step == 2 and _declaring_defender)):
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
	elif _action.begins_with("supply") or (
			str(state.pending.get("kind", "")) == "attrition" and not _briefing \
			and not _supply_state.is_empty()):
		if not _supply_state.is_empty():
			var supply_info: Dictionary = SupplyUI.summary(_supply_state)
			step = str(supply_info.get("stepLabel", "补给检查"))
		else:
			step = "补给检查"
	elif _action == "combat" or not state.pending.is_empty():
		step = "待确认"
	elif state.phase == Phase.REINFORCEMENT and not _briefing:
		var reinf_step := ReinfUI.screen_current(_reinf_screen_model())
		if reinf_step != "":
			step = _reinforcement_step_label(reinf_step)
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
	_hud.set_advance_visible(not _briefing and not setup_open and state.outcome == "" and _moving().is_empty())
	_hud.set_undo_available(not _briefing and state.outcome == "" and _session.can_undo())
	var message := _notice
	if message == "" and not _map.attack_markers.is_empty():
		message = "右键标「突」的敌格发起突袭" if _map.attack_markers.values().has("突") else "右键标「战」的敌格发起战斗"
	if message == "" and _map.box_enabled:
		message = "左拖框选 · 中/右拖平移 · Ctrl+F 翻面 · Alt+A 编队" + ("" if setup_open else " · Ctrl+U 供油")
	_hud.update_footer(when, flow, message, score, hint, not state.pending.is_empty() or state.outcome != "")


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
	var manifest: Dictionary = _game.scenario.manifest
	return str(manifest.get("title", manifest.get("name", "对局")))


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
	if not options.is_empty() and not bool(_game.state.get("options", {}).get("agreedOptions", []).is_empty()):
		_rule()
		_row("开局共识", Style32.TITLE)
		var labels: Dictionary = _option_labels
		for raw: Variant in _game.state.options.agreedOptions:
			var token := str(raw)
			var label := str(labels.get(token, token))
			if label == token:
				for option: Variant in options:
					if str(option).contains(token) or token.contains(str(option)):
						label = str(option)
						break
			_row("·  " + label)
	_add_action("进入初设" if _game.is_setup_open() else "开局", _finish_briefing, true)


func _finish_briefing() -> void:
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
	if _setup_actor != actor:
		_setup_actor = actor
		_setup_unit = ""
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
	var remaining := SetupPlacement.pending(_game, actor)
	if remaining > 0:
		_row("待部署 %d 项 · 单位和 SP 均须落位" % remaining, Style32.ALERT)
	var list := _setup_units(actor, _setup_tab)
	if not list.is_empty():
		var caption := "多选中" if _setup_multi else "批量选择"
		if _setup_multi or not _setup_extra.is_empty():
			caption += " · 已选 %d 枚" % _setup_ids().size()
		_hud.content.add_child(Style32.button(caption, _toggle_setup_multi, _setup_multi))
	if _setup_tab == "air":
		_setup_air_drawer(list)
		_add_action("完成初设", func(): _dispatch_and_render({"type": "advance"}), true)
		return
	var selected := SetupPlacement.piece(_game, _setup_unit)
	if selected.has("setupRule"):
		var unit := selected
		_rule()
		_kv(unit.name, unit.hex if unit.hex != "" else "待部署")
		_row(unit.setupRule.label)
		_map.reach = SetupPlacement.common_candidates(_game, _setup_ids())
		if _map.reach.is_empty():
			_row("所选算子无共同合法落点，请调整选择。", Style32.ALERT)
		if unit.setupRule.type == "any_hq":
			var targets := HFlowContainer.new()
			_hud.content.add_child(targets)
			for hex: String in _map.reach:
				targets.add_child(Style32.button(hex, _setup_move_selected.bind(hex)))
		if unit.get("combat", false) and unit.hex != "":
			_kv("状态", ("预备 " if unit.get("reserve", false) else "") + ("移动面" if unit.get("moveMode", false) else "战斗面"))
		var fixed_setup := bool(unit.get("setupFixed", false)) or bool(unit.get("fixedSetup", false))
		if fixed_setup:
			_kv("初设", "固定不可调整")
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		_hud.content.add_child(row)
		var cancel := Style32.button("取消选格", _setup_cancel)
		cancel.custom_minimum_size.y = 24
		cancel.add_theme_font_size_override("font_size", 11)
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cancel)
		if unit.hex != "" and unit.get("combat", false):
			var flip := Style32.button("翻面" if _setup_extra.is_empty() else "批量翻面", _flip_selected)
			flip.custom_minimum_size.y = 24
			flip.add_theme_font_size_override("font_size", 11)
			flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flip.disabled = fixed_setup
			row.add_child(flip)
			if _setup_extra.is_empty():
				var reserve := Style32.button("预备", _setup_command.bind({"type": "setup-reserve", "unitId": unit.id}))
				reserve.custom_minimum_size.y = 24
				reserve.add_theme_font_size_override("font_size", 11)
				reserve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				reserve.disabled = fixed_setup
				row.add_child(reserve)
		_rule()
	for placed: bool in [false, true]:
		var group := list.filter(func(u: Dictionary): return (u.hex != "") == placed)
		if group.is_empty():
			continue
		_kv("已部署 · 可调整" if placed else "待部署", str(group.size()))
		var grid := _grid()
		for unit: Dictionary in group:
			var tile: Control
			if unit.kind == "sp":
				tile = Style32.button("1 SP", _setup_select.bind(unit.id), _setup_ids().has(unit.id))
				grid.add_child(tile)
			else:
				tile = _ui.tile(grid, unit, _game.catalog.groundUnits.get(unit.definitionId, {}),
					_setup_ids().has(unit.id), _setup_select.bind(unit.id))
			tile.tooltip_text = "%s %s · %s" % [unit.name, unit.hex, unit.setupRule.label]
	if list.is_empty():
		_row("本栏没有可调初设。固定算子已按剧本落位。", Style32.MUTED)
	_hud.note.text = "本方待部署 %d 项" % remaining
	_add_action("完成初设", func(): _dispatch_and_render({"type": "advance"}), true)


func _setup_air_drawer(planes: Array) -> void:
	if planes.is_empty():
		_row("本栏没有飞机。", Style32.MUTED)
		return
	var groups := {"": []}
	for plane: Dictionary in planes:
		if not groups.has(plane.hex):
			groups[plane.hex] = []
		groups[plane.hex].append(plane)
	var boxed: Array = groups[""]
	_hud.note.text = "图外 %d · 共 %d 架" % [boxed.size(), planes.size()]
	var chips: Array = [{"id": "all", "label": "全部机场"}]
	if not boxed.is_empty():
		chips.append({"id": "box", "label": "图外机场  %d  ·  无上限" % boxed.size()})
	else:
		_setup_box_only = false
	_ui.chips(_hud.content, chips, _select_air_view, "box" if _setup_box_only else "all")
	var selected: Dictionary = _game.state.units.get(_setup_unit, {})
	if selected.get("kind") == "aircraft":
		_kv(selected.name, "%s  ·  %s" % ["图外" if selected.hex == "" else selected.hex,
			"激活" if selected.active else "非激活"])
		_add_action("取消选择", _setup_cancel)
		if _setup_ids().any(func(id: String): return _game.state.units[id].hex != ""):
			_add_action("移入图外机场", _setup_move_selected.bind(AirBasing.BOX))
		_row("点击下方机场或地图亮格部署，数字为激活数 / 上限。", Style32.MUTED)
		var targets := HFlowContainer.new()
		_hud.content.add_child(targets)
		for base: Dictionary in _game.state.airBases:
			var hex := str(base.get("hex", ""))
			if base.get("side") != _game.actor() or not _game.board.area.has(hex):
				continue
			var count := AirBasing.active_at(_game.state.units, hex)
			var incoming := 0
			var changes := false
			for id: String in _setup_ids():
				var plane: Dictionary = _game.state.units[id]
				if plane.hex != hex:
					changes = true
					incoming += 1 if plane.active else 0
			var valid := AirBasing.check(_game, _game.actor(), hex, incoming)
			var button := Style32.button("%s  %d/%d" % [hex, count, AirBasing.limit(base)],
				_setup_move_selected.bind(hex))
			button.disabled = not valid.ok or not changes
			if not valid.ok:
				button.tooltip_text = valid.errorMessage
			if not button.disabled:
				_map.reach[hex] = true
			targets.add_child(button)
	else:
		_row("选中飞机后可部署到本方机场，非激活飞机不占机位。", Style32.MUTED)
	for hex: String in groups:
		if groups[hex].is_empty():
			continue
		if _setup_box_only and hex != "":
			continue
		_rule()
		var label := "图外机场" if hex == "" else hex
		var active: int = groups[hex].filter(func(p: Dictionary): return p.active).size()
		var cap := "不限" if hex == "" else str(AirBasing.limit(_base_at(hex)))
		_kv(label, "激活 %d/%s  ·  非激活 %d" % [active, cap, groups[hex].size() - active])
		for group: Dictionary in SetupUI.group_aircraft(groups[hex]):
			_row("%s  %d" % [str(group.label), int(group.count)], Style32.DIM)
			var grid := _grid()
			for plane: Dictionary in group.units:
				var tile: Control = _ui.tile(grid, plane, _game.catalog.aircraft.get(plane.definitionId, {}),
					_setup_ids().has(plane.id), _setup_select.bind(plane.id))
				tile.tooltip_text = "%s · %s" % [plane.name, "激活" if plane.active else "非激活"]


func _select_air_view(view: String) -> void:
	_setup_box_only = view == "box"
	_render()


func _setup_cancel() -> void:
	_setup_unit = ""
	_notice = ""
	_render()


func _dispatch_and_render(action: Dictionary) -> void:
	var result := _dispatch(action)
	if result.ok:
		_highlight_formation = ""
		_setup_unit = ""
		_setup_multi = false
		_setup_box_only = false
		_setup_tab = "units"
		_selected_hex = ""
		_action = ""
		_notice = ""
		_target = ""
		_render()
	else:
		_notice = result.errorMessage
		_render()


func _set_setup_tab(key: String) -> void:
	_setup_tab = key
	_setup_box_only = false
	_action = ""
	_notice = ""
	_setup_unit = ""
	_render()


func _match_setup_unit(actor: String) -> void:
	if _setup_unit.is_empty():
		return
	var unit := SetupPlacement.piece(_game, _setup_unit)
	if unit.is_empty() or unit.side != actor:
		_setup_unit = ""


func _setup_units(actor: String, kind: String) -> Array:
	var list: Array = []
	if kind == "air":
		for plane: Dictionary in _game.state.units.values():
			if plane.side == actor and plane.kind == "aircraft":
				list.append(plane)
	else:
		for unit: Dictionary in SetupPlacement.items(_game, actor):
			if (kind == "units" and unit.kind == "ground") or (kind == "sp" and unit.kind in ["transport", "sp"]):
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
		_add_action("增援窗口", _open_reinforcement_window, true)


func _supply_ledger_view() -> void:
	if _supply_state.is_empty():
		_supply_sync(false)
	if _supply_state.is_empty():
		_supply_state = SupplyUI.create(_game.supply_phase_projection())
	var info: Dictionary = SupplyUI.ledger_summary(_supply_state)
	_heading(str(info.get("title", "补给账本")), str(info.get("rule", "12.6")))
	_row("只读账本 · 不改当前待办、不扣费、不掷骰", Style32.MUTED)
	for raw: Variant in (info.get("cacheLines", []) as Array):
		if raw is Dictionary:
			_kv(str((raw as Dictionary).get("label", "")), str((raw as Dictionary).get("value", "")))
	for raw: Variant in (info.get("dumpLines", []) as Array):
		if raw is Dictionary:
			_kv(str((raw as Dictionary).get("label", "")), str((raw as Dictionary).get("value", "")))
	_rule()
	for raw: Variant in (info.get("extraLines", []) as Array):
		if raw is Dictionary:
			_kv(str((raw as Dictionary).get("label", "")), str((raw as Dictionary).get("value", "")))
	if bool(info.get("canOpenPhase", false)):
		_add_action("返回补给阶段", _close_supply_ledger, true)
	else:
		_add_action("关闭", _close_supply_ledger)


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
	if side != _game.actor():
		_heading("盒 · 仅决策方")
		_row("仅可查看决策方的盒（4.9a / 1.4）", Style32.MUTED)
		return
	var labels := {"air": "图外机场", "dead": "死亡堆", "offmap": "地图外盒"}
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
	_box_units = units
	if kind == "air":
		var active := units.filter(func(plane: Dictionary): return plane.get("active", false)).size()
		_kv("图外机场 · 无上限", "激活 %d  ·  非激活 %d" % [active, units.size() - active])
		if side == _game.actor() and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
			_add_action("转场至图外机场", _transfer_to_box, true)
	if units.is_empty():
		_row("空盒", Style32.MUTED)
		return
	var refit_box: bool = kind == "air" and side == _game.actor() and not _game.is_setup_open() and _game.state.phase == Phase.AIRCRAFT_REFIT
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
	_march.clear()
	_inspect_id = id
	_unit_id = id
	_selected_hex = hex
	_target = ""
	_show("unit")


func _refit_sources(hex: String) -> Array:
	var rows: Array = []
	for raw: Variant in _game.refit_payment_sources(hex):
		if not raw is Dictionary:
			continue
		var source: Dictionary = (raw as Dictionary).duplicate(true)
		if not source.has("subject"):
			var item: Dictionary = _game.state.units.get(str(source.get("id", "")), {})
			source["subject"] = str(item.get("name", "")) if not item.is_empty() else "补给站"
		rows.append(source)
	return rows


func _refit_sync() -> void:
	if _refit_state.is_empty():
		_refit_ids = []
		_refit_source = ""
		return
	_refit_ids = PaymentUI.aircraft_ids(_refit_state)
	_refit_source = PaymentUI.selected_source(_refit_state)


func _open_refit(hex: String) -> void:
	_close_context()
	var reason: String = _game.refit_block_reason(hex)
	_refit_hex = hex
	_refit_source = ""
	_refit_ids = []
	if reason != "":
		_refit_state = {}
		_action = "air-refit"
		_notice = reason
		_render()
		return
	_refit_state = PaymentUI.create({
		"step": PaymentUI.STEP_SELECT,
		"base": hex,
		"aircraft": [],
		"capacity": _game.refit_capacity(hex),
		"sources": _refit_sources(hex),
		"cost": 1,
		"free": false,
		"commandType": "refit-base",
	})
	_refit_sync()
	_show("air-refit")


func _toggle_refit(id: String) -> void:
	if _refit_state.is_empty():
		return
	var candidates: Array = _game.refit_candidates(_refit_hex).map(
		func(unit: Dictionary) -> String: return str(unit.id))
	var result: Dictionary = PaymentUI.toggle_aircraft(_refit_state, id, candidates)
	_refit_sync()
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	_render()


func _choose_refit_source(id: String) -> void:
	if _refit_state.is_empty():
		return
	var result: Dictionary = PaymentUI.select_source(_refit_state, id)
	_refit_sync()
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	_render()


## 选机步骤确认：进入付款步骤，不改盘面、不扣费。
func _confirm_refit() -> void:
	if _refit_state.is_empty():
		return
	var result: Dictionary = PaymentUI.enter_pay(_refit_state)
	_refit_sync()
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	_render()


## 付款步骤返回选机：清来源选择、退出地图付款接管。
func _refit_back() -> void:
	if _refit_state.is_empty():
		return
	PaymentUI.back_to_select(_refit_state)
	_refit_sync()
	_notice = ""
	_render()


## 付款步骤确认：同一状态只放行一次；成功后刷新整备状态并关闭窗口。
func _confirm_refit_pay() -> void:
	if _refit_state.is_empty():
		return
	var confirmed: Dictionary = PaymentUI.confirm_command(_refit_state)
	if not bool(confirmed.get("ok", false)):
		_notice = str(confirmed.get("message", "当前无法确认整备"))
		_render()
		return
	var command: Dictionary = confirmed.get("command", {})
	var result: Dictionary = _dispatch(command)
	if not result.ok:
		PaymentUI.reopen(_refit_state)
		_notice = result.errorMessage
		_render()
		return
	_refit_state = {}
	_refit_hex = ""
	_refit_ids = []
	_refit_source = ""
	_action = ""
	_notice = "整备完成"
	_render()


func _refit_drawer() -> void:
	_heading("整备基地", "15.1")
	if _refit_state.is_empty():
		_row(_notice if _notice != "" else "当前无法整备", Style32.ALERT)
		_add_action("取消", _dismiss)
		return
	var summary: Dictionary = PaymentUI.summary(_refit_state)
	var step := str(summary.get("step", PaymentUI.STEP_SELECT))
	_hud.set_steps(["选机", "付款"], 1 if step == PaymentUI.STEP_PAY else 0)
	var base := _base_at(_refit_hex)
	_kv(_refit_hex, "等级 %d" % int(base.get("level", 1)))
	var candidates: Array = _game.refit_candidates(_refit_hex)
	_kv("待整备", "%d 架 / 容量 %d" % [candidates.size(), _game.refit_capacity(_refit_hex)])
	if step != PaymentUI.STEP_PAY:
		var grid := _grid()
		for unit: Dictionary in candidates:
			_tile(grid, unit, unit.id in _refit_ids, _toggle_refit.bind(unit.id))
		_kv("已选", "%d 架" % _refit_ids.size())
		if str(summary.get("blocked", "")) in ["no-source", "insufficient", "capacity"]:
			_row(str(summary.get("blockedMessage", "")), Style32.ALERT)
		_add_action("取消", _dismiss)
		var next := _add_action("确认整备", _confirm_refit, true)
		next.disabled = not bool(summary.get("canEnterPay", false))
		return
	var picked := _grid()
	for unit: Dictionary in candidates:
		if unit.id in _refit_ids:
			_tile(picked, unit, true)
	_kv("已选", "%d 架" % _refit_ids.size())
	_rule()
	if bool(summary.get("free", false)):
		_row("图外整备免费，无需支付", Style32.MUTED)
	else:
		var cost := int(summary.get("cost", 1))
		_kv("费用", "%dT" % cost)
		var rows: Array = summary.get("sources", [])
		if rows.is_empty():
			_row("没有可用的补给来源", Style32.ALERT)
		else:
			_row("点地图高亮补给站切换付款来源；同格多来源请在下方选定", Style32.MUTED)
			for raw: Variant in rows:
				var row: Dictionary = raw
				var button := Style32.button(str(row.get("label", row.get("id", ""))),
					_choose_refit_source.bind(str(row.get("id", ""))), bool(row.get("selected", false)))
				button.disabled = not bool(row.get("affordable", true))
				_hud.content.add_child(button)
			_kv("来源", "—" if _refit_source == "" else str(summary.get("selectedLabel", "")))
			if _refit_source != "":
				_kv("付后", "%dT" % int(summary.get("afterTokens", 0)))
	_add_action("返回选机", _refit_back)
	_add_action("取消", _dismiss)
	var pay_label := "确认整备" if bool(summary.get("free", false)) \
		else "确认支付 %dT" % int(summary.get("cost", 1))
	var pay := _add_action(pay_label, _confirm_refit_pay, true)
	pay.disabled = not bool(summary.get("canConfirm", false))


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
	if ids.is_empty():
		return
	var free_model: Dictionary = PaymentUI.create({
		"step": PaymentUI.STEP_PAY, "base": "", "aircraft": ids, "capacity": 0,
		"sources": [], "cost": 0, "free": true, "commandType": "refit-air-box",
	})
	var confirmed: Dictionary = PaymentUI.confirm_command(free_model)
	if not bool(confirmed.get("ok", false)):
		_notice = str(confirmed.get("message", "当前无法整备"))
		_render()
		return
	var result := _dispatch(confirmed.get("command", {}))
	if result.ok:
		_refit_ids = []
	_apply(result, "air-" + _game.actor())


func _start_barrage(id: String) -> void:
	_barrage_units = [id]
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_kind = "combat-units"
	_barrage_re = {}
	_barrage_shells = 0
	_air_target = ""
	_show("barrage")


## 通规 §10.0d：开火前宣布目标类别；batteries 逐炮给实射 RE，shells 为补给缓存枚数（专规 1.7/21.10）。
func _barrage_options(defer := false) -> Dictionary:
	var options := {"targetKind": _barrage_kind}
	var batteries: Array = []
	for raw_id: Variant in _barrage_units:
		var id := str(raw_id)
		if _barrage_re.has(id):
			batteries.append({"id": id, "firingRe": int(_barrage_re[id])})
	if not batteries.is_empty():
		options["batteries"] = batteries
	if _barrage_shells > 0:
		options["shells"] = _barrage_shells
	if defer and _barrage_kind == "combat-units":
		options["deferLosses"] = true
	return options


func _barrage_target_hexes() -> Array:
	var seen := {}
	var rows: Array = []
	var candidates: Array = []
	match _barrage_kind:
		"airbase":
			for base: Dictionary in _game.state.get("airBases", []):
				if str(base.get("side", "")) != _game.actor() and int(base.get("level", 0)) > 0:
					candidates.append(str(base.get("hex", "")))
		"port":
			for hex: String in _game.board.cells:
				var cell: Dictionary = _game.board.cells[hex]
				if cell.get("port", false) == true or str(cell.get("port", "")) != "":
					candidates.append(hex)
		"trainbusting":
			for hex: String in _game.board.cells:
				var cell: Dictionary = _game.board.cells[hex]
				if cell.get("rail", false) == true or cell.get("railroad", false) == true \
						or str(cell.get("rail", "")) != "" or _has_rail_edge(hex):
					candidates.append(hex)
		_:
			for unit: Dictionary in _game.state.units.values():
				if unit.get("side") == _game.actor() or unit.get("combat", false) != true:
					continue
				candidates.append(str(unit.get("hex", "")))
	for raw: Variant in candidates:
		var hex := str(raw)
		if hex == "" or seen.has(hex):
			continue
		seen[hex] = true
		if _game.artillery_barrage_preview(_barrage_units, hex, _barrage_options()).ok:
			rows.append(hex)
	return rows


func _has_rail_edge(hex: String) -> bool:
	for neighbor: String in _game.board.neighbors_of(hex):
		if _game.board.edge_of(hex, neighbor).get("rail") == true:
			return true
	return false


## 通规炮击窗口零件在 series_ui；这里只注入作品算子贴图与状态投影。
func _barrage_window() -> BarrageUI:
	return BarrageUI.new(_ui, Callable(self, "_barrage_tile"), {
		"toggle": Callable(self, "_toggle_barrage"),
		"kind": Callable(self, "_choose_barrage_kind"),
		"cancel": Callable(self, "_dismiss"),
		"re": Callable(self, "_choose_barrage_re"),
		"shells": Callable(self, "_choose_barrage_shells"),
		"source": Callable(self, "_choose_barrage_source"),
		"back": Callable(self, "_barrage_back"),
		"fire": Callable(self, "_barrage_fire"),
		"loss-pick": Callable(self, "_add_barrage_loss"),
		"loss-clear": Callable(self, "_clear_barrage_loss"),
		"loss-confirm": Callable(self, "_confirm_barrage_loss"),
	})


func _barrage_tile(parent: Control, piece: Dictionary, selected: bool, handler: Callable) -> void:
	_tile(parent, piece, selected, handler)


func _barrage_kind_ids() -> Array:
	var kinds: Array = ["combat-units"]
	if not _game.state.airBases.is_empty():
		kinds.append("airbase")
	for hex: String in _game.board.cells:
		if bool(_game.board.cells[hex].get("port", false)) \
				or _game.state.get("portDamage", {}).has(hex):
			kinds.append("port")
			break
	for hex: String in _game.board.cells:
		var has_rail := false
		for neighbor: String in _game.board.neighbors_of(hex):
			if _game.board.edge_of(hex, neighbor).get("rail") == true:
				has_rail = true
				break
		if has_rail:
			kinds.append("trainbusting")
			break
	return kinds


func _barrage_drawer() -> void:
	var model := {"stage": "select", "title": "炮兵炮击", "rule": "10.0",
		"batteries": _game.artillery_candidates(), "selected": _barrage_units,
		"kind": _barrage_kind, "kinds": _barrage_kind_ids(), "selectedCount": _barrage_units.size()}
	if not _barrage_preview.is_empty():
		model = _barrage_pay_model()
	_barrage_window().draw(model)


func _choose_barrage_kind(value: String) -> void:
	_barrage_kind = value
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_shells = 0
	_render()


func _is_independent_artillery(unit: Dictionary) -> bool:
	var stats: Dictionary = _game.unit_stats(unit)
	return unit.get("independentRe", false) == true or stats.get("independentRe", false) == true


func _barrage_max_re(unit: Dictionary) -> int:
	var stats: Dictionary = _game.unit_stats(unit)
	var printed := int(unit.get("printedRe", stats.get("printedRe", 1)))
	return maxi(1, mini(printed, int(unit.get("steps", 1))))


func _barrage_pay_model() -> Dictionary:
	var kind := _barrage_kind
	var batteries: Array = []
	for id: String in _barrage_units:
		if _game.state.units.has(id):
			batteries.append(_game.state.units[id])
	var columns: Array = _game.barrage_table("barrage-vs-facility" if _barrage_preview.get("facility", false) == true else "barrage").get("columns", [])
	var facility: bool = _barrage_preview.get("facility", false) == true
	var shifts: Array = []
	if not facility:
		var raw_shifts: Dictionary = _barrage_preview.get("shifts", {})
		for key: String in ["density", "terrain", "hedgehog", "spotter", "strategicTarget", "shortRange"]:
			var amount := float(raw_shifts.get(key, 0))
			if not is_zero_approx(amount):
				shifts.append({"label": _shift_label(key), "value": "%+d" % int(roundi(amount))})
	var re_choices: Array = []
	for unit: Dictionary in batteries:
		if not _is_independent_artillery(unit):
			continue
		var id := str(unit.id)
		var max_re := _barrage_max_re(unit)
		var entries: Array = []
		for re_value: int in range(1, max_re + 1):
			entries.append({"id": str(re_value), "label": str(re_value)})
		var chosen := int(_barrage_re.get(id, max_re))
		re_choices.append({"unitId": id, "entries": entries, "chosen": str(chosen)})
	var cost := int(_barrage_preview.get("cost", 0))
	var held := int(_game.state.get("supplyCaches", {}).get(_game.actor(), 0))
	var shell_choices := {"visible": false, "entries": [], "chosen": str(_barrage_shells)}
	if cost > 0 and held > 0:
		var max_shells := mini(held, (cost + 1) / 2)
		var shell_entries: Array = []
		for count: int in range(0, max_shells + 1):
			shell_entries.append({"id": str(count), "label": "缓存×%d" % count})
		shell_choices = {"visible": true, "entries": shell_entries, "chosen": str(_barrage_shells)}
	var sources: Array = []
	for entry: Dictionary in _barrage_preview.get("sources", []):
		sources.append({"id": str(entry.get("id", "")),
			"label": "%s · %dT" % [str(entry.get("hex", "")), int(entry.get("tokens", 0))]})
	var base: Dictionary = _barrage_preview.get("airbase", {})
	var remaining := _barrage_remaining_cost()
	var base_text := ""
	if not base.is_empty():
		base_text = "%s 级" % str(base.get("level", 1))
	var port_text := ""
	if kind == "port":
		port_text = str(int(_game.state.get("portDamage", {}).get(_barrage_target, 0)))
	return {"stage": "pay", "title": "炮兵炮击", "rule": "10.0", "batteries": batteries,
		"target": _barrage_target, "kind": kind, "kindLabel": BarrageUI.kind_label(kind),
		"strength": _number_text(float(_barrage_preview.get("strength", 0))), "columns": columns,
		"initialColumn": int(_barrage_preview.get("initialColumn", 0)),
		"column": int(_barrage_preview.get("column", 0)), "cost": "%dT" % cost,
		"facility": facility, "baseText": base_text, "portDamageText": port_text,
		"spotter": _barrage_preview.get("hasSpotter", false) == true, "shifts": shifts,
		"reChoices": re_choices, "shellChoices": shell_choices, "remaining": remaining,
		"sources": sources, "sourceChosen": _barrage_source,
		"canFire": not (remaining > 0 and _barrage_source == "")}


func _barrage_remaining_cost() -> int:
	var cost := int(_barrage_preview.get("cost", 0))
	return maxi(0, cost - _barrage_shells * 2)


func _choose_barrage_re(value: String, unit_id: String) -> void:
	_barrage_re[unit_id] = int(value)
	_rerun_barrage_preview()


func _choose_barrage_shells(value: String) -> void:
	_barrage_shells = int(value)
	_render()


func _rerun_barrage_preview() -> void:
	if _barrage_target == "":
		_render()
		return
	var preview: Dictionary = _game.artillery_barrage_preview(_barrage_units, _barrage_target, _barrage_options())
	if preview.ok:
		_barrage_preview = preview.value
		_notice = ""
	else:
		_notice = preview.errorMessage
	_render()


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
	_barrage_shells = 0
	_render()


func _barrage_fire() -> void:
	var source := _barrage_source
	if _barrage_remaining_cost() <= 0:
		source = ""
	var result: Dictionary = _dispatch(BarrageUI.fire_command(_barrage_units, _barrage_target, source, _barrage_options(true)))
	if not result.ok:
		_notice = result.errorMessage
		_render()
		return
	var report: Dictionary = result.value.get("report", {})
	var code := str(report.get("code", ""))
	if code == "":
		var damage := int(report.get("damage", 0))
		code = "设施 %d" % damage if damage > 0 else "设施"
	if bool(report.get("awaitingAllocation", false)):
		code = "等待分配 %d 步" % int(report.get("lossRequired", 0))
	_notice = "炮击 %s：%s" % [_barrage_target, code]
	_barrage_units = []
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_re = {}
	_barrage_shells = 0
	if _game.state.pending.is_empty():
		_dismiss()
	else:
		_action = ""
		_render()


func _toggle_barrage(id: String) -> void:
	if id in _barrage_units:
		_barrage_units.erase(id)
		_barrage_re.erase(id)
	else:
		_barrage_units.append(id)
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_shells = 0
	_render()


## 通规 §10.0a：目标方分配炮击步损；非目标方只看等待状态，不显示单位与提交按钮。
func _barrage_loss_drawer(pending: Dictionary) -> void:
	var side := str(pending.get("side", ""))
	var target := str(pending.get("target", ""))
	var available := 0
	var target_units: Array = []
	for unit: Dictionary in _game.units_at(target):
		if str(unit.get("side", "")) == side and unit.get("combat", false) == true:
			target_units.append(unit)
			available += maxi(0, int(unit.get("steps", 0)))
	var required := mini(int(pending.get("required", 0)), available)
	var waiting: bool = _game.actor() != side
	var loss := {"target": target, "required": required, "waiting": waiting,
		"waitingText": "等待目标方分配损失"}
	if not waiting:
		var key := "%s:%s:%d" % [target, side, required]
		if _barrage_alloc_key != key:
			_barrage_alloc_key = key
			_barrage_alloc = {}
		var used := 0
		for id: String in _barrage_alloc:
			used += int(_barrage_alloc[id])
		var units: Array = []
		var parts: Array = []
		for unit: Dictionary in target_units:
			units.append(unit)
			var amount := int(_barrage_alloc.get(unit.id, 0))
			if amount > 0:
				parts.append("%s −%d" % [str(unit.name), amount])
		loss["used"] = used
		loss["units"] = units
		loss["alloc"] = _barrage_alloc
		loss["summary"] = " · ".join(parts)
		loss["clearable"] = used > 0
		loss["canConfirm"] = used == required
		loss["side"] = side
	_barrage_window().draw({"stage": "loss", "title": "炮击损失", "rule": "10.0a", "loss": loss})


func _confirm_barrage_loss() -> void:
	var pending: Dictionary = _game.state.pending
	var side := str(pending.get("side", ""))
	var losses: Array = []
	for id: String in _barrage_alloc:
		if int(_barrage_alloc[id]) > 0:
			losses.append({"unitId": id, "steps": int(_barrage_alloc[id])})
	_barrage_alloc_key = ""
	_barrage_alloc = {}
	_submit(BarrageUI.loss_command(losses, side), "")


func _add_barrage_loss(id: String) -> void:
	var pending: Dictionary = _game.state.pending
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty():
		return
	var used := 0
	for key: String in _barrage_alloc:
		used += int(_barrage_alloc[key])
	var limit := 0
	for row: Dictionary in _game.units_at(str(pending.get("target", ""))):
		if str(row.get("side", "")) == str(pending.get("side", "")) and row.get("combat", false) == true:
			limit += maxi(0, int(row.get("steps", 0)))
	limit = mini(int(pending.get("required", 0)), limit)
	if used >= limit or int(_barrage_alloc.get(id, 0)) >= int(unit.get("steps", 0)):
		return
	_barrage_alloc[id] = int(_barrage_alloc.get(id, 0)) + 1
	_render()


func _clear_barrage_loss() -> void:
	_barrage_alloc = {}
	_render()


func _reset_air_ui() -> void:
	_air_planes = []
	_air_target = ""
	_air_kind = ""
	_air_cargo = []
	_air_interceptor = ""
	_air_defender = ""
	_air_stage = 0
	_airdrop_unit = ""
	_air_mode = "mission"
	_air_return_state = {}
	_air_return_sig = ""
	_air_interceptor_choice = ""
	_air_defender_choice = ""


func _air_flow_sig(flow: Dictionary) -> String:
	var returning: Array = []
	var raw_returning: Variant = flow.get("returning", [])
	if raw_returning is Array:
		for raw_id: Variant in (raw_returning as Array):
			returning.append(str(raw_id))
	return "%s|%s|%s|%s" % [str(flow.get("kind", "")), str(flow.get("target", "")),
		str(flow.get("side", "")), ",".join(PackedStringArray(returning))]


func _sync_air_return_state(flow: Dictionary) -> void:
	_air_return_state = AirUI.create_return(_game.air_return_options())
	AirUI.return_default_all(_air_return_state)
	_air_return_sig = _air_flow_sig(flow)


func _open_air_flow() -> void:
	if _game.air_mission_flow().is_empty():
		return
	_close_context()
	_hud.close_menu()
	_action = "air"
	_air_mode = "mission"
	_notice = ""
	_render()


func _open_air(hex: String, kind := "") -> void:
	if not _game.air_mission_flow().is_empty():
		_open_air_flow()
		return
	_close_context()
	_hud.close_menu()
	_air_planes = []
	_air_cargo = []
	_air_interceptor = ""
	_air_defender = ""
	_air_stage = 0
	_air_return_state = {}
	_air_return_sig = ""
	_air_interceptor_choice = ""
	_air_defender_choice = ""
	_notice = ""
	if _game.state.phase == Phase.AIRCRAFT_REFIT:
		_air_mode = "airdrop-plan"
		_air_kind = "air-drop"
		_air_target = hex
		_airdrop_unit = ""
		_show("air")
		return
	_air_mode = "mission"
	_air_target = hex
	var allowed: Array = _game.air_menu_kinds(hex)
	var picked := kind
	if picked != "" and not allowed.has(picked):
		_air_kind = ""
		_show("air")
		_notice = "该任务类型不属于当前环节或该目标不可用（14.2e）"
		_render()
		return
	if picked == "":
		picked = str(allowed[0]) if not allowed.is_empty() else ""
	_air_kind = picked
	_show("air")
	if picked == "":
		_notice = "当前环节该格没有可执行的空军任务（14.2e）"
		_render()


func _open_air_transfer(hex: String) -> void:
	if not _game.air_mission_flow().is_empty():
		_open_air_flow()
		return
	_close_context()
	_hud.close_menu()
	_air_mode = "transfer"
	_air_kind = "base-transfer"
	_air_target = hex
	_air_planes = []
	_air_cargo = []
	_air_interceptor = ""
	_air_defender = ""
	_air_stage = 0
	_air_return_state = {}
	_air_return_sig = ""
	_air_interceptor_choice = ""
	_air_defender_choice = ""
	_notice = ""
	_show("air")


func _transfer_to_box() -> void:
	if _action != "air" or _air_mode != "transfer":
		return
	_air_target = AirBasing.BOX
	_air_planes = []
	_notice = ""
	_render()


func _air_transfer_targets() -> Array:
	var rows: Array = []
	for raw_base: Variant in _game.state.airBases:
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if str(base.get("kind", "hex")) != "hex" or str(base.get("side", "")) != _game.actor():
			continue
		var hex := str(base.get("hex", ""))
		if hex != "" and _game.board.area.has(hex) and not rows.has(hex):
			rows.append(hex)
	return rows


func _air_flow_map_click(hex: String) -> void:
	var flow: Dictionary = _game.air_mission_flow()
	if flow.is_empty():
		return
	var step := str(flow.get("step", ""))
	if step == "returnToBase":
		if _air_return_state.is_empty() or _air_return_sig != _air_flow_sig(flow):
			_sync_air_return_state(flow)
		var picked: Dictionary = AirUI.return_click_hex(_air_return_state, hex)
		_notice = "" if bool(picked.get("changed", false)) else str(picked.get("message", ""))
		_render()
		return
	# 任务宣布后：空战/拦截/结算决策点只消费地图点击，绝不改写已宣布任务的目标或类型。
	_air_return_state = {}
	_air_return_sig = ""
	match step:
		"airCombat":
			_notice = "先结算空战并继续（14.3）"
		"interception":
			_notice = "先给出拦截应答（14.5）"
		"resolveMission":
			_notice = "先结算任务（14.2f-F）"
		_:
			_notice = ""
	_render()


func _air_selection_map_click(hex: String) -> void:
	if _air_mode == "transfer":
		if _air_transfer_targets().has(hex):
			_air_target = hex
			_notice = ""
		else:
			_notice = "转场目标须为本方空军基地（14.11）"
		_render()
		return
	if _air_mode != "mission":
		_air_target = hex
		_notice = ""
		_render()
		return
	if _air_kind == "":
		_notice = "当前环节没有可执行的空军任务（14.2e）"
		_render()
		return
	if _air_planes.is_empty():
		if _game.air_menu_kinds(hex).has(_air_kind) or _air_target_type_ok(hex, str(_game.actor())):
			_air_target = hex
			_notice = ""
		else:
			_notice = "该格不是当前任务的合法目标（14.2f-B）"
		_render()
		return
	var planned: Dictionary = _game.air_mission_plan(_air_kind, _air_planes, hex)
	if planned.ok:
		_air_target = hex
		_notice = ""
	else:
		_notice = str(planned.get("errorMessage", "该格不是合法目标（14.2f-B）"))
	_render()


func _active_planes() -> Array:
	var rows: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.kind == "aircraft" and unit.side == _game.actor() and unit.get("active", false) == true \
				and int(unit.get("steps", 0)) > 0:
			rows.append(unit)
	return rows


func _air_drawer() -> void:
	if not _game.air_mission_flow().is_empty():
		_air_flow_drawer()
		return
	if _game.state.phase == Phase.AIRCRAFT_REFIT or _air_mode == "airdrop-plan":
		_airdrop_refit_drawer()
		return
	if _air_mode == "transfer":
		_air_transfer_drawer()
		return
	_air_mission_select_drawer()


func _air_cargo_section() -> void:
	var cargo_choices := _air_cargo_choices()
	if cargo_choices.is_empty():
		return
	_kv("载货", "%d 件" % _air_cargo.size())
	_ui.chips(_hud.content, cargo_choices, func(id: String) -> void:
		var picked: Dictionary = {}
		for choice: Dictionary in cargo_choices:
			if str(choice.get("id", "")) == id:
				picked = (choice.get("cargo", {}) as Dictionary).duplicate(true)
				break
		if picked.is_empty():
			return
		var existing := -1
		for index in _air_cargo.size():
			var row: Dictionary = _air_cargo[index]
			if picked.has("tokens") and row.has("tokens"):
				existing = index
				break
			if picked.has("unitId") and str(row.get("unitId", "")) == str(picked.get("unitId", "")):
				existing = index
				break
		if existing >= 0:
			var same: bool = JSON.stringify(_air_cargo[existing]) == JSON.stringify(picked)
			_air_cargo.remove_at(existing)
			if not same:
				_air_cargo.append(picked)
		else:
			_air_cargo.append(picked)
		_render(), "")


func _air_plan_preview(kind: String, target: String) -> Dictionary:
	if _air_planes.is_empty() or target == "":
		return {"ok": false, "message": ""}
	var plan: Dictionary = _game.air_mission_plan(kind, _air_planes, target)
	if not plan.ok:
		return {"ok": false, "message": str(plan.get("errorMessage", "当前不可执行"))}
	var legs: Dictionary = plan.value.get("aircraft", {}) if plan.value.get("aircraft", {}) is Dictionary else {}
	var used := 0
	var maximum := 0
	for raw_id: Variant in legs:
		var leg: Dictionary = legs[raw_id] if legs[raw_id] is Dictionary else {}
		used = maxi(used, int(leg.get("distance", 0)))
		maximum = maxi(maximum, int(leg.get("maximum", 0)))
	var info := {"ok": true, "used": used, "maximum": maximum, "message": ""}
	if kind == "barrage":
		var strength := 0.0
		for id: String in _air_planes:
			var plane: Dictionary = _game.state.units.get(id, {})
			var definition: Dictionary = _game.catalog.aircraft.get(str(plane.get("definitionId", "")), {})
			strength += float(definition.get("barrageStrengthBack", 0) if plane.get("reduced", false) \
				else definition.get("barrageStrength", 0))
		info["strength"] = strength
	return info


func _air_mission_select_drawer() -> void:
	_heading("空军任务", "14.2f")
	if _air_kind == "":
		_row(_notice if _notice != "" else "当前环节没有可执行的空军任务（14.2e）", Style32.ALERT)
		_add_action("取消", _dismiss)
		return
	var segment: String = _game.air_segment()
	_hud.set_steps(AirUI.STEP_BAR_LABELS, 0)
	_kv("任务类型", AirUI.kind_label(_air_kind))
	_kv("环节", AirUI.segment_label(segment))
	_row("任务类型由右键确定；不同环节在战况菜单切换（14.2e / 10.0）", Style32.MUTED)
	var selection := {"kind": _air_kind, "target": _air_target, "planes": _air_planes.duplicate(),
		"locked": false}
	var summary: Dictionary = AirUI.selection_summary(selection, AirBasing.BOX)
	_kv("目标", str(summary.get("targetLabel", "未选")))
	_rule()
	var roster: Array = []
	for unit: Dictionary in _active_planes():
		roster.append({"id": str(unit.get("id", "")), "label": str(unit.get("name", "")),
			"hex": str(unit.get("hex", ""))})
	var rows: Array = AirUI.roster_rows(roster, _air_planes)
	var grid := _grid()
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		var unit: Dictionary = _game.state.units.get(str(row.get("id", "")), {})
		if unit.is_empty():
			continue
		var tile: Control = _ui.tile(grid, unit,
			_game.catalog.aircraft.get(str(unit.get("definitionId", "")), {}),
			bool(row.get("selected", false)), _toggle_air.bind(str(row.get("id", ""))))
		tile.tooltip_text = "%s · %s" % [str(row.get("label", "")),
			"图外机场" if str(unit.get("hex", "")) == "" else str(unit.get("hex", ""))]
	if rows.is_empty():
		_row("无激活飞机", Style32.MUTED)
	_rule()
	_kv("已选", "%d 架" % _air_planes.size())
	if _air_kind in ["transport", "air-drop"]:
		_air_cargo_section()
		if _air_kind == "air-drop" and _air_target != "":
			var combat_ids: Array = []
			for raw_item: Variant in _air_cargo:
				if raw_item is Dictionary and (raw_item as Dictionary).has("unitId"):
					combat_ids.append(str((raw_item as Dictionary).get("unitId", "")))
			if not combat_ids.is_empty():
				var all_ready := true
				for uid: String in combat_ids:
					if not _game.airdrop_ready(_air_target, uid):
						all_ready = false
						break
				_kv("空投计划", "已就绪" if all_ready else "未就绪（整备阶段登记）")
	var info: Dictionary = _air_plan_preview(_air_kind, _air_target)
	if not bool(info.get("ok", false)):
		if str(info.get("message", "")) != "":
			_row(str(info.get("message", "")), Style32.ALERT)
	elif _air_kind != "base-transfer":
		_kv("航程", "%d / %d" % [int(info.get("used", 0)), int(info.get("maximum", 0))])
		if info.has("strength"):
			_kv("强度", _number_text(float(info.get("strength", 0.0))))
	if _air_planes.is_empty():
		_row("先选参战飞机，再点地图高亮目标格（14.2f-B）", Style32.MUTED)
	if _notice != "":
		_row(_notice, Style32.ALERT)
	_add_action("进入轰炸环节（10.0）" if _game.air_segment() == "movement" else "返回移动环节",
		_air_segment_toggle)
	_add_action("取消", _dismiss)
	var fire := _add_action("发起任务", _confirm_air, true)
	fire.disabled = not bool(info.get("ok", false))


func _air_segment_toggle() -> void:
	_command("air-segment-toggle")


func _air_transfer_drawer() -> void:
	_heading("空军转场", "14.11")
	var target_text := "未选"
	if _air_target == AirBasing.BOX:
		target_text = "图外机场"
	elif _air_target != "":
		target_text = _air_target
	_kv("任务类型", AirUI.kind_label("base-transfer"))
	_kv("目标", target_text)
	var to_box := Style32.button("目标 · 本方图外机场（无上限）", _transfer_to_box,
		_air_target == AirBasing.BOX)
	_hud.content.add_child(to_box)
	_rule()
	var grid := _grid()
	for unit: Dictionary in _active_planes():
		var tile: Control = _ui.tile(grid, unit,
			_game.catalog.aircraft.get(str(unit.get("definitionId", "")), {}),
			unit.id in _air_planes, _toggle_air.bind(str(unit.id)))
		tile.tooltip_text = "%s · %s" % [unit.name, "图外机场" if unit.hex == "" else unit.hex]
		if _air_target == AirBasing.BOX and unit.hex == "" and unit.id not in _air_planes:
			(tile as Button).disabled = true
	_rule()
	_kv("已选", "%d 架" % _air_planes.size())
	var info: Dictionary = _air_plan_preview("base-transfer", _air_target)
	if not bool(info.get("ok", false)) and str(info.get("message", "")) != "":
		_row(str(info.get("message", "")), Style32.ALERT)
	elif bool(info.get("ok", false)):
		_kv("航程", "%d / %d" % [int(info.get("used", 0)), int(info.get("maximum", 0))])
	_row("超容量整组拒绝（14.2a）", Style32.MUTED)
	if _notice != "":
		_row(_notice, Style32.ALERT)
	_add_action("取消", _dismiss)
	var fire := _add_action("确认转场", _confirm_air, true)
	fire.disabled = not bool(info.get("ok", false))


func _air_flow_drawer() -> void:
	var flow: Dictionary = _game.air_mission_flow()
	if flow.is_empty():
		_reset_air_ui()
		_action = ""
		_render()
		return
	var view: Dictionary = AirUI.step_view(flow)
	_heading("空军任务 · %s" % str(view.get("kindLabel", "")), "14.2f")
	_hud.set_steps(view.get("labels", AirUI.STEP_BAR_LABELS), int(view.get("index", 0)))
	_kv("任务类型", str(view.get("kindLabel", "")))
	_kv("目标", str(view.get("target", "")))
	_kv("环节", AirUI.segment_label(_game.air_segment()))
	var flying: Array = flow.get("flying", []) if flow.get("flying", []) is Array else []
	_kv("在飞", "%d 架" % flying.size())
	if str(view.get("hint", "")) != "":
		_row(str(view.get("hint", "")), Style32.MUTED)
	for raw_line: Variant in AirUI.report_lines(flow):
		if raw_line is Dictionary and str((raw_line as Dictionary).get("text", "")) != "":
			_row(str((raw_line as Dictionary).get("text", "")), Style32.TEXT)
	var step := str(flow.get("step", ""))
	if step == "airCombat":
		_add_action("关闭", _dismiss)
		_add_action("结算空战并继续", _air_flow_continue, true)
		return
	if step == "interception":
		var intercept_view: Dictionary = AirUI.interception_view(flow)
		var candidates: Array = intercept_view.get("candidates", []) if intercept_view.get("candidates", []) is Array else []
		if candidates.is_empty():
			_row("无可用拦截机（14.5）", Style32.MUTED)
		else:
			var candidate_ids: Array = []
			var candidate_chips: Array = []
			for raw_row: Variant in candidates:
				var row: Dictionary = raw_row if raw_row is Dictionary else {}
				candidate_ids.append(str(row.get("id", "")))
				candidate_chips.append({"id": str(row.get("id", "")),
					"label": "%s · 空战 %d" % [str(row.get("name", "")), int(row.get("rating", 0))]})
			if _air_interceptor_choice == "" or not candidate_ids.has(_air_interceptor_choice):
				_air_interceptor_choice = str(candidate_ids[0])
			_row("对方可拦截机（选一架）", Style32.MUTED)
			_ui.chips(_hud.content, candidate_chips, func(id: String) -> void:
				_air_interceptor_choice = id
				_render(), _air_interceptor_choice)
			var defenders: Array = intercept_view.get("defenders", []) if intercept_view.get("defenders", []) is Array else []
			if not defenders.is_empty():
				var defender_ids: Array = []
				var defender_chips: Array = []
				var best_id := ""
				var best_rating := -1
				for raw_row: Variant in defenders:
					var row: Dictionary = raw_row if raw_row is Dictionary else {}
					defender_ids.append(str(row.get("id", "")))
					defender_chips.append({"id": str(row.get("id", "")),
						"label": "%s · 空战 %d" % [str(row.get("name", "")), int(row.get("rating", 0))]})
					if int(row.get("rating", 0)) > best_rating:
						best_rating = int(row.get("rating", 0))
						best_id = str(row.get("id", ""))
				if _air_defender_choice == "" or not defender_ids.has(_air_defender_choice):
					_air_defender_choice = best_id
				_row("被拦截机（任务机应战）", Style32.MUTED)
				_ui.chips(_hud.content, defender_chips, func(id: String) -> void:
					_air_defender_choice = id
					_render(), _air_defender_choice)
		if _notice != "":
			_row(_notice, Style32.ALERT)
		_add_action("关闭", _dismiss)
		_add_action("不拦截并继续", func() -> void: _air_flow_respond(false))
		var intercept_button := _add_action("拦截并继续", func() -> void: _air_flow_respond(true), true)
		intercept_button.disabled = candidates.is_empty()
		return
	if step == "resolveMission":
		if bool(flow.get("aborted", false)) or flying.is_empty():
			_row("任务中止：没有可执行任务的飞机（14.2f-E）", Style32.ALERT)
		if _notice != "":
			_row(_notice, Style32.ALERT)
		_add_action("关闭", _dismiss)
		_add_action("结算任务", _air_flow_settle, true)
		return
	if step == "returnToBase":
		if _air_return_state.is_empty() or _air_return_sig != _air_flow_sig(flow):
			_sync_air_return_state(flow)
		var return_rows: Array = AirUI.return_rows(_air_return_state)
		for raw_row: Variant in return_rows:
			var row: Dictionary = raw_row if raw_row is Dictionary else {}
			var marker := "▶ " if bool(row.get("current", false)) else "  "
			_row("%s%s → %s" % [marker, str(row.get("name", "")),
				str(row.get("choiceLabel", "未选"))],
				Style32.TITLE if bool(row.get("current", false)) else Style32.TEXT)
			if not bool(row.get("current", false)):
				var pick := Style32.button("选此机", _air_return_pick.bind(str(row.get("id", ""))), false)
				_hud.content.add_child(pick)
		var current_id := str(_air_return_state.get("current", ""))
		if current_id != "":
			var current_row: Dictionary = {}
			for raw_row: Variant in return_rows:
				if raw_row is Dictionary and str((raw_row as Dictionary).get("id", "")) == current_id:
					current_row = raw_row
					break
			if not current_row.is_empty():
				_rule()
				_kv("当前返航机", str(current_row.get("name", current_id)))
				var entries: Array = []
				for raw_base: Variant in (current_row.get("bases", []) if current_row.get("bases", []) is Array else []):
					if raw_base is Dictionary:
						var base: Dictionary = raw_base
						entries.append({"id": str(base.get("hex", "")),
							"label": "%s%s" % [str(base.get("hex", "")),
								"（出发基地）" if bool(base.get("departure", false)) else ""]})
				if bool(current_row.get("canBox", false)):
					entries.append({"id": "__box__", "label": "图外机场"})
				var chosen_id := "__box__" if bool(current_row.get("offMapBox", false)) 					else str(current_row.get("baseHex", ""))
				if not entries.is_empty():
					_row("点下方基地按钮或地图高亮基地改选返航点（14.1c）", Style32.MUTED)
					_ui.chips(_hud.content, entries, _air_return_choice.bind(current_id), chosen_id)
			var summary: Dictionary = AirUI.return_summary(_air_return_state)
			_kv("已选", "%d / %d 架" % [int(summary.get("chosenCount", 0)),
				int(summary.get("total", 0))])
		if _notice != "":
			_row(_notice, Style32.ALERT)
		_add_action("关闭", _dismiss)
		var confirm := _add_action("确认返航", _air_flow_return, true)
		confirm.disabled = not bool(AirUI.return_summary(_air_return_state).get("canConfirm", false))
		return
	_add_action("关闭", _dismiss)


func _toggle_air(id: String) -> void:
	var roster_ids: Array = []
	for unit: Dictionary in _active_planes():
		roster_ids.append(str(unit.get("id", "")))
	var model := {"planes": _air_planes.duplicate(), "locked": false,
		"maxAircraft": maxi(4, int(_game.air_mission_plane_limit(_air_kind)))}
	var result: Dictionary = AirUI.toggle_plane(model, id, roster_ids,
		int(_game.air_mission_plane_limit(_air_kind)))
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", ""))
	else:
		_air_planes = model.planes.duplicate()
		_notice = ""
	_render()


func _confirm_air() -> void:
	if not _game.air_mission_flow().is_empty():
		return
	if _air_mode == "transfer":
		var transfer_result := _dispatch({"type": "air-mission", "kind": "base-transfer",
			"planeIds": _air_planes.duplicate(), "target": _air_target})
		if transfer_result.ok:
			_reset_air_ui()
			_action = ""
			_notice = "空军转场完成"
		else:
			_notice = str(transfer_result.errorMessage)
		_render()
		return
	if _air_kind == "" or _air_target == "":
		_notice = "请先选择任务类型与目标格（14.2f-B）"
		_render()
		return
	var options: Dictionary = {}
	if _air_kind in ["transport", "air-drop"] and not _air_cargo.is_empty():
		options["cargo"] = _air_cargo.duplicate(true)
	var selection := {"kind": _air_kind, "target": _air_target,
		"planes": _air_planes.duplicate(), "locked": false}
	var announced: Dictionary = AirUI.announce_command(selection, options)
	if not bool(announced.get("ok", false)):
		_notice = str(announced.get("message", "当前无法发起任务"))
		_render()
		return
	var result := _dispatch(announced.get("command", {}))
	if not result.ok:
		_notice = str(result.errorMessage)
		_render()
		return
	_air_planes = []
	_air_cargo = []
	_air_return_state = {}
	_air_return_sig = ""
	_action = "air"
	_air_mode = "mission"
	var flow: Dictionary = _game.air_mission_flow()
	_air_target = str(flow.get("target", _air_target))
	_air_kind = str(flow.get("kind", _air_kind))
	_notice = "任务已宣布：%s → %s" % [AirUI.kind_label(_air_kind), _air_target]
	_render()


func _air_flow_continue() -> void:
	if _game.air_mission_flow().is_empty():
		return
	var result := _dispatch(AirUI.continue_command())
	if not result.ok:
		_notice = str(result.errorMessage)
	else:
		_notice = ""
		_air_return_state = {}
		_air_return_sig = ""
	_render()


func _air_flow_respond(declared: bool) -> void:
	var flow: Dictionary = _game.air_mission_flow()
	if flow.is_empty():
		return
	var interceptor := ""
	var defender := ""
	if declared:
		var view: Dictionary = AirUI.interception_view(flow)
		var candidates: Array = view.get("candidates", []) if view.get("candidates", []) is Array else []
		var defenders: Array = view.get("defenders", []) if view.get("defenders", []) is Array else []
		var candidate_ids: Array = []
		for raw_row: Variant in candidates:
			if raw_row is Dictionary:
				candidate_ids.append(str((raw_row as Dictionary).get("id", "")))
		interceptor = _air_interceptor_choice
		if interceptor == "" or not candidate_ids.has(interceptor):
			interceptor = str(candidate_ids[0]) if not candidate_ids.is_empty() else ""
		var defender_ids: Array = []
		var best_id := ""
		var best_rating := -1
		for raw_row: Variant in defenders:
			if raw_row is Dictionary:
				var row: Dictionary = raw_row
				defender_ids.append(str(row.get("id", "")))
				if int(row.get("rating", 0)) > best_rating:
					best_rating = int(row.get("rating", 0))
					best_id = str(row.get("id", ""))
		defender = _air_defender_choice
		if defender == "" or not defender_ids.has(defender):
			defender = best_id
	var result := _dispatch(AirUI.interception_command(declared, interceptor, defender))
	if not result.ok:
		_notice = str(result.errorMessage)
	else:
		_notice = ""
		_air_return_state = {}
		_air_return_sig = ""
		_air_interceptor_choice = ""
		_air_defender_choice = ""
	_render()


func _air_flow_settle() -> void:
	if _game.air_mission_flow().is_empty():
		return
	var result := _dispatch(AirUI.settle_command())
	if not result.ok:
		_notice = str(result.errorMessage)
		_render()
		return
	var flow: Dictionary = _game.air_mission_flow()
	if flow.is_empty():
		_reset_air_ui()
		_action = ""
		_notice = "空军任务已结束"
		_render()
		return
	_sync_air_return_state(flow)
	_notice = ""
	_render()


func _air_return_pick(id: String) -> void:
	if _air_return_state.is_empty():
		return
	var picked: Dictionary = AirUI.return_set_current(_air_return_state, id)
	_notice = "" if bool(picked.get("ok", false)) else str(picked.get("message", ""))
	_render()


func _air_return_choice(current_id: String, value: String) -> void:
	if _air_return_state.is_empty():
		return
	var picked: Dictionary
	if value == "__box__":
		picked = AirUI.return_choose_box(_air_return_state, current_id)
	else:
		picked = AirUI.return_choose_base(_air_return_state, value, current_id)
	_notice = "" if bool(picked.get("ok", false)) else str(picked.get("message", ""))
	_render()


func _air_flow_return() -> void:
	if _game.air_mission_flow().is_empty():
		return
	if _air_return_state.is_empty():
		_sync_air_return_state(_game.air_mission_flow())
	var planned: Dictionary = AirUI.return_command(_air_return_state)
	if not bool(planned.get("ok", false)):
		_notice = str(planned.get("message", "请先选择全部返航落点"))
		_render()
		return
	var result := _dispatch(planned.get("command", {}))
	if not result.ok:
		_notice = str(result.errorMessage)
		_render()
		return
	_reset_air_ui()
	_action = ""
	_notice = "返航完成（14.1c）"
	_render()


func _airdrop_refit_drawer() -> void:
	_heading("空投计划", _air_target)
	var side: String = _game.actor()
	var turn := int(_game.state.get("turn", 1))
	var units := _airdrop_units()
	var entries: Array = []
	var names := {}
	for unit: Dictionary in units:
		var uid := str(unit.get("id", ""))
		names[uid] = str(ActionUI.short_name(unit, 6))
		entries.append({"id": uid, "label": "%s · %s" % [names[uid], str(unit.get("hex", ""))]})
	if units.is_empty():
		_row("无地面战斗单位", Style32.MUTED)
	else:
		_ui.chips(_hud.content, entries, func(id: String) -> void:
			_airdrop_unit = id
			_render(), _airdrop_unit)
	if not _airdrop_unit.is_empty() and not names.has(_airdrop_unit):
		_airdrop_unit = ""
	_kv("目标", _air_target)
	if _airdrop_unit != "":
		_kv("单位", str(names.get(_airdrop_unit, _airdrop_unit)))
		_kv("状态", "已就绪" if _game.airdrop_ready(_air_target, _airdrop_unit) else "未登记/未就绪")
	var plans := _side_airdrop_plans(side)
	if plans.is_empty():
		_kv("计划", "无")
	else:
		for row: Dictionary in plans:
			var uid := str(row.get("unitId", ""))
			_kv(str(names.get(uid, uid)), "→ %s · 第%d回合" % [str(row.get("target", "")), int(row.get("readyTurn", 0))])
	_add_action("取消", _dismiss)
	var plan_button := _add_action("登记空投计划（+2 回合）", _plan_airdrop, true)
	plan_button.disabled = _airdrop_unit == "" or _air_target == ""
	if not plans.is_empty():
		var delay_button := _add_action("推迟该单位", _delay_airdrop.bind(_airdrop_unit))
		delay_button.disabled = _airdrop_unit == ""
		var cancel_button := _add_action("取消该单位", _cancel_airdrop.bind(_airdrop_unit))
		cancel_button.disabled = _airdrop_unit == ""
		_add_action("推迟全部", _delay_airdrop.bind(""))
		_add_action("取消全部", _cancel_airdrop.bind(""))


func _airdrop_units() -> Array:
	var rows: Array = []
	for unit: Dictionary in _game.state.units.values():
		if unit.get("side") == _game.actor() and unit.get("kind") == "ground" \
				and bool(unit.get("combat", true)) and str(unit.get("hex", "")) != "":
			rows.append(unit)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("hex", "")) < str(b.get("hex", "")))
	return rows


func _side_airdrop_plans(side: String) -> Array:
	var raw: Variant = _game.state.get("airDropPlans", {})
	if not (raw is Dictionary):
		return []
	var rows: Variant = (raw as Dictionary).get(side, [])
	return rows if rows is Array else []


func _plan_airdrop() -> void:
	var unit_id := _airdrop_unit
	if unit_id == "":
		for raw_item: Variant in _air_cargo:
			if raw_item is Dictionary and (raw_item as Dictionary).has("unitId"):
				unit_id = str((raw_item as Dictionary).get("unitId", ""))
				break
	var result := _dispatch({"type": "airdrop-plan", "hex": _air_target, "unitId": unit_id})
	_notice = "空投计划已登记" if result.ok else str(result.errorMessage)
	_render()


func _cancel_airdrop(unit_id: String) -> void:
	var result := _dispatch({"type": "airdrop-cancel", "unitId": unit_id})
	_notice = "空投计划已取消" if result.ok else str(result.errorMessage)
	_render()


func _delay_airdrop(unit_id: String) -> void:
	var result := _dispatch({"type": "airdrop-delay", "unitId": unit_id})
	_notice = "空投计划已推迟" if result.ok else str(result.errorMessage)
	_render()


func _air_cargo_choices() -> Array:
	var origins: Array = []
	var capacity := 0.0
	for plane_id: String in _air_planes:
		var plane: Dictionary = _game.state.units.get(plane_id, {})
		var hex := str(plane.get("hex", ""))
		if hex != "" and not origins.has(hex):
			origins.append(hex)
		var definition: Dictionary = _game.catalog.aircraft.get(str(plane.get("definitionId", "")), {})
		capacity += maxf(0.0, float(definition.get("transportCapacity", 0)))
	var used := 0.0
	for item: Variant in _air_cargo:
		if not (item is Dictionary):
			continue
		var row: Dictionary = item
		if row.has("tokens"):
			used += maxf(0.0, float(int(row.get("tokens", 0))))
		else:
			var loaded: Dictionary = _game.state.units.get(str(row.get("unitId", "")), {})
			used += maxf(1.0, float(loaded.get("printedRe", 1.0)))
	var remaining := maxf(0.0, capacity - used)
	var entries: Array = []
	var side: String = _game.actor()
	for hex: String in origins:
		for unit: Dictionary in _game.units_at(hex):
			if unit.get("side") != side or unit.get("kind") != "ground" or not bool(unit.get("combat", true)):
				continue
			if maxf(1.0, float(unit.get("printedRe", 1.0))) > remaining + 0.001:
				continue
			var id := str(unit.get("id", ""))
			entries.append({"id": "unit:" + id, "label": ActionUI.short_name(unit, 6),
				"cargo": {"unitId": id}})
	var available_tokens := 0
	for hex: String in origins:
		for dump: Dictionary in _game._dumps_at(hex, side):
			available_tokens += maxi(0, int(dump.get("tokens", 0)))
	var max_tokens := mini(int(floor(remaining + 0.001)), available_tokens)
	for tokens in range(1, max_tokens + 1):
		entries.append({"id": "tokens:%d" % tokens, "label": "SP %d" % tokens,
			"cargo": {"tokens": tokens}})
	return entries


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


func _air_label(kind: String) -> String:
	return AirUI.kind_label(kind)


func _roll_variable_repl() -> void:
	var result := _dispatch({"type": "variable-repl"})
	if not result.ok:
		_notice = result.errorMessage
	_render()


func _reinf_step_for_action(action: String) -> String:
	match action:
		"arrival":
			return "arrival"
		"repl", "variable-supply", "special", "special-place":
			return "roll"
		"slow":
			return "slow"
		"rebuild", "rebuild-place":
			return "rebuild"
	return ""


func _reinf_default_action(step_id: String) -> String:
	match step_id:
		"arrival":
			return "arrival"
		"roll":
			return "repl"
		"slow":
			return "slow"
		"rebuild":
			return "rebuild"
	return ""


func _reinforcement_slow_visible() -> bool:
	if _game == null or _game.state.phase != Phase.REINFORCEMENT or _game.actor() != "soviet":
		return false
	var status: Dictionary = _game.mobilization_status("soviet")
	for army: String in status:
		if int((status[army] as Dictionary).get("required", 0)) > 0:
			return true
	return false


func _reinforcement_projection() -> Array:
	return [
		{"id": "arrival", "label": "到达投放", "visible": true},
		{"id": "roll", "label": "掷骰与落位", "visible": true},
		{"id": "slow", "label": "慢动员", "visible": _reinforcement_slow_visible()},
		{"id": "rebuild", "label": "重建", "visible": true},
	]


func _reinf_screen_model() -> Dictionary:
	if _game == null or _game.state.phase != Phase.REINFORCEMENT:
		_reinf_screen = {}
		return {}
	var projection := _reinforcement_projection()
	if _reinf_screen.is_empty():
		_reinf_screen = ReinfUI.screen_create(projection)
	else:
		ReinfUI.screen_refresh(_reinf_screen, projection)
	return _reinf_screen


func _reinforcement_enter_current() -> void:
	var model := _reinf_screen_model()
	_reinf_enter_step(ReinfUI.screen_current(model))


func _reinf_enter_step(step_id: String) -> void:
	var action := _reinf_default_action(step_id)
	if action == "":
		return
	_action = action
	if step_id != "arrival":
		if not _arrival_ui.is_empty():
			ReinfUI.arrival_clear(_arrival_ui)
		_arrival_index = -1
		_arrival_record = ""
		_arrival_pick = false
	if step_id != "roll":
		_special_return = ""
	if step_id != "rebuild":
		_rebuild_key = ""
		_rebuild_type = ""
		_rebuild_ui = {}


func _reinforcement_step_label(step_id: String) -> String:
	match step_id:
		"arrival":
			return "到达投放"
		"roll":
			return "掷骰与落位"
		"slow":
			return "慢动员"
		"rebuild":
			return "重建"
	return step_id


func _reinforcement_header(step_id: String, title: String, rule_text: String) -> void:
	var model := _reinf_screen_model()
	var ids := ReinfUI.screen_step_ids(model)
	var position := ids.find(step_id) + 1
	if position <= 0:
		position = 1
	var labels: Array = []
	for raw_id: Variant in ids:
		var label := _reinforcement_step_label(str(raw_id))
		labels.append(("▶ " + label) if str(raw_id) == step_id else label)
	_heading(title, "%s  ·  %d/%d" % [rule_text, position, maxi(1, ids.size())])
	if not labels.is_empty():
		_row("  /  ".join(PackedStringArray(labels)), Style32.DIM)


func _reinforcement_next_screen(facts: Dictionary = {}) -> void:
	var model := _reinf_screen_model()
	if model.is_empty():
		return
	var result: Dictionary = ReinfUI.screen_next(model, facts)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "当前环节尚未完成"))
		_render()
		return
	if not bool(result.get("changed", false)):
		_notice = "已在最后一屏"
		_render()
		return
	_notice = ""
	_reinf_enter_step(ReinfUI.screen_current(model))
	_render()


func _reinforcement_prev_screen() -> void:
	var model := _reinf_screen_model()
	if model.is_empty():
		return
	var result: Dictionary = ReinfUI.screen_back(model)
	if not bool(result.get("changed", false)):
		return
	_notice = ""
	_reinf_enter_step(ReinfUI.screen_current(model))
	_render()


func _open_reinforcement_window() -> void:
	var model := _reinf_screen_model()
	var step := ReinfUI.screen_current(model)
	if step == "":
		step = "arrival"
	_reinf_enter_step(step)
	_render()


# ── 增援到达模型接入 ──

func _arrival_plan_projection(plan: Dictionary) -> Dictionary:
	var demands: Array = []
	var raw_demands: Array = plan.get("demands", []) if plan.get("demands", []) is Array else []
	for position in range(raw_demands.size()):
		var raw: Variant = raw_demands[position]
		var demand: Dictionary = raw if raw is Dictionary else {}
		var index := int(demand.get("index", position))
		var kind := str(demand.get("kind", ""))
		var record_id := str(demand.get("recordId", ""))
		var record: Variant = demand.get("record", {})
		var has_record: bool = record is Dictionary and not (record as Dictionary).is_empty()
		var named: Array = demand.get("namedCopies", []) if demand.get("namedCopies", []) is Array else []
		var needs := false
		if kind == "aircraft":
			needs = record_id == ""
		elif kind in ["unit", "hq", "transportPoint"]:
			needs = record_id == "" and not has_record and named.is_empty()
		demands.append({"index": index,
			"label": str(demand.get("raw", demand.get("name", str(index)))),
			"kind": kind, "placed": bool(demand.get("placed", false)),
			"candidates": demand.get("candidates", []) if demand.get("candidates", []) is Array else [],
			"airBox": bool(demand.get("airBox", false)),
			"recordId": record_id, "needsRecord": needs})
	var removals: Array = []
	var raw_removals: Array = plan.get("removals", []) if plan.get("removals", []) is Array else []
	for position in range(raw_removals.size()):
		var raw: Variant = raw_removals[position]
		var removal: Dictionary = raw if raw is Dictionary else {}
		removals.append({"index": int(removal.get("index", position)),
			"label": str(removal.get("raw", removal.get("kind", str(position)))),
			"done": bool(removal.get("done", false))})
	var notes: Array = []
	for item: Variant in (plan.get("notes", []) if plan.get("notes", []) is Array else []):
		notes.append(str(item))
	return {"demands": demands, "removals": removals, "notes": notes}


func _arrival_model() -> Dictionary:
	var plan: Dictionary = _game.arrival_plan(_game.actor())
	var projected := _arrival_plan_projection(plan)
	if _arrival_ui.is_empty():
		_arrival_ui = ReinfUI.arrival_create(projected)
	else:
		ReinfUI.arrival_sync(_arrival_ui, projected)
	_arrival_sync_legacy(_arrival_ui)
	return _arrival_ui


func _arrival_sync_legacy(model: Dictionary) -> void:
	var selected := int(model.get("selected", -1))
	_arrival_index = selected if selected >= 0 else -1
	_arrival_pick = bool(model.get("library_open", false)) if selected >= 0 else false
	_arrival_record = str(model.get("selected_record", "")) if selected >= 0 else ""


func _arrival_runtime_demand(plan: Dictionary, index: int) -> Dictionary:
	var raw_demands: Array = plan.get("demands", []) if plan.get("demands", []) is Array else []
	for raw: Variant in raw_demands:
		var demand: Dictionary = raw if raw is Dictionary else {}
		if int(demand.get("index", -1)) == index:
			return demand
	return {}


func _arrival_map_click(hex: String) -> void:
	var model := _arrival_model()
	var result: Dictionary = ReinfUI.arrival_click_hex(model, hex)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "无法投放"))
		_render()
		return
	var placement: Dictionary = result.placement
	var dispatched := _dispatch({"type": "arrival-place", "index": int(placement.index),
		"hex": str(placement.hex), "recordId": str(placement.recordId),
		"airBox": bool(placement.airBox)})
	if dispatched.ok:
		_notice = "增援到达 %s" % hex
	else:
		_notice = str(dispatched.errorMessage)
	_arrival_sync_legacy(_arrival_model())
	_render()


func _clear_arrival_selection() -> void:
	if not _arrival_ui.is_empty():
		ReinfUI.arrival_clear(_arrival_ui)
	_arrival_index = -1
	_arrival_record = ""
	_arrival_pick = false
	_notice = ""
	_render()


func _finish_arrival_screen() -> void:
	var model := _arrival_model()
	var result: Dictionary = ReinfUI.arrival_finish(model)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "到达尚未完成"))
		_render()
		return
	if not _game.breakout_return_pending().is_empty() and not _game.breakout_return_candidates().is_empty():
		_notice = "先放置 12.8e 突围返场单位"
		_render()
		return
	_notice = ""
	_reinforcement_next_screen({})


# ── 掷骰与落位同窗模型接入 ──

func _roll_data() -> Dictionary:
	var side: String = _game.actor()
	var record: Dictionary = _game.variable_reinforcement_record(side)
	var rolled := not record.is_empty()
	var rows: Array = []
	var events: Array = []
	if rolled:
		var repl: Dictionary = record.get("replacements", {}) if record.get("replacements", {}) is Dictionary else {}
		rows.append({"label": "1.6b 补给表", "value": "%d SP" % int(record.get("sp", 0))})
		rows.append({"label": "1.6b 补员表", "value": "Ftr %d / Tac %d / Pax %d / Eq %d" % [
			int(repl.get("ftr", 0)), int(repl.get("tac", 0)), int(repl.get("pax", 0)), int(repl.get("eq", 0))]})
		var exit: Variant = record.get("variableExit")
		if exit is Dictionary and not (exit as Dictionary).is_empty():
			var exit_row: Dictionary = exit
			var exit_text := ("移除 %s" % str(exit_row.get("formation", ""))) if bool(exit_row.get("resolved", false)) else "下回合再掷"
			rows.append({"label": "3.3c 可变撤离", "value": exit_text})
		var event: Variant = record.get("randomEvent")
		if event is Dictionary and not (event as Dictionary).is_empty():
			var event_row: Dictionary = event
			if str(event_row.get("kind", "")) == "supply_train":
				events.append({"label": "3.6 随机事件", "value": "Supply Train +%d SP（不用铁路容量）" % int(event_row.get("sp", 2))})
			else:
				events.append({"label": "3.6 随机事件", "value": "%s 全部转非激活" % str(event_row.get("aircraft", ""))})
		else:
			events.append({"label": "3.6 随机事件", "value": "本日无随机事件"})
	else:
		rows.append({"label": "1.6b 可变增援", "value": "未掷骰"})
		events.append({"label": "3.6 随机事件", "value": "未掷骰"})
	var single := bool(_game.scenario.scenario.get("singlePlayerTurn", false))
	var pending: Array = []
	var sp_pending := int((_game.state.get("replSupplyPending", {}) as Dictionary).get(side, 0))
	if sp_pending > 0:
		pending.append({"id": "sp", "label": "待放 SP", "remaining": sp_pending})
	var special: Dictionary = _game.special_replacement_status(side)
	var returns: Array = special.get("returns", []) if special.get("returns", []) is Array else []
	if not returns.is_empty():
		pending.append({"id": "special-return", "label": "特殊补员返场", "remaining": returns.size()})
	var blockers: Array = []
	if not single:
		var choice: Variant = special.get("choice", {})
		if choice is Dictionary and not (choice as Dictionary).is_empty():
			blockers.append("1.6c：先选定特殊补员第二项")
		elif not bool(special.get("stopped", false)) and not bool(special.get("done", false)):
			blockers.append("1.6c：先掷特殊补员表")
	return {"rolled": rolled, "required": not single, "rows": rows, "eventRows": events,
		"pending": pending, "blockers": blockers}


func _roll_screen_model() -> Dictionary:
	var data := _roll_data()
	if _roll_ui.is_empty():
		_roll_ui = ReinfUI.roll_create(data)
	else:
		ReinfUI.roll_sync(_roll_ui, data)
	return _roll_ui


func _roll_check_label() -> String:
	var side: String = _game.actor()
	if bool(_game.scenario.scenario.get("singlePlayerTurn", false)):
		return ""
	if _game.variable_reinforcement_record(side).is_empty():
		return "掷骰检定"
	if bool(_game.special_replacement_status(side).get("due", false)):
		return "掷特殊补员"
	return ""


func _roll_reinforcement_check() -> void:
	var side: String = _game.actor()
	if bool(_game.scenario.scenario.get("singlePlayerTurn", false)):
		_render()
		return
	var did := false
	if _game.variable_reinforcement_record(side).is_empty():
		var first := _dispatch({"type": "variable-repl"})
		if not first.ok:
			_notice = str(first.errorMessage)
			_render()
			return
		did = true
	if bool(_game.special_replacement_status(side).get("due", false)):
		var second := _dispatch({"type": "special-repl"})
		if not second.ok:
			_notice = str(second.errorMessage)
			_render()
			return
		did = true
	_notice = "" if did else "本回合增援检定已完成"
	_render()


func _finish_roll_screen() -> void:
	var model := _roll_screen_model()
	var result: Dictionary = ReinfUI.roll_finish(model)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "先完成掷骰与落位"))
		_render()
		return
	_notice = ""
	_reinforcement_next_screen({})


# ── 慢动员分组配额模型接入 ──

func _slow_raw_groups() -> Array:
	var groups: Array = []
	if _game.actor() != "soviet":
		return groups
	var status: Dictionary = _game.mobilization_status("soviet")
	for army: String in ["30th", "28th", "24th"]:
		if not status.has(army):
			continue
		var group: Dictionary = status[army]
		var required := int(group.get("required", 0))
		if required <= 0:
			continue
		var candidates: Array = []
		for raw_id: Variant in group.get("lockedIds", []):
			var unit_id := str(raw_id)
			var unit: Dictionary = _game.state.units.get(unit_id, {})
			if unit.is_empty():
				continue
			candidates.append({"id": unit_id, "label": str(unit.get("name", unit_id))})
		groups.append({"id": army, "label": "%s 集团军" % army,
			"quota": int(group.get("quota", 0)), "required": required, "candidates": candidates})
	return groups


func _slow_screen_model() -> Dictionary:
	var raw := _slow_raw_groups()
	if _slow_ui.is_empty():
		_slow_ui = ReinfUI.groups_create(raw)
	else:
		ReinfUI.groups_sync(_slow_ui, raw)
	return _slow_ui


# ── 重建模型接入（选择/报价/落位/取消）──

func _rebuild_raw_candidates() -> Array:
	var side: String = _game.actor()
	var definitions: Array = _game.rebuild_table_rows(side)
	var out: Array = []
	for raw: Variant in _game.rebuild_candidates(side):
		var cand: Dictionary = raw if raw is Dictionary else {}
		var key := str(cand.get("key", ""))
		var types: Array = []
		if str(cand.get("suggestedType", "")) == "":
			for row: Dictionary in definitions:
				if str(row.get("rebuild", {}).get("kind", "")) == "normal":
					types.append(str(row.get("unitType", "")))
		out.append({"key": key, "label": str(cand.get("name", key)),
			"suggestedType": str(cand.get("suggestedType", "")), "types": types,
			"aircraft": bool(cand.get("aircraft", false)),
			"hexes": _game.rebuild_hexes(key),
			"boxHex": AirBasing.BOX if bool(cand.get("aircraft", false)) else ""})
	return out


func _rebuild_model() -> Dictionary:
	var raw := _rebuild_raw_candidates()
	if _rebuild_ui.is_empty():
		_rebuild_ui = ReinfUI.rebuild_create(raw)
	else:
		ReinfUI.rebuild_sync(_rebuild_ui, raw)
	return _rebuild_ui


func _rebuild_sync_from_fields() -> Dictionary:
	var model := _rebuild_model()
	if _rebuild_key == "":
		if str(model.get("selected", "")) != "":
			ReinfUI.rebuild_after_commit(model)
		return model
	if str(model.get("selected", "")) != _rebuild_key:
		var selected: Dictionary = ReinfUI.rebuild_select(model, _rebuild_key)
		if not bool(selected.get("ok", false)):
			return model
	if str(model.get("rebuild_type", "")) != _rebuild_type and _rebuild_type != "":
		ReinfUI.rebuild_set_type(model, _rebuild_type)
	if str(model.get("mode", "combat")) != _rebuild_mode:
		ReinfUI.rebuild_set_mode(model, _rebuild_mode)
	var quote_data := {"ok": false, "errorCode": "rebuild-quote", "message": "尚未核算重建费用"}
	if str(model.get("selected", "")) != "":
		var planned: Dictionary = _game.rebuild_quote(str(model.selected), 0,
			str(model.get("rebuild_type", "")), str(model.get("mode", "combat")))
		if bool(planned.get("ok", false)) and planned.value is Dictionary:
			var value: Dictionary = planned.value
			quote_data = {"ok": true, "cost": value.get("cost", {}), "costText": str(value.get("costText", ""))}
		else:
			quote_data = {"ok": false, "errorCode": str(planned.get("errorCode", "13.5")),
				"message": str(planned.get("errorMessage", "补员不足"))}
	ReinfUI.rebuild_set_quote(model, quote_data)
	return model


func _rebuild_refresh_quote() -> void:
	_rebuild_sync_from_fields()


func _cancel_rebuild() -> void:
	var model := _rebuild_model()
	ReinfUI.rebuild_cancel(model)
	_rebuild_key = ""
	_rebuild_type = ""
	_rebuild_mode = "combat"
	_action = "rebuild"
	_notice = "已取消重建（未付款）"
	_render()


func _panzer_drawer() -> void:
	_heading("装甲义务", "3.4a")
	var obligations: Array = _game.panzer_dg_obligations()
	if obligations.is_empty():
		_row("无未完成义务", Style32.MUTED)
	else:
		for obligation: Dictionary in obligations:
			var group := str(obligation.get("group", ""))
			_kv("Guderian" if group == "guderian" else "Hoth", str(obligation.get("reason", "")))
			for raw_id: Variant in obligation.get("unitIds", []):
				var unit: Dictionary = _game.state.units.get(str(raw_id), {})
				if unit.is_empty():
					continue
				_add_action("%s 投 DG" % _short_name(unit), _play_command.bind({"type": "panzer-dg", "unitId": str(raw_id)}))
	_add_action("本阶段", _show.bind(""), false)


func _roll_screen_drawer() -> void:
	var side: String = _game.actor()
	var model := _roll_screen_model()
	var stats: Dictionary = ReinfUI.roll_stats(model)
	_reinforcement_header("roll", "增援与编制", "1.6b / 3.6")
	_kv("执行方", _side(side))
	for raw_row: Variant in ReinfUI.roll_rows(model):
		var row: Dictionary = raw_row
		_kv(str(row.get("label", "")), str(row.get("value", "")))
	for raw_row: Variant in ReinfUI.roll_event_rows(model):
		var row: Dictionary = raw_row
		_kv(str(row.get("label", "")), str(row.get("value", "")))
	var holdings: Dictionary = _game.state.get("replHoldings", {}).get(side, {})
	_kv("Ftr / Tac", "%d / %d" % [int(holdings.get("ftr", 0)), int(holdings.get("tac", 0))])
	_kv("Pax / Eq", "%d / %d" % [int(holdings.get("pax", 0)), int(holdings.get("eq", 0))])
	var sp_pending := int((_game.state.get("replSupplyPending", {}) as Dictionary).get(side, 0))
	if sp_pending > 0:
		_kv("待放 SP", str(sp_pending))
		if _action != "variable-supply":
			_add_action("放置 SP", _show.bind("variable-supply"), true)
		else:
			_add_action("返回", _show.bind("repl"))
	_rule()
	_roll_special_section(side)
	var check_label := _roll_check_label()
	if _action == "special-place":
		_add_action("返回", _show.bind("repl"))
	_rule()
	_row(_roll_hint(stats), Style32.MUTED)
	if _hud != null:
		_hud.note.text = "待落 %d 项 · 掷骰 %s" % [int(stats.get("pendingRemaining", 0)),
			"已掷" if bool(stats.get("rolled", false)) else "未掷"]
	if ReinfUI.screen_index(_reinf_screen_model()) > 0:
		_add_action("上一屏", _reinforcement_prev_screen)
	if check_label != "":
		_add_action(check_label, _roll_reinforcement_check, true)
	_add_action("下一屏", _finish_roll_screen, true)


func _roll_hint(stats: Dictionary) -> String:
	if bool(stats.get("needRoll", false)):
		return "先掷骰检定（1.6b）；随机事件与补员结果同屏显示"
	if int(stats.get("pendingRemaining", 0)) > 0:
		return "还有 %d 项落位未完成" % int(stats.get("pendingRemaining", 0))
	if not (stats.get("blockedBy", []) as Array).is_empty():
		return "还有必答项未完成（特殊补员选择/返场）"
	return "掷骰与落位已完成，可进入下一屏"


func _roll_special_section(side: String) -> void:
	var status: Dictionary = _game.special_replacement_status(side)
	var choice: Dictionary = status.get("choice", {}) if status.get("choice", {}) is Dictionary else {}
	if not choice.is_empty():
		_row("1.6c 特殊补员 · 选择第二项", Style32.TITLE)
		var ids: Array = choice.get("candidateIds", []) if choice.get("candidateIds", []) is Array else []
		var grid := _grid()
		for view: Dictionary in _game.special_replacement_candidates(str(choice.get("secondKind", ""))):
			if not ids.has(str(view.get("id", ""))):
				continue
			var unit := {"id": str(view.id), "definitionId": str(view.definitionId), "side": side,
				"name": str(view.name), "steps": int(view.steps), "kind": "ground"}
			_tile(grid, _unit_piece(unit), false, _pick_special.bind(str(view.id)))
	elif bool(status.get("due", false)):
		_row("1.6c 特殊补员：待掷骰", Style32.DIM)
	elif bool(status.get("done", false)) and not (status.get("result", {}) as Dictionary).is_empty():
		_row("1.6c 特殊补员：" + str((status.get("result", {}) as Dictionary).get("detail", "")), Style32.TEXT)
	elif bool(status.get("stopped", false)):
		var stop_date := str(status.get("stopDate", ""))
		_row("1.6c 特殊补员：" + (("%s 起停止" % stop_date) if stop_date != "" else "已停止"), Style32.DIM)
	var returns: Array = status.get("returns", []) if status.get("returns", []) is Array else []
	if not returns.is_empty():
		_rule()
		_kv("1.6c 待返场", str(returns.size()))
		var grid := _grid()
		for unit: Dictionary in returns:
			_tile(grid, _unit_piece(unit), str(unit.get("id", "")) == _special_return,
				_select_special_return.bind(str(unit.get("id", ""))))
		if _action == "special-place":
			pass
		elif _special_return != "":
			_add_action("选择落点", _special_map, true)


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
	var model := _slow_screen_model()
	_reinforcement_header("slow", "增援与编制", "2.4")
	var view: Array = ReinfUI.groups_view(model)
	if view.is_empty():
		_row("本回合无需解锁", Style32.MUTED)
	for raw_group: Variant in view:
		var group: Dictionary = raw_group
		_row(str(group.get("label", group.get("id", ""))), Style32.TITLE)
		_kv("配额 / 应解锁 / 已选", "%d / %d / %d" % [int(group.get("quota", 0)),
			int(group.get("required", 0)), int(group.get("selectedCount", 0))])
		var grid := _grid()
		for raw_candidate: Variant in group.get("candidates", []):
			var candidate: Dictionary = raw_candidate
			var unit: Dictionary = _game.state.units.get(str(candidate.get("id", "")), {})
			if unit.is_empty():
				continue
			_tile(grid, _unit_piece(unit), bool(candidate.get("selected", false)),
				_toggle_slow_pick.bind(str(group.get("id", "")), str(candidate.get("id", ""))))
	var stats: Dictionary = ReinfUI.groups_stats(model)
	if int(stats.get("outstandingCount", 0)) > 0:
		_row("待选满 %d 个集团军" % int(stats.get("outstandingCount", 0)), Style32.MUTED)
	if ReinfUI.screen_index(_reinf_screen_model()) > 0:
		_add_action("上一屏", _reinforcement_prev_screen)
	_rule()
	if not view.is_empty():
		_add_action("提交全部", _submit_slow_mobilization, true)
	_add_action("下一屏", _finish_slow_screen, true)


func _toggle_slow_pick(army: String, unit_id: String) -> void:
	var model := _slow_screen_model()
	var result: Dictionary = ReinfUI.groups_toggle(model, army, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", "无法选择该师"))
	_render()


func _finish_slow_screen() -> void:
	var model := _slow_screen_model()
	var stats: Dictionary = ReinfUI.groups_stats(model)
	if int(stats.get("outstandingCount", 0)) > 0:
		_notice = "还有 %d 个集团军未选满配额（2.4）" % int(stats.get("outstandingCount", 0))
		_render()
		return
	_reinforcement_next_screen({})


func _submit_slow_mobilization() -> void:
	var model := _slow_screen_model()
	var planned: Dictionary = ReinfUI.groups_submit_command(model)
	if not bool(planned.get("ok", false)):
		_notice = str(planned.get("message", "还有集团军未选满配额"))
		_render()
		return
	var result := _dispatch(planned.command)
	if not result.ok:
		_notice = str(result.errorMessage)
		_render()
		return
	_notice = ""
	_slow_ui = {}
	_reinf_screen_model()
	var current := ReinfUI.screen_current(_reinf_screen)
	if current == "":
		current = "rebuild"
	_reinf_enter_step(current)
	_render()


func _rebuild_candidate_runtime(key: String) -> Dictionary:
	for raw: Variant in _game.rebuild_candidates(_game.actor()):
		var candidate: Dictionary = raw if raw is Dictionary else {}
		if str(candidate.get("key", "")) == key:
			return candidate
	return {}


func _rebuild_drawer() -> void:
	var side: String = _game.actor()
	var model := _rebuild_sync_from_fields()
	var holdings: Dictionary = _game.state.get("replHoldings", {}).get(side, {})
	var view: Dictionary = ReinfUI.rebuild_view(model, holdings)
	_reinforcement_header("rebuild", "增援与编制", "13.5")
	_kv("Ftr / Tac", "%d / %d" % [int(holdings.get("ftr", 0)), int(holdings.get("tac", 0))])
	_kv("Pax / Eq", "%d / %d" % [int(holdings.get("pax", 0)), int(holdings.get("eq", 0))])
	var grid := _grid()
	for raw_row: Variant in view.get("candidates", []):
		var row: Dictionary = raw_row
		var key := str(row.get("key", ""))
		var candidate := _rebuild_candidate_runtime(key)
		if candidate.is_empty():
			continue
		var piece := {"id": key, "definitionId": str(candidate.get("definitionId", "")),
			"kind": "aircraft" if bool(candidate.get("aircraft", false)) else "ground", "side": side,
			"name": str(candidate.get("name", key)), "mode": "combat",
			"combat": bool(_game.catalog.groundUnits.get(str(candidate.get("definitionId", "")), {}).get("isCombat", false)),
			"steps": int(candidate.get("steps", 1)),
			"reduced": int(candidate.get("steps", 1)) < int(candidate.get("printedSteps", 1))}
		_tile(grid, piece, bool(row.get("selected", false)), _select_rebuild.bind(key))
	var detail: Dictionary = view.get("selected", {}) if view.get("selected", {}) is Dictionary else {}
	if detail.is_empty():
		_rebuild_key = ""
		_hud.note.text = "选择算子，再点击高亮格重建" if not (view.get("candidates", []) as Array).is_empty() else "没有待重建算子"
	else:
		var key := str(detail.get("key", _rebuild_key))
		var candidate := _rebuild_candidate_runtime(key)
		_hud.note.text = "点击高亮格重建" if _notice == "" else _notice
		_rule()
		_kv("单位", "%s  %d/%d" % [str(candidate.get("name", key)),
			int(candidate.get("steps", 1)), int(candidate.get("printedSteps", 1))])
		var types: Array = detail.get("types", []) if detail.get("types", []) is Array else []
		if not types.is_empty():
			var type_flow := HFlowContainer.new()
			type_flow.add_theme_constant_override("h_separation", 3)
			type_flow.add_theme_constant_override("v_separation", 3)
			_hud.content.add_child(type_flow)
			for option: Variant in types:
				var option_text := str(option)
				type_flow.add_child(Style32.button(option_text, _set_rebuild_type.bind(option_text),
					option_text == _rebuild_type))
		elif _rebuild_type != "":
			_kv("重建表行", _rebuild_type)
		if bool(detail.get("aircraft", false)):
			if bool(detail.get("boxAvailable", false)):
				_add_action("重建至图外机场", _place_rebuild.bind(AirBasing.BOX))
		else:
			_kv("模式", "战斗面" if _rebuild_mode == "combat" else "移动面")
			_add_action("战斗面", _set_rebuild_mode.bind("combat"))
			_add_action("移动面", _set_rebuild_mode.bind("move"))
		if str(detail.get("costText", "")) != "":
			_kv("费用", str(detail.get("costText", "")))
		if str(detail.get("message", "")) != "" and not bool(detail.get("quoteOk", false)):
			_row(str(detail.get("message", "")), Style32.ALERT)
		_add_action("选择落点", _rebuild_map, true)
		_add_action("取消重建", _cancel_rebuild)
	if str(view.get("feedback", "")) != "" and _notice == "":
		_row(str(view.get("feedback", "")), Style32.MUTED)
	if ReinfUI.screen_index(_reinf_screen_model()) > 0:
		_add_action("上一屏", _reinforcement_prev_screen)
	_add_action("结束增援阶段", _next_phase)


func _place_rebuild(hex: String) -> void:
	_rebuild_sync_from_fields()
	var model := _rebuild_model()
	var planned: Dictionary = ReinfUI.rebuild_place_box(model) if hex == AirBasing.BOX \
		else ReinfUI.rebuild_click_hex(model, hex)
	if not bool(planned.get("ok", false)):
		_notice = str(planned.get("message", "无法重建"))
		_render()
		return
	var rebuilt := _dispatch(planned.command)
	if rebuilt.ok:
		var report: Dictionary = {}
		if rebuilt.value is Dictionary and (rebuilt.value as Dictionary).get("report", {}) is Dictionary:
			report = (rebuilt.value as Dictionary).get("report", {})
		_notice = str(report.get("detail", "重建完成"))
		_target = ""
		_selected_hex = "" if hex == AirBasing.BOX else hex
		_unit_id = "" if _selected_hex == "" else str(report.get("unitId", ""))
		_inspect_id = _unit_id
		_rebuild_key = ""
		_rebuild_type = ""
		ReinfUI.rebuild_after_commit(model)
		_action = "rebuild"
	else:
		_notice = str(rebuilt.errorMessage)
	_render()


func _select_rebuild(key: String) -> void:
	_rebuild_model()
	var selected: Dictionary = ReinfUI.rebuild_select(_rebuild_ui, key)
	if not bool(selected.get("ok", false)):
		_notice = str(selected.get("message", "无法选择重建对象"))
		_render()
		return
	_rebuild_key = key
	_rebuild_type = str(selected.get("suggestedType", ""))
	_rebuild_mode = "combat"
	_notice = ""
	_rebuild_refresh_quote()
	# 每次选人都进入落点选择，否则上一枚完成后再次点击地图只会查看堆叠。
	_rebuild_map()


func _set_rebuild_type(kind: String) -> void:
	_rebuild_model()
	var result: Dictionary = ReinfUI.rebuild_set_type(_rebuild_ui, kind)
	if bool(result.get("ok", false)):
		_rebuild_type = kind
		_rebuild_refresh_quote()
	else:
		_notice = str(result.get("message", "无法选择重建表行"))
	_render()


func _set_rebuild_mode(mode: String) -> void:
	_rebuild_model()
	var result: Dictionary = ReinfUI.rebuild_set_mode(_rebuild_ui, mode)
	if bool(result.get("ok", false)):
		_rebuild_mode = mode
		_rebuild_refresh_quote()
	else:
		_notice = str(result.get("message", "无法选择重建模式"))
	_render()


func _rebuild_map() -> void:
	if _rebuild_key == "":
		return
	_action = "rebuild-place"
	_notice = ""
	_render()


func _open_arrival() -> void:
	if not _arrival_ui.is_empty():
		ReinfUI.arrival_clear(_arrival_ui)
	_arrival_index = -1
	_arrival_record = ""
	_arrival_pick = false
	_show("arrival")


func _select_arrival(index: int) -> void:
	var model := _arrival_model()
	var result: Dictionary = ReinfUI.arrival_select(model, index)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "无法选择到达条目"))
	else:
		_notice = ""
	_arrival_sync_legacy(model)
	_render()


func _choose_arrival_record(id: String) -> void:
	var model := _arrival_model()
	var result: Dictionary = ReinfUI.arrival_pick_record(model, id)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "无法选择型号"))
	else:
		_notice = ""
	_arrival_sync_legacy(model)
	_render()


func _arrival_place(hex: String, in_box: bool) -> void:
	if in_box:
		_arrival_place_box()
		return
	_arrival_map_click(hex)


func _arrival_place_box() -> void:
	var model := _arrival_model()
	var result: Dictionary = ReinfUI.arrival_place_box(model)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "无法投放至空军盒"))
		_render()
		return
	var placement: Dictionary = result.placement
	var dispatched := _dispatch({"type": "arrival-place", "index": int(placement.index),
		"hex": "", "recordId": str(placement.recordId), "airBox": true})
	if dispatched.ok:
		_notice = "增援到达 空军盒"
	else:
		_notice = str(dispatched.errorMessage)
	_arrival_sync_legacy(_arrival_model())
	_render()


func _arrival_remove(index: int) -> void:
	var result := _dispatch({"type": "arrival-remove", "index": index})
	_notice = "" if result.ok else str(result.errorMessage)
	if not _arrival_ui.is_empty():
		ReinfUI.arrival_sync(_arrival_ui, _arrival_plan_projection(_game.arrival_plan()))
	_arrival_sync_legacy(_arrival_ui)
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
	var plan: Dictionary = _game.arrival_plan()
	var model := _arrival_model()
	var view: Dictionary = ReinfUI.arrival_view(model)
	var stats: Dictionary = view.stats
	_reinforcement_header("arrival", "到达投放", "13.6  ·  %s" % str(plan.get("date", "")))
	if not _game.breakout_return_pending().is_empty():
		_kv("突围返场", "%d 枚待落位（12.8e）" % _game.breakout_return_pending().size())
		_add_action("放置突围返场", _open_breakout_place)
	var draws: Array = _game.state.get("formationDraw", [])
	if not draws.is_empty():
		_row("编队抽移（ch10）", Style32.TITLE)
		for item: Dictionary in draws:
			var group: Dictionary = item.get("group", {})
			var names: Array = item.get("formations", [])
			_row("%s：%s" % [str(group.get("label", "")), "、".join(PackedStringArray(names))])
		_rule()
	_kv("到达", "剩余 %d / 共 %d  ·  已放 %d" % [int(stats.get("remaining", 0)),
		int(stats.get("total", 0)), int(stats.get("placed", 0))])
	_kv("强制移除", "待执行 %d 项" % int(stats.get("removalsPending", 0)))
	for note: Variant in view.get("notes", []):
		_row(str(note), Style32.DIM)
	var removals: Array = plan.get("removals", []) if plan.get("removals", []) is Array else []
	var undone: Array = []
	for index in range(removals.size()):
		if not bool((removals[index] as Dictionary).get("done", false)):
			undone.append(index)
	if not undone.is_empty():
		var rgrid := _grid()
		for index: int in undone:
			var raw := str((removals[index] as Dictionary).get("raw", ""))
			var unit: Dictionary = _arrival_removal_piece(raw)
			if not unit.is_empty():
				_tile(rgrid, unit, false, _arrival_remove.bind(index))
			else:
				var button := Style32.button(str(index + 1), _arrival_remove.bind(index))
				button.tooltip_text = raw
				rgrid.add_child(button)
	var demands: Array = plan.get("demands", []) if plan.get("demands", []) is Array else []
	var rows_by_index := {}
	for raw_row: Variant in view.get("rows", []):
		var row: Dictionary = raw_row
		rows_by_index[int(row.get("index", -1))] = row
	var grid := _grid()
	for raw_demand: Variant in demands:
		var demand: Dictionary = raw_demand if raw_demand is Dictionary else {}
		var index := int(demand.get("index", 0))
		var row: Dictionary = rows_by_index.get(index, {})
		if not bool(row.get("placeable", false)):
			if not bool(demand.get("placed", false)):
				_kv(str(row.get("label", demand.get("raw", ""))), "到达卡记账项（不落子）")
			continue
		if bool(demand.get("placed", false)):
			_kv(str(row.get("label", demand.get("raw", ""))), "已投放")
			continue
		_tile(grid, _arrival_piece(demand), index == int(stats.get("selected", -1)),
			_select_arrival.bind(index))
	var selected := int(stats.get("selected", -1))
	if selected >= 0:
		var selected_demand := _arrival_runtime_demand(plan, selected)
		if not selected_demand.is_empty():
			_rule()
			_kv("已选", str(selected_demand.get("raw", "")))
			if bool(stats.get("libraryOpen", false)):
				_row("单位库选型", Style32.TITLE)
				var side: String = _game.actor()
				var kind := str(selected_demand.get("kind", ""))
				var records: Array = []
				var by_id := {}
				if kind == "aircraft":
					for raw_aircraft: Variant in _game.arrival_aircraft_library(side):
						var aircraft: Dictionary = raw_aircraft if raw_aircraft is Dictionary else {}
						var aid := str(aircraft.get("aircraftId", ""))
						if aid == "":
							continue
						records.append({"id": aid, "label": str(aircraft.get("name", aid))})
						by_id[aid] = aircraft
				else:
					var options: Array = _game.arrival_library(side, _arrival_filter(selected_demand))
					if options.is_empty():
						options = _game.arrival_library(side, "")
					for raw_record: Variant in options:
						var record: Dictionary = raw_record if raw_record is Dictionary else {}
						var rid := str(record.get("id", ""))
						records.append({"id": rid, "label": str(record.get("vassalName", record.get("name", rid)))})
						by_id[rid] = record
				var lib_rows: Array = ReinfUI.arrival_library_rows(model, records)
				var lib_grid := _grid()
				for raw_row: Variant in lib_rows:
					var lib_row: Dictionary = raw_row
					var rid := str(lib_row.get("id", ""))
					var piece := {}
					if kind == "aircraft":
						var aircraft: Dictionary = by_id.get(rid, {})
						piece = {"id": "arrival-option-" + rid, "definitionId": rid, "kind": "aircraft",
							"side": side, "name": str(aircraft.get("name", rid)), "mode": "combat"}
					else:
						var record: Dictionary = by_id.get(rid, {})
						piece = {"id": "arrival-option-" + rid, "definitionId": rid, "kind": "ground",
							"side": side, "name": str(record.get("vassalName", "")), "mode": "combat",
							"combat": bool(record.get("isCombat", false)), "steps": 1, "reduced": false}
					_tile(lib_grid, piece, bool(lib_row.get("selected", false)), _choose_arrival_record.bind(rid))
				if lib_rows.is_empty():
					_row("单位库没有匹配项", Style32.MUTED)
			if bool(selected_demand.get("airBox", false)):
				_add_action("空军盒", _arrival_place_box)
			_add_action("取消选择", _clear_arrival_selection)
	_rule()
	_row(str(view.get("hint", "")), Style32.MUTED)
	_hud.note.text = "剩余 %d · 已放 %d · 待移除 %d" % [int(stats.get("remaining", 0)),
		int(stats.get("placed", 0)), int(stats.get("removalsPending", 0))]
	_add_action("完成到达 · 下一屏", _finish_arrival_screen, true)


func _open_breakout_place() -> void:
	_special_return = ""
	_show("breakout-place")


func _breakout_drawer() -> void:
	var pool: Array = _game.breakout_return_pending()
	_heading("突围返场", "12.8e  ·  %d 枚" % pool.size())
	if pool.is_empty():
		_row("没有待落位的突围返场单位。")
		_add_action("返回", _show.bind("arrival"))
		return
	var candidates: Array = _game.breakout_return_candidates()
	_kv("可用落点", "%d 个图边入场格" % candidates.size())
	var grid := _grid()
	for entry: Dictionary in pool:
		var unit: Dictionary = entry
		var selected := str(unit.get("id", "")) == _special_return
		var button := Style32.button(str(unit.get("name", unit.get("id", ""))),
			_arm_breakout.bind(str(unit.get("id", ""))), selected)
		grid.add_child(button)
	if _special_return != "":
		_kv("已选", _special_return)
	else:
		_kv("已选", "—")
	_add_action("返回", _show.bind("arrival"))


func _arm_breakout(unit_id: String) -> void:
	_special_return = unit_id
	_notice = "选择高亮图边格落位"
	_render()


func _arrival_map() -> void:
	var model := _arrival_model()
	var selected := int(model.get("selected", -1))
	if selected < 0:
		_notice = "先选择到达条目"
		_render()
		return
	var demand := _arrival_runtime_demand(_game.arrival_plan(), selected)
	var candidates: Array = demand.get("candidates", []) if demand.get("candidates", []) is Array else []
	if demand.is_empty() or (candidates.is_empty() and not bool(demand.get("airBox", false))):
		_notice = "没有合法落点（13.6）"
		_render()
		return
	_notice = "选择高亮落点"
	_render()


func _plot_reach() -> void:
	if _unit_id == "" or _cross_hex_selection() or _game.state.phase not in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		return
	var plan := StackMovement.plan(_game, _march_ids())
	if plan.ok:
		_hover_plan = plan.value
		_map.reach = plan.value.costs


func _unit_drawer() -> void:
	_heading("单位", _selected_hex)
	var stack: Array = _visible_stack(_selected_hex)
	if not _moving().is_empty() or not _march.is_empty():
		_march_panel(stack)
		return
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
	if focus.side == _game.actor():
		_target_buttons(focus.id)
		if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
			if _game.state.stopped.has(focus.id):
				_kv("移动", "已结束")
			else:
				_kv("剩余移动力", "%s MP" % _num(StackMovement.remaining(_game, focus)))
				if stack.size() > 1 and _game.move_plan(focus.id).ok:
					_hud.content.add_child(Style32.button("同堆移动 · Shift 多选", _begin_march.bind(focus.id)))
	elif not _battle_ids(_selected_hex).is_empty():
		_hud.content.add_child(Style32.button("发起战斗 · 攻击此格", _begin_battle.bind(_selected_hex)))
	var states: Array = []
	if focus.get("disorganized", false):
		states.append("DG")
	if focus.get("reserve", false):
		states.append("预备")
	if focus.kind == "aircraft":
		states.append("激活" if focus.get("active", false) else "未激活")
	elif _game.is_transport_point(focus) and _game.state.spent.has(focus.id) and not _game.state.stopped.has(focus.id):
		states.append("可续移" if StackMovement.remaining(_game, focus) > 0 else "移动力用尽")
	elif focus.get("spent", false) or _game.state.spent.has(str(focus.id)):
		states.append("已行动")
	if not states.is_empty():
		_kv("状态", " · ".join(states))
	if focus.side != _game.actor() or str(focus.id) != _unit_id:
		return
	_plot_reach()
	if _game.state.phase == Phase.MOVEMENT and not _game.state.spent.has(_unit_id) and focus.get("combat", false):
		_add_action("翻面", func(): _submit({"type": "flip", "unitId": _unit_id}, "unit"))
	for method: String in _game.fuel_methods(_unit_id):
		_add_action(FuelUI.menu_label(method), _open_fuel.bind(_unit_id, method), true)
	if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION] and _session.can_undo_step():
		_add_action("撤销一步", _undo_move_step)
	if _game.state.phase in [Phase.MOVEMENT, Phase.REACTION] and _game.is_transport_point(focus):
		_add_action("暂停", _pause_transport)
	if focus.has("bulkFuel"):
		_kv("燃料", _fuel_label(focus.bulkFuel) + " · 已供油")
	for artillery: Dictionary in _game.artillery_candidates():
		if artillery.id == _unit_id:
			_add_action("炮击", _start_barrage.bind(_unit_id), true)
			break


func _pick_inspect(id: String) -> void:
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty() or _extend_march(id):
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
	var preview: Dictionary = MoveUI.route_preview(_map.preview, cost, _game.move_budget(unit),
		float(_game.state.spent.get(_unit_id, 0)))
	_rule()
	_kv("%s → %s" % [unit.hex, _target], "%s MP" % _num(cost))
	_row(str(preview.label))
	for action: Dictionary in MoveUI.window_actions({"canUndoStep": _session.can_undo_step(),
			"transport": _game.is_transport_point(unit), "canCancel": true}):
		match str(action.id):
			"undo-step":
				_add_action(str(action.label), _undo_move_step)
			"pause":
				_add_action(str(action.label), _pause_transport)
			"cancel":
				_add_action("取消预览", _dismiss)
	_add_action("确认移动", _confirm_move, true)


func _undo_move_step() -> void:
	var result: Dictionary = _session.undo_step()
	var feedback: Dictionary = MoveUI.undo_feedback(result if result.ok else {"ok": false,
		"errorCode": str(result.get("errorCode", "")), "message": str(result.get("errorMessage", ""))})
	_notice = str(feedback.label)
	if result.ok:
		_target = ""
		_action = "unit"
		_selected_hex = str((result.value as Dictionary).get("hex", _selected_hex))
		_move_group = []
		_march.clear()
		_unit_id = str((result.value as Dictionary).get("unitId", _unit_id))
		if _moving().is_empty():
			_action = "unit"
	_render()


func _pause_transport() -> void:
	var unit: Dictionary = _game.state.units.get(_unit_id, {})
	if unit.is_empty():
		return
	if _moving().has(_unit_id):
		var result := _dispatch(MoveUI.pause_command(_unit_id, true))
		_notice = "已暂停" if result.ok else str(result.get("errorMessage", ""))
		if result.ok and _moving().is_empty():
			_unit_id = ""
			_action = ""
			_march.clear()
		_render()
		return
	# 单枚运输点未组队：暂停只收起移动窗，不写 stopped，之后可继续分段移动。
	_notice = "运输点已暂停，可稍后继续移动"
	_target = ""
	_action = ""
	_march.clear()
	_unit_id = ""
	_render()


## 单枚停车：地图与底栏共用。移动组内只移除该枚；最后一枚停下才收窗。
func _stop_moving_member(id: String) -> bool:
	if _moving().is_empty() or not _moving().has(id):
		return false
	var name_text := str(_game.state.units.get(id, {}).get("name", id))
	var result := _dispatch({"type": "stop", "unitId": id})
	if not result.ok:
		_notice = str(result.get("errorMessage", "无法停车"))
		_render()
		return true
	_close_context()
	var rest := _moving()
	if rest.is_empty():
		_unit_id = ""
		_inspect_id = ""
		_selected_hex = ""
		_action = ""
		_march.clear()
		_notice = "%s 已停车" % name_text
	else:
		_unit_id = rest[0]
		_inspect_id = _unit_id
		_selected_hex = str(_game.state.units.get(_unit_id, {}).get("hex", _selected_hex))
		_action = "unit"
		_march = rest.duplicate()
		_notice = "%s 已停车 · 余 %d 枚可继续" % [name_text, rest.size()]
	_render()
	return true


## 旧单枚预览移动窗兼容（当前正式行军走 StackMovement）。
func _stop_move_member(id: String) -> bool:
	if _move_group.is_empty() or not _move_group.has(id):
		return false
	if _game.state.phase not in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		return false
	if not _game.state.stopped.has(id):
		var stopped := _dispatch(MoveUI.stop_command(id))
		if not stopped.ok:
			return false
	var remaining: Array = _move_group.filter(func(other: Variant) -> bool: return str(other) != id)
	_move_group = remaining
	_notice = "已停车" if not remaining.is_empty() else ""
	_target = ""
	_action = "unit" if not remaining.is_empty() else ""
	if not remaining.is_empty():
		_unit_id = str(remaining[0])
	_render()
	return true


func _select_unit(id: String) -> void:
	var unit: Dictionary = _game.state.units.get(id, {})
	if unit.is_empty() or not _game.state.pending.is_empty() or _briefing:
		return
	if _game.is_setup_open():
		if unit.side != _game.actor():
			return
		if unit.kind != "aircraft" and not unit.has("setupRule"):
			_notice = "剧本固定初设"
			_render()
			return
		_setup_select(id)
		return
	if not _moving().is_empty():
		if _moving().has(id):
			_stop_moving_member(id)
		else:
			_notice = StackMovement.LOCK_MESSAGE
			_render()
		return
	if _extend_march(id):
		return
	if _action in INSPECT_ACTIONS:
		_action = ""
	if _action == "move" and not _move_group.is_empty():
		var follow := MoveUI.follow_group(_move_group, id)
		if not bool(follow.get("allowed", true)):
			return
	if _action == "move" and _move_group.has(id) and unit.side == _game.actor() \
			and _game.state.phase in [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]:
		if _stop_move_member(id):
			return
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
	if not _game.is_setup_open() and _moving().is_empty():
		_unit_id = id
	_inspect_id = id
	_context_requested(unit.hex, id, _tray_click)


func _confirm_move() -> void:
	_move_to(_target)


func _fuel_targets() -> Array:
	return _game.fuel_batch_targets(_march_ids())


func _supply_selected() -> void:
	if not _can_select_counters() or _game.is_setup_open():
		return
	var ids := _fuel_targets()
	if ids.is_empty():
		_notice = "所选单位当前无需或不能逐枚供油"
		_render()
	elif _march_ids().size() == 1:
		_open_fuel(ids[0])
	else:
		_open_batch_fuel(ids)


func _fuel_drawer() -> void:
	if _fuel_state.is_empty():
		_row(_notice if _notice != "" else "当前无法加油", Style32.ALERT)
		_add_action("取消", _dismiss)
		return
	var summary: Dictionary = FuelUI.summary(_fuel_state)
	var method := str(summary.get("method", "single"))
	_heading(str(summary.get("methodLabel", "供油")), str(summary.get("rule", "12.5c")))
	if method == "batch":
		var batch_grid := _grid()
		for raw: Variant in summary.get("targets", []):
			var item: Dictionary = raw
			var target_unit: Dictionary = _game.state.units.get(str(item.get("id", "")), {})
			if not target_unit.is_empty():
				_tile(batch_grid, target_unit, true)
		_kv("受供", "%d 枚" % (summary.get("targets", []) as Array).size())
	else:
		var subject: Dictionary = summary.get("subject", {})
		var unit: Dictionary = _game.state.units.get(str(subject.get("id", "")), {})
		if not unit.is_empty():
			var grid := _grid()
			_tile(grid, unit, true)
		_kv("单位", str(subject.get("name", "")))
	_kv("费用", str(summary.get("costLabel", "")))
	var note := str(summary.get("note", ""))
	if note != "":
		_row(note, Style32.MUTED)
	if bool(summary.get("paid", false)):
		_row("已支付完成 · 请勿重复支付", Style32.TITLE)
		if _notice != "":
			_row(_notice, Style32.ALERT)
		_add_action("完成", _dismiss, true)
		return
	if _notice != "":
		_row(_notice, Style32.ALERT)
	_rule()
	var sources: Array = summary.get("sources", [])
	if sources.is_empty():
		_row(str(summary.get("blockedMessage", "无可达且足额的补给来源")), Style32.ALERT)
	else:
		_row("点地图高亮补给站切换付款来源；同格多来源请在下方选定", Style32.MUTED)
		for raw: Variant in sources:
			var row: Dictionary = raw
			var button := Style32.button(str(row.get("label", "")),
				_fuel_select_source.bind(str(row.get("id", ""))), bool(row.get("selected", false)))
			button.disabled = not bool(row.get("affordable", true))
			_hud.content.add_child(button)
		var selected := str(summary.get("selected", ""))
		_kv("来源", "—" if selected == "" else str(summary.get("selectedLabel", "")))
		if selected != "":
			_kv("付后", "%d T" % int(summary.get("afterTokens", 0)))
			if method != "single":
				_kv("覆盖", "%d 枚" % int(summary.get("coverageCount", 0)))
				for raw: Variant in summary.get("coverage", []):
					var covered: Dictionary = raw
					_row(str(covered.get("name", covered.get("id", ""))), Style32.MUTED)
	_add_action("取消", _dismiss)
	var confirm_label := "支付 %d T" % int(summary.get("cost", 0)) if method == "batch" else "支付完成"
	var confirm := _add_action(confirm_label, _confirm_fuel_pay, true)
	confirm.disabled = not bool(summary.get("canConfirm", false))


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
		if collisions[stock.hex] <= 1 and _action not in ["fuel", "combat"]:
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


func _supply_sync(auto_advance := true) -> Dictionary:
	if _game == null:
		_supply_state = {}
		return {}
	if _game.state.phase != Phase.SUPPLY:
		_supply_state = {}
		return {}
	var projection: Dictionary = _game.supply_phase_projection()
	if _supply_state.is_empty():
		_supply_state = SupplyUI.create(projection)
	else:
		SupplyUI.sync(_supply_state, projection, auto_advance)
	return _supply_state


func _open_supply_ledger() -> void:
	_close_context()
	_hud.close_menu()
	_action = "supplyledger"
	_notice = ""
	if _supply_state.is_empty():
		_supply_sync(false)
	if _supply_state.is_empty():
		_supply_state = SupplyUI.create(_game.supply_phase_projection())
	SupplyUI.open_ledger(_supply_state)
	_render()


func _close_supply_ledger() -> void:
	if not _supply_state.is_empty():
		SupplyUI.close_ledger(_supply_state)
	if _game.state.phase == Phase.SUPPLY and not _briefing and _game.state.outcome == "":
		_action = "supply"
		_notice = ""
		_render()
	else:
		_show("")


func _supply_map_click(hex: String) -> bool:
	if _briefing or _game.state.phase != Phase.SUPPLY or _action not in ["supply", "supply-pay", ""]:
		return false
	var pending: Dictionary = _game.state.pending
	if _action == "" and str(pending.get("kind", "")) != "attrition":
		return false
	if _supply_state.is_empty():
		_supply_sync(true)
	if _supply_state.is_empty():
		return false
	var click: Dictionary = SupplyUI.click_hex(_supply_state, hex)
	if not bool(click.get("consumed", false)):
		return false
	_notice = str(click.get("notice", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()
	return true


func _supply_cancel_step() -> bool:
	if _action not in ["supply", "supply-pay"] or _supply_state.is_empty():
		return false
	if SupplyUI.mode_of(_supply_state) != SupplyUI.MODE_DISPOSE:
		return false
	var cancelled: Dictionary = SupplyUI.back(_supply_state)
	if not bool(cancelled.get("ok", false)):
		return false
	_notice = ""
	SupplyUI.set_feedback(_supply_state, "")
	_render()
	return true


func _submit_supply(command: Dictionary, kind: String) -> void:
	var result := _dispatch(command)
	if result.ok:
		_supply_after_dispatch(kind)
		return
	_notice = str(result.get("errorMessage", "补给操作失败"))
	_supply_sync(false)
	if not _supply_state.is_empty():
		SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_after_dispatch(kind: String) -> void:
	var history: Array = _game.state.history
	var detail := str(history[-1]) if not history.is_empty() else ""
	_supply_sync(true)
	if _supply_state.is_empty():
		_notice = detail
		_render()
		return
	var info := SupplyUI.summary(_supply_state)
	var hint := ""
	var attrition: Dictionary = info.get("attrition", {})
	if bool(attrition.get("active", false)):
		hint = "待分配 %d 步（已选 %d）" % [int(attrition.get("losses", 0)),
			int(attrition.get("allocated", 0))]
	elif bool((info.get("advance", {}) as Dictionary).get("canFinish", false)):
		hint = "全部处理完毕，可结束补给阶段"
	elif str(info.get("mode", "")) == SupplyUI.MODE_DISPOSE:
		hint = "下一项 → %s" % str(info.get("selectedHex", ""))
	if detail == "":
		match kind:
			"recover":
				detail = "部队储备恢复完成"
			"forage":
				detail = "已使用补给缓存"
			"assign":
				detail = "断补损耗已分配"
			"roll":
				detail = "断补处置已结算"
			"feed", "eat":
				detail = "图上补给已支付"
			_:
				detail = "补给处置已结算"
	if hint != "":
		detail = "%s · %s" % [detail, hint]
	_notice = detail
	SupplyUI.set_feedback(_supply_state, detail)
	_render()


func _supply_select_entry(hex: String) -> void:
	if _supply_state.is_empty():
		_supply_sync(false)
	var result: Dictionary = SupplyUI.select_entry(_supply_state, hex)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_select_unit(unit_id: String) -> void:
	if _supply_state.is_empty():
		_supply_sync(false)
	var result: Dictionary = SupplyUI.select_unit(_supply_state, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_select_source(source_id: String) -> void:
	var result: Dictionary = SupplyUI.select_source(_supply_state, source_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_set_disposition(disposition: String) -> void:
	var result: Dictionary = SupplyUI.set_disposition(_supply_state, disposition)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_toggle_unit(unit_id: String) -> void:
	var result: Dictionary = SupplyUI.toggle_unit(_supply_state, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_back() -> void:
	var result: Dictionary = SupplyUI.back(_supply_state)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_recover() -> void:
	var plan: Dictionary = SupplyUI.recovery_command(_supply_state)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "当前不能结算恢复"))
		SupplyUI.set_feedback(_supply_state, _notice)
		_render()
		return
	_submit_supply(plan.command, "recover")


func _supply_forage(hq_id: String) -> void:
	var plan: Dictionary = SupplyUI.forage_command(_supply_state, hq_id)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "当前不能使用补给缓存"))
		SupplyUI.set_feedback(_supply_state, _notice)
		_render()
		return
	_submit_supply(plan.command, "forage")


func _supply_confirm() -> void:
	var plan: Dictionary = SupplyUI.confirm_command(_supply_state)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "当前无法确认补给处置"))
		SupplyUI.set_feedback(_supply_state, _notice)
		_render()
		return
	var action := str(plan.get("action", "feed"))
	var kind := "feed"
	if action == "roll":
		kind = "roll"
	elif action == "eat":
		kind = "eat"
	elif action == "assign":
		kind = "assign"
	_submit_supply(plan.command, kind)


func _supply_attrition_add(unit_id: String) -> void:
	var result: Dictionary = SupplyUI.add_loss(_supply_state, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_attrition_remove(unit_id: String) -> void:
	var result: Dictionary = SupplyUI.remove_loss(_supply_state, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_attrition_clear() -> void:
	var result: Dictionary = SupplyUI.clear_attrition(_supply_state)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", ""))
	SupplyUI.set_feedback(_supply_state, _notice)
	_render()


func _supply_finish() -> void:
	var plan: Dictionary = SupplyUI.finish_command(_supply_state)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "当前不能结束补给阶段"))
		SupplyUI.set_feedback(_supply_state, _notice)
		_render()
		return
	_next_phase()


func _supply_feedback_row(info: Dictionary) -> void:
	var message := str(info.get("feedback", ""))
	if message == "":
		message = _notice
	if message != "":
		_row(message, Style32.ALERT)


func _supply_quote_text(disposition: Dictionary) -> String:
	var selected: Array = disposition.get("selectedUnits", [])
	var all_units: Array = disposition.get("unitIds", [])
	var source_id := str(disposition.get("sourceId", ""))
	if selected.is_empty() or selected.size() >= all_units.size():
		return "整堆 %d 单位 · %d T" % [all_units.size(), int(disposition.get("cost", 0))]
	var quote: Dictionary = _game.supply_eat_quote(selected, source_id)
	if not bool(quote.get("ok", false)):
		return str(quote.get("message", "—"))
	return "选中 %d 单位 · %.1f RE · 本批 %d T" % [selected.size(),
		float(quote.get("equivalents", 0.0)), int(quote.get("costT", 0))]


func _supply_drawer() -> void:
	_supply_sync(true)
	if _supply_state.is_empty():
		_heading("补给阶段", "12.6")
		_row("当前不在补给阶段", Style32.MUTED)
		return
	var info: Dictionary = SupplyUI.summary(_supply_state)
	_hud.set_steps(info.get("steps", SupplyUI.STEP_LABELS), int(info.get("stepIndex", 0)))
	var step := str(info.get("step", ""))
	if step == "recovery" or bool((info.get("recovery", {}) as Dictionary).get("pending", false)):
		_supply_recovery_drawer(info)
	elif bool((info.get("attrition", {}) as Dictionary).get("active", false)):
		_supply_attrition_drawer(info)
	elif str(info.get("mode", "")) == SupplyUI.MODE_DISPOSE:
		_supply_dispose_drawer(info)
	else:
		_supply_overview_drawer(info)


func _supply_recovery_drawer(info: Dictionary) -> void:
	_heading("补给阶段", "12.10e · 恢复部队储备")
	var recovery: Dictionary = info.get("recovery", {})
	var duties: Array = recovery.get("duties", [])
	_hud.note.text = "待恢复 %d 单位" % duties.size()
	for raw: Variant in duties:
		if raw is Dictionary:
			_row(ActionUI.supply_recovery_label(raw))
	_rule()
	_row("恢复优先于吃图上补给（12.10e-A）；不足全额时耗尽现有 T 并如实记浪费。", Style32.MUTED)
	_supply_feedback_row(info)
	var button := _add_action("结算恢复", _supply_recover, true)
	button.disabled = not bool(recovery.get("canRecover", false))


func _supply_overview_drawer(info: Dictionary) -> void:
	_heading("补给阶段", "12.6 · 补给检定")
	_hud.note.text = "待处置 %d 堆" % int(info.get("pendingCount", 0))
	var counts: Dictionary = info.get("counts", {})
	_row("判定：有补给 %d · 可支付 %d · 需损耗 %d" % [int(counts.get("inSupply", 0)),
		int(counts.get("payable", 0)), int(counts.get("attrition", 0))], Style32.TITLE)
	var rows: Array = info.get("rows", [])
	var pending_rows: Array = []
	for raw: Variant in rows:
		if raw is Dictionary and bool((raw as Dictionary).get("pending", false)):
			pending_rows.append(raw)
	if bool((info.get("forage", {}) as Dictionary).get("visible", false)):
		_rule()
		_row("补给缓存（21.10）", Style32.TITLE)
		for raw: Variant in (info.get("forage", {}) as Dictionary).get("options", []):
			if not raw is Dictionary:
				continue
			var option: Dictionary = raw
			var chip := Style32.button("用缓存 · %s · %d 单位" % [str(option.get("name", "")),
				(option.get("unitIds", []) as Array).size()], _supply_forage.bind(str(option.get("id", ""))))
			_hud.content.add_child(chip)
	if not pending_rows.is_empty():
		_rule()
		_row("待处置项（点选定位地图并处置）", Style32.TITLE)
		for raw: Variant in pending_rows:
			var row: Dictionary = raw
			var text := "%s · %s" % [str(row.get("hex", "")), str(row.get("text", ""))]
			var button := Style32.button(text, _supply_select_entry.bind(str(row.get("hex", ""))),
				bool(row.get("selected", false)))
			button.custom_minimum_size.y = 24
			_hud.content.add_child(button)
			var grid := _grid()
			for raw_unit: Variant in (row.get("units", []) if row.get("units", []) is Array else []):
				if not raw_unit is Dictionary:
					continue
				var unit_id := str((raw_unit as Dictionary).get("id", ""))
				var unit: Dictionary = _game.state.units.get(unit_id, {})
				if not unit.is_empty():
					_tile(grid, unit, bool(row.get("selected", false)),
						_supply_select_unit.bind(unit_id))
	else:
		_rule()
		_row("全部断补已处理，可结束补给阶段", Style32.MUTED)
	var assessments: Array = info.get("assessments", [])
	if not assessments.is_empty():
		_rule()
		_row("逐单位判定（点选定位地图）", Style32.TITLE)
		for raw: Variant in assessments:
			if not raw is Dictionary:
				continue
			var assess: Dictionary = raw
			var label := "%s · %s · %s" % [str(assess.get("name", "")), str(assess.get("hex", "")),
				str(assess.get("flowLabel", ""))]
			if str(assess.get("detail", "")) != "":
				label += " · " + str(assess.get("detail", ""))
			var button := Style32.button(label, _supply_select_unit.bind(str(assess.get("unitId", ""))),
				bool(assess.get("selectedUnit", false)) or bool(assess.get("selected", false)))
			button.custom_minimum_size.y = 22
			button.tooltip_text = label
			_hud.content.add_child(button)
	_supply_feedback_row(info)
	var advance: Dictionary = info.get("advance", {})
	var finish := _add_action("结束补给阶段", _supply_finish, true)
	finish.disabled = not bool(advance.get("canFinish", false))
	finish.tooltip_text = str(advance.get("message", ""))
	if not bool(advance.get("canFinish", false)) and str(advance.get("message", "")) != "":
		_row(str(advance.get("message", "")), Style32.MUTED)


func _supply_dispose_drawer(info: Dictionary) -> void:
	var disposition: Dictionary = info.get("disposition", {})
	_heading("补给阶段", "12.6c · 断补处置")
	_hud.note.text = "待处理 %d 堆" % int(info.get("pendingCount", 0))
	_kv("堆叠", str(disposition.get("hex", "")))
	_kv("判定", "可支付" if bool(disposition.get("payable", false)) else "需损耗")
	_kv("单位", "%d 单位 · %.1f RE" % [(disposition.get("unitRows", []) as Array).size(),
		float(disposition.get("equivalents", 0.0))])
	var options: Array = []
	if bool(disposition.get("canFeed", false)):
		options.append({"id": "feed", "label": "吃图上补给（%d T）" % int(disposition.get("cost", 0))})
	options.append({"id": "accept", "label": "接受断补（掷损耗）"})
	_ui.chips(_hud.content, options, _supply_set_disposition, str(disposition.get("disposition", "")))
	if str(disposition.get("disposition", "")) == "feed" and bool(disposition.get("payable", false)):
		_rule()
		_row("付款来源（地图高亮格或清单，改选不扣费）", Style32.TITLE)
		var source_chips: Array = []
		for raw: Variant in (disposition.get("sources", []) as Array):
			if raw is Dictionary:
				source_chips.append({"id": str((raw as Dictionary).get("id", "")),
					"label": str((raw as Dictionary).get("label", ""))})
		if source_chips.is_empty():
			_row("无可支付的补给来源", Style32.ALERT)
		else:
			_ui.chips(_hud.content, source_chips, _supply_select_source,
				str(disposition.get("sourceId", "")))
		var source: Dictionary = disposition.get("source", {})
		if not source.is_empty():
			var cost := int(source.get("cost", 0))
			var tokens := int(source.get("tokens", 0))
			_kv("需付", "%d T" % cost)
			_kv("付后", "%d T → %d T" % [tokens, tokens - cost])
		_rule()
		_row("供养单位（点选子集逐单位吃地图；不选 / 全选 = 整堆）", Style32.MUTED)
		var grid := _grid()
		var selected_units: Array = disposition.get("selectedUnits", [])
		for raw: Variant in (disposition.get("unitRows", []) as Array):
			if not raw is Dictionary:
				continue
			var unit_id := str((raw as Dictionary).get("id", ""))
			var unit: Dictionary = _game.state.units.get(unit_id, {})
			if not unit.is_empty():
				_tile(grid, unit, selected_units.has(unit_id), _supply_toggle_unit.bind(unit_id))
		_kv("本批", _supply_quote_text(disposition))
	else:
		_row("接受断补（12.6d）：确认后按 12.8 掷损耗；若有须分配步数将停在损耗步骤。", Style32.MUTED)
		_row("选择来源和实际支付在同一次确认提交；改选 / 取消不扣费。", Style32.MUTED)
	_supply_feedback_row(info)
	_add_action("返回", _supply_back)
	var confirm := _add_action(str(disposition.get("confirmLabel", "确认")), _supply_confirm, true)
	confirm.disabled = not bool(disposition.get("canConfirm", false))
	confirm.tooltip_text = str(disposition.get("message", ""))


func _supply_attrition_drawer(info: Dictionary) -> void:
	var attrition: Dictionary = info.get("attrition", {})
	_heading("补给阶段", "12.8b · 断补损耗")
	_hud.note.text = "待分配 %d 步" % int(attrition.get("losses", 0))
	_kv("堆叠", str(attrition.get("hex", "")))
	_kv("骰点", str(attrition.get("diceText", "")))
	_kv("须分配", "%d 步" % int(attrition.get("losses", 0)))
	_kv("已分配", "%d / %d" % [int(attrition.get("allocated", 0)), int(attrition.get("losses", 0))])
	_rule()
	var grid := _grid()
	var rows: Array = attrition.get("rows", [])
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var unit_id := str(row.get("id", ""))
		var unit: Dictionary = _game.state.units.get(unit_id, {})
		if not unit.is_empty():
			_tile(grid, unit, int(row.get("alloc", 0)) > 0, _supply_attrition_add.bind(unit_id))
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var unit_id := str(row.get("id", ""))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		_hud.content.add_child(line)
		var label := Style32.label("%s · %d/%d 步 · 已选 %d" % [str(row.get("name", unit_id)),
			int(row.get("alloc", 0)), int(row.get("steps", 0)), int(row.get("alloc", 0))],
			Style32.TEXT if int(row.get("alloc", 0)) > 0 else Style32.DIM, Style32.BODY_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		var minus := Style32.button("−1", _supply_attrition_remove.bind(unit_id))
		minus.disabled = int(row.get("alloc", 0)) <= 0
		line.add_child(minus)
		var plus := Style32.button("+1", _supply_attrition_add.bind(unit_id))
		plus.disabled = int(row.get("alloc", 0)) >= int(row.get("steps", 0))
		line.add_child(plus)
	if int(attrition.get("allocated", 0)) > 0:
		_add_action("清空", _supply_attrition_clear)
	_supply_feedback_row(info)
	if not bool(attrition.get("canConfirm", false)) and str(attrition.get("message", "")) != "":
		_row(str(attrition.get("message", "")), Style32.MUTED)
	var confirm := _add_action("确认损耗", _supply_confirm, true)
	confirm.disabled = not bool(attrition.get("canConfirm", false))
	confirm.tooltip_text = str(attrition.get("message", ""))


## 供独立预览/测试沿用：按当前单位投影折算 RE（不做规则落盘）。
func _supply_pick_re() -> float:
	var total := 0.0
	for raw_id: Variant in SupplyUI.selected_units(_supply_state):
		total += _unit_re(_game.state.units.get(str(raw_id), {}))
	return total


func _unit_re(unit: Dictionary) -> float:
	if unit.is_empty():
		return 0.0
	return maxf(0.0, float(unit.get("printedRe", 0.0)) - float(unit.get("stepsLost", 0)))


func _combat_drawer() -> void:
	var setup := LandCombat.overrun_declare(_game, _attackers, _target) if _combat_overrun \
		else LandCombat.declare(_game, _attackers, _target)
	var step := clampi(_combat_step, 0, 3)
	var stage_name: String = CombatSteps.nine_stage(str(CombatSteps.NINE_STEPS[step]))
	_heading("突袭" if _combat_overrun else "战斗", "%s · %d/9" % [CombatSteps.nine_rule(stage_name), step + 1])
	_hud.set_steps(ActionUI.combat_steps(), step)
	if not setup.ok:
		_row(setup.errorMessage, Style32.ALERT)
		_add_action("取消", _dismiss)
		return
	var battle: Dictionary = setup.value
	match step:
		0:
			_combat_declare_step(battle)
		1:
			_combat_supply_step(battle)
		2:
			_combat_ar_step(battle)
		3:
			_combat_terrain_step(battle)
		_:
			_combat_declare_step(battle)


func _combat_declare_step(battle: Dictionary) -> void:
	_kv("目标", battle.hex)
	_kv("攻方参战", "%s 单位" % battle.attackers.size())
	var grid := _grid()
	if _combat_overrun:
		_row("每枚消耗 3 MP · 仅勾选的参突单位随堆叠推进")
		var options := LandCombat.overrun_options(_game, _target)
		if options.ok:
			for unit: Dictionary in options.value.byOrigin.get(battle.overrunOrigin, []):
				if _moving().is_empty() or _moving().has(unit.id):
					_tile(grid, unit, _attackers.has(unit.id), _toggle_attacker.bind(unit.id))
	else:
		for ring: String in _game.board.neighbors_of(_target):
			for unit: Dictionary in _game.units_at(ring):
				if LandCombat.candidate(_game, unit.id, _target):
					_tile(grid, unit, _attackers.has(unit.id), _toggle_attacker.bind(unit.id))
	_add_action("取消", _dismiss)
	var confirm := _add_action("宣布突袭" if _combat_overrun else "宣布战斗", _confirm_combat_declare, true)
	confirm.disabled = _attackers.is_empty()


func _combat_flow_advance(step: int) -> int:
	var index := clampi(step, 0, 8)
	var stage := str(CombatSteps.NINE_STEPS[index])
	if CombatSteps.nine_next(stage) == "":
		return index
	var flow := {"step": stage, "index": index, "done": false}
	var moved := CombatSteps.flow_advance(flow, stage)
	if not bool(moved.get("ok", false)):
		return index
	var value: Dictionary = moved.get("value", {})
	return clampi(int(value.get("index", index + 1)), 0, 8)


func _confirm_combat_declare() -> void:
	if _attackers.is_empty():
		return
	_combat_step = _combat_flow_advance(_combat_step)
	_notice = ""
	_render()


func _combat_supply_step(battle: Dictionary) -> void:
	_kv("决策", "战斗补给")
	_kv("目标格", battle.hex)
	var grid := _grid()
	var defender_names := {}
	for unit: Dictionary in battle.defenders:
		_tile(grid, unit, false)
		defender_names[str(unit.id)] = unit
	_kv("需付", "%d T" % int(battle.defenseCost))
	var options: Array = battle.get("defenseOptions", [])
	var entries: Array = []
	for index: int in options.size():
		var option := ActionUI.combat_defense_option(options[index], defender_names)
		entries.append({"id": str(index), "label": str(option.label)})
	_ui.chips(_hud.content, entries, _choose_defense_option,
		str(_combat_defense_option) if _combat_defense_option >= 0 else "")
	var chosen := ""
	if _combat_defense_option >= 0 and _combat_defense_option < options.size():
		chosen = str(ActionUI.combat_defense_option(options[_combat_defense_option], defender_names).label)
	_kv("守方已选", chosen if chosen != "" else "—")
	_rule()
	_payment_lines(battle.attackSources, battle.attackCost)
	var internal_entries := HFlowContainer.new()
	_hud.content.add_child(internal_entries)
	for unit: Dictionary in battle.attackers:
		internal_entries.add_child(Style32.button("%s · 内部库存" % ActionUI.short_name(unit, 6),
			_toggle_attack_internal.bind(unit.id), _attack_internal.has(unit.id)))
	_kv("攻方计划", "%d 枚 · %dT" % [battle.attackPlan.size(), int(battle.attackCost)])
	_hud.note.text = "%d T" % int(battle.attackCost)
	_add_action("不付补给", _choose_defense_option.bind("0"))
	_add_action("返回宣布", _back_to_declare)
	var all_internal := _attackers.size() > 0 and _attackers.all(func(id: Variant) -> bool: return _attack_internal.has(str(id)))
	var confirm := _add_action("补给完成", _confirm_combat_supply, true)
	confirm.disabled = (_payment_selected == "" and not all_internal) \
		or _combat_defense_option < 0 or _combat_defense_option >= options.size()


func _back_to_declare() -> void:
	_combat_step = 0
	_payment_selected = ""
	_attack_internal = []
	_combat_defense_option = -1
	_combat_pay = {"attacker": "", "defender": "", "defensePayments": [], "defenseInternal": []}
	_render()


func _confirm_combat_supply() -> void:
	var setup := LandCombat.overrun_declare(_game, _attackers, _target) if _combat_overrun \
		else LandCombat.declare(_game, _attackers, _target)
	if not setup.ok:
		_notice = setup.errorMessage
		_render()
		return
	var options: Array = setup.value.get("defenseOptions", [])
	if _combat_defense_option < 0 or _combat_defense_option >= options.size():
		return
	var names := {}
	for unit: Dictionary in setup.value.defenders:
		names[str(unit.id)] = unit
	var chosen := ActionUI.combat_defense_option(options[_combat_defense_option], names)
	_combat_pay.attacker = _payment_selected
	_combat_pay.defender = ""
	_combat_pay.defensePayments = chosen.payments
	_combat_pay.defenseInternal = chosen.internalUnitIds
	_payment_selected = ""
	_combat_step = _combat_flow_advance(_combat_step)
	_declaring_defender = false
	_attack_lead = ""
	_defend_lead = ""
	_render()


func _combat_ar_step(battle: Dictionary) -> void:
	_kv("目标", battle.hex)
	_kv("行动值", "守方点名" if _declaring_defender else "攻方点名")
	var attack_side := not _declaring_defender
	var candidates: Array = battle.attackers if attack_side else battle.defenders
	var grid := _grid()
	for unit: Dictionary in candidates:
		_tile(grid, unit, unit.id == (_attack_lead if attack_side else _defend_lead), _choose_lead.bind(unit.id))
	_hud.note.text = "攻方点名中" if attack_side else "守方点名中"
	if attack_side:
		_add_action("返回补给", _back_to_supply)
		var confirm := _add_action("攻方确认", _confirm_combat_ar, true)
		confirm.disabled = _attack_lead == ""
	else:
		_add_action("重选攻方", _back_to_attacker)
		var confirm := _add_action("守方确认", _confirm_combat_ar, true)
		confirm.disabled = _defend_lead == ""


func _confirm_combat_ar() -> void:
	if not _declaring_defender:
		if _attack_lead == "":
			return
		_declaring_defender = true
		_render()
		return
	if _defend_lead == "":
		return
	_combat_step = _combat_flow_advance(_combat_step)
	_declaring_defender = false
	_render()


func _back_to_supply() -> void:
	_combat_step = 1
	_declaring_defender = false
	_attack_lead = ""
	_defend_lead = ""
	_render()


func _combat_terrain_step(battle: Dictionary) -> void:
	_kv("目标", battle.hex)
	var cell: Dictionary = _game.board.cells.get(_target, {})
	var terrains: Array = []
	for raw: Variant in cell.get("terrainsPresent", []):
		if str(raw) != "" and not terrains.has(str(raw)):
			terrains.append(str(raw))
	if terrains.is_empty() and str(cell.get("terrain", "")) != "":
		terrains.append(str(cell.get("terrain", "")))
	if not terrains.has(_combat_terrain):
		_combat_terrain = terrains[0] if terrains.size() == 1 else ""
	if terrains.size() > 1:
		var entries: Array = []
		for name: String in terrains:
			entries.append({"id": name, "label": str(TERRAIN_NAMES.get(name, name))})
		_ui.chips(_hud.content, entries, _choose_combat_terrain, _combat_terrain)
		_kv("守方地形", str(TERRAIN_NAMES.get(_combat_terrain, _combat_terrain)) if _combat_terrain != "" else "—")
	else:
		var only := str(terrains[0]) if not terrains.is_empty() else ""
		_kv("守方地形", str(TERRAIN_NAMES.get(only, only)) if only != "" else "—")
	var all_chosen := _combat_terrain != ""
	var origins: Array = []
	for unit: Dictionary in battle.attackers:
		var origin := str(unit.get("hex", ""))
		if origin != "" and not origins.has(origin):
			origins.append(origin)
	for origin: String in origins:
		var choices := _attacker_terrain_choices(origin, terrains)
		var chosen := str(_combat_attacker_terrains.get(origin, ""))
		var valid_ids: Array = []
		for entry: Dictionary in choices:
			valid_ids.append(str(entry.get("id", "")))
		if choices.size() == 1 and chosen == "":
			chosen = valid_ids[0]
			_combat_attacker_terrains[origin] = chosen
		elif chosen != "" and not valid_ids.has(chosen):
			chosen = ""
			_combat_attacker_terrains.erase(origin)
		_kv("攻方来向 %s" % origin, _terrain_choice_label(chosen) if chosen != "" else "—")
		_ui.chips(_hud.content, choices, _choose_combat_attacker_terrain.bind(origin), chosen)
		if chosen == "":
			all_chosen = false
	_add_action("返回行动值", _back_to_ar)
	var confirm := _add_action("确认地形", _confirm_combat_terrain, true)
	confirm.disabled = not all_chosen


func _attacker_terrain_choices(origin: String, terrains: Array) -> Array:
	var entries: Array = []
	var seen := {}
	for name: String in terrains:
		if not name.is_empty() and not seen.has(name):
			seen[name] = true
			entries.append({"id": name, "label": _terrain_choice_label(name)})
	var edge: Dictionary = _game.board.edge_of(origin, _target)
	var river := str(edge.get("river", "")) if edge.has("river") else ""
	if river != "":
		var key := "%s-river" % river
		if not seen.has(key):
			seen[key] = true
			entries.append({"id": key, "label": _terrain_choice_label(key)})
	return entries


func _terrain_choice_label(id: String) -> String:
	if id.ends_with("-river"):
		var river := id.trim_suffix("-river")
		return str({"minor": "小河", "major": "大河", "lake": "湖泊/阻断"}.get(river, river))
	return str(TERRAIN_NAMES.get(id, id))


func _back_to_ar() -> void:
	_combat_step = 2
	_declaring_defender = false
	_render()


## 确认地形后自动滚完奇袭/列移位/战斗骰，只在存在玩家决定时停下。
func _confirm_combat_terrain() -> void:
	var flow: Dictionary = CombatUI.after_terrain_confirmed()
	if bool(flow.get("roll", false)):
		_roll_combat()
	else:
		_combat_step = _combat_flow_advance(_combat_step)
		_render()


func _roll_combat() -> void:
	if not _game.state.pending.is_empty():
		return
	var setup := LandCombat.overrun_declare(_game, _attackers, _target) if _combat_overrun \
		else LandCombat.declare(_game, _attackers, _target)
	if not setup.ok:
		_notice = setup.errorMessage
		_render()
		return
	_result_step = 0
	_advance_ids = []
	_combat_loss_key = ""
	_combat_loss = {"attacker": 0, "defender": 0}
	_combat_loss_touched = {}
	_combat_step = 4
	var command := {"type": "overrun-roll" if _combat_overrun else "combat-roll",
		"attackers": _attackers, "hex": str(setup.value.hex),
		"attackSource": _combat_pay.attacker, "defenseSource": "",
		"attackPayments": [], "attackInternal": _attack_internal.duplicate(),
		"defensePayments": (_combat_pay.defensePayments as Array).duplicate(true),
		"defenseInternal": (_combat_pay.defenseInternal as Array).duplicate(),
		"attackerLead": _attack_lead, "defenderLead": _defend_lead,
		"defenderTerrain": _combat_terrain,
		"attackerTerrains": _combat_attacker_terrains.duplicate(true)}
	_submit(command, "combat")


## 通规战斗骰以两枚骰面的数组保存在 pending，展示层只汇总总点，不能对 Array 直接 int()。
static func _combat_dice_total(raw: Variant) -> int:
	if raw is Array:
		var total := 0
		for face: Variant in raw:
			if face is int or face is float:
				total += int(face)
		return total
	if raw is int or raw is float:
		return int(raw)
	return 0


func _toggle_attacker(id: String) -> void:
	if _attackers.has(id) and _attackers.size() == 1:
		return
	if _attackers.has(id):
		_attackers.erase(id)
		_attack_internal.erase(id)
	else:
		_attackers.append(id)
	_payment_selected = ""
	_render()


func _toggle_attack_internal(id: String) -> void:
	if _attack_internal.has(id):
		_attack_internal.erase(id)
	else:
		_attack_internal.append(id)
	_render()


func _choose_defense_option(index: String) -> void:
	_combat_defense_option = int(index)
	_render()


func _choose_combat_terrain(id: String) -> void:
	_combat_terrain = id
	_render()


func _choose_combat_attacker_terrain(choice: String, origin: String) -> void:
	_combat_attacker_terrains[origin] = choice
	_render()


func _choose_lead(id: String) -> void:
	if not _declaring_defender:
		_attack_lead = id
	else:
		_defend_lead = id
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
	_attack_internal = []
	_combat_defense_option = -1
	_combat_terrain = ""
	_combat_attacker_terrains = {}
	_combat_pay = {"attacker": "", "defender": "", "defensePayments": [], "defenseInternal": []}
	_render()


func _clear_combat_state() -> void:
	_last_auto_combat = ""
	_advance_state = {}
	_advance_closed_key = ""
	_retreat_state = {}
	_retreat_plan_signature = ""
	_retreat_plan_value = {}
	_combat_step = 0
	_combat_overrun = false
	_combat_terrain = ""
	_combat_attacker_terrains = {}
	_attack_lead = ""
	_declaring_defender = false
	_defend_lead = ""
	_combat_defense_option = -1
	_attack_internal = []
	_combat_pay = {"attacker": "", "defender": "", "defensePayments": [], "defenseInternal": []}
	_combat_loss_key = ""
	_combat_loss = {"attacker": 0, "defender": 0}
	_combat_loss_touched = {}
	_result_step = 0
	_advance_ids = []


func _combat_result(report: Dictionary) -> void:
	var key := "%s:%s:%s" % [report.hex, report.code, str(report.combatDice)]
	if _combat_loss_key != key:
		_combat_loss_key = key
		_combat_loss = {"attacker": 0, "defender": 0}
		_combat_loss_touched = {}
	var available := {"attacker": _combat_available_steps(report.get("attackers", [])),
		"defender": _combat_available_steps(report.get("defenders", []))}
	var decision: Dictionary = CombatUI.first_decision(report, available)
	var amax := _loss_max(report.attacker, report.attackers)
	var dmax := _loss_max(report.defender, report.defenders)
	var forced_a := int(report.attacker.get("loss", 0))
	var forced_d := int(report.defender.get("loss", 0))
	var optional: bool = amax + dmax > 0
	var own_step := int(decision.get("ownStep", 7))
	_combat_step = own_step
	var steps: Dictionary = CombatUI.steps_view(own_step, report, true)
	_heading("战斗结算", "%s · %d/9" % [CombatSteps.nine_rule(str(CombatSteps.NINE_STEPS[own_step])), own_step + 1])
	_hud.set_steps(steps.labels, int(steps.index))
	_kv("目标", report.hex)
	var lines: Array = CombatUI.report_lines(report)
	for line: Dictionary in lines:
		if str(line.get("key", "")) in ["surpriseDice", "shift", "column", "row", "odds", "code"]:
			_row(str(line.text), Style32.TITLE if str(line.key) == "code" else Style32.TEXT)
	_ui.dice_badge(_hud.content, _combat_dice_total(report.get("combatDice", [])), "战斗骰")
	_rule()
	if forced_a + forced_d > 0:
		_row("强制战果", Style32.TITLE)
		_kv("攻方必损", "%s 步" % forced_a)
		_kv("守方必损", "%s 步" % forced_d)
		for ids: Array in [report.attackers, report.defenders]:
			var side_grid := _grid()
			for id: String in ids:
				if _game.state.units.has(id):
					_tile(side_grid, _game.state.units[id], false)
	if bool(decision.get("autoSettle", false)):
		_row("无需玩家决定，自动结算", Style32.DIM)
		call_deferred("_auto_settle_combat", CombatUI.report_signature(report),
			int(decision.get("attackingLosses", 0)), int(decision.get("defendingLosses", 0)))
		return
	if optional:
		_row("可选战果", Style32.TITLE)
		_loss_choice(report.attacker, report.attackers, "attacker", "攻方")
		_loss_choice(report.defender, report.defenders, "defender", "守方")
		_add_action("确认战果", func(): _submit(CombatUI.settle_command(
			int(_combat_loss.attacker), int(_combat_loss.defender)), ""), true)
	else:
		_row("确认战果", Style32.TITLE)
		_add_action("确认战果", func(): _submit(CombatUI.settle_command(0, 0), ""), true)


func _combat_available_steps(ids: Array) -> int:
	var total := 0
	for id: String in ids:
		if _game.state.units.has(id):
			total += int(_game.state.units[id].get("steps", 0))
	return total


func _auto_settle_combat(signature: String, attacking_losses: int, defending_losses: int) -> void:
	if signature == _last_auto_combat:
		return
	var pending: Dictionary = _game.state.pending
	if CombatUI.report_signature(pending) != signature:
		return
	var decision: Dictionary = CombatUI.first_decision(pending, {
		"attacker": _combat_available_steps(pending.get("attackers", [])),
		"defender": _combat_available_steps(pending.get("defenders", []))})
	if not bool(decision.get("autoSettle", false)):
		return
	_last_auto_combat = signature
	_submit(CombatUI.settle_command(attacking_losses, defending_losses), "")


func _loss_max(result: Dictionary, ids: Array) -> int:
	var available := 0
	for id: String in ids:
		if _game.state.units.has(id):
			available += int(_game.state.units[id].get("steps", 0))
	return maxi(0, mini(int(result.option), available - int(result.loss)))


func _loss_choice(result: Dictionary, ids: Array, side: String, label: String) -> void:
	var maximum := _loss_max(result, ids)
	var available := 0
	for id: String in ids:
		if _game.state.units.has(id):
			available += int(_game.state.units[id].get("steps", 0))
	var ladder: Array = []
	var option_count := int(result.option)
	for retreat_hexes in range(1, option_count + 1):
		var after_loss_steps := available - int(result.loss) - (option_count - retreat_hexes)
		ladder.append({"distance": retreat_hexes, "allSafe": after_loss_steps > 0, "allHaveLanding": true})
	var splits := CombatOptionsActions.plan_splits(option_count, maximum, ladder)
	var recommended := CombatOptionsActions.choose_split(option_count, maximum, ladder)
	var current := int(_combat_loss.get(side, 0))
	if not _combat_loss_touched.has(side):
		current = clampi(int(recommended.get("lossPoints", current)), 0, maximum)
		_combat_loss[side] = current
	_row("%s吃损  %d" % [label, current], Style32.DIM)
	_ui.loss_strip(_hud.content, current, maximum)
	var grid := _grid()
	for id: String in ids:
		if _game.state.units.has(id):
			_tile(grid, _game.state.units[id], false)
	if maximum > 0:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 3)
		flow.add_theme_constant_override("v_separation", 3)
		_hud.content.add_child(flow)
		var amounts: Array = []
		if splits.is_empty():
			for amount: int in range(maximum + 1):
				amounts.append(amount)
		else:
			for split: Dictionary in splits:
				amounts.append(int(split.get("lossPoints", 0)))
		for amount: int in amounts:
			var choice_text := str(amount)
			var retreat := option_count - amount
			var safe_retreat := false
			for split: Dictionary in splits:
				if int(split.get("lossPoints", -1)) == amount and int(split.get("retreatHexes", 0)) > 0:
					safe_retreat = true
					break
			if safe_retreat and retreat > 0:
				choice_text = "%d·退%d" % [amount, retreat]
			flow.add_child(Style32.button(choice_text, _pick_loss.bind(side, amount), amount == current))


func _pick_loss(side: String, amount: int) -> void:
	_combat_loss[side] = amount
	_combat_loss_touched[side] = true
	_render()


func _retreat_pending_signature(pending: Dictionary) -> String:
	var resolution: Variant = pending.get("resolution", {})
	var resolution_row: Dictionary = resolution if resolution is Dictionary else {}
	var queue_ids: Array = []
	var queue: Variant = resolution_row.get("queue", [])
	if queue is Array:
		for raw: Variant in queue:
			if raw is Dictionary:
				queue_ids.append(str((raw as Dictionary).get("id", "")))
	var routes: Array = pending.get("routes", []) if pending.get("routes", []) is Array else []
	var route_texts: Array = []
	for raw: Variant in routes:
		route_texts.append(",".join(raw) if raw is Array else str(raw))
	return "%s|%s|%s|%s|%s" % [str(pending.get("unitId", "")), str(pending.get("hex", "")),
		">".join(queue_ids), ">".join(route_texts),
		str((resolution_row.get("battle", {}) as Dictionary).get("hex", "")) if resolution_row.get("battle", {}) is Dictionary else ""]


func _retreat_plan_for(pending: Dictionary) -> Dictionary:
	var signature := _retreat_pending_signature(pending)
	if signature != _retreat_plan_signature or _retreat_plan_value.is_empty():
		var planned: Dictionary = LandCombat.retreat_plan(_game)
		_retreat_plan_signature = signature
		_retreat_plan_value = planned.value if bool(planned.get("ok", false)) and planned.value is Dictionary else {}
	return _retreat_plan_value


func _retreat_model(pending: Dictionary) -> Dictionary:
	if str(pending.get("kind", "")) != "retreat":
		return {}
	var plan: Dictionary = _retreat_plan_for(pending)
	if plan.is_empty():
		return {}
	if _retreat_state.is_empty() or RetreatUI.is_closed(_retreat_state) \
			or str(_retreat_state.get("side", "")) != str(plan.get("side", "")):
		_retreat_state = RetreatUI.create(plan)
	elif str(_retreat_state.get("key", "")) != RetreatUI.plan_key(plan):
		var refreshed: Dictionary = RetreatUI.refresh(_retreat_state, plan)
		if not (refreshed.get("stale", []) as Array).is_empty():
			_notice = "所选撤退落点已失效，请重新选择"
		elif not (refreshed.get("droppedFollowers", []) as Array).is_empty():
			_notice = "跟随单位已失效，已移出撤退名单"
	return _retreat_state


## 9.12e：整方选齐后向规则层要逐堆额外损失候选并同步给共享模型；改选后自动清除失效承受者。
func _retreat_sync_extra(model: Dictionary) -> Array:
	if model.is_empty() or RetreatUI.is_closed(model):
		return []
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat":
		return []
	var info: Dictionary = RetreatUI.summary(model)
	var stale: Array = info.get("stale", []) if info.get("stale", []) is Array else []
	if not RetreatUI.all_selected(model) or not stale.is_empty():
		RetreatUI.set_extra_loss(model, [])
		return []
	var planned: Dictionary = LandCombat.retreat_extra_loss(_game, RetreatUI.selected_paths(model),
		RetreatUI.joined_ids(model))
	var groups: Array = []
	if bool(planned.get("ok", false)) and planned.value is Dictionary:
		var value: Dictionary = planned.value
		if value.get("groups", []) is Array:
			groups = value.get("groups", [])
	var result: Dictionary = RetreatUI.set_extra_loss(model, groups)
	return result.get("cleared", []) if result.get("cleared", []) is Array else []


func _retreat_toggle_follower(id: String) -> void:
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat":
		return
	var model := _retreat_model(pending)
	var result: Dictionary = RetreatUI.toggle_follower(model, id)
	if not bool(result.get("ok", false)):
		_notice = str(result.get("message", "该单位不能跟随撤退"))
		_render()
		return
	var name_text := str(_game.state.units.get(id, {}).get("name", id))
	if bool(result.get("joined", false)):
		_notice = "%s 加入撤退（9.12d），请选择落点" % name_text
	else:
		_notice = "%s 留在原格" % name_text
	var cleared := _retreat_sync_extra(model)
	if not cleared.is_empty():
		_notice += " · 9.12e 承受者已失效，请重新选择"
	_render()


func _retreat_pick_taker(unit_id: String) -> void:
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat":
		return
	var model := _retreat_model(pending)
	var result: Dictionary = RetreatUI.choose_extra_taker(model, unit_id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", "无法选择额外损失承受者"))
	_render()


## 地图高亮只铺当前单位的候选；悬停候选格预览该落点路径与引擎后果。
func _retreat_sync_map(pending: Dictionary) -> void:
	var model := _retreat_model(pending)
	if model.is_empty():
		return
	_map.retreat_marks = RetreatUI.marks(model)
	_map.selected_ids = RetreatUI.focus_ids(model)
	var current := RetreatUI.current_id(model)
	if current != "" and _game.state.units.has(current):
		_map.selected = str(_game.state.units[current].get("hex", _map.selected))
	elif str(pending.get("hex", "")) != "":
		_map.selected = str(pending.get("hex", ""))
	var hover_dest: Dictionary = {}
	if _hover != "":
		hover_dest = RetreatUI.destination_at(model, _hover)
	if not hover_dest.is_empty():
		_map.preview = hover_dest.get("path", [])
		_map.preview_text = RetreatUI.outcome_text(hover_dest.get("outcome", {}))
	else:
		_map.preview = RetreatUI.preview_path(model)
		_map.preview_text = RetreatUI.preview_text(model)


func _retreat_map_click(hex: String, pending: Dictionary) -> void:
	var model := _retreat_model(pending)
	if model.is_empty():
		_render()
		return
	var result: Dictionary = RetreatUI.click_hex(model, hex, _game.state.units)
	if not bool(result.get("handled", false)):
		_notice = ""
	elif str(result.get("action", "")) == "rejected":
		_notice = str(result.get("message", "该格不是当前单位的合法撤退落点"))
	elif str(result.get("action", "")) in ["select", "reselect"]:
		var name_text := str(_game.state.units.get(str(result.get("unitId", "")), {}).get("name", ""))
		_notice = "%s 撤退至 %s · %s" % [name_text, hex, str(result.get("label", ""))]
		if str(result.get("next", "")) == "":
			_notice += " · 已选齐，可确认撤退"
		var cleared := _retreat_sync_extra(model)
		if not cleared.is_empty():
			_notice += " · 9.12e 承受者已失效，请重新选择"
	else:
		_notice = ""
	_render()


func _retreat_pick_unit(id: String) -> void:
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat":
		return
	var model := _retreat_model(pending)
	var result: Dictionary = RetreatUI.set_current(model, id)
	_notice = "" if bool(result.get("ok", false)) else str(result.get("message", "无法切换撤退单位"))
	_render()


func _retreat_drawer(pending: Dictionary) -> void:
	var model := _retreat_model(pending)
	_heading("撤退", "%s · 8/9" % CombatSteps.nine_rule("options"))
	_hud.set_steps(ActionUI.combat_steps(), 7)
	if model.is_empty():
		_row("撤退路线无法预演，请检查盘面。", Style32.ALERT)
		return
	var cleared := _retreat_sync_extra(model)
	if not cleared.is_empty() and not str(_notice).contains("失效"):
		_notice = "9.12e 额外损失承受者已失效，请重新选择"
	var info: Dictionary = RetreatUI.summary(model)
	var side_label := "攻方" if str(info.get("side", "")) == "attacker" else "守方"
	_kv("撤退方", "%s · 满 %d 格" % [side_label, int(info.get("distance", 0))])
	var current := RetreatUI.current_id(model)
	if current != "" and _game.state.units.has(current):
		var current_unit: Dictionary = _game.state.units[current]
		_kv("当前", str(current_unit.get("name", current)))
		var grid := _grid()
		_tile(grid, current_unit, true)
	_row("绿＝绕开敌方 ZOC · 橙＝DG/额外损失 · 暗红＝被消灭", Style32.MUTED)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	_hud.content.add_child(list)
	for row: Dictionary in RetreatUI.rows_view(model, _game.state.units):
		var text := "%s%s @ %s → %s" % [str(row.get("label", row.get("id", ""))),
			"（跟随）" if bool(row.get("tagalong", false)) else "", str(row.get("from", "")),
			str(row.get("chosenHex", "")) if bool(row.get("selected", false)) else "（未选）"]
		if bool(row.get("selected", false)):
			text += " · " + str(row.get("outcomeText", ""))
		if str(row.get("warning", "")) != "":
			text += " · " + str(row.get("warning", ""))
		if bool(row.get("stale", false)):
			text += " · 落点已失效"
		var prefix := "▶ " if bool(row.get("current", false)) else ""
		var line := Style32.button(prefix + text, _retreat_pick_unit.bind(str(row.get("id", ""))),
			bool(row.get("current", false)))
		line.disabled = not bool(row.get("canPick", false))
		line.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(line)
	var followers: Array = RetreatUI.follower_candidates(model, _game.state.units)
	if not followers.is_empty():
		_rule()
		_row("9.12d 可跟随单位（未参战战斗单位 / 编内卡车）", Style32.TITLE)
		var follower_flow := HFlowContainer.new()
		follower_flow.add_theme_constant_override("h_separation", 3)
		follower_flow.add_theme_constant_override("v_separation", 3)
		_hud.content.add_child(follower_flow)
		for candidate: Dictionary in followers:
			var label_text := ("✓ " if bool(candidate.get("joined", false)) else "") \
				+ str(candidate.get("label", candidate.get("id", "")))
			if not bool(candidate.get("joinable", false)):
				label_text += " · 无合法落点"
			var toggle := Style32.button(label_text,
				_retreat_toggle_follower.bind(str(candidate.get("id", ""))),
				bool(candidate.get("joined", false)))
			toggle.disabled = not bool(candidate.get("joinable", false)) \
				and not bool(candidate.get("joined", false))
			toggle.tooltip_text = str(candidate.get("warning", ""))
			follower_flow.add_child(toggle)
	var extra_rows: Array = RetreatUI.extra_rows(model, _game.state.units)
	if not extra_rows.is_empty():
		_rule()
		_row("9.12e 额外损失：每个触发堆叠各损 1 点，须由拥有者从撤退中的 DG 单位中选择承受者", Style32.ALERT)
		for group: Dictionary in extra_rows:
			var hex_text := str(group.get("hex", ""))
			_kv("堆叠 %s" % hex_text, "已选" if bool(group.get("picked", false)) else "未选（必答）")
			var choice_flow := HFlowContainer.new()
			choice_flow.add_theme_constant_override("h_separation", 3)
			choice_flow.add_theme_constant_override("v_separation", 3)
			_hud.content.add_child(choice_flow)
			for choice: Dictionary in group.get("choices", []):
				var choice_button := Style32.button(
					("✓ " if bool(choice.get("selected", false)) else "")
						+ str(choice.get("label", choice.get("id", ""))),
					_retreat_pick_taker.bind(str(choice.get("id", ""))),
					bool(choice.get("selected", false)))
				choice_flow.add_child(choice_button)
	_row(str(info.get("hint", "")), Style32.MUTED)
	_hud.note.text = "已选 %d / 需选 %d 枚 · 无落点 %d 枚 · 跟随 %d 枚 · 额外损失 %d/%d" % [
		int(info.get("selectedCount", 0)), int(info.get("totalCount", 0)),
		int(info.get("noLandingCount", 0)), int(info.get("joinedCount", 0)),
		int(info.get("extraPicked", 0)), int(info.get("extraPoints", 0))]
	var confirm := _add_action("确认撤退", _confirm_retreat, true)
	confirm.disabled = not bool(info.get("canConfirm", false))


func _confirm_retreat() -> void:
	var pending: Dictionary = _game.state.pending
	if str(pending.get("kind", "")) != "retreat":
		return
	var model := _retreat_model(pending)
	var plan: Dictionary = RetreatUI.confirm_command(model, _game.state.units)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "无法确认撤退"))
		var stale_ids: Variant = plan.get("staleIds", [])
		if stale_ids is Array and not (stale_ids as Array).is_empty():
			RetreatUI.set_current(model, str((stale_ids as Array)[0]))
		_render()
		return
	if RetreatUI.is_closed(model):
		return
	var result := _dispatch(plan.command)
	if not result.ok:
		_notice = str(result.get("errorMessage", "撤退失败"))
		_render()
		return
	RetreatUI.close(model)
	_retreat_state = {}
	_retreat_plan_signature = ""
	_retreat_plan_value = {}
	if _map != null:
		_map.retreat_marks = {}
		_map.preview = []
		_map.preview_text = ""
		_map.selected_ids = []
		_map.selected = ""
	_unit_id = ""
	_inspect_id = ""
	_target = ""
	_action = ""
	_attackers = []
	_march.clear()
	_apply(result, "")


func _advance_defenders_present(pending: Dictionary) -> bool:
	var hex := str(pending.get("hex", ""))
	for unit: Dictionary in _game.units_at(hex):
		if unit.side != _game.actor() and unit.get("combat", false):
			return true
	return false


func _advance_model(pending: Dictionary) -> Dictionary:
	var forced := bool(pending.get("advanceRequired", false)) or bool(pending.get("overrun", false))
	var key := AdvanceUI.pending_key(pending, forced)
	if _advance_state.is_empty() or str(_advance_state.get("key", "")) != key:
		_advance_state = AdvanceUI.create(pending, forced)
		_advance_ids = []
	if _advance_closed_key == key and not AdvanceUI.is_closed(_advance_state):
		AdvanceUI.close(_advance_state)
	_advance_ids = AdvanceUI.selected_ids(_advance_state)
	return _advance_state


func _advance_sync() -> void:
	if not _advance_state.is_empty():
		_advance_ids = AdvanceUI.selected_ids(_advance_state)


func _advance_map_click(hex: String, pending: Dictionary) -> void:
	var model := _advance_model(pending)
	var result: Dictionary = AdvanceUI.click_hex(model, hex, _game.units_at(hex),
		_advance_defenders_present(pending))
	_advance_sync()
	if not bool(result.get("handled", false)):
		return
	if str(result.get("action", "")) in ["select-all", "toggle-hex"]:
		_notice = ""
	elif str(result.get("reason", "")) == "not-eligible":
		_notice = str(result.get("message", "该单位不可战后推进"))
	elif str(result.get("reason", "")) == "defenders-present":
		_notice = ""
	_render()


func _advance_drawer(pending: Dictionary) -> void:
	var model := _advance_model(pending)
	var info: Dictionary = AdvanceUI.summary(model)
	_heading("战斗结算", "%s · 9/9" % CombatSteps.nine_rule("advance"))
	_hud.set_steps(ActionUI.combat_steps(), 8)
	_kv("推进", pending.hex)
	if bool(info.forced):
		_row("成功突袭必须推进", Style32.ALERT)
	var grid := _grid()
	for row: Dictionary in AdvanceUI.panel_rows(model, _game.state.units):
		var id := str(row.id)
		if _game.state.units.has(id):
			_tile(grid, _game.state.units[id], bool(row.selected), _mark_advance.bind(id))
	if not _advance_defenders_present(pending):
		_map.selected = pending.hex
	else:
		_map.selected = ""
	_hud.note.text = "已选 %d / 可推进 %d 枚  ·  %s" % [int(info.selectedCount),
		int(info.eligibleCount), str(info.hint)]
	var decline := _add_action("不推进", _decline_advance)
	decline.disabled = not bool(info.canDecline)
	var confirm := _add_action("确认推进", _confirm_advance, true)
	confirm.disabled = not bool(info.canConfirm)


func _mark_advance(id: String) -> void:
	var pending: Dictionary = _game.state.pending
	if not pending.has("advance"):
		return
	var model := _advance_model(pending)
	var result: Dictionary = AdvanceUI.toggle_unit(model, id)
	_advance_sync()
	_notice = str(result.get("message", "")) if not bool(result.get("handled", false)) else ""
	_render()


func _confirm_advance() -> void:
	var pending: Dictionary = _game.state.pending
	if not pending.has("advance"):
		return
	var model := _advance_model(pending)
	var plan: Dictionary = AdvanceUI.confirm_command(model)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "无法确认推进"))
		_render()
		return
	var key := str(model.get("key", ""))
	if AdvanceUI.is_closed(model):
		return
	var result := _dispatch(plan.command)
	if not result.ok:
		_notice = str(result.get("errorMessage", "推进失败"))
		_render()
		return
	AdvanceUI.close(model)
	_advance_closed_key = key
	_advance_state = {}
	_advance_ids = []
	_unit_id = ""
	_inspect_id = ""
	_action = ""
	_target = ""
	_attackers = []
	_march.clear()
	_apply(result, "")


func _decline_advance() -> void:
	var pending: Dictionary = _game.state.pending
	if not pending.has("advance"):
		return
	var model := _advance_model(pending)
	var plan: Dictionary = AdvanceUI.decline_command(model)
	if not bool(plan.get("ok", false)):
		_notice = str(plan.get("message", "当前不能放弃推进"))
		_render()
		return
	var key := str(model.get("key", ""))
	if AdvanceUI.is_closed(model):
		return
	var result := _dispatch(plan.command)
	if not result.ok:
		_notice = str(result.get("errorMessage", "放弃推进失败"))
		_render()
		return
	AdvanceUI.close(model)
	_advance_closed_key = key
	_advance_state = {}
	_advance_ids = []
	_unit_id = ""
	_inspect_id = ""
	_action = ""
	_target = ""
	_attackers = []
	_march.clear()
	_apply(result, "")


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
	selected = selected or _march.has(unit.id) or _moving().has(unit.id) or _setup_extra.has(unit.id)
	var library: Dictionary = _game.catalog.aircraft if unit.get("kind", "") == "aircraft" else _game.catalog.groundUnits
	var tile := _make_tile(unit, definition if not definition.is_empty() else library.get(unit.get("definitionId", ""), {}), selected)
	# 底栏右键随后会触发重绘并重建整排算子，先保存本次事件在桌面内的坐标。
	tile.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_tray_click = get_global_transform().affine_inverse() * tile.get_global_transform() * event.position)
	return tile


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


## 齿轮菜单条目：无存储能力的宿主不显示「存读档」空入口。
func _gear_items() -> Array:
	var items: Array = [{"label": "设置", "action": "view-settings"}, {"label": "表", "action": "tables"}]
	if _session != null and _session.has_save_storage():
		items.append({"label": "存读档", "action": "save-load"})
	items.append({"label": "退出对局", "action": "exit"})
	return items


func _build_save_layer() -> void:
	if _hud == null or _hud.workspace == null:
		return
	_save_layer = Control.new()
	_save_layer.name = "SaveLayer"
	_save_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_layer.visible = false
	_hud.workspace.add_child(_save_layer)
	_save_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_save_backdrop = ColorRect.new()
	_save_backdrop.color = Color(0, 0, 0, 0.55)
	_save_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_save_layer.add_child(_save_backdrop)
	_save_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_save_window = SaveUI.new_window()
	_save_window.name = "SaveWindow"
	_save_window.visible = false
	_save_window.close_requested.connect(_close_save_window)
	_save_layer.add_child(_save_window)
	_hud.workspace.resized.connect(_layout_save_window)


func _layout_save_window() -> void:
	if _save_window == null or _hud == null or _hud.workspace == null:
		return
	var view: Vector2 = _hud.workspace.size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var width := minf(540.0, maxf(320.0, view.x - 24.0))
	var height := minf(620.0, maxf(280.0, view.y - 24.0))
	_save_window.size = Vector2(width, height)
	_save_window.position = Vector2(maxf(0.0, (view.x - width) / 2.0),
		maxf(0.0, (view.y - height) / 2.0))


func _save_window_open() -> bool:
	return _save_layer != null and _save_layer.visible


func _open_save_window() -> bool:
	if _session == null or not _session.has_save_storage():
		return false
	if _save_layer == null or _save_window == null:
		return false
	_hud.close_menu()
	_close_context()
	_save_state = SaveUI.create(_save_context())
	_save_layer.visible = true
	_save_window.visible = true
	_render_save_window()
	return true


func _close_save_window() -> void:
	if _save_layer != null:
		_save_layer.visible = false
	if _save_window != null:
		_save_window.visible = false
	_save_state = {}


func _build_help_layer() -> void:
	if _hud == null or _hud.workspace == null:
		return
	_help_layer = Control.new()
	_help_layer.name = "HelpLayer"
	_help_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_layer.visible = false
	_hud.workspace.add_child(_help_layer)
	_help_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_backdrop = ColorRect.new()
	_help_backdrop.color = Color(0, 0, 0, 0.55)
	_help_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_layer.add_child(_help_backdrop)
	_help_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_window = HelpUI.new_window()
	_help_window.name = "HelpWindow"
	_help_window.visible = false
	_help_window.close_requested.connect(_close_help)
	_help_layer.add_child(_help_window)
	_hud.workspace.resized.connect(_layout_help_window)


func _layout_help_window() -> void:
	if _help_window == null or _hud == null or _hud.workspace == null:
		return
	var view: Vector2 = _hud.workspace.size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var width := minf(560.0, maxf(320.0, view.x - 24.0))
	var height := minf(620.0, maxf(280.0, view.y - 24.0))
	_help_window.size = Vector2(width, height)
	_help_window.position = Vector2(maxf(0.0, (view.x - width) / 2.0),
		maxf(0.0, (view.y - height) / 2.0))


func _help_window_open() -> bool:
	return _help_layer != null and _help_layer.visible


func _open_help() -> bool:
	if _help_layer == null or _help_window == null or _save_window_open():
		return false
	_hud.close_menu()
	_close_context()
	_help_state = HelpUI.create()
	HelpUI.open(_help_state)
	_help_layer.visible = true
	_help_window.visible = true
	HelpUI.render_window(_help_window, _help_state, {"close": _close_help})
	_layout_help_window()
	return true


func _close_help() -> void:
	if _help_layer != null:
		_help_layer.visible = false
	if _help_window != null:
		_help_window.visible = false
	_help_state = {}


func _toggle_help() -> void:
	if _help_window_open():
		_close_help()
	else:
		_open_help()


func _save_context() -> Dictionary:
	if _session == null:
		return {"storage": false, "canSave": false, "blocked": "noSession",
			"blockedText": "没有可保存的对局", "sessionPresent": false, "sessionLabel": "",
			"slot": {}, "lastAutosaveAt": 0, "versionRows": []}
	var status: Dictionary = _session.save_status()
	return {
		"storage": bool(status.get("storage", false)),
		"canSave": bool(status.get("canSave", false)),
		"blocked": str(status.get("reason", "")),
		"blockedText": str(status.get("message", "")),
		"sessionPresent": _game != null and not _game.is_setup_open(),
		"sessionLabel": _session.form_label(),
		"slot": _session.slot_summary(),
		"lastAutosaveAt": _session.last_autosave_at(),
		"versionRows": _session.save_version_rows(),
	}


func _save_host() -> Dictionary:
	return {"save": Callable(self, "_save_intent_save"), "load": Callable(self, "_save_intent_load"),
		"clear": Callable(self, "_save_intent_clear"), "refresh": Callable(self, "_save_context")}


func _render_save_window() -> void:
	if _save_window == null or _save_state.is_empty():
		return
	SaveUI.render_window(_save_window, _save_state, {
		"save": _save_action.bind("save"),
		"load": _save_action.bind("load"),
		"clear": _save_action.bind("clear"),
		"close": _close_save_window,
	})
	_layout_save_window()


func _save_action(action: String) -> void:
	if _save_state.is_empty():
		return
	var result: Dictionary = SaveUI.request(_save_state, action, _save_host())
	if action == "load" and bool(result.get("ok", false)):
		_apply_loaded_session()
		return
	_render_save_window()


func _save_intent_save() -> Dictionary:
	if _session == null:
		return {"ok": false, "errorCode": "noSessionToSave", "message": "没有可保存的对局"}
	var result: Dictionary = _session.save_slot()
	return {"ok": bool(result.get("ok", false)), "errorCode": str(result.get("errorCode", "")),
		"message": "已保存到槽" if bool(result.get("ok", false)) else str(result.get("errorMessage", "保存失败"))}


func _save_intent_load() -> Dictionary:
	if _session == null:
		return {"ok": false, "errorCode": "noSessionToSave", "message": "没有可读取的对局"}
	var result: Dictionary = _session.load_slot()
	return {"ok": bool(result.get("ok", false)), "errorCode": str(result.get("errorCode", "")),
		"message": "已从槽读档" if bool(result.get("ok", false)) else str(result.get("errorMessage", "读档被拒"))}


func _save_intent_clear() -> Dictionary:
	if _session == null:
		return {"ok": false, "errorCode": "storageUnavailable", "message": "本地存储不可用"}
	var result: Dictionary = _session.clear_slot()
	return {"ok": bool(result.get("ok", false)), "errorCode": str(result.get("errorCode", "")),
		"message": "存档槽已清空（当前对局未受影响）" if bool(result.get("ok", false)) \
			else str(result.get("errorMessage", "清空失败"))}


func _reset_after_load() -> void:
	_close_context()
	_close_help()
	_clear_rolls()
	_fog = {}
	_rail_sig = ""
	_briefing = false
	_unit_id = ""
	_selected_hex = ""
	_hover = ""
	_target = ""
	_action = ""
	_notice = ""
	_payment = []
	_payment_selected = ""
	_fuel_state = {}
	_tray_click = Vector2.ZERO
	_attackers = []
	_combat_pay = {"attacker": "", "defender": "", "defensePayments": [], "defenseInternal": []}
	_attack_internal = []
	_combat_defense_option = -1
	_combat_step = 0
	_combat_overrun = false
	_combat_terrain = ""
	_combat_attacker_terrains = {}
	_attack_lead = ""
	_declaring_defender = false
	_defend_lead = ""
	_combat_loss_key = ""
	_combat_loss = {"attacker": 0, "defender": 0}
	_combat_loss_touched = {}
	_supply_state = {}
	_retreat_state = {}
	_retreat_plan_signature = ""
	_retreat_plan_value = {}
	_inspect_id = ""
	_dump_blow_hex = ""
	_consolidate_keep = ""
	_result_step = 0
	_advance_ids = []
	_advance_state = {}
	_advance_closed_key = ""
	_setup_tab = "units"
	_setup_box_only = false
	_setup_unit = ""
	_setup_multi = false
	_setup_extra = []
	_march = []
	_hover_plan = {}
	_highlight_formation = ""
	_setup_actor = ""
	_move_group = []
	_last_auto_combat = ""
	_context_hex = ""
	_refit_hex = ""
	_refit_ids = []
	_refit_source = ""
	_refit_state = {}
	_box_units = []
	_reset_air_ui()
	_barrage_units = []
	_barrage_target = ""
	_barrage_preview = {}
	_barrage_source = ""
	_barrage_kind = "combat-units"
	_barrage_re = {}
	_barrage_shells = 0
	_barrage_alloc = {}
	_barrage_alloc_key = ""
	_arrival_index = -1
	_arrival_record = ""
	_arrival_pick = false
	_special_return = ""
	_frontal_hex = ""
	_frontal_choice = ""
	_rebuild_key = ""
	_rebuild_type = ""
	_rebuild_mode = "combat"
	_reinf_screen = {}
	_arrival_ui = {}
	_roll_ui = {}
	_slow_ui = {}
	_rebuild_ui = {}
	if _host != null:
		_host.clear_task_window()
	if _hud != null:
		_hud.close_menu()


func _apply_loaded_session() -> void:
	if _session == null:
		return
	_close_save_window()
	_game = _session.game()
	_reset_after_load()
	_starting_units = _game.state.units.duplicate(true)
	var manifest: Dictionary = _game.scenario.get("manifest", {}) if _game.scenario.get("manifest", {}) is Dictionary else {}
	_start_scenario = str(manifest.get("scenarioId", ""))
	_start_seed = int(_game.state.rng.seed)
	if _map != null:
		_map.configure(_game, _font)
	_notice = "已读档"
	_render()


func _capture(path: String) -> void:
	await get_tree().create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("smolensk screenshot: ", error)
	get_tree().quit(error)
