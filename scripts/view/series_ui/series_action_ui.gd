extends RefCounted

## 通规集动作窗零件：标题、键值行、按钮阵列、棋子格、标签条与右键菜单。
## 作品层注入棋子贴图工厂与落点回调；本文件不得出现作品名、剧本号、日期或专规规则。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const CONTEXT_WIDTH := 168.0
const TILE_SIZE := 40.0

var hud: VBoxContainer
var font: Font
var tile_factory: Callable
var menu_root: Control
var anchor_provider: Callable


func _init(shell: VBoxContainer, ui_font: Font, tiles := Callable(), root: Control = null,
		anchors := Callable()) -> void:
	hud = shell
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	tile_factory = tiles
	menu_root = root
	anchor_provider = anchors


func heading(value: String, rule := "") -> void:
	hud.title.text = value
	hud.tag.text = rule
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, Style32.HEAD_SIZE).x
	hud.title.custom_minimum_size.x = minf(width + 5.0, 243.0)


func row(value: String, color: Color = Style32.TEXT) -> Label:
	var label := Style32.label(value, color, Style32.BODY_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.content.add_child(label)
	return label


func kv(caption: String, value: String) -> void:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 18
	hud.content.add_child(line)
	var key := Style32.label(caption, Style32.DIM, Style32.BODY_SIZE)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(key)
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, Style32.BODY_SIZE).x
	var right := Style32.label(value, Style32.TITLE, Style32.BODY_SIZE)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	right.custom_minimum_size.x = minf(width + 3.0, maxf(72.0, hud.drawer.size.x - 95.0))
	line.add_child(right)


func rule() -> void:
	hud.content.add_child(Style32.divider())


func grid(columns := 7) -> GridContainer:
	var cells := GridContainer.new()
	cells.columns = columns
	cells.add_theme_constant_override("h_separation", 3)
	cells.add_theme_constant_override("v_separation", 4)
	hud.content.add_child(cells)
	return cells


func action(value: String, handler: Callable, primary := false) -> Button:
	var button := Style32.button(value, handler, primary)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.actions.add_child(button)
	return button


func tile(parent: Control, piece: Dictionary, definition: Dictionary, selected := false,
		handler := Callable()) -> Control:
	var control: Control
	if tile_factory.is_valid():
		control = tile_factory.call(piece, definition, selected)
	if control == null:
		var fallback := Button.new()
		fallback.flat = not selected
		fallback.text = str(piece.get("name", "?")).left(4)
		fallback.clip_text = true
		control = fallback
	control.custom_minimum_size = Vector2.ONE * TILE_SIZE
	control.tooltip_text = str(piece.get("name", ""))
	control.accessibility_name = str(piece.get("name", ""))
	if control is BaseButton:
		var button := control as BaseButton
		if handler.is_valid():
			button.pressed.connect(handler)
		else:
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control


func chips(parent: Control, entries: Array, on_pick: Callable, chosen := "") -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	parent.add_child(flow)
	for entry: Dictionary in entries:
		var id := str(entry.get("id", ""))
		var label := str(entry.get("label", id))
		var chip := Style32.button(label, on_pick.bind(id), id == chosen)
		chip.tooltip_text = str(entry.get("tooltip", ""))
		flow.add_child(chip)
	return flow


## items: [{label, action, disabled?}]；hex 为空或落点回调不可用时贴菜单根原点。
func show_context(items: Array, hex: String) -> PanelContainer:
	var parent: Node = menu_root
	if parent == null:
		parent = hud
	var anchor := Vector2.ZERO
	if hex != "" and anchor_provider.is_valid():
		anchor = anchor_provider.call(hex)
		if menu_root != null and menu_root.is_inside_tree():
			anchor = menu_root.get_global_transform().affine_inverse() * anchor
	var panel := context_menu(items, anchor, Vector2(workspace_size()), CONTEXT_WIDTH)
	parent.add_child(panel)
	if parent is Node:
		parent.move_child(panel, parent.get_child_count() - 1)
	return panel


func workspace_size() -> Vector2:
	if menu_root != null and menu_root.size.x > 0.0:
		return menu_root.size
	if hud != null and hud.workspace != null:
		return hud.workspace.size
	return Vector2(1280, 720)


static func context_size(item_count: int, width := CONTEXT_WIDTH) -> Vector2:
	return Vector2(width + 4.0, 18.0 + float(item_count) * 29.0)


static func context_position(anchor: Vector2, item_count: int, view: Vector2, width := CONTEXT_WIDTH) -> Vector2:
	var size := context_size(item_count, width)
	return Vector2(minf(anchor.x + 12.0, view.x - size.x - 6.0),
		minf(anchor.y + 10.0, view.y - size.y - 30.0)).max(Vector2(4.0, 48.0))


static func context_menu(items: Array, anchor: Vector2, view: Vector2, width := CONTEXT_WIDTH) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_user_signal("picked", [{"name": "action", "type": TYPE_STRING}, {"name": "item", "type": TYPE_DICTIONARY}])
	panel.add_theme_stylebox_override("panel", Style32.box(Style32.GLASS, Style32.EDGE, 6, 4))
	panel.custom_minimum_size = Vector2(width, 0)
	panel.position = context_position(anchor, items.size(), view, width)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	panel.add_child(rows)
	for item: Dictionary in items:
		var action: String = str(item.get("action", ""))
		var button := Style32.button(str(item.get("label", "")), Callable(), false)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 27
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = bool(item.get("disabled", false))
		button.pressed.connect(func() -> void: panel.emit_signal("picked", action, item))
		rows.add_child(button)
	panel.set_meta("rows", rows)
	return panel


static func short_name(unit: Dictionary, limit := 10) -> String:
	var value := str(unit.get("name", unit.get("id", "单位")))
	return value if value.length() <= limit else value.left(limit - 1) + "…"


## §13.9 整编：把规划器 options(keep) 的选项行转成按钮文案与通用命令。
## 通用命令形状（其它作品会话层照此实现即可复用本窗口）：
##   同格并入 / 飞机合并 → {type:"consolidate", unitId, removeId}
##   死亡堆互换 / 并入 → {type:"consolidate", unitId, deadIndex}
static func consolidation_choice(row: Dictionary, units: Dictionary) -> Dictionary:
	var kind := str(row.get("kind", ""))
	var keep_id := str(row.get("keepId", ""))
	if kind == "multi-step" or kind == "aircraft":
		var partner: Dictionary = units.get(str(row.get("removeId", "")), {})
		var partner_name := short_name(partner) if not partner.is_empty() else str(row.get("removeId", ""))
		var label := "并入 %s → %d 步" % [partner_name, int(row.get("stepsAfter", 0))]
		var overflow := int(row.get("overflowLost", 0))
		if overflow > 0:
			label += "（溢出 %d）" % overflow
		return {"label": label, "command": {"type": "consolidate", "unitId": keep_id,
			"removeId": str(row.get("removeId", ""))}}
	var replacement_name := str(row.get("replacementName", "—"))
	var formation := str(row.get("replacementFormation", "—"))
	var label := ""
	if kind == "independent-into-formation":
		label = "并入编队 %s · %s" % [formation, replacement_name]
	else:
		label = "换 %s · %s" % [replacement_name, formation]
	return {"label": label, "command": {"type": "consolidate", "unitId": keep_id,
		"deadIndex": int(row.get("deadIndex", -1))}}


## §12.10e 部队储备恢复：把 L1 recovery_duties 行转成按钮/列表文案。
static func supply_recovery_label(row: Dictionary) -> String:
	var name := str(row.get("name", row.get("id", "")))
	var target := "恢复就绪" if str(row.get("to", "")) == "ready" else "降到不足"
	return "%s · %s · %dT" % [name, target, int(row.get("costT", 0))]


## §12 补给阶段状态：评估行（supply_actions.assess）→ 文案；tone 供作品层着色。
static func supply_status(row: Dictionary) -> Dictionary:
	var status := str(row.get("status", ""))
	var label := "断补"
	var tone := "out"
	match status:
		"inSupply":
			label = "有补给"
			tone = "in"
		"canEatOffTheMap":
			label = "可吃地图"
			tone = "eat"
	match str(row.get("level", "ready")):
		"exhausted":
			label += " · 储备耗尽"
		"low":
			label += " · 储备不足"
	var sources: Variant = row.get("sources", [])
	var source := str((sources as Array)[0]) if sources is Array and not (sources as Array).is_empty() else ""
	return {"label": label, "tone": tone,
		"command": supply_eat_command([str(row.get("unitId", ""))], source)}


## §12 补给阶段通用命令：其它作品会话层按同形命令接线即可复用补给窗口。
##   恢复结算 → {type:"supply-recover"}
##   逐单位吃地图 → {type:"supply-eat", unitIds:[...], source}
##   整堆付补 / 掷断补损耗 → {type:"supply-choose", hex, source}
static func supply_recovery_command() -> Dictionary:
	return {"type": "supply-recover"}


static func supply_eat_command(unit_ids: Array, source: String) -> Dictionary:
	return {"type": "supply-eat", "unitIds": unit_ids.duplicate(), "source": source}