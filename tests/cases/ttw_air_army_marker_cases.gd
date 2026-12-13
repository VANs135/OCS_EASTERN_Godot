extends RefCounted

## TTW 3.2b/3.2c：盘上的 Air Army HQ Marker 是“标记”，但 3.2c 的任务格距离要拿它的格算
## 15 格、3.2b 允许在移动阶段拾取放置，所以建库时要把它落成 `air-army-hq` 单位。
## 这些标记原只存在 opening.mapMarkers，没有任何消费者，3.2c 因此整条失效。
## 印值与方面军配对取自 units_air_army_hq.json（1/2/3/4 乌克兰方面军 ↔ 第 2/5/17/8 空军集团军）。
## 01 的包内自带三枚（2 Ukr/3 Ukr/4 Ukr），没有 mapMarkers，按 definition 去重不重复落。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const AirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")

const PACKS := {
	"01": {"path": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles"},
	"02": {"path": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung"},
	"03": {"path": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder"},
	"04": {"path": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade"},
	"05": {"path": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike"},
	"06": {"path": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish"},
	"07": {"path": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket"},
}

const PACK_BUILT := {"01": ["air-army-hq:id:4371", "air-army-hq:id:4372", "air-army-hq:id:4373"]}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for number: String in PACKS:
		_test_pack(number, expect)
	_test_range_gate(expect)


static func _test_pack(number: String, expect: Callable) -> void:
	var spec: Dictionary = PACKS[number]
	var bundle := ScorpionData.read_for(str(spec.path), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读：%s" % [number, bundle.get("errorMessage", "")])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var definitions: Dictionary = data.view.catalog.definitions
	var markers: Array = []
	for entry: Variant in data.opening.get("mapMarkers", []):
		if str((entry as Dictionary).get("ref", "")).contains("Air Army HQ Marker"):
			markers.append(entry)
	var by_hex := {}
	for raw_id: Variant in data.opening.get("units", {}):
		var unit: Dictionary = data.opening.units[raw_id]
		if str(unit.get("kind", "")) == "air-army-hq":
			by_hex[str(unit.get("hex", ""))] = unit
	if markers.is_empty():
		var built: Array = PACK_BUILT.get(number, [])
		expect.call(by_hex.size() == built.size(), "%s 包内自带 %d 枚空军集团军标记：%d"
			% [number, built.size(), by_hex.size()])
		var seen := {}
		for unit: Dictionary in by_hex.values():
			seen[str(unit.get("definition", ""))] = true
			expect.call(str(unit.get("definition", "")) in built, "%s 包内标记取自印值库" % number)
		return
	expect.call(by_hex.size() == markers.size(), "%s 空军集团军标记全部落成单位：%d/%d"
		% [number, by_hex.size(), markers.size()])
	for marker: Dictionary in markers:
		var hex := str(marker.get("hex", ""))
		expect.call(by_hex.has(hex), "%s 标记格 %s 有对应单位" % [number, hex])
		var unit: Dictionary = by_hex.get(hex, {})
		if unit.is_empty():
			continue
		expect.call(str(unit.get("side", "")) == str(marker.get("side", "soviet")),
			"%s %s 的阵营与标记一致" % [number, hex])
		expect.call(unit.get("combat") != true and str(unit.get("combatClass", "")) == "other",
			"%s %s 无战斗力" % [number, hex])
		var expected := _marker_number(str(marker.get("ref", "")))
		expect.call(AirMission.army_number(unit, definitions) == expected,
			"%s %s 读出第 %d 空军集团军" % [number, hex, expected])
		expect.call(AirMission.front_number(unit, definitions) > 0,
			"%s %s 带方面军配对（3.2b 边界判定要用）" % [number, hex])


## 3.2c 只有在盘上存在 Air Army HQ 时才生效（range_error 的早退条件）。
static func _test_range_gate(expect: Callable) -> void:
	var spec: Dictionary = PACKS["03"]
	var bundle := ScorpionData.read_for(str(spec.path), str(spec.scenario))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var created := Campaign.create_record(data.opening, 42.0, data)
	expect.call(created.ok, "03 可建盘：%s" % created.get("errorMessage", ""))
	if not created.ok:
		return
	var state: Dictionary = created.value.state
	var hqs: Array = AirMission.air_army_hqs(state, "soviet")
	expect.call(hqs.size() == 3, "03 盘上有 3 个空军集团军 HQ：%d" % hqs.size())
	var armies := {}
	for hq: Dictionary in hqs:
		armies[AirMission.army_number(hq, data.view.catalog.definitions)] = true
	expect.call(armies.has(2) and armies.has(5) and armies.has(17), "03 的 HQ 编号属于 2/5/17 集团军")


static func _marker_number(ref: String) -> int:
	var regex := RegEx.new()
	regex.compile("(\\d+)(?:st|nd|rd|th)?\\s+Air\\s+Army")
	var found := regex.search(ref)
	return int(found.get_string(1)) if found else 0