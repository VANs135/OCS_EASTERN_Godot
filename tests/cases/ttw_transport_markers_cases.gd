extends RefCounted

## 各剧本初设的运输点（Truck Points / Wagon Points）落在盘面上，且与
## opening.transportMarkers 的格号与点数一一对上。
## 规则出处：OCS 3.3b（点数值＝能装的 SP 数）、4.7c、5.5c/5.6b（无战斗面、
## 不能进战斗模式与预备/战略模式）、TTW 渡口例（“They cross just like other Leg
## units… 1 Wagon Point is equivalent to 1 RE”）。
## 单枚印值只有 1–5，超过 5 点的地方要拆成多枚算子（07 A27.9 = 5 + 4）。
## 01 的运输点写在包内（`01-fixed-transport:*` / `01-optional:setup:transport:*`），
## 没有 transportMarkers；02–07 由 transport.json 的 initialPlacements 落。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const PACKS := {
	"01": {"path": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles"},
	"02": {"path": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung"},
	"03": {"path": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder"},
	"04": {"path": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade"},
	"05": {"path": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike"},
	"06": {"path": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish"},
	"07": {"path": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket"},
}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for number: String in PACKS:
		_test_pack(number, expect)


static func _test_pack(number: String, expect: Callable) -> void:
	var spec: Dictionary = PACKS[number]
	var bundle := ScorpionData.read_for(str(spec.path), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读：%s" % [number, bundle.get("errorMessage", "")])
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var definitions: Dictionary = data.view.catalog.definitions
	var markers: Array = data.opening.get("transportMarkers", [])
	var placed := {}
	for raw_id: Variant in data.opening.get("units", {}):
		var unit: Dictionary = data.opening.units[raw_id]
		if str(unit.get("kind", "")) != "transport":
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var points := int(definition.get("transport", 0))
		expect.call(points >= 1 and points <= 5, "%s 运输单据点数在 1–5：%s=%d" % [number, raw_id, points])
		expect.call(str(unit.get("mode", "")) == "move", "%s 运输点开局在移动模式：%s" % [number, raw_id])
		expect.call(int(unit.get("allowance", 0)) > 0, "%s 运输点带移动力：%s" % [number, raw_id])
		expect.call(str(unit.get("mobility", "")) != "", "%s 运输点带机动方式：%s" % [number, raw_id])
		var key := "%s|%s" % [str(unit.get("side", "")), str(unit.get("hex", ""))]
		if not placed.has(key):
			placed[key] = 0
		placed[key] = int(placed[key]) + points
	if markers.is_empty():
		expect.call(number == "01", "%s 的运输点写在包内，不走 transportMarkers" % number)
		expect.call(placed.size() > 0, "01 盘上有运输点")
		return
	var expected := {}
	for marker: Dictionary in markers:
		var key := "%s|%s" % [str(marker.get("side", "")), str(marker.get("hex", ""))]
		expected[key] = int(expected.get(key, 0)) + int(marker.get("count", 0))
	expect.call(placed.size() == expected.size(), "%s 运输点格数与标记表一致：%d/%d"
		% [number, placed.size(), expected.size()])
	for key: Variant in expected:
		expect.call(int(placed.get(key, 0)) == int(expected[key]),
			"%s %s 的运输点数对上：%d/%d" % [number, key, int(placed.get(key, 0)), int(expected[key])])