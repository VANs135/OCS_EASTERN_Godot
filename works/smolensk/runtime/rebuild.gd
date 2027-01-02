extends RefCounted

## 通规 13.5 / 专规 1.6 Notes 重建：死亡堆或图上受损单位重建。
## 13.5a：地面须与补员同格、位于战斗面（DG 朝战斗面）友方 HQ 2 格内、格不在敌方 ZOC；
## 13.5b：一回合任意数量、不耗 MP、模式任选；图上受损单位须与补员同堆叠。
## 13.5c：rebuildable=false 永久不可重建；13.5d 成对行按 pairSize 折算。
## 13.5e：卡车仅在敌方行动摧毁/夺取时以 1 Eq 重建；13.5f/1.6：飞机仅 Ftr/Tac 补 1 步并在友方基地激活抵达。

const Result := preload("res://scripts/core/result.gd")
const AirBasing := preload("res://works/smolensk/runtime/air_basing.gd")
const Opening := preload("res://works/smolensk/runtime/opening.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")

const EXCLUDED_BRANCHES := ["replacement", "breakdown", "supply", "airbase", "hedgehog"]


static func _def_id(unit: Dictionary) -> String:
	return str(unit.get("definitionId", unit.get("unitId", "")))


static func _def(game: RefCounted, unit: Dictionary) -> Dictionary:
	return game.catalog.groundUnits.get(_def_id(unit), {})


static func _word(name: String, token: String) -> bool:
	for part: String in name.to_lower().replace("-", " ").replace("/", " ").split(" ", false):
		if part == token:
			return true
	return false


static func _row(game: RefCounted, side: String, unit_type: String) -> Dictionary:
	var rows: Array = game.catalog.documents.chartsSupplyRepl.get("rebuild", {}).get(side, [])
	for row: Dictionary in rows:
		if str(row.get("unitType", "")) == unit_type:
			return row
	return {}


static func rows(game: RefCounted, side: String) -> Array:
	return game.catalog.documents.chartsSupplyRepl.get("rebuild", {}).get(side, [])


## 移植 Web rebuild.ts#suggestRebuildRow：只给表内确实存在的唯一行，推不出返回空串交裁判手选。
static func suggest_row(game: RefCounted, side: String, definition: Dictionary, is_aircraft := false) -> String:
	var exists := func(unit_type: String) -> String:
		return unit_type if not _row(game, side, unit_type).is_empty() else ""
	if is_aircraft:
		return exists.call("Aircraft")
	var specialized: Array = definition.get("specialized", [])
	if "breakdown" in specialized:
		return exists.call("Breakdown Rgt")
	if _is_truck(definition):
		return exists.call("Transport Points")
	if "artillery" in specialized and str(definition.get("branch", "")) != "artillery":
		return ""
	var branch := str(definition.get("branch", ""))
	var echelon := str(definition.get("echelon", definition.get("echelonStatus", "")))
	var name := str(definition.get("vassalName", definition.get("name", ""))).to_lower()
	match branch:
		"hq":
			return exists.call("HQ (any size or type)")
		"armor_pz":
			if _word(name, "aufk") or name.contains("arm rec"):
				return exists.call("Aufk (Arm Recon) Bn")
			if _word(name, "mc") or _word(name, "krd"):
				return exists.call("Krd (Motorcycle) Bn" if side == "axis" else "Motorcycle (MC) Rgt")
			if name.contains("mot inf"):
				return exists.call("PG (Arm Inf) Rgt") if echelon == "rgt" else ""
			if echelon != "bn":
				return ""
			return exists.call("Flm Panzer Bn" if _word(name, "flm") else "Panzer Bn")
		"motorized":
			if _word(name, "mc") or _word(name, "krd"):
				return exists.call("Krd (Motorcycle) Bn" if side == "axis" else "Motorcycle (MC) Rgt")
			if name.contains("mot inf") or echelon == "rgt":
				return exists.call("Infantry Bde or Rgt" if side == "axis" else "Infantry Rgt")
			return ""
		"motorcycle":
			if side == "soviet":
				return exists.call("Motorcycle (MC) Rgt")
			return exists.call("Krd (Motorcycle) Bn") if echelon == "bn" else ""
		"armor_tk":
			if echelon == "div":
				return exists.call("Tank Div step")
			if name.contains("alarm"):
				return exists.call("Tank Alarm Bn")
			if echelon in ["bn", "rgt", "bde"]:
				return exists.call("Tank Bn, Rgt, or Bde")
			return ""
		"anti_tank":
			if side == "soviet":
				return exists.call("AT Alarm Rgt") if echelon == "rgt" else ""
			if echelon != "bn":
				return ""
			return exists.call("PJ Bn" if _word(name, "pj") else "Anti-Tank Bn (German)")
		"arm_rec":
			if echelon != "bn":
				return ""
			if side == "soviet":
				return exists.call("Arm Recon Bn (Soviet)")
			if _word(name, "aufk") or name.contains("arm rec"):
				return exists.call("Aufk (Arm Recon) Bn")
			return exists.call("Arm Car Bn")
		"artillery":
			if echelon in ["rgt", "bde"]:
				return exists.call("Werfer Rgt" if name.contains("werfer") else "Artillery Rgt or Bde")
			return exists.call("Werfer Bn") if name.contains("werfer") else ""
		"cavalry":
			if side == "soviet" and echelon == "div":
				return exists.call("Cavalry Div (Soviet)")
			if echelon != "bn":
				return ""
			return exists.call("Bicycle Cavalry Bn" if name.contains("bike") or name.contains("bicycle") else "Cavalry Bn")
		"machine_gun":
			return exists.call("MG Bn") if echelon == "bn" else ""
		"motorcycle":
			return exists.call("Motorcycle (MC) Rgt" if side == "soviet" else "Krd (Motorcycle) Bn")
		"engineer":
			if "rail_repair" in specialized:
				return exists.call("RR Rgt" if side == "soviet" else "RR Bn")
			return exists.call("Pio Bn") if side == "axis" and echelon == "bn" else ""
		"security":
			if echelon == "div":
				return exists.call("Sec Div step")
			return exists.call("Sec Rgt") if echelon == "rgt" else ""
		"infantry":
			if side == "soviet" and echelon == "div":
				return exists.call("Infantry Div (Red)" if definition.get("rebuildable", true) == false else "Infantry Div step")
			if side == "axis" and echelon == "div":
				return exists.call("Infantry Div step")
			if side == "soviet" and echelon == "rgt":
				return exists.call("Infantry Rgt")
			if side == "soviet" and echelon == "bde" and name.contains("para"):
				return exists.call("Para Inf Bde (Soviet)")
			return ""
		"mountain":
			return exists.call("Mtn Inf Div step") if echelon == "div" else ""
		"militia":
			if echelon == "div":
				return exists.call("Militia Div step")
			return exists.call("Militia Alarm Rgt") if name.contains("alarm") else ""
		"fortified_region":
			return exists.call("UR Bde") if echelon == "bde" else ""
		"nkvd_border":
			return exists.call("NKVD Border Rgt")
	return ""


static func _is_truck(definition: Dictionary) -> bool:
	if definition.get("isCombat", false):
		return false
	var branch := str(definition.get("branch", ""))
	if branch in EXCLUDED_BRANCHES:
		return false
	return int(definition.get("noncombatDetails", {}).get("transport", 0)) > 0


static func _printed_steps(game: RefCounted, unit: Dictionary) -> int:
	if unit.has("printedSteps"):
		return maxi(1, int(unit.printedSteps))
	var definition_id := _def_id(unit)
	var definition: Dictionary = game.catalog.groundUnits.get(definition_id, game.catalog.aircraft.get(definition_id, {}))
	if definition.is_empty():
		return 1
	var raw: Variant = definition.get("steps", 1)
	return maxi(1, int(raw.get("total", 1)) if raw is Dictionary else int(raw))


static func _is_aircraft(game: RefCounted, unit: Dictionary) -> bool:
	return str(unit.get("kind", "")) == "aircraft" or game.catalog.aircraft.has(_def_id(unit))


static func _aircraft_class(game: RefCounted, unit: Dictionary) -> String:
	var definition: Dictionary = game.catalog.aircraft.get(_def_id(unit), {})
	return str(definition.get("aircraftType", "")).to_upper()


static func _air_resource(game: RefCounted, unit: Dictionary) -> String:
	var code := _aircraft_class(game, unit)
	if code == "F":
		return "ftr"
	if code in ["T", "S", "TPT"]:
		return "tac"
	return ""


static func _candidates(game: RefCounted, side: String) -> Array:
	var out: Array = []
	var pile: Array = game.state.get("deadPile", [])
	for index in pile.size():
		var entry: Variant = pile[index]
		if not entry is Dictionary or str(entry.get("side", "")) != side:
			continue
		var unit: Dictionary = entry
		var aircraft := _is_aircraft(game, unit)
		var definition := _def(game, unit)
		if aircraft:
			definition = game.catalog.aircraft.get(_def_id(unit), {})
		if not aircraft and definition.is_empty():
			continue
		if not aircraft and str(definition.get("branch", "")) in EXCLUDED_BRANCHES:
			continue
		var specialized: Array = definition.get("specialized", [])
		if "breakdown" in specialized:
			continue
		if definition.get("rebuildable", true) == false:
			continue
		out.append(_view(game, side, unit, definition, "dead:%d" % index, true, "", index))
	for id: String in game.state.units:
		var unit: Dictionary = game.state.units[id]
		if str(unit.get("side", "")) != side or _is_aircraft(game, unit) or str(unit.get("hex", "")) == "":
			continue
		var definition := _def(game, unit)
		if definition.is_empty() or str(definition.get("branch", "")) in EXCLUDED_BRANCHES:
			continue
		var specialized: Array = definition.get("specialized", [])
		if "breakdown" in specialized or definition.get("rebuildable", true) == false:
			continue
		var printed := _printed_steps(game, unit)
		if int(unit.get("steps", printed)) >= printed:
			continue
		out.append(_view(game, side, unit, definition, "map:%s" % id, false, str(unit.hex), -1))
	return out




static func _view(game: RefCounted, side: String, unit: Dictionary, definition: Dictionary,
		key: String, in_dead: bool, hex: String, index: int) -> Dictionary:
	var aircraft := _is_aircraft(game, unit)
	var suggested := suggest_row(game, side, definition, aircraft)
	return {
		"key": key, "definitionId": _def_id(unit),
		"name": str(unit.get("name", definition.get("vassalName", definition.get("name", "单位")))),
		"steps": int(unit.get("steps", _printed_steps(game, unit))),
		"printedSteps": _printed_steps(game, unit),
		"inDeadPile": in_dead, "hex": hex, "aircraft": aircraft,
		"suggestedType": suggested,
		"isTruck": (not aircraft) and _is_truck(definition),
		"destroyedByEnemy": unit.get("destroyedByEnemy", false) == true,
	}


static func candidates(game: RefCounted, side: String) -> Array:
	return _candidates(game, side)


static func _find_candidate(game: RefCounted, side: String, key: String) -> Dictionary:
	for candidate: Dictionary in _candidates(game, side):
		if str(candidate.key) == key:
			return candidate
	return {}


static func _unit_for_candidate(game: RefCounted, side: String, key: String) -> Dictionary:
	if key.begins_with("dead:"):
		var index := int(key.trim_prefix("dead:"))
		var pile: Array = game.state.deadPile
		if index >= 0 and index < pile.size() and pile[index] is Dictionary:
			return pile[index]
		return {}
	if key.begins_with("map:"):
		return game.state.units.get(key.trim_prefix("map:"), {})
	return {}




static func _hq_hexes(game: RefCounted, side: String) -> Array:
	var out: Array = []
	for unit: Dictionary in game.state.units.values():
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		var definition := _def(game, unit)
		var is_hq: bool = definition.has("throwRange") or "hq" in definition.get("specialized", [])
		if not is_hq:
			continue
		# 13.5a：战斗面；DG 时仍按朝向（state.mode 始终是朝向面）。
		if str(unit.get("mode", "combat")) != "combat":
			continue
		out.append(str(unit.hex))
	return out


static func _enemy_zoc(game: RefCounted, side: String) -> Array:
	return Zoc.enemy_zoc(game.state.units, side, game.board.neighbors)


static func hexes(game: RefCounted, side: String, key: String) -> Array:
	var candidate := _find_candidate(game, side, key)
	if candidate.is_empty():
		return []
	if candidate.aircraft:
		var out: Array = []
		for base: Dictionary in game.state.airBases:
			if AirBasing.check(game, side, str(base.get("hex", "")), 1).ok:
				out.append(str(base.get("hex", "")))
		return out.filter(func(hex: String) -> bool: return hex != "")
	if not bool(candidate.inDeadPile):
		# 13.5a：图上受损单位须与补员同堆叠，只能在原格重建。
		var own := str(candidate.hex)
		if own != "" and not _enemy_zoc(game, side).has(own) and _within_hq(game, side, own):
			return [own]
		return []
	var zoc := _enemy_zoc(game, side)
	var legal: Array = []
	for hq_hex: String in _hq_hexes(game, side):
		for hex: Variant in game.board.area:
			var h := str(hex)
			if legal.has(h):
				continue
			if zoc.has(h):
				continue
			if int(game.board.distance(h, hq_hex)) <= int(game.catalog.documents.rulesConstants.get("repl", {}).get("rebuildHqRangeHexes", 2)):
				legal.append(h)
	legal.sort()
	return legal


static func _within_hq(game: RefCounted, side: String, hex: String) -> bool:
	var limit := int(game.catalog.documents.rulesConstants.get("repl", {}).get("rebuildHqRangeHexes", 2))
	for hq_hex: String in _hq_hexes(game, side):
		if int(game.board.distance(hex, hq_hex)) <= limit:
			return true
	return false


static func _cost_for_row(game: RefCounted, side: String, unit_type: String, counters: int) -> Dictionary:
	var row := _row(game, side, unit_type)
	if row.is_empty():
		return {}
	var rebuild: Dictionary = row.get("rebuild", {})
	if str(rebuild.get("kind", "")) != "normal":
		return {}
	var cost := {}
	for item: Dictionary in rebuild.get("cost", []):
		var resource := str(item.resource)
		cost[resource] = int(cost.get(resource, 0)) + int(item.amount) * counters
	return cost


static func _can_afford(holdings: Dictionary, cost: Dictionary) -> bool:
	for resource: String in cost:
		if int(holdings.get(resource, 0)) < int(cost[resource]):
			return false
	return true


static func _cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for resource: String in ["pax", "eq", "ftr", "tac"]:
		if int(cost.get(resource, 0)) > 0:
			parts.append("%d %s" % [int(cost[resource]), resource.capitalize()])
	return " + ".join(parts)


static func _restored(candidate: Dictionary, steps_to_restore: int, is_aircraft: bool) -> int:
	var printed := int(candidate.printedSteps)
	if candidate.inDeadPile:
		return mini(printed, 1) if is_aircraft else printed
	var current := int(candidate.steps)
	var want := steps_to_restore
	if want <= 0:
		want = printed - current
	return mini(printed, current + want)


static func plan(game: RefCounted, side: String, key: String, repl_hex: String,
		steps_to_restore := 0, rebuild_type := "", mode := "combat", quote_only := false) -> Dictionary:
	var candidate := _find_candidate(game, side, key)
	if candidate.is_empty():
		return Result.failure("13.5", "重建候选不存在")
	var unit := _unit_for_candidate(game, side, key)
	if unit.is_empty():
		return Result.failure("13.5", "重建候选已不在死亡堆/图上")
	var aircraft: bool = candidate.aircraft
	var steps_after := _restored(candidate, steps_to_restore, aircraft)
	var steps_rebuilt := steps_after - (0 if bool(candidate.inDeadPile) else int(candidate.steps))
	if steps_rebuilt <= 0:
		return Result.failure("13.5b", "该单位没有可补回的军力")
	var holdings: Dictionary = game.state.get("replHoldings", {}).get(side, {})
	var cost := {}
	if aircraft:
		var resource := _air_resource(game, unit)
		if resource == "":
			return Result.failure("专规 1.6", "该机型不能以 Ftr/Tac 补员重建（专规 1.6）")
		cost = {resource: steps_rebuilt}
	elif bool(candidate.isTruck):
		if not bool(candidate.destroyedByEnemy):
			return Result.failure("13.5e", "卡车仅在敌方行动摧毁/夺取时才能以 1 Eq 重建（13.5e）")
		cost = {"eq": int(game.catalog.documents.rulesConstants.get("repl", {}).get("truckRebuildEquipment", 1)) * steps_rebuilt}
	else:
		var unit_type: String = rebuild_type if rebuild_type != "" else str(candidate.suggestedType)
		if unit_type == "":
			return Result.failure("13.5", "无法确定重建表行，请选择重建类型（13.5）")
		var row := _row(game, side, unit_type)
		if row.is_empty():
			return Result.failure("13.5", "本方重建表没有该行：%s" % unit_type)
		var kind := str(row.get("rebuild", {}).get("kind", ""))
		if kind in ["none", "pool", "special", "replOnly", "regulation"]:
			if kind == "none":
				return Result.failure("13.5c", "该单位永久不可重建（13.5c）")
			if kind == "pool":
				return Result.failure("13.5b", "拆分单位返回资源池，不重建（13.5b）")
			if kind == "special":
				return Result.failure("1.6c", "该单位只能经特殊补员返场（1.6c）")
			return Result.failure("13.5e", "该单位按 13.5e 处理")
		var is_step_row: bool = unit_type.to_lower().contains("step")
		var paid_units := steps_rebuilt if is_step_row else 1
		cost = _cost_for_row(game, side, unit_type, paid_units)
		if cost.is_empty():
			return Result.failure("13.5", "重建表该行没有可支付的常规费用")
	if not _can_afford(holdings, cost):
		return Result.failure("13.5", "补员不足：需 %s" % _cost_text(cost))
	if quote_only:
		if mode not in ["combat", "move"]:
			return Result.failure("13.5b", "重建后的模式只能选战斗面或移动面（13.5b）")
		return Result.success({"side": side, "key": key, "candidate": candidate, "unitType": rebuild_type,
			"cost": cost, "costText": _cost_text(cost), "hex": repl_hex, "stepsAfter": steps_after,
			"aircraft": aircraft, "mode": mode, "stepsRebuilt": steps_rebuilt,
			"rule": "13.5f" if aircraft else "13.5", "quote": true})
	if aircraft:
		if repl_hex != AirBasing.BOX:
			var landing := AirBasing.check(game, side, repl_hex, 1)
			if not landing.ok:
				return landing
	else:
		if repl_hex == "":
			return Result.failure("13.5a", "请选择重建落点（13.5a）")
		if not hexes(game, side, key).has(repl_hex):
			if bool(candidate.inDeadPile) and _enemy_zoc(game, side).has(repl_hex):
				return Result.failure("4.5a", "重建格不能在敌方 ZOC 内（13.5a / 4.5a）")
			if bool(candidate.inDeadPile) and not _within_hq(game, side, repl_hex):
				return Result.failure("13.5a", "重建格须在战斗面友方 HQ 2 格内（13.5a）")
			if not bool(candidate.inDeadPile) and repl_hex != str(candidate.hex):
				return Result.failure("13.5a", "图上受损单位须与补员同堆叠重建（13.5a）")
			return Result.failure("13.5", "该格不满足重建落点条件（13.5a）")
	if mode not in ["combat", "move"]:
		return Result.failure("13.5b", "重建后的模式只能选战斗面或移动面（13.5b）")
	return Result.success({"side": side, "key": key, "candidate": candidate, "unitType": rebuild_type,
		"cost": cost, "hex": repl_hex, "stepsAfter": steps_after, "aircraft": aircraft,
		"mode": mode, "stepsRebuilt": steps_rebuilt, "rule": "13.5f" if aircraft else "13.5"})


static func commit(game: RefCounted, side: String, key: String, repl_hex: String,
		steps_to_restore := 0, rebuild_type := "", mode := "combat") -> Dictionary:
	if game.state.phase == Phase.REINFORCEMENT and str(game.actor()) != side:
		return Result.failure("13.5", "只能由当前行动方重建")
	var planned := plan(game, side, key, repl_hex, steps_to_restore, rebuild_type, mode)
	if not planned.ok:
		return planned
	var info: Dictionary = planned.value
	var candidate: Dictionary = info.candidate
	var unit: Dictionary = _unit_for_candidate(game, side, key).duplicate(true)
	var holdings: Dictionary = game.state.replHoldings[side]
	for resource: String in info.cost:
		holdings[resource] = int(holdings.get(resource, 0)) - int(info.cost[resource])
	var steps_after := int(info.stepsAfter)
	var printed := int(candidate.printedSteps)
	var id := str(key).trim_prefix("map:")
	if str(key).begins_with("dead:"):
		var index := int(str(key).trim_prefix("dead:"))
		if index >= 0 and index < game.state.deadPile.size():
			game.state.deadPile.remove_at(index)
		unit["definitionId"] = _def_id(unit)
		if str(unit.get("name", "")) == "":
			var definition: Dictionary = game.catalog.aircraft.get(str(unit.definitionId), {}) if bool(info.aircraft) \
				else game.catalog.groundUnits.get(str(unit.definitionId), {})
			unit["name"] = str(definition.get("vassalName", definition.get("name", unit.definitionId)))
		id = str(unit.get("id", ""))
		if id == "" or game.state.units.has(id):
			var counter := 1300
			while game.state.units.has("rb-%d" % counter):
				counter += 1
			id = "rb-%d" % counter
			unit["id"] = id
		unit["side"] = side
		unit["hex"] = "" if repl_hex == AirBasing.BOX else repl_hex
		unit["steps"] = steps_after
		unit["printedSteps"] = printed
		unit["stepsLost"] = maxi(0, printed - steps_after)
		unit["mode"] = "combat" if bool(info.aircraft) else str(mode)
		unit["moveMode"] = unit["mode"] == "move"
		if bool(info.aircraft):
			unit["kind"] = "aircraft"
			unit["active"] = true
			unit["box"] = "air" if repl_hex == AirBasing.BOX else ""
		else:
			# 初设死亡堆只有简表。用与初设相同的算子数据补全战斗属性，保留剧本编队名。
			var base := Opening.ground_unit(game.catalog.groundUnits[unit.definitionId], repl_hex,
				{"side": side, "setupMode": mode}, id)
			unit.merge(base)
			unit["kind"] = base.kind
			unit["reserve"] = false
			unit["disorganized"] = false
		game.state.units[id] = unit
	else:
		var target: Dictionary = game.state.units[id]
		target["steps"] = steps_after
		target["stepsLost"] = maxi(0, printed - steps_after)
		target["mode"] = str(mode)
		target["moveMode"] = str(mode) == "move"
	var detail := "13.5 重建：%s 于 %s（耗 %s；补回 %d 步）" % [
		str(candidate.name), "图外机场" if repl_hex == AirBasing.BOX else repl_hex, _cost_text(info.cost), int(info.stepsRebuilt)]
	game._log(detail)
	return Result.success({"detail": detail, "cost": info.cost, "hex": repl_hex,
		"key": key, "unitId": id, "stepsAfter": steps_after})
