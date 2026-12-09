extends RefCounted

## 剧本可选方面军编成边界规则（L2）。
##
## 是否启用、每个方面军应有多少个多单位编成、方面军数量与提示文本，
## 全部来自数据包 `view.scenario.formationBounds`；本模块不认识剧本号。
## 未声明该配置的剧本保持原行为：不生成归属、不拦截移动、不做编成校验。

const Result := preload("res://scripts/core/result.gd")
const CONFIG_KEY := "formationBounds"


static func _config(data: Dictionary) -> Dictionary:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return {}
	var raw: Variant = (scenario as Dictionary).get(CONFIG_KEY, {})
	if not raw is Dictionary:
		return {}
	var config: Dictionary = raw
	if not bool(config.get("enabled", false)):
		return {}
	return config


## 编制归属：按开局时该编成全部算子的最近方面军 HQ 取多数，平票归低编号。
## 编组在开局固定；后续移动只查“当前格是否已越界”，不反推编组。
static func formation_fronts(state: Dictionary, data: Dictionary) -> Dictionary:
	var config := _config(data)
	if config.is_empty():
		return {}
	var campaign: Dictionary = state.get("campaign", {})
	var fixed: Variant = campaign.get("formationFronts", {})
	if fixed is Dictionary and not (fixed as Dictionary).is_empty():
		return fixed
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hqs := _front_hqs(state)
	var front_count := int(config.get("frontCount", 0))
	if front_count > 0 and hqs.size() < front_count:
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


## 剧本若要求“必须先划方面军边界”，返回提示文本；未要求返回空串。
static func boundary_required(_state: Dictionary, data: Dictionary) -> String:
	var config := _config(data)
	if config.is_empty():
		return ""
	return str(config.get("requiredMessage", "苏军增援阶段必须先在战线中间划定方面军边界"))


## 边界落定后的收口校验：每个多单位编成的所有在场算子都必须在所属方面军一侧。
static func boundary_error(state: Dictionary, data: Dictionary) -> String:
	if _config(data).is_empty():
		return ""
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
			return "方面军边界把 %s 编成的 %s 划到了第 %d 方面军一侧（应为第 %d 方面军）" \
				% [formation, hex, owner, int(fronts[formation])]
	return ""


## 开局/增援收口校验：每个方面军恰好达到数据声明的多单位编成数。
static func validate(state: Dictionary, data: Dictionary) -> Dictionary:
	var config := _config(data)
	if config.is_empty():
		return Result.success({})
	var fronts := formation_fronts(state, data)
	if fronts.is_empty():
		return Result.success({})
	var expected := int(config.get("formationsPerFront", 0))
	var counts := {}
	for formation: String in fronts:
		var front := int(fronts[formation])
		counts[front] = int(counts.get(front, 0)) + 1
	if expected > 0:
		for front: int in counts:
			if int(counts[front]) != expected:
				return Result.failure("front_boundary_multi_unit",
					"第 %d 方面军有 %d 个多单位编成，应为 %d 个" % [front, int(counts[front]), expected])
	var front_count := int(config.get("frontCount", 0))
	if front_count > 0 and counts.size() != front_count:
		return Result.failure("front_boundary_multi_unit", "苏军方面军数量不是 %d" % front_count)
	return Result.success({"formations": fronts, "counts": counts})


## 普通移动/反应移动共用：有 formation 的苏军算子不得走到另一个方面军一侧。
static func movement_error(state: Dictionary, data: Dictionary, unit: Dictionary, to: String) -> String:
	if _config(data).is_empty():
		return ""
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
	return "方面军编成边界：%s 编成必须留在第 %d 方面军范围内" % [formation, int(fronts[formation])]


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
