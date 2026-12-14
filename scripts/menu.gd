extends Control

## 正式客户端入口：主页面 → 模式 → 剧本选择。规则与盘面仍由 Node 引擎提供。
## 本页只负责入口、模式/剧本元数据和桥接状态，不复制任何规则判定。

const NativeStore := preload("res://scripts/session/native_store.gd")
const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")

const ACCENT := Color(0.84, 0.65, 0.28)
const ACCENT_SOFT := Color(0.84, 0.65, 0.28, 0.16)
const BG := Color(0.030, 0.045, 0.055)
const PANEL := Color(0.055, 0.085, 0.105, 0.94)
const PANEL_RAISED := Color(0.070, 0.105, 0.125, 0.96)
const TEXT := Color(0.900, 0.875, 0.790)
const MUTED := Color(0.520, 0.610, 0.660)
const DIM := Color(0.360, 0.440, 0.490)
const GOOD := Color(0.500, 0.780, 0.500)
const WARN := Color(0.900, 0.680, 0.330)

const MODES := [
	{
		"id": "solo",
		"title": "单机 SOLO",
		"subtitle": "本地热座 / 单人推演",
		"desc": "在一台机器上控制双方，适合规则检查、初设核对、地图与算子验收。",
		"badge": "本地可用",
		"available": true,
	},
	{
		"id": "pvp",
		"title": "联机 PVP",
		"subtitle": "1v1 远程对局",
		"desc": "两名玩家各控一方，通过房间席位与裁判端交换动作；当前网络协议尚未接入。",
		"badge": "协议待接",
		"available": false,
	},
	{
		"id": "pvp-multi",
		"title": "联机多人 PVP",
		"subtitle": "多席位 / 团队对抗",
		"desc": "按方面军、集团军群或阵营拆分席位，支持多人同局；当前服务端席位尚未接入。",
		"badge": "协议待接",
		"available": false,
	},
	{
		"id": "pve",
		"title": "单机 PVE",
		"subtitle": "单人 vs AI",
		"desc": "玩家控制一方，由 AI 接管另一方；当前 AI 入口尚未接入，仅保留模式位置。",
		"badge": "AI 待接",
		"available": false,
	},
	{
		"id": "pve-online",
		"title": "联机 PVE",
		"subtitle": "多人协作 vs AI",
		"desc": "多名玩家共享同一方，由 AI 控制对手；网络席位与 AI 入口均待接入。",
		"badge": "协议 / AI 待接",
		"available": false,
	},
]

## 开局前的可选规则：勾选随开局请求进入对局，进入后不再提供启用入口。
## 21.2 / HR-7 是通规可选（第三冬专规 4.5 推荐），4.1–4.4 是专规 4.0 整节可选。
const OPTIONAL_RULES := [
	{"id": "21.2", "title": "21.2 比例损失", "desc": "多军力单位按当前军力比例折算战斗值，替代 9.11d 的减半。"},
	{"id": "HR-7", "title": "HR-7 炮兵因子", "desc": "炮兵可少打轰炸因子，按实际因子计列位与补给费。"},
	{"id": "4.1", "title": "4.1 玛格丽特行动", "desc": "58 装甲军可选批次进场（仅 01/02/03/05 有对应兵力），苏军另记 2 VP。"},
	{"id": "4.2", "title": "4.2 Jansen 整编队加油", "desc": "1T 编队可整队加一次油。"},
	{"id": "4.3", "title": "4.3 第聂伯河桥头堡", "desc": "苏军每回合 6 个步兵 RE 的桥头堡容量，跨伏尔加级按 All。"},
	{"id": "4.4", "title": "4.4 山地单位 AR+1", "desc": "山地单位在山地格行动值 +1。"},
]

class Backdrop:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.028, 0.042, 0.052))
		# 战术地图底纹：稀疏网格 + 等高线弧，不抢正文。
		for x in range(0, int(w) + 80, 80):
			draw_line(Vector2(x, 0), Vector2(x, h), Color(0.46, 0.58, 0.62, 0.035), 1.0)
		for y in range(0, int(h) + 80, 80):
			draw_line(Vector2(0, y), Vector2(w, y), Color(0.46, 0.58, 0.62, 0.035), 1.0)
		for radius in [210.0, 360.0, 530.0]:
			draw_arc(Vector2(w * 0.24, h * 0.58), radius, 0.0, TAU, 96, Color(0.84, 0.65, 0.28, 0.05), 1.0)
		draw_rect(Rect2(0, 0, w, 4), Color(0.84, 0.65, 0.28, 0.45))
		draw_rect(Rect2(0, h - 2, w, 2), Color(0.84, 0.65, 0.28, 0.12))


var _page_root: Control
var _selected_mode := 0
var _selected_scenario := 0
var _current_page := "home"
var _mode_rows: Array[PanelContainer] = []
var _scenario_rows: Array[PanelContainer] = []
var _home_detail: VBoxContainer
var _scenario_detail: VBoxContainer
var _works: Array = []
var _scenarios: Array = []
var _catalog_error := ""
## 勾选状态跨页面保留：进入剧本页再回来，已选的规则不丢。
var _optional_rules := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	var backdrop := Backdrop.new()
	add_child(backdrop)
	_page_root = Control.new()
	_page_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_page_root)
	var state := get_node_or_null("/root/AppState")
	_load_catalog()
	if state != null:
		_selected_mode = _mode_index(str(state.mode_id))
		var stored := OpeningRequest.from_app_state(state)
		_selected_scenario = _scenario_index(stored.get("scenarioId", "08-korsun-pocket"))
		for rule: Variant in stored.get("optionalRules", []):
			_optional_rules[str(rule)] = true
	# 仅用于截图/检查：godot --path ... -- --scenarios --capture=E:/...
	var start_scenarios := false
	var start_options := false
	var start_saves := false
	var capture_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--scenarios":
			start_scenarios = true
		elif arg == "--options":
			start_options = true
		elif arg == "--saves":
			start_saves = true
		elif arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
	if start_saves:
		_show_saves()
	elif start_options:
		_show_options()
	elif start_scenarios:
		_show_scenarios()
	else:
		_show_home()
	if capture_path != "":
		await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
		var image := get_viewport().get_texture().get_image()
		var error := image.save_png(capture_path)
		print("menu capture: ", capture_path, " err=", error)
		get_tree().quit()


func _load_catalog() -> void:
	var loaded := WorksCatalog.entries()
	if not loaded.ok:
		_catalog_error = str(loaded.get("errorMessage", "作品目录不可用"))
		return
	_works = loaded.value.works
	_scenarios = loaded.value.scenarios
	if not _scenarios.is_empty():
		_selected_scenario = clampi(_selected_scenario, 0, _scenarios.size() - 1)


func _make_theme() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Arial"])
	var next := Theme.new()
	next.default_font = font
	next.default_font_size = 16
	return next


func _mode_index(id: String) -> int:
	for index in MODES.size():
		if str(MODES[index].id) == id:
			return index
	return 0


func _scenario_index(id: Variant) -> int:
	var key := str(id)
	for index in _scenarios.size():
		if str((_scenarios[index] as Dictionary).get("scenarioId", "")) == key:
			return index
	for index in _scenarios.size():
		if str((_scenarios[index] as Dictionary).get("scenarioId", "")) == "08-korsun-pocket":
			return index
	return 0


func _scenario_for_save(name: String) -> Dictionary:
	for entry: Dictionary in _scenarios:
		if str(entry.get("save", "")).trim_prefix("user://") == name:
			return entry
	return {}


func _clear_page() -> void:
	for child in _page_root.get_children():
		child.queue_free()


func _show_home() -> void:
	_current_page = "home"
	_clear_page()
	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", 48)
	page.add_theme_constant_override("margin_right", 48)
	page.add_theme_constant_override("margin_top", 36)
	page.add_theme_constant_override("margin_bottom", 32)
	_page_root.add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	page.add_child(column)

	column.add_child(_topbar("EASTERN OCS", "WORK CATALOG · 作品入口", "主页面", false))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 26)
	column.add_child(body)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(680, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	var hit := _label("GAME MODE / 游戏模式", 11, ACCENT)
	left.add_child(hit)
	var title := _label("选择作战入口", 30, TEXT)
	left.add_child(title)
	var intro := _label("先选模式，再进入剧本选择。未接入的入口保留位置与状态，不伪造可用性。", 14, MUTED, true)
	left.add_child(intro)
	left.add_child(_spacer(10))
	for index in MODES.size():
		_add_mode_card(left, index)

	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(520, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", _box(PANEL, Color(0.84, 0.65, 0.28, 0.28), 1, 8))
	body.add_child(right)
	var right_margin := _margin(24, 24, 22, 22)
	right.add_child(right_margin)
	_home_detail = VBoxContainer.new()
	_home_detail.add_theme_constant_override("separation", 14)
	right_margin.add_child(_home_detail)
	_render_home_detail()

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	var hint := _label(_catalog_hint(), 12, WARN if not _catalog_error.is_empty() else DIM, true)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	var reset := _button("重置选择", false)
	reset.pressed.connect(_reset_selection)
	footer.add_child(reset)


func _catalog_hint() -> String:
	if not _catalog_error.is_empty():
		return "作品目录不可用：%s" % _catalog_error
	return "目录登记 %d 作 / %d 个剧本；可进入项由作品登记和实际入口共同决定。" % [_works.size(), _scenarios.size()]


func _render_home_detail() -> void:
	for child in _home_detail.get_children():
		child.queue_free()
	var mode: Dictionary = MODES[_selected_mode]
	var kicker := _label("MODE BRIEF / 模式说明", 11, ACCENT)
	_home_detail.add_child(kicker)
	var title := _label(str(mode.title), 28, TEXT)
	_home_detail.add_child(title)
	var subtitle := _label(str(mode.subtitle), 13, MUTED)
	_home_detail.add_child(subtitle)
	_home_detail.add_child(_rule())
	var desc := _label(str(mode.desc), 15, Color(0.82, 0.83, 0.80), true)
	desc.custom_minimum_size = Vector2(0, 92)
	_home_detail.add_child(desc)

	_home_detail.add_child(_stat_line("入口状态", str(mode.badge), GOOD if bool(mode.available) else WARN))
	_home_detail.add_child(_stat_line("本地存档", "%d 个可续档位" % _save_slots().size(), MUTED))
	_home_detail.add_child(_stat_line("规则内核", "OCS v4.3 · 通规集 + 作品专规", MUTED))
	_home_detail.add_child(_spacer(8))
	var next := _button("下一步 · 对局选项  →", true)
	next.custom_minimum_size = Vector2(0, 48)
	next.pressed.connect(_show_options)
	_home_detail.add_child(next)
	if not _save_slots().is_empty():
		var resume := _button("继续对局  →", false)
		resume.custom_minimum_size = Vector2(0, 44)
		resume.pressed.connect(_show_saves)
		_home_detail.add_child(resume)
	var note := _label("剧本选择页按作品列出目录条目；试跑与可玩分开标注，未登记入口的剧本不伪造可用性。", 12, DIM, true)
	_home_detail.add_child(note)
	_home_detail.add_child(_spacer(6))
	var stretch := Control.new()
	stretch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_home_detail.add_child(stretch)
	_home_detail.add_child(_bridge_summary())


func _bridge_summary() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(
		Color(0.075, 0.110, 0.130, 0.72), Color(0.40, 0.52, 0.56, 0.22), 1, 6))
	var margin := _margin(16, 16, 12, 12)
	panel.add_child(margin)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 5)
	margin.add_child(inner)
	inner.add_child(_label("CATALOG / 目录接通", 10, ACCENT))
	for work: Dictionary in _works:
		inner.add_child(_label("%s · %d 个剧本" % [str(work.title), _work_count(str(work.workId))], 13, TEXT, true))
	inner.add_child(_label("第三冬走原生战役会话；斯摩棱斯克维捷布斯克走自己的单回合入口。", 11, DIM, true))
	return panel


func _work_count(work_id: String) -> int:
	var total := 0
	for entry: Dictionary in _scenarios:
		if str(entry.get("workId", "")) == work_id:
			total += 1
	return total


func _show_options() -> void:
	_current_page = "options"
	_clear_page()
	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", 48)
	page.add_theme_constant_override("margin_right", 48)
	page.add_theme_constant_override("margin_top", 36)
	page.add_theme_constant_override("margin_bottom", 32)
	_page_root.add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	page.add_child(column)
	column.add_child(_topbar("GAME OPTIONS", "可选规则在开局前议定，进入对局后不可更改", "对局选项", true))
	column.add_child(_label("全部默认关闭。勾选后按通规与第三冬专规原文生效；"
		+ "4.1–4.4 只对第三冬生效，21.2 / HR-7 走通规选项。", 13, MUTED, true))
	column.add_child(_rule())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for entry: Dictionary in OPTIONAL_RULES:
		var rule := str(entry.id)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _box(
			PANEL_RAISED if _optional_rules.has(rule) else PANEL,
			Color(0.84, 0.65, 0.28, 0.42) if _optional_rules.has(rule) else Color(0.40, 0.52, 0.56, 0.22),
			1, 8))
		var margin := _margin(16, 16, 12, 12)
		card.add_child(margin)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		margin.add_child(row)
		var check := Button.new()
		check.toggle_mode = true
		check.button_pressed = _optional_rules.has(rule)
		check.text = "✓" if _optional_rules.has(rule) else ""
		check.custom_minimum_size = Vector2(30, 30)
		check.focus_mode = Control.FOCUS_NONE
		check.add_theme_font_size_override("font_size", 16)
		check.add_theme_color_override("font_color", Color(0.10, 0.09, 0.06) if _optional_rules.has(rule) else DIM)
		check.add_theme_color_override("font_hover_color", Color(0.10, 0.09, 0.06) if _optional_rules.has(rule) else TEXT)
		check.add_theme_stylebox_override("normal", _box(
			Color(0.84, 0.65, 0.28, 0.92) if _optional_rules.has(rule) else Color(0, 0, 0, 0),
			Color(0.84, 0.65, 0.28, 0.92) if _optional_rules.has(rule) else Color(0.40, 0.52, 0.56, 0.55),
			1, 6))
		check.add_theme_stylebox_override("hover", _box(
			Color(0.84, 0.65, 0.28, 0.98) if _optional_rules.has(rule) else Color(0.84, 0.65, 0.28, 0.12),
			Color(0.84, 0.65, 0.28, 0.92), 1, 6))
		check.add_theme_stylebox_override("pressed", _box(Color(0.84, 0.65, 0.28, 0.92),
			Color(0.84, 0.65, 0.28, 0.92), 1, 6))
		check.toggled.connect(func(on: bool) -> void: _set_optional(rule, on))
		row.add_child(check)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("separation", 2)
		row.add_child(text)
		text.add_child(_label(str(entry.title), 16, TEXT))
		text.add_child(_label(str(entry.desc), 12, MUTED, true))
		list.add_child(card)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	var hint := _label(_optional_hint(), 12, DIM, true)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	var next := _button("确认 · 选择剧本  →", true)
	next.custom_minimum_size = Vector2(0, 44)
	next.pressed.connect(_show_scenarios)
	footer.add_child(next)


func _optional_hint() -> String:
	var picked := _selected_optional_rules()
	if picked.is_empty():
		return "当前未启用任何可选规则。"
	return "已启用：%s" % "、".join(PackedStringArray(picked))


func _set_optional(rule: String, on: bool) -> void:
	if on:
		_optional_rules[rule] = true
	else:
		_optional_rules.erase(rule)
	# 勾选框自己就是本页子节点，当场重建会把正在发信号的控件删掉；等这一轮信号走完再刷。
	call_deferred("_show_options")


func _selected_optional_rules() -> Array:
	var picked := []
	for entry: Dictionary in OPTIONAL_RULES:
		if _optional_rules.has(str(entry.id)):
			picked.append(str(entry.id))
	return picked


func _show_scenarios() -> void:
	_current_page = "scenarios"
	_clear_page()
	var mode: Dictionary = MODES[_selected_mode]
	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", 48)
	page.add_theme_constant_override("margin_right", 48)
	page.add_theme_constant_override("margin_top", 36)
	page.add_theme_constant_override("margin_bottom", 32)
	_page_root.add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	page.add_child(column)

	column.add_child(_topbar("SCENARIO SELECT", "挑选一张战役盘面", "剧本选择", true))
	var mode_strip := HBoxContainer.new()
	mode_strip.add_theme_constant_override("separation", 10)
	column.add_child(mode_strip)
	var current := _label("当前模式  ·  %s  /  %s" % [str(mode.title), str(mode.badge)], 12, MUTED)
	current.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_strip.add_child(current)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	column.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 0)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	_scenario_rows.clear()
	for index in _scenarios.size():
		_add_scenario_card(list, index)

	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(500, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_stylebox_override("panel", _box(PANEL, Color(0.84, 0.65, 0.28, 0.28), 1, 8))
	body.add_child(right)
	var right_margin := _margin(22, 22, 20, 20)
	right.add_child(right_margin)
	_scenario_detail = VBoxContainer.new()
	_scenario_detail.add_theme_constant_override("separation", 10)
	right_margin.add_child(_scenario_detail)
	_render_scenario_detail()


func _save_slots() -> Array:
	var dir := ProjectSettings.globalize_path("user://").trim_suffix("/")
	var rows: Array = []
	for slot: Dictionary in NativeStore.slots(dir):
		if not _scenario_for_save(str(slot.get("name", ""))).is_empty():
			rows.append(slot)
	return rows


## 存档页只列入可续档的槽位：剧本、修订与时间；空列表时直接回主页面。
func _show_saves() -> void:
	var slots := _save_slots()
	if slots.is_empty():
		_show_home()
		return
	_current_page = "saves"
	_clear_page()
	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", 48)
	page.add_theme_constant_override("margin_right", 48)
	page.add_theme_constant_override("margin_top", 36)
	page.add_theme_constant_override("margin_bottom", 32)
	_page_root.add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	page.add_child(column)
	column.add_child(_topbar("SAVE SLOTS", "本机存档", "存档", true))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	column.add_child(list)
	for slot: Dictionary in slots:
		_add_save_card(list, slot)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	column.add_child(strip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(spacer)
	var help := _button("?", false)
	help.custom_minimum_size = Vector2(32, 28)
	help.tooltip_text = "本地存档 · 原子写入 ／ 续档校验"
	strip.add_child(help)


func _add_save_card(parent: VBoxContainer, slot: Dictionary) -> void:
	var scenario := _scenario_for_save(str(slot.get("name", "")))
	if scenario.is_empty():
		return
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 68)
	card.add_theme_stylebox_override("panel", _box(PANEL_RAISED, Color(0.40, 0.52, 0.56, 0.20), 1, 6))
	parent.add_child(card)
	var margin := _margin(18, 16, 10, 10)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)
	var no := _label("%02d" % int(scenario.get("number", 0)), 20, ACCENT)
	no.custom_minimum_size = Vector2(40, 0)
	no.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(no)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	row.add_child(text)
	text.add_child(_label(str(scenario.get("title", "")), 15, TEXT, true))
	text.add_child(_label("修订 %d" % int(slot.get("revision", 0)), 11, MUTED))
	var when := _label(_local_time(int(slot.get("savedAt", 0))), 11, DIM)
	when.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(when)
	var overlay := Button.new()
	overlay.flat = true
	overlay.text = ""
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.pressed.connect(_resume_slot.bind(slot))
	card.add_child(overlay)


func _resume_slot(slot: Dictionary) -> void:
	var scenario := _scenario_for_save(str(slot.get("name", "")))
	if scenario.is_empty() or str(scenario.get("scene", "")) != "":
		return
	var request := OpeningRequest.make(scenario, "solo", "", 0, str(slot.get("path", "")),
		_selected_optional_rules())
	var checked := OpeningRequest.validate(request)
	if not checked.ok:
		return
	var state := get_node_or_null("/root/AppState")
	OpeningRequest.apply(state, request)
	if state != null:
		state.mode_label = str(MODES[0].title)
	var data_pack := str(request.get("dataPack", ""))
	if data_pack.is_empty():
		OS.unset_environment("OCS_NATIVE_DATA")
	else:
		OS.set_environment("OCS_NATIVE_DATA", data_pack)
	OS.set_environment("OCS_NATIVE_SAVE", str(slot.get("path", "")))
	OS.set_environment("OCS_NATIVE_RESUME", "1")
	get_tree().change_scene_to_file("res://main-native.tscn")


static func _local_time(unix: int) -> String:
	if unix <= 0:
		return ""
	var offset := Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system()) \
		- int(Time.get_unix_time_from_system())
	var date := Time.get_datetime_dict_from_unix_time(unix + offset)
	return "%04d-%02d-%02d %02d:%02d" % [int(date.year), int(date.month), int(date.day),
		int(date.hour), int(date.minute)]


func _render_scenario_detail() -> void:
	for child in _scenario_detail.get_children():
		child.queue_free()
	if _scenarios.is_empty():
		_scenario_detail.add_child(_label(_catalog_error if not _catalog_error.is_empty()
			else "作品目录没有可列出的剧本。", 14, WARN, true))
		return
	var scenario: Dictionary = _scenarios[_selected_scenario]
	var mode: Dictionary = MODES[_selected_mode]
	var kicker := _label("SCENARIO BRIEF / 剧本简报", 11, ACCENT)
	_scenario_detail.add_child(kicker)
	var no := _label("%02d" % int(scenario.get("number", 0)), 42, ACCENT)
	_scenario_detail.add_child(no)
	var title := _label(str(scenario.get("title", "")), 22, TEXT, true)
	_scenario_detail.add_child(title)
	var english := _label(str(scenario.get("titleEn", "")), 13, MUTED, true)
	_scenario_detail.add_child(english)
	_scenario_detail.add_child(_rule())
	_scenario_detail.add_child(_stat_line("作品", str(scenario.get("workTitle", "")), Color(0.84, 0.83, 0.78)))
	_scenario_detail.add_child(_stat_line("开局日期", str(scenario.get("date", "")), Color(0.84, 0.83, 0.78)))
	_scenario_detail.add_child(_stat_line("回合数", str(scenario.get("turns", "")), Color(0.84, 0.83, 0.78)))
	_scenario_detail.add_child(_stat_line("地图范围", str(scenario.get("maps", "")), Color(0.84, 0.83, 0.78)))
	_scenario_detail.add_child(_stat_line("模式", str(mode.title), Color(0.84, 0.83, 0.78)))
	var picked := _selected_optional_rules()
	_scenario_detail.add_child(_stat_line("可选规则", "无" if picked.is_empty() else "、".join(PackedStringArray(picked)),
		Color(0.84, 0.83, 0.78)))
	_scenario_detail.add_child(_spacer(4))
	_scenario_detail.add_child(_status_line(str(scenario.get("status", ""))))
	var note := _label(str(scenario.get("note", "")), 13, MUTED, true)
	note.custom_minimum_size = Vector2(0, 78)
	_scenario_detail.add_child(note)
	var can_enter := _can_enter()
	var enter_text := "进入对局  →"
	if not bool(mode.available):
		enter_text = "该模式入口待接入"
	elif str(scenario.get("status", "")) == "locked":
		enter_text = "该剧本入口未开放"
	elif str(scenario.get("status", "")) == "trial":
		enter_text = "试跑进入  →"
	var enter := _button(enter_text, can_enter)
	enter.custom_minimum_size = Vector2(0, 48)
	enter.disabled = not can_enter
	enter.pressed.connect(_enter_scenario)
	_scenario_detail.add_child(enter)
	var hint := _label("条目来自作品目录；试跑只声明已有入口，不代表本作全部剧本可玩。", 12, DIM, true)
	_scenario_detail.add_child(hint)


func _can_enter() -> bool:
	if _scenarios.is_empty():
		return false
	var mode: Dictionary = MODES[_selected_mode]
	var scenario: Dictionary = _scenarios[_selected_scenario]
	return bool(mode.available) and str(scenario.get("status", "")) != "locked"


func _enter_scenario() -> void:
	if not _can_enter():
		return
	var scenario: Dictionary = _scenarios[_selected_scenario]
	var mode: Dictionary = MODES[_selected_mode]
	var request := OpeningRequest.make(scenario, str(mode.id), "",
		int(Time.get_unix_time_from_system()), "", _selected_optional_rules())
	var checked := OpeningRequest.validate(request)
	if not checked.ok:
		return
	var state := get_node_or_null("/root/AppState")
	OpeningRequest.apply(state, request)
	if state != null:
		state.mode_label = str(mode.title)
	var scene := str(scenario.get("scene", ""))
	if scene != "":
		OS.unset_environment("OCS_NATIVE_DATA")
		OS.unset_environment("OCS_NATIVE_SAVE")
		OS.unset_environment("OCS_NATIVE_RESUME")
		get_tree().change_scene_to_file(scene)
		return
	var data_pack := str(scenario.get("dataPack", ""))
	if data_pack.is_empty():
		# 08 仍按 bridge.config.json 的数据设置，清掉上一次其它剧本留下的覆盖。
		OS.unset_environment("OCS_NATIVE_DATA")
	else:
		OS.set_environment("OCS_NATIVE_DATA", data_pack)
	var save := str(scenario.get("save", ""))
	if save.is_empty():
		OS.unset_environment("OCS_NATIVE_SAVE")
	else:
		OS.set_environment("OCS_NATIVE_SAVE", save)
	OS.unset_environment("OCS_NATIVE_RESUME")
	get_tree().change_scene_to_file("res://main-native.tscn")


func _reset_selection() -> void:
	_selected_mode = 0
	_selected_scenario = _scenario_index("08-korsun-pocket")
	_optional_rules.clear()
	_show_home()


func _select_mode(index: int) -> void:
	_selected_mode = index
	_show_home()


func _select_scenario(index: int) -> void:
	_selected_scenario = index
	_show_scenarios()


func _add_mode_card(parent: VBoxContainer, index: int) -> void:
	var mode: Dictionary = MODES[index]
	var selected := index == _selected_mode
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 74)
	card.add_theme_stylebox_override("panel", _box(
		Color(0.105, 0.155, 0.175, 0.96) if selected else PANEL_RAISED,
		ACCENT if selected else Color(0.40, 0.52, 0.56, 0.22), 2 if selected else 1, 6))
	parent.add_child(card)
	_mode_rows.append(card)
	var margin := _margin(18, 16, 11, 11)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)
	var number := _label(str(index + 1).pad_zeros(2), 12, ACCENT if selected else DIM)
	number.custom_minimum_size = Vector2(30, 0)
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(number)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)
	var title := _label(str(mode.title), 17, TEXT)
	text.add_child(title)
	var sub := _label(str(mode.subtitle), 12, MUTED)
	text.add_child(sub)
	var badge := _label(str(mode.badge), 11, GOOD if bool(mode.available) else WARN)
	badge.custom_minimum_size = Vector2(88, 0)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(badge)
	var overlay := Button.new()
	overlay.flat = true
	overlay.text = ""
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.tooltip_text = str(mode.desc)
	overlay.pressed.connect(_select_mode.bind(index))
	card.add_child(overlay)


func _add_scenario_card(parent: VBoxContainer, index: int) -> void:
	if index < 0 or index >= _scenarios.size():
		return
	var scenario: Dictionary = _scenarios[index]
	var selected := index == _selected_scenario
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 72)
	card.add_theme_stylebox_override("panel", _box(
		Color(0.085, 0.125, 0.145, 0.96) if selected else PANEL_RAISED,
		ACCENT if selected else Color(0.40, 0.52, 0.56, 0.18), 2 if selected else 1, 6))
	parent.add_child(card)
	_scenario_rows.append(card)
	var margin := _margin(16, 14, 10, 10)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)
	var no := _label("%02d" % int(scenario.get("number", 0)), 20, ACCENT if selected else MUTED)
	no.custom_minimum_size = Vector2(40, 0)
	no.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(no)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)
	text.add_child(_label(str(scenario.get("title", "")), 15, TEXT, true))
	text.add_child(_label("%s  ·  %s  ·  %s 回合  ·  %s" % [str(scenario.get("workTitle", "")),
		str(scenario.get("date", "")), str(scenario.get("turns", "")), str(scenario.get("maps", ""))], 11, MUTED))
	var status := str(scenario.get("status", ""))
	var badge := _label(_status_short(status), 11,
		GOOD if status == "playable" else (WARN if status == "trial" else DIM))
	badge.custom_minimum_size = Vector2(92, 0)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(badge)
	var overlay := Button.new()
	overlay.flat = true
	overlay.text = ""
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.tooltip_text = str(scenario.get("note", ""))
	overlay.pressed.connect(_select_scenario.bind(index))
	card.add_child(overlay)


func _status_short(status: String) -> String:
	if status == "playable":
		return "可进入"
	if status == "trial":
		return "试跑"
	return "未开放"


func _status_line(status: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var dot := _label("●", 14, GOOD if status == "playable" else (WARN if status == "trial" else DIM))
	row.add_child(dot)
	var text := "目录入口：可进入对局" if status == "playable" else (
		"目录入口：试跑（只覆盖已有入口）" if status == "trial" else "目录入口：未开放")
	var label := _label(text, 12, MUTED, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


func _topbar(eyebrow: String, subtitle: String, page_name: String, show_back: bool) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.add_child(_label(eyebrow, 19, TEXT))
	left.add_child(_label(subtitle, 10, MUTED))
	bar.add_child(left)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	if show_back:
		var back := _button("← 主页面", false)
		back.pressed.connect(_show_home)
		bar.add_child(back)
	var page := _label(page_name, 12, ACCENT)
	page.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(page)
	return bar


func _stat_line(key: String, value: String, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var key_label := _label(key, 12, DIM)
	key_label.custom_minimum_size = Vector2(96, 0)
	row.add_child(key_label)
	var value_label := _label(value, 12, color, true)
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value_label)
	return row


func _rule() -> HSeparator:
	var line := HSeparator.new()
	line.add_theme_constant_override("separation", 8)
	return line


func _spacer(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


func _margin(left: int, right: int, top: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func _label(text: String, font_size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, 34)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.035, 0.045, 0.050) if primary else TEXT)
	button.add_theme_color_override("font_hover_color", Color(0.020, 0.030, 0.035) if primary else Color(1.0, 0.92, 0.70))
	button.add_theme_color_override("font_pressed_color", Color(0.020, 0.030, 0.035) if primary else ACCENT)
	button.add_theme_color_override("font_disabled_color", DIM)
	button.add_theme_stylebox_override("normal", _box(
		ACCENT if primary else Color(0.075, 0.105, 0.120, 0.88),
		ACCENT if primary else Color(0.50, 0.60, 0.64, 0.35), 1, 5))
	button.add_theme_stylebox_override("hover", _box(
		Color(0.95, 0.76, 0.38) if primary else Color(0.105, 0.145, 0.165, 0.96),
		ACCENT, 1, 5))
	button.add_theme_stylebox_override("pressed", _box(
		Color(0.68, 0.50, 0.20) if primary else Color(0.060, 0.090, 0.105, 0.96),
		ACCENT, 1, 5))
	button.add_theme_stylebox_override("disabled", _box(Color(0.060, 0.075, 0.085, 0.72), Color(0.25, 0.32, 0.35, 0.30), 1, 5))
	return button


func _box(color: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.border_width_left = width
	style.border_width_right = width
	style.border_width_top = width
	style.border_width_bottom = width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _current_page == "scenarios" or _current_page == "saves":
			_show_home()
		else:
			get_tree().quit()
