extends RefCounted

## 通规集动作窗零件：标题、键值行、按钮阵列、棋子格、标签条与右键菜单。
## 作品层注入棋子贴图工厂与落点回调；本文件不得出现作品名、剧本号、日期或专规规则。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")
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


## 通用步骤条：steps 为步骤 id 序列，current 为当前 id，labels 为可选文案（缺省显示 id）。
## 作品层只传自己的步骤序列与当前步，不复制几何/配色。
func step_strip(steps: Array, current: String, labels: Array = []) -> HBoxContainer:
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 2)
	hud.content.add_child(strip)
	for index: int in steps.size():
		var step_id := str(steps[index])
		var text := str(labels[index]) if index < labels.size() else step_id
		var active := step_id == current
		var chip := Style32.label(text, Style32.TITLE if active else Style32.DIM, Style32.BODY_SIZE)
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0, 20)
		if active:
			var box := Style32.box(Style32.GLASS, Style32.EDGE, 4, 2)
			chip.add_theme_stylebox_override("normal", box)
		strip.add_child(chip)
	return strip


## 通用骰值大数：caption 可选，返回数值标签。
func dice_value(die: int, caption := "") -> Label:
	var value := str(die)
	var label := Style32.label(value, Style32.TITLE, Style32.HEAD_SIZE + 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.tooltip_text = caption
	label.accessibility_name = caption if caption != "" else value
	hud.content.add_child(label)
	return label


## 通用损失分配行（血条红格）：按存活步数画格，点击某一枚返回其序号（供作品层映射到单位/步骤）。
## lost > 0 时左侧已损失格置灰且不可点。
func loss_blocks(total_steps: int, lost_steps: int, on_pick := Callable()) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	hud.content.add_child(row)
	for index: int in maxi(0, total_steps):
		var lost := index < lost_steps
		var block := Button.new()
		block.custom_minimum_size = Vector2(12, 12)
		block.focus_mode = Control.FOCUS_NONE
		block.disabled = lost or not on_pick.is_valid()
		var color := Style32.DIM if lost else Style32.ALERT
		block.add_theme_stylebox_override("normal", Style32.box(color, color, 2, 0))
		block.add_theme_stylebox_override("hover", Style32.box(color.lightened(0.2), color, 2, 0))
		block.add_theme_stylebox_override("pressed", Style32.box(color.lightened(0.35), color, 2, 0))
		if on_pick.is_valid() and not lost:
			block.pressed.connect(on_pick.bind(index))
		row.add_child(block)
	return row


## 通用选目标提示（一行，无说明段落）。
func target_hint(text: String, color: Color = Style32.DIM) -> Label:
	var label := Style32.label(text, color, Style32.BODY_SIZE)
	label.name = "TargetHint"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.content.add_child(label)
	return label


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


## 通规 §9 战斗窗口四段步骤条 / 通规 §14–§15 空军任务三步步骤条。
## 其它作品直接 `hud.set_steps(ActionUI.combat_steps(), current)` 即可复用同一节奏。
static func combat_steps() -> Array:
	return CombatSteps.nine_labels()


static func air_steps() -> Array:
	return ["任务", "拦截/防空", "结算"]


## 通规 §14.4e / §10.0a 结果窗骰值大数：数字为唯一视觉焦点，caption 可空。
func dice_badge(parent: Control, total: int, caption := "") -> Label:
	var target: Control = parent if parent != null else hud.content
	var badge := Style32.label(str(total), Style32.TITLE, 28)
	badge.name = "DiceBadge"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.tooltip_text = caption
	badge.set_meta("caption", caption)
	badge.custom_minimum_size = Vector2(46, 34)
	target.add_child(badge)
	return badge


## 通规 §10.0a / §9.11 损失分配行：total 个损失格，前 lost 格填警示红。
## 返回的 HBox 携带 redCells / totalCells 元数据，作品只投影 lost/total 与回调。
func loss_strip(parent: Control, lost: int, total: int, on_pick := Callable()) -> HBoxContainer:
	var target: Control = parent if parent != null else hud.content
	var strip := HBoxContainer.new()
	strip.name = "LossStrip"
	strip.add_theme_constant_override("separation", 3)
	strip.set_meta("redCells", clampi(lost, 0, maxi(0, total)))
	strip.set_meta("totalCells", maxi(0, total))
	strip.custom_minimum_size.y = 12
	target.add_child(strip)
	for index in maxi(0, total):
		var cell := ColorRect.new()
		cell.name = "LossCell%d" % index
		cell.custom_minimum_size = Vector2(12, 8)
		cell.color = Style32.ALERT if index < lost else Style32.EDGE
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(cell)
	if on_pick.is_valid():
		var picker := Style32.button("配损", on_pick, false)
		picker.custom_minimum_size.y = 22
		strip.add_child(picker)
	return strip


## 通规 §9.5a / §12.10g 守方战斗补给方案（L1 defenseOptions 行 → 按钮文案与付款计划）。
## 行内 payments 为盘上补给扣款 [{dumpId,tokens}]，internalUnitIds 为动用内部库存的单位。
static func combat_defense_option(row: Dictionary, units: Dictionary) -> Dictionary:
	var raw_payments: Variant = row.get("payments", [])
	var payments: Array = []
	if raw_payments is Array:
		for raw: Variant in raw_payments:
			if raw is Dictionary:
				payments.append((raw as Dictionary).duplicate(true))
	var raw_internal: Variant = row.get("internalUnitIds", [])
	var internal: Array = []
	if raw_internal is Array:
		for raw: Variant in raw_internal:
			internal.append(str(raw))
	var tokens := 0
	for payment: Dictionary in payments:
		tokens += int(payment.get("tokens", 0))
	var names: Array = []
	for unit_id: String in internal:
		var unit: Dictionary = units.get(unit_id, {})
		names.append(short_name(unit) if not unit.is_empty() else unit_id)
	var joined := "、".join(names)
	var label := "不付补给"
	if not payments.is_empty() and not internal.is_empty():
		label = "盘上 %dT + 内部 %s" % [tokens, joined]
	elif not payments.is_empty():
		label = "盘上补给 · %dT" % tokens
	elif not internal.is_empty():
		label = "内部库存 · %s" % joined
	return {"label": label, "payments": payments, "internalUnitIds": internal,
		"supplied": not payments.is_empty() or not internal.is_empty()}
## 通规 §14.4e — 防空掷骰摘要，供各作品任务结果提示复用。
static func flak_report_suffix(flak: Dictionary) -> String:
	if flak.is_empty():
		return ""
	var dice_raw: Variant = flak.get("dice", "")
	var dice_text := ""
	if dice_raw is Array:
		var parts: Array = []
		for face: Variant in dice_raw:
			parts.append(str(int(face)))
		dice_text = "+".join(parts)
	else:
		dice_text = str(dice_raw)
	return " · 防空 骰%s DRM%+d %s" % [dice_text, int(flak.get("drm", 0)),
		"命中" if bool(flak.get("hit", false)) else "未中"]
