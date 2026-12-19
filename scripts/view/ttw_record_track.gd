extends RefCounted

## TTW 地图外卡 General Record Track 的通用落位。
##
## 卡面 1–9 竖格是「数字 × 标记面值」的记数轨：个位用 x1 面，十位用 +10 面；
## 铁路运力没有 +10 面，按 1 SP = 4 T 拆成 x1SP / x1T 两枚。所有标记都落进
## 同名数字格并竖向叠放，空位即 0。

## 印格中心（卡图像素）：Axis Off Map.jpg / Soviet Off Map.jpg。
const AXIS_COLUMN_X := [256.0, 337.0, 418.5, 500.5, 582.5, 665.0, 747.0, 829.0, 911.0]
const SOVIET_COLUMN_X := [264.0, 345.0, 427.5, 509.5, 591.5, 673.5, 755.5, 838.0, 920.5]
const BOX_CENTER_Y := 128.0
## 竖格内可叠放区域（左右略收，上下各留一点边）。
const BOX_AREA := Vector2(70.0, 184.0)


static func new_slots() -> Dictionary:
	return {}


static func column_x(side: String, digit: int) -> float:
	var columns: Array = AXIS_COLUMN_X if side == "axis" else SOVIET_COLUMN_X
	return float(columns[clampi(digit, 1, 9) - 1])


static func push_value(slots: Dictionary, side: String, value: int, ones_asset: String,
		tens_asset: String, base_id: String, link: String, label: String) -> void:
	if value <= 0:
		return
	var capped: int = mini(value, 99)
	var tens: int = int(capped / 10)
	var ones: int = capped % 10
	if tens > 0 and tens_asset != "":
		_push(slots, side, tens, {
			"id": "%s:tens" % base_id, "link": link,
			"label": "%s %d · 十位 %d" % [label, value, tens],
			"asset": tens_asset,
		})
	if ones > 0 and ones_asset != "":
		_push(slots, side, ones, {
			"id": "%s:ones" % base_id, "link": link,
			"label": "%s %d · 个位 %d" % [label, value, ones],
			"asset": ones_asset,
		})


## 铁路运力：total SP 化为最简 SP/T 记号（1 SP = 4 T），SP 最多占 9 格；
## 超过 9 SP 的部分折回 T（例如 10 SP = 9 SP + 4 T）。
static func push_rail(slots: Dictionary, side: String, remaining_sp: float,
		sp_asset: String, t_asset: String, base_id: String, link: String, label: String) -> void:
	if remaining_sp < 0.0:
		return
	var total_t: int = int(round(remaining_sp * 4.0))
	if total_t <= 0:
		return
	var sp_units: int = int(total_t / 4)
	var t_units: int = total_t % 4
	while sp_units > 9:
		sp_units -= 1
		t_units += 4
	if sp_units > 0 and sp_asset != "":
		_push(slots, side, sp_units, {
			"id": "%s:sp" % base_id, "link": link,
			"label": "%s %.2f SP · %d SP" % [label, remaining_sp, sp_units],
			"asset": sp_asset,
		})
	if t_units > 0 and t_asset != "":
		_push(slots, side, t_units, {
			"id": "%s:t" % base_id, "link": link,
			"label": "%s %.2f SP · %d T" % [label, remaining_sp, t_units],
			"asset": t_asset,
		})


static func flush(card: Dictionary, slots: Dictionary, side: String) -> void:
	var digits: Array = slots.keys()
	digits.sort()
	for digit: int in digits:
		var members: Array = slots[digit]
		_layout_slot(side, digit, members)
		card.counters.append_array(members)


static func _push(slots: Dictionary, side: String, digit: int, counter: Dictionary) -> void:
	if digit < 1 or digit > 9:
		return
	if not slots.has(digit):
		slots[digit] = []
	(slots[digit] as Array).append(counter)


## 同一数字格内竖排：格宽只够一列，按枚数压缩标记边长（1 枚 60，4 枚 43…）。
static func _layout_slot(side: String, digit: int, members: Array) -> void:
	var count: int = members.size()
	if count <= 0:
		return
	var cell: float = minf(60.0, minf((BOX_AREA.x - 4.0) / 1.0,
		(BOX_AREA.y - 2.0 * float(count - 1)) / float(count)))
	var total_y: float = float(count) * cell + float(count - 1) * 2.0
	var center := Vector2(column_x(side, digit), BOX_CENTER_Y)
	for index in count:
		var counter: Dictionary = members[index]
		counter["x"] = center.x - cell * 0.5
		counter["y"] = center.y - total_y * 0.5 + float(index) * (cell + 2.0)
		counter["size"] = cell