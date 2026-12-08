extends RefCounted

## 07 p.49：苏军两个方面军各 8 个多单位编成，必须留在自己的方面军范围内。
## 地图没有印定中线，按“到两个方面军 HQ 的图上距离取近者”生成中线；
## 若玩家已在增援阶段划了 `campaign.frontBoundaries`，以玩家边界为准。

const FORMATIONS_PER_FRONT := 8
const FRONT_COUNT := 2
const Result := preload("res://scripts/core/result.gd")


## 编制归属：按开局时该编成全部算子的最近方面军 HQ 取多数，平票归低编号。
## 编制归属在整场不变；后续移动只查“当前格是否已越界”。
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


## 中线归属：优先玩家已划边界；未划时按最近 HQ 生成。只填图上有邻接表的格。
static func ownership(state: Dictionary, data: Dictionary) -> Dictionary:
	var declared: Dictionary = state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {})
	if not declared.is_empty():
		return declared
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hqs := _front_hqs(state)
	if hqs.size() < FRONT_COUNT:
		return {}
	var distances := {}
	for front: int in hqs:
		distances[front] = _distances(graph, str(hqs[front]))
	var result := {}
	for hex: String in graph.get("neighbors", {}):
		var front := _nearest(distances, hex)
		if front > 0:
			result[hex] = front
	return result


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


## 普通移动/反应移动共用：有 formation 的苏军算子不得走到另一个方面军的中线一侧。
static func movement_error(state: Dictionary, data: Dictionary, unit: Dictionary, to: String) -> String:
	if str(unit.get("side", "")) != "soviet" or unit.get("formation") == null or to.begins_with("off:"):
		return ""
	var formation := str(unit.get("formation", ""))
	if formation == "":
		return ""
	var fronts := formation_fronts(state, data)
	if not fronts.has(formation):
		return ""
	var owner := int(ownership(state, data).get(to, 0))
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
