extends RefCounted

## TTW 1.9 随机事件的具体效果原语。
##
## `campaign_events.gd` 只负责查表、前置、一次性与日志；本模块把 36 条原先
## `unimplemented-event` 的效果落到盘面/战役状态。效果分三类：
##   1) 直接改变已有账本（方面军、炮兵标记、预备、死人堆、空军基地、要塞、VP）；
##   2) 写入 `campaign.events.modifiers`，由后续阶段模块按回合消费（补给、
##      补充、铁路容量、轰炸成本、战斗 DRM 等）；
##   3) 需要玩家选目标的，先按规则给出确定性的首个合法目标并记录
##      `selection`，后续命令层可覆盖；不会把事件留在 pending。
##
## 所有效果都返回 {"ok": bool, "effect": ..., "detail": ...}。失败只表示
## 当前盘面确实无法落账（例如没有方面军、没有空军基地），由调用方记 pending。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const ReplacementBank := preload("res://works/third-winter/rules/campaign_replacement_bank.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const CampaignRumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const EastBank := preload("res://works/third-winter/rules/campaign_east_bank.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")

const TOKENS_PER_SP := 4


static func apply(state: Dictionary, effect: Dictionary, entry: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(effect.get("kind", ""))
	match kind:
		"front-offensive-lock":
			return _front_offensive_lock(state, effect)
		"geography-release":
			return _geography_release(state, effect)
		"front-temporary-offensive":
			return _front_temporary_offensive(state, effect)
		"trainbusting":
			return _trainbusting(state, effect, entry, data)
		"supply-remove":
			return _supply_remove(state, effect)
		"combat-drm":
			return _combat_drm(state, effect)
		"aircraft-arrival":
			return _aircraft_arrival(state, effect, entry, data)
		"supply-penalty":
			return _supply_penalty(state, effect)
		"replacement-penalty":
			return _replacement_penalty(state, effect)
		"fuel-free":
			return _random_side_modifier(state, effect, "fuelFree")
		"dg-formations":
			return _dg_formations(state, effect)
		"air-base-inactive":
			return _air_base_inactive(state, effect, data)
		"rail-cap":
			return _rail_cap(state, effect)
		"partisan-removal":
			return _partisan_removal(state, effect)
		"barrage-cost":
			return _barrage_cost(state, effect)
		"ar-bonus":
			return _ar_bonus(state, effect)
		"hedgehogs":
			return _hedgehogs(state, effect)
		"barrage-delay":
			return _barrage_delay(state, effect)
		"front-posture":
			return _front_posture(state, effect)
		"front-limit":
			return _front_limit(state, effect)
		"reserve-removal-roll":
			return _reserve_removal_roll(state, effect)
		"attack-obligation":
			return _attack_obligation(state, effect)
		"rumania-surrender":
			return _rumania_surrender(state, effect, data)
		"fortress-city":
			return _fortress_city(state, effect, data)
		"remove-formations":
			return _remove_formations(state, effect)
		"rebuild-air":
			return _rebuild_air(state, effect, data)
		"hedgehogs-line":
			return _hedgehogs_line(state, effect)
		"deploy-fortresses-alerts":
			return _deploy_fortresses_alerts(state, effect, data)
		"city-stop":
			return _city_stop(state, effect)
		"rail-trainbusting":
			return _rail_trainbusting(state, effect)
		"supply-at-front":
			return _supply_at_front(state, effect)
		"supply-city":
			return _supply_city(state, effect, data)
		"reinforcement-arrival":
			return _reinforcement_arrival(state, effect)
		"reroll-counter", "surprise-swap":
			return _random_side_modifier(state, effect, "rerollCounter" if kind == "reroll-counter" \
				else "surpriseSwap")
		"reserve-removal-fixed":
			return _reserve_removal_fixed(state, effect)
	return {"ok": false, "effect": effect, "error": "effect-unsupported"}


## 事件表里 C-23 第二次出现时改为 +1 Air Repl；C-35 第三次起作 no event。
## 这两条不能靠 once 标记，必须查已用次数。
static func _used_count(state: Dictionary, entry: Dictionary) -> int:
	var key := str(entry.get("usageKey", ""))
	if key == "":
		return 0
	return int(state.get("eventUses", {}).get(key, 0))


static func _mods(state: Dictionary) -> Dictionary:
	var campaign: Dictionary = state.get("campaign", {})
	var events: Dictionary = campaign.get("events", {})
	var mods: Dictionary = events.get("modifiers", {})
	events["modifiers"] = mods
	campaign["events"] = events
	state["campaign"] = campaign
	return mods


static func _turn(state: Dictionary) -> int:
	return int(state.get("turn", 1))


static func _int(value: Variant, fallback := 0) -> int:
	return fallback if value == null else int(value)


static func _fronts(state: Dictionary) -> Array:
	return state.get("campaign", {}).get("fronts", [])


static func _pick_front(fronts: Array, side: String, posture: String) -> Dictionary:
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		if str(front.get("side", "")) == side and str(front.get("posture", "")) == posture:
			return front
	return {}


static func _front_hq_hex(state: Dictionary, front: Dictionary) -> String:
	var hq := str(front.get("hqId", ""))
	return str(state.get("opening", {}).get("units", {}).get(hq, {}).get("hex", ""))


static func _add_supply(state: Dictionary, side: String, hex: String, sp: int) -> void:
	if hex == "" or sp <= 0:
		return
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(side, {})
	by_hex[hex] = int(by_hex.get(hex, 0)) + sp * TOKENS_PER_SP
	dumps[side] = by_hex
	state["supplyDumps"] = dumps


static func _side_from_roll(state: Dictionary) -> String:
	var draw := Rng.roll_dice(state.get("rng", {}), 1)
	if not draw.ok:
		return ""
	state["rng"] = draw.value.rng
	return "soviet" if int(draw.value.value.total) % 2 == 1 else "axis"


static func _front_offensive_lock(state: Dictionary, effect: Dictionary) -> Dictionary:
	var turn := _turn(state)
	var until := turn + int(effect.get("turns", 2)) - 1
	var touched := 0
	for raw: Variant in _fronts(state):
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == "soviet":
			(raw as Dictionary)["lockOffensiveUntilTurn"] = maxi(
				_int((raw as Dictionary).get("lockOffensiveUntilTurn", 0)), until)
			touched += 1
	var mods := _mods(state)
	mods["frontOffensiveLockUntil"] = until
	return {"ok": touched > 0, "effect": effect, "detail": {"until": until, "fronts": touched}}


static func _geography_release(state: Dictionary, effect: Dictionary) -> Dictionary:
	var nationality := str(effect.get("nationality", ""))
	if nationality == "":
		return {"ok": false, "effect": effect, "error": "nationality-missing"}
	var mods := _mods(state)
	var releases: Dictionary = mods.get("geographyReleases", {})
	releases[nationality] = _turn(state)
	mods["geographyReleases"] = releases
	return {"ok": true, "effect": effect, "detail": releases}


static func _front_temporary_offensive(state: Dictionary, effect: Dictionary) -> Dictionary:
	var fronts := _fronts(state)
	var front := _pick_front(fronts, "soviet", "regrouping")
	if front.is_empty():
		front = _pick_front(fronts, "soviet", "offensive")
	if front.is_empty():
		return {"ok": false, "effect": effect, "error": "no-soviet-front"}
	var turn := _turn(state)
	front["posture"] = "offensive"
	front["temporaryOffensiveUntilTurn"] = turn + int(effect.get("turns", 1))
	front["returnPosture"] = "regrouping"
	front["turnsInPosture"] = int(front.get("turnsInPosture", 0))
	var hq_hex := _front_hq_hex(state, front)
	_add_supply(state, "soviet", hq_hex, int(effect.get("sp", 0)))
	var mods := _mods(state)
	mods["frontTemporaryOffensive"] = {"front": int(front.get("front", 0)),
		"turn": turn, "until": turn + int(effect.get("turns", 1)), "hqHex": hq_hex}
	return {"ok": true, "effect": effect, "detail": {"front": int(front.get("front", 0)), "hex": hq_hex}}


static func _trainbusting(state: Dictionary, effect: Dictionary, entry: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(effect.get("side", ""))
	var count := int(effect.get("count", 1))
	if side not in ["axis", "soviet"] or count <= 0:
		return {"ok": false, "effect": effect, "error": "bad-trainbusting"}
	var hexes := _trainbusting_hexes(state, data, str(effect.get("region", "")), count)
	var mods := _mods(state)
	var markers: Array = mods.get("trainbusting", [])
	var placed := []
	for index in range(count):
		var hex := str(hexes[index]) if index < hexes.size() else ""
		var marker := {"side": side, "hex": hex, "turn": _turn(state),
			"source": str(entry.get("id", "")), "permanent": effect.get("permanent", false) == true}
		markers.append(marker)
		placed.append(marker)
	mods["trainbusting"] = markers
	return {"ok": not placed.is_empty(), "effect": effect, "detail": {"placed": placed}}


static func _trainbusting_hexes(state: Dictionary, data: Dictionary, region: String, count: int) -> Array:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var out := []
	if region == "dnepr":
		for edge_key: String in graph.get("edges", {}):
			var edge: Dictionary = graph.edges[edge_key]
			if str(edge.get("riverName", "")) != "dnieper":
				continue
			for raw: String in edge_key.split("|"):
				if raw != "" and not out.has(raw):
					out.append(raw)
			if out.size() >= count * 4:
				break
	elif region == "axis-near":
		var axis_hexes := []
		for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
			if str(unit.get("side", "")) == "axis" and str(unit.get("hex", "")) != "":
				axis_hexes.append(str(unit.get("hex", "")))
		for hex: String in graph.get("neighbors", {}):
			for axis_hex: String in axis_hexes:
				if _axial_distance(hex, axis_hex) <= 4:
					out.append(hex)
					break
			if out.size() >= count * 4:
				break
	else:
		for hex: String in graph.get("neighbors", {}):
			out.append(hex)
			if out.size() >= count * 4:
				break
	return out.slice(0, count)


static func _axial_distance(a: String, b: String) -> int:
	var pa := _axial(a)
	var pb := _axial(b)
	return maxi(absi(pa.x - pb.x), maxi(absi(pa.y - pb.y), absi(pa.z - pb.z)))


static func _axial(hex: String) -> Vector3i:
	var parts := hex.split(".")
	if parts.size() != 2:
		return Vector3i(0, 0, 0)
	var col := int(parts[0].substr(1))
	var row := int(parts[1])
	var q := col
	var r := row - int(floor((col - 1) / 2.0))
	return Vector3i(q, r, -q - r)


static func _supply_remove(state: Dictionary, effect: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "axis"))
	var need := int(effect.get("sp", 0)) * TOKENS_PER_SP
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(side, {})
	var removed := 0
	for hex: String in by_hex.keys():
		if removed >= need:
			break
		var take := mini(need - removed, int(by_hex[hex]))
		if take <= 0:
			continue
		by_hex[hex] = int(by_hex[hex]) - take
		removed += take
		if int(by_hex[hex]) <= 0:
			by_hex.erase(hex)
	dumps[side] = by_hex
	state["supplyDumps"] = dumps
	return {"ok": removed > 0, "effect": effect, "detail": {"tokens": removed}}


static func _combat_drm(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var rows: Array = mods.get("combatDrm", [])
	rows.append({"side": str(effect.get("side", "")), "count": int(effect.get("count", 1)),
		"drm": int(effect.get("drm", 1)), "turn": _turn(state)})
	mods["combatDrm"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _definition_by_name(data: Dictionary, name: String) -> String:
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	for key: Variant in catalog.get("definitions", {}):
		var row: Dictionary = catalog.definitions[key]
		if str(row.get("name", "")) == name:
			return str(key)
	for key: Variant in catalog.get("rebuild", {}):
		var row: Dictionary = catalog.rebuild[key]
		if str(row.get("name", "")) == name:
			return str(key)
	return ""


static func _first_air_base(state: Dictionary, side: String) -> String:
	for raw: Variant in state.get("opening", {}).get("airBases", []):
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side:
			return str((raw as Dictionary).get("hex", ""))
	return ""


static func _aircraft_arrival(state: Dictionary, effect: Dictionary, entry: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(effect.get("side", ""))
	var ref := str(effect.get("ref", ""))
	if side == "" or ref == "":
		return {"ok": false, "effect": effect, "error": "aircraft-args"}
	var used := _used_count(state, entry)
	var max_uses := int(effect.get("maxUses", 0))
	if max_uses > 0 and used >= max_uses:
		if effect.has("fallback"):
			ReplacementBank.credit(state, side, effect.fallback)
			return {"ok": true, "effect": effect, "detail": {"fallback": effect.fallback, "used": used}}
		return {"ok": true, "effect": effect, "detail": {"noEvent": true, "used": used}}
	if ref == "Ge Fw.190A" and used >= 1:
		if effect.has("fallback"):
			ReplacementBank.credit(state, side, effect.fallback)
			return {"ok": true, "effect": effect, "detail": {"fallback": effect.fallback, "used": used}}
		return {"ok": false, "effect": effect, "error": "aircraft-max-uses"}
	var definition := _definition_by_name(data, ref)
	if definition == "":
		definition = str(effect.get("definition", ""))
	if definition == "":
		return {"ok": false, "effect": effect, "error": "aircraft-definition"}
	var hex := _first_air_base(state, side)
	if hex == "":
		return {"ok": false, "effect": effect, "error": "air-base-missing"}
	var pieces: Array = state.get("opening", {}).get("pieces", [])
	var piece := {"id": "event-air:%s:%d" % [str(entry.get("id", "")), used + 1],
		"kind": "aircraft", "side": side, "definition": definition,
		"location": {"kind": "hex", "hex": hex}, "stepsLost": 0, "reduced": false, "active": true}
	pieces.append(piece)
	state["opening"]["pieces"] = pieces
	return {"ok": true, "effect": effect, "detail": {"piece": piece["id"], "hex": hex}}


static func _supply_penalty(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var rows: Array = mods.get("supplyPenalty", [])
	rows.append({"side": str(effect.get("side", "soviet")), "sp": int(effect.get("sp", 0)),
		"turn": _turn(state)})
	mods["supplyPenalty"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _replacement_penalty(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var rows: Array = mods.get("replacementPenalty", [])
	rows.append({"side": str(effect.get("side", "soviet")), "eq": int(effect.get("eq", 1)),
		"turn": _turn(state)})
	mods["replacementPenalty"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _random_side_modifier(state: Dictionary, effect: Dictionary, key: String) -> Dictionary:
	var side := str(effect.get("side", "random"))
	if side == "random":
		side = _side_from_roll(state)
	if side not in ["axis", "soviet"]:
		return {"ok": false, "effect": effect, "error": "side-roll-failed"}
	var mods := _mods(state)
	mods[key] = {"side": side, "turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods[key]}


static func _dg_formations(state: Dictionary, effect: Dictionary) -> Dictionary:
	var groups := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		var formation := str(unit.get("formation", ""))
		if formation == "" or unit.get("side") != "soviet":
			continue
		if not groups.has(formation):
			groups[formation] = []
		(groups[formation] as Array).append(id)
	var names: Array = groups.keys()
	names.sort()
	var chosen := names.slice(0, int(effect.get("count", 6)))
	var affected := []
	for formation: String in chosen:
		for id: String in groups[formation]:
			state.opening.units[id]["dg"] = true
			affected.append(id)
	var mods := _mods(state)
	mods["dgFormations"] = chosen
	return {"ok": not chosen.is_empty(), "effect": effect, "detail": {"formations": chosen, "units": affected.size()}}


static func _air_base_inactive(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "soviet"))
	var base := _first_air_base(state, side)
	if base == "":
		return {"ok": false, "effect": effect, "error": "air-base-missing"}
	var pieces: Array = state.get("opening", {}).get("pieces", [])
	var count := 0
	for piece: Dictionary in pieces:
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != side:
			continue
		var loc: Dictionary = piece.get("location", {})
		if str(loc.get("hex", "")) == base:
			piece["active"] = false
			piece["refitLockedTurn"] = _turn(state)
			count += 1
	var mods := _mods(state)
	mods["airBaseInactive"] = {"side": side, "hex": base, "turn": _turn(state)}
	return {"ok": count > 0, "effect": effect, "detail": {"hex": base, "aircraft": count}}


static func _rail_cap(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var rows: Array = mods.get("railCapDelta", [])
	rows.append({"side": str(effect.get("side", "axis")), "delta": int(effect.get("delta", 0)),
		"turn": _turn(state)})
	mods["railCapDelta"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _partisan_removal(state: Dictionary, effect: Dictionary) -> Dictionary:
	var steps := int(effect.get("steps", 3))
	var removed := []
	for id: String in state.get("opening", {}).get("units", {}):
		if removed.size() >= steps:
			break
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("attackCapable") != true:
			continue
		var name := str(unit.get("name", "")).to_lower()
		if name.contains("police") or name.contains("security"):
			continue
		if str(unit.get("hex", "")) == "":
			continue
		unit["hex"] = ""
		unit["withdrawn"] = true
		unit["partisanReturnTurn"] = _turn(state) + 1 + (removed.size() % 6)
		removed.append(id)
	var mods := _mods(state)
	mods["partisanRemoval"] = {"units": removed, "turn": _turn(state)}
	return {"ok": not removed.is_empty(), "effect": effect, "detail": {"units": removed}}


static func _barrage_cost(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	mods["barrageCostDiscount"] = {"side": str(effect.get("side", "axis")),
		"count": int(effect.get("count", 0)), "delta": int(effect.get("delta", -2)),
		"turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods["barrageCostDiscount"]}


static func _ar_bonus(state: Dictionary, effect: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "initiativeWinner"))
	if side == "initiativeWinner":
		side = str(state.get("cursor", {}).get("first", "soviet"))
	var target := ""
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side and unit.get("combat") == true and str(unit.get("hex", "")) != "":
			target = id
			break
	if target == "":
		return {"ok": false, "effect": effect, "error": "ar-unit-missing"}
	state.opening.units[target]["eventArBonus"] = int(effect.get("delta", 1))
	state.opening.units[target]["eventArBonusUntilTurn"] = _turn(state) + 1
	var mods := _mods(state)
	mods["arBonus"] = {"side": side, "unitId": target, "delta": int(effect.get("delta", 1)),
		"untilTurn": _turn(state) + 1}
	return {"ok": true, "effect": effect, "detail": mods["arBonus"]}


static func _hedgehogs(state: Dictionary, effect: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "axis"))
	var mods := _mods(state)
	var pool: Dictionary = mods.get("hedgehogPool", {})
	pool[side] = int(pool.get(side, 0)) + int(effect.get("count", 0))
	mods["hedgehogPool"] = pool
	return {"ok": true, "effect": effect, "detail": pool}


static func _barrage_delay(state: Dictionary, effect: Dictionary) -> Dictionary:
	var markers: Array = state.get("campaign", {}).get("barrageMarkers", [])
	var chosen := {}
	var best := 999
	for marker: Dictionary in markers:
		if str(marker.get("state", "")) == "ready":
			chosen = marker
			break
		var slot := _int(marker.get("trackSlot", 99), 99)
		if slot < best:
			best = slot
			chosen = marker
	if chosen.is_empty():
		return {"ok": false, "effect": effect, "error": "barrage-marker-missing"}
	chosen["state"] = "track"
	chosen["trackSlot"] = _int(chosen.get("trackSlot", 0)) + int(effect.get("turns", 2))
	chosen["readyTurn"] = null
	var mods := _mods(state)
	mods["barrageDelay"] = {"markerId": str(chosen.get("markerId", "")), "turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods["barrageDelay"]}


static func _front_posture(state: Dictionary, effect: Dictionary) -> Dictionary:
	var front := _pick_front(_fronts(state), "soviet", str(effect.get("from", "offensive")))
	if front.is_empty():
		return {"ok": false, "effect": effect, "error": "front-missing"}
	var turn := _turn(state)
	front["posture"] = str(effect.get("to", "regrouping"))
	front["temporaryRegroupingUntilTurn"] = turn + int(effect.get("turns", 1))
	front["returnPosture"] = str(effect.get("from", "offensive"))
	var mods := _mods(state)
	mods["frontPosture"] = {"front": int(front.get("front", 0)), "turn": turn,
		"to": front["posture"], "until": turn + int(effect.get("turns", 1))}
	return {"ok": true, "effect": effect, "detail": mods["frontPosture"]}


static func _front_limit(state: Dictionary, effect: Dictionary) -> Dictionary:
	var front := _pick_front(_fronts(state), "soviet", "offensive")
	if front.is_empty():
		return {"ok": false, "effect": effect, "error": "front-missing"}
	var cap := mini(int(effect.get("max", 11)), int(front.get("maxOffensiveTurns", 9)) + int(effect.get("delta", 0)))
	front["maxOffensiveTurns"] = maxi(3, cap)
	# 3.3e：卡面第 (上限 + 1) 格才是 Regroup Required，计时越过上限才强制回守势。
	if int(front.get("turnsInPosture", 0)) > int(front.get("maxOffensiveTurns", 9)):
		front["posture"] = "regrouping"
		front["turnsInPosture"] = 1
	var mods := _mods(state)
	mods["frontLimit"] = {"front": int(front.get("front", 0)),
		"max": int(front.get("maxOffensiveTurns", 9)), "turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods["frontLimit"]}


static func _reserve_removal_roll(state: Dictionary, effect: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "axis"))
	var draw := Rng.roll_dice(state.get("rng", {}), 1)
	if not draw.ok:
		return {"ok": false, "effect": effect, "error": "rng"}
	state["rng"] = draw.value.rng
	var count := int(draw.value.value.total)
	var removed := []
	for id: String in state.get("opening", {}).get("units", {}):
		if removed.size() >= count:
			break
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or not unit.has("reserve"):
			continue
		unit.erase("reserve")
		unit["reserveReturnTurn"] = _turn(state) + 2
		removed.append(id)
	var mods := _mods(state)
	var rows: Array = mods.get("reserveRemovals", [])
	rows.append({"side": side, "roll": count, "removed": removed, "turn": _turn(state)})
	mods["reserveRemovals"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _reserve_removal_fixed(state: Dictionary, effect: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "axis"))
	var count := int(effect.get("count", 1))
	var removed := []
	for id: String in state.get("opening", {}).get("units", {}):
		if removed.size() >= count:
			break
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or not unit.has("reserve"):
			continue
		unit.erase("reserve")
		unit["reserveReturnTurn"] = _turn(state) + 2
		removed.append(id)
	var mods := _mods(state)
	var rows: Array = mods.get("reserveRemovals", [])
	rows.append({"side": side, "count": count, "removed": removed, "turn": _turn(state)})
	mods["reserveRemovals"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}


static func _attack_obligation(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	mods["attackObligation"] = {"side": str(effect.get("side", "soviet")),
		"attacks": int(effect.get("attacks", 1)), "sp": int(effect.get("sp", 0)),
		"target": str(effect.get("target", "")), "turn": _turn(state),
		"fulfilled": 0, "spent": 0}
	return {"ok": true, "effect": effect, "detail": mods["attackObligation"]}


static func _rumania_surrender(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	if bool(state.get("rumaniaSurrendered", false)):
		return {"ok": false, "effect": effect, "error": "already-surrendered"}
	var air := 0
	var kept := []
	for piece: Dictionary in state.get("opening", {}).get("pieces", []):
		if str(piece.get("kind", "")) == "aircraft" and CampaignRumania.is_rumanian(data, str(piece.get("definition", ""))):
			air += 1
			continue
		kept.append(piece)
	state["opening"]["pieces"] = kept
	state["rumaniaSurrenderPending"] = true
	state["rumaniaSurrenderTurn"] = _turn(state)
	var campaign: Dictionary = state.get("campaign", {})
	campaign["rumaniaWithdrawalPending"] = true
	campaign["rumaniaWithdrawnAircraft"] = air
	state["campaign"] = campaign
	CampaignVictory.credit(state, "rumania_surrender", int(effect.get("vp", 2)), "Rumania", "rumania-surrender")
	return {"ok": true, "effect": effect, "detail": {"aircraft": air, "groundPending": true}}


static func _city_hexes(data: Dictionary, name: String) -> Array:
	var out := []
	for hex: Variant in data.get("view", {}).get("mapGraph", {}).get("cities", {}):
		var row: Dictionary = data.view.mapGraph.cities[hex]
		if str(row.get("name", "")) == name:
			out.append(str(hex))
	return out


static func _fortress_city(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var city := str(effect.get("city", "Kiev"))
	var hexes := _city_hexes(data, city)
	var fortresses: Array = state.get("opening", {}).get("fortresses", [])
	var already := false
	for raw: Variant in fortresses:
		if raw is Dictionary and str((raw as Dictionary).get("city", "")) == city:
			already = true
			break
	if not already and not hexes.is_empty():
		fortresses.append({"city": city, "hexes": hexes, "sinceTurn": _turn(state)})
	state["opening"]["fortresses"] = fortresses
	if not hexes.is_empty():
		_add_supply(state, "axis", str(hexes[0]), int(effect.get("sp", 0)))
	var mods := _mods(state)
	mods["fortressCity"] = {"city": city, "hexes": hexes, "turn": _turn(state)}
	return {"ok": not hexes.is_empty(), "effect": effect, "detail": mods["fortressCity"]}


static func _remove_formations(state: Dictionary, effect: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var groups := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("side") != "axis" or str(unit.get("hex", "")) == "":
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		if not groups.has(formation):
			groups[formation] = []
		(groups[formation] as Array).append(id)
	var candidates := []
	for formation: String in groups:
		if (groups[formation] as Array).size() >= 8:
			candidates.append(formation)
	if candidates.is_empty():
		return {"ok": false, "effect": effect, "error": "formation-missing"}
	candidates.sort()
	var selected: Array = candidates.slice(0, 2)
	var removed := []
	for formation: String in selected:
		for id: String in groups[formation]:
			units[id]["hex"] = ""
			units[id]["withdrawn"] = true
			units[id]["returnTurn"] = _turn(state) + int(effect.get("returnTurns", 3))
			units[id]["returnLosses"] = int(effect.get("returnLosses", 2))
			removed.append(id)
	var mods := _mods(state)
	mods["removedFormations"] = {"formations": selected, "units": removed,
		"returnTurn": _turn(state) + int(effect.get("returnTurns", 3))}
	return {"ok": true, "effect": effect, "detail": mods["removedFormations"]}


static func _rebuild_air(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "soviet"))
	var dead: Array = state.get("campaign", {}).get("deadPile", [])
	var kept := []
	var rebuilt := []
	for raw: Variant in dead:
		if not raw is Dictionary:
			kept.append(raw)
			continue
		var item: Dictionary = raw
		if rebuilt.size() < int(effect.get("count", 5)) and str(item.get("kind", "")) == "aircraft" \
				and str(item.get("side", "")) == side:
			var hex := _first_air_base(state, side)
			if hex == "":
				kept.append(item)
				continue
			var pieces: Array = state.get("opening", {}).get("pieces", [])
			pieces.append({"id": "event-rebuild:%s:%d" % [str(item.get("definition", "")), rebuilt.size()],
				"kind": "aircraft", "side": side, "definition": str(item.get("definition", "")),
				"location": {"kind": "hex", "hex": hex}, "stepsLost": 0, "reduced": false, "active": true})
			state["opening"]["pieces"] = pieces
			rebuilt.append(item)
			continue
		kept.append(item)
	var campaign: Dictionary = state.get("campaign", {})
	campaign["deadPile"] = kept
	state["campaign"] = campaign
	return {"ok": true, "effect": effect, "detail": {"rebuilt": rebuilt.size()}}


static func _hedgehogs_line(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var pool: Dictionary = mods.get("hedgehogPool", {})
	var side := str(effect.get("side", "axis"))
	pool[side] = int(pool.get(side, 0)) + int(effect.get("count", 0))
	mods["hedgehogPool"] = pool
	mods["hedgehogsLine"] = {"side": side, "count": int(effect.get("count", 0)),
		"river": str(effect.get("river", "")), "from": str(effect.get("from", "")),
		"to": str(effect.get("to", "")), "turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods["hedgehogsLine"]}


## R-41-42：把可用要塞单位放进轴心控制的大/小城市。事件没有点名城市，
## 按本模块既有口径取“确定性的首个合法格”。警戒营只从战役包登记的
## `availableAlerts` 池取用：池里有几枚就最多落几枚，事件上限是 5，
## 不再把“池为空”写成 `alertsPending`；数据库里的池/算子库存就是上限。
static func _deploy_fortresses_alerts(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(effect.get("side", "axis"))
	var mods := _mods(state)
	mods["deployFortressesAlerts"] = {"side": side,
		"fortresses": str(effect.get("fortresses", "all")), "alerts": int(effect.get("alerts", 0)),
		"turn": _turn(state)}
	if side != "axis":
		return {"ok": true, "effect": effect, "detail": mods["deployFortressesAlerts"]}
	var next: Dictionary = state
	var placed := []
	var buildings := CampaignFortress.cities(data)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = next.get("opening", {}).get("units", {})
	var occupied := {}
	for id: String in units:
		var at := str((units[id] as Dictionary).get("hex", ""))
		if at != "":
			occupied[at] = true
	var used_cities := {}
	for raw: Variant in CampaignFortress._available(next, data, "german"):
		if not raw is Dictionary:
			continue
		var definition_id := str((raw as Dictionary).get("definition", ""))
		for city_name: String in buildings:
			if used_cities.has(city_name):
				continue
			var site: Dictionary = buildings[city_name]
			var hexes: Array = site.get("hexes", [])
			if not CampaignFortress._axis_controls(next, hexes):
				continue
			var target := ""
			for hex: String in hexes:
				if not occupied.has(hex):
					target = hex
					break
			if target == "":
				continue
			var unit_id := "fortress:%s" % target
			units[unit_id] = CampaignReinforcement._counter("axis", definition_id,
				definitions.get(definition_id, {}), target)
			occupied[target] = true
			used_cities[city_name] = true
			placed.append({"hex": target, "unitId": unit_id, "city": city_name})
			break
	var alerts_placed := _deploy_alert_units(next, int(effect.get("alerts", 0)), data,
		buildings, units, occupied, used_cities)
	next["opening"]["units"] = units
	mods["deployFortressesAlerts"]["placed"] = placed
	mods["deployFortressesAlerts"]["alertsPlaced"] = alerts_placed
	mods["deployFortressesAlerts"]["alertsRemaining"] = \
		(next.get("opening", {}).get("availableAlerts", []) as Array).size()
	return {"ok": true, "effect": effect, "detail": mods["deployFortressesAlerts"]}


## 警戒营池是上限：只消费 `opening.availableAlerts`，落一枚就从池里移除一枚。
## 地形/城市不合法或没有对应 profile 时停在该枚，不伪造单位；池空不是 pending。
static func _deploy_alert_units(state: Dictionary, requested: int, data: Dictionary,
		buildings: Dictionary, units: Dictionary, occupied: Dictionary, used_cities: Dictionary) -> Array:
	var placed := []
	if requested <= 0:
		return placed
	var opening: Dictionary = state.get("opening", {})
	var available_value: Variant = opening.get("availableAlerts", [])
	if not available_value is Array:
		return placed
	var available: Array = (available_value as Array).duplicate(true)
	var profiles := _alert_profiles(data)
	var limit := mini(requested, available.size())
	var index := 0
	while index < available.size() and placed.size() < limit:
		var raw: Variant = available[index]
		if not raw is Dictionary:
			available.remove_at(index)
			continue
		var entry: Dictionary = raw
		var definition_id := str(entry.get("definition", ""))
		var profile_value: Variant = profiles.get(definition_id)
		if not profile_value is Dictionary:
			index += 1
			continue
		var site_name := ""
		var target := ""
		for city_name: String in buildings:
			if used_cities.has(city_name):
				continue
			var site: Dictionary = buildings[city_name]
			var hexes: Array = site.get("hexes", [])
			if not CampaignFortress._axis_controls(state, hexes):
				continue
			for hex: String in hexes:
				if not occupied.has(hex):
					site_name = city_name
					target = hex
					break
			if target != "":
				break
		if target == "":
			break
		var unit_id := str(entry.get("id", ""))
		if unit_id == "" or units.has(unit_id):
			unit_id = "alert:%s:%d" % [target, placed.size() + 1]
		var unit: Dictionary = (profile_value as Dictionary).duplicate(true)
		unit["id"] = unit_id
		unit["side"] = "axis"
		unit["hex"] = target
		unit["definition"] = definition_id
		units[unit_id] = unit
		occupied[target] = true
		used_cities[site_name] = true
		available.remove_at(index)
		placed.append({"hex": target, "unitId": unit_id, "city": site_name})
	opening["availableAlerts"] = available
	state["opening"] = opening
	return placed


static func _alert_profiles(data: Dictionary) -> Dictionary:
	var profiles := {}
	for raw: Variant in [data.get("opening", {}).get("alertProfiles", {}),
			data.get("deployment", {}).get("alertProfiles", {})]:
		if raw is Dictionary:
			profiles.merge((raw as Dictionary).duplicate(true), true)
	return profiles


static func _city_stop(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	mods["cityStop"] = {"side": str(effect.get("side", "axis")),
		"range": int(effect.get("range", 20)), "turn": _turn(state)}
	return {"ok": true, "effect": effect, "detail": mods["cityStop"]}


static func _rail_trainbusting(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var data: Dictionary = mods.get("railTrainbusting", {})
	data["rumania"] = true
	data["turn"] = _turn(state)
	mods["railTrainbusting"] = data
	return {"ok": true, "effect": effect, "detail": data}


static func _supply_at_front(state: Dictionary, effect: Dictionary) -> Dictionary:
	var front := _pick_front(_fronts(state), "soviet", "offensive")
	if front.is_empty():
		return {"ok": false, "effect": effect, "error": "offensive-front-missing"}
	var hex := _front_hq_hex(state, front)
	_add_supply(state, "soviet", hex, int(effect.get("sp", 0)))
	return {"ok": true, "effect": effect, "detail": {"front": int(front.get("front", 0)), "hex": hex}}


static func _supply_city(state: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var city := str(effect.get("city", ""))
	var hexes := _city_hexes(data, city)
	if hexes.is_empty():
		return {"ok": false, "effect": effect, "error": "city-missing"}
	_add_supply(state, str(effect.get("side", "axis")), str(hexes[0]), int(effect.get("sp", 0)))
	return {"ok": true, "effect": effect, "detail": {"hex": hexes[0]}}


static func _reinforcement_arrival(state: Dictionary, effect: Dictionary) -> Dictionary:
	var mods := _mods(state)
	var rows: Array = mods.get("reinforcementArrivals", [])
	rows.append({"side": str(effect.get("side", "axis")), "ref": str(effect.get("ref", "")),
		"turn": _turn(state)})
	mods["reinforcementArrivals"] = rows
	return {"ok": true, "effect": effect, "detail": rows.back()}
