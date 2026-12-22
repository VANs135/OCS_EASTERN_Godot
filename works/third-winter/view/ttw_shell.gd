extends Control

## 第三冬 v32 极简对局壳：顶栏 44、底行 22、左上格盒、图片堆叠条、图片阵列会话窗、
## 辅助卡图 overlay 与右键弹出菜单。规则语义全部来自视图投影，壳不重复规则判断。

signal requested(command: Dictionary)
signal fit_requested
signal zoom_in_requested
signal zoom_out_requested
signal return_requested
signal unit_context_requested(unit_id: String)

const Icon := preload("res://scripts/view/series_ui/series_icon.gd")
const AssetPaths := preload("res://scripts/view/asset_paths.gd")
const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")

const TOP := float(SeriesTheme.TOP_HEIGHT)
const FOOT := float(SeriesTheme.FOOT_HEIGHT)
const SHEET_W := float(SeriesTheme.SHEET_WIDTH)
const DOCK_W := float(SeriesTheme.FLOAT_WIDTH)
const DOCK_MAX_H := 0.72
const TRAY_H := float(SeriesTheme.TRAY_HEIGHT)
const HEAD_H := float(SeriesTheme.HEAD_HEIGHT)
const CARD := float(SeriesTheme.TRAY_SIZE)
const GLASS := SeriesTheme.GLASS

const BACK := SeriesTheme.BACK
const BAR := SeriesTheme.BAR
const PANEL := SeriesTheme.PANEL
const RAISED := SeriesTheme.RAISED
const SELECTED := SeriesTheme.SELECTED
const HAIR := SeriesTheme.HAIR
const EDGE := SeriesTheme.EDGE
const ACCENT := SeriesTheme.ACCENT
const TITLE := SeriesTheme.TITLE
const TEXT := SeriesTheme.TEXT
const DIM := SeriesTheme.DIM
const MUTED := SeriesTheme.MUTED
const RED := SeriesTheme.RED
const ALERT := SeriesTheme.ALERT
const AXIS := SeriesTheme.AXIS
const SOVIET := SeriesTheme.SOVIET
const GOLD := SeriesTheme.GOLD

const SIDE_NAMES := {"axis": "轴心", "soviet": "苏联"}
const GROUND_NAMES := {"dry": "晴朗", "mud": "泥泞", "freeze": "冻结"}
const FLIGHT_NAMES := {"normal": "正常", "limited": "受限", "none": "禁飞"}
const TERRAIN_NAMES := {
	"Open": "开阔地", "Clear": "平原", "City": "城市", "Town": "城镇", "Village": "村庄",
	"Mountain": "山地", "Hill": "丘陵", "Woods": "森林", "Forest": "森林", "Swamp": "沼泽",
	"Marsh": "沼泽", "Rough": "崎岖", "Gully": "冲沟", "River": "河流", "Major River": "大河",
	"Minor River": "小河", "Lake": "湖泊", "Sea": "海洋", "Rail": "铁路", "Road": "道路",
	"Steppe": "草原", "High Ground": "高地", "Airfield": "机场", "Hedgehog": "环形工事",
}
const COMMON_CARD_DEFS := [
	{"id": "axis-breakdowns", "side": "axis", "l1": "轴心", "l2": "拆分", "asset": "Axis Breakdowns.jpg"},
	{"id": "axis-dead", "side": "axis", "l1": "轴心", "l2": "阵亡", "asset": "Axis Dead Pile .jpg"},
	{"id": "axis-off-map", "side": "axis", "l1": "轴心", "l2": "离图", "asset": "Axis Off Map.jpg"},
	{"id": "soviet-breakdowns", "side": "soviet", "l1": "苏联", "l2": "拆分", "asset": "Soviet Breakdowns.jpg"},
	{"id": "soviet-dead", "side": "soviet", "l1": "苏联", "l2": "阵亡", "asset": "Soviet Dead Pile.jpg"},
	{"id": "soviet-off-map", "side": "soviet", "l1": "苏联", "l2": "离图", "asset": "Soviet Off Map.jpg"},
	{"id": "soviet-rvgk", "side": "soviet", "l1": "苏联", "l2": "RVGK", "asset": "Soviet RVGK.jpg"},
	{"id": "turn-weather", "side": "shared", "l1": "回合", "l2": "记录", "asset": "Turn Record b.jpg"},
]
const EXTRA_CARD_ORDER := ["rail-sea-cap"]
const EXTRA_CARD_DEFS := {
	"rail-sea-cap": {"side": "shared", "l1": "共用", "l2": "海运"},
}
const SINGLE_ADVANCE_TYPES := [
	"determine-campaign-weather", "roll-campaign-event", "resolve-campaign-event",
	"roll-campaign-initiative", "roll-campaign-supply", "setup-confirm", "confirm-setup", "setup-draw",
]
const BLOCKING_CODES := ["interface"]

var model: Dictionary = {}
var view: Dictionary = {}
var _image_dir := ""
var _image_dirs: Array = []
var _textures: Dictionary = {}
var _card_defs: Array = []
var _card_lookup: Dictionary = {}

var _top: Panel
var _footer: Panel
var _hex_box: PanelContainer
var _setup_summary: PanelContainer
var _setup_tab := ""
var _setup_side := ""
var _tray: Panel
var _stack_bar: HBoxContainer
var _chip_box: Control
var _zoom_box: VBoxContainer
var _sheet: PanelContainer
var _sheet_dock := false
var _sheet_custom_pos := Vector2(-1, -1)
var _sheet_pos_kind := ""
var _float_custom_pos := Vector2(-1, -1)
var _float_pos_mode := ""
var _drag_window := ""
var _drag_window_offset := Vector2.ZERO
var _popup: PanelContainer
var _popup_scroll: ScrollContainer
var _popup_box: VBoxContainer
var _overlay: Control
var _overlay_content: Control
var _overlay_tex: TextureRect
var _overlay_counters: Array = []
var _overlay_tex_size := Vector2(960, 640)
var _settings: PanelContainer
var _float_panel: PanelContainer
var _float_mode := ""
var _float_side := ""
var _float_inventory: Dictionary = {}
var _left_chips: Array = []
var _reject_label: Label
var _footer_left: Label
var _footer_center: Label
var _footer_right: Label

var _advance_btn: Button
var _undo_btn: Button
var _settings_btn: Button
var _card_buttons: Array = []
var _top_seps: Array = []
var _chip_buttons: Array = []

var _active_card := ""
var _refit_base := ""
var _refit_piece := ""
var _refit_suppressed_hex := ""
var _menu_open := false
var _menu_waiting := false
var _menu_open_group := ""
var _menu_anchor := Vector2.ZERO
var _settings_open := false
var _reject_text := ""
var _sheet_kind := ""
var _overlay_open := false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_drag_window = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_static()
	resized.connect(_layout)


func _build_static() -> void:
	_top = Panel.new()
	_top.mouse_filter = Control.MOUSE_FILTER_STOP
	_top.add_theme_stylebox_override("panel", _style(BAR, HAIR, 0, 1))
	add_child(_top)

	_footer = Panel.new()
	_footer.mouse_filter = Control.MOUSE_FILTER_STOP
	_footer.add_theme_stylebox_override("panel", _style(BAR, HAIR, 1, 0))
	add_child(_footer)
	_footer_left = _label("", 10, DIM)
	_footer_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(_footer_left)
	_footer_center = _label("", 10, TEXT)
	_footer_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(_footer_center)
	_footer_right = _label("", 10, ACCENT)
	_footer_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_footer_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(_footer_right)

	_hex_box = PanelContainer.new()
	_hex_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hex_box.add_theme_stylebox_override("panel",
		_style(Color(GLASS, 0.92), HAIR, 1, 0, 6, 4))
	add_child(_hex_box)

	_setup_summary = PanelContainer.new()
	_setup_summary.mouse_filter = Control.MOUSE_FILTER_STOP
	_setup_summary.visible = false
	_setup_summary.add_theme_stylebox_override("panel",
		_style(Color(GLASS, 0.94), HAIR, 1, 0))
	add_child(_setup_summary)

	_tray = Panel.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray.visible = false
	_tray.add_theme_stylebox_override("panel", _tray_style())
	add_child(_tray)

	_stack_bar = HBoxContainer.new()
	_stack_bar.add_theme_constant_override("separation", 4)
	_stack_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	_stack_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_stack_bar)

	_chip_box = Control.new()
	_chip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chip_box)

	_zoom_box = VBoxContainer.new()
	_zoom_box.add_theme_constant_override("separation", 3)
	_zoom_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_zoom_box)
	for entry: Array in [["plus", "zoom_in_requested"], ["minus", "zoom_out_requested"], ["fit", "fit_requested"]]:
		var zoom_button := Icon.new()
		zoom_button.glyph = str(entry[0])
		zoom_button.tint = ACCENT
		zoom_button.focus_mode = Control.FOCUS_NONE
		zoom_button.custom_minimum_size = Vector2(28, 28)
		zoom_button.add_theme_stylebox_override("normal", _style(Color(GLASS, 0.92), HAIR, 1, 0))
		zoom_button.add_theme_stylebox_override("hover", _style(RAISED, EDGE, 1, 0))
		zoom_button.add_theme_stylebox_override("pressed", _style(SELECTED, Color(1, 1, 1, 0.9), 1, 0))
		var signal_name := str(entry[1])
		zoom_button.pressed.connect(func() -> void: emit_signal(signal_name))
		_zoom_box.add_child(zoom_button)

	_sheet = PanelContainer.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.visible = false
	_sheet.add_theme_stylebox_override("panel", _style(GLASS, HAIR, 1, 0))
	add_child(_sheet)

	_popup = PanelContainer.new()
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.visible = false
	_popup.add_theme_stylebox_override("panel", _style(Color(GLASS, 0.96), EDGE, 1, 0, 4, 4))
	add_child(_popup)
	_popup_scroll = ScrollContainer.new()
	_popup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_popup.add_child(_popup_scroll)
	_popup_box = VBoxContainer.new()
	_popup_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_popup_box.add_theme_constant_override("separation", 2)
	_popup_scroll.add_child(_popup_box)

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var backdrop := Button.new()
	backdrop.flat = true
	backdrop.focus_mode = Control.FOCUS_NONE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
	backdrop.add_theme_stylebox_override("hover", _style(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
	backdrop.add_theme_stylebox_override("pressed", _style(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
	backdrop.pressed.connect(_close_card)
	_overlay.add_child(backdrop)
	_overlay_content = Control.new()
	_overlay_content.clip_contents = true
	_overlay.add_child(_overlay_content)
	_overlay_tex = TextureRect.new()
	_overlay_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_overlay_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_content.add_child(_overlay_tex)

	_settings = PanelContainer.new()
	_settings.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings.visible = false
	_settings.add_theme_stylebox_override("panel", _style(GLASS, HAIR, 1, 0))
	add_child(_settings)

	_float_panel = PanelContainer.new()
	_float_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_float_panel.visible = false
	_float_panel.add_theme_stylebox_override("panel", _style(GLASS, HAIR, 1, 0))
	add_child(_float_panel)

	_reject_label = _label("", 12, ALERT)
	_reject_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reject_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reject_label.visible = false
	add_child(_reject_label)


func set_model(next_model: Dictionary) -> void:
	model = next_model
	_image_dir = str(model.get("imageDirectory", ""))
	_image_dirs = AssetPaths.directories(model)
	_textures.clear()
	_build_card_defs()
	_rebuild_all()


func set_view(next_view: Dictionary) -> void:
	view = next_view
	_reject_text = ""
	_sync_state()
	_rebuild_all()


## 当前选中的那一枚标记（辅助卡 / 盒轨 / 盘面共用同一个 link）。
func _current_link() -> String:
	return str(view.get("frame", {}).get("link", ""))


## 卡片上的槽位以标记为身份（预备标记、跑道、弹幕…），其余按具体算子 id 选。
const LINK_ID_PREFIXES := ["reserve:", "reserve-count:", "airstrip:", "kessel-box:",
	"alert-pool:", "remnant-pool:", "artillery:", "front:", "track-", "pax:", "railcap:",
	"breakdown-stock:"]


static func is_link_id(id: String) -> bool:
	for prefix: String in LINK_ID_PREFIXES:
		if id.begins_with(prefix):
			return true
	return false


## 卡片槽位的 id 折成与投影 frame.link 同一个键（同一枚标记在卡、盒轨、盘面共用一个键）。
static func link_of_id(id: String) -> String:
	if id.begins_with("reserve-count:"):
		var reserve_parts := id.split(":")
		return "reserve:%s" % reserve_parts[1] if reserve_parts.size() >= 2 else id
	if id.begins_with("reserve:"):
		var parts := id.split(":")
		return "reserve:%s" % parts[1] if parts.size() >= 3 else id
	if id.begins_with("airstrip:"):
		return "airfield:" + id.substr(9)
	if id.begins_with("kessel-box:"):
		return "kessel:" + id.substr(11)
	if id.begins_with("alert-pool:"):
		return "alert:" + id.substr(11)
	if id.begins_with("remnant-pool:"):
		return "remnant:" + id.substr(13)
	if id.begins_with("artillery:"):
		return "barrage:" + id.substr(10)
	if id.begins_with("front:"):
		return id
	if id.begins_with("track-"):
		return "track:" + id.substr(6)
	if id.begins_with("pax:"):
		var stem := id
		if stem.ends_with(":tens") or stem.ends_with(":ones"):
			stem = stem.substr(0, stem.length() - 5)
		return stem
	if id.begins_with("railcap:"):
		var rail_parts := id.split(":")
		return "railcap:%s" % rail_parts[1] if rail_parts.size() >= 2 else id
	if id.begins_with("breakdown-stock:"):
		return "breakdown:" + id.substr(16)
	return ""


func show_rejection(message: String) -> void:
	_reject_text = message
	if _reject_label != null:
		_reject_label.text = message
		_reject_label.visible = message != ""
		_layout()
	var text := message
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if _reject_text == text:
			_reject_text = ""
			if _reject_label != null:
				_reject_label.visible = false)


func open_menu_at(screen_position: Vector2) -> void:
	_menu_open = true
	_menu_waiting = true
	_menu_open_group = ""
	_menu_anchor = screen_position
	_rebuild_popup()
	_layout()


func close_menu() -> void:
	_menu_open = false
	_menu_waiting = false
	_menu_open_group = ""
	if _popup != null:
		_popup.visible = false


func is_float_open() -> bool:
	return _float_mode != ""


func close_float() -> void:
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_float_pos_mode = ""
	_float_custom_pos = Vector2(-1, -1)
	_rebuild_all()


func open_setup_air_box(side: String = "") -> void:
	var actor := side if side != "" else str(view.get("actor", ""))
	if actor == "":
		return
	_float_mode = "setup-air"
	_float_side = actor
	_float_inventory = {}
	_active_card = ""
	_settings_open = false
	close_menu()
	_rebuild_all()


func open_offmap_box(side: String, inventory: Dictionary) -> void:
	_float_mode = "offmap-view"
	_float_side = side
	_float_inventory = inventory
	_active_card = ""
	_settings_open = false
	close_menu()
	_rebuild_all()


func has_pending_air_selection() -> bool:
	if view.get("unitId") == null:
		return false
	var unit_id := str(view.get("unitId"))
	for raw: Variant in view.get("roster", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == unit_id:
			return str((raw as Dictionary).get("label", "")).ends_with("待部署")
	return false


func waiting_air_entries(_side: String = "") -> Array:
	var entries: Array = []
	for raw: Variant in view.get("roster", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		if str(entry.get("label", "")).ends_with("待部署"):
			entries.append(entry)
	return entries


func off_map_box_at(world: Vector2) -> Dictionary:
	var boxes: Array = model.get("boxes", []) if model.get("boxes") is Array else []
	var frame_inventories: Array = view.get("frame", {}).get("inventories", []) \
		if view.get("frame", {}).get("inventories") is Array else []
	for raw: Variant in boxes:
		if not raw is Dictionary:
			continue
		var box: Dictionary = raw
		var bx := float(box.get("x", 0.0))
		var by := float(box.get("y", 0.0))
		if world.x < bx or world.x > bx + float(box.get("w", 0.0)) \
				or world.y < by or world.y > by + float(box.get("h", 0.0)):
			continue
		for raw_inv: Variant in frame_inventories:
			if not raw_inv is Dictionary:
				continue
			var inv: Dictionary = raw_inv
			if int(inv.get("cell", -1)) != int(box.get("id", -2)):
				continue
			var label_text := str(inv.get("label", ""))
			if not label_text.contains("地图外空军"):
				continue
			var side := ""
			if label_text.contains("苏联"):
				side = "soviet"
			elif label_text.contains("轴心"):
				side = "axis"
			return {"side": side, "inventory": inv}
	return {}


func blocks_map(screen_point: Vector2) -> bool:
	if _overlay != null and _overlay.visible:
		return true
	if _settings != null and _settings.visible and _settings.get_global_rect().has_point(screen_point):
		return true
	if _float_panel != null and _float_panel.visible and _float_panel.get_global_rect().has_point(screen_point):
		return true
	if _popup != null and _popup.visible and _popup.get_global_rect().has_point(screen_point):
		return true
	if _sheet != null and _sheet.visible and _sheet.get_global_rect().has_point(screen_point):
		return true
	if _top != null and _top.get_global_rect().has_point(screen_point):
		return true
	if _footer != null and _footer.get_global_rect().has_point(screen_point):
		return true
	if _tray != null and _tray.visible and _tray.get_global_rect().has_point(screen_point):
		return true
	if _stack_bar != null and _stack_bar.visible and _stack_bar.get_global_rect().has_point(screen_point):
		return true
	if _zoom_box != null and _zoom_box.visible and _zoom_box.get_global_rect().has_point(screen_point):
		return true
	if _chip_box != null and _chip_blocks(screen_point):
		return true
	# 格信息盒与 Web 版一样 pointer-events:none，拖动地图可以直接穿过它。
	return false


func _build_card_defs() -> void:
	var model_cards := {}
	for raw: Variant in model.get("cards", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
			model_cards[str((raw as Dictionary).get("id", ""))] = raw
	var axis_cards: Array = []
	var soviet_cards: Array = []
	var shared_cards: Array = []
	for template: Dictionary in COMMON_CARD_DEFS:
		var entry: Dictionary = template.duplicate(true)
		var id := str(entry.id)
		var side := str(entry.side)
		if model_cards.has(id):
			var card: Dictionary = model_cards[id]
			entry["asset"] = str(card.get("asset", entry.asset))
		if side == "axis":
			axis_cards.append(entry)
		elif side == "soviet":
			soviet_cards.append(entry)
		else:
			shared_cards.append(entry)
	for extra_id: String in EXTRA_CARD_ORDER:
		if not model_cards.has(extra_id):
			continue
		var card: Dictionary = model_cards[extra_id]
		var template: Dictionary = EXTRA_CARD_DEFS.get(extra_id, {})
		var entry := {"id": extra_id, "side": str(template.get("side", "shared")),
			"l1": str(template.get("l1", "共用")), "l2": str(template.get("l2", "")),
			"asset": str(card.get("asset", ""))}
		if entry.side == "axis":
			axis_cards.append(entry)
		elif entry.side == "soviet":
			soviet_cards.append(entry)
		else:
			shared_cards.append(entry)
	_card_defs = axis_cards + soviet_cards + shared_cards
	_card_lookup = {}
	for entry: Dictionary in _card_defs:
		_card_lookup[str(entry.id)] = entry


func _sync_state() -> void:
	if view.is_empty():
		return
	var menu: Array = view.get("menu", [])
	if not _menu_open:
		pass
	elif menu.is_empty():
		_menu_open = false
		_menu_waiting = false
	if _active_card != "" and not _card_lookup.has(_active_card):
		_active_card = ""
	# 整备基地：地图点机场格时由会话选中格自动打开；离图盒由顶部浮签本地选中。
	var refit: Variant = view.get("airRefit")
	var bases: Array = (refit as Dictionary).get("bases", []) if refit is Dictionary else []
	var hex_now := str(view.get("hex", "")) if view.get("hex") != null else ""
	if hex_now != _refit_suppressed_hex:
		_refit_suppressed_hex = ""
	var valid_keys: Array = []
	for raw: Variant in bases:
		if raw is Dictionary:
			valid_keys.append(str((raw as Dictionary).get("key", "")))
	if not valid_keys.has(_refit_base):
		_refit_base = ""
	var auto_key := ""
	for raw: Variant in bases:
		if raw is Dictionary and bool((raw as Dictionary).get("selected", false)):
			auto_key = str((raw as Dictionary).get("key", ""))
			break
	if auto_key != "" and auto_key != _refit_suppressed_hex and _refit_base == "":
		_refit_base = auto_key
	var base := _refit_base_entry()
	if base.is_empty():
		_refit_piece = ""
	else:
		var has_piece := false
		for raw: Variant in base.get("aircraft", []):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == _refit_piece:
				has_piece = true
				break
		if not has_piece:
			_refit_piece = ""
	if _float_mode == "setup-air" and (waiting_air_entries(_float_side).is_empty()
			or _float_side != str(view.get("actor", ""))):
		_float_mode = ""
		_float_side = ""
	if _float_mode == "offmap-refit":
		if base.is_empty() or str(base.get("kind", "")) != "off-map-air":
			_float_mode = ""
			_float_side = ""
	elif _float_mode == "offmap-view" and _float_inventory.is_empty():
		_float_mode = ""
		_float_side = ""
	var setup_now := _setup_info()
	if setup_now.is_empty():
		_setup_side = ""
		_setup_tab = ""
	else:
		var setup_side_now := str(setup_now.get("side", ""))
		if setup_side_now != _setup_side:
			_setup_side = setup_side_now
			var pending_now: Dictionary = setup_now.get("pending", {})
			_setup_tab = "air" if int(pending_now.get("air", 0)) > 0 else "ground"


func _setup_info() -> Dictionary:
	var info: Variant = view.get("setupInfo")
	if info is Dictionary:
		return info
	return {}


func _refit_base_entry() -> Dictionary:
	var refit: Variant = view.get("airRefit")
	if not refit is Dictionary:
		return {}
	for raw: Variant in (refit as Dictionary).get("bases", []):
		if raw is Dictionary and str((raw as Dictionary).get("key", "")) == _refit_base:
			return raw
	return {}


func _rebuild_all() -> void:
	if _top == null:
		return
	_rebuild_top()
	_rebuild_footer()
	_rebuild_hex_box()
	_rebuild_setup_summary()
	_rebuild_stack_bar()
	_rebuild_chips()
	_rebuild_sheet()
	_rebuild_popup()
	_rebuild_overlay()
	_rebuild_settings()
	_rebuild_float()
	_layout()


func _rebuild_top() -> void:
	_clear(_top)
	_card_buttons.clear()
	_top_seps.clear()
	_advance_btn = Icon.new()
	_advance_btn.glyph = "advance"
	_advance_btn.tint = Color(1, 1, 1, 0.94)
	_advance_btn.focus_mode = Control.FOCUS_NONE
	_advance_btn.add_theme_stylebox_override("normal", _style(RED, Color(0, 0, 0, 0), 0, 2))
	_advance_btn.add_theme_stylebox_override("hover", _style(Color("#8e2a19"), Color(0, 0, 0, 0), 0, 2))
	_advance_btn.add_theme_stylebox_override("pressed", _style(Color("#5e170d"), Color(0, 0, 0, 0), 0, 2))
	_advance_btn.add_theme_stylebox_override("disabled", _style(Color("#2a1a16"), Color(0, 0, 0, 0), 0, 2))
	var advance_row := _advance_row()
	_advance_btn.disabled = advance_row.is_empty()
	_advance_btn.pressed.connect(_advance_pressed)
	_top.add_child(_advance_btn)

	for raw: Variant in _card_defs:
		var card: Dictionary = raw
		var card_id := str(card.id)
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.clip_contents = true
		button.pressed.connect(_on_card_pressed.bind(card_id))
		var active := _active_card == card_id
		var bg := SELECTED if active else (RAISED if str(card.side) != "shared" else PANEL)
		var border := Color(1, 1, 1, 0.95) if active else HAIR
		var bw := 2 if active else 1
		button.add_theme_stylebox_override("normal", _style(bg, border, bw, 2))
		button.add_theme_stylebox_override("hover", _style(SELECTED if active else Color("#20251f"), EDGE, 1, 2))
		button.add_theme_stylebox_override("pressed", _style(SELECTED, Color(1, 1, 1, 0.95), 2, 2))
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", -2)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var side_color := AXIS if str(card.side) == "axis" else (SOVIET if str(card.side) == "soviet" else MUTED)
		var top := _label(str(card.l1), 8, side_color if not active else DIM)
		top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(top)
		var bottom := _label(str(card.l2), 10, TITLE if active else DIM)
		bottom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(bottom)
		button.add_child(column)
		_top.add_child(button)
		_card_buttons.append({"side": str(card.side), "button": button})
	for index in 2:
		var sep := ColorRect.new()
		sep.color = HAIR
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_top.add_child(sep)
		_top_seps.append(sep)

	_undo_btn = Icon.new()
	_undo_btn.glyph = "undo"
	_undo_btn.tint = ACCENT
	_undo_btn.focus_mode = Control.FOCUS_NONE
	_undo_btn.disabled = not bool(view.get("canUndo", false))
	_undo_btn.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	_undo_btn.add_theme_stylebox_override("hover", _style(RAISED, HAIR, 1, 2))
	_undo_btn.add_theme_stylebox_override("pressed", _style(SELECTED, EDGE, 1, 2))
	_undo_btn.add_theme_stylebox_override("disabled", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	_undo_btn.pressed.connect(_undo_pressed)
	_top.add_child(_undo_btn)

	_settings_btn = Icon.new()
	_settings_btn.glyph = "settings"
	_settings_btn.tint = ACCENT
	_settings_btn.focus_mode = Control.FOCUS_NONE
	_settings_btn.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	_settings_btn.add_theme_stylebox_override("hover", _style(RAISED, HAIR, 1, 2))
	_settings_btn.add_theme_stylebox_override("pressed", _style(SELECTED, EDGE, 1, 2))
	_settings_btn.pressed.connect(_settings_pressed)
	_top.add_child(_settings_btn)
	_layout_top()


func _layout_top() -> void:
	if _top == null or _advance_btn == null:
		return
	var width := maxf(size.x, 320.0)
	_top.position = Vector2.ZERO
	_top.size = Vector2(width, TOP)
	_advance_btn.position = Vector2(4, 2)
	_advance_btn.size = Vector2(46, 40)
	var count := _card_buttons.size()
	var right_w := 84.0
	var start := 53.0
	var available := maxf(width - start - right_w, 120.0)
	var gap := 3.0 if count > 10 else 4.0
	var sep_gap := 7.0
	var sep_count := 2 if count > 3 else 0
	var button_w := floorf((available - gap * maxf(count - 1, 0) - sep_gap * sep_count * 2) / maxf(count, 1))
	button_w = clampf(button_w, 24.0, 40.0)
	var cursor := start
	var sep_index := 0
	var last_side := ""
	for entry: Dictionary in _card_buttons:
		var side := str(entry.side)
		if last_side != "" and side != last_side and side in ["soviet", "shared"] and sep_index < _top_seps.size():
			var sep: ColorRect = _top_seps[sep_index]
			sep.position = Vector2(cursor + sep_gap * 0.5 - 0.5, 10)
			sep.size = Vector2(1, 24)
			sep.visible = true
			cursor += sep_gap
			sep_index += 1
		var button: Button = entry.button
		button.position = Vector2(cursor, 4)
		button.size = Vector2(button_w, 36)
		cursor += button_w + gap
		last_side = side
	for index in _top_seps.size():
		if index >= sep_index:
			(_top_seps[index] as ColorRect).visible = false
	_undo_btn.position = Vector2(width - 82, 4)
	_undo_btn.size = Vector2(36, 36)
	_settings_btn.position = Vector2(width - 42, 4)
	_settings_btn.size = Vector2(36, 36)


func _rebuild_footer() -> void:
	if _footer == null:
		return
	var status: Dictionary = view.get("status", {}) if view.get("status") is Dictionary else {}
	var date := str(status.get("date", ""))
	var turn := int(status.get("turn", 0))
	var turns := int(status.get("turns", 0))
	var ground := str(GROUND_NAMES.get(str(status.get("ground", "")), str(status.get("ground", ""))))
	var flight_key := str(status.get("flight", ""))
	var flight := str(FLIGHT_NAMES.get(flight_key, flight_key))
	var actor := str(status.get("actor", view.get("actor", "")))
	var phase := str(status.get("phase", view.get("phase", "")))
	var left_parts: Array = []
	if date != "":
		left_parts.append(date)
	if turn > 0:
		left_parts.append("回合 %d/%d" % [turn, turns] if turns > 0 else "回合 %d" % turn)
	if ground != "":
		left_parts.append(ground)
	_footer_left.text = " ".join(PackedStringArray(left_parts))
	var center := "%s · %s" % [str(SIDE_NAMES.get(actor, actor)), phase]
	if flight != "" and flight != "正常":
		center += " · 飞行%s" % flight
	var bridgehead: Variant = status.get("bridgehead")
	if bridgehead is Dictionary and not (bridgehead as Dictionary).is_empty():
		center += " · 桥头堡 %s/%s RE" % [
			_number_text(float(bridgehead.get("remaining", 0.0))),
			_number_text(float(bridgehead.get("limit", 0.0)))]
	var setup_now := _setup_info()
	if not setup_now.is_empty():
		var pending_now: Dictionary = setup_now.get("pending", {})
		var pending_count := int(pending_now.get("ground", 0)) + int(pending_now.get("supply", 0)) \
			+ int(pending_now.get("air", 0))
		center = "%s · 初设 · 待落位 %d 项" % [str(SIDE_NAMES.get(actor, actor)), pending_count]
	_footer_center.text = center
	var vp := int(status.get("vp", 0))
	var victory: Variant = view.get("victory")
	var ended := bool(view.get("ended", false)) or (victory is Dictionary and not (victory as Dictionary).is_empty())
	if ended and victory is Dictionary and (victory as Dictionary).has("vp"):
		vp = int((victory as Dictionary).get("vp", vp))
	var show_vp := true
	if ended and victory is Dictionary and not (victory as Dictionary).has("vp") \
			and not (victory as Dictionary).has("outcome"):
		show_vp = false
	_footer_right.text = "VP 苏联 %+d" % vp if show_vp else ""
	_footer_left.tooltip_text = ""
	_footer_center.tooltip_text = "飞行%s" % flight if flight != "" else ""
	_layout_footer()


func _layout_footer() -> void:
	if _footer == null:
		return
	var width := maxf(size.x, 320.0)
	_footer.position = Vector2(0, size.y - FOOT)
	_footer.size = Vector2(width, FOOT)
	_footer_left.position = Vector2(8, 0)
	_footer_left.size = Vector2(230, FOOT)
	_footer_center.position = Vector2(236, 0)
	_footer_center.size = Vector2(maxf(width - 236 - 92, 60.0), FOOT)
	_footer_right.position = Vector2(width - 92, 0)
	_footer_right.size = Vector2(84, FOOT)


func _hex_box_height() -> float:
	return 62.0 if _hex_box != null and _hex_box.visible else 0.0


func _rebuild_hex_box() -> void:
	_clear(_hex_box)
	if not _setup_info().is_empty():
		_hex_box.visible = false
		return
	var frame: Dictionary = view.get("frame", {})
	var info: Variant = frame.get("selectedHexInfo")
	if not info is Dictionary or (info as Dictionary).is_empty():
		_hex_box.visible = false
		return
	var hex_info: Dictionary = info
	var terrain := _terrain_text(str(hex_info.get("terrain", "")))
	var title_text := str(hex_info.get("hex", ""))
	if terrain != "":
		title_text += " " + terrain
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label(title_text, 12, TITLE)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	var divider := ColorRect.new()
	divider.color = HAIR
	divider.custom_minimum_size = Vector2(0, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(divider)
	var control := str(hex_info.get("control", ""))
	var stack := int(hex_info.get("stack", 0))
	var fort := int(hex_info.get("fort", 0))
	var fort_parts := PackedStringArray()
	if fort > 0:
		fort_parts.append(str(fort))
	if bool(hex_info.get("fortress", false)):
		fort_parts.append("要塞")
	for pair: Array in [["控制", str(SIDE_NAMES.get(control, control)) if control != "" else "—"],
			["堆叠", str(stack)], ["工事", " ".join(fort_parts) if not fort_parts.is_empty() else "—"]]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		var key_label := _label(str(pair[0]), 10, MUTED)
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(key_label)
		var value_label := _label(str(pair[1]), 10, TEXT)
		value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(value_label)
		column.add_child(row)
	_hex_box.add_child(column)
	_hex_box.visible = true
	_hex_box.size = Vector2(108, 62)
	_hex_box.position = Vector2(8, TOP + 6)


func _rebuild_stack_bar() -> void:
	_clear(_stack_bar)
	var selected_hex := ""
	if view.get("hex") != null:
		selected_hex = str(view.get("hex", ""))
	if selected_hex == "":
		var info: Variant = view.get("frame", {}).get("selectedHexInfo")
		if info is Dictionary:
			selected_hex = str((info as Dictionary).get("hex", ""))
	if selected_hex == "":
		_stack_bar.visible = false
		_tray.visible = false
		return
	var counters: Array = []
	for raw: Variant in view.get("frame", {}).get("mapStacks", []):
		if not raw is Dictionary:
			continue
		var stack: Dictionary = raw
		if str(stack.get("hex", "")) != selected_hex:
			continue
		for page: Variant in stack.get("pages", []):
			if page is Array:
				for counter: Variant in page:
					if counter is Dictionary:
						counters.append(counter)
		break
	if counters.is_empty():
		_stack_bar.visible = false
		_tray.visible = false
		return
	var roster_ids := {}
	for raw: Variant in view.get("roster", []):
		if raw is Dictionary:
			roster_ids[str((raw as Dictionary).get("id", ""))] = true
	var selected_ids := {}
	for raw: Variant in view.get("unitIds", []):
		selected_ids[str(raw)] = true
	if view.get("unitId") != null:
		selected_ids[str(view.get("unitId"))] = true
	var shown := counters.slice(0, 12)
	var tray_width := _tray_width()
	var available := maxf(tray_width - 20.0, 160.0)
	var gap := 4.0
	var card_size := floorf((available - gap * maxf(shown.size() - 1, 0)) / maxf(shown.size(), 1))
	card_size = clampf(card_size, 32.0, CARD)
	for raw: Variant in shown:
		var counter: Dictionary = raw
		var id := str(counter.get("id", ""))
		var button := _icon_button(str(counter.get("asset", "")), Vector2(card_size, card_size),
			selected_ids.has(id), false)
		button.tooltip_text = str(counter.get("label", id))
		if roster_ids.has(id):
			button.pressed.connect(_on_unit_pressed.bind(id))
		else:
			button.disabled = false
			button.focus_mode = Control.FOCUS_NONE
			button.mouse_filter = Control.MOUSE_FILTER_STOP
			button.pressed.connect(func() -> void: pass)
		button.gui_input.connect(_on_stack_card_gui_input.bind(id))
		_stack_bar.add_child(button)
	_stack_bar.visible = true
	_tray.visible = true
	_layout_stack_bar(card_size)


func _full_sheet_open() -> bool:
	return _sheet != null and _sheet.visible and not _sheet_dock


func _tray_width() -> float:
	return maxf(size.x - (SHEET_W if _full_sheet_open() else 0.0), 160.0)


func _layout_stack_bar(card_size: float = CARD) -> void:
	if _stack_bar == null or not _stack_bar.visible:
		return
	var tray_width := _tray_width()
	var tray_y := size.y - FOOT - TRAY_H
	if _tray != null:
		_tray.visible = true
		_tray.position = Vector2(0, tray_y)
		_tray.size = Vector2(tray_width, TRAY_H)
	var count := _stack_bar.get_child_count()
	var width := count * card_size + maxf(count - 1, 0) * 4.0
	_stack_bar.position = Vector2(8.0, tray_y + floorf((TRAY_H - card_size) * 0.5))
	_stack_bar.size = Vector2(width, card_size)


func _rebuild_chips() -> void:
	for child in _chip_box.get_children():
		child.queue_free()
	_chip_buttons.clear()
	_left_chips.clear()
	var waiting := waiting_air_entries()
	if not waiting.is_empty():
		var air_chip := _make_button("空军盒 · %d" % waiting.size(), 28, 11)
		air_chip.focus_mode = Control.FOCUS_NONE
		air_chip.pressed.connect(func() -> void: open_setup_air_box())
		if _float_mode == "setup-air":
			air_chip.add_theme_stylebox_override("normal", _style(SELECTED, Color(1, 1, 1, 0.95), 2, 2))
			air_chip.add_theme_color_override("font_color", TITLE)
		_chip_box.add_child(air_chip)
		_left_chips.append(air_chip)
	# TTW 3.3b：苏军增援阶段拉方面军边界，入口放左侧按钮带；草稿态时按钮文字切为提示。
	var boundary: Variant = view.get("frontBoundaryControl")
	if boundary is Dictionary and not (boundary as Dictionary).is_empty():
		var frame: Dictionary = view.get("frame", {}) if view.get("frame") is Dictionary else {}
		var hint := str(frame.get("frontBoundaryHint", ""))
		var boundary_key := str((boundary as Dictionary).get("key", ""))
		var boundary_label := str((boundary as Dictionary).get("label", ""))
		var boundary_chip := _make_button(hint if hint != "" else boundary_label, 28, 11)
		boundary_chip.set_meta("chip_width", 200.0)
		boundary_chip.focus_mode = Control.FOCUS_NONE
		boundary_chip.tooltip_text = boundary_label
		boundary_chip.pressed.connect(_on_chip_pressed.bind(boundary_key))
		if hint != "":
			boundary_chip.add_theme_stylebox_override("normal", _style(SELECTED, Color(1, 1, 1, 0.95), 2, 2))
			boundary_chip.add_theme_color_override("font_color", TITLE)
		_chip_box.add_child(boundary_chip)
		_left_chips.append(boundary_chip)
	var refit: Variant = view.get("airRefit")
	if refit is Dictionary:
		for raw: Variant in (refit as Dictionary).get("bases", []):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			if str(entry.get("kind", "")) != "off-map-air":
				continue
			var key := str(entry.get("key", ""))
			var side := ""
			if str(entry.get("box", "")) == "rumania":
				side = "axis"
			var label_text := "罗马尼亚空军盒" if side == "axis" else "离图空军盒"
			if side != "":
				label_text = "%s空军盒" % str(SIDE_NAMES.get(side, side))
			var button := _make_button("%s · %d" % [label_text, (entry.get("aircraft", []) as Array).size()], 28, 11)
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_on_chip_pressed.bind(key))
			if _refit_base == key or (_float_mode == "offmap-refit" and _float_side == key):
				button.add_theme_stylebox_override("normal", _style(SELECTED, Color(1, 1, 1, 0.95), 2, 2))
				button.add_theme_color_override("font_color", TITLE)
			_chip_box.add_child(button)
			_chip_buttons.append(button)
	_layout_chips()


func _layout_chips() -> void:
	if _chip_box == null:
		return
	var sheet_open := _full_sheet_open()
	var right := size.x - (SHEET_W if sheet_open else 0.0) - 8.0
	var cursor := TOP + 8.0
	for raw: Variant in _chip_buttons:
		var button: Button = raw
		button.size = Vector2(124, 28)
		button.position = Vector2(right - 124.0, cursor)
		cursor += 32.0
	var left_y := TOP + 6.0
	if _hex_box != null and _hex_box.visible:
		left_y += _hex_box_height() + 4.0
	for raw: Variant in _left_chips:
		var left_button: Button = raw
		var left_width := float(left_button.get_meta("chip_width", 124.0))
		left_button.size = Vector2(left_width, 28)
		left_button.position = Vector2(8.0, left_y)
	if _zoom_box != null:
		var zoom_x := size.x - (SHEET_W if _full_sheet_open() else 0.0) - 36.0
		_zoom_box.position = Vector2(maxf(zoom_x, 4.0), size.y - FOOT - TRAY_H - 92.0)
		_zoom_box.size = Vector2(28, 90)
	left_y = TOP + 8.0
	_chip_box.position = Vector2.ZERO
	_chip_box.size = Vector2(size.x, maxf(size.y, 1.0))
	_chip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _chip_blocks(point: Vector2) -> bool:
	for raw: Variant in _chip_buttons:
		var button: Button = raw
		if button.get_global_rect().has_point(point):
			return true
	for raw: Variant in _left_chips:
		var left_button: Button = raw
		if left_button.get_global_rect().has_point(point):
			return true
	return false


func _build_dock_header(sheet_data: Dictionary, closable: bool, window_name: String) -> PanelContainer:
	var header := PanelContainer.new()
	header.custom_minimum_size = Vector2(0, HEAD_H)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.add_theme_stylebox_override("panel", _header_style())
	header.gui_input.connect(_on_dock_header_input.bind(window_name))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(row)
	var title := _label(str(sheet_data.get("title", "")), 13, TITLE)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	var subtitle := str(sheet_data.get("subtitle", ""))
	if subtitle != "":
		var sub := _label(subtitle, 10, DIM)
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub.clip_text = true
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sub)
	else:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(spacer)
	var tag_text := str(sheet_data.get("rule", ""))
	if tag_text != "":
		var tag := PanelContainer.new()
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0), EDGE, 1, 0, 4, 1))
		var tag_label := _label(tag_text, 9, ACCENT)
		tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_child(tag_label)
		row.add_child(tag)
	if closable:
		var close := Icon.new()
		close.glyph = "close"
		close.tint = ACCENT
		close.focus_mode = Control.FOCUS_NONE
		close.custom_minimum_size = Vector2(26, 24)
		close.mouse_filter = Control.MOUSE_FILTER_STOP
		close.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
		close.add_theme_stylebox_override("hover", _style(RAISED, HAIR, 1, 0))
		close.add_theme_stylebox_override("pressed", _style(SELECTED, EDGE, 1, 0))
		if window_name == "float":
			close.pressed.connect(_close_float_pressed)
		elif window_name == "settings":
			close.pressed.connect(func() -> void:
				_settings_open = false
				_rebuild_settings()
				_layout())
		else:
			close.pressed.connect(_close_sheet)
		row.add_child(close)
	return header


func _tray_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(GLASS, 0.9)
	style.border_color = HAIR
	style.border_width_top = 1
	return style


func _header_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = HAIR
	style.border_width_bottom = 1
	style.content_margin_left = 10
	style.content_margin_right = 4
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style


func _on_dock_header_input(event: InputEvent, window_name: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.double_click:
				if window_name == "float":
					_float_custom_pos = Vector2(-1, -1)
				else:
					_sheet_custom_pos = Vector2(-1, -1)
				_layout()
				return
			_drag_window = window_name
			var origin := _float_panel.position if window_name == "float" else _sheet.position
			_drag_window_offset = get_global_mouse_position() - origin
		else:
			if _drag_window == window_name:
				_drag_window = ""
	elif event is InputEventMouseMotion and _drag_window == window_name:
		var target := get_global_mouse_position() - _drag_window_offset
		if window_name == "float":
			_float_custom_pos = target
		else:
			_sheet_custom_pos = target
		_layout()


func _rebuild_sheet() -> void:
	_clear(_sheet)
	_sheet.visible = false
	_sheet_kind = ""
	_sheet_dock = false
	var sheet_data := _determine_sheet()
	var kind := str(sheet_data.get("kind", ""))
	if kind == "":
		return
	_sheet_kind = kind
	_sheet_dock = kind in ["combat", "initiative", "result", "refit"]
	_sheet.visible = true
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	_sheet.add_child(box)
	var header := _build_dock_header(sheet_data, bool(sheet_data.get("closable", false)), "sheet")
	box.add_child(header)
	if kind == "setup":
		_fill_setup_sheet(box, sheet_data)
		return
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(body_margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
	var footer_margin := MarginContainer.new()
	footer_margin.add_theme_constant_override("margin_left", 10)
	footer_margin.add_theme_constant_override("margin_right", 10)
	footer_margin.add_theme_constant_override("margin_top", 0)
	footer_margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(footer_margin)
	var footer_box := VBoxContainer.new()
	footer_box.add_theme_constant_override("separation", 6)
	footer_margin.add_child(footer_box)
	match kind:
		"refit":
			_fill_refit_sheet(content, footer_box, sheet_data)
		"combat":
			_fill_combat_sheet(content, sheet_data)
		"result":
			_fill_result_sheet(content, sheet_data)
		"initiative":
			_fill_initiative_sheet(content, sheet_data)
		"actions":
			_fill_actions_sheet(content, sheet_data)


func _rebuild_setup_summary() -> void:
	if _setup_summary == null:
		return
	_clear(_setup_summary)
	var setup_now := _setup_info()
	if setup_now.is_empty():
		_setup_summary.visible = false
		return
	var pending_now: Dictionary = setup_now.get("pending", {})
	var pending_count := int(pending_now.get("ground", 0)) + int(pending_now.get("supply", 0)) \
		+ int(pending_now.get("air", 0))
	var scripted_now := bool(setup_now.get("scripted", false))
	var step_kind_now := str(setup_now.get("stepKind", ""))
	_setup_summary.visible = pending_count == 0 and (not scripted_now or step_kind_now == "confirm")
	if not _setup_summary.visible:
		return
	_setup_summary.add_theme_stylebox_override("panel", _style(Color(GLASS, 0.94), HAIR, 1, 0, 10, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	_setup_summary.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	column.add_child(head)
	head.add_child(_label("初设", 12, TITLE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	head.add_child(_setup_tag(str(setup_now.get("rule", "5.7"))))
	column.add_child(_setup_divider())
	column.add_child(_label("固定项 · 自动 %d 枚" % int(setup_now.get("fixedCount", 0)), 10, TEXT))
	column.add_child(_label("地面与基地 %d" % int(pending_now.get("ground", 0)), 10, TEXT))
	column.add_child(_label("SP 与运输点 %d" % int(pending_now.get("supply", 0)), 10, TEXT))
	column.add_child(_label("飞机 %d" % int(pending_now.get("air", 0)), 10, TEXT))
	var reserve_now: Dictionary = setup_now.get("reserve", {})
	var limit_now := int(reserve_now.get("limit", 0))
	if limit_now > 0:
		column.add_child(_label("预备标记 %d/%d" % [int(reserve_now.get("used", 0)), limit_now], 10, TEXT))
	var done := _setup_primary_button("完成初设", 28)
	done.custom_minimum_size = Vector2(0, 28)
	done.pressed.connect(_complete_setup_pressed.bind(str(setup_now.get("side", ""))))
	column.add_child(done)


func _setup_tag(text: String) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0), EDGE, 1, 0, 4, 1))
	var tag_label := _label(text, 9, ACCENT)
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(tag_label)
	return tag


func _setup_divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.color = HAIR
	divider.custom_minimum_size = Vector2(0, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func _setup_primary_button(text: String, height: float) -> Button:
	var button := _make_button(text, height, 10)
	button.add_theme_color_override("font_color", Color("#121512"))
	button.add_theme_color_override("font_hover_color", Color("#0b0d0b"))
	button.add_theme_color_override("font_pressed_color", Color("#0b0d0b"))
	button.add_theme_color_override("font_disabled_color", Color("#4b524c"))
	button.add_theme_stylebox_override("normal", _style(Color("#c9cfcb"), Color("#e8ece8"), 1, 2))
	button.add_theme_stylebox_override("hover", _style(Color("#dfe5e0"), Color("#ffffff"), 1, 2))
	button.add_theme_stylebox_override("pressed", _style(Color("#aeb5b0"), Color("#dfe5e0"), 1, 2))
	button.add_theme_stylebox_override("disabled", _style(Color("#4a514c"), Color("#5c645e"), 1, 2))
	return button


func _selected_setup_tab() -> String:
	if _setup_tab == "ground" or _setup_tab == "supply" or _setup_tab == "air":
		return _setup_tab
	return "ground"


func _fill_setup_sheet(sheet_box: VBoxContainer, sheet_data: Dictionary) -> void:
	var setup_now: Dictionary = sheet_data.get("setup", {})
	var pending_now: Dictionary = setup_now.get("pending", {})
	var pending_count := int(pending_now.get("ground", 0)) + int(pending_now.get("supply", 0)) \
		+ int(pending_now.get("air", 0))
	var tab_key := _selected_setup_tab()
	var tabs_margin := MarginContainer.new()
	tabs_margin.add_theme_constant_override("margin_left", 8)
	tabs_margin.add_theme_constant_override("margin_right", 8)
	tabs_margin.add_theme_constant_override("margin_top", 6)
	tabs_margin.add_theme_constant_override("margin_bottom", 4)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs_margin.add_child(tabs)
	sheet_box.add_child(tabs_margin)
	var tab_specs := [["ground", "地面与基地"], ["supply", "SP 与运输点"], ["air", "飞机"]]
	for spec: Array in tab_specs:
		var key := str(spec[0])
		var tab_button := _make_button("%s %d" % [str(spec[1]), int(pending_now.get(key, 0))], 24, 9)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == tab_key:
			tab_button.add_theme_color_override("font_color", TITLE)
			tab_button.add_theme_stylebox_override("normal", _style(SELECTED, TITLE, 1, 2))
			tab_button.add_theme_stylebox_override("hover", _style(SELECTED, TITLE, 1, 2))
		tab_button.pressed.connect(_setup_tab_pressed.bind(key))
		tabs.add_child(tab_button)
	sheet_box.add_child(_setup_divider())
	if tab_key == "air":
		sheet_box.add_child(_build_setup_air_pickbar(setup_now))
	elif str(setup_now.get("choiceSelected", "")) != "":
		var choice_pickbar := _build_setup_choice_pickbar(setup_now)
		if choice_pickbar != null:
			sheet_box.add_child(choice_pickbar)
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 6)
	body_margin.add_theme_constant_override("margin_bottom", 6)
	sheet_box.add_child(body_margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
	match tab_key:
		"ground":
			_fill_setup_ground(content, setup_now)
		"supply":
			_fill_setup_supply(content, setup_now)
		"air":
			_fill_setup_air(content, setup_now)
	var scripted_now := bool(setup_now.get("scripted", false))
	var primary_action_value: Variant = setup_now.get("primaryAction", {})
	var has_primary_action := primary_action_value is Dictionary and not (primary_action_value as Dictionary).is_empty()
	var show_footer := false
	if scripted_now:
		show_footer = has_primary_action
	else:
		show_footer = pending_count > 0
	if show_footer:
		var footer_margin := MarginContainer.new()
		footer_margin.add_theme_constant_override("margin_left", 10)
		footer_margin.add_theme_constant_override("margin_right", 10)
		footer_margin.add_theme_constant_override("margin_top", 0)
		footer_margin.add_theme_constant_override("margin_bottom", 8)
		sheet_box.add_child(footer_margin)
		var footer_row := HBoxContainer.new()
		footer_row.add_theme_constant_override("separation", 6)
		footer_margin.add_child(footer_row)
		if scripted_now:
			var primary_button := _setup_primary_button(str(setup_now.get("primaryLabel", "")), 30)
			primary_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			primary_button.pressed.connect(_setup_primary_action_pressed)
			footer_row.add_child(primary_button)
		else:
			var auto_button := _make_button("自动放置", 30, 9)
			auto_button.custom_minimum_size = Vector2(108, 30)
			auto_button.disabled = pending_count <= 0
			auto_button.pressed.connect(_setup_auto_place_pressed)
			footer_row.add_child(auto_button)
			var complete_button := _setup_primary_button("确认", 30)
			complete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			complete_button.pressed.connect(_complete_setup_pressed.bind(str(setup_now.get("side", ""))))
			footer_row.add_child(complete_button)


func _setup_tab_pressed(key: String) -> void:
	_setup_tab = key
	_rebuild_all()


func _fill_setup_ground(content: VBoxContainer, setup_now: Dictionary) -> void:
	var pending_now: Dictionary = setup_now.get("pending", {})
	var scripted_now := bool(setup_now.get("scripted", false))
	var step_kind := str(setup_now.get("stepKind", ""))
	content.add_child(_label("待落位 %d 项" % int(pending_now.get("ground", 0)), 9, MUTED))
	if scripted_now:
		if step_kind == "place":
			var card_value: Variant = setup_now.get("currentCard", {})
			if card_value is Dictionary and not (card_value as Dictionary).is_empty():
				var card: Dictionary = card_value
				content.add_child(_setup_divider())
				var card_row := HBoxContainer.new()
				card_row.add_theme_constant_override("separation", 8)
				content.add_child(card_row)
				var unit_chip := _icon_button(str(card.get("asset", "")), Vector2(40, 40), false, false)
				unit_chip.tooltip_text = str(card.get("name", ""))
				card_row.add_child(unit_chip)
				var card_labels := VBoxContainer.new()
				card_labels.add_theme_constant_override("separation", 1)
				card_labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card_row.add_child(card_labels)
				var name_label := _label(str(card.get("name", "")), 10, TEXT)
				name_label.clip_text = true
				card_labels.add_child(name_label)
				card_labels.add_child(_label("剩 %d" % int(pending_now.get("ground", 0)), 9, DIM))
			return
		if step_kind == "draw":
			content.add_child(_setup_divider())
			var draw_row := HBoxContainer.new()
			draw_row.add_theme_constant_override("separation", 6)
			content.add_child(draw_row)
			draw_row.add_child(_label("警戒营", 10, TEXT))
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			draw_row.add_child(spacer)
			draw_row.add_child(_label("剩 %d" % int(setup_now.get("drawRemaining", 0)), 9, DIM))
			return
		if step_kind != "confirm":
			return
	_fill_setup_choices(content, setup_now, "ground")
	var posture_rows: Array = setup_now.get("postureRows", []) if setup_now.get("postureRows") is Array else []
	if not posture_rows.is_empty():
		content.add_child(_setup_divider())
		content.add_child(_label("姿态", 9, MUTED))
		for raw: Variant in posture_rows:
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var posture_button := _make_button(str(row.get("label", "")), 28, 10)
			posture_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			posture_button.pressed.connect(_send_row.bind(row))
			content.add_child(posture_button)


func _fill_setup_supply(content: VBoxContainer, setup_now: Dictionary) -> void:
	var pending_now: Dictionary = setup_now.get("pending", {})
	content.add_child(_label("待落位 %d 项" % int(pending_now.get("supply", 0)), 9, MUTED))
	_fill_setup_choices(content, setup_now, "supply")


func _setup_choices_of(setup_now: Dictionary, category: String) -> Array:
	var result := []
	var raw_list: Variant = setup_now.get("choices", [])
	if not raw_list is Array:
		return result
	for raw: Variant in raw_list:
		if raw is Dictionary and str((raw as Dictionary).get("category", "ground")) == category:
			result.append(raw)
	return result


func _fill_setup_choices(content: VBoxContainer, setup_now: Dictionary, category: String) -> void:
	var choices := _setup_choices_of(setup_now, category)
	if choices.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	content.add_child(grid)
	for raw: Variant in choices:
		if not raw is Dictionary:
			continue
		var choice: Dictionary = raw
		var choice_id := str(choice.get("id", ""))
		var is_selected := bool(choice.get("selected", false))
		var card := _icon_button(str(choice.get("asset", "")), Vector2(40, 40), is_selected, true)
		card.tooltip_text = str(choice.get("name", choice_id))
		var remaining := int(choice.get("remaining", 0))
		if int(choice.get("count", 0)) > 1 and remaining > 0:
			var badge := _label(str(remaining), 7, Color("#f4f7f4"))
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			badge.add_theme_stylebox_override("normal",
				_style(Color("#262b28"), Color("#c9cfcb"), 1, 1, 2, 0))
			badge.position = Vector2(24, 26)
			badge.size = Vector2(14, 12)
			card.add_child(badge)
		card.pressed.connect(_setup_choice_pick_pressed.bind(choice_id))
		grid.add_child(card)


func _setup_choice_by_id(setup_now: Dictionary, choice_id: String) -> Dictionary:
	var raw_list: Variant = setup_now.get("choices", [])
	if raw_list is Array:
		for raw: Variant in raw_list:
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == choice_id:
				return raw
	return {}


func _build_setup_choice_pickbar(setup_now: Dictionary) -> Control:
	var selected := str(setup_now.get("choiceSelected", ""))
	var choice := _setup_choice_by_id(setup_now, selected)
	if choice.is_empty():
		return null
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	var cancel := _make_button("取消选格", 22, 9)
	cancel.pressed.connect(_setup_choice_pick_pressed.bind(""))
	row.add_child(cancel)
	row.add_child(_label(str(choice.get("name", selected)), 9, TEXT))
	row.add_child(_label("剩 %d" % int(choice.get("remaining", 0)), 9, DIM))
	return margin


func _setup_choice_pick_pressed(choice_id: String) -> void:
	var current := str(_setup_info().get("choiceSelected", ""))
	requested.emit({"kind": "setup-choice-pick", "choiceId": "" if current == choice_id else choice_id})


func _setup_air_all_chips(setup_now: Dictionary) -> Array:
	var chips: Array = []
	var air_now: Dictionary = setup_now.get("air", {})
	var groups: Array = air_now.get("groups", []) if air_now.get("groups") is Array else []
	for raw_group: Variant in groups:
		if not raw_group is Dictionary:
			continue
		var group_chips: Variant = (raw_group as Dictionary).get("chips", [])
		if group_chips is Array:
			for chip_raw: Variant in group_chips:
				if chip_raw is Dictionary:
					chips.append(chip_raw)
	return chips


func _setup_air_chip_by_id(setup_now: Dictionary, piece_id: String) -> Dictionary:
	for raw: Variant in _setup_air_all_chips(setup_now):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
			return raw
	return {}


func _fill_setup_air(content: VBoxContainer, setup_now: Dictionary) -> void:
	var air_now: Dictionary = setup_now.get("air", {})
	var groups: Array = air_now.get("groups", []) if air_now.get("groups") is Array else []
	if groups.is_empty():
		content.add_child(_label("待落位 0 项", 9, MUTED))
		return
	var selected := str(air_now.get("selected", ""))
	for group_index in groups.size():
		var raw_group: Variant = groups[group_index]
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		if group_index > 0:
			content.add_child(_setup_divider())
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		content.add_child(head)
		head.add_child(_label(str(group.get("label", "")), 9, MUTED))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(spacer)
		head.add_child(_label(str(int(group.get("count", 0))), 9, DIM))
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		content.add_child(grid)
		var group_chips: Array = group.get("chips", []) if group.get("chips") is Array else []
		for raw_chip: Variant in group_chips:
			if not raw_chip is Dictionary:
				continue
			var chip: Dictionary = raw_chip
			var piece_id := str(chip.get("id", ""))
			var placed := bool(chip.get("placed", false))
			var is_selected := selected != "" and selected == piece_id
			var card := _icon_button(str(chip.get("asset", "")), Vector2(40, 40), is_selected, true)
			card.tooltip_text = str(chip.get("name", piece_id))
			if placed:
				card.modulate = Color(1, 1, 1, 0.36)
				card.pressed.connect(_setup_air_return_pressed.bind(str(setup_now.get("side", "")), piece_id))
			else:
				if bool(chip.get("reduced", false)):
					var badge := _label("减", 7, Color("#ffd9d0"))
					badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
					badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					badge.add_theme_stylebox_override("normal",
						_style(Color("#5a1d14"), Color("#c86a5a"), 1, 1, 2, 0))
					badge.position = Vector2(26, 28)
					badge.size = Vector2(12, 10)
					card.add_child(badge)
				card.pressed.connect(_setup_air_pick_pressed.bind(piece_id))
			grid.add_child(card)


func _build_setup_air_pickbar(setup_now: Dictionary) -> Control:
	var air_now: Dictionary = setup_now.get("air", {})
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	var selected := str(air_now.get("selected", ""))
	if selected != "":
		var chip := _setup_air_chip_by_id(setup_now, selected)
		var offmap_bases: Array = air_now.get("offmapBases", []) if air_now.get("offmapBases") is Array else []
		for raw_base: Variant in offmap_bases:
			var base_name := str((raw_base as Dictionary).get("box", "")) if raw_base is Dictionary else str(raw_base)
			if base_name == "":
				continue
			var label_text := "入盒"
			if offmap_bases.size() > 1:
				label_text = "入盒·%s" % _setup_box_short_name(base_name)
			var box_button := _make_button(label_text, 22, 9)
			box_button.pressed.connect(_setup_air_box_pressed.bind(selected, base_name))
			row.add_child(box_button)
		var cancel := _make_button("取消选格", 22, 9)
		cancel.pressed.connect(_setup_air_pick_pressed.bind(""))
		row.add_child(cancel)
		row.add_child(_label(str(chip.get("name", selected)), 9, TEXT))
		var definition := str(chip.get("definition", ""))
		var remaining := 0
		for raw: Variant in _setup_air_all_chips(setup_now):
			if raw is Dictionary and not bool((raw as Dictionary).get("placed", false)) \
					and str((raw as Dictionary).get("definition", "")) == definition:
				remaining += 1
		row.add_child(_label("剩 %d" % remaining, 9, DIM))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	else:
		var spacer_left := Control.new()
		spacer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer_left)
	row.add_child(_label("盒 %d" % int(air_now.get("boxCount", 0)), 9, DIM))
	return margin


func _setup_box_short_name(base_name: String) -> String:
	match base_name:
		"rumania":
			return "罗马尼亚"
		"east":
			return "东线"
	return base_name


func _setup_air_pick_pressed(piece_id: String) -> void:
	var air_now: Dictionary = _setup_info().get("air", {})
	var current := str(air_now.get("selected", ""))
	requested.emit({"kind": "setup-air-pick", "pieceId": "" if current == piece_id else piece_id})


func _setup_air_return_pressed(side: String, piece_id: String) -> void:
	requested.emit({"kind": "command", "action": {
		"type": "return-campaign-aircraft", "side": side, "pieceId": piece_id}})


func _setup_air_box_pressed(piece_id: String, base_name: String) -> void:
	requested.emit({"kind": "setup-air-place", "pieceId": piece_id,
		"base": {"kind": "off-map-air", "box": base_name}})


func _setup_auto_place_pressed() -> void:
	var setup_now := _setup_info()
	if setup_now.is_empty():
		return
	var actions: Array = []
	var side := str(setup_now.get("side", ""))
	for raw_choice: Variant in setup_now.get("choices", []):
		if not raw_choice is Dictionary:
			continue
		var choice: Dictionary = raw_choice
		var left := int(choice.get("remaining", 0))
		var raw_candidates: Variant = choice.get("candidates", [])
		var candidates: Array = raw_candidates if raw_candidates is Array else []
		if left <= 0 or candidates.is_empty():
			continue
		var unique := bool(choice.get("uniqueHex", false))
		var used := {}
		for index in left:
			var picked := ""
			for offset in candidates.size():
				var candidate := str(candidates[(index + offset) % candidates.size()])
				if unique and used.has(candidate):
					continue
				picked = candidate
				break
			if picked == "":
				break
			used[picked] = true
			actions.append({"type": "place-campaign-setup-choice", "side": side,
				"choiceId": str(choice.get("id", "")), "hex": picked})
	var air_now: Dictionary = setup_now.get("air", {})
	var usable_hex: Array = setup_now.get("usableHexBases", []) if setup_now.get("usableHexBases") is Array else []
	var fallback_base := {}
	if usable_hex.is_empty():
		var offmap_bases: Array = air_now.get("offmapBases", []) if air_now.get("offmapBases") is Array else []
		for raw_base: Variant in offmap_bases:
			var box_name := str((raw_base as Dictionary).get("box", "")) if raw_base is Dictionary else str(raw_base)
			if box_name != "":
				fallback_base = {"kind": "off-map-air", "box": box_name}
				break
	if not (usable_hex.is_empty() and fallback_base.is_empty()):
		var index := 0
		for raw: Variant in _setup_air_all_chips(setup_now):
			if raw is Dictionary and not bool((raw as Dictionary).get("placed", false)):
				var base := fallback_base
				if not usable_hex.is_empty():
					base = {"kind": "hex", "hex": str(usable_hex[index % usable_hex.size()])}
					index += 1
				actions.append({"type": "place-campaign-aircraft", "side": side,
					"pieceId": str((raw as Dictionary).get("id", "")), "base": base})
	if actions.is_empty():
		return
	requested.emit({"kind": "command", "actions": actions})


func _complete_setup_pressed(side: String) -> void:
	if side == "":
		return
	var setup_now := _setup_info()
	var complete_value: Variant = setup_now.get("completeAction", {})
	if complete_value is Dictionary and not (complete_value as Dictionary).is_empty():
		requested.emit({"kind": "command", "action": complete_value})
		return
	requested.emit({"kind": "command", "action": {
		"type": "complete-campaign-setup", "side": side}})


func _setup_primary_action_pressed() -> void:
	var setup_now := _setup_info()
	var action_value: Variant = setup_now.get("primaryAction", {})
	if action_value is Dictionary and not (action_value as Dictionary).is_empty():
		requested.emit({"kind": "command", "action": action_value})


func _determine_sheet() -> Dictionary:
	var victory: Variant = view.get("victory")
	var ended := bool(view.get("ended", false)) \
		or (victory is Dictionary and not (victory as Dictionary).is_empty())
	if ended:
		return {"kind": "result", "title": "终局", "subtitle": "对局结果",
			"rule": "5.0", "closable": false,
			"victory": victory if victory is Dictionary else {}}
	var refit: Variant = view.get("airRefit")
	if refit is Dictionary and _refit_base != "":
		var base := _refit_base_entry()
		if not base.is_empty() and str(base.get("kind", "")) != "off-map-air":
			return {"kind": "refit", "title": "整备 · 选机", "subtitle": "点选飞机后确认",
				"rule": "15.1", "closable": true, "base": base}
	var combat: Variant = view.get("combatInfo")
	if combat is Dictionary and not (combat as Dictionary).is_empty():
		var info: Dictionary = combat
		var title_text := "战斗结算" if str(info.get("kind", "")) == "combat" else "轰炸结算"
		var sub_parts: Array = []
		if str(info.get("target", "")) != "":
			sub_parts.append(str(info.get("target", "")))
		var terrain := _terrain_text(str(info.get("terrain", "")))
		if terrain != "":
			sub_parts.append(terrain)
		return {"kind": "combat", "title": title_text,
			"subtitle": " · ".join(PackedStringArray(sub_parts)),
			"rule": "9.11", "closable": false, "info": info}
	var initiative: Variant = view.get("initiativeInfo")
	if initiative is Dictionary and not (initiative as Dictionary).is_empty():
		return {"kind": "initiative", "title": "回合结束", "subtitle": "主动权",
			"rule": "2.3", "closable": false, "info": initiative}
	var setup_now := _setup_info()
	if not setup_now.is_empty():
		var setup_side := str(setup_now.get("side", ""))
		return {"kind": "setup", "title": "初设与开局",
			"subtitle": str(SIDE_NAMES.get(setup_side, setup_side)),
			"rule": str(setup_now.get("rule", "5.7")), "closable": false,
			"setup": setup_now}
	var rows := _sheet_action_rows()
	if not rows.is_empty():
		return {"kind": "actions", "title": _actions_title(), "subtitle": "",
			"rule": "", "closable": false, "rows": rows}
	return {}


const SHEET_HIDDEN_ACTION_TYPES := {
	"mark-campaign-reserve": true, "unmark-campaign-reserve": true,
	"set-campaign-mode": true, "fuel-campaign-formation": true, "fuel-campaign-unit": true,
	"select-campaign-stack": true, "repack-campaign-transport": true,
	"form-campaign-extender": true, "dismantle-campaign-extender": true,
	"recall-ste": true, "deploy-ste": true,
	"deploy-campaign-ferry": true, "remove-campaign-ferry": true,
	"repair-campaign-volga-bridge": true, "ferry-campaign-supply": true,
	"work-campaign-airfield": true, "work-campaign-hedgehog": true,
	"place-campaign-kampfgruppe": true, "recall-campaign-kampfgruppe": true,
	"relocate-campaign-hq": true, "place-campaign-aircraft": true,
	"base-aircraft": true, "place-setup-alert": true, "choose-setup-loss": true,
	"recover-campaign-internal-stocks": true, "choose-campaign-formation-trace": true,
	"assign-campaign-attrition": true,
}


func _sheet_action_rows() -> Array:
	var rows: Array = []
	var action_rows: Array = view.get("actions", []) if view.get("actions") is Array else []
	var advance := _advance_row()
	var advance_key := str(advance.get("key", "")) if not advance.is_empty() else ""
	if action_rows.size() == 1 and advance_key != "" \
			and str((action_rows[0] as Dictionary).get("key", "")) == advance_key:
		return []
	for raw: Variant in action_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if advance_key != "" and str(row.get("key", "")) == advance_key:
			continue
		var hidden := false
		for action_type: String in _row_action_types(row):
			if SHEET_HIDDEN_ACTION_TYPES.has(action_type):
				hidden = true
				break
		if not hidden and row.get("actions") is Array:
			for action: Variant in row.actions:
				if action is Dictionary and str((action as Dictionary).get("type", "")) == "move-campaign-ground" \
						and bool((action as Dictionary).get("kesselFreeMove", false)):
					hidden = true
					break
		if hidden:
			continue
		rows.append(row)
	return rows


func _actions_title() -> String:
	match str(view.get("phaseId", "")):
		"setup":
			return "初设"
		"pre-turn":
			return "回合前"
		"reinforcement":
			return "增援"
		"aircraft-refit":
			return "整备"
		"supply":
			return "补给"
		"cleanup":
			return "清整"
		_:
			return "行动"


func _fill_actions_sheet(content: VBoxContainer, sheet_data: Dictionary) -> void:
	for raw: Variant in sheet_data.get("rows", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var button := _make_button(str(row.get("label", "")), 30, 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_send_row.bind(row))
		content.add_child(button)


func _fill_refit_sheet(content: VBoxContainer, box: VBoxContainer, sheet_data: Dictionary) -> void:
	var base: Dictionary = sheet_data.base
	var aircraft: Array = base.get("aircraft", [])
	var base_label := str(base.get("hex", ""))
	if str(base.get("kind", "")) == "off-map-air":
		base_label = "罗马尼亚空军盒" if str(base.get("box", "")) == "rumania" else "离图空军盒"
	elif base_label == "":
		base_label = "空军基地"
	var line := _label("基地 %s · %d架" % [base_label, aircraft.size()], 11, DIM)
	content.add_child(line)
	if bool(base.get("blocked", false)):
		var blocked := _label("未抵消敌方 ZOC（15.1C）", 11, ALERT)
		content.add_child(blocked)
	if aircraft.is_empty():
		var empty := _label("无待整备飞机", 11, MUTED)
		content.add_child(empty)
	else:
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		content.add_child(grid)
		for raw: Variant in aircraft:
			var craft: Dictionary = raw
			var id := str(craft.get("id", ""))
			var button := _icon_button(str(craft.get("asset", "")), Vector2(64, 64),
				_refit_piece == id, true)
			button.tooltip_text = str(craft.get("name", id))
			button.custom_minimum_size = Vector2(64, 64)
			button.pressed.connect(_on_refit_aircraft.bind(id))
			grid.add_child(button)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 10)
	var picked := 1 if _refit_piece != "" else 0
	var status_text := "已选 %d/1" % picked
	status_text += " · 费用 %dT" % int(base.get("cost", 0))
	status_text += " · 已整备 %d 架" % int(base.get("refitted", 0))
	status.add_child(_label(status_text, 10, DIM))
	content.add_child(status)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	box.add_child(footer)
	var confirm := _make_button("确认整备", 32, 12)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var can_confirm := _refit_piece != "" and int(base.get("remaining", 0)) > 0 \
		and not bool(base.get("blocked", false))
	confirm.disabled = not can_confirm
	confirm.pressed.connect(_confirm_refit)
	footer.add_child(confirm)


func _fill_combat_sheet(content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.info
	for raw_group: Variant in info.get("groups", []):
		if not raw_group is Dictionary:
			continue
		var group: Dictionary = raw_group
		var counters: Array = group.get("counters", [])
		if counters.is_empty():
			continue
		content.add_child(_label(str(group.get("title", "")), 11, MUTED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		content.add_child(row)
		for raw_counter: Variant in counters:
			var counter: Dictionary = raw_counter
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			var card := _icon_button(str(counter.get("asset", "")), Vector2(52, 52), false, false)
			card.tooltip_text = str(counter.get("name", ""))
			cell.add_child(card)
			var pips := HBoxContainer.new()
			pips.add_theme_constant_override("separation", 1)
			pips.alignment = BoxContainer.ALIGNMENT_CENTER
			var total := int(counter.get("steps", 1))
			var lost := int(counter.get("lost", 0))
			for index in total:
				var pip := ColorRect.new()
				pip.custom_minimum_size = Vector2(6, 3)
				pip.color = ALERT if index < lost else ACCENT
				pips.add_child(pip)
			cell.add_child(pips)
			row.add_child(cell)
	var actions: Array = view.get("actions", [])
	var rows := _action_rows_for_sheet(actions)
	for raw_row: Variant in rows:
		var row_data: Dictionary = raw_row
		var actions_list: Array = row_data.get("actions", []) if row_data.get("actions") is Array else []
		if actions_list.is_empty() and str(row_data.get("key", "")) == "":
			var wait := _label(str(row_data.get("label", "")), 11, MUTED)
			wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(wait)
			continue
		var button := _make_button(str(row_data.get("label", "")), 30, 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_send_row.bind(row_data))
		content.add_child(button)


func _fill_result_sheet(content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.get("victory", {})
	var status: Dictionary = view.get("status", {}) if view.get("status") is Dictionary else {}
	if info.is_empty():
		content.add_child(_label("对局已结束", 11, TEXT))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	var outcome := str(info.get("winner", info.get("outcome", "")))
	var outcome_text := "平局" if outcome == "draw" else "%s胜" % str(SIDE_NAMES.get(outcome, outcome))
	grid.add_child(_label("结果", 11, MUTED))
	grid.add_child(_label(outcome_text, 11, TITLE))
	var level := str(info.get("level", info.get("degree", "")))
	if level != "":
		grid.add_child(_label("等级", 11, MUTED))
		grid.add_child(_label(str({"major": "大胜", "minor": "小胜", "draw": "平局"}.get(level, level)), 11, TEXT))
	if info.has("vp"):
		grid.add_child(_label("VP", 11, MUTED))
		grid.add_child(_label("苏联 %+d" % int(info.get("vp", 0)), 11, TEXT))
	elif info.has("outcome") and status.has("vp"):
		grid.add_child(_label("VP", 11, MUTED))
		grid.add_child(_label("苏联 %+d" % int(status.get("vp", 0)), 11, TEXT))
	if info.has("sovietVp") or info.has("axisVp"):
		grid.add_child(_label("分项", 11, MUTED))
		grid.add_child(_label("苏 %d · 轴 %d" % [int(info.get("sovietVp", 0)),
			int(info.get("axisVp", 0))], 11, TEXT))
	var turn := int(info.get("turn", status.get("turn", 0)))
	if turn > 0:
		grid.add_child(_label("回合", 11, MUTED))
		grid.add_child(_label(str(turn), 11, TEXT))
	var reason := str(info.get("reason", ""))
	if reason != "":
		grid.add_child(_label("原因", 11, MUTED))
		grid.add_child(_label(str({"april-mud": "四月泥泞", "turn-limit": "回合终了",
			"evacuation": "撤离结算"}.get(reason, reason)), 11, TEXT))


func _number_text(value: float) -> String:
	return str(int(roundf(value))) if absf(value - roundf(value)) < 0.001 else str(snappedf(value, 0.1))


func _fill_initiative_sheet(content: VBoxContainer, sheet_data: Dictionary) -> void:
	var info: Dictionary = sheet_data.info
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	grid.add_child(_label("当前回合", 11, MUTED))
	var first := str(info.get("first", "soviet"))
	var turn_text := "%d/%d %s先手" % [int(info.get("turn", 1)), int(info.get("turns", 0)),
		str(SIDE_NAMES.get(first, first))]
	grid.add_child(_label(turn_text, 11, TEXT))
	grid.add_child(_label("主动权", 11, MUTED))
	var value_text := "待掷"
	if bool(info.get("rolled", false)):
		var winner := str(info.get("winner", ""))
		if str(info.get("source", "")) == "event":
			value_text = "%s胜" % str(SIDE_NAMES.get(winner, winner))
		else:
			value_text = "苏 %d · 轴 %d %s胜" % [int(info.get("sovietDice", 0)),
				int(info.get("axisDice", 0)), str(SIDE_NAMES.get(winner, winner))]
	grid.add_child(_label(value_text, 11, TEXT))
	for raw: Variant in view.get("actions", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var button := _make_button(str(row.get("label", "")), 32, 12)
		button.pressed.connect(_send_row.bind(row))
		content.add_child(button)


func _action_rows_for_sheet(actions: Array) -> Array:
	var rows: Array = []
	for raw: Variant in actions:
		if raw is Dictionary:
			rows.append(raw)
	return rows


func _rebuild_popup() -> void:
	_clear(_popup_box)
	var menu: Array = view.get("menu", []) if view.get("menu") is Array else []
	if not _menu_open or menu.is_empty():
		_popup.visible = false
		return
	var last_group := ""
	for raw: Variant in menu:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var group := str(row.get("group", ""))
		if group == "":
			last_group = ""
		elif group != last_group:
			var open := _menu_open_group == group
			var group_button := _make_button(("▾ " if open else "▸ ") + group, 28, 10)
			group_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			group_button.pressed.connect(_menu_group_pressed.bind(group))
			_popup_box.add_child(group_button)
			last_group = group
		if group != "" and _menu_open_group != group:
			continue
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.is_empty() and str(row.get("key", "")) == "":
			var wait := _label(str(row.get("label", "")), 11, MUTED)
			wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_popup_box.add_child(wait)
			continue
		var button := _make_button(str(row.get("label", "")), 30, 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_send_row.bind(row))
		_popup_box.add_child(button)
	_popup.visible = true
	_layout_popup()


func _menu_group_pressed(group: String) -> void:
	_menu_open_group = "" if _menu_open_group == group else group
	_rebuild_popup()


func _layout_popup() -> void:
	if _popup == null or not _popup.visible:
		return
	var rows := _popup_box.get_child_count()
	var bottom_reserved := FOOT + (TRAY_H if _tray != null and _tray.visible else 0.0) + 8.0
	var max_h := maxf(size.y - TOP - bottom_reserved - 8.0, 80.0)
	var height := minf(maxf(rows * 32.0 + 14.0, 36.0), max_h)
	var width := 250.0
	_popup.size = Vector2(width, height)
	_popup_scroll.position = Vector2(4, 4)
	_popup_scroll.size = Vector2(width - 8, height - 8)
	_popup_box.custom_minimum_size = Vector2(width - 16, 0)
	var x := clampf(_menu_anchor.x, 4.0, maxf(size.x - width - 4.0, 4.0))
	var y := clampf(_menu_anchor.y, TOP + 4.0,
		maxf(size.y - bottom_reserved - height - 4.0, TOP + 4.0))
	_popup.position = Vector2(x, y)


## 辅助卡上的一枚标记/算子：点它就是选中它，盘面与盒轨同步高亮；再点一次取消。
func _on_card_counter_input(event: InputEvent, data: Dictionary) -> void:
	if not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed \
			or (event as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	activate_card_counter(data)


func activate_card_counter(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	if is_link_id(id):
		var link := link_of_id(id)
		if link == "":
			return
		requested.emit({"kind": "link", "link": "" if _current_link() == link else link})
		return
	if id != "":
		requested.emit({"kind": "select-unit", "unitId": id})


func _rebuild_overlay() -> void:
	if _overlay == null:
		return
	_overlay.visible = _active_card != ""
	if not _overlay.visible:
		_overlay_open = false
		return
	_overlay_open = true
	var card: Dictionary = _card_lookup.get(_active_card, {})
	var asset := str(card.get("asset", ""))
	var texture := _texture(asset)
	_overlay_tex.texture = texture
	var size_px := texture.get_size() if texture != null else Vector2(
		float(card.get("width", 960)), float(card.get("height", 640)))
	_overlay_tex_size = size_px
	_overlay_tex.position = Vector2.ZERO
	_overlay_tex.size = Vector2(1, 1)
	for child in _overlay_content.get_children():
		if child != _overlay_tex:
			child.queue_free()
	_overlay_counters.clear()
	var aux: Variant = view.get("frame", {}).get("auxiliaryCards")
	var entry: Variant = null
	if aux is Dictionary:
		entry = (aux as Dictionary).get(_active_card)
	if entry is Dictionary:
		var aux_entry: Dictionary = entry
		for raw: Variant in aux_entry.get("counters", []):
			if not raw is Dictionary:
				continue
			_overlay_counters.append({"kind": "counter", "data": raw})
		for raw: Variant in aux_entry.get("captions", []):
			if not raw is Dictionary:
				continue
			_overlay_counters.append({"kind": "caption", "data": raw})
	_layout_overlay()


func _layout_overlay() -> void:
	if _overlay == null or not _overlay.visible:
		return
	_overlay.position = Vector2.ZERO
	_overlay.size = size
	var usable := Rect2(8, TOP + 4, maxf(size.x - 16, 80), maxf(size.y - TOP - 4 - FOOT - 2, 60))
	var tex_size := _overlay_tex_size
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		tex_size = Vector2(960, 640)
	var scale := minf(usable.size.x / tex_size.x, usable.size.y / tex_size.y) * 0.98
	var card_size := tex_size * scale
	var card_pos := Vector2(usable.position.x + (usable.size.x - card_size.x) * 0.5,
		usable.position.y + (usable.size.y - card_size.y) * 0.5)
	_overlay_content.position = card_pos
	_overlay_content.size = card_size
	_overlay_tex.position = Vector2.ZERO
	_overlay_tex.size = card_size
	for raw: Variant in _overlay_counters:
		var entry: Dictionary = raw
		if str(entry.get("kind", "")) == "counter":
			var data: Dictionary = entry.data
			if not data.has("_node") or not is_instance_valid(data.get("_node")):
				var tex := TextureRect.new()
				tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tex.mouse_filter = Control.MOUSE_FILTER_STOP
				tex.texture = _texture(str(data.get("asset", "")))
				tex.tooltip_text = str(data.get("label", ""))
				tex.gui_input.connect(_on_card_counter_input.bind(data))
				_overlay_content.add_child(tex)
				data["_node"] = tex
			var node: TextureRect = data.get("_node")
			var csize := float(data.get("size", 44.0)) * scale
			node.position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0))) * scale
			node.size = Vector2(csize, csize)
			var counter_link := str(data.get("link", ""))
			if counter_link == "":
				counter_link = link_of_id(str(data.get("id", "")))
			var active: bool = str(data.get("id", "")) != "" \
				and counter_link == _current_link() and _current_link() != ""
			if active and (not data.has("_frame") or not is_instance_valid(data.get("_frame"))):
				var border := Panel.new()
				border.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var style := StyleBoxFlat.new()
				style.bg_color = Color(0, 0, 0, 0)
				style.border_color = GOLD
				style.set_border_width_all(2)
				border.add_theme_stylebox_override("panel", style)
				_overlay_content.add_child(border)
				data["_frame"] = border
			if data.has("_frame") and is_instance_valid(data.get("_frame")):
				var border: Panel = data.get("_frame")
				border.visible = active
				if active:
					border.position = node.position - Vector2(2, 2)
					border.size = node.size + Vector2(4, 4)
			var badges: Array = data.get("badges", []) if data.get("badges") is Array else []
			if not badges.is_empty() and not data.has("_badge"):
				var badge: Dictionary = badges[0]
				var tag := _label(str(badge.get("text", "")), 9, TITLE)
				tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_overlay_content.add_child(tag)
				data["_badge"] = tag
			if data.has("_badge") and is_instance_valid(data.get("_badge")):
				var tag: Label = data.get("_badge")
				tag.position = node.position + Vector2(0, -1)
				tag.size = Vector2(csize, 12)
		elif str(entry.get("kind", "")) == "caption":
			var caption: Dictionary = entry.data
			if not caption.has("_node") or not is_instance_valid(caption.get("_node")):
				var text := _label(str(caption.get("text", "")), 10, TITLE)
				text.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_overlay_content.add_child(text)
				caption["_node"] = text
			var label_node: Label = caption.get("_node")
			label_node.position = Vector2(float(caption.get("x", 0.0)), float(caption.get("y", 0.0))) * scale


func _rebuild_float() -> void:
	_clear(_float_panel)
	_float_panel.visible = false
	if _float_mode == "":
		return
	var title_text := ""
	var subtitle := ""
	var rule_text := ""
	var items: Array = []
	var refit_base := {}
	match _float_mode:
		"setup-air":
			title_text = "空军盒 · %s" % str(SIDE_NAMES.get(_float_side, _float_side))
			var assets: Variant = view.get("rosterAssets", {})
			for raw: Variant in waiting_air_entries(_float_side):
				var entry: Dictionary = raw
				var id := str(entry.get("id", ""))
				var asset := str((assets as Dictionary).get(id, "")) if assets is Dictionary else ""
				items.append({"id": id, "asset": asset, "name": str(entry.get("label", id)), "badge": ""})
			subtitle = "待部署 %d 架" % items.size()
		"offmap-view":
			title_text = "地图外空军盒 · %s" % str(SIDE_NAMES.get(_float_side, _float_side))
			for raw: Variant in _float_inventory.get("counters", []):
				if not raw is Dictionary:
					continue
				var counter: Dictionary = raw
				var badges: Array = counter.get("badges", []) if counter.get("badges") is Array else []
				var badge_text := ""
				if not badges.is_empty() and badges[0] is Dictionary:
					badge_text = str((badges[0] as Dictionary).get("text", ""))
				items.append({"id": str(counter.get("id", "")), "asset": str(counter.get("asset", "")),
					"name": str(counter.get("label", "")), "badge": badge_text})
			subtitle = "在册 %d 架" % items.size()
		"offmap-refit":
			rule_text = "15.1"
			refit_base = _refit_base_entry()
			if refit_base.is_empty():
				_float_mode = ""
				return
			var side_text := str(refit_base.get("side", ""))
			title_text = "地图外空军盒" + (" · %s" % SIDE_NAMES[side_text] if SIDE_NAMES.has(side_text) else "")
			for raw: Variant in refit_base.get("aircraft", []):
				if not raw is Dictionary:
					continue
				var craft: Dictionary = raw
				items.append({"id": str(craft.get("id", "")), "asset": str(craft.get("asset", "")),
					"name": str(craft.get("name", "")), "badge": ""})
			if bool(refit_base.get("blocked", false)):
				subtitle = "未抵消敌方 ZOC（15.1C）"
			else:
				subtitle = "费用 %dT · 已选 %d/1 · 已整备 %d 架" % [int(refit_base.get("cost", 0)),
					1 if _refit_piece != "" else 0, int(refit_base.get("refitted", 0))]
		_:
			return
	_float_panel.visible = true
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	_float_panel.add_child(box)
	box.add_child(_build_dock_header({"title": title_text, "subtitle": subtitle,
		"rule": rule_text}, true, "float"))
	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(body_margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body_margin.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	scroll.add_child(flow)
	var panel_width := clampf(size.x - 24.0, 240.0, DOCK_W)
	var columns := maxi(1, int((panel_width - 22.0 + 6.0) / 70.0))
	var rows := maxi(1, int(ceil(float(maxi(items.size(), 1)) / float(columns))))
	var natural_h := maxf(rows * 70.0 - 6.0, 24.0)
	var max_scroll_h := maxf(size.y - TOP - FOOT - 140.0, 70.0)
	scroll.custom_minimum_size = Vector2(0, minf(natural_h, max_scroll_h))
	if items.is_empty():
		flow.add_child(_label("无", 11, MUTED))
	for raw: Variant in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var selected := _float_mode == "offmap-refit" and _refit_piece == id
		var button := _icon_button(str(item.get("asset", "")), Vector2(64, 64), selected, true)
		button.tooltip_text = str(item.get("name", id))
		button.custom_minimum_size = Vector2(64, 64)
		match _float_mode:
			"setup-air":
				button.pressed.connect(_on_float_unit.bind(id))
			"offmap-refit":
				button.pressed.connect(_on_refit_aircraft.bind(id))
			_:
				button.pressed.connect(func() -> void: pass)
		cell.add_child(button)
		var badge_text := str(item.get("badge", ""))
		if badge_text != "":
			var badge := _label(badge_text, 9, GOLD)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(badge)
		flow.add_child(cell)
	if _float_mode == "offmap-refit":
		var footer := HBoxContainer.new()
		footer.add_theme_constant_override("separation", 6)
		body.add_child(footer)
		var confirm := _make_button("确认整备", 32, 12)
		confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var can_confirm := _refit_piece != "" and int(refit_base.get("remaining", 0)) > 0 \
			and not bool(refit_base.get("blocked", false))
		confirm.disabled = not can_confirm
		confirm.pressed.connect(_confirm_refit)
		footer.add_child(confirm)
		var cancel := _make_button("取消", 32, 12)
		cancel.pressed.connect(_close_float_pressed)
		footer.add_child(cancel)


func _layout_float() -> void:
	if _float_panel == null or not _float_panel.visible:
		return
	if _float_pos_mode != _float_mode:
		_float_pos_mode = _float_mode
		_float_custom_pos = Vector2(-1, -1)
	var width := clampf(size.x - 24.0, 240.0, DOCK_W)
	_float_panel.size = Vector2(width, 0)
	_float_panel.reset_size()
	var min_size := _float_panel.get_combined_minimum_size()
	var height := clampf(min_size.y, 110.0, maxf(size.y - TOP - FOOT - 24.0, 110.0))
	_float_panel.size = Vector2(width, height)
	var pos := _float_custom_pos
	if pos.x < 0.0:
		pos = Vector2(maxf((size.x - width) * 0.5, 8.0), TOP + 10.0)
	pos.x = clampf(pos.x, 4.0, maxf(size.x - width - 4.0, 4.0))
	pos.y = clampf(pos.y, TOP + 2.0, maxf(size.y - FOOT - height - 4.0, TOP + 2.0))
	_float_custom_pos = pos
	_float_panel.position = pos


func _close_float_pressed() -> void:
	if _float_mode == "offmap-refit":
		_refit_base = ""
		_refit_piece = ""
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_float_pos_mode = ""
	_float_custom_pos = Vector2(-1, -1)
	_rebuild_all()


func _on_float_unit(unit_id: String) -> void:
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_rebuild_all()
	requested.emit({"kind": "select-unit", "unitId": unit_id})


func _rebuild_settings() -> void:
	_clear(_settings)
	_settings.visible = _settings_open
	if not _settings_open:
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	_settings.add_child(box)
	box.add_child(_build_dock_header({"title": "设置", "subtitle": "", "rule": ""}, true, "settings"))
	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(body_margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body_margin.add_child(body)
	var resume := _make_button("继续", 30, 12)
	resume.pressed.connect(func() -> void:
		_settings_open = false
		_rebuild_settings()
		_layout())
	body.add_child(resume)
	var fit := _make_button("重置视角", 30, 12)
	fit.pressed.connect(func() -> void:
		_settings_open = false
		_rebuild_settings()
		_layout()
		fit_requested.emit())
	body.add_child(fit)
	var back := _make_button("返回主界面", 30, 12)
	back.pressed.connect(func() -> void:
		_settings_open = false
		_rebuild_settings()
		return_requested.emit())
	body.add_child(back)
	_settings.size = Vector2(180, 0)
	_settings.position = Vector2(maxf(size.x - 188, 4), TOP + 4)
	_settings.reset_size()
	_settings.size = Vector2(180, maxf(_settings.get_combined_minimum_size().y, 120))


func _layout() -> void:
	if _top == null:
		return
	_layout_top()
	_layout_footer()
	if _hex_box != null and _hex_box.visible:
		_hex_box.position = Vector2(8, TOP + 6)
		_hex_box.size = Vector2(108, 62)
	if _setup_summary != null and _setup_summary.visible:
		_setup_summary.position = Vector2(8, TOP + 8)
		var summary_width := 240.0
		_setup_summary.size = Vector2(summary_width, 0)
		var summary_height := _setup_summary.get_combined_minimum_size().y
		_setup_summary.size = Vector2(summary_width, maxf(summary_height, 60.0))
	if _sheet != null and _sheet.visible:
		if _sheet_pos_kind != _sheet_kind:
			_sheet_pos_kind = _sheet_kind
			_sheet_custom_pos = Vector2(-1, -1)
		if _sheet_dock:
			var width := clampf(size.x - 16.0, 260.0, DOCK_W)
			var max_h := maxf((size.y - TOP - FOOT) * DOCK_MAX_H, 160.0)
			_sheet.size = Vector2(width, 0)
			var min_h := _sheet.get_combined_minimum_size().y
			var height := clampf(min_h, 120.0, max_h)
			_sheet.size = Vector2(width, height)
			var pos := _sheet_custom_pos
			if pos.x < 0.0:
				var default_x := 8.0 if _sheet_kind == "combat" else size.x - width - 8.0
				pos = Vector2(default_x, TOP + 8.0)
			pos.x = clampf(pos.x, 4.0, maxf(size.x - width - 4.0, 4.0))
			pos.y = clampf(pos.y, TOP + 4.0, maxf(size.y - FOOT - height - 4.0, TOP + 4.0))
			_sheet_custom_pos = pos
			_sheet.position = pos
		else:
			_sheet.position = Vector2(size.x - SHEET_W, TOP)
			_sheet.size = Vector2(SHEET_W, maxf(size.y - TOP - FOOT, 80))
	_layout_stack_bar(_stack_card_size())
	_layout_chips()
	_layout_popup()
	_layout_overlay()
	_layout_float()
	if _settings != null and _settings.visible:
		_settings.position = Vector2(maxf(size.x - 188, 4), TOP + 4)
	if _reject_label != null:
		_reject_label.position = Vector2(8, size.y - FOOT - TRAY_H - 24)
		_reject_label.size = Vector2(maxf(size.x - 16, 60), 20)


func _stack_card_size() -> float:
	if _stack_bar == null or _stack_bar.get_child_count() == 0:
		return CARD
	var child := _stack_bar.get_child(0)
	if child is Control:
		return (child as Control).size.x
	return CARD


func _on_card_pressed(card_id: String) -> void:
	if _active_card == card_id:
		_active_card = ""
	else:
		_active_card = card_id
	_rebuild_all()


func _close_card() -> void:
	_active_card = ""
	_rebuild_all()


func _on_chip_pressed(key: String) -> void:
	# 方面军边界拉线：按钮发 apply，会话进入拉线态后两次点格由盘面处理。
	if key.begins_with("front-boundary:begin:"):
		close_menu()
		requested.emit({"kind": "apply", "key": key,
			"revision": int(view.get("revision", 0))})
		return
	_refit_base = key
	_refit_piece = ""
	var base := _refit_base_entry()
	if not base.is_empty() and str(base.get("kind", "")) == "off-map-air":
		_float_mode = "offmap-refit"
		_float_side = key
		_float_inventory = {}
	else:
		_float_mode = ""
		_float_side = ""
	_rebuild_all()


func _close_sheet() -> void:
	if _sheet_kind == "refit":
		_refit_suppressed_hex = str(view.get("hex", "")) if view.get("hex") != null else ""
		_refit_base = ""
		_refit_piece = ""
	_rebuild_all()


func _on_refit_aircraft(piece_id: String) -> void:
	_refit_piece = piece_id
	_rebuild_all()


func _confirm_refit() -> void:
	if _refit_base == "" or _refit_piece == "":
		return
	requested.emit({"kind": "command", "action": {"type": "refit-campaign-aircraft",
		"base": _refit_base, "pieceId": _refit_piece}})
	_refit_piece = ""


func _on_unit_pressed(unit_id: String) -> void:
	requested.emit({"kind": "select-unit", "unitId": unit_id})


func _on_stack_card_gui_input(event: InputEvent, unit_id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		unit_context_requested.emit(unit_id)
		accept_event()


func close_card() -> void:
	if _active_card != "":
		_close_card()


func _undo_pressed() -> void:
	if not bool(view.get("canUndo", false)):
		return
	close_menu()
	requested.emit({"kind": "undo"})


func _settings_pressed() -> void:
	_settings_open = not _settings_open
	_rebuild_settings()
	_layout()


func _advance_pressed() -> void:
	var row := _advance_row()
	if row.is_empty():
		return
	_send_row(row)


func _advance_row() -> Dictionary:
	if not _setup_info().is_empty():
		return {}
	var rows: Array = view.get("actions", []) if view.get("actions") is Array else []
	var direct: Array = []
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		for action_type: String in _row_action_types(row):
			if action_type.begins_with("complete-") or action_type in ["setup-confirm", "confirm-setup", "finish-scheduled-arrivals"]:
				direct.append(row)
				break
	if direct.size() == 1:
		return direct[0]
	if direct.size() > 1:
		return {}
	if rows.size() == 1 and rows[0] is Dictionary:
		var row: Dictionary = rows[0]
		for action_type: String in _row_action_types(row):
			if action_type in SINGLE_ADVANCE_TYPES:
				return row
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var label := str(row.get("label", ""))
		if (label.begins_with("结束") or label.begins_with("完成")) \
				and _row_action_types(row).size() == 1:
			return row
	return {}


func _row_action_types(row: Dictionary) -> Array:
	var types: Array = []
	if row.get("actions") is Array:
		for raw: Variant in row.actions:
			if raw is Dictionary:
				types.append(str((raw as Dictionary).get("type", "")))
	if row.get("actionTypes") is Array:
		for raw: Variant in row.actionTypes:
			types.append(str(raw))
	return types


func _send_row(row: Dictionary) -> void:
	var key := str(row.get("key", ""))
	close_menu()
	if key != "":
		requested.emit({"kind": "apply", "key": key, "revision": int(view.get("revision", 0))})
		return
	var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
	if actions.is_empty():
		return
	requested.emit({"kind": "command", "action": actions[0]})


func _terrain_text(raw: String) -> String:
	if raw == "":
		return ""
	var parts: Array = []
	for item: String in raw.split("/"):
		parts.append(str(TERRAIN_NAMES.get(item, item)))
	return "/".join(PackedStringArray(parts))


func _texture(asset: String) -> Texture2D:
	if asset.is_empty():
		return null
	if _textures.has(asset):
		return _textures[asset]
	var dirs := _image_dirs
	if dirs.is_empty():
		dirs = AssetPaths.directories(model)
		_image_dirs = dirs
	var texture := AssetPaths.load_texture(asset, dirs, _textures)
	return texture


func undo_last() -> void:
	_undo_pressed()


func _icon_button(asset: String, icon_size: Vector2, selected: bool, interactive: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size = icon_size
	button.focus_mode = Control.FOCUS_NONE
	button.clip_contents = true
	button.text = ""
	var bg := RAISED if selected else PANEL
	var border := GOLD if selected else HAIR
	button.add_theme_stylebox_override("normal", _style(bg, border, 2 if selected else 1, 2))
	button.add_theme_stylebox_override("hover", _style(Color("#20251f"), GOLD if selected else EDGE,
		2 if selected else 1, 2))
	button.add_theme_stylebox_override("pressed", _style(SELECTED, GOLD, 2, 2))
	button.add_theme_stylebox_override("disabled", _style(Color(PANEL, 0.6), HAIR, 1, 2))
	var texture := _texture(asset)
	if texture != null:
		button.icon = texture
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", int(maxf(icon_size.x - 4, 8)))
	else:
		button.text = "?"
		button.add_theme_color_override("font_color", MUTED)
	button.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	return button


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_button(text: String, height: float, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", TITLE)
	button.add_theme_color_override("font_pressed_color", TITLE)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _style(RAISED, HAIR, 1, 2))
	button.add_theme_stylebox_override("hover", _style(SELECTED, EDGE, 1, 2))
	button.add_theme_stylebox_override("pressed", _style(Color("#2b3327"), EDGE, 1, 2))
	button.add_theme_stylebox_override("disabled", _style(Color(RAISED, 0.5), Color(HAIR, 0.5), 1, 2))
	return button


func _style(bg: Color, border: Color, border_width: int, radius: int,
		margin_x: float = -1.0, margin_y: float = -1.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_right = border_width
	style.border_width_top = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	if margin_x >= 0.0:
		style.content_margin_left = margin_x
		style.content_margin_right = margin_x
	if margin_y >= 0.0:
		style.content_margin_top = margin_y
		style.content_margin_bottom = margin_y
	return style


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()