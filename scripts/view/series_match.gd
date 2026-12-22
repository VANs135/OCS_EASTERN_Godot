extends Control

## 通规集共享正式对局场景：读开局请求、开系列会话、挂共享壳与六角格盘面、挂 L2 专规面板。
## 作品差异只经 `works/<work>/view/match_ui.gd` 注入（盘面模型 + 初设控件）；本文件不认作品名、不判规则。

const Session := preload("res://scripts/session/series_session.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const BoardView := preload("res://scripts/view/series_match_board.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const L2Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const PLUGIN_PATH := "res://works/%s/view/match_ui.gd"
const SIDE_LABELS := {"axis": "轴心", "soviet": "苏军"}
const STAGE_LABELS := {
	"setup": "初设", "opening-first": "选择先手", "aircraft-refit": "空军整备",
	"reinforcement": "增援与补员", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理",
}

var _session: RefCounted
var _shell: Control
var _board: Control
var _l2_panel: Control
var _plugin: Script
var _request: Dictionary = {}
var _title := ""
var _message := ""
var _l2_profile: Dictionary = {}
var _has_l2 := false
var _built := false
var request_override: Dictionary = {}


func _ready() -> void:
	if _built:
		return
	_built = true
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Arial"])
	theme = Style32.create_theme(font)
	var background := ColorRect.new()
	background.color = Style32.BACK
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_request = request_override.duplicate(true) if not request_override.is_empty() \
		else OpeningRequest.from_app_state(get_node_or_null("/root/AppState"))
	_title = str(_request.get("title", ""))
	resized.connect(_on_resized)
	_board = BoardView.new()
	_board.name = "SharedBoard"
	_shell = Shell.new()
	_shell.name = "SharedShell"
	add_child(_shell)
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.build(_board, {"band": _band_entries(), "gearItems": [{"label": "退出对局", "action": "exit"}]})
	_shell.requested.connect(_on_shell_action)
	_open_session()
	_render()


func _open_session() -> void:
	var work_id := str(_request.get("workId", ""))
	var scenario_id := str(_request.get("scenarioId", ""))
	if work_id.is_empty() or scenario_id.is_empty():
		_message = "缺少开局请求"
		return
	if work_id.contains("/") or work_id.contains("\\") or work_id.contains(".."):
		_message = "作品键无效"
		return
	var plugin_path := PLUGIN_PATH % work_id
	if ResourceLoader.exists(plugin_path):
		_plugin = load(plugin_path)
	var optional: Array = _request.get("optionalRules", []) if _request.get("optionalRules") is Array else []
	var opened: Dictionary = Session.open(work_id, scenario_id,
		int(_request.get("seed", 0)), Session.series_options_from_rules(optional))
	if not opened.ok:
		_message = str(opened.get("errorMessage", "无法打开对局"))
		return
	_session = opened.value
	_ensure_l2_panel()


func _ensure_l2_panel() -> void:
	if _session == null or not _session.has_method("l2_view"):
		return
	var projected: Dictionary = _session.l2_view()
	_has_l2 = _l2_has_content(projected)
	if not _has_l2:
		return
	_l2_profile = _session.l2_profile()
	if _l2_panel == null:
		_l2_panel = L2Panel.new()
		_l2_panel.name = "SeriesL2"
		add_child(_l2_panel)
		_l2_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_l2_panel.offset_left = -L2Panel.PANEL_WIDTH
		_l2_panel.offset_right = 0
		_l2_panel.action_requested.connect(_on_l2_action)
		_l2_panel.place_below(float(Style32.TOP_HEIGHT) + 6.0, 8.0)
	_l2_panel.set_l2(_l2_profile, projected)


static func _l2_has_content(projected: Dictionary) -> bool:
	if projected.is_empty():
		return false
	for module_id: String in L2Contract.MODULE_ORDER:
		if not L2Contract.module_enabled(projected, module_id):
			continue
		if L2Panel.module_has_content(module_id, L2Contract.module_model(projected, module_id)):
			return true
	return false


func _band_entries() -> Array:
	var entries: Array = [
		{"kind": "back", "label": "返回", "action": "back"},
		{"kind": "divider"},
	]
	if _session != null:
		var view: Dictionary = _session.view()
		entries.append({"kind": "tab", "title": str(view.get("date", "")),
			"subtitle": _stage_label(str(view.get("phase", ""))), "selected": true,
			"action": "phase", "width": 68})
		entries.append({"kind": "divider"})
	if _has_l2:
		entries.append({"kind": "tab", "title": "专规", "subtitle": "东线", "action": "toggle-l2", "width": 44})
	entries.append({"kind": "spacer"})
	entries.append({"kind": "settings"})
	return entries


func _render() -> void:
	if _session == null:
		_shell.update_footer("", "", _message, "", "", true)
		return
	var view: Dictionary = _session.view()
	_ensure_l2_panel()
	_shell.rebuild_band(_band_entries())
	if _plugin != null and _plugin.has_method("board_model"):
		var model: Variant = _plugin.call("board_model", view)
		if model is Dictionary:
			_board.set_model(model)
	_update_footer(view)
	_render_panel(view)


func _update_footer(view: Dictionary) -> void:
	var flow := "第 %d 回合 · %s · %s" % [int(view.get("turn", 1)),
		_stage_label(str(view.get("phase", ""))), str(SIDE_LABELS.get(str(view.get("actor", "")), ""))]
	_shell.update_footer(str(view.get("date", "")), flow, _message, "", "", true)


func _render_panel(view: Dictionary) -> void:
	_shell.reset_drawer(true, "dock")
	_shell.title.text = _title
	_shell.tag.text = "%s · %s" % [str(view.get("date", "")), _stage_label(str(view.get("phase", "")))]
	if _plugin == null or not _plugin.has_method("fill"):
		_shell.drawer.visible = false
		_shell.finish_drawer()
		return
	_plugin.call("fill", self, view)
	_shell.finish_drawer()
	if _shell.content.get_child_count() == 0 and _shell.actions.get_child_count() == 0:
		_shell.drawer.visible = false


func _stage_label(phase: String) -> String:
	return str(STAGE_LABELS.get(phase, phase))


func _on_resized() -> void:
	if _shell != null and _shell.drawer != null and _shell.drawer.visible:
		_shell.position_drawer("dock")


func _on_shell_action(action: String) -> void:
	match action:
		"back", "exit":
			get_tree().change_scene_to_file("res://menu.tscn")
		"minus":
			_board.zoom_by(1.0 / 1.15)
		"plus":
			_board.zoom_by(1.15)
		"fit":
			_board.fit_view()
		"close":
			_shell.drawer.hide()
		"settings":
			_shell.show_gear_menu()
		"toggle-l2":
			if _l2_panel != null:
				_l2_panel.visible = not _l2_panel.visible
				if _l2_panel.visible:
					_l2_panel.move_to_front()


func _on_l2_action(action: Dictionary) -> void:
	if action.is_empty() or _session == null:
		return
	_send(action)


## ── 作品层（L3）插件宿主 API ────────────────────────────────────────────────
func content() -> VBoxContainer:
	return _shell.content


func add_text(value: String, color: Color = Style32.TEXT, font_size: int = 16) -> Label:
	var label := Style32.label(value, color, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shell.content.add_child(label)
	return label


func add_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_shell.content.add_child(row)
	row.add_child(Style32.label(title, Style32.TEXT, 14))
	return row


func add_options(row: Container, values: Array, initial := "") -> OptionButton:
	var options := OptionButton.new()
	options.custom_minimum_size.y = 34
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(options)
	for value: String in values:
		options.add_item(value)
	var selected := values.find(initial)
	if selected >= 0:
		options.select(selected)
	return options


func add_button(row: Container, title: String, apply: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 34
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(apply)
	row.add_child(button)
	return button


func send_action(action: Dictionary) -> void:
	_send(action)


func plan_movement(unit_id: String) -> Dictionary:
	if _session == null:
		return {"ok": false, "errorMessage": "对局尚未打开"}
	return _session.dispatch({"kind": "plan-movement", "unitId": unit_id})


func _send(action: Dictionary) -> void:
	if _session == null:
		return
	var result: Dictionary = _session.dispatch({"kind": "command", "action": action,
		"revision": _session.revision()})
	if not result.ok:
		_message = str(result.get("errorMessage", "操作被拒绝"))
		_render()
		return
	_message = ""
	_render()


## ── 通规阶段交互（所有东线作品共用）────────────────────────────────────────
func add_setup_confirm() -> void:
	var row := add_row("布设")
	add_button(row, "确认本方布设", func() -> void:
		send_action({"type": "confirm-setup"}))


func standard_controls(view: Dictionary) -> void:
	match str(view.get("phase", "")):
		"opening-first":
			var row := add_row("开局先后")
			var actor := str(view.get("actor", ""))
			var other := "soviet" if actor == "axis" else "axis"
			add_button(row, "%s先行动" % str(SIDE_LABELS.get(actor, "")), func() -> void:
				send_action({"type": "choose-opening-first", "choice": "first"}))
			add_button(row, "%s先行动" % str(SIDE_LABELS.get(other, "")), func() -> void:
				send_action({"type": "choose-opening-first", "choice": "second"}))
		PhaseNames.AIRCRAFT_REFIT, PhaseNames.REINFORCEMENT:
			var row := add_row("阶段操作")
			add_button(row, "完成%s" % _stage_label(str(view.get("phase", ""))), func() -> void:
				send_action({"type": "complete-phase"}))
		PhaseNames.MOVEMENT:
			_movement_controls(view)
		PhaseNames.SUPPLY:
			_supply_controls(view)


func _supply_controls(view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	var summary: Dictionary = state.get("supplySummary", {}) if state.get("supplySummary") is Dictionary else {}
	if summary.is_empty():
		return
	var assess: Dictionary = summary.get("assess", {}) if summary.get("assess") is Dictionary else {}
	add_text("补给：在补给 %d · 可由补给源供养 %d · 断补 %d" % [
		int(assess.get("inSupply", 0)), int(assess.get("canEat", 0)),
		int(assess.get("outOfSupply", 0))], Style32.DIM, 13)
	var recovery: Array = summary.get("recovery", []) if summary.get("recovery") is Array else []
	if not recovery.is_empty():
		var level_labels := {"low": "Low", "exhausted": "Exhausted"}
		for raw_duty: Variant in recovery:
			if raw_duty is Dictionary:
				var duty: Dictionary = raw_duty
				add_text("%s @ %s · %s · 需 %dT" % [str(duty.get("name", duty.get("unitId", ""))),
					str(duty.get("hex", "")), str(level_labels.get(str(duty.get("level", "")),
					str(duty.get("level", "")))), int(duty.get("fullCost", 0))], Style32.TEXT, 13)
		var recover_row := add_row("储备恢复")
		add_button(recover_row, "结算储备恢复", func() -> void:
			send_action({"type": "supply-recover"}))
	var groups: Array = summary.get("groups", []) if summary.get("groups") is Array else []
	for raw_group: Variant in groups:
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		var hex := str(group.get("hex", ""))
		var unit_ids: Array = group.get("unitIds", []) if group.get("unitIds") is Array else []
		var row := add_row("%s · %d 单位 · 需 %dT" % [hex, unit_ids.size(), int(group.get("cost", 0))])
		var payments: Array = group.get("payments", []) if group.get("payments") is Array else []
		if payments.is_empty():
			add_button(row, "掷断补骰", func() -> void:
				send_action({"type": "supply-choose", "hex": hex, "source": ""}))
		else:
			var display: Array = ["按断补表掷骰"]
			var source_ids: Array = [""]
			for raw_payment: Variant in payments:
				if not raw_payment is Dictionary:
					continue
				var payment: Dictionary = raw_payment
				display.append("%s · 余 %dT · 需 %dT" % [str(payment.get("hex", "")),
					int(payment.get("tokens", 0)), int(payment.get("cost", 0))])
				source_ids.append(str(payment.get("id", "")))
			var options := add_options(row, display)
			add_button(row, "处理该堆", func() -> void:
				var index := options.selected
				var source := str(source_ids[index]) if index >= 0 and index < source_ids.size() else ""
				send_action({"type": "supply-choose", "hex": hex, "source": source}))
	var pending: Dictionary = summary.get("pending", {}) if summary.get("pending") is Dictionary else {}
	if not pending.is_empty():
		var dice_text := ""
		var dice: Array = pending.get("dice", []) if pending.get("dice") is Array else []
		for raw_die: Variant in dice:
			if not dice_text.is_empty():
				dice_text += "·"
			dice_text += str(raw_die)
		add_text("断补损耗 %s · 骰 %s · 需 %d 步" % [str(pending.get("hex", "")), dice_text,
			int(pending.get("losses", 0))], Style32.TEXT, 14)
		var unit_rows: Array = pending.get("units", []) if pending.get("units") is Array else []
		var spins := {}
		for raw_unit: Variant in unit_rows:
			if not raw_unit is Dictionary:
				continue
			var piece: Dictionary = raw_unit
			var unit_id := str(piece.get("id", ""))
			var spin_row := add_row("%s（%d 步）" % [str(piece.get("name", unit_id)), int(piece.get("steps", 0))])
			var spin := SpinBox.new()
			spin.min_value = 0
			spin.max_value = maxi(0, int(piece.get("steps", 0)))
			spin.step = 1
			spin.value = 0
			spin.custom_minimum_size.x = 84
			spin_row.add_child(spin)
			spins[unit_id] = spin
		var assign_row := add_row("步损分配")
		add_button(assign_row, "确认分配", func() -> void:
			var losses := {}
			for unit_id: Variant in spins:
				losses[str(unit_id)] = int((spins[unit_id] as SpinBox).value)
			send_action({"type": "supply-assign", "losses": losses}))
	var forage: Array = summary.get("forage", []) if summary.get("forage") is Array else []
	for raw_choice: Variant in forage:
		if not raw_choice is Dictionary:
			continue
		var choice: Dictionary = raw_choice
		var hq_id := str(choice.get("hqId", ""))
		var unit_ids: Array = choice.get("unitIds", []) if choice.get("unitIds") is Array else []
		var forage_row := add_row("%s · %s" % [str(choice.get("name", hq_id)), str(choice.get("hex", ""))])
		add_button(forage_row, "花 1 缓存供 %d 单位" % unit_ids.size(), func() -> void:
			send_action({"type": "supply-forage", "hqId": hq_id}))
	if bool(summary.get("canClose", false)):
		var end_row := add_row("补给阶段")
		add_button(end_row, "结束补给，进入反应", func() -> void:
			send_action({"type": "complete-phase"}))


func _movement_controls(view: Dictionary) -> void:
	var units: Array = view.get("movementUnits", [])
	if not units.is_empty():
		var unit_row := add_row("地面单位")
		var unit := add_options(unit_row, units.map(func(piece: Dictionary) -> String:
			return "%s   %s" % [piece.hex, piece.ref]))
		var target_row := add_row("目的地")
		var target := add_options(target_row, [])
		var path := add_text("", Style32.DIM, 13)
		var moves := {}
		var show_path := func(index: int) -> void:
			if target.item_count == 0 or index < 0 or index >= target.item_count:
				return
			var hex := target.get_item_text(index)
			path.text = "  →  ".join(moves.paths[hex]) + "   %.2f MP" % moves.costs[hex]
		var preview := func(index: int) -> void:
			target.clear()
			if index < 0 or index >= units.size():
				return
			var planned: Dictionary = plan_movement(str(units[index].id))
			path.text = "" if planned.ok else str(planned.get("errorMessage", "该单位目前没有可用目的地"))
			if planned.ok:
				moves.assign(planned.value)
				var hexes: Array = moves.paths.keys()
				hexes.sort()
				for hex: String in hexes:
					target.add_item(hex)
				if target.item_count > 0:
					target.select(0)
					show_path.call(0)
		unit.item_selected.connect(preview)
		target.item_selected.connect(show_path)
		add_button(target_row, "确认该单位移动", func() -> void:
			if unit.selected >= 0 and target.selected >= 0:
				send_action({"type": "move-ground", "unitId": units[unit.selected].id,
					"target": target.get_item_text(target.selected)}))
		preview.call(0)
	var end_row := add_row("移动阶段")
	add_button(end_row, "结束移动，进入补给", func() -> void:
		send_action({"type": "complete-phase"}))
	var history: Array = (view.get("state", {}) as Dictionary).get("groundMoves", [])
	if not history.is_empty() and history.back() is Dictionary:
		var last: Dictionary = history.back()
		if last.get("path") is Array:
			add_text("上一步   %s" % "  →  ".join(last.path), Style32.TEXT, 13)


## 供探针与测试读取的只读入口。
func session() -> RefCounted:
	return _session


func board_view() -> Control:
	return _board


func shell_view() -> Control:
	return _shell


func l2_panel() -> Control:
	return _l2_panel