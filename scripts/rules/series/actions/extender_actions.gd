extends RefCounted

## 12.7d / 12.7f 通规动作规划器：运输点数组成延补队、延补队翻回运输点数。
## 只读 context.state，不改任何状态；返回摘要 + patch。

const Result := preload("res://scripts/core/result.gd")
const SupplyExtenders := preload("res://scripts/rules/series/supply_extenders.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


## 12.7d：同格同类正好 5 点、空载且各有足够 MP 的运输点数组成 1 枚延补队。
static func plan_group(context: Dictionary, seed_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var seed := Support.unit_by_id(state, seed_id)
	if seed.is_empty() or not Support.is_transport_point(context, seed):
		return Result.failure("action:extender-unit", "请选择运输点数算子")
	var kind := Support.transport_kind_of(seed)
	var rows: Array = []
	for raw: Variant in Support.units_at(state, str(seed.get("hex", ""))):
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != str(seed.get("side", "")) \
				or not Support.is_transport_point(context, unit) \
				or Support.transport_kind_of(unit) != kind:
			continue
		if int(unit.get("cargo", 0)) > 0 or Support.is_organic_truck(context, unit):
			continue
		var printed := float(unit.get("allowance", 0))
		var spent := float((state.get("spent", {}) as Dictionary).get(str(unit.get("id", "")), 0.0))
		if Support.remaining_mp(state, unit) < SupplyExtenders.flip_cost(printed) or spent > 0.0:
			continue
		rows.append({"id": str(unit.id), "hex": str(unit.hex), "transportType": kind,
			"organic": false, "cargo": int(unit.get("cargo", 0)),
			"points": int(unit.get("transportPoints", 0)), "stopped": false,
			"remainingMp": Support.remaining_mp(state, unit), "printedMa": printed})
	if rows.is_empty():
		return Result.failure("action:extender-none", "没有可组成延补队的空载运输点数")
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.points) > int(b.points))
	var selected: Array = []
	var total := 0
	for row: Dictionary in rows:
		if total + int(row.points) <= SupplyExtenders.REQUIRED_POINTS:
			selected.append(row)
			total += int(row.points)
		if total == SupplyExtenders.REQUIRED_POINTS:
			break
	if total != SupplyExtenders.REQUIRED_POINTS:
		return Result.failure("action:extender-points", "同格空载同类运输点数合计不足 5 点")
	var check := SupplyExtenders.formation(selected)
	if not check.ok:
		return check
	return Result.success({"ids": selected.map(func(row: Dictionary) -> String: return str(row.id)),
		"kind": kind, "hex": str(seed.hex)})


## 12.7d：把指定运输点数转换为 1 枚延补队。
static func plan_convert(context: Dictionary, unit_ids: Array) -> Dictionary:
	var state := Support.state_of(context)
	var units: Array = []
	for raw: Variant in unit_ids:
		var unit := Support.unit_by_id(state, str(raw))
		if unit.is_empty() or not Support.is_transport_point(context, unit):
			return Result.failure("action:extender-unit", "只能选择运输点数算子")
		units.append(unit)
	if units.is_empty():
		return Result.failure("action:extender-unit", "请选择运输点数算子")
	var side := str((units[0] as Dictionary).get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:extender-phase", "只能在本方移动阶段转为延补队")
	var first := Support.transport_kind_of(units[0])
	var rows: Array = []
	for raw: Variant in units:
		var unit: Dictionary = raw
		if str(unit.get("side", "")) != side:
			return Result.failure("action:extender-side", "须为同一方运输点数")
		var printed := float(unit.get("allowance", 0))
		rows.append({"id": str(unit.id), "hex": str(unit.hex),
			"transportType": Support.transport_kind_of(unit),
			"organic": Support.is_organic_truck(context, unit), "cargo": int(unit.get("cargo", 0)),
			"points": int(unit.get("transportPoints", 0)), "stopped": false,
			"remainingMp": Support.remaining_mp(state, unit), "printedMa": printed})
	var formed := SupplyExtenders.formation(rows)
	if not formed.ok:
		return formed
	var hex := str((units[0] as Dictionary).get("hex", ""))
	var new_id := Support.next_id(context, "extender")
	var extender := Support.make_extender(context, side, first, hex, new_id,
		rows.map(func(row: Dictionary) -> int: return int(row.points)))
	if extender.is_empty():
		return Result.failure("action:extender-def", "算子库缺少延补队算子")
	var patch := Support.base_patch()
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	var for_new := -1.0
	for raw: Variant in units:
		var unit: Dictionary = raw
		for_new = maxf(for_new, float(spent.get(str(unit.id), 0.0)))
		spent.erase(str(unit.id))
		(patch.unitRemoves as Array).append(str(unit.id))
	spent[new_id] = for_new + SupplyExtenders.flip_cost(float(extender.get("allowance", 0)))
	(patch.unitUpserts as Dictionary)[new_id] = extender
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 组成延补队" % hex)
	return Result.success({"unitId": new_id, "hex": hex, "spent": float(spent[new_id]), "patch": patch})


## 12.7f：延补队翻回运输点数（本阶段已花半额 MA 的延补队付半额翻面）。
static func plan_split(context: Dictionary, unit_id: String) -> Dictionary:
	var state := Support.state_of(context)
	var unit := Support.unit_by_id(state, unit_id)
	if unit.is_empty() or not Support.is_extender(context, unit):
		return Result.failure("action:extender-unit", "请选择延补队算子")
	var side := str(unit.get("side", ""))
	if not Support.movement_window(context, side):
		return Result.failure("action:extender-phase", "只能在本方移动阶段翻回运输点数")
	var kind := str(unit.get("transportKind", "truck"))
	if kind != "wagon" and kind != "truck":
		kind = "truck" if str(unit.get("mobility", "wheel")) == "wheel" else "wagon"
	var hex := str(unit.get("hex", ""))
	var half_spent := SupplyExtenders.flip_cost(float(unit.get("allowance", 0)))
	var raw_sizes: Variant = unit.get("splitPoints", [5])
	var sizes: Array = raw_sizes if raw_sizes is Array else [5]
	var total := 0
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		if _can_make(context, side, kind, size, hex):
			total += size
	if total != SupplyExtenders.REQUIRED_POINTS:
		sizes = [SupplyExtenders.REQUIRED_POINTS]
	var patch := Support.base_patch()
	(patch.unitRemoves as Array).append(str(unit.id))
	var spent: Dictionary = (state.get("spent", {}) as Dictionary).duplicate(true)
	spent.erase(str(unit.id))
	var created: Array = []
	var reserved := {}
	for raw_size: Variant in sizes:
		var size := maxi(1, int(raw_size))
		var id := Support.next_id(context, "transport", reserved)
		reserved[id] = true
		var made := Support.make_transport_point(context, side, kind, size, hex, id)
		if made.is_empty():
			continue
		made["cargo"] = 0
		(patch.unitUpserts as Dictionary)[id] = made
		spent[id] = half_spent
		created.append(id)
	if created.is_empty():
		return Result.failure("action:extender-def", "算子库缺少运输点数算子")
	(patch.stateSets as Dictionary)["spent"] = spent
	(patch.logs as Array).append("%s 翻回运输点数" % hex)
	return Result.success({"hex": hex, "unitIds": created, "patch": patch})


static func _can_make(context: Dictionary, side: String, kind: String, size: int, hex: String) -> bool:
	return not Support.make_transport_point(context, side, kind, size, hex, "probe").is_empty()