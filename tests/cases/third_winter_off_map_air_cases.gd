extends RefCounted

## TTW 离图空军盒辅助卡投影（1.3 罗马尼亚盒 / 06 p.43 苏军东侧基地 / 09 p.62 初设 8 架）：
## 卡片算子、盒轨条目、减员面、非激活徽标与对手隐藏口径。

const DnieperView := preload("res://scripts/view/dnieper_view.gd")


static func _data() -> Dictionary:
	return {"view": {"catalog": {"definitions": {
		"aircraft:id:2557": {"name": "Sov IL.2 5th Air Army",
			"faces": {"combat": "il2.png", "move": "il2b.png"}},
		"aircraft:id:2545": {"name": "Sov Pe.2",
			"faces": {"combat": "pe2.png", "move": "pe2b.png"}},
		"aircraft:id:4170": {"name": "Axis Ju.87D",
			"faces": {"combat": "ju87d.png", "move": "ju87db.png"}},
		"aircraft:id:4171": {"name": "Axis Ju.87G",
			"faces": {"combat": "ju87g.png", "move": "ju87gb.png"}},
	}}}}


static func _pieces() -> Array:
	var pieces := []
	for index in 3:
		pieces.append({"id": "09-air:%d" % (index + 1), "kind": "aircraft", "side": "soviet",
			"definition": "aircraft:id:2557", "location": {"kind": "off-map-air"},
			"stepsLost": 0, "reduced": false, "active": true})
	for index in 3:
		pieces.append({"id": "09-air:%d" % (index + 4), "kind": "aircraft", "side": "soviet",
			"definition": "aircraft:id:2545", "location": {"kind": "off-map-air"},
			"stepsLost": 0, "reduced": false, "active": index != 2})
	pieces.append({"id": "09-air:7", "kind": "aircraft", "side": "axis",
		"definition": "aircraft:id:4170", "location": {"kind": "off-map-air"},
		"stepsLost": 0, "reduced": false, "active": true})
	pieces.append({"id": "09-air:8", "kind": "aircraft", "side": "axis",
		"definition": "aircraft:id:4171", "location": {"kind": "off-map-air"},
		"stepsLost": 0, "reduced": false, "active": true})
	# 地图格上的飞机不该进离图盒；死人堆飞机走 dead-pile。
	pieces.append({"id": "map-air:1", "kind": "aircraft", "side": "soviet",
		"definition": "aircraft:id:2545", "location": {"kind": "hex", "hex": "D10.30"},
		"stepsLost": 0, "reduced": false, "active": true})
	pieces.append({"id": "dead-air:1", "kind": "aircraft", "side": "soviet",
		"definition": "aircraft:id:2545", "location": {"kind": "dead-pile"},
		"stepsLost": 0, "reduced": false, "active": true})
	return pieces


static func _state(pieces: Array) -> Dictionary:
	return {"opening": {"units": {}, "pieces": pieces, "rvgkMarkers": {}, "weather": {}},
		"weather": {"ground": "freeze", "flight": "limited"},
		"campaign": {"fronts": [], "barrageMarkers": []}}


static func _planes_in(card: Dictionary, link: String) -> Array:
	var list := []
	for raw: Variant in card.get("counters", []):
		if raw is Dictionary and str((raw as Dictionary).get("link", "")) == link:
			list.append(raw)
	return list


static func _inside(counters: Array, area: Rect2) -> bool:
	for raw: Dictionary in counters:
		var rect := Rect2(float(raw.get("x", 0.0)), float(raw.get("y", 0.0)),
			float(raw.get("size", 0.0)), float(raw.get("size", 0.0)))
		if float(raw.get("size", 0.0)) < 36.0 or not area.encloses(rect):
			return false
	return true


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()
	var sov_cards: Dictionary = DnieperView.auxiliary_cards(_state(_pieces()), data, "soviet")
	var sov_planes := _planes_in(sov_cards["soviet-off-map"], "air:soviet")
	expect.call(sov_planes.size() == 6, "苏军离图卡显示 6 架离图飞机")
	expect.call((sov_cards["soviet-off-map"].get("captions", []) as Array).size() == 1,
		"苏军离图卡有『离图空军』标题")
	expect.call(_inside(sov_planes, DnieperView.SOVIET_AIR_BOX_AREA), "苏军离图飞机落在留白区且尺寸可用")
	var badge := false
	for raw: Variant in sov_planes:
		var row: Dictionary = raw
		if str(row.get("id", "")) == "09-air:6" and not (row.get("badges", []) as Array).is_empty():
			badge = true
	expect.call(badge, "非激活离图飞机带『停』徽标")
	var ids := []
	for raw: Variant in sov_planes:
		ids.append(str((raw as Dictionary).get("id", "")))
	expect.call(not ids.has("map-air:1") and not ids.has("dead-air:1"), "地图格与死人堆的飞机不混进离图盒")
	expect.call(_planes_in(sov_cards["axis-off-map"], "air:axis").is_empty(), "苏军视角看不到轴心离图飞机")
	var axis_cards: Dictionary = DnieperView.auxiliary_cards(_state(_pieces()), data, "axis")
	var axis_planes := _planes_in(axis_cards["axis-off-map"], "air:axis")
	expect.call(axis_planes.size() == 2, "轴心离图卡显示 2 架离图飞机")
	expect.call(_inside(axis_planes, DnieperView.RUMANIA_AIR_BOX_AREA), "轴心离图飞机落在罗马尼亚盒印格区")
	expect.call(_planes_in(axis_cards["soviet-off-map"], "air:soviet").is_empty(), "轴心视角看不到苏军离图飞机")
	# 盒轨：点卡片/盒内算子走同一个 link `air:<side>`。
	var sov_items: Array = DnieperView.box_items(_state(_pieces()), data, "soviet")
	var boxed := 0
	for raw: Variant in sov_items:
		if raw is Dictionary and str((raw as Dictionary).get("link", "")) == "air:soviet":
			boxed += 1
	expect.call(boxed == 6, "苏军 boxItems 含 6 架离图飞机")
	var axis_items: Array = DnieperView.box_items(_state(_pieces()), data, "axis")
	var axis_boxed := 0
	for raw: Variant in axis_items:
		if raw is Dictionary and str((raw as Dictionary).get("link", "")) == "air:axis":
			axis_boxed += 1
	expect.call(axis_boxed == 2, "轴心 boxItems 含 2 架离图飞机")
	# 减员面取移动面图。
	var reduced := _pieces()
	(reduced[0] as Dictionary)["reduced"] = true
	var reduced_cards: Dictionary = DnieperView.auxiliary_cards(_state(reduced), data, "soviet")
	var reduced_asset := str(_planes_in(reduced_cards["soviet-off-map"], "air:soviet")[0].get("asset", ""))
	expect.call(reduced_asset == "il2b.png", "减员离图飞机用移动面图")