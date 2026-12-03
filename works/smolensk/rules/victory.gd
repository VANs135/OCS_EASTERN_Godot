extends RefCounted

const Result := preload("res://scripts/core/result.gd")

const SIDES := ["axis", "soviet"]
const PROFILES := ["standard", "short", "intro"]


## §5.0c：控制只由可攻击单位改变，原控制者由对局账本传入。
static func control_of(attack_capable_side: String, last_controlling_side: String) -> String:
	if SIDES.has(attack_capable_side):
		return attack_capable_side
	return last_controlling_side if SIDES.has(last_controlling_side) else ""


## §5.0a 与 §5.0b：在回合结束或回合开始调用。profile 由剧本声明。
## control_by_hex 使用印刷格号，值取 control_of。intro 的 trace 回调为 (hex, side) -> bool。
static func assess(data: Dictionary, profile: String, timing: String, date: String,
		is_final_turn: bool, control_by_hex: Dictionary, trace: Callable = Callable()) -> Dictionary:
	if not PROFILES.has(profile) or timing not in ["turn-start", "turn-end"]:
		return Result.failure("smolensk:victory-input", "未知的胜负配置或检查时点")
	if timing == "turn-end" and not is_final_turn:
		return Result.success({"outcome": "ongoing"})
	if timing == "turn-start" and (profile != "standard" or date < data.decisiveFrom):
		return Result.success({"outcome": "ongoing"})
	if profile == "intro":
		return Result.success(_intro(data.cities.axis.Vitebsk, control_by_hex, trace))

	var listed: Array = data.shortListedHexes if profile == "short" else data.listedHexes
	var thresholds: Dictionary = data.final
	var clause := "5.0a"
	var fallback := "draw"
	if timing == "turn-start":
		thresholds = data.decisive
		clause = "5.0b"
		fallback = "ongoing"
	elif profile == "short":
		thresholds = data.shortFinal
	var counts := {"axis": 0, "soviet": 0}
	for hex: String in listed:
		var held_by: String = control_by_hex.get(hex, "")
		if counts.has(held_by):
			counts[held_by] += 1
	var cities_held := {"axis": true, "soviet": true}
	var outcome := fallback
	for side: String in SIDES:
		for city_hexes: Array in data.cities[side].values():
			if not _holds_all(city_hexes, side, control_by_hex):
				cities_held[side] = false
				break
		if cities_held[side] and int(counts[side]) >= int(thresholds[side]):
			outcome = side
	return Result.success({"outcome": outcome, "clause": clause, "listedHeld": counts, "allCitiesHeld": cities_held})


static func _intro(hexes: Array, control_by_hex: Dictionary, trace: Callable) -> Dictionary:
	if _holds_all(hexes, "axis", control_by_hex):
		return {"outcome": "axis", "grade": "major"}
	if trace.is_valid():
		var cut_off := true
		for hex: String in hexes:
			if trace.call(hex, "soviet"):
				cut_off = false
				break
		if cut_off:
			return {"outcome": "axis", "grade": "minor"}
	return {"outcome": "soviet"}


static func _holds_all(hexes: Array, side: String, control_by_hex: Dictionary) -> bool:
	for hex: String in hexes:
		if control_by_hex.get(hex, "") != side:
			return false
	return true
