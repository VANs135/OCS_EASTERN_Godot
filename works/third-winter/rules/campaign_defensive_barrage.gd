extends RefCounted

## TTW §3.3d-B 免费守势炮击：Regrouping 方面军边界内、可 trace 的守方在战斗序列
## 第 2 步后，对每个攻击堆免费打一次 12-16 栏炮击；不花补给，按通规炮击表结算
## （列位修正为 0，等价于 Open/密度 3 的基准列）。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const Losses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")

const COLUMN_STRENGTH := 14
const BASE_FACTS := {"density": 3, "terrain": "Open", "hedgehog": 0, "spotter": false}


static func resolve(state: Dictionary, data: Dictionary, plan: Array, attacker_side: String) -> Dictionary:
	if plan.is_empty():
		return Result.success({"state": state, "results": []})
	var table: Dictionary = Barrage.table_for(data)
	if table.is_empty():
		return Result.failure("barrage_table", "缺少 OCS v4.3 炮击表")
	var index := BarrageResolution.match_row_index(table.get("columns", []), COLUMN_STRENGTH)
	if index < 0:
		return Result.failure("barrage_column", "炮击表没有 12-16 栏")
	var next: Dictionary = state.duplicate(true)
	var results := []
	for raw: Variant in plan:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var target := str(entry.get("target", ""))
		if target == "":
			continue
		var rolled := Barrage._roll_ground_barrage(table, index, BASE_FACTS.duplicate(true),
			next.get("rng", {}), target, null)
		if not rolled.ok:
			return rolled
		next["rng"] = rolled.value.rng
		var roll: Dictionary = rolled.value.roll
		var allocation := _allocation(next, target, attacker_side, int(roll.get("loss", 0)))
		if not allocation.is_empty():
			var applied := Losses.apply(next, allocation, data)
			if not applied.ok:
				return applied
			next = applied.value
		if roll.get("disorganize", false) == true:
			for id: String in _ids_at(next, target, attacker_side):
				_disorganize(next.opening.units[id])
		results.append({"target": target, "column": "12-16", "roll": roll, "losses": allocation,
			"resolved": true})
	return Result.success({"state": next, "results": results})


static func _ids_at(state: Dictionary, hex: String, side: String) -> Array:
	var ids := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side and unit.get("combat") == true \
				and str(unit.get("hex", "")) == hex:
			ids.append(id)
	return ids


## 免费炮击由守方“代打”，损失按最高战斗强度优先、HQ 最后吃。
static func _allocation(state: Dictionary, hex: String, side: String, loss: int) -> Dictionary:
	if loss <= 0:
		return {}
	var rows := []
	for id: String in _ids_at(state, hex, side):
		var unit: Dictionary = state.opening.units[id]
		rows.append({"id": id, "re": Losses.remaining(unit),
			"strength": int(unit.get("strength", 0)),
			"hq": str(unit.get("kind", "")) == "hq"})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.hq != b.hq:
			return not a.hq
		if a.strength != b.strength:
			return a.strength > b.strength
		return str(a.id) < str(b.id))
	var allocation := {}
	var left := loss
	for row: Dictionary in rows:
		if left <= 0:
			break
		var take := mini(left, int(row.re))
		if take <= 0:
			continue
		allocation[str(row.id)] = take
		left -= take
	return allocation


static func _disorganize(unit: Dictionary) -> void:
	# TTW 3.3a-D：方面军 HQ 不受 DG 影响。
	if str(unit.get("side", "")) == "soviet" and str(unit.get("kind", "")) == "hq" \
			and str(unit.get("hqKind", "")) == "front":
		return
	unit["disorganized"] = true
	unit.erase("reserve")
	unit.erase("exploit")
	unit.erase("exploitRating")
	if unit.get("strat", false) == true:
		unit.erase("strat")
		unit["mode"] = "move"
