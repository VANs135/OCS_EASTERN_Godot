extends RefCounted

## OCS v4.3 §9.14b–f：战役盘面进格夺取。
## 08 盘面已有完整的 `capture.gd`；本文件只做状态形状适配，不复制夺取表：
## 战役 `opening.units/pieces/airBases/hedgehogs` + `supplyDumps`
## ↔ 08 的 `units/pieces/airBases/hedgehogs` + `dumps`。
## §9.14c 把"哪些运输点数被夺取、哪些被转移"交给拥有者玩家：需要选择时，
## `Capture.resolve_entry` 以 player 口径挂起，本文件把挂起项排进
## `state.capturePending`，由原属方用 `settle-campaign-capture` 逐条结清。
## 自动能唯一确定的（无运输队、单落点飞机）仍当场结清，不留空窗口。

const Result := preload("res://scripts/core/result.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")

const TYPE_SETTLE := "settle-campaign-capture"


## 逐格进入结算；hexes 按实际进入顺序排列，route 传后续路线给运输队自动位移避让。
static func resolve_entries(state: Dictionary, side: String, hexes: Array, ids: Array,
		data: Dictionary, after_combat := false, route: Array = []) -> Dictionary:
	var next := state
	for index in hexes.size():
		var hex := str(hexes[index])
		if hex.begins_with("off:"):
			continue
		var rest: Array = route.slice(index + 1) if index + 1 < route.size() else []
		var settled := resolve_entry(next, side, hex, ids, data, after_combat, rest)
		if not settled.ok:
			return settled
		next = settled.value
	return Result.success(next)


## 单格进格夺取。没有可夺取物，或没有可攻击的非预备进入单位时，按 9.14 不触发夺取。
static func resolve_entry(state: Dictionary, side: String, hex: String, ids: Array, data: Dictionary,
		after_combat := false, route: Array = []) -> Dictionary:
	# TTW S08 p.53：单位不得进入敌方图缘补给源格；所有地面进入都经此收口。
	var opponent := "soviet" if side == "axis" else "axis"
	var enemy_sources: Array = data.get("view", {}).get("supplySources", {}).get(opponent, [])
	var source_refusal: Variant = ScenarioJudges.supply_source_entry_refusal(
		str(data.get("scenarioId", "")), hex, enemy_sources)
	if source_refusal is Dictionary:
		return Result.failure(str(source_refusal.get("code", "s08:enemy-supply-source-entry")),
			str(source_refusal.get("message", "单位不得进入敌方图缘补给源格")))
	# 先用战役盘面的轻量扫描挡住空格：避免每走一格都深拷贝整盘单位与飞机。
	if not _has_raw_objects(state, side, hex):
		return Result.success(state)
	if not _has_captor(state, side, ids):
		return Result.success(state)
	var adapter := _capture_state(state)
	var objects := Capture.capture_at(adapter, side, hex)
	if not _has_objects(objects):
		return Result.success(state)
	var capture_data := _capture_data(data)
	var outcome := Capture.resolve_entry(adapter, side, hex, ids, capture_data, after_combat,
		route, "player")
	if not outcome.ok:
		return outcome
	var settled: Dictionary = outcome.value
	var capture: Variant = settled.get("capture")
	if capture != null:
		# 自动排序至少要给得出合法落位，否则这次进入根本收不了场，直接拒绝。
		var probe: Dictionary = Capture.automatic_order(capture, settled, capture_data, route)
		if probe.has("error"):
			return Result.failure(str(probe.get("error", "")), str(probe.get("message", "")))
	var synced := _sync_back(state, settled, data)
	if capture != null:
		var queue: Array = (synced.get("capturePending", []) as Array).duplicate(true)
		queue.append({
			"capture": capture,
			"historyIndex": (synced.get("captureHistory", []) as Array).size() - 1,
			"hex": hex,
			"owner": str((capture as Dictionary).get("owner", "")),
			"actor": side,
			"route": route,
		})
		synced["capturePending"] = queue
	return Result.success(synced)


## 当前待决的第一条夺取（没有则 null）。
static func pending(state: Dictionary) -> Variant:
	var queue: Variant = state.get("capturePending")
	if queue is Array and not (queue as Array).is_empty():
		return (queue as Array)[0]
	return null


## §9.14c 结清：原属方为每个受影响运输队给出夺取量/转移格；飞机与延补队同窗口。
static func settle(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var first: Variant = pending(state)
	if not (first is Dictionary):
		return Result.failure("capture_missing", "当前没有待决的进格夺取")
	var entry: Dictionary = first
	if str(entry.get("owner", "")) != actor:
		return Result.failure("capture_settle_owner", "须由原属方选择位移与配属")
	var adapter := _capture_state(state)
	adapter["capture"] = entry.get("capture")
	var outcome := Capture.settle(adapter, actor, action, _capture_data(data),
		int(entry.get("historyIndex", -1)))
	if not outcome.ok:
		return outcome
	var synced := _sync_back(state, outcome.value, data)
	var queue: Array = (synced.get("capturePending", []) as Array).duplicate(true)
	if not queue.is_empty():
		queue.remove_at(0)
	synced["capturePending"] = queue
	return Result.success(synced)


## 把当前待决夺取展开成可直接提交的 settle 动作体；第一项是默认候选，
## 其后每组按成员先后各给一套候选（9.14c 的拥有者选择：由谁先吃夺取量、谁整队转移）。
static func settle_actions(state: Dictionary, data: Dictionary, limit := 8) -> Array:
	var first: Variant = pending(state)
	if not (first is Dictionary):
		return []
	var entry: Dictionary = first
	var adapter := _capture_state(state)
	adapter["capture"] = entry.get("capture")
	var capture_data := _capture_data(data)
	var orders := Capture.order_candidates(entry.get("capture"), adapter, capture_data,
		entry.get("route", []), limit)
	var out: Array = []
	for order: Dictionary in orders:
		out.append({
			"type": TYPE_SETTLE,
			"aircraft": order.get("aircraft", []),
			"transports": order.get("transports", []),
			"extenders": order.get("extenders", []),
			"subject": str(order.get("subject", "")),
			"groupIndex": int(order.get("groupIndex", -1)),
		})
	return out


## §9.14b–f：有敌方补给站、运输队、空军基地、停机飞机或环形工事才算有夺取物。
## 空补给站（0T）不算，避免无意义地消耗 RNG。
static func _has_objects(objects: Dictionary) -> bool:
	var dump: Variant = objects.get("dump")
	if dump is Dictionary and int(dump.get("tokens", 0)) > 0:
		return true
	if bool(objects.get("airBase", false)):
		return true
	if not (objects.get("transports", []) as Array).is_empty():
		return true
	if not (objects.get("aircraft", []) as Array).is_empty():
		return true
	return objects.get("hedgehog") is Dictionary


## 与 08 `capture_at` 同样的目标物扫描，但直接读战役形状，不复制状态。
static func _has_raw_objects(state: Dictionary, side: String, hex: String) -> bool:
	var owner := "axis" if side == "soviet" else "soviet"
	var dumps: Dictionary = state.get("supplyDumps", {})
	if int((dumps.get(owner, {}) as Dictionary).get(hex, 0)) > 0:
		return true
	var opening: Dictionary = state.get("opening", {})
	for base: Dictionary in opening.get("airBases", []):
		if str(base.get("side", "")) == owner and str(base.get("hex", "")) == hex:
			return true
	var raw_hedges: Variant = opening.get("hedgehogs", [])
	if raw_hedges is Array:
		for entry: Dictionary in raw_hedges:
			if str(entry.get("side", "")) == owner and str(entry.get("hex", "")) == hex:
				return true
	elif raw_hedges is Dictionary:
		var hedge_entry: Variant = raw_hedges.get(hex)
		if hedge_entry is Dictionary and str((hedge_entry as Dictionary).get("side", "")) == owner:
			return true
	for piece: Dictionary in opening.get("pieces", []):
		var location: Dictionary = piece.get("location", {})
		if str(piece.get("kind", "")) == "aircraft" and str(piece.get("side", "")) == owner \
				and str(location.get("kind", "")) == "hex" and str(location.get("hex", "")) == hex:
			return true
	var units: Dictionary = opening.get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != owner or str(unit.get("hex", "")) != hex \
				or unit.get("combat") == true:
			continue
		if unit.get("extender") is Dictionary or unit.get("ste") == true \
				or str(unit.get("kind", "")) == "transport":
			return true
		if int(unit.get("allowance", 0)) > 0 and str(unit.get("mobility", "")) != "":
			return true
	return false


static func _has_captor(state: Dictionary, side: String, ids: Array) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw: Variant in ids:
		var unit: Dictionary = units.get(str(raw), {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			continue
		if unit.get("attackCapable") == true and unit.get("reserve") != true:
			return true
	return false


static func _capture_state(state: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	return {
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"pieces": (opening.get("pieces", []) as Array).duplicate(true),
		"airBases": (opening.get("airBases", []) as Array).duplicate(true),
		"hedgehogs": _hedgehog_map(opening.get("hedgehogs", [])),
		"dumps": _dumps_for_capture(state),
		"rng": state.get("rng", {}),
		"cursor": state.get("cursor", {}),
		"railControl": opening.get("hexControl", {}),
		"moved": (state.get("groundMovement", {}).get("moved", []) as Array).duplicate(),
		"steHolding": state.get("steHolding"),
		"captureHistory": (state.get("captureHistory", []) as Array).duplicate(true),
	}


## 08 的 dumps 键是 `side:hex:<格>`；战役 supplyDumps 是 side → hex → T。
## 离图空军盒在战役里以 `off-map-air:<box>` 键登记，投影到 08 走 `side:air-box`。
static func board_dump_key(side: String, hex: String) -> String:
	if hex.begins_with("off-map-air:"):
		return "%s:air-box" % side
	return "%s:hex:%s" % [side, hex]


static func board_dump(side: String, hex: String, tokens: int) -> Dictionary:
	if hex.begins_with("off-map-air:"):
		return {"side": side, "location": "off-map", "tokens": tokens, "box": hex.get_slice(":", 1)}
	return {"side": side, "location": "on-map", "tokens": tokens}


static func _dumps_for_capture(state: Dictionary) -> Dictionary:
	var dumps := {}
	var supply: Dictionary = state.get("supplyDumps", {})
	for side: String in supply:
		var by_hex: Dictionary = supply[side]
		for hex: String in by_hex:
			var tokens := int(by_hex[hex])
			if tokens <= 0:
				continue
			dumps[board_dump_key(side, hex)] = board_dump(side, hex, tokens)
	return dumps


static func _hedgehog_map(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Array:
		for entry: Variant in raw:
			if entry is Dictionary and str(entry.get("hex", "")) != "":
				out[str(entry.hex)] = (entry as Dictionary).duplicate(true)
	elif raw is Dictionary:
		for hex: String in raw:
			var entry: Variant = raw[hex]
			if entry is Dictionary:
				var row: Dictionary = (entry as Dictionary).duplicate(true)
				row["hex"] = str(row.get("hex", hex))
				out[str(row["hex"])] = row
	return out


static func _capture_data(data: Dictionary) -> Dictionary:
	var copy := data.duplicate(true)
	var catalog: Dictionary = copy.get("view", {}).get("catalog", {})
	var definitions: Dictionary = catalog.get("definitions", {})
	# 战役目录把飞机航程放在 combatStats/moveStats.range；08 的夺取模块读顶层的
	# range/rangeMove。这里只补读取别名，不改原表。
	for id: String in definitions:
		var definition: Dictionary = definitions[id]
		if str(definition.get("kind", "")) != "aircraft":
			continue
		if not definition.has("range"):
			definition["range"] = (definition.get("combatStats", {}) as Dictionary).get("range")
		if not definition.has("rangeMove"):
			definition["rangeMove"] = (definition.get("moveStats", {}) as Dictionary).get("range",
				definition.get("range"))
	var templates := _captured_transport_templates(definitions)
	var existing: Variant = catalog.get("capturedTransports")
	if existing is Dictionary:
		# 数据包显式给了落点模板就以数据包为准；推导只补缺。
		(existing as Dictionary).merge(templates, false)
		catalog["capturedTransports"] = existing
	else:
		catalog["capturedTransports"] = templates
	return copy


## 夺得运输点数的落点模板：按目录里同阵营的正规运输点数定义推出来，每点一枚「1 点」算子，
## 车厢按 9.14c 的 MA 阈值分卡车/马车两列。作品层不写死任何算子 id；
## 缺该类模板时 `_place_capacity` 会明确报 `capture_transport_counter`，不静默少发。
static func _captured_transport_templates(definitions: Dictionary) -> Dictionary:
	var picks := {}
	for id: String in definitions:
		var definition: Dictionary = definitions[id]
		if str(definition.get("kind", "")) != "transport":
			continue
		if definition.get("organicTruck", false) == true:
			continue
		var side := str(definition.get("side", ""))
		if side != "axis" and side != "soviet":
			continue
		var points := int(definition.get("transport", 0))
		var move: Dictionary = definition.get("moveProfile", {})
		var allowance := int(move.get("allowance", 0))
		if points <= 0 or allowance <= 0:
			continue
		var kind := SeriesCapture.transport_class(float(allowance))
		var alias := ("Ge " if side == "axis" else "Sov ") \
			+ ("Truck" if kind == SeriesCapture.TRUCKS else "Wagon")
		var current: Variant = picks.get(alias, null)
		if current is Dictionary:
			var current_points := int((current as Dictionary).get("transport", 0))
			var current_id := str((current as Dictionary).get("id", ""))
			# 取最小面额（落点按点发算子）；同面额时按 id 定序，结果与遍历顺序无关。
			if points > current_points or (points == current_points and id > current_id):
				continue
		picks[alias] = {"id": id, "transport": points, "side": side,
			"allowance": allowance, "mobility": str(move.get("mobility", "leg")),
			"abilities": (definition.get("abilities", []) as Array).duplicate()}
	var templates := {}
	for alias: String in picks:
		var pick: Dictionary = picks[alias]
		templates[alias] = {
			"side": str(pick.side), "kind": "transport",
			"combat": false, "attackCapable": false,
			"definition": str(pick.id),
			"allowance": int(pick.allowance),
			"mobility": UnitModel.normalize_mobility(pick.mobility),
			"mode": "move", "printedRe": 0, "currentRe": 0, "printedSteps": 0,
			"strength": 0, "combatClass": "other", "antiTank": 0,
			"stepsLost": 0, "fueled": false, "transportCargoTokens": 0,
			"abilities": (pick.abilities as Array).duplicate(),
		}
	return templates


## 把 08 结算后的状态写回战役形状；补给、单位、飞机、基地、工事、RNG 一并落账。
static func _sync_back(state: Dictionary, settled: Dictionary, data: Dictionary) -> Dictionary:
	var next := state.duplicate(true)
	var opening: Dictionary = next.get("opening", {})
	opening["units"] = settled.get("units", opening.get("units", {}))
	opening["pieces"] = settled.get("pieces", opening.get("pieces", []))
	opening["airBases"] = settled.get("airBases", opening.get("airBases", []))
	opening["hedgehogs"] = _hedgehog_array(settled.get("hedgehogs", {}))
	opening["hexControl"] = settled.get("railControl", opening.get("hexControl", {}))
	next["opening"] = opening
	next["rng"] = settled.get("rng", state.get("rng", {}))
	if settled.has("steHolding"):
		next["steHolding"] = settled.get("steHolding")
	if settled.has("captureHistory"):
		next["captureHistory"] = settled.get("captureHistory")
	_sync_dumps(next, settled.get("dumps", {}))
	_sync_moved(next, settled.get("moved", []))
	return next


static func _hedgehog_array(raw: Variant) -> Array:
	var out: Array = []
	if raw is Dictionary:
		for hex: String in raw:
			var entry: Variant = raw[hex]
			if entry is Dictionary:
				var row: Dictionary = (entry as Dictionary).duplicate(true)
				if not row.has("hex"):
					row["hex"] = hex
				out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("hex", "")) < str(b.get("hex", "")))
	return out


## 08 dumps 写回战役 supplyDumps：on-map 落原格；`side:air-box`（或 location=off-map）
## 落回 `off-map-air:<box>`，不能在空军任务往返时丢掉离图盒补给。
static func _sync_dumps(state: Dictionary, raw: Variant) -> void:
	var by_side := {}
	if raw is Dictionary:
		for key: String in raw:
			var parts := key.split(":")
			if parts.size() < 2:
				continue
			var dump_value: Variant = raw[key]
			if not dump_value is Dictionary:
				continue
			var dump: Dictionary = dump_value
			var tokens := int(dump.get("tokens", 0))
			if tokens <= 0:
				continue
			var side := str(dump.get("side", parts[0]))
			if not by_side.has(side):
				by_side[side] = {}
			var location := str(dump.get("location", "on-map"))
			var hex := str(dump.get("hex", ""))
			var is_offmap := location == "off-map" or (parts.size() >= 2 and parts[1] == "air-box") \
				or (parts.size() >= 3 and parts[1] == "hex" and parts[2] == "off-map-air") \
				or hex.begins_with("off-map-air:")
			if is_offmap:
				var box := str(dump.get("box", ""))
				if box == "" and hex.begins_with("off-map-air:"):
					box = hex.get_slice(":", 1)
				if box == "" and parts.size() >= 3 and parts[1] == "hex":
					box = parts[2].get_slice(":", 1)
				if box == "":
					box = _offmap_box(state, side)
				if box == "":
					continue
				by_side[side]["off-map-air:%s" % box] = tokens
				continue
			if location != "on-map" or parts.size() < 3 or parts[1] != "hex":
				continue
			if hex == "":
				hex = parts[2]
			if hex == "":
				continue
			by_side[side][hex] = tokens
	state["supplyDumps"] = by_side
	var opening: Dictionary = state.get("opening", {}) if state.get("opening") is Dictionary else {}
	var opening_dumps: Dictionary = opening.get("dumps", {}) if opening.get("dumps") is Dictionary else {}
	for id: Variant in opening_dumps.keys():
		if str(id).begins_with("supply:"):
			opening_dumps.erase(id)
	for side: String in by_side:
		var by_hex: Dictionary = by_side[side]
		for hex: String in by_hex:
			var tokens := int(by_hex[hex])
			var id := "supply:%s:%s" % [side, hex]
			if hex.begins_with("off-map-air:"):
				opening_dumps[id] = {"side": side, "tokens": tokens, "location": "off-map",
					"box": hex.get_slice(":", 1)}
			else:
				opening_dumps[id] = {"side": side, "tokens": tokens, "location": "on-map", "hex": hex}
	opening["dumps"] = opening_dumps
	state["opening"] = opening


static func _offmap_box(state: Dictionary, side: String) -> String:
	var existing: Variant = state.get("supplyDumps", {})
	if existing is Dictionary:
		for hex: String in ((existing as Dictionary).get(side, {}) as Dictionary):
			if hex.begins_with("off-map-air:"):
				return hex.get_slice(":", 1)
	var opening: Variant = state.get("opening", {})
	if opening is Dictionary:
		var dumps: Variant = (opening as Dictionary).get("dumps", {})
		if dumps is Dictionary:
			for id: String in dumps:
				var row: Variant = (dumps as Dictionary)[id]
				if row is Dictionary and str((row as Dictionary).get("side", "")) == side \
						and str((row as Dictionary).get("location", "")) == "off-map":
					var box := str((row as Dictionary).get("box", ""))
					if box != "":
						return box
	if side == "axis":
		return "rumania"
	if side == "soviet":
		return "east"
	return ""


static func _sync_moved(state: Dictionary, raw: Variant) -> void:
	if not raw is Array:
		return
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary \
		else {"moved": [], "zocNegated": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for id: Variant in raw:
		if not moved.has(str(id)):
			moved.append(str(id))
	progress["moved"] = moved
	state["groundMovement"] = progress
