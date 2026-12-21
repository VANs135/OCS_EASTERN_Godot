extends RefCounted

## 专规 1.6c 特殊补员：独立 1d6 查表；苏方固定免费重建一个步兵/民兵师（−1 军力），
## 第二项 Supply Cache 或任一 Alarm；轴方 Supply Cache 或任一 Aufk/Krd 营（player choice）。
## 返场单位先进入本方待放置手牌，再由玩家按 2.1 点到可直接拖取补给的 HQ 或边缘补给源。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Arrivals := preload("res://works/smolensk/runtime/arrivals.gd")
const MapData := preload("res://works/smolensk/data/map_data.gd")


static func key(game: RefCounted, side: String) -> String:
	return "%d|%s" % [int(game.state.get("turn", 1)), side]


static func stop_date(game: RefCounted) -> String:
	var constants: Dictionary = game.catalog.documents.rulesConstants.get("smolensk", {})
	return str(constants.get("specialReplEndDate", ""))


static func stopped(game: RefCounted, side: String) -> bool:
	var end_date := stop_date(game)
	return end_date != "" and str(game.board.date) >= end_date


static func done(game: RefCounted, side: String) -> bool:
	return game.state.get("specialReplDone", {}).has(key(game, side))


static func pending_choice(game: RefCounted, side: String) -> Dictionary:
	return game.state.get("specialReplChoice", {}).get(key(game, side), {})


static func pending_returns(game: RefCounted, side: String) -> Array:
	return game.state.get("specialReplPending", {}).get(side, [])


static func due(game: RefCounted, side: String) -> bool:
	if str(game.state.phase) != Phase.REINFORCEMENT or game.is_setup_open():
		return false
	if str(game.state.outcome) != "" or not game.state.pending.is_empty():
		return false
	if str(game.actor()) != side:
		return false
	if not pending_choice(game, side).is_empty():
		return false
	return not stopped(game, side) and not done(game, side)


static func _def_id(entry: Dictionary) -> String:
	return str(entry.get("definitionId", entry.get("unitId", "")))


static func _definition(game: RefCounted, entry: Dictionary) -> Dictionary:
	var id := _def_id(entry)
	if id == "":
		return {}
	if game.catalog.groundUnits.has(id):
		return game.catalog.groundUnits[id]
	return game.catalog.aircraft.get(id, {})


static func _is_aircraft(game: RefCounted, entry: Dictionary) -> bool:
	return game.catalog.aircraft.has(_def_id(entry))


static func _entry_id(entry: Dictionary, index: int) -> String:
	var id := str(entry.get("id", ""))
	return id if id != "" else "dead-%d" % index


static func _dead(game: RefCounted, side: String) -> Array:
	var out: Array = []
	var pile: Array = game.state.get("deadPile", [])
	for index in pile.size():
		var entry: Variant = pile[index]
		if not entry is Dictionary:
			continue
		if str(entry.get("side", "")) != side:
			continue
		if _def_id(entry) == "":
			continue
		out.append({"index": index, "unit": entry})
	return out


static func division_candidates(game: RefCounted) -> Array:
	var factors: Array = game.catalog.documents.chartsSupplyRepl.get("freeSpecialReplFactors", [])
	var out: Array = []
	for row: Dictionary in _dead(game, "soviet"):
		var unit: Dictionary = row.unit
		var definition: Dictionary = _definition(game, unit)
		if definition.is_empty():
			continue
		var branch := str(definition.get("branch", ""))
		var echelon := str(definition.get("echelon", definition.get("echelonStatus", "")))
		if branch not in ["infantry", "militia"] or not echelon in ["div", "division"]:
			continue
		var combat: Dictionary = definition.get("factors", {}).get("combat", {})
		for item: Dictionary in factors:
			if int(combat.get("attack", -1)) == int(item.attack) \
					and int(combat.get("ar", -1)) == int(item.ar) \
					and int(combat.get("ma", -1)) == int(item.ma):
				out.append(row)
				break
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.unit.get("id", a.index)) < str(b.unit.get("id", b.index)))
	return out


static func recon_candidates(game: RefCounted) -> Array:
	var out: Array = []
	for row: Dictionary in _dead(game, "axis"):
		var definition: Dictionary = _definition(game, row.unit)
		var abilities: Array = definition.get("specialAbilities", [])
		if definition.get("rebuildable", true) == false:
			continue
		if "special_repl_to_rebuild" in abilities:
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.unit.get("id", a.index)) < str(b.unit.get("id", b.index)))
	return out


static func _in_play_count(game: RefCounted, side: String, definition_id: String) -> int:
	var count := 0
	for unit: Dictionary in game.state.units.values():
		if str(unit.get("side", "")) == side and str(unit.get("definitionId", "")) == definition_id:
			count += 1
	for entry: Variant in game.state.deadPile:
		if entry is Dictionary and str(entry.get("side", "")) == side \
				and _def_id(entry) == definition_id:
			count += 1
	for unit: Dictionary in pending_returns(game, side):
		if str(unit.get("definitionId", "")) == definition_id:
			count += 1
	return count


static func alarm_candidates(game: RefCounted) -> Array:
	var out: Array = []
	for row: Dictionary in _dead(game, "soviet"):
		var definition: Dictionary = _definition(game, row.unit)
		if not definition.has("alarmLimit"):
			continue
		if definition.get("rebuildable", true) == false:
			continue
		var limit := int(definition.alarmLimit)
		var used := _in_play_count(game, "soviet", str(definition.get("id", "")))
		if used < limit:
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.unit.get("id", a.index)) < str(b.unit.get("id", b.index)))
	return out


static func _table_row(game: RefCounted, side: String, die: int) -> Dictionary:
	var rows: Array = game.catalog.documents.chartsSupplyRepl.get("specialRepl", {}).get(side, [])
	for row: Dictionary in rows:
		if die >= int(row.dieFrom) and die <= int(row.dieTo):
			return row
	return {}


static func _printed_steps(game: RefCounted, unit: Dictionary) -> int:
	var definition: Dictionary = _definition(game, unit)
	if definition.is_empty():
		return 1
	var raw: Variant = definition.get("steps", 1)
	var total := int(raw.get("total", 1)) if raw is Dictionary else int(raw)
	return maxi(1, total)


static func _candidate_view(game: RefCounted, rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var unit: Dictionary = row.unit
		var definition: Dictionary = _definition(game, unit)
		out.append({
			"id": _entry_id(unit, int(row.index)),
			"definitionId": _def_id(unit),
			"name": str(unit.get("name", definition.get("vassalName", "单位"))),
			"steps": int(unit.get("steps", _printed_steps(game, unit))),
			"printedSteps": _printed_steps(game, unit),
		})
	return out


static func roll(game: RefCounted, fixed_die := 0) -> Dictionary:
	if not due(game, str(game.actor())):
		if str(game.state.phase) != Phase.REINFORCEMENT:
			return Result.failure("1.6c", "只能在增援阶段掷特殊补员表（1.6c）")
		if stopped(game, str(game.actor())):
			var end_date := stop_date(game)
			return Result.failure("1.6c", ("%s 起停止特殊补员（1.6c）" % end_date) if end_date != "" else "已过特殊补员截止日期（1.6c）")
		if done(game, str(game.actor())):
			return Result.failure("1.6c", "本回合该方已掷过特殊补员表（1.6c）")
		return Result.failure("1.6c", "当前不能掷特殊补员表（1.6c）")
	var side: String = str(game.actor())
	var die := fixed_die
	if die < 1 or die > 6:
		var dice: Array = game._roll_dice(1)
		if dice.size() != 1:
			return Result.failure("1.6c", "掷骰失败")
		die = int(dice[0])
	var row := _table_row(game, side, die)
	if row.is_empty():
		return Result.failure("1.6c", "特殊补员表没有 %d 点行（1.6c）" % die)
	var division_row := {}
	if side == "soviet":
		var divisions := division_candidates(game)
		if not divisions.is_empty():
			var draw := Rng.pick_index(game.state.rng, divisions.size())
			if not draw.ok:
				return Result.failure("1.6c", "随机抽师失败")
			game.state.rng = draw.value.rng
			division_row = divisions[int(draw.value.value)]
	var kind := str(row.resultKind)
	var second_kind := ""
	var second_pool: Array = []
	if kind in ["supply_cache", "division_caches"]:
		second_kind = "supplyCache"
	elif side == "axis":
		second_kind = "recon"
		second_pool = recon_candidates(game)
	else:
		second_kind = "alarm"
		second_pool = alarm_candidates(game)
	var plan := {
		"side": side, "die": die, "label": str(row.label), "resultKind": kind,
		"division": division_row, "secondKind": second_kind, "secondPool": second_pool,
		"second": {}, "needsChoice": false,
	}
	if second_kind in ["recon", "alarm"]:
		if second_pool.is_empty():
			plan.second = {"kind": "void", "reason": "noDeadPileUnit",
				"detail": "第二项作废：死亡堆中没有可返场的 %s 单位" %
					("Aufk/Krd 营" if second_kind == "recon" else "Alarm")}
		elif second_pool.size() == 1:
			plan.second = {"kind": second_kind, "row": second_pool[0]}
		else:
			plan.needsChoice = true
			game.state.specialReplChoice[key(game, side)] = {
				"die": die, "label": str(row.label), "resultKind": kind,
				"divisionIndex": int(division_row.index) if not division_row.is_empty() else -1,
				"secondKind": second_kind,
				"candidateIds": second_pool.map(func(item: Dictionary) -> String:
					return _entry_id(item.unit, int(item.index))),
			}
			return Result.success({"completed": false, "choiceRequired": true, "die": die,
				"label": str(row.label), "secondKind": second_kind,
				"candidates": _candidate_view(game, second_pool),
				"division": _candidate_view(game, [] if division_row.is_empty() else [division_row])})
	if second_kind == "supplyCache":
		plan.second = {"kind": "supplyCache", "detail": "Supply Cache +1（1.7）"}
	return _finish(game, plan)


static func confirm(game: RefCounted, unit_id: String) -> Dictionary:
	var side: String = str(game.actor())
	var choice: Dictionary = pending_choice(game, side)
	if choice.is_empty():
		return Result.failure("1.6c", "没有待选的 1.6c 第二项")
	var row := 0
	var ids: Array = choice.get("candidateIds", [])
	var candidates: Array = recon_candidates(game) if str(choice.secondKind) == "recon" else alarm_candidates(game)
	var picked := {}
	for item: Dictionary in candidates:
		if _entry_id(item.unit, int(item.index)) == unit_id:
			picked = item
			break
	if picked.is_empty():
		return Result.failure("1.6c", "所选单位不在 1.6c 第二项候选清单内")
	var division_row := {}
	if int(choice.get("divisionIndex", -1)) >= 0:
		var pile: Array = game.state.deadPile
		var idx := int(choice.divisionIndex)
		if idx >= 0 and idx < pile.size() and pile[idx] is Dictionary:
			division_row = {"index": idx, "unit": pile[idx]}
	var plan := {
		"side": side, "die": int(choice.die), "label": str(choice.label),
		"resultKind": str(choice.resultKind), "division": division_row,
		"secondKind": str(choice.secondKind), "secondPool": candidates,
		"second": {"kind": str(choice.secondKind), "row": picked}, "needsChoice": false,
	}
	return _finish(game, plan)


static func _append_return(game: RefCounted, pending: Array, unit: Dictionary, definition: Dictionary, steps: int) -> void:
	var restored: Dictionary = unit.duplicate(true)
	var definition_id := _def_id(unit)
	restored["definitionId"] = definition_id
	if str(restored.get("id", "")) == "":
		restored["id"] = "sr-%d-%d" % [pending.size() + 1, int(game.state.turn)]
	restored["kind"] = "aircraft" if _is_aircraft(game, unit) else "ground"
	restored["hex"] = ""
	if str(restored.get("name", "")) == "":
		restored["name"] = str(definition.get("vassalName", definition.get("name", definition_id)))
	var printed := int(definition.get("steps", {}).get("total", steps)) if definition.get("steps", 1) is Dictionary \
		else int(definition.get("steps", 1))
	restored["steps"] = maxi(1, mini(steps, printed))
	restored["printedSteps"] = printed
	restored["stepsLost"] = maxi(0, printed - int(restored.steps))
	restored["mode"] = "combat"
	restored["moveMode"] = false
	restored["reserve"] = false
	restored["disorganized"] = false
	pending.append(restored)


static func _finish(game: RefCounted, plan: Dictionary) -> Dictionary:
	var side: String = str(plan.side)
	var division_row: Dictionary = plan.get("division", {})
	var second: Dictionary = plan.get("second", {})
	var returns: Array = []
	var original: Array = game.state.deadPile
	var remove_indices: Array = []
	var detail_parts: Array = []
	if not division_row.is_empty():
		var unit: Dictionary = division_row.unit
		var definition: Dictionary = _definition(game, unit)
		var printed := _printed_steps(game, unit)
		var after := maxi(1, printed - 1)
		_append_return(game, returns, unit, definition, after)
		remove_indices.append(int(division_row.index))
		detail_parts.append("%s 免费重建返场（−1 军力 ⇒ %d）" % [str(unit.get("name", unit.get("definitionId", ""))), after])
	else:
		if side == "soviet":
			detail_parts.append("死亡堆内无合格师 ⇒ 固定项无重建")
	if str(second.get("kind", "")) == "supplyCache":
		game.state.supplyCaches[side] = int(game.state.supplyCaches.get(side, 0)) + 1
		detail_parts.append("Supply Cache +1")
	elif str(second.get("kind", "")) in ["recon", "alarm"]:
		var item: Dictionary = second.get("row", {})
		var unit: Dictionary = item.get("unit", {})
		var definition: Dictionary = _definition(game, unit)
		_append_return(game, returns, unit, definition, _printed_steps(game, unit))
		remove_indices.append(int(item.get("index", -1)))
		detail_parts.append("%s 返场（1.6c 第二项）" % str(unit.get("name", unit.get("definitionId", ""))))
	else:
		detail_parts.append(str(second.get("detail", "第二项作废")))
	if not returns.is_empty() and hand_candidates(game, side).is_empty():
		return Result.failure("2.1", "没有可返场的合法格（2.1：可直接拖取补给的 HQ，否则图边补给源格）")
	remove_indices.sort()
	remove_indices.reverse()
	for index: int in remove_indices:
		if index >= 0 and index < original.size():
			original.remove_at(index)
	if not returns.is_empty():
		var pending: Dictionary = game.state.get("specialReplPending", {})
		if not pending.has(side):
			pending[side] = []
		pending[side].append_array(returns)
		game.state.specialReplPending = pending
	var k := key(game, side)
	var done_map: Dictionary = game.state.get("specialReplDone", {})
	done_map[k] = true
	game.state.specialReplDone = done_map
	var choice: Dictionary = game.state.get("specialReplChoice", {})
	choice.erase(k)
	game.state.specialReplChoice = choice
	var detail := "1.6c 特殊补员（%s，1 骰 %d ⇒ %s）：%s" % [
		"轴心" if side == "axis" else "苏军", int(plan.die), str(plan.label), "；".join(detail_parts)]
	var result := {"completed": true, "choiceRequired": false, "die": int(plan.die),
		"label": str(plan.label), "detail": detail,
		"returns": returns.map(func(unit: Dictionary) -> String: return str(unit.get("id", ""))),
		"pendingCount": pending_returns(game, side).size()}
	var results: Dictionary = game.state.get("specialReplResult", {})
	results[k] = result.duplicate(true)
	game.state.specialReplResult = results
	game._log(detail)
	return Result.success(result)


static func hand_candidates(game: RefCounted, side: String) -> Array:
	var hqs: Array = Arrivals.direct_draw_hq_hexes(game, side)
	if not hqs.is_empty():
		return hqs
	return Arrivals.edge_source_candidates(game, side, str(game.board.date))


static func place_return(game: RefCounted, side: String, unit_id: String, hex: String) -> Dictionary:
	var pending: Dictionary = game.state.get("specialReplPending", {})
	var list: Array = pending.get(side, [])
	var at := -1
	for index in list.size():
		if str(list[index].get("id", "")) == unit_id:
			at = index
			break
	if at < 0:
		return Result.failure("1.6c", "没有待返场的该单位")
	var allowed := hand_candidates(game, side)
	if not allowed.has(hex):
		return Result.failure("2.1", "返场落点须为可直接拖取补给的 HQ 或图边补给源格（2.1）")
	var unit: Dictionary = list[at]
	list.remove_at(at)
	pending[side] = list
	game.state.specialReplPending = pending
	unit["hex"] = hex
	unit["side"] = side
	game.state.units[str(unit.id)] = unit
	game._log("1.6c 返场：%s 落到 %s" % [str(unit.get("name", unit.id)), hex])
	return Result.success({"unitId": str(unit.id), "hex": hex, "remaining": list.size()})