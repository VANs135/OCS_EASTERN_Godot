extends RefCounted

## OCS v4.3 §12.7d–f — 同类运输点数组成延补队；翻面由各参与者各自支付半数 MA。
const Result := preload("res://scripts/core/result.gd")
const REQUIRED_POINTS := 5


static func flip_cost(printed_ma: float) -> float:
	return printed_ma / 2.0


static func formation(rows: Array) -> Dictionary:
	if rows.is_empty():
		return Result.failure("extender_points", "请选择合计 5 点的运输算子")
	var first: Dictionary = rows[0]
	var hex := str(first.hex)
	var transport_type := str(first.transportType)
	var total := 0
	var seen := {}
	for row: Dictionary in rows:
		var id := str(row.id)
		if id.is_empty() or seen.has(id):
			return Result.failure("extender_duplicate", "同一运输算子不能重复计入")
		seen[id] = true
		if hex.is_empty() or str(row.hex) != hex or transport_type.is_empty() or str(row.transportType) != transport_type:
			return Result.failure("extender_group", "运输算子须同类并会合在同一格")
		if row.organic:
			return Result.failure("extender_organic", "编内卡车不能组成延补队")
		if int(row.cargo) > 0:
			return Result.failure("extender_cargo", "载货运输算子须先卸载")
		if int(row.points) <= 0:
			return Result.failure("extender_points", "请选择有印刷运输点数的算子")
		if row.stopped or float(row.remainingMp) < flip_cost(float(row.printedMa)):
			return Result.failure("extender_mp", "每枚运输算子都须有至少半数 MA 并且尚可翻面")
		total += int(row.points)
	if total != REQUIRED_POINTS:
		return Result.failure("extender_points", "组成延补队须正好 5 点运输点数")
	return Result.success({"hex": hex, "transportType": transport_type})
