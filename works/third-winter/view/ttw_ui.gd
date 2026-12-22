extends "res://scripts/view/series_ui/series_shell.gd"

## 第三冬作品层对局宿主：复用通规集 SeriesShell 骨架，只承载作品专有投影、辅助卡与会话窗内容。

signal command_requested(command: Dictionary)
signal fit_requested
signal zoom_in_requested
signal zoom_out_requested
signal return_requested
signal unit_context_requested(unit_id: String)

const AssetPaths := preload("res://scripts/view/asset_paths.gd")
const SeriesTheme := preload("res://scripts/view/series_ui/series_theme.gd")
const SeriesWindow := preload("res://scripts/view/series_ui/series_window.gd")
const SetupWindow := preload("res://works/third-winter/view/windows/ttw_setup_window.gd")
const SheetWindows := preload("res://works/third-winter/view/windows/ttw_sheet_windows.gd")
const SetupSummaryWindow := preload("res://works/third-winter/view/windows/ttw_setup_summary_window.gd")
const FloatWindow := preload("res://works/third-winter/view/windows/ttw_float_window.gd")
const OverlayWindow := preload("res://works/third-winter/view/windows/ttw_overlay_window.gd")
const ContextMenu := preload("res://works/third-winter/view/windows/ttw_context_menu.gd")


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

var _setup_summary: Control
var _setup_tab := ""
var _setup_side := ""
var _chip_box: Control
var _hex_visible := false
var _sheet_kind := ""
var _sheet_dock := false
var _float_panel: Control
var _float_mode := ""
var _float_side := ""
var _float_inventory: Dictionary = {}
var _left_chips: Array = []
var _chip_buttons: Array = []

var _active_card := ""
var _refit_base := ""
var _refit_piece := ""
var _refit_suppressed_hex := ""
var _menu_open := false
var _menu_waiting := false
var _menu_anchor := Vector2.ZERO
var _ttw_menu_panel: PanelContainer
var _menu_rows: Array = []
var _reject_text := ""
var _overlay: Control
var _overlay_content: Control
var _overlay_tex: TextureRect
var _overlay_counters: Array = []
var _overlay_tex_size := Vector2(960, 640)
var _overlay_open := false
var _built := false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var map_stub := Control.new()
	map_stub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build(map_stub, {
		"sides": [
			{"id": "axis", "label": "轴心", "color": SeriesTheme.AXIS},
			{"id": "soviet", "label": "苏联", "color": SeriesTheme.SOVIET},
		],
		"band": _band_entries(),
		"tileFactory": Callable(self, "_tray_tile"),
		"gearItems": [
			{"label": "继续", "action": "gear-close"},
			{"label": "重置视角", "action": "fit"},
			{"label": "返回主界面", "action": "menu"},
		],
	})
	requested.connect(_on_shell_action)
	stack_picked.connect(_on_tray_picked)
	stack_context_requested.connect(func(unit_id: String) -> void: unit_context_requested.emit(unit_id))
	workspace.resized.connect(_on_workspace_resized)
	_build_work_static()
	_layout_work()


func _build_work_static() -> void:
	_setup_summary = SeriesWindow.new()
	_setup_summary.visible = false
	workspace.add_child(_setup_summary)
	_chip_box = Control.new()
	_chip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workspace.add_child(_chip_box)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	workspace.add_child(_overlay)
	var backdrop := Button.new()
	backdrop.flat = true
	backdrop.focus_mode = Control.FOCUS_NONE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_theme_stylebox_override("normal", SeriesTheme.box(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
	backdrop.add_theme_stylebox_override("hover", SeriesTheme.box(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
	backdrop.add_theme_stylebox_override("pressed", SeriesTheme.box(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, 0))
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
	_float_panel = SeriesWindow.new()
	_float_panel.visible = false
	_float_panel.close_requested.connect(_close_float_pressed)
	workspace.add_child(_float_panel)


func _band_entries() -> Array:
	var entries: Array = [{"kind": "advance"}]
	var last_side := ""
	for raw: Variant in _card_defs:
		if not raw is Dictionary:
			continue
		var card: Dictionary = raw
		var side := str(card.get("side", "shared"))
		if side != last_side and not _card_defs.is_empty():
			if last_side != "":
				entries.append({"kind": "divider"})
			last_side = side
		var tint := SeriesTheme.AXIS if side == "axis" else (SeriesTheme.SOVIET if side == "soviet" else SeriesTheme.MUTED)
		entries.append({
			"kind": "tab", "action": "card:" + str(card.id), "title": str(card.get("l1", "")),
			"subtitle": str(card.get("l2", "")), "side": side, "color": tint,
			"selected": _active_card == str(card.id),
			"tooltip": "%s%s" % [str(card.get("l1", "")), str(card.get("l2", ""))],
		})
	entries.append({"kind": "divider"})
	entries.append({"kind": "undo"})
	entries.append({"kind": "spacer"})
	entries.append({"kind": "settings"})
	return entries


func _tray_tile(piece: Dictionary, _definition: Dictionary, selected: bool) -> Control:
	var button := _icon_button(str(piece.get("asset", "")), Vector2(SeriesTheme.TRAY_SIZE, SeriesTheme.TRAY_SIZE), selected, true)
	button.tooltip_text = str(piece.get("name", piece.get("label", "")))
	return button


func _on_shell_action(action: String) -> void:
	if action.begins_with("card:"):
		_on_card_pressed(action.substr(5))
		return
	match action:
		"advance":
			_advance_pressed()
		"fit":
			fit_requested.emit()
		"plus":
			zoom_in_requested.emit()
		"minus":
			zoom_out_requested.emit()
		"undo":
			_undo_pressed()
		"settings":
			show_gear_menu()
		"menu":
			close_menu()
			return_requested.emit()
		"close":
			_close_sheet()
		"gear-close":
			pass
		_:
			pass


func _on_tray_picked(unit_id: String) -> void:
	for raw: Variant in view.get("roster", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == unit_id:
			command_requested.emit({"kind": "select-unit", "unitId": unit_id})
			return


func _on_workspace_resized() -> void:
	if not _built:
		return
	_layout_work()
	OverlayWindow.rebuild(self)
	if _float_panel != null and _float_panel.visible:
		FloatWindow.layout(self)
	if visible and _sheet_kind != "":
		position_drawer(_sheet_mode())


func _sheet_mode() -> String:
	if not _sheet_dock:
		return "sheet"
	return "dock" if _sheet_kind == "combat" else "dock-right"


func set_model(next_model: Dictionary) -> void:
	_ensure_built()
	model = next_model
	_image_dir = str(model.get("imageDirectory", ""))
	_image_dirs = AssetPaths.directories(model)
	_textures.clear()
	_build_card_defs()
	_rebuild_all()


func set_view(next_view: Dictionary) -> void:
	_ensure_built()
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
	_rebuild_footer()
	var text := message
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if _reject_text == text:
			_reject_text = ""
			_rebuild_footer())


func open_menu_at(screen_position: Vector2) -> void:
	_menu_open = true
	_menu_waiting = true
	_menu_anchor = screen_position
	ContextMenu.rebuild(self)


func close_menu() -> void:
	super.close_menu()
	_menu_open = false
	_menu_waiting = false
	if _ttw_menu_panel != null and is_instance_valid(_ttw_menu_panel):
		_ttw_menu_panel.queue_free()
	_ttw_menu_panel = null
	_menu_rows.clear()


func menu_open() -> bool:
	return super.menu_open() or (_ttw_menu_panel != null and is_instance_valid(_ttw_menu_panel) and _ttw_menu_panel.visible)


func is_float_open() -> bool:
	return _float_mode != ""


func close_float() -> void:
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_rebuild_all()


func open_setup_air_box(side: String = "") -> void:
	var actor := side if side != "" else str(view.get("actor", ""))
	if actor == "":
		return
	_float_mode = "setup-air"
	_float_side = actor
	_float_inventory = {}
	_active_card = ""
	close_menu()
	_rebuild_all()


func open_offmap_box(side: String, inventory: Dictionary) -> void:
	_float_mode = "offmap-view"
	_float_side = side
	_float_inventory = inventory
	_active_card = ""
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
	if _float_panel != null and _float_panel.visible and _float_panel.get_global_rect().has_point(screen_point):
		return true
	if _setup_summary != null and _setup_summary.visible and _setup_summary.get_global_rect().has_point(screen_point):
		return true
	if _ttw_menu_panel != null and is_instance_valid(_ttw_menu_panel) and _ttw_menu_panel.visible \
			and _ttw_menu_panel.get_global_rect().has_point(screen_point):
		return true
	if drawer != null and drawer.visible and drawer.get_global_rect().has_point(screen_point):
		return true
	if _band_bar != null and _band_bar.get_global_rect().has_point(screen_point):
		return true
	if advance != null and advance.is_visible_in_tree() and advance.get_global_rect().has_point(screen_point):
		return true
	if _chip_box != null and _chip_blocks(screen_point):
		return true
	if screen_point.y >= size.y - SeriesTheme.FOOT_HEIGHT:
		return true
	if _tray != null and _tray.visible and _tray.get_global_rect().has_point(screen_point):
		return true
	if _hex != null and _hex.visible and _hex.get_global_rect().has_point(screen_point):
		return true
	if _menu_layer != null and _menu_layer.visible and _menu_layer.get_global_rect().has_point(screen_point):
		return true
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
	if not _built:
		return
	rebuild_band(_band_entries())
	_rebuild_footer()
	_rebuild_hex_box()
	SetupSummaryWindow.rebuild(self)
	_rebuild_tray()
	_rebuild_chips()
	_rebuild_sheet()
	ContextMenu.rebuild(self)
	OverlayWindow.rebuild(self)
	FloatWindow.rebuild(self)
	_layout_work()


func _rebuild_footer() -> void:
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
	var left := " ".join(PackedStringArray(left_parts))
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
	var vp := int(status.get("vp", 0))
	var victory: Variant = view.get("victory")
	var ended := bool(view.get("ended", false)) or (victory is Dictionary and not (victory as Dictionary).is_empty())
	if ended and victory is Dictionary and (victory as Dictionary).has("vp"):
		vp = int((victory as Dictionary).get("vp", vp))
	var show_vp := true
	if ended and victory is Dictionary and not (victory as Dictionary).has("vp") \
			and not (victory as Dictionary).has("outcome"):
		show_vp = false
	var score := "VP 苏联 %+d" % vp if show_vp else ""
	var row := _advance_row()
	var hint := "下一环节" if not row.is_empty() else ""
	update_footer(left, center, _reject_text, score, hint, row.is_empty())
	if advance != null:
		if _undo_row() != null:
			_undo_row().disabled = not bool(view.get("canUndo", false))
		advance.tooltip_text = hint if hint != "" else center


func _undo_row() -> Button:
	return _inspector_buttons.get("undo", null) as Button


func _hex_box_height() -> float:
	return 66.0 if _hex_visible else 0.0


func _rebuild_hex_box() -> void:
	_hex_visible = false
	if not _setup_info().is_empty():
		update_hex("", "", 0, 0)
		return
	var frame: Dictionary = view.get("frame", {})
	var info: Variant = frame.get("selectedHexInfo")
	if not info is Dictionary or (info as Dictionary).is_empty():
		update_hex("", "", 0, 0)
		return
	var hex_info: Dictionary = info
	var terrain := _terrain_text(str(hex_info.get("terrain", "")))
	var title_text := str(hex_info.get("hex", ""))
	if terrain != "":
		title_text += " " + terrain
	var control := str(hex_info.get("control", ""))
	var stack := int(hex_info.get("stack", 0))
	var fort := int(hex_info.get("fort", 0))
	if bool(hex_info.get("fortress", false)) and fort <= 0:
		fort = 1
	update_hex(title_text, str(SIDE_NAMES.get(control, control)) if control != "" else "—", stack, fort)
	_hex_visible = true


func _rebuild_tray() -> void:
	var selected_hex := ""
	if view.get("hex") != null:
		selected_hex = str(view.get("hex", ""))
	if selected_hex == "":
		var info: Variant = view.get("frame", {}).get("selectedHexInfo")
		if info is Dictionary:
			selected_hex = str((info as Dictionary).get("hex", ""))
	if selected_hex == "":
		update_tray([], {}, "", false)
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
	var units: Array = []
	for raw: Variant in counters.slice(0, 12):
		if not raw is Dictionary:
			continue
		var counter: Dictionary = raw
		var id := str(counter.get("id", ""))
		units.append({
			"id": id, "name": str(counter.get("label", counter.get("name", id))),
			"asset": str(counter.get("asset", "")), "definitionId": "",
		})
	var chosen := ""
	for raw: Variant in view.get("roster", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id_of_choice():
			chosen = id_of_choice()
	if chosen == "" and view.get("unitId") != null:
		chosen = str(view.get("unitId"))
	update_tray(units, {}, chosen, _full_sheet_open())


func id_of_choice() -> String:
	for raw: Variant in view.get("unitIds", []):
		return str(raw)
	return ""


func _full_sheet_open() -> bool:
	return drawer != null and drawer.visible and not _sheet_dock and _sheet_kind != ""


func _tray_width() -> float:
	return maxf(workspace.size.x - (float(SeriesTheme.SHEET_WIDTH) if _full_sheet_open() else 0.0), 160.0)


func _rebuild_chips() -> void:
	for child in _chip_box.get_children():
		_chip_box.remove_child(child)
		child.queue_free()
	_chip_buttons.clear()
	_left_chips.clear()
	var waiting := waiting_air_entries()
	if not waiting.is_empty():
		var air_chip := _make_button("空军盒 · %d" % waiting.size(), 28, 11)
		air_chip.focus_mode = Control.FOCUS_NONE
		air_chip.pressed.connect(func() -> void: open_setup_air_box())
		if _float_mode == "setup-air":
			air_chip.add_theme_stylebox_override("normal", _style(SeriesTheme.SELECTED, Color(1, 1, 1, 0.95), 2, 2))
			air_chip.add_theme_color_override("font_color", SeriesTheme.TITLE)
		_chip_box.add_child(air_chip)
		_left_chips.append(air_chip)
	# 苏军增援阶段拉方面军边界，入口放左侧按钮带；草稿态时按钮文字切为提示。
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
			boundary_chip.add_theme_stylebox_override("normal", _style(SeriesTheme.SELECTED, Color(1, 1, 1, 0.95), 2, 2))
			boundary_chip.add_theme_color_override("font_color", SeriesTheme.TITLE)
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
				button.add_theme_stylebox_override("normal", _style(SeriesTheme.SELECTED, Color(1, 1, 1, 0.95), 2, 2))
				button.add_theme_color_override("font_color", SeriesTheme.TITLE)
			_chip_box.add_child(button)
			_chip_buttons.append(button)
	_layout_chips()


func _layout_chips() -> void:
	if _chip_box == null:
		return
	var width := maxf(workspace.size.x, 320.0)
	var sheet_open := _full_sheet_open()
	var right: float = width - (float(SeriesTheme.SHEET_WIDTH) if sheet_open else 0.0) - 8.0
	var cursor := 8.0
	for raw: Variant in _chip_buttons:
		var button: Button = raw
		button.size = Vector2(124, 28)
		button.position = Vector2(right - 124.0, cursor)
		cursor += 32.0
	var left_y := 8.0
	if _hex_visible:
		left_y += _hex_box_height() + 4.0
	for raw: Variant in _left_chips:
		var left_button: Button = raw
		var left_width := float(left_button.get_meta("chip_width", 124.0))
		left_button.size = Vector2(left_width, 28)
		left_button.position = Vector2(8.0, left_y)
	_chip_box.position = Vector2.ZERO
	_chip_box.size = Vector2(width, maxf(workspace.size.y, 1.0))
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


func _rebuild_sheet() -> void:
	_sheet_kind = ""
	_sheet_dock = false
	if not _built or drawer == null:
		return
	var sheet_data := _determine_sheet()
	var kind := str(sheet_data.get("kind", ""))
	if kind == "":
		reset_drawer(false, "sheet")
		return
	_sheet_kind = kind
	_sheet_dock = kind in ["combat", "initiative", "result", "refit"]
	var mode := "sheet"
	if _sheet_dock:
		mode = "dock" if kind == "combat" else "dock-right"
	reset_drawer(true, mode)
	title.text = str(sheet_data.get("title", ""))
	tag.text = str(sheet_data.get("rule", ""))
	close_button.visible = bool(sheet_data.get("closable", false))
	if kind == "setup":
		SetupWindow.fill(self, sheet_data)
	else:
		SheetWindows.fill(self, kind, content, actions, sheet_data)
	finish_drawer()


func _setup_tag(text: String) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0), SeriesTheme.EDGE, 1, 0, 4, 1))
	var tag_label := _label(text, 9, SeriesTheme.ACCENT)
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(tag_label)
	return tag


func _setup_divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.color = SeriesTheme.HAIR
	divider.custom_minimum_size = Vector2(0, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func _setup_primary_button(text: String, height: float) -> Button:
	var button := _make_button(text, height, 10)
	button.add_theme_color_override("font_color", SeriesTheme.BACK)
	button.add_theme_color_override("font_hover_color", SeriesTheme.BACK)
	button.add_theme_color_override("font_pressed_color", SeriesTheme.BACK)
	button.add_theme_color_override("font_disabled_color", SeriesTheme.MUTED)
	button.add_theme_stylebox_override("normal", _style(SeriesTheme.ACCENT, SeriesTheme.TITLE, 1, 2))
	button.add_theme_stylebox_override("hover", _style(SeriesTheme.TEXT, SeriesTheme.TITLE, 1, 2))
	button.add_theme_stylebox_override("pressed", _style(SeriesTheme.DIM, SeriesTheme.EDGE, 1, 2))
	button.add_theme_stylebox_override("disabled", _style(SeriesTheme.BAR, SeriesTheme.HAIR, 1, 2))
	return button


func _setup_tab_pressed(key: String) -> void:
	_setup_tab = key
	_rebuild_all()


func _setup_choice_pick_pressed(choice_id: String) -> void:
	var current := str(_setup_info().get("choiceSelected", ""))
	command_requested.emit({"kind": "setup-choice-pick", "choiceId": "" if current == choice_id else choice_id})


func _setup_air_pick_pressed(piece_id: String) -> void:
	var air_now: Dictionary = _setup_info().get("air", {})
	var current := str(air_now.get("selected", ""))
	command_requested.emit({"kind": "setup-air-pick", "pieceId": "" if current == piece_id else piece_id})


func _setup_air_return_pressed(side: String, piece_id: String) -> void:
	command_requested.emit({"kind": "command", "action": {
		"type": "return-campaign-aircraft", "side": side, "pieceId": piece_id}})


func _setup_air_box_pressed(piece_id: String, base_name: String) -> void:
	command_requested.emit({"kind": "setup-air-place", "pieceId": piece_id,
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
		for raw: Variant in SetupWindow.air_all_chips(setup_now):
			if raw is Dictionary and not bool((raw as Dictionary).get("placed", false)):
				var base := fallback_base
				if not usable_hex.is_empty():
					base = {"kind": "hex", "hex": str(usable_hex[index % usable_hex.size()])}
					index += 1
				actions.append({"type": "place-campaign-aircraft", "side": side,
					"pieceId": str((raw as Dictionary).get("id", "")), "base": base})
	if actions.is_empty():
		return
	command_requested.emit({"kind": "command", "actions": actions})


func _complete_setup_pressed(side: String) -> void:
	if side == "":
		return
	var setup_now := _setup_info()
	var complete_value: Variant = setup_now.get("completeAction", {})
	if complete_value is Dictionary and not (complete_value as Dictionary).is_empty():
		command_requested.emit({"kind": "command", "action": complete_value})
		return
	command_requested.emit({"kind": "command", "action": {
		"type": "complete-campaign-setup", "side": side}})


func _setup_primary_action_pressed() -> void:
	var setup_now := _setup_info()
	var action_value: Variant = setup_now.get("primaryAction", {})
	if action_value is Dictionary and not (action_value as Dictionary).is_empty():
		command_requested.emit({"kind": "command", "action": action_value})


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


func _number_text(value: float) -> String:
	return str(int(roundf(value))) if absf(value - roundf(value)) < 0.001 else str(snappedf(value, 0.1))


func _on_popup_picked(action: String, _item: Dictionary) -> void:
	var index := int(action)
	if index < 0 or index >= _menu_rows.size():
		close_menu()
		return
	_send_row(_menu_rows[index])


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
		command_requested.emit({"kind": "link", "link": "" if _current_link() == link else link})
		return
	if id != "":
		command_requested.emit({"kind": "select-unit", "unitId": id})


func _close_float_pressed() -> void:
	if _float_mode == "offmap-refit":
		_refit_base = ""
		_refit_piece = ""
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_rebuild_all()


func _on_float_unit(unit_id: String) -> void:
	_float_mode = ""
	_float_side = ""
	_float_inventory = {}
	_rebuild_all()
	command_requested.emit({"kind": "select-unit", "unitId": unit_id})


func _layout_work() -> void:
	if not _built:
		return
	if _setup_summary != null and _setup_summary.visible:
		_setup_summary.position = Vector2(8, 8)
		var summary_width := 240.0
		_setup_summary.size = Vector2(summary_width, 0)
		var summary_height := _setup_summary.get_combined_minimum_size().y
		_setup_summary.size = Vector2(summary_width, maxf(summary_height, 70.0))
	_layout_chips()
	OverlayWindow.layout(self)
	FloatWindow.layout(self)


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
		command_requested.emit({"kind": "apply", "key": key,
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
	command_requested.emit({"kind": "command", "action": {"type": "refit-campaign-aircraft",
		"base": _refit_base, "pieceId": _refit_piece}})
	_refit_piece = ""


func _on_unit_pressed(unit_id: String) -> void:
	command_requested.emit({"kind": "select-unit", "unitId": unit_id})




func close_card() -> void:
	if _active_card != "":
		_close_card()


func _undo_pressed() -> void:
	if not bool(view.get("canUndo", false)):
		return
	close_menu()
	command_requested.emit({"kind": "undo"})


func _settings_pressed() -> void:
	show_gear_menu()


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
		command_requested.emit({"kind": "apply", "key": key, "revision": int(view.get("revision", 0))})
		return
	var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
	if actions.is_empty():
		return
	command_requested.emit({"kind": "command", "action": actions[0]})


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
	var bg := SeriesTheme.RAISED if selected else SeriesTheme.PANEL
	var border := SeriesTheme.GOLD if selected else SeriesTheme.HAIR
	button.add_theme_stylebox_override("normal", _style(bg, border, 2 if selected else 1, 2))
	button.add_theme_stylebox_override("hover", _style(Color("#20251f"), SeriesTheme.GOLD if selected else SeriesTheme.EDGE,
		2 if selected else 1, 2))
	button.add_theme_stylebox_override("pressed", _style(SeriesTheme.SELECTED, SeriesTheme.GOLD, 2, 2))
	button.add_theme_stylebox_override("disabled", _style(Color(SeriesTheme.PANEL, 0.6), SeriesTheme.HAIR, 1, 2))
	var texture := _texture(asset)
	if texture != null:
		button.icon = texture
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", int(maxf(icon_size.x - 4, 8)))
	else:
		button.text = "?"
		button.add_theme_color_override("font_color", SeriesTheme.MUTED)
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
	button.add_theme_color_override("font_color", SeriesTheme.TEXT)
	button.add_theme_color_override("font_hover_color", SeriesTheme.TITLE)
	button.add_theme_color_override("font_pressed_color", SeriesTheme.TITLE)
	button.add_theme_color_override("font_disabled_color", SeriesTheme.MUTED)
	button.add_theme_stylebox_override("normal", _style(SeriesTheme.RAISED, SeriesTheme.HAIR, 1, 2))
	button.add_theme_stylebox_override("hover", _style(SeriesTheme.SELECTED, SeriesTheme.EDGE, 1, 2))
	button.add_theme_stylebox_override("pressed", _style(Color("#2b3327"), SeriesTheme.EDGE, 1, 2))
	button.add_theme_stylebox_override("disabled", _style(Color(SeriesTheme.RAISED, 0.5), Color(SeriesTheme.HAIR, 0.5), 1, 2))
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