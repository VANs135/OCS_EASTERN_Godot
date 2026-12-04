extends Control

## 通过剧本选择页进入的开局布设窗口；所有变动通过 SeriesSession 确认。
const Session := preload("res://scripts/session/series_session.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const Style := preload("res://works/smolensk/view/v32_theme.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")

const SIDE := {"axis": "轴心", "soviet": "苏军"}
const STAGE := {"setup": "初设", "opening-first": "选择先手", "aircraft-refit": "空军整备",
	"reinforcement": "增援与补员", "movement": "移动"}

var _session: RefCounted
var _details: VBoxContainer
var _top: Label
var _message: Label


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Arial"])
	theme = Style.create_theme(font)
	var background := ColorRect.new()
	background.color = Style.BACK
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := Style.margin(24, 16, 14)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	_button(header, "返回剧本", func() -> void: get_tree().change_scene_to_file("res://menu.tscn"))
	var request := OpeningRequest.from_app_state(get_node_or_null("/root/AppState"))
	header.add_child(Style.label(str(request.get("title", "开局试跑")), Style.TITLE, 22))
	_top = Style.label("", Style.DIM, 15)
	layout.add_child(_top)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 9)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_details)
	_message = Style.label("", Style.ALERT, 15)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_message)
	var opened := Session.open(str(request.get("workId", "")), str(request.get("scenarioId", "")),
		int(request.get("seed", 0)))
	if not opened.ok:
		_message.text = opened.errorMessage
		return
	_session = opened.value
	_render()


func _render() -> void:
	for child: Node in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	var view: Dictionary = _session.view()
	var state: Dictionary = view.state
	var side: String = view.actor
	_top.text = "%s   第 %d 回合   %s   %s" % [view.date, view.turn, SIDE.get(side, ""), STAGE.get(view.phase, "")]
	match str(view.phase):
		"setup":
			if view.session == "tfb":
				_tfb(state, side)
			else:
				_crimea(state, side)
			_button(_details, "确认本方布设", _send.bind({"type": "confirm-setup"}))
		"opening-first":
			_button(_details, "轴心先行动", _send.bind({"type": "choose-opening-first", "choice": "first"}))
			_button(_details, "苏军先行动", _send.bind({"type": "choose-opening-first", "choice": "second"}))
		Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT:
			_button(_details, "完成%s" % STAGE[view.phase], _send.bind({"type": "complete-phase"}))
		Phase.MOVEMENT:
			_details.add_child(Style.label("开局试跑完成，已到达首个移动阶段。", Style.TITLE, 18))


func _tfb(state: Dictionary, side: String) -> void:
	for draw: Dictionary in state.openingAlertDraws:
		_details.add_child(Style.label("%s   %s" % [draw.hex, draw.item], Style.TEXT, 16))
	if side == "axis" and not state.openingAlerts.is_empty():
		_button(_details, "抽取初设预警单位", _send.bind({"type": "draw-opening-alert"}))
	if side == "soviet":
		for hex: String in state.partisanTracks:
			var row := _row("游击队小径  " + hex)
			var target := _options(row, state.trackTargets[hex], state.partisanTracks[hex])
			_button(row, "设置朝向", func() -> void:
				_send({"type": "orient-partisan-track", "hex": hex, "target": target.get_item_text(target.selected)}))


func _crimea(state: Dictionary, side: String) -> void:
	var pending: Array = state.pendingPlacements.values().filter(func(piece: Dictionary) -> bool: return piece.side == side)
	if not pending.is_empty():
		var bases: Array = state.openingAirbases.keys().filter(
			func(hex: String) -> bool: return state.openingAirbases[hex].side == side)
		var row := _row("待部署飞机  %d 架" % pending.size())
		var plane := _options(row, pending.map(func(piece: Dictionary) -> String: return piece.ref))
		var base := _options(row, bases)
		_button(row, "部署至机场", func() -> void:
			_send({"type": "base-opening-aircraft", "unitId": pending[plane.selected].id,
				"hex": base.get_item_text(base.selected)}))
	var remaining := int(state.openingSupply.get(side, 0))
	if remaining > 0:
		var row := _row("待布设补给  %d SP" % remaining)
		var site := LineEdit.new()
		site.placeholder_text = "Map F 格号"
		site.custom_minimum_size.x = 120
		row.add_child(site)
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = remaining
		amount.value = remaining
		amount.suffix = " SP"
		row.add_child(amount)
		_button(row, "放置补给", func() -> void:
			_send({"type": "place-opening-supply", "hex": site.text, "sp": int(amount.value)}))


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_details.add_child(row)
	row.add_child(Style.label(title, Style.TEXT, 16))
	return row


func _options(row: Container, values: Array, initial := "") -> OptionButton:
	var options := OptionButton.new()
	options.custom_minimum_size.y = 42
	row.add_child(options)
	for value: String in values:
		options.add_item(value)
	var selected := values.find(initial)
	if selected >= 0:
		options.select(selected)
	return options


func _button(row: Container, title: String, apply: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(apply)
	row.add_child(button)


func _send(action: Dictionary) -> void:
	var result: Dictionary = _session.dispatch({"kind": "command", "revision": _session.revision(), "action": action})
	_message.text = "" if result.ok else result.errorMessage
	if result.ok:
		_render()
