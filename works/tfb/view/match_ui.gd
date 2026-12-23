extends RefCounted

## TFB 作品层（L3）：共享对局场景的盘面投影与初设控件。
## 通用阶段交互仍走通规共享场景；本文件只提供 TFB 的地图、算子和游击队小径初设。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const ROOT := "res://works/tfb/"
const HEX_ORIENTATION := "flat-top"
const FALLBACK_TERRAIN_FILL := Color("#2d332d")
const TERRAIN_FILL := {
	"Open": Color("#313b32"), "Light Woods": Color("#2c4032"), "Heavy Woods": Color("#22372a"),
	"Swamp": Color("#2c4142"), "Hills": Color("#4b4434"),
}

static var _scenario_cache: Dictionary = {}


static func terrain_fill(terrain: String) -> Color:
	return TERRAIN_FILL.get(terrain, FALLBACK_TERRAIN_FILL)


static func board_model(view: Dictionary) -> Dictionary:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	var scenario_id := str(state.get("scenarioId", view.get("scenarioId", "")))
	var hexes: Array = _scenario_hexes(scenario_id)
	var present := {}
	for raw: Dictionary in hexes:
		present[str(raw.id)] = true
	var units: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if raw is Dictionary and (raw as Dictionary).get("active", true) != false:
			var unit: Dictionary = raw
			var hex := str(unit.get("hex", ""))
			if present.has(hex):
				units.append({"hex": hex, "side": str(unit.get("side", "")),
					"label": str(unit.get("ref", unit.get("id", "")))})
	for raw: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw is Dictionary:
			var plane: Dictionary = raw
			var hex := str(plane.get("hex", ""))
			if present.has(hex):
				units.append({"hex": hex, "side": str(plane.get("side", "")),
					"label": str(plane.get("ref", plane.get("id", "")))})
	var dumps: Array = []
	for raw: Variant in (state.get("dumps", {}) as Dictionary).values():
		if raw is Dictionary:
			var dump: Dictionary = raw
			var hex := str(dump.get("hex", ""))
			var tokens := int(dump.get("tokens", 0))
			if present.has(hex) and tokens > 0:
				dumps.append({"hex": hex, "side": str(dump.get("side", "")), "tokens": tokens})
	return {"hexOrientation": HEX_ORIENTATION, "hexes": hexes, "units": units, "dumps": dumps}


static func fill(host: Variant, view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	if str(view.get("phase", "")) == "setup":
		fill_setup(host, state, str(view.get("actor", "")))
		if host.has_method("add_setup_confirm"):
			host.add_setup_confirm()
		return
	host.standard_controls(view)
	if str(view.get("phase", "")) == "movement" and str(view.get("actor", "")) == "soviet":
		fill_partisan_controls(host, view)


## TFB §3.7b–c：苏军移动阶段的作品层控件（读取 runtime 的 partisanActions 投影）。
static func fill_partisan_controls(host: Variant, view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var partisan: Variant = options.get("partisanActions", {})
	if not partisan is Dictionary or (partisan as Dictionary).is_empty():
		return
	var content: VBoxContainer = host.content()
	for raw_unit: Variant in partisan.get("units", []):
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var title := "%s  %s" % [str(unit.get("ref", "")), str(unit.get("hex", ""))]
		if bool(unit.get("acted", false)):
			title += "  · 已破坏"
		var row: HBoxContainer = host.add_row(title)
		var targets: Array = unit.get("targets", []) if unit.get("targets") is Array else []
		if not targets.is_empty():
			var target_labels: Array = []
			for raw_target: Variant in targets:
				if raw_target is Dictionary:
					target_labels.append(str((raw_target as Dictionary).get("label", "")))
			var pick: OptionButton = host.add_options(row, target_labels)
			host.add_button(row, "破坏", func() -> void:
				_send_partisan_activity(host, str(unit.get("id", "")), targets, pick))
		var tracks: Array = unit.get("tracks", []) if unit.get("tracks") is Array else []
		if not tracks.is_empty():
			var track_labels: Array = []
			for raw_track: Variant in tracks:
				if raw_track is Dictionary:
					track_labels.append(str((raw_track as Dictionary).get("label", "")))
			var track_row: HBoxContainer = host.add_row("小径  " + str(unit.get("hex", "")))
			var track_pick: OptionButton = host.add_options(track_row, track_labels)
			host.add_button(track_row, "铺设", func() -> void:
				_send_partisan_track(host, str(unit.get("id", "")), tracks, track_pick))
	for raw_marker: Variant in partisan.get("markers", []):
		if not raw_marker is Dictionary:
			continue
		var marker: Dictionary = raw_marker
		var marker_hex := str(marker.get("hex", ""))
		var marker_row: HBoxContainer = host.add_row("小径  %s→%s" % [marker_hex, str(marker.get("target", ""))])
		host.add_button(marker_row, "移除", func() -> void:
			host.send_action({"type": "remove-partisan-track", "hex": marker_hex}))
	for raw_rebuild: Variant in partisan.get("rebuilds", []):
		if not raw_rebuild is Dictionary:
			continue
		var rebuild: Dictionary = raw_rebuild
		var rebuild_row: HBoxContainer = host.add_row("补员  " + str(rebuild.get("label", "")))
		host.add_button(rebuild_row, "吸收", func() -> void:
			host.send_action({"type": "partisan-rebuild",
				"unitId": str(rebuild.get("partisanId", "")),
				"divisionId": str(rebuild.get("divisionId", ""))}))
	var log_rows: Array = partisan.get("log", []) if partisan.get("log") is Array else []
	for index in range(maxi(0, log_rows.size() - 3), log_rows.size()):
		if log_rows[index] is Dictionary:
			content.add_child(Style32.label(str((log_rows[index] as Dictionary).get("text", "")),
				Style32.TEXT, 14))


static func _send_partisan_activity(host: Variant, unit_id: String, targets: Array, pick: OptionButton) -> void:
	if pick.selected < 0 or pick.selected >= targets.size() or not targets[pick.selected] is Dictionary:
		return
	var target: Dictionary = targets[pick.selected]
	host.send_action({"type": "partisan-activity", "unitId": unit_id,
		"kind": str(target.get("kind", "")), "hex": str(target.get("hex", ""))})


static func _send_partisan_track(host: Variant, unit_id: String, tracks: Array, pick: OptionButton) -> void:
	if pick.selected < 0 or pick.selected >= tracks.size() or not tracks[pick.selected] is Dictionary:
		return
	var track: Dictionary = tracks[pick.selected]
	host.send_action({"type": "partisan-track", "unitId": unit_id,
		"hex": str(track.get("hex", "")), "target": str(track.get("target", ""))})


static func fill_setup(host: Variant, state: Dictionary, side: String) -> void:
	var content: VBoxContainer = host.content()
	for draw_value: Variant in state.get("openingAlertDraws", []):
		if not draw_value is Dictionary:
			continue
		var draw: Dictionary = draw_value
		content.add_child(Style32.label("%s   %s" % [str(draw.get("hex", "")), str(draw.get("item", ""))],
			Style32.TEXT, 15))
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


static func _scenario_hexes(scenario_id: String) -> Array:
	if _scenario_cache.has(scenario_id):
		return _scenario_cache[scenario_id]
	var rows: Array = []
	if scenario_id.is_empty():
		return rows
	var config := JsonFile.read(ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not config.ok:
		return rows
	var bounds: Dictionary = config.value.document.get("bounds", {})
	var map_loaded := JsonFile.read(ROOT + "data/map.json")
	if not map_loaded.ok:
		return rows
	for raw: Variant in map_loaded.value.document.get("hexes", []):
		if not raw is Dictionary:
			continue
		var cell: Dictionary = raw
		if cell.get("on_map", false) != true or str(cell.get("panel", "")) != str(bounds.get("panel", "")):
			continue
		if int(cell.get("col", 0)) < int(bounds.get("minCol", 0)) \
				or int(cell.get("col", 0)) > int(bounds.get("maxCol", 0)) \
				or int(cell.get("row", 0)) < int(bounds.get("minRow", 0)) \
				or int(cell.get("row", 0)) > int(bounds.get("maxRow", 0)):
			continue
		var center: Variant = cell.get("center_px", [0, 0])
		if not center is Array or (center as Array).size() < 2:
			continue
		var terrain := str(cell.get("terrain", ""))
		rows.append({"id": str(cell.get("hex_id", "")), "x": float(center[0]), "y": float(center[1]),
			"terrain": terrain, "fill": terrain_fill(terrain), "city": str(cell.get("city_name", ""))})
	_scenario_cache[scenario_id] = rows
	return rows