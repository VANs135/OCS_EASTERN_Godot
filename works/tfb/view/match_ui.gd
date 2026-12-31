extends RefCounted

## TFB 作品层（L3）：共享对局场景的盘面投影与初设控件。
## 通用阶段交互仍走通规共享场景；本文件只提供 TFB 的地图、算子和游击队小径初设。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const BoardBase := preload("res://scripts/view/series_board_base.gd")
const Faces := preload("res://scripts/data/counter_faces.gd")
const ROOT := "res://works/tfb/"
const WORK := "tfb"
const HEX_ORIENTATION := "flat-top"
## 印面格半径（世界像素）：地图印刷格 列距 95.0、行距 109.6 = √3·63.33，与联动底图同一口径。
const HEX_RADIUS := 63.33
## 扫描底图 = 源库四拼整图 TFB-Composite-102324.png（11867×7619）的半尺寸 5933×3809 版，
## 贴图像素 = center_px × scale；剧本只用到其中几幅（03/04/05/07）时由 `BoardBase.cropped` 裁子图。
const BASE := {"path": "res://works/tfb/assets/maps/tfb-composite-half.jpg",
	"x0": 0.0, "y0": 0.0, "scale": 0.499958, "width": 5933.0, "height": 3809.0}
## 算子印面扫描图目录（gitignore，由 tools/sync-counter-art.ps1 同步）；缺目录就退回色条。
const IMAGE_DIRS := ["res://local_assets/tfb/images"]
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
				var name := str(unit.get("ref", ""))
				units.append({"hex": hex, "side": str(unit.get("side", "")),
					"label": str(unit.get("ref", unit.get("id", ""))),
					"moveFace": str(unit.get("mode", "combat")) == "move",
					"asset": Faces.face(WORK, name, str(unit.get("mode", "combat")) == "move")})
	for raw: Variant in (state.get("aircraft", {}) as Dictionary).values():
		if raw is Dictionary:
			var plane: Dictionary = raw
			var hex := str(plane.get("hex", ""))
			if present.has(hex):
				units.append({"hex": hex, "side": str(plane.get("side", "")),
					"label": str(plane.get("ref", plane.get("id", ""))),
					"asset": Faces.face(WORK, str(plane.get("ref", "")))})
	var dumps: Array = []
	for raw: Variant in (state.get("dumps", {}) as Dictionary).values():
		if raw is Dictionary:
			var dump: Dictionary = raw
			var hex := str(dump.get("hex", ""))
			var tokens := int(dump.get("tokens", 0))
			if present.has(hex) and tokens > 0:
				dumps.append({"hex": hex, "side": str(dump.get("side", "")), "tokens": tokens})
	return {"hexOrientation": HEX_ORIENTATION, "hexRadius": HEX_RADIUS, "hexes": hexes,
		"units": units, "dumps": dumps,
		"imageDirectories": BoardBase.existing_dirs(IMAGE_DIRS),
		"base": BoardBase.cropped(BASE, hexes, HEX_RADIUS * 2.0)}


static func fill(host: Variant, view: Dictionary) -> void:
	var state: Dictionary = view.get("state", {}) if view.get("state") is Dictionary else {}
	if str(view.get("phase", "")) == "setup":
		fill_setup(host, state, str(view.get("actor", "")))
		if host.has_method("add_setup_confirm"):
			host.add_setup_confirm()
		return
	host.standard_controls(view)
	if str(view.get("phase", "")) == "reinforcement":
		fill_arrival_controls(host, view)
	fill_air_box_controls(host, view)
	if str(view.get("phase", "")) == "movement" and str(view.get("actor", "")) == "soviet":
		fill_partisan_controls(host, view)
		fill_front_barrage_controls(host, view)
		fill_front_rail_controls(host, view)
	fill_kampfgruppe_controls(host, view)


## OCS 13.6：剧本到达表单位在本方增援阶段落到剧本指定渠道的合法格（如 “Any detrainable hex”）。
static func fill_arrival_controls(host: Variant, view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var raw: Variant = options.get("arrivals", {})
	if not (raw is Dictionary):
		return
	var entries: Array = (raw as Dictionary).get("entries", []) if (raw as Dictionary).get("entries") is Array else []
	for raw_entry: Variant in entries:
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var row: HBoxContainer = host.add_row("到达  %s · %s" % [str(entry.get("ref", "")),
			str(entry.get("channel", ""))])
		var spots: Array = entry.get("hexes", []) if entry.get("hexes") is Array else []
		if spots.is_empty():
			continue
		var labels: Array = []
		for raw_hex: Variant in spots:
			labels.append(str(raw_hex))
		var pick: OptionButton = host.add_options(row, labels)
		host.add_button(row, "到达", func() -> void:
			if pick.selected < 0 or pick.selected >= spots.size():
				return
			host.send_action({"type": "tfb-arrival-place", "ref": str(entry.get("ref", "")),
				"hex": str(spots[pick.selected])}))


## 剧本 4 图外空军基地：飞机整备阶段免费整备盒内非激活飞机；移动阶段在盒与地图本方基地间转场（§14.11）。
static func fill_air_box_controls(host: Variant, view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var raw: Variant = options.get("airBox", {})
	if not (raw is Dictionary):
		return
	var info: Dictionary = raw
	var phase := str(info.get("phase", ""))
	if phase == "aircraft-refit":
		var ready := int(info.get("refitReady", 0))
		if ready <= 0:
			return
		var refit_row: HBoxContainer = host.add_row("图外空军基地（免费整备，不限容量）")
		host.add_button(refit_row, "整备全部 %d 架" % ready, func() -> void:
			host.send_action({"type": "tfb-air-refit-box"}))
		return
	if phase != "movement":
		return
	var bases: Array = info.get("mapBases", []) if info.get("mapBases") is Array else []
	var active_box: Array = _active_planes(info.get("boxPlanes", []))
	if not active_box.is_empty() and not bases.is_empty():
		var out_row: HBoxContainer = host.add_row("图外空军基地 → 地图基地")
		var out_pick: OptionButton = host.add_options(out_row, _plane_labels(active_box))
		var base_pick: OptionButton = host.add_options(out_row, bases)
		host.add_button(out_row, "转场", func() -> void:
			if out_pick.selected < 0 or out_pick.selected >= active_box.size():
				return
			if base_pick.selected < 0 or base_pick.selected >= bases.size():
				return
			host.send_action({"type": "tfb-air-transfer",
				"aircraftId": str((active_box[out_pick.selected] as Dictionary).get("id", "")),
				"hex": str(bases[base_pick.selected])}))
	var active_map: Array = _active_planes(info.get("mapPlanes", []))
	if not active_map.is_empty():
		var in_row: HBoxContainer = host.add_row("地图基地 → 图外空军基地")
		var in_pick: OptionButton = host.add_options(in_row, _plane_labels(active_map))
		host.add_button(in_row, "转场", func() -> void:
			if in_pick.selected < 0 or in_pick.selected >= active_map.size():
				return
			host.send_action({"type": "tfb-air-transfer",
				"aircraftId": str((active_map[in_pick.selected] as Dictionary).get("id", "")),
				"direction": "to-box"}))


static func _active_planes(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Dictionary and (item as Dictionary).get("active", false) == true:
				out.append(item)
	return out


static func _plane_labels(planes: Array) -> Array:
	var out: Array = []
	for raw: Variant in planes:
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("label", "")))
	return out


## TFB §3.4：方面军炮兵弹幕标记放置、无补给弹幕与回收。
static func fill_front_barrage_controls(host: Variant, view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var raw: Variant = options.get("frontBarrage", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return
	var data: Dictionary = raw
	if not bool(data.get("available", false)):
		return
	var placed := str(data.get("placedHex", ""))
	var status := "已放置 %s" % placed if placed != "" else (
		"就绪" if bool(data.get("ready", false)) else "第 %d 回合就绪" % int(data.get("readyTurn", 1)))
	var status_row: HBoxContainer = host.add_row("方面军炮兵弹幕 · " + status)
	if placed == "" and bool(data.get("ready", false)):
		var spots: Array = data.get("placementHexes", []) if data.get("placementHexes") is Array else []
		if not spots.is_empty():
			var labels: Array = []
			for raw_hex: Variant in spots:
				labels.append(str(raw_hex))
			var pick: OptionButton = host.add_options(status_row, labels)
			host.add_button(status_row, "放置", func() -> void:
				if pick.selected < 0 or pick.selected >= spots.size():
					return
				host.send_action({"type": "front-barrage-place", "hex": str(spots[pick.selected])}))
	elif placed != "":
		var batteries: Array = data.get("batteries", []) if data.get("batteries") is Array else []
		var targets: Array = data.get("targets", []) if data.get("targets") is Array else []
		if not batteries.is_empty() and not targets.is_empty():
			var batter_row: HBoxContainer = host.add_row("弹幕炮兵 / 目标")
			var battery_labels: Array = []
			for raw_battery: Variant in batteries:
				if raw_battery is Dictionary:
					battery_labels.append(str((raw_battery as Dictionary).get("label", "")))
			var battery_pick: OptionButton = host.add_options(batter_row, battery_labels)
			var target_labels: Array = []
			for raw_target: Variant in targets:
				target_labels.append(str(raw_target))
			var target_pick: OptionButton = host.add_options(batter_row, target_labels)
			var chosen: Array = []
			var add_button: Button = null
			add_button = host.add_button(batter_row, "加入炮兵", func() -> void:
				if battery_pick.selected < 0 or battery_pick.selected >= batteries.size():
					return
				var picked: Variant = batteries[battery_pick.selected]
				if not picked is Dictionary:
					return
				var picked_id := str((picked as Dictionary).get("id", ""))
				if picked_id != "" and not (picked_id in chosen):
					chosen.append(picked_id)
					add_button.text = "加入炮兵 (%d)" % chosen.size())
			host.add_button(batter_row, "弹幕", func() -> void:
				if target_pick.selected < 0 or target_pick.selected >= targets.size():
					return
				var ids: Array = chosen.duplicate()
				if ids.is_empty():
					if battery_pick.selected < 0 or battery_pick.selected >= batteries.size():
						return
					var chosen_one: Variant = batteries[battery_pick.selected]
					if not chosen_one is Dictionary:
						return
					ids.append(str((chosen_one as Dictionary).get("id", "")))
				host.send_action({"type": "front-barrage-volley",
					"unitIds": ids,
					"hex": str(targets[target_pick.selected])}))
		host.add_button(status_row, "结束弹幕", func() -> void:
			host.send_action({"type": "front-barrage-end"}))


## TFB §3.3d-A：整编方面军 HQ 铁路移动（5 RE 经复线/运输破坏调整，可带同格补给）。
## 多面军剧本（03）的投影给出 entries，每个整编方面军各占一行。
static func fill_front_rail_controls(host: Variant, view: Dictionary) -> void:
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var raw: Variant = options.get("frontRail", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return
	var data: Dictionary = raw
	var raw_entries: Variant = data.get("entries", [])
	var entries: Array = raw_entries if raw_entries is Array and not (raw_entries as Array).is_empty() else [data]
	var cap := float(data.get("railCapRemaining", -1.0))
	for raw_entry: Variant in entries:
		if not raw_entry is Dictionary:
			continue
		_front_rail_row(host, raw_entry, cap)


static func _front_rail_row(host: Variant, data: Dictionary, cap: float) -> void:
	var destinations: Array = data.get("destinations", []) if data.get("destinations") is Array else []
	if destinations.is_empty():
		return
	var head := str(data.get("from", ""))
	var status := "方面军铁路移动" if cap < 0.0 else "方面军铁路移动 · 余 %.1f RE" % cap
	if head != "":
		status += " · %s" % head
	var row: HBoxContainer = host.add_row(status)
	var labels: Array = []
	for raw_dest: Variant in destinations:
		if raw_dest is Dictionary:
			var dest: Dictionary = raw_dest
			labels.append("%s · %.1f RE" % [str(dest.get("hex", "")), float(dest.get("cost", 5.0))])
	if labels.is_empty():
		return
	var pick: OptionButton = host.add_options(row, labels)
	host.add_button(row, "铁运", func() -> void:
		if pick.selected < 0 or pick.selected >= destinations.size() or not destinations[pick.selected] is Dictionary:
			return
		host.send_action({"type": "front-hq-rail-move",
			"unitId": str(data.get("unitId", "")),
			"hex": str((destinations[pick.selected] as Dictionary).get("hex", "")),
			"takeSupply": false}))
	if bool(data.get("takeSupply", false)):
		host.add_button(row, "带补给铁运", func() -> void:
			if pick.selected < 0 or pick.selected >= destinations.size() or not destinations[pick.selected] is Dictionary:
				return
			host.send_action({"type": "front-hq-rail-move",
				"unitId": str(data.get("unitId", "")),
				"hex": str((destinations[pick.selected] as Dictionary).get("hex", "")),
				"takeSupply": true}))


## TFB §2.4e：轴心 Kampfgruppe 标记放置/回池与反应阶段掷骰、认领、2T。
static func fill_kampfgruppe_controls(host: Variant, view: Dictionary) -> void:
	if str(view.get("actor", "")) != "axis":
		return
	var options: Dictionary = view.get("standardOptions", {}) if view.get("standardOptions") is Dictionary else {}
	var kg: Variant = options.get("kampfgruppe", {})
	if not kg is Dictionary or (kg as Dictionary).is_empty():
		return
	var data: Dictionary = kg
	var entries: Array = data.get("entries", []) if data.get("entries") is Array else []
	for raw_entry: Variant in entries:
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var name := str(entry.get("name", ""))
		var state_text := str(entry.get("text", ""))
		if str(entry.get("state", "")) == "pool":
			var candidates: Array = entry.get("candidates", []) if entry.get("candidates") is Array else []
			var row: HBoxContainer = host.add_row("战斗群 %s · %s" % [name, state_text])
			if candidates.is_empty():
				continue
			var labels: Array = []
			for raw_candidate: Variant in candidates:
				if raw_candidate is Dictionary:
					labels.append(str((raw_candidate as Dictionary).get("label", "")))
			var pick: OptionButton = host.add_options(row, labels)
			host.add_button(row, "放置", func() -> void:
				if pick.selected < 0 or pick.selected >= candidates.size() or not candidates[pick.selected] is Dictionary:
					return
				host.send_action({"type": "place-kampfgruppe", "marker": name,
					"hex": str((candidates[pick.selected] as Dictionary).get("hex", ""))}))
			continue
		var placed_title := "战斗群 %s · %s" % [name, state_text]
		if bool(entry.get("claimed", false)):
			placed_title += " · 已认领"
		var placed_row: HBoxContainer = host.add_row(placed_title)
		if bool(entry.get("canClaim", false)):
			host.add_button(placed_row, "认领", func() -> void:
				host.send_action({"type": "claim-kampfgruppe", "marker": name}))
		if bool(entry.get("canRecall", false)):
			host.add_button(placed_row, "回池", func() -> void:
				host.send_action({"type": "recall-kampfgruppe", "marker": name}))
	if bool(data.get("canRoll", false)):
		var roll_row: HBoxContainer = host.add_row("战斗群反应")
		host.add_button(roll_row, "掷 KG 骰", func() -> void:
			host.send_action({"type": "roll-kampfgruppe"}))
	var reaction: Dictionary = data.get("reaction", {}) if data.get("reaction") is Dictionary else {}
	if not bool(reaction.get("rolled", false)):
		return
	var used: Array = reaction.get("used", []) if reaction.get("used") is Array else []
	var info: HBoxContainer = host.add_row("Kg 反应 骰 %d · 可用 %d · 已用 %d" % [int(reaction.get("die", 0)),
		int(reaction.get("quota", 0)), used.size()])
	if not bool(data.get("canSupply", false)):
		return
	var choices: Array = data.get("supplyChoices", []) if data.get("supplyChoices") is Array else []
	var labels: Array = []
	for raw_choice: Variant in choices:
		if raw_choice is Dictionary:
			labels.append(str((raw_choice as Dictionary).get("label", "")))
	if labels.is_empty():
		return
	var pick_supply: OptionButton = host.add_options(info, labels)
	host.add_button(info, "2T", func() -> void:
		_send_kg_supply(host, choices, pick_supply))


static func _send_kg_supply(host: Variant, choices: Array, pick: OptionButton) -> void:
	if pick.selected < 0 or pick.selected >= choices.size() or not choices[pick.selected] is Dictionary:
		return
	host.send_action({"type": "place-kampfgruppe-supply",
		"marker": str((choices[pick.selected] as Dictionary).get("name", ""))})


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
	var scenario_id := str(state.get("scenarioId", ""))
	var bases := _friendly_airbases(scenario_id, side)
	var pending: Array = state.get("airPending", []) if state.get("airPending") is Array else []
	if not bases.is_empty():
		for raw_plane: Variant in pending:
			if not raw_plane is Dictionary:
				continue
			var plane: Dictionary = raw_plane
			if str(plane.get("side", "")) != side:
				continue
			var title := "空军  %s%s" % [str(plane.get("ref", plane.get("id", ""))),
				"（减员）" if plane.get("reduced", false) == true else ""]
			var plane_row: HBoxContainer = host.add_row(title)
			var base_pick: OptionButton = host.add_options(plane_row, bases)
			host.add_button(plane_row, "部署", func() -> void:
				_send_place_aircraft(host, str(plane.get("id", "")), bases, base_pick))
			if not _offmap_airbase(scenario_id, side).is_empty():
				host.add_button(plane_row, "图外基地", func() -> void:
					for raw: Variant in state.get("airPending", []):
						if raw is Dictionary and str((raw as Dictionary).get("id", "")) == str(plane.get("id", "")):
							host.send_action({"type": "place-aircraft",
								"aircraftId": str(plane.get("id", "")), "hex": "@offmap"})
							return)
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


## 剧本是否给该方图外空军基地盒（只读取 runtime 布尔/标识，不写作品名）。
static func _offmap_airbase(scenario_id: String, side: String) -> Dictionary:
	if scenario_id.is_empty():
		return {}
	var parsed := JsonFile.read(ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not parsed.ok:
		return {}
	var runtime: Variant = parsed.value.document
	if not runtime is Dictionary:
		return {}
	var cfg: Variant = (runtime as Dictionary).get("offMapAirBase", {})
	if cfg is Dictionary and str((cfg as Dictionary).get("side", "")) == side \
			and str((cfg as Dictionary).get("box", "")) != "":
		return cfg
	var raw_list: Variant = (runtime as Dictionary).get("offMapAirBases", [])
	if raw_list is Array:
		for raw_cfg: Variant in (raw_list as Array):
			if raw_cfg is Dictionary and str((raw_cfg as Dictionary).get("side", "")) == side \
					and str((raw_cfg as Dictionary).get("box", "")) != "":
				return raw_cfg
	return {}


static func _send_place_aircraft(host: Variant, aircraft_id: String, bases: Array,
		pick: OptionButton) -> void:
	if pick.selected < 0 or pick.selected >= bases.size():
		return
	host.send_action({"type": "place-aircraft", "aircraftId": aircraft_id,
		"hex": str(bases[pick.selected])})


## 剧本初设里“任意空军基地”飞机的可选基地：只列本方印刷空军基地，不判规则。
static func _friendly_airbases(scenario_id: String, side: String) -> Array:
	if scenario_id.is_empty() or side not in ["axis", "soviet"]:
		return []
	var parsed := JsonFile.read(ROOT + "scenarios/%s/setup.json" % scenario_id)
	if not parsed.ok:
		return []
	var document: Variant = parsed.value.document
	if not document is Dictionary:
		return []
	var features: Dictionary = (document as Dictionary).get("features", {}) \
		if (document as Dictionary).get("features") is Dictionary else {}
	var keys: Array = ["%s_level3_air_bases" % side, "%s_level2_air_bases" % side,
		"%s_level1_air_bases" % side, "%s_air_strips" % side] \
		if side == "axis" else ["level3_air_bases", "level2_air_bases", "level1_air_bases", "air_strips"]
	var out: Array = []
	for key: String in keys:
		var rows: Variant = features.get(key, [])
		if not rows is Array:
			continue
		for raw_hex: Variant in (rows as Array):
			var hex := _canonical_hex_id(str(raw_hex))
			if hex != "" and not out.has(hex):
				out.append(hex)
	return out


static func _canonical_hex_id(hex: String) -> String:
	var parts := hex.split(".")
	if parts.size() != 2:
		return hex
	return "%s.%d" % [parts[0], int(parts[1])]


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
	## 02 起多图剧本：bounds.panels 列出全部用到地图，图上格全部入剧本范围。
	var panels: Array = bounds.get("panels", []) if bounds.get("panels", []) is Array else []
	## 03 勘误：边界外仍可玩的格（B8.15/B10.15/B20.15 等）与越界印刷补给源列入 runtime.extraPlayableHexes。
	var extra := {}
	var raw_extra: Variant = config.value.document.get("extraPlayableHexes", [])
	if raw_extra is Array:
		for item: Variant in (raw_extra as Array):
			extra[str(item)] = true
	var map_loaded := JsonFile.read(ROOT + "data/map.json")
	if not map_loaded.ok:
		return rows
	for raw: Variant in map_loaded.value.document.get("hexes", []):
		if not raw is Dictionary:
			continue
		var cell: Dictionary = raw
		if cell.get("on_map", false) != true:
			continue
		var in_bounds := false
		if not panels.is_empty():
			in_bounds = panels.has(str(cell.get("panel", "")))
		elif bounds.get("rects") is Array:
			for raw_rect: Variant in (bounds.get("rects") as Array):
				if not raw_rect is Dictionary:
					continue
				var rect: Dictionary = raw_rect
				if str(cell.get("panel", "")) == str(rect.get("map", "")) \
						and int(cell.get("col", -999)) >= int(rect.get("minCol", 0)) \
						and int(cell.get("col", 999)) <= int(rect.get("maxCol", 0)) \
						and int(cell.get("row", -999)) >= int(rect.get("minRow", 0)) \
						and int(cell.get("row", 999)) <= int(rect.get("maxRow", 0)):
					in_bounds = true
					break
		elif str(cell.get("panel", "")) == str(bounds.get("panel", "")):
			in_bounds = int(cell.get("col", 0)) >= int(bounds.get("minCol", 0)) \
				and int(cell.get("col", 0)) <= int(bounds.get("maxCol", 0)) \
				and int(cell.get("row", 0)) >= int(bounds.get("minRow", 0)) \
				and int(cell.get("row", 0)) <= int(bounds.get("maxRow", 0))
		if not in_bounds and not extra.has(str(cell.get("hex_id", ""))):
			continue
		var center: Variant = cell.get("center_px", [0, 0])
		if not center is Array or (center as Array).size() < 2:
			continue
		var terrain := str(cell.get("terrain", ""))
		rows.append({"id": str(cell.get("hex_id", "")), "x": float(center[0]), "y": float(center[1]),
			"terrain": terrain, "fill": terrain_fill(terrain), "city": str(cell.get("city_name", ""))})
	_scenario_cache[scenario_id] = rows
	return rows