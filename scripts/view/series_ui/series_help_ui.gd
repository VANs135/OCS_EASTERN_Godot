extends RefCounted

## 通规集快捷键说明窗（共享层）：只读快捷键文档表，处理开/关/切换状态与共享窗渲染。
## 不引用作品或会话、不写权威状态、不执行任何规则动作。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const SeriesWindow := preload("res://scripts/view/series_ui/series_window.gd")
const Hotkeys := preload("res://scripts/view/series_ui/series_hotkeys.gd")


static func create() -> Dictionary:
	return {"open": false}


static func open(state: Dictionary) -> bool:
	state["open"] = true
	return true


static func close(state: Dictionary) -> bool:
	state["open"] = false
	return true


static func toggle(state: Dictionary) -> bool:
	state["open"] = not bool(state.get("open", false))
	return bool(state["open"])


static func is_open(state: Dictionary) -> bool:
	return bool(state.get("open", false))


static func rows() -> Array:
	return Hotkeys.docs()


static func summary(state: Dictionary) -> Dictionary:
	return {"open": is_open(state), "rows": rows(), "rowCount": rows().size()}


static func new_window() -> PanelContainer:
	return SeriesWindow.new()


## 渲染共享快捷键说明窗；hooks 可提供 close 无参回调。
static func render_window(window: PanelContainer, state: Dictionary, hooks: Dictionary = {}) -> void:
	if window == null or not window.has_method("configure"):
		return
	window.configure("快捷键说明", "按 ? 或 Esc 关闭", "C16", true)
	var hint := Style32.label("输入框里打字不触发快捷键；焦点在按钮上时回车/空格归按钮。", Style32.MUTED, 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	window.content.add_child(hint)
	for raw_row: Variant in rows():
		var row: Dictionary = raw_row if raw_row is Dictionary else {}
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var keys := Style32.label(str(row.get("keys", "")), Style32.GOLD, 11)
		keys.custom_minimum_size.x = 92
		keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(keys)
		var label := Style32.label(str(row.get("label", "")), Style32.TEXT, 11)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(label)
		var rule_text := str(row.get("rule", ""))
		if rule_text != "":
			line.add_child(Style32.label(rule_text, Style32.DIM, 10))
		window.content.add_child(line)
	var close_button := Style32.button("关闭", _hook(hooks, "close"))
	close_button.name = "HelpCloseAction"
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	window.actions.add_child(close_button)
	window.finish()


static func _hook(hooks: Dictionary, key: String) -> Callable:
	var value: Variant = hooks.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value as Callable
	return Callable()
