extends RefCounted

## TFB 剧本提供初设、天气和专用到达。布设与阶段交接走通规。
const Opening := preload("res://works/tfb/runtime/opening.gd")
const Weather := preload("res://works/tfb/rules/weather.gd")
const Operations := preload("res://works/tfb/rules/operations.gd")
const Victory := preload("res://works/tfb/rules/victory.gd")
const Command := preload("res://works/tfb/rules/command.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Result := preload("res://scripts/core/result.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const PoolDraw := preload("res://scripts/rules/series/pool_draw.gd")
const Setup := preload("res://scripts/rules/series/setup_placement.gd")
const Counter := preload("res://scripts/data/counter_movement.gd")
const Movement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundMove := preload("res://scripts/rules/series/actions/ground_move_actions.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const SupplyPhase := preload("res://scripts/rules/series/supply_phase_state.gd")
const SupplyNetworkActions := preload("res://scripts/rules/series/actions/supply_network_actions.gd")
const Terrain := preload("res://works/tfb/rules/terrain.gd")
const StandardPhaseState := preload("res://scripts/rules/series/standard_phase_state.gd")
const StandardPhaseActions := preload("res://scripts/rules/series/standard_phase_actions.gd")
const BarrageActions := preload("res://scripts/rules/series/actions/barrage_actions.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const StandardProfiles := preload("res://scripts/rules/series/standard_profiles.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Partisans := preload("res://works/tfb/rules/partisans.gd")
const RearArea := preload("res://works/tfb/rules/rear_area.gd")
const Allies := preload("res://works/tfb/rules/allies.gd")
const Logistics := preload("res://works/tfb/rules/logistics.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")
const Trainbusting := preload("res://scripts/rules/series/trainbusting.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const HexControl := preload("res://scripts/rules/series/hex_control.gd")
const Fuel := preload("res://scripts/rules/series/fuel.gd")
const JansenFuel := preload("res://scripts/rules/series/jansen_fuel.gd")
const FrontBarrage := preload("res://works/tfb/rules/front_barrage.gd")
const RailActions := preload("res://scripts/rules/series/actions/rail_actions.gd")
const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const Kampfgruppe := preload("res://works/tfb/rules/kampfgruppe.gd")
const CombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const Reinforcements := preload("res://works/tfb/rules/reinforcements.gd")
const Airfield := preload("res://works/tfb/rules/airfield.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")


static func open(scenario_id: String, seed: int, series_options: Dictionary = {},
		optional_rules: Array = []) -> Dictionary:
	var config := JsonFile.read(Opening.ROOT + "scenarios/%s/runtime.json" % scenario_id)
	if not config.ok:
		return Result.failure("tfb:runtime-scenario", "该剧本的回合入口尚未装配")
	var opened := Opening.create(scenario_id, seed, {}, series_options, optional_rules)
	if not opened.ok:
		return opened
	var game: Dictionary = opened.value
	game["runtime"] = config.value.document
	var chart := JsonFile.read(Opening.ROOT + "data/movement-tec.json")
	if not chart.ok:
		return chart
	game["movementTec"] = chart.value.document.rows
	var mobility := JsonFile.read(Opening.ROOT + "data/mobility-overrides.json")
	if not mobility.ok:
		return mobility
	var front_mobility: Dictionary = mobility.value.document.front
	var state: Dictionary = game.record.state
	var date: String = state.date
	var preset: Dictionary = _weather_preset(game, date)
	var weather := Weather.resolve({"month": int(date.get_slice("-", 1)), "day": int(date.get_slice("-", 2))},
		Weather.initial_history(preset.ice), Callable(), preset)
	if not weather.ok:
		return weather
	state["weather"] = weather.value.weather
	state["weatherHistory"] = weather.value.state
	state["openingAlerts"] = game.data.setup.get("random_alerts", []).duplicate(true)
	state["openingAlertDraws"] = []
	var alerts := _alert_pool_counts(game.data.counters, state.units.values())
	if not alerts.ok:
		return alerts
	state["alertPools"] = alerts.value.pools
	state["alertDiePools"] = alerts.value.diePools
	state["alertCandidates"] = _pool_candidates(alerts.value.pools.get("pg_ag", {}))
	state["alertDraws"] = []
	state["alertDeadSeen"] = _dead_alert_ids(state)
	state["alertReturned"] = 0
	state["axisReinforcementConfig"] = game.runtime.get("axisReinforcement", {})
	state["axisReinforcement"] = {"turn": -1, "sp": 0, "alerts": 0, "draws": []}
	state["arrivalsPlaced"] = []
	state["markerPositions"] = _initial_marker_positions(game)
	## 03：苏军每回合可变补员（3 SP，可拆放到任意在 Trace 的集团军 HQ），投影层按此配置出按钮行。
	state["sovietArrival"] = game.runtime.get("sovietArrival", {}) \
		if game.runtime.get("sovietArrival", {}) is Dictionary else {}
	var fixed_alerts := _draw_fixed_alerts(state, game)
	if not fixed_alerts.ok:
		return fixed_alerts
	state["partisanTracks"] = {}
	state["trackTargets"] = {}
	state["partisanMarkers"] = []
	state["partisanActivity"] = {}
	state["frontBarrage"] = FrontBarrage.initial_ledger(game.runtime)
	state["dumps"] = {}
	state["replacements"] = {"soviet": {"pax": 0}}
	if int((game.runtime.get("axisReinforcement", {}) as Dictionary).get("pax", 0)) > 0:
		state.replacements["axis"] = {"pax": 0}
	state["arrivalGrants"] = []
	state["withdrawals"] = []
	for track: Dictionary in game.data.setup.features.get("partisan_tracks", []):
		var from := _hex(game, track.hex)
		state.partisanTracks[from] = _hex(game, str(track.get("points_to", "")))
		var targets: Array = game.data.board.neighbors.get(from, [])
		state.trackTargets[from] = targets.filter(
			func(to: String) -> bool: return _valid_track_edge(game, from, to))
	var on_map_sp: Dictionary = game.data.setup.supply.get("on_map_sp", {}) \
		if game.data.setup.supply.get("on_map_sp", {}) is Dictionary else {}
	for side: String in on_map_sp:
		for supply: Dictionary in on_map_sp[side]:
			_deposit(state, side, _hex(game, supply.hex), int(supply.sp) * 4)
	var initial_tokens: Array = game.runtime.get("initialTokens", []) \
		if game.runtime.get("initialTokens", []) is Array else []
	for supply: Dictionary in initial_tokens:
		_deposit(state, supply.side, _hex(game, supply.hex), int(supply.tokens))
	var based := _base_fixed_aircraft(game, state)
	if not based.ok:
		return based
	for id: String in state.units:
		var unit: Dictionary = state.units[id]
		var profile: Dictionary = game.data.counters[unit.ref].definition
		unit = Counter.ground(unit, profile)
		if profile.get("formation") != null and str(profile.get("formation", "")) != "":
			unit["formation"] = str(profile.get("formation", ""))
		if unit.mode == "combat" and not unit.reduced and front_mobility.has(unit.ref):
			unit.mobility = front_mobility[unit.ref]
		if Partisans.is_unit(unit, profile):
			unit["movementSupported"] = Partisans.active(unit, profile)
		elif profile.type == "Garrison":
			unit["movementSupported"] = false
		unit["combatSupplyFree"] = Partisans.is_unit(unit, profile)
		if _front_hq_refs(game).has(str(unit.ref)):
			var posture_row: Dictionary = _front_posture_row(game, str(unit.ref))
			if posture_row.is_empty():
				unit["posture"] = game.runtime.get("frontPosture", "")
				unit["turnsInPosture"] = int(game.runtime.get("frontPostureTurns", 0))
			else:
				unit["posture"] = str(posture_row.get("posture", "regrouping"))
				unit["turnsInPosture"] = int(posture_row.get("turns", 0))
		state.units[id] = unit
	_seed_hedgehogs(state, game)
	_apply_garrisons(state, game)
	_refresh_garrison_ready(state, game)
	_init_scenario_runtime_state(state, game)
	state["partisanRebuild"] = {"turn": -1, "phase": "", "side": "", "locked": {}}
	Partisans.enforce_state(state, func(piece: Dictionary) -> Dictionary: return _unit_profile(game, piece))
	var definitions := _standard_definitions(game)
	var profile_of := func(piece: Dictionary) -> Dictionary:
		return definitions.get(str(piece.get("ref", piece.get("definitionId", ""))), _unit_profile(game, piece))
	Allies.prepare_lithuanian_state(state, game.data.board, profile_of)
	var illegal_hungarian := _illegal_hungarian_setup(state, game, profile_of)
	if not illegal_hungarian.is_empty():
		return Result.failure("tfb:hungarian-area",
			"匈牙利地面单位不得放在限制区：%s" % ", ".join(illegal_hungarian))
	## 通规 §13.3h：开局可卸车节点控制权按印刷初设地面战斗单位前沿推导，可被 runtime 显式覆盖。
	state["control"] = HexControl.seed(game.data.board, _controlling_units(state.units),
		_detrainable_hexes(state, game), _initial_control(game))
	state["axisReinforcementHqs"] = _legal_reinforcement_hqs(state, "axis", game)
	state["vpBaseline"] = _vp_baseline(game, state)
	Kampfgruppe.initialize(state, game.data.setup)
	return Result.success(game)


## 剧本 7：方面军 HQ 虚拟锚点、受限单位、最后占领记录与逐 HQ 补员候选。
static func _init_scenario_runtime_state(state: Dictionary, game: Dictionary) -> void:
	var anchors: Array = []
	var raw_anchors: Variant = game.runtime.get("frontHqAnchors", [])
	if raw_anchors is Array:
		for raw: Variant in (raw_anchors as Array):
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var ref := str(row.get("ref", ""))
			if ref == "":
				continue
			anchors.append({"id": "front:%s" % ref, "ref": ref, "side": "soviet",
				"hex": _hex(game, str(row.get("hex", ""))),
				"posture": str(row.get("posture", "regrouping")),
				"turnsInPosture": int(row.get("turns", 0)), "anchor": true})
	state["frontHqAnchors"] = anchors
	var restricted: Array = []
	for raw_id: Variant in (state.get("units", {}) as Dictionary).keys():
		var unit: Variant = (state.get("units", {}) as Dictionary)[raw_id]
		if unit is Dictionary and bool((unit as Dictionary).get("restricted", false)):
			restricted.append(str(raw_id))
	restricted.sort()
	state["restrictedUnits"] = restricted
	state["restrictedReleased"] = restricted.is_empty()
	state["restrictedRelease"] = ""
	if str(game.runtime.get("victoryMode", "")) == "fighting-retreat":
		state["victoryLastOccupier"] = {}
		_update_victory_occupiers(state, game)
	if str((game.runtime.get("sovietArrival", {}) as Dictionary).get("at", "")) == "perHq":
		state["sovietPerHqHqs"] = _legal_soviet_per_hq(state, game)


## 剧本 7 城市「最后占领方」：只一方地面单位在格内时记为最后占领方；双方同在保持原记录。
static func _update_victory_occupiers(state: Dictionary, game: Dictionary) -> void:
	if str(game.runtime.get("victoryMode", "")) != "fighting-retreat":
		return
	var raw_cities: Variant = game.runtime.get("victoryCities", [])
	if not raw_cities is Array:
		return
	var last: Dictionary = state.get("victoryLastOccupier", {}) if state.get("victoryLastOccupier") is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw: Variant in (raw_cities as Array):
		if not raw is Dictionary:
			continue
		var hex := _hex(game, str((raw as Dictionary).get("hex", "")))
		var sides := {}
		for raw_unit: Variant in units.values():
			if raw_unit is Dictionary and str((raw_unit as Dictionary).get("hex", "")) == hex:
				var owner := str((raw_unit as Dictionary).get("side", ""))
				if owner in ["axis", "soviet"]:
					sides[owner] = true
		if sides.size() == 1:
			last[hex] = str(sides.keys()[0])
	state["victoryLastOccupier"] = last


## TFB §2.4a：初设环形工事直接进入通规盘面状态。
static func _seed_hedgehogs(state: Dictionary, game: Dictionary) -> void:
	var hedgehogs := {}
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	for pair: Array in [["axis_hogs_level2", "axis", 2], ["hogs_level2", "soviet", 2],
			["axis_hogs_level1", "axis", 1], ["hogs_level1", "soviet", 1]]:
		var rows: Variant = features.get(str(pair[0]), [])
		if not rows is Array:
			continue
		for raw_hex: Variant in (rows as Array):
			var hex := _hex(game, str(raw_hex))
			if not game.data.board.hexes.get(hex, {}).get("on_map", false):
				continue
			var prev: Variant = hedgehogs.get(hex, {})
			var level := int((prev as Dictionary).get("level", 0)) if prev is Dictionary else 0
			if int(pair[2]) > level:
				hedgehogs[hex] = {"level": int(pair[2]), "side": str(pair[1])}
	state["hedgehogs"] = hedgehogs
	state["hedgehogLedger"] = {}


## TFB §2.4a：activated garrison = 静态 + Level-1 Hedgehog（不可再升级）+ 固有 +2 Flak；
## inactive garrison 仅作标记，不提供战斗/AR/Flak/RE/ZOC。剧本在 features.active_garrisons 点名。
static func _apply_garrisons(state: Dictionary, game: Dictionary) -> void:
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	var active_hexes := {}
	var raw_active: Variant = features.get("active_garrisons", [])
	if raw_active is Array:
		for raw_hex: Variant in (raw_active as Array):
			active_hexes[_hex(game, str(raw_hex))] = true
	var hedgehogs: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
	for raw_id: Variant in state.units:
		var id := str(raw_id)
		var unit: Dictionary = state.units[raw_id]
		var wrapper: Dictionary = game.data.counters.get(str(unit.get("ref", "")), {})
		var profile: Dictionary = wrapper.get("definition", {}) if wrapper.get("definition") is Dictionary else {}
		if str(profile.get("type", "")) != "Garrison":
			continue
		var hex := str(unit.get("hex", ""))
		var active := active_hexes.has(hex)
		unit["garrison"] = true
		unit["garrisonActive"] = active
		if active:
			var prev: Variant = hedgehogs.get(hex, {})
			var level := int((prev as Dictionary).get("level", 0)) if prev is Dictionary else 0
			if level < 1:
				var owner := str(unit.get("side", "axis"))
				hedgehogs[hex] = {"level": 1, "side": owner, "garrison": true}
		else:
			unit["garrisonInactive"] = true
			unit["combat"] = false
			unit["attackCapable"] = false
			unit["combatSupplyFree"] = false
		state.units[id] = unit
	state["hedgehogs"] = hedgehogs


## TFB §2.4a：inactive Garrison 仅作城市格标记，敌单位进入该格即被消灭。
static func _sweep_inactive_garrisons(state: Dictionary) -> void:
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var dead: Array = state.get("deadPile", []) if state.get("deadPile") is Array else []
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		if unit.get("garrisonInactive", false) != true:
			continue
		var hex := str(unit.get("hex", ""))
		var enemy := "soviet" if str(unit.get("side", "")) == "axis" else "axis"
		for raw_other: Variant in units.values():
			if raw_other is Dictionary and str((raw_other as Dictionary).get("side", "")) == enemy \
					and str((raw_other as Dictionary).get("hex", "")) == hex:
				dead.append({"id": str(raw_id), "ref": str(unit.get("ref", "")),
					"side": str(unit.get("side", "")), "reason": "garrison-inactive-destroyed"})
				units.erase(raw_id)
				break
	state["deadPile"] = dead


## TFB §2.4a：苏军战斗单位进入城市任意格 2 格内时可激活未激活守备队。
static func _refresh_garrison_ready(state: Dictionary, game: Dictionary) -> void:
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var board: Dictionary = game.data.board
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var ready := {}
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if unit.get("garrisonInactive", false) != true:
			continue
		var hex := str(unit.get("hex", ""))
		var city_name := str((hexes.get(hex, {}) as Dictionary).get("city_name", "")) \
			if hexes.get(hex, {}) is Dictionary else ""
		var city_hexes: Array = []
		if city_name != "":
			for raw_city: Variant in hexes:
				var row: Variant = hexes[raw_city]
				if row is Dictionary and str((row as Dictionary).get("city_name", "")) == city_name:
					city_hexes.append(str(raw_city))
		if city_hexes.is_empty():
			city_hexes = [hex]
		var found := false
		for raw_other: Variant in units.values():
			var other: Dictionary = raw_other
			if str(other.get("side", "")) == str(unit.get("side", "")) \
					or other.get("combat", false) != true:
				continue
			var other_hex := str(other.get("hex", ""))
			if other_hex == "":
				continue
			for city_hex: Variant in city_hexes:
				if HexGrid.distance(other_hex, str(city_hex)) <= 2:
					found = true
					break
			if found:
				break
		ready[str(raw_id)] = found
	state["garrisonReady"] = ready


## TFB §2.4a：激活未激活守备队（可在苏军移动段中由轴心玩家发动）。
static func _apply_activate_garrison(state: Dictionary, action: Dictionary, game: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing" or bool(state.get("ended", false)) \
			or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:garrison", "当前不在对局中")
	var unit_id := str(action.get("unitId", action.get("id", "")))
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var unit: Variant = units.get(unit_id, null)
	if not unit is Dictionary or (unit as Dictionary).get("garrisonInactive", false) != true:
		return Result.failure("tfb:garrison", "该守备队不存在或已激活")
	_refresh_garrison_ready(state, game)
	var ready: Dictionary = state.get("garrisonReady", {}) if state.get("garrisonReady") is Dictionary else {}
	if ready.get(unit_id, false) != true:
		return Result.failure("tfb:garrison-range", "须有苏军战斗单位距城市任意格不超过 2 格才能激活")
	var piece: Dictionary = unit
	var hex := str(piece.get("hex", ""))
	piece["garrisonInactive"] = false
	piece["garrisonActive"] = true
	piece["garrison"] = true
	piece["combat"] = true
	piece["attackCapable"] = true
	(piece as Dictionary).erase("combatSupplyFree")
	units[unit_id] = piece
	state["units"] = units
	var hedgehogs: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
	hedgehogs[hex] = {"level": 1, "side": str(piece.get("side", "")), "garrison": true}
	state["hedgehogs"] = hedgehogs
	_refresh_garrison_ready(state, game)
	return Result.success(state)


## TFB §2.4e：轴心 Kampfgruppe 标记与反应阶段激活。
static func _apply_kampfgruppe(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var defs := _standard_definitions(game)
	var name := str(action.get("marker", action.get("name", "")))
	match str(action.type):
		Kampfgruppe.TYPE_PLACE:
			var raw_hex := _hex(game, str(action.get("hex", "")))
			return Kampfgruppe.place(state, side, name, raw_hex, defs, _in_play(game, raw_hex))
		Kampfgruppe.TYPE_RECALL:
			return Kampfgruppe.recall(state, side, name)
		Kampfgruppe.TYPE_ROLL:
			return Kampfgruppe.roll_reaction(state, side)
		Kampfgruppe.TYPE_CLAIM:
			return Kampfgruppe.claim(state, side, name, defs)
		Kampfgruppe.TYPE_SUPPLY:
			return Kampfgruppe.supply(state, side, defs, name)
	return Result.failure("tfb:kg-command", "未知的战斗群命令")


## 作品层 KG 控件数据：只读状态，所有规则判断仍由规则层给出布尔/列表。
static func _kampfgruppe_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if side != "axis" or not Kampfgruppe.has_markers(state):
		return {}
	var phase := str(state.get("cursor", {}).get("phase", ""))
	if phase not in [Phase.MOVEMENT, Phase.REACTION]:
		return {}
	var defs := _standard_definitions(game)
	var table := Kampfgruppe.markers(state)
	var names: Array = table.keys()
	names.sort()
	var candidate_hexes: Array = []
	if phase == Phase.MOVEMENT:
		var seen := {}
		for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
			if not raw_unit is Dictionary:
				continue
			var piece: Dictionary = raw_unit
			var hex := str(piece.get("hex", ""))
			if hex == "" or not _in_play(game, hex) or seen.has(hex):
				continue
			var definition: Dictionary = defs.get(str(piece.get("ref", "")), {})
			if Kampfgruppe.is_eligible(piece, definition):
				seen[hex] = true
		candidate_hexes = seen.keys()
		candidate_hexes.sort()
	var status := Kampfgruppe.status(state)
	var reaction: Dictionary = status.get("reaction", {}) if status.get("reaction") is Dictionary else {}
	var used: Array = reaction.get("used", []) if reaction.get("used") is Array else []
	var entries: Array = []
	for raw_name: Variant in names:
		var name := str(raw_name)
		var marker: Dictionary = table[raw_name] if table[raw_name] is Dictionary else {}
		var hex := str(marker.get("hex", ""))
		if hex == "":
			var candidates: Array = []
			if phase == Phase.MOVEMENT:
				for raw_hex: Variant in candidate_hexes:
					var candidate_hex := str(raw_hex)
					if Kampfgruppe.marker_at(state, candidate_hex) != "":
						continue
					var units := Kampfgruppe.annotated(Kampfgruppe.units_at(state, candidate_hex, defs), defs)
					var cap := Kampfgruppe.capacity(units, name)
					if not bool(cap.ok):
						continue
					candidates.append({"hex": candidate_hex,
						"label": "%s · %.1f/%.0f RE · %d 枚" % [candidate_hex,
							float(cap.baseRe), float(cap.limit), units.size()]})
			entries.append({"name": name, "state": "pool", "hex": "",
				"text": "池中 · 上限 %.0f RE + 连" % Kampfgruppe.re_limit(name),
				"candidates": candidates, "canRecall": false, "canClaim": false, "claimed": false})
		else:
			var units := Kampfgruppe.annotated(Kampfgruppe.units_at(state, hex, defs), defs)
			var cap := Kampfgruppe.capacity(units, name)
			var refs: Array = []
			for raw_unit: Variant in units:
				refs.append(str((raw_unit as Dictionary).get("ref", "")))
			entries.append({"name": name, "state": "placed", "hex": hex,
				"text": "%s · %.1f/%.0f+连 RE · %d 枚" % [hex, float(cap.baseRe),
					float(cap.limit), units.size()],
				"units": refs, "candidates": [],
				"canRecall": Kampfgruppe.can_recall(state, side, name).ok,
				"canClaim": Kampfgruppe.can_claim(state, side, name, defs).ok,
				"claimed": used.has(name)})
	var acted: Array = reaction.get("acted", []) if reaction.get("acted") is Array else []
	var supply_choices: Array = []
	for raw_name: Variant in acted:
		var name := str(raw_name)
		if not table.has(name):
			continue
		var marker: Dictionary = table[name] if table[name] is Dictionary else {}
		var hex := str(marker.get("hex", ""))
		if hex == "":
			continue
		supply_choices.append({"name": name, "hex": hex, "label": "%s @ %s" % [name, hex]})
	return {"phase": phase, "entries": entries,
		"reaction": {"rolled": not reaction.is_empty(), "die": int(reaction.get("die", 0)),
			"quota": int(reaction.get("quota", 0)), "used": used, "acted": acted,
			"supplied": reaction.get("supplyUsed", false) == true},
		"canRoll": phase == Phase.REACTION and reaction.is_empty(),
		"canSupply": phase == Phase.REACTION and Kampfgruppe.can_supply(state, side, defs).ok,
		"supplyChoices": supply_choices}


static func _illegal_hungarian_setup(state: Dictionary, game: Dictionary,
		profile_of: Callable) -> Array:
	var restricted := _hungarian_restricted(game)
	var bad: Array = []
	for raw_id: Variant in state.get("units", {}):
		var unit: Variant = state.units[raw_id]
		if not unit is Dictionary:
			continue
		var piece: Dictionary = unit
		var hex := str(piece.get("hex", ""))
		if hex == "":
			continue
		if Allies.placement_refusal(piece, profile_of.call(piece), hex, restricted):
			bad.append("%s@%s" % [str(piece.get("id", raw_id)), hex])
	bad.sort()
	return bad


static func _hungarian_restricted(game: Dictionary) -> Dictionary:
	if not game.has("_hungarianRestricted"):
		game["_hungarianRestricted"] = Allies.hungarian_restricted_hexes(game.data.board)
	return game["_hungarianRestricted"]


static func _base_fixed_aircraft(game: Dictionary, state: Dictionary) -> Dictionary:
	var facilities: Dictionary = game.data.setup.features
	var bases := {}
	for level: int in [1, 2, 3]:
		for side: String in ["axis", "soviet"]:
			var key := ("axis_" if side == "axis" else "") + "level%d_air_bases" % level
			for printed: String in facilities.get(key, []):
				bases[_hex(game, printed)] = {"side": side, "level": level}
	for side: String in ["axis", "soviet"]:
		var strip_key := "axis_air_strips" if side == "axis" else "air_strips"
		for printed: String in facilities.get(strip_key, []):
			bases[_hex(game, printed)] = {"side": side, "level": 0, "airstrip": true}
	var aircraft := {}
	for plane: Dictionary in state.aircraft.values():
		var based := Setup.base_aircraft(plane.side, plane, bases, aircraft, plane.hex)
		if not based.ok:
			return based
		aircraft[plane.id] = based.value
	state.aircraft = aircraft
	state["openingAirbases"] = bases
	return Result.success(null)


## TFB 4.2 Jansen：列出本阶段可按 1T 给整编队加油的编队与可达补给站。
static func _jansen_options(state: Dictionary, side: String, game: Dictionary) -> Array:
	if not JansenFuel.enabled(state) or not JansenFuel.window_open(state, side):
		return []
	var board: Dictionary = game.data.board
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var formations := {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) == "" or unit.get("moveMode") == true \
				or str(unit.get("mode", "")) == "move":
			continue
		var formation := str(unit.get("formation", ""))
		if formation != "":
			formations[formation] = true
	var formation_names: Array = formations.keys()
	formation_names.sort()
	var out: Array = []
	var network: Variant = _supply_network(state, side, game)
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	for raw_formation: Variant in formation_names:
		var formation := str(raw_formation)
		if JansenFuel.active_for(state, side, formation):
			continue
		if JansenFuel.recipients_of(state, side, formation).is_empty():
			continue
		var verdict := JansenFuel.validate(state, side, formation, board)
		if not verdict.get("ok", false):
			continue
		var members: Array = verdict.get("members", [])
		var need_fuel := false
		for raw_id: Variant in members:
			if Fuel.needs_fuel(units[str(raw_id)], side, state):
				need_fuel = true
				break
		if not need_fuel:
			continue
		var sources: Array = []
		for raw_dump_id: Variant in dumps:
			if not dumps[raw_dump_id] is Dictionary:
				continue
			var dump: Dictionary = dumps[raw_dump_id]
			if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) <= 0:
				continue
			var location := str(dump.get("location", "hex"))
			if location != "" and location != "hex":
				continue
			var dump_hex := str(dump.get("hex", ""))
			if dump_hex == "":
				continue
			var recipients: Array = []
			for raw_id: Variant in members:
				var member_id := str(raw_id)
				var member: Dictionary = units[member_id]
				if network != null and network.can_use_dump(str(member.get("hex", "")), dump_hex,
						"wheel", member_id, member):
					recipients.append(member_id)
			if recipients.is_empty():
				continue
			sources.append({"id": str(raw_dump_id), "hex": dump_hex,
				"tokens": int(dump.get("tokens", 0)), "recipients": recipients})
		if sources.is_empty():
			continue
		out.append({"formation": formation, "members": members, "sources": sources,
			"label": "%s · 1T" % formation})
	return out


## TFB §3.3：方面军姿态切换（苏方增援阶段；进攻→整编须在增援结束窗口，整编→进攻须在开始窗口）。
## 盘面引擎只有单一增援阶段，故把整个苏方增援段视作两个规定窗口的可操作区间。
static func _front_hq_refs(game: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = game.runtime.get("frontHqs", null)
	if raw is Array:
		for item: Variant in (raw as Array):
			if str(item) != "" and not out.has(str(item)):
				out.append(str(item))
		return out
	var single := str(game.runtime.get("frontHq", ""))
	if single != "":
		out.append(single)
	return out


## 剧本 02：每个方面军各有初设姿态与已持续回合数（runtime.frontPostures：ref → {posture, turns}）。
## 未配置时返回空字典，沿用单值 frontPosture/frontPostureTurns。
static func _front_posture_row(game: Dictionary, ref: String) -> Dictionary:
	var raw: Variant = game.runtime.get("frontPostures", {})
	if not raw is Dictionary:
		return {}
	var row: Variant = (raw as Dictionary).get(ref, {})
	return row if row is Dictionary else {}


## 剧本 02：四面方面军同场、姿态不一，是否整编按「最近方面军 HQ」近似归属（方案文档记遗留）。
static func _front_postures_individual(runtime: Dictionary) -> bool:
	return runtime.get("frontPostures", {}) is Dictionary and not (runtime.get("frontPostures", {}) as Dictionary).is_empty()


static func _nearest_front_regrouping(unit_hex: String, fronts: Array) -> bool:
	var best := -1
	var posture := ""
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var fhex := str(row.get("hex", ""))
		if fhex == "":
			continue
		var dist := HexGrid.distance(fhex, unit_hex)
		var row_posture := str(row.get("posture", ""))
		if best < 0 or dist < best or (dist == best and row_posture == "regrouping" and posture != "regrouping"):
			best = dist
			posture = row_posture
	return posture == "regrouping"


## 在盘方面军 HQ 单位（按 frontHq/frontHqs 顺序）；03 起剧本可同时有两个方面军。
static func _front_hq_units(state: Dictionary, game: Dictionary) -> Array:
	var refs := _front_hq_refs(game)
	var out: Array = []
	var anchors: Array = state.get("frontHqAnchors", []) if state.get("frontHqAnchors") is Array else []
	for ref: Variant in refs:
		var found := false
		for raw: Variant in (state.get("units", {}) as Dictionary).values():
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == str(ref) \
					and str((raw as Dictionary).get("hex", "")) != "":
				out.append(raw)
				found = true
				break
		if found:
			continue
		for raw: Variant in anchors:
			if raw is Dictionary and str((raw as Dictionary).get("ref", "")) == str(ref) \
					and str((raw as Dictionary).get("hex", "")) != "":
				out.append(raw)
				break
	return out


static func _front_hq_unit(state: Dictionary, game: Dictionary) -> Dictionary:
	var rows := _front_hq_units(state, game)
	return rows[0] if not rows.is_empty() else {}


## TFB §3.2b/§3.3c-D：方面军配属航空集团军（剧本数据列出空军算子名前缀）。
static func _front_air_armies(game: Dictionary) -> Array:
	var raw: Variant = game.runtime.get("frontAirArmies", null)
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if str(item) != "":
				out.append(str(item))
		return out
	var single := str(game.runtime.get("frontAirArmy", ""))
	if single != "":
		out.append(single)
	return out


## TFB §3.3b：方面军边界（剧本给出边界格清单时按清单，单方面军短剧本默认全盘面）。
static func _front_boundary_hexes(game: Dictionary) -> Dictionary:
	var out := {}
	var raw: Variant = game.runtime.get("frontBoundaryHexes", null)
	if raw is Array:
		for item: Variant in (raw as Array):
			var hex := _hex(game, str(item))
			if _in_play(game, hex):
				out[hex] = true
	return out


## TFB §3.3b：在盘且位于方面军边界内的集团军 HQ（Front HQ 不算集团军 HQ）。
static func _front_army_hqs(state: Dictionary, game: Dictionary, boundary: Dictionary) -> Array:
	var rows: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "soviet":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not _in_play(game, hex):
			continue
		if not boundary.is_empty() and not boundary.has(hex):
			continue
		if str(_unit_profile(game, unit).get("type", "")) == "Army":
			rows.append(unit)
	return rows


## TFB §3.3d：整编方面军 B 项条件——在方面军边界内，且能从边界内的集团军 HQ 取得追溯补给。
## 满足时获得：防御战斗补给免费、防御主位 AR +1、进攻主位 AR −2、不得炮击。
static func _front_covered(unit: Dictionary,
		network: Variant, army_hqs: Array, boundary: Dictionary) -> bool:
	if str(unit.get("side", "")) != "soviet":
		return false
	var hex := str(unit.get("hex", ""))
	if hex == "":
		return false
	if not boundary.is_empty() and not boundary.has(hex):
		return false
	if network == null:
		return false
	var ids := {}
	for raw_hq: Variant in army_hqs:
		if raw_hq is Dictionary:
			ids[str((raw_hq as Dictionary).get("id", ""))] = true
	if ids.is_empty():
		return false
	## “能从界内集团军 HQ 取得追溯补给”：HQ 自身可追溯（或 3.3a-E 自给）且投送到该格；
	## boundary Army HQ 是否在 Front 指挥半径内由补给网络里的 selfContained 处理，不在此过滤。
	for raw_option: Variant in network.trace(hex, "wheel", unit):
		if raw_option is Dictionary \
				and ids.has(str((raw_option as Dictionary).get("headquarters", ""))):
			return true
	return false


## 只改双方主位各一条：整编守方主位 +1，整编攻方主位 −2；与游击队 Security/Police +3 累加。
static func _combat_modifier(setup: Dictionary, game: Dictionary) -> int:
	var drm := _partisan_combat_modifier(setup, game)
	var attacker_lead := str(setup.get("attackerLead", ""))
	var defender_lead := str(setup.get("defenderLead", ""))
	for raw: Variant in setup.get("defenders", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == defender_lead \
				and bool((raw as Dictionary).get("regroupingCovered", false)):
			drm += 1
			break
	for raw: Variant in setup.get("attackers", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == attacker_lead \
				and bool((raw as Dictionary).get("regroupingCovered", false)):
			drm -= 2
			break
	return drm


## TFB §3.3d：整编方面军每回合攻击补给上限 2 SP（8T），只统计参战的整编覆盖单位。
static func _front_attack_supply_check(state: Dictionary, side: String, action: Dictionary,
		ctx: Dictionary, game: Dictionary) -> Dictionary:
	if side != "soviet" or str(action.get("type", "")) not in ["combat-roll", "overrun-roll"]:
		return {"applicable": false}
	var fronts := _front_hq_units(state, game)
	var any_regrouping := fronts.any(
		func(row: Variant) -> bool: return str((row as Dictionary).get("posture", "")) == "regrouping")
	if fronts.is_empty() or not any_regrouping:
		return {"applicable": false}
	var raw_ids: Variant = action.get("ids", action.get("attackers", []))
	if not raw_ids is Array:
		return {"applicable": false}
	var units: Dictionary = ctx.get("state", {}).get("units", {}) if ctx.get("state", {}) is Dictionary else {}
	var internal_raw: Variant = action.get("attackInternal", [])
	var internal: Array = internal_raw if internal_raw is Array else []
	var covered := false
	var cost := 0
	for raw_id: Variant in (raw_ids as Array):
		var id := str(raw_id)
		var row: Variant = units.get(id, {})
		if not row is Dictionary:
			continue
		var unit: Dictionary = row
		if bool(unit.get("regroupingCovered", false)):
			covered = true
			if id not in internal:
				cost += CombatSupply.attack_supply_cost(unit)
	if not covered:
		return {"applicable": false}
	var turn := int(state.get("turn", 1))
	var ledger: Variant = state.get("frontAttackSupply", {})
	var used := 0
	if ledger is Dictionary and int((ledger as Dictionary).get("turn", -1)) == turn:
		used = int((ledger as Dictionary).get("used", 0))
	return {"applicable": true, "ok": used + cost <= 8, "cost": cost, "used": used, "turn": turn}


static func _apply_front_posture(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var fronts := _front_hq_units(state, game).filter(
		func(row: Variant) -> bool: return row is Dictionary and (row as Dictionary).has("posture"))
	var unit: Dictionary = {}
	var wanted_id := str(action.get("unitId", ""))
	if wanted_id != "":
		for raw: Variant in fronts:
			if str((raw as Dictionary).get("id", "")) == wanted_id \
					or str((raw as Dictionary).get("ref", "")) == wanted_id:
				unit = raw
				break
	elif fronts.size() == 1:
		unit = fronts[0]
	elif fronts.size() > 1:
		return Result.failure("tfb:front-posture-unit", "本剧本有多个方面军，须用 unitId 指定方面军司令部")
	if unit.is_empty() or not unit.has("posture"):
		return Result.failure("tfb:front-posture", "本剧本没有方面军司令部姿态")
	var target := str(action.get("posture", action.get("target", "")))
	var current := str(unit.get("posture", ""))
	var other_offensive := 0
	for raw: Variant in _front_hq_units(state, game):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) != str(unit.get("id", "")) \
				and str((raw as Dictionary).get("posture", "")) == "offensive":
			other_offensive += 1
	var facts := {
		"side": side, "phase": str(state.cursor.get("phase", "")), "target": target,
		"current": current, "completedTurns": int(unit.get("turnsInPosture", 0)),
		"date": str(state.get("date", "")),
		"window": "start" if target == "offensive" else "end",
		"eventLimitAdjustment": 0, "otherOffensive": other_offensive,
	}
	var limit_from := str(game.runtime.get("postureDateLimit", ""))
	var checked := Command.posture(facts, limit_from)
	if not checked.ok:
		return checked
	unit["posture"] = str(checked.value.posture)
	unit["turnsInPosture"] = int(checked.value.completedTurns)
	return Result.success(state)


## TFB §3.4：方面军炮兵弹幕标记的运行上下文（集团军 HQ 须配属且在方面军指挥半径内）。
static func _front_barrage_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var base := _standard_context(state, side, game)
	var board: Dictionary = game.data.board
	var front_hq := _front_hq_unit(state, game)
	var boundary := _front_boundary_hexes(game)
	var radius := int(_unit_profile(game, front_hq).get("command_radius", 0)) if not front_hq.is_empty() else 0
	var front_hex := str(front_hq.get("hex", ""))
	var army_hqs: Array = []
	if not front_hq.is_empty() and front_hex != "":
		for raw_hq: Variant in _front_army_hqs(state, game, boundary):
			if not raw_hq is Dictionary:
				continue
			var hq: Dictionary = raw_hq
			var hex := str(hq.get("hex", ""))
			if hex == "" or (radius > 0 and HexGrid.distance(front_hex, hex) > radius):
				continue
			var prow := _hq_throw_range(_unit_profile(game, hq), str(hq.get("mode", "combat")))
			if prow > 0:
				army_hqs.append({"id": str(hq.get("id", "")), "hex": hex, "throwRange": prow})
	var normalize := func(unit: Dictionary) -> Dictionary:
		return _supply_unit(game, str(unit.get("id", "")), unit)
	var stats_cb: Variant = base.get("unitStats", null)
	var stats := func(unit: Dictionary) -> Dictionary:
		if stats_cb is Callable and (stats_cb as Callable).is_valid():
			var row: Variant = (stats_cb as Callable).call(_supply_unit(game, str(unit.get("id", "")), unit))
			if row is Dictionary:
				return row
		return {}
	return {
		"board": base.get("board", {"neighbors": board.neighbors, "cells": board.hexes}),
		"unitStats": stats,
		"normalizeUnit": normalize,
		"barrageTable": base.get("barrageTable", null),
		"frontPosture": str(front_hq.get("posture", "offensive")),
		"armyHqs": army_hqs,
		"artilleryFactors": false,
	}


static func _front_barrage_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if not FrontBarrage.is_available(state):
		return {}
	var ctx := _front_barrage_context(state, side, game)
	var ledger: Dictionary = state.get("frontBarrage", {}) if state.get("frontBarrage") is Dictionary else {}
	var placement: Array = FrontBarrage.placement_hexes(state, side, ctx)
	var used_units: Array = ledger.get("usedUnits", []) if ledger.get("usedUnits") is Array else []
	var used_re: Dictionary = ledger.get("usedRe", {}) if ledger.get("usedRe") is Dictionary else {}
	var batteries: Array = []
	if side == "soviet":
		for raw: Variant in (state.get("units", {}) as Dictionary).values():
			if not raw is Dictionary:
				continue
			var unit: Dictionary = raw
			if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "" \
					or not bool(unit.get("combat", false)) \
					or str(unit.get("mode", "combat")) != "combat" \
					or bool(unit.get("moveMode", false)):
				continue
			var id := str(unit.get("id", ""))
			var stats: Dictionary = ctx.unitStats.call(unit)
			if float(stats.get("barrage", 0.0)) <= 0.0 \
					or (stats.has("canBarrage") and not bool(stats.get("canBarrage", true))):
				continue
			var independent: bool = unit.get("independentRe", false) == true \
				or stats.get("independentRe", false) == true
			var remaining := int(unit.get("steps", stats.get("remainingSteps", 1))) if independent else 1
			var prior := int(used_re.get(id, 1 if id in used_units else 0))
			if prior >= remaining:
				continue
			var suffix := " RE %d/%d" % [remaining - prior, remaining] if independent else ""
			batteries.append({"id": id,
				"label": "%s · %s · 轰炸 %s 射程 %d%s" % [str(unit.get("hex", "")),
					str(unit.get("name", unit.get("ref", ""))), str(stats.get("barrage", 0.0)),
					int(stats.get("range", 0)), suffix]})
	var targets: Array = []
	var placed := str(ledger.get("placedHex", ""))
	var fired: Array = ledger.get("firedTargets", []) if ledger.get("firedTargets") is Array else []
	if placed != "" and fired.size() < FrontBarrage.MAX_VOLLEY_TARGETS:
		for candidate: String in [placed] + (game.data.board.neighbors.get(placed, []) as Array):
			var next := str(candidate)
			if next != "" and not (next in targets) and not (next in fired):
				targets.append(next)
		targets.sort()
	return {
		"available": true,
		"ready": bool(ledger.get("ready", false)),
		"placedHex": placed,
		"readyTurn": int(ledger.get("readyTurn", 1)),
		"usedUnits": used_units,
		"usedRe": used_re,
		"firedTargets": fired,
		"placementHexes": placement,
		"batteries": batteries,
		"targets": targets,
	}


## TFB §3.3d-A：整编方面军 HQ 铁路移动的动作上下文（共享 RailActions 只做线路/ZOC 校验）。
static func _front_rail_action_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var board: Dictionary = game.data.board
	var in_play := {}
	for raw_hex: Variant in (board.get("hexes", {}) as Dictionary).keys():
		if bool((board.hexes[raw_hex] as Dictionary).get("on_map", false)):
			in_play[str(raw_hex)] = true
	var edge_of := func(a: String, b: String) -> Dictionary:
		var edge := Topology.edge(board, a, b)
		if edge.is_empty() or not _edge_line_open(board, a, b, "rail_present"):
			return {}
		return {"rail": true, "gauge": "broad", "multiTrack": str(edge.get("rail_class", "")) == "double"}
	var flat := state.duplicate(false)
	flat["phase"] = str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	flat["phasing"] = str((state.get("cursor", {}) as Dictionary).get("phasing", ""))
	flat["pending"] = state.get("pending", {}) if state.get("pending") is Dictionary else {}
	return {"state": flat,
		"board": {"area": in_play, "neighbors": board.neighbors, "cells": board.hexes, "edgeOf": edge_of},
		"isDetrainable": func(hex: String) -> bool: return _detrainable_hex(state, game, hex),
		"railGaugeBySide": {"axis": "standard", "soviet": "broad"},
		"normalizeHex": func(raw: String) -> String: return _hex(game, raw)}


static func _front_rail_sources(game: Dictionary, state: Variant = null) -> Array:
	return _source_hexes(game, "soviet", state)


## 在追溯补给中的轴心战斗单位格（仅靠 Kessel HQ 取得追溯者除外，§3.3d-A）。
static func _axis_intrace_combat_hexes(state: Dictionary, game: Dictionary) -> Array:
	var network: Variant = _supply_network(state, "axis", game)
	if network == null:
		return []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var out: Array = []
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) == "":
			continue
		if not bool(_supply_unit(game, str(unit.get("id", "")), unit).get("combat", false)):
			continue
		var traced: Variant = network.trace(str(unit.hex), str(unit.get("mobility", "leg")), unit)
		var non_kessel := false
		if traced is Array:
			for raw_option: Variant in traced:
				if not raw_option is Dictionary:
					continue
				var hq_id := str((raw_option as Dictionary).get("headquarters", ""))
				if hq_id == "":
					non_kessel = true
					break
				var hq: Dictionary = units.get(hq_id, {}) if units.get(hq_id) is Dictionary else {}
				if _unit_profile(game, hq).get("kessel") != true:
					non_kessel = true
					break
		if non_kessel and not (str(unit.hex) in out):
			out.append(str(unit.hex))
	return out


static func _front_rail_cap_remaining(state: Dictionary) -> float:
	var cap: Variant = state.get("railCapRemaining", null)
	if cap is Dictionary and (cap as Dictionary).has("soviet"):
		return float((cap as Dictionary).get("soviet", 0.0))
	var full: Variant = state.get("railCap", null)
	if full is Dictionary and (full as Dictionary).has("soviet"):
		return float((full as Dictionary).get("soviet", 0.0))
	return -1.0


static func _has_supply_at(state: Dictionary, side: String, hex: String) -> bool:
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	for raw: Variant in dumps.values():
		if not raw is Dictionary:
			continue
		var dump: Dictionary = raw
		if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) <= 0:
			continue
		var location := str(dump.get("location", "hex"))
		if (location == "" or location == "hex") and str(dump.get("hex", "")) == hex:
			return true
	return false


## TFB §3.3d-A：候选终点须苏轨连通、距其他方面军 HQ > 15 格、距在追溯轴心战斗单位 > 5 格，
## 且共享 RailActions 路线无阻断；费用 5 RE 经复线与 Trainbusting 正常调整。
static func _front_rail_destinations(state: Dictionary, side: String, game: Dictionary,
		unit_override: Dictionary = {}) -> Array:
	var unit: Dictionary = unit_override if not unit_override.is_empty() else _front_hq_unit(state, game)
	if unit.is_empty() or side != "soviet" or str(unit.get("posture", "")) != "regrouping":
		return []
	if state.get("kind") != "playing" or str(state.get("outcome", "")) != "":
		return []
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if str(cursor.get("phase", "")) != Phase.MOVEMENT or str(cursor.get("phasing", "")) != "soviet":
		return []
	if not bool(unit.get("combat", false)) and str(unit.get("hex", "")) == "":
		return []
	var board: Dictionary = game.data.board
	var start := str(unit.get("hex", ""))
	if start == "" or not _in_play(game, start):
		return []
	var rail_hexes: Dictionary = _rail_reachable(game, board, _front_rail_sources(game, state))
	var ctx := _front_rail_action_context(state, side, game)
	ctx["isDetrainable"] = func(hex: String) -> bool:
		return rail_hexes.has(hex) or _detrainable_hex(state, game, hex)
	var other_fronts: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var other: Dictionary = raw
		if str(other.get("id", "")) == str(unit.get("id", "")) or str(other.get("side", "")) != "soviet" \
				or str(other.get("hex", "")) == "":
			continue
		if str(_unit_profile(game, other).get("type", "")) == "Front":
			other_fronts.append(str(other.hex))
	var axis_hexes: Array = _axis_intrace_combat_hexes(state, game)
	var cap := _front_rail_cap_remaining(state)
	var destinations: Array = []
	for raw_dest: Variant in rail_hexes.keys():
		var dest := str(raw_dest)
		if dest == start or not _in_play(game, dest):
			continue
		var too_close_front := false
		for front_hex: String in other_fronts:
			if HexGrid.distance(dest, front_hex) <= 15:
				too_close_front = true
				break
		if too_close_front:
			continue
		var too_close_axis := false
		for axis_hex: String in axis_hexes:
			if HexGrid.distance(dest, axis_hex) <= 5:
				too_close_axis = true
				break
		if too_close_axis:
			continue
		var routed := RailActions.plan_route(ctx, str(unit.get("id", "")), dest)
		if not routed.ok:
			continue
		var path: Array = routed.value.path
		var multitrack := true
		var trainbusting := false
		for index in range(1, path.size()):
			var from_hex := str(path[index - 1])
			var to_hex := str(path[index])
			var edge := Topology.edge(board, from_hex, to_hex)
			multitrack = multitrack and str(edge.get("rail_class", "")) == "double"
			if Trainbusting.in_zone(state.get("partisanMarkers", []), "soviet", to_hex,
					board.neighbors, "rail"):
				trainbusting = true
		var cost := 5.0 * RailTransport.capacity_factor(trainbusting, multitrack)
		if cap >= 0.0 and cost > cap + 0.0001:
			continue
		destinations.append({"hex": dest, "cost": cost, "path": path,
			"multiTrack": multitrack, "trainbusting": trainbusting})
	destinations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("hex", "")) < str(b.get("hex", "")))
	return destinations


static func _front_rail_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if side != "soviet" or state.get("kind") != "playing":
		return {}
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if str(cursor.get("phase", "")) != Phase.MOVEMENT or str(cursor.get("phasing", "")) != "soviet":
		return {}
	var entries: Array = []
	for raw_front: Variant in _front_hq_units(state, game):
		var unit: Dictionary = raw_front
		if str(unit.get("posture", "")) != "regrouping":
			continue
		var destinations := _front_rail_destinations(state, side, game, unit)
		entries.append({"unitId": str(unit.get("id", "")), "from": str(unit.get("hex", "")),
			"posture": str(unit.get("posture", "")), "destinations": destinations,
			"takeSupply": _has_supply_at(state, side, str(unit.get("hex", "")))})
	if entries.is_empty():
		return {}
	var first: Dictionary = entries[0]
	var out := {"available": true, "unitId": str(first.unitId), "from": str(first.from),
		"posture": str(first.posture), "destinations": first.destinations,
		"takeSupply": bool(first.takeSupply), "railCapRemaining": _front_rail_cap_remaining(state)}
	if entries.size() > 1:
		out["entries"] = entries
	return out


static func _front_rail_front(state: Dictionary, _options: Dictionary, action: Dictionary,
		game: Dictionary) -> Dictionary:
	## 单方面军剧本可省略 unitId；多面军剧本（03）必须由调用方指定，不得默认取第一张卡。
	var wanted := str(action.get("unitId", ""))
	var candidates := {}
	for raw: Variant in _front_hq_units(state, game):
		if raw is Dictionary and str((raw as Dictionary).get("posture", "")) == "regrouping":
			candidates[str((raw as Dictionary).get("id", ""))] = raw
	if wanted != "":
		return candidates.get(wanted, {})
	if candidates.size() == 1:
		return candidates.values()[0]
	return {}


static func _apply_front_hq_rail(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var options := _front_rail_options(state, side, game)
	if options.is_empty():
		return Result.failure("tfb:front-rail-window", "方面军 HQ 只能在苏方移动阶段整编姿态铁运")
	var unit := _front_rail_front(state, options, action, game)
	if unit.is_empty():
		return Result.failure("tfb:front-rail-unit", "本剧本没有整编中的方面军司令部（剧本有多个整编方面军时须指定 unitId）")
	var target := _hex(game, str(action.get("hex", action.get("target", ""))))
	var destinations: Array = _front_rail_destinations(state, side, game, unit)
	var chosen: Dictionary = {}
	for raw: Variant in destinations:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target:
			chosen = raw
			break
	if chosen.is_empty():
		return Result.failure("tfb:front-rail-dest",
			"整编方面军只能铁运到连通苏轨且距其他方面军 > 15 格、距在追溯轴心战斗单位 > 5 格的格")
	var from_hex := str(unit.get("hex", ""))
	var take_supply := bool(action.get("takeSupply", false)) and _has_supply_at(state, side, from_hex)
	unit["hex"] = target
	unit["railMovedTurn"] = int(state.get("turn", 1))
	if take_supply:
		var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
		var moved_tokens := 0
		var moved_ids: Array = []
		for raw_id: Variant in dumps.keys():
			var dump: Variant = dumps[raw_id]
			if not dump is Dictionary:
				continue
			var row: Dictionary = dump
			if str(row.get("side", "")) != side or int(row.get("tokens", 0)) <= 0:
				continue
			var location := str(row.get("location", "hex"))
			if (location == "" or location == "hex") and str(row.get("hex", "")) == from_hex:
				moved_tokens += int(row.get("tokens", 0))
				moved_ids.append(raw_id)
		if moved_tokens > 0:
			for raw_id: Variant in moved_ids:
				(dumps as Dictionary).erase(raw_id)
			_deposit(state, side, target, moved_tokens)
	var cap: Variant = state.get("railCapRemaining", null)
	if not (cap is Dictionary):
		var full: Variant = state.get("railCap", null)
		if full is Dictionary and (full as Dictionary).has("soviet"):
			cap = {"soviet": float((full as Dictionary).get("soviet", 0.0))}
			state["railCapRemaining"] = cap
	if cap is Dictionary and (cap as Dictionary).has("soviet"):
		(cap as Dictionary)["soviet"] = maxf(0.0,
			float((cap as Dictionary).get("soviet", 0.0)) - float(chosen.get("cost", 5.0)))
	state["frontRailLast"] = {"from": from_hex, "to": target, "cost": float(chosen.get("cost", 5.0)),
		"takeSupply": take_supply, "path": chosen.get("path", [])}
	return Result.success(state)

static func _apply_front_barrage(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if not FrontBarrage.is_available(state):
		return Result.failure("tfb:front-barrage", "本剧本没有可用的方面军炮兵弹幕标记")
	var ctx := _front_barrage_context(state, side, game)
	var outcome := Result.success({})
	match str(action.get("type", "")):
		"front-barrage-place":
			outcome = FrontBarrage.place(state, side,
				_hex(game, str(action.get("hex", action.get("target", "")))), ctx)
		"front-barrage-volley":
			var raw_ids: Variant = action.get("unitIds", action.get("ids", []))
			var ids: Array = raw_ids if raw_ids is Array else []
			outcome = FrontBarrage.volley(state, side, ids,
				_hex(game, str(action.get("hex", action.get("target", "")))), ctx)
		"front-barrage-end":
			outcome = FrontBarrage.spend(state, side)
		_:
			return Result.failure("tfb:front-barrage", "未知方面军炮兵弹幕命令")
	if not outcome.ok:
		return outcome
	var payload: Dictionary = outcome.value if outcome.value is Dictionary else {}
	if payload.get("patch") is Dictionary:
		ActionSupport.apply_patch_to_work(state, payload["patch"])
	if payload.get("report") is Dictionary:
		state["frontBarrageLast"] = payload["report"]
	return Result.success(state)


static func _spend_front_barrage_if_placed(state: Dictionary, side: String) -> Dictionary:
	if side != "soviet" or not FrontBarrage.is_available(state):
		return Result.success(state)
	var ledger: Variant = state.get("frontBarrage", {})
	if not (ledger is Dictionary) or str((ledger as Dictionary).get("placedHex", "")) == "":
		return Result.success(state)
	var spent := FrontBarrage.spend(state, side)
	if not spent.ok:
		return spent
	ActionSupport.apply_patch_to_work(state, spent.value.get("patch", {}))
	return Result.success(state)


static func _apply_jansen_fuel(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	if state.kind != "playing":
		return Result.failure("tfb:command", "当前窗口不能执行该命令")
	var formation := str(action.get("formation", ""))
	var verdict := JansenFuel.validate(state, side, formation, game.data.board)
	if not verdict.get("ok", false):
		return Result.failure(_jansen_error_code(verdict),
			str(verdict.get("message", "Jansen 加油校验失败")))
	var source_id := str(action.get("source", action.get("dumpId", "")))
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	if not dumps.has(source_id) or not dumps[source_id] is Dictionary:
		return Result.failure("tfb:jansen-source", "该来源无法向所选编队供油")
	var dump: Dictionary = dumps[source_id]
	var location := str(dump.get("location", "hex"))
	if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) < JansenFuel.COST_TOKENS \
			or (location != "" and location != "hex") or str(dump.get("hex", "")) == "":
		return Result.failure("tfb:jansen-source", "该来源无法向所选编队供油")
	var network: Variant = _supply_network(state, side, game)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var recipients: Array = []
	for raw_id: Variant in verdict.get("members", []):
		var member_id := str(raw_id)
		var member: Dictionary = units.get(member_id, {})
		if member.is_empty():
			continue
		if network != null and network.can_use_dump(str(member.get("hex", "")), str(dump.get("hex", "")),
				"wheel", member_id, member):
			recipients.append(member_id)
	if recipients.is_empty():
		return Result.failure("tfb:jansen-source", "该补给站不在编队成员的拖取或投送范围")
	dump["tokens"] = int(dump.get("tokens", 0)) - JansenFuel.COST_TOKENS
	var phase_key := Fuel.phase_key(state)
	for raw_id: Variant in recipients:
		var member_id := str(raw_id)
		var member: Dictionary = units[member_id]
		member["fueled"] = true
		member["fueledPhase"] = phase_key
	JansenFuel.mark(state, side, formation, recipients)
	return Result.success(state)


static func _jansen_error_code(verdict: Dictionary) -> String:
	match str(verdict.get("reason", "")):
		"disabled":
			return "tfb:jansen-disabled"
		"window":
			return "tfb:jansen-window"
		"formation":
			return "tfb:jansen-formation"
		"active":
			return "tfb:jansen-active"
		"enemy_adjacent":
			return "tfb:jansen-enemy-adjacent"
	return str(verdict.get("errorCode", "tfb:jansen"))


static func standard_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return {}
	var ctx := _standard_context(state, side, game)
	var options: Dictionary = StandardPhaseActions.options(ctx.state, side, ctx)
	## §3.7c：游击队只能处于 Combat 或 DG Mode，不能翻到移动面或走预备释放。
	for key: String in ["flips", "reserveReleases"]:
		var rows: Variant = options.get(key, [])
		if rows is Array:
			options[key] = (rows as Array).filter(func(row: Variant) -> bool:
				if not row is Dictionary:
					return true
				var uid := str((row as Dictionary).get("unitId", ""))
				var piece: Dictionary = (state.get("units", {}) as Dictionary).get(uid, {})
				return not Partisans.is_unit(piece, _unit_profile(game, piece)))
	var partisan := partisan_options(state, side, game)
	if not partisan.is_empty():
		options["partisanActions"] = partisan
	var jansen := _jansen_options(state, side, game)
	if not jansen.is_empty():
		options["jansenFuel"] = jansen
	var kampfgruppe := _kampfgruppe_options(state, side, game)
	if not kampfgruppe.is_empty():
		options["kampfgruppe"] = kampfgruppe
	var barrage := _front_barrage_options(state, side, game)
	if not barrage.is_empty():
		options["frontBarrage"] = barrage
	var front_rail := _front_rail_options(state, side, game)
	if not front_rail.is_empty():
		options["frontRail"] = front_rail
	var arrivals := _arrival_options(state, side, game)
	if not arrivals.is_empty():
		options["arrivals"] = arrivals
	var soviet_reinforcement := _soviet_reinforcement_options(state, side, game)
	if not soviet_reinforcement.is_empty():
		options["sovietReinforcement"] = soviet_reinforcement
	var air_box := _air_box_options(state, side, game)
	if not air_box.is_empty():
		options["airBox"] = air_box
	return options


static func apply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if not state.has("alertDeadSeen"):
		state["alertDeadSeen"] = _dead_alert_ids(state)
	var releases_restricted := _axis_action_hits_restricted(state, side, action, game)
	var result := _apply_command(state, side, action, game)
	if result.ok:
		if releases_restricted:
			_release_restricted(state, "axis-attack")
		_claim_occupied_detrainable(state, game)
		_return_destroyed_alert_units(state, game, str(action.get("type", "")))
		Partisans.enforce_state(state, func(piece: Dictionary) -> Dictionary: return _unit_profile(game, piece))
		_displace_inactive_partisans(state, game)
		Allies.refresh_lithuanian_activation(state, game.data.board)
		_sweep_inactive_garrisons(state)
		_refresh_garrison_ready(state, game)
		_mark_kampfgruppe_acted(state, action)
		Kampfgruppe.prune(state, _standard_definitions(game))
		_update_victory_occupiers(state, game)
		if str(state.get("cursor", {}).get("phase", "")) == Phase.REINFORCEMENT \
				and Turn.actor(state) == "soviet" \
				and str((game.runtime.get("sovietArrival", {}) as Dictionary).get("at", "")) == "perHq":
			state["sovietPerHqHqs"] = _legal_soviet_per_hq(state, game)
	return result


## 剧本 7：受限苏军单位不得移动或攻击/炮击；轴心攻击或炮击含受限单位的格且结算成功即全体解除。
static func _release_restricted(state: Dictionary, reason: String) -> void:
	var ids: Array = state.get("restrictedUnits", []) if state.get("restrictedUnits") is Array else []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in ids:
		var unit: Variant = units.get(str(raw_id), null)
		if unit is Dictionary:
			(unit as Dictionary)["restricted"] = false
	state["restrictedReleased"] = true
	state["restrictedRelease"] = reason


static func _action_unit_ids(action: Dictionary) -> Array:
	var out: Array = []
	for key: String in ["ids", "attackers", "unitIds"]:
		var raw: Variant = action.get(key, [])
		if raw is Array:
			for item: Variant in (raw as Array):
				if not out.has(str(item)):
					out.append(str(item))
	var single := str(action.get("unitId", ""))
	if single != "" and not out.has(single):
		out.append(single)
	var raw_batteries: Variant = action.get("batteries", [])
	if raw_batteries is Array:
		for raw: Variant in (raw_batteries as Array):
			if raw is Dictionary:
				var bid := str((raw as Dictionary).get("unitId", (raw as Dictionary).get("id", "")))
				if bid != "" and not out.has(bid):
					out.append(bid)
			elif str(raw) != "" and not out.has(str(raw)):
				out.append(str(raw))
	return out


static func _unit_restricted(state: Dictionary, unit_id: String) -> bool:
	if bool(state.get("restrictedReleased", false)):
		return false
	var raw: Variant = (state.get("units", {}) as Dictionary).get(unit_id, null)
	return raw is Dictionary and bool((raw as Dictionary).get("restricted", false))


static func _axis_action_hits_restricted(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> bool:
	if side != "axis" or str(state.get("kind", "")) != "playing" \
			or bool(state.get("restrictedReleased", false)):
		return false
	var ids: Array = state.get("restrictedUnits", []) if state.get("restrictedUnits") is Array else []
	if ids.is_empty():
		return false
	var kind := str(action.get("type", ""))
	var raw_target := ""
	match kind:
		"combat-roll", "overrun-roll":
			raw_target = str(action.get("hex", action.get("target", "")))
		"declare-artillery-barrage":
			raw_target = str(action.get("target", action.get("hex", "")))
		"air-mission":
			var mission := str(action.get("kind", action.get("mission", "")))
			if mission not in ["barrage", "hip-shoot"]:
				return false
			raw_target = str(action.get("target", action.get("hex", "")))
		_:
			return false
	if raw_target == "":
		return false
	var target := raw_target if _in_play(game, raw_target) else _hex(game, raw_target)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in ids:
		var unit: Variant = units.get(str(raw_id), null)
		if unit is Dictionary and str((unit as Dictionary).get("hex", "")) == target:
			return true
	return false


## 反应阶段实际移动或突袭的 KG 记入本阶段窗口，供 2T 补给判断。
static func _mark_kampfgruppe_acted(state: Dictionary, action: Dictionary) -> void:
	if str(state.get("cursor", {}).get("phase", "")) != Phase.REACTION:
		return
	var ids: Array = []
	match str(action.get("type", "")):
		"move-ground":
			ids.append(str(action.get("unitId", "")))
		"overrun-roll":
			var raw_ids: Variant = action.get("ids", [])
			if raw_ids is Array:
				for raw_id: Variant in (raw_ids as Array):
					ids.append(str(raw_id))
		_:
			return
	Kampfgruppe.mark_acted(state, ids)


## TFB §2.4c：Alert 单位被消灭后回到原算子池，可供后续抽取。
static func _dead_alert_ids(state: Dictionary) -> Dictionary:
	var ids := {}
	var raw_pile: Variant = state.get("deadPile", [])
	if raw_pile is Array:
		for raw: Variant in (raw_pile as Array):
			if raw is Dictionary:
				var id := str((raw as Dictionary).get("id", ""))
				if id != "":
					ids[id] = true
	return ids


static func _return_destroyed_alert_units(state: Dictionary, _game: Dictionary, action_type: String) -> void:
	var raw_pile: Variant = state.get("deadPile", [])
	if not raw_pile is Array:
		return
	var seen: Dictionary = state.get("alertDeadSeen", {}) if state.get("alertDeadSeen") is Dictionary else {}
	var pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
	for raw: Variant in (raw_pile as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var id := str(entry.get("id", ""))
		if id != "" and seen.has(id):
			continue
		if id != "":
			seen[id] = true
		if action_type == "consolidate":
			continue
		var ref := str(entry.get("ref", ""))
		if ref == "":
			continue
		for raw_pool: Variant in pools.keys():
			var pool_name := str(raw_pool)
			var counts: Variant = pools[raw_pool]
			if counts is Dictionary and (counts as Dictionary).has(ref):
				(counts as Dictionary)[ref] = int((counts as Dictionary)[ref]) + 1
				if pool_name == "pg_ag":
					state["alertCandidates"] = _pool_candidates(counts)
				state["alertReturned"] = int(state.get("alertReturned", 0)) + 1
				break
	state["alertDeadSeen"] = seen


static func _apply_command(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	if str(action.get("type", "")) == "activate-garrison":
		return _apply_activate_garrison(state, action, game)
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	if state.kind == "setup":
		return _setup(state, side, action, game)
	if state.kind != "playing":
		return Result.failure("tfb:command", "当前窗口不能执行该命令")
	StandardPhaseState.sync_cursor(state)
	var phase: String = state.cursor.phase
	if side == "soviet" and not bool(state.get("restrictedReleased", false)):
		if str(action.type) == "move-ground" \
				and _unit_restricted(state, str(action.get("unitId", ""))):
			return Result.failure("tfb:restricted-move", "剧本 7：受限苏军单位在 19 Nov 43 前不得移动")
		if str(action.type) in ["combat-roll", "overrun-roll", "declare-artillery-barrage",
				"front-barrage-volley"]:
			for uid: Variant in _action_unit_ids(action):
				if _unit_restricted(state, str(uid)):
					return Result.failure("tfb:restricted-attack",
						"剧本 7：受限苏军单位在 19 Nov 43 前不得攻击或炮击")
	if str(action.type) in [Kampfgruppe.TYPE_PLACE, Kampfgruppe.TYPE_RECALL, Kampfgruppe.TYPE_ROLL,
			Kampfgruppe.TYPE_CLAIM, Kampfgruppe.TYPE_SUPPLY]:
		return _apply_kampfgruppe(state, side, action, game)
	if phase == Phase.SUPPLY:
		return _apply_supply(state, side, action, game)
	if str(action.type) in ["partisan-activity", "partisan-track", "remove-partisan-track"]:
		return _apply_partisan(state, side, action, game)
	if str(action.type) == "partisan-rebuild":
		return _apply_partisan_rebuild(state, side, action, game)
	if str(action.type) in ["flip-mode", "reserve-release"]:
		var flip_unit: Dictionary = (state.get("units", {}) as Dictionary).get(
			str(action.get("unitId", "")), {})
		if Partisans.is_unit(flip_unit, _unit_profile(game, flip_unit)):
			return Result.failure("tfb:partisan-mode", "游击队只能处于 Combat 或 DG Mode")
	if action.type == "move-ground":
		var move_id := str(action.get("unitId", ""))
		if _partisan_rebuild_locked(state, move_id):
			return Result.failure("tfb:partisan-rebuild-lock", "刚吸收游击队补员的步兵师本移动阶段不能移动")
		for raw_front: Variant in _front_hq_units(state, game):
			var front_unit: Dictionary = raw_front
			if move_id != str(front_unit.get("id", "")):
				continue
			if str(front_unit.get("posture", "")) == "offensive":
				return Result.failure("tfb:front-hq-move", "TFB §3.3c：进攻姿态的方面军司令部不能移动")
			return Result.failure("tfb:front-hq-rail", "TFB §3.3c：整编姿态的方面军司令部只能铁路移动")
		var planned := GroundMove.plan_move(state, side, move_id,
			_hex(game, str(action.get("target", ""))), _board(game, state), phase,
			_standard_context(state, side, game))
		if not planned.ok:
			return planned
		ActionSupport.apply_patch_to_work(state, planned.value.patch)
		return Result.success(state)
	if str(action.type) == "front-posture":
		return _apply_front_posture(state, side, action, game)
	if str(action.type) == "front-hq-rail-move":
		return _apply_front_hq_rail(state, side, action, game)
	if str(action.type) in ["front-barrage-place", "front-barrage-volley", "front-barrage-end"]:
		return _apply_front_barrage(state, side, action, game)
	if str(action.type) == "fuel-formation-jansen":
		return _apply_jansen_fuel(state, side, action, game)
	if str(action.type) in ["tfb-reinforce-sp", "tfb-reinforce-alert", "tfb-reinforce-pax"]:
		return _apply_axis_reinforcement(state, side, action, game)
	if str(action.type) in ["tfb-reinforce-soviet-sp", "tfb-reinforce-soviet-pax"]:
		return _apply_soviet_reinforcement(state, side, action, game)
	if str(action.type) == "tfb-arrival-place":
		return _apply_tfb_arrival(state, side, action, game)
	if str(action.type) == "tfb-air-refit-box":
		return _apply_air_refit_box(state, side, action, game)
	if str(action.type) == "tfb-air-transfer":
		return _apply_air_transfer(state, side, action, game)
	if StandardPhaseActions.handles(str(action.type)):
		var ctx := _standard_context(state, side, game)
		var cap := _front_attack_supply_check(state, side, action, ctx, game)
		if bool(cap.get("applicable", false)) and not bool(cap.get("ok", true)):
			return Result.failure("tfb:front-attack-supply",
				"整编方面军每回合攻击补给上限 2 SP（8T），本回合已用 %dT，本次需 %dT"
					% [int(cap.used), int(cap.cost)])
		if side == "axis" and str(action.type) in ["combat-roll", "overrun-roll"]:
			if state.get("regroupingBarragePending") is Dictionary \
					and not (state["regroupingBarragePending"] as Dictionary).is_empty():
				return Result.failure("tfb:regrouping-barrage-pending", "先分配战前炮击造成的步损")
			var resume: Variant = state.get("regroupingBarrageResume", {})
			if resume is Dictionary and not (resume as Dictionary).is_empty():
				var resumed_action: Dictionary = action.duplicate(true)
				var alive: Array = []
				var raw_alive: Variant = action.get("ids", [])
				if raw_alive is Array:
					for raw_id: Variant in (raw_alive as Array):
						if (state.get("units", {}) as Dictionary).has(str(raw_id)):
							alive.append(str(raw_id))
				resumed_action["ids"] = alive
				for key: String in ["attackerLead", "leadId"]:
					if resumed_action.has(key) and not alive.has(str(resumed_action[key])):
						resumed_action[key] = str(alive[0]) if not alive.is_empty() else ""
				var resumed_ctx := _standard_context(state, side, game)
				var resumed := StandardPhaseActions.apply(state, side, resumed_action, resumed_ctx)
				if resumed.ok:
					state.erase("regroupingBarrageResume")
					if state.get("regroupingBarrageLast") is Dictionary:
						state.regroupingBarrageLast["combatDeferred"] = false
				return resumed
			if _regrouping_defender_present(state, str(action.get("hex", action.get("target", ""))), game):
				return _apply_combat_with_regrouping_barrage(state, side, action, game, cap)
		var applied := StandardPhaseActions.apply(state, side, action, ctx)
		if applied.ok:
			_after_regrouping_barrage_standard(state, action)
			if bool(cap.get("applicable", false)) and int(cap.get("cost", 0)) > 0:
				state["frontAttackSupply"] = {"turn": int(cap.turn),
					"used": int(cap.used) + int(cap.cost)}
		return applied
	if action.type == "complete-phase":
		var breakdown_due := StandardPhaseActions.begin_breakdown_phase_end(state, side,
			_standard_context(state, side, game))
		if not breakdown_due.is_empty():
			return Result.failure("tfb:breakdown-absorb", "20.0d：阶段结束前须先吸收同格拆分单位")
		if phase == Phase.MOVEMENT:
			var spent := _spend_front_barrage_if_placed(state, side)
			if not spent.ok:
				return spent
			var finished := Movement.finish(state, side)
			if not finished.ok:
				return finished
			_clear_partisan_rebuild_locks(state)
			if state.cursor.phase == Phase.SUPPLY:
				return SupplyPhase.open(state, side, _supply_options(state, side, game))
			return Result.success(state)
		return _complete_phase(state, side, game)
	return Result.failure("tfb:command", "当前窗口不能执行该命令")


static func plan_movement(state: Dictionary, side: String, id: String, game: Dictionary) -> Dictionary:
	return Movement.plan(state, side, id, _board(game, state))


static func _board(game: Dictionary, state: Dictionary = {}) -> Dictionary:
	var zoc_cache := {}
	var rear_cache := {}
	var definitions := _standard_definitions(game)
	var profile_of := func(piece: Dictionary) -> Dictionary:
		return definitions.get(str(piece.get("ref", piece.get("definitionId", ""))), _unit_profile(game, piece))
	return {"neighbors": game.data.board.neighbors, "inPlay": func(hex: String) -> bool: return _in_play(game, hex),
		"entryRefusal": func(state: Dictionary, unit: Dictionary, hex: String) -> bool:
			var profile: Dictionary = profile_of.call(unit)
			if Allies.entry_refusal(state, unit, hex, profile, game.data.board,
					_hungarian_restricted(game), profile_of):
				return true
			if JansenFuel.fueled_for(state, str(unit.get("id", ""))) \
					and JansenFuel.adjacent(state, str(unit.get("side", "")), hex, game.data.board):
				return true
			if Kampfgruppe.entry_refusal(state, unit, hex, definitions):
				return true
			if not RearArea.is_rear_area(unit, profile):
				return false
			if not rear_cache.has("hostile"):
				rear_cache["hostile"] = RearArea.hostile_attack_hexes(state, profile_of)
			return RearArea.entry_refusal(unit, hex, game.data.board.neighbors, rear_cache["hostile"], profile),
		"settlement": func(hex: String) -> bool:
			if state.is_empty():
				return _in_play(game, hex) and _detrainable_terrain(game, hex)
			return _detrainable_hex(state, game, hex),
		"cost": func(state: Dictionary, unit: Dictionary, from: String, to: String) -> Variant:
			var tracks: Dictionary = state.partisanTracks
			var has_track: bool = unit.side == "soviet" and (tracks.get(from) == to or tracks.get(to) == from)
			var partisan := Partisans.is_unit(unit, _unit_profile(game, unit))
			if partisan:
				# TFB §3.7c：游击队不得进入 Open 地形或敌 ZOC（起始格已受 ZOC 时可离开）。
				if Partisans.is_open_terrain(game.data.board.hexes.get(to, {})):
					return null
				if not zoc_cache.has("hexes"):
					var seen := {}
					for hex: Variant in Zoc.enemy_zoc(state.units, "soviet", game.data.board.neighbors):
						seen[str(hex)] = true
					zoc_cache["hexes"] = seen
				var enemy_zoc: Dictionary = zoc_cache["hexes"]
				if to != str(unit.get("hex", "")) and enemy_zoc.has(to):
					return null
			var value: Variant = Terrain.movement_cost(game.movementTec, game.data.board.hexes[to],
				Topology.edge(game.data.board, from, to), state.weather, unit.mobility, has_track, partisan)
			if value is int or value is float:
				# TFB 4.2 第二条：Jansen 编队道路移动每格至少 1 MP，天气照算。
				if JansenFuel.fueled_for(state, str(unit.get("id", ""))) and not partisan:
					value = maxf(float(value), JansenFuel.COST_MP_FLOOR)
				# TFB 勘误：Interdiction 等同 OCS 14.8c Trainbusting，进入其区域加 1 MP。
				if Trainbusting.in_zone(state.get("partisanMarkers", []), str(unit.get("side", "")), to,
						game.data.board.neighbors, str(unit.get("mobility", ""))):
					value = float(value) + 1.0
				# §3.7c：Axis 单位进入游击队扰乱 ZOC 格 +1 MP。
				if str(unit.get("side", "")) == "axis":
					if not zoc_cache.has("disruptive"):
						zoc_cache["disruptive"] = _disruptive_zoc(state, game)
					if (zoc_cache["disruptive"] as Dictionary).has(to):
						value = float(value) + 1.0
				return value
			return value}


static func _setup(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	match str(action.type):
		"orient-partisan-track":
			return _set_track(state, side, action, game)
		"place-aircraft":
			return _place_pending_aircraft(state, side, action, game)
		"confirm-setup":
			var reports: Array = state.openingAlerts
			var missing := reports.any(func(row: Dictionary) -> bool: return row.side == side)
			missing = missing or (side == "soviet" and "" in state.partisanTracks.values())
			missing = missing or not state.unresolved.is_empty() or not state.airUnresolved.is_empty() \
				or state.airPending.any(func(row: Dictionary) -> bool: return row.side == side)
			return Turn.confirm_setup(state, side, missing)
	return Result.failure("tfb:setup-action", "当前初设不支持该操作")


## 初设“任意空军基地”飞机：玩家把待置飞机放到本方任一空军基地。
static func _place_pending_aircraft(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var aircraft_id := str(action.get("aircraftId", action.get("id", "")))
	var wanted := str(action.get("hex", action.get("base", ""))).strip_edges()
	var pending: Array = state.get("airPending", []) if state.get("airPending") is Array else []
	var index := -1
	for i in pending.size():
		var row: Variant = pending[i]
		if row is Dictionary and str((row as Dictionary).get("id", "")) == aircraft_id \
				and str((row as Dictionary).get("side", "")) == side:
			index = i
			break
	if index < 0:
		return Result.failure("tfb:air-setup", "待部署空军单位不存在或不属于当前方")
	var off_map_cfg: Dictionary = _offmap_air_config(game, side)
	if wanted == "@offmap" or (not off_map_cfg.is_empty() \
			and wanted == str(off_map_cfg.get("box", ""))):
		if off_map_cfg.is_empty() or str(off_map_cfg.get("side", "")) != side:
			return Result.failure("tfb:air-setup", "当前方没有可用的图外空军基地")
		var box_row: Dictionary = (pending[index] as Dictionary).duplicate(true)
		pending.remove_at(index)
		box_row["hex"] = ""
		box_row["box"] = str(off_map_cfg.get("box", "offmap-air"))
		box_row["mapGroup"] = ""
		box_row["active"] = true
		if not state.get("airOffMap") is Array:
			state["airOffMap"] = []
		(state.airOffMap as Array).append(box_row)
		state["airPending"] = pending
		return Result.success(state)
	var matched := ""
	var target := _hex(game, wanted)
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	var prefixes: Array = ["%s_level1_air_bases" % side, "%s_level2_air_bases" % side,
		"%s_level3_air_bases" % side] \
		if side == "axis" else ["level1_air_bases", "level2_air_bases", "level3_air_bases"]
	prefixes.append("axis_air_strips" if side == "axis" else "air_strips")
	for key: String in prefixes:
		var rows: Variant = features.get(key, [])
		if not rows is Array:
			continue
		for raw_printed: Variant in (rows as Array):
			var base_printed := str(raw_printed)
			if base_printed == wanted or _hex(game, base_printed) == target:
				matched = base_printed
				break
		if matched != "":
			break
	if matched == "":
		return Result.failure("tfb:air-setup", "目标格不是本方空军基地：%s" % wanted)
	var row: Dictionary = (pending[index] as Dictionary).duplicate(true)
	var hex := _hex(game, matched)
	var bases: Dictionary = state.get("openingAirbases", {}) \
		if state.get("openingAirbases") is Dictionary else {}
	if not state.get("aircraft") is Dictionary:
		state["aircraft"] = {}
	var based := Setup.base_aircraft(side, row, bases, state.aircraft, hex)
	if not based.ok:
		if str(based.get("errorCode", "")) == "setup:air-stack":
			return Result.failure("tfb:airbase-capacity",
				"空军基地 %s 的活跃飞机将超过 §14.2a 上限（4+基地等级）" % hex)
		return Result.failure("tfb:air-setup", str(based.get("errorMessage", "目标格不是本方空军基地")))
	var placed: Dictionary = based.value
	placed["mapGroup"] = Opening._map_group(game.data, matched)
	pending.remove_at(index)
	state.aircraft[aircraft_id] = placed
	state["airPending"] = pending
	return Result.success(state)


## TFB §2.4c；剧本点名固定格的初设预警在开局自动抽取并落位，不交给玩家手动放置。
## 剧本 4/5 的随机点按类别（pg_ag / inf / flak）对应 Alert Pools 的三类池。
static func _alert_pool_for_kind(kind: String) -> String:
	match kind:
		"pg_ag":
			return "pg_ag"
		"inf", "infantry":
			return "infantry"
		"flak":
			return "flak"
	return ""


## 随机 Alert 的 until 筛选（如 “AG”/“PG”）：直接只保留池里对应类型算子，等价“抽到目标类型为止”。
static func _alert_candidates_until(counts: Dictionary, until: String) -> Array:
	var all := _pool_candidates(counts)
	var token := until.strip_edges().to_upper()
	if token == "":
		return all
	var marker := " %s Alert " % token
	var out: Array = []
	for raw: Variant in all:
		if (" " + str(raw) + " ").find(marker) >= 0:
			out.append(raw)
	return out


static func _draw_fixed_alerts(state: Dictionary, game: Dictionary) -> Dictionary:
	var pending: Array = state.openingAlerts
	var index := 0
	while index < pending.size():
		var row: Dictionary = pending[index]
		var printed := str(row.get("hex", ""))
		if printed.is_empty():
			index += 1
			continue
		var pool_name := _alert_pool_for_kind(str(row.get("kind", "")))
		if pool_name == "":
			return Result.failure("tfb:opening-alert-kind", "初设预警点类别未知：%s" % str(row.get("kind", "")))
		var side := str(row.get("side", "axis"))
		var site := _hex(game, printed)
		if not _in_play(game, site):
			return Result.failure("tfb:opening-alert-hex", "初设预警单位位置不在剧本范围内")
		var counts: Dictionary = state.alertPools.get(pool_name, {})
		var until := str(row.get("until", ""))
		var candidates := _alert_candidates_until(counts, until)
		if candidates.is_empty():
			return Result.failure("tfb:opening-alert", "本方没有可抽取的初设预警单位：%s" % pool_name)
		var drawn := PoolDraw.draw_without_replacement(state.rng, candidates, 1)
		if not drawn.ok:
			return drawn
		var entry: Dictionary = drawn.value.draws[0]
		var ref: String = entry.item
		var counter: Dictionary = game.data.counters[ref]
		var id := "%s:opening-alert:%d" % [state.scenarioId, state.openingAlertDraws.size() + 1]
		state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork, "side": side, "hex": site, "mapGroup": "tfb",
			"formation": "" if counter.definition.get("formation") == null else str(counter.definition.get("formation")),
			"reduced": false, "organic": false}, counter.definition)
		entry["hex"] = site
		entry["unitId"] = id
		entry["pool"] = pool_name
		if until != "":
			entry["until"] = until
		state.rng = drawn.value.rng
		counts[ref] = int(counts[ref]) - 1
		if pool_name == "pg_ag":
			state.alertCandidates = _pool_candidates(counts)
		state.openingAlertDraws.append(entry)
		pending.remove_at(index)
	return Result.success(null)


## TFB §3.7c；该剧本只印了标记格，朝向由苏军指定实际可用的格边。
static func _set_track(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var from := _hex(game, str(action.get("hex", "")))
	var to := _hex(game, str(action.get("target", "")))
	if side != "soviet" or not state.partisanTracks.has(from):
		return Result.failure("tfb:track-marker", "请选择本方初设的游击队小径标记")
	if to not in state.trackTargets[from]:
		return Result.failure("tfb:track-edge", "请朝向剧本范围内相邻且可架设小径的格边")
	state.partisanTracks[from] = to
	return Result.success(state)


static func _valid_track_edge(game: Dictionary, from: String, to: String) -> bool:
	var edge := Topology.edge(game.data.board, from, to)
	return _in_play(game, to) and not edge.is_empty() and edge.edge_terrain not in ["blocked", "lake"] \
		and edge.get("river_class", "") != "major"


static func _complete_phase(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var phase: String = state.cursor.phase
	if phase == Phase.REINFORCEMENT:
		## OCS 13.6：到达表单位不得延迟，本回合条目未落盘前增援阶段不得收口。
		if not _pending_arrivals(state, game, side).is_empty():
			return Result.failure("tfb:arrivals-open", "须先放置本回合到达表单位")
		if side == "soviet":
			for raw_front: Variant in _front_hq_units(state, game):
				var front_hq_row: Dictionary = raw_front
				if str(front_hq_row.get("posture", "")) == "offensive" \
						and Command.must_regroup(int(front_hq_row.get("turnsInPosture", 0))):
					return Result.failure("tfb:front-regroup",
						"%s 进攻姿态已满 9 回合，须先在苏方增援阶段转为整编" % str(front_hq_row.get("ref", "")))
			## TFB §3.3e：1944-03-01 起同时仅允许 1 个方面军在进攻姿态（不因在该日前已合法转进攻而豁免）。
			var posture_limit_from := str(game.runtime.get("postureDateLimit", ""))
			if posture_limit_from != "" and str(state.get("date", "")) >= posture_limit_from:
				var offensive_refs: Array = []
				for raw_front: Variant in _front_hq_units(state, game):
					var limit_row: Dictionary = raw_front
					if str(limit_row.get("posture", "")) == "offensive":
						offensive_refs.append(str(limit_row.get("ref", "")))
				if offensive_refs.size() > 1:
					return Result.failure("tfb:front-posture-limit",
						"%s 起同时仅允许 1 个方面军处于进攻姿态，须先将多余方面军转为整编（当前：%s）" % [
							posture_limit_from, "、".join(offensive_refs)])
			var arrival: Dictionary = game.runtime.get("sovietArrival", {}) \
				if game.runtime.get("sovietArrival") is Dictionary else {}
			if str(arrival.get("at", "")) == "armyHq":
				## 03：苏军补员 SP 须由玩家放到任意处于 Trace Supply 的集团军 HQ（可变补员）。
				var status := _soviet_reinforcement_status(state)
				if int(status.sp) < int(arrival.get("sp", 0)):
					return Result.failure("tfb:soviet-reinforcements-open",
						"须先放置本回合苏军补员 SP（%d/%d）" % [int(status.sp), int(arrival.get("sp", 0))])
			elif str(arrival.get("at", "")) == "perHq":
				## 07：每个处于追溯补给的苏军集团军 HQ 各领 1 SP，并领本回合 Pax。
				var status := _soviet_reinforcement_status(state)
				var legal: Array = _legal_soviet_per_hq(state, game)
				for raw_hq: Variant in legal:
					var hq_id := str((raw_hq as Dictionary).get("unitId", ""))
					if not (status.hqs as Array).has(hq_id):
						return Result.failure("tfb:soviet-reinforcements-open",
							"须为每个处于补给中的苏军集团军 HQ 各放 1 SP（尚缺 %s）" % str((raw_hq as Dictionary).get("hex", "")))
				if int(status.get("pax", 0)) < int(arrival.get("pax", 0)):
					return Result.failure("tfb:soviet-reinforcements-open", "须先领取本回合苏军 Pax")
			elif not arrival.is_empty():
				var hex := ""
				var front := _front_hq_unit(state, game)
				if not front.is_empty():
					hex = str(front.get("hex", ""))
				if not _in_play(game, hex):
					return Result.failure("tfb:front-hq", "无法确定剧本规定的方面军司令部位置")
				_deposit(state, side, hex, int(arrival.sp) * 4)
				state.replacements.soviet.pax += int(arrival.pax)
				state.replacements.soviet["hex"] = hex
		elif side == "axis" and not (state.get("axisReinforcementConfig", {}) as Dictionary).is_empty():
			var config: Dictionary = state.axisReinforcementConfig
			var status := _axis_reinforcement_status(state)
			if int(status.sp) < int(config.get("sp", 0)) \
					or int(status.alerts) < int(config.get("alertDraws", 0)) \
					or int(status.get("pax", 0)) < int(config.get("pax", 0)):
				return Result.failure("tfb:reinforcements-open", "须放置本回合增援 SP、Pax 并抽取 Alert 单位")
	if phase not in [Phase.AIRCRAFT_REFIT, Phase.REINFORCEMENT, Phase.REACTION,
			Phase.COMBAT, Phase.EXPLOITATION, Phase.CLEANUP]:
		return Result.failure("tfb:phase", "当前阶段不能收口")
	if phase == Phase.CLEANUP:
		# OCS 14.8d：清理阶段由阶段方移除对手放置的 Trainbusting/Interdiction 标记。
		state["partisanMarkers"] = Trainbusting.keep_after_cleanup(state.get("partisanMarkers", []), side)
	var finished := StandardPhaseState.finish_phase(state, side, {"onTurnEnd": func(s: Dictionary) -> Dictionary:
		return _on_turn_end(s, game)})
	if not finished.ok:
		return finished
	Fuel.clear_expired_phase_fuel(state)
	if state.kind == "playing" and str(state.cursor.get("phase", "")) == Phase.REINFORCEMENT \
			and Turn.actor(state) == "axis":
		state["axisReinforcementHqs"] = _legal_reinforcement_hqs(state, "axis", game)
	if state.kind == "playing" and str(state.cursor.get("phase", "")) == Phase.REINFORCEMENT \
			and Turn.actor(state) == "soviet":
		FrontBarrage.refresh_ready(state)
		## 03：进入苏军增援段时刷新处于追溯补给中的集团军 HQ 格，供投影给出补员落点按钮。
		state["sovietReinforcementHqs"] = _legal_soviet_army_hqs(state, game)
		if str((game.runtime.get("sovietArrival", {}) as Dictionary).get("at", "")) == "perHq":
			state["sovietPerHqHqs"] = _legal_soviet_per_hq(state, game)
	_clear_partisan_rebuild_locks(state)
	return Result.success(state)


## TFB §1.8 / 剧本 4、5：回合结束推进天气预报；最后一回合结束后按剧本目标计分。
## 剧本 2 只有首回合预定天气（weatherByDate 仅列首日）：其余日期返回空字典 → 按天气表掷骰。
## 未配置 weatherByDate 的剧本（05）继续整局沿用 base 固定天气。
static func _weather_preset(game: Dictionary, date: String) -> Dictionary:
	var base: Dictionary = game.runtime.weather if game.runtime.get("weather") is Dictionary else {}
	var schedule: Variant = game.runtime.get("weatherByDate", {})
	if not schedule is Dictionary or (schedule as Dictionary).is_empty():
		return base
	if (schedule as Dictionary).get(date) is Dictionary:
		var merged := base.duplicate(true)
		merged.merge((schedule as Dictionary)[date], true)
		return merged
	return {}


static func _on_turn_end(state: Dictionary, game: Dictionary) -> Dictionary:
	var total := int(game.data.meta.turns)
	var turn := int(state.get("turn", 1))
	if turn > total:
		state["turn"] = total
		state["ended"] = true
		return _settle_terminal(state, game)
	var dates: Array = game.runtime.get("turnDates", []) if game.runtime.get("turnDates") is Array else []
	if turn - 1 < 0 or turn - 1 >= dates.size():
		return Result.failure("tfb:turn-date", "缺少第 %d 回合的剧本日期" % turn)
	var date := str(dates[turn - 1])
	var preset: Dictionary = _weather_preset(game, date)
	var roll := func(_reason: String) -> int:
		var rolled := Rng.roll_die(state.rng)
		if not rolled.ok:
			return 0
		state["rng"] = rolled.value.rng
		return int(rolled.value.value)
	var resolved := Weather.resolve({"month": int(date.get_slice("-", 1)), "day": int(date.get_slice("-", 2))},
		state.get("weatherHistory", {}), roll, preset)
	if not resolved.ok:
		return resolved
	state["date"] = date
	state["weather"] = resolved.value.weather
	state["weatherHistory"] = resolved.value.state
	## TFB 1.8a：4 月连续 3 次掷出 Mud，在第三次掷出时立即终局（不再推进姿态计时/撤编/到达记账）。
	if bool(resolved.value.get("endGame", false)):
		state["ended"] = true
		state["endReason"] = "april-mud"
		return _settle_terminal(state, game)
	## 方面军姿态计时按完整回合推进（剧本 4：29 Mar 已是进攻姿态第 8 回合；03 两个方面军各从第 4 回合起算）。
	var front_refs := _front_hq_refs(game)
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if raw is Dictionary and front_refs.has(str((raw as Dictionary).get("ref", ""))) \
				and (raw as Dictionary).has("posture"):
			(raw as Dictionary)["turnsInPosture"] = int((raw as Dictionary).get("turnsInPosture", 0)) + 1
	var anchor_rows: Array = state.get("frontHqAnchors", []) \
		if state.get("frontHqAnchors") is Array else []
	for raw: Variant in anchor_rows:
		if raw is Dictionary and front_refs.has(str((raw as Dictionary).get("ref", ""))) \
				and (raw as Dictionary).has("posture"):
			(raw as Dictionary)["turnsInPosture"] = int((raw as Dictionary).get("turnsInPosture", 0)) + 1
	## 剧本 7：受限苏军单位在 19 Nov 43 回合到来时自动解除限制。
	var restrictions: Dictionary = game.runtime.get("restrictions", {}) \
		if game.runtime.get("restrictions") is Dictionary else {}
	var release_date := str(restrictions.get("releaseDate", ""))
	if release_date != "" and not bool(state.get("restrictedReleased", false)) \
			and date >= release_date:
		_release_restricted(state, "date")
	## TFB 1.7c：点名撤编在撤编日期到来时立即移出；到达表补员类条目（kind=rp）同刻记账。
	_apply_marker_moves(state, game, date)
	_apply_scheduled_withdrawals(state, game, date)
	_apply_arrival_grants(state, game, date)
	return Result.success(null)


## TFB 剧本 01：AGN/AGS 标记按 Axis Booklet OOA 注记逐日移动到印刷格（"markerMoves": [{date,marker,hex}]）。
static func _initial_marker_positions(game: Dictionary) -> Dictionary:
	var out := {}
	var markers: Variant = game.data.setup.get("markers", {})
	if not markers is Dictionary:
		return out
	for key: String in ["agn", "ags"]:
		var raw := str((markers as Dictionary).get("%s_marker" % key, "")).strip_edges()
		if raw != "":
			out[key] = _hex(game, raw)
	return out


static func _apply_marker_moves(state: Dictionary, game: Dictionary, date: String) -> void:
	var moves: Variant = game.runtime.get("markerMoves", [])
	if not moves is Array:
		return
	var positions: Dictionary = state.get("markerPositions", {}) \
		if state.get("markerPositions", {}) is Dictionary else {}
	for raw: Variant in (moves as Array):
		if not raw is Dictionary:
			continue
		var move: Dictionary = raw
		if str(move.get("date", "")) != date:
			continue
		var key := str(move.get("marker", ""))
		var hex := _hex(game, str(move.get("hex", "")))
		if key != "" and game.data.board.hexes.has(hex):
			positions[key] = hex
	state["markerPositions"] = positions


## TFB 1.7c：撤编名单按 reinforcements.json 的 withdraw 组结算；不论在盘、死堆、减员或被围一律移出。
static func _apply_scheduled_withdrawals(state: Dictionary, game: Dictionary, date: String) -> void:
	var ledger: Array = state.get("withdrawals", []) if state.get("withdrawals") is Array else []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for side: String in ["soviet", "axis"]:
		for raw_group: Variant in Opening.arrivals_on(game.data, date, side):
			if not raw_group is Dictionary:
				continue
			var group: Dictionary = raw_group
			if str(group.get("phase", "")) != "withdraw":
				continue
			if str(group.get("condition", "")) != "":
				continue
			for raw_entry: Variant in group.get("entries", []):
				if not raw_entry is Dictionary:
					continue
				var ref := str((raw_entry as Dictionary).get("ref", ""))
				if ref == "":
					continue
				var ids: Array = []
				var hexes: Array = []
				var withdraw_formation := _ref_formation(game, ref)
				for raw_id: Variant in units.keys():
					var unit: Variant = units[raw_id]
					if not unit is Dictionary:
						continue
					var unit_ref := str((unit as Dictionary).get("ref", ""))
					var matches_ref := unit_ref == ref
					if not matches_ref and withdraw_formation != "":
						matches_ref = _unit_formation(unit, _unit_profile(game, unit)) == withdraw_formation
					if matches_ref:
						ids.append(str(raw_id))
						if str((unit as Dictionary).get("hex", "")) != "":
							hexes.append(str((unit as Dictionary).get("hex", "")))
						units.erase(raw_id)
				var dead_removed := 0
				var dead: Variant = state.get("deadPile", [])
				if dead is Array:
					var kept: Array = []
					for raw_dead: Variant in (dead as Array):
						var dead_ref := str((raw_dead as Dictionary).get("ref", "")) \
							if raw_dead is Dictionary else ""
						var dead_matches := dead_ref == ref
						if not dead_matches and withdraw_formation != "":
							dead_matches = _ref_formation(game, dead_ref) == withdraw_formation
						if dead_matches:
							dead_removed += 1
						else:
							kept.append(raw_dead)
					state["deadPile"] = kept
				ledger.append({"date": date, "side": side, "ref": ref,
					"note": str((raw_entry as Dictionary).get("note", "")),
					"unitIds": ids, "hexes": hexes, "deadPileRemoved": dead_removed})
	state["withdrawals"] = ledger


## 到达表非算子条目（kind=rp/points/marker，如 03 的 1x Tiger Repl、02 的补员/运输点/Reserve 标记）：
## 到日期即记入 arrivalGrants，不建算子、不占落点；带 condition 的条件块不进常态记账。
static func _apply_arrival_grants(state: Dictionary, game: Dictionary, date: String) -> void:
	var ledger: Array = state.get("arrivalGrants", []) if state.get("arrivalGrants") is Array else []
	var seen := {}
	for raw: Variant in ledger:
		if raw is Dictionary:
			seen[str((raw as Dictionary).get("key", ""))] = true
	for side: String in ["soviet", "axis"]:
		var groups := Opening.arrivals_on(game.data, date, side)
		for group_index in groups.size():
			var group: Dictionary = groups[group_index]
			if str(group.get("phase", "reinforce")) != "reinforce":
				continue
			if str(group.get("condition", "")) != "":
				continue
			var entries: Array = group.get("entries", []) if group.get("entries") is Array else []
			for entry_index in entries.size():
				var entry: Dictionary = entries[entry_index]
				var entry_kind := str(entry.get("kind", ""))
				if entry_kind == "" or entry_kind == "withdraw":
					continue
				var key := "%s|%s|%d|%d" % [date, side, group_index, entry_index]
				if seen.has(key):
					continue
				ledger.append({"key": key, "date": date, "side": side, "kind": entry_kind,
					"note": str(entry.get("note", "")), "turn": int(state.get("turn", 1))})
				seen[key] = true
				## 01 剧本：Add to Dead Pile（3 Gd Cav Corps 5 Gd Cav Div）直接进死堆，不再上盘。
				if entry_kind == "dead-pile":
					var dead_ref := str(entry.get("ref", ""))
					var dead: Array = state.get("deadPile", []) if state.get("deadPile") is Array else []
					var exists := false
					for raw_dead: Variant in dead:
						if raw_dead is Dictionary and str((raw_dead as Dictionary).get("ref", "")) == dead_ref:
							exists = true
							break
					if dead_ref != "" and not exists:
						dead.append({"ref": dead_ref, "side": side, "note": str(entry.get("note", "")),
							"reason": "scheduled"})
					state["deadPile"] = dead
	state["arrivalGrants"] = ledger


## 剧本 4 终局计分：城市 VP（苏军占/最后通过）− 双线铁路轴控 + Bug 河以西有无苏军。
static func _festung_kovel_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var objective_hexes: Dictionary = game.runtime.get("objectiveHexes", {}) \
		if game.runtime.get("objectiveHexes") is Dictionary else {}
	var cities := {}
	var city_vp := 0
	for raw_key: Variant in objective_hexes:
		var key := str(raw_key)
		var hex := _hex(game, str(objective_hexes[raw_key]))
		var held := str(control.get(hex, "")) == "soviet"
		cities[key] = held
		if held:
			city_vp += 1
	var rail_axis := true
	var rail_hexes := {}
	for raw: Variant in game.runtime.get("railLineHexes", []):
		rail_hexes[_hex(game, str(raw))] = true
	var soviet_hexes := {}
	var axis_hexes := {}
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if str(unit.get("side", "")) == "soviet":
			soviet_hexes[hex] = true
		elif str(unit.get("side", "")) == "axis":
			axis_hexes[hex] = true
	var raw_zoc: Array = Zoc.enemy_zoc(state.get("units", {}), "axis", game.data.board.neighbors)
	var unnegated := {}
	for hex: Variant in Zoc.unnegated(raw_zoc, axis_hexes):
		unnegated[str(hex)] = true
	for raw_hex: Variant in rail_hexes.keys():
		var hex := str(raw_hex)
		if soviet_hexes.has(hex) or unnegated.has(hex):
			rail_axis = false
			break
	var west_hexes := {}
	for raw: Variant in game.runtime.get("bugWestHexes", []):
		west_hexes[_hex(game, str(raw))] = true
	var west := false
	for hex: Variant in soviet_hexes.keys():
		if west_hexes.has(str(hex)):
			west = true
			break
	return {"cities": cities, "cityVP": city_vp, "railAxisControl": rail_axis,
		"sovietWestOfBug": west}


## 剧本 3 终局事实：维捷布斯克两格（runtime.objectiveHexes）的占格方，以及轴心占格时能否不靠 Kessel HQ 追溯补给。
static func _vitebsk_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var config: Dictionary = game.runtime.get("objectiveHexes", {}) \
		if game.runtime.get("objectiveHexes") is Dictionary else {}
	var hexes: Array = []
	for raw_key: Variant in ["vitebsk1", "vitebsk2"]:
		if config.has(raw_key):
			hexes.append(_hex(game, str(config[raw_key])))
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var network: Variant = _supply_network(state, "axis", game)
	var soviet_both := not hexes.is_empty()
	var axis_any := false
	var axis_traced := false
	var axis_kessel := false
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		var axis_at := false
		var soviet_at := false
		for raw_unit: Variant in units.values():
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			if str(unit.get("hex", "")) != hex:
				continue
			if str(unit.get("side", "")) == "axis":
				axis_at = true
			elif str(unit.get("side", "")) == "soviet":
				soviet_at = true
		if not (soviet_at and not axis_at):
			soviet_both = false
		if axis_at:
			axis_any = true
			if network != null and network.has_trace(hex, "wheel"):
				axis_traced = true
			if _axis_kessel_in_range(state, game, hex):
				axis_kessel = true
	return {
		"sovietBothVitebsk": soviet_both,
		"axisOccupiesVitebsk": axis_any,
		"axisTraceWithoutKessel": axis_traced,
		"axisTraceKesselOnly": axis_any and not axis_traced and axis_kessel,
	}


## TFB 2.3a：场上 Kessel HQ 在 Throw 范围内向己方单位提供 Trace；按印面投送范围（command_radius）判定覆盖。
static func _axis_kessel_in_range(state: Dictionary, game: Dictionary, hex: String) -> bool:
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_unit: Variant in units.values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) == "":
			continue
		var profile := _unit_profile(game, unit)
		var is_kessel := str(profile.get("type", "")) == "HQ" and (bool(profile.get("kessel", false)) \
			or str(profile.get("name", "")).to_lower().contains("kessel"))
		if not is_kessel:
			continue
		var radius := int(profile.get("command_radius", 0))
		if radius <= 0:
			radius = 2
		if HexGrid.distance(str(unit.hex), hex) <= radius:
			return true
	return false


## 剧本 3/4/5/2 终局按 runtime.victoryMode 分发；未显式标注时保持 05 的游击队军团口径。
static func _settle_terminal(state: Dictionary, game: Dictionary) -> Dictionary:
	var mode := str(game.runtime.get("victoryMode", "partisan-army"))
	var scored := {}
	if mode == "festung-kovel":
		scored = Victory.festung_kovel(game.data.objectives, _festung_kovel_facts(state, game))
	elif mode == "vitebsk":
		scored = Victory.vitebsk(_vitebsk_facts(state, game))
	elif mode == "fighting-retreat":
		scored = Victory.fighting_retreat(game.data.objectives, _fighting_retreat_facts(state, game))
	elif mode == "campaign":
		var city_rules := _campaign_city_rules()
		if city_rules.is_empty():
			return Result.failure("tfb:victory-city", "缺少战役计分城市表")
		scored = Victory.campaign(_campaign_facts(state, game, city_rules))
	else:
		if not state.get("vpBaseline") is Dictionary:
			return Result.failure("tfb:victory-baseline", "缺少剧本计分基线")
		scored = Victory.partisan_army(game.data.objectives, _victory_facts(state, game))
	if not scored.ok:
		return scored
	state["outcome"] = str(scored.value.winner)
	state["victory"] = scored.value.duplicate(true)
	return Result.success(null)


static func _campaign_city_rules() -> Array:
	var loaded := JsonFile.read(Opening.ROOT + "data/rules.json")
	if not loaded.ok:
		return []
	var raw: Variant = (loaded.value.document as Dictionary).get("cities", [])
	return raw if raw is Array else []


## TFB 5.0a 战役计分事实：城市控制（rules.json cities）+ 死堆里的轴心集团军/坦克集团军 HQ（+1）与
## 中央集团军群 HQ 单位（+2）；西缘退出与紧急增援/STAVKA 未接线，恒 0。
## 07 退却终局事实：四城按 state.victoryLastOccupier（最后占领方）判归苏军；死堆里的德国 HQ 逐个计入。
static func _fighting_retreat_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var last: Dictionary = state.get("victoryLastOccupier", {}) \
		if state.get("victoryLastOccupier") is Dictionary else {}
	var raw_specs: Variant = game.runtime.get("victoryCities", [])
	var cities := {}
	var city_vp := 0
	if raw_specs is Array:
		for raw_spec: Variant in (raw_specs as Array):
			if not raw_spec is Dictionary:
				continue
			var spec: Dictionary = raw_spec
			var name := str(spec.get("name", ""))
			var hex := _hex(game, str(spec.get("hex", "")))
			var points := int(spec.get("points", 0))
			var occupier := str(last.get(hex, ""))
			var held := occupier == "soviet"
			cities[name] = {"hex": hex, "points": points, "lastOccupier": occupier, "held": held}
			if held:
				city_vp += points
	var hq_types: Array = game.runtime.get("germanHqTypes", []) \
		if game.runtime.get("germanHqTypes") is Array else []
	var hq_destroyed := 0
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw: Variant in (dead as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			if str(entry.get("side", "")) != "axis":
				continue
			var profile := _unit_profile(game, entry)
			if str(profile.get("nation", "")) == "Ge" and hq_types.has(str(profile.get("type", ""))):
				hq_destroyed += 1
	return {"cities": cities, "cityVP": city_vp, "germanHqDestroyed": hq_destroyed,
		"germanHqPoints": float(game.runtime.get("germanHqPoints", 0.5))}


static func _campaign_facts(state: Dictionary, game: Dictionary, city_rules: Array) -> Dictionary:
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var resolve_printed := func(printed: String) -> String: return _hex(game, printed)
	var breakdown := Victory.city_breakdown(city_rules, control, game.data.board, resolve_printed)
	var city_vp := 0
	var cities := {}
	if breakdown.ok:
		city_vp = int(breakdown.value.cityVP)
		cities = breakdown.value.cities
	var army_hq := 0
	var army_group_hq := 0
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw: Variant in (dead as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			if str(entry.get("side", "")) != "axis":
				continue
			var profile := _unit_profile(game, entry)
			if str(profile.get("nation", "")) != "Ge":
				continue
			var kind := str(profile.get("type", ""))
			if kind in ["Army", "Pz Army"]:
				army_hq += 1
			elif kind == "Army Group HQ":
				army_group_hq += 1
	return {"cityVP": city_vp, "cities": cities, "eventVP": 0,
		"armyHqLosses": army_hq, "armyGroupHqLosses": army_group_hq, "westExitCorps": 0}


static func _vp_baseline(game: Dictionary, state: Dictionary) -> Dictionary:
	var baseline := {"germanRegiments": [], "partisans": [], "cavalryDivisions": [], "germanAircraft": []}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var id := str(raw_id)
		var unit: Dictionary = units[raw_id]
		var profile := _unit_profile(game, unit)
		if _is_german_regiment(unit, profile):
			var counts := _ground_step_counts(unit, profile)
			baseline.germanRegiments.append({"id": id, "printedSteps": int(counts.printedSteps),
				"initialSteps": int(counts.steps)})
		if _is_partisan(unit, profile):
			baseline.partisans.append(id)
		if str(unit.get("side", "")) == "soviet" and str(profile.get("type", "")) == "Cav Div":
			baseline.cavalryDivisions.append(id)
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	for raw_id: Variant in aircraft:
		if not aircraft[raw_id] is Dictionary:
			continue
		var plane: Dictionary = aircraft[raw_id]
		if str(plane.get("side", "")) != "axis":
			continue
		var profile := _unit_profile(game, plane)
		if str(profile.get("nation", "")) != "Ge":
			continue
		baseline.germanAircraft.append({"id": str(raw_id), "initialSteps": _air_steps(plane)})
	return baseline


static func _victory_facts(state: Dictionary, game: Dictionary) -> Dictionary:
	var baseline: Dictionary = state.get("vpBaseline", {}) if state.get("vpBaseline") is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var dead_ids := {}
	var dead: Variant = state.get("deadPile", [])
	if dead is Array:
		for raw: Variant in (dead as Array):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) != "":
				dead_ids[str((raw as Dictionary).id)] = true

	var air_initial := 0
	var air_live := 0
	var raw_aircraft: Variant = baseline.get("germanAircraft", [])
	if raw_aircraft is Array:
		for raw: Variant in (raw_aircraft as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			air_initial += int(entry.get("initialSteps", 0))
			var plane: Variant = _live_aircraft(state, str(entry.get("id", "")))
			if plane is Dictionary:
				air_live += _air_steps(plane)
	var air_lost := maxi(0, air_initial - air_live)

	var regiment_initial := 0
	var regiment_live := 0
	var raw_regiments: Variant = baseline.get("germanRegiments", [])
	if raw_regiments is Array:
		for raw: Variant in (raw_regiments as Array):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			regiment_initial += int(entry.get("initialSteps", 0))
			var id := str(entry.get("id", ""))
			if units.has(id) and units[id] is Dictionary:
				regiment_live += _live_ground_steps(units[id], entry)
	var regiment_lost := maxi(0, regiment_initial - regiment_live)

	var partisans_destroyed := 0
	var raw_partisans: Variant = baseline.get("partisans", [])
	if raw_partisans is Array:
		for raw: Variant in (raw_partisans as Array):
			if dead_ids.has(str(raw)):
				partisans_destroyed += 1
	var cavalry_destroyed := 0
	var raw_cavalry: Variant = baseline.get("cavalryDivisions", [])
	if raw_cavalry is Array:
		for raw: Variant in (raw_cavalry as Array):
			if dead_ids.has(str(raw)):
				cavalry_destroyed += 1

	var config: Dictionary = game.runtime.get("objectiveHexes", {}) \
		if game.runtime.get("objectiveHexes") is Dictionary else {}
	var gorodok := _hex(game, str(config.get("gorodok", "C41.17")))
	var control: Dictionary = state.get("control", {}) if state.get("control") is Dictionary else {}
	var holder := str(control.get(gorodok, "axis"))
	var axis_at := false
	var soviet_at := false
	for raw_unit: Variant in units.values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("hex", "")) != gorodok:
			continue
		if str(unit.get("side", "")) == "axis":
			axis_at = true
		elif str(unit.get("side", "")) == "soviet":
			soviet_at = true
	if soviet_at and not axis_at:
		holder = "soviet"
	elif axis_at and not soviet_at:
		holder = "axis"
	var soviet_controls_gorodok := holder == "soviet"
	var gorodok_trace := false
	if not soviet_controls_gorodok:
		gorodok_trace = _supply_network(state, "axis", game).has_trace(gorodok, "wheel")
	return {
		"germanAirStepsLost": air_lost,
		"germanRegimentStepsLost": regiment_lost,
		"partisansDestroyed": partisans_destroyed,
		"cavalryDivisionsDestroyed": cavalry_destroyed,
		"gorodokSovietControlled": soviet_controls_gorodok,
		"gorodokAxisTrace": gorodok_trace,
	}


static func _is_german_regiment(unit: Dictionary, profile: Dictionary) -> bool:
	if str(unit.get("side", "")) != "axis" or str(profile.get("nation", "")) != "Ge":
		return false
	var text := "%s %s %s" % [str(profile.get("type", "")), str(unit.get("ref", "")),
		str(unit.get("src", ""))]
	text = text.to_lower()
	return text.contains("rgt") or text.contains("regiment")


static func _is_partisan(unit: Dictionary, profile: Dictionary) -> bool:
	var text := ("%s %s" % [str(unit.get("ref", "")), str(profile.get("type", ""))]).to_lower()
	return text.contains("partisan")


static func _ground_step_counts(unit: Dictionary, profile: Dictionary) -> Dictionary:
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	if printed_re <= 0.0:
		printed_re = 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	return {"printedSteps": printed_steps,
		"steps": maxi(0, printed_steps - int(unit.get("stepsLost", 0)))}


static func _live_ground_steps(unit: Dictionary, entry: Dictionary) -> int:
	if unit.has("steps") and str(unit.get("steps", "")) != "":
		return maxi(0, int(unit.steps))
	var printed := int(entry.get("printedSteps", 0))
	if printed <= 0:
		return int(entry.get("initialSteps", 0))
	return maxi(0, printed - int(unit.get("stepsLost", 0)))


static func _air_steps_lost(plane: Dictionary) -> int:
	if plane.has("stepsLost") and str(plane.get("stepsLost", "")) != "":
		return maxi(0, int(plane.stepsLost))
	if bool(plane.get("reduced", false)):
		return 1
	return 0


static func _air_steps(plane: Dictionary) -> int:
	if plane.has("steps") and str(plane.get("steps", "")) != "":
		return maxi(0, int(plane.steps))
	return maxi(0, 2 - _air_steps_lost(plane))


static func _live_aircraft(state: Dictionary, id: String) -> Variant:
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	if aircraft.has(id) and aircraft[id] is Dictionary:
		return aircraft[id]
	var off_map: Variant = state.get("airOffMap", [])
	if off_map is Array:
		for raw: Variant in (off_map as Array):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
				return raw
	elif off_map is Dictionary and (off_map as Dictionary).has(id):
		return (off_map as Dictionary)[id]
	return null


## 剧本到达表（OCS 13.6）：按印刷日期与阵营列出尚未落盘的条目；落盘结果记入 state.arrivalsPlaced。
## 只列增援（reinforce）组中需要落盘算子的条目：撤编组另行结算；补员/点数/标记类（kind=rp/points/marker）与
## 带 condition 的条件块（如 02 的 5.0a 紧急增援块）不进入常态到达流程。
static func _pending_arrivals(state: Dictionary, game: Dictionary, side: String) -> Array:
	var placed: Array = state.get("arrivalsPlaced", []) if state.get("arrivalsPlaced") is Array else []
	var done := {}
	for raw: Variant in placed:
		if raw is Dictionary:
			done[str((raw as Dictionary).get("key", ""))] = true
	var out: Array = []
	var date := str(state.get("date", ""))
	var groups := Opening.arrivals_on(game.data, date, side)
	for group_index in groups.size():
		var group: Dictionary = groups[group_index]
		## 只有增援（reinforce）组进入到达流程；撤离（withdraw）组由 _apply_scheduled_withdrawals 结算。
		if str(group.get("phase", "reinforce")) != "reinforce":
			continue
		if str(group.get("condition", "")) != "":
			continue
		var entries: Array = group.get("entries", []) if group.get("entries") is Array else []
		for entry_index in entries.size():
			var entry: Dictionary = entries[entry_index]
			## 补员/点数/标记类（kind=rp/points/marker 等）不占盘面算子，由 _apply_arrival_grants 记账。
			if str(entry.get("kind", "")) != "":
				continue
			var key := "%s|%s|%d|%d" % [date, side, group_index, entry_index]
			if done.has(key):
				continue
			var row: Dictionary = {"key": key, "ref": str(entry.get("ref", "")), "count": int(entry.get("count", 1)),
				"channel": str(group.get("channel", "")), "note": str(entry.get("note", ""))}
			for extra_key: String in ["reward", "pool", "until"]:
				if str(entry.get(extra_key, "")) != "":
					row[extra_key] = str(entry.get(extra_key, ""))
			out.append(row)
	return out


## 到达落点的盘面事实：剧本范围内、可卸车格、该格是否有敌方战斗单位；02 起另报抵达渠道所需的本方设施。
## 01 起支持：同编制单位所在且单位自身在 Trace 的格（formationChannel）、AGN 标记以西的北缘道路格（northEdgeChannel）。
const ARRIVAL_FORMATION_TRACE_CHANNEL := "place with any unit of their formation in trace supply"
const ARRIVAL_NORTH_EDGE_WEST_AGN_CHANNEL := "any north map-edge road hex west of the agn marker"


static func _arrival_hex_facts(state: Dictionary, game: Dictionary, side: String, hex: String,
		ref: String = "", channel: String = "") -> Dictionary:
	var lowered := channel.strip_edges().to_lower()
	var formation := _ref_formation(game, ref) if lowered == ARRIVAL_FORMATION_TRACE_CHANNEL else ""
	var formation_unit := false
	var trace_unit: Dictionary = {}
	var enemy_combat := false
	var front_hq := false
	var army_hq := false
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("hex", "")) != hex:
			continue
		if str(unit.get("side", "")) != side:
			if bool(unit.get("combat", false)):
				enemy_combat = true
			continue
		var profile := _unit_profile(game, unit)
		var kind := str(profile.get("type", ""))
		if kind == "Front":
			front_hq = true
		elif kind in ["Army", "Pz Army", "Army Group HQ"]:
			army_hq = true
		if formation != "" and _unit_formation(unit, profile) == formation and trace_unit.is_empty():
			formation_unit = true
			trace_unit = unit
	var in_trace := false
	if formation_unit:
		in_trace = _supply_network(state, side, game).has_trace(hex, "wheel", trace_unit)
	var north_edge_ok := false
	if lowered == ARRIVAL_NORTH_EDGE_WEST_AGN_CHANNEL:
		north_edge_ok = _north_edge_road_hexes_west_of_agn(state, game).has(hex)
	return {"inPlay": _in_play(game, hex), "detrainable": _detrainable_hex(state, game, hex),
		"enemyCombat": enemy_combat, "frontHq": front_hq, "armyHq": army_hq,
		"airBase": _friendly_airbase_hexes(game, side).has(hex), "named": hex,
		"formationUnit": formation_unit, "inTrace": in_trace, "northEdgeRoadWestOfAgn": north_edge_ok}


static func _ref_formation(game: Dictionary, ref: String) -> String:
	if ref == "":
		return ""
	var wrapper: Variant = game.data.counters.get(ref, {})
	if not wrapper is Dictionary or not (wrapper as Dictionary).get("definition") is Dictionary:
		return ""
	var raw: Variant = ((wrapper as Dictionary).definition as Dictionary).get("formation", null)
	return "" if raw == null else str(raw)


static func _unit_formation(unit: Dictionary, profile: Dictionary) -> String:
	var raw: Variant = unit.get("formation", null)
	if raw != null and str(raw) != "":
		return str(raw)
	var profile_raw: Variant = profile.get("formation", null)
	return "" if profile_raw == null else str(profile_raw)


## 01 5 Feb：2 Gd Cav Corps / 7 Gd Cav Corps 的 1459 / 1816 SU Bn 落在同编制单位所在且 Trace 的格。
static func _formation_arrival_hexes(state: Dictionary, game: Dictionary, side: String, ref: String) -> Array:
	var formation := _ref_formation(game, ref)
	if formation == "":
		return []
	var out: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or out.has(hex) or not _in_play(game, hex):
			continue
		if _unit_formation(unit, _unit_profile(game, unit)) == formation:
			out.append(hex)
	out.sort()
	return out


## 北缘（row 35）有道路的格；只算剧本范围内格，再筛 AGN 标记物理位置以西。
static func _north_row_road_hexes(game: Dictionary) -> Array:
	var cached: Variant = game.get("_northRowRoadHexes", null)
	if cached is Array:
		return cached
	var board: Dictionary = game.data.board
	var seen := {}
	for raw_edge: Variant in (board.get("edges", {}) as Dictionary).values():
		if not raw_edge is Dictionary or not bool((raw_edge as Dictionary).get("road_present", false)):
			continue
		var edge: Dictionary = raw_edge
		for key: String in ["hex_a", "hex_b"]:
			var hex := str(edge.get(key, ""))
			if hex == "" or seen.has(hex):
				continue
			var row: Variant = (board.hexes.get(hex, {}) as Dictionary).get("row", -1)
			if row != null and int(row) == 35:
				seen[hex] = true
	var out: Array = seen.keys()
	out.sort()
	game["_northRowRoadHexes"] = out
	return out


static func _north_edge_road_hexes_west_of_agn(state: Dictionary, game: Dictionary) -> Array:
	var positions: Dictionary = state.get("markerPositions", {}) \
		if state.get("markerPositions", {}) is Dictionary else {}
	var marker_hex := str(positions.get("agn", ""))
	var board: Dictionary = game.data.board
	if marker_hex == "" or not board.hexes.has(marker_hex):
		return []
	var marker_px: Array = board.hexes[marker_hex].get("center_px", [])
	if marker_px.size() < 1:
		return []
	var marker_x := float(marker_px[0])
	var out: Array = []
	for raw_hex: Variant in _north_row_road_hexes(game):
		var hex := str(raw_hex)
		if not _in_play(game, hex):
			continue
		var row_px: Array = (board.hexes.get(hex, {}) as Dictionary).get("center_px", [])
		if row_px.size() >= 1 and float(row_px[0]) < marker_x:
			out.append(hex)
	return out


## 本方在盘的方面军/集团军级 HQ 所在格（02 到达表 “Any Front HQ” / “Any Army or Army Group HQ”）。
static func _arrival_hq_hexes(state: Dictionary, game: Dictionary, side: String, front_only: bool) -> Array:
	var kinds: Array = ["Front"] if front_only else ["Army", "Pz Army", "Army Group HQ"]
	var out: Array = []
	for raw: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or out.has(hex) or not _in_play(game, hex):
			continue
		if str(_unit_profile(game, unit).get("type", "")) in kinds:
			out.append(hex)
	out.sort()
	return out


## 到达落点候选格（按渠道）：04 “Any detrainable hex” 全图可卸车格；02 起支持方面军 HQ 格、
## 集团军/集团军群 HQ 格、本方地图空军基地格与点名印刷格（“A1.10 or A9.01”）；飞机条目剔除已达 §14.2a 活跃上限的基地。
static func _arrival_hexes(state: Dictionary, game: Dictionary, side: String, channel: String,
		ref: String = "", count: int = 1) -> Array:
	var lowered := channel.strip_edges().to_lower()
	var candidates: Array = []
	if lowered == "any front hq":
		candidates = _arrival_hq_hexes(state, game, side, true)
	elif lowered == "any army or army group hq":
		candidates = _arrival_hq_hexes(state, game, side, false)
	elif lowered == "at any air base":
		candidates = _friendly_airbase_hexes(game, side)
	elif lowered == "any detrainable hex":
		candidates = _detrainable_hexes(state, game)
	elif lowered == ARRIVAL_FORMATION_TRACE_CHANNEL:
		candidates = _formation_arrival_hexes(state, game, side, ref)
	elif lowered == ARRIVAL_NORTH_EDGE_WEST_AGN_CHANNEL:
		candidates = _north_edge_road_hexes_west_of_agn(state, game)
	else:
		for token: Variant in Reinforcements.named_hex_tokens(channel):
			var hex := _hex(game, str(token))
			if _in_play(game, hex) and not candidates.has(hex):
				candidates.append(hex)
	var aircraft_entry := false
	if ref != "" and game.data.counters.has(ref):
		var counter_row: Dictionary = game.data.counters[ref]
		if counter_row.get("definition") is Dictionary:
			aircraft_entry = _arrival_is_aircraft(counter_row.definition)
	var out: Array = []
	for raw_hex: Variant in candidates:
		var hex := str(raw_hex)
		if aircraft_entry and lowered == "at any air base" \
				and not _airbase_capacity_ok(state, game, side, hex, maxi(1, count)):
			continue
		if Reinforcements.arrival_hex_allowed(channel, _arrival_hex_facts(state, game, side, hex, ref, channel)):
			out.append(hex)
	return out


static func _arrival_is_aircraft(profile: Dictionary) -> bool:
	return str(profile.get("type", "")) in ["Fighter", "Tactical Bomber", "Strategic Bomber", "Transport"]


## 剧本 setup.features 中本方空军基地格的等级（1–3；非本方基地返回 0）。
static func _airbase_level(game: Dictionary, side: String, hex: String) -> int:
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	for level in [1, 2, 3]:
		var key := "%s_level%d_air_bases" % [side, level] if side == "axis" else "level%d_air_bases" % level
		var rows: Variant = features.get(key, [])
		if not rows is Array:
			continue
		for raw_printed: Variant in (rows as Array):
			if _hex(game, str(raw_printed)) == hex:
				return level
	return 0


## §14.2a：基地格内该方处于激活状态的飞机数（state.aircraft）。
static func _active_aircraft_at(state: Dictionary, side: String, hex: String) -> int:
	var out := 0
	var aircraft: Variant = state.get("aircraft", {})
	if not aircraft is Dictionary:
		return 0
	for raw: Variant in (aircraft as Dictionary).values():
		if not raw is Dictionary:
			continue
		var plane: Dictionary = raw
		if str(plane.get("side", "")) == side and str(plane.get("hex", "")) == hex \
				and bool(plane.get("active", false)):
			out += 1
	return out


## OCS §14.2a：该基地再落入 count 架 active 飞机后不得超过 4+基地等级。
static func _airbase_capacity_ok(state: Dictionary, game: Dictionary, side: String, hex: String,
		count: int) -> bool:
	var level := _airbase_level(game, side, hex)
	var airstrip := _is_airstrip_hex(game, side, hex)
	if level <= 0 and not airstrip:
		return false
	return _active_aircraft_at(state, side, hex) + count <= Airbase.active_stack_limit(level, airstrip)


## 到达表落盘（如 04 的 5 Apr 轴心 “Any detrainable hex”、02 的 27 回合 OOA）：建算子并记台账，重复放置被拒。
## 02 起到达条目可能是飞机（At any Air Base）：写入 state.aircraft 并置 active=true（1.8a 首回合后按天气/规则到场即激活）。
static func _apply_tfb_arrival(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	if state.kind != "playing" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("tfb:arrival-window", "只能在本方增援阶段放置到达表单位")
	var pending := _pending_arrivals(state, game, side)
	if pending.is_empty():
		return Result.failure("tfb:arrival-none", "本回合没有待放置的到达表单位")
	var wanted := str(action.get("ref", ""))
	var entry: Dictionary = {}
	for raw: Variant in pending:
		if raw is Dictionary and (wanted == "" or str((raw as Dictionary).get("ref", "")) == wanted):
			entry = raw
			break
	if entry.is_empty():
		return Result.failure("tfb:arrival-none", "到达表中没有该单位：%s" % wanted)
	var raw_hex := str(action.get("hex", "")).strip_edges()
	var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
	if not Reinforcements.arrival_hex_allowed(str(entry.get("channel", "")),
			_arrival_hex_facts(state, game, side, hex, str(entry.get("ref", "")), str(entry.get("channel", "")))):
		return Result.failure("tfb:arrival-hex", "到达落点不符合该条目的到达渠道：%s" % str(entry.get("channel", "")))
	if str(entry.get("reward", "")) == "alert":
		return _apply_alert_arrival(state, side, entry, hex, game)
	var ref := str(entry.get("ref", ""))
	if not game.data.counters.has(ref) or not (game.data.counters[ref] as Dictionary).get("definition") is Dictionary:
		return Result.failure("tfb:arrival-counter", "到达表单位缺少算子定义：%s" % ref)
	var counter: Dictionary = game.data.counters[ref]
	if _arrival_is_aircraft(counter.definition):
		var air_count := maxi(1, int(entry.get("count", 1)))
		if not _airbase_capacity_ok(state, game, side, hex, air_count):
			return Result.failure("tfb:airbase-capacity",
				"空军基地 %s 的活跃飞机将超过 §14.2a 上限（4+基地等级）" % hex)
		if not state.get("aircraft") is Dictionary:
			state["aircraft"] = {}
		for _index in air_count:
			var air_id := "%s:arr-air:%d" % [str(state.scenarioId), (state.arrivalsPlaced as Array).size() + 1]
			state.aircraft[air_id] = {"id": air_id, "ref": ref, "definition": counter.definition.id,
				"sourceWork": counter.sourceWork, "side": side, "hex": hex, "mapGroup": "tfb",
				"active": true, "reduced": false}
			(state.arrivalsPlaced as Array).append({"key": str(entry.get("key", "")), "ref": ref,
				"hex": hex, "aircraftId": air_id, "turn": int(state.get("turn", 1)), "date": str(state.get("date", ""))})
		return Result.success(state)
	for _index in maxi(1, int(entry.get("count", 1))):
		var id := "%s:arr:%d" % [str(state.scenarioId), (state.arrivalsPlaced as Array).size() + 1]
		state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork, "side": side, "hex": hex, "mapGroup": "tfb",
			"formation": "" if counter.definition.get("formation") == null else str(counter.definition.get("formation")),
			"reduced": false, "organic": false}, counter.definition)
		(state.arrivalsPlaced as Array).append({"key": str(entry.get("key", "")), "ref": ref,
			"hex": hex, "unitId": id, "turn": int(state.get("turn", 1)), "date": str(state.get("date", ""))})
	return Result.success(state)


## 07 退却：到达表的随机 Alert（如 12 Nov 2x Infantry Alert；19 Nov Random PG Alert）无放回抽取并立即落盘。
static func _apply_alert_arrival(state: Dictionary, side: String, entry: Dictionary, hex: String,
		game: Dictionary) -> Dictionary:
	var pool_name := str(entry.get("pool", ""))
	var active_pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
	if pool_name == "" or not active_pools.get(pool_name) is Dictionary:
		return Result.failure("tfb:arrival-alert-pool", "到达表随机 Alert 没有对应算子池：%s" % pool_name)
	var counts: Dictionary = active_pools[pool_name]
	var until := str(entry.get("until", ""))
	var count := maxi(1, int(entry.get("count", 1)))
	var candidates := _alert_candidates_until(counts, until)
	if candidates.size() < count:
		return Result.failure("tfb:arrival-alert-pool", "对应 Alert 算子池余量不足")
	var drawn := PoolDraw.draw_without_replacement(state.rng, candidates, count)
	if not drawn.ok:
		return drawn
	var key := str(entry.get("key", ""))
	for raw_draw: Variant in (drawn.value.draws as Array):
		var ref := str((raw_draw as Dictionary).get("item", ""))
		if not game.data.counters.has(ref) or not (game.data.counters[ref] as Dictionary).get("definition") is Dictionary:
			return Result.failure("tfb:arrival-alert-pool", "Alert 算子池引用了不存在的算子：%s" % ref)
		var counter: Dictionary = game.data.counters[ref]
		var id := "%s:alert-arr:%d" % [str(state.scenarioId),
			(state.alertDraws as Array).size() + (state.arrivalsPlaced as Array).size() + 1]
		state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
			"sourceWork": counter.sourceWork, "side": side, "hex": hex, "mapGroup": "tfb",
			"formation": "" if counter.definition.get("formation") == null else str(counter.definition.get("formation")),
			"reduced": false, "organic": false}, counter.definition)
		counts[ref] = int(counts[ref]) - 1
		(state.arrivalsPlaced as Array).append({"key": key, "ref": ref, "hex": hex, "unitId": id,
			"turn": int(state.get("turn", 1)), "date": str(state.get("date", "")), "arrival": true,
			"pool": pool_name, "reward": "alert"})
		var record := {"die": 0, "fixedPool": true, "pool": pool_name, "item": ref, "hex": hex,
			"unitId": id, "arrival": true}
		if until != "":
			record["until"] = until
		(state.alertDraws as Array).append(record)
	active_pools[pool_name] = counts
	state["alertPools"] = active_pools
	if pool_name == "pg_ag":
		state["alertCandidates"] = _pool_candidates(counts)
	state.rng = drawn.value.rng
	return Result.success(state)


static func _arrival_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return {}
	var pending := _pending_arrivals(state, game, side)
	if pending.is_empty():
		return {}
	var entries: Array = []
	for raw: Variant in pending:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var row: Dictionary = {"key": str(entry.get("key", "")), "ref": str(entry.get("ref", "")),
			"count": int(entry.get("count", 1)), "channel": str(entry.get("channel", "")),
			"note": str(entry.get("note", "")),
			"hexes": _arrival_hexes(state, game, side, str(entry.get("channel", "")),
				str(entry.get("ref", "")), int(entry.get("count", 1)))}
		for extra_key: String in ["reward", "pool", "until"]:
			if str(entry.get(extra_key, "")) != "":
				row[extra_key] = str(entry.get(extra_key, ""))
		entries.append(row)
	return {"entries": entries}


## 图外空军基地配置：04 单盒（offMapAirBase）；07 双方各一盒（offMapAirBases 数组）。传 side 取该方盒子。
static func _offmap_air_config(game: Dictionary, side: String = "") -> Dictionary:
	var list: Array = []
	var raw_list: Variant = game.runtime.get("offMapAirBases", [])
	if raw_list is Array:
		for raw: Variant in (raw_list as Array):
			if raw is Dictionary:
				list.append(raw)
	if list.is_empty():
		var single: Variant = game.runtime.get("offMapAirBase", {})
		if single is Dictionary and not (single as Dictionary).is_empty():
			list.append(single)
	if list.is_empty():
		return {}
	if side == "":
		return list[0]
	for raw: Variant in list:
		if str((raw as Dictionary).get("side", "")) == side:
			return raw
	return {}


## 图外空军基地到地图格的格距：剧本给定“距东界/西界 N 格”+ 边界带各格到目标格的六角距离最小值。
static func _offmap_air_cfg_distance(game: Dictionary, hex: String, cfg: Dictionary) -> int:
	if cfg.is_empty():
		return -1
	var board: Dictionary = game.data.board
	var edge_col := int(cfg.get("eastCol", cfg.get("westCol", 35)))
	var best := 999
	for row in range(int(cfg.get("minRow", 5)), int(cfg.get("maxRow", 27)) + 1):
		var edge_hex := _hex(game, "%s%02d.%02d" % [str(cfg.get("map", "C")), edge_col, row])
		if board.hexes.has(edge_hex):
			best = mini(best, _offmap_grid_distance(game, edge_hex, hex))
	return int(cfg.get("distance", 40)) + best if best < 999 else -1


## 跨图幅六角格距：TFB 四图幅 A/B 与 C/D 横向各 62 列，同排右侧图幅列偏移 +62；用统一列号算轴距。
static func _offmap_grid_distance(game: Dictionary, from_hex: String, to_hex: String) -> int:
	var board: Dictionary = game.data.board
	var normalized_to := _hex(game, to_hex)
	var a: Dictionary = board.hexes.get(from_hex, {})
	var b: Dictionary = board.hexes.get(normalized_to, {})
	if a.is_empty() or b.is_empty():
		return 999
	var right_panels: Array = ["B", "D"]
	var a_col := int(a.get("col", 0)) + (62 if str(a.get("panel", "")) in right_panels else 0)
	var b_col := int(b.get("col", 0)) + (62 if str(b.get("panel", "")) in right_panels else 0)
	if a_col <= 0 or b_col <= 0:
		return 999
	var a_row := int(a.get("row", 0))
	var b_row := int(b.get("row", 0))
	var aq := a_col
	var ar := a_row - int(floor(float(a_col - 1) / 2.0))
	var bq := b_col
	var br := b_row - int(floor(float(b_col - 1) / 2.0))
	var q := aq - bq
	var r := ar - br
	return maxi(maxi(absi(q), absi(r)), absi(q + r))


static func _offmap_air_distance(game: Dictionary, hex: String, side: String = "") -> int:
	return _offmap_air_cfg_distance(game, hex, _offmap_air_config(game, side))


## 剧本范围内的简易机场（§15.2：容量固定 4、整备 1 架、无防空值）。
static func _is_airstrip_hex(game: Dictionary, side: String, hex: String) -> bool:
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	var key := "axis_air_strips" if side == "axis" else "air_strips"
	var rows: Variant = features.get(key, [])
	if not rows is Array:
		return false
	for raw_printed: Variant in (rows as Array):
		if _hex(game, str(raw_printed)) == hex:
			return true
	return false


## 本方在剧本范围内的地图空军基地格（与初设“任意空军基地”放置同一张表，含简易机场）。
static func _friendly_airbase_hexes(game: Dictionary, side: String) -> Array:
	var features: Dictionary = game.data.setup.get("features", {}) \
		if game.data.setup.get("features") is Dictionary else {}
	var prefixes: Array = ["%s_level1_air_bases" % side, "%s_level2_air_bases" % side,
		"%s_level3_air_bases" % side] \
		if side == "axis" else ["level1_air_bases", "level2_air_bases", "level3_air_bases"]
	prefixes.append("axis_air_strips" if side == "axis" else "air_strips")
	var out: Array = []
	for key: String in prefixes:
		var rows: Variant = features.get(key, [])
		if not rows is Array:
			continue
		for raw_printed: Variant in (rows as Array):
			var hex := _hex(game, str(raw_printed))
			if _in_play(game, hex) and not out.has(hex):
				out.append(hex)
	out.sort()
	return out


## 剧本 4：图外空军基地盒内免费整备（§14.1d、15.1A；不限容量）。只能整备本方停在该盒内的非激活飞机。
static func _apply_air_refit_box(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	var cfg := _offmap_air_config(game, side)
	var box := Airfield.box_of(cfg, side)
	if state.kind != "playing" or box == "":
		return Result.failure("tfb:offmap-refit-box", "本方没有剧本配置的图外空军基地")
	var off_map: Variant = state.get("airOffMap", [])
	var candidates: Array = []
	if off_map is Array:
		for raw: Variant in (off_map as Array):
			if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side \
					and str((raw as Dictionary).get("box", "")) == box:
				candidates.append(raw)
	var wanted: Array = action.get("aircraftIds", []) if action.get("aircraftIds") is Array else []
	var scoped: Array = candidates
	if not wanted.is_empty():
		scoped = []
		for raw: Variant in candidates:
			if wanted.has(str((raw as Dictionary).get("id", ""))):
				scoped.append(raw)
		if scoped.is_empty():
			return Result.failure("tfb:offmap-refit-roster", "所选飞机不在本方图外空军基地盒内")
	var picked: Array = []
	for raw: Variant in scoped:
		var row: Dictionary = raw
		var verdict := Airfield.refit_verdict({"inOffMapBox": true, "side": side,
			"cfgSide": str(cfg.get("side", "")), "phase": str(state.cursor.get("phase", "")),
			"active": row.get("active", false) == true, "freeRefit": cfg.get("freeRefit", false) == true,
			"unlimited": cfg.get("unlimited", false) == true})
		if not verdict.ok:
			if not wanted.is_empty() or str(verdict.get("errorCode", "")) != "tfb:offmap-refit-active":
				return verdict
			continue
		picked.append(row)
	if picked.is_empty():
		return Result.failure("tfb:offmap-refit-roster", "图外空军基地没有待整备的己方非激活飞机")
	for row: Dictionary in picked:
		row["active"] = true
	return Result.success(state)


## §14.11 基地转移：图外空军基地盒 ↔ 地图本方空军基地（两倍航程；激活规则走 Aircraft）。
static func _apply_air_transfer(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if Turn.actor(state) != side or side.is_empty():
		return Result.failure("turn:actor", "当前由另一方执行")
	if bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return Result.failure("tfb:finished", "剧本已结束")
	var cfg := _offmap_air_config(game, side)
	var box := Airfield.box_of(cfg, side)
	if state.kind != "playing" or box == "":
		return Result.failure("tfb:air-transfer-box", "本方没有剧本配置的图外空军基地")
	if str(state.cursor.get("phase", "")) != Phase.MOVEMENT:
		return Result.failure("tfb:air-transfer-phase", "基地转移只在移动阶段进行（14.11）")
	var aircraft_id := str(action.get("aircraftId", action.get("id", "")))
	var direction := str(action.get("direction", "")).strip_edges().to_lower()
	var definitions := _standard_definitions(game)
	var off_map: Array = state.get("airOffMap", []) if state.get("airOffMap") is Array else []
	var aircraft: Dictionary = state.get("aircraft", {}) if state.get("aircraft") is Dictionary else {}
	if direction == "":
		direction = "to-map" if str(action.get("hex", "")) != "" else "to-box"
	if direction == "to-map":
		var index := -1
		var row: Dictionary = {}
		for i in off_map.size():
			if off_map[i] is Dictionary and str((off_map[i] as Dictionary).get("id", "")) == aircraft_id \
					and str((off_map[i] as Dictionary).get("side", "")) == side \
					and str((off_map[i] as Dictionary).get("box", "")) == box:
				index = i
				row = off_map[i]
				break
		if index < 0:
			return Result.failure("tfb:air-transfer-roster", "该机不在本方图外空军基地盒内")
		var raw_hex := str(action.get("hex", "")).strip_edges()
		var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
		if not _friendly_airbase_hexes(game, side).has(hex):
			return Result.failure("tfb:air-transfer-target", "目标格不是本方在剧本范围内的空军基地")
		var checked := _air_transfer_check(row, _offmap_air_distance(game, hex, side), definitions, side)
		if not checked.ok:
			return checked
		off_map.remove_at(index)
		row["hex"] = hex
		row["box"] = ""
		row["mapGroup"] = "tfb"
		row["active"] = bool(checked.value.keepsActive)
		aircraft[aircraft_id] = row
		state["aircraft"] = aircraft
		state["airOffMap"] = off_map
		return Result.success(state)
	if direction == "to-box":
		if not aircraft.has(aircraft_id) or not aircraft[aircraft_id] is Dictionary:
			return Result.failure("tfb:air-transfer-roster", "该机不在本方地图空军基地")
		var row: Dictionary = aircraft[aircraft_id]
		if str(row.get("side", "")) != side:
			return Result.failure("tfb:air-transfer-roster", "该机不属于本方")
		var hex := str(row.get("hex", ""))
		if not _friendly_airbase_hexes(game, side).has(hex):
			return Result.failure("tfb:air-transfer-roster", "该机不在本方地图空军基地，不能转移进图外基地")
		var checked := _air_transfer_check(row, _offmap_air_distance(game, hex, side), definitions, side)
		if not checked.ok:
			return checked
		aircraft.erase(aircraft_id)
		row["hex"] = ""
		row["box"] = box
		row["mapGroup"] = ""
		row["active"] = bool(checked.value.keepsActive)
		off_map.append(row)
		state["aircraft"] = aircraft
		state["airOffMap"] = off_map
		return Result.success(state)
	return Result.failure("tfb:air-transfer-direction", "未知的转场方向")


static func _air_transfer_check(row: Dictionary, distance: int, definitions: Dictionary,
		side: String) -> Dictionary:
	if str(row.get("side", "")) != side:
		return Result.failure("tfb:air-transfer-roster", "该机不属于本方")
	if row.get("active", false) != true:
		return Result.failure("tfb:air-transfer-active", "只有激活飞机可执行基地转移（14.1a）")
	var definition: Dictionary = definitions.get(str(row.get("ref", "")), {})
	return Airfield.transfer_verdict({"distance": distance,
		"printedRange": int(definition.get("rangeHexes", 0)),
		"airType": str(definition.get("aircraftType", ""))})


## 图外空军基地对局控件数据：整备阶段给盒内飞机清单，移动阶段给可转场的盒内/地图飞机与地图基地。
static func _air_box_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var cfg := _offmap_air_config(game, side)
	var box := Airfield.box_of(cfg, side)
	if box == "" or bool(state.get("ended", false)) or str(state.get("outcome", "")) != "":
		return {}
	var phase := str(state.cursor.get("phase", ""))
	if phase != Phase.AIRCRAFT_REFIT and phase != Phase.MOVEMENT:
		return {}
	var definitions := _standard_definitions(game)
	var box_planes: Array = []
	var off_map: Variant = state.get("airOffMap", [])
	if off_map is Array:
		for raw: Variant in (off_map as Array):
			if not (raw is Dictionary):
				continue
			var row: Dictionary = raw
			if str(row.get("side", "")) != side or str(row.get("box", "")) != box:
				continue
			box_planes.append({"id": str(row.get("id", "")), "ref": str(row.get("ref", "")),
				"active": row.get("active", false) == true,
				"label": "%s%s" % [str(row.get("ref", "")), "" if row.get("active", false) == true else "（非激活）"]})
	var map_bases := _friendly_airbase_hexes(game, side)
	var map_planes: Array = []
	var aircraft: Variant = state.get("aircraft", {})
	if aircraft is Dictionary:
		for raw_id: Variant in (aircraft as Dictionary):
			var piece: Variant = (aircraft as Dictionary)[raw_id]
			if not (piece is Dictionary):
				continue
			var row: Dictionary = piece
			var hex := str(row.get("hex", ""))
			if str(row.get("side", "")) != side or not map_bases.has(hex):
				continue
			map_planes.append({"id": str(row.get("id", raw_id)), "ref": str(row.get("ref", "")),
				"hex": hex, "active": row.get("active", false) == true,
				"label": "%s @ %s%s" % [str(row.get("ref", "")), hex,
					"" if row.get("active", false) == true else "（非激活）"]})
	box_planes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.label) < str(b.label))
	map_planes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.label) < str(b.label))
	var refit_ready := 0
	for raw: Variant in box_planes:
		if raw is Dictionary and (raw as Dictionary).get("active", false) != true:
			refit_ready += 1
	return {"box": box, "phase": phase, "boxPlanes": box_planes, "mapPlanes": map_planes,
		"mapBases": map_bases, "refitReady": refit_ready}


## TFB §2.4c + 剧本 5：轴心每回合 2 SP 放到任意处于追溯补给的 HQ，并掷 1D6 抽 1 个 Alert 单位。
static func _apply_axis_reinforcement(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if side != "axis" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("tfb:reinforcement-window", "只能在轴心增援阶段执行")
	var config: Dictionary = state.get("axisReinforcementConfig", {}) if state.get("axisReinforcementConfig") is Dictionary else {}
	if config.is_empty():
		return Result.failure("tfb:reinforcement-config", "本剧本没有轴心增援配额")
	var status := _axis_reinforcement_status(state)
	var raw_hex := str(action.get("hex", ""))
	var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
	var legal: Array = state.get("axisReinforcementHqs", []) if state.get("axisReinforcementHqs") is Array else []
	if not legal.has(hex):
		return Result.failure("tfb:reinforcement-hq", "只能放在处于追溯补给中的 HQ")
	match str(action.type):
		"tfb-reinforce-sp":
			var total := int(config.get("sp", 0))
			var amount := int(action.get("sp", 1))
			var remaining := maxi(0, total - int(status.sp))
			if amount < 1 or amount > remaining:
				return Result.failure("tfb:reinforcement-sp", "本回合可放置的 SP 不足")
			_deposit(state, "axis", hex, amount * 4)
			status.sp = int(status.sp) + amount
			return Result.success(state)
		"tfb-reinforce-pax":
			var pax_total := int(config.get("pax", 0))
			var pax_amount := int(action.get("pax", 1))
			var pax_remaining := maxi(0, pax_total - int(status.get("pax", 0)))
			if pax_amount < 1 or pax_amount > pax_remaining:
				return Result.failure("tfb:reinforcement-pax", "本回合可放置的 Pax 不足")
			if not state.replacements.has("axis"):
				state.replacements["axis"] = {"pax": 0}
			state.replacements.axis["pax"] = int(state.replacements.axis.get("pax", 0)) + pax_amount
			state.replacements.axis["hex"] = hex
			status["pax"] = int(status.get("pax", 0)) + pax_amount
			return Result.success(state)
		"tfb-reinforce-alert":
			if int(status.alerts) >= int(config.get("alertDraws", 0)):
				return Result.failure("tfb:reinforcement-alert", "本回合 Alert 单位已抽取")
			var fixed_pool := str(config.get("alertPool", ""))
			var fixed_until := str(config.get("alertUntil", ""))
			var die := 0
			var draw_rng: Variant = state.rng
			var pool_name := fixed_pool
			if fixed_pool == "":
				var rolled := Rng.roll_die(state.rng)
				if not rolled.ok:
					return rolled
				die = int(rolled.value.value)
				draw_rng = rolled.value.rng
				var die_pools: Dictionary = state.get("alertDiePools", {}) if state.get("alertDiePools") is Dictionary else {}
				pool_name = str(die_pools.get(str(die), ""))
			var active_pools: Dictionary = state.get("alertPools", {}) if state.get("alertPools") is Dictionary else {}
			if pool_name.is_empty() or not active_pools.get(pool_name) is Dictionary:
				return Result.failure("tfb:reinforcement-alert-pool", "Alert 掷骰结果没有对应算子池")
			var counts: Dictionary = active_pools[pool_name]
			var candidates := _alert_candidates_until(counts, fixed_until)
			if candidates.is_empty():
				return Result.failure("tfb:reinforcement-alert-pool", "对应 Alert 算子池已空")
			var drawn := PoolDraw.draw_without_replacement(draw_rng, candidates, 1)
			if not drawn.ok:
				return drawn
			var entry: Dictionary = drawn.value.draws[0]
			var ref: String = str(entry.item)
			if not game.data.counters.has(ref) or not (game.data.counters[ref] as Dictionary).get("definition") is Dictionary:
				return Result.failure("tfb:reinforcement-alert-pool", "Alert 算子池引用了不存在的算子：%s" % ref)
			var counter: Dictionary = game.data.counters[ref]
			var id := "%s:alert:%d" % [str(state.scenarioId), (state.alertDraws as Array).size() + 1]
			state.units[id] = Counter.ground({"id": id, "ref": ref, "definition": counter.definition.id,
				"sourceWork": counter.sourceWork, "side": "axis", "hex": hex, "mapGroup": "tfb",
				"formation": "" if counter.definition.get("formation") == null else str(counter.definition.get("formation")),
				"reduced": false, "organic": false}, counter.definition)
			counts[ref] = int(counts[ref]) - 1
			active_pools[pool_name] = counts
			state.alertPools = active_pools
			if pool_name == "pg_ag":
				state.alertCandidates = _pool_candidates(counts)
			state.rng = drawn.value.rng
			var record := {"die": die, "pool": pool_name, "item": ref, "hex": hex, "unitId": id}
			if fixed_pool != "":
				record["fixedPool"] = true
			if fixed_until != "":
				record["until"] = fixed_until
			state.alertDraws.append(record)
			status.alerts = int(status.alerts) + 1
			status.draws.append(record.duplicate(true))
			return Result.success(state)
	return Result.failure("tfb:reinforcement", "无法识别轴心增援动作")


static func _axis_reinforcement_status(state: Dictionary) -> Dictionary:
	var config: Dictionary = state.get("axisReinforcementConfig", {}) if state.get("axisReinforcementConfig") is Dictionary else {}
	if config.is_empty():
		return {}
	var turn := int(state.get("turn", 1))
	var current: Variant = state.get("axisReinforcement", {})
	if not current is Dictionary or int((current as Dictionary).get("turn", -1)) != turn:
		current = {"turn": turn, "sp": 0, "alerts": 0, "pax": 0, "draws": []}
		state["axisReinforcement"] = current
	return current


## 处于追溯补给中的轴心 HQ 格；剧本 5 作为 SP 与 Alert 单位的合法放置格。
## 通规 §13.1a：DG 不影响 HQ 特殊功能，处于 DG 的 HQ 仍按正常补给网络判定。
static func _legal_reinforcement_hqs(state: Dictionary, side: String, game: Dictionary) -> Array:
	## 07 退却：轴心增援落点固定为剧本点名的印刷格（如 C60.12 / C61.14），不走 HQ 追溯。
	if side == "axis":
		var cfg_raw: Variant = game.runtime.get("axisReinforcement", {})
		var cfg: Dictionary = cfg_raw if cfg_raw is Dictionary else {}
		if cfg.get("hexes") is Array and not (cfg.get("hexes") as Array).is_empty():
			var fixed: Array = []
			for raw_printed: Variant in (cfg.get("hexes") as Array):
				var fixed_hex := _hex(game, str(raw_printed))
				if not _in_play(game, fixed_hex) or fixed.has(fixed_hex):
					continue
				## OCS 13.6b：增援不得落在含敌方战斗单位的格（可落敌方 ZOC）。
				if bool(_arrival_hex_facts(state, game, side, fixed_hex).get("enemyCombat", false)):
					continue
				fixed.append(fixed_hex)
			fixed.sort()
			return fixed
	var network := _supply_network(state, side, game)
	var seen := {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if str(unit.get("side", "")) != side or hex.is_empty():
			continue
		if not _is_hq_profile(_unit_profile(game, unit)) or not _in_play(game, hex):
			continue
		if network.has_trace(hex, "wheel", unit):
			seen[hex] = true
	var out := seen.keys()
	out.sort()
	return out


## 03 维捷布斯克：苏军每回合可变补员 SP 台账（3 SP 放任意处于 Trace Supply 的集团军 HQ，可任意分配）。
static func _soviet_reinforcement_status(state: Dictionary) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var current: Variant = state.get("sovietReinforcement", {})
	if not current is Dictionary or int((current as Dictionary).get("turn", -1)) != turn:
		current = {"turn": turn, "sp": 0, "places": [], "pax": 0, "hqs": []}
		state["sovietReinforcement"] = current
	if not current.has("pax"):
		current["pax"] = 0
	if not current.has("hqs") or not current["hqs"] is Array:
		current["hqs"] = []
	return current


## 07 退却：处于追溯补给中的苏军集团军 HQ（每个 HQ 各领 1 SP，按 unitId 区分）。
static func _legal_soviet_per_hq(state: Dictionary, game: Dictionary) -> Array:
	var network := _supply_network(state, "soviet", game)
	var out: Array = []
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if str(unit.get("side", "")) != "soviet" or hex.is_empty():
			continue
		var profile := _unit_profile(game, unit)
		if str(profile.get("type", "")) != "Army" or not _in_play(game, hex):
			continue
		if not network.has_trace(hex, "wheel", unit):
			continue
		out.append({"unitId": str(unit.get("id", "")), "hex": hex, "ref": str(unit.get("ref", ""))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.hex) != str(b.hex):
			return str(a.hex) < str(b.hex)
		return str(a.unitId) < str(b.unitId))
	return out


## 处于追溯补给中的苏军集团军 HQ 格（不含方面军 HQ）：03 可变补员 SP 的合法落点。
static func _legal_soviet_army_hqs(state: Dictionary, game: Dictionary) -> Array:
	var network := _supply_network(state, "soviet", game)
	var seen := {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var hex := str(unit.get("hex", ""))
		if str(unit.get("side", "")) != "soviet" or hex.is_empty():
			continue
		if str(_unit_profile(game, unit).get("type", "")) != "Army" or not _in_play(game, hex):
			continue
		if network.has_trace(hex, "wheel", unit):
			seen[hex] = true
	var out := seen.keys()
	out.sort()
	return out


static func _soviet_reinforcement_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	if side != "soviet" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return {}
	var config: Dictionary = game.runtime.get("sovietArrival", {}) \
		if game.runtime.get("sovietArrival") is Dictionary else {}
	var at := str(config.get("at", ""))
	if at == "perHq":
		var status := _soviet_reinforcement_status(state)
		var legal: Array = _legal_soviet_per_hq(state, game)
		var remaining: Array = []
		for raw_row: Variant in legal:
			if not (status.hqs as Array).has(str((raw_row as Dictionary).get("unitId", ""))):
				remaining.append(raw_row)
		return {"at": "perHq", "sp": int(config.get("sp", 1)), "placed": int(status.sp),
			"hqs": remaining, "pax": int(config.get("pax", 0)),
			"paxTaken": int(status.pax), "paxDone": int(status.pax) >= int(config.get("pax", 0))}
	if at != "armyHq" or int(config.get("sp", 0)) <= 0:
		return {}
	var status := _soviet_reinforcement_status(state)
	var total := int(config.get("sp", 0))
	var placed := int(status.sp)
	if placed >= total:
		return {}
	return {"sp": total, "placed": placed, "remaining": total - placed,
		"hqs": _legal_soviet_army_hqs(state, game)}


static func _apply_soviet_reinforcement(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if side != "soviet" or str(state.cursor.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("tfb:reinforcement-window", "只能在苏军增援阶段执行")
	var config: Dictionary = game.runtime.get("sovietArrival", {}) \
		if game.runtime.get("sovietArrival") is Dictionary else {}
	var at := str(config.get("at", ""))
	var status := _soviet_reinforcement_status(state)
	if at == "perHq":
		if str(action.type) == "tfb-reinforce-soviet-pax":
			var pax_total := int(config.get("pax", 0))
			if pax_total <= 0:
				return Result.failure("tfb:reinforcement-config", "本剧本没有苏军 Pax 配额")
			if int(status.pax) >= pax_total:
				return Result.failure("tfb:reinforcement-pax", "本回合苏军 Pax 已领取")
			status.pax = int(status.pax) + 1
			state.replacements.soviet.pax += 1
			return Result.success(state)
		var legal: Array = _legal_soviet_per_hq(state, game)
		var target_id := str(action.get("unitId", ""))
		var raw_hex := str(action.get("hex", ""))
		var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
		var picked: Dictionary = {}
		for raw_row: Variant in legal:
			var row: Dictionary = raw_row
			if target_id != "" and str(row.get("unitId", "")) != target_id:
				continue
			if target_id == "" and str(row.get("hex", "")) != hex:
				continue
			picked = row
			break
		if picked.is_empty():
			return Result.failure("tfb:reinforcement-hq", "只能放在处于追溯补给中的苏军集团军 HQ")
		var picked_id := str(picked.get("unitId", ""))
		if (status.hqs as Array).has(picked_id):
			return Result.failure("tfb:reinforcement-sp", "该集团军 HQ 本回合已领取 1 SP")
		var amount := int(action.get("sp", 1))
		if amount != int(config.get("sp", 1)):
			return Result.failure("tfb:reinforcement-sp", "每个苏军集团军 HQ 本回合各领 1 SP")
		_deposit(state, "soviet", str(picked.hex), amount * 4)
		status.sp = int(status.sp) + amount
		(status.places as Array).append({"unitId": picked_id, "hex": str(picked.hex), "sp": amount})
		(status.hqs as Array).append(picked_id)
		return Result.success(state)
	if at != "armyHq":
		return Result.failure("tfb:reinforcement-config", "本剧本没有苏军可变补员配额")
	var raw_hex := str(action.get("hex", ""))
	var hex := raw_hex if _in_play(game, raw_hex) else _hex(game, raw_hex)
	if not _legal_soviet_army_hqs(state, game).has(hex):
		return Result.failure("tfb:reinforcement-hq", "只能放在处于追溯补给中的集团军 HQ")
	var total := int(config.get("sp", 0))
	var amount := int(action.get("sp", 1))
	var remaining := maxi(0, total - int(status.sp))
	if amount < 1 or amount > remaining:
		return Result.failure("tfb:reinforcement-sp", "本回合可放置的苏军补员 SP 不足")
	_deposit(state, "soviet", hex, amount * 4)
	status.sp = int(status.sp) + amount
	(status.places as Array).append({"hex": hex, "sp": amount})
	return Result.success(state)


## 通规动作上下文：只注入作品盘面/单位定义/补给来源；动作判定全部走 L1。
static func _standard_context(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var definitions := _standard_definitions(game)
	var board: Dictionary = game.data.board
	var in_play: Array = []
	var cells := {}
	for raw_hex: Variant in board.hexes:
		var hex := str(raw_hex)
		if not _in_play(game, hex):
			continue
		var row: Dictionary = board.hexes[raw_hex]
		in_play.append(hex)
		var terrains: Array = row.get("terrains_present", [])
		if terrains.is_empty():
			terrains = [str(row.get("terrain", "Open"))]
		cells[hex] = {"terrainsPresent": terrains, "terrain": str(row.get("terrain", "Open"))}
	## 03 起剧本可同时有两个方面军：L1 上下文只有单一整编标志，任一方面军转入整编即整局按整编限制（偏严近似，见 README 遗留）。
	var front_hq := _front_hq_unit(state, game)
	var front_units := _front_hq_units(state, game)
	var front_regrouping: bool = front_units.any(
		func(row: Variant) -> bool: return str((row as Dictionary).get("posture", "")) == "regrouping")
	## 02：四面方面军姿态各自独立，按「最近方面军 HQ」近似归属（README 记遗留）；单值/双方面军剧本仍按全局标志。
	var front_individual := _front_postures_individual(game.runtime)
	var front_boundary: Dictionary = _front_boundary_hexes(game)
	var front_army_hqs: Array = []
	var front_network: Variant = null
	var front_coverage := {}
	if front_regrouping:
		front_network = _supply_network(state, "soviet", game)
		front_army_hqs = _front_army_hqs(state, game, front_boundary)
	var normalize := func(id: String, piece: Dictionary) -> Dictionary:
		var unit := _supply_unit(game, id, piece)
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		var normalized: Dictionary = StandardProfiles.unit(unit, def)
		if front_regrouping and str(unit.get("side", "")) == "soviet":
			var uid := str(unit.get("id", id))
			if not front_coverage.has(uid):
				var covered := _front_covered(unit, front_network, front_army_hqs, front_boundary)
				if covered and front_individual:
					covered = _nearest_front_regrouping(str(unit.get("hex", "")), front_units)
				front_coverage[uid] = covered
			if bool(front_coverage[uid]):
				normalized["regroupingCovered"] = true
				normalized["defenseSupplyFree"] = true
		return normalized
	var state_for_actions := StandardContext.combat_state(state, normalize)
	var network_cache := {}
	var payment_sources := func(unit: Dictionary, _amount: int = 1, _purpose: String = "combat") -> Array:
		var who := str(unit.get("side", ""))
		if not network_cache.has(who):
			network_cache[who] = _supply_network(state_for_actions, who, game)
		return _payment_sources(state_for_actions, unit, network_cache[who])
	var board_ctx := StandardContext.build_board(in_play, cells, board.neighbors,
		StandardProfiles.features(),
		func(from: String, to: String) -> Dictionary:
			var edge := Topology.edge(board, from, to)
			var terrain := str(edge.get("edge_terrain", "none"))
			var out := {}
			if terrain == "lake":
				out = {"river": "lake"}
			elif terrain == "river":
				out = {"river": "major" if str(edge.get("river_class", "")) == "major" else "minor"}
			if bool(edge.get("rail_present", false)):
				out["rail"] = true
				out["gauge"] = "broad"
			return out,
		func(from: String, to: String, mobility: String) -> Variant:
			var value: Variant = Terrain.movement_cost(game.movementTec, board.hexes.get(to, {}),
				Topology.edge(board, from, to), state.get("weather", {}), mobility, false)
			if value == null or str(value) == "P":
				return null
			if str(value) == "all":
				return 999.0
			return float(value) if value is int or value is float or str(value).is_valid_float() else 1.0,
		func(a: String, b: String) -> int: return HexGrid.distance(a, b),
		func(hex: String, owner: String) -> bool: return _source_hexes(game, owner, state).has(hex))
	var unit_stats := func(unit: Dictionary) -> Dictionary:
		var def: Dictionary = definitions.get(str(unit.get("definitionId", "")), {})
		var face: Dictionary = (def.get("factors", {}) as Dictionary).get(
			str(unit.get("mode", "combat")), {})
		var effect := Modes.ground_mode_effect(StandardContext.mode_state(unit))
		var can_attack := bool(unit.get("attackCapable", false)) and float(face.get("attack", 0.0)) > 0.0 \
			and bool(effect.get("canAttack", true))
		return {"ar": int(round(float(face.get("ar", 0.0)) * float(effect.get("actionRatingFactor", 1.0))
			+ float(effect.get("actionRatingModifier", 0.0)))), "canAttack": can_attack,
			"canBarrage": bool(effect.get("canBarrage", true))
			and not bool(unit.get("regroupingCovered", false)),
			"barrage": float(face.get("barrage", 0.0)), "range": int(face.get("range", 0.0)),
			"printedRe": float(unit.get("printedRe", 1.0)),
			"remainingSteps": int(unit.get("steps", maxi(1, int(unit.get("printedSteps", 1))))),
			"usedRe": int(unit.get("usedRe", 0)),
			"independentRe": unit.get("independentRe", def.get("independentRe", false)) == true,
			"barrageFactor": float(effect.get("barrageFactor", 1.0))}
	return {
		"state": state_for_actions,
		"actor": side,
		"definitions": definitions,
		"aircraftDefinitions": definitions,
		"board": board_ctx,
		"unitStats": unit_stats,
		"modeState": func(unit: Dictionary) -> Dictionary: return StandardContext.mode_state(unit),
		"paymentSources": payment_sources,
		"alwaysInTrace": func(unit: Dictionary) -> bool:
			return _always_in_trace(state_for_actions, game, unit),
		"combatModifier": func(setup: Dictionary) -> int:
			return _combat_modifier(setup, game),
		"attackSupplyFree": func(unit: Dictionary, defenders: Array) -> bool:
			return _partisan_attack_supply_free(unit, defenders, game),
		"overrunRefusal": func(unit: Dictionary, _target: String) -> bool:
			if _partisan_rebuild_locked(state_for_actions, str(unit.get("id", ""))):
				return true
			var profile: Dictionary = definitions.get(str(unit.get("definitionId", unit.get("ref", ""))), {})
			return RearArea.overrun_refusal(unit, profile),
		"canUseSource": func(who: String, unit_hex: String, source_hex: String) -> bool:
			if not network_cache.has(who):
				network_cache[who] = _supply_network(state_for_actions, who, game)
			return network_cache[who].can_use_dump(unit_hex, source_hex, "wheel", ""),
		"canUseSourceForUnit": func(who: String, unit_hex: String, source_hex: String,
				unit: Dictionary) -> bool:
			if not network_cache.has(who):
				network_cache[who] = _supply_network(state_for_actions, who, game)
			return network_cache[who].can_use_dump(unit_hex, source_hex, "wheel",
				str(unit.get("id", "")), unit),
		"missionRefusal": func(details: Dictionary) -> Variant:
			var facts: Dictionary = details.duplicate(true)
			var weather_now: Dictionary = state.get("weather", {}) if state.get("weather") is Dictionary else {}
			facts["airWeather"] = str(weather_now.get("flight", facts.get("airWeather", "")))
			facts["phasing"] = str(state_for_actions.get("phasing", ""))
			var types: Array = []
			for raw_id: Variant in details.get("aircraftIds", []):
				var plane: Dictionary = (state_for_actions.get("units", {}) as Dictionary).get(
					str(raw_id), {})
				var def: Dictionary = definitions.get(str(plane.get("definitionId", "")), {})
				types.append(_aircraft_model(def))
			facts["aircraftType"] = types[0] if types.size() == 1 else (""
				if types.is_empty() else "__mixed__")
			if front_regrouping:
				var armies := _front_air_armies(game)
				if not armies.is_empty():
					for raw_id: Variant in details.get("aircraftIds", []):
						var plane: Dictionary = (state_for_actions.get("units", {}) as Dictionary).get(
							str(raw_id), {})
						var def: Dictionary = definitions.get(str(plane.get("definitionId", "")), {})
						var label := "%s %s" % [str(def.get("name", "")), str(plane.get("ref", ""))]
						for raw_army: Variant in armies:
							if str(raw_army) != "" and label.find(str(raw_army)) >= 0:
								facts["regroupingAircraft"] = true
								break
			facts.merge(Allies.hungarian_air_facts(details, state_for_actions, definitions,
				_hungarian_restricted(game)), true)
			return Operations.air_refusal(facts),
		"railGaugeBySide": {"axis": "standard", "soviet": "broad"},
		"barrageTable": func(id: String) -> Dictionary: return StandardContext.shared_barrage_table(id),
		"fortLocked": func(hex: String, fort: Dictionary) -> bool:
			if bool(fort.get("garrison", false)):
				return true
			var hh: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var row: Variant = hh.get(hex, {})
			return row is Dictionary and bool((row as Dictionary).get("garrison", false)),
		"fortLevel": func(_hex: String) -> int:
			var hh: Dictionary = state.get("hedgehogs", {}) if state.get("hedgehogs") is Dictionary else {}
			var row: Variant = hh.get(_hex, 0)
			return int((row as Dictionary).get("level", 0)) if row is Dictionary else int(row),
		"normalizeHex": func(raw: String) -> String:
			return raw if board.hexes.has(raw) else _hex(game, raw),
		"flakContext": func(_kind: String, _plane_ids: Array, target: String) -> Dictionary:
			var flak := 0
			for raw: Variant in (state.get("units", {}) as Dictionary).values():
				if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target \
						and (raw as Dictionary).get("garrisonActive", false) == true:
					flak += int(Operations.garrison({"active": true}).get("flakDrm", 2))
			return {"printedFlakValue": flak} if flak > 0 else {},
		"combatOptionOverride": func(defenders: Array, chosen_id: String, original_points: int) -> Variant:
			return Operations.garrison_option_override(defenders, chosen_id, original_points),
		"airBoxDistance": func(unit: Dictionary, target: String) -> int:
			var unit_box := str(unit.get("box", ""))
			if unit_box == "":
				return -1
			var matched := {}
			var raw_cfgs: Variant = game.runtime.get("offMapAirBases", [])
			if raw_cfgs is Array:
				for raw_cfg: Variant in (raw_cfgs as Array):
					if raw_cfg is Dictionary and str((raw_cfg as Dictionary).get("box", "")) == unit_box:
						matched = raw_cfg
						break
			if matched.is_empty():
				var single := _offmap_air_config(game)
				if str(single.get("box", "")) == unit_box:
					matched = single
			if matched.is_empty():
				return -1
			return _offmap_air_cfg_distance(game, target, matched),
		"canAct": func(unit: Dictionary) -> bool:
			return state.cursor.phase == Phase.MOVEMENT and not state.get("spent", {}).has(
				str(unit.get("id", ""))) and str(unit.get("hex", "")) != "",
	}


## TFB 专规按型号（Ju.87D / Hs.129）判低空扫射；档案 number 形如 "Ju.87D (Lf6)"，
## 与通规内部 air_type（F/T/Tpt）分开取用，避免把 F/T 误当型号。
static func _aircraft_model(definition: Dictionary) -> String:
	var raw := str(definition.get("number", "")).strip_edges()
	if raw == "":
		raw = str(definition.get("name", definition.get("aircraftType", ""))).strip_edges()
	var cut := raw.find(" (")
	if cut > 0:
		raw = raw.substr(0, cut).strip_edges()
	return raw


static func _standard_definitions(game: Dictionary) -> Dictionary:
	if game.has("_standardDefinitions"):
		return game["_standardDefinitions"]
	var definitions := {}
	for raw_ref: Variant in game.data.counters:
		var ref := str(raw_ref)
		var wrapper: Dictionary = game.data.counters[raw_ref]
		var profile: Dictionary = wrapper.get("definition", {}) if wrapper.get("definition") is Dictionary else {}
		if profile.is_empty():
			continue
		var standardized := StandardProfiles.definition(profile, {"id": ref,
			"category": str(profile.get("combat_category", ""))})
		if ref.to_lower().contains("rail repair"):
			for key: String in ["abilities", "ability"]:
				var list: Array = standardized.get(key, []) if standardized.get(key) is Array else []
				if not list.has("rail_repair"):
					list.append("rail_repair")
				standardized[key] = list
		definitions[ref] = standardized
	game["_standardDefinitions"] = definitions
	return definitions


static func _source_hexes(game: Dictionary, side: String, state: Variant = null) -> Array:
	var dynamic := _marker_split_supply_sources(game, state)
	if dynamic.has(side):
		return (dynamic[side] as Array).duplicate()
	var result: Array = []
	var supply: Dictionary = game.data.setup.get("supply", {}) if game.data.setup.get("supply") is Dictionary else {}
	for raw_printed: Variant in supply.get("%s_supply_sources" % side, []):
		var hex := _hex(game, str(raw_printed))
		if _in_play(game, hex) and not result.has(hex):
			result.append(hex)
	return result


## TFB 1.4/2.1a/3.1a：随 AGN/AGS 标记位置动态划分铁路边缘补给源。
## 仅对带 markerMoves 的剧本启用；其余剧本继续使用 setup 中的静态列表。
static func _marker_split_supply_sources(game: Dictionary, state: Variant) -> Dictionary:
	if not state is Dictionary:
		return {}
	var moves: Variant = game.runtime.get("markerMoves", [])
	if not moves is Array or (moves as Array).is_empty():
		return {}
	var positions: Variant = (state as Dictionary).get("markerPositions", {})
	if not positions is Dictionary:
		return {}
	var board: Dictionary = game.data.board
	var agn := str((positions as Dictionary).get("agn", ""))
	var ags := str((positions as Dictionary).get("ags", ""))
	if agn == "" or ags == "" or not board.hexes.has(agn) or not board.hexes.has(ags):
		return {}
	var agn_px: Variant = (board.hexes[agn] as Dictionary).get("center_px", [])
	var ags_px: Variant = (board.hexes[ags] as Dictionary).get("center_px", [])
	if not agn_px is Array or not ags_px is Array or (agn_px as Array).is_empty() or (ags_px as Array).is_empty():
		return {}
	var agn_x := float((agn_px as Array)[0])
	var ags_x := float((ags_px as Array)[0])
	var supply: Dictionary = game.data.setup.get("supply", {}) if game.data.setup.get("supply") is Dictionary else {}
	var ordered: Array = []
	var initial_side := {}
	for key: String in ["axis_supply_sources", "soviet_supply_sources"]:
		var raw_list: Variant = supply.get(key, [])
		if not raw_list is Array:
			continue
		var side := "axis" if key.begins_with("axis") else "soviet"
		for raw_hex: Variant in (raw_list as Array):
			var hex := _hex(game, str(raw_hex))
			if hex == "" or initial_side.has(hex) or not _in_play(game, hex):
				continue
			initial_side[hex] = side
			ordered.append(hex)
	var out := {"axis": [], "soviet": []}
	for raw_hex2: Variant in ordered:
		var hex2 := str(raw_hex2)
		var info: Dictionary = board.hexes.get(hex2, {})
		var px: Variant = info.get("center_px", [])
		if not px is Array or (px as Array).is_empty():
			continue
		var x := float((px as Array)[0])
		var panel := str(info.get("panel", ""))
		var row := int(info.get("row", -1))
		var col := int(info.get("col", -1))
		var owner := str(initial_side.get(hex2, ""))
		if panel in ["A", "C"] and col == 1:
			owner = "axis"
		elif panel in ["B", "D"] and col == 62:
			owner = "soviet"
		elif panel in ["A", "B"] and row == 35:
			owner = "soviet" if x >= agn_x else "axis"
		elif panel in ["C", "D"] and row == 0:
			owner = "soviet" if x >= ags_x else "axis"
		if owner == "axis" or owner == "soviet":
			(out[owner] as Array).append(hex2)
	return out


static func _apply_supply(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var options := _supply_options(state, side, game)
	match str(action.type):
		"supply-choose":
			return SupplyPhase.choose(state, side, str(action.get("hex", "")),
				str(action.get("source", "")), options)
		"supply-assign":
			var raw_losses: Variant = action.get("losses", {})
			if not raw_losses is Dictionary:
				return Result.failure("tfb:supply-assign", "步损分配格式无效")
			var losses := {}
			for raw_id: Variant in raw_losses:
				losses[str(raw_id)] = int((raw_losses as Dictionary)[raw_id])
			return SupplyPhase.assign(state, side, losses, options)
		"supply-recover":
			return SupplyPhase.recover(state, side, options)
		"supply-forage":
			return SupplyPhase.forage(state, side, str(action.get("hqId", "")), options)
		"complete-phase":
			return SupplyPhase.finish(state, side, options)
	return Result.failure("tfb:supply-command", "当前补给窗口不能执行该命令")


static func _supply_options(state: Dictionary, _side: String, game: Dictionary) -> Dictionary:
	var cache := {}
	var definitions := _supply_definitions(game)
	return {
		"errorNamespace": "tfb",
		"definitions": definitions,
		"cache": cache,
		"normalizeUnit": func(id: String, piece: Dictionary) -> Dictionary:
			return _supply_unit(game, id, piece),
		"networkFor": func(who: String) -> Variant:
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return cache[who],
		"paymentSources": func(unit: Dictionary, _amount: int = 0) -> Array:
			var who := str(unit.get("side", ""))
			if not cache.has(who):
				cache[who] = _supply_network(state, who, game)
			return _payment_sources(state, unit, cache[who]),
		"alwaysInTrace": func(unit: Dictionary) -> bool:
			return _always_in_trace(state, game, unit),
		"unitStats": func(unit: Dictionary) -> Dictionary:
			return {"ar": int(unit.get("actionRating", 0))},
	}


static func _supply_definitions(game: Dictionary) -> Dictionary:
	var definitions := {}
	for raw_ref: Variant in game.data.counters:
		var ref := str(raw_ref)
		var wrapper: Dictionary = game.data.counters[raw_ref]
		var profile: Dictionary = (wrapper.get("definition", {}) as Dictionary).duplicate(true)
		var range := _hq_throw_range(profile, "combat")
		if range > 0:
			profile["throwRange"] = range
		definitions[ref] = profile
	return definitions


static func _supply_unit(game: Dictionary, id: String, piece: Dictionary) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	unit["id"] = id
	var ref := str(unit.get("ref", ""))
	var wrapper: Dictionary = game.data.counters.get(ref, {})
	var profile: Dictionary = wrapper.get("definition", {}) if wrapper.get("definition") is Dictionary else {}
	unit["definitionId"] = ref
	unit["name"] = str(profile.get("name", unit.get("name", ref)))
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		var raw_re := str(profile.get("RE", ""))
		printed_re = float(raw_re) if raw_re.is_valid_float() else 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	unit["printedRe"] = printed_re
	unit["printedSteps"] = printed_steps
	unit["steps"] = maxi(0, printed_steps - int(unit.get("stepsLost", 0)))
	## 3.3a：方面军 HQ 是不可消灭的轨道标记，不按普通战斗单位参加补给评估与断补损耗。
	if str(profile.get("type", "")) == "Front":
		unit["combat"] = false
	if Partisans.is_unit(unit, profile):
		unit["combatSupplyFree"] = true
	unit["actionRating"] = 0 if _is_hq_profile(profile) else _action_rating(profile, str(unit.get("mode", "combat")))
	return unit


static func _action_rating(profile: Dictionary, mode: String) -> int:
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("AR", ""))
	return int(raw) if raw.is_valid_int() else 0


static func _is_hq_profile(profile: Dictionary) -> bool:
	if str(profile.get("type", "")) in ["HQ", "Army", "Corps", "Front", "Pz Corps", "Reserve Corps",
			"Corps HQ", "Pz Army", "Army Group HQ"]:
		return true
	var radius: Variant = profile.get("command_radius", null)
	return (radius is int or radius is float) and int(radius) > 0


static func _hq_throw_range(profile: Dictionary, mode: String) -> int:
	var kind := str(profile.get("type", ""))
	## 3.3a：方面军 HQ 只有 10 格指挥半径（data.command_radius），它不是普通投送范围。
	if kind == "Front":
		return 0
	if not _is_hq_profile(profile):
		return 0
	var front: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back", {}) if profile.get("back") is Dictionary else {}
	var face := back if mode == "move" else front
	var raw := str(face.get("hq_range", ""))
	if raw.is_valid_int():
		return int(raw)
	if raw.contains("-") and raw.get_slice("-", 0).is_valid_int():
		return int(raw.get_slice("-", 0))
	## 数据把普通 HQ 正面印值（如 8-0 的投送范围 8）记在 command_radius；
	## 移动面印值只在 back.note 保留（如“背面 5-10”），供移动面读取。
	if mode == "move":
		var note := str(face.get("note", ""))
		var marker := note.find("背面")
		if marker >= 0:
			var head := note.substr(marker + 2).strip_edges().get_slice("-", 0).strip_edges()
			if head.is_valid_int():
				return int(head)
	var radius: Variant = profile.get("command_radius", 0)
	if radius is int or radius is float:
		return int(radius)
	return 0


static func _supply_network(state: Dictionary, side: String, game: Dictionary) -> RefCounted:
	var board: Dictionary = game.data.board
	var sources: Array = _source_hexes(game, side, state)
	var hqs: Array = []
	var fronts: Array = []
	## 通规 §13.1a：DG 不影响 HQ 特殊功能（含投送、方面军指挥半径与接收增援），补给网络不按 DG 过滤 HQ。
	for raw_piece: Variant in state.units.values():
		if not raw_piece is Dictionary:
			continue
		var unit: Dictionary = raw_piece
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "" \
				or not _in_play(game, str(unit.get("hex", ""))):
			continue
		var profile: Dictionary = _unit_profile(game, unit)
		var kind := str(profile.get("type", ""))
		if kind == "Front":
			var radius := int(profile.get("command_radius", 0))
			if radius > 0:
				fronts.append({"id": str(unit.get("id", "")), "hex": str(unit.get("hex", "")),
					"radius": radius})
			continue
		var range := _hq_throw_range(profile, str(unit.get("mode", "combat")))
		if range > 0:
			hqs.append({"id": str(unit.get("id", "")), "hex": str(unit.get("hex", "")),
				"throwRange": range, "mobility": "wheel", "army": kind == "Army"})
	## 通规 §13.3h：只有本方控制的可卸车节点可作铁路节点；不控制或敌方控制的节点阻断铁路追溯。
	var controlled: Array = []
	var control: Variant = state.get("control", {})
	if control is Dictionary:
		for raw_hex: Variant in (control as Dictionary).keys():
			var hex := _hex(game, str(raw_hex))
			if str((control as Dictionary)[raw_hex]) == side and _in_play(game, hex):
				controlled.append(hex)
	## 3.3a-E：在连通苏轨的方面军 HQ 10 格指挥半径内的集团军 HQ，可从方面军 HQ 格取补给。
	if not fronts.is_empty():
		var rail_hexes := _rail_reachable(game, board, sources)
		var valid_fronts := fronts.filter(func(row: Dictionary) -> bool: return rail_hexes.has(str(row.hex)))
		if not valid_fronts.is_empty():
			var base := SupplyNetworkActions.build(_supply_context(state, side, game, board, sources, controlled, []))
			var covered := {}
			for front: Dictionary in valid_fronts:
				var front_hex := str(front.hex)
				if not base.eligible(front_hex):
					continue
				for reached: String in _command_radius_hexes(state, game, board, base, front_hex, int(front.radius)):
					covered[reached] = true
			for hq: Dictionary in hqs:
				if bool(hq.get("army", false)) and covered.has(str(hq.hex)):
					hq["selfContained"] = true
	for hq: Dictionary in hqs:
		hq.erase("army")
	return SupplyNetworkActions.build(_supply_context(state, side, game, board, sources, controlled, hqs))


static func _supply_context(state: Dictionary, side: String, game: Dictionary, board: Dictionary,
		sources: Array, controlled: Array, hqs: Array) -> Dictionary:
	var disruptive: Dictionary = _disruptive_zoc(state, game) if side == "axis" else {}
	return {
		"state": state,
		"side": side,
		"board": {"neighbors": board.neighbors},
		"hasHex": func(hex: String) -> bool: return _in_play(game, hex),
		"neighborsOf": func(hex: String) -> Array: return board.neighbors.get(hex, []),
		"traceCost": func(from: String, to: String, mobility: String) -> Variant:
			# §3.7c：游击队扰乱 ZOC 阻断 Axis 补给 Trace（进入或离开该格均不可）。
			if disruptive.has(to) or disruptive.has(from):
				return null
			return Terrain.movement_cost(game.movementTec, board.hexes.get(to, {}),
				Topology.edge(board, from, to), state.get("weather", {}), mobility, false),
		"detrainable": func(hex: String) -> bool:
			return _detrainable_hex(state, game, hex),
		"roadCanTrace": func(from: String, to: String) -> bool: return _edge_line_open(board, from, to, "road_present"),
		"railCanTrace": func(from: String, to: String) -> bool: return _edge_line_open(board, from, to, "rail_present"),
		"sources": sources,
		"controlled": controlled,
		"headquarters": hqs,
		"extenders": [],
		"hqUnitAllowed": func(hq: Dictionary, unit: Dictionary) -> bool:
			return _hq_may_supply_unit(state, game, hq, unit),
	}


## 方面军 HQ 3.3a-A：沿苏轨连通回本方补给源的格集合（10 格自动换轨等细节归 P4）。
static func _rail_reachable(game: Dictionary, board: Dictionary, sources: Array) -> Dictionary:
	var seen := {}
	var queue: Array = []
	for source: String in sources:
		if not seen.has(source):
			seen[source] = true
			queue.append(source)
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for raw_next: Variant in board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next) or not _in_play(game, next):
				continue
			if not _edge_line_open(board, current, next, "rail_present"):
				continue
			seen[next] = true
			queue.append(next)
	return seen


## 方面军 HQ 3.3a-E：10 格指挥半径按格数延伸，不入敌战斗格/未抵消 EZOC/轮式不可入格。
static func _command_radius_hexes(state: Dictionary, game: Dictionary, board: Dictionary,
		base: Variant, origin: String, radius: int) -> Dictionary:
	var seen := {origin: 0}
	var queue: Array = [origin]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		var depth := int(seen[current])
		if depth >= radius:
			continue
		for raw_next: Variant in board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next) or not base.allows(next, "wheel"):
				continue
			var cost: Variant = Terrain.movement_cost(game.movementTec, board.hexes.get(next, {}),
				Topology.edge(board, current, next), state.get("weather", {}), "wheel", false)
			if cost == null:
				continue
			seen[next] = depth + 1
			queue.append(next)
	return seen


static func _edge_line_open(board: Dictionary, from: String, to: String, key: String) -> bool:
	var edge := Topology.edge(board, from, to)
	if edge.is_empty() or not edge.get(key, false):
		return false
	if edge.get("edge_terrain", "none") in ["blocked", "lake"]:
		return false
	return edge.get("edge_terrain", "none") != "river" or edge.get("bridge", false)


static func _unit_profile(game: Dictionary, unit: Dictionary) -> Dictionary:
	var wrapper: Variant = game.data.counters.get(str(unit.get("ref", "")), {})
	if wrapper is Dictionary and (wrapper as Dictionary).get("definition") is Dictionary:
		return (wrapper as Dictionary)["definition"]
	return {}


## TFB §2.3e / §2.5b：德军 HQ 可补给任意轴心单位，匈牙利 HQ 只能补给匈牙利单位。
static func _hq_may_supply_unit(state: Dictionary, game: Dictionary, hq: Dictionary, unit: Dictionary) -> bool:
	var hq_id := str(hq.get("id", ""))
	var raw_hq: Variant = (state.get("units", {}) as Dictionary).get(hq_id, null) \
		if state.get("units") is Dictionary else null
	if not raw_hq is Dictionary:
		return true
	var hq_profile := _unit_profile(game, raw_hq)
	var unit_profile := _unit_profile(game, unit)
	if unit_profile.is_empty():
		var unit_ref := str(unit.get("definitionId", ""))
		if unit_ref != "":
			var wrapper: Variant = game.data.counters.get(unit_ref, {})
			if wrapper is Dictionary and (wrapper as Dictionary).get("definition") is Dictionary:
				unit_profile = (wrapper as Dictionary)["definition"]
	if unit_profile.is_empty():
		var unit_id := str(unit.get("id", ""))
		var raw_unit: Variant = (state.get("units", {}) as Dictionary).get(unit_id, null) \
			if state.get("units") is Dictionary else null
		if raw_unit is Dictionary:
			unit_profile = _unit_profile(game, raw_unit)
	if hq_profile.is_empty() or unit_profile.is_empty():
		return true
	return Logistics.hq_may_supply(str(hq_profile.get("nation", "")), str(unit_profile.get("nation", "")))


static func _payment_sources(state: Dictionary, unit: Dictionary, network: Variant) -> Array:
	var rows: Array = []
	if network == null or str(unit.get("hex", "")) == "":
		return rows
	var side := str(unit.get("side", ""))
	var unit_id := str(unit.get("id", ""))
	var hex := str(unit.get("hex", ""))
	var dumps: Dictionary = state.get("dumps", {}) if state.get("dumps") is Dictionary else {}
	for raw_id: Variant in dumps:
		if not dumps[raw_id] is Dictionary:
			continue
		var dump: Dictionary = dumps[raw_id]
		if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) <= 0:
			continue
		if network.can_use_dump(hex, str(dump.get("hex", "")), "wheel", unit_id, unit):
			rows.append({"id": str(raw_id), "hex": str(dump.get("hex", "")),
				"tokens": int(dump.get("tokens", 0))})
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in units:
		if not units[raw_id] is Dictionary:
			continue
		var carrier: Dictionary = units[raw_id]
		if str(carrier.get("side", "")) != side or str(raw_id) == unit_id \
				or int(carrier.get("cargo", 0)) <= 0:
			continue
		if network.can_use_dump(hex, str(carrier.get("hex", "")), "wheel", unit_id, unit):
			rows.append({"id": str(raw_id), "hex": str(carrier.get("hex", "")),
				"tokens": int(carrier.get("cargo", 0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return rows


static func _alert_pool_counts(counters: Dictionary, placed: Array) -> Dictionary:
	var parsed := JsonFile.read(Opening.ROOT + "data/alert-pools.json")
	if not parsed.ok:
		return parsed
	var doc: Dictionary = parsed.value.document
	var raw_pools: Variant = doc.get("pools", {})
	if not raw_pools is Dictionary:
		return Result.failure("tfb:alert-pool", "预警算子池数据无效")
	var pools := {}
	for raw_name: Variant in (raw_pools as Dictionary).keys():
		var name := str(raw_name)
		var raw_counts: Variant = (raw_pools as Dictionary)[raw_name].get("counts", {}) \
			if (raw_pools as Dictionary)[raw_name] is Dictionary else {}
		if not raw_counts is Dictionary:
			return Result.failure("tfb:alert-pool", "预警算子池缺少 counts：%s" % name)
		var checked := {}
		for raw_ref: Variant in (raw_counts as Dictionary).keys():
			var ref := str(raw_ref)
			var count: Variant = (raw_counts as Dictionary)[raw_ref]
			var definition: Dictionary = counters.get(ref, {}).get("definition", {})
			if not definition.get("alert_pool", false) or int(count) < 0 or count != int(count):
				return Result.failure("tfb:alert-pool", "预警算子池与算子库或初设不符：%s" % ref)
			checked[ref] = int(count)
		pools[name] = checked
	for raw_unit: Variant in placed:
		if not raw_unit is Dictionary:
			continue
		var ref := str((raw_unit as Dictionary).get("ref", ""))
		for pool_name: Variant in pools.keys():
			var counts: Dictionary = pools[pool_name]
			if counts.has(ref):
				counts[ref] = int(counts[ref]) - 1
				if int(counts[ref]) < 0:
					return Result.failure("tfb:alert-pool", "初设预警算子超出算子池：%s" % ref)
	var die_pools := {}
	var raw_die: Variant = doc.get("diePools", {})
	if not raw_die is Dictionary:
		return Result.failure("tfb:alert-pool", "预警算子池缺少 diePools")
	for raw_face: Variant in (raw_die as Dictionary).keys():
		var pool_name := str((raw_die as Dictionary)[raw_face])
		if not pools.has(pool_name):
			return Result.failure("tfb:alert-pool", "预警掷骰表引用未知算子池：%s" % pool_name)
		die_pools[str(raw_face)] = pool_name
	return Result.success({"pools": pools, "diePools": die_pools})


static func _pool_candidates(counts: Dictionary) -> Array:
	var candidates := []
	var refs := counts.keys()
	refs.sort()
	for raw_ref: Variant in refs:
		var ref := str(raw_ref)
		for _copy in int(counts[raw_ref]):
			candidates.append(ref)
	return candidates


## TFB §3.7b–c：活跃游击队的破坏活动、小径铺设/移除与作品层投影。
static func _partisan_ledger_empty(state: Dictionary, side: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	return {"turn": int(state.get("turn", 1)), "phase": str(cursor.get("phase", "")), "side": side,
		"targets": {}, "units": {}, "trackUnits": {}, "log": []}


static func _partisan_ledger_read(state: Dictionary, side: String) -> Dictionary:
	var ledger: Variant = state.get("partisanActivity", null)
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if ledger is Dictionary and int(ledger.get("turn", -1)) == int(state.get("turn", 1)) \
			and str(ledger.get("phase", "")) == str(cursor.get("phase", "")) \
			and str(ledger.get("side", "")) == side:
		return ledger
	return _partisan_ledger_empty(state, side)


static func _partisan_ledger(state: Dictionary, side: String) -> Dictionary:
	var ledger: Variant = state.get("partisanActivity", null)
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if ledger is Dictionary and int(ledger.get("turn", -1)) == int(state.get("turn", 1)) \
			and str(ledger.get("phase", "")) == str(cursor.get("phase", "")) \
			and str(ledger.get("side", "")) == side:
		if not ledger.get("targets") is Dictionary:
			ledger["targets"] = {}
		if not ledger.get("units") is Dictionary:
			ledger["units"] = {}
		if not ledger.get("trackUnits") is Dictionary:
			ledger["trackUnits"] = {}
		if not ledger.get("log") is Array:
			ledger["log"] = []
		return ledger
	var fresh := _partisan_ledger_empty(state, side)
	state["partisanActivity"] = fresh
	return fresh


## TFB §3.3c-B：轴心攻击整编覆盖守方时，战前对每个攻方堆按轰炸表 12-16 栏无移位免费炮击。
static func _regrouping_defender_present(state: Dictionary, raw_hex: String, game: Dictionary) -> bool:
	var target := _normalize_hex(game, raw_hex)
	if target == "" or not (state.get("units") is Dictionary):
		return false
	var defender_hexes: Array = []
	for raw: Variant in (state.units as Dictionary).values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == "soviet" \
				and str((raw as Dictionary).get("hex", "")) == target \
				and (raw as Dictionary).get("combat", false) == true:
			defender_hexes.append(raw)
	if defender_hexes.is_empty():
		return false
	var ctx := _standard_context(state, "soviet", game)
	for raw: Variant in defender_hexes:
		var id := str((raw as Dictionary).get("id", ""))
		var row: Variant = (ctx.state.get("units", {}) as Dictionary).get(id, {})
		if row is Dictionary and bool((row as Dictionary).get("regroupingCovered", false)):
			return true
	return false


static func _regrouping_barrage_work(work: Dictionary, ids: Array) -> Dictionary:
	var table: Dictionary = StandardContext.shared_barrage_table("barrage")
	var columns: Variant = table.get("columns", [])
	var grid: Variant = table.get("grid", table.get("matrix", []))
	if not (columns is Array) or not (grid is Array) or (grid as Array).is_empty():
		return Result.failure("tfb:regrouping-barrage", "缺少通规轰炸表")
	var column := BarrageResolution.match_row_index(columns as Array, 12.0)
	if column < 0:
		return Result.failure("tfb:regrouping-barrage", "轰炸表缺少 12-16 栏")
	var stacks: Dictionary = {}
	var units: Dictionary = work.get("units", {}) if work.get("units") is Dictionary else {}
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit: Variant = units.get(id, {})
		if not (unit is Dictionary):
			continue
		var hex := str((unit as Dictionary).get("hex", ""))
		if hex == "":
			continue
		if not stacks.has(hex):
			stacks[hex] = []
		(stacks[hex] as Array).append(id)
	var touched: Dictionary = {}
	var reports: Array = []
	var pending_stacks: Array = []
	for raw_hex: Variant in stacks.keys():
		var stack_hex := str(raw_hex)
		var rolled := Rng.roll_dice(work.get("rng", {}) if work.get("rng") is Dictionary else {}, 2)
		if not rolled.ok:
			return rolled
		var value: Dictionary = rolled.value if rolled.value is Dictionary else {}
		var faces: Array = value.get("value", {}).get("faces", []) if value.get("value") is Dictionary else []
		if faces.size() < 2:
			return Result.failure("tfb:regrouping-barrage", "无法掷骰")
		work["rng"] = value.get("rng", work.get("rng", {}))
		var row_index := int(faces[0]) + int(faces[1]) - 2
		if row_index < 0 or row_index >= (grid as Array).size() \
				or column >= ((grid as Array)[row_index] as Array).size():
			return Result.failure("tfb:regrouping-barrage", "轰炸表缺少对应结果")
		var code := str(((grid as Array)[row_index] as Array)[column])
		var applied := BarrageActions.apply_code_to_work(work, code, stack_hex, "axis",
			"artillery", 0, true, touched, true)
		if not applied.ok:
			return applied
		var applied_value: Dictionary = applied.value if applied.value is Dictionary else {}
		var required := int(applied_value.get("lossRequired", 0))
		if required > 0:
			pending_stacks.append({"kind": "barrage-losses", "side": "axis", "target": stack_hex,
				"enemy": "axis", "required": required, "code": code,
				"dg": bool(applied_value.get("dg", false)), "hexKey": stack_hex})
		reports.append({"hex": stack_hex, "dice": faces, "code": code,
			"applied": applied.value, "attackers": (stacks[stack_hex] as Array).duplicate(),
			"lossRequired": required})
	var surviving: Array = []
	for raw_id: Variant in ids:
		var id := str(raw_id)
		if (work.get("units", {}) as Dictionary).has(id):
			surviving.append(id)
	return Result.success({"ids": surviving, "reports": reports, "pending": pending_stacks})


static func _apply_combat_with_regrouping_barrage(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary, cap: Dictionary) -> Dictionary:
	var work: Dictionary = state.duplicate(true)
	var target := _normalize_hex(game, str(action.get("hex", action.get("target", ""))))
	var ids: Array = []
	var raw_ids: Variant = action.get("ids", [])
	if raw_ids is Array:
		for raw_id: Variant in raw_ids:
			ids.append(str(raw_id))
	var prepared := _regrouping_barrage_work(work, ids)
	if not prepared.ok:
		return prepared
	var reports: Array = prepared.value.get("reports", [])
	var surviving: Array = prepared.value.get("ids", [])
	var pending_stacks: Array = prepared.value.get("pending", []) if prepared.value.get("pending") is Array else []
	var turn := int((work.get("cursor", {}) as Dictionary).get("turn", 0)) if work.get("cursor") is Dictionary else 0
	var phase := str((work.get("cursor", {}) as Dictionary).get("phase", "")) if work.get("cursor") is Dictionary else ""
	if reports.is_empty():
		return Result.failure("tfb:regrouping-barrage", "没有可炮击的攻方堆")
	if not pending_stacks.is_empty():
		var first: Dictionary = (pending_stacks[0] as Dictionary).duplicate(true)
		work["pending"] = first
		work["regroupingBarragePending"] = {"turn": turn, "phase": phase, "target": target,
			"ids": surviving.duplicate(), "stacks": pending_stacks.slice(1),
			"actionType": str(action.get("type", ""))}
		work["regroupingBarrageLast"] = {"turn": turn, "target": target, "reports": reports,
			"combatDeferred": true}
		state.clear()
		state.merge(work, true)
		return Result.success(state)
	if surviving.is_empty():
		state.clear()
		state.merge(work, true)
		state["regroupingBarrageLast"] = {"turn": turn, "target": target, "reports": reports,
			"combatSkipped": true, "combatDeferred": false}
		return Result.success(state)
	var filtered: Dictionary = action.duplicate(true)
	filtered["ids"] = surviving
	for key: String in ["attackerLead", "leadId"]:
		if filtered.has(key) and not surviving.has(str(filtered[key])):
			filtered[key] = str(surviving[0])
	var ctx := _standard_context(work, side, game)
	var applied := StandardPhaseActions.apply(work, side, filtered, ctx)
	if not applied.ok:
		return applied
	if bool(cap.get("applicable", false)) and int(cap.get("cost", 0)) > 0:
		work["frontAttackSupply"] = {"turn": int(cap.get("turn", 0)),
			"used": int(cap.get("used", 0)) + int(cap.get("cost", 0))}
	work["regroupingBarrageLast"] = {"turn": turn, "target": target, "reports": reports,
		"combatSkipped": false, "combatDeferred": false}
	state.clear()
	state.merge(work, true)
	return Result.success(state)


## 战前炮击的多堆步损按 pending 队列逐堆交给轴心分配；队列清空后恢复同一场战斗，不再重掷战前炮击。
static func _after_regrouping_barrage_standard(state: Dictionary, action: Dictionary) -> void:
	if str(action.get("type", "")) not in ["barrage-allocate", "barrage-losses"]:
		return
	var raw: Variant = state.get("regroupingBarragePending", null)
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return
	var marker: Dictionary = raw
	var stacks: Array = marker.get("stacks", []) if marker.get("stacks") is Array else []
	if not stacks.is_empty():
		state["pending"] = (stacks[0] as Dictionary).duplicate(true)
		marker["stacks"] = stacks.slice(1)
		return
	var alive: Array = []
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	for raw_id: Variant in marker.get("ids", []):
		if units.has(str(raw_id)):
			alive.append(str(raw_id))
	var target := str(marker.get("target", ""))
	var last: Variant = state.get("regroupingBarrageLast", {})
	state.erase("regroupingBarragePending")
	if state.get("combatPreview") is Dictionary:
		var preview: Dictionary = state["combatPreview"]
		if str(preview.get("hex", "")) == target:
			preview["ids"] = alive.duplicate()
	if alive.is_empty():
		state.erase("combatPreview")
		state.erase("regroupingBarrageResume")
		if last is Dictionary:
			(last as Dictionary)["combatSkipped"] = true
			(last as Dictionary)["combatDeferred"] = false
		return
	state["regroupingBarrageResume"] = {"turn": int(marker.get("turn", 0)),
		"phase": str(marker.get("phase", "")), "target": target, "ids": alive.duplicate(),
		"actionType": str(marker.get("actionType", ""))}
	if last is Dictionary:
		(last as Dictionary)["lossesAllocated"] = true

static func _normalize_hex(game: Dictionary, raw: String) -> String:
	return raw if game.data.board.hexes.has(raw) else _hex(game, raw)


static func _hex_has_rail(board: Dictionary, hex: String) -> bool:
	var neighbors: Array = board.neighbors.get(hex, []) if board.neighbors.get(hex) is Array else []
	for raw_to: Variant in neighbors:
		var edge := Topology.edge(board, hex, str(raw_to))
		if bool(edge.get("rail_present", false)):
			return true
	return false


static func _partisan_neighbors(board: Dictionary, hex: String) -> Array:
	var raw: Variant = board.neighbors.get(hex, [])
	return raw if raw is Array else []


static func _partisan_target_legal(state: Dictionary, unit: Dictionary, kind: String, target: String,
		game: Dictionary) -> bool:
	var board: Dictionary = game.data.board
	var here := str(unit.get("hex", ""))
	# §3.7c：“The presence of an Axis unit does not prevent these Partisan activities,
	# unless it projects an EZOC (which the Partisan cannot enter).” 这里的 EZOC 限制
	# 与 §3.7b 一致，落在游击队进格（`_board.cost` 禁入敌 ZOC）上；已位于 EZOC 内的
	# 游击队（含起始格在 EZOC 内）执行破坏不属于“进入 EZOC”，不因此被禁止。
	if kind == "rail":
		return target == here and _hex_has_rail(board, target)
	if not _partisan_neighbors(board, here).has(target):
		return false
	if kind == "airbase":
		var bases: Variant = state.get("openingAirbases", {})
		if not bases is Dictionary or not bases.get(target) is Dictionary:
			return false
		return str((bases[target] as Dictionary).get("side", "")) == "axis"
	if kind == "supply":
		var dumps: Variant = state.get("dumps", {})
		if not dumps is Dictionary:
			return false
		var dump: Variant = dumps.get(Board.dump_id("axis", target), {})
		return dump is Dictionary and int((dump as Dictionary).get("tokens", 0)) > 0
	return false


static func _partisan_targets_for(state: Dictionary, unit: Dictionary, game: Dictionary,
		ledger: Dictionary) -> Array:
	var rows: Array = []
	if ledger.get("units", {}).has(str(unit.get("id", ""))):
		return rows
	var board: Dictionary = game.data.board
	var here := str(unit.get("hex", ""))
	var targets_used: Dictionary = ledger.get("targets", {})
	if _hex_has_rail(board, here) and not targets_used.has("rail:%s" % here):
		rows.append({"kind": "rail", "hex": here, "label": "铁路 %s" % here})
	for raw_to: Variant in _partisan_neighbors(board, here):
		var near := str(raw_to)
		if _partisan_target_legal(state, unit, "airbase", near, game) \
				and not targets_used.has("airbase:%s" % near):
			rows.append({"kind": "airbase", "hex": near, "label": "机场 %s" % near})
		if _partisan_target_legal(state, unit, "supply", near, game) \
				and not targets_used.has("supply:%s" % near):
			var tokens := int((state.dumps as Dictionary)[Board.dump_id("axis", near)].get("tokens", 0))
			rows.append({"kind": "supply", "hex": near, "label": "补给 %s" % near, "tokens": tokens})
	return rows


static func _partisan_path_hexes(state: Dictionary, side: String, unit: Dictionary) -> Array:
	var path: Array = []
	var raw_moves: Variant = state.get("groundMoves", [])
	if raw_moves is Array:
		for raw_row: Variant in (raw_moves as Array):
			if not raw_row is Dictionary:
				continue
			var row: Dictionary = raw_row
			if str(row.get("unitId", "")) != str(unit.get("id", "")) \
					or str(row.get("side", "")) != side \
					or int(row.get("turn", 0)) != int(state.get("turn", 1)):
				continue
			var raw_path: Variant = row.get("path", [])
			if raw_path is Array:
				for raw_hex: Variant in (raw_path as Array):
					var hx := str(raw_hex)
					if hx != "" and not path.has(hx):
						path.append(hx)
	var here := str(unit.get("hex", ""))
	if here != "" and not path.has(here):
		path.append(here)
	return path


static func _partisan_track_options(state: Dictionary, side: String, unit: Dictionary,
		game: Dictionary) -> Array:
	var options: Array = []
	if _partisan_ledger_read(state, side).get("trackUnits", {}).has(str(unit.get("id", ""))):
		return options
	var board: Dictionary = game.data.board
	var tracks: Dictionary = state.get("partisanTracks", {}) if state.get("partisanTracks") is Dictionary else {}
	var limit := _partisan_track_limit(game)
	if limit > 0 and tracks.size() >= limit:
		return options
	for raw_hex: Variant in _partisan_path_hexes(state, side, unit):
		var hx := str(raw_hex)
		if tracks.has(hx) or not _in_play(game, hx):
			continue
		for raw_to: Variant in _partisan_neighbors(board, hx):
			var to := str(raw_to)
			if not _valid_track_edge(game, hx, to):
				continue
			options.append({"hex": hx, "target": to, "label": "%s→%s" % [hx, to]})
	return options


static func partisan_options(state: Dictionary, side: String, game: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if side != "soviet" or str(state.get("kind", "")) != "playing" \
			or str(cursor.get("phase", "")) != Phase.MOVEMENT:
		return {}
	var ledger := _partisan_ledger_read(state, side)
	var rows: Array = []
	for raw_id: Variant in state.get("units", {}):
		var id := str(raw_id)
		var unit: Dictionary = state.units[raw_id]
		var profile := _unit_profile(game, unit)
		if not Partisans.active(unit, profile):
			continue
		var path_tracks := _partisan_track_options(state, side, unit, game)
		rows.append({"id": id, "ref": str(unit.get("ref", "")), "hex": str(unit.get("hex", "")),
			"acted": ledger.get("units", {}).has(id),
			"tracksPlaced": ledger.get("trackUnits", {}).has(id),
			"targets": _partisan_targets_for(state, unit, game, ledger), "tracks": path_tracks})
	var marker_rows: Array = []
	var tracks: Dictionary = state.get("partisanTracks", {}) if state.get("partisanTracks") is Dictionary else {}
	for raw_hex: Variant in tracks:
		marker_rows.append({"hex": str(raw_hex), "target": str(tracks[raw_hex])})
	var rebuilds := _partisan_rebuild_options(state, side, game)
	if rows.is_empty() and marker_rows.is_empty() and rebuilds.is_empty():
		return {}
	return {"units": rows, "markers": marker_rows, "rebuilds": rebuilds,
		"log": (ledger.get("log", []) as Array).duplicate(true),
		"limitReached": _partisan_track_limit(game) > 0 and tracks.size() >= _partisan_track_limit(game)}


static func _apply_partisan(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {}) if state.get("cursor") is Dictionary else {}
	if side != "soviet":
		return Result.failure("tfb:partisan-side", "只有苏方可以执行游击队行动")
	if str(cursor.get("phase", "")) != Phase.MOVEMENT:
		return Result.failure("tfb:partisan-phase", "游击队行动只能在移动阶段执行")
	match str(action.get("type", "")):
		"partisan-activity":
			return _apply_partisan_activity(state, side, action, game)
		"partisan-track":
			return _apply_partisan_track(state, side, action, game)
		"remove-partisan-track":
			return _apply_partisan_marker_removal(state, side, action, game)
	return Result.failure("tfb:partisan-action", "未知的游击队行动")


static func _apply_partisan_activity(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var ledger := _partisan_ledger(state, side)
	var id := str(action.get("unitId", ""))
	var unit: Variant = state.get("units", {}).get(id, null)
	if not unit is Dictionary:
		return Result.failure("tfb:partisan-unit", "请选择游击队单位")
	var profile := _unit_profile(game, unit)
	if not Partisans.active(unit, profile):
		return Result.failure("tfb:partisan-inactive", "未激活的游击队不能行动")
	if ledger.units.has(id):
		return Result.failure("tfb:partisan-acted", "该游击队本移动阶段已影响过一处目标")
	var kind := str(action.get("kind", ""))
	var target := _normalize_hex(game, str(action.get("hex", "")))
	if kind not in ["rail", "airbase", "supply"]:
		return Result.failure("tfb:partisan-target", "请选择铁路、机场或补给站")
	if not _partisan_target_legal(state, unit, kind, target, game):
		return Result.failure("tfb:partisan-target", "该游击队不在可破坏的目标格或相邻格")
	var key := "%s:%s" % [kind, target]
	if ledger.targets.has(key):
		return Result.failure("tfb:partisan-target-used", "该目标本移动阶段已被游击队影响")
	var tokens_t := 0
	if kind == "supply":
		var dump_row: Variant = state.dumps.get(Board.dump_id("axis", target), null)
		if not dump_row is Dictionary:
			return Result.failure("tfb:partisan-target", "目标补给站不存在")
		tokens_t = int((dump_row as Dictionary).get("tokens", 0))
	var rolled := Rng.roll_die(state.rng)
	if not rolled.ok:
		return rolled
	state.rng = rolled.value.rng
	var die := int(rolled.value.value)
	var disrupted := Operations.partisan_disruption(kind, die, tokens_t)
	if not disrupted.ok:
		return disrupted
	var effect: Dictionary = disrupted.value
	var entry := {"unitId": id, "kind": kind, "hex": target, "die": die, "text": ""}
	match kind:
		"rail":
			if bool(effect.blockRail):
				_add_interdiction_marker(state, target)
				entry["text"] = "铁路 %s 掷 %d：放置阻绝标记" % [target, die]
			else:
				entry["text"] = "铁路 %s 掷 %d：无效果" % [target, die]
		"airbase":
			if int(effect.airStepsLost) > 0:
				var hit := _destroy_air_step(state, target)
				if hit.ok:
					entry["text"] = "机场 %s 掷 %d：%s 损失 1 步" % [target, die, str(hit.value)]
				else:
					entry["text"] = "机场 %s 掷 %d：无可损飞机" % [target, die]
			else:
				entry["text"] = "机场 %s 掷 %d：无效果" % [target, die]
		"supply":
			var lost := int(effect.tokensLost)
			if lost > 0:
				var dump_row: Dictionary = state.dumps[Board.dump_id("axis", target)]
				dump_row["tokens"] = maxi(0, int(dump_row.get("tokens", 0)) - lost)
				state.dumps[Board.dump_id("axis", target)] = dump_row
				entry["text"] = "补给站 %s 掷 %d：损失 %d SP" % [target, die, int(effect.spLost)]
			else:
				entry["text"] = "补给站 %s 掷 %d：无效果" % [target, die]
	ledger.units[id] = true
	ledger.targets[key] = true
	(ledger.log as Array).append(entry)
	return Result.success(state)


static func _partisan_actor_for_path(state: Dictionary, side: String, action: Dictionary, game: Dictionary) -> Dictionary:
	var id := str(action.get("unitId", ""))
	var unit: Variant = state.get("units", {}).get(id, null)
	if not unit is Dictionary:
		return Result.failure("tfb:partisan-unit", "请选择游击队单位")
	if not Partisans.active(unit, _unit_profile(game, unit)):
		return Result.failure("tfb:partisan-inactive", "未激活的游击队不能行动")
	return Result.success(unit)


static func _apply_partisan_track(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var ledger := _partisan_ledger(state, side)
	var picked := _partisan_actor_for_path(state, side, action, game)
	if not picked.ok:
		return picked
	var unit: Dictionary = picked.value
	var id := str(unit.get("id", ""))
	if ledger.trackUnits.has(id):
		return Result.failure("tfb:partisan-track-used", "该游击队本移动阶段已铺设过小径")
	var from := _normalize_hex(game, str(action.get("hex", "")))
	var to := _normalize_hex(game, str(action.get("target", "")))
	var path := _partisan_path_hexes(state, side, unit)
	if not path.has(from):
		return Result.failure("tfb:partisan-track-route", "小径只能铺在该游击队起始格或本阶段经过的格")
	var tracks: Dictionary = state.partisanTracks
	if tracks.has(from):
		return Result.failure("tfb:partisan-track-exists", "该格已有游击队小径")
	var limit := _partisan_track_limit(game)
	if limit > 0 and tracks.size() >= limit:
		return Result.failure("tfb:partisan-track-limit", "Partisan Track 标记数量已达算子存量上限")
	if not _partisan_neighbors(game.data.board, from).has(to) or not _valid_track_edge(game, from, to):
		return Result.failure("tfb:track-edge", "请选择相邻且可架设小径的格边")
	tracks[from] = to
	var targets: Array = []
	for raw_to: Variant in _partisan_neighbors(game.data.board, from):
		if _valid_track_edge(game, from, str(raw_to)):
			targets.append(str(raw_to))
	state.trackTargets[from] = targets
	ledger.trackUnits[id] = true
	(ledger.log as Array).append({"unitId": id, "kind": "track", "hex": from, "target": to,
		"text": "游击队铺设小径 %s→%s" % [from, to]})
	return Result.success(state)


static func _apply_partisan_marker_removal(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	var ledger := _partisan_ledger(state, side)
	var from := _normalize_hex(game, str(action.get("hex", "")))
	var tracks: Dictionary = state.partisanTracks
	if not tracks.has(from):
		return Result.failure("tfb:partisan-track-missing", "该格没有游击队小径")
	tracks.erase(from)
	if state.get("trackTargets") is Dictionary:
		(state.trackTargets as Dictionary).erase(from)
	(ledger.log as Array).append({"kind": "track-removed", "hex": from,
		"text": "游击队移除小径 %s" % from})
	return Result.success(state)


static func _add_interdiction_marker(state: Dictionary, hex: String) -> void:
	var markers: Variant = state.get("partisanMarkers", [])
	if not markers is Array:
		markers = []
		state["partisanMarkers"] = markers
	for raw: Variant in (markers as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex \
				and str((raw as Dictionary).get("kind", "")) == "interdiction":
			return
	(markers as Array).append({"id": "interdiction:%s" % hex, "kind": "interdiction", "hex": hex,
		"side": "soviet"})


## TFB §3.7c：从 Air Base 上随机选 1 个步（不是选单位）消灭。
static func _destroy_air_step(state: Dictionary, base_hex: String) -> Dictionary:
	if not state.get("aircraft") is Dictionary:
		return Result.failure("tfb:air-step", "没有飞机")
	var aircraft: Dictionary = state.aircraft
	var steps: Array = []
	for raw_id: Variant in aircraft:
		if not aircraft[raw_id] is Dictionary:
			continue
		var plane: Dictionary = aircraft[raw_id]
		if str(plane.get("side", "")) != "axis" or str(plane.get("hex", "")) != base_hex:
			continue
		for _step in _air_steps(plane):
			steps.append(str(raw_id))
	if steps.is_empty():
		return Result.failure("tfb:air-step", "该空军基地没有可损失的飞机步")
	var picked := Rng.pick_index(state.rng, steps.size())
	if not picked.ok:
		return picked
	state.rng = picked.value.rng
	var id: String = steps[int(picked.value.value)]
	var plane: Dictionary = aircraft[id]
	var has_steps := plane.has("steps") and str(plane.get("steps", "")) != ""
	if has_steps:
		plane["steps"] = maxi(0, int(plane.steps) - 1)
	else:
		plane["stepsLost"] = _air_steps_lost(plane) + 1
		plane["reduced"] = true
	var label := str(plane.get("ref", id))
	if _air_steps(plane) <= 0:
		aircraft.erase(id)
		var dead: Variant = state.get("deadPile", [])
		if not dead is Array:
			dead = []
			state["deadPile"] = dead
		(dead as Array).append(plane.duplicate(true))
		label += "（消灭）"
	return Result.success(label)


static func _disruptive_zoc(state: Dictionary, game: Dictionary) -> Dictionary:
	var board: Dictionary = game.data.board
	var out := {}
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	var axis_hexes := {}
	for raw: Variant in units.values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == "axis" \
				and str((raw as Dictionary).get("hex", "")) != "":
			axis_hexes[str((raw as Dictionary).get("hex", ""))] = true
	var axis_zoc := {}
	for raw_hex: Variant in Zoc.enemy_zoc(units, "soviet", board.neighbors):
		axis_zoc[str(raw_hex)] = true
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if not Partisans.active(unit, _unit_profile(game, unit)):
			continue
		var here := str(unit.get("hex", ""))
		for raw_near: Variant in board.neighbors.get(here, []):
			var near := str(raw_near)
			if out.has(near) or not _in_play(game, near):
				continue
			var cell: Dictionary = board.hexes.get(near, {})
			if not Partisans.is_disruptive_terrain(cell):
				continue
			if Partisans.has_negating_terrain(cell, board, near):
				continue
			if axis_hexes.has(near) or axis_zoc.has(near):
				continue
			out[near] = true
	return out


static func _always_in_trace(state: Dictionary, game: Dictionary, unit: Dictionary) -> bool:
	var profile := _unit_profile(game, unit)
	if Partisans.is_unit(unit, profile):
		return true
	if str(unit.get("side", "")) != "axis" or not Partisans.is_security_police(unit, profile):
		return false
	var here := str(unit.get("hex", ""))
	if here == "" or not _in_play(game, here):
		return false
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var other: Dictionary = raw
		if str(other.get("id", "")) == str(unit.get("id", "")):
			continue
		if str(other.get("side", "")) != "soviet" or str(other.get("hex", "")) == "":
			continue
		var other_profile := _unit_profile(game, other)
		if Partisans.is_unit(other, other_profile):
			continue
		if str(other_profile.get("combat_category", "")) in ["marker", "air", "hq", "transport"]:
			continue
		if int(other.get("steps", 1)) <= 0:
			continue
		if HexGrid.distance(here, str(other.hex)) <= 5:
			return false
	return true


static func _partisan_combat_modifier(setup: Dictionary, game: Dictionary) -> int:
	var security := false
	for raw: Variant in setup.get("attackers", []):
		if raw is Dictionary and Partisans.is_security_police(raw as Dictionary,
				_unit_profile(game, raw as Dictionary)):
			security = true
			break
	if not security:
		return 0
	for raw: Variant in setup.get("defenders", []):
		if raw is Dictionary and Partisans.is_unit(raw as Dictionary,
				_unit_profile(game, raw as Dictionary)):
			return 3
	return 0


static func _partisan_attack_supply_free(unit: Dictionary, defenders: Array, game: Dictionary) -> bool:
	if not Partisans.is_security_police(unit, _unit_profile(game, unit)):
		return false
	for raw: Variant in defenders:
		if raw is Dictionary and Partisans.is_unit(raw as Dictionary,
				_unit_profile(game, raw as Dictionary)):
			return true
	return false


static func _partisan_division_moved(state: Dictionary, unit_id: String) -> bool:
	var spent: Variant = GroundActivity.activity(state).get("spent", {})
	if spent is Dictionary and (spent as Dictionary).has(unit_id):
		return true
	# 同一移动阶段先突袭/炮击而耗用的单位同样不能再吸收补员。
	var phase_spent: Variant = state.get("spent", {})
	return phase_spent is Dictionary and (phase_spent as Dictionary).has(unit_id)


static func _partisan_rebuild_options(state: Dictionary, side: String, game: Dictionary) -> Array:
	var rows: Array = []
	if side != "soviet":
		return rows
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	for raw: Variant in units.values():
		if not raw is Dictionary:
			continue
		var partisan: Dictionary = raw
		var profile := _unit_profile(game, partisan)
		if not Partisans.is_unit(partisan, profile):
			continue
		var here := str(partisan.get("hex", ""))
		for raw_near: Variant in game.data.board.neighbors.get(here, []):
			var near := str(raw_near)
			for raw_div: Variant in units.values():
				if not raw_div is Dictionary:
					continue
				var division: Dictionary = raw_div
				if str(division.get("hex", "")) != near or str(division.get("side", "")) != "soviet":
					continue
				var div_profile := _unit_profile(game, division)
				if not Partisans.is_soviet_infantry_division(division, div_profile):
					continue
				if _partisan_division_moved(state, str(division.id)):
					continue
				if int(division.get("stepsLost", 0)) <= 0 and not bool(division.get("reduced", false)):
					continue
				rows.append({"partisanId": str(partisan.get("id", "")),
					"partisanRef": str(partisan.get("ref", "")), "partisanHex": here,
					"divisionId": str(division.id), "divisionRef": str(division.get("ref", "")),
					"divisionHex": near, "label": "%s → %s" % [str(partisan.get("ref", "")), str(division.get("ref", ""))]})
	return rows


static func _partisan_track_limit(game: Dictionary) -> int:
	var runtime_limit: Variant = game.runtime.get("partisanTrackLimit", null)
	if runtime_limit is int or runtime_limit is float:
		return maxi(0, int(runtime_limit))
	var markers: Dictionary = game.data.setup.get("markers", {}) if game.data.setup.get("markers", {}) is Dictionary else {}
	var setup_limit: Variant = markers.get("partisan_track_limit", null)
	if setup_limit is int or setup_limit is float:
		return maxi(0, int(setup_limit))
	## 场景 05 初始放置两枚 Partisan Track；数据未单列算子存量，按剧本初始数作存量上限。
	return 2


static func _partisan_rebuild_locked(state: Dictionary, unit_id: String) -> bool:
	if unit_id == "" or not state.get("partisanRebuild") is Dictionary:
		return false
	var lock: Dictionary = state.partisanRebuild
	if int(lock.get("turn", -1)) != int(state.get("turn", 0)) \
			or str(lock.get("phase", "")) != str(state.get("cursor", {}).get("phase", "")) \
			or str(lock.get("side", "")) != Turn.actor(state):
		return false
	var locked: Variant = lock.get("locked", {})
	return locked is Dictionary and (locked as Dictionary).has(unit_id)


static func _clear_partisan_rebuild_locks(state: Dictionary) -> void:
	if not state.get("partisanRebuild") is Dictionary:
		return
	var lock: Dictionary = state.partisanRebuild
	var locked: Variant = lock.get("locked", {})
	if locked is Dictionary:
		var units: Variant = state.get("units", {})
		if units is Dictionary:
			for raw_id: Variant in (locked as Dictionary).keys():
				var id := str(raw_id)
				if (units as Dictionary).has(id) and (units as Dictionary)[id] is Dictionary:
					var piece: Dictionary = (units as Dictionary)[id]
					piece["movementSupported"] = bool((locked as Dictionary)[raw_id])
	lock["locked"] = {}
	lock["turn"] = -1
	lock["phase"] = ""
	lock["side"] = ""


static func _apply_partisan_rebuild(state: Dictionary, side: String, action: Dictionary,
		game: Dictionary) -> Dictionary:
	if side != "soviet" or str(state.get("cursor", {}).get("phase", "")) != Phase.MOVEMENT:
		return Result.failure("tfb:partisan-rebuild-phase", "只能在苏方移动阶段吸收游击队补员")
	var pid := str(action.get("unitId", ""))
	var did := str(action.get("divisionId", ""))
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	if not units.has(pid) or not units.has(did):
		return Result.failure("tfb:partisan-rebuild-unit", "请选择游击队与相邻的苏联步兵师")
	var partisan: Dictionary = units[pid]
	var division: Dictionary = units[did]
	var p_profile := _unit_profile(game, partisan)
	if not Partisans.is_unit(partisan, p_profile) or str(partisan.get("hex", "")) == "":
		return Result.failure("tfb:partisan-rebuild-unit", "请选择在盘游击队")
	var d_profile := _unit_profile(game, division)
	if str(division.get("side", "")) != "soviet" \
			or not Partisans.is_soviet_infantry_division(division, d_profile):
		return Result.failure("tfb:partisan-rebuild-target", "只能补员相邻的苏联步兵师")
	if _partisan_division_moved(state, did):
		return Result.failure("tfb:partisan-rebuild-moved", "本移动阶段已移动的步兵师不能吸收游击队补员")
	if not game.data.board.neighbors.get(str(partisan.get("hex", "")), []).has(str(division.get("hex", ""))):
		return Result.failure("tfb:partisan-rebuild-adjacent", "目标步兵师须与游击队相邻")
	if int(division.get("stepsLost", 0)) <= 0 and not bool(division.get("reduced", false)):
		return Result.failure("tfb:partisan-rebuild-full", "目标步兵师没有可重建的步损")
	var picked_ref := str(partisan.get("ref", ""))
	units.erase(pid)
	var pool: Variant = state.get("partisanPool", [])
	if not pool is Array:
		pool = []
		state["partisanPool"] = pool
	if picked_ref != "":
		(pool as Array).append(picked_ref)
	if int(division.get("stepsLost", 0)) > 0:
		division["stepsLost"] = int(division.stepsLost) - 1
	if int(division.get("stepsLost", 0)) <= 0 and bool(division.get("reduced", false)):
		division["reduced"] = false
	if division.has("steps"):
		division["steps"] = int(division.get("steps", 0)) + 1
	var lock: Variant = state.get("partisanRebuild", {})
	if not lock is Dictionary:
		lock = {}
	var lock_row: Dictionary = lock
	if int(lock_row.get("turn", -1)) != int(state.get("turn", 0)) \
			or str(lock_row.get("phase", "")) != str(state.get("cursor", {}).get("phase", "")) \
			or str(lock_row.get("side", "")) != side:
		lock_row = {"turn": int(state.get("turn", 0)),
			"phase": str(state.get("cursor", {}).get("phase", "")), "side": side, "locked": {}}
	var locked: Variant = lock_row.get("locked", {})
	if not locked is Dictionary:
		locked = {}
		lock_row["locked"] = locked
	if not (locked as Dictionary).has(did):
		(locked as Dictionary)[did] = bool(division.get("movementSupported", true))
	division["movementSupported"] = false
	state["partisanRebuild"] = lock_row
	var ledger := _partisan_ledger(state, side)
	(ledger.get("log", []) as Array).append({"kind": "rebuild", "unitId": pid,
		"divisionId": did, "text": "游击队 %s 回池，重建 %s 1 步（本移动阶段该师不能移动）" % [
			picked_ref, str(division.get("ref", did))]})
	return Result.success(state)


static func _hexes_at_distance(game: Dictionary, start: String, distance: int) -> Array:
	var seen := {start: 0}
	var queue: Array = [start]
	var out: Array = []
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		var depth := int(seen[current])
		if depth >= distance:
			continue
		for raw_next: Variant in game.data.board.neighbors.get(current, []):
			var next := str(raw_next)
			if seen.has(next) or not _in_play(game, next):
				continue
			seen[next] = depth + 1
			if depth + 1 == distance:
				out.append(next)
			else:
				queue.append(next)
	out.sort()
	return out


static func _displace_inactive_partisans(state: Dictionary, game: Dictionary) -> void:
	if str(state.get("kind", "")) != "playing":
		return
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	var axis_hexes := {}
	for raw: Variant in units.values():
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == "axis" \
				and str((raw as Dictionary).get("hex", "")) != "":
			axis_hexes[str((raw as Dictionary).get("hex", ""))] = true
	var axis_zoc := {}
	for raw_hex: Variant in Zoc.enemy_zoc(units, "soviet", game.data.board.neighbors):
		axis_zoc[str(raw_hex)] = true
	var ids: Array = units.keys()
	ids.sort()
	for raw_id: Variant in ids:
		var pid := str(raw_id)
		if not units.has(pid) or not units[pid] is Dictionary:
			continue
		var partisan: Dictionary = units[pid]
		var profile := _unit_profile(game, partisan)
		if not Partisans.is_unit(partisan, profile) or Partisans.active(partisan, profile):
			continue
		var here := str(partisan.get("hex", ""))
		if here == "" or not axis_hexes.has(here):
			continue
		var candidates := _hexes_at_distance(game, here, 2)
		var chosen := ""
		for raw_to: Variant in candidates:
			var to := str(raw_to)
			if Partisans.displacement_legal(game.data.board, to, axis_hexes, axis_zoc):
				chosen = to
				break
		if chosen == "":
			continue
		partisan["hex"] = chosen
		var ledger := _partisan_ledger(state, "soviet")
		(ledger.get("log", []) as Array).append({"kind": "displaced", "unitId": pid,
			"text": "未激活游击队 %s 被轴军进入 %s，立即位移 2 格至 %s" % [
				str(partisan.get("ref", pid)), here, chosen]})


static func _hex(game: Dictionary, printed: String) -> String:
	return Topology.to_world(game.data.board, "tfb", printed)


static func _in_play(game: Dictionary, hex: String) -> bool:
	var cell: Dictionary = game.data.board.hexes.get(hex, {})
	if not cell.get("on_map", false):
		return false
	## 剧本边界外但勘误明确点名可玩的格（TFB 03 勘误：B8.15、B10.15、B20.15 等）。
	var extra: Variant = game.runtime.get("extraPlayableHexes", [])
	if extra is Array and (extra as Array).has(hex):
		return true
	var bounds: Dictionary = game.runtime.bounds
	## 07 退却：多图矩形范围（C60 列 + D1..22，行 5..23）。
	if bounds.get("rects") is Array:
		for raw_rect: Variant in (bounds.get("rects") as Array):
			if not raw_rect is Dictionary:
				continue
			var rect: Dictionary = raw_rect
			if str(cell.get("panel", "")) == str(rect.get("map", "")) \
					and int(cell.get("col", -999)) >= int(rect.get("minCol", 0)) \
					and int(cell.get("col", 999)) <= int(rect.get("maxCol", 0)) \
					and int(cell.get("row", -999)) >= int(rect.get("minRow", 0)) \
					and int(cell.get("row", 999)) <= int(rect.get("maxRow", 0)):
				return true
		return false
	## 02 起支持多图剧本：bounds.panels 列出剧本用到的全部地图，图上格均属剧本范围（不再限制行列）。
	if bounds.get("panels") is Array:
		return (bounds.get("panels") as Array).has(str(cell.get("panel", "")))
	return cell.panel == bounds.panel \
		and cell.col >= bounds.minCol and cell.col <= bounds.maxCol \
		and cell.row >= bounds.minRow and cell.row <= bounds.maxRow


## 通规 §13.3h：可卸车格为本作城市格（Village/Minor City/Major City）与方面军 HQ 所在格（TFB 3.3a-B）。
static func _detrainable_terrain(game: Dictionary, hex: String) -> bool:
	var cell: Dictionary = game.data.board.hexes.get(hex, {})
	return str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"]


static func _front_hq_at(state: Dictionary, game: Dictionary, hex: String) -> bool:
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("hex", "")) == hex and str(_unit_profile(game, unit).get("type", "")) == "Front":
			return true
	return false


static func _detrainable_hex(state: Dictionary, game: Dictionary, hex: String) -> bool:
	return _in_play(game, hex) and (_detrainable_terrain(game, hex) or _front_hq_at(state, game, hex))


static func _detrainable_hexes(state: Dictionary, game: Dictionary) -> Array:
	var out: Array = []
	for raw_hex: Variant in game.data.board.hexes.keys():
		var hex := str(raw_hex)
		if _detrainable_hex(state, game, hex):
			out.append(hex)
	out.sort()
	return out


## 通规 §13.3h：控制权随地面战斗单位（§3.2，含 HQ 与炮兵）易手，非战斗单位不触发。
static func _controlling_units(units: Dictionary) -> Dictionary:
	var out := {}
	for raw_id: Variant in units:
		var piece: Variant = units[raw_id]
		if piece is Dictionary and bool((piece as Dictionary).get("combat", false)) \
				and str((piece as Dictionary).get("hex", "")) != "" \
				and str((piece as Dictionary).get("side", "")) in ["axis", "soviet"]:
			out[str(raw_id)] = piece
	return out


## 剧本 runtime 可选显式开局控制（axis / soviet 格号数组），优先于单位距离推导。
static func _initial_control(game: Dictionary) -> Dictionary:
	var explicit := {}
	var raw: Variant = game.runtime.get("initialControl", {})
	if not raw is Dictionary:
		return explicit
	for side: String in ["axis", "soviet"]:
		var rows: Variant = (raw as Dictionary).get(side, [])
		if not rows is Array:
			continue
		for raw_hex: Variant in (rows as Array):
			var hex := _hex(game, str(raw_hex))
			if hex != "" and _in_play(game, hex):
				explicit[hex] = side
	return explicit


## 任意动作成功后，盘上地面战斗单位所在的可卸车格归其控制（覆盖移动/推进/撤退/渡运/增援等共用路径）。
static func _claim_occupied_detrainable(state: Dictionary, game: Dictionary) -> void:
	var control: Variant = state.get("control", {})
	if not control is Dictionary:
		control = {}
	for raw_unit: Variant in (state.get("units", {}) as Dictionary).values():
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if side not in ["axis", "soviet"] or not bool(unit.get("combat", false)):
			continue
		if not _detrainable_hex(state, game, hex):
			continue
		if str((control as Dictionary).get(hex, "")) != side:
			(control as Dictionary)[hex] = side
	state["control"] = control


static func _deposit(state: Dictionary, side: String, hex: String, tokens: int) -> void:
	var id := Board.dump_id(side, hex)
	var dump: Dictionary = state.dumps.get(id, {"side": side, "location": "hex", "hex": hex, "tokens": 0})
	dump.tokens += tokens
	state.dumps[id] = dump
