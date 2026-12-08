extends RefCounted

## TTW 3.3b-A / Q07：方面军边界由两个六角格中心点连线生成逐格归属。

const FrontGeometry := preload("res://works/third-winter/rules/campaign_front_geometry.gd")
const FrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()
	var state := _state()
	var lines := [
		{"fronts": [1, 2], "a": "G1R0", "b": "G1R2"},
		{"fronts": [2, 3], "a": "G3R0", "b": "G3R2"},
		{"fronts": [3, 4], "a": "G5R0", "b": "G5R2"},
	]
	var built := FrontGeometry.from_lines(state, data, lines)
	expect.call(built.ok, built.get("errorMessage", "三条格心线可生成归属"))
	if built.ok:
		var ownership: Dictionary = built.value.ownership
		expect.call(int(ownership.get("G0R1", 0)) == 1, "线西侧归第 1 方面军")
		expect.call(int(ownership.get("G2R1", 0)) == 2, "1|2 与 2|3 之间归第 2 方面军")
		expect.call(int(ownership.get("G4R1", 0)) == 3, "2|3 与 3|4 之间归第 3 方面军")
		expect.call(int(ownership.get("G6R1", 0)) == 4, "线东侧归第 4 方面军")
		expect.call((built.value.lines as Array).size() == 3, "保存三条边界线")
		# 线经过的格心按低编号一侧显式归属，不留模糊格。
		expect.call(int(ownership.get("G1R1", 0)) == 1, "压线格按低编号方面军显式归属")

	var applied := FrontBoundary.apply(state, "soviet", {"boundaries": lines}, data)
	expect.call(applied.ok, applied.get("errorMessage", "线段输入可写入边界"))
	if applied.ok:
		var next: Dictionary = applied.value
		expect.call(FrontBoundary.front_of_hex(next, "G4R1") == 3, "落盘后逐格归属可读")
		expect.call((next.campaign.frontBoundaries.get("lines", []) as Array).size() == 3,
			"落盘后保留线段供 UI 重绘")

	var reversed_lines := lines.duplicate(true)
	reversed_lines[0]["a"] = "G1R2"
	reversed_lines[0]["b"] = "G1R0"
	var reversed := FrontGeometry.from_lines(state, data, reversed_lines)
	expect.call(reversed.ok and int(reversed.value.ownership.get("G0R1", 0)) == 1,
		"线段端点反向不影响归属侧")

	var missing := FrontGeometry.from_lines(state, data, [lines[0], lines[1]])
	expect.call(not missing.ok and missing.errorCode == "front_boundary_geometry", "缺一条边界线被拒绝")
	var duplicate := FrontGeometry.from_lines(state, data, [lines[0], lines[0], lines[2]])
	expect.call(not duplicate.ok and duplicate.errorCode == "front_boundary_geometry", "重复边界线被拒绝")
	var bad_hq := state.duplicate(true)
	bad_hq.opening.units.hq2.hex = "G0R1"
	var misplaced := FrontGeometry.from_lines(bad_hq, data, lines)
	expect.call(not misplaced.ok and misplaced.errorCode == "front_boundary_geometry",
		"HQ 不在自己生成的边界内被拒绝")
	var crossed_lines := lines.duplicate(true)
	crossed_lines[1]["a"] = "G0R0"
	crossed_lines[1]["b"] = "G2R2"
	var crossed := FrontGeometry.from_lines(state, data, crossed_lines)
	expect.call(not crossed.ok and str(crossed.get("errorMessage", "")).contains("交叉"),
		"边界线交叉被拒绝")

	# 3.3b-A：边界标记线从两个格心向外各延伸 10 个相邻格。
	var tall := _data_tall()
	var extended := FrontGeometry.extend_line(tall, {"fronts": [1, 2], "a": "G1R10", "b": "G1R20"})
	expect.call(str(extended.aOuter) != "G1R10" and str(extended.bOuter) != "G1R20",
		"边界线两端各延伸 10 格")
	expect.call(str(extended.aOuter) == "G1R0" and str(extended.bOuter) == "G1R30",
		"延伸端点落在前后第 10 格")


static func _state() -> Dictionary:
	return {
		"turn": 1,
		"cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"opening": {"units": {
			"hq1": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "G0R1"},
			"hq2": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "G2R1"},
			"hq3": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "G4R1"},
			"hq4": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "G6R1"},
		}},
		"campaign": {"fronts": [
			{"front": 1, "hqId": "hq1"},
			{"front": 2, "hqId": "hq2"},
			{"front": 3, "hqId": "hq3"},
			{"front": 4, "hqId": "hq4"},
		]},
	}


static func _data() -> Dictionary:
	var centers := {}
	var neighbors := {}
	for col in 8:
		for row in 3:
			var hex := "G%dR%d" % [col, row]
			centers[hex] = [50.0 + 50.0 * col, 50.0 + 50.0 * row]
			neighbors[hex] = []
	return {"view": {
		"hexLayout": {"hexes": centers, "scale": 1.0, "width": 500.0, "height": 200.0,
			"radius": 25.0},
		"mapGraph": {"neighbors": neighbors},
	}}


static func _data_tall() -> Dictionary:
	var centers := {}
	var neighbors := {}
	for col in 8:
		for row in 31:
			var hex := "G%dR%d" % [col, row]
			centers[hex] = [50.0 + 50.0 * col, 50.0 + 50.0 * row]
			var linked := []
			if col > 0:
				linked.append("G%dR%d" % [col - 1, row])
			if col < 7:
				linked.append("G%dR%d" % [col + 1, row])
			if row > 0:
				linked.append("G%dR%d" % [col, row - 1])
			if row < 30:
				linked.append("G%dR%d" % [col, row + 1])
			neighbors[hex] = linked
	return {"view": {
		"hexLayout": {"hexes": centers, "scale": 1.0, "width": 500.0, "height": 1600.0,
			"radius": 25.0},
		"mapGraph": {"neighbors": neighbors},
	}}
