extends RefCounted

## 07 p.49：苏军两个方面军各 8 个多单位编成，必须留在自己的方面军范围内。
## 剧本只要求“苏联玩家应当将方面军边界指示物放在苏联战线的中间”，没有印定格号；
## 因此逐格归属以玩家在苏军增援阶段划定的 `campaign.frontBoundaries` 为准，
## 未划定时不自动生成中线。边界固定到下一次苏军增援阶段，默认继承；
## 玩家届时可重画一条新线来覆盖旧边界。

const FORMATIONS_PER_FRONT := 8
const FRONT_COUNT := 2
const Result := preload("res://scripts/core/result.gd")


## 编制归属：按开局时该编成全部算子的最近方面军 HQ 取多数，平票归低编号。
## 这是 07 初设的固定 8/8 编组，不由玩家画的边界线反推；后续移动只查
## “当前格是否已越界”。边界线若把某个编成的开局位置划到另一侧，
## `boundary_error` 会拒绝这次划界。
static func formation_fronts(state: Dictionary, data: Dictionary) -> Dictionary:
	var campaign: Dictionary = state.get("campaign", {})
	var fixed: Variant = campaign.get("formationFronts", {})
	if fixed is Dictionary and not (fixed as Dictionary).is_empty():
		return fixed
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hqs := _front_hqs(state)
	if hqs.size() < FRONT_COUNT:
		return {}
	var distances := {}
	for front: int in hqs:
		distances[front] = _distances(graph, str(hqs[front]))
	var votes := {}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for _unit_id: String in units:
		var unit: Dictionary = units[_unit_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("formation") == null:
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "":
			continue
		var hex := str(unit.get("hex", ""))
		var front := _nearest(distances, hex)
		if front <= 0:
			continue
		if not votes.has(formation):
			votes[formation] = {}
		votes[formation][front] = int(votes[formation].get(front, 0)) + 1
	var result := {}
	for formation: String in votes:
		var best := 0
		var best_votes := -1
		for front: int in votes[formation]:
			var count := int(votes[formation][front])
			if count > best_votes or (count == best_votes and front < best):
				best = front
				best_votes = count
		result[formation] = best
	if not result.is_empty():
		campaign["formationFronts"] = result
	return result


## 逐格归属只读玩家已划边界；未划定时返回空表，不替玩家生成中线。
static func ownership(state: Dictionary, _data: Dictionary) -> Dictionary:
	var declared: Variant = state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {})
	if declared is Dictionary:
		return declared
	return {}


## 07 没有印定边界，苏军增援阶段必须先由玩家划一条；返回空串表示该剧本不强制。
static func boundary_required(_state: Dictionary, _data: Dictionary) -> String:
	return "07 胡贝口袋：苏军增援阶段必须先在战线中间划定方面军边界"


## 边界落定后的收口校验：每个多单位编成的所有在场算子都必须在所属方面军一侧。
## 无边界时返回上面的必需提示；未划边界不能在增援阶段结束。
static func boundary_error(state: Dictionary, data: Dictionary) -> String:
	var fronts := formation_fronts(state, data)
	if fronts.is_empty():
		return ""
	var owned := ownership(state, data)
	if owned.is_empty():
		return boundary_required(state, data)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for _unit_id: String in units:
		var unit: Dictionary = units[_unit_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("formation") == null \
				or unit.get("deadPile") == true:
			continue
		var formation := str(unit.get("formation", ""))
		if formation == "" or not fronts.has(formation):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not owned.has(hex):
			continue
		var owner := int(owned[hex])
		if owner > 0 and owner != int(fronts[formation]):
			return "07 方面军边界把 %s 编成的 %s 划到了第 %d 方面军一侧（应为第 %d 方面军）" \
				% [formation, hex, owner, int(fronts[formation])]
	return ""


## 开局/增援收口校验：每个方面军恰好 8 个多单位编成。
static func validate(state: Dictionary, data: Dictionary) -> Dictionary:
	var fronts := formation_fronts(state, data)
	if fronts.is_empty():
		return Result.success({})
	var counts := {}
	for formation: String in fronts:
		var front := int(fronts[formation])
		counts[front] = int(counts.get(front, 0)) + 1
	for front: int in counts:
		if int(counts[front]) != FORMATIONS_PER_FRONT:
			return Result.failure("front_boundary_multi_unit",
				"第 %d 方面军有 %d 个多单位编成，应为 %d 个" % [front, int(counts[front]), FORMATIONS_PER_FRONT])
	if counts.size() != FRONT_COUNT:
		return Result.failure("front_boundary_multi_unit", "苏军方面军数量不是 2")
	return Result.success({"formations": fronts, "counts": counts})


## 普通移动/反应移动共用：有 formation 的苏军算子不得走到另一个方面军一侧。
## 07 必须先有玩家划定的边界；没有边界时拒绝移动，避免回到“无边界也能走”的旧行为。
static func movement_error(state: Dictionary, data: Dictionary, unit: Dictionary, to: String) -> String:
	if str(unit.get("side", "")) != "soviet" or unit.get("formation") == null or to.begins_with("off:"):
		return ""
	var formation := str(unit.get("formation", ""))
	if formation == "":
		return ""
	var fronts := formation_fronts(state, data)
	if not fronts.has(formation):
		return ""
	var owned := ownership(state, data)
	if owned.is_empty():
		return boundary_required(state, data)
	var owner := int(owned.get(to, 0))
	if owner <= 0 or owner == int(fronts[formation]):
		return ""
	return "剧本方面军边界：%s 编成必须留在第 %d 方面军范围内" % [formation, int(fronts[formation])]


static func _front_hqs(state: Dictionary) -> Dictionary:
	var result := {}
	var fronts: Variant = state.get("campaign", {}).get("fronts", [])
	if not fronts is Array:
		return result
	for front: Dictionary in fronts:
		var number := int(front.get("front", 0))
		var hq_id := str(front.get("hqId", ""))
		var hq: Dictionary = state.get("opening", {}).get("units", {}).get(hq_id, {})
		var hex := str(hq.get("hex", ""))
		if number > 0 and hex != "":
			result[number] = hex
	return result


static func _distances(graph: Dictionary, start: String) -> Dictionary:
	var result := {}
	if start == "" or not graph.get("neighbors", {}).has(start):
		return result
	result[start] = 0
	var queue := [start]
	var index := 0
	while index < queue.size():
		var current := str(queue[index])
		index += 1
		for neighbor: Variant in graph.get("neighbors", {}).get(current, []):
			var next := str(neighbor)
			if result.has(next):
				continue
			result[next] = int(result[current]) + 1
			queue.append(next)
	return result


static func _nearest(distances: Dictionary, hex: String) -> int:
	var best := 0
	var best_distance := 1 << 30
	for front: int in distances:
		var distance := int((distances[front] as Dictionary).get(hex, 1 << 30))
		if distance < best_distance or (distance == best_distance and front < best):
			best = front
			best_distance = distance
	return best if best_distance < (1 << 30) else 0
