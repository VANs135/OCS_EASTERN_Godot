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
		int(_request.get("seed", 0)), Session.series_options_from_rules(optional), optional)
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
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	var flow := "第 %d 回合 · %s · %s" % [int(view.get("turn", 1)),
		_stage_label(str(view.get("phase", ""))), str(SIDE_LABELS.get(str(view.get("actor", "")), ""))]
	if str(state.get("outcome", "")) != "":
		flow = "第 %d 回合 · 对局结束" % int(view.get("turn", 1))
	elif bool(state.get("ended", false)):
		flow = "第 %d 回合 · 剧本结束" % int(view.get("turn", 1))
	_shell.update_footer(str(view.get("date", "")), flow, _message, "", "", true)


static func _match_finished(state: Dictionary) -> bool:
	return str(state.get("outcome", "")) != "" or bool(state.get("ended", false))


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


## 作品层可在掷骰声明前附带可选声明字段（如剧本一次性 DRM）；共享层只透传 kind 与上下文，不解释字段含义。
func roll_action_extras(kind: String, context: Dictionary = {}) -> Dictionary:
	if _plugin != null and _plugin.has_method("roll_action_extras"):
		var raw: Variant = _plugin.call("roll_action_extras", kind, context)
		if raw is Dictionary:
			return (raw as Dictionary).duplicate(true)
	return {}


func combat_roll_extras(context: Dictionary = {}) -> Dictionary:
	return roll_action_extras("combat", context)


func _roll_context(view: Dictionary, kind: String, hex: String, ids: Array) -> Dictionary:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	return {"kind": kind, "type": kind, "hex": hex, "ids": ids.duplicate(),
		"phase": str(view.get("phase", "")), "actor": str(view.get("actor", "")),
		"scenarioId": str(state.get("scenarioId", "")), "turn": int(state.get("turn", 0))}


func overrun_roll_action(entry: Dictionary, view: Dictionary) -> Dictionary:
	var ids: Array = entry.get("ids", []) if entry.get("ids") is Array else []
	var target := str(entry.get("target", ""))
	var action := {"type": "overrun-roll", "ids": ids, "hex": target,
		"attackerLead": str(entry.get("attackerLead", ids[0] if not ids.is_empty() else "")),
		"defenderLead": ""}
	return action.merged(roll_action_extras("overrun", _roll_context(view, "overrun", target, ids)), true)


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
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	if _match_finished(state):
		return
	match str(view.get("phase", "")):
		"opening-first":
			var row := add_row("开局先后")
			var actor := str(view.get("actor", ""))
			var other := "soviet" if actor == "axis" else "axis"
			add_button(row, "%s先行动" % str(SIDE_LABELS.get(actor, "")), func() -> void:
				send_action({"type": "choose-opening-first", "choice": "first"}))
			add_button(row, "%s先行动" % str(SIDE_LABELS.get(other, "")), func() -> void:
				send_action({"type": "choose-opening-first", "choice": "second"}))
		PhaseNames.AIRCRAFT_REFIT:
			_air_refit_controls(view)
			var row := add_row("阶段操作")
			add_button(row, "完成%s" % _stage_label(str(view.get("phase", ""))), func() -> void:
				send_action({"type": "complete-phase"}))
		PhaseNames.REINFORCEMENT:
			var row := add_row("阶段操作")
			add_button(row, "完成%s" % _stage_label(str(view.get("phase", ""))), func() -> void:
				send_action({"type": "complete-phase"}))
		PhaseNames.MOVEMENT:
			_movement_controls(view, "结束移动，进入补给")
			_mode_controls(view)
			_combat_controls(view)
			_common_controls(view, true)
		PhaseNames.SUPPLY:
			_supply_controls(view)
		PhaseNames.REACTION:
			_standard_pending_controls(view)
			_movement_controls(view, "结束反应，进入战斗")
			_mode_controls(view)
			_common_controls(view, false)
			_combat_controls(view)
			_barrage_controls(view)
		PhaseNames.COMBAT:
			_standard_pending_controls(view)
			if _pending_empty(view):
				var combat_end := add_row("阶段操作")
				add_button(combat_end, "结束战斗，进入进击", func() -> void:
					send_action({"type": "complete-phase"}))
			_combat_controls(view)
			_barrage_controls(view)
		PhaseNames.EXPLOITATION:
			_standard_pending_controls(view)
			_movement_controls(view, "结束进击，进入清理")
			_mode_controls(view)
			_common_controls(view, false)
			_combat_controls(view)
			_barrage_controls(view)
		PhaseNames.CLEANUP:
			_standard_pending_controls(view)
			var end_row := add_row("清理阶段")
			add_button(end_row, "结束清理，交接回合", func() -> void:
				send_action({"type": "complete-phase"}))
	_air_mission_controls(view)
	_consolidation_controls(view)
	_transport_controls(view)
	_breakdown_controls(view)
	_jansen_controls(view)


## 通规空军任务（菜单由 AirMissionActions.plan 给出，空菜单不渲染）。
func _air_mission_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var missions: Array = options.get("airMissions", []) if options.get("airMissions") is Array else []
	if missions.is_empty():
		return
	var row := add_row("空军任务")
	var pick := add_options(row, missions.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(row, "执行任务", func() -> void:
		if pick.selected < 0 or pick.selected >= missions.size():
			return
		var entry: Dictionary = missions[pick.selected]
		send_action({"type": "air-mission", "kind": str(entry.get("kind", "")),
			"aircraftIds": entry.get("aircraftIds", []), "target": str(entry.get("target", ""))}))


## 通规可选 4.2：编队供油选项由 L1 规划器给出，所有使用共享对局壳的作品共用。
func _jansen_controls(view: Dictionary) -> void:
	if str(view.get("phase", "")) != "movement":
		return
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var rows: Array = options.get("jansenFuel", []) if options.get("jansenFuel") is Array else []
	for raw_row: Variant in rows:
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = raw_row
		var sources: Array = row.get("sources", []) if row.get("sources") is Array else []
		if sources.is_empty():
			continue
		var labels: Array = []
		for raw_source: Variant in sources:
			if raw_source is Dictionary:
				var source: Dictionary = raw_source
				labels.append("%s · %dT" % [str(source.get("hex", "")), int(source.get("tokens", 0))])
		if labels.is_empty():
			continue
		var ui_row := add_row("4.2 编队加油 " + str(row.get("formation", "")))
		var pick := add_options(ui_row, labels)
		add_button(ui_row, "加油", func() -> void:
			if pick.selected < 0 or pick.selected >= sources.size() or not sources[pick.selected] is Dictionary:
				return
			send_action({"type": "fuel-formation-jansen", "formation": str(row.get("formation", "")),
				"source": str((sources[pick.selected] as Dictionary).get("id", ""))}))


## 通规运输点装载/卸载/合并/拆分（菜单由 TransportPointsActions 给出，空菜单不渲染）。
func _transport_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var rows: Array = options.get("transports", []) if options.get("transports") is Array else []
	if rows.is_empty():
		return
	var row := add_row("运输点")
	var pick := add_options(row, rows.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(row, "执行", func() -> void:
		if pick.selected < 0 or pick.selected >= rows.size():
			return
		var entry: Dictionary = rows[pick.selected]
		send_action({"type": str(entry.get("action", "")), "unitId": str(entry.get("unitId", ""))}))


## 通规 §20.0 拆分创建/阶段末吸收（菜单由 StandardPhaseActions 给出，空菜单不渲染）。
func _breakdown_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var rows: Array = options.get("breakdowns", []) if options.get("breakdowns") is Array else []
	if rows.is_empty():
		return
	var row := add_row("拆分/吸收")
	var pick := add_options(row, rows.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(row, "执行所选", func() -> void:
		if pick.selected < 0 or pick.selected >= rows.size():
			return
		var entry: Dictionary = rows[pick.selected]
		var action: Variant = entry.get("action", {})
		if action is Dictionary and not (action as Dictionary).is_empty():
			send_action((action as Dictionary).duplicate(true)))


## 通规 §13.9 整编（菜单由 ConsolidationActions 给出，空菜单不渲染）。
func _consolidation_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var rows: Array = options.get("consolidations", []) if options.get("consolidations") is Array else []
	if rows.is_empty():
		return
	var row := add_row("整编")
	var pick := add_options(row, rows.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(row, "执行整编", func() -> void:
		if pick.selected < 0 or pick.selected >= rows.size():
			return
		var entry: Dictionary = rows[pick.selected]
		send_action({"type": "consolidate", "keepId": str(entry.get("keepId", "")),
			"removeId": str(entry.get("removeId", "")), "deadIndex": int(entry.get("deadIndex", -1))}))


func _air_refit_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var refit: Array = options.get("airRefit", []) if options.get("airRefit") is Array else []
	if not refit.is_empty():
		var row := add_row("空军整备")
		var pick := add_options(row, refit.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(row, "整备所选", func() -> void:
			if pick.selected < 0 or pick.selected >= refit.size():
				return
			var entry: Dictionary = refit[pick.selected]
			var action := {"type": "air-refit", "aircraftIds": entry.get("aircraftIds", [])}
			if bool(entry.get("box", false)):
				action["box"] = true
			else:
				action["baseHex"] = str(entry.get("baseHex", ""))
			send_action(action))
	var plans: Array = options.get("airdropPlans", []) if options.get("airdropPlans") is Array else []
	for raw: Variant in plans:
		if not (raw is Dictionary):
			continue
		var plan: Dictionary = raw
		var plan_row := add_row("空投计划 %s → %s" % [
			str(plan.get("unitId", "")), str(plan.get("target", ""))])
		add_button(plan_row, "取消", func() -> void:
			send_action({"type": "airdrop-cancel", "unitId": str(plan.get("unitId", ""))}))
		add_button(plan_row, "推迟", func() -> void:
			send_action({"type": "airdrop-delay", "unitId": str(plan.get("unitId", ""))}))


## 通规外围动作（补给站销毁 / 工程兵筑垒与机场施工）；选项由 L1 规划器给出。
func _common_controls(view: Dictionary, include_work: bool) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var blows: Array = options.get("dumpBlows", []) if options.get("dumpBlows") is Array else []
	if not blows.is_empty():
		var blow_row := add_row("补给站销毁")
		var pick := add_options(blow_row, blows.map(func(entry: Dictionary) -> String:
			return "%s  %dT" % [str(entry.get("hex", "")), int(entry.get("tokens", 0))]))
		add_button(blow_row, "销毁所选", func() -> void:
			if pick.selected < 0 or pick.selected >= blows.size():
				return
			send_action({"type": "dump-blow", "dumpId": str(blows[pick.selected].get("id", ""))}))
	if not include_work:
		return
	var fuels: Array = options.get("fuelUnits", []) if options.get("fuelUnits") is Array else []
	var fuel_choices: Array = []
	for raw_fuel: Variant in fuels:
		if not (raw_fuel is Dictionary):
			continue
		var fuel_unit: Dictionary = raw_fuel
		for raw_source: Variant in fuel_unit.get("sources", []):
			if raw_source is Dictionary:
				fuel_choices.append({"unitId": str(fuel_unit.get("unitId", "")),
					"source": str((raw_source as Dictionary).get("id", "")),
					"label": "%s ← %s %s" % [str(fuel_unit.get("label", "")),
						str((raw_source as Dictionary).get("hex", "")),
						str((raw_source as Dictionary).get("id", ""))]})
	if not fuel_choices.is_empty():
		var fuel_row := add_row("单枚供油")
		var pick_fuel := add_options(fuel_row, fuel_choices.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(fuel_row, "供油", func() -> void:
			if pick_fuel.selected < 0 or pick_fuel.selected >= fuel_choices.size():
				return
			var entry: Dictionary = fuel_choices[pick_fuel.selected]
			send_action({"type": "fuel-unit", "unitId": str(entry.get("unitId", "")),
				"source": str(entry.get("source", ""))}))
	var work: Array = options.get("work", []) if options.get("work") is Array else []
	if work.is_empty():
		return
	var work_row := add_row("工程作业")
	var pick_work := add_options(work_row, work.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(work_row, "执行施工", func() -> void:
		if pick_work.selected < 0 or pick_work.selected >= work.size():
			return
		var entry: Dictionary = work[pick_work.selected]
		send_action({"type": str(entry.get("type", "")), "hex": str(entry.get("hex", "")),
			"operation": str(entry.get("operation", ""))}))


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


func _movement_controls(view: Dictionary, end_label := "结束移动，进入补给") -> void:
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
	var end_row := add_row("当前阶段")
	add_button(end_row, end_label, func() -> void:
		send_action({"type": "complete-phase"}))
	var history: Array = (view.get("state", {}) as Dictionary).get("groundMoves", [])
	if not history.is_empty() and history.back() is Dictionary:
		var last: Dictionary = history.back()
		if last.get("path") is Array:
			add_text("上一步   %s" % "  →  ".join(last.path), Style32.TEXT, 13)


## 翻面 / 预备释放：候选由通规 L1 standardOptions 给出，共享 UI 只渲染。
func _mode_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var flips: Array = options.get("flips", []) if options.get("flips") is Array else []
	if not flips.is_empty():
		var row := add_row("翻面（开拔前）")
		var pick := add_options(row, flips.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(row, "翻面", func() -> void:
			if pick.selected < 0 or pick.selected >= flips.size():
				return
			send_action({"type": "flip-mode", "unitId": str(flips[pick.selected].get("unitId", ""))}))
	var releases: Array = options.get("reserveReleases", []) if options.get("reserveReleases") is Array else []
	if not releases.is_empty():
		var row2 := add_row("预备释放")
		var pick2 := add_options(row2, releases.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(row2, "解除预备", func() -> void:
			if pick2.selected < 0 or pick2.selected >= releases.size():
				return
			send_action({"type": "reserve-release",
				"unitId": str(releases[pick2.selected].get("unitId", ""))}))


## 通规窗口：战斗/突袭预览、掷骰、战果结算、撤退路线、推进、炮击损失分配。
func _standard_pending_controls(view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	var preview: Dictionary = state.get("combatPreview", {}) if state.get("combatPreview") is Dictionary else {}
	if not preview.is_empty():
		var ids: Array = preview.get("ids", [])
		var hex := str(preview.get("hex", ""))
		add_text("战斗预览 %s · 攻 %s · 守 %s · %s" % [hex,
			_show_number(preview.get("attack", 0)), _show_number(preview.get("defense", 0)),
			str(preview.get("category", ""))], Style32.TEXT, 14)
		var sources: Array = preview.get("attackSources", []) if preview.get("attackSources") is Array else []
		var source_ids: Array = [""]
		var source_labels: Array = ["不选补给源"]
		for raw_source: Variant in sources:
			if raw_source is Dictionary:
				source_ids.append(str(raw_source.get("id", "")))
				source_labels.append("%s · 余 %dT" % [str(raw_source.get("hex", "")),
					int(raw_source.get("tokens", 0))])
		var row := add_row("攻方补给")
		var options := add_options(row, source_labels)
		add_button(row, "掷骰结算战斗", func() -> void:
			var index := options.selected
			var source := str(source_ids[index]) if index >= 0 and index < source_ids.size() else ""
			send_action({"type": "combat-roll", "ids": ids, "hex": hex, "attackSp": source,
				"defenseSp": "", "attackerLead": str(ids[0]) if not ids.is_empty() else "",
				"defenderLead": ""}.merged(combat_roll_extras(
					_roll_context(view, "combat", hex, ids)), true)))
	var pending: Dictionary = state.get("pending", {}) if state.get("pending") is Dictionary else {}
	if pending.is_empty():
		return
	var kind := str(pending.get("kind", ""))
	if kind == "retreat":
		add_text("撤退：%s @ %s" % [str(pending.get("unitId", "")), str(pending.get("hex", ""))],
			Style32.TEXT, 14)
		var routes: Array = pending.get("routes", []) if pending.get("routes") is Array else []
		var labels: Array = []
		for raw_route: Variant in routes:
			labels.append(" → ".join(raw_route) if raw_route is Array else str(raw_route))
		if not labels.is_empty():
			var row := add_row("撤退路线")
			var options := add_options(row, labels)
			add_button(row, "按此路线撤退", func() -> void:
				var index := options.selected
				if index >= 0 and index < routes.size():
					send_action({"type": "combat-retreat", "path": routes[index]}))
		return
	if pending.has("advance"):
		var advance: Array = pending.get("advance", []) if pending.get("advance") is Array else []
		var row := add_row("战后推进 %s" % str(pending.get("hex", "")))
		var labels: Array = []
		var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
		for raw_id: Variant in advance:
			var unit: Dictionary = units.get(str(raw_id), {})
			labels.append("%s · %s" % [str(unit.get("hex", "")), str(unit.get("ref", raw_id))])
		if not labels.is_empty():
			var options := add_options(row, labels)
			add_button(row, "推进选中单位", func() -> void:
				var index := options.selected
				if index >= 0 and index < advance.size():
					send_action({"type": "combat-advance", "ids": [str(advance[index])]}))
		add_button(row, "放弃推进", func() -> void:
			send_action({"type": "combat-advance", "ids": []}))
		return
	if kind == "barrage-losses":
		var target := str(pending.get("target", ""))
		var owner := str(pending.get("side", ""))
		var required := int(pending.get("required", 0))
		add_text("炮击损失 %s · 需 %d 步（%s 分配）" % [target, required,
			str(SIDE_LABELS.get(owner, owner))], Style32.TEXT, 14)
		var spins := {}
		for unit: Dictionary in _units_at(state, target, owner):
			if not unit.get("combat", false):
				continue
			var unit_id := str(unit.get("id", ""))
			var spin_row := add_row("%s（%d 步）" % [str(unit.get("ref", unit_id)),
				int(unit.get("steps", 1))])
			var spin := SpinBox.new()
			spin.min_value = 0
			spin.max_value = maxi(0, int(unit.get("steps", 1)))
			spin.step = 1
			spin.custom_minimum_size.x = 84
			spin_row.add_child(spin)
			spins[unit_id] = spin
		var apply_row := add_row("损失分配")
		add_button(apply_row, "确认炮击损失", func() -> void:
			var allocations: Array = []
			for unit_id: Variant in spins:
				var steps := int((spins[unit_id] as SpinBox).value)
				if steps > 0:
					allocations.append({"unitId": str(unit_id), "steps": steps})
			send_action({"type": "barrage-allocate", "allocations": allocations}))
		return
	if pending.has("attacker") and pending.has("defender"):
		var attacker: Dictionary = pending.get("attacker", {})
		var defender: Dictionary = pending.get("defender", {})
		add_text("战果 %s · 攻损 %d · 守损 %d" % [str(pending.get("code", "")),
			int(attacker.get("totalLosses", 0)), int(defender.get("totalLosses", 0))],
			Style32.TEXT, 14)
		var row := add_row("战果结算")
		var attacker_choice := _spin(row, "攻方选项损", 0, maxi(0, int(attacker.get("option", 0))))
		var defender_choice := _spin(row, "守方选项损", 0, maxi(0, int(defender.get("option", 0))))
		add_button(row, "应用战果", func() -> void:
			send_action({"type": "combat-settle", "attackingLosses": int(attacker_choice.value),
				"defendingLosses": int(defender_choice.value), "chooseRetreat": true}))


## 地面战斗/突袭：候选对由通规 L1 standardOptions 给出，共享 UI 不判规则。
func _combat_controls(view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var combats: Array = options.get("combats", []) if options.get("combats") is Array else []
	if not combats.is_empty():
		var combat_row := add_row("地面战斗")
		var pick_combat := add_options(combat_row, combats.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(combat_row, "战斗预览", func() -> void:
			if pick_combat.selected < 0 or pick_combat.selected >= combats.size():
				return
			var entry: Dictionary = combats[pick_combat.selected]
			send_action({"type": "combat-preview", "ids": entry.get("ids", []),
				"hex": str(entry.get("target", "")), "defenseSupplied": false}))
	var overruns: Array = options.get("overruns", []) if options.get("overruns") is Array else []
	if not overruns.is_empty():
		var overrun_row := add_row("突袭")
		var pick_overrun := add_options(overrun_row, overruns.map(func(entry: Dictionary) -> String:
			return str(entry.get("label", ""))))
		add_button(overrun_row, "突袭", func() -> void:
			if pick_overrun.selected < 0 or pick_overrun.selected >= overruns.size():
				return
			var entry: Dictionary = overruns[pick_overrun.selected]
			send_action(overrun_roll_action(entry, view)))


## 炮击：候选由 L1 preview 给出，共享 UI 只渲染并回传预览/开火。
func _barrage_controls(view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	if state.get("barragePreview") is Dictionary and not (state.barragePreview as Dictionary).is_empty():
		var bp: Dictionary = state.barragePreview
		add_text("炮击预览 %s · 强度 %s · 需 %dT" % [str(bp.get("target", "")),
			_show_number(bp.get("strength", 0)), int(bp.get("cost", 0))], Style32.TEXT, 14)
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var barrages: Array = options.get("barrages", []) if options.get("barrages") is Array else []
	if barrages.is_empty():
		return
	var row := add_row("炮击")
	var pick := add_options(row, barrages.map(func(entry: Dictionary) -> String:
		return str(entry.get("label", ""))))
	add_button(row, "炮击预览", func() -> void:
		if pick.selected < 0 or pick.selected >= barrages.size():
			return
		var entry: Dictionary = barrages[pick.selected]
		send_action({"type": "barrage-preview",
			"unitIds": _barrage_entry_ids(entry),
			"hex": str(entry.get("target", ""))}))
	add_button(row, "炮击开火", func() -> void:
		if pick.selected < 0 or pick.selected >= barrages.size():
			return
		var entry: Dictionary = barrages[pick.selected]
		send_action({"type": "barrage-fire",
			"unitIds": _barrage_entry_ids(entry),
			"hex": str(entry.get("target", "")),
			"deferLosses": true}))


func _barrage_entry_ids(entry: Dictionary) -> Array:
	var raw: Variant = entry.get("unitIds", null)
	if raw is Array and not (raw as Array).is_empty():
		return (raw as Array).duplicate()
	var unit_id := str(entry.get("unitId", ""))
	if unit_id == "":
		return []
	return [unit_id]


func _pending_empty(view: Dictionary) -> bool:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	var pending: Variant = state.get("pending", {})
	return not (pending is Dictionary) or (pending as Dictionary).is_empty()


func _units_at(state: Dictionary, hex: String, side: String) -> Array:
	var result: Array = []
	for raw_id: Variant in state.get("units", {}):
		var value: Variant = state.units[raw_id]
		if value is Dictionary and str(value.get("hex", "")) == hex \
				and str(value.get("side", "")) == side:
			result.append(value)
	return result


func _spin(row: Container, title: String, min_value: int, max_value: int) -> SpinBox:
	row.add_child(Style32.label(title, Style32.TEXT, 13))
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = 1
	spin.custom_minimum_size.x = 72
	row.add_child(spin)
	return spin


func _show_number(value: Variant) -> String:
	if value is float or value is int:
		var number := float(value)
		if absf(number - round(number)) < 0.001:
			return str(int(round(number)))
		return "%.1f" % number
	return str(value)


## 供探针与测试读取的只读入口。
func session() -> RefCounted:
	return _session


func board_view() -> Control:
	return _board


func shell_view() -> Control:
	return _shell


func l2_panel() -> Control:
	return _l2_panel