extends RefCounted

## TFB 作品层（L3）试跑初设插件：初设预警抽取与游击队小径朝向。
## 通规试跑壳只负责按作品动态挂载并回传结构化命令；本插件不复制壳尺寸或主题令牌。

const Style := preload("res://scripts/view/series_ui/series_theme.gd")


static func fill(host: Variant, state: Dictionary, side: String) -> void:
	var content: VBoxContainer = host.content()
	for draw_value: Variant in state.get("openingAlertDraws", []):
		if not draw_value is Dictionary:
			continue
		var draw: Dictionary = draw_value
		content.add_child(Style.label("%s   %s" % [str(draw.get("hex", "")), str(draw.get("item", ""))],
			Style.TEXT, 16))
	var alerts: Array = state.get("openingAlerts", [])
	if side == "axis" and not alerts.is_empty():
		host.add_button(content, "抽取初设预警单位", Callable(host, "send_action").bind(
			{"type": "draw-opening-alert"}))
	if side != "soviet":
		return
	var tracks: Dictionary = state.get("partisanTracks", {})
	var targets_by_hex: Dictionary = state.get("trackTargets", {})
	for track_key: Variant in tracks:
		var hex := str(track_key)
		var row: HBoxContainer = host.add_row("游击队小径  " + hex)
		var choices: Array = (targets_by_hex.get(hex, []) as Array).duplicate()
		var target: OptionButton = host.add_options(row, choices, str(tracks.get(hex, "")))
		host.add_button(row, "设置朝向", func() -> void:
			_send_track(host, hex, target))


static func _send_track(host: Variant, hex: String, target: OptionButton) -> void:
	if target.selected < 0:
		return
	host.send_action({"type": "orient-partisan-track", "hex": hex,
		"target": target.get_item_text(target.selected)})