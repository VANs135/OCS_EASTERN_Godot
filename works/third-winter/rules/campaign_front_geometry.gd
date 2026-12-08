extends RefCounted

## TTW 3.3b-A / Q07：方面军边界由玩家用两个六角格中心点连线指定。
##
## 输入是 N-1 条线段（四方面军即 1|2、2|3、3|4），每条只给两个格名：
## `[{"fronts": [1, 2], "a": "B16.28", "b": "B41.28"}, ...]`。
## 逐格归属由格心与线段的几何关系生成，不再让玩家提交整张归属表。
## 线段方向任意，以“高编号方面军 HQ 所在侧”为前方；压线格按低编号一侧
## 显式归属，保证没有模糊格（Q07：压线格必须有显式归属）。

const Result := preload("res://scripts/core/result.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")

const EPSILON := 0.01


static func from_lines(state: Dictionary, data: Dictionary, raw_lines: Array) -> Dictionary:
	var fronts: Array = FrontBarrage.fronts(state, data)
	if fronts.size() < 2:
		return Result.failure("front_boundary_geometry", "方面军边界至少需要两个方面军")
	var numbers := []
	var by_number := {}
	for front: Dictionary in fronts:
		var number := int(front.get("front", 0))
		if number <= 0 or by_number.has(number):
			return Result.failure("front_boundary_geometry", "方面军编号无效")
		numbers.append(number)
		by_number[number] = front
	numbers.sort()
	var expected := []
	for index in numbers.size() - 1:
		expected.append([int(numbers[index]), int(numbers[index + 1])])
	var parsed := _parse_lines(state, data, raw_lines, expected)
	if not parsed.ok:
		return parsed
	var lines: Array = parsed.value
	# 每条线以高编号方面军 HQ 的一侧为“高编号侧”。
	for line: Dictionary in lines:
		var high: Dictionary = by_number[int(line.fronts[1])]
		var high_center: Variant = _center(data, str(_hq_hex(state, high)))
		if high_center == null:
			return Result.failure("front_boundary_geometry", "方面军 HQ 格缺少格心")
		var a: Array = _center(data, str(line.a))
		var b: Array = _center(data, str(line.b))
		var reference := _side(a, b, high_center)
		if absf(reference) <= EPSILON:
			return Result.failure("front_boundary_geometry", "方面军 HQ 落在边界线上")
		line["reference"] = 1 if reference > 0.0 else -1
		# 3.3b-A：边界标记线向战线前后各延伸 10 个六角格；保存为绘制用的外端点。
		line["aOuter"] = _march(data, str(line.a), str(line.b), 10)
		line["bOuter"] = _march(data, str(line.b), str(line.a), 10)

	# 边界必须是互不交叉的直线；交叉线会产生无法唯一判定的方面军分区。
	for left in lines.size():
		for right in range(left + 1, lines.size()):
			var one: Dictionary = lines[left]
			var two: Dictionary = lines[right]
			if _segments_cross(
					_center(data, str(one.get("aOuter", one.a))),
					_center(data, str(one.get("bOuter", one.b))),
					_center(data, str(two.get("aOuter", two.a))),
					_center(data, str(two.get("bOuter", two.b)))):
				return Result.failure("front_boundary_geometry", "边界线交叉：%d|%d 与 %d|%d"
					% [int(one.fronts[0]), int(one.fronts[1]), int(two.fronts[0]), int(two.fronts[1])])

	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hexes: Dictionary = graph.get("neighbors", {})
	var ownership := {}
	var by_front := {}
	for number: int in numbers:
		by_front[number] = []
	for hex: String in hexes:
		var point: Variant = _center(data, hex)
		if point == null:
			continue
		var crossed := 0
		for line: Dictionary in lines:
			var side := _side(_center(data, str(line.a)), _center(data, str(line.b)), point)
			if absf(side) <= EPSILON:
				continue
			if (1 if side > 0.0 else -1) == int(line.reference):
				crossed += 1
		var front: int = int(numbers[mini(crossed, numbers.size() - 1)])
		ownership[hex] = front
		by_front[front].append(hex)

	for number: int in numbers:
		if (by_front[number] as Array).is_empty():
			return Result.failure("front_boundary_geometry", "第 %d 方面军没有分到格" % number)
	var declared := {}
	for number: int in numbers:
		declared[str(number)] = by_front[number]
	return Result.success({"ownership": ownership, "hexes": declared, "lines": lines})


## 供 UI 单条草稿线复用：返回带 aOuter/bOuter 的副本，不改变原线。
static func extend_line(data: Dictionary, line: Dictionary) -> Dictionary:
	var row := line.duplicate(true)
	row["aOuter"] = _march(data, str(row.get("a", "")), str(row.get("b", "")), 10)
	row["bOuter"] = _march(data, str(row.get("b", "")), str(row.get("a", "")), 10)
	return row


static func _parse_lines(state: Dictionary, data: Dictionary, raw_lines: Array,
		expected: Array) -> Dictionary:
	if raw_lines.size() != expected.size():
		return Result.failure("front_boundary_geometry", "边界线数量应为 %d" % expected.size())
	var parsed := []
	var seen := {}
	for item: Variant in raw_lines:
		if not item is Dictionary:
			return Result.failure("front_boundary_geometry", "每条边界线必须是 {fronts,a,b}")
		var row: Dictionary = item
		var pair: Array = row.get("fronts", [])
		if pair.size() != 2:
			return Result.failure("front_boundary_geometry", "每条边界线必须声明 fronts: [低, 高]")
		var low := int(pair[0])
		var high := int(pair[1])
		if low > high:
			var swap := low
			low = high
			high = swap
		if not expected.has([low, high]):
			return Result.failure("front_boundary_geometry", "边界线 %d|%d 不是相邻方面军" % [low, high])
		if seen.has(str(low)):
			return Result.failure("front_boundary_geometry", "边界线 %d|%d 重复" % [low, high])
		var a := str(row.get("a", ""))
		var b := str(row.get("b", ""))
		if a == "" or b == "" or a == b:
			return Result.failure("front_boundary_geometry", "边界线必须给出两个不同的格心")
		if _center(data, a) == null or _center(data, b) == null:
			return Result.failure("front_boundary_geometry", "边界线端点格不存在：%s / %s" % [a, b])
		seen[str(low)] = true
		parsed.append({"fronts": [low, high], "a": a, "b": b})
	for pair: Array in expected:
		if not seen.has(str(pair[0])):
			return Result.failure("front_boundary_geometry", "缺少边界线 %d|%d" % [pair[0], pair[1]])
	parsed.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return int(left.fronts[0]) < int(right.fronts[0]))
	return Result.success(parsed)


static func _hq_hex(state: Dictionary, front: Dictionary) -> String:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	return str((units.get(str(front.get("hqId", "")), {}) as Dictionary).get("hex", ""))


static func _center(data: Dictionary, hex: String) -> Variant:
	if hex == "":
		return null
	var table: Dictionary = data.get("view", {}).get("hexLayout", {})
	var points: Dictionary = table.get("hexes", {})
	var point: Variant = points.get(hex)
	if not point is Array or (point as Array).size() < 2:
		return null
	return [float(point[0]), float(point[1])]


## 沿远离 away 的方向走 count 个相邻格心；走到图边/无同向邻格时提前停止。
## 3.3b-A 的“前后各 10 格”是边界标记的绘制长度，不改变半平面归属本身。
static func _march(data: Dictionary, start: String, away: String, count: int) -> String:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var current := start
	var point: Variant = _center(data, start)
	var other: Variant = _center(data, away)
	if point == null or other == null:
		return start
	var dx := float(point[0]) - float(other[0])
	var dy := float(point[1]) - float(other[1])
	for _index in count:
		var next := ""
		var best := 0.0001
		for candidate: String in graph.get("neighbors", {}).get(current, []):
			var target: Variant = _center(data, candidate)
			if target == null:
				continue
			var dot := (float(target[0]) - float(point[0])) * dx \
				+ (float(target[1]) - float(point[1])) * dy
			if dot > best:
				best = dot
				next = candidate
		if next == "":
			break
		current = next
		point = _center(data, current)
	return current


static func _side(a: Variant, b: Variant, point: Variant) -> float:
	var ax: float = a[0]
	var ay: float = a[1]
	var bx: float = b[0]
	var by: float = b[1]
	var px: float = point[0]
	var py: float = point[1]
	return (bx - ax) * (py - ay) - (by - ay) * (px - ax)


## 两条边界段不能真正相交或共线重叠；端点相接不算交叉，留给几何层按端点格处理。
static func _segments_cross(a: Variant, b: Variant, c: Variant, d: Variant) -> bool:
	if not a is Array or not b is Array or not c is Array or not d is Array:
		return false
	var d1 := _side(a, b, c)
	var d2 := _side(a, b, d)
	var d3 := _side(c, d, a)
	var d4 := _side(c, d, b)
	var proper := ((d1 > EPSILON and d2 < -EPSILON) or (d1 < -EPSILON and d2 > EPSILON)) \
		and ((d3 > EPSILON and d4 < -EPSILON) or (d3 < -EPSILON and d4 > EPSILON))
	if proper:
		return true
	if absf(d1) <= EPSILON and absf(d2) <= EPSILON \
			and absf(d3) <= EPSILON and absf(d4) <= EPSILON:
		var min_ax := minf(float(a[0]), float(b[0]))
		var max_ax := maxf(float(a[0]), float(b[0]))
		var min_ay := minf(float(a[1]), float(b[1]))
		var max_ay := maxf(float(a[1]), float(b[1]))
		var min_cx := minf(float(c[0]), float(d[0]))
		var max_cx := maxf(float(c[0]), float(d[0]))
		var min_cy := minf(float(c[1]), float(d[1]))
		var max_cy := maxf(float(c[1]), float(d[1]))
		return min_ax <= max_cx and min_cx <= max_ax and min_ay <= max_cy and min_cy <= max_ay
	return false
