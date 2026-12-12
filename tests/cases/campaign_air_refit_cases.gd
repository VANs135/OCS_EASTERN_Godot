extends RefCounted

## 通规 15.1 / TTW 2.1b 3.1b / 06 p.43：飞机整备阶段逐基地整备。
## 断言点：阶段与行动方、1T/座且同阶段只付一次、名额=等级×2、敌未抵消 ZOC 禁整备、
## 06 离图盒免付、天气不禁止、侧栏出行。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const AirRefit := preload("res://works/third-winter/rules/campaign_air_refit.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const BUNDLE_REL := "works/third-winter/data/packs/06-opening-data.json"
const SCENARIO := "06-rumanian-finish"
const BASE_HEX := "C37.32"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "06 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_hygiene(expect)
	_window_and_payment(expect, data)
	_capacity_and_zoc(expect, data)
	_box_and_weather(expect, data)
	_ui(expect, data)


## 15.0a 一格一基地、飞机只能停在基地或盒里：初设里不存在“停在非基地格”的飞机，
## 否则它永远无法整备（这正是整备接通后暴露的建库缺陷）。
static func _hygiene(expect: Callable) -> void:
	for index in 7:
		var key := "%02d" % (index + 1)
		var path := "works/third-winter/data/packs/%s-opening-data.json" % key
		var file := FileAccess.open("res://" + path, FileAccess.READ)
		expect.call(file != null, "%s 初设包可读" % key)
		if file == null:
			continue
		var document: Variant = JSON.parse_string(file.get_as_text())
		expect.call(document is Dictionary, "%s 初设包是对象" % key)
		if not document is Dictionary:
			continue
		var bundle: Dictionary = ScorpionData.read_for(path, str((document as Dictionary).get("scenarioId", "")))
		expect.call(bundle.ok, bundle.get("errorMessage", "%s 初设包通过版本校验" % key))
		if not bundle.ok:
			continue
		var pack: Dictionary = bundle.value
		var record: Dictionary = Campaign.create_record(pack.opening, 11.0, pack).value
		var keys := {"soviet": [], "axis": []}
		for side: String in keys:
			for entry: Dictionary in AirRefit.bases(record.state, side, pack):
				if str(entry.get("kind", "")) == "hex":
					(keys[side] as Array).append(str(entry.get("hex", "")))
		for raw: Variant in (record.state.opening.pieces as Array):
			var piece: Dictionary = raw
			var location: Dictionary = piece.get("location", {})
			if str(location.get("kind", "")) != "hex":
				continue
			var side := str(piece.get("side", ""))
			var hex := str(location.get("hex", ""))
			expect.call((keys.get(side, []) as Array).has(hex),
				"%s 的 %s 停在基地格 %s" % [key, piece.get("id"), hex])


static func _window_and_payment(expect: Callable, data: Dictionary) -> void:
	var wrong_phase := _record(data, 2)
	wrong_phase.state.cursor = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
	var early := AirRefit.apply(wrong_phase.state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(not early.ok and str(early.get("errorCode", "")) == "campaign_air_refit_phase",
		"非整备阶段不能整备（15.1A）")
	var wrong_side := _record(data, 2)
	var other := AirRefit.apply(wrong_side.state, "axis",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(not other.ok and str(other.get("errorCode", "")) == "campaign_air_refit_side",
		"不能整备对方飞机")

	var record := _record(data, 2)
	var first := AirRefit.apply(record.state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(first.ok, first.get("message", "补给够时可按 1T 整备"))
	if not first.ok:
		return
	var after: Dictionary = first.value
	expect.call(_is_active(after, "air:test:0"), "整备后该机 Active")
	expect.call(int(_tokens(after, BASE_HEX)) == 3, "整备扣 1T")
	expect.call(AirRefit.paid(after, "soviet", BASE_HEX), "该基地本阶段已付过费用")
	var second := AirRefit.apply(after, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:1"}, data)
	expect.call(second.ok and int(_tokens(second.value, BASE_HEX)) == 3,
		"同基地本阶段第二架不再收费（15.1B 按基地计费）")

	var no_supply := _record(data, 2)
	no_supply.state.supplyDumps = {"soviet": {}}
	var refused := AirRefit.apply(no_supply.state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "campaign_air_refit_supply",
		"基地格没有 1T 时不能整备")


static func _capacity_and_zoc(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, 5)
	var base := AirRefit.base_at(record.state, "soviet", data, BASE_HEX)
	expect.call(not base.is_empty() and int(base.get("capacity", 0)) == 4,
		"2 级基地整备名额 = 等级×2（15.1B）")
	var state: Dictionary = record.state
	for index in 4:
		var step := AirRefit.apply(state, "soviet",
			{"base": BASE_HEX, "pieceId": "air:test:%d" % index}, data)
		expect.call(step.ok, step.get("message", "名额内可逐架整备"))
		if not step.ok:
			return
		state = step.value
	var overflow := AirRefit.apply(state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:4"}, data)
	expect.call(not overflow.ok and str(overflow.get("errorCode", "")) == "campaign_air_refit_capacity",
		"名额用尽后拒绝（15.1B）")

	var zoc := _record(data, 2)
	var neighbor := str((data.view.mapGraph.neighbors[BASE_HEX] as Array)[0])
	var enemy: Dictionary = (data.opening.units["campaign-setup:1"] as Dictionary).duplicate(true)
	enemy["side"] = "axis"
	enemy["hex"] = neighbor
	zoc.state.opening.units["test:axis"] = enemy
	var blocked := AirRefit.apply(zoc.state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "campaign_air_refit_zoc",
		"未抵消的敌方 ZOC 内不能整备（15.1C）")
	var held: Dictionary = zoc.state.duplicate(true)
	var friend: Dictionary = (data.opening.units["campaign-setup:1"] as Dictionary).duplicate(true)
	friend["hex"] = BASE_HEX
	friend["combat"] = true
	held.opening.units["test:friend"] = friend
	var negated := AirRefit.apply(held, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(negated.ok, negated.get("message", "同格本方战斗单位抵消 ZOC 后可整备"))


static func _box_and_weather(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, 1)
	var pieces: Array = record.state.opening.pieces
	(pieces[0] as Dictionary)["location"] = {"kind": "off-map-air", "box": "east"}
	record.state.opening.pieces = pieces
	record.state.supplyDumps = {"soviet": {}}
	var boxed := AirRefit.apply(record.state, "soviet",
		{"base": AirRefit.BOX_KEY, "pieceId": "air:test:0"}, data)
	expect.call(boxed.ok, boxed.get("message", "06 离图盒免费整备（p.43）"))
	if boxed.ok:
		expect.call(_is_active(boxed.value, "air:test:0"), "盒内整备后该机 Active")

	var weather := _record(data, 1)
	weather.state.weather = {"ground": "mud", "flight": "limited"}
	var flown := AirRefit.apply(weather.state, "soviet",
		{"base": BASE_HEX, "pieceId": "air:test:0"}, data)
	expect.call(flown.ok, flown.get("message", "天气从不禁止整备（15.1D）"))


static func _ui(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, 2)
	var view: Dictionary = DnieperView.project(record, {"hex": BASE_HEX}, data, "soviet")
	var rows := []
	for row: Dictionary in (view.get("actions", []) as Array):
		var actions: Array = row.get("actions", [])
		if not actions.is_empty() and str((actions[0] as Dictionary).get("type", "")) == AirRefit.TYPE:
			rows.append(row)
	expect.call(rows.size() == 2, "选中基地格时逐架给出整备行")
	if rows.is_empty():
		return
	var action: Dictionary = ((rows[0] as Dictionary).actions as Array)[0]
	expect.call(str(action.get("base", "")) == BASE_HEX, "整备行落在该基地")
	var applied := AirRefit.apply(record.state, "soviet", action, data)
	expect.call(applied.ok, applied.get("message", "侧栏整备行可直接执行"))


static func _record(data: Dictionary, count: int) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 11.0, data).value
	var definition := ""
	for entry: Variant in (data.opening.get("pool", []) as Array):
		var text := str((entry as Dictionary).get("definition", ""))
		if text.begins_with("aircraft:"):
			definition = text
			break
	var pieces := []
	for index in count:
		pieces.append({"id": "air:test:%d" % index, "kind": "aircraft", "side": "soviet",
			"definition": definition, "location": {"kind": "hex", "hex": BASE_HEX},
			"stepsLost": 0, "reduced": false, "active": false})
	record.state.opening.pieces = pieces
	record.state.cursor = {"phase": "aircraft-refit", "phasing": "soviet", "first": "soviet"}
	record.state.turn = 1
	record.state.supplyDumps = {"soviet": {BASE_HEX: 4}}
	return record


static func _is_active(state: Dictionary, piece_id: String) -> bool:
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
			return (raw as Dictionary).get("active") == true
	return false


static func _tokens(state: Dictionary, hex: String) -> int:
	return int(((state.get("supplyDumps", {}) as Dictionary).get("soviet", {}) as Dictionary).get(hex, 0))