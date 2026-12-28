extends RefCounted

## L3（东线联动层）：合并盘面的「格控制方」共用判读。
## 三作合并盘面里 `hexControl` 只记第三冬 211 格的初设归属（`initialControl`），
## F 图（克里米亚）与 TFB 图上的格要靠在场单位推导，所以两处消费者共用同一口径：
##   `hexControl` 优先 → 否则按在场地面单位（`status="on-map"` 且 `hex` 非空）取控制方；
##   双方同在记 `contested`；图上无任何战斗单位时按初设归属，缺省归轴心
##   （三开局初设均由轴心控制，且「关键点/VP 点只要规则未明说不存在中立格，
##   未被敌方易手就保持初始归属」）。
## 本模块只读 `game`，不改写任何状态。

const WORK_DEFAULT := "axis"


## 某作品地图上 `city_name` 命中的全部世界格（忽略大小写，按格号排序）。
## 用于塞瓦斯托波尔（CRM `10.04/11.05`）与 TFB 明斯克（4 格）这类「按地图库地名派生」的判据。
static func city_hexes(board: Dictionary, work: String, city_name: String) -> Array:
	var out: Array = []
	var rows: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var regions: Dictionary = board.get("regions", {}) if board.get("regions") is Dictionary else {}
	for hex: String in rows:
		if not ((regions.get(hex, []) as Array) as Array).has(work):
			continue
		if str((rows[hex] as Dictionary).get("city_name", "")).nocasecmp_to(city_name) != 0:
			continue
		out.append(hex)
	out.sort()
	return out


## 逐格控制方：返回 `{hex: "soviet"|"axis"|"contested"}`。
static func control_map(game: Dictionary, hexes: Array, default_side: String = WORK_DEFAULT) -> Dictionary:
	var out := {}
	var explicit: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
	var census := _census(game)
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		if hex == "":
			continue
		if explicit.has(hex):
			out[hex] = str(explicit[hex])
			continue
		var sides: Dictionary = census.get(hex, {}) if census.get(hex) is Dictionary else {}
		if sides.size() == 1:
			out[hex] = str(sides.keys()[0])
		elif sides.size() > 1:
			out[hex] = "contested"
		else:
			out[hex] = default_side
	return out


## 单格控制方（等价于 `control_map(game, [hex]).get(hex)`）。
static func control_of(game: Dictionary, hex: String, default_side: String = WORK_DEFAULT) -> String:
	return str(control_map(game, [hex], default_side).get(hex, default_side))


## 在场地面单位按格归方（只统计 `on-map` 且在盘面格上的单位；盒内 / 撤编 / 死亡不计）。
static func _census(game: Dictionary) -> Dictionary:
	var census := {}
	var units_v: Variant = game.get("units", {})
	if not units_v is Dictionary:
		return census
	for raw: Variant in (units_v as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		var hex := str(unit.get("hex", ""))
		if hex == "" or str(unit.get("status", "")) != "on-map":
			continue
		if not census.has(hex):
			census[hex] = {}
		(census[hex] as Dictionary)[str(unit.get("side", ""))] = true
	return census
