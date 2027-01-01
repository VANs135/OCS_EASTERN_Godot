extends Control

## 正式客户端入口：主菜单 → 作品选择 → 剧本选择 → 阵营选择 → 开局预览。
## 页面尺寸、配色与控件排布按 Pixso 896×414 样稿；规则/盘面仍交给 Node 引擎，本页只做入口。

const NativeStore := preload("res://scripts/session/native_store.gd")
const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const Linked := preload("res://scripts/session/linked_campaigns.gd")
const PregameData := preload("res://scripts/session/pregame_data.gd")
const Kit := preload("res://scripts/view/pregame/pregame_kit.gd")
const PregameModel := preload("res://scripts/view/pregame/pregame_setup_model.gd")
const PregameView := preload("res://scripts/view/pregame/pregame_scenario_view.gd")

const DESIGN_SIZE := Vector2(896, 414)
const SETTINGS_PATH := "user://pregame_settings.cfg"

## 联动存档外层 `phase` 是内部段键，读档卡按中文段名显示（表同联动作 view 的 PHASE_LABELS；
## menu 属 X 层，不跨层 preload works 下的表）。
const LINKED_PHASE_LABELS := {
	"aircraft-refit": "航空整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理",
}

static func _phase_label(phase: String) -> String:
	return str(LINKED_PHASE_LABELS.get(phase, phase))


const WORK_ROWS := [
	{
		"id": "smolensk", "label": "斯摩棱斯克", "years": "1941", "year_x": 172, "kind": "ready", "year": "1941",
		"title": "斯摩棱斯克", "subtitle": "Smolensk: Barbarossa Derailed",
		"desc": ["德军两支装甲集群向斯摩棱斯克推进。", "选择维捷布斯克入门剧本，或展开完整战役。"],
	},
	{
		"id": "third-winter", "label": "第三冬", "years": "1943–44", "year_x": 149, "kind": "ready", "year": "1944",
		"title": "第三冬", "subtitle": "The Third Winter",
		"desc": ["从第聂伯河到乌克兰西部，", "在泥泞、冻结与补给压力下组织攻防。"],
	},
	{
		"id": "tfb", "label": "TFB", "years": "1943–44", "year_x": 149, "kind": "map", "year": "1944",
		"title": "TFB", "subtitle": "The Forgotten Battles",
		"desc": ["白俄罗斯方向的战役与反攻。", "地图数据已就绪，单位、增援与剧本初设待核对。"],
	},
	{
		"id": "crimea", "label": "克里米亚", "years": "1941–44", "year_x": 151, "kind": "map", "year": "1944",
		"title": "克里米亚", "subtitle": "Crimea: Conquest & Liberation",
		"desc": ["从克里米亚半岛到刻赤海峡。", "Map F 已就绪，单位、增援与剧本初设待核对。"],
	},
	{
		"id": "link-tfb-ttw", "label": "TFB ＋ 第三冬", "years": "", "year_x": 0, "kind": "ready",
		"title": "TFB ＋ 第三冬", "subtitle": "The Forgotten Battles / The Third Winter",
		"desc": ["TFB 与第三冬的地图已拼接。", "9 月 26 日、1 月 26 日两个正式合并初设已开放；戈梅利–基辅仍锁定。"],
		"left": "TFB", "right": "第三冬", "seam": "接缝 M10.69",
	},
	{
		"id": "link-ttw-crimea", "label": "第三冬 ＋ 克里米亚", "years": "", "year_x": 0, "kind": "ready",
		"title": "第三冬 ＋ 克里米亚", "subtitle": "The Third Winter / Crimea",
		"desc": ["第三冬与克里米亚经赫尔松接合。", "9 月 26 日开局的正式合并初设已开放；1 月开局尚未登记。"],
		"left": "第三冬", "right": "克里米亚", "seam": "赫尔松 · M76.34",
	},
]

const MODE_SOLO_TITLE := "单机 SOLO"

var _works: Array = []
var _scenarios: Array = []
var _catalog_error := ""

var _solid_bg: ColorRect
var _bg: TextureRect
var _home_shade: ColorRect
var _stage: Control
var _page_root: Control
var _modal_scrim: ColorRect
var _modal_root: Control
var _home_header: Control
var _home_bottom: ColorRect
var _stage_scale := 1.0

var _page := "home"
var _selected_work := "smolensk"
var _selected_scenario := ""
var _selected_save := 0
var _saves: Array = []
var _scenario_scroll := 0

var _modal := ""
var _modal_faction := ""
var _faction := ""
var _faction_work := ""
var _faction_scenario := ""
var _optional_rules: Dictionary = {}
var _options_expanded := false
var _pregame_view: Control

var _settings_scale := 100
var _settings_hex := true

var _active_track := "menu"
var _music_playing := true
var _music_muted := false

var _online_rooms: Array = [
	{"name": "斯摩棱斯克夜战", "code": "K7Q4M2", "owner": "北线指挥", "mode": "双人房", "roomType": "2p", "count": "1 / 2", "work": "smolensk", "scenario": "00-vitebsk"},
	{"name": "斯摩棱斯克 2v2", "code": "N7C4T2", "owner": "方面军司令", "mode": "2v2 团队房", "roomType": "2v2", "count": "3 / 4", "work": "smolensk", "scenario": "01-smolensk-campaign"},
]
var _online_player_id := "地图员"
var _online_room: Dictionary = {}
var _online_last_room: Dictionary = {}
var _online_search_edit: LineEdit
var _online_room_scenario := ""
var _room_chat: Array = []
var _room_chat_edit: LineEdit

var _modal_name_edit: LineEdit
var _modal_pass_edit: LineEdit
var _create_name_text := "斯摩棱斯克夜战"
var _create_pass_text := ""
var _join_id_text := ""
var _join_pass_text := ""
var _modal_join_room: Dictionary = {}
var _modal_create_type := "2p"
var _modal_create_faction := "axis"
var _notice_text := ""


func _ready() -> void:
	_load_catalog()
	_load_settings()
	_build_layers()
	var state := get_node_or_null("/root/AppState")
	if state != null:
		var stored := OpeningRequest.from_app_state(state)
		var sid := str(stored.get("scenarioId", ""))
		if sid != "":
			_selected_scenario = sid
			var row := _scenario_by_id(sid)
			if not row.is_empty():
				_selected_work = str(row.get("workId", _selected_work))
		for rule: Variant in stored.get("optionalRules", []):
			_optional_rules[str(rule)] = true
				# AppState 仅作兼容读取；设置以本机配置为准。
	if _selected_scenario == "":
		_selected_scenario = _first_scenario_for(_selected_work)
	get_viewport().size_changed.connect(_layout_stage)
	_apply_cmdline()
	_layout_stage()


func _load_catalog() -> void:
	var loaded := WorksCatalog.entries()
	if not loaded.ok:
		_catalog_error = str(loaded.get("errorMessage", "作品目录不可用"))
		return
	_works = loaded.value.works
	_scenarios = loaded.value.scenarios


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	_settings_scale = 125 if int(cfg.get_value("display", "ui_scale", 100)) == 125 else 100
	_settings_hex = bool(cfg.get_value("display", "hex_numbers", true))
	_online_player_id = str(cfg.get_value("online", "player_id", "地图员"))
	if _online_player_id.is_empty():
		_online_player_id = "地图员"


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "ui_scale", _settings_scale)
	cfg.set_value("display", "hex_numbers", _settings_hex)
	cfg.set_value("online", "player_id", _online_player_id)
	cfg.save(SETTINGS_PATH)
	var state := get_node_or_null("/root/AppState")
	if state != null:
		state.set("ui_scale", _settings_scale)
		state.set("show_hex_numbers", _settings_hex)


func _build_layers() -> void:
	_solid_bg = ColorRect.new()
	_solid_bg.color = Kit.BG
	_solid_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_solid_bg)
	_solid_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.visible = false
	var texture_path := "res://assets/pregame/main_menu_stalingrad.jpg"
	if ResourceLoader.exists(texture_path):
		_bg.texture = load(texture_path)
	add_child(_bg)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_home_shade = ColorRect.new()
	_home_shade.color = Color.WHITE
	_home_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_shade.visible = false
	var shade_shader := Shader.new()
	shade_shader.code = """
shader_type canvas_item;

void fragment() {
	vec2 uv = UV;
	float radial = 1.0 - smoothstep(0.0, 0.56, distance(uv, vec2(0.5, 0.46)));
	float a = mix(0.06, 0.62, radial);
	float top = clamp((0.34 - uv.y) / 0.22, 0.0, 1.0) * 0.40;
	float bottom = pow(smoothstep(0.55, 1.0, uv.y), 1.25) * 0.80;
	float side = pow(clamp(1.0 - min(uv.x, 1.0 - uv.x) / 0.16, 0.0, 1.0), 1.5) * 0.20;
	a = 1.0 - (1.0 - a) * (1.0 - top) * (1.0 - bottom) * (1.0 - side);
	COLOR = vec4(0.0, 0.0, 0.0, clamp(a, 0.0, 0.95));
}
"""
	var shade_material := ShaderMaterial.new()
	shade_material.shader = shade_shader
	_home_shade.material = shade_material
	add_child(_home_shade)
	_home_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_stage = Control.new()
	_stage.size = DESIGN_SIZE
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_page_root = Control.new()
	_page_root.size = DESIGN_SIZE
	_page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_page_root)

	_modal_scrim = ColorRect.new()
	_modal_scrim.position = Vector2.ZERO
	_modal_scrim.size = DESIGN_SIZE
	_modal_scrim.color = Color(0.0, 0.0, 0.0, 0.52)
	_modal_scrim.visible = false
	_modal_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_scrim.gui_input.connect(_on_scrim_input)
	_stage.add_child(_modal_scrim)

	_modal_root = Control.new()
	_modal_root.size = DESIGN_SIZE
	_modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_modal_root)


func _layout_stage() -> void:
	if _stage == null:
		return
	var viewport_size := get_viewport_rect().size
	_stage_scale = minf(viewport_size.x / DESIGN_SIZE.x, viewport_size.y / DESIGN_SIZE.y)
	_stage_scale = maxf(_stage_scale, 0.05)
	_stage.scale = Vector2(_stage_scale, _stage_scale)
	_stage.position = Vector2(
		(viewport_size.x - DESIGN_SIZE.x * _stage_scale) * 0.5,
		(viewport_size.y - DESIGN_SIZE.y * _stage_scale) * 0.5)
	if _home_header != null and is_instance_valid(_home_header):
		_home_header.position.y = -_stage.position.y / _stage_scale
	if _home_bottom != null and is_instance_valid(_home_bottom):
		_home_bottom.position.y = (viewport_size.y - _stage.position.y) / _stage_scale - 33.0


func _apply_cmdline() -> void:
	var want_page := ""
	var want_modal := ""
	var want_room_type := ""
	var want_room_role := ""
	var capture_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--scenarios":
			want_page = "scenarios"
			_selected_work = "third-winter"
			_selected_scenario = _pick_default_scenario("third-winter")
		elif arg == "--options":
			want_page = "scenarios"
			_selected_work = "third-winter"
			_selected_scenario = _pick_default_scenario("third-winter")
			_options_expanded = true
		elif arg == "--saves":
			want_page = "saves"
		elif arg.begins_with("--page="):
			want_page = arg.trim_prefix("--page=")
		elif arg.begins_with("--work="):
			_selected_work = arg.trim_prefix("--work=")
			_selected_scenario = _pick_default_scenario(_selected_work)
		elif arg.begins_with("--scenario="):
			_selected_scenario = arg.trim_prefix("--scenario=")
			var row := _scenario_by_id(_selected_scenario)
			if not row.is_empty():
				_selected_work = str(row.get("workId", _selected_work))
		elif arg.begins_with("--roomtype="):
			want_room_type = arg.trim_prefix("--roomtype=")
		elif arg.begins_with("--roomrole="):
			want_room_role = arg.trim_prefix("--roomrole=")
		elif arg.begins_with("--modal="):
			want_modal = arg.trim_prefix("--modal=")
		elif arg.begins_with("--faction="):
			_faction = arg.trim_prefix("--faction=")
			_modal_faction = _faction
			if _faction != "":
				_faction_work = _selected_work
				_faction_scenario = _selected_scenario
				_active_track = "faction"
		elif arg.begins_with("--music="):
			var mode := arg.trim_prefix("--music=")
			_music_playing = mode != "paused" and mode != "muted"
			_music_muted = mode == "muted"
		elif arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
	match want_page:
		"works":
			_page = "works"
		"scenarios":
			_page = "scenarios"
			if _selected_scenario == "":
				_selected_scenario = _pick_default_scenario(_selected_work)
		"saves":
			_page = "saves"
		"lobby":
			_page = "lobby"
		"room":
			_ensure_preview_room()
			if want_room_type == "2v2":
				_online_room["roomType"] = "2v2"
			if want_room_role == "guest":
				_online_room["host"] = false
				_online_room["faction"] = "soviet"
				_online_room["scenario"] = "00-vitebsk"
				_online_room["owner"] = "北线指挥"
				_online_room_scenario = "00-vitebsk"
			_page = "room"
		"online-scenarios":
			_ensure_preview_room()
			if want_room_type == "2v2":
				_online_room["roomType"] = "2v2"
			_page = "online-scenarios"
		"init":
			_ensure_preview_room()
			_online_room["roomType"] = "2v2"
			_online_room["scenario"] = "01-smolensk-campaign"
			_online_room_scenario = "01-smolensk-campaign"
			_page = "init"
		_:
			_page = "home"
	if want_modal != "":
		_modal = want_modal
		if want_modal == "faction" and _faction != "":
			_modal_faction = _faction
		if want_modal == "restore" and _online_last_room.is_empty():
			_online_last_room = {"name": "斯摩棱斯克夜战", "code": "K7Q4M2", "roomType": "2p",
				"faction": "soviet", "host": false, "scenario": "01-smolensk-campaign", "members": ["北线指挥", "", "", ""]}
		if want_modal == "join" and _modal_join_room.is_empty():
			_modal_join_room = {"name": "斯摩棱斯克夜战", "code": "K7Q4M2", "mode": "双人房", "roomType": "2p"}
			_join_id_text = _online_player_id
	_render()
	if capture_path != "":
		_capture_and_quit(capture_path)


func _capture_and_quit(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.45).timeout
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	print("menu capture: ", path, " err=", error)
	get_tree().quit()


func _render() -> void:
	_home_header = null
	_home_bottom = null
	_bg.visible = _page == "home"
	_home_shade.visible = _page == "home"
	Kit.clear(_page_root)
	Kit.clear(_modal_root)
	match _page:
		"home":
			_build_home()
		"works":
			_build_works()
		"scenarios":
			_build_scenarios()
		"saves":
			_build_saves()
		"lobby":
			_build_lobby()
		"room":
			_build_room()
		"online-scenarios":
			_build_online_scenarios()
		"init":
			_build_online_init()
		_:
			_build_home()
	_build_modal()
	_layout_stage()


func _build_modal() -> void:
	Kit.clear(_modal_root)
	_modal_scrim.visible = _modal != ""
	if _modal == "":
		return
	match _modal:
		"settings":
			_build_settings_modal()
		"music":
			_build_music_modal()
		"faction":
			_build_faction_modal()
		"preview":
			_build_preview_modal()
		"briefing":
			_build_briefing_modal()
		"optional":
			_build_optional_modal()
		"create":
			_build_create_modal()
		"join":
			_build_join_modal()
		"restore":
			_build_restore_modal()
		"refresh":
			_build_refresh_modal()
		"leave":
			_build_leave_modal()
		"notice":
			_build_notice_modal()


func _set_modal(name: String) -> void:
	_modal = name
	_build_modal()


func _close_modal() -> void:
	var refresh_scenarios := _page == "scenarios" and _modal == "optional"
	_modal = ""
	_modal_faction = ""
	if refresh_scenarios or _page == "home":
		_render()
	else:
		_build_modal()


func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _modal == "refresh":
			return
		_close_modal()


func _page_header(title: String, breadcrumb: String) -> Control:
	var layer := Control.new()
	layer.size = DESIGN_SIZE
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_root.add_child(layer)
	Kit.label(layer, "OCS", Vector2(24, 15), 22, Kit.TEXT_2, true)
	Kit.vline(layer, Vector2(80, 19), 20)
	Kit.label(layer, title, Vector2(93, 17), 17, Kit.TEXT)
	var back := Kit.button(layer, "主菜单", Vector2(172, 7), 96, 44, "solid", 15)
	back.pressed.connect(_go_home)
	Kit.label(layer, breadcrumb, Vector2(278, 20), 13, Kit.TEXT_MUTED)
	var settings := Kit.button(layer, "设置", Vector2(781, 7), 91, 44, "solid", 14)
	settings.pressed.connect(_open_settings)
	Kit.line(layer, Vector2(24, 58), 848)
	return layer


func _online_header(title: String, right_text: String, right_cb: Callable, right_width: float = 106.0) -> Control:
	var layer := Control.new()
	layer.size = DESIGN_SIZE
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_root.add_child(layer)
	Kit.label(layer, "OCS", Vector2(24, 18), 19, Kit.TEXT_2, true)
	Kit.vline(layer, Vector2(77, 18), 22)
	Kit.label(layer, title, Vector2(91, 16), 18, Kit.TEXT)
	Kit.dot(layer, Vector2(702, 26), 6, Color("9fbf9c"))
	Kit.label(layer, "已连接", Vector2(714, 21), 12, Kit.GOOD_TEXT)
	var right := Kit.button(layer, right_text, Vector2(896 - 24 - right_width, 7), right_width, 44, "solid", 14)
	right.pressed.connect(right_cb)
	Kit.line(layer, Vector2(24, 58), 848)
	return layer


# ── 主菜单 ────────────────────────────────────────────────────────────────


func _build_home() -> void:
	_home_header = Control.new()
	_home_header.size = Vector2(896, 50)
	_home_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_root.add_child(_home_header)
	var band := ColorRect.new()
	band.color = Color(0.035, 0.040, 0.036, 0.82)
	band.size = Vector2(896, 50)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_header.add_child(band)
	Kit.line(_home_header, Vector2(0, 49), 896, Color("2b322c"))
	Kit.label(_home_header, "OCS", Vector2(29, 14), 18, Kit.TEXT_2, true)
	Kit.vline(_home_header, Vector2(76, 15), 20)
	Kit.label(_home_header, "Operational Combat Series", Vector2(89, 18), 12, Kit.TEXT_2, true)

	var music_bar := Kit.panel(_home_header, Vector2(622, 3), Vector2(246, 44), Color(0.07, 0.09, 0.075, 0.86), Kit.BORDER, 2)
	music_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	music_bar.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_open_music_player())
	var track := _track_info()
	var bar_color := Kit.TEXT_2 if _music_playing and not _music_muted else Kit.TEXT_DIM
	for index in 4:
		var heights := [7.0, 13.0, 18.0, 10.0]
		var bar := Panel.new()
		bar.position = Vector2(17 + index * 4, 28.0 - float(heights[index]))
		bar.size = Vector2(2, float(heights[index]))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("panel", Kit.box(bar_color, bar_color, 0, 1))
		music_bar.add_child(bar)
	Kit.label(music_bar, str(track.title), Vector2(48, 12), 13, Kit.TEXT_MAIN)
	Kit.label_box(music_bar, "音乐播放器  ›", Rect2(152, 14, 84, 18), 11, Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

	Kit.label(_page_root, "东线战役", Vector2(338, 82), 55, Color("f2f6f3"))
	Kit.label(_page_root, "Osten Front", Vector2(403, 147), 16, Color("c6d0cb"), true)
	Kit.label(_page_root, "1941-1944", Vector2(420, 169), 11, Color("d4d5ca"), true)

	var solo := Kit.button(_page_root, "单机游戏", Vector2(318, 192), 260, 47, "primary", 15, true)
	solo.pressed.connect(_go_works)
	var online := Kit.button(_page_root, "联机游戏", Vector2(318, 247), 260, 47, "main", 14, true)
	online.pressed.connect(_go_lobby)

	_saves = _save_slots()
	var save_btn := Kit.button(_page_root, "", Vector2(318, 304), 126, 47, "solid" if not _saves.is_empty() else "muted", 15)
	if _saves.is_empty():
		save_btn.disabled = true
		save_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
		Kit.label(save_btn, "读取存档", Vector2(32, 5), 15, Color("8a958c"))
		Kit.label(save_btn, "无存档", Vector2(39, 25), 11, Color("69756c"))
	else:
		Kit.label(save_btn, "读取存档", Vector2(25, 5), 15, Kit.TEXT_MAIN)
		Kit.label(save_btn, "%d 个存档" % _saves.size(), Vector2(31, 25), 11, Kit.TEXT_MUTED)
		save_btn.pressed.connect(_go_saves)
	var settings_btn := Kit.button(_page_root, "设置", Vector2(452, 304), 126, 47, "solid", 15, true)
	settings_btn.pressed.connect(_open_settings)

	_home_bottom = ColorRect.new()
	_home_bottom.color = Color("3d463e")
	_home_bottom.position = Vector2(28, 381)
	_home_bottom.size = Vector2(848, 1)
	_home_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_root.add_child(_home_bottom)


# ── 作品选择 ──────────────────────────────────────────────────────────────


func _build_works() -> void:
	_page_header("东线", "作品选择")
	var count_ready := 0
	var y_positions := [97.0, 144.0, 191.0, 238.0, 311.0, 358.0]
	Kit.label(_page_root, "选择作品", Vector2(24, 69), 15, Kit.TEXT)
	for index in WORK_ROWS.size():
		var row: Dictionary = WORK_ROWS[index]
		var work_id := str(row.id)
		var selected := work_id == _selected_work
		var pos := Vector2(24, y_positions[index])
		var card := Kit.panel(_page_root, pos, Vector2(224, 44),
			Color("202621") if selected else Kit.PANEL,
			Color("67746a") if selected else Kit.BORDER, 2)
		if selected:
			var indicator := ColorRect.new()
			indicator.color = Kit.TEXT_2
			indicator.position = Vector2(0, 0)
			indicator.size = Vector2(3, 44)
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(indicator)
		var is_link := str(row.kind) == "link"
		Kit.label(card, str(row.label), Vector2(13, 13 if is_link else 11), 13 if is_link else 15,
			Kit.TEXT if selected else Kit.TEXT_MAIN)
		if not is_link:
			Kit.label(card, str(row.years), Vector2(float(row.year_x), 15), 11,
				Kit.TEXT_2 if selected else Kit.TEXT_MUTED, true)
		Kit.label(card, "›", Vector2(205, 7), 17, Kit.TEXT_2 if selected else Color("899388"))
		Kit.hit(card, Vector2.ZERO, Vector2(224, 44), _select_work.bind(work_id))
		if idx_matches(row) and str(row.kind) == "ready":
			count_ready += 1
	Kit.label(_page_root, "拼接战役", Vector2(24, 285), 14, Kit.TEXT)

	var row_meta := _work_row(_selected_work)
	var card := Kit.panel(_page_root, Vector2(265, 72), Vector2(607, 326), Kit.PANEL_DEEP, Kit.BORDER, 3)
	card.clip_contents = true
	var kind := str(row_meta.get("kind", "ready"))
	if kind == "ready" and _selected_work == "smolensk":
		_add_map_backdrop(card, 171.0, 0.0, 436.0, 326.0)

	var pill_text := "可选剧本"
	var pill_warn := false
	if kind == "map":
		pill_text = "地图已就绪"
		pill_warn = true
	elif kind == "link":
		pill_text = "地图已拼接"
		pill_warn = true
	var pill_w := 17.0 + pill_text.length() * 11.0 + 8.0
	var pill := Kit.panel(card, Vector2(26, 21), Vector2(pill_w, 24),
		Kit.WARN_BG if pill_warn else Color("252f27"),
		Kit.WARN_BORDER if pill_warn else Color("3d4b3f"), 2)
	Kit.dot(pill, Vector2(8, 10), 4, Kit.WARN if pill_warn else Color("b8c7b7"))
	Kit.label(pill, pill_text, Vector2(17, 4), 11, Kit.WARN if pill_warn else Color("cfd9ce"))

	var title_size := 42 if kind != "link" else 34
	Kit.label(card, str(row_meta.title), Vector2(24, 53 if kind != "link" else 59), title_size, Kit.TEXT)
	Kit.label(card, str(row_meta.subtitle), Vector2(27, 115 if kind != "link" else 111), 13, Kit.TEXT_2, true)
	var desc: Array = row_meta.desc
	var desc_y := 147.0 if kind != "link" else 138.0
	var desc_step := 23.0 if kind != "link" else 17.0
	for i in desc.size():
		Kit.label(card, str(desc[i]), Vector2(27, desc_y + i * desc_step), 13, Kit.TEXT_2)
	if kind == "link":
		_add_link_diagram(card, str(row_meta.left), str(row_meta.right), str(row_meta.seam))
	elif kind == "ready":
		var total := _work_scenarios(_selected_work).size()
		Kit.label(card, "%d 个剧本" % total, Vector2(27, 231), 12, Kit.TEXT_2)
	Kit.line(card, Vector2(26, 264), 553, Kit.BORDER)
	if kind == "ready":
		var choose := Kit.button(card, "选择剧本", Vector2(26, 273), 146, 44, "primary", 14, true, false)
		choose.pressed.connect(_go_scenarios_for.bind(_selected_work))
	else:
		var start := Kit.button(card, "开始对局", Vector2(26, 273), 146, 44, "muted", 14)
		start.disabled = true
		Kit.label(card, "等待正式剧本初设", Vector2(187, 286), 13, Kit.WARN)


func idx_matches(_row: Dictionary) -> bool:
	return true


func _add_map_backdrop(card: Control, x: float, y: float, width: float, height: float) -> void:
	var map_path := "res://assets/pregame/work_select_map.jpg"
	if not ResourceLoader.exists(map_path):
		return
	var holder := Control.new()
	holder.position = Vector2(x, y)
	holder.size = Vector2(width, height)
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(holder)
	var texture := TextureRect.new()
	texture.texture = load(map_path)
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture.modulate = Color(1, 1, 1, 0.74)
	holder.add_child(texture)
	texture.position = Vector2.ZERO
	texture.size = Vector2(width, height)
	Kit.gradient_rect(holder, Vector2.ZERO, Vector2(236, height), [
		[0.0, Color(Kit.PANEL_DEEP, 0.98)], [0.42, Color(Kit.PANEL_DEEP, 0.84)],
		[0.76, Color(Kit.PANEL_DEEP, 0.36)], [1.0, Color(Kit.PANEL_DEEP, 0.0)],
	], true)
	Kit.gradient_rect(holder, Vector2(0, height * 0.42), Vector2(width, height * 0.58), [
		[0.0, Color(Kit.PANEL_DEEP, 0.0)], [0.52, Color(Kit.PANEL_DEEP, 0.55)], [1.0, Color(Kit.PANEL_DEEP, 0.96)],
	], false)


func _add_link_diagram(card: Control, left_text: String, right_text: String, seam_text: String) -> void:
	var frame := Kit.panel(card, Vector2(26, 177), Vector2(553, 76), Kit.PANEL_DEEP, Kit.BORDER, 3)
	var connector := ColorRect.new()
	connector.color = Color("637064")
	connector.position = Vector2(142, 40)
	connector.size = Vector2(269, 1)
	connector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(connector)
	var left := Kit.panel(frame, Vector2(10, 19), Vector2(132, 42), Kit.PANEL, Kit.BORDER, 2)
	Kit.label_box(left, left_text, Rect2(0, 0, 132, 42), 14, Kit.TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
	# VERTICAL_ALIGNMENT_CENTER via full rect alignment
	_center_label(left)
	var right := Kit.panel(frame, Vector2(411, 19), Vector2(132, 42), Kit.PANEL, Kit.BORDER, 2)
	Kit.label_box(right, right_text, Rect2(0, 0, 132, 42), 14, Kit.TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label(right)
	var seam := Kit.panel(frame, Vector2(188, 27), Vector2(177, 27), Kit.PANEL, Kit.BORDER, 2)
	Kit.label_box(seam, seam_text, Rect2(0, 0, 177, 27), 11, Kit.TEXT_2, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label(seam)


func _center_label(panel: Control) -> void:
	for child in panel.get_children():
		if child is Label:
			(child as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER


# ── 剧本选择 ──────────────────────────────────────────────────────────────


func _build_scenarios() -> void:
	var work := _work_row(_selected_work)
	var rows := _work_scenarios(_selected_work)
	var work_title := str(work.get("title", _selected_work))
	_page_header("战役部署", "%s · %d 个剧本" % [work_title, rows.size()])
	var back_works := Kit.button(_page_root, "返回作品", Vector2(686, 7), 88, 44, "solid", 13)
	back_works.pressed.connect(_go_works)
	if rows.is_empty():
		_selected_scenario = ""
	elif not _scenario_belongs(_selected_scenario, _selected_work):
		_selected_scenario = _pick_default_scenario(_selected_work)
	_pregame_view = PregameView.new()
	_pregame_view.initial_scroll = _scenario_scroll
	_page_root.add_child(_pregame_view)
	var pregame := _pregame_for_work(_selected_work)
	var model := PregameModel.build(work, rows, pregame, _selected_scenario, _optional_rules, _options_expanded)
	_pregame_view.build(_page_root, model)
	_pregame_view.scenario_picked.connect(_select_scenario)
	_pregame_view.option_toggled.connect(_toggle_pregame_option)
	_pregame_view.options_toggled.connect(_set_pregame_options_expanded)
	_pregame_view.primary_pressed.connect(_open_briefing_for_selected)
	_pregame_view.list_scrolled.connect(func(value: float) -> void: _scenario_scroll = int(value))


func _pregame_for_work(work_id: String) -> Dictionary:
	var loaded := WorksCatalog.entries()
	if loaded.ok:
		for entry: Dictionary in loaded.value.works:
			if str(entry.get("workId", "")) == work_id:
				return PregameData.for_work(entry)
	return PregameData.for_work(_work_row(work_id))


func _pregame_scenario_meta(scenario_id: String) -> Dictionary:
	var row := _scenario_by_id(scenario_id)
	if row.is_empty():
		return {}
	return PregameData.scenario_meta(_pregame_for_work(str(row.get("workId", _selected_work))), scenario_id)


func _pregame_option_items() -> Array:
	return PregameData.option_items(_pregame_for_work(_selected_work))


func _toggle_pregame_option(id: String) -> void:
	if bool(_pregame_scenario_meta(_selected_scenario).get("optionalRulesForbidden", false)):
		return
	if _optional_rules.has(id):
		_optional_rules.erase(id)
	else:
		_optional_rules[id] = true
	_render()


func _set_pregame_options_expanded(expanded: bool) -> void:
	_options_expanded = expanded
	_render()


func _open_briefing_for_selected() -> void:
	var scenario := _scenario_by_id(_selected_scenario)
	if scenario.is_empty() or str(scenario.get("status", "")) == "locked":
		return
	var briefing: Variant = _pregame_scenario_meta(_selected_scenario).get("briefing", {})
	if briefing is Dictionary and _briefing_has_content(briefing as Dictionary):
		_modal = "briefing"
		_build_modal()
		return
	_launch_selected_solo()


func _briefing_has_content(briefing: Dictionary) -> bool:
	for section: String in ["objectives", "victory", "restrictions"]:
		if briefing.get(section, []) is Array and not (briefing.get(section, []) as Array).is_empty():
			return true
	return false


func _confirm_briefing() -> void:
	_modal = ""
	_launch_selected_solo()


func _build_briefing_modal() -> void:
	var scenario := _scenario_by_id(_selected_scenario)
	var meta := _pregame_scenario_meta(_selected_scenario)
	var panel := _modal_centered(Vector2(620, 372), "任务目标")
	Kit.label(panel, str(scenario.get("title", "")), Vector2(20, 66), 15, Kit.TEXT_2)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 90)
	scroll.size = Vector2(580, 202)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(scroll)
	Kit.style_scroll(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 3)
	scroll.add_child(body)
	var briefing: Dictionary = meta.get("briefing", {}) if meta.get("briefing", {}) is Dictionary else {}
	for section: Array in [["objectives", "任务目标"], ["victory", "胜利条件"], ["restrictions", "特殊限制"]]:
		var entries: Array = briefing.get(str(section[0]), []) if briefing.get(str(section[0]), []) is Array else []
		if entries.is_empty():
			continue
		var heading := Label.new()
		heading.text = str(section[1])
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_theme_font_override("font", Kit.font_cn_heavy())
		heading.add_theme_font_size_override("font_size", 12)
		heading.add_theme_color_override("font_color", Kit.TEXT_2)
		body.add_child(heading)
		for raw: Variant in entries:
			if not raw is Dictionary:
				continue
			var item: Dictionary = raw
			var line := Label.new()
			var text := str(item.get("text", ""))
			var rule := str(item.get("rule", ""))
			line.text = ("·  " + text + ("（%s）" % rule if not rule.is_empty() else ""))
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_theme_font_override("font", Kit.font_cn())
			line.add_theme_font_size_override("font_size", 12)
			line.add_theme_color_override("font_color", Kit.TEXT_MAIN)
			body.add_child(line)
	Kit.line(panel, Vector2(20, 300), 580, Color("334037"))
	var back := Kit.button(panel, "返回", Vector2(20, 312), 126, 44, "solid", 14)
	back.pressed.connect(_close_modal)
	var enter := Kit.button(panel, "进入初设 →", Vector2(450, 312), 150, 44, "primary", 14)
	enter.pressed.connect(_confirm_briefing)


# ── 存档页 ────────────────────────────────────────────────────────────────


func _build_saves() -> void:
	_page_header("东线", "读取存档")
	_saves = _save_slots()
	var left := Kit.panel(_page_root, Vector2(24, 72), Vector2(255, 326), Kit.PANEL_DEEP, Kit.BORDER, 3)
	Kit.label(left, "存档", Vector2(14, 14), 19, Kit.TEXT)
	Kit.label_box(left, "%d 个" % _saves.size(), Rect2(160, 20, 81, 18), 11, Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	if _saves.is_empty():
		Kit.label(left, "暂无存档", Vector2(14, 60), 13, Kit.TEXT_DIM)
		var back_empty := Kit.button(left, "返回主菜单", Vector2(13, 272), 126, 44, "solid", 14)
		back_empty.pressed.connect(_go_home)
		return
	_selected_save = clampi(_selected_save, 0, _saves.size() - 1)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(13, 52)
	scroll.size = Vector2(231, 208)
	left.add_child(scroll)
	Kit.style_scroll(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for index in _saves.size():
		var slot: Dictionary = _saves[index]
		var scenario := _scenario_for_slot(slot)
		var selected := index == _selected_save
		var row := Panel.new()
		row.custom_minimum_size = Vector2(225, 48)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", Kit.box(
			Color("202621") if selected else Kit.PANEL_DEEP,
			Kit.BORDER_LIGHT if selected else Kit.BORDER, 1, 2))
		list.add_child(row)
		if selected:
			var indicator := ColorRect.new()
			indicator.color = Kit.TEXT_2
			indicator.position = Vector2.ZERO
			indicator.size = Vector2(3, 48)
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(indicator)
		Kit.label(row, "%02d" % int(scenario.get("number", 0)) if not scenario.is_empty() else "!!", Vector2(12, 16), 11, Kit.TEXT_MUTED, true)
		var row_title := str(scenario.get("title", ""))
		if scenario.is_empty():
			row_title = str(slot.get("slot", slot.get("name", "存档")))
		elif str(slot.get("kind", "native")) == "linked":
			row_title = "%s · %s" % [str(scenario.get("workTitle", "")), row_title]
		var title_label := Kit.label_box(row, row_title, Rect2(49, 13, 152, 22), 14, Kit.TEXT if selected else Kit.TEXT_MAIN)
		title_label.clip_text = true
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Kit.label(row, "›", Vector2(207, 12), 18, Kit.TEXT_MUTED)
		Kit.hit(row, Vector2.ZERO, Vector2(225, 48), _select_save.bind(index))
	var back := Kit.button(left, "返回主菜单", Vector2(13, 272), 126, 44, "solid", 14)
	back.pressed.connect(_go_home)

	var slot: Dictionary = _saves[_selected_save]
	var scenario := _scenario_for_slot(slot)
	var card := Kit.panel(_page_root, Vector2(291, 72), Vector2(581, 326), Kit.PANEL_DEEP, Kit.BORDER, 3)
	if not scenario.is_empty():
		var linked := str(slot.get("kind", "native")) == "linked"
		Kit.label(card, "%s / %02d" % [str(scenario.get("workTitle", "")), int(scenario.get("number", 0))], Vector2(22, 18), 12, Kit.TEXT_2)
		Kit.label(card, str(scenario.get("title", "")), Vector2(20, 40), 32, Kit.TEXT)
		if linked:
			Kit.label(card, "回合 %d · 阶段 %s" % [int(slot.get("turn", 0)), _phase_label(str(slot.get("phase", "")))], Vector2(23, 94), 12, Kit.TEXT_2)
		else:
			Kit.label(card, "修订 %d" % int(slot.get("revision", 0)), Vector2(23, 94), 12, Kit.TEXT_2)
		var stats := Kit.panel(card, Vector2(22, 128), Vector2(537, 39), Color("1b211c"), Color("38433a"), 2)
		Kit.vline(stats, Vector2(179, 0), 39, Color("38433a"))
		Kit.vline(stats, Vector2(358, 0), 39, Color("38433a"))
		Kit.label(stats, "开局", Vector2(10, 11), 11, Kit.TEXT_MUTED)
		Kit.label(stats, _dotted_date(str(scenario.get("date", ""))), Vector2(45, 10), 13, Kit.TEXT_MAIN, true)
		Kit.label(stats, "进度", Vector2(189, 11), 11, Kit.TEXT_MUTED)
		if linked:
			Kit.label(stats, "第 %d 回合" % int(slot.get("turn", 0)), Vector2(224, 10), 13, Kit.TEXT_MAIN)
		else:
			Kit.label(stats, "修订 %d" % int(slot.get("revision", 0)), Vector2(224, 10), 13, Kit.TEXT_MAIN)
		Kit.label(stats, "时间", Vector2(368, 11), 11, Kit.TEXT_MUTED)
		Kit.label(stats, _local_time(int(slot.get("savedAt", 0))), Vector2(403, 10), 12, Kit.TEXT_MAIN, true)
		Kit.line(card, Vector2(22, 258), 537, Color("38433a"))
		var resume := Kit.button(card, "继续对局", Vector2(22, 272), 146, 44, "primary", 14, true, false)
		var blocked := linked and not str(slot.get("errorCode", "")).is_empty()
		resume.disabled = blocked
		if linked:
			resume.pressed.connect(_resume_linked_slot.bind(slot))
		else:
			resume.pressed.connect(_resume_slot.bind(slot))
	else:
		var raw_name := str(slot.get("slot", slot.get("name", "存档")))
		Kit.label(card, "未识别的存档", Vector2(22, 18), 12, Kit.TEXT_2)
		var raw_label := Kit.label_box(card, raw_name, Rect2(20, 40, 537, 34), 26, Kit.TEXT)
		raw_label.clip_text = true
		raw_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var hint := str(slot.get("errorMessage", ""))
		if hint.is_empty():
			hint = "目录里没有对应的剧本入口，或存档头损坏，无法继续。"
		Kit.label_box(card, hint, Rect2(23, 94, 535, 60), 12, Kit.TEXT_2)
		Kit.line(card, Vector2(22, 258), 537, Color("38433a"))
		var resume_bad := Kit.button(card, "继续对局", Vector2(22, 272), 146, 44, "primary", 14, true, false)
		resume_bad.disabled = true


# ── 设置 / 音乐 / 可选规则 / 可选规则等弹窗 ─────────────────────────────────


func _open_settings() -> void:
	_set_modal("settings")


func _open_music_player() -> void:
	_set_modal("music")


func _build_settings_modal() -> void:
	var modal := _modal_centered(Vector2(480, 306), "设置")
	Kit.vline(modal, Vector2(0, 0), 0, Color.TRANSPARENT)
	Kit.label(modal, "显示", Vector2(20, 83), 13, Kit.TEXT_MUTED)
	var row_scale := Kit.panel(modal, Vector2(20, 108), Vector2(440, 59), Kit.PANEL_DEEP, Kit.BORDER, 2)
	Kit.label(row_scale, "界面缩放", Vector2(14, 19), 14, Kit.TEXT)
	for item in [[100, "100%", 230.0, 76.0], [125, "125%", 314.0, 76.0]]:
		var value := int(item[0])
		var active := _settings_scale == value
		var btn := Kit.button(row_scale, str(item[1]), Vector2(float(item[2]), 8), float(item[3]), 43,
			"primary" if active else "solid", 13)
		btn.pressed.connect(_set_ui_scale.bind(value))
	var row_hex := Kit.panel(modal, Vector2(20, 157), Vector2(440, 59), Kit.PANEL_DEEP, Kit.BORDER, 2)
	Kit.label(row_hex, "地图格号", Vector2(14, 19), 14, Kit.TEXT)
	Kit.toggle(row_hex, Vector2(330, 8), _settings_hex, _toggle_hex_numbers)
	Kit.line(modal, Vector2(20, 239), 440, Kit.BORDER_SOFT)
	var reset := Kit.button(modal, "恢复默认", Vector2(20, 251), 116, 44, "solid", 14)
	reset.pressed.connect(_reset_settings)
	var done := Kit.button(modal, "完成", Vector2(337, 251), 129, 44, "primary", 14)
	done.pressed.connect(_close_modal)


func _modal_centered(size: Vector2, title: String) -> Panel:
	var pos := Vector2((DESIGN_SIZE.x - size.x) * 0.5, (DESIGN_SIZE.y - size.y) * 0.5)
	var panel := Kit.panel(_modal_root, pos, size, Kit.PANEL, Color("66746a"), 4, 16)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.label(panel, title, Vector2(20, 12), 22, Kit.TEXT)
	var close := Kit.button(panel, "×", Vector2(size.x - 61, 6), 44, 44, "solid", 14)
	close.pressed.connect(_close_modal)
	Kit.line(panel, Vector2(20, 56), size.x - 40, Color("334037"))
	return panel


func _set_ui_scale(value: int) -> void:
	_settings_scale = 125 if value == 125 else 100
	_save_settings()
	_build_modal()


func _toggle_hex_numbers() -> void:
	_settings_hex = not _settings_hex
	_save_settings()
	_build_modal()


func _reset_settings() -> void:
	_settings_scale = 100
	_settings_hex = true
	_save_settings()
	_build_modal()


func _build_music_modal() -> void:
	var panel := _modal_centered(Vector2(462, 250), "音乐播放器")
	var track := _track_info()
	var box := Kit.panel(panel, Vector2(20, 73), Vector2(422, 88), Kit.PANEL_DEEP, Color("3b453d"), 3)
	var bar_color := Kit.TEXT_2 if _music_playing and not _music_muted else Kit.TEXT_DIM
	Kit.equalizer(box, Vector2(16, 43), bar_color)
	Kit.label(box, str(track.title), Vector2(49, 17), 19, Kit.TEXT)
	Kit.label(box, str(track.sub), Vector2(49, 53), 12, Color("9faea1"))
	Kit.label_box(box, _music_status(), Rect2(340, 23, 68, 18), 11,
		Color("9faea1") if not (_music_playing and not _music_muted) else Kit.GOOD_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	var toggle := Kit.button(panel, "暂停播放" if _music_playing else "继续播放",
		Vector2(20, 182), 126, 46, "primary", 14)
	toggle.pressed.connect(_toggle_music_play)
	var mute := Kit.button(panel, "取消静音" if _music_muted else "静音",
		Vector2(154, 182), 106, 46, "solid", 14)
	mute.pressed.connect(_toggle_music_mute)


func _music_status() -> String:
	if _music_muted and not _music_playing:
		return "已暂停 / 静音"
	if _music_muted:
		return "已静音"
	if _music_playing:
		return "播放"
	return "已暂停"


func _toggle_music_play() -> void:
	_music_playing = not _music_playing
	_build_modal()


func _toggle_music_mute() -> void:
	_music_muted = not _music_muted
	_build_modal()


func _open_faction_for_selected() -> void:
	var scenario := _scenario_by_id(_selected_scenario)
	if scenario.is_empty() or str(scenario.get("status", "")) == "locked":
		return
	if _faction_scenario != _selected_scenario:
		_faction = ""
		_modal_faction = ""
		if _active_track == "faction":
			_active_track = "menu"
	_modal = "faction"
	_build_modal()


func _build_faction_modal() -> void:
	var panel := _modal_centered(Vector2(548, 342), "选择阵营")
	var scenario := _scenario_by_id(_selected_scenario)
	var work_row := _work_row(_selected_work)
	var year := str(work_row.get("year", "1944"))
	Kit.label(panel, str(scenario.get("title", "")), Vector2(20, 69), 16, Kit.TEXT)
	Kit.label_box(panel, "%s / %s" % [str(work_row.get("title", "")), year], Rect2(360, 72, 168, 18), 12, Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var card_positions := {"axis": Vector2(20, 102), "soviet": Vector2(278, 102)}
	for faction: String in ["axis", "soviet"]:
		var selected: bool = _modal_faction == faction
		var card := Kit.panel(panel, card_positions[faction], Vector2(250, 81),
			Color("212a23") if selected else Kit.PANEL_DEEP,
			Color("809085") if selected else Color("3b453d"), 3)
		if selected:
			var indicator := ColorRect.new()
			indicator.color = Kit.TEXT_2
			indicator.position = Vector2.ZERO
			indicator.size = Vector2(3, 81)
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(indicator)
		Kit.label(card, "轴心" if faction == "axis" else "苏联", Vector2(16, 12), 15,
			Kit.TEXT if selected else Kit.TEXT_MAIN)
		var music := _faction_music(_selected_work, faction)
		Kit.label(card, str(music.title), Vector2(16, 42), 12, Kit.TEXT_MUTED)
		Kit.label_box(card, "已选" if selected else "选择", Rect2(180, 16, 50, 18), 11,
			Kit.TEXT_2 if selected else Color("9faea1"), HORIZONTAL_ALIGNMENT_RIGHT)
		Kit.hit(card, Vector2.ZERO, Vector2(250, 81), _select_faction.bind(faction))
	var music_box := Kit.panel(panel, Vector2(20, 198), Vector2(508, 58), Kit.PANEL_DEEP, Color("3b453d"), 3)
	Kit.equalizer(music_box, Vector2(18, 37), Kit.TEXT_2 if _modal_faction != "" else Kit.TEXT_DIM)
	if _modal_faction == "":
		Kit.label(music_box, "选择阵营后切换音乐", Vector2(46, 10), 14, Kit.TEXT_2)
		Kit.label(music_box, "主菜单音乐 · 第二圆舞曲", Vector2(46, 33), 11, Color("9faea1"))
	else:
		var track := _faction_music(_selected_work, _modal_faction)
		Kit.label(music_box, str(track.title), Vector2(46, 10), 14, Kit.TEXT_MAIN)
		Kit.label(music_box, "%s · %s · %d 首" % [year, "轴心" if _modal_faction == "axis" else "苏联", int(track.count)],
			Vector2(46, 33), 11, Color("9faea1"))
		Kit.label_box(music_box, "播放", Rect2(430, 21, 52, 18), 11, Color("9faea1"), HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.line(panel, Vector2(20, 273), 508, Color("3b453d"))
	var back := Kit.button(panel, "返回剧本", Vector2(20, 284), 126, 44, "solid", 14)
	back.pressed.connect(_close_modal)
	var confirm := Kit.button(panel, "确认阵营", Vector2(399, 284), 129, 44,
		"primary" if _modal_faction != "" else "muted", 14)
	if _modal_faction == "":
		confirm.disabled = true
		confirm.mouse_default_cursor_shape = Control.CURSOR_ARROW
	confirm.pressed.connect(_confirm_faction)


func _select_faction(faction: String) -> void:
	_modal_faction = faction
	_build_modal()


func _confirm_faction() -> void:
	if _modal_faction == "":
		return
	_faction = _modal_faction
	_faction_work = _selected_work
	_faction_scenario = _selected_scenario
	_active_track = "faction"
	_modal = "preview"
	_build_modal()


func _build_preview_modal() -> void:
	var panel := _modal_centered(Vector2(452, 242), "开局预览")
	var scenario := _scenario_by_id(_selected_scenario)
	var work_title := str(_work_row(_selected_work).get("title", _selected_work))
	Kit.label(panel, str(scenario.get("title", "")), Vector2(20, 70), 22, Kit.TEXT)
	Kit.label(panel, "%s / %s / %s" % [work_title, _dotted_date(str(scenario.get("date", ""))),
		_turns_text(str(scenario.get("turns", "")))], Vector2(20, 107), 12, Kit.TEXT_MUTED)
	Kit.line(panel, Vector2(20, 146), 412, Color("3b453d"))
	Kit.label(panel, "已选定本地对局的剧本", Vector2(20, 161), 11, Color("9faea1"))
	var start := Kit.button(panel, "开始对局", Vector2(20, 182), 126, 44, "main", 14, true)
	start.pressed.connect(_launch_selected_solo)
	var back := Kit.button(panel, "返回剧本", Vector2(306, 182), 126, 44, "primary", 14)
	back.pressed.connect(func() -> void:
		_modal = ""
		_modal_faction = ""
		_build_modal())


func _build_optional_modal() -> void:
	var panel := _modal_centered(Vector2(520, 384), "可选规则")
	var scenario := _scenario_by_id(_selected_scenario)
	var picked := _selected_optional_rules()
	var items := _pregame_option_items()
	var forbidden := bool(_pregame_scenario_meta(_selected_scenario).get("optionalRulesForbidden", false))
	Kit.label(panel, str(scenario.get("title", "")), Vector2(20, 68), 15, Kit.TEXT)
	Kit.label_box(panel, "本剧本不采用可选规则" if forbidden else "已选 %d / %d" % [picked.size(), items.size()],
		Rect2(340, 70, 160, 18), 12, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT)
	var y := 96.0
	for entry: Dictionary in items:
		var id := str(entry.id)
		var on := _optional_rules.has(id) and not forbidden
		var row := Kit.panel(panel, Vector2(20, y), Vector2(480, 32),
			Color("1b211c") if on else Kit.PANEL_DEEP,
			Color("4d5c50") if on else Kit.BORDER, 2)
		if on:
			var indicator := ColorRect.new()
			indicator.color = Kit.TEXT_2
			indicator.position = Vector2.ZERO
			indicator.size = Vector2(2, 32)
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(indicator)
		Kit.label(row, str(entry.label), Vector2(14, 6), 13, Kit.TEXT_MAIN if on else Kit.TEXT_2)
		Kit.switch_view(row, Vector2(422, 5), on)
		if not forbidden:
			Kit.hit(row, Vector2.ZERO, Vector2(480, 32), _toggle_optional.bind(id))
		y += 36.0
	Kit.line(panel, Vector2(20, 316), 480, Color("334037"))
	if not picked.is_empty():
		var clear := Kit.button(panel, "清空", Vector2(20, 326), 88, 44, "solid", 13)
		clear.pressed.connect(_clear_optional_rules)
	var done := Kit.button(panel, "完成", Vector2(371, 326), 129, 44, "primary", 14)
	done.pressed.connect(_close_modal)


func _toggle_optional(id: String) -> void:
	if bool(_pregame_scenario_meta(_selected_scenario).get("optionalRulesForbidden", false)):
		return
	if _optional_rules.has(id):
		_optional_rules.erase(id)
	else:
		_optional_rules[id] = true
	_build_modal()


func _clear_optional_rules() -> void:
	_optional_rules.clear()
	_build_modal()


func _selected_optional_rules() -> Array:
	if bool(_pregame_scenario_meta(_selected_scenario).get("optionalRulesForbidden", false)):
		return []
	var picked := []
	for entry: Dictionary in _pregame_option_items():
		if _optional_rules.has(str(entry.id)):
			picked.append(str(entry.id))
	return picked


# ── 联机大厅 / 房间（本地 UI 壳） ──────────────────────────────────────────


func _go_lobby() -> void:
	_page = "lobby"
	_modal = ""
	_render()


func _ensure_preview_room() -> void:
	if _online_room.is_empty():
		_online_room = {
			"name": "斯摩棱斯克夜战", "code": "K7Q4M2", "roomType": "2p", "work": "smolensk",
			"host": true, "faction": "axis", "owner": _online_player_id, "scenario": "",
		}
		_online_room_scenario = ""


func _build_lobby() -> void:
	_online_header("联机大厅", "主菜单", _go_home, 86)
	var left := Kit.panel(_page_root, Vector2(24, 72), Vector2(550, 326), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(left, "大厅房间", Vector2(14, 15), 18, Kit.TEXT)
	var filter := ""
	if _online_search_edit != null and is_instance_valid(_online_search_edit):
		filter = _online_search_edit.text.strip_edges().to_lower()
	var visible_rooms: Array = []
	for room_value: Variant in _online_rooms:
		var room: Dictionary = room_value
		var hay := "%s %s %s" % [str(room.name), str(room.owner), str(room.code)]
		if filter == "" or hay.to_lower().contains(filter):
			visible_rooms.append(room)
	Kit.label(left, "%d 间" % visible_rooms.size(), Vector2(105, 21), 12, Color("9faea1"))
	var refresh := Kit.button(left, "刷新", Vector2(448, 7), 90, 44, "solid", 14)
	refresh.pressed.connect(_open_refresh)
	var search := Kit.line_edit(left, Vector2(12, 57), Vector2(526, 44), filter, "搜索房间名、房主 ID 或房间号")
	search.text_changed.connect(func(_value: String) -> void:
		_online_search_edit = search
		call_deferred("_render_lobby_list"))
	_online_search_edit = search
	Kit.label(left, "房间 / 房间号", Vector2(25, 112), 11, Color("9faea1"))
	Kit.label(left, "模式", Vector2(264, 112), 11, Color("9faea1"))
	Kit.label(left, "人数", Vector2(372, 112), 11, Color("9faea1"))
	for index in visible_rooms.size():
		var room: Dictionary = visible_rooms[index]
		var pos := Vector2(12, 136 + index * 70)
		var card := Kit.panel(left, pos, Vector2(526, 62), Kit.PANEL_ALT, Kit.BORDER_SOFT, 3)
		Kit.label(card, str(room.name), Vector2(13, 9), 16, Kit.TEXT)
		Kit.label(card, "%s  /  房主 %s" % [str(room.code), str(room.owner)], Vector2(13, 35), 12, Color("9faea1"))
		Kit.label(card, str(room.mode), Vector2(252, 22), 13, Color("dce6dd"))
		Kit.label(card, str(room.count), Vector2(361, 23), 13, Color("9faea1"), true)
		var join := Kit.button(card, "加入", Vector2(437, 9), 78, 44, "solid", 14)
		join.pressed.connect(_open_join_modal.bind(room))

	var right := Kit.panel(_page_root, Vector2(588, 72), Vector2(284, 326), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(right, "我的 ID", Vector2(14, 16), 17, Kit.TEXT)
	var id_edit := Kit.line_edit(right, Vector2(14, 49), Vector2(256, 44), _online_player_id)
	id_edit.text_changed.connect(func(value: String) -> void:
		_online_player_id = value.strip_edges() if value.strip_edges() != "" else "地图员"
		_save_settings())
	Kit.label(right, "作品", Vector2(14, 107), 12, Color("9faea1"))
	var work_title := "斯摩棱斯克" if _online_room.is_empty() else str(_work_row(str(_online_room.get("work", "smolensk"))).get("title", "斯摩棱斯克"))
	Kit.label(right, work_title, Vector2(14, 125), 18, Kit.TEXT)
	Kit.line(right, Vector2(14, 162), 256)
	var create := Kit.button(right, "创建房间", Vector2(14, 175), 256, 46, "primary", 14)
	create.pressed.connect(_open_create_modal)
	var restore := Kit.button(right, "恢复上次房间", Vector2(14, 231), 256, 46, "solid", 14)
	restore.pressed.connect(_open_restore_modal)


func _render_lobby_list() -> void:
	if _page == "lobby" and _modal == "":
		_render()


func _open_refresh() -> void:
	_modal = "refresh"
	_build_modal()
	get_tree().create_timer(0.65).timeout.connect(_finish_refresh)


func _finish_refresh() -> void:
	if not is_inside_tree():
		return
	if _modal == "refresh":
		_close_modal()


func _build_refresh_modal() -> void:
	var panel := _modal_centered(Vector2(386, 138), "刷新")
	Kit.label(panel, "正在刷新房间列表…", Vector2(20, 72), 13, Kit.TEXT_MUTED)


func _open_join_modal(room: Dictionary) -> void:
	_modal_join_room = room.duplicate(true)
	_join_id_text = _online_player_id
	_join_pass_text = ""
	_modal = "join"
	_build_modal()


func _build_join_modal() -> void:
	var panel := _modal_centered(Vector2(548, 354), "加入房间")
	var room := _modal_join_room
	Kit.label(panel, str(room.get("name", "")), Vector2(20, 72), 18, Kit.TEXT)
	Kit.label_box(panel, "%s  /  %s" % [str(room.get("code", "")), str(room.get("mode", ""))],
		Rect2(318, 75, 210, 18), 13, Kit.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.label(panel, "我的 ID", Vector2(20, 106), 12, Color("a0af9f"))
	Kit.label(panel, "房间密码", Vector2(281, 106), 12, Color("a0af9f"))
	var id_edit := Kit.line_edit(panel, Vector2(20, 127), Vector2(247, 44), _join_id_text)
	id_edit.text_changed.connect(func(value: String) -> void:
		_join_id_text = value)
	var pass_edit := Kit.line_edit(panel, Vector2(281, 127), Vector2(247, 44), _join_pass_text, "••••••", true)
	pass_edit.text_changed.connect(func(value: String) -> void:
		_join_pass_text = value)
	Kit.label(panel, "房主执轴心，你将以苏联加入。" if str(room.get("roomType", "2p")) == "2p" else "你将以苏联南席位加入，空席由其他玩家补上。",
		Vector2(20, 190), 13, Color("a0af9f"))
	Kit.line(panel, Vector2(20, 272), 508, Color("334037"))
	var cancel := Kit.button(panel, "取消", Vector2(20, 300), 100, 44, "solid", 14)
	cancel.pressed.connect(_close_modal)
	var join := Kit.button(panel, "加入房间", Vector2(393, 300), 135, 44, "primary", 14)
	join.pressed.connect(_confirm_join_room)


func _confirm_join_room() -> void:
	var room: Dictionary = _modal_join_room
	var trimmed_id := _join_id_text.strip_edges()
	if trimmed_id != "":
		_online_player_id = trimmed_id
		_save_settings()
	_online_room = {
		"name": str(room.get("name", "斯摩棱斯克夜战")), "code": str(room.get("code", "K7Q4M2")),
		"roomType": str(room.get("roomType", "2p")), "work": str(room.get("work", "smolensk")),
		"host": false, "faction": "soviet", "owner": str(room.get("owner", "北线指挥")),
		"scenario": str(room.get("scenario", "00-vitebsk")),
	}
	_online_room_scenario = str(_online_room.scenario)
	_online_last_room = _online_room.duplicate(true)
	_room_chat.clear()
	_go_room()


func _open_create_modal() -> void:
	_modal_create_type = "2p"
	_modal_create_faction = "axis"
	_create_name_text = "斯摩棱斯克夜战"
	_create_pass_text = ""
	_modal_name_edit = null
	_modal_pass_edit = null
	_modal = "create"
	_build_modal()


func _build_create_modal() -> void:
	var height := 366.0
	var panel := _modal_centered(Vector2(548, height), "创建房间")
	Kit.label(panel, "房间名", Vector2(20, 68), 12, Color("a0af9f"))
	Kit.label(panel, "房间密码", Vector2(281, 68), 12, Color("a0af9f"))
	_modal_name_edit = Kit.line_edit(panel, Vector2(20, 89), Vector2(247, 44), _create_name_text)
	_modal_name_edit.text_changed.connect(func(value: String) -> void:
		_create_name_text = value)
	_modal_pass_edit = Kit.line_edit(panel, Vector2(281, 89), Vector2(247, 44), _create_pass_text, "••••••", true)
	_modal_pass_edit.text_changed.connect(func(value: String) -> void:
		_create_pass_text = value)
	Kit.label(panel, "房间模式", Vector2(20, 145), 12, Color("a0af9f"))
	for item in [["2p", "双人房", 20.0, 116.0], ["2v2", "2v2 团队房", 144.0, 130.0]]:
		var active := _modal_create_type == str(item[0])
		var mode_btn := Kit.button(panel, str(item[1]), Vector2(float(item[2]), 166), float(item[3]), 44,
			"primary" if active else "solid", 14)
		mode_btn.pressed.connect(_set_create_type.bind(str(item[0])))
	Kit.label(panel, "建房后由房主选择剧本", Vector2(291, 179), 12, Color("a0af9f"))
	Kit.label(panel, "房主阵营", Vector2(20, 224), 12, Color("a0af9f"))
	for item in [["axis", "轴心", 20.0], ["soviet", "苏联", 114.0]]:
		var active := _modal_create_faction == str(item[0])
		var faction_btn := Kit.button(panel, str(item[1]), Vector2(float(item[2]), 243), 86, 44,
			"primary" if active else "solid", 14)
		faction_btn.pressed.connect(_set_create_faction.bind(str(item[0])))
	Kit.label(panel, "对手加入后执另一方", Vector2(229, 257), 12, Color("a0af9f"))
	Kit.line(panel, Vector2(20, 300), 508, Color("3b453d"))
	var cancel := Kit.button(panel, "取消", Vector2(20, 310), 100, 44, "solid", 14)
	cancel.pressed.connect(_close_modal)
	var create := Kit.button(panel, "创建房间并选剧本", Vector2(350, 310), 178, 44, "primary", 14)
	create.pressed.connect(_confirm_create_room)


func _set_create_type(value: String) -> void:
	_modal_create_type = value
	_build_modal()


func _set_create_faction(value: String) -> void:
	_modal_create_faction = value
	_build_modal()


func _confirm_create_room() -> void:
	var room_name := "斯摩棱斯克夜战"
	if not _create_name_text.strip_edges().is_empty():
		room_name = _create_name_text.strip_edges()
	var code := _room_code_for(room_name, _modal_create_type)
	_online_room = {
		"name": room_name, "code": code, "roomType": _modal_create_type, "work": "smolensk",
		"host": true, "faction": _modal_create_faction, "owner": _online_player_id,
		"scenario": "",
	}
	_online_room_scenario = ""
	_online_last_room = _online_room.duplicate(true)
	_room_chat.clear()
	_go_online_scenarios()


func _room_code_for(name: String, room_type: String) -> String:
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var seed_value := hash(name + room_type)
	var out := ""
	for index in 6:
		seed_value = (seed_value * 1103515245 + 12345) & 0x7fffffff
		out += alphabet[seed_value % alphabet.length()]
	return out


func _go_room() -> void:
	_page = "room"
	_modal = ""
	_render()


func _open_leave_modal() -> void:
	_modal = "leave"
	_build_modal()


func _build_leave_modal() -> void:
	var panel := _modal_centered(Vector2(454, 215), "离开房间")
	Kit.label(panel, "离开房间后会释放当前席位。", Vector2(20, 76), 13, Kit.TEXT_MUTED)
	Kit.line(panel, Vector2(20, 143), 414, Color("3b453d"))
	var cancel := Kit.button(panel, "留在房间", Vector2(20, 155), 118, 44, "solid", 14)
	cancel.pressed.connect(_close_modal)
	var leave := Kit.button(panel, "离开", Vector2(308, 155), 126, 44, "danger", 14)
	leave.pressed.connect(_leave_room)


func _leave_room() -> void:
	_online_room = {}
	_modal = ""
	_go_lobby()


func _build_room() -> void:
	_ensure_preview_room()
	var room := _online_room
	var host := bool(room.get("host", true))
	var mode_2v2 := str(room.get("roomType", "2p")) == "2v2"
	var faction_label := "轴心" if str(room.get("faction", "axis")) == "axis" else "苏联"
	_online_header("联机房间", "离开房间", _open_leave_modal, 106)
	# 顶部摘要
	var summary := Kit.panel(_page_root, Vector2(24, 71), Vector2(848, 60), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(summary, str(room.get("name", "")), Vector2(14, 7), 18, Kit.TEXT)
	var sub_mode := "2v2 团队房" if mode_2v2 else "双人房"
	Kit.label(summary, "%s  /  你执%s" % [sub_mode, faction_label], Vector2(15, 36), 12, Color("a0af9f"))
	Kit.label(summary, "房间号", Vector2(405, 22), 12, Color("a0af9f"))
	Kit.label(summary, str(room.get("code", "")), Vector2(468, 21), 16, Color("dce6dd"), true)
	var badge := Kit.panel(summary, Vector2(610, 18), Vector2(68, 24), Kit.GOOD_BG, Kit.GOOD_BORDER, 2)
	Kit.label_box(badge, "等待开局", Rect2(0, 0, 68, 24), 11, Kit.GOOD_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label(badge)
	var count_text := _room_count(host, mode_2v2)
	Kit.label_box(summary, count_text, Rect2(775, 22, 58, 18), 13, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT, true)

	var members := _build_room_members(room, host, mode_2v2)
	if not mode_2v2:
		Kit.label(members, "席位固定为房主与客人", Vector2(13, 160), 12, Color("a0af9f"))
	if mode_2v2:
		_build_room_chat_panel(host)
	else:
		_build_room_scenario_panel(room, host)


func _build_room_members(room: Dictionary, host: bool, mode_2v2: bool) -> Panel:
	var members := Kit.panel(_page_root, Vector2(24, 143), Vector2(407, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(members, "房间成员", Vector2(13, 12), 17, Kit.TEXT)
	var slots := _room_member_slots(room)
	for index in slots.size():
		var slot: Dictionary = slots[index]
		var y := 48.0 + index * 51.0 if not mode_2v2 else 43.0 + index * 46.0
		var row := Kit.panel(members, Vector2(11, y), Vector2(384, 42), Kit.PANEL_DEEP, Kit.BORDER_SOFT, 2)
		var is_soviet := str(slot.get("side", "axis")) == "soviet"
		var tint := Kit.SIDE_WARM if is_soviet else Kit.SIDE_COOL
		var indicator := ColorRect.new()
		indicator.color = tint
		indicator.position = Vector2.ZERO
		indicator.size = Vector2(3, 42)
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(indicator)
		Kit.label(row, str(slot.get("slot", "")), Vector2(12, 12), 13, tint)
		var occupant := str(slot.get("occupant", ""))
		if occupant == "":
			Kit.label(row, "空席", Vector2(90, 12), 13, Color("829181"))
		else:
			Kit.label(row, occupant, Vector2(90, 12), 13, Color("dce6dd"))
			var tag := str(slot.get("tag", ""))
			if tag != "":
				Kit.label_box(row, tag, Rect2(250, 13, 122, 16), 11, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT)
	return members


func _build_room_scenario_panel(room: Dictionary, host: bool) -> void:
	var right := Kit.panel(_page_root, Vector2(443, 143), Vector2(429, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(right, "当前剧本", Vector2(14, 13), 17, Kit.TEXT)
	Kit.line(right, Vector2(14, 46), 401, Kit.BORDER_SOFT)
	var scenario := _scenario_by_id(str(room.get("scenario", "")))
	if scenario.is_empty():
		Kit.label(right, "尚未选择剧本", Vector2(14, 66), 19, Kit.TEXT)
		if host:
			Kit.label(right, "你可以先选剧本，再进入初设。", Vector2(14, 105), 13, Color("dce6dd"))
			var pick := Kit.button(right, "去选剧本", Vector2(14, 190), 146, 45, "primary", 14)
			pick.pressed.connect(_go_online_scenarios)
		else:
			Kit.label(right, "等待房主选择剧本。", Vector2(14, 105), 13, Color("dce6dd"))
		return
	Kit.label(right, str(scenario.get("title", "")), Vector2(14, 66), 19, Kit.TEXT)
	Kit.label(right, "%s  /  %s" % [_dotted_date(str(scenario.get("date", ""))), _turns_text(str(scenario.get("turns", "")))],
		Vector2(14, 105), 13, Color("dce6dd"))
	Kit.label(right, "房主进入初设后，客人会自动进入棋桌。" if host else "房主进入初设后，你会自动进入棋桌。",
		Vector2(14, 198), 13, Color("a0af9f"))


func _build_room_chat_panel(host: bool) -> void:
	var chat := Kit.panel(_page_root, Vector2(443, 143), Vector2(429, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(chat, "房间聊天", Vector2(14, 13), 17, Kit.TEXT)
	Kit.label_box(chat, "%d 条" % _room_chat.size(), Rect2(345, 17, 70, 16), 12, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT)
	Kit.line(chat, Vector2(14, 46), 401, Kit.BORDER_SOFT)
	if _room_chat.is_empty():
		Kit.label(chat, "还没有消息。", Vector2(14, 69), 13, Color("a0af9f"))
	else:
		var y_msg := 62.0
		for i in range(maxi(0, _room_chat.size() - 4), _room_chat.size()):
			Kit.label_box(chat, str(_room_chat[i]), Rect2(14, y_msg, 401, 20), 12, Kit.TEXT_2)
			y_msg += 21.0
	if host:
		var pick := Kit.button(chat, "去选剧本", Vector2(14, 153), 128, 44, "primary", 14)
		pick.pressed.connect(_go_online_scenarios)
	var chat_edit := Kit.line_edit(chat, Vector2(14, 200), Vector2(286, 44), "", "发一句话给同桌")
	chat_edit.text_changed.connect(func(_value: String) -> void:
		_room_chat_edit = chat_edit)
	_room_chat_edit = chat_edit
	var send := Kit.button(chat, "发送", Vector2(311, 200), 105, 44, "solid", 14)
	send.pressed.connect(_send_chat)


func _build_online_init() -> void:
	_ensure_preview_room()
	var room := _online_room
	var mode_2v2 := str(room.get("roomType", "2p")) == "2v2"
	var faction_label := "轴心" if str(room.get("faction", "axis")) == "axis" else "苏联"
	if str(room.get("scenario", "")) == "" and _online_room_scenario != "":
		room["scenario"] = _online_room_scenario
	_online_header("初设中", "离开房间", _open_leave_modal, 106)
	var summary := Kit.panel(_page_root, Vector2(24, 71), Vector2(848, 60), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(summary, str(room.get("name", "")), Vector2(14, 7), 18, Kit.TEXT)
	Kit.label(summary, "%s  /  你执%s" % ["2v2 团队房" if mode_2v2 else "双人房", faction_label], Vector2(15, 36), 12, Color("a0af9f"))
	Kit.label(summary, "房间号", Vector2(405, 22), 12, Color("a0af9f"))
	Kit.label(summary, str(room.get("code", "")), Vector2(468, 21), 16, Color("dce6dd"), true)
	var badge := Kit.panel(summary, Vector2(610, 18), Vector2(56, 24), Color("302820"), Color("554533"), 2)
	Kit.label_box(badge, "初设中", Rect2(0, 0, 56, 24), 11, Color("e5c49a"), HORIZONTAL_ALIGNMENT_CENTER)
	_center_label(badge)
	Kit.label_box(summary, _room_count(bool(room.get("host", true)), mode_2v2), Rect2(775, 22, 58, 18), 13, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT, true)
	var members := _build_room_members(room, bool(room.get("host", true)), mode_2v2)
	if not mode_2v2:
		Kit.label(members, "席位固定为房主与客人", Vector2(13, 160), 12, Color("a0af9f"))

	var right := Kit.panel(_page_root, Vector2(443, 143), Vector2(429, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(right, "初设顺序", Vector2(14, 13), 17, Kit.TEXT)
	Kit.line(right, Vector2(14, 46), 401, Kit.BORDER_SOFT)
	var scenario := _scenario_by_id(str(room.get("scenario", "")))
	Kit.label(right, str(scenario.get("title", "尚未选择剧本")), Vector2(14, 60), 19, Kit.TEXT)
	Kit.label(right, "苏联先布设，双方各自确认本方初设。", Vector2(14, 103), 13, Color("dce6dd"))
	Kit.label(right, "双方确认后，由房主完成初设并开局。", Vector2(14, 129), 13, Color("dce6dd"))
	Kit.label(right, "正在布设：苏联", Vector2(14, 174), 14, Color("e5c49a"))
	Kit.label(right, "等待双方确认", Vector2(14, 210), 12, Color("a0af9f"))


func _room_count(host: bool, mode_2v2: bool) -> String:
	if mode_2v2:
		return "1 / 4" if host else "3 / 4"
	return "1 / 2" if host else "2 / 2"


func _room_member_slots(room: Dictionary) -> Array:
	var host := bool(room.get("host", true))
	var mode_2v2 := str(room.get("roomType", "2p")) == "2v2"
	if not mode_2v2:
		if host:
			return [
				{"side": "axis", "slot": "轴心", "occupant": _online_player_id, "tag": "房主 · 你"},
				{"side": "soviet", "slot": "苏联", "occupant": "", "tag": ""},
			]
		return [
			{"side": "axis", "slot": "轴心", "occupant": str(room.get("owner", "北线指挥")), "tag": "房主"},
			{"side": "soviet", "slot": "苏联", "occupant": _online_player_id, "tag": "你"},
		]
	if host:
		return [
			{"side": "axis", "slot": "轴心北", "occupant": _online_player_id, "tag": "房主 · 你"},
			{"side": "axis", "slot": "轴心南", "occupant": "", "tag": ""},
			{"side": "soviet", "slot": "苏联北", "occupant": "", "tag": ""},
			{"side": "soviet", "slot": "苏联南", "occupant": "", "tag": ""},
		]
	return [
		{"side": "axis", "slot": "轴心北", "occupant": str(room.get("owner", "方面军司令")), "tag": "房主"},
		{"side": "axis", "slot": "轴心南", "occupant": "", "tag": ""},
		{"side": "soviet", "slot": "苏联北", "occupant": "北线指挥", "tag": ""},
		{"side": "soviet", "slot": "苏联南", "occupant": _online_player_id, "tag": "你"},
	]


func _send_chat() -> void:
	if _room_chat_edit == null or not is_instance_valid(_room_chat_edit):
		return
	var message := _room_chat_edit.text.strip_edges()
	if message == "":
		return
	_room_chat.append("%s：%s" % [_online_player_id, message])
	_room_chat_edit.text = ""
	_render()


func _go_online_scenarios() -> void:
	_ensure_preview_room()
	var rows := _work_scenarios(str(_online_room.get("work", "smolensk")))
	if _online_room_scenario == "" and not rows.is_empty():
		_online_room_scenario = str(rows[0].get("scenarioId", ""))
	if _online_room_scenario == "" or _scenario_by_id(_online_room_scenario).is_empty():
		if not rows.is_empty():
			_online_room_scenario = str(rows[0].get("scenarioId", ""))
	_page = "online-scenarios"
	_modal = ""
	_render()


func _build_online_scenarios() -> void:
	_ensure_preview_room()
	var room := _online_room
	var host := bool(room.get("host", true))
	var mode_2v2 := str(room.get("roomType", "2p")) == "2v2"
	_online_header("联机选剧本", "离开房间", _open_leave_modal, 106)
	var summary := Kit.panel(_page_root, Vector2(24, 71), Vector2(848, 60), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(summary, str(room.get("name", "")), Vector2(14, 7), 18, Kit.TEXT)
	Kit.label(summary, "%s  /  %s" % ["2v2 团队房" if mode_2v2 else "双人房", "你是房主" if host else "你执%s" % ("轴心" if str(room.get("faction", "axis")) == "axis" else "苏联")],
		Vector2(15, 36), 12, Color("a0af9f"))
	Kit.label(summary, "房间号", Vector2(405, 22), 12, Color("a0af9f"))
	Kit.label(summary, str(room.get("code", "")), Vector2(468, 21), 16, Color("dce6dd"), true)
	var badge := Kit.panel(summary, Vector2(610, 18), Vector2(68, 24), Kit.GOOD_BG, Kit.GOOD_BORDER, 2)
	Kit.label_box(badge, "等待开局", Rect2(0, 0, 68, 24), 11, Kit.GOOD_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_center_label(badge)
	Kit.label_box(summary, _room_count(host, mode_2v2), Rect2(775, 22, 58, 18), 13, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT, true)

	var rows := _work_scenarios(str(room.get("work", "smolensk")))
	if _online_room_scenario == "" or _scenario_by_id(_online_room_scenario).is_empty():
		if not rows.is_empty():
			_online_room_scenario = str(rows[0].get("scenarioId", ""))
	var left := Kit.panel(_page_root, Vector2(24, 143), Vector2(368, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	Kit.label(left, "为房间选择剧本" if host else "房间剧本", Vector2(14, 13), 16, Kit.TEXT)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(13, 47)
	scroll.size = Vector2(342, 100)
	left.add_child(scroll)
	Kit.style_scroll(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for entry: Dictionary in rows:
		var sid := str(entry.get("scenarioId", ""))
		var selected := sid == _online_room_scenario
		var row := Panel.new()
		row.custom_minimum_size = Vector2(335, 46)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", Kit.box(
			Color("28362b") if selected else Kit.PANEL_DEEP,
			Kit.BORDER_STRONG if selected else Kit.BORDER_SOFT, 1, 3))
		list.add_child(row)
		if selected:
			var indicator := ColorRect.new()
			indicator.color = Kit.TEXT_2
			indicator.position = Vector2.ZERO
			indicator.size = Vector2(3, 46)
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(indicator)
		Kit.label(row, str(entry.get("title", "")), Vector2(13, 13), 14, Kit.TEXT_2 if selected else Color("dce6dd"))
		if selected:
			Kit.label_box(row, "已选", Rect2(294, 15, 34, 16), 12, Color("a0af9f"), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			Kit.label(row, "›", Vector2(320, 13), 14, Color("a0af9f"))
		if host:
			Kit.hit(row, Vector2.ZERO, Vector2(335, 46), _select_online_scenario.bind(sid))
	var back := Kit.button(left, "返回房间", Vector2(13, 196), 112, 44, "solid", 14)
	back.pressed.connect(_go_room)

	var scenario := _scenario_by_id(_online_room_scenario)
	var right := Kit.panel(_page_root, Vector2(406, 143), Vector2(466, 255), Kit.PANEL, Kit.BORDER_SOFT, 3)
	if scenario.is_empty():
		Kit.label(right, "请选择剧本", Vector2(20, 30), 20, Kit.TEXT_MUTED)
		return
	Kit.label(right, str(scenario.get("title", "")), Vector2(19, 26), 27, Kit.TEXT)
	Kit.label(right, "%s  /  %s" % [_dotted_date(str(scenario.get("date", ""))), _turns_text(str(scenario.get("turns", "")))],
		Vector2(20, 79), 14, Color("dce6dd"))
	Kit.label(right, "苏联先布设，轴心先行动。", Vector2(20, 116), 13, Color("a0af9f"))
	Kit.label(right, "房主进入初设后，客人会自动进入棋桌。" if host else "等待房主进入初设。",
		Vector2(20, 145), 13, Color("a0af9f"))
	Kit.line(right, Vector2(19, 183), 428, Color("3b453d"))
	var enter_btn := Kit.button(right, "进入初设", Vector2(19, 196), 136, 44,
		"primary" if host else "muted", 14)
	if host:
		enter_btn.pressed.connect(_online_enter_setup)
	else:
		enter_btn.disabled = true
		enter_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _select_online_scenario(id: String) -> void:
	_online_room_scenario = id
	if not _online_room.is_empty():
		_online_room["scenario"] = id
		_online_last_room = _online_room.duplicate(true)
	_render()


func _online_enter_setup() -> void:
	if _online_room_scenario != "":
		_online_room["scenario"] = _online_room_scenario
		_online_last_room = _online_room.duplicate(true)
	_page = "init"
	_modal = ""
	_render()


func _build_notice_modal() -> void:
	var panel := _modal_centered(Vector2(420, 180), "提示")
	Kit.label_box(panel, _notice_text, Rect2(20, 72, 380, 42), 13, Kit.TEXT_MUTED)
	var ok := Kit.button(panel, "确定", Vector2(271, 121), 129, 44, "primary", 14)
	ok.pressed.connect(_close_modal)


func _open_restore_modal() -> void:
	_modal = "restore"
	_build_modal()


func _build_restore_modal() -> void:
	var panel := _modal_centered(Vector2(470, 252), "恢复上次房间")
	if _online_last_room.is_empty():
		Kit.label(panel, "暂无可恢复的上次房间。", Vector2(20, 76), 13, Kit.TEXT_MUTED)
	else:
		var last_seat := "轴心" if str(_online_last_room.get("faction", "axis")) == "axis" else "苏联"
		Kit.label(panel, str(_online_last_room.get("name", "")), Vector2(20, 76), 19, Kit.TEXT)
		Kit.label(panel, "房间号 %s  /  上次席位：%s" % [str(_online_last_room.get("code", "")), last_seat],
			Vector2(20, 124), 13, Color("a0af9f"))
	Kit.line(panel, Vector2(20, 178), 430, Color("334037"))
	var cancel := Kit.button(panel, "取消", Vector2(20, 193), 100, 44, "solid", 14)
	cancel.pressed.connect(_close_modal)
	if not _online_last_room.is_empty():
		var restore := Kit.button(panel, "恢复房间", Vector2(312, 193), 138, 44, "primary", 14)
		restore.pressed.connect(_confirm_restore_room)


func _confirm_restore_room() -> void:
	if _online_last_room.is_empty():
		return
	_online_room = _online_last_room.duplicate(true)
	_online_room_scenario = str(_online_room.get("scenario", ""))
	_room_chat.clear()
	_go_room()


# ── 导航与开局 ────────────────────────────────────────────────────────────


func _go_home() -> void:
	_page = "home"
	_modal = ""
	_render()


func _go_works() -> void:
	_page = "works"
	_modal = ""
	_render()


func _select_work(work_id: String) -> void:
	_selected_work = work_id
	_selected_scenario = _pick_default_scenario(work_id)
	_render()


func _go_scenarios_for(work_id: String) -> void:
	_selected_work = work_id
	if not _scenario_belongs(_selected_scenario, work_id):
		_selected_scenario = _pick_default_scenario(work_id)
	_scenario_scroll = 0
	_options_expanded = false
	_page = "scenarios"
	_modal = ""
	_render()


func _select_scenario(id: String, _teaching: bool = false) -> void:
	_selected_scenario = id
	_render()


func _go_saves() -> void:
	_page = "saves"
	_modal = ""
	_selected_save = 0
	_render()


func _select_save(index: int) -> void:
	_selected_save = index
	_render()


func _launch_selected_solo() -> void:
	var scenario := _scenario_by_id(_selected_scenario)
	if scenario.is_empty() or str(scenario.get("status", "")) == "locked":
		return
	var seat := _faction if _faction != "" else str(_pregame_scenario_meta(_selected_scenario).get("firstPlayer", ""))
	var request := OpeningRequest.make(scenario, "solo", seat,
		int(Time.get_unix_time_from_system()), "", _selected_optional_rules())
	request["skipBriefing"] = true
	var labels := {}
	for entry: Dictionary in _pregame_option_items():
		labels[str(entry.id)] = str(entry.label)
	request["optionalRuleLabels"] = labels
	var checked := OpeningRequest.validate(request)
	if not checked.ok:
		_notice_text = str(checked.get("errorMessage", "开局请求无效"))
		_modal = "notice"
		_build_modal()
		return
	var state := get_node_or_null("/root/AppState")
	OpeningRequest.apply(state, request)
	if state != null:
		state.mode_label = MODE_SOLO_TITLE
	var scene := str(scenario.get("scene", ""))
	if scene != "":
		OS.unset_environment("OCS_NATIVE_DATA")
		OS.unset_environment("OCS_NATIVE_SAVE")
		OS.unset_environment("OCS_NATIVE_RESUME")
		get_tree().change_scene_to_file(scene)
		return
	var data_pack := str(scenario.get("dataPack", ""))
	if data_pack.is_empty():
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


func _resume_slot(slot: Dictionary) -> void:
	var scenario := _scenario_for_save(str(slot.get("name", "")))
	if scenario.is_empty():
		return
	var scene := str(scenario.get("scene", ""))
	var request := OpeningRequest.make(scenario, "solo", "", 0, str(slot.get("path", "")),
		_selected_optional_rules())
	var checked := OpeningRequest.validate(request)
	if not checked.ok:
		return
	var state := get_node_or_null("/root/AppState")
	OpeningRequest.apply(state, request)
	if state != null:
		state.mode_label = MODE_SOLO_TITLE
	var data_pack := str(request.get("dataPack", ""))
	if data_pack.is_empty():
		OS.unset_environment("OCS_NATIVE_DATA")
	else:
		OS.set_environment("OCS_NATIVE_DATA", data_pack)
	OS.set_environment("OCS_NATIVE_SAVE", str(slot.get("path", "")))
	OS.set_environment("OCS_NATIVE_RESUME", "1")
	get_tree().change_scene_to_file(scene if scene != "" else "res://main-native.tscn")


func _save_slots() -> Array:
	var dir := ProjectSettings.globalize_path("user://").trim_suffix("/")
	var rows: Array = []
	for slot: Dictionary in NativeStore.slots(dir):
		if not _scenario_for_save(str(slot.get("name", ""))).is_empty():
			slot["kind"] = "native"
			rows.append(slot)
	for slot: Dictionary in Linked.list_slots():
		if slot.is_empty():
			continue
		slot["kind"] = "linked"
		rows.append(slot)
	return rows


func _scenario_for_slot(slot: Dictionary) -> Dictionary:
	if str(slot.get("kind", "native")) == "linked":
		return WorksCatalog.scenario_for_linked(str(slot.get("mapId", "")), str(slot.get("openingId", "")))
	return _scenario_for_save(str(slot.get("name", "")))


func _scenario_for_save(name: String) -> Dictionary:
	for entry: Dictionary in _scenarios:
		if str(entry.get("save", "")).trim_prefix("user://") == name:
			return entry
	return {}


## 联动档续档：目录按 mapId/openingId 反查剧本，开局请求把槽名带给联动对局宿主由其读盘。
func _resume_linked_slot(slot: Dictionary) -> void:
	var scenario := WorksCatalog.scenario_for_linked(str(slot.get("mapId", "")), str(slot.get("openingId", "")))
	if scenario.is_empty() or not str(slot.get("errorCode", "")).is_empty():
		return
	var request := OpeningRequest.make(scenario, "solo", "", 0, str(slot.get("slot", "")), _selected_optional_rules())
	var checked := OpeningRequest.validate(request)
	if not checked.ok:
		return
	var state := get_node_or_null("/root/AppState")
	OpeningRequest.apply(state, request)
	if state != null:
		state.mode_label = MODE_SOLO_TITLE
	var scene := str(scenario.get("scene", ""))
	if scene.is_empty():
		return
	OS.unset_environment("OCS_NATIVE_DATA")
	OS.unset_environment("OCS_NATIVE_SAVE")
	OS.unset_environment("OCS_NATIVE_RESUME")
	get_tree().change_scene_to_file(scene)


static func _local_time(unix: int) -> String:
	if unix <= 0:
		return ""
	var offset := Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system()) \
		- int(Time.get_unix_time_from_system())
	var date := Time.get_datetime_dict_from_unix_time(unix + offset)
	return "%04d-%02d-%02d %02d:%02d" % [int(date.year), int(date.month), int(date.day),
		int(date.hour), int(date.minute)]


# ── 数据与文案 ────────────────────────────────────────────────────────────


func _work_row(work_id: String) -> Dictionary:
	for row: Dictionary in WORK_ROWS:
		if str(row.id) == work_id:
			return row
	return WORK_ROWS[0]


func _work_scenarios(work_id: String) -> Array:
	var rows: Array = []
	for entry: Dictionary in _scenarios:
		if str(entry.get("workId", "")) == work_id:
			rows.append(entry)
	return rows


func _scenario_by_id(id: String) -> Dictionary:
	for entry: Dictionary in _scenarios:
		if str(entry.get("scenarioId", "")) == id:
			return entry
	return {}


func _scenario_belongs(id: String, work_id: String) -> bool:
	var row := _scenario_by_id(id)
	return not row.is_empty() and str(row.get("workId", "")) == work_id


func _pick_default_scenario(work_id: String) -> String:
	var rows := _work_scenarios(work_id)
	for entry: Dictionary in rows:
		if str(entry.get("status", "")) == "playable" or str(entry.get("status", "")) == "trial":
			return str(entry.get("scenarioId", ""))
	return "" if rows.is_empty() else str((rows[0] as Dictionary).get("scenarioId", ""))


func _first_scenario_for(work_id: String) -> String:
	return _pick_default_scenario(work_id)


func _dotted_date(value: String) -> String:
	return value.replace("-", ".")


func _turns_text(value: String) -> String:
	if value.is_empty():
		return ""
	if value.contains("回合"):
		if value.contains("玩家回合"):
			var digit := ""
			for ch in value:
				if ch >= "0" and ch <= "9":
					digit += ch
			if digit != "":
				return "%s 回合" % digit
		return value
	return "%s 回合" % value


func _track_info() -> Dictionary:
	if _active_track == "faction" and _faction != "":
		var music := _faction_music(_faction_work if _faction_work != "" else _selected_work, _faction)
		return {"title": str(music.title), "sub": str(music.sub)}
	return {"title": "第二圆舞曲", "sub": "肖斯塔科维奇 · 主菜单音乐"}


func _faction_music(work_id: String, faction: String) -> Dictionary:
	var is_axis := faction == "axis"
	if work_id == "smolensk":
		if is_axis:
			return {"title": "女武神的骑行", "sub": "斯摩棱斯克 · 轴心 · 1941", "count": 1}
		return {"title": "疲惫的太阳", "sub": "斯摩棱斯克 · 苏联 · 1941", "count": 1}
	if is_axis:
		return {"title": "在东方边境抵抗的守卫", "sub": "第三冬 · 轴心 · 1944", "count": 2}
	return {"title": "草原骑兵歌", "sub": "第三冬 · 苏联 · 1944", "count": 2}


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		return
	if _modal != "":
		if _modal != "refresh":
			_close_modal()
		return
	match _page:
		"works", "saves", "lobby":
			_go_home()
		"scenarios":
			_go_works()
		"room":
			_open_leave_modal()
		"online-scenarios":
			_go_room()
		_:
			get_tree().quit()