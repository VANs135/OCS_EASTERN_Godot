extends RefCounted

## 剧本 01 地图右键菜单：只产出操作结构（type + 参数），由会话提交给规则层。
## 不可用项直接不出现；不写描述文字，条款号留给界面 tooltip/帮助。

const Modes := preload("res://scripts/rules/series/modes.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const CampaignOverrun := preload("res://works/third-winter/rules/campaign_overrun.gd")
const CampaignSetup := preload("res://works/third-winter/rules/campaign_setup.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignPayments := preload("res://works/third-winter/rules/campaign_payments.gd")
const SeriesCombatSupply := preload("res://scripts/rules/series/combat_supply.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const Losses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const CampaignRebuild := preload("res://works/third-winter/rules/campaign_rebuild.gd")
const RebuildView := preload("res://scripts/view/dnieper_rebuild_view.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const CampaignLuftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const CampaignAgs := preload("res://works/third-winter/rules/campaign_ags.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const SpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const DropPlan := preload("res://works/third-winter/rules/drop_plan.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")


static func build(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	if hex == "":
		return []
	# OCS 20.0d：阶段末吸收窗口是阻塞态，只列窗口方的吸收行。
	if state.get("breakdownAbsorb") is Dictionary:
		return _breakdown_absorb_rows(state, data, viewer, revision)
	var air_pending := CampaignAirOperations.pending_actor(state, data)
	if air_pending != "":
		return _air_pending_rows(state, data, viewer, revision) if viewer == air_pending else []
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var rows := []
	if phase == "setup":
		rows = _setup_rows(state, data, viewer, hex, unit_id, revision)
		if viewer == "soviet":
			rows.append_array(_air_drop_plan_rows(state, data, viewer, hex, unit_id, revision))
	elif phase == "reinforcement":
		var options: Variant = CampaignRebuild.options(state, viewer, data)
		if options is Dictionary:
			var selected := str(selection.get("unitId", ""))
			if selected != unit_id:
				rows = RebuildView.actions(options, state, data, selected, revision, hex)
			if unit_id != "":
				rows.append_array(RebuildView.actions(options, state, data, unit_id, revision))
			rows.append_array(RebuildView.hex_actions(options, state, data, viewer, revision, hex))
			for index in range(rows.size()):
				rows[index].key = "action:%d:rebuild-menu:%d" % [revision, index]
	elif phase == "movement" and str(state.get("movementSegment", "")) == "movement":
		rows = _overrun_rows(state, selection, data, viewer, hex, unit_id, revision)
		rows.append_array(_rail_rows(state, data, viewer, hex, unit_id, revision))
		rows.append_array(_hip_shoot_rows(state, data, viewer, hex, revision))
		rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
		rows.append_array(_luftflotte_rows(state, data, viewer, hex, revision))
		rows.append_array(_ags_supply_rows(state, data, viewer, hex, selection, revision))
		rows.append_array(_breakdown_rows(state, data, viewer, hex, unit_id, revision))
	elif CampaignCombat.movement_barrage_open(state, data) and state.get("barrage") == null:
		# OCS SOP 移动阶段末空/海军射击段：只列空军轰炸/空军任务与 TTW 3.4 苏军方面军标记；
		# 普通地面炮兵只能在射击段轰炸，不能在这里走 _barrage_rows。
		if FrontBarrage.window_open(state, viewer):
			rows = _front_barrage_rows(state, selection, data, viewer, hex, unit_id, revision)
		rows.append_array(_air_barrage_rows(state, data, viewer, hex, revision))
		rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
	elif FrontBarrage.window_open(state, viewer) and state.get("barrage") == null:
		rows = _front_barrage_rows(state, selection, data, viewer, hex, unit_id, revision)
		rows.append_array(_air_barrage_rows(state, data, viewer, hex, revision))
		rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
	elif phase == "aircraft-refit":
		rows = _air_drop_plan_rows(state, data, viewer, hex, unit_id, revision)
	elif phase == "reaction" and str(state.get("lateTurnSegment", "")) == "movement":
		rows = _release_rows(state, viewer, hex, unit_id, revision)
		rows.append_array(_overrun_rows(state, selection, data, viewer, hex, unit_id, revision))
		rows.append_array(_hip_shoot_rows(state, data, viewer, hex, revision))
		rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
	elif phase == "exploitation" and str(state.get("lateTurnSegment", "")) == "movement":
		rows = _release_rows(state, viewer, hex, unit_id, revision)
		rows.append_array(_overrun_rows(state, selection, data, viewer, hex, unit_id, revision))
		rows.append_array(_hip_shoot_rows(state, data, viewer, hex, revision))
		rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
	elif phase in ["reaction", "combat", "exploitation"]:
		if str(state.get("lateTurnSegment", "")) == "shooting":
			rows = _barrage_rows(state, selection, data, viewer, hex, unit_id, revision)
			if phase != "combat":
				rows.append_array(_air_launch_rows(state, data, viewer, hex, revision))
		elif str(state.get("lateTurnSegment", "")) == "ground-combat":
			rows = _combat_rows(state, selection, data, viewer, hex, unit_id, revision)
	if phase == "reinforcement" and viewer == "axis":
		rows.append_array(_kessel_rows(state, data, viewer, hex, revision))
	for offer: Dictionary in CampaignExtenders.ste_offers(state, viewer, hex, unit_id):
		rows.append(_row(revision, 260 + rows.size(), offer.label, [offer.action]))
	rows.append_array(_pending_rows(state, data, viewer, hex, revision))
	return rows


static func _rail_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		unit_id: String, revision: int) -> Array:
	var usable := CampaignRailTransport.usable(state, viewer)
	if not usable.ok:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var id := unit_id
	if id == "":
		for candidate: String in units:
			var unit: Dictionary = units[candidate]
			if str(unit.get("side", "")) == viewer and str(unit.get("hex", "")) == hex:
				id = candidate
				break
	if id == "":
		return []
	var unit: Dictionary = units.get(id, {})
	if str(unit.get("side", "")) != viewer:
		return []
	if CampaignRailTransport.aboard(state, id):
		if not CampaignRailTransport.unload_trace_clear(state, data, viewer, hex):
			return []
		return [_row(revision, 0, "卸货", [{"type": CampaignRailTransport.TYPE_UNLOAD,
			"unitId": id, "railPathToSourceClear": true}])]
	var action := {"type": CampaignRailTransport.TYPE_LOAD, "unitId": id}
	if not CampaignRailTransport.apply(state.duplicate(true), viewer, action, data).ok:
		return []
	return [_row(revision, 0, "登上铁路（再点目标格）", [action])]


static func _front_barrage_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var rows: Array = []
	if FrontBarrage.active(state).is_empty():
		for marker: Dictionary in FrontBarrage.markers(state, data):
			var number := int(marker.front)
			if FrontBarrage.placement(state, viewer, data, number, hex).ok:
				rows.append(_row(revision, rows.size(), "放置第 %d 方面军炮兵标记" % number,
					[{"type": FrontBarrage.PLACE, "front": number, "targetHex": hex}]))
		return rows
	var draft: Array = selection.get("frontBatteries", [])
	if front_barrage_capacity(state, data, unit_id) > 0:
		var label := "将该炮移出合射名单" if unit_id in draft else "将该炮加入合射名单"
		rows.append(_row(revision, rows.size(), label,
			[{"type": "toggle-front-barrage-battery", "unitId": unit_id}]))
	if not _enemy_combat_at(units, viewer, hex):
		return rows
	var selected := _batteries(state, {"unitIds": draft}, data, viewer, "", hex)
	if selected.size() > 1 and selected.size() == draft.size():
		_add_front_volley(rows, state, data, viewer, hex, revision, selected, "所选火炮合射")
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		var unfired := front_barrage_capacity(state, data, id)
		if unfired <= 0:
			continue
		if _batteries(state, {"unitIds": [id]}, data, viewer, "", hex).is_empty():
			continue
		var name := str(definitions.get(str(unit.get("definition", "")), {}).get("name", id))
		var independent := int(unit.get("printedRe", 1)) > 1
		for re in range(1, unfired + 1):
			var label := "%s（%d RE）" % [name, re] if independent else name
			_add_front_volley(rows, state, data, viewer, hex, revision, [{"unitId": id, "re": re}], label)
	return rows


static func front_barrage_capacity(state: Dictionary, data: Dictionary, id: String) -> int:
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	if unit.get("side") != "soviet" or unit.get("combat") != true or unit.has("reserve") \
			or unit.get("disorganized") == true or str(unit.get("mode", "combat")) != "combat" \
			or unit.get("exploit") == true or str(unit.get("hex", "")) == "":
		return 0
	var face := _face_stats(unit, data.get("view", {}).get("catalog", {}).get("definitions", {}))
	var strength: Variant = face.get("barrage")
	if not (strength is int or strength is float) or float(strength) < 1 or int(face.get("range", -1)) < 0:
		return 0
	var capacity := Losses.remaining(unit) if int(unit.get("printedRe", 1)) > 1 else 1
	return capacity - CampaignCombat._used_re(state, id)


static func _add_front_volley(rows: Array, state: Dictionary, data: Dictionary, side: String,
		hex: String, revision: int, batteries: Array, label: String) -> void:
	var action := {"type": "declare-campaign-barrage", "target": hex, "batteries": batteries}
	if CampaignCombat._declare_barrage(state, side, action, data).ok:
		rows.append(_row(revision, rows.size(), "免费轰炸 · %s" % label, [action]))


## OCS IV-B 初设右键：只列此刻真能切换的模式，归入「模式改变」组。
static func _setup_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		unit_id: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if unit_id != "":
		var picked: Dictionary = units.get(unit_id, {})
		if str(picked.get("side", "")) != viewer:
			return []
	else:
		for id: String in units:
			if str(units[id].get("side", "")) != viewer or str(units[id].get("hex", "")) != hex:
				continue
			if not CampaignSetup.mode_options(state, data, viewer, id).is_empty():
				unit_id = id
				break
	if unit_id == "":
		return []
	var done_value: Variant = state.get("setup", {}).get("done", {})
	var done: Dictionary = done_value if done_value is Dictionary else {}
	if bool(done.get(viewer, false)):
		return []
	var rows := []
	for raw: Variant in CampaignSetup.mode_options(state, data, viewer, unit_id):
		if not raw is Dictionary:
			continue
		var option: Dictionary = raw
		var mode := str(option.get("mode", ""))
		rows.append({
			"key": "action:%d:setup-mode:%s:%s" % [revision, unit_id, mode],
			"label": "初设设为%s" % str(option.get("label", mode)),
			"group": "模式改变",
			"rule": "IV-B",
			"actions": [{"type": CampaignSetup.TYPE_MODE, "unitId": unit_id, "mode": mode}],
		})
	return rows


static func _release_rows(state: Dictionary, viewer: String, hex: String, unit_id: String,
		revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids := [unit_id] if unit_id != "" else []
	if ids.is_empty():
		for id: String in units:
			if str(units[id].get("hex", "")) == hex:
				ids.append(id)
				break
	if ids.is_empty():
		return []
	var unit: Dictionary = units.get(ids[0], {})
	if str(unit.get("side", "")) != viewer or not unit.has("reserve"):
		return []
	return [_row(revision, 0, "释放预备", [{"type": "release-campaign-reserve",
		"unitId": str(ids[0])}])]


static func _barrage_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	# 14.4f：防空命中后任务方先在损失表候选里选一架，之后才生成轰炸。
	var pending: Variant = state.get("airFlak")
	if pending is Dictionary:
		var flak: Dictionary = pending
		if str(flak.get("side", "")) != viewer:
			return []
		var flak_rows := []
		for id: Variant in flak.get("candidates", []):
			flak_rows.append(_row(revision, flak_rows.size(), "防空损失：" + str(id),
				[{"type": "choose-campaign-air-flak-loss", "unitId": str(id)}]))
		return flak_rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var batteries := _batteries(state, selection, data, viewer, unit_id, hex)
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := CampaignSupply.network_for(state, data, viewer)
	var rows := []
	# HR-7：对单门选中的炮兵给出因子档位（只打部分轰炸值以省补给）。
	if unit_id != "" and SeriesRules.options(data).get("artilleryFactors", false) == true:
		var battery_unit: Dictionary = units.get(unit_id, {})
		if str(battery_unit.get("side", "")) == viewer:
			var face := _face_stats(battery_unit, data.get("view", {}).get("catalog", {}).get("definitions", {}))
			var total := int(face.get("barrage", 0))
			var chosen := int((selection.get("barrageFactors", {}) as Dictionary).get(unit_id, total))
			if total > 1:
				for n in range(total - 1, 0, -1):
					if n == chosen:
						continue
					rows.append(_row(revision, rows.size(), "本炮打 %d/%d 因子" % [n, total],
						[{"type": "set-barrage-factors", "unitId": unit_id, "factors": n}]))
				if chosen != total:
					rows.append(_row(revision, rows.size(), "本炮恢复全 %d 因子" % total,
						[{"type": "set-barrage-factors", "unitId": unit_id, "factors": total}]))
	if not batteries.is_empty():
		for dump_hex: String in dumps:
			if int(dumps[dump_hex]) <= 0:
				continue
			var traceable := true
			for battery: Dictionary in batteries:
				var unit: Dictionary = units[str(battery.unitId)]
				if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
						str(unit.get("mobility", "leg")), str(battery.unitId)):
					traceable = false
					break
			if not traceable:
				continue
			rows.append(_row(revision, rows.size(), "轰炸", [{"type": "declare-campaign-barrage",
				"batteries": batteries, "target": hex,
				"supply": {"source": {"kind": "dump", "hex": dump_hex}}}]))
	# OCS 10.2/14.7：现役飞机可对同格做空军轰炸（无补给费，最多四架）；战斗阶段只有炮兵。
	var aircraft := _aircraft_for(state, data, viewer, hex)
	if not aircraft.is_empty() and CampaignCombat.air_barrage_available(state, data, viewer) \
			and not CampaignCombat._phase_barraged(state, hex):
		rows.append(_row(revision, rows.size(), "空军轰炸", [{"type": "declare-campaign-barrage",
			"aircraft": aircraft, "target": hex}]))
	return rows


## 按轰炸值从高到低挑最多四架现役飞机；地图基地按印刷航程，盒外基地按 1.3/06 的盒距口径。
static func _aircraft_for(state: Dictionary, data: Dictionary, viewer: String, target: String) -> Array:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var defender := "soviet" if viewer == "axis" else "axis"
	# TTW 2.2f：反坦克机（Hs.129/Ju.87G）只能轰炸含黄/红符号的格，右键行不能把它们混进普通目标任务。
	var tank_buster_ok := SpecialRules.tank_buster_target_ok(state, target, defender)
	var target_base := {"kind": "hex", "hex": target}
	var candidates := []
	for raw: Variant in state.get("opening", {}).get("pieces", []):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != viewer \
				or piece.get("active") != true:
			continue
		if not tank_buster_ok and SpecialRules.is_tank_buster(piece, definitions):
			continue
		var location: Variant = piece.get("location")
		if not location is Dictionary:
			continue
		var base := AirBases.normalize_base(location)
		if base.is_empty():
			continue
		if str(base.get("kind", "")) == "off-map-air":
			# 1.3 罗马尼亚盒只给轴心；06 苏军东侧盒只给苏军。不能用错阵营盒里的飞机出任务。
			if RumaniaAirBox.is_box(base):
				if viewer != "axis" or not RumaniaAirBox.configured(data) \
						or RumaniaAirBox.capacity_error(state, viewer) != "":
					continue
			elif not CampaignOffmapAir.usable(base, viewer, data):
				continue
		var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
		var key := "moveStats" if piece.get("reduced") == true else "combatStats"
		var stats: Variant = definition.get(key)
		if not stats is Dictionary:
			stats = definition.get("combatStats")
		if not stats is Dictionary:
			continue
		var bombing: Variant = (stats as Dictionary).get("bombing")
		var range: Variant = (stats as Dictionary).get("range")
		if not (bombing is int or bombing is float) or float(bombing) < 1:
			continue
		if not (range is int or range is float):
			continue
		if str(base.get("kind", "")) == "off-map-air" and RumaniaAirBox.is_box(base) \
				and RumaniaAirBox.mission_error(target, int(range), data) != "":
			continue
		if not AirBases.in_range(base, target_base, int(range), data):
			continue
		candidates.append({"id": str(piece.get("id", "")), "bombing": float(bombing)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.bombing) > float(b.bombing))
	var chosen := []
	for candidate: Dictionary in candidates:
		if chosen.size() >= 4:
			break
		chosen.append(str(candidate.id))
	return chosen


## OCS 8.0：移动段右键相邻敌格给出突袭；攻方补给按普通战斗 1T/攻击步。
static func _overrun_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var neighbors: Array = data.get("view", {}).get("mapGraph", {}).get("neighbors", {}).get(hex, [])
	var ids := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		if unit.get("attackCapable") == true and str(unit.get("hex", "")) in neighbors:
			ids.append(id)
	if ids.is_empty():
		return []
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
	var terrain := str(terrains[0]) if not terrains.is_empty() else ""
	var cost := 0
	for id: String in ids:
		cost += Losses.remaining(units[id])
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := CampaignSupply.network_for(state, data, viewer)
	var reaction := str(cursor.get("phase", "")) == "reaction"
	var rows := []
	for dump_hex: String in dumps:
		if int(dumps[dump_hex]) < cost:
			continue
		var traceable := true
		for id: String in ids:
			var unit: Dictionary = units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
					str(unit.get("mobility", "leg")), id):
				traceable = false
				break
		if not traceable:
			continue
		var action := {"type": "declare-campaign-overrun", "chooseDefenderSupply": true, "attackers": ids, "target": hex,
			"terrain": terrain, "supply": {"source": {"kind": "dump", "hex": dump_hex}}}
		if not bool(CampaignOverrun.check(state, viewer, action, data, reaction).get("ok", false)):
			continue
		rows.append(_row(revision, rows.size(), "突袭", [action]))
	if rows.is_empty():
		var payment := CampaignPayments.attack_option(state, data, viewer, ids, network)
		if not payment.is_empty():
			var action := {"type": "declare-campaign-overrun", "chooseDefenderSupply": true, "attackers": ids, "target": hex,
				"terrain": terrain, "supply": payment}
			if CampaignOverrun.check(state, viewer, action, data, reaction).ok:
				rows.append(_row(revision, 0, "突袭 · 分配战斗补给", [action]))
	return rows


static func _combat_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var neighbors: Array = data.get("view", {}).get("mapGraph", {}).get("neighbors", {}).get(hex, [])
	var ids := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		if unit.get("attackCapable") == true and str(unit.get("hex", "")) in neighbors:
			ids.append(id)
	if ids.is_empty():
		return []
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
	var terrain := str(terrains[0]) if not terrains.is_empty() else ""
	var cost := 0
	for id: String in ids:
		cost += Losses.remaining(units[id])
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := CampaignSupply.network_for(state, data, viewer)
	for dump_hex: String in dumps:
		if int(dumps[dump_hex]) < cost:
			continue
		var traceable := true
		for id: String in ids:
			var unit: Dictionary = units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
					str(unit.get("mobility", "leg")), id):
				traceable = false
				break
		if traceable:
			return [_row(revision, 0, "地面战斗", [{"type": "declare-campaign-combat",
				"attackers": ids, "target": hex, "terrain": terrain, "chooseDefenderSupply": true,
				"supply": {"source": {"kind": "dump", "hex": dump_hex}}}])]
	var payment := CampaignPayments.attack_option(state, data, viewer, ids, network)
	if not payment.is_empty():
		var label := "地面战斗 · 部队储备" if not payment.internal.is_empty() else "地面战斗 · 分配战斗补给"
		return [_row(revision, 0, label, [{"type": "declare-campaign-combat", "attackers": ids,
			"target": hex, "terrain": terrain, "supply": payment, "chooseDefenderSupply": true}])]
	return []


static func _pending_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	var rows := []
	var barrage: Variant = state.get("barrage")
	if barrage is Dictionary:
		var current: Dictionary = barrage
		if str(current.get("defender", "")) == viewer and str(current.get("target", "")) == hex:
			if not current.has("roll"):
				var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
				for terrain: Variant in terrains:
					rows.append(_row(revision, 100 + rows.size(), "地形：%s" % str(terrain),
						[{"type": "choose-campaign-barrage-terrain", "terrain": str(terrain)}]))
			elif int(current.get("lossesDue", 0)) > 0:
				var units: Dictionary = state.get("opening", {}).get("units", {})
				var due := int(current.get("lossesDue", 0))
				var spread: Array = []
				var left := due
				for id: String in current.get("defenders", []):
					var unit: Dictionary = units.get(id, {})
					var capacity := Losses.remaining(unit)
					if capacity >= due:
						rows.append(_row(revision, 100 + rows.size(), "损失：%s" % str(unit.get("label", id)),
							[{"type": "assign-campaign-barrage-loss",
								"allocation": [{"unitId": id, "steps": due}]}]))
					if left > 0 and capacity > 0:
						var steps := mini(left, capacity)
						spread.append({"unitId": id, "steps": steps})
						left -= steps
				if left == 0 and spread.size() > 1:
					rows.append(_row(revision, 100 + rows.size(), "将 %d 步损失分摊到多枚单位" % due,
						[{"type": "assign-campaign-barrage-loss", "allocation": spread}]))
		return rows
	var combat: Variant = state.get("combat")
	if combat is Dictionary:
		var current: Dictionary = combat
		var step := str(current.get("step", ""))
		var target := str(current.get("target", ""))
		if step == "defender-supply" and str(current.get("defender", "")) == viewer and target == hex:
			var payment := CampaignPayments.open(state, data, viewer)
			for option: Dictionary in SeriesCombatSupply.defense_options(payment.board, payment.ledger, current.defenders):
				rows.append(_row(revision, 100 + rows.size(), ScorpionView.defense_supply_label(option, payment.board, data),
					[option.merged({"type": CampaignCombat.TYPE_DEFENSE_SUPPLY})]))
		elif step == "attacker-result" and str(current.get("attacker", "")) == viewer and target == hex:
			rows.append_array(_attacker_result_rows(current, state, data, viewer, revision))
		elif step == "defender-result" and str(current.get("defender", "")) == viewer and target == hex:
			rows.append_array(_defender_result_rows_for(current, state, data, viewer, revision))
		elif step == "advance" and str(current.get("attacker", "")) == viewer and target == hex:
			rows.append(_row(revision, 201, "推进战斗", [{"type": "advance-campaign-combat"}]))
			rows.append_array(_advance_breakdown_rows(current, state, data, viewer, revision))
	return rows


## OCS 20.0a 第二窗口：战后推进前，攻方存活参战者可拆出拆分单位并随同进格。
static func _advance_breakdown_rows(combat: Dictionary, state: Dictionary, data: Dictionary,
		viewer: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var attackers: Array = combat.get("attackers", [])
	var rows := []
	for raw_id: Variant in attackers:
		var parent_id := str(raw_id)
		if not units.has(parent_id) or str(units[parent_id].get("hex", "")) == "":
			continue
		for option: Dictionary in CampaignBreakdown.advance_options(state, viewer, parent_id, data, attackers):
			rows.append(_row(revision, 220 + rows.size(), "推进并拆出 %s · %s" % [
				str(option.get("name", "")), str(units[parent_id].get("label", parent_id))],
				[{"type": "advance-campaign-combat", "breakdowns": [{"parentId": parent_id,
					"definitions": [str(option.get("definition", ""))]}]}]))
	return rows


## OCS 20.0d：阶段末吸收窗口 — 只列义务清单里的母单位与拆分单位，玩家逐条并回。
static func _breakdown_absorb_rows(state: Dictionary, data: Dictionary, viewer: String,
		revision: int) -> Array:
	var window: Dictionary = state.get("breakdownAbsorb", {})
	if str(window.get("side", "")) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var rows := []
	for obligation: Dictionary in (window.get("obligations", []) as Array):
		var parent_id := str(obligation.get("parentId", ""))
		var parent: Dictionary = units.get(parent_id, {})
		var parent_name := str((definitions.get(str(parent.get("definition", "")), {}) as Dictionary).get(
			"name", str(parent.get("label", parent_id))))
		for raw_id: Variant in (obligation.get("breakdownIds", []) as Array):
			var detached_id := str(raw_id)
			var detached: Dictionary = units.get(detached_id, {})
			var detached_name := str((definitions.get(str(detached.get("definition", "")), {}) as Dictionary).get(
				"name", str(detached.get("label", detached_id))))
			rows.append(_row(revision, 400 + rows.size(), "吸收 %s 回 %s" % [detached_name, parent_name],
				[{"type": CampaignBreakdown.TYPE_ABSORB, "parentId": parent_id, "breakdownId": detached_id}]))
	return rows


## OCS 20.0a 第一窗口 — 开始移动：选中（或右击格内）多步战斗单位列出可拆出的 1 RE 拆分单位。
static func _breakdown_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		unit_id: String, revision: int) -> Array:
	if not CampaignBreakdown.in_detach_window(state, viewer):
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var candidates: Array = []
	if unit_id != "" and units.has(unit_id):
		candidates.append(unit_id)
	else:
		for raw_id: Variant in units:
			var unit: Dictionary = units[raw_id]
			if str(unit.get("side", "")) == viewer and str(unit.get("hex", "")) == hex:
				candidates.append(str(raw_id))
	var rows := []
	for raw_id: Variant in candidates:
		var parent_id := str(raw_id)
		var unit: Dictionary = units.get(parent_id, {})
		if str(unit.get("side", "")) != viewer or str(unit.get("hex", "")) != hex:
			continue
		for option: Dictionary in CampaignBreakdown.options(state, viewer, parent_id, data):
			rows.append(_row(revision, 190 + rows.size(), "拆出 %s · 1 步" % str(option.get("name", "")),
				[{"type": CampaignBreakdown.TYPE_DETACH, "parentId": parent_id,
					"definitions": [str(option.get("definition", ""))]}]))
	return rows


## 撤退窗口（9.12）：母单位在本步结算后仍留超过 1 步时，才列随撤退拆出的候选。
static func _retreat_breakdown_rows(state: Dictionary, data: Dictionary, side: String,
		units: Dictionary, departing: Array, loss_order: Array, option: int,
		action_base: Dictionary, label_prefix: String, index_base: int, revision: int) -> Array:
	var rows := []
	for raw_id: Variant in departing:
		var parent_id := str(raw_id)
		var parent: Dictionary = units.get(parent_id, {})
		if parent.is_empty() or str(parent.get("hex", "")) == "":
			continue
		var lost := 0
		for entry: Variant in loss_order:
			if str(entry) == parent_id:
				lost += 1
		if int(parent.get("printedRe", 0)) - int(parent.get("stepsLost", 0)) - lost <= 1:
			continue
		for split_option: Dictionary in CampaignBreakdown.retreat_options(state, side, parent_id,
				data, departing):
			var action: Dictionary = action_base.duplicate(true)
			action["breakdowns"] = [{"parentId": parent_id,
				"definitions": [str(split_option.get("definition", ""))]}]
			rows.append(_row(revision, index_base + rows.size(), "%s · 拆出 %s · %s" % [
				label_prefix, str(split_option.get("name", "")),
				str(parent.get("label", parent_id))], [action]))
	return rows


## 攻方结果：吃成步损或把选项换成撤退（9.10d：撤退则不给进击标记）。
static func _attacker_result_rows(combat: Dictionary, state: Dictionary, data: Dictionary,
		viewer: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids: Array = combat.get("attackers", [])
	var leader := str(combat.get("attackerLeader", ""))
	var result: Dictionary = (combat.get("roll", {}) as Dictionary).get("attacker", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var loss := int(result.get("loss", 0))
	var option := int(result.get("option", 0))
	var mandatory := mini(available, loss)
	var option_limit := mini(option, available - mandatory)
	var total := mandatory + option_limit
	var rows := []
	var order := CampaignCombat._default_loss_order(remaining, leader, total, ids)
	if total == 0 or order.size() == total:
		rows.append(_row(revision, 200, "结算战斗（损失 %d 步）" % total,
			[{"type": "resolve-campaign-combat", "lossOrder": order, "optionLosses": option_limit}]))
	if option > 0:
		var retreat_order := CampaignCombat._default_loss_order(remaining, leader, mandatory, ids)
		var retreat_action := {"type": "resolve-campaign-combat", "lossOrder": retreat_order,
			"optionLosses": 0}
		rows.append(_row(revision, 210, "选项：撤退 %d 格" % option, [retreat_action]))
		rows.append_array(_retreat_breakdown_rows(state, data, str(combat.get("attacker", viewer)),
			units, ids, retreat_order, option, retreat_action, "选项：撤退 %d 格" % option, 211, revision))
	return rows


## 守方结果：逐枚选择谁挨打（9.11c），或把选项换成撤退/忽略（9.10c）。
static func _defender_result_rows(combat: Dictionary, state: Dictionary, revision: int) -> Array:
	return _defender_result_rows_for(combat, state, {}, "", revision)


static func _defender_result_rows_for(combat: Dictionary, state: Dictionary, data: Dictionary,
		viewer: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids: Array = combat.get("defenders", [])
	var leader := str(combat.get("defenderLeader", ""))
	var result: Dictionary = (combat.get("roll", {}) as Dictionary).get("defender", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var loss := int(result.get("loss", 0))
	var option := int(result.get("option", 0))
	var mandatory := mini(available, loss)
	var option_limit := mini(option, available - mandatory)
	var total := mandatory + option_limit
	var rows := []
	var candidates := CampaignCombat._candidate_allocations(remaining, leader, total, ids)
	for index in range(candidates.size()):
		var alloc: Dictionary = candidates[index]
		var order := CampaignCombat._order_from_counts(alloc, leader, ids)
		var label := "结算守方结果" if total == 0 else "损失：" + _allocation_label(alloc, units)
		rows.append(_row(revision, 300 + index, label,
			[{"type": "settle-campaign-combat-defender", "lossOrder": order,
				"optionLosses": option_limit}]))
	if option > 0:
		var base := CampaignCombat._default_loss_order(remaining, leader, mandatory, ids)
		var retreat_action := {"type": "settle-campaign-combat-defender", "lossOrder": base,
			"optionLosses": 0}
		rows.append(_row(revision, 350, "选项：撤退 %d 格" % option, [retreat_action]))
		rows.append_array(_retreat_breakdown_rows(state, data, str(combat.get("defender", viewer)),
			units, ids, base, option, retreat_action, "选项：撤退 %d 格" % option, 352, revision))
	if bool(combat.get("defenderMayIgnore", false)):
		var base2 := CampaignCombat._default_loss_order(remaining, leader, mandatory, ids)
		rows.append(_row(revision, 351, "忽略选项（损失 %d 步）" % mandatory,
			[{"type": "settle-campaign-combat-defender", "lossOrder": base2, "optionLosses": 0,
				"ignoreDefenderOption": true}]))
	return rows


static func _allocation_label(allocation: Dictionary, units: Dictionary) -> String:
	var parts := []
	for id: String in allocation:
		var steps := int(allocation[id])
		if steps <= 0:
			continue
		parts.append("%s×%d" % [str(units.get(id, {}).get("label", id)), steps])
	return " + ".join(parts) if not parts.is_empty() else "无"


static func _batteries(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, unit_id: String, target: String) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var batteries := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		var face := _face_stats(unit, definitions)
		var raw: Variant = face.get("barrage")
		if not (raw is int or raw is float) or float(raw) < 1:
			continue
		var printed_range := int(face.get("range", -1))
		if printed_range < 0 or Modes.is_strategic(unit):
			continue
		if CampaignCombat._distance(neighbors, str(unit.get("hex", "")), target, printed_range) > printed_range:
			continue
		var entry := {"unitId": id}
		# HR-7：玩家可在菜单里让本炮只打部分因子，声明时按实际因子算列位与费用。
		var total := int(raw)
		var chosen := int((selection.get("barrageFactors", {}) as Dictionary).get(id, total))
		if SeriesRules.options(data).get("artilleryFactors", false) == true \
				and chosen >= 1 and chosen < total:
			entry["factors"] = chosen
		batteries.append(entry)
	return batteries


static func _selection_ids(selection: Dictionary, unit_id: String, viewer: String,
		units: Dictionary) -> Array:
	var ids := []
	for raw: Variant in selection.get("unitIds", []):
		var id := str(raw)
		if units.has(id) and str(units[id].get("side", "")) == viewer:
			ids.append(id)
	if ids.is_empty() and unit_id != "" and units.has(unit_id) \
			and str(units[unit_id].get("side", "")) == viewer:
		ids.append(unit_id)
	if ids.is_empty():
		var selected := str(selection.get("unitId", ""))
		if selected != "" and units.has(selected) and str(units[selected].get("side", "")) == viewer:
			ids.append(selected)
	return ids


static func _enemy_combat_at(units: Dictionary, viewer: String, hex: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != viewer and str(unit.get("hex", "")) == hex \
				and unit.get("combat") == true:
			return true
	return false


static func _face_stats(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var key := "moveStats" if str(unit.get("mode", "combat")) != "combat" else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	return stats if stats is Dictionary else {}


## TTW 2.2a / 14.7d：低空扫射只在移动环节由单架 Ju.87/Hs.129 执行（规则层校验观察员/航程/防空）。
static func _hip_shoot_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	var rows := []
	if hex == "" or not CampaignCombat.air_hip_shoot_available(state, data, viewer):
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return rows
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != viewer \
				or piece.get("active") != true:
			continue
		if not SpecialRules.can_hip_shoot(piece, definitions):
			continue
		var piece_id := str(piece.get("id", ""))
		if piece_id == "":
			continue
		var name := str((definitions.get(str(piece.get("definition", "")), {}) as Dictionary).get("name", piece_id))
		var action := {"type": "declare-campaign-barrage", "hipShoot": true,
			"aircraft": [piece_id], "target": hex}
		if not CampaignCombat._declare_barrage(state.duplicate(true), viewer, action, data).ok:
			continue
		rows.append({"key": "menu:%d:hip-%d" % [revision, rows.size()],
			"label": "低空扫射 · %s" % name, "actions": [action]})
	return rows


## TTW 2.2b：航空队 HQ 每局一次空运 1/2 SP 到 60 格内任意友方格。
static func _luftflotte_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	var rows := []
	if viewer != "axis" or hex == "":
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != CampaignLuftflotte.KIND:
			continue
		if str(unit.get("hex", "")) == "" or bool(unit.get("deadPile", false)):
			continue
		var action := {"type": CampaignLuftflotte.TYPE_PLACE_SUPPLY, "unitId": str(raw_id), "hex": hex}
		if not CampaignLuftflotte.place_supply(state.duplicate(true), "axis", action, data).ok:
			continue
		rows.append({"key": "menu:%d:luft-%d" % [revision, rows.size()],
			"label": "航空队空运补给 → %s" % hex, "actions": [action]})
	return rows


## TTW 2.3c D：AGS HQ 在移动阶段开始同格的 1 SP 可装车；战斗模式每回合可投放到投递距离内任意格。
static func _ags_supply_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		selection: Dictionary, revision: int) -> Array:
	var rows := []
	if viewer != "axis" or hex == "":
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hqKind", "")) not in CampaignAgs.ARMY_GROUP_KINDS:
			continue
		if str(unit.get("hex", "")) != hex or bool(unit.get("deadPile", false)):
			continue
		if int(unit.get("carriedSpTokens", 0)) >= CampaignAgs.SP_TOKENS:
			continue
		var load := {"type": CampaignAgs.TYPE_LOAD_SUPPLY, "unitId": str(raw_id)}
		if CampaignAgs.apply_supply(state.duplicate(true), "axis", load, data).ok:
			rows.append({"key": "menu:%d:ags-load-%d" % [revision, rows.size()],
				"label": "AGS 装车 1 SP @%s" % hex, "actions": [load]})
	var candidates := []
	var selected := str(selection.get("unitId", ""))
	if selected != "":
		candidates.append(selected)
	for raw: Variant in (selection.get("unitIds", []) as Array):
		if not candidates.has(str(raw)):
			candidates.append(str(raw))
	for raw: Variant in candidates:
		var hq_id := str(raw)
		var unit: Dictionary = units.get(hq_id, {})
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "hq" \
				or str(unit.get("hqKind", "")) not in CampaignAgs.ARMY_GROUP_KINDS:
			continue
		if str(unit.get("hex", "")) == "" or bool(unit.get("deadPile", false)):
			continue
		var place := {"type": CampaignAgs.TYPE_PLACE_SUPPLY, "unitId": hq_id, "hex": hex}
		if not CampaignAgs.apply_supply(state.duplicate(true), "axis", place, data).ok:
			continue
		rows.append({"key": "menu:%d:ags-place-%d" % [revision, rows.size()],
			"label": "AGS 投放 1 SP → %s" % hex, "actions": [place]})
	return rows


## TTW 2.3a：轴心增援阶段放置/移走 Kessel HQ（规则层负责窗口与 3 回合返还）。
static func _kessel_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	var rows := []
	if viewer != "axis" or hex == "":
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "axis" or not CampaignKessel.is_kessel_unit(unit, data):
			continue
		if str(unit.get("hex", "")) != hex or bool(unit.get("deadPile", false)):
			continue
		var remove := {"type": CampaignKessel.TYPE_REMOVE, "unitId": str(raw_id)}
		if CampaignKessel.apply(state.duplicate(true), "axis", remove, data).ok:
			rows.append({"key": "menu:%d:kessel-remove-%d" % [revision, rows.size()],
				"label": "移走 Kessel HQ（3 回合后返还）", "actions": [remove]})
	var has_combat := false
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
				and not bool(unit.get("deadPile", false)) and str(unit.get("hex", "")) == hex:
			has_combat = true
			break
	if not has_combat:
		return rows
	for slot: Dictionary in CampaignKessel.slots(state, data):
		if not bool(slot.get("ready", false)):
			continue
		var place := {"type": CampaignKessel.TYPE_PLACE, "unitId": str(slot.get("unitId", "")), "hex": hex}
		if not CampaignKessel.apply(state.duplicate(true), "axis", place, data).ok:
			continue
		rows.append({"key": "menu:%d:kessel-place-%d" % [revision, rows.size()],
			"label": "放置 %s @%s" % [str(slot.get("name", "Kessel HQ")), hex], "actions": [place]})
	return rows


static func _air_pending_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	var board := CampaignAirOperations.board_view(state, data)
	var menu: Array = []
	if state.get("airfieldCapacityChoice") is Dictionary:
		ScorpionView._append_air_capacity_menu(board, viewer, data, menu)
	else:
		ScorpionView._append_air_pending_menu(board, viewer, data, menu)
	var rows := []
	for entry: Dictionary in menu:
		rows.append(_row(revision, 100 + rows.size(), str(entry.get("label", "")),
			entry.get("actions", [])))
	return rows


## OCS 14.7：移动阶段末空/海军射击段的空军轰炸行（地面炮兵不在该段轰炸）。
static func _air_barrage_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	if state.get("barrage") != null or state.get("combat") != null:
		return []
	if state.get("airMission") is Dictionary or state.get("airfieldCapacityChoice") != null:
		return []
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	if not CampaignCombat.air_barrage_available(state, data, viewer) \
			or CampaignCombat._phase_barraged(state, hex):
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var aircraft := _aircraft_for(state, data, viewer, hex)
	if aircraft.is_empty():
		return []
	return [_row(revision, 240, "空军轰炸", [{"type": "declare-campaign-barrage",
		"aircraft": aircraft, "target": hex}])]


## TTW 3.2：出动扫荡/运输破坏/转场/空运/空投。轰炸与贴地射击仍由战役轰炸入口处理。
static func _air_launch_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	if state.get("airMission") is Dictionary or state.get("airfieldCapacityChoice") != null:
		return []
	var cursor: Dictionary = state.get("cursor", {})
	if CampaignMovement.acting_side(cursor) != viewer:
		return []
	var allowed := CampaignAirOperations.segment_missions(state)
	if allowed.is_empty():
		return []
	var board := CampaignAirOperations.board_view(state, data)
	var selection := {"hex": hex}
	var menu: Array = []
	ScorpionView._append_air_launch_menu(board, viewer, selection, data, menu, allowed)
	var rows := []
	for entry: Dictionary in menu:
		var actions: Array = entry.get("actions", [])
		if actions.size() != 1:
			continue
		var action: Dictionary = actions[0]
		if str(action.get("mission", "")) not in CampaignAirOperations.OPS_MISSIONS:
			continue
		rows.append(_row(revision, 150 + rows.size(), str(entry.get("label", "")), actions))
		if rows.size() >= 16:
			break
	return rows


static func _air_drop_plan_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		unit_id: String, revision: int) -> Array:
	if viewer != "soviet":
		return []
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if phase != "setup" and str(cursor.get("phasing", "")) != "soviet":
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {}) if unit_id != "" else {}
	if unit.is_empty() or not DropPlan.eligible_unit(unit, data):
		return []
	var view: Dictionary = data.get("view", {})
	var dates: Array = view.get("turnDates", view.get("dates", []))
	var current_turn := int(state.get("turn", 0))
	var earliest := 1 if phase == "setup" else current_turn + 2
	var rows := []
	for turn in [earliest, earliest + 1]:
		if turn < earliest or turn > dates.size():
			continue
		var action := {"type": "plan-air-drop", "unitId": unit_id, "target": hex, "turn": turn}
		var checked := CampaignAirOperations.apply(state, "soviet", action, data)
		if not checked.ok:
			continue
		rows.append(_row(revision, 180 + rows.size(), "规划空投 %s → %s（第 %d 回合）" % [
			str(unit.get("label", unit_id)), hex, turn], [action]))
	return rows


static func _row(revision: int, index: int, label: String, actions: Array) -> Dictionary:
	return {"key": "menu:%d:%d" % [revision, index], "label": label, "actions": actions}
