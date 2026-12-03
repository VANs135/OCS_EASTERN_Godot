extends RefCounted

## TTW 专规 1.3（Rumania Air Box，专规 p.1）：
## 轴心在罗马尼亚有一个盒外空军基地，常驻上限四架轴心飞机；盒内不许战斗与弹幕；
## 驻盒飞机免费整修；只能飞罗马尼亚境内任务（1.3 引 2.5a）；任务结束必须回盒（"去罗马尼亚即永久"）；
## 该盒对 C 图西缘任意格计 10 格。

const Borders := preload("res://works/third-winter/rules/borders.gd")

const NAME := "rumania"
const LIMIT := 4
const WEST_EDGE_DISTANCE := 10


static func is_box(base: Variant) -> bool:
	return base is Dictionary and str((base as Dictionary).get("kind", "")) == "off-map-air"


## 1.3：盒内最多四架轴心飞机（按 Active 计数，与 14.2a 的机场容量同口径）。
static func overflow(state: Dictionary, side: String) -> int:
	var base := {"kind": "off-map-air"}
	var active := 0
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if piece.get("active") != true:
			continue
		var location: Variant = piece.get("location")
		if is_box(location):
			active += 1
	return max(0, active - LIMIT)


## 1.3：从盒起飞只能打罗马尼亚境内格。`data` 里 `borders.rumania` 的境内集合由 Borders 洪泛得出。
static func configured(data: Dictionary) -> bool:
	return not Borders.spec(NAME, data).is_empty()


static func target_in_rumania(hex: String, data: Dictionary) -> bool:
	if hex == "":
		return false
	return Borders.is_inside(NAME, hex, data)


## 1.3：驻盒飞机免费整修，不消耗补给点。
static func refit_free() -> bool:
	return true


## 1.3：只有轴心能使用该盒。
static func usable_by(side: String) -> bool:
	return side == "axis"
