extends RefCounted

## 克里米亚作品层（L3）：共享对局场景的盘面投影与初设控件。
## 通用阶段交互仍走通规共享场景；本文件只提供本作地图、算子与初设飞机/补给控件。

const JsonFile := preload("res://scripts/data/json_file.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const ROOT := "res://works/crimea/"
const HEX_ORIENTATION := "flat-top"
const FALLBACK_TERRAIN_FILL := Color("#2d332d")
const TERRAIN_FILL := {
	"Open": Color("#313b32"), "Light Woods": Color("#2c4032"), "Hills": Color("#4b4434"),
	"Rough": Color("#463b31"), "Mountain": Color("#54463c"), "Swamp": Color("#2c4142"),
	"Dry Lake": Color("#464b45"), "Blocked": Color("#20313a"), "Sivash": Color("#274148"),
	"Spit": Color("#59523f"), "Kerch Strait": Color("#20313a"),
}

static var _hex_cache: Array = []
static var _bounds_cache: Dictionary = {}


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
		if raw is Dictionary:
			var unit: Dictionary = raw
			var hex := MapData.normalize_hex(str(unit.get("hex", "")))
			if present.has(hex):
				units.append({"hex": hex, "side": str(unit.get("side", "")),
					"label": str(unit.get("ref", unit.get("unitId", unit.get("id", ""))))})
	for raw: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw is Dictionary:
			var plane: Dictionary = raw
			var hex := MapData.normalize_hex(str(plane.get("hex", "")))
			if present.has(hex):
				units.append({"hex": hex, "side": str(plane.get("side", "")),
					"label": str(plane.get("ref", plane.get("id", "")))})
	var dumps: Array = []
	for raw: Variant in (state.get("dumps", {}) as Dictionary).values():
		if raw is Dictionary:
			var dump: Dictionary = raw
			var hex := MapData.normalize_hex(str(dump.get("hex", "")))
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


static func fill_setup(host: Variant, state: Dictionary, side: String) -> void:
	var pending: Array = (state.get("pendingPlacements", {}) as Dictionary).values().filter(
		func(piece: Variant) -> bool: return piece is Dictionary and str(piece.get("side", "")) == side)
	if not pending.is_empty():
		var airbases: Dictionary = state.get("openingAirbases", {})
		var bases: Array = airbases.keys().filter(
			func(hex: Variant) -> bool: return airbases[hex].get("side", "") == side)
		var row: HBoxContainer = host.add_row("待部署飞机  %d 架" % pending.size())
		var plane: OptionButton = host.add_options(row, pending.map(
			func(piece: Dictionary) -> String: return str(piece.get("ref", ""))))
		var base: OptionButton = host.add_options(row, bases)
		host.add_button(row, "部署至空军基地", func() -> void:
			_send_aircraft(host, pending, plane, base))
	var opening_supply: Dictionary = state.get("openingSupply", {})
	var remaining := int(opening_supply.get(side, 0))
	if remaining > 0:
		var supply_row: HBoxContainer = host.add_row("待布设补给  %d SP" % remaining)
		var site := LineEdit.new()
		site.placeholder_text = "Map F 格号"
		site.custom_minimum_size.x = 120
		supply_row.add_child(site)
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = remaining
		amount.value = remaining
		amount.suffix = " SP"
		supply_row.add_child(amount)
		host.add_button(supply_row, "放置补给", func() -> void:
			_send_supply(host, site, amount))


static func _send_aircraft(host: Variant, pending: Array, plane: OptionButton, base: OptionButton) -> void:
	if plane.selected < 0 or base.selected < 0:
		return
	host.send_action({"type": "base-opening-aircraft", "unitId": pending[plane.selected].id,
		"hex": base.get_item_text(base.selected)})


static func _send_supply(host: Variant, site: LineEdit, amount: SpinBox) -> void:
	host.send_action({"type": "place-opening-supply", "hex": site.text, "sp": int(amount.value)})


static func _scenario_hexes(scenario_id: String) -> Array:
	if not _bounds_cache.has(scenario_id):
		_bounds_cache[scenario_id] = {}
		var config := JsonFile.read(ROOT + "scenarios/%s/runtime.json" % scenario_id)
		if config.ok:
			_bounds_cache[scenario_id] = config.value.document.get("groundBounds", {})
	if _hex_cache.is_empty():
		var loaded := MapData.load_map()
		if not loaded.ok:
			return []
		for raw: Variant in loaded.value.hexes.values():
			if not raw is Dictionary:
				continue
			var cell: Dictionary = raw
			if cell.get("on_map", false) != true:
				continue
			var center: Variant = cell.get("center_px", [0, 0])
			if not center is Array or (center as Array).size() < 2:
				continue
			var terrain := str(cell.get("terrain", ""))
			_hex_cache.append({"id": str(cell.get("hex_id", "")), "col": int(cell.get("col", 0)),
				"row": int(cell.get("print_row", 0)), "x": float(center[0]), "y": float(center[1]),
				"terrain": terrain, "fill": terrain_fill(terrain), "city": str(cell.get("city_name", ""))})
	var bounds: Dictionary = _bounds_cache.get(scenario_id, {})
	var min_col := int(bounds.get("minCol", 0))
	var max_row := int(bounds.get("maxRow", 99))
	var rows: Array = []
	for raw: Dictionary in _hex_cache:
		if int(raw.col) >= min_col and int(raw.row) <= max_row:
			rows.append({"id": raw.id, "x": raw.x, "y": raw.y, "terrain": raw.terrain,
				"fill": raw.fill, "city": raw.city})
	return rows