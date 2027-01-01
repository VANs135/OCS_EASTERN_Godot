extends Control

## 联动作品（L3 合并初设）的盘面视图宿主。
## 只读 `merged_projection.gd` 的 UiView 投影，并把「推进阶段 / 结束整回合 / 存档 / 读档」回传给
## 合并层与联动会话层；本文件不判规则、不改盘面状态。
## 界面骨架走通用壳 `series_ui/series_shell.gd`（顶栏带 + 地图视口 + 右侧抽屉 + 底行 + 设置菜单）与共享
## 六角格盘面 `series_match_board.gd`，符合《东线方案》§7-26「通用壳 + 专规控件」；联动自己的东西只做
## 一块常驻专规面板 `_panel` 挂进 `_shell.content`（有状态面板只 add_child 一次，重投影只改文本与显隐，
## 不走 `reset_drawer`，免得把面板清掉）；盘面专规模块走 L2 共享面板 `series_l2_panel.gd`，由顶栏
## 「专规」页签开关，只读渲染投影里的 `modules`。
## 入口由 `data/catalog/works.json` 的剧本 scene 指向，剧本键只从开局请求与作品登记读取，不写字面。

const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const Linked := preload("res://scripts/session/linked_campaigns.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedView := preload("res://works/linked-campaigns/view/merged_projection.gd")
const BoardModel := preload("res://works/linked-campaigns/view/merged_board_model.gd")
const BoardView := preload("res://scripts/view/series_match_board.gd")
const ActionPanel := preload("res://scripts/view/linked_action_panel.gd")
const ArrivalPanel := preload("res://scripts/view/linked_arrival_panel.gd")
const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")
const L2Contract := preload("res://scripts/view/series_l2_ui/series_l2_contract.gd")
const Style := preload("res://scripts/view/series_ui/series_theme.gd")
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")

const REGISTRY_PATH := "res://works/%s/scenarios/registry.json"
const BACK_SCENE := "res://menu.tscn"
const STACK_LIMIT := 80
const SIDE_SHORT := {"soviet": "苏", "axis": "德"}
## 合并层 `historyLog` 的事件名（写入侧共 31 种）逐条给中文标签，另留 `arrival` 旧名兼容；
## 缺项回落原键，避免把内部事件名直接端给玩家。
const EVENT_LABELS := {
	"phase-end": "阶段结束", "side-end": "换手", "terminal": "终局", "arrival": "到达",
	"turn-begin": "回合开始", "game-over": "对局结束", "arrivals": "到达窗口",
	"arrival-settle": "到达落位", "move": "移动", "unit-move": "单位移动",
	"hex-control": "控制变更", "overstack": "超堆叠", "overstack-eliminate": "超堆叠消灭",
	"fuel": "单枚供油", "fuel-formation": "编队油", "fuel-headquarters": "司令部购油",
	"fuel-headquarters-deliver": "司令部投送", "bulk-fuel-release": "批量油收回",
	"barrage-use": "炮击", "dead-pile": "入死堆", "withdraw": "撤编",
	"west-exit": "西线撤出", "supply-roll": "补给掷骰", "special-replacement": "特殊补员",
	"port-work": "港口作业", "sealift": "海运", "partisan-activate": "游击队启用",
	"front-posture": "方面军姿态", "front-boundary-shift": "方面军边界",
	"ur-aux-place": "苏军辅助落位", "ur-aux-remove": "苏军辅助移除", "ur-destroyed": "苏军辅助被毁",
}

var _game: Dictionary = {}
var _map_id := ""
var _opening_id := ""
var _scenario_id := ""
var _work_id := ""
var _title_text := ""
var _header: Dictionary = {}

var _shell: Control
var _l2_panel: Control
var _has_l2 := false
var _panel: VBoxContainer
var _cursor: Label
var _summary: Label
var _weather: Label
var _board: Label
var _map: Control
var _board_fitted := false
var _stack_label: Label
var _log_label: Label
var _message: Label
var _phase_btn: Button
var _turn_btn: Button
var _save_btn: Button
var _load_btn: Button
var _actions: VBoxContainer
var _arrivals: VBoxContainer


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Arial"])
	theme = Style.create_theme(font)
	var background := ColorRect.new()
	background.color = Style.BACK
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 六角格盘面（#236）：合并地图的世界格按 `center_px` 画成矢量格，叠扫描底图与算子印面；
	# 盘面自己带拖拽与滚轮缩放，宿主只给模型。
	_map = BoardView.new()
	_map.name = "LinkedBoard"
	_shell = Shell.new()
	_shell.name = "SharedShell"
	add_child(_shell)
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.build(_map, {"band": _band_entries(), "gearItems": [
		{"label": "存档", "action": "save"},
		{"label": "读档", "action": "load"},
		{"label": "退出对局", "action": "exit"},
	]})
	_shell.requested.connect(_on_shell_action)
	_build_panel()
	_shell.finish_drawer()
	resized.connect(_on_resized)
	_shell.workspace.resized.connect(_reposition_dock)
	_open()


## 联动专规面板：一块常驻 VBox 挂进通用壳抽屉的 `content`。
## 抽屉 `content`/`actions` 会被 `reset_drawer` 清空，所以本面板只在装配时 add_child 一次，
## 之后重投影只改文本、按钮可用性与子面板显隐。
func _build_panel() -> void:
	_panel = VBoxContainer.new()
	_panel.name = "LinkedPanel"
	_panel.add_theme_constant_override("separation", 8)
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shell.content.add_child(_panel)
	_cursor = Style.label("", Style.DIM, 14)
	_cursor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_cursor)
	_summary = Style.label("正在装配合并初设…", Style.TEXT, 14)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_summary)
	_weather = Style.label("", Style.DIM, 13)
	_weather.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_weather)
	_board = Style.label("", Style.DIM, 13)
	_board.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_board)
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	_panel.add_child(save_row)
	_save_btn = Style.button("存档", _save, false)
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(_save_btn)
	_load_btn = Style.button("读档", _load_save, false)
	_load_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(_load_btn)
	_panel.add_child(Style.divider())
	_phase_btn = Style.button("推进阶段", _advance_phase, true)
	_panel.add_child(_phase_btn)
	_turn_btn = Style.button("结束整回合", _end_turn, false)
	_panel.add_child(_turn_btn)
	_message = Style.label("", Style.ALERT, 14)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_message)

	# 到达面板（#229）：增援阶段才显示，落点候选由合并层给；结算原地改 `_game`，所以直接重投影。
	_arrivals = ArrivalPanel.new()
	_panel.add_child(_arrivals)
	_arrivals.settled.connect(_on_arrival_settled)
	_arrivals.notice.connect(_on_action_notice)

	# 行动面板：走子、供油与战斗链（#228 起）。面板自己按行动方判可用性，宿主只转交结果。
	_actions = ActionPanel.new()
	_panel.add_child(_actions)
	_actions.submitted.connect(_on_action_submitted)
	_actions.notice.connect(_on_action_notice)

	_panel.add_child(Style.divider())
	_panel.add_child(Style.label("盘面堆叠", Style.TEXT, 14))
	_stack_label = Style.label("", Style.TEXT, 13)
	_stack_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_stack_label)
	_panel.add_child(Style.label("最近事件", Style.TEXT, 14))
	_log_label = Style.label("", Style.MUTED, 12)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_log_label)


## 顶栏声明式条目：返回 / 日期+阶段页签 / 设置。盘面缩放（缩小·全图·放大）由壳自带按钮回传。
func _band_entries() -> Array:
	var entries: Array = [
		{"kind": "back", "label": "返回", "action": "back"},
		{"kind": "divider"},
	]
	if not _header.is_empty():
		entries.append({"kind": "tab", "title": str(_header.get("date", "")),
			"subtitle": str(_header.get("phaseLabel", "")), "selected": true,
			"action": "phase", "width": 68})
		entries.append({"kind": "divider"})
		if _has_l2:
			entries.append({"kind": "tab", "title": "专规", "subtitle": "联动",
				"action": "toggle-l2", "width": 44})
	entries.append({"kind": "spacer"})
	entries.append({"kind": "settings"})
	return entries


## L2 专规面板（#234）：投影里有内容才挂右上角浮窗（与共享对局同一个 series_l2_panel），
## 只读展示合并盘面的天气/胜负、预备队盒、离图机池与补给堆；没有可执行动作。
func _ensure_l2_panel(view: Dictionary) -> void:
	_has_l2 = _l2_has_content(view)
	if not _has_l2:
		if _l2_panel != null:
			_l2_panel.visible = false
		return
	if _l2_panel == null:
		_l2_panel = L2Panel.new()
		_l2_panel.name = "LinkedL2"
		add_child(_l2_panel)
		_l2_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_l2_panel.offset_left = -L2Panel.PANEL_WIDTH
		_l2_panel.offset_right = 0
		_l2_panel.action_requested.connect(_on_l2_action)
		_l2_panel.place_below(float(Style.TOP_HEIGHT) + 6.0, 8.0)
	_l2_panel.set_l2({}, view)


static func _l2_has_content(projected: Dictionary) -> bool:
	if projected.is_empty():
		return false
	for module_id: String in L2Contract.MODULE_ORDER:
		if not L2Contract.module_enabled(projected, module_id):
			continue
		if L2Panel.module_has_content(module_id, L2Contract.module_model(projected, module_id)):
			return true
	return false


func _on_l2_action(_action: Dictionary) -> void:
	# 本轮专规模块只读展示；面板若回传动作，如实提示动作链尚未接入。
	_set_message("专规面板当前只读，动作链尚未接入。")


func _on_resized() -> void:
	_reposition_dock.call_deferred()


## 抽屉贴边按壳的工作区尺寸算；视图刚挂上树时工作区还是 0 尺寸，必须等布局落定再摆一次。
func _reposition_dock() -> void:
	if _shell != null and _shell.drawer != null and _shell.drawer.visible:
		_shell.position_drawer("dock")


## 壳回传的动作：只认通用动作（返回/退出/缩放/收起/设置）与顶栏日期页签的展开；联动自身动作走面板按钮。
func _on_shell_action(action: String) -> void:
	match action:
		"back", "exit":
			_back()
		"minus":
			_map.zoom_by(1.0 / 1.15)
		"plus":
			_map.zoom_by(1.15)
		"fit":
			_map.fit_view()
		"close":
			_shell.drawer.hide()
		"phase":
			# 抽屉是联动唯一的操作面：点 × 只是临时收起，点顶栏日期+阶段页签再展开。
			_show_drawer()
		"toggle-l2":
			if _l2_panel != null:
				_l2_panel.visible = not _l2_panel.visible
				if _l2_panel.visible:
					_l2_panel.move_to_front()
		"settings":
			_shell.show_gear_menu()
		"save":
			_save()
		"load":
			_load_save()


## 展开抽屉并按当前工作区尺寸重算贴边（隐藏期间窗口可能已改大小）。
func _show_drawer() -> void:
	if _shell == null or _shell.drawer == null:
		return
	_shell.drawer.visible = true
	_shell.position_drawer("dock")


func _back() -> void:
	get_tree().change_scene_to_file(BACK_SCENE)


## 从开局请求进入合并初设：作品与剧本先过目录校验，联动设置索引从作品登记读，
## 装配失败（缺快照、缺取费表、缺算子色表）原样显示后端给出的拒绝原因。
func _open() -> void:
	var request := OpeningRequest.from_app_state(get_node_or_null("/root/AppState"))
	_scenario_id = str(request.get("scenarioId", ""))
	if _scenario_id.is_empty():
		_fail("没有开局请求：请从剧本选择页进入。")
		return
	var entry := WorksCatalog.scenario(_scenario_id)
	if entry.is_empty():
		_fail("剧本 %s 不在作品目录里。" % _scenario_id)
		return
	if str(entry.get("status", "")) == "locked":
		_fail("剧本 %s 尚未开放入口。" % _scenario_id)
		return
	_work_id = str(entry.get("workId", ""))
	_title_text = "%s · %s" % [str(entry.get("workTitle", "")), str(entry.get("title", ""))]
	var resume_slot := str(request.get("resumePath", ""))
	if not resume_slot.is_empty():
		var loaded := Linked.load_slot(resume_slot, int(request.get("seed", 0)))
		if not loaded.ok:
			_fail(str(loaded.get("errorMessage", "联动续档失败")))
			return
		_game = loaded.value
		_map_id = str(_game.get("mapId", ""))
		_opening_id = str(_game.get("openingId", ""))
		_message.text = ""
		_render()
		return
	var ref := _opening_ref(_work_id, _scenario_id)
	if ref.is_empty():
		_fail("作品登记里没有这个剧本的联动设置索引。")
		return
	_map_id = str(ref.get("mapId", ""))
	_opening_id = str(ref.get("openingId", ""))
	if _map_id.is_empty() or _opening_id.is_empty():
		_fail("作品登记里没有这个剧本的联动设置索引。")
		return
	var opened := Linked.open_merged(_map_id, _opening_id, int(request.get("seed", 0)))
	if not opened.ok:
		_fail(str(opened.get("errorMessage", "联动初设装配失败")))
		return
	_game = opened.value
	_message.text = ""
	_render()


## 作品登记（`scenarios/registry.json`）里的联动设置索引：mapId / openingId 只在这里读，
## 视图不认联动地图组名，换地图组或换开局日期都不需要改本文件。
func _opening_ref(work_id: String, scenario_id: String) -> Dictionary:
	if work_id.is_empty() or work_id.contains("/") or work_id.contains("\\") or work_id.contains(".."):
		return {}
	var loaded := JsonFile.read(REGISTRY_PATH % work_id)
	if not loaded.ok:
		return {}
	var document: Variant = loaded.value.document
	if not document is Dictionary:
		return {}
	var rows: Variant = (document as Dictionary).get("scenarios", [])
	if not rows is Array:
		return {}
	for raw: Variant in (rows as Array):
		if not raw is Dictionary:
			continue
		if str((raw as Dictionary).get("scenarioId", "")) != scenario_id:
			continue
		return {"mapId": str((raw as Dictionary).get("mapId", "")),
			"openingId": str((raw as Dictionary).get("openingId", ""))}
	return {}


func _fail(message: String) -> void:
	_message.text = message
	_summary.text = ""
	_cursor.text = ""
	_header = {}
	_has_l2 = false
	if _l2_panel != null:
		_l2_panel.visible = false
	_shell.rebuild_band(_band_entries())
	_map.set_model({})
	_shell.title.text = _title_text if _title_text != "" else "联动初设"
	_shell.tag.text = ""
	_shell.update_footer("", "", _message.text, "", "", true)
	_shell.drawer.visible = true
	_shell.position_drawer("dock")
	_phase_btn.disabled = true
	_turn_btn.disabled = true
	_save_btn.disabled = true
	_load_btn.disabled = true


func _render() -> void:
	if _game.is_empty():
		return
	var view := MergedView.project(_game)
	var header: Dictionary = view.get("header", {}) if view.get("header") is Dictionary else {}
	_header = header
	var over := bool(header.get("over", false))
	_ensure_l2_panel(view)
	_shell.rebuild_band(_band_entries())
	_cursor.text = "%s    第 %d / %d 回合    %s · 行动方 %s" % [
		str(header.get("date", "")), int(header.get("turn", 1)), int(header.get("turns", 0)),
		str(header.get("phaseLabel", "")), str(header.get("actorLabel", ""))]
	_summary.text = _summary_text(header, view)
	_weather.text = _weather_text(view.get("weather", {}))
	_board.text = _board_text(view)
	_stack_label.text = _stack_text(view.get("stacks", []), view.get("boxes", {}))
	_log_label.text = _log_text(view.get("log", []))
	_phase_btn.text = "推进阶段（%s）" % str(header.get("actorLabel", ""))
	if over:
		_phase_btn.disabled = true
		_turn_btn.disabled = true
		var outcome: Variant = header.get("outcome", {})
		var status := str((outcome as Dictionary).get("status", "")) if outcome is Dictionary else ""
		_summary.text += "\n\n对局已结束%s" % ("：" + status if status != "" else "。")
	else:
		_phase_btn.disabled = false
		_turn_btn.disabled = false
	_shell.title.text = _title_text if _title_text != "" else "联动初设"
	_shell.tag.text = "第 %d / %d 回合 · 行动方 %s" % [
		int(header.get("turn", 1)), int(header.get("turns", 0)), str(header.get("actorLabel", ""))]
	_refresh_footer()
	_shell.drawer.visible = true
	_shell.position_drawer("dock")
	_arrivals.bind(_game)
	# 增援阶段先做到达（移动只能在该阶段之后的移动阶段操作，行动区此刻列不出东西）；
	# 两块面板互斥显示，抽屉里不用翻就能看完当前该做的事。
	_actions.visible = str(_game.get("phase", "")) != Phase.REINFORCEMENT
	_actions.bind(_game)
	var model := BoardModel.build(_game, view)
	_map.set_model(model, _board_fitted)
	# 首次装配把镜头拉近到能辨认算子的倍率，并对准本方算子重心；之后重投影保留玩家自己调过的缩放与平移。
	# 不对准时 9 月 26 日苏军都在 TTW 北沿，镜头停在盘心就只看见空地。
	if not _board_fitted and int(_map.call("hex_count")) > 0:
		_map.call("zoom_by", 4.0)
		var anchor := _unit_anchor(model)
		if anchor != Vector2.ZERO:
			_map.call("focus_on", anchor)
		_board_fitted = true


## 盘上算子重心（`center_px` 坐标）。算子是初设摆上去的，按它开场比按几何中心靠谱。
func _unit_anchor(model: Dictionary) -> Vector2:
	var positions := {}
	for raw: Variant in model.get("hexes", []):
		if raw is Dictionary:
			var row: Dictionary = raw
			positions[str(row.get("id", ""))] = Vector2(float(row.get("x", 0.0)), float(row.get("y", 0.0)))
	var sum := Vector2.ZERO
	var count := 0
	for raw: Variant in model.get("units", []):
		if raw is Dictionary:
			var key := str((raw as Dictionary).get("hex", ""))
			if positions.has(key):
				sum += positions[key] as Vector2
				count += 1
	if count == 0:
		return Vector2.ZERO
	return sum / float(count)


## 到达面板结算成功：`settle_arrivals` 是原地改 `_game`，所以只重投影、不写回状态。
func _on_arrival_settled(value: Variant) -> void:
	var log: Dictionary = value if value is Dictionary else {}
	_message.text = "到达已结算：%s · %d 件" % [str(log.get("channel", "")), int(log.get("applied", 0))]
	_render()


## 行动面板提交成功：写回盘面并整屏重投影（含面板复位到「待选」）。
func _on_action_submitted(value: Variant) -> void:
	_adopt_state(value)
	var notice := ""
	if value is Dictionary and (value as Dictionary).get("notice") is String:
		notice = str((value as Dictionary).get("notice", ""))
	_message.text = notice
	_render()


func _on_action_notice(text: String) -> void:
	_set_message(text)


func _summary_text(header: Dictionary, view: Dictionary) -> String:
	var lines: Array = []
	lines.append("首方 %s · 终局回合 %d" % [_side_label(str(header.get("firstSide", ""))),
		int(header.get("terminalTurn", 0))])
	var arrivals: Dictionary = view.get("arrivals", {}) if view.get("arrivals") is Dictionary else {}
	var blocks_count := (arrivals.get("blocks", []) as Array).size() if arrivals.get("blocks") is Array else 0
	if bool(arrivals.get("active", false)):
		lines.append("本阶段到达待办 %d 块 / %d 条" % [blocks_count, int(arrivals.get("entries", 0))])
	else:
		lines.append("本阶段没有到达窗口")
	lines.append("单位 上场 %d / 盒内 %d / 未落位 %d" % [
		int(_game.get("placedUnitCount", 0)), int(_game.get("boxedUnitCount", 0)),
		int(_game.get("unplacedUnitCount", 0))])
	lines.append("飞机 %d 架 · 空军池 %d · 标记 %d 枚" % [
		(_game.get("aircraft", {}) as Dictionary).size() if _game.get("aircraft") is Dictionary else 0,
		(_game.get("airPool", []) as Array).size() if _game.get("airPool") is Array else 0,
		(_game.get("markers", []) as Array).size() if _game.get("markers") is Array else 0])
	return "\n".join(lines)


func _weather_text(weather: Variant) -> String:
	if not weather is Dictionary or (weather as Dictionary).is_empty():
		return "天气：未解析"
	var lines: Array = []
	for key: Variant in (weather as Dictionary).keys():
		var row: Variant = (weather as Dictionary)[key]
		if not row is Dictionary:
			continue
		lines.append("%s：%s / %s" % [str((row as Dictionary).get("work", key)),
			str((row as Dictionary).get("groundLabel", "")), str((row as Dictionary).get("flightLabel", ""))])
	return "天气（按地图组）\n" + "\n".join(lines)


func _board_text(view: Dictionary) -> String:
	var control: Dictionary = view.get("control", {}) if view.get("control") is Dictionary else {}
	var by_side: Dictionary = control.get("bySide", {}) if control.get("bySide") is Dictionary else {}
	var boxes: Dictionary = view.get("boxes", {}) if view.get("boxes") is Dictionary else {}
	var orphans: Dictionary = boxes.get("orphans", {}) if boxes.get("orphans") is Dictionary else {}
	var lines: Array = []
	lines.append("控制记账 %d 格（苏 %d / 德 %d / 其他 %d）" % [
		int(control.get("tracked", 0)), int(by_side.get("soviet", 0)), int(by_side.get("axis", 0)),
		int(by_side.get("other", 0))])
	lines.append("空军基地 %d 处 · 死堆 %d · 已撤编 %d" % [
		(view.get("airbases", []) as Array).size() if view.get("airbases") is Array else 0,
		int(boxes.get("deadPile", 0)), int(boxes.get("withdrawn", 0))])
	var orphan_count := int(orphans.get("units", 0)) + int(orphans.get("air", 0)) + int(orphans.get("markers", 0))
	if orphan_count > 0:
		lines.append("不在封版地图格内的条目 %d（未静默丢弃）" % orphan_count)
	return "\n".join(lines)


func _stack_text(stacks: Variant, boxes: Dictionary) -> String:
	if not stacks is Array or (stacks as Array).is_empty():
		return "盘面没有在位的算子。"
	var lines: Array = []
	var shown := 0
	for raw: Variant in (stacks as Array):
		if shown >= STACK_LIMIT:
			break
		var stack: Dictionary = raw
		var parts: Array = []
		var counts := {}
		for unit: Variant in (stack.get("units", []) as Array):
			var side := str((unit as Dictionary).get("side", ""))
			counts[side] = int(counts.get(side, 0)) + 1
		for side: String in ["soviet", "axis"]:
			if int(counts.get(side, 0)) > 0:
				parts.append("%s地面 %d" % [SIDE_SHORT.get(side, side), int(counts.get(side, 0))])
		if (stack.get("air", []) as Array).size() > 0:
			parts.append("飞机 %d" % (stack.get("air", []) as Array).size())
		if (stack.get("markers", []) as Array).size() > 0:
			parts.append("标记 %d" % (stack.get("markers", []) as Array).size())
		lines.append("%s    %s" % [str(stack.get("hex", "")), " · ".join(parts)])
		shown += 1
	var total := (stacks as Array).size()
	if total > shown:
		lines.append("……另有 %d 格未列出（全部格仍参与判定）" % (total - shown))
	var rvgk: Variant = boxes.get("rvgk", {})
	if rvgk is Dictionary and not (rvgk as Dictionary).is_empty():
		var boxes_text: Array = []
		for key: Variant in (rvgk as Dictionary).keys():
			boxes_text.append("%s %d 枚" % [str(key), int((rvgk as Dictionary)[key])])
		lines.append("RVGK 盒：" + " · ".join(boxes_text))
	return "\n".join(lines)


func _log_text(log: Variant) -> String:
	if not log is Array or (log as Array).is_empty():
		return "本局还没有事件。"
	var lines: Array = []
	for raw: Variant in (log as Array):
		var row: Dictionary = raw
		var event := str(row.get("event", ""))
		lines.append("第 %d 回合  %s" % [int(row.get("turn", 0)), str(EVENT_LABELS.get(event, event))])
	return "\n".join(lines)


## 底行（日期 / 阶段·行动方 / 提示 / 锁推进）按当前投影重刷；只改文本，不碰壳骨架。
func _refresh_footer() -> void:
	if _shell == null:
		return
	_shell.update_footer(str(_header.get("date", "")),
		"%s · %s" % [str(_header.get("phaseLabel", "")), str(_header.get("actorLabel", ""))],
		_message.text, "", "", true)


## 写提示并同步底行提示条（不触发重投影的拒绝 / 存档回执走这里）。
func _set_message(text: String) -> void:
	_message.text = text
	_refresh_footer()


func _side_label(side: String) -> String:
	return str(MergedView.SIDE_LABELS.get(side, side))


func _weather_cb() -> Callable:
	return _weather_step


## 跨回合推进的天气回调：联动会话层的天气只按地图组解析，本文件只转交。
func _weather_step(state: Dictionary, date: String) -> Dictionary:
	return Linked.next_weather(state, date)


func _advance_phase() -> void:
	if _game.is_empty():
		return
	var actor := MergedCampaign.phase_actor(_game)
	if actor == "":
		_set_message("当前阶段没有合法行动方，不能推进。")
		return
	# 走合并层动作入口而不是直接 `end_phase`：阶段末的 §4.8a 日志、清理阶段的批量油收回、
	# 以及「有挂起结算未作答不得推进」的闸门都在 `complete_phase` 里。
	var result := MergedMovement.complete_phase(_game, actor, _weather_cb())
	if not result.ok:
		_set_message(str(result.get("errorMessage", "推进被拒绝")))
		return
	_adopt_state(result.value)
	_message.text = ""
	_render()


## 后端两种返回形状都要认：阶段推进回 `{kind, state, ...}`，整回合推进回状态本身
## （第二方清理阶段走副本时只靠返回值写回原地状态）。不认形状就会静默停在旧盘面。
func _adopt_state(value: Variant) -> void:
	if not value is Dictionary:
		return
	var box: Dictionary = value
	if box.get("state") is Dictionary:
		_game = box.state
	elif box.get("cursor") is Dictionary:
		_game = box


func _end_turn() -> void:
	if _game.is_empty():
		return
	var result := MergedCampaign.end_player_turn(_game, _weather_cb())
	if not result.ok:
		_set_message(str(result.get("errorMessage", "结束回合被拒绝")))
		return
	_adopt_state(result.value)
	_message.text = ""
	_render()


func _slot() -> String:
	return "%s-%s" % [_map_id, _opening_id]


func _save() -> void:
	if _game.is_empty():
		return
	var saved := Linked.save_slot(_game, _slot())
	if not saved.ok:
		_set_message(str(saved.get("errorMessage", "存档失败")))
		return
	_set_message("已存档：%s（%d 字节）" % [_slot(), int(saved.value.get("bytes", 0))])


func _load_save() -> void:
	if _map_id.is_empty() or _opening_id.is_empty():
		return
	var loaded := Linked.load_slot(_slot(), 0)
	if not loaded.ok:
		_set_message(str(loaded.get("errorMessage", "读档失败")))
		return
	_game = loaded.value
	_message.text = ""
	_render()
