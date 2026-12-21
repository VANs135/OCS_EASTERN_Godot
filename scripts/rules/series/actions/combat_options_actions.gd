extends RefCounted

## L1 通规动作：§9.10a / §9.12 战斗选项点数切分（撤退格数 + 损失点数）。
## 只读输入（选项数、该方可用军力、作品层给出的撤退预演阶梯），不修改状态。
## 阶梯每行：{distance:int, allSafe:bool, allHaveLanding:bool, units?:Array}。
## 排序口径同 Web `combat-option-split.ts`：先全员安全的退得最多的方案，再全吃损失，
## 最后才是「都有落点但可能全被消灭」的底限方案。

const Result := preload("res://scripts/core/result.gd")


static func plan_splits(options: int, capacity: int, ladder: Array) -> Array:
	if options <= 0:
		return [{"retreatHexes": 0, "lossPoints": 0}]
	var out: Array = []
	var rows: Array = ladder.duplicate()
	rows.reverse()
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if int(row.get("distance", 0)) <= 0 or not bool(row.get("allSafe", false)):
			continue
		_push(out, int(row.distance), options - int(row.distance), options, capacity)
	_push(out, 0, options, options, capacity)
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if int(row.get("distance", 0)) <= 0 or not bool(row.get("allHaveLanding", false)):
			continue
		_push(out, int(row.distance), options - int(row.distance), options, capacity)
	return out


static func choose_split(options: int, capacity: int, ladder: Array) -> Dictionary:
	var splits := plan_splits(options, capacity, ladder)
	if splits.is_empty():
		return {"retreatHexes": 0, "lossPoints": maxi(0, options)}
	return splits[0]


static func _push(out: Array, retreat_hexes: int, loss_points: int, options: int, capacity: int) -> void:
	if retreat_hexes + loss_points != options:
		return
	if retreat_hexes < 0 or loss_points < 0 or loss_points > capacity:
		return
	for raw: Variant in out:
		if raw is Dictionary and int((raw as Dictionary).get("retreatHexes", -1)) == retreat_hexes:
			return
	out.append({"retreatHexes": retreat_hexes, "lossPoints": loss_points})