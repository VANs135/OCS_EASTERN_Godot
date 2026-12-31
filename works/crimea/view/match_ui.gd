extends RefCounted

## 克里米亚作品层（L3）：共享对局场景的盘面投影与初设控件。
## 通用阶段交互仍走通规共享场景；本文件只提供本作地图、算子与初设飞机/补给控件。

const JsonFile := preload("res://scripts/data/json_file.gd")
const MapData := preload("res://works/crimea/data/map_data.gd")
const OdessaBox := preload("res://works/crimea/rules/odessa_box.gd")
const BoardBase := preload("res://scripts/view/series_board_base.gd")
const Faces := preload("res://scripts/data/counter_faces.gd")
const ROOT := "res://works/crimea/"
const WORK := "crimea"
const HEX_ORIENTATION := "flat-top"
## 印面格半径（世界像素）：与联动底图同一口径（列距 95.0、行距 109.6 = √3·63.33）。
const HEX_RADIUS := 63.33
## 扫描底图 = 源库 Map-F-Crimea-Map-240105-corrected.png（5994×3894）的半尺寸 2997×1947 版，
## 贴图像素 = center_px × 0.5；剧本只划到部分地图（03/04）时由 `BoardBase.cropped` 裁子图。
const BASE := {"path": "res://works/crimea/assets/maps/crimea-map-half.jpg",
	"x0": 0.0, "y0": 0.0, "scale": 0.5, "width": 2997.0, "height": 1947.0}
## 算子印面扫描图目录（gitignore，由 tools/sync-counter-art.ps1 同步）；缺目录就退回色条。
const IMAGE_DIRS := ["res://local_assets/crimea/images"]
const FALLBACK_TERRAIN_FILL := Color("#2d332d")
const TERRAIN_FILL := {
	"Open": Color("#313b32"), "Light Woods": Color("#2c4032"), "Hills": Color("#4b4434"),
	"Rough": Color("#463b31"), "Mountain": Color("#54463c"), "Swamp": Color("#2c4142"),
	"Dry Lake": Color("#464b45"), "Blocked": Color("#20313a"), "Sivash": Color("#274148"),
	"Spit": Color("#59523f"), "Kerch Strait": Color("#20313a"),
}

static var _hex_cache: Array = []
static var _bounds_cache: Dictionary = {}
static var _coastal_choice := false
static var _event_drm_choice := 0
static var _hero_choice := false
static var _assault_boat_choice := false
static var _meta_flags_cache: Dictionary = {}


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
				var name := str(unit.get("ref", unit.get("unitId", unit.get("id", ""))))
				var moving := str(unit.get("mode", "combat")) == "move"
				units.append({"hex": hex, "side": str(unit.get("side", "")),
					"label": name, "moveFace": moving, "asset": Faces.face(WORK, name, moving)})
	for raw: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw is Dictionary:
			var plane: Dictionary = raw
			var hex := MapData.normalize_hex(str(plane.get("hex", "")))
			if present.has(hex):
				units.append({"hex": hex, "side": str(plane.get("side", "")),
					"label": str(plane.get("ref", plane.get("id", ""))),
					"asset": Faces.face(WORK, str(plane.get("ref", "")))})
	var dumps: Array = []
	for raw: Variant in (state.get("dumps", {}) as Dictionary).values():
		if raw is Dictionary:
			var dump: Dictionary = raw
			var hex := MapData.normalize_hex(str(dump.get("hex", "")))
			var tokens := int(dump.get("tokens", 0))
			if present.has(hex) and tokens > 0:
				dumps.append({"hex": hex, "side": str(dump.get("side", "")), "tokens": tokens})
	return {"hexOrientation": HEX_ORIENTATION, "hexRadius": HEX_RADIUS, "hexes": hexes,
		"units": units, "dumps": dumps,
		"imageDirectories": BoardBase.existing_dirs(IMAGE_DIRS),
		"base": BoardBase.cropped(BASE, hexes, HEX_RADIUS * 2.0)}


static func fill(host: Variant, view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	_event_drm_choice = 0
	_hero_choice = false
	_assault_boat_choice = false
	if str(view.get("phase", "")) == "setup":
		fill_setup(host, state, str(view.get("actor", "")))
		if host.has_method("add_setup_confirm"):
			host.add_setup_confirm()
		return
	host.standard_controls(view)
	_fill_coastal_drm(host, view, state)
	_fill_event_combat_options(host, view, state)
	_fill_railhead(host, view, state)
	_fill_ferry(host, view, state)
	_fill_odessa(host, view, state)


## 01 §3.6c：敖德萨盒撤运（苏军移动阶段）——盒内可运出单位经 Sea Cap 运至苏军可用港或 Novorossiysk Box。
static func _fill_odessa(host: Variant, view: Dictionary, state: Dictionary) -> void:
	if str(view.get("phase", "")) != "movement" or str(view.get("actor", "")) != "soviet":
		return
	var raw_info: Variant = state.get("odessaBox", null)
	if not raw_info is Dictionary:
		return
	var info: Dictionary = raw_info
	var meta := _odessa_meta(str(state.get("scenarioId", "")))
	if not OdessaBox.has_box({"meta": meta}):
		return
	var row: HBoxContainer = host.add_row(_odessa_title(state, info, meta))
	if bool(info.get("purged", false)) or str(info.get("control", "soviet")) == "axis":
		return
	var box := OdessaBox.box_id({"meta": meta})
	var pieces: Array = []
	for piece: Variant in OdessaBox.box_units(state, box):
		if piece is Dictionary and OdessaBox.unit_evacuable(info, piece):
			pieces.append(piece)
	var destinations := _odessa_destinations(state)
	if pieces.is_empty() or destinations.is_empty():
		return
	var units: OptionButton = host.add_options(row, pieces.map(
		func(piece: Dictionary) -> String: return str(piece.get("ref", piece.get("id", "")))))
	var dest: OptionButton = host.add_options(row, destinations.map(
		func(entry: Dictionary) -> String: return str(entry.label)))
	host.add_button(row, "运出", func() -> void:
		if units.selected < 0 or units.selected >= pieces.size() or dest.selected < 0 \
				or dest.selected >= destinations.size():
			return
		host.send_action({"type": "odessa-sealift",
			"unitId": str((pieces[units.selected] as Dictionary).get("id", "")),
			"destination": str(destinations[dest.selected].value)}))


static func _odessa_title(state: Dictionary, info: Dictionary, meta: Dictionary) -> String:
	if bool(info.get("purged", false)):
		return "敖德萨盒  已封盒"
	if not bool(info.get("active", false)):
		return "敖德萨盒  未激活"
	var total := OdessaBox.withdraw_turns({"meta": meta})
	var remaining := OdessaBox.remaining_turns(int(state.get("turn", 1)), int(info.get("deadlineTurn", 0)))
	var round_index := clampi(total - remaining + 1, 1, total)
	return "敖德萨盒  撤离 第%d/%d回合" % [round_index, total]


static func _odessa_destinations(state: Dictionary) -> Array:
	var out: Array = []
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var ports: Dictionary = state.get("ports", {}) if state.get("ports") is Dictionary else {}
	var hexes: Array = []
	for raw_hex: Variant in ports:
		var hex := MapData.normalize_hex(str(raw_hex))
		if hex == "":
			continue
		var port: Variant = ports[raw_hex]
		var owner_now := str(control.get(hex, ""))
		if owner_now == "" and port is Dictionary:
			owner_now = str((port as Dictionary).get("control", ""))
		if owner_now == "soviet":
			hexes.append(hex)
	hexes.sort()
	for hex: String in hexes:
		out.append({"label": "F" + hex, "value": hex})
	out.append({"label": "Novorossiysk Box", "value": "Novorossiysk Box"})
	return out


static func _odessa_meta(scenario_id: String) -> Dictionary:
	if scenario_id.is_empty():
		return {}
	if _meta_flags_cache.has("odessa:" + scenario_id):
		return _meta_flags_cache["odessa:" + scenario_id]
	var meta := {}
	var parsed := JsonFile.read(ROOT + "scenarios/%s/data.json" % scenario_id)
	if parsed.ok:
		var doc: Variant = parsed.value.document
		if doc is Dictionary and (doc as Dictionary).get("meta") is Dictionary:
			meta = (doc as Dictionary)["meta"]
	_meta_flags_cache["odessa:" + scenario_id] = meta
	return meta


## 克里米亚 §1.4a–b：移动阶段在渡轮端点提供单单位渡运（每航线每回合 2 个名额）。
static func _fill_ferry(host: Variant, view: Dictionary, state: Dictionary) -> void:
	if str(view.get("phase", "")) != "movement":
		return
	var side := str(view.get("actor", ""))
	var ledger: Variant = state.get("kerchLedger", null)
	if side.is_empty() or not ledger is Dictionary:
		return
	var spent: Dictionary = state.get("spent", {}) if state.get("spent", {}) is Dictionary else {}
	var routes: Dictionary = (ledger as Dictionary).get("routes", {}) if (ledger as Dictionary).get("routes", {}) is Dictionary else {}
	var entries: Array = []
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	for raw_id: Variant in units:
		var piece: Variant = units[raw_id]
		if not piece is Dictionary:
			continue
		var unit: Dictionary = piece
		if str(unit.get("side", "")) != side or bool(unit.get("disorganized", false)) or spent.has(str(raw_id)):
			continue
		var is_transport_point: bool = str(unit.get("kind", "")) == "transport" \
			and int(unit.get("transportPoints", 0)) > 0
		if str(unit.get("mode", "combat")) != "move" and not is_transport_point:
			continue
		var from := MapData.normalize_hex(str(unit.get("hex", "")))
		var destinations: Array = []
		if from == "48.08":
			destinations = ["45.10", "44.09"]
		elif from in ["45.10", "44.09"]:
			destinations = ["48.08"]
		for to: String in destinations:
			entries.append({"id": str(raw_id), "to": to,
				"label": "%s → %s" % [str(unit.get("ref", unit.get("name", raw_id))), to]})
	if entries.is_empty():
		return
	var used_kerch := int(((routes.get("45.10", {}) as Dictionary)).get("units", 0))
	var used_kamysh := int(((routes.get("44.09", {}) as Dictionary)).get("units", 0))
	var row: HBoxContainer = host.add_row("刻赤渡轮  %d/2 · %d/2" % [used_kerch, used_kamysh])
	var pick: OptionButton = host.add_options(row, entries.map(
		func(entry: Dictionary) -> String: return str(entry.label)))
	host.add_button(row, "渡运", func() -> void:
		if pick.selected >= 0 and pick.selected < entries.size():
			host.send_action({"type": "ferry-move", "unitId": str(entries[pick.selected].id),
				"to": str(entries[pick.selected].to)}))


## 剧本 03 战斗/突袭掷骰的可选海岸炮击支援；共享场景只透传 roll_action_extras(kind, context)。
static func _fill_coastal_drm(host: Variant, view: Dictionary, state: Dictionary) -> void:
	var preview: Dictionary = state.get("combatPreview", {}) if state.get("combatPreview") is Dictionary else {}
	var phase := str(view.get("phase", ""))
	var preview_ready := not preview.is_empty() and phase in ["reaction", "combat", "exploitation"] \
		and _coastal_drm_hex(MapData.normalize_hex(str(preview.get("hex", ""))))
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var overruns: Array = options.get("overruns", []) if options.get("overruns") is Array else []
	var overrun_ready := phase == "movement" and _has_coastal_overrun(overruns)
	if bool(state.get("axisCoastalDrmUsed", false)) or str(view.get("actor", "")) != "axis" \
			or not _has_coastal_drm(str(state.get("scenarioId", ""))) \
			or not (preview_ready or overrun_ready):
		_coastal_choice = false
		return
	var drm := 2 if int(state.get("turn", 1)) == 1 else 1
	var row: HBoxContainer = host.add_row("战斗选项")
	var check := CheckBox.new()
	check.text = "海岸炮击支援 +%d DRM" % drm
	check.button_pressed = _coastal_choice
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(func(on: bool) -> void: _coastal_choice = on)
	row.add_child(check)


static func _has_coastal_overrun(overruns: Array) -> bool:
	for raw: Variant in overruns:
		if not raw is Dictionary:
			continue
		var hex := MapData.normalize_hex(str((raw as Dictionary).get("target", "")))
		if not hex.is_empty() and _coastal_drm_hex(hex):
			return true
	return false


static func _has_coastal_drm(scenario_id: String) -> bool:
	if scenario_id.is_empty():
		return false
	if _meta_flags_cache.has(scenario_id):
		return bool(_meta_flags_cache[scenario_id])
	var parsed := JsonFile.read(ROOT + "scenarios/%s/data.json" % scenario_id)
	var flag := false
	if parsed.ok:
		var doc: Variant = parsed.value.document
		if doc is Dictionary and (doc as Dictionary).get("meta") is Dictionary:
			flag = ((doc as Dictionary)["meta"] as Dictionary).has("axis_coastal_drm")
	_meta_flags_cache[scenario_id] = flag
	return flag


static func _fill_event_combat_options(host: Variant, view: Dictionary, state: Dictionary) -> void:
	_event_drm_choice = 0
	_hero_choice = false
	_assault_boat_choice = false
	var phase := str(view.get("phase", ""))
	if phase not in ["reaction", "combat", "exploitation"]:
		return
	var preview: Dictionary = state.get("combatPreview", {}) if state.get("combatPreview") is Dictionary else {}
	if preview.is_empty():
		return
	var mods: Dictionary = state.get("eventTurnMods", {}) if state.get("eventTurnMods") is Dictionary else {}
	if mods.is_empty():
		return
	var turn := int(state.get("turn", 1))
	if int(mods.get("turn", 0)) != turn:
		return
	var actor := str(view.get("actor", ""))
	if actor == "soviet" and bool(mods.get("sovietCombatDrm", false)) \
			and int(state.get("eventCombatDrmUsedTurn", 0)) != turn:
		var row: HBoxContainer = host.add_row("游击队战斗 DRM")
		var pick: OptionButton = host.add_options(row, ["不使用", "战斗骰 +1", "战斗骰 -1"])
		pick.item_selected.connect(func(index: int) -> void:
			_event_drm_choice = [0, 1, -1][index] if index >= 0 and index < 3 else 0)
	if bool(mods.get("heroAvailable", false)) and int(state.get("heroUsedTurn", 0)) != turn:
		var initiative: Dictionary = state.get("initiative", {}) if state.get("initiative") is Dictionary else {}
		if str(initiative.get("winner", "")) == actor:
			var hero_row: HBoxContainer = host.add_row("战斗英雄")
			var check := CheckBox.new()
			check.text = "Hero +1 AR"
			check.button_pressed = false
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on: bool) -> void: _hero_choice = on)
			hero_row.add_child(check)
	var counters: Dictionary = ((state.get("randomEvents", {}) as Dictionary).get("counters", {}) \
		if state.get("randomEvents") is Dictionary and (state.get("randomEvents", {}) as Dictionary).get("counters") is Dictionary else {}) as Dictionary
	if actor == "axis" and bool(counters.get("assaultBoat", false)):
		var hex := MapData.normalize_hex(str(preview.get("hex", "")))
		if _assault_boat_coastal_hex(hex):
			var boat_row: HBoxContainer = host.add_row("突击艇")
			var check := CheckBox.new()
			check.text = "Assault Boat +1 AR"
			check.button_pressed = false
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on: bool) -> void: _assault_boat_choice = on)
			boat_row.add_child(check)


static func _assault_boat_coastal_hex(hex: String) -> bool:
	if hex.is_empty():
		return false
	var loaded := MapData.load_map()
	if not loaded.ok:
		return false
	var map: Dictionary = loaded.value
	var cell := MapData.hex_at(map, hex)
	if not cell.get("on_map", false) or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait", "Sivash", "Spit"]:
		return false
	for raw_neighbor: Variant in MapData.neighbors_at(map, hex):
		var other := MapData.hex_at(map, MapData.normalize_hex(str(raw_neighbor)))
		if not other.get("on_map", false):
			continue
		if str(other.get("terrain", "")) in ["Blocked", "Kerch Strait"] \
				or str(other.get("blocked_kind", "")) in ["sea", "kerch_strait", "sea_box"]:
			return true
	return false


static func roll_action_extras(kind: String, context: Dictionary) -> Dictionary:
	var out_options := {}
	var allowed_kind := kind in ["combat", "overrun"]
	if _coastal_choice and allowed_kind:
		var actor := str(context.get("actor", ""))
		var scenario := str(context.get("scenarioId", ""))
		var phase := str(context.get("phase", ""))
		var hex := MapData.normalize_hex(str(context.get("hex", "")))
		if (actor == "" or actor == "axis") \
				and (scenario.is_empty() or _has_coastal_drm(scenario)) \
				and not (kind == "overrun" and phase != "" and phase != "movement") \
				and not (kind == "combat" and phase != "" and phase not in ["reaction", "combat", "exploitation"]) \
				and hex != "" and _coastal_drm_hex(hex):
			out_options["useCoastalDrm"] = true
	if kind == "combat":
		var phase := str(context.get("phase", ""))
		if phase == "" or phase in ["reaction", "combat", "exploitation"]:
			if _event_drm_choice != 0:
				out_options["eventCombatDrm"] = _event_drm_choice
			if _hero_choice:
				out_options["useHero"] = true
			if _assault_boat_choice:
				out_options["useAssaultBoat"] = true
	if out_options.is_empty():
		return {}
	return {"options": out_options}


static func _fill_railhead(host: Variant, view: Dictionary, state: Dictionary) -> void:
	var head: Variant = state.get("railhead", null)
	if not head is Dictionary:
		return
	var row_dict: Dictionary = head
	var hex := str(row_dict.get("hex", ""))
	var side := str(row_dict.get("side", ""))
	if hex.is_empty():
		return
	var row: HBoxContainer = host.add_row("铁路端点  %s" % hex)
	if str(view.get("actor", "")) == side and str(view.get("phase", "")) == "movement" \
			and int(row_dict.get("turn", 0)) != int(state.get("turn", 1)):
		host.add_button(row, "推进一格", func() -> void:
			host.send_action({"type": "advance-railhead"}))


static func _coastal_drm_hex(hex: String) -> bool:
	var loaded := MapData.load_map()
	if not loaded.ok:
		return false
	var map: Dictionary = loaded.value
	var cell := MapData.hex_at(map, hex)
	if not cell.get("on_map", false) or str(cell.get("terrain", "")) in ["Blocked", "Kerch Strait"]:
		return false
	var row := int(cell.get("print_row", cell.get("row", 0)))
	var col := int(cell.get("col", 0))
	var coastal := false
	var north_shore := false
	for raw_neighbor: Variant in MapData.neighbors_at(map, hex):
		var neighbor := MapData.normalize_hex(str(raw_neighbor))
		var other := MapData.hex_at(map, neighbor)
		var edge := MapData.edge_at(map, hex, neighbor)
		var sea: bool = (other.get("on_map", false) and str(other.get("terrain", "")) in ["Blocked", "Kerch Strait"]) \
			or str(other.get("blocked_kind", "")) in ["sea", "kerch_strait", "sea_box"] \
			or (str(edge.get("edge_terrain", "")) == "blocked" \
				and str(edge.get("blocked_kind", "")) in ["sea", "kerch_strait", "sea_box"])
		if not sea:
			continue
		coastal = true
		if col <= 45 and int(other.get("print_row", other.get("row", 0))) > row:
			north_shore = true
	return coastal and not north_shore


static func fill_setup(host: Variant, state: Dictionary, side: String) -> void:
	var pending: Array = (state.get("pendingPlacements", {}) as Dictionary).values().filter(
		func(piece: Variant) -> bool: return piece is Dictionary and str(piece.get("side", "")) == side)
	var aircraft: Array = pending.filter(
		func(piece: Dictionary) -> bool: return str(piece.get("group", "")) == "air")
	var ground: Array = pending.filter(
		func(piece: Dictionary) -> bool:
			if str(piece.get("group", "")) != "units":
				return false
			var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
			return str(loc.get("kind", "")) in ["within", "choice"])
	if not aircraft.is_empty():
		var airbases: Dictionary = state.get("openingAirbases", {})
		var bases: Array = airbases.keys().filter(
			func(hex: Variant) -> bool: return airbases[hex].get("side", "") == side)
		var row: HBoxContainer = host.add_row("待部署飞机  %d 架" % aircraft.size())
		var plane: OptionButton = host.add_options(row, aircraft.map(
			func(piece: Dictionary) -> String: return str(piece.get("ref", ""))))
		var base: OptionButton = host.add_options(row, bases)
		host.add_button(row, "部署至空军基地", func() -> void:
			_send_aircraft(host, aircraft, plane, base))
	if not ground.is_empty():
		var ids: Array = ground.map(func(piece: Dictionary) -> String: return str(piece.get("id", "")))
		var labels: Array = ground.map(func(piece: Dictionary) -> String:
			var loc: Dictionary = piece.get("location", {}) if piece.get("location", {}) is Dictionary else {}
			if str(loc.get("kind", "")) == "choice":
				if bool(loc.get("withFriendly", false)):
					return "%s（任意友军所在格）" % str(piece.get("ref", ""))
				return "%s（任意格）" % str(piece.get("ref", ""))
			return "%s（%s 起 %d 格内）" % [str(piece.get("ref", "")),
				str(loc.get("anchor", "")), int(loc.get("radius", 0))])
		var unit_row: HBoxContainer = host.add_row("待布设地面单位  %d 个" % ground.size())
		var unit: OptionButton = host.add_options(unit_row, labels)
		var site := LineEdit.new()
		site.placeholder_text = "Map F 格号"
		site.custom_minimum_size.x = 120
		unit_row.add_child(site)
		host.add_button(unit_row, "布设至格", func() -> void:
			if unit.selected >= 0:
				host.send_action({"type": "place-opening-unit", "unitId": ids[unit.selected], "hex": site.text}))
	var opening_supply: Dictionary = state.get("openingSupply", {})
	var remaining := int(opening_supply.get(side, 0))
	if remaining > 0:
		var rule_notes: Array = []
		var rule_max := 0
		var raw_rules: Variant = state.get("openingSupplyRules", [])
		if raw_rules is Array:
			for raw_rule: Variant in (raw_rules as Array):
				if not raw_rule is Dictionary or str((raw_rule as Dictionary).get("side", "")) != side \
						or int((raw_rule as Dictionary).get("remaining", 0)) <= 0:
					continue
				var rule: Dictionary = raw_rule
				rule_max = maxi(rule_max, int(rule.get("remaining", 0)))
				if str(rule.get("kind", "choice")) == "within":
					var note := "%s 起 %d 格内" % [str(rule.get("anchor", "")), int(rule.get("radius", 0))]
					var excluded: Variant = rule.get("exclude", [])
					if excluded is Array and not (excluded as Array).is_empty():
						note += "，不含 %s" % "、".join((excluded as Array).map(func(hex: Variant) -> String: return str(hex)))
					rule_notes.append(note)
				else:
					rule_notes.append("任意格")
		var title := "待布设补给  %d SP" % remaining
		if not rule_notes.is_empty():
			title += "（%s）" % "；".join(rule_notes)
		var supply_row: HBoxContainer = host.add_row(title)
		var site := LineEdit.new()
		site.placeholder_text = "Map F 格号"
		site.custom_minimum_size.x = 120
		supply_row.add_child(site)
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = rule_max if rule_max > 0 else remaining
		amount.value = rule_max if rule_max > 0 else remaining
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