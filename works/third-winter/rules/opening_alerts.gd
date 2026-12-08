extends RefCounted

const PoolDraw := preload("res://scripts/rules/series/pool_draw.gd")
const Result := preload("res://scripts/core/result.gd")


static func draw(rng: Dictionary, pool: Array, count: int) -> Dictionary:
	var checked := _validate_pool(pool)
	if not checked.ok:
		return checked
	return PoolDraw.draw_without_replacement(rng, pool, count)


## 按初设格逐处抽取：每处 count 枚，抽出的算子直接落到该格。
## 01–07 的随机警戒位是印刷初设的一部分，不经过玩家摆放；08/09 仍走各自 opening。
static func draw_at(rng: Dictionary, pool: Array, sites: Array, profiles: Dictionary) -> Dictionary:
	var checked := _validate_pool(pool)
	if not checked.ok:
		return checked
	if sites.is_empty():
		return Result.failure("invalid_alert_draws", "Alert 抽取位置不能为空")
	var remaining := pool.duplicate(true)
	var current := rng
	var units: Dictionary = {}
	var drawn: Array = []
	for raw: Variant in sites:
		if not raw is Dictionary:
			return Result.failure("invalid_alert_draws", "Alert 抽取位置含无效条目")
		var hex := str((raw as Dictionary).get("hex", ""))
		var count := int((raw as Dictionary).get("count", 1))
		if hex == "" or count < 1:
			return Result.failure("invalid_alert_draws", "Alert 抽取位置缺少格号或数量")
		var outcome := PoolDraw.draw_without_replacement(current, remaining, count)
		if not outcome.ok:
			return outcome
		current = outcome.value.rng
		remaining = outcome.value.remaining
		for draw: Dictionary in outcome.value.draws:
			var entry: Variant = draw.get("item")
			if not entry is Dictionary:
				return Result.failure("invalid_alert_pool", "Alert 池条目不是字典")
			var definition := str((entry as Dictionary).get("definition", ""))
			var profile: Variant = profiles.get(definition)
			if not profile is Dictionary:
				return Result.failure("invalid_alert_profile", "缺少警戒营算子模板：%s" % definition)
			var id := str((entry as Dictionary).get("id", ""))
			if units.has(id):
				return Result.failure("invalid_alert_draws", "Alert 抽取产生重复算子编号：%s" % id)
			var unit: Dictionary = (profile as Dictionary).duplicate(true)
			unit["hex"] = hex
			units[id] = unit
			drawn.append({"id": id, "definition": definition, "hex": hex})
	return Result.success({"rng": current, "units": units, "drawn": drawn, "remaining": remaining})


static func _validate_pool(pool: Array) -> Dictionary:
	var ids: Dictionary = {}
	for entry: Variant in pool:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() \
				or not entry.get("definition") is String or entry.definition.is_empty() or ids.has(entry.id):
			return Result.failure("invalid_alert_pool", "Alert 初设库存含有无效或重复的算子")
		ids[entry.id] = true
	return Result.success(true)
