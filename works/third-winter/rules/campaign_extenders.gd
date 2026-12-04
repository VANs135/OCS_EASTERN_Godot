extends RefCounted

## OCS §12.7d–f 与 TTW §3.6：战役盘面的运输点数、延补队分面及移动账本。
const Result := preload("res://scripts/core/result.gd")
const Series := preload("res://scripts/rules/series/supply_extenders.gd")
const Supply := preload("res://works/third-winter/rules/campaign_supply.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")
const Stock := preload("res://works/third-winter/rules/sp_payment.gd")

const FORM := "form-campaign-extender"
const DISMANTLE := "dismantle-campaign-extender"


static func transport_on_board(unit: Dictionary, data: Dictionary) -> bool:
	return not _counter_stock(data).is_empty() and unit.get("kind") == "transport" \
		and not str(unit.get("hex", "")).is_empty() and Transport.points(unit, data) > 0


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not _window(state, actor) or _counter_stock(data).is_empty():
		return Result.failure("extender_window", "当前不能在战役盘面翻面延补队")
	match action.get("type"):
		FORM:
			return _form(state, actor, action.get("unitIds"), data)
		DISMANTLE:
			return _dismantle(state, actor, str(action.get("unitId", "")), data)
	return Result.failure("extender_action", "无法识别延补队命令")


## 同格有多个组合时，优先保留玩家选中的算子，再按算子 ID 找到确定的 5 点组合。
static func offer(state: Dictionary, actor: String, id: String, data: Dictionary) -> Dictionary:
	if not _window(state, actor) or _counter_stock(data).is_empty() or id.is_empty():
		return {}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var selected: Dictionary = units.get(id, {})
	if selected.get("side") != actor:
		return {}
	if selected.get("extender") is Dictionary:
		return {"label": "翻回运输面 · 半数 MA", "action": {"type": DISMANTLE, "unitId": id}} \
			if _dismantle_plan(state, actor, id, data).ok else {}
	var first := _facts(state, id, selected, data)
	if not _candidate(first):
		return {}
	var choices := {int(first.points): [id]}
	var others := units.keys()
	others.sort()
	for other: String in others:
		var unit: Dictionary = units[other]
		if other == id or unit.get("side") != actor or unit.get("hex") != selected.get("hex") \
				or unit.get("mobility") != selected.get("mobility"):
			continue
		var row := _facts(state, other, unit, data)
		if not _candidate(row):
			continue
		for count: int in choices.keys():
			var total := count + int(row.points)
			if total <= Series.REQUIRED_POINTS and not choices.has(total):
				choices[total] = (choices[count] as Array) + [other]
	var ids: Array = choices.get(Series.REQUIRED_POINTS, [])
	if ids.is_empty() or not _formation_plan(state, actor, ids, data).ok:
		return {}
	return {"label": "组成延补队 · 5 点（%d 枚）" % ids.size(), "action": {"type": FORM, "unitIds": ids}}


static func _candidate(row: Dictionary) -> bool:
	return not row.is_empty() and int(row.points) > 0 and int(row.points) <= Series.REQUIRED_POINTS \
		and not row.organic and int(row.cargo) == 0 and not row.stopped \
		and float(row.remainingMp) >= Series.flip_cost(float(row.printedMa))


static func _window(state: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	var weather: Variant = state.get("weather")
	return state.get("kind") == "campaign" and state.get("victory") == null \
		and cursor.get("phase") == "movement" and cursor.get("phasing") == actor \
		and state.get("movementSegment") == "movement" and state.get("barrage") == null \
		and state.get("combat") == null and (not weather is Dictionary or weather.get("ground") != "thaw")


static func _catalog(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("catalog", {})


static func _counter_stock(data: Dictionary) -> Dictionary:
	return _catalog(data).get("extenderStock", {})


static func _facts(state: Dictionary, id: String, unit: Dictionary, data: Dictionary) -> Dictionary:
	if not transport_on_board(unit, data) or unit.get("extender") != null:
		return {}
	var definition: Dictionary = _catalog(data).definitions.get(unit.get("definition"), {})
	var progress: Dictionary = state.get("groundMovement", {})
	var costs: Dictionary = progress.get("transportSpent", {})
	var spent := float(costs.get(id, 0))
	var ma := float(definition.get("moveProfile", {}).get("allowance", 0))
	if ma <= 0:
		return {}
	return {"id": id, "hex": str(unit.hex), "transportType": str(unit.get("mobility", "")),
		"points": Transport.points(unit, data), "cargo": Stock.carried_tokens(unit),
		"organic": unit.get("organicTruck") != null or unit.get("isOrganicTruck") == true,
		"printedMa": ma, "spent": spent, "remainingMp": ma - spent,
		"stopped": id in progress.get("transportStopped", []) \
			or (id in progress.get("moved", []) and not costs.has(id))}


static func _formation_plan(state: Dictionary, actor: String, ids: Variant, data: Dictionary) -> Dictionary:
	if not ids is Array or ids.is_empty() or ids.size() > Series.REQUIRED_POINTS:
		return Result.failure("extender_points", "请选择组成延补队的运输算子")
	var units: Dictionary = state.opening.units
	var rows := []
	for id: Variant in ids:
		var unit: Dictionary = units.get(str(id), {})
		var row := _facts(state, str(id), unit, data)
		if row.is_empty() or unit.get("side") != actor:
			return Result.failure("extender_unit", "只能选择本方普通运输算子")
		rows.append(row)
	var plan := Series.formation(rows)
	if not plan.ok:
		return plan
	var kind: String = plan.value.transportType
	if actor == "soviet" and kind == "truck":
		return Result.failure("extender_forbidden", "第三冬苏军卡车延补队按 STE 专规处理")
	var catalog := _catalog(data)
	var stock := _counter_stock(data)
	for key: String in stock:
		var definition: Dictionary = catalog.definitions.get(key, {})
		var printed: Dictionary = definition.get("moveProfile", {})
		if definition.get("side") != actor or printed.get("mobility") != kind:
			continue
		var used := 0
		for id: String in units:
			if id not in ids and units[id].get("definition") == key:
				used += 1
		if used >= int(stock[key]):
			return Result.failure("extender_stock", "对应的 5 点延补队算子已占用")
		var reach := int(definition.get("extenderProfile", {}).get("range", 0))
		var network := Supply.network_for(state, data, actor)
		if reach <= 0 or not network.can_connect_extender({"hex": plan.value.hex, "range": reach, "mobility": kind}):
			return Result.failure("extender_source", "会合格须能连接补给源才能组成延补队")
		return Result.success({"key": key, "range": reach, "type": kind, "printedMa": float(printed.allowance), "rows": rows})
	return Result.failure("extender_stock", "本方缺少这一类运输点数的延补队算子")


static func _form(state: Dictionary, actor: String, ids: Variant, data: Dictionary) -> Dictionary:
	var checked := _formation_plan(state, actor, ids, data)
	if not checked.ok:
		return checked
	var plan: Dictionary = checked.value
	var next := state.duplicate(true)
	var units: Dictionary = next.opening.units
	var progress: Dictionary = next.get("groundMovement", {})
	var costs: Dictionary = progress.get("transportSpent", {})
	var moved: Array = progress.get("moved", [])
	var members := []
	var spent := 0.0
	for row: Dictionary in plan.rows:
		var id: String = row.id
		members.append({"id": id, "unit": units[id].duplicate(true)})
		units.erase(id)
		moved.erase(id)
		costs.erase(id)
		spent = maxf(spent, float(row.spent) + Series.flip_cost(float(row.printedMa)))
	var host: String = members[0].id
	var counter: Dictionary = members[0].unit.duplicate(true)
	counter["definition"] = plan.key
	counter["allowance"] = plan.printedMa
	counter["extender"] = {"range": plan.range, "kind": plan.type, "members": members}
	units[host] = counter
	costs[host] = spent
	progress["transportSpent"] = costs
	progress["moved"] = moved
	progress.erase("activeTransport")
	next["groundMovement"] = progress
	return Result.success(next)


static func _dismantle_plan(state: Dictionary, actor: String, id: String, data: Dictionary) -> Dictionary:
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	var extender: Variant = unit.get("extender")
	if unit.get("side") != actor or unit.get("ste") == true or not extender is Dictionary \
			or not transport_on_board(unit, data):
		return Result.failure("extender_unit", "请选择可翻回运输面的本方延补队")
	var members: Array = extender.get("members", [])
	if members.is_empty():
		members = [{"id": id, "unit": unit}]
	var costs: Dictionary = state.get("groundMovement", {}).get("transportSpent", {})
	var spent := float(costs.get(id, 0))
	for part: Dictionary in members:
		if part.id != id and state.opening.units.has(part.id):
			return Result.failure("extender_duplicate", "原运输算子编号已在盘面上使用")
		var ma := float(part.unit.get("allowance", 0))
		if ma <= 0 or spent + Series.flip_cost(ma) > ma:
			return Result.failure("extender_mp", "翻回运输面所需移动力不足")
	return Result.success({"members": members, "spent": spent, "hex": str(unit.hex)})


static func _dismantle(state: Dictionary, actor: String, id: String, data: Dictionary) -> Dictionary:
	var checked := _dismantle_plan(state, actor, id, data)
	if not checked.ok:
		return checked
	var plan: Dictionary = checked.value
	var next := state.duplicate(true)
	var units: Dictionary = next.opening.units
	var progress: Dictionary = next.get("groundMovement", {})
	var costs: Dictionary = progress.get("transportSpent", {})
	units.erase(id)
	for part: Dictionary in plan.members:
		var unit: Dictionary = part.unit.duplicate(true)
		unit.erase("extender")
		unit["hex"] = plan.hex
		units[part.id] = unit
		costs[part.id] = float(plan.spent) + Series.flip_cost(float(unit.allowance))
	progress["transportSpent"] = costs
	progress.erase("activeTransport")
	next["groundMovement"] = progress
	return Result.success(next)
