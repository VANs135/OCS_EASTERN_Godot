extends RefCounted

## OCS §4.8a：格内堆叠在段/阶段末超出上限时，由**拥有方**自行选择消灭到上限以内。
## 本子链只做「列出待裁决格 → 校验玩家选择 → 落盘消灭 + 死堆登记 + 日志」，
## RE 口径与上限一律取通规 `scripts/rules/series/stacking.gd`，不复制判据、不代选；
## 状态视图由调用方（`merged_movement.gd`）给出，本文件只依赖 L1，避免同层反向依赖。
## 初设既有的 3 个超堆叠格（`M95.128`/`M96.110`/`M72.72`）属数据缺陷，
## 是否在移动阶段末硬拦仍待生成链裁决，故本层只提供窗口，不自行改阶段策略。
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const Result := preload("res://scripts/core/result.gd")


## 待裁决格清单（只读）：每格给出本方战斗单位明细（按当前 RE 从大到小、再按 id 稳定排序），
## 供窗口画候选；非战斗单位不计入 RE，也不出现在候选里。
static func pending(view: Dictionary, side: String) -> Array:
	var rows := Stacking.overstacked_hexes(view, side)
	var units: Dictionary = view.get("units", {}) if view.get("units") is Dictionary else {}
	var out: Array = []
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		if hex == "":
			continue
		var candidates: Array = []
		for raw_id: Variant in units.keys():
			var unit: Dictionary = units[raw_id]
			if str(unit.get("side", "")) != side or not bool(unit.get("combat", false)):
				continue
			if str(unit.get("hex", "")) != hex:
				continue
			candidates.append({"id": str(raw_id), "ref": str(unit.get("ref", "")),
				"name": str(unit.get("name", unit.get("ref", ""))),
				"re": Stacking.unit_re(unit)})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if float(a.re) != float(b.re):
				return float(a.re) > float(b.re)
			return str(a.id) < str(b.id))
		out.append({"hex": hex, "re": float(row.get("re", 0.0)),
			"limit": float(row.get("limit", Stacking.limit())), "units": candidates})
	return out


## 与阶段闸门（`merged_campaign.gd::overstack_gate`）**同口径**的待裁决窗口：
## 在 `pending` 之上排除初设基线 `openingOverstack[side]` 内的格——那几格是生成链留下的
## 初设固有超堆叠，闸门按基线宽免放行，窗口也不该要求玩家去消灭（否则玩家一消灭，
## 下一阶段基线不再成立，反而把初设缺口变成新的拦截点）。
## `pending` 仍是「全量清单」（含基线格），用于诊断与可见化；画消灭窗要用本函数。
static func window(view: Dictionary, side: String, baseline: Dictionary = {}) -> Array:
	var out: Array = []
	for raw: Variant in pending(view, side):
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		if baseline.has(hex) and float(row.get("re", 0.0)) <= float(baseline[hex]) + 0.0001:
			continue
		out.append(row)
	return out


## 玩家选择消灭：`unit_ids` 必须全是该格本方战斗单位，且消灭后该格 RE ≤ 上限（§4.8a）。## 成功时把这些单位移出盘面（`hex=""`、`status="dead"`）并逐件登记死堆、写一条日志。
static func resolve(game: Dictionary, view: Dictionary, side: String, hex: String,
		unit_ids: Array) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var rows := pending(view, side)
	var target: Dictionary = {}
	for raw: Variant in rows:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			target = raw
			break
	if target.is_empty():
		return Result.failure("link:overstack-hex", "该格不在本方超堆叠待裁决清单内：%s" % hex)
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var pick: Array = []
	var seen := {}
	for raw_id: Variant in unit_ids:
		var id := str(raw_id)
		if id == "" or seen.has(id):
			return Result.failure("link:overstack-choice", "选择里有空 id 或重复 id")
		seen[id] = true
		var piece_v: Variant = units.get(id, null)
		if not piece_v is Dictionary:
			return Result.failure("link:overstack-choice", "盘面没有该算子：%s" % id)
		var piece: Dictionary = piece_v
		if str(piece.get("side", "")) != side:
			return Result.failure("link:overstack-choice", "只能消灭本方算子：%s" % id)
		if str(piece.get("hex", "")) != hex or str(piece.get("status", "")) != "on-map":
			return Result.failure("link:overstack-choice", "该算子不在 %s 的盘面上：%s" % [hex, id])
		var matched := false
		for raw_unit: Variant in (target.get("units", []) as Array):
			if str((raw_unit as Dictionary).get("id", "")) == id:
				matched = true
				break
		if not matched:
			return Result.failure("link:overstack-choice", "该算子不是 %s 的战斗单位：%s" % [hex, id])
		pick.append(piece)
	if pick.is_empty():
		return Result.failure("link:overstack-choice", "至少选择 1 枚算子消灭")
	var limit := float(target.get("limit", Stacking.limit()))
	var killed: Array = []
	var re_by_id := {}
	var rest := float(target.get("re", 0.0))
	for raw_unit: Variant in (target.get("units", []) as Array):
		if not seen.has(str((raw_unit as Dictionary).get("id", ""))):
			continue
		var pick_row: Dictionary = raw_unit
		killed.append({"id": str(pick_row.get("id", "")), "ref": str(pick_row.get("ref", "")),
			"re": float(pick_row.get("re", 0.0))})
		re_by_id[str(pick_row.get("id", ""))] = float(pick_row.get("re", 0.0))
		rest -= float(pick_row.get("re", 0.0))
	if rest > limit:
		return Result.failure("link:overstack-choice",
			"选择后 %s 仍有 %s RE，超过上限 %s RE" % [hex, str(_re_label(rest)), str(_re_label(limit))])
	var date := str(game.get("date", ""))
	if not game.get("deadPile") is Array:
		game["deadPile"] = []
	for piece: Dictionary in pick:
		var id := str(piece.get("id", ""))
		piece["hex"] = ""
		piece["status"] = "dead"
		(game["deadPile"] as Array).append({
			"ref": str(piece.get("ref", "")),
			"side": side,
			"note": "§4.8a 超堆叠消灭",
			"source_db": str(piece.get("sourceDb", "")),
			"date": date,
			"source": "link:overstack",
			"key": "overstack:%s" % hex,
			"unitId": id,
			"re": float(re_by_id.get(id, 0.0)),
			"work": str(piece.get("work", "")),
		})
	_log(game, "overstack-eliminate", {"side": side, "hex": hex, "units": killed,
		"reBefore": float(target.get("re", 0.0)), "reAfter": rest, "date": date})
	return Result.success({"hex": hex, "killed": killed, "reAfter": rest})


static func _re_label(re_value: float) -> String:
	return str(int(re_value)) if re_value == floorf(re_value) else str(re_value)


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game["historyLog"] as Array).append({"turn": int(game.get("turn", 1)), "event": event,
		"data": data})
